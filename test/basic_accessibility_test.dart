import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/firebase_boot.dart';
import 'package:neowana/core/prefs.dart';
import 'package:neowana/core/record_store.dart';
import 'package:neowana/core/theme.dart';
import 'package:neowana/data/profile.dart';
import 'package:neowana/screens/home_screen.dart';
import 'package:neowana/screens/inyeon/map_screen.dart';
import 'package:neowana/screens/root_shell.dart';
import 'package:neowana/widgets/reward_gate.dart';
import 'package:neowana/widgets/ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('secondary text meets normal-text contrast on dark surfaces', () {
    for (final surface in [
      AppTheme.ink,
      AppTheme.inkSoft,
      AppTheme.inkLift,
      ...AppTheme.accentGradient.colors
    ]) {
      final a = AppTheme.textDim.computeLuminance();
      final b = surface.computeLuminance();
      expect((math.max(a, b) + .05) / (math.min(a, b) + .05),
          greaterThanOrEqualTo(4.5));
    }
  });

  testWidgets('locked content cannot be read, focused or tapped until unlocked',
      (tester) async {
    final semantics = tester.ensureSemantics();
    final focus = FocusNode();
    final unlocked = ValueNotifier(false);
    var presses = 0;
    try {
      await tester.pumpWidget(MaterialApp(
          theme: AppTheme.build(),
          home: Scaffold(
              body: SizedBox(
            width: double.infinity,
            height: 500,
            child: Semantics(
                key: const ValueKey('overlay-root'),
                container: true,
                explicitChildNodes: true,
                child: ValueListenableBuilder<bool>(
                    valueListenable: unlocked,
                    builder: (context, value, _) => RewardOverlay(
                          unlocked: value,
                          title: '잠긴 해설',
                          benefits: const ['해설'],
                          loading: false,
                          onUnlock: () {},
                          child: TextButton(
                              key: const ValueKey('protected-button'),
                              focusNode: focus,
                              onPressed: () => presses++,
                              child: const Text('비공개 본문')),
                        ))),
          ))));
      await tester.pumpAndSettle();
      expect(
          tester
              .getSemantics(find.byKey(const ValueKey('overlay-root')))
              .toStringDeep(),
          isNot(contains('비공개 본문')));
      expect(find.byKey(const ValueKey('protected-button')).hitTestable(),
          findsNothing);
      expect(
          tester
              .getSemantics(find.byKey(const ValueKey('overlay-root')))
              .toStringDeep(),
          contains('광고 보고 열기'));
      focus.requestFocus();
      await tester.pump();
      expect(focus.hasFocus, isFalse);
      unlocked.value = true;
      await tester.pumpAndSettle();
      expect(
          tester
              .getSemantics(find.byKey(const ValueKey('overlay-root')))
              .toStringDeep(),
          contains('비공개 본문'));
      focus.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(presses, 1);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      focus.dispose();
      unlocked.dispose();
      semantics.dispose();
    }
  });

  testWidgets('clickable card exposes a button and a 48px minimum target',
      (tester) async {
    final semantics = tester.ensureSemantics();
    var tapped = false;
    try {
      await tester.pumpWidget(MaterialApp(
          theme: AppTheme.build(),
          home: Scaffold(
              body: Center(
            child: AppCard(
                key: const ValueKey('card'),
                padding: EdgeInsets.zero,
                onTap: () => tapped = true,
                child: const Text('열기')),
          ))));
      expect(tester.getSize(find.byKey(const ValueKey('card'))).height,
          greaterThanOrEqualTo(48));
      final node = tester
          .getSemantics(find.byKey(const ValueKey('card')))
          .getSemanticsData();
      expect(node.flagsCollection.isButton, isTrue);
      expect(node.hasAction(ui.SemanticsAction.tap), isTrue);
      await tester.tap(find.text('열기'));
      expect(tapped, isTrue);
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('inactive tabs stop tickers while preserving their widgets',
      (tester) async {
    FirebaseBoot.ready = false;
    SharedPreferences.setMockInitialValues({'notify_enabled': false});
    await Prefs.init();
    await RecordStore.init();
    await Prefs.instance.saveProfile(Profile(
        name: '테스트', birth: DateTime(1990, 3, 22), gender: Gender.unspecified));
    await tester.pumpWidget(MaterialApp(
        theme: AppTheme.build(), home: RootShell(onProfileChanged: () {})));
    await tester.pump();
    final home = find.byType(HomeScreen, skipOffstage: false);
    final inyeon = find.byType(InyeonMapScreen, skipOffstage: false);
    final homeState = tester.state(home);
    expect(TickerMode.valuesOf(tester.element(home)).enabled, isTrue);
    expect(TickerMode.valuesOf(tester.element(inyeon)).enabled, isFalse);
    await tester.tap(find.text('인연'));
    await tester.pump();
    expect(TickerMode.valuesOf(tester.element(home)).enabled, isFalse);
    expect(TickerMode.valuesOf(tester.element(inyeon)).enabled, isTrue);
    expect(tester.state(home), same(homeState));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 3));
  });
}
