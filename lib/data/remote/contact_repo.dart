/// 수동 연락처 — 아직 가입하지 않은 지인.
///
/// 남의 생년월일을 그 사람 동의 없이 들고 있는 민감한 데이터라
/// **본인 계정 아래(users/{uid}/contacts)에만 저장하고 누구에게도
/// 보여주지 않는다**(친구 지도에도 안 나간다). 법적 고지는
/// legal_text.dart의 수동 연락처 조항 참고.
library;

import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';

import '../../core/auth_service.dart';
import '../../core/contact_outbox.dart';
import '../../core/lang.dart';

export '../../core/contact_outbox.dart';

import '../profile.dart';
import 'people_snapshot.dart';

class ManualContact {
  const ManualContact(
      {required this.id, required this.profile, this.version = 0, this.raw});

  final String id;
  final Profile profile;
  final int version;

  /// Exact selected source fields are required for unversioned legacy CAS.
  /// The reader must provide the original data, not Profile.toJson() defaults.
  final Map<String, dynamic>? raw;

  static ManualContact? fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data();
    if (data == null) return null;
    final version = data.containsKey('contactVersion') ? data['contactVersion'] : 0;
    if (version is! int || version < 0) return null;
    try {
      return ManualContact(
          id: doc.id,
          profile: Profile.fromJson(data),
          version: version,
          raw: Map<String, dynamic>.unmodifiable(data));
    } catch (_) {
      return null;
    }
  }
}

enum ContactWriteStatus { applied, alreadyApplied, superseded, conflict }

class ContactWriteResult {
  const ContactWriteResult(this.status, {this.existingData});
  final ContactWriteStatus status;
  /// Observed server source (or resolved fence), not a post-save UI baseline.
  /// Refresh the contact reader before starting another edit.
  final Map<String, dynamic>? existingData;
}

class ContactConflictException implements Exception {
  const ContactConflictException(this.op, this.existingData);
  final ContactOp op;
  final Map<String, dynamic>? existingData;
  @override
  String toString() => tr('지인 정보가 변경되었거나 안전하게 복구할 수 없어요. 서버 내용과 이전 저장 결과를 먼저 확인해 주세요.');
}

class ContactUnconfirmedException implements Exception {
  const ContactUnconfirmedException(this.op, this.cause);
  final ContactOp op;
  final Object cause;
  @override
  String toString() => tr('저장 결과가 아직 확인되지 않았어요. 취소된 것은 아니니 같은 요청으로 다시 확인해 주세요.');
}

class ContactRepo {
  ContactRepo._();
  static final instance = ContactRepo._();
  static const serverWait = Duration(seconds: 12);
  static const transactionLimit = Duration(seconds: 20);
  // Never remove a native future merely because a UI waiter timed out.
  final _inFlight = <String, Future<ContactWriteResult>>{};

  Future<ContactOutbox> pendingFor(String uid) => ContactOutbox.open(uid);

  /// Allocate once when opening a NEW contact UI. This performs no server write.
  String allocateCreateId(String expectedUid) => _col(expectedUid).doc().id;

  CollectionReference<Map<String, dynamic>> _col([String? expectedUid]) {
    final uid = expectedUid ?? AuthService.instance.user?.uid;
    if (uid == null) throw StateError(tr('로그인이 필요해요.'));
    AuthService.instance.requireUser(uid);
    return FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('contacts');
  }

  Stream<PeopleSnapshot<ManualContact>> watch() => _col()
      .snapshots(includeMetadataChanges: true)
      .map(PeopleSnapshot.fromContacts);

  Future<PeopleSnapshot<ManualContact>> fetch(String expectedUid) async =>
      PeopleSnapshot.fromContacts(await _col(expectedUid).get());

  Future<ContactWriteResult> add(Profile p,
      {required String creationId, required String expectedUid}) async {
    if (!p.isValid) throw FormatException(p.validationError!);
    final col = _col(expectedUid);
    return _putAndSend(ContactOp(
        uid: expectedUid,
        id: col.doc().id,
        contactId: creationId,
        kind: ContactOpKind.create,
        profile: p.toJson()));
  }

