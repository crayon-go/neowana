import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/prefs.dart';
import 'package:neowana/core/theme.dart';
import 'package:neowana/core/today.dart';
import 'package:neowana/data/content/tarot_deck.dart';
import 'package:neowana/data/content/tarot_reading.dart';
import 'package:neowana/data/profile.dart';
import 'package:neowana/screens/tarot_screen.dart';
import 'package:neowana/widgets/reward_gate.dart';
import 'package:shared_preferences/shared_preferences.dart';

List<TarotSide> _allSides() => [
  for (final card in tarotDeck)
    for (final reversed in [false, true]) tarotSideOf(card, reversed: reversed),
];

Set<String> _texts(String Function(TarotSide) of) => {
  for (final s in _allSides()) of(s),
};

void main() {
  group('상황별 풀이 문구', () {
    test('덱의 모든 카드·방향에 다섯 갈래가 빠짐없이 있다', () {
      expect(tarotReadings.keys.toSet(), {for (final c in tarotDeck) c.number});
      for (final card in tarotDeck) {
        for (final reversed in [false, true]) {
          final s = tarotSideOf(card, reversed: reversed);
          final where = '${card.name} ${reversed ? '역' : '정'}';
          for (final text in [s.single, s.couple, s.work, s.money, s.moment]) {
            expect(text.trim(), isNotEmpty, reason: where);
            expect(text, isNot(contains('  ')), reason: where);
          }
          for (final text in [s.single, s.couple, s.work, s.money]) {
            expect(text, endsWith('.'), reason: '$where: $text');
          }
          expect(s.moment, endsWith('때'), reason: '$where: ${s.moment}');
        }
      }
    });

    test('같은 문장이 두 번 나오지 않는다', () {
      final all = [
        for (final s in _allSides()) ...[
          s.single,
          s.couple,
          s.work,
          s.money,
          s.moment,
        ],
      ];
      expect(all.toSet(), hasLength(all.length));
      // 공통 해석과도 겹치지 않아야 더 읽을 거리가 된다.
      final common = {
        for (final c in tarotDeck) ...[c.upright, c.reversed],
      };
      expect(all.where(common.contains), isEmpty);
    });
  });

  group('화면', () {
    final profile = Profile(
      name: 'Test',
      birth: DateTime(1990, 3, 22),
      gender: Gender.unspecified,
    );

    Future<void> mount(
      WidgetTester tester, {
      required bool unlocked,
      double scale = 1,
    }) async {
      tester.view
        // ListView가 화면 밖 카드를 만들지 않으므로 세 장이 다 들어가게 길게 둔다.
        // 좁은 폭·큰 글씨 넘침은 tarot_accessibility_test가 스크롤하며 본다.
        ..physicalSize = const Size(360, 6000)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      withClock(Clock.fixed(DateTime(2026, 1, 1)), Today.instance.refresh);
      addTearDown(Today.instance.refresh);
      SharedPreferences.setMockInitialValues({});
      await Prefs.init();
      // 다 뒤집은 상태로 연다.
      await Prefs.instance.markTarotDrawn(Today.instance.date);
      if (unlocked) {
        await Prefs.instance.unlock(Prefs.featureTarot, Today.instance.date);
      }
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: TarotScreen(profile: profile),
        ),
      );
      await tester.pumpAndSettle();
    }

    Finder anyOf(Set<String> texts) => find.byWidgetPredicate(
      (w) => w is Text && texts.contains(w.data),
      skipOffstage: false,
    );

    testWidgets('잠긴 동안에는 상황별 풀이를 감추고 혜택으로 알린다', (tester) async {
      await mount(tester, unlocked: false);
      final gate = tester.widget<RewardGate>(find.byType(RewardGate));
      expect(gate.benefits, contains('연애·일·돈 풀이'));
      expect(find.text('무엇이 궁금하세요?'), findsNothing);
      expect(anyOf(_texts((s) => s.moment)), findsNothing);
    });

    for (final scale in [1.0, 1.3]) {
      testWidgets('연 뒤 질문을 바꾸면 세 장의 풀이가 바뀌고 넘치지 않는다($scale)', (tester) async {
        await mount(tester, unlocked: true, scale: scale);
        expect(find.text('무엇이 궁금하세요?'), findsOneWidget);
        // 처음엔 연애: 두 갈래가 세 장 모두에.
        expect(anyOf(_texts((s) => s.single)), findsNWidgets(3));
        expect(anyOf(_texts((s) => s.couple)), findsNWidgets(3));
        expect(anyOf(_texts((s) => s.moment)), findsNWidgets(3));
        expect(anyOf(_texts((s) => s.work)), findsNothing);

        for (final (label, of) in [
          ('일·공부', (TarotSide s) => s.work),
          ('돈', (TarotSide s) => s.money),
        ]) {
          await tester.ensureVisible(find.text(label));
          await tester.tap(find.text(label));
          await tester.pumpAndSettle();
          expect(anyOf(_texts(of)), findsNWidgets(3), reason: label);
          expect(anyOf(_texts((s) => s.single)), findsNothing);
          expect(tester.takeException(), isNull);
        }

        await tester.drag(find.byType(ListView), const Offset(0, -4000));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  });
}
