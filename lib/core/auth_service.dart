import 'dart:convert';
import 'dart:math' as math;

import 'package:crypto/crypto.dart' as crypto;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

/// 로그인. 인연 지도에서만 필요하므로 앱 시작이 아니라 인연 탭 진입 시
/// 처음 쓰인다. 익명 인증을 쓰지 않는 이유: 서버에 뭔가를 쓰기 전에는
/// 계정이 필요 없고, 쓰기 시작한 뒤에는 재설치해도 연결을 되찾을 수 있는
/// 실계정이어야 하기 때문이다.
class AuthService {
  AuthService._();
  static final instance = AuthService._();

  /// Android에서 Google 로그인이 idToken을 받으려면 Firebase 콘솔의
  /// **웹** 클라이언트 ID가 필요하다(Android 클라이언트 ID가 아니다).
  /// Firebase 콘솔 → 인증 → Google → 웹 SDK 구성에서 복사해 넣는다.
  /// 비워 두면 iOS(plist 구성)에서만 동작한다.
  static const googleServerClientId =
      '823986284991-9gtiesse69ummu7jdfa5jcnqiu7p3tgj.apps.googleusercontent.com';

  /// 카카오 OIDC 버튼 노출 여부. Firebase Identity Platform 업그레이드와
  /// 카카오 개발자 콘솔 설정(RELEASE.md)이 끝나기 전에는 켜면 안 된다.
  static const kakaoEnabled = false;

  FirebaseAuth get _auth => FirebaseAuth.instance;

  Stream<User?> get authState => _auth.authStateChanges();
  User? get user => _auth.currentUser;
  bool get signedIn => user != null;

  bool _googleReady = false;

  Future<UserCredential> signInWithGoogle() async {
    final google = GoogleSignIn.instance;
    if (!_googleReady) {
      await google.initialize(
        serverClientId:
            googleServerClientId.isEmpty ? null : googleServerClientId,
      );
      _googleReady = true;
    }
    final account = await google.authenticate();
    final credential = GoogleAuthProvider.credential(
      idToken: account.authentication.idToken,
    );
    return _auth.signInWithCredential(credential);
  }

  Future<UserCredential> signInWithApple() async {
    // nonce는 재전송 공격 방지용 — Apple에는 해시를, Firebase에는 원문을 준다.
    final rawNonce = _randomNonce();
    final apple = await SignInWithApple.getAppleIDCredential(
      scopes: [
        AppleIDAuthorizationScopes.email,
        AppleIDAuthorizationScopes.fullName,
      ],
      nonce: crypto.sha256.convert(utf8.encode(rawNonce)).toString(),
    );
    final credential = OAuthProvider('apple.com').credential(
      idToken: apple.identityToken,
      rawNonce: rawNonce,
    );
    return _auth.signInWithCredential(credential);
  }

  /// 카카오 로그인 — SDK 없이 Firebase의 OIDC 공급자로 브라우저 플로우를 탄다.
  Future<UserCredential> signInWithKakao() =>
      _auth.signInWithProvider(OAuthProvider('oidc.kakao'));

  Future<UserCredential> signInWithEmail(String email, String password) =>
      _auth.signInWithEmailAndPassword(email: email, password: password);

  Future<UserCredential> registerWithEmail(String email, String password) =>
      _auth.createUserWithEmailAndPassword(email: email, password: password);

  Future<void> sendPasswordReset(String email) =>
      _auth.sendPasswordResetEmail(email: email);

  Future<void> signOut() => _auth.signOut();

  /// Firebase 계정 자체를 지운다. **호출 전에 Firestore 데이터부터 지울 것**
  /// (UserRepo.deleteAllData) — 계정이 먼저 사라지면 규칙상 아무것도 못 지운다.
  /// 로그인한 지 오래됐으면 requires-recent-login이 나는데, 그때는
  /// 재로그인 후 다시 시도하게 안내한다.
  Future<void> deleteAccount() async {
    await user?.delete();
  }

  String _randomNonce() {
    const chars =
        'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
    final random = math.Random.secure();
    return List.generate(32, (_) => chars[random.nextInt(chars.length)])
        .join();
  }
}