  Future<void> importPartners(List<Profile> partners,
      {required String expectedUid}) async {
    final profiles = List<Profile>.of(partners);
    for (final p in profiles) {
      if (!p.isValid) throw FormatException(p.validationError!);
    }
    final col = _col(expectedUid);
    String importId(Profile p) =>
        'import_${sha256.convert(utf8.encode(jsonEncode([
              p.name.trim(),
              p.birth.dateKey,
              p.lunar,
              p.leapMonth,
            ])))}';

    for (final p in profiles) {
      AuthService.instance.requireUser(expectedUid);
      final doc = col.doc(importId(p));
      await FirebaseFirestore.instance.runTransaction((tx) async {
        AuthService.instance.requireUser(expectedUid);
        final existing = await tx.get(doc);
        AuthService.instance.requireUser(expectedUid);
        // A retry must preserve edits made after an earlier successful import.
        if (!existing.exists) tx.set(doc, p.toJson());
      }, timeout: transactionLimit).timeout(serverWait);
      AuthService.instance.requireUser(expectedUid);
    }
  }

  Future<ContactWriteResult> update(String id, Profile p,
      {required ManualContact expectedBase,
      required String expectedUid}) async {
    if (!p.isValid) throw FormatException(p.validationError!);
    return _change(id, ContactOpKind.update, expectedBase, expectedUid, p);
  }

  Future<ContactWriteResult> remove(String id,
          {required ManualContact expectedBase, required String expectedUid}) =>
      _change(id, ContactOpKind.delete, expectedBase, expectedUid, null);

  /// Explicit repair of unreadable profile data. Never creates a missing contact.
  /// expectedRaw must be the full source, including recovery for preflight.
  /// Journal only selected JSON-safe fields; recovery comes from the tx snapshot.
  Future<ContactWriteResult> repair(String id, Profile p,
      {required Map<String, dynamic> expectedRaw,
      required int expectedVersion,
      required String expectedUid}) async {
    if (!p.isValid) throw FormatException(p.validationError!);
    if (!contactRecoveryCanAppend(expectedRaw)) {
      throw ContactLocalException(
          tr('원본 복구 기록을 안전하게 추가할 수 없어 복구를 시작하지 않았어요. 고객지원에 문의해 주세요.'));
    }
    return _changeRaw(id, ContactOpKind.repair, expectedRaw, expectedVersion,
        expectedUid, p);
  }

  Future<ContactWriteResult> removeUnreadable(String id,
          {required Map<String, dynamic> expectedRaw,
          required int expectedVersion,
          required String expectedUid}) =>
      _changeRaw(id, ContactOpKind.delete, expectedRaw, expectedVersion,
          expectedUid, null);

  Future<ContactWriteResult> _change(String id, ContactOpKind kind,
      ManualContact base, String uid, Profile? p) {
    if (base.id != id ||
        base.version < 0 ||
        (base.version == 0 && base.raw == null)) {
      throw ArgumentError(
          'The original contact snapshot is required; refresh before saving.');
    }
    return _changeRaw(
        id, kind, base.raw ?? base.profile.toJson(), base.version, uid, p);
  }

  Future<ContactWriteResult> _changeRaw(String id, ContactOpKind kind,
      Map<String, dynamic> raw, int version, String uid, Profile? p) {
    final col = _col(uid);
    return _putAndSend(ContactOp(
        uid: uid,
        id: col.doc().id,
        contactId: id,
        kind: kind,
        profile: p?.toJson(),
        expectedVersion: version,
        expectedRaw: contactSource(raw)));
  }

  Future<ContactWriteResult> _putAndSend(ContactOp candidate) async {
    final box = await pendingFor(candidate.uid);
    AuthService.instance.requireUser(candidate.uid);
    final op = await box.put(candidate); // Durable BEFORE any native dispatch.
    return retryPending(op, expectedUid: candidate.uid);
  }

  String _flightKey(ContactOp op) => '${Uri.encodeComponent(op.uid)}::${op.id}';

  /// Retries the exact journal payload/base. Never auto-call on login.
  Future<ContactWriteResult> retryPending(ContactOp op,
      {required String expectedUid}) async {
    _col(expectedUid);
    if (op.uid != expectedUid) throw ArgumentError('Contact account mismatch');
    final box = await pendingFor(expectedUid);
    if (box.corruption != null) {
      throw ContactLocalException(tr('저장 대기 기록이 손상되어 원본을 보존했어요.'), box.corruption);
    }
    if (!box.pending.any((e) => e.id == op.id && e.sameInput(op))) {
      throw ArgumentError('Operation is not in the durable contact outbox');
    }
    AuthService.instance.requireUser(expectedUid);
    final key = _flightKey(op);
    final native = _inFlight.putIfAbsent(key, () {
      final future = _execute(op).then((result) async {
        if (result.status != ContactWriteStatus.conflict) {
          await box.acknowledge(op);
        }
        return result;
      });
      // Attach an error handler even if every bounded UI waiter has gone away.
      future.then<void>((_) {
        _inFlight.remove(key);
      }, onError: (Object _, StackTrace __) {
        _inFlight.remove(key);
      });
      return future;
    });
    ContactWriteResult result;
    try {
      result = await native.timeout(serverWait);
    } catch (error) {
      // Includes unknown errors and local acknowledgement failure after commit.
      // The immutable job survives; a retry checks the receipt, never overwrites.
      AuthService.instance.requireUser(expectedUid);
      throw ContactUnconfirmedException(op, error);
    }
    AuthService.instance.requireUser(expectedUid);
    if (result.status == ContactWriteStatus.conflict) {
      throw ContactConflictException(op, result.existingData);
    }
    return result;
  }

  /// Explicit keep-server: prove the old CAS cannot apply, or advance its version
  /// without changing any source/recovery fields. Never cancel an in-flight op.
  Future<ContactWriteResult> resolveConflict(ContactOp op,
      {required String expectedUid}) async {
    _col(expectedUid);
    if (op.uid != expectedUid) throw ArgumentError('Contact account mismatch');
    final box = await pendingFor(expectedUid);
    if (!box.pending.any((e) => e.id == op.id && e.sameInput(op))) {
      throw ArgumentError('Operation is not in the durable contact outbox');
    }
    if (_inFlight.containsKey(_flightKey(op))) {
      throw ContactUnconfirmedException(
          op, StateError('Native operation is still running'));
    }
    // Use the same single-flight slot: retry and resolution cannot race.
    final key = _flightKey(op);
    final future = _execute(op, resolveOnly: true).then((result) async {
      final data = result.existingData;
      final moved = data?['contactVersion'];
      final terminal = result.status == ContactWriteStatus.superseded ||
          result.status == ContactWriteStatus.alreadyApplied ||
          (result.status == ContactWriteStatus.conflict &&
              data != null &&
              (op.kind == ContactOpKind.create ||
                  (moved is int && moved > op.expectedVersion!)));
      if (terminal) await box.acknowledge(op);
      return (result, terminal);
    });
    final tracked = future.then((value) => value.$1);
    _inFlight[key] = tracked;
    tracked.then<void>((_) {
      _inFlight.remove(key);
    }, onError: (Object _, StackTrace __) {
      _inFlight.remove(key);
    });
    try {
      final (result, terminal) = await future.timeout(serverWait);
      AuthService.instance.requireUser(expectedUid);
      if (!terminal) throw ContactConflictException(op, result.existingData);
      return result;
    } catch (error) {
      AuthService.instance.requireUser(expectedUid);
      if (error is ContactConflictException) rethrow;
      throw ContactUnconfirmedException(op, error);
    }
  }

  Future<ContactWriteResult> _execute(ContactOp op,
      {bool resolveOnly = false}) {
    final col = _col(op.uid);
    final doc = col.doc(op.contactId);
    final resolutionId = resolveOnly ? col.doc().id : null;
    return FirebaseFirestore.instance.runTransaction((tx) async {
      AuthService.instance.requireUser(op.uid);
      final snap = await tx.get(doc);
      AuthService.instance.requireUser(op.uid);
      final data = snap.data();
      ContactWriteResult result(ContactWriteStatus status) =>
          ContactWriteResult(status,
              existingData: data == null ? null : Map.unmodifiable(data));
      final version = data != null && data.containsKey('contactVersion')
          ? data['contactVersion']
          : 0;
      if (version is! int ||
          version < 0 ||
          (data != null &&
              data['creationId'] != null &&
              data['creationId'] != op.contactId) ||
          (data != null &&
              data.containsKey('contactDeleted') &&
              data['contactDeleted'] is! bool)) {
        return result(ContactWriteStatus.conflict);
      }
      if (data?['contactDeleted'] == true) {
        return result(data?['mutationId'] == op.id
            ? ContactWriteStatus.alreadyApplied
            : ContactWriteStatus.superseded);
      }
      final samePayload = op.profile != null &&
          data != null &&
          sameContactData(contactSource(data), op.profile);
      if (op.kind == ContactOpKind.create) {
        if (data != null) {
          return result((data['mutationId'] == op.id ||
                      data['creationId'] == op.contactId) &&
                  version == 1 &&
                  samePayload
              ? ContactWriteStatus.alreadyApplied
              : ContactWriteStatus.conflict);
        }
        if (resolveOnly) return result(ContactWriteStatus.conflict);
        tx.set(doc, {
          ...op.profile!,
          'contactVersion': 1,
          'mutationId': op.id,
          'creationId': op.contactId,
          'contactDeleted': false
        });
        return result(ContactWriteStatus.applied);
      }
      if (data != null && data['mutationId'] == op.id) {
        if (version == op.expectedVersion! + 1 && samePayload) {
          return result(ContactWriteStatus.alreadyApplied);
        }
        if (!resolveOnly) return result(ContactWriteStatus.conflict);
      }
      if (resolveOnly) {
        if (data != null && version == op.expectedVersion) {
          // Even an unchanged or malformed source can be kept. Fencing its
          // version prevents every older fixed-CAS op from applying later.
          final fence = {
            'contactVersion': version + 1,
            'mutationId': resolutionId,
            'creationId': data['creationId'],
            'contactDeleted': false
          };
          tx.update(doc, fence);
          return ContactWriteResult(ContactWriteStatus.conflict,
              existingData: Map.unmodifiable({...data, ...fence}));
        }
        // Missing data is not proof that a still-unknown request was cancelled.
        return result(ContactWriteStatus.conflict);
      }
      if (data == null && op.kind != ContactOpKind.delete) {
        return result(ContactWriteStatus.superseded);
      }
      if (data != null &&
          (version != op.expectedVersion ||
              ((version == 0 || op.kind == ContactOpKind.repair) &&
                  !sameContactData(contactSource(data), op.expectedRaw)))) {
        return result(ContactWriteStatus.conflict);
      }
      if (op.kind == ContactOpKind.repair) {
        if (!contactRecoveryCanAppend(data!)) {
          return result(ContactWriteStatus.conflict);
        }
        final original = Map<String, dynamic>.of(data)..remove('contactRecovery');
        final recovery =
            List<Object?>.of(data['contactRecovery'] as List? ?? const []);
        if (!recovery.any((entry) => sameContactData(entry, original))) {
          recovery.add(original);
        }
        // Replace poisoned top-level fields, retaining the actual server source
        // (including SDK values) in flat, append-only recovery snapshots.
        tx.set(doc, {
          ...op.profile!,
          'contactVersion': version + 1,
          'mutationId': op.id,
          'creationId': data['creationId'],
          'contactDeleted': false,
          'contactRecovery': recovery
        });
        return result(ContactWriteStatus.applied);
      }
      if (op.kind == ContactOpKind.delete) {
        // Replace, not merge: erase ALL personal/unknown backup fields.
        tx.set(doc, {
          'contactVersion': version + 1,
          'mutationId': op.id,
          'creationId': data?['creationId'],
          'contactDeleted': true,
          'deletedAt': FieldValue.serverTimestamp()
        });
      } else {
        tx.update(doc, {
          ...op.profile!,
          'contactVersion': version + 1,
          'mutationId': op.id,
          'creationId': data?['creationId'],
          'contactDeleted': false
        });
      }
      return result(ContactWriteStatus.applied);
    }, timeout: transactionLimit);
  }
}
