/// users/{uid} 문서와 계정 데이터 전체 삭제.
library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../profile.dart';
import '../saju_card.dart';
import 'connection_repo.dart';

class UserRepo {
  UserRepo._();
  static final instance = UserRepo._();

  FirebaseFirestore get _db => FirebaseFirestore.instance;
  String get _uid => FirebaseAuth.instance.currentUser!.uid;

  DocumentReference<Map<String, dynamic>> get _me =>
      _db.collection('users').doc(_uid);

  /// 로그인 직후·프로필 수정 시 호출. 생년월일 원본은 이 문서에만 산다.
  Future<void> upsertProfile(Profile p) => _me.set({
        ...p.toJson(),
        'card': SajuCard.of(p).toJson(),
      }, SetOptions(merge: true));

  /// 계정 삭제 1단계 — Firestore의 내 흔적 전부.
  /// **Auth 계정 삭제(user.delete())보다 먼저** 해야 한다. 계정이 먼저
  /// 사라지면 규칙상 여기 있는 어떤 문서도 지울 수 없게 된다.
  Future<void> deleteAllData() async {
    final me = _uid;
    final refs = <DocumentReference>[];

    // 연결: 원본 + 양쪽 미러. 상대 쪽 미러도 내가 지울 수 있다(규칙 참고).
    final links = await _me.collection('links').get();
    for (final link in links.docs) {
      refs
        ..add(_db.collection('connections').doc(connIdOf(me, link.id)))
        ..add(_db.collection('users').doc(link.id).collection('links').doc(me))
        ..add(link.reference);
    }

    final contacts = await _me.collection('contacts').get();
    refs.addAll(contacts.docs.map((d) => d.reference));

    final code = (await _me.get()).data()?['inviteCode'] as String?;
    if (code != null) refs.add(_db.collection('inviteCodes').doc(code));

    refs.add(_me);

    // 배치 상한(500)을 피해 나눠 지운다.
    for (var i = 0; i < refs.length; i += 400) {
      final batch = _db.batch();
      for (final ref in refs.skip(i).take(400)) {
        batch.delete(ref);
      }
      await batch.commit();
    }
  }
}
