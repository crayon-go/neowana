import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/analytics.dart';
import 'package:neowana/core/daily_notice.dart';
import 'package:neowana/core/prefs.dart';
import 'package:neowana/core/theme.dart';
import 'package:neowana/data/fortune_engine.dart';
import 'package:neowana/data/profile.dart';
import 'package:neowana/data/relation_role.dart';
import 'package:neowana/data/saju_card.dart';
import 'package:neowana/data/weekly_report.dart';
import 'package:neowana/screens/weekly_report_screen.dart';
import 'package:share_plus/share_plus.dart';
// ignore: depend_on_referenced_packages
import 'package:share_plus_platform_interface/share_plus_platform_interface.dart'
    show SharePlatform;
import 'package:shared_preferences/shared_preferences.dart';

class _SharePlatform extends SharePlatform {
  final calls = <ShareParams>[];

  @override
  Future<ShareResult> share(ShareParams params) async {
    calls.add(params);
    return const ShareResult('mock', ShareResultStatus.success);
  }
}

Profile _p(String name, DateTime birth) =>
    Profile(name: name, birth: birth, gender: Gender.unspecified);

final _me = _p('하늘', DateTime(1994, 8, 9));

/// 일간 오행이 고루 섞이도록 생일을 이틀씩 벌린 인연들.
List<NoticePerson> _people([int n = 6]) => [
  for (var i = 0; i < n; i++)
    NoticePerson(
      name: ['지수', '민지', '서연', '다온', '나래', '가람', '라온'][i],
      card: SajuCard.of(_p('x', DateTime(1990 + i, 3 + i, 1 + i * 2))),
      pairKey: 'p$i',
    ),
];

