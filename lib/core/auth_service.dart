import 'dart:convert';
import 'dart:math' as math;

import 'package:crypto/crypto.dart' as crypto;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

import 'push_tokens.dart';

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

  Future<UserCredential> signInWithGoogle() async =>
      _auth.signInWithCredential(await _googleCredential());

  Future<AuthCredential> _googleCredential({String? expectedUid}) async {
    final google = GoogleSignIn.instance;
    if (!_googleReady) {
      await google.initialize(
        serverClientId:
            googleServerClientId.isEmpty ? null : googleServerClientId,
      );
      _googleReady = true;
      if (expectedUid != null) requireUser(expectedUid);
    }
    final account = await google.authenticate();
    return GoogleAuthProvider.credential(
      idToken: account.authentication.idToken,
    );
  }

  Future<UserCredential> signInWithApple() async =>
      _auth.signInWithCredential(await _appleCredential());

  Future<AuthCredential> _appleCredential() async {
    // nonce는 재전송 공격 방지용 — Apple에는 해시를, Firebase에는 원문을 준다.
    final rawNonce = _randomNonce();
    final apple = await SignInWithApple.getAppleIDCredential(
      scopes: [
        AppleIDAuthorizationScopes.email,
        AppleIDAuthorizationScopes.fullName,
      ],
      nonce: crypto.sha256.convert(utf8.encode(rawNonce)).toString(),
    );
    return OAuthProvider('apple.com').credential(
      idToken: apple.identityToken,
      rawNonce: rawNonce,
    );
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

  Future<void> signOut({String? expectedUid}) async {
    if (expectedUid != null) requireUser(expectedUid);
    if (PushTokens.instance.attached) await PushTokens.instance.detach();
    try {
      await _auth.signOut();
    } finally {
      if (expectedUid != null && user != null) requireUser(expectedUid);
    }
  }

  /// 삭제 흐름의 시작 계정과 달라졌다면 새 계정으로 작업을 이어가지 않는다.
  User requireUser(String expectedUid) {
    final current = user;
    if (current == null || current.uid != expectedUid) {
      throw FirebaseAuthException(code: 'account-changed');
    }
    return current;
  }

  /// 토큰 갱신만으로는 auth_time이 바뀌지 않는다. 반드시 실제 재인증한다.
  Future<void> reauthenticateForDeletion({
    required String expectedUid,
    required String providerId,
    String? password,
  }) async {
    final actor = requireUser(expectedUid);
    if (!actor.providerData.any((p) => p.providerId == providerId)) {
      throw FirebaseAuthException(code: 'unsupported-provider');
    }
    try {
      if (providerId.startsWith('oidc.')) {
        await actor.reauthenticateWithProvider(OAuthProvider(providerId));
      } else {
        final AuthCredential credential;
        switch (providerId) {
          case 'google.com':
            credential = await _googleCredential(expectedUid: expectedUid);
          case 'apple.com':
            credential = await _appleCredential();
          case 'password':
            if (actor.email == null || password == null || password.isEmpty) {
              throw FirebaseAuthException(code: 'invalid-credential');
            }
            credential = EmailAuthProvider.credential(
              email: actor.email!,
              password: password,
            );
          default:
            throw FirebaseAuthException(code: 'unsupported-provider');
        }
        requireUser(expectedUid);
        await actor.reauthenticateWithCredential(credential);
      }
      requireUser(expectedUid);
      final token = await actor.getIdToken(true);
      requireUser(expectedUid);
      if (token == null || token.isEmpty) {
        throw FirebaseAuthException(code: 'invalid-user-token');
      }
    } finally {
      requireUser(expectedUid);
    }
  }

  String _randomNonce() {
    const chars =
        'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
    final random = math.Random.secure();
    return List.generate(32, (_) => chars[random.nextInt(chars.length)]).join();
  }
}
