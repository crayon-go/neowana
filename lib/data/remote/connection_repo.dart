/// 연결(links) 읽기·끊기·프로필 전파.
///
/// 지도는 connections가 아니라 users/{uid}/links 미러에서 읽는다.
/// 이유는 firestore.rules 머리말 참고 — 리스트 쿼리 권한은 경로 기반이어야
/// 증명 가능하고, 그래야 "친구의 친구 지도(1-depth)"가 규칙만으로 성립한다.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../core/lang.dart';
import '../profile.dart';
import '../saju_card.dart';
import 'people_snapshot.dart';
import 'profile_remote.dart';

/// 연결 문서 id. **firestore.rules의 connId()와 반드시 같아야 한다.**
String connIdOf(String a, String b) =>
    a.compareTo(b) < 0 ? '${a}_$b' : '${b}_$a';

enum InviteFailure {
  invalidInput,
  accountChanged,
  profileChanged,
  incompleteConnection,
  generationChanged,
  responseUnknown,
}

/// Safe UI errors shared by invitation and disconnect operations.
class InviteException implements Exception {
  const InviteException(
    this.message, {
    this.reason = InviteFailure.invalidInput,
    this.incompletePeerUid,
    this.safePeerName,
    this.expectedCreatedAt,
  });

  final String message;
  final InviteFailure reason;
  final String? incompletePeerUid;
  final String? safePeerName;
  final Timestamp? expectedCreatedAt;

  @override
  String toString() => message;
}

InviteException get _unknown => InviteException(tr('요청 결과를 확인하지 못했어요. 연결 상태를 다시 확인해 주세요.'),
    reason: InviteFailure.responseUnknown);
InviteException get _changed => InviteException(tr('연결 정보가 변경됐어요. 지도를 새로 확인하고 다시 해제를 확인해 주세요.'),
    reason: InviteFailure.generationChanged);

/// Bounds read-only work without detaching an already submitted transaction.
class ConnectionOperationBudget {
  ConnectionOperationBudget() {
    _timer = Timer(const Duration(seconds: 12), () => _expired.complete());
  }
  final _expired = Completer<void>();
  late final Timer _timer;
  void requireOpen() {
    if (_expired.isCompleted) throw _unknown;
  }

  Future<T> read<T>(Future<T> Function() action) {
    requireOpen();
    return Future.any([
      action(),
      _expired.future.then<T>((_) => throw _unknown),
    ]).timeout(const Duration(seconds: 12), onTimeout: () => throw _unknown);
  }

  void dispose() {
    _timer.cancel();
    if (!_expired.isCompleted) _expired.complete();
  }
}

Object? _freeze(Object? value) {
  if (value is Uint8List) return Uint8List.fromList(value).asUnmodifiableView();
  if (value is Map) {
    return Map<String, dynamic>.unmodifiable({
      for (final entry in value.entries)
        entry.key as String: _freeze(entry.value),
    });
  }
  if (value is List) return List<Object?>.unmodifiable(value.map(_freeze));
  return value; // Firestore scalar values (including Timestamp) are immutable.
}

// Type tags prevent a legacy list from impersonating a native timestamp.
String _fingerprint(Map<String, dynamic>? data) {
  Object? canonical(Object? value) {
    if (value is Timestamp) {
      return ['timestamp', value.seconds, value.nanoseconds];
    }
    if (value is GeoPoint) return ['point', value.latitude, value.longitude];
    if (value is DocumentReference) {
      return [
        'reference',
        value.firestore.app.name,
        value.firestore.databaseId,
        value.path
      ];
    }
    if (value is Uint8List) return ['bytes', base64Encode(value)];
    if (value == null || value is String || value is bool) return value;
    if (value is num) return ['number', value.toString()];
    if (value is List) return ['list', value.map(canonical).toList()];
    if (value is Map && value.keys.every((key) => key is String)) {
      final keys = value.keys.cast<String>().toList()..sort();
      return [
        'map',
        {for (final key in keys) key: canonical(value[key])}
      ];
    }
    throw _changed;
  }

  return jsonEncode(canonical(data));
}

