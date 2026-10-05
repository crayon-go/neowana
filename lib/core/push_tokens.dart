import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import 'firebase_boot.dart';
import 'lang.dart';
import 'notifications.dart';

/// 친구가 내 초대로 연결되면 서버가 보낼 푸시의 기기 토큰. iOS는 APNs 설정 전이라 Android만.
class PushTokens {
  PushTokens._();
  static final instance = PushTokens._();

  String? _uid;
  String? _token;
  StreamSubscription<String>? _refresh;
  StreamSubscription<RemoteMessage>? _foreground;
  Future<void> _pending = Future<void>.value();

  bool get attached => _uid != null;

  bool get _supported =>
      FirebaseBoot.ready &&
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.android;

  Future<void> _enqueue(Future<void> Function() operation) {
    final result = _pending.then((_) => operation());
    _pending = result.catchError((Object _) {});
    return result;
  }

  DocumentReference<Map<String, dynamic>> _doc(String uid) =>
      FirebaseFirestore.instance.collection('pushTokens').doc(uid);

  /// 로그인한 계정에 이 기기 토큰을 붙인다. null이면 구독만 끊는다.
  Future<void> attach(String? uid) => _enqueue(() async {
        if (!_supported || (uid == _uid && _token != null)) return;
        _uid = uid;
        _token = null;
        await _refresh?.cancel();
        _refresh = null;
        if (uid == null) return;
        _foreground ??= FirebaseMessaging.onMessage.listen((message) {
          final n = message.notification;
          if (n == null) return;
          Notifications.instance.showConnection(n.title, n.body).ignore();
        });
        await Notifications.instance.ensureConnectionChannel();
        final token = await FirebaseMessaging.instance.getToken();
        if (token == null || _uid != uid) return;
        await _save(uid, token);
        _token = token;
        _refresh = FirebaseMessaging.instance.onTokenRefresh.listen((next) {
          _enqueue(() async {
            if (_uid != uid) return;
            await _save(uid, next);
            _token = next;
          }).ignore();
        });
      });

  Future<void> _save(String uid, String token) async {
    try {
      await _doc(uid).set({
        'tokens': FieldValue.arrayUnion([token]),
        'updatedAt': FieldValue.serverTimestamp(),
        // 연결 알림 문구의 언어. 한국어는 적지 않는다(이전 규칙·서버와 그대로 맞는다).
        'lang': L.current == AppLang.ko ? FieldValue.delete() : L.current.code,
      }, SetOptions(merge: true));
    } on FirebaseException catch (e) {
      // The list is capped by rules; start over with only this device.
      if (e.code != 'permission-denied') rethrow;
      await _doc(uid).set(
          {'tokens': [token], 'updatedAt': FieldValue.serverTimestamp()});
    }
  }

  /// 로그아웃 직전에 부른다. 로그아웃 뒤에는 이 계정 문서를 쓸 수 없다.
  Future<void> detach() => _enqueue(() async {
        final uid = _uid;
        final token = _token;
        _uid = null;
        _token = null;
        await _refresh?.cancel();
        _refresh = null;
        if (uid == null || token == null) return;
        try {
          await _doc(uid).update({
            'tokens': FieldValue.arrayRemove([token]),
            'updatedAt': FieldValue.serverTimestamp(),
          }).timeout(const Duration(seconds: 5));
        } catch (_) {
          // The server drops tokens that stop working.
        }
        try {
          await FirebaseMessaging.instance.deleteToken();
        } catch (_) {}
      });
}
