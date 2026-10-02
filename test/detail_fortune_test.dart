import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/daily_notice.dart';
import 'package:neowana/core/day_key.dart';
import 'package:neowana/core/prefs.dart';
import 'package:neowana/core/record_store.dart';
import 'package:neowana/core/theme.dart';
import 'package:neowana/data/content/detail_text.dart';
import 'package:neowana/data/content/lucky_pool.dart';
import 'package:neowana/data/fortune.dart';
import 'package:neowana/data/fortune_engine.dart';
import 'package:neowana/data/profile.dart';
import 'package:neowana/data/saju_card.dart';
import 'package:neowana/screens/detail_screen.dart';

import 'record_test_support.dart';

final _me = Profile(
  name: '하늘',
  birth: DateTime(1994, 8, 9),
  gender: Gender.unspecified,
);

List<NoticePerson> _people() => [
  for (final (i, n) in ['지수', '', '서연'].indexed)
    NoticePerson(
      name: n,
      card: SajuCard.of(
        Profile(
          name: n,
          birth: DateTime(1990 + i, 3 + i, 1 + i * 2),
          gender: Gender.unspecified,
        ),
      ),
      pairKey: 'p$i',
    ),
];

void _noDuplicates(Iterable<String> lines, String what) {
  final list = lines.toList();
  expect(list.toSet(), hasLength(list.length), reason: '$what 중복');
}

