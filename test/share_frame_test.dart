import 'dart:ui' show PictureRecorder;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/daily_notice.dart';
import 'package:neowana/core/prefs.dart';
import 'package:neowana/core/theme.dart';
import 'package:neowana/data/fortune_engine.dart';
import 'package:neowana/data/profile.dart';
import 'package:neowana/data/saju_card.dart';
import 'package:neowana/screens/new_year_screen.dart';
import 'package:neowana/screens/weekly_report_screen.dart';
import 'package:neowana/widgets/celebration.dart';
import 'package:neowana/widgets/character_hop.dart';
import 'package:neowana/widgets/daily_share_card.dart';
import 'package:neowana/widgets/inyeon_sky.dart' show InyeonMotion;
import 'package:neowana/widgets/share_frame.dart';
import 'package:neowana/widgets/streak_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _me = Profile(
  name: '하늘',
  birth: DateTime(1994, 8, 9),
  gender: Gender.unspecified,
);

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  double scale = 1,
}) async {
  tester.view
    ..physicalSize = const Size(780, 1600)
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.build(),
      builder: (context, c) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(scale)),
        child: c!,
      ),
      home: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: child,
        ),
      ),
    ),
  );
}

void main() {
  tearDown(() {
    InyeonMotion.debugStill = true;
    ShareArt.enabled = false;
  });

  group('배경 그림', () {
    test('공유 카드 7종의 배경이 앱에 들어 있고 가볍다', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      expect(ShareTheme.values, hasLength(7));
      expect(ShareTheme.values.map((t) => t.asset).toSet(), hasLength(7));
      var total = 0;
      for (final theme in ShareTheme.values) {
        final data = await rootBundle.load(theme.asset);
        expect(
          data.lengthInBytes,
          inInclusiveRange(15000, 140000),
          reason: theme.asset,
        );
        total += data.lengthInBytes;
      }
      expect(total, lessThan(900000), reason: '앱 용량');
    });

    testWidgets('테마의 그림을 깔고, 끄면 예전 바탕만 남는다', (tester) async {
      for (final theme in ShareTheme.values) {
        ShareArt.enabled = true;
        await _pump(
          tester,
          ShareCardFrame(theme: theme, child: const Text('안녕')),
        );
        final image = tester.widget<Image>(find.byType(Image));
        expect((image.image as AssetImage).assetName, theme.asset);
        expect(find.text('안녕'), findsOneWidget);
        ShareArt.enabled = false;
        await _pump(
          tester,
          ShareCardFrame(theme: theme, child: const Text('안녕')),
        );
        expect(find.byType(Image), findsNothing);
        expect(find.text('안녕'), findsOneWidget);
      }
    });

    testWidgets('카드는 화면 폭을 채우고 안쪽 글자는 그대로 보인다', (tester) async {
      await _pump(
        tester,
        const ShareCardFrame(theme: ShareTheme.daily, child: Text('안녕')),
      );
      expect(tester.getSize(find.byType(ShareCardFrame)).width, 390 - 48);
    });

    testWidgets('폭을 채우는 줄이 없어도 가운데 정렬한 내용은 가운데에 선다', (tester) async {
      for (final art in [false, true]) {
        ShareArt.enabled = art;
        await _pump(
          tester,
          const ShareCardFrame(
            theme: ShareTheme.newYear,
            child: Column(children: [Text('가운데')]),
          ),
        );
        expect(tester.getCenter(find.text('가운데')).dx, 390 / 2);
      }
    });

    testWidgets('공유 카드마다 자기 테마를 쓴다', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.runAsync(Prefs.init);
      final fortune = const FortuneEngine().generate(
        _me,
        DateTime(2026, 10, 7),
      );
      await _pump(tester, DailyShareCard(name: _me.name, fortune: fortune));
      expect(
        tester.widget<ShareCardFrame>(find.byType(ShareCardFrame)).theme,
        ShareTheme.daily,
      );
      await _pump(
        tester,
        StreakShareCard(name: _me.name, streak: 7, profile: _me),
      );
      expect(
        tester.widget<ShareCardFrame>(find.byType(ShareCardFrame)).theme,
        ShareTheme.streak,
      );
    });

    testWidgets('글씨를 키워도 카드가 넘치지 않는다', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.runAsync(Prefs.init);
      ShareArt.enabled = true;
      final fortune = const FortuneEngine().generate(
        _me,
        DateTime(2026, 10, 7),
      );
      for (final scale in [1.0, 1.3]) {
        await _pump(
          tester,
          DailyShareCard(name: _me.name, fortune: fortune),
          scale: scale,
        );
        expect(tester.takeException(), isNull);
      }
    });
  });

  group('축하 연출', () {
    Widget frame() => const SizedBox(
      width: 300,
      height: 300,
      child: Center(child: Text('카드')),
    );

    testWidgets('움직임이 꺼져 있으면 아무것도 덧그리지 않는다', (tester) async {
      await _pump(tester, CelebrationBurst(child: frame()));
      await tester.pump(const Duration(seconds: 1));
      expect(
        find.descendant(
          of: find.byType(CelebrationBurst),
          matching: find.byType(CustomPaint),
        ),
        findsNothing,
      );
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('움직임이 켜져 있으면 한 번 터지고 끝난다', (tester) async {
      InyeonMotion.debugStill = false;
      await _pump(tester, CelebrationBurst(child: frame()));
      final overlay = find.descendant(
        of: find.byType(CelebrationBurst),
        matching: find.byType(CustomPaint),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 900));
      expect(overlay, findsOneWidget, reason: '터지는 중에는 가루를 그린다');
      await tester.pump(CelebrationBurst.total + const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(overlay, findsNothing, reason: '끝나면 그리기를 멈춘다');
      expect(tester.hasRunningAnimations, isFalse);
      expect(find.text('카드'), findsOneWidget);
    });

    testWidgets('터지는 동안에도 카드는 화면 폭을 채운다', (tester) async {
      InyeonMotion.debugStill = false;
      await _pump(
        tester,
        const CelebrationBurst(
          child: ShareCardFrame(theme: ShareTheme.newYear, child: Text('안녕')),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 900));
      expect(tester.getSize(find.byType(ShareCardFrame)).width, 390 - 48);
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('가루 위로도 카드를 누를 수 있다', (tester) async {
      InyeonMotion.debugStill = false;
      var taps = 0;
      await _pump(
        tester,
        CelebrationBurst(
          child: GestureDetector(
            onTap: () => taps++,
            child: const SizedBox(width: 300, height: 300, child: Text('누름')),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 900));
      await tester.tap(find.text('누름'));
      expect(taps, 1);
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('가루 그리기는 어느 순간에도 예외가 없다', (tester) async {
      for (final bursts in [1, 3]) {
        for (var p = 0.0; p <= 1.0; p += 0.125) {
          final recorder = PictureRecorder();
          BurstPainter(
            progress: p,
            origin: const Alignment(0, -0.3),
            bursts: bursts,
            strength: 1.1,
          ).paint(Canvas(recorder), const Size(340, 420));
        }
      }
    });

    testWidgets('연속 방문 카드는 기념일에만 터진다', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.runAsync(Prefs.init);
      await _pump(
        tester,
        StreakShareCard(name: _me.name, streak: 7, profile: _me),
      );
      expect(find.byType(CelebrationBurst), findsOneWidget);
      await _pump(
        tester,
        StreakShareCard(name: _me.name, streak: 5, profile: _me),
      );
      expect(find.byType(CelebrationBurst), findsNothing);
    });

    testWidgets('주간 리포트와 신년운세 첫 화면에 축하 연출이 들어 있다', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.runAsync(Prefs.init);
      tester.view
        ..physicalSize = const Size(780, 2400)
        ..devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      Future<void> open(Widget home) async {
        await tester.pumpWidget(
          MaterialApp(theme: AppTheme.build(), home: home),
        );
        await tester.pumpAndSettle();
      }

      await open(
        WeeklyReportScreen(
          profile: _me,
          date: DateTime(2026, 10, 7),
          people: [
            for (final (i, n) in ['지수', '민지', '서연'].indexed)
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
          ],
        ),
      );
      expect(find.byType(CelebrationBurst), findsOneWidget);
      expect(find.byType(CharacterHop), findsOneWidget);
      expect(tester.takeException(), isNull);

      await open(NewYearScreen(profile: _me, date: DateTime(2026, 10, 7)));
      final burst = tester.widget<CelebrationBurst>(
        find.byType(CelebrationBurst),
      );
      expect(burst.bursts, 3, reason: '신년은 세 번 터진다');
      expect(tester.takeException(), isNull);
    });
  });
}
