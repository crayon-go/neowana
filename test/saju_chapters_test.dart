import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/prefs.dart';
import 'package:neowana/core/theme.dart';
import 'package:neowana/data/content/saju_text.dart';
import 'package:neowana/data/profile.dart';
import 'package:neowana/data/saju.dart';
import 'package:neowana/screens/compat_screen.dart';
import 'package:neowana/screens/new_year_screen.dart';
import 'package:neowana/screens/saju_screen.dart';
import 'package:neowana/widgets/mascot.dart';
import 'package:shared_preferences/shared_preferences.dart';

Profile _p(DateTime birth) =>
    Profile(name: '하늘', birth: birth, gender: Gender.unspecified);

/// 열흘 연속이면 일간이 한 바퀴 돈다.
final _byGan = {
  for (var i = 0; i < 10; i++)
    SajuChart.of(_p(DateTime(2000, 1, 1 + i))).self: _p(
      DateTime(2000, 1, 1 + i),
    ),
};

void main() {
  group('장 문장', () {
    test('열 개 일간이 모두 있고 비어 있는 칸이 없다', () {
      expect(dayGanChapters.keys.toSet(), Gan.values.toSet());
      for (final c in dayGanChapters.values) {
        for (final line in [
          c.archetype,
          c.tagline,
          c.scenery,
          c.sceneryTip,
          c.strength,
          c.strengthTip,
          c.shadow,
          c.shadowTip,
        ]) {
          expect(line.trim(), isNotEmpty);
          expect(line, isNot(contains('  ')), reason: line);
        }
      }
    });

    test('원형 이름은 서로 다르고 칩 한 줄에 들어갈 만큼 짧다', () {
      final names = [for (final c in dayGanChapters.values) c.archetype];
      expect(names.toSet(), hasLength(names.length));
      for (final n in names) {
        expect(n.length, lessThanOrEqualTo(15), reason: n);
      }
    });

    test('모든 문장이 서로 다르고 공감 장면·짧은 해설을 되풀이하지 않는다', () {
      final all = [
        for (final c in dayGanChapters.values) ...[
          c.tagline,
          c.scenery,
          c.sceneryTip,
          c.strength,
          c.strengthTip,
          c.shadow,
          c.shadowTip,
        ],
      ];
      expect(all.toSet(), hasLength(all.length));
      final elsewhere = {
        for (final s in dayGanScenes.values) ...[
          ...s.scenes,
          s.energized,
          s.drained,
          s.heard,
        ],
        for (final d in dayGanText.values) d.body,
      };
      expect(all.where(elsewhere.contains), isEmpty);
    });

    test('다온의 한마디는 말풍선에 맞게 한두 줄이다', () {
      for (final c in dayGanChapters.values) {
        for (final tip in [c.sceneryTip, c.strengthTip, c.shadowTip]) {
          expect(tip.length, lessThanOrEqualTo(48), reason: tip);
          expect(tip, matches(RegExp(r'[.!?]$')), reason: tip);
        }
      }
    });

    test('풍경 장은 자기 일간의 비유를 쓴다', () {
      for (final gan in Gan.values) {
        expect(dayGanChapters[gan]!.scenery,
            matches(RegExp('${gan.label}${gan.ohaeng.label}[은는] ')),
            reason: '$gan');
      }
    });
  });

  group('화면', () {
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await Prefs.init();
    });

    Future<void> open(WidgetTester tester, Profile profile,
        {double scale = 1.0, Key? key}) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: SajuScreen(key: key, profile: profile),
        ),
      );
      // 캐릭터가 계속 움직여서 pumpAndSettle은 끝나지 않는다.
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }

    Future<void> reveal(WidgetTester tester, Finder finder) async {
      await tester.scrollUntilVisible(finder, 300,
          scrollable: find.byType(Scrollable).first);
      await tester.ensureVisible(finder);
      await tester.pump();
    }

    for (final scale in [1.0, 1.3]) {
      testWidgets('모든 일간에서 칩·장 다섯 개·다온의 한마디가 순서대로 보인다($scale)',
          (tester) async {
        tester.view
          ..physicalSize = const Size(1080, 2400)
          ..devicePixelRatio = 3.0;
        addTearDown(tester.view.reset);
        for (final MapEntry(key: gan, value: profile) in _byGan.entries) {
          await open(tester, profile, scale: scale, key: ValueKey(gan));
          final c = dayGanChapters[gan]!;
          final chart = SajuChart.of(profile);
          // 이름 칩은 일간 카드 안, 첫 화면에 있다.
          for (final chip in [
            c.archetype,
            dayGanText[gan]!.nature,
            '${chart.animal}띠',
          ]) {
            expect(find.text(chip).hitTestable(), findsOneWidget,
                reason: '$gan $chip');
          }
          expect(find.text(keepWords(c.tagline)), findsOneWidget);

          final titles = [
            '나를 닮은 풍경',
            '이럴 때 빛나요',
            '이럴 때 걸려요',
            '이런 사람이에요',
            '오행 분포',
            '다음엔 어디로',
          ];
          final bodies = [
            (c.scenery, c.sceneryTip),
            (c.strength, c.strengthTip),
            (c.shadow, c.shadowTip),
          ];
          final ys = <double>[];
          double y(Finder f) =>
              tester.getTopLeft(f).dy +
              tester
                  .state<ScrollableState>(find.byType(Scrollable).first)
                  .position
                  .pixels;
          // 아래로만 굴리면서 장마다 확인한다(목록이 지나간 장을 걷어 낸다).
          for (final (i, title) in titles.indexed) {
            await reveal(tester, find.text(title));
            if (i < 5) expect(find.text('0${i + 1}'), findsOneWidget);
            ys.add(y(find.text(title)));
            if (i < bodies.length) {
              final (body, tip) = bodies[i];
              expect(find.text(keepWords(body)), findsOneWidget);
              await reveal(tester, find.text(keepWords(tip)));
              expect(find.text(keepWords(tip)).hitTestable(), findsOneWidget);
              ys.add(y(find.text(keepWords(tip))));
            }
          }
          expect([...ys]..sort(), ys, reason: '$gan 장 순서');
          expect(tester.takeException(), isNull, reason: '$gan');
        }
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 1));
      });
    }

    testWidgets('다음엔 어디로: 궁합과 신년운세로 바로 간다', (tester) async {
      tester.view
        ..physicalSize = const Size(1080, 2400)
        ..devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);
      final profile = _byGan.values.first;
      await open(tester, profile);

      await reveal(tester, find.text('궁합 보기'));
      await tester.tap(find.text('궁합 보기').hitTestable());
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(CompatScreen), findsOneWidget);
      Navigator.of(tester.element(find.byType(CompatScreen))).pop();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      final newYear = find.textContaining('신년운세');
      await reveal(tester, newYear);
      await tester.tap(newYear.hitTestable());
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(NewYearScreen), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('시주 보정을 화면에 밝힌다: 9시 3분은 진시, 8시 33분으로 계산', (tester) async {
      tester.view
        ..physicalSize = const Size(1080, 2400)
        ..devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);
      final profile = Profile(
        name: '하늘',
        birth: DateTime(1986, 7, 21),
        gender: Gender.unspecified,
        birthHour: 9,
        birthMinute: 3,
      );
      expect(profile.sajuHour, SajuHour.jin);
      // 운세 시드는 보정 전 칸(사시) 그대로라 오늘 운세가 바뀌지 않는다.
      expect(profile.hourSeedBlock, SajuHour.sa.index);
      await open(tester, profile);
      expect(find.textContaining('9시 3분 (진시)'), findsOneWidget);
      final note = find.text(keepWords('입력한 9시 3분을 30분 당긴 8시 33분으로 시주를 정했어요.'));
      await reveal(tester, note);
      expect(note, findsOneWidget);
      expect(find.textContaining(keepWords('동경 127.5도')), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    });
  });
}
