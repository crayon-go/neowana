// 자리표시자. `flutterfire configure`를 실행하면 실제 프로젝트 값으로
// 덮어써진다. 그 전까지 Firebase 초기화는 실패하고, 앱은 로컬 기능만으로
// 동작한다(lib/core/firebase_boot.dart가 실패를 흡수한다).
//
// 실제 값 생성 절차는 RELEASE.md의 Firebase 단계를 볼 것.
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform => throw UnsupportedError(
        'firebase_options.dart가 아직 자리표시자입니다. '
        'flutterfire configure를 실행해 실제 값으로 교체하세요.',
      );
}
