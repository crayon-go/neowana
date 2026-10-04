import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/prefs.dart';
import 'package:neowana/core/record_store.dart';
import 'package:neowana/core/seed.dart';
import 'package:neowana/core/theme.dart';
import 'package:neowana/data/compatibility.dart';
import 'package:neowana/data/content/mascot_lines.dart';
import 'package:neowana/data/fortune_engine.dart';
import 'package:neowana/data/profile.dart';
import 'package:neowana/data/score_reason.dart';
import 'package:neowana/screens/compat_screen.dart';
import 'package:neowana/screens/detail_screen.dart';
import 'package:neowana/screens/group_compat_screen.dart';
import 'package:neowana/screens/saju_screen.dart';
import 'package:neowana/widgets/mascot.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'record_test_support.dart';

Profile _p(DateTime birth, {String name = '테스트', int? hour}) => Profile(
      name: name,
      birth: birth,
      gender: Gender.unspecified,
      birthHour: hour,
      birthMinute: hour == null ? null : 0,
    );

void main() {
  final date = DateTime(2026, 10, 7);

  group('궁합: 이 점수인 이유', () {
    final pairs = [
      for (var i = 0; i < 60; i++)
        compatibilityOf(
          me: _p(DateTime(1980 + i % 20, 1 + i % 12, 1 + i % 28)),
          partner: _p(DateTime(1985 + i % 17, 1 + (i * 5) % 12, 1 + (i * 7) % 28)),
          date: DateTime(2026, 10, 1 + i % 20),
        ),
    ];

    test('가장 크게 올린 항목과 깎은 항목을 점수와 함께 짚는다', () {
      for (final r in pairs) {
        final line = compatReasonLine(r);
        expect(line, startsWith(r.factors.every((f) => f.delta == 0)
            ? '모든 항목이 0점'
            : r.factors.any((f) => f.delta > 0)
                ? '기본 $compatBaseScore점에서 '
                : '올려 준 항목 없이'));
        final ups = r.factors.where((f) => f.delta > 0).toList();
        final downs = r.factors.where((f) => f.delta < 0).toList();
        if (ups.isNotEmpty) {
          final top = ups.reduce((a, b) => b.delta > a.delta ? b : a);
          expect(line, contains(top.label), reason: line);
          expect(line, contains('+${top.delta}점'), reason: line);
        }
        if (downs.isNotEmpty) {
          final low = downs.reduce((a, b) => b.delta < a.delta ? b : a);
          expect(line, contains(low.label), reason: line);
          expect(line, contains('${-low.delta}점을'), reason: line);
        } else if (ups.isNotEmpty) {
          expect(line, contains('깎은 항목은 없어요'));
        }
        expect(line, isNot(contains('  ')));
        // 조사: '띠 관계가', 나머지는 받침이 있어 '이'.
        expect(line, isNot(matches(RegExp(r'관계이 |오행가 |보완가 |일진가 '))));
      }
    });

    test('범위에 걸려 잘린 점수면 합과 표시 점수를 같이 말한다', () {
      for (final r in pairs) {
        final raw = compatBaseScore + r.factors.fold<int>(0, (s, f) => s + f.delta);
        final line = compatReasonLine(r);
        if (raw == r.score) {
          expect(line, isNot(contains('합은')));
        } else {
          expect(line, endsWith('합은 $raw점이지만 표시는 ${r.score}점'
              '${raw > r.score ? '까지' : '부터'}예요.'));
        }
      }
    });

    test('연이의 한마디는 구간마다 있고 말풍선에 맞게 짧다', () {
      expect(compatYeoniLines.keys.toSet(), FortuneTier.values.toSet());
      for (final line in compatYeoniLines.values) {
        expect(line.length, lessThanOrEqualTo(48), reason: line);
        expect(line, matches(RegExp(r'[.!?]$')));
      }
    });
  });

  group('오늘 운세: 이 점수인 이유', () {
    final me = _p(DateTime(1994, 8, 9), hour: 9);
    final days = [
      for (var i = 0; i < 120; i++)
        const FortuneEngine().generate(me, DateTime(2026, 1, 1 + i)),
    ];

    test('구간 범위가 FortuneTier 경계와 맞는다', () {
      for (var s = 40; s <= 98; s++) {
        final range = tierRange(FortuneTier.of(s));
        final nums = RegExp(r'\d+')
            .allMatches(range)
            .map((m) => int.parse(m.group(0)!))
            .toList();
        if (range.endsWith('이상')) {
          expect(s, greaterThanOrEqualTo(nums.single));
        } else if (range.endsWith('이하')) {
          expect(s, lessThanOrEqualTo(nums.single));
        } else {
          expect(s, inInclusiveRange(nums[0], nums[1]));
        }
      }
    });

    test('총운의 구간과 분야별 최고·최저만 사실대로 말한다', () {
      for (final f in days) {
        final line = fortuneReasonLine(f);
        final tier = FortuneTier.of(f.total);
        expect(line, startsWith(
            '총운 ${f.total}점은 \'${tier.label}\' 구간(${tierRange(tier)})이에요.'));
        final sorted = [...f.categories]..sort((a, b) => b.score.compareTo(a.score));
        expect(line, contains('${sorted.first.kind.label}이 ${sorted.first.score}점'));
        expect(line, contains('${sorted.last.kind.label}이 ${sorted.last.score}점'));
        // 오늘 점수는 시드로 정해진다. 사주가 이 점수를 만들었다고 말하지 않는다.
        expect(line, isNot(contains('사주')));
        expect(line, isNot(contains('일진')));
      }
      for (final m in [...fortuneScoreMethod, ...fortuneScoreLimits]) {
        expect(m, isNot(contains('사주')));
        expect(m, isNot(contains('일진')));
      }
    });

    test('다온의 한마디: 시간대는 가장 높은 때를 짚고 조사가 맞다', () {
      for (final f in days) {
        final tl = f.detail.timeline;
        final tip = detailTimelineTip(tl);
        final best = tl.reduce((a, b) => b.score > a.score ? b : a);
        expect(tip, contains(best.slot.split(' ').first), reason: tip);
        expect(tip, isNot(contains('오후으로')));
        expect(tip, isNot(matches(RegExp(r'(아침|오전|저녁|밤)로'))));
        expect(tip.length, lessThanOrEqualTo(48), reason: tip);
      }
      for (final tip in [detailMomentsTip, detailMissionTip]) {
        expect(tip.length, lessThanOrEqualTo(48), reason: tip);
      }
    });
  });

  group('화면', () {
    Future<void> pumpApp(WidgetTester tester, Widget home,
        {double scale = 1}) async {
      tester.view
        ..physicalSize = const Size(1080, 2400)
        ..devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: home,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }

    Future<void> reveal(WidgetTester tester, Finder finder) async {
      await tester.scrollUntilVisible(finder, 300,
          scrollable: find.byType(Scrollable).first);
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
    }

    final me = _p(DateTime(1994, 8, 9), name: '하늘', hour: 9);

    for (final scale in [1.0, 1.3]) {
      testWidgets('상세 운세: 이유 → 펼쳐 보는 방식 → 다온의 한마디 → 다음엔 어디로($scale)',
          (tester) async {
        await tester.runAsync(() async {
          RecordPreferencesFake({}).install();
          await Prefs.init();
          await RecordStore.init();
          await Prefs.instance.unlock(Prefs.featureDetail, date);
        });
        final f = const FortuneEngine().generate(me, date);
        await pumpApp(tester, DetailScreen(fortune: f, profile: me),
            scale: scale);

        final reason = fortuneReasonLine(f);
        await reveal(tester, find.text(keepWords(reason)));
        expect(find.text('이 점수인 이유'), findsOneWidget);
        final method = find.text(keepWords('• ${fortuneScoreMethod.first}'));
        expect(method, findsNothing);
        await tester.tap(find.text('점수는 어떻게 정해지나요?'));
        await tester.pumpAndSettle();
        expect(method.hitTestable(), findsOneWidget);
        await reveal(tester, find.text('점수가 말해 주지 않는 것'));
        for (final line in fortuneScoreLimits) {
          await reveal(tester, find.text(keepWords('• $line')));
        }
        for (final tier in FortuneTier.values) {
          expect(find.text(tier.label), findsWidgets);
        }

        final ys = <double>[];
        double y(Finder f) =>
            tester.getTopLeft(f).dy +
            tester
                .state<ScrollableState>(find.byType(Scrollable).first)
                .position
                .pixels;
        for (final tip in [
          detailMomentsTip,
          detailTimelineTip(f.detail.timeline),
          detailMissionTip,
        ]) {
          await reveal(tester, find.text(keepWords(tip)));
          expect(find.text(keepWords(tip)).hitTestable(), findsOneWidget);
          ys.add(y(find.text(keepWords(tip))));
        }
        await reveal(tester, find.text('다음엔 어디로'));
        ys.add(y(find.text('다음엔 어디로')));
        expect([...ys]..sort(), ys);
        expect(tester.takeException(), isNull);

        await reveal(tester, find.text('내 사주 보기'));
        await tester.tap(find.text('내 사주 보기').hitTestable());
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        expect(find.byType(SajuScreen), findsOneWidget);
        Navigator.of(tester.element(find.byType(SajuScreen))).pop();
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));

        await reveal(tester, find.text('궁합 보기'));
        await tester.tap(find.text('궁합 보기').hitTestable());
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        expect(find.byType(CompatScreen), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 1));
      });

      testWidgets('궁합: 이유 한 줄 → 항목별로 펼치기 → 연이 → 다음엔 어디로($scale)',
          (tester) async {
        final partner = _p(DateTime(1993, 7, 15), name: '민지');
        SharedPreferences.setMockInitialValues({});
        await tester.runAsync(() async {
          await Prefs.init();
          await Prefs.instance.rememberPartner(partner);
        });
        await pumpApp(tester, CompatScreen(profile: me, date: date),
            scale: scale);
        await tester.tap(find.text('민지'));
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)));
        await tester.pumpAndSettle();
        final r = compatibilityOf(me: me, partner: partner, date: date);

        final reason = compatReasonLine(r);
        await reveal(tester, find.text('이 점수인 이유'));
        await reveal(tester, find.text(keepWords(reason)));
        // 접힌 동안에는 항목 줄이 없다.
        expect(find.byType(CompatFactorRow), findsNothing);
        await tester.tap(find.text('항목별로 보기'));
        await tester.pumpAndSettle();
        expect(find.byType(CompatFactorRow), findsNWidgets(r.factors.length));
        for (final f in r.factors) {
          await reveal(tester, find.text(f.text));
          expect(find.text(f.label), findsWidgets);
        }
        await reveal(tester, find.text('점수가 말해 주지 않는 것'));
        for (final line in compatScoreLimits) {
          await reveal(tester, find.text(keepWords('• $line')));
        }

        final yeoni = find.text(keepWords(compatYeoniLines[r.tier]!));
        await reveal(tester, yeoni);
        expect(yeoni.hitTestable(), findsOneWidget);
        await reveal(tester, find.text('다른 사람과 보기'));
        expect(find.text('도전장 보내기'), findsOneWidget);
        expect(find.text('모임 궁합'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await reveal(tester, find.text('모임 궁합'));
        await tester.tap(find.text('모임 궁합').hitTestable());
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        expect(find.byType(GroupCompatScreen), findsOneWidget);
        Navigator.of(tester.element(find.byType(GroupCompatScreen))).pop();
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));

        await reveal(tester, find.text('다른 사람과 보기'));
        await tester.tap(find.text('다른 사람과 보기').hitTestable());
        await tester.pumpAndSettle();
        expect(find.text('상대 정보 입력하기'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 1));
      });
    }
  });
}
