/// 초대코드 발급과 수령.
///
/// Cloud Functions 없이 클라이언트 + 보안 규칙만으로 성립한다:
/// 연결 문서 생성 규칙이 "코드 주인이 상대방일 것"을 서버에서 검증하므로
/// 코드를 모르는 사람은 아무하고도 연결을 위조할 수 없다.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../core/lang.dart';
import '../saju_card.dart';
import 'connection_repo.dart';
import 'profile_remote.dart';

export 'connection_repo.dart' show InviteException, InviteFailure;

class _Rediscover implements Exception {}

class InviteRepo {
  InviteRepo._();
  static final instance = InviteRepo._();

  FirebaseFirestore get _db => FirebaseFirestore.instance;
  String get _uid =>
      FirebaseAuth.instance.currentUser?.uid ??
      (throw InviteException(tr('로그인한 뒤 다시 시도해 주세요.'),
          reason: InviteFailure.accountChanged));

  void _requireUser(String uid) {
    if (FirebaseAuth.instance.currentUser?.uid != uid) {
      throw InviteException(tr('계정이 변경됐어요. 다시 시도해 주세요.'),
          reason: InviteFailure.accountChanged);
    }
  }

  /// I·O·0·1 제외 32자 — 눈으로 옮겨 적다 틀리는 글자를 뺐다.
  static const _alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  static const codeLength = 6;

  static String normalize(String raw) =>
      raw.trim().toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

  static bool isValidCode(String code) =>
      RegExp('^[$_alphabet]{$codeLength}\$').hasMatch(code);

  final _issuing = <String, Future<String>>{};
  final _redeeming = <String, Future<LinkPerson>>{};

  Future<T> _singleFlight<T>(Map<String, Future<T>> pending, String key,
      String uid, Future<T> Function(ConnectionOperationBudget) action) async {
    var native = pending[key];
    if (native == null) {
      final budget = ConnectionOperationBudget();
      native = action(budget).whenComplete(budget.dispose);
      pending[key] = native;
      // Caller timeout must not clear a still-running native operation.
      unawaited(native.then<void>((_) {
        pending.remove(key);
      }, onError: (Object _, StackTrace __) {
        pending.remove(key);
      }));
    }
    try {
      return await native.timeout(const Duration(seconds: 12), onTimeout: () {
        throw InviteException(tr('요청 결과를 아직 확인하지 못했어요. 연결 상태를 다시 확인해 주세요.'),
            reason: InviteFailure.responseUnknown);
      });
    } on FirebaseException catch (error) {
      throw InviteException(
          error.code == 'permission-denied'
              ? tr('프로필 또는 초대 정보가 변경됐어요. 정보를 다시 확인한 뒤 시도해 주세요.')
              : tr('요청 결과를 확인하지 못했어요. 연결 상태를 다시 확인해 주세요.'),
          reason: error.code == 'permission-denied'
              ? InviteFailure.profileChanged
              : InviteFailure.responseUnknown);
    } finally {
      _requireUser(uid);
    }
  }

  void _validateProfile(Map<String, dynamic>? data) {
    if (data == null) {
      throw InviteException(tr('프로필을 먼저 입력하고 저장해 주세요.'),
          reason: InviteFailure.profileChanged);
    }
    final profile = RemoteProfile.fromData(data);
    if (!profile.isValid || profile.cardNeedsRepair) {
      throw InviteException(tr('프로필 정보가 변경됐어요. 프로필을 확인하고 저장한 뒤 다시 시도해 주세요.'),
          reason: InviteFailure.profileChanged);
    }
  }

  /// Same UID always restores the server pointer, also after an app restart.
  Future<String> ensureMyCode({String? expectedUid}) async {
    final uid = _uid;
    _requireUser(expectedUid ?? uid);
    return _singleFlight(
        _issuing, uid, uid, (budget) => _ensureMyCode(uid, budget));
  }

