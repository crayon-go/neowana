/// 연결(links) 읽기·끊기·프로필 전파.
///
/// 지도는 connections가 아니라 users/{uid}/links 미러에서 읽는다.
/// 이유는 firestore.rules 머리말 참고 — 리스트 쿼리 권한은 경로 기반이어야
/// 증명 가능하고, 그래야 "친구의 친구 지도(1-depth)"가 규칙만으로 성립한다.
library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../profile.dart';
import '../saju_card.dart';

/// 연결 문서 id. **firestore.rules의 connId()와 반드시 같아야 한다.**
String connIdOf(String a, String b) => a.compareTo(b) < 0 ? '${a}_$b' : '${b}_$a';

/// 누군가의 연결 목록에 실린 한 사람. 사주 카드만 있고 생년월일은 없다.
class LinkPerson {
  const LinkPerson({required this.uid, required this.name, required this.card});

  final String uid;
  final String name;
  final SajuCard card;

  /// 이름은 온보딩에서 선택 입력이라 빈 값이 실제로 온다.
  String get displayName => name.trim().isEmpty ? '이름 미설정' : name;

  static LinkPerson? fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data();
    if (data == null) return null;
    try {
      return LinkPerson(
        uid: doc.id,
        name: data['name'] as String? ?? '',
        card: SajuCard.fromJson(
          Map<String, dynamic>.from(data['card'] as Map),
        ),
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
  String get _uid => FirebaseAuth.instance.currentUser!.uid;

  CollectionReference<Map<String, dynamic>> _links(String uid) =>
      _db.collection('users').doc(uid).collection('links');

  /// [uid]의 연결 목록. 본인이거나 uid와 연결된 사람만 규칙을 통과한다.
  /// 오프라인이면 Firestore 캐시가 마지막 스냅샷을 내준다.
  Stream<List<LinkPerson>> watchLinks(String uid) =>
      _links(uid).snapshots().map((snap) =>
          snap.docs.map(LinkPerson.fromDoc).whereType<LinkPerson>().toList());

  Future<List<LinkPerson>> fetchLinks(String uid) async {
    final snap = await _links(uid).get();
    return snap.docs.map(LinkPerson.fromDoc).whereType<LinkPerson>().toList();
  }

  /// 연결 끊기. 원본과 양쪽 미러를 한 배치로 지운다.
  Future<void> disconnect(String otherUid) {
    final me = _uid;
    final batch = _db.batch()
      ..delete(_db.collection('connections').doc(connIdOf(me, otherUid)))
      ..delete(_links(me).doc(otherUid))
      ..delete(_links(otherUid).doc(me));
    return batch.commit();
  }

  /// 프로필이 바뀌면 내 카드가 실린 모든 곳 — 친구들의 links와 내
  /// 초대장(inviteCodes) — 에 전파한다. 초대장을 빼먹으면 옛 이름이
  /// 박제된 초대장으로 새 연결이 만들어진다(실기기 테스트에서 발견).
  /// 규칙이 두 필드 외 변경을 막으므로 update를 쓴다.
  Future<void> syncMyCard(Profile me) async {
    final myUid = _uid;
    final card = SajuCard.of(me).toJson();

    final code = (await _db.collection('users').doc(myUid).get())
        .data()?['inviteCode'] as String?;
    if (code != null) {
      try {
        await _db.collection('inviteCodes').doc(code).update({
          'ownerName': me.name,
          'ownerCard': card,
        });
      } catch (_) {
        // 초대장 갱신 실패가 links 전파를 막으면 안 된다.
      }
    }

    final friends = await fetchLinks(myUid);
    for (final friend in friends) {
      try {
        await _links(friend.uid).doc(myUid).update({
          'name': me.name,
          'card': card,
        });
      } catch (_) {
        // 한 명 실패(끊김 직후 등)해도 나머지 전파는 계속한다.
      }
    }
  }
}