void main() {
  group('주 계산', () {
    test('주는 월요일에 시작하고, 달이 바뀌면 끝 달을 붙인다', () {
      expect(weekStartOf(DateTime(2026, 10, 1)), DateTime(2026, 9, 28));
      expect(weekStartOf(DateTime(2026, 10, 5)), DateTime(2026, 10, 5));
      expect(weekStartOf(DateTime(2026, 10, 11, 23)), DateTime(2026, 10, 5));
      expect(weekRangeLabel(DateTime(2026, 10, 5)), '10월 5일 ~ 11일');
      expect(weekRangeLabel(DateTime(2026, 9, 28)), '9월 28일 ~ 10월 4일');
      expect(weekRangeLabel(DateTime(2026, 12, 28)), '12월 28일 ~ 1월 3일');
    });

    test('같은 입력이면 같은 리포트, 주 안의 어느 날로 열어도 같다', () {
      final a = weeklyReportOf(
        me: _me,
        people: _people(),
        date: DateTime(2026, 10, 5),
      );
      final b = weeklyReportOf(
        me: _me,
        people: _people().reversed.toList(),
        date: DateTime(2026, 10, 9),
      );
      expect(b.start, a.start);
      expect(
        b.people.map((p) => (p.person.pairKey, p.average)),
        a.people.map((p) => (p.person.pairKey, p.average)),
      );
      expect(b.star?.person.pairKey, a.star?.person.pairKey);
      expect(
        b.days.map((d) => (d.pick!.person.pairKey, d.reason)),
        a.days.map((d) => (d.pick!.person.pairKey, d.reason)),
      );
    });

    test('점수는 인연 화면·홈과 같고, 고르는 기준을 지킨다', () {
      final people = _people();
      final mine = SajuCard.of(_me);
      for (var w = 0; w < 12; w++) {
        final date = DateTime(2026, 10, 5 + w * 7);
        final r = weeklyReportOf(me: _me, people: people, date: date);
        expect(r.days, hasLength(7));
        expect(r.people, hasLength(people.length));
        for (var i = 1; i < r.people.length; i++) {
          expect(
            r.people[i - 1].average,
            greaterThanOrEqualTo(r.people[i].average),
          );
        }
        for (final p in r.people) {
          for (final (i, d) in p.days.indexed) {
            final day = DateTime(r.start.year, r.start.month, r.start.day + i);
            expect(
              d.score,
              dailyRelationOf(
                me: mine,
                other: p.person.card,
                pairKey: p.person.pairKey,
                date: day,
              ).score,
            );
          }
        }
        for (final d in r.days) {
          expect(d.myScore, const FortuneEngine().generate(_me, d.date).total);
          final i = d.index;
          final boosted = r.people.where(
            (p) => p.days[i].aspect == DayAspect.boosts,
          );
          final matched = r.people.where(
            (p) => p.days[i].aspect == DayAspect.matches,
          );
          final pool = boosted.isNotEmpty
              ? boosted
              : matched.isNotEmpty
              ? matched
              : r.people;
          expect(
            d.reason,
            boosted.isNotEmpty
                ? DayPickReason.boosts
                : matched.isNotEmpty
                ? DayPickReason.matches
                : DayPickReason.score,
          );
          expect(pool, contains(d.pick));
          expect(
            d.pickScore,
            pool.map((p) => p.days[i].score).reduce((a, b) => a > b ? a : b),
          );
        }
        final star = r.star;
        if (star != null) {
          expect(star.boostDays, isNotEmpty);
          for (final p in r.people) {
            expect(
              p.boostDays.length,
              lessThanOrEqualTo(star.boostDays.length),
            );
          }
        } else {
          expect(r.people.every((p) => p.boostDays.isEmpty), isTrue);
        }
        final rising = r.rising;
        if (rising != null) {
          expect(rising, isNot(same(r.top)));
          expect(rising.delta, greaterThanOrEqualTo(risingMinDelta));
        }
      }
    });

    test('앞에 서는 사람이 주마다 바뀐다', () {
      final people = _people();
      final heroes = [
        for (var w = 0; w < 12; w++)
          () {
            final r = weeklyReportOf(
              me: _me,
              people: people,
              date: DateTime(2026, 10, 5 + w * 7),
            );
            return (r.star ?? r.top!).person.pairKey;
          }(),
      ];
      expect(heroes.toSet().length, greaterThanOrEqualTo(3));
      var changes = 0;
      for (var i = 1; i < heroes.length; i++) {
        if (heroes[i] != heroes[i - 1]) changes++;
      }
      expect(changes, greaterThanOrEqualTo(5));
    });

    test('이름이 없는 인연은 빈 호칭 대신 이름 미설정으로 부른다', () {
      final r = weeklyReportOf(
        me: _me,
        people: [
          NoticePerson(
            name: '  ',
            card: SajuCard.of(_p('x', DateTime(1990, 3, 1))),
            pairKey: 'p0',
          ),
        ],
        date: DateTime(2026, 10, 5),
      );
      expect(r.top!.name, '이름 미설정');
      expect(r.top!.called, '이름 미설정 인연');
      expect(weeklyNotice(_me, r).body, isNot(contains(' 님')));
    });
  });

  group('알림 문구', () {
    test('인연이 있는 월요일만 주간 리포트로 바뀐다', () {
      final people = _people();
      for (var i = 0; i < 14; i++) {
        final date = DateTime(2026, 10, 5 + i);
        final copy = dailyNotice(me: _me, people: people, date: date);
        final weekly = isWeeklyNoticeDay(me: _me, people: people, date: date);
        expect(weekly, date.weekday == DateTime.monday);
        expect(copy.title == '하늘님의 이번 주 인연 리포트', weekly);
        if (weekly) {
          final r = weeklyReportOf(me: _me, people: people, date: date);
          expect(copy, weeklyNotice(_me, r));
          expect(
            copy.body,
            r.star != null ? contains(r.star!.called) : contains(r.top!.called),
          );
        }
      }
      expect(
        isWeeklyNoticeDay(
          me: _me,
          people: const [],
          date: DateTime(2026, 10, 5),
        ),
        isFalse,
      );
      expect(
        dailyNotice(
          me: _me,
          people: const [],
          date: DateTime(2026, 10, 5),
        ).title,
        startsWith('하늘님, 오늘 총운 '),
      );
    });
  });

  group('화면', () {
    final platform = _SharePlatform();
    final original = SharePlatform.instance;
    final logged = <String>[];
    setUpAll(() => SharePlatform.instance = platform);
    tearDownAll(() {
      SharePlatform.instance = original;
      Analytics.sink = null;
    });
    setUp(() async {
      platform.calls.clear();
      logged.clear();
      Analytics.sink = (name, params) => logged.add(
        name == 'share' ? 'share:${params['content_type']}' : name,
      );
      SharedPreferences.setMockInitialValues({});
      await Prefs.init();
    });

    Future<void> pump(
      WidgetTester tester,
      Widget home, {
      double scale = 1,
    }) async {
      tester.view
        ..physicalSize = const Size(1080, 2400)
        ..devicePixelRatio = 3.0;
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

    for (final scale in [1.0, 1.3]) {
      testWidgets('큰 글씨($scale)에서도 화면과 공유 카드가 넘치지 않는다', (tester) async {
        final long = [
          for (final p in _people())
            NoticePerson(
              name: '가나다라마바사아자차카타${p.name}',
              card: p.card,
              pairKey: p.pairKey,
            ),
        ];
        final me = _p('가나다라마바사아자차카타', DateTime(1994, 8, 9));
        await pump(
          tester,
          WeeklyReportScreen(
            profile: me,
            date: DateTime(2026, 10, 7),
            people: long,
          ),
          scale: scale,
        );
        expect(find.text('10월 5일 ~ 11일'), findsOneWidget);
        await tester.drag(
          find.byType(Scrollable).first,
          const Offset(0, -8000),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await pump(
          tester,
          Scaffold(
            body: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: WeeklyShareCard(
                  name: me.name,
                  report: weeklyReportOf(
                    me: me,
                    people: long,
                    date: DateTime(2026, 10, 7),
                  ),
                ),
              ),
            ),
          ),
          scale: scale,
        );
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('요일별 인연·순위를 보이고, 공유하면 리포트 링크가 붙는다', (tester) async {
      final date = DateTime(2026, 10, 7);
      final r = weeklyReportOf(me: _me, people: _people(), date: date);
      await pump(
        tester,
        WeeklyReportScreen(
          profile: _me,
          date: date,
          people: _people(),
          from: 'notice',
        ),
      );
      expect(logged, contains('weekly_report_open'));
      final hero = r.star ?? r.top!;
      expect(
        find.text(r.star != null ? '이번 주 기운이 오르는 인연' : '이번 주 가장 잘 맞는 인연'),
        findsOneWidget,
      );
      expect(find.text(hero.called), findsWidgets);
      expect(find.text('오늘'), findsOneWidget, reason: '수요일 줄에 오늘 표시');
      final today = r.days[2];
      expect(
        find.textContaining('${today.pillar.label}일 · ', skipOffstage: false),
        findsOneWidget,
      );

      await tester.tap(find.text('리포트 공유하기'));
      await tester.pumpAndSettle();
      expect(find.byType(WeeklyShareCard), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('공유하기'));
      for (var i = 0; i < 50 && platform.calls.isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      await tester.pumpAndSettle();
      expect(platform.calls.single.text, weeklyShareText('하늘', r));
      expect(platform.calls.single.text, contains('utm_source%3Dweekly_share'));
      expect(platform.calls.single.files, hasLength(1));
      expect(logged, contains('share:weekly'));
    });

    testWidgets('인연이 없으면 안내만 보인다', (tester) async {
      await pump(
        tester,
        WeeklyReportScreen(
          profile: _me,
          date: DateTime(2026, 10, 7),
          people: const [],
        ),
      );
      expect(find.text('아직 인연이 없어요'), findsOneWidget);
      expect(find.text('리포트 공유하기'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}
