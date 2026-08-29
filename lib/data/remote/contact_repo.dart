/// 수동 연락처 — 아직 가입하지 않은 지인.
///
/// 남의 생년월일을 그 사람 동의 없이 들고 있는 민감한 데이터라
/// **본인 계정 아래(users/{uid}/contacts)에만 저장하고 누구에게도
/// 보여주지 않는다**(친구 지도에도 안 나간다). 법적 고지는
/// legal_text.dart의 수동 연락처 조항 참고.
library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../profile.dart';

class ManualContact {
  const ManualContact({required this.id, required this.profile});

  final String id;
  final Profile profile;

  static ManualContact? fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data();
    if (data == null) return null;
    try {
      return ManualContact(id: doc.id, profile: Profile.fromJson(data));
    } catch (_) {
      return null;
    }
  }
}

class ContactRepo {
  ContactRepo._();
  static final instance = ContactRepo._();

  CollectionReference<Map<String, dynamic>> get _col => FirebaseFirestore
      .instance
      .collection('users')
      .doc(FirebaseAuth.instance.currentUser!.uid)
      .collection('contacts');

  Stream<List<ManualContact>> watch() => _col.snapshots().map((snap) =>
      snap.docs.map(ManualContact.fromDoc).whereType<ManualContact>().toList());

  Future<void> add(Profile p) => _col.add(p.toJson());

  Future<void> update(String id, Profile p) => _col.doc(id).set(p.toJson());

  Future<void> remove(String id) => _col.doc(id).delete();
}
