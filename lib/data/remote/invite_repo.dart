/// 초대코드 발급과 수령.
///
/// Cloud Functions 없이 클라이언트 + 보안 규칙만으로 성립한다:
/// 연결 문서 생성 규칙이 "코드 주인이 상대방일 것"을 서버에서 검증하므로
/// 코드를 모르는 사람은 아무하고도 연결을 위조할 수 없다.
library;

import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../profile.dart';
import '../saju_card.dart';
import 'connection_repo.dart';

/// 사용자에게 그대로 보여줄 수 있는 실패 사유.
class InviteException implements Exception {
  const InviteException(this.message);
  final String message;

  @override
  String toString() => message;
}

class InviteRepo {
  InviteRepo._();
  static final instance = InviteRepo._();

  FirebaseFirestore get _db => FirebaseFirestore.instance;
  String get _uid => FirebaseAuth.instance.currentUser!.uid;

  /// I·O·0·1 제외 32자 — 눈으로 옮겨 적다 틀리는 글자를 뺐다.
  static const _alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  static const codeLength = 6;

  static String normalize(String raw) =>
      raw.trim().toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

  /// 내 초대코드. 없으면 만들어서 돌려준다. 코드는 재사용 가능한 개인
  /// 코드라 한 번 만들면 바뀌지 않는다.
  Future<String> ensureMyCode(Profile me) async {
    final myDoc = _db.collection('users').doc(_uid);
    final existing = (await myDoc.get()).data()?['inviteCode'] as String?;
    if (existing != null) return existing;

    final random = math.Random.secure();
    // 32^6 ≈ 10억 조합이라 충돌은 사실상 없지만, 있어도 다시 뽑으면 그만이다.
    for (var attempt = 0; attempt < 10; attempt++) {
      final code = List.generate(
        codeLength,
        (_) => _alphabet[random.nextInt(_alphabet.length)],
      ).join();
      final codeRef = _db.collection('inviteCodes').doc(code);
      try {
        await _db.runTransaction((tx) async {
          final taken = await tx.get(codeRef);
          if (taken.exists) throw const InviteException('collision');
          tx.set(codeRef, {
            'ownerUid': _uid,
            'ownerName': me.name,
            'ownerCard': SajuCard.of(me).toJson(),
            'createdAt': FieldValue.serverTimestamp(),
          });
          tx.set(myDoc, {'inviteCode': code}, SetOptions(merge: true));
        });
        return code;
      } on InviteException {
        continue; // 충돌 — 새 코드로 재시도
      }
    }
    throw const InviteException('초대코드를 만들지 못했습니다. 잠시 후 다시 시도해 주세요.');
  }

  /// 코드를 수령해 연결을 만든다. 성립하면 상대(코드 주인)를 돌려준다.
  Future<LinkPerson> redeem(String rawCode, Profile me) async {
    final code = normalize(rawCode);
    if (code.length != codeLength) {
      throw const InviteException('초대코드는 6자입니다.');
    }

    final inviteSnap = await _db.collection('inviteCodes').doc(code).get();
    final invite = inviteSnap.data();
    if (invite == null) {
      throw const InviteException('없는 초대코드입니다. 다시 확인해 주세요.');
    }

    final ownerUid = invite['ownerUid'] as String;
    if (ownerUid == _uid) {
      throw const InviteException('자신의 초대코드는 쓸 수 없습니다.');
    }

    // 중복 연결 확인은 connections가 아니라 내 links 미러로 한다.
    // connections의 get 규칙은 문서 데이터(uids)를 봐야 하는데, 문서가
    // 없으면 평가 자체가 실패해 PERMISSION_DENIED가 난다. 내 서브컬렉션은
    // 항상 읽을 수 있고, 미러는 연결과 한 배치로 생기고 지워지므로 동치다.
    final myLink =
        _db.collection('users').doc(_uid).collection('links').doc(ownerUid);
    if ((await myLink.get()).exists) {
      throw InviteException('${invite['ownerName']}님과는 이미 연결되어 있습니다.');
    }
    final connRef = _db.collection('connections').doc(connIdOf(_uid, ownerUid));

    final owner = LinkPerson(
      uid: ownerUid,
      name: invite['ownerName'] as String? ?? '',
      card: SajuCard.fromJson(
        Map<String, dynamic>.from(invite['ownerCard'] as Map),
      ),
    );

    final uids = [_uid, ownerUid]..sort();
    final batch = _db.batch()
      ..set(connRef, {
        'uids': uids,
        'inviteCode': code,
        'createdAt': FieldValue.serverTimestamp(),
      })
      // 양쪽 지도 미러. 규칙이 connections 문서와 같은 배치일 때만 허용한다.
      ..set(
        _db.collection('users').doc(_uid).collection('links').doc(ownerUid),
        {
          'name': owner.name,
          'card': owner.card.toJson(),
          'createdAt': FieldValue.serverTimestamp(),
        },
      )
      ..set(
        _db.collection('users').doc(ownerUid).collection('links').doc(_uid),
        {
          'name': me.name,
          'card': SajuCard.of(me).toJson(),
          'createdAt': FieldValue.serverTimestamp(),
        },
      );
    await batch.commit();
    return owner;
  }
}
