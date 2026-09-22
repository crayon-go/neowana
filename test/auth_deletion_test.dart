// ignore_for_file: depend_on_referenced_packages
import 'dart:async';
import 'dart:convert';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:crypto/crypto.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/auth_service.dart';
import 'package:neowana/data/remote/user_repo.dart';

import 'auth_deletion_test_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final mocks = DeletionMocks();
  setUpAll(mocks.install);
  setUp(() {
    mocks.reset();
    mocks.blockNetwork();
  });

  Future<void> reauth([String provider = 'password']) =>
      AuthService.instance.reauthenticateForDeletion(
        expectedUid: 'actor',
        providerId: provider,
        password: 'fake-password',
      );
  Future<void> request() =>
      UserRepo.instance.requestAccountDeletion(expectedUid: 'actor');
  final changed = isA<FirebaseAuthException>()
      .having((e) => e.code, 'code', 'account-changed');

  for (final provider in [
    'password',
    'google.com',
    'apple.com',
    'oidc.kakao'
  ]) {
    test(
        '$provider uses actor reauthentication, fresh token, UID-bound callable',
        () async {
      mocks.auth.currentUser = mocks.user(providers: [provider]);
      await reauth(provider);
      await request();
      expect(mocks.events, [
        if (provider == 'google.com') 'google',
        if (provider == 'apple.com') 'apple',
        'reauth:actor:$provider',
        'token:actor:true',
        'call:actor',
      ]);
      expect(mocks.auth.currentUser?.uid, 'actor');
      expect(mocks.requests, [
        {'expectedUid': 'actor'}
      ]);
      expect(mocks.acceptedUids, ['actor']);
      if (provider == 'password') {
        final credential = mocks.credential! as EmailAuthCredential;
        expect(credential.email, 'actor@example.test');
        expect(credential.password, 'fake-password');
      }
      if (provider == 'google.com') {
        expect(mocks.credential!.asMap()['idToken'], 'fake-google-token');
      }
      if (provider == 'apple.com') {
        final credential = mocks.credential!.asMap();
        expect(credential['idToken'], 'fake-apple-token');
        final rawNonce = credential['rawNonce'] as String;
        expect(rawNonce.length, 32);
        expect(
            mocks.appleNonce, sha256.convert(utf8.encode(rawNonce)).toString());
      }
      if (provider.startsWith('oidc.')) expect(mocks.provider, provider);
    });
  }

  for (final phase in ['before', 'credential', 'reauth', 'token', 'call']) {
    for (final replacement in ['signed-out', 'other-provider']) {
      test('account changed $phase / $replacement stops continuation',
          () async {
        void change() {
          // A logout followed by a different provider must not redirect deletion.
          mocks.auth.currentUser = null;
          if (replacement == 'other-provider') {
            mocks.auth.currentUser =
                mocks.user(uid: 'other', providers: ['apple.com']);
          }
        }

        mocks.auth.currentUser = mocks.user(providers: ['google.com']);
        if (phase == 'before') change();
        if (phase == 'credential') mocks.onGoogle = () async => change();
        if (phase == 'reauth') mocks.onReauth = () async => change();
        if (phase == 'token') {
          mocks.onToken = () async {
            change();
            return 'token';
          };
        }
        if (phase == 'call') {
          mocks.onCall = () async {
            change();
            return {'accepted': true};
          };
        }
        await expectLater(() async {
          await reauth('google.com');
          await request();
          await AuthService.instance.signOut(expectedUid: 'actor');
        }, throwsA(changed));
        expect(mocks.events.where((e) => e.startsWith('signOut:')), isEmpty);
        expect(mocks.events.where((e) => e.startsWith('call:')).length,
            phase == 'call' ? 1 : 0);
        expect(mocks.acceptedUids, phase == 'call' ? ['actor'] : isEmpty);
        if (phase == 'credential' || phase == 'before') {
          expect(mocks.events.where((e) => e.startsWith('reauth:')), isEmpty);
        }
        if (phase == 'reauth') {
          expect(mocks.events.where((e) => e.startsWith('token:')), isEmpty);
        }
      });
    }
  }

  for (final existingJob in [null, 'actor', 'other']) {
    test('late native auth selects B; mismatch rejects before job $existingJob',
        () async {
      if (existingJob != null) mocks.serverJobs.add(existingJob);
      final jobsBefore = Set<String>.of(mocks.serverJobs);
      final dispatched = Completer<void>();
      final selectToken = Completer<void>();
      mocks.beforeCallableAuth = () async {
        dispatched.complete();
        await selectToken.future;
      };
      await reauth();
      final rejected = expectLater(
        request(),
        throwsA(isA<FirebaseFunctionsException>()
            .having((e) => e.code, 'code', 'permission-denied')),
      );
      await dispatched.future;
      expect(mocks.requests, [
        {'expectedUid': 'actor'}
      ]);
      expect(mocks.verifiedUids, isEmpty);
      mocks.auth.currentUser = null;
      mocks.auth.currentUser =
          mocks.user(uid: 'other', providers: ['apple.com']);
      selectToken.complete();
      await rejected;
      expect(mocks.verifiedUids, ['other']);
      expect(mocks.acceptedUids, isEmpty);
      expect(mocks.serverJobs, jobsBefore);
      expect(mocks.events,
          ['reauth:actor:password', 'token:actor:true', 'call:actor']);
      expect(mocks.auth.currentUser?.uid, 'other');
    });
  }

  test('account change wins even when reauthentication fails', () async {
    mocks.onReauth = () async {
      mocks.auth.currentUser = mocks.user(uid: 'other');
      throw FirebaseAuthException(code: 'wrong-password');
    };
    await expectLater(reauth, throwsA(changed));
    expect(mocks.events, ['reauth:actor:password']);
  });

  test('repo and guarded signout reject a stale actor before invocation',
      () async {
    mocks.auth.currentUser = mocks.user(uid: 'other');
    await expectLater(request, throwsA(changed));
    await expectLater(() => AuthService.instance.signOut(expectedUid: 'actor'),
        throwsA(changed));
    expect(mocks.events, isEmpty);
  });

  test('signout detects account switch while waiting without a second signout',
      () async {
    mocks.onSignOut = () async {
      mocks.auth.currentUser =
          mocks.user(uid: 'other', providers: ['apple.com']);
    };
    await expectLater(() => AuthService.instance.signOut(expectedUid: 'actor'),
        throwsA(changed));
    expect(mocks.events, ['signOut:actor']);
    expect(mocks.auth.currentUser?.uid, 'other');
  });

  for (final failure in [
    'wrong-password',
    'user-mismatch',
    'token-failure',
    'null-token'
  ]) {
    test('$failure prevents callable and signout', () async {
      if (failure == 'token-failure') {
        mocks.onToken = () async =>
            throw FirebaseAuthException(code: 'network-request-failed');
      } else if (failure == 'null-token') {
        mocks.onToken = () async => null;
      } else {
        mocks.onReauth = () async => throw FirebaseAuthException(code: failure);
      }
      await expectLater(() async {
        await reauth();
        await request();
      }, throwsA(isA<FirebaseAuthException>()));
      expect(mocks.events.where((e) => e.startsWith('call:')), isEmpty);
    });
  }

  test('unlinked provider rejected before any SDK call', () async {
    await expectLater(
        () => reauth('apple.com'), throwsA(isA<FirebaseAuthException>()));
    expect(mocks.events, isEmpty);
  });

  for (final response in [
    null,
    false,
    <String, Object?>{},
    {'accepted': false},
    {'accepted': 'true'}
  ]) {
    test('only boolean accepted true confirms acceptance: $response', () async {
      mocks.onCall = () async => response;
      await reauth();
      await expectLater(
          request,
          throwsA(isA<FirebaseFunctionsException>()
              .having((e) => e.code, 'code', 'unknown')));
      expect(mocks.auth.currentUser?.uid, 'actor');
    });
  }

  test('timeout propagates unknown outcome; retry uses same expected UID',
      () async {
    mocks.onCall =
        () async => throw TimeoutException('offline simulated timeout');
    await reauth();
    await expectLater(request, throwsA(isA<TimeoutException>()));
    mocks.onCall = null;
    await reauth();
    await request();
    expect(mocks.requests, [
      {'expectedUid': 'actor'},
      {'expectedUid': 'actor'},
    ]);
    expect(mocks.events, [
      'reauth:actor:password',
      'token:actor:true',
      'call:actor',
      'reauth:actor:password',
      'token:actor:true',
      'call:actor',
    ]);
  });
}