void main() {
  group('상세 운세 문장 풀', () {
    test('분야·분위기마다 장면과 경우의 수가 빠짐없이 있다', () {
      for (final kind in CategoryKind.values) {
        expect(caseBranchLabels[kind], isNotNull, reason: '$kind');
        for (final mood in DetailMood.values) {
          final scenes = categoryScenes[kind]![mood]!;
          expect(scenes.length, greaterThanOrEqualTo(5), reason: '$kind $mood');
          _noDuplicates(scenes, '$kind $mood 장면');
          final (a, b) = categoryCases[kind]![mood]!;
          expect(a.length, greaterThanOrEqualTo(3), reason: '$kind $mood');
          expect(b.length, greaterThanOrEqualTo(3), reason: '$kind $mood');
          _noDuplicates([...a, ...b], '$kind $mood 경우의 수');
        }
      }
    });

    test('순간·사람·말·미션 풀은 넉넉하고 겹치지 않는다', () {
      expect(moments.length, greaterThanOrEqualTo(12));
      _noDuplicates(moments.map((m) => m.moment), '순간');
      _noDuplicates(
        [for (final m in moments) ...[m.bright, m.watch]],
        '순간 대처',
      );
      _noDuplicates(
        [...helperPeople, ...distantPeople].map((p) => p.who),
        '사람',
      );
      _noDuplicates([...sayWords, ...holdWords].map((w) => w.phrase), '말');
      for (final w in [...sayWords, ...holdWords]) {
        expect(w.phrase, isNot(contains('"')), reason: '따옴표는 화면이 붙인다');
      }
      expect(smallMissions.length, greaterThanOrEqualTo(20));
      _noDuplicates(smallMissions, '미션');
    });

    test('시간대마다 할 일이 분위기별로 있다', () {
      expect(timeSlotActions, hasLength(timeSlots.length));
      for (final slot in timeSlotActions) {
        for (final mood in DetailMood.values) {
          expect(slot[mood]!, isNotEmpty);
        }
      }
      expect(timeSlotCopy.length, greaterThanOrEqualTo(timeSlots.length * 2));
    });
  });

  group('상세 운세 생성', () {
    const engine = FortuneEngine();
    final days = [
      for (var i = 0; i < 60; i++) DateTime(2026, 10, 1 + i),
    ];

    test('같은 날엔 같은 내용, 항목 수는 늘 같다', () {
      for (final day in days) {
        final a = engine.generate(_me, day).detail;
        final b = engine.generate(_me, day).detail;
        expect(a.moments.map((m) => m.moment), b.moments.map((m) => m.moment));
        expect(a.missions, b.missions);
        expect(a.helper, b.helper);
        expect(a.say, b.say);

        expect(a.moments, hasLength(3));
        _noDuplicates(a.moments.map((m) => m.moment), '오늘의 순간');
        expect(a.cases.map((c) => c.kind), CategoryKind.values);
        for (final c in a.cases) {
          expect(c.branches, hasLength(2));
        }
        expect(a.timeline, hasLength(5));
        expect(a.timeline.map((s) => s.slot), timeSlots);
        _noDuplicates(a.timeline.map((s) => s.text), '시간대 문구');
        expect(a.missions, hasLength(3));
        _noDuplicates(a.missions, '오늘의 미션');
      }
    });

    test('경우의 수는 그 분야 점수와 같은 분위기에서 나온다', () {
      for (final day in days) {
        final f = engine.generate(_me, day);
        for (final (i, c) in f.detail.cases.indexed) {
          expect(c.score, f.categories[i].score);
          final mood = c.score >= 65 ? DetailMood.bright : DetailMood.watch;
          final (a, b) = categoryCases[c.kind]![mood]!;
          expect(a, contains(c.branches[0].text));
          expect(b, contains(c.branches[1].text));
        }
      }
    });

    test('첫 미션은 오늘의 행운에서 나온다', () {
      for (final day in days) {
        final f = engine.generate(_me, day);
        expect(luckyMissions(f.lucky), contains(f.detail.missions.first));
      }
    });

    test('날짜가 바뀌면 순간과 미션도 바뀐다', () {
      final seen = {
        for (final day in days)
          engine.generate(_me, day).detail.moments.first.moment,
      };
      expect(seen.length, greaterThan(8));
    });

    test('내일 미리보기는 점수 차이로 세 갈래가 된다', () {
      expect(tomorrowTrend(60, 70), contains('올라가요'));
      expect(tomorrowTrend(70, 60), contains('차분해져요'));
      expect(tomorrowTrend(60, 63), contains('비슷한'));
      expect(tomorrowTrend(60, 65), contains('비슷한'));
    });
  });

  group('오늘 잘 맞는 인연', () {
    test('인연이 없으면 고르지 않는다', () {
      expect(
        bestInyeonOf(me: _me, people: const [], date: DateTime(2026, 10, 7)),
        isNull,
      );
    });

    test('같은 날엔 순서를 바꿔도 같은 사람을 고른다', () {
      for (var i = 0; i < 14; i++) {
        final day = DateTime(2026, 10, 1 + i);
        final a = bestInyeonOf(me: _me, people: _people(), date: day)!;
        final b = bestInyeonOf(
          me: _me,
          people: _people().reversed.toList(),
          date: day,
        )!;
        expect(a.person.pairKey, b.person.pairKey);
      }
    });
  });

  group('상세 운세 화면', () {
    Future<void> open(
      WidgetTester tester, {
      double scale = 1,
      List<NoticePerson> people = const [],
    }) async {
      tester.view
        ..physicalSize = const Size(780, 1600)
        ..devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      final date = DateTime(2026, 10, 7);
      await tester.runAsync(() async {
        RecordPreferencesFake({}).install();
        await Prefs.init();
        await RecordStore.init();
        await Prefs.instance.unlock(Prefs.featureDetail, date);
      });
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(),
          builder: (context, c) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: c!,
          ),
          home: DetailScreen(
            fortune: const FortuneEngine().generate(_me, date),
            profile: _me,
            people: people,
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    for (final scale in [1.0, 1.3]) {
      testWidgets('글씨 $scale배로 끝까지 내려도 넘치지 않는다', (tester) async {
        await open(tester, scale: scale, people: _people());
        for (final title in [
          '오늘 이런 순간이 오면',
          '분야별 경우의 수',
          '오늘의 사람',
          '오늘 잘 맞는 인연',
          '오늘의 말',
          '시간대별 흐름',
          '오늘의 작은 미션',
          '내일 미리보기',
        ]) {
          await tester.scrollUntilVisible(
            find.text(title),
            300,
            scrollable: find.byType(Scrollable).first,
          );
          expect(tester.takeException(), isNull, reason: title);
        }
      });
    }

    testWidgets('인연이 없으면 잘 맞는 인연 줄을 빼고 이름 없는 인연은 미설정으로 쓴다', (
      tester,
    ) async {
      await open(tester);
      await tester.scrollUntilVisible(
        find.text('한 걸음 거리를 둘 사람'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('오늘 잘 맞는 인연'), findsNothing);

      final date = DateTime(2026, 10, 7);
      final unnamed = [_people()[1]];
      expect(bestInyeonOf(me: _me, people: unnamed, date: date), isNotNull);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(),
          home: DetailScreen(
            fortune: const FortuneEngine().generate(_me, date),
            profile: _me,
            people: unnamed,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('오늘 잘 맞는 인연'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.textContaining('이름 미설정 · '), findsOneWidget);
    });

    testWidgets('미션을 체크하면 오늘 기록에 남고 다시 누르면 지워진다', (tester) async {
      await open(tester);
      final date = DateTime(2026, 10, 7);
      final fortune = const FortuneEngine().generate(_me, date);
      final second = fortune.detail.missions[1];
      await tester.scrollUntilVisible(
        find.text(second),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.text(second));
      await tester.pumpAndSettle();
      await tester.tap(find.text(second));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
      final record = RecordStore.instance.get(dayKey(date))!;
      expect(record.missions, {1});
      expect(record.total, fortune.total);
      expect(find.textContaining('1/3'), findsOneWidget);

      await tester.ensureVisible(find.text(second));
      await tester.pumpAndSettle();
      await tester.tap(find.text(second));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
      expect(RecordStore.instance.get(dayKey(date))?.missions ?? {}, isEmpty);
    });
  });
}
