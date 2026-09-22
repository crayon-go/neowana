// ignore_for_file: depend_on_referenced_packages
import 'dart:async';
import 'dart:convert';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth_platform_interface/firebase_auth_platform_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:neowana/core/prefs.dart';
import 'package:neowana/core/record_store.dart';
import 'package:neowana/screens/settings_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

import 'auth_deletion_test_support.dart';

class _SettingsDeletionMocks extends DeletionMocks {
  late final _settingsAuth = _SettingsDeletionAuth(this);
  @override
  _SettingsDeletionAuth get auth => _settingsAuth;
}

class _SettingsDeletionAuth extends MockDeletionAuth {
  _SettingsDeletionAuth(super.mocks);
  final changes = StreamController<UserPlatform?>.broadcast(sync: true);
  @override
  Stream<UserPlatform?> authStateChanges() => changes.stream;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  WidgetController.hitTestWarningShouldBeFatal = true;
  final mocks = _SettingsDeletionMocks();
  late SharedPreferences preferences;
  setUpAll(mocks.install);
  tearDownAll(() => mocks.auth.changes.close());
  setUp(() async {
    mocks.reset();
    mocks.blockNetwork();
    SharedPreferences.setMockInitialValues({
      'notify_enabled': false,
      'local_deletion_test_record': 'keep this local history',
    });
    await Prefs.init();
    await Prefs.instance.activateAccount('actor');
    await RecordStore.init(accountUid: 'actor');
    preferences = await SharedPreferences.getInstance();
  });
  tearDown(() {
    expect(preferences.getString('local_deletion_test_record'),
        'keep this local history');
  });

  Future<void> mount(WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      home: SettingsScreen(
          onProfileChanged: () => mocks.reject('profile change')),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }

  Future<void> tap(WidgetTester tester, String label) async {
    await Scrollable.ensureVisible(tester.element(find.text(label)),
        alignment: .5);
    await tester.pumpAndSettle();
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  Future<void> confirm(WidgetTester tester) async {
    await tap(tester, '계정 삭제');
    expect(find.textContaining('즉시 삭제'), findsNothing);
    await tap(tester, '삭제');
  }

  Future<void> passwordDialog(WidgetTester tester) async {
    await confirm(tester);
    await tap(tester, '이메일 · 비밀번호');
  }

  Future<void> submitPassword(WidgetTester tester) async {
    await tester.enterText(find.byType(TextField), 'fake-password');
    await tap(tester, '인증');
  }

  void noDeletion() {
    expect(mocks.events.where((e) => e.startsWith('call:')), isEmpty);
    expect(mocks.events.where((e) => e.startsWith('signOut:')), isEmpty);
  }

  testWidgets('deletion export format cancellation never continues deletion',
      (tester) async {
    await tester.runAsync(
        () => RecordStore.instance.setDiary('20200101', 'account diary'));
    await mount(tester);
    await tap(tester, '계정 삭제');
    await tap(tester, '기록 내보내기');
    expect(find.text('현재 계정의 이 기기 기록만 내보냅니다.'), findsOneWidget);
    expect(find.text('JSON'), findsOneWidget);
    expect(find.text('CSV'), findsOneWidget);
    expect(find.text('본인 확인 방법'), findsNothing);
    await tap(tester, '취소');
    // Drain cancellation of the auth stream created by the real-async fixture.
    await tester.runAsync(() async {});
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byType(SimpleDialog), findsNothing);
    expect(mocks.events, isEmpty);
    expect(mocks.requests, isEmpty);
    noDeletion();
    // A new explicit delete action is required after export cancellation.
    await tap(tester, '계정 삭제');
    expect(find.text('계정을 삭제할까요?'), findsOneWidget);
    await tap(tester, '취소');
    expect(mocks.events, isEmpty);
  });

  testWidgets('deletion export requires matching record and preferences UID',
      (tester) async {
    await tester.runAsync(() async {
      await RecordStore.instance.setDiary('20200101', 'actor diary');
      await RecordStore.init(accountUid: 'other');
      await RecordStore.instance.setDiary('20200101', 'other diary');
    });
    await mount(tester);
    await tap(tester, '계정 삭제');
    expect(find.text('기록 내보내기'), findsNothing);
    await tap(tester, '취소');
    await tester.runAsync(() => RecordStore.init(accountUid: 'actor'));
    await Prefs.instance.activateAccount('other');
    await tap(tester, '계정 삭제');
    expect(find.text('기록 내보내기'), findsNothing);
    await tap(tester, '취소');
    expect(mocks.events, isEmpty);
    noDeletion();
  });