/// Server evidence to capture BEFORE showing a confirmation dialog.
/// Each side has its own generation: broken T2/T1 pairs are not conflated.
class DisconnectBaseline {
  DisconnectBaseline._(this.actorUid, this.otherUid,
      Map<String, dynamic>? connection, Map<String, dynamic>? ownLink)
      : connectionRaw = _freeze(connection) as Map<String, dynamic>?,
        ownLinkRaw = _freeze(ownLink) as Map<String, dynamic>?,
        _key = '${_fingerprint(connection)}/${_fingerprint(ownLink)}';

  final String actorUid;
  final String otherUid;
  final Map<String, dynamic>? connectionRaw;
  final Map<String, dynamic>? ownLinkRaw;
  final String _key;

  Timestamp? get connectionCreatedAt => connectionRaw?['createdAt'] is Timestamp
      ? connectionRaw!['createdAt'] as Timestamp
      : null;
  Timestamp? get ownLinkCreatedAt => ownLinkRaw?['createdAt'] is Timestamp
      ? ownLinkRaw!['createdAt'] as Timestamp
      : null;

  bool _matches(Map<String, dynamic>? before, Map<String, dynamic>? after) {
    // Disappearance is safe; appearance or a changed generation is not.
    if (after == null) return true;
    if (before == null) return false;
    final stamp = before['createdAt'];
    return stamp is Timestamp
        ? after['createdAt'] == stamp
        : _fingerprint(before) == _fingerprint(after);
  }
}

/// 누군가의 연결 목록에 실린 한 사람. 사주 카드만 있고 생년월일은 없다.
class LinkPerson {
  const LinkPerson(
      {required this.uid,
      required this.name,
      required this.card,
      this.createdAt,
      this._raw});

  final String uid;
  final String name;
  final SajuCard card;
  final Timestamp? createdAt;
  final Map<String, dynamic>? _raw;

  /// fromDoc captures a deep immutable copy, including fields the card ignores.
  Map<String, dynamic>? get raw => _freeze(_raw) as Map<String, dynamic>?;

  /// 이름은 온보딩에서 선택 입력이라 빈 값이 실제로 온다.
  String get displayName => name.trim().isEmpty ? tr('이름 미설정') : name;

  static LinkPerson? fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data();
    if (data == null) return null;
    try {
      final name = data['name'];
      final createdAt = data['createdAt'];
      if (name is! String ||
          name.runes.length > 12 ||
          (data.containsKey('createdAt') && createdAt is! Timestamp)) {
        return null;
      }
      final card = SajuCard.fromJson(
        Map<String, dynamic>.from(data['card'] as Map),
      );
      if (name != card.name) return null;
      return LinkPerson(
        uid: doc.id,
        name: name,
        card: card,
        createdAt: createdAt as Timestamp?,
        raw: _freeze(data) as Map<String, dynamic>,
      );
    } catch (_) {
      return null; // 스키마가 다른 문서 하나가 지도 전체를 깨면 안 된다
    }
  }
}

class ConnectionRepo {
  ConnectionRepo._();
  static final instance = ConnectionRepo._();

  FirebaseFirestore get _db => FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> _links(String uid) =>
      _db.collection('users').doc(uid).collection('links');

  /// [uid]의 연결 목록. 본인이거나 uid와 연결된 사람만 규칙을 통과한다.
  /// 오프라인이면 Firestore 캐시가 마지막 스냅샷을 내준다.
  Stream<PeopleSnapshot<LinkPerson>> watchLinks(String uid) => _links(uid)
      .snapshots(includeMetadataChanges: true)
      .map(PeopleSnapshot.fromLinks);

  Future<PeopleSnapshot<LinkPerson>> fetchLinks(String uid) async {
    final snap = await _links(uid).get();
    return PeopleSnapshot.fromLinks(snap);
  }

  final _disconnecting = <String, Future<void>>{};

  /// Supply the displayed row's stamp/raw for normal disconnect. For broken
  /// connection cleanup, omit row expectations and confirm the returned pair.
  Future<DisconnectBaseline> prepareDisconnect(
    String otherUid, {
    required String expectedUid,
    Timestamp? expectedCreatedAt,
    Map<String, dynamic>? expectedLinkRaw,
  }) async {
    _requireUser(expectedUid);
    _validatePeer(expectedUid, otherUid);
    final budget = ConnectionOperationBudget();
    try {
      return await _prepare(otherUid, expectedUid, budget,
          expectedCreatedAt: expectedCreatedAt,
          expectedLinkRaw: expectedLinkRaw);
    } on FirebaseException {
      throw _unknown;
    } finally {
      budget.dispose();
      _requireUser(expectedUid);
    }
  }

