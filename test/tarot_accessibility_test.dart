import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/prefs.dart';
import 'package:neowana/core/theme.dart';
import 'package:neowana/core/today.dart';
import 'package:neowana/data/content/tarot_deck.dart';
import 'package:neowana/data/profile.dart';
import 'package:neowana/widgets/inyeon_sky.dart' show InyeonMotion;
import 'package:neowana/screens/tarot_screen.dart';
import 'package:neowana/widgets/reward_gate.dart';
import 'package:neowana/widgets/ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final profile = Profile(
    name: 'Test',
    birth: DateTime(1990, 3, 22),
    gender: Gender.unspecified,
  );

  Finder card(String position) => find.byWidgetPredicate((widget) =>
      widget is Semantics &&
      (widget.properties.label?.startsWith('$position 카드,') ?? false));

  Future<void> mount(
    WidgetTester tester, {
    double width = 360,
    double scale = 1,
    bool unlocked = false,
    bool reducedMotion = false,
  }) async {
    tester.view
      ..physicalSize = Size(width, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    withClock(Clock.fixed(DateTime(2026, 1, 1)), Today.instance.refresh);
    addTearDown(Today.instance.refresh);
    SharedPreferences.setMockInitialValues({});
    await Prefs.init();
    if (unlocked) {
      await Prefs.instance.unlock(Prefs.featureTarot, Today.instance.date);
    }
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.build(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(scale),
          disableAnimations: reducedMotion,
        ),
        child: child!,
      ),
      home: TarotScreen(profile: profile),
    ));
  }

  testWidgets('narrow and 2x cards reveal with unlocked text without overflow',
      (tester) async {
    for (final size in [(320.0, 2.0), (360.0, 2.0), (320.0, 1.0)]) {
      await mount(tester, width: size.$1, scale: size.$2, unlocked: true);
      // 글자를 키운 세로 배치에서도 카드는 그림 비율을 지키고, 화면 폭만큼 커지지는 않는다.
      expect(find.byType(AspectRatio), findsNWidgets(3));
      for (final ratio in tester.widgetList<AspectRatio>(
        find.byType(AspectRatio),
      )) {
        expect(ratio.aspectRatio, closeTo(2 / 3, 1e-9));
      }
      final rects = [
        for (final position in spreadPositions) tester.getRect(card(position)),
      ];
      expect(rects[0].bottom, lessThan(rects[1].top));
      expect(rects[1].bottom, lessThan(rects[2].top));
      for (final position in spreadPositions) {
        final back =
            find.descendant(of: card(position), matching: find.text('✦'));
        final touch =
            find.descendant(of: card(position), matching: find.byType(InkWell));
        expect(tester.getSize(touch).height, greaterThanOrEqualTo(160));
        expect(tester.getSize(touch).width, greaterThanOrEqualTo(48));
        await tester.ensureVisible(back);
        await tester.tap(back);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
      expect(find.text('✦'), findsNothing);
      expect(Prefs.instance.canDrawTarot(Today.instance.date), isFalse);
      expect(find.byType(RewardGate), findsNothing);
      for (final position in spreadPositions) {
        final interpretation = find.ancestor(
            of: find.widgetWithText(Eyebrow, position),
            matching: find.byType(AppCard));
        final pill =
            find.descendant(of: interpretation, matching: find.byType(Pill));
        await tester.scrollUntilVisible(pill, 200,
            scrollable: find.byType(Scrollable).first);
        await tester.ensureVisible(pill);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(MediaQuery.textScalerOf(tester.element(pill)).scale(16),
            16 * size.$2);
      }
      await tester.drag(find.byType(ListView), const Offset(0, -2000));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('360 at 1x retains three cards and normal flip animation',
      (tester) async {
    // 테스트는 기본으로 움직임을 끈다. 뒤집는 연출을 보려면 켠다. 안 뒤집은 카드는
    // 계속 떠다녀서 pumpAndSettle이 끝나지 않으니, 시간을 정해 흘려보낸다.
    InyeonMotion.debugStill = false;
    addTearDown(() => InyeonMotion.debugStill = true);
    await mount(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('✦'), findsNWidgets(3));
    expect(find.byType(AspectRatio), findsNWidgets(3));
    final rects = [
      for (final position in spreadPositions) tester.getRect(card(position)),
    ];
    expect(rects[0].top, rects[1].top);
    expect(rects[1].top, rects[2].top);
    expect(rects[0].right, lessThan(rects[1].left));
    expect(rects[1].right, lessThan(rects[2].left));
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.text('✦').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 130));
      final flip = tester.widget<Transform>(find
          .descendant(
              of: card(spreadPositions[i]), matching: find.byType(Transform))
          .first);
      expect(flip.transform.entry(0, 2).abs(), greaterThan(0.01));
      await tester.pump(const Duration(seconds: 2));
      expect(tester.takeException(), isNull);
    }
    expect(find.text('✦'), findsNothing);
    expect(find.byType(RewardGate), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
      'semantics hides names until reveal and supports tap and keyboard',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await mount(tester);
    for (final position in spreadPositions) {
      final data = tester.getSemantics(card(position)).getSemanticsData();
      expect(data.label, '$position 카드, 공개 전');
      expect(data.hasAction(SemanticsAction.tap), isTrue);
      expect(data.flagsCollection.isButton, isTrue);
    }
    final past = tester.getSemantics(card(spreadPositions[0]));
    final tree = past.owner!.rootSemanticsNode!.toStringDeep();
    for (final entry in tarotDeck) {
      expect(tree, isNot(contains(entry.name)));
      expect(find.text(entry.name), findsNothing);
    }
    past.owner!.performAction(past.id, SemanticsAction.tap);
    await tester.pumpAndSettle();
    final revealed = tarotDeck
        .singleWhere((entry) => find.text(entry.name).evaluate().isNotEmpty);
    expect(tester.getSemantics(card(spreadPositions[0])).label,
        matches('^${spreadPositions[0]} 카드, ${revealed.name}, (정방향|역방향)\$'));
    for (final position in spreadPositions.skip(1)) {
      expect(tester.getSemantics(card(position)).label, '$position 카드, 공개 전');
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(tester.getSemantics(card(spreadPositions[1])).label,
        isNot(contains('공개 전')));
    expect(find.text('✦'), findsOneWidget);
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets(
      'reduced motion swaps faces immediately without transient rotation',
      (tester) async {
    await mount(tester, reducedMotion: true);
    for (final position in spreadPositions) {
      expect(
          find.descendant(of: card(position), matching: find.byType(Transform)),
          findsNothing);
      await tester.tap(find.text('✦').first);
      await tester.pump();
      expect(find.descendant(of: card(position), matching: find.text('✦')),
          findsNothing);
      for (final elapsed in [0, 130, 260, 520]) {
        await tester.pump(Duration(milliseconds: elapsed));
        expect(
            find.descendant(
                of: card(position), matching: find.byType(Transform)),
            findsNothing);
        expect(tester.takeException(), isNull);
      }
    }
    expect(find.text('✦'), findsNothing);
    expect(Prefs.instance.canDrawTarot(Today.instance.date), isFalse);
  });
}
