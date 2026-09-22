// Installed FlutterFire platform interfaces, not production SDKs or emulators.
// ignore_for_file: depend_on_referenced_packages
import 'dart:io';

import 'package:cloud_functions_platform_interface/cloud_functions_platform_interface.dart';
import 'package:firebase_auth_platform_interface/firebase_auth_platform_interface.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_core_platform_interface/firebase_core_platform_interface.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_mobile_ads/src/ump/user_messaging_codec.dart';
import 'package:google_sign_in_platform_interface/google_sign_in_platform_interface.dart';
import 'package:neowana/core/firebase_boot.dart';
import 'package:sign_in_with_apple_platform_interface/sign_in_with_apple_platform_interface.dart';

class DeletionMocks {
  final events = <String>[];
  final forbidden = <String>[];
  final requests = <Map<String, dynamic>>[];
  final verifiedUids = <String?>[];
  final acceptedUids = <String>[];
  final serverJobs = <String>{};
  late final auth = MockDeletionAuth(this);
  late final functions = _Functions(this);
  late final google = _Google(this);
  late final apple = _Apple(this);
  Future<void> Function()? onReauth;
  Future<String?> Function()? onToken;
  Future<Object?> Function()? onCall;
  Future<void> Function()? beforeCallableAuth;
  Future<void> Function()? onSignOut;
  Future<void> Function()? onGoogle;
  Future<void> Function()? onApple;
  AuthCredential? credential;
  String? provider;
  String? appleNonce;
  bool privacyFailure = false;

  Never reject(String operation) {
    forbidden.add(operation);
    throw StateError('Offline deletion test forbids $operation');
  }

  void install() {
    FirebasePlatform.instance = _Core();
    FirebaseAuthPlatform.instance = auth;
    FirebaseFunctionsPlatform.instance = functions;
    GoogleSignInPlatform.instance = google;
    SignInWithApplePlatform.instance = apple;
  }

  void reset() {
    events.clear();
    forbidden.clear();
    requests.clear();
    verifiedUids.clear();
    acceptedUids.clear();
    serverJobs.clear();
    onReauth = null;
    onToken = null;
    onCall = null;
    beforeCallableAuth = null;
    onSignOut = null;
    onGoogle = null;
    onApple = null;
    credential = null;
    provider = null;
    appleNonce = null;
    privacyFailure = false;
    auth.currentUser = user();
  }

  MockDeletionUser user({
    String uid = 'actor',
    List<String> providers = const ['password'],
  }) =>
      MockDeletionUser(this, uid, providers);

  void blockNetwork() {
    final oldHttp = HttpOverrides.current;
    HttpOverrides.global = _NoHttp(this);
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final oldHandler = messenger.allMessagesHandler;
    final ump = MethodChannel('plugins.flutter.io/google_mobile_ads/ump',
        StandardMethodCodec(UserMessagingCodec()));
    messenger.setMockMethodCallHandler(ump, (call) async {
      if (call.method !=
          'ConsentInformation#getPrivacyOptionsRequirementStatus') {
        reject(call.method);
      }
      if (privacyFailure) throw PlatformException(code: 'offline');
      return 0;
    });
    messenger.allMessagesHandler = (channel, handler, message) {
      if (channel.startsWith('flutter/') || channel == ump.name) {
        return handler != null
            ? handler(message)
            : messenger.delegate.send(channel, message);
      }
      return reject('platform channel $channel');
    };
    final oldReady = FirebaseBoot.ready;
    FirebaseBoot.ready = true;
    addTearDown(() {
      HttpOverrides.global = oldHttp;
      messenger.allMessagesHandler = oldHandler;
      messenger.setMockMethodCallHandler(ump, null);
      FirebaseBoot.ready = oldReady;
      expect(forbidden, isEmpty,
          reason: 'No native/network/Firestore/direct-delete/sign-in fallback');
    });
  }
}

class _NoHttp extends HttpOverrides {
  _NoHttp(this.mocks);
  final DeletionMocks mocks;
  @override
  HttpClient createHttpClient(SecurityContext? context) => mocks.reject('HTTP');
}

class _Core extends FirebasePlatform {
  final fake = FirebaseAppPlatform(
      '[DEFAULT]',
      const FirebaseOptions(
        apiKey: 'offline-fake',
        appId: 'offline-fake',
        messagingSenderId: 'offline-fake',
        projectId: 'demo-deletion-offline',
      ));
  @override
  FirebaseAppPlatform app([String name = '[DEFAULT]']) => fake;
}

class MockDeletionAuth extends FirebaseAuthPlatform {
  MockDeletionAuth(this.mocks);
  final DeletionMocks mocks;
  @override
  UserPlatform? currentUser;
  @override
  FirebaseAuthPlatform delegateFor({required FirebaseApp app}) => this;
  @override
  FirebaseAuthPlatform setInitialValues({
    InternalUserDetails? currentUser,
    String? languageCode,
  }) =>
      this;
  @override
  Future<void> signOut() async {
    mocks.events.add('signOut:${currentUser?.uid}');
    if (mocks.onSignOut != null) {
      await mocks.onSignOut!();
    } else {
      currentUser = null;
    }
  }

  @override
  Future<UserCredentialPlatform> signInWithCredential(
          AuthCredential credential) =>
      mocks.reject('signInWithCredential');
  @override
  Future<UserCredentialPlatform> signInWithProvider(AuthProvider provider) =>
      mocks.reject('signInWithProvider');
  @override
  Future<UserCredentialPlatform> signInWithEmailAndPassword(
          String email, String password) =>
      mocks.reject('signInWithEmailAndPassword');
}

