/// users/{uid} 프로필 저장과 서버 계정 삭제 접수.
library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../core/auth_service.dart';
import '../profile.dart';
import '../saju_card.dart';
import 'profile_remote.dart';

export 'profile_remote.dart';

class UserRepo {
  UserRepo({
    FirebaseFirestore? db,
    this._auth,
    this.fetchTimeout = const Duration(seconds: 12),
  }) : _firestore = db;
  static final instance = UserRepo();

  final FirebaseFirestore? _firestore;
  final FirebaseAuth? _auth;
  final Duration fetchTimeout;
  FirebaseFirestore get _db => _firestore ?? FirebaseFirestore.instance;

  void _requireUser(String uid) {
    if ((_auth ?? FirebaseAuth.instance).currentUser?.uid != uid) {
      throw FirebaseAuthException(code: 'account-changed');
    }
  }

  Future<RemoteProfile> fetchProfile(String expectedUid) async {
    _requireUser(expectedUid);
    final doc = await _db
        .collection('users')
        .doc(expectedUid)
        .get(
          const GetOptions(source: Source.server),
        )
        .timeout(fetchTimeout, onTimeout: () {
      throw FirebaseException(
          plugin: 'cloud_firestore', code: 'deadline-exceeded');
    });
    _requireUser(expectedUid);
    return RemoteProfile.fromData(doc.data());
  }

  /// [allowCreate] is only for an explicitly confirmed missing first profile.
  /// A transaction deadline does not prove rollback; reconcile by server read.
  Future<RemoteProfile> saveProfile(
    Profile p, {
    required String expectedUid,
    required int expectedRevision,
    Map<String, dynamic>? expectedRaw,
    bool allowCreate = false,
  }) async {
    _requireUser(expectedUid);
    final error = p.validationError;
    if (error != null) throw FormatException(error);
    if (expectedRevision < 0) throw ArgumentError('Invalid profile revision');
    final expectedFingerprint =
        expectedRaw == null ? null : RemoteProfile.fingerprint(expectedRaw);
    final card = SajuCard.of(p).toJson();
    final ref = _db.collection('users').doc(expectedUid);
    final result = await _db.runTransaction((tx) async {
      _requireUser(expectedUid);
      final doc = await tx.get(ref);
      _requireUser(expectedUid);
      final current = RemoteProfile.fromData(doc.data());
      if (current.revision != expectedRevision ||
          (!current.exists && !allowCreate) ||
          (current.exists && allowCreate)) {
        throw ProfileConflictException(current);
      }
      final currentFingerprint = RemoteProfile.fingerprint(current.raw);
      if (current.exists && !doc.data()!.containsKey('profileRevision')) {
        if (expectedFingerprint == null ||
            currentFingerprint != expectedFingerprint) {
          throw ProfileConflictException(current);
        }
      }
      if (expectedRevision > 0 &&
          current.matches(p) &&
          !current.cardNeedsRepair) {
        return current;
      }
      final revision = expectedRevision + 1;
      final data = {
        ...p.toJson(),
        'card': card,
        'profileRevision': revision,
        'profileUpdatedAt': FieldValue.serverTimestamp(),
      };
      final oldCard = doc.data()?['card'];
      if (oldCard is Map && oldCard.keys.any((key) => !card.containsKey(key))) {
        // set(merge:true) retains unknown nested keys; update replaces card.
        tx.update(ref, data);
      } else {
        tx.set(ref, data, SetOptions(merge: true));
      }
      return RemoteProfile.fromData({
        ...p.toJson(),
        'card': card,
        'profileRevision': revision,
      });
    }, timeout: const Duration(seconds: 20));
    _requireUser(expectedUid);
    return result;
  }

  /// 실제 재인증/토큰 갱신 후 호출. 완료가 아닌 접수만 확인한다.
  /// 실패·타임아웃에도 클라이언트 직접 삭제로 우회하지 않는다.
  Future<void> requestAccountDeletion({required String expectedUid}) async {
    AuthService.instance.requireUser(expectedUid);
    try {
      final result =
          await FirebaseFunctions.instanceFor(region: 'asia-northeast3')
              .httpsCallable(
        'requestAccountDeletion',
        options: HttpsCallableOptions(timeout: const Duration(seconds: 30)),
      )
              // Native SDK의 토큰 선택이 늦어져도 서버가 시작 UID와 비교한다.
              .call<Object?>(<String, dynamic>{'expectedUid': expectedUid});
      AuthService.instance.requireUser(expectedUid);
      final data = result.data;
      if (data is! Map || data['accepted'] != true) {
        throw FirebaseFunctionsException(
          code: 'unknown',
          message: 'Deletion acceptance not confirmed',
        );
      }
    } catch (error) {
      // 서버의 확정 거부를 로컬 계정 변경(접수 여부 불명)으로 덮지 않는다.
      if (error is! FirebaseFunctionsException ||
          error.code != 'permission-denied') {
        AuthService.instance.requireUser(expectedUid);
      }
      rethrow;
    }
  }
}