  Future<DisconnectBaseline> _prepare(
      String otherUid, String me, ConnectionOperationBudget budget,
      {Timestamp? expectedCreatedAt,
      Map<String, dynamic>? expectedLinkRaw}) async {
    final connections = await budget.read(() => _db
        .collection('connections')
        .where('uids', arrayContains: me)
        .get(const GetOptions(source: Source.server)));
    _requireUser(me);
    final matches =
        connections.docs.where((doc) => doc.id == connIdOf(me, otherUid));
    final connection = matches.isEmpty ? null : matches.single.data();
    final own = await budget.read(() =>
        _links(me).doc(otherUid).get(const GetOptions(source: Source.server)));
    _requireUser(me);
    budget.requireOpen();
    if (expectedCreatedAt != null) {
      if ((own.data()?['createdAt'] ?? connection?['createdAt']) !=
              expectedCreatedAt ||
          (connection != null &&
              connection['createdAt'] != expectedCreatedAt)) {
        throw _changed;
      }
    } else if (expectedLinkRaw != null &&
        _fingerprint(expectedLinkRaw) != _fingerprint(own.data())) {
      throw _changed;
    }
    return DisconnectBaseline._(me, otherUid, connection, own.data());
  }

  void _validatePeer(String me, String otherUid) {
    if (otherUid.isEmpty || otherUid.contains('/') || otherUid == me) {
      throw InviteException(tr('연결할 상대 정보를 다시 확인해 주세요.'));
    }
  }

  /// A timeout does not cancel the SDK request. Keep its captured generation
  /// single-flight until native completion, including transaction retries.
  Future<void> disconnect(String otherUid,
      {DisconnectBaseline? baseline,
      Timestamp? expectedCreatedAt,
      String? expectedUid}) async {
    final me = FirebaseAuth.instance.currentUser?.uid;
    if (me == null) {
      throw InviteException(tr('로그인한 뒤 다시 확인해 주세요.'),
          reason: InviteFailure.accountChanged);
    }
    _requireUser(expectedUid ?? me);
    _validatePeer(me, otherUid);
    if (baseline != null &&
        (baseline.actorUid != me || baseline.otherUid != otherUid)) {
      throw _changed;
    }
    if (baseline == null && expectedCreatedAt == null) {
      throw InviteException(tr('최신 연결 정보를 먼저 확인하고 해제를 다시 확인해 주세요.'),
          reason: InviteFailure.generationChanged);
    }
    final key = '$me/$otherUid/${baseline?._key ?? 'stamp:$expectedCreatedAt'}';
    final pending = _disconnecting[key];
    final native =
        pending ?? _disconnect(me, otherUid, baseline, expectedCreatedAt);
    if (pending == null) {
      _disconnecting[key] = native;
      unawaited(native.then<void>((_) => _disconnecting.remove(key),
          onError: (Object _, StackTrace __) {
        _disconnecting.remove(key);
      }));
    }
    try {
      await native.timeout(const Duration(seconds: 12), onTimeout: () {
        throw InviteException(
            tr('연결 해제 결과를 아직 확인하지 못했어요. 지도를 새로 확인하고 다시 확인해 주세요.'),
            reason: InviteFailure.responseUnknown);
      });
    } on FirebaseException {
      throw InviteException(tr('연결 상태를 확인하지 못했어요. 지도를 새로 확인한 뒤 다시 확인해 주세요.'),
          reason: InviteFailure.responseUnknown);
    } finally {
      _requireUser(me);
    }
  }

  void _requireUser(String uid) {
    if (FirebaseAuth.instance.currentUser?.uid != uid) {
      throw InviteException(tr('계정이 변경됐어요. 다시 확인해 주세요.'),
          reason: InviteFailure.accountChanged);
    }
  }