  testWidgets('deletion export excludes guest-only data from empty account',
      (tester) async {
    final guest = jsonEncode({
      '20200101': {'d': 'guest only'}
    });
    await tester.runAsync(() async {
      await preferences.setString('records_v1', guest);
      await RecordStore.init();
    });
    expect(RecordStore.instance.hasExportData, isTrue);
    await mount(tester);
    await tap(tester, '계정 삭제');
    expect(find.text('기록 내보내기'), findsNothing);
    await tap(tester, '취소');
    await tester.runAsync(() => RecordStore.init(accountUid: 'actor'));
    expect(RecordStore.instance.hasExportData, isFalse);
    await tap(tester, '계정 삭제');
    expect(find.text('기록 내보내기'), findsNothing);
    await tap(tester, '취소');
    expect(preferences.getString('records_v1'), guest);
    expect(mocks.events, isEmpty);
    noDeletion();
  });

  for (final stage in [
    'confirmation',
    'provider',
    'password',
    'password-barrier'
  ]) {
    testWidgets('cancel $stage has no side effects', (tester) async {
      await mount(tester);
      await tap(tester, '계정 삭제');
      if (stage != 'confirmation') await tap(tester, '삭제');
      if (stage.startsWith('password')) {
        await tap(tester, '이메일 · 비밀번호');
        await tester.enterText(find.byType(TextField), 'do-not-retain');
      }
      if (stage == 'password-barrier') {
        await tester.tapAt(const Offset(5, 5));
        await tester.pumpAndSettle();
      } else {
        await tap(tester, '취소');
      }
      expect(mocks.events, isEmpty);
      noDeletion();
      await passwordDialog(tester);
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
          isEmpty);
      await tap(tester, '취소');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
      'password privacy, empty rejection, wrong password, clear and dispose',
      (tester) async {
    mocks.onReauth =
        () async => throw FirebaseAuthException(code: 'wrong-password');
    await mount(tester);
    await passwordDialog(tester);
    expect(find.text('actor@example.test'), findsWidgets);
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.obscureText, isTrue);
    expect(field.autocorrect, isFalse);
    expect(field.enableSuggestions, isFalse);
    final controller = field.controller!;
    var wasCleared = false;
    controller.addListener(() {
      if (controller.text.isEmpty) wasCleared = true;
    });
    await tap(tester, '인증');
    expect(find.byType(TextField), findsOneWidget);
    expect(mocks.events, isEmpty);
    await submitPassword(tester);
    expect(wasCleared, isTrue);
    expect(() => controller.addListener(() {}), throwsFlutterError);
    expect(find.textContaining('비밀번호 또는 인증 정보가 맞지'), findsOneWidget);
    expect(mocks.events, ['reauth:actor:password']);
    noDeletion();
    await passwordDialog(tester);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty);
    await tap(tester, '취소');
  });

  testWidgets(
      'accepted only after server reply, then signout and accurate message',
      (tester) async {
    final response = Completer<Object?>();
    mocks.onCall = () => response.future;
    await mount(tester);
    await passwordDialog(tester);
    await submitPassword(tester);
    expect(mocks.events,
        ['reauth:actor:password', 'token:actor:true', 'call:actor']);
    expect(find.textContaining('삭제 요청이 접수됐어요'), findsNothing);
    expect(mocks.auth.currentUser?.uid, 'actor');
    response.complete({'accepted': true});
    await tester.pumpAndSettle();
    expect(mocks.events.last, 'signOut:actor');
    expect(mocks.auth.currentUser, isNull);
    expect(find.text('로그인'), findsOneWidget);
    expect(find.textContaining('삭제 요청이 접수됐어요'), findsOneWidget);
    expect(find.textContaining('앱을 닫아도 서버에서 정리'), findsOneWidget);
    expect(find.textContaining('실패한 작업은 재시도'), findsOneWidget);
    expect(find.textContaining('운세 기록은 남아'), findsOneWidget);
    expect(find.textContaining('삭제 완료'), findsNothing);
  });

  for (final phase in ['reauth', 'token', 'call']) {
    testWidgets('busy repeated taps protected during $phase', (tester) async {
      final pending = Completer<void>();
      if (phase == 'reauth') mocks.onReauth = () => pending.future;
      if (phase == 'token') {
        mocks.onToken = () async {
          await pending.future;
          return 'token';
        };
      }
      if (phase == 'call') {
        mocks.onCall = () async {
          await pending.future;
          return {'accepted': true};
        };
      }
      await mount(tester);
      // Keep a pre-rebuild callback to test a queued tap as well as real clicks.
      final queuedTap = tester
          .widget<ListTile>(find.ancestor(
            of: find.text('계정 삭제'),
            matching: find.byType(ListTile),
          ))
          .onTap!;
      await tester.tap(find.text('계정 삭제'));
      queuedTap();
      await tester.pumpAndSettle();
      expect(find.text('계정을 삭제할까요?'), findsOneWidget);
      await tap(tester, '삭제');
      await tap(tester, '이메일 · 비밀번호');
      await submitPassword(tester);
      final before = List<String>.of(mocks.events);
      for (var i = 0; i < 3; i++) {
        for (final label in ['계정 삭제', '로그아웃']) {
          expect(
              tester
                  .widget<ListTile>(find.ancestor(
                    of: find.text(label),
                    matching: find.byType(ListTile),
                  ))
                  .onTap,
              isNull);
        }
        await tap(tester, '계정 삭제');
        await tap(tester, '로그아웃');
      }
      expect(mocks.events, before);
      expect(find.byType(AlertDialog), findsNothing);
      pending.complete();
      await tester.pumpAndSettle();
      expect(mocks.events, [
        'reauth:actor:password',
        'token:actor:true',
        'call:actor',
        'signOut:actor',
      ]);
    });
  }

  for (final error in [
    'deadline-exceeded',
    'unavailable',
    'unknown',
    'internal',
    'not-found',
    'unimplemented',
    'unauthenticated',
    'failed-precondition',
    'permission-denied',
    'dart-timeout',
    'bad-response'
  ]) {
    testWidgets('$error never falls back; retry reauthenticates and accepts',
        (tester) async {
      mocks.onCall = () async {
        if (error == 'dart-timeout') {
          throw TimeoutException('simulated timeout');
        }
        if (error == 'bad-response') return {'accepted': false};
        throw FirebaseFunctionsException(code: error, message: 'simulated');
      };
      await mount(tester);
      await passwordDialog(tester);
      await submitPassword(tester);
      expect(mocks.events,
          ['reauth:actor:password', 'token:actor:true', 'call:actor']);
      expect(mocks.auth.currentUser?.uid, 'actor');
      expect(find.textContaining('삭제 요청이 접수됐어요'), findsNothing);
      expect(find.textContaining('취소했어요'), findsNothing);
      if (['not-found', 'unimplemented'].contains(error)) {
        expect(find.textContaining('아직 배포되지 않았거나'), findsOneWidget);
      } else if (['unauthenticated', 'failed-precondition'].contains(error)) {
        expect(find.textContaining('최근 본인 확인이 필요'), findsOneWidget);
      } else if (error == 'permission-denied') {
        expect(find.textContaining('인증 계정이 일치하지'), findsOneWidget);
        expect(find.textContaining('이번 삭제 요청은 접수되지 않았어요'), findsOneWidget);
      } else {
        expect(find.textContaining('접수를 확인하지 못했어요'), findsOneWidget);
        expect(find.textContaining('재시도해 주세요'), findsOneWidget);
      }
      mocks.onCall = null;
      await passwordDialog(tester);
      await submitPassword(tester);
      expect(mocks.events, [
        'reauth:actor:password',
        'token:actor:true',
        'call:actor',
        'reauth:actor:password',
        'token:actor:true',
        'call:actor',
        'signOut:actor',
      ]);
    });
  }

  for (final existingJob in [null, 'actor', 'other']) {
    testWidgets(
        'late native account switch rejects request with job $existingJob',
        (tester) async {
      if (existingJob != null) mocks.serverJobs.add(existingJob);
      final jobsBefore = Set<String>.of(mocks.serverJobs);
      final selectToken = Completer<void>();
      mocks.beforeCallableAuth = () => selectToken.future;
      await mount(tester);
      await passwordDialog(tester);
      await submitPassword(tester);
      expect(mocks.requests, [
        {'expectedUid': 'actor'}
      ]);
      expect(mocks.verifiedUids, isEmpty);
      mocks.auth.currentUser = null;
      mocks.auth.currentUser =
          mocks.user(uid: 'other', providers: ['apple.com']);
      selectToken.complete();
      await tester.pumpAndSettle();
      expect(mocks.verifiedUids, ['other']);
      expect(mocks.acceptedUids, isEmpty);
      expect(mocks.serverJobs, jobsBefore);
      expect(mocks.auth.currentUser?.uid, 'other');
      expect(mocks.events.where((e) => e.startsWith('signOut:')), isEmpty);
      expect(find.textContaining('로그인 계정이 변경됐거나'), findsOneWidget);
      expect(find.textContaining('이번 삭제 요청은 접수되지 않았어요'), findsOneWidget);
      expect(find.textContaining('이전에 접수된 작업은 취소되지 않아요'), findsOneWidget);
      expect(find.textContaining('삭제 요청이 접수됐어요'), findsNothing);
      expect(find.textContaining('확인하지 못했어요'), findsNothing);
    });
  }

  for (final provider in ['Google', 'Apple', '카카오']) {
    testWidgets(
        'linked provider selection $provider reauthenticates without signing in',
        (tester) async {
      mocks.auth.currentUser = mocks.user(
          providers: ['password', 'google.com', 'apple.com', 'oidc.kakao']);
      await mount(tester);
      await confirm(tester);
      for (final label in ['이메일 · 비밀번호', 'Google', 'Apple', '카카오']) {
        expect(find.text(label), findsOneWidget);
      }
      await tap(tester, provider);
      final id = {
        'Google': 'google.com',
        'Apple': 'apple.com',
        '카카오': 'oidc.kakao'
      }[provider]!;
      expect(mocks.events, [
        if (provider == 'Google') 'google',
        if (provider == 'Apple') 'apple',
        'reauth:actor:$id',
        'token:actor:true',
        'call:actor',
        'signOut:actor',
      ]);
    });
  }

  for (final provider in ['Google', 'Apple', '카카오']) {
    testWidgets('$provider cancellation makes no deletion request',
        (tester) async {
      mocks.auth.currentUser =
          mocks.user(providers: ['google.com', 'apple.com', 'oidc.kakao']);
      mocks.onGoogle = () async => throw const GoogleSignInException(
          code: GoogleSignInExceptionCode.canceled);
      mocks.onApple =
          () async => throw const SignInWithAppleAuthorizationException(
                code: AuthorizationErrorCode.canceled,
                message: 'simulated cancel',
              );
      mocks.onReauth =
          () async => throw FirebaseAuthException(code: 'web-context-canceled');
      await mount(tester);
      await confirm(tester);
      await tap(tester, provider);
      expect(find.textContaining('본인 확인을 취소했어요'), findsOneWidget);
      noDeletion();
      expect(mocks.events.where((e) => e.startsWith('token:')), isEmpty);
    });
  }

  for (final phase in [
    'confirmation',
    'provider',
    'password',
    'reauth',
    'token',
    'call'
  ]) {
    testWidgets(
        'logout then another auth provider during $phase preserves new account',
        (tester) async {
      void change() {
        mocks.auth.currentUser = null;
        mocks.auth.currentUser =
            mocks.user(uid: 'other', providers: ['apple.com']);
      }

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
      await mount(tester);
      await tap(tester, '계정 삭제');
      if (phase == 'confirmation') change();
      await tap(tester, '삭제');
      if (phase != 'confirmation') {
        if (phase == 'provider') change();
        await tap(tester, '이메일 · 비밀번호');
        if (phase != 'provider') {
          if (phase == 'password') change();
          await submitPassword(tester);
        }
      }
      expect(find.textContaining('로그인 계정이 변경됐어요'), findsOneWidget);
      expect(mocks.auth.currentUser?.uid, 'other');
      expect(mocks.events.where((e) => e.startsWith('signOut:')), isEmpty);
      expect(mocks.events.where((e) => e.startsWith('call:')).length,
          phase == 'call' ? 1 : 0);
      expect(mocks.events.where((e) => e.contains(':other')), isEmpty);
    });
  }

  testWidgets('signout failure does not retract confirmed acceptance',
      (tester) async {
    mocks.onSignOut =
        () async => throw FirebaseAuthException(code: 'network-request-failed');
    await mount(tester);
    await passwordDialog(tester);
    await submitPassword(tester);
    expect(find.textContaining('삭제 요청이 접수됐어요'), findsOneWidget);
    expect(find.textContaining('로그아웃 상태를 확인'), findsOneWidget);
    expect(find.textContaining('삭제 요청을 보내지 않았어요'), findsNothing);
  });

  testWidgets('privacy options init failure is caught and deletion still works',
      (tester) async {
    mocks.privacyFailure = true;
    await mount(tester);
    await passwordDialog(tester);
    await submitPassword(tester);
    expect(mocks.events.last, 'signOut:actor');
    expect(tester.takeException(), isNull);
  });
}
