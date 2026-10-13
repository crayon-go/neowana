import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/prefs.dart';
import 'package:neowana/core/lang.dart';
import 'package:neowana/core/record_store.dart';
import 'package:neowana/core/today.dart';
import 'package:neowana/data/birth_date.dart';
import 'package:neowana/data/fortune_engine.dart';
import 'package:neowana/data/profile.dart';
import 'package:neowana/main.dart';
import 'package:neowana/screens/home_screen.dart';
import 'package:neowana/screens/tarot_screen.dart';
import 'package:neowana/widgets/birth_input.dart';
import 'package:neowana/widgets/score_ring.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _me = Profile.fromBirthDate(
  name: '하늘',
  birth: BirthDate(1990, 3, 22),
  gender: Gender.unspecified,
);

void main() {
  tearDown(() => applyLang(AppLang.ko));
  Future<void> mount(
    WidgetTester tester, {
    bool registered = true,
    bool tarotDrawn = false,
  }) async {
    tester.view
      ..physicalSize = const Size(800, 1800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'notify_enabled': false});
    await tester.runAsync(() async {
      await Prefs.init();
      await RecordStore.init();
      if (registered) await Prefs.instance.saveProfile(_me);
      if (tarotDrawn) {
        await Prefs.instance.markTarotDrawn(clock.now());
        await Prefs.instance.unlock(Prefs.featureTarot, clock.now());
      }
    });
    Today.instance.refresh();
    await tester.pumpWidget(const NeowanaApp());
    await tester.pumpAndSettle();
  }

  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3));
    Today.instance.cancelMidnightTick();
    expect(tester.takeException(), isNull);
  }

  testWidgets('midnight preserves unfinished onboarding fields', (
    tester,
  ) async {
    var now = DateTime(2026, 10, 13, 23, 59, 50);
    await withClock(Clock(() => now), () async {
      await mount(tester, registered: false);
      final fields = tester.widget<BirthInputFields>(
        find.byType(BirthInputFields),
      );
      fields.controller
        ..birth = const BirthDate(1995, 5, 17)
        ..hour = 9
        ..changed();
      await tester.ensureVisible(find.byType(TextField));
      await tester.enterText(find.byType(TextField), '작성 중인 이름');
      await tester.pumpAndSettle();
      now = DateTime(2026, 10, 14, 0, 0, 5);
      await tester.pump(const Duration(seconds: 15));
      await tester.pumpAndSettle();
      expect(Today.instance.key, '20261014');
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        '작성 중인 이름',
      );
      expect(
        tester
            .widget<BirthInputFields>(find.byType(BirthInputFields))
            .controller,
        same(fields.controller),
      );
      expect(fields.controller.birth!.dateKey, '19950517');
      expect(fields.controller.hour, 9);
      await finish(tester);
    });
  });

  testWidgets('midnight keeps selected records tab and refreshes home result', (
    tester,
  ) async {
    var now = DateTime(2026, 10, 13, 23, 59, 50);
    await withClock(Clock(() => now), () async {
      await mount(tester);
      final navigation = find.byType(NavigationBar);
      await tester.tap(
        find.descendant(of: navigation, matching: find.text('기록')),
      );
      await tester.pumpAndSettle();
      now = DateTime(2026, 10, 14, 0, 0, 5);
      Today.instance.refresh();
      await tester.pumpAndSettle();
      expect(tester.widget<NavigationBar>(navigation).selectedIndex, 2);
      await tester.tap(
        find.descendant(of: navigation, matching: find.text('오늘')),
      );
      await tester.pumpAndSettle();
      expect(find.text('10월 14일 수요일'), findsOneWidget);
      final ring = find.descendant(
        of: find.byType(HomeScreen),
        matching: find.byType(ScoreRing),
      );
      expect(
        tester.widget<ScoreRing>(ring).score,
        const FortuneEngine().generate(_me, DateTime(2026, 10, 14)).total,
      );
      await finish(tester);
    });
  });

  for (final lang in AppLang.values) {
    testWidgets('tarot keeps old cards until choosing today in $lang', (
      tester,
    ) async {
      var now = DateTime(2026, 10, 13, 23, 59, 50);
      await withClock(Clock(() => now), () async {
        applyLang(lang);
        await mount(tester, tarotDrawn: true);
        await tester.tap(find.text(tr('타로')));
        await tester.pumpAndSettle();
        expect(find.text('✦'), findsNothing);
        now = DateTime(2026, 10, 14, 0, 0, 5);
        Today.instance.refresh();
        await tester.pumpAndSettle();
        expect(find.text('✦'), findsNothing, reason: 'Old cards stay revealed');
        expect(
          find.text(tr('{m}월 {d}일의 타로', {'m': 10, 'd': 13})),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('tarot-new-day')), findsOneWidget);
        expect(
          tarotShareText(['별', '달', '태양'], date: DateTime(2026, 10, 13)),
          startsWith(
            lang == AppLang.ko ? '10월 13일의 타로 세 장:' : '10月13日のタロット3枚：',
          ),
        );
        await tester.tap(find.text(tr('오늘 카드 보기')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('tarot-new-day')), findsNothing);
        expect(find.text(tr('오늘의 타로')), findsOneWidget);
        expect(find.text('✦'), findsNWidgets(3));
        expect(Prefs.instance.canDrawTarot(Today.instance.date), isTrue);
        expect(
          Prefs.instance.isUnlocked(Prefs.featureTarot, Today.instance.date),
          isFalse,
        );
        await finish(tester);
      });
    });
  }

  testWidgets('diary opened before midnight saves to the date being edited', (
    tester,
  ) async {
    var now = DateTime(2026, 10, 13, 23, 59, 50);
    await withClock(Clock(() => now), () async {
      await mount(tester);
      final scroll = find
          .descendant(
            of: find.byType(HomeScreen),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.text('한 줄 남기기'),
        500,
        scrollable: scroll,
      );
      await tester.tap(find.text('한 줄 남기기'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '자정 전에 시작한 하루 기록');
      now = DateTime(2026, 10, 14, 0, 0, 5);
      Today.instance.refresh();
      await tester.pumpAndSettle();
      expect(find.text('10월 13일 한 줄 기록'), findsOneWidget);
      await tester.tap(find.text('저장하기'));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();
      expect(RecordStore.instance.get('20261013')!.diary, '자정 전에 시작한 하루 기록');
      expect(RecordStore.instance.get('20261014'), isNull);
      await finish(tester);
    });
  });
}