  Future<void> _disconnect(String me, String otherUid,
      DisconnectBaseline? prepared, Timestamp? expected) async {
    final id = connIdOf(me, otherUid);
    final ownRef = _links(me).doc(otherUid);
    final budget = ConnectionOperationBudget();
    try {
      final baseline = prepared ??
          await _prepare(otherUid, me, budget, expectedCreatedAt: expected);
      _requireUser(me);
      var knownExists = baseline.connectionRaw != null;
      for (var attempt = 0; attempt < 3; attempt++) {
        _requireUser(me);
        budget.requireOpen();
        if (attempt > 0) {
          final connections = await budget.read(() => _db
              .collection('connections')
              .where('uids', arrayContains: me)
              .get(const GetOptions(source: Source.server)));
          _requireUser(me);
          knownExists = connections.docs.any((doc) => doc.id == id);
        }
        final known =
            knownExists ? _db.collection('connections').doc(id) : null;
        try {
          budget.requireOpen();
          await _db.runTransaction<void>((tx) async {
            _requireUser(me);
            final connection = known == null
                ? null
                : (await budget.read(() => tx.get(known))).data();
            _requireUser(me);
            final own = (await budget.read(() => tx.get(ownRef))).data();
            _requireUser(me);
            if (!baseline._matches(baseline.connectionRaw, connection) ||
                !baseline._matches(baseline.ownLinkRaw, own)) {
              throw _changed;
            }
            if (connection != null) {
              final members = connection['uids'];
              if (members is! List ||
                  members.length != 2 ||
                  !members.contains(me) ||
                  !members.contains(otherUid)) {
                throw _changed;
              }
            }
            // Never read a peer mirror after disconnect: that read is private.
            // If discovery missed a new root, rules' final-absence guard rejects
            // these deletes; the next query still uses the ORIGINAL generation.
            budget.requireOpen();
            if (connection != null) tx.delete(known!);
            tx.delete(ownRef);
            tx.delete(_links(otherUid).doc(me));
          }, timeout: const Duration(seconds: 20));
          _requireUser(me);
          return;
        } on FirebaseException catch (error) {
          _requireUser(me);
          if (error.code != 'permission-denied' || attempt == 2) {
            throw InviteException(
                tr('연결 해제 결과를 확인하지 못했어요. 지도를 새로 확인한 뒤 다시 확인해 주세요.'),
                reason: InviteFailure.responseUnknown);
          }
        }
      }
    } finally {
      budget.dispose();
    }
  }

  /// 프로필이 바뀌면 내 카드가 실린 모든 곳 — 친구들의 links와 내
  /// 초대장(inviteCodes) — 에 전파한다. 초대장을 빼먹으면 옛 이름이
  /// 박제된 초대장으로 새 연결이 만들어진다(실기기 테스트에서 발견).
  /// 규칙이 두 필드 외 변경을 막으므로 update를 쓴다.
  Future<void> syncMyCard(Profile me) async {
    final myUid = FirebaseAuth.instance.currentUser?.uid;
    void requireUser() {
      if (myUid == null || FirebaseAuth.instance.currentUser?.uid != myUid) {
        throw FirebaseAuthException(code: 'account-changed');
      }
    }

    requireUser();
    final failure =
        FirebaseException(plugin: 'cloud_firestore', code: 'card-sync-failed');
    try {
      final root = (await _db
              .collection('users')
              .doc(myUid)
              .get(const GetOptions(source: Source.server))
              .timeout(const Duration(seconds: 12)))
          .data();
      requireUser();
      final canonical = RemoteProfile.fromData(root);
      if (!canonical.matches(me) || canonical.cardNeedsRepair) throw failure;

      var failed = false;
      try {
        final code = root!['inviteCode'] as String?;
        if (code != null) {
          requireUser();
          await _db.collection('inviteCodes').doc(code).update({
            'ownerName': root['name'],
            'ownerCard': root['card'],
          });
          requireUser();
        }
      } catch (_) {
        requireUser();
        // Missing invite pointers are repaired only by ensureMyCode.
        failed = true;
      }

      final friends = await _links(myUid!)
          .get(const GetOptions(source: Source.server))
          .timeout(const Duration(seconds: 12));
      requireUser();
      // Only IDs matter here; malformed cards must not hide a peer from repair.
      for (final friend in friends.docs) {
        try {
          requireUser();
          await _links(friend.id).doc(myUid).update({
            'name': root!['name'],
            'card': root['card'],
          });
          requireUser();
        } catch (error) {
          requireUser();
          // A mirror removed by disconnect needs no recreation.
          if (error is! FirebaseException || error.code != 'not-found') {
            failed = true;
          }
        }
      }
      if (failed) throw failure;
    } catch (_) {
      requireUser();
      throw failure;
    }
  }
}