class MockDeletionUser extends UserPlatform {
  MockDeletionUser(this.mocks, String uid, List<String> providers)
      : super(
            mocks.auth,
            _MultiFactor(mocks.auth),
            InternalUserDetails(
              userInfo: InternalUserInfo(
                uid: uid,
                email: '$uid@example.test',
                isAnonymous: false,
                isEmailVerified: true,
              ),
              providerData: [
                for (final id in providers)
                  {
                    'providerId': id,
                    'uid': uid,
                    'email': '$uid@example.test',
                    'isAnonymous': false,
                    'isEmailVerified': true,
                  }
              ],
            ));
  final DeletionMocks mocks;
  @override
  Future<UserCredentialPlatform> reauthenticateWithCredential(
      AuthCredential credential) async {
    mocks.events.add('reauth:$uid:${credential.providerId}');
    mocks.credential = credential;
    await mocks.onReauth?.call();
    return _Credential(auth: auth, user: this, credential: credential);
  }

  @override
  Future<UserCredentialPlatform> reauthenticateWithProvider(
      AuthProvider provider) async {
    mocks.events.add('reauth:$uid:${provider.providerId}');
    mocks.provider = provider.providerId;
    await mocks.onReauth?.call();
    return _Credential(auth: auth, user: this);
  }

  @override
  Future<String?> getIdToken(bool forceRefresh) async {
    mocks.events.add('token:$uid:$forceRefresh');
    return mocks.onToken == null ? 'fake-fresh-token' : mocks.onToken!();
  }

  @override
  Future<void> delete() => mocks.reject('User.delete');
}

class _MultiFactor extends MultiFactorPlatform {
  _MultiFactor(super.auth);
}

class _Credential extends UserCredentialPlatform {
  _Credential({required super.auth, super.user, super.credential});
}

class _Functions extends FirebaseFunctionsPlatform {
  _Functions(this.mocks) : super(null, 'asia-northeast3');
  final DeletionMocks mocks;
  @override
  FirebaseFunctionsPlatform delegateFor(
      {FirebaseApp? app, required String region}) {
    if (region != 'asia-northeast3') mocks.reject('region $region');
    return this;
  }

  @override
  HttpsCallablePlatform httpsCallable(
      String? origin, String name, HttpsCallableOptions options) {
    if (name != 'requestAccountDeletion' ||
        origin != null ||
        options.timeout != const Duration(seconds: 30)) {
      mocks.reject('callable configuration');
    }
    return _Callable(this, origin, name, options);
  }
}

class _Callable extends HttpsCallablePlatform {
  _Callable(_Functions functions, String? origin, String name,
      HttpsCallableOptions options)
      : super(functions, origin, name, options, null);
  @override
  Future<dynamic> call([dynamic parameters]) async {
    final mocks = (functions as _Functions).mocks;
    if (parameters is! Map ||
        parameters.length != 1 ||
        parameters['expectedUid'] is! String ||
        parameters['expectedUid'] != mocks.auth.currentUser?.uid) {
      mocks.reject('call payload');
    }
    final data = Map<String, dynamic>.from(parameters);
    mocks.requests.add(data);
    mocks.events.add('call:${mocks.auth.currentUser?.uid}');
    // Model native token selection AFTER Dart dispatch, then the server's
    // verified-auth contract. Payload UID is a precondition, never the target.
    await mocks.beforeCallableAuth?.call();
    final verifiedUid = mocks.auth.currentUser?.uid;
    mocks.verifiedUids.add(verifiedUid);
    if (verifiedUid == null) {
      throw FirebaseFunctionsException(
        code: 'unauthenticated',
        message: 'Mock verified auth missing',
      );
    }
    if (data['expectedUid'] != verifiedUid) {
      throw FirebaseFunctionsException(
        code: 'permission-denied',
        message: 'Mock verified actor mismatch',
      );
    }
    // Check identity even before an existing-job idempotency fast path.
    final result =
        mocks.serverJobs.contains(verifiedUid) || mocks.onCall == null
            ? {'accepted': true}
            : await mocks.onCall!();
    if (result is Map && result['accepted'] == true) {
      mocks.acceptedUids.add(verifiedUid);
      mocks.serverJobs.add(verifiedUid);
    }
    return result;
  }
}

class _Google extends GoogleSignInPlatform {
  _Google(this.mocks);
  final DeletionMocks mocks;
  @override
  Future<void> init(InitParameters params) async {}
  @override
  Future<AuthenticationResults> authenticate(
      AuthenticateParameters params) async {
    mocks.events.add('google');
    await mocks.onGoogle?.call();
    return const AuthenticationResults(
      user:
          GoogleSignInUserData(email: 'actor@example.test', id: 'google-actor'),
      authenticationTokens:
          AuthenticationTokenData(idToken: 'fake-google-token'),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      mocks.reject('Google ${invocation.memberName}');
}

class _Apple extends SignInWithApplePlatform {
  _Apple(this.mocks);
  final DeletionMocks mocks;
  @override
  Future<AuthorizationCredentialAppleID> getAppleIDCredential({
    required List<AppleIDAuthorizationScopes> scopes,
    WebAuthenticationOptions? webAuthenticationOptions,
    String? nonce,
    String? state,
  }) async {
    mocks.events.add('apple');
    mocks.appleNonce = nonce;
    await mocks.onApple?.call();
    return const AuthorizationCredentialAppleID(
      userIdentifier: 'apple-actor',
      givenName: null,
      familyName: null,
      authorizationCode: 'fake-code',
      email: 'actor@example.test',
      identityToken: 'fake-apple-token',
      state: null,
    );
  }
}
