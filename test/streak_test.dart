import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/analytics.dart';
import 'package:neowana/core/day_key.dart';
import 'package:neowana/core/prefs.dart';
import 'package:neowana/core/record_store.dart';
import 'package:neowana/core/theme.dart';
import 'package:neowana/core/today.dart';
import 'package:neowana/data/profile.dart';
import 'package:neowana/data/streak_milestone.dart';
import 'package:neowana/screens/home_screen.dart';
import 'package:neowana/widgets/share_card.dart';
import 'package:neowana/widgets/streak_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

Profile _p(String name) => Profile(
  name: name,
  birth: DateTime(1995, 5, 17),
  gender: Gender.unspecified,
);

void main() {
  group('기념일', () {
    test('기념일에만 기념이 있고, 다음 기념은 바로 뒤의 것이다', () {
      expect(streakMilestones.map((m) => m.days), [
        3,
        7,
        14,
        30,
        50,
        100,
        200,
        365,
      ]);
      for (var d = 0; d <= 400; d++) {
        final m = streakMilestoneAt(d);
        expect(
          m != null,
          streakMilestones.any((x) => x.days == d),
          reason: '$d',
        );
        final next = nextStreakMilestone(d);
        if (d >= 365) {
          expect(next, isNull);
        } else {
          expect(next!.days, greaterThan(d));
          expect(
            streakMilestones.where((x) => x.days > d && x.days < next.days),
            isEmpty,
          );
        }
      }
      expect(streakMilestoneAt(7)!.title, '일주일 연속');
      expect(nextStreakMilestone(7)!.days, 14);
    });

    test('문구는 비어 있지 않고 서로 다르다', () {
      expect(streakMilestones.map((m) => m.title).toSet(), hasLength(8));
      expect(streakMilestones.map((m) => m.line).toSet(), hasLength(8));
      for (final m in streakMilestones) {
        expect(m.title.trim(), isNotEmpty);
        expect(m.line.trim(), isNotEmpty);
      }
    });

    test('공유 문구에 연속일수와 설치 링크(streak_share)가 붙는다', () {
      final text = streakShareText('하늘', 7);
      expect(text, startsWith('하늘님은 '));
      expect(text, contains('7일 연속'));
      expect(text, contains('utm_source%3Dstreak_share'));
      expect(streakShareText('  ', 3), startsWith('너와 나의 운세를 3일 연속'));
    });
  });

  group('기록', () {
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await Prefs.init();
    });

    test('같은 날 같은 기념은 한 번만, 끊겼다 다시 닿으면 또 띄운다', () async {
      final prefs = Prefs.instance;
      final d1 = DateTime(2026, 10, 7);
      expect(prefs.wasStreakCelebrated(d1, 7), isFalse);
      await prefs.markStreakCelebrated(d1, 7);
      expect(prefs.wasStreakCelebrated(d1, 7), isTrue);
      expect(prefs.wasStreakCelebrated(d1, 14), isFalse);
      expect(prefs.wasStreakCelebrated(DateTime(2026, 10, 8), 7), isFalse);
      expect(
        prefs.wasStreakCelebrated(DateTime(2026, 11, 20), 7),
        isFalse,
        reason: '끊겼다가 다시 7일에 닿은 날',
      );
    });

    test('기념 기록은 계정마다 따로 쌓인다', () async {
      final prefs = Prefs.instance;
      final day = DateTime(2026, 10, 7);
      await prefs.activateAccount('a');
      await prefs.markStreakCelebrated(day, 7);
      await prefs.activateAccount('b');
      expect(prefs.wasStreakCelebrated(day, 7), isFalse);
      await prefs.activateAccount('a');
      expect(prefs.wasStreakCelebrated(day, 7), isTrue);
    });
  });

  group('화면', () {
    final logged = <String>[];
    final shown = <int>[];
    setUp(() {
      logged.clear();
      shown.clear();
      Analytics.sink = (name, params) {
        logged.add(name);
        if (name.startsWith('streak_')) shown.add(params['days'] as int);
      };
    });
    tearDownAll(() => Analytics.sink = null);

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
      testWidgets('큰 글씨($scale)에서도 기념 카드가 넘치지 않는다', (tester) async {
        SharedPreferences.setMockInitialValues({});
        await tester.runAsync(Prefs.init);
        final long = _p('가나다라마바사아자차카타파하');
        for (final streak in [2, 3, 7, 30, 365, 400]) {
          await pump(
            tester,
            Scaffold(
              body: SingleChildScrollView(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: StreakShareCard(
                    name: long.name,
                    streak: streak,
                    profile: long,
                  ),
                ),
              ),
            ),
            scale: scale,
          );
          expect(tester.takeException(), isNull, reason: '$streak');
        }
      });
    }

    /// 설정 저장은 실제 비동기라 가짜 시계를 멈추고 흘려보내야 끝난다.
    /// 알림 준비를 기다리는 2.5초가 지나야 기념이 뜬다.
    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 4; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
        await tester.pump(const Duration(seconds: 1));
      }
      await tester.pumpAndSettle();
    }

    Future<Profile> mountHome(
      WidgetTester tester, {
      required int streak,
      required bool lastOpenYesterday,
    }) async {
      final today = Today.instance.date;
      SharedPreferences.setMockInitialValues({
        'notify_enabled': false,
        'streak': streak,
        if (lastOpenYesterday)
          'last_open': dayKey(today.subtract(const Duration(days: 1))),
      });
      final me = _p('하늘');
      await tester.runAsync(() async {
        await Prefs.init();
        await RecordStore.init();
        await Prefs.instance.saveProfile(me);
      });
      await pump(tester, HomeScreen(onProfileChanged: () {}));
      await settle(tester);
      return me;
    }

    testWidgets('기념일이 되는 날 처음 열면 축하 시트가 한 번 뜬다', (tester) async {
      await mountHome(tester, streak: 6, lastOpenYesterday: true);
      expect(find.text('일주일 연속을 채웠어요'), findsOneWidget);
      expect(find.byType(StreakShareCard), findsOneWidget);
      expect(find.text('공유하기'), findsOneWidget);
      expect(shown, [7]);
      expect(logged, contains('streak_milestone'));
      expect(
        Prefs.instance.wasStreakCelebrated(Today.instance.date, 7),
        isTrue,
      );

      // 닫고 같은 날 다시 열어도 또 뜨지 않는다.
      Navigator.of(tester.element(find.byType(StreakShareCard))).pop();
      await tester.pumpAndSettle();
      expect(find.byType(StreakShareCard), findsNothing);
      logged.clear();
      shown.clear();
      await pump(tester, const SizedBox());
      await pump(tester, HomeScreen(onProfileChanged: () {}));
      await settle(tester);
      expect(find.byType(StreakShareCard), findsNothing);
      expect(shown, isEmpty);
    });

    testWidgets('기념일이 아니면 뜨지 않고, 연속 표시를 누르면 카드가 열린다', (tester) async {
      await mountHome(tester, streak: 4, lastOpenYesterday: true);
      expect(find.byType(StreakShareCard), findsNothing);
      expect(find.text('🔥 5일 연속'), findsOneWidget);
      expect(shown, isEmpty);

      await tester.tap(find.byKey(const ValueKey('streak-pill')));
      await tester.pumpAndSettle();
      expect(find.byType(StreakShareCard), findsOneWidget);
      expect(find.text('5일 연속으로 만나고 있어요'), findsOneWidget);
      expect(find.textContaining('일주일 연속 기념까지 2일'), findsOneWidget);
      expect(find.text('공유하기'), findsOneWidget);
      expect(find.byType(SharePreviewSheet), findsOneWidget);
      expect(shown, [5]);
      expect(logged, contains('streak_open'));
    });

    testWidgets('연속이 끊겨 1일이면 표시도 기념도 없다', (tester) async {
      await mountHome(tester, streak: 6, lastOpenYesterday: false);
      expect(find.textContaining('일 연속'), findsNothing);
      expect(find.byType(StreakShareCard), findsNothing);
    });
  });
}