  Future<String> _ensureMyCode(
      String uid, ConnectionOperationBudget budget) async {
    final myDoc = _db.collection('users').doc(uid);
    final profile = await budget
        .read(() => myDoc.get(const GetOptions(source: Source.server)));
    _requireUser(uid);
    _validateProfile(profile.data());

    final random = math.Random.secure();
    for (var attempt = 0; attempt < 10; attempt++) {
      final candidate = List.generate(
        codeLength,
        (_) => _alphabet[random.nextInt(_alphabet.length)],
      ).join();
      try {
        _requireUser(uid);
        budget.requireOpen();
        final issued = await _db.runTransaction<String>((tx) async {
          _requireUser(uid);
          final current = (await budget.read(() => tx.get(myDoc))).data();
          _requireUser(uid);
          _validateProfile(current);
          final existing = current!['inviteCode'];
          if (existing != null &&
              (existing is! String ||
                  !RegExp('^[$_alphabet]{$codeLength}\$').hasMatch(existing))) {
            throw InviteException(tr('초대코드 정보를 확인할 수 없어요. 고객지원에 문의해 주세요.'));
          }
          final code = existing as String? ?? candidate;
          final codeRef = _db.collection('inviteCodes').doc(code);
          final taken = await budget.read(() => tx.get(codeRef));
          _requireUser(uid);
          if (existing == null && taken.exists) {
            throw const InviteException('collision');
          }
          if (taken.exists && taken.data()?['ownerUid'] != uid) {
            throw InviteException(tr('초대코드 정보를 확인할 수 없어요. 고객지원에 문의해 주세요.'));
          }
          final shared = {
            'ownerName': current['name'],
            'ownerCard': current['card'],
          };
          budget.requireOpen();
          if (taken.exists) {
            tx.update(codeRef, shared);
          } else {
            tx.set(codeRef, {
              'ownerUid': uid,
              ...shared,
              'createdAt': FieldValue.serverTimestamp(),
            });
          }
          if (existing == null) {
            tx.update(myDoc, {'inviteCode': code});
          }
          return code;
        }, timeout: const Duration(seconds: 20));
        _requireUser(uid);
        return issued;
      } on InviteException catch (error) {
        if (error.message != 'collision') rethrow;
      } on FirebaseException {
        _requireUser(uid);
        rethrow;
      }
    }
    throw InviteException(tr('초대코드를 만들지 못했습니다. 잠시 후 다시 시도해 주세요.'));
  }

  /// Returns the current server mirror, never stale invite cards or cache data.
  Future<LinkPerson> redeem(String rawCode, {String? expectedUid}) async {
    final code = normalize(rawCode);
    if (!isValidCode(code)) {
      throw InviteException(tr('초대코드는 6자입니다.'));
    }

    final uid = _uid;
    _requireUser(expectedUid ?? uid);
    return _singleFlight(
        _redeeming, '$uid/$code', uid, (budget) => _redeem(uid, code, budget));
  }

  LinkPerson _owner(Map<String, dynamic>? invite) {
    if (invite == null) {
      throw InviteException(tr('없는 초대코드입니다. 다시 확인해 주세요.'));
    }
    try {
      final uid = invite['ownerUid'];
      final name = invite['ownerName'];
      if (uid is! String ||
          uid.isEmpty ||
          uid.contains('/') ||
          name is! String ||
          name.runes.length > 12) {
        throw const FormatException();
      }
      final card = SajuCard.fromJson(
          Map<String, dynamic>.from(invite['ownerCard'] as Map));
      if (card.name != name) throw const FormatException();
      return LinkPerson(uid: uid, name: name, card: card);
    } catch (_) {
      throw InviteException(
          tr('초대 정보 형식을 확인할 수 없어요. 상대방이 초대 화면을 다시 연 뒤 시도해 주세요.'),
          reason: InviteFailure.profileChanged);
    }
  }

  InviteException _incomplete(String uid, Map<String, dynamic>? link,
      Map<String, dynamic>? connection) {
    final name = link?['name'];
    final stamp = link?['createdAt'] is Timestamp
        ? link!['createdAt']
        : connection?['createdAt'];
    return InviteException(
        tr('연결 정보 일부를 확인할 수 없어요. 연결 정보를 정리한 뒤 새 초대로 다시 연결해 주세요.'),
        reason: InviteFailure.incompleteConnection,
        incompletePeerUid: uid,
        safePeerName: name is String && name.runes.length <= 12 ? name : null,
        expectedCreatedAt: stamp is Timestamp ? stamp : null);
  }

