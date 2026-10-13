import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/widgets/mascot.dart';
import 'package:neowana/core/prefs.dart';
import 'package:neowana/core/theme.dart';
import 'package:neowana/core/today.dart';
import 'package:neowana/data/content/lucky_pool.dart';
import 'package:neowana/data/content/tarot_deck.dart';
import 'package:neowana/data/fortune_engine.dart';
import 'package:neowana/data/profile.dart';
import 'package:neowana/data/saju.dart';
import 'package:neowana/screens/saju_screen.dart';
import 'package:neowana/screens/tarot_screen.dart';
import 'package:neowana/widgets/reward_gate.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'record_test_support.dart';

void main() {
  final profile = Profile(
      name: '가상 사용자', birth: DateTime(1990, 3, 22), gender: Gender.unspecified);

  test(
      'category comparison stays relative and time advice does not assert a maximum',
      () {
    for (var day = 0; day < 60; day++) {
      final fortune =
          const FortuneEngine().generate(profile, DateTime(2026, 1, 1 + day));
      final scores = fortune.categories.map((c) => c.score).toList()..sort();
      expect(fortune.detail.deepDive, contains('${scores.last}점'));
      expect(fortune.detail.deepDive, contains('${scores.first}점'));
      expect(fortune.detail.deepDive,
          contains(scores.first == scores.last
              ? '모두'
              : scores.first >= 65 ? '좋은 편이에요' : '상대적으로'));
      expect(fortune.detail.deepDive, isNot(contains('힘이 약합니다')));
    }
    expect(timeSlotCopy.any((line) => line.contains('가장 좋')), isFalse);
  });

  for (final hour in <int?>[null, 9]) {
    testWidgets('element bars represent the actual total for hour $hour',
        (tester) async {
      final p = Profile(
          name: profile.name,
          birth: profile.solarBirth,
          gender: profile.gender,
          birthHour: hour);
      await tester.pumpWidget(
          MaterialApp(theme: AppTheme.build(), home: SajuScreen(profile: p)));
      await tester.pump();
      await tester.scrollUntilVisible(find.text('오행 분포'), 200,
          scrollable: find.byType(Scrollable).first);
      await tester.ensureVisible(find.text('오행 분포'));
      await tester.pump();
      final balance = SajuChart.of(p).elements;
      final values = tester
          .widgetList<LinearProgressIndicator>(
              find.byType(LinearProgressIndicator))
          .map((bar) => bar.value!)
          .toList();
      expect(values, [
        for (final element in Ohaeng.values) balance[element] / balance.total
      ]);
      expect(
          values.fold(0.0, (sum, value) => sum + value), closeTo(1, 0.00001));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    });
  }

  testWidgets(
      'completed tarot reopens the same three cards without another reveal',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await Prefs.init();
    Widget app() => MaterialApp(
        theme: AppTheme.build(), home: TarotScreen(profile: profile));
    await tester.pumpWidget(app());
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.text('✦').first);
      await tester.pumpAndSettle();
    }
    final names = tarotDeck
        .where((card) => find.text(card.name).evaluate().isNotEmpty)
        .map((card) => card.name)
        .toList();
    expect(names, hasLength(3));
    expect(Prefs.instance.canDrawTarot(Today.instance.date), isFalse);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(find.text('오늘의 세 장'), findsOneWidget);
    expect(find.text('✦'), findsNothing);
    for (final name in names) {
      expect(find.text(name), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('tarot record failure is reported without an unhandled exception',
      (tester) async {
    final disk = RecordPreferencesFake({})..beforeWrite = (_, __) => false;
    disk.install();
    await Prefs.init();
    await tester.pumpWidget(MaterialApp(
        theme: AppTheme.build(), home: TarotScreen(profile: profile)));
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.text('✦').first);
      await tester.pumpAndSettle();
    }
    expect(find.textContaining('뽑기 기록을 저장하지 못했어요'), findsOneWidget);
    expect(Prefs.instance.canDrawTarot(Today.instance.date), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'ad notice states feature/account scope without promising duration',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
        theme: AppTheme.build(),
        home: Scaffold(
            body: SingleChildScrollView(
          child: RewardGate(
              title: '해설',
              benefits: const ['설명'],
              loading: false,
              onUnlock: () {}),
        ))));
    expect(find.textContaining(keepWords('이 기기에서 로그인 상태·계정을 유지하면')), findsOneWidget);
    expect(find.textContaining(keepWords('광고 길이는 제공되는 광고마다 달라요')), findsOneWidget);
    expect(find.textContaining('30초'), findsNothing);
  });
}
