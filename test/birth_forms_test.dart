import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/prefs.dart';
import 'package:neowana/core/theme.dart';
import 'package:neowana/core/today.dart';
import 'package:neowana/data/birth_date.dart';
import 'package:neowana/data/profile.dart';
import 'package:neowana/screens/compat_screen.dart';
import 'package:neowana/screens/inyeon/person_input_sheet.dart';
import 'package:neowana/screens/onboarding_screen.dart';
import 'package:neowana/widgets/birth_input.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'record_test_support.dart';

void main() {
  final initial = Profile.fromJson({
    'name': '초안',
    'birth': '2000-01-01T00:00:00.000',
    'gender': 'female',
    'birthHour': 0
  });

  Future<void> mount(WidgetTester tester, Widget home) async {
    await tester.pumpWidget(const SizedBox());
    tester.view
      ..physicalSize = const Size(800, 1600)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(theme: AppTheme.build(), home: home));
    await tester.pumpAndSettle();
  }

  Future<void> person(WidgetTester tester,
      {Profile? profile,
      Future<void> Function(Profile)? onSave,
      void Function(Profile?)? onResult}) async {
    await mount(
        tester,
        Scaffold(
            body: Builder(
                builder: (context) => TextButton(
                      onPressed: () async {
                        final result = await showPersonInputSheet(context,
                            initial: profile, onSave: onSave);
                        onResult?.call(result);
                      },
                      child: const Text('open'),
                    ))));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await Prefs.init();
  });

  testWidgets('all three new forms block save before birthday selection',
      (tester) async {
    await mount(tester, OnboardingScreen(onDone: () => fail('not selected')));
    expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, '내 운세 보기'))
            .onPressed,
        isNull);
    expect(
        tester
            .widget<BirthInputFields>(find.byType(BirthInputFields))
            .controller
            .birth,
        isNull);
    await person(tester);
    await tester.enterText(find.byType(TextField), '친구');
    await tester.pump();
    expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, '저장'))
            .onPressed,
        isNull);
    await mount(
        tester, CompatScreen(profile: initial, date: Today.instance.date));
    await tester.tap(find.text('상대 정보 입력하기'));
    await tester.pumpAndSettle();
    expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, '궁합 보기'))
            .onPressed,
        isNull);
    expect(
        tester
            .widget<BirthInputFields>(find.byType(BirthInputFields))
            .controller
            .birth,
        isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'onboarding awaits callback, blocks duplicates, keeps failed draft then succeeds',
      (tester) async {
    final pending = Completer<void>();
    var calls = 0;
    var done = 0;
    Profile? saved;
    await mount(
        tester,
        OnboardingScreen(
            initial: initial,
            onDone: () => done++,
            onSave: (p) async {
              saved = p;
              if (++calls == 1) await pending.future;
            }));
    await tester.enterText(find.byType(TextField), '수정한 이름');
    await tester.tap(find.text('저장하기'));
    await tester.pump();
    expect(done, 0);
    expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, '저장 중'))
            .onPressed,
        isNull);
    pending.completeError(StateError('mock write failed'));
    await tester.pumpAndSettle();
    expect(find.textContaining('저장에 실패'), findsOneWidget);
    expect(find.text('수정한 이름'), findsOneWidget);
    expect(saved!.birthHour, 0);
    expect(saved!.birthTimeNeedsReview, isTrue);
    await tester.tap(find.text('저장하기'));
    await tester.pumpAndSettle();
    expect(calls, 2);
    expect(done, 1);
    expect(Prefs.instance.profile, isNull);
  });

  testWidgets('onboarding ignores late completion after dispose',
      (tester) async {
    final pending = Completer<void>();
    var done = false;
    await mount(
        tester,
        OnboardingScreen(
            initial: initial,
            onDone: () => done = true,
            onSave: (_) => pending.future));
    await tester.tap(find.text('저장하기'));
    await tester.pump();
    await tester.pumpWidget(const SizedBox());
    pending.complete();
    await tester.pumpAndSettle();
    expect(done, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'person callback failure retains exact hour, review and draft for retry',
      (tester) async {
    var calls = 0;
    Profile? result;
    await person(tester,
        profile: initial,
        onResult: (p) => result = p,
        onSave: (_) async {
          if (++calls == 1) throw StateError('mock write failed');
        });
    await tester.enterText(find.byType(TextField), '새 이름');
    await tester.tap(find.text('저장'));
    await tester.pumpAndSettle();
    expect(
        find.text('요청 결과를 확인하지 못했어요. 계정과 네트워크 상태를 확인해 주세요.'), findsOneWidget);
    expect(find.text('새 이름'), findsOneWidget);
    expect(result, isNull);
    await tester.tap(find.text('저장'));
    await tester.pumpAndSettle();
    expect(result!.name, '새 이름');
    expect(result!.birthHour, 0);
    expect(result!.birthTimeNeedsReview, isTrue);
    expect(result!.gender, Gender.female);
  });

  testWidgets('compat persistence failure leaves sheet draft open',
      (tester) async {
    final fake = RecordPreferencesFake({})..install();
    fake.beforeWrite = (key, _) {
      if (key == 'compat_partners') throw StateError('mock write failed');
      return true;
    };
    await Prefs.init();
    await mount(
        tester, CompatScreen(profile: initial, date: Today.instance.date));
    await tester.tap(find.text('상대 정보 입력하기'));
    await tester.pumpAndSettle();
    final c = tester
        .widget<BirthInputFields>(find.byType(BirthInputFields))
        .controller;
    c
      ..birth = const BirthDate(2000, 1, 1)
      ..hour = 23
      ..changed();
    await tester.enterText(find.byType(TextField), '상대 초안');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, '궁합 보기'));
    await tester.pumpAndSettle();
    expect(find.textContaining('저장에 실패'), findsOneWidget);
    expect(find.text('상대 초안'), findsOneWidget);
    expect(c.birth, const BirthDate(2000, 1, 1));
    expect(c.hour, 23);
    fake.beforeWrite = null;
    await tester.tap(find.widgetWithText(FilledButton, '궁합 보기'));
    await tester.pumpAndSettle();
    expect(find.byType(BirthInputFields), findsNothing);
    expect(Prefs.instance.partners.first.birthHour, 23);
  });

  testWidgets(
      'invalid raw and future profile edits remain blocked, not normalized',
      (tester) async {
    for (final birth in [
      const BirthDate(2000, 2, 30),
      const BirthDate(9999, 1, 1)
    ]) {
      await mount(
          tester,
          OnboardingScreen(
              key: ValueKey(birth),
              initial: Profile.fromBirthDate(
                  name: '', birth: birth, gender: Gender.unspecified),
              onDone: () => fail('invalid')));
      expect(
          tester
              .widget<FilledButton>(find.widgetWithText(FilledButton, '저장하기'))
              .onPressed,
          isNull);
      expect(
          tester
              .widget<BirthInputFields>(find.byType(BirthInputFields))
              .controller
              .birth,
          birth);
      expect(find.textContaining('원본'), findsOneWidget);
    }
  });
}