  Future<LinkPerson> _redeem(
      String uid, String code, ConnectionOperationBudget budget) async {
    final mineRef = _db.collection('users').doc(uid);
    final mine = await budget
        .read(() => mineRef.get(const GetOptions(source: Source.server)));
    _requireUser(uid);
    _validateProfile(mine.data());
    final inviteRef = _db.collection('inviteCodes').doc(code);
    final initial = await budget
        .read(() => inviteRef.get(const GetOptions(source: Source.server)));
    _requireUser(uid);
    final owner = _owner(initial.data());
    if (owner.uid == uid) throw InviteException(tr('자신의 초대코드는 쓸 수 없습니다.'));
    final ownRef = mineRef.collection('links').doc(owner.uid);
    final peerRef =
        _db.collection('users').doc(owner.uid).collection('links').doc(uid);
    final connRef = _db.collection('connections').doc(connIdOf(uid, owner.uid));
    var mayCreate = true;
    var createRejected = false;
    var attemptedCreate = false;
    for (var attempt = 0; attempt < 3; attempt++) {
      _requireUser(uid);
      final connections = await budget.read(() => _db
          .collection('connections')
          .where('uids', arrayContains: uid)
          .get(const GetOptions(source: Source.server)));
      _requireUser(uid);
      final matches = connections.docs.where((doc) => doc.id == connRef.id);
      final known = matches.isEmpty ? null : matches.single;
      try {
        budget.requireOpen();
        final result = await _db.runTransaction<LinkPerson?>((tx) async {
          _requireUser(uid);
          final own = await budget.read(() => tx.get(ownRef));
          _requireUser(uid);
          if (known != null) {
            final connection =
                (await budget.read(() => tx.get(known.reference))).data();
            _requireUser(uid);
            if (connection == null) throw _Rediscover();
            final uids = connection['uids'];
            final stamp = connection['createdAt'];
            final person = LinkPerson.fromDoc(own);
            if (uids is! List ||
                uids.length != 2 ||
                !uids.contains(uid) ||
                !uids.contains(owner.uid) ||
                person == null ||
                own.data()?['name'] != person.name ||
                person.name != person.card.name ||
                stamp is! Timestamp ||
                person.createdAt != stamp) {
              throw _incomplete(owner.uid, own.data(), connection);
            }
            // Reading a peer mirror is authorized only while the root exists.
            final peer = await budget.read(() => tx.get(peerRef));
            _requireUser(uid);
            final peerPerson = LinkPerson.fromDoc(peer);
            if (peerPerson == null ||
                peer.data()?['name'] != peerPerson.name ||
                peerPerson.name != peerPerson.card.name ||
                peerPerson.createdAt != stamp) {
              throw _incomplete(owner.uid, own.data(), connection);
            }
            return person;
          }
          if (own.exists) throw _Rediscover();
          if (!mayCreate) {
            throw InviteException(
                tr('연결 결과를 확인할 수 없거나 일부 정보가 남아 있어요. 최신 연결 정보를 확인한 뒤 정리를 확인해 주세요.'),
                reason: createRejected
                    ? InviteFailure.incompleteConnection
                    : InviteFailure.responseUnknown,
                incompletePeerUid: createRejected ? owner.uid : null,
                safePeerName: owner.name);
          }
          final currentInvite = await budget.read(() => tx.get(inviteRef));
          _requireUser(uid);
          final currentOwner = _owner(currentInvite.data());
          if (currentOwner.uid != owner.uid) {
            throw InviteException(tr('초대 정보가 변경됐어요. 코드를 다시 확인해 주세요.'),
                reason: InviteFailure.profileChanged);
          }
          final currentMine = (await budget.read(() => tx.get(mineRef))).data();
          _requireUser(uid);
          _validateProfile(currentMine);
          final uids = [uid, owner.uid]..sort();
          budget.requireOpen();
          attemptedCreate = true;
          tx.set(connRef, {
            'uids': uids,
            'inviteCode': code,
            'createdAt': FieldValue.serverTimestamp()
          });
          tx.set(ownRef, {
            'name': currentOwner.name,
            'card': currentOwner.card.toJson(),
            'createdAt': FieldValue.serverTimestamp()
          });
          tx.set(peerRef, {
            'name': currentMine!['name'],
            'card': currentMine['card'],
            'createdAt': FieldValue.serverTimestamp()
          });
          return null;
        }, timeout: const Duration(seconds: 20));
        _requireUser(uid);
        if (result != null) return result;
        // Read back the committed generation. Never return an invented stamp.
        mayCreate = false;
      } on _Rediscover {
        _requireUser(uid);
        if (known == null) {
          final refreshed = await budget.read(() => _db
              .collection('connections')
              .where('uids', arrayContains: uid)
              .get(const GetOptions(source: Source.server)));
          _requireUser(uid);
          if (!refreshed.docs.any((doc) => doc.id == connRef.id)) {
            final own = await budget.read(
                () => ownRef.get(const GetOptions(source: Source.server)));
            _requireUser(uid);
            throw _incomplete(owner.uid, own.data(), null);
          }
        }
        mayCreate = false;
      } on FirebaseException catch (error) {
        _requireUser(uid);
        if (error.code != 'permission-denied' && error.code != 'aborted') {
          throw InviteException(tr('연결 결과를 확인하지 못했어요. 연결 상태를 다시 확인해 주세요.'),
              reason: InviteFailure.responseUnknown);
        }
        // A competing client may have committed first. Only reconcile reads;
        // never overwrite its mirrors or replay this creation blindly.
        createRejected = createRejected ||
            (attemptedCreate && error.code == 'permission-denied');
        mayCreate = false;
      }
    }
    throw InviteException(tr('연결 정보가 계속 변경되고 있어요. 지도를 새로 확인한 뒤 다시 시도해 주세요.'),
        reason: InviteFailure.responseUnknown);
  }
}
