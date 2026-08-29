import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import '../firebase_options.dart';

/// Firebase 초기화. **실패해도 앱은 떠야 한다** — 운세·타로·사주·기록은
/// 전부 로컬이고, 서버가 필요한 것은 인연 지도뿐이다. 그래서 여기서 예외를
/// 삼키고 [ready] 플래그만 남긴다. 인연 탭은 이 플래그를 보고
/// "지금은 연결할 수 없어요" 상태를 그린다.
class FirebaseBoot {
  FirebaseBoot._();

  /// 초기화 성공 여부. false인 채로도 앱의 나머지는 전부 정상이다.
  static bool ready = false;

  static Future<void> init() async {
    try {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
      // 오프라인에서도 마지막으로 본 인연 지도를 그릴 수 있도록 로컬 캐시를
      // 명시적으로 켠다(모바일 기본값이지만 의존하지 않는다).
      FirebaseFirestore.instance.settings = const Settings(
        persistenceEnabled: true,
      );
      ready = true;
    } catch (e) {
      // flutterfire configure 전(자리표시자) 또는 구성 파일 손상.
      debugPrint('[너와 나의 운세] Firebase 초기화 실패 — 로컬 기능만 동작: $e');
      ready = false;
    }
  }
}
