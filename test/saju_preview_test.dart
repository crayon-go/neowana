import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/prefs.dart';
import 'package:neowana/core/theme.dart';
import 'package:neowana/data/birth_date.dart';
import 'package:neowana/data/profile.dart';
import 'package:neowana/data/saju.dart';
import 'package:neowana/screens/onboarding_screen.dart';
import 'package:neowana/widgets/birth_input.dart';
import 'package:neowana/widgets/saju_preview.dart';
import 'package:neowana/widgets/mascot.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await Prefs.init();
  });

  Future<void> mount(
    WidgetTester tester,
    Widget home, {
    Size size = const Size(1080, 3600),
    double ratio = 2,
    double scale = 1,
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = ratio;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: home,
      ),
    );
    await tester.pumpAndSettle();
  }

  BirthInputController birthOf(WidgetTester tester) =>
      tester.widget<BirthInputFields>(find.byType(BirthInputFields)).controller;

  Profile p(BirthDate birth, {int? hour, int? minute, bool lunar = false}) =>
      Profile.fromBirthDate(
        name: '하늘',
        birth: birth,
        gender: Gender.female,
        birthHour: hour,
        birthMinute: minute,
        lunar: lunar,
      );

  Future<void> tapSave(WidgetTester tester, String label) async {
    final save = find.text(label);
    await tester.scrollUntilVisible(
      save,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(save);
    await tester.pumpAndSettle();
  }

  testWidgets('생일을 고르는 동안 네 기둥이 바로 바뀐다', (tester) async {
    await mount(tester, OnboardingScreen(onDone: () {}));
    expect(find.text('내 사주 미리보기'), findsOneWidget);
    expect(find.text('?'), findsNWidgets(8));
    expect(
      find.text(keepWords(SajuLivePreview.guideOf(null, null))),
      findsOneWidget,
    );

    final birth = birthOf(tester);
    birth.birth = const BirthDate(1994, 8, 9);
    birth.changed();
    await tester.pumpAndSettle();
    final noHour = SajuChart.of(p(const BirthDate(1994, 8, 9)));
    expect(find.text('?'), findsNWidgets(2));
    expect(find.text(noHour.day.label), findsWidgets);
    expect(find.text('모름'), findsWidgets);
    expect(
      find.text(keepWords('태어난 시간을 넣으면 마지막 칸(시주)도 채워져요.')),
      findsOneWidget,
    );
    for (final e in Ohaeng.values) {
      expect(find.text('${e.label} ${noHour.elements[e]}'), findsOneWidget);
    }

    // 하루를 바꾸면 일주가 바뀐다.
    birth.birth = const BirthDate(1994, 8, 10);
    birth.changed();
    await tester.pumpAndSettle();
    final next = SajuChart.of(p(const BirthDate(1994, 8, 10)));
    expect(next.day.label, isNot(noHour.day.label));
    expect(find.text(next.day.label), findsWidgets);
    expect(find.text(noHour.day.label), findsNothing);

    // 시간을 넣으면 시주가 채워진다.
    birth.hour = 9;
    birth.minute = 30;
    birth.changed();
    await tester.pumpAndSettle();
    final full = SajuChart.of(
      p(const BirthDate(1994, 8, 10), hour: 9, minute: 30),
    );
    expect(find.text(full.hour!.label), findsWidgets);
    expect(
      find.text(
        keepWords(
          SajuLivePreview.guideOf(
            p(const BirthDate(1994, 8, 10), hour: 9),
            full,
          ),
        ),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('처음 저장할 때 확인 시트: 고칠게요는 입력을 두고, 맞아요는 저장한다', (tester) async {
    Profile? saved;
    var done = 0;
    await mount(
      tester,
      OnboardingScreen(onDone: () => done++, onSave: (p) async => saved = p),
    );
    final birth = birthOf(tester);
    birth.birth = const BirthDate(1994, 8, 9);
    birth.lunar = true;
    birth.changed();
    await tester.enterText(find.byType(TextField), '하늘');
    await tester.tap(find.text(Gender.female.label));
    await tester.pumpAndSettle();

    await tapSave(tester, '내 운세 보기');
    expect(find.byType(BirthConfirmSheet), findsOneWidget);
    final draft = p(const BirthDate(1994, 8, 9), lunar: true);
    final s = draft.solarBirth;
    final sheet = find.byType(BirthConfirmSheet);
    Finder inSheet(String text) =>
        find.descendant(of: sheet, matching: find.text(keepWords(text)));
    expect(inSheet('하늘'), findsOneWidget);
    expect(
      inSheet('음력 1994년 8월 9일\n(양력 ${s.year}년 ${s.month}월 ${s.day}일)'),
      findsOneWidget,
    );
    expect(inSheet('모름 · 시주 없이 볼게요'), findsOneWidget);
    expect(inSheet(Gender.female.label), findsOneWidget);
    expect(
      find.descendant(
        of: sheet,
        matching: find.text(SajuChart.of(draft).day.label),
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('고칠게요'));
    await tester.pumpAndSettle();
    expect(find.byType(BirthConfirmSheet), findsNothing);
    expect(saved, isNull);
    expect(done, 0);
    expect(find.text('하늘'), findsOneWidget);

    await tapSave(tester, '내 운세 보기');
    await tester.tap(find.text('맞아요, 이대로 볼게요'));
    await tester.pumpAndSettle();
    expect(done, 1);
    expect(saved!.birth.dateKey, '19940809');
    expect(saved!.lunar, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('수정할 때 이름만 바꾸면 묻지 않고, 시간을 바꾸면 묻는다', (tester) async {
    final initial = p(const BirthDate(1994, 8, 9), hour: 9, minute: 0);
    final saves = <Profile>[];
    await mount(
      tester,
      OnboardingScreen(
        initial: initial,
        onDone: () {},
        onSave: (p) async => saves.add(p),
      ),
    );
    await tester.enterText(find.byType(TextField), '새 이름');
    await tapSave(tester, '저장하기');
    expect(find.byType(BirthConfirmSheet), findsNothing);
    expect(saves.single.name, '새 이름');

    final birth = birthOf(tester);
    birth.hour = 23;
    birth.minute = 40;
    birth.changed();
    await tester.pumpAndSettle();
    await tapSave(tester, '저장하기');
    expect(find.byType(BirthConfirmSheet), findsOneWidget);
    expect(
      find.text('태어난 시각을 30분 당기면 밤 11시대(자시)라 다음 날 일주로 계산해요.'),
      findsOneWidget,
    );
    await tester.tap(find.text('맞아요, 저장할게요'));
    await tester.pumpAndSettle();
    expect(saves.length, 2);
    expect(saves.last.birthHour, 23);
  });

  testWidgets('나라 변경도 확인하고 빠르게 두 번 눌러도 확인 시트는 하나다', (tester) async {
    final saves = <Profile>[];
    await mount(
      tester,
      OnboardingScreen(
        initial: p(const BirthDate(1994, 8, 9), hour: 9, minute: 0),
        onDone: () {},
        onSave: (profile) async => saves.add(profile),
      ),
    );
    birthOf(tester)
      ..country = BirthCountry.jp
      ..changed();
    await tester.pumpAndSettle();
    final save = find.widgetWithText(FilledButton, '저장하기');
    await tester.ensureVisible(save);
    // Reuse the same callback to model two taps before the next frame.
    final submit = tester.widget<FilledButton>(save).onPressed!;
    submit();
    submit();
    await tester.pumpAndSettle();
    expect(find.byType(BirthConfirmSheet), findsOneWidget);
    expect(saves, isEmpty);
    await tester.tap(find.text('맞아요, 저장할게요'));
    await tester.pumpAndSettle();
    expect(saves.single.birthCountry, BirthCountry.jp);
    expect(tester.takeException(), isNull);
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets('좁은 화면에서도 미리보기와 시트가 넘치지 않는다($scale)', (tester) async {
      await mount(
        tester,
        OnboardingScreen(onDone: () {}, onSave: (_) async {}),
        size: const Size(320, 640),
        ratio: 1,
        scale: scale,
      );
      await tester.scrollUntilVisible(
        find.byType(BirthInputFields),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      final birth = birthOf(tester);
      birth.birth = const BirthDate(2001, 12, 31);
      birth.hour = 23;
      birth.minute = 59;
      birth.changed();
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('내 사주 미리보기'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(
        find.byType(TextField),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.enterText(find.byType(TextField), '열두글자이름열두글자이름');
      await tester.pumpAndSettle();
      await tapSave(tester, '내 운세 보기');
      expect(find.byType(BirthConfirmSheet), findsOneWidget);
      final ok = find.text('맞아요, 이대로 볼게요');
      await tester.scrollUntilVisible(
        ok,
        200,
        scrollable: find
            .descendant(
              of: find.byType(BirthConfirmSheet),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(ok.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
