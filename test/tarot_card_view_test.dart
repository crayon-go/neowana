import 'package:clock/clock.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/widgets/reward_gate.dart';
import 'package:neowana/core/prefs.dart';
import 'package:neowana/core/theme.dart';
import 'package:neowana/core/today.dart';
import 'package:neowana/data/content/tarot_deck.dart';
import 'package:neowana/data/profile.dart';
import 'package:neowana/screens/tarot_screen.dart';
import 'package:neowana/widgets/inyeon_sky.dart' show InyeonMotion;
import 'package:neowana/widgets/tarot_card_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  tearDown(() {
    InyeonMotion.debugStill = true;
    TarotArt.enabled = false;
  });

  group('그림 파일', () {
    test('메이저 아르카나 22장과 뒷면이 앱에 들어 있고 가볍다', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      expect(tarotDeck.map((c) => c.number).toSet(), {
        for (var i = 0; i < 22; i++) i,
      });
      var total = 0;
      for (final path in [
        for (final c in tarotDeck) TarotArt.assetOf(c.number),
        TarotArt.back,
      ]) {
        final data = await rootBundle.load(path);
        expect(
          data.lengthInBytes,
          inInclusiveRange(20000, 140000),
          reason: path,
        );
        total += data.lengthInBytes;
      }
      expect(total, lessThan(2500000), reason: '앱 용량');
    });

    test('파일 이름은 두 자리 번호다', () {
      expect(TarotArt.assetOf(0), 'assets/tarot/00.webp');
      expect(TarotArt.assetOf(17), 'assets/tarot/17.webp');
    });
  });

  group('앞면', () {
    Future<void> pump(WidgetTester tester, Widget child) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(),
          home: Scaffold(
            body: Center(
              child: SizedBox(width: 120, height: 180, child: child),
            ),
          ),
        ),
      );
    }

    testWidgets('이름과 방향이 그림 위에 똑바로 보이고, 역방향은 그림만 뒤집는다', (tester) async {
      TarotArt.enabled = true;
      for (final reversed in [false, true]) {
        await pump(
          tester,
          TarotFace(
            number: 9,
            name: '은둔자',
            isReversed: reversed,
            orientation: reversed ? '역방향' : '정방향',
          ),
        );
        expect(find.text('은둔자'), findsOneWidget);
        expect(find.text(reversed ? '역방향' : '정방향'), findsOneWidget);
        final image = tester.widget<Image>(find.byType(Image));
        expect((image.image as AssetImage).assetName, TarotArt.assetOf(9));
        final flips = find.descendant(
          of: find.byType(TarotFace),
          matching: find.byType(Transform),
        );
        if (reversed) {
          final m = tester.widget<Transform>(flips.first).transform;
          expect(m.entry(0, 0), closeTo(math.cos(math.pi), 1e-9));
        } else {
          expect(flips, findsNothing);
        }
        // 이름 글자는 뒤집힌 그림 밖에 있다(카드 안의 어떤 Transform도 이름을 품지 않는다).
        for (final flip in flips.evaluate()) {
          expect(
            find.descendant(
              of: find.byWidget(flip.widget),
              matching: find.text('은둔자'),
            ),
            findsNothing,
          );
        }
      }
    });

    testWidgets('그림을 끄면 번호와 이름만 남는다', (tester) async {
      await pump(
        tester,
        const TarotFace(
          number: 9,
          name: '은둔자',
          isReversed: false,
          orientation: '정방향',
        ),
      );
      expect(find.byType(Image), findsNothing);
      expect(find.text('은둔자'), findsOneWidget);
    });

    testWidgets('글씨를 키워도 카드 안에서 넘치지 않는다', (tester) async {
      for (final name in ['은둔자', '운명의 수레바퀴', '가나다라마바사아자차카타파하']) {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.build(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(2)),
              child: child!,
            ),
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 100,
                  height: 150,
                  child: TarotFace(
                    number: 10,
                    name: name,
                    isReversed: true,
                    orientation: '역방향',
                  ),
                ),
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull, reason: name);
      }
    });
  });

  group('뒤집는 연출', () {
    Widget host(bool revealed) => MaterialApp(
      theme: AppTheme.build(),
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 120,
            height: 180,
            child: TarotFlipCard(
              revealed: revealed,
              front: const ColoredBox(
                color: Colors.amber,
                child: Center(child: Text('앞')),
              ),
              back: const ColoredBox(
                color: Colors.indigo,
                child: Center(child: Text('뒤')),
              ),
            ),
          ),
        ),
      ),
    );

    testWidgets('움직임이 꺼져 있으면 바로 바뀐다', (tester) async {
      await tester.pumpWidget(host(false));
      expect(find.text('뒤'), findsOneWidget);
      expect(find.text('앞'), findsNothing);
      await tester.pumpWidget(host(true));
      expect(find.text('앞'), findsOneWidget);
      expect(find.text('뒤'), findsNothing);
    });

    testWidgets('움직임이 켜져 있으면 떠다니다가, 열리면 돌고 멈춘다', (tester) async {
      InyeonMotion.debugStill = false;
      await tester.pumpWidget(host(false));
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('뒤'), findsOneWidget);
      expect(tester.hasRunningAnimations, isTrue, reason: '뒤집기 전에는 떠다닌다');

      await tester.pumpWidget(host(true));
      await tester.pump(const Duration(milliseconds: 150));
      expect(find.text('뒤'), findsOneWidget, reason: '아직 절반 전');
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('앞'), findsOneWidget, reason: '절반을 넘으면 앞면');
      await tester.pumpAndSettle(const Duration(milliseconds: 100));
      expect(tester.hasRunningAnimations, isFalse, reason: '열린 뒤에는 멈춘다');
      expect(find.text('앞'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('이미 열려 있던 카드는 연출 없이 앞면이다', (tester) async {
      InyeonMotion.debugStill = false;
      await tester.pumpWidget(host(true));
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('앞'), findsOneWidget);
      expect(find.text('뒤'), findsNothing);
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('열린 카드에 손가락을 대면 기울고, 떼면 돌아온다', (tester) async {
      InyeonMotion.debugStill = false;
      await tester.pumpWidget(host(true));
      await tester.pump(const Duration(seconds: 2));
      double tiltOf() {
        final m = tester
            .widget<Transform>(
              find
                  .descendant(
                    of: find.byType(TarotFlipCard),
                    matching: find.byType(Transform),
                  )
                  .first,
            )
            .transform;
        return m.entry(1, 2).abs() + m.entry(2, 1).abs();
      }

      final base = tiltOf();
      final center = tester.getCenter(find.byType(TarotFlipCard));
      final gesture = await tester.startGesture(center);
      await gesture.moveBy(const Offset(30, 40));
      await tester.pump();
      expect(tiltOf(), greaterThan(base + 0.01));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(tiltOf(), closeTo(base, 0.01));
      expect(tester.takeException(), isNull);
    });
  });

  group('타로 화면', () {
    testWidgets('이미 뽑은 날에는 세 장의 그림이 바로 보이고 해석에도 작게 붙는다', (tester) async {
      // 뽑히는 카드와 해석 길이가 날마다 달라 세 번째 썸네일이 화면 밖으로 밀리는 날이 있다.
      // 날짜를 고정해 매번 같은 화면을 본다.
      withClock(Clock.fixed(DateTime(2026, 10, 4, 12)), Today.instance.refresh);
      addTearDown(Today.instance.refresh);
      TarotArt.enabled = true;
      tester.view
        ..physicalSize = const Size(390, 1800)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      await tester.runAsync(() async {
        await Prefs.init();
        await Prefs.instance.markTarotDrawn(Today.instance.date);
        await Prefs.instance.unlock(Prefs.featureTarot, Today.instance.date);
      });
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(),
          home: TarotScreen(
            profile: Profile(
              name: 'T',
              birth: DateTime(1990, 3, 22),
              gender: Gender.unspecified,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final assets = [
        for (final image in tester.widgetList<Image>(find.byType(Image)))
          (image.image as AssetImage).assetName,
      ];
      final fronts = assets.where((a) => a != TarotArt.back).toList();
      expect(assets, isNot(contains(TarotArt.back)), reason: '다 열렸다');
      expect(fronts.length, 6, reason: '카드 3장 + 해석 썸네일 3장');
      expect(fronts.toSet().length, 3, reason: '세 장은 서로 다른 카드');
      for (final a in fronts) {
        expect(a, matches(r'^assets/tarot/\d\d\.webp$'));
      }
      expect(tester.takeException(), isNull);
    });
  });

  group('크게 보기', () {
    Future<void> mount(WidgetTester tester, {required bool unlocked}) async {
      tester.view
        ..physicalSize = const Size(390, 1800)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      await tester.runAsync(() async {
        await Prefs.init();
        await Prefs.instance.markTarotDrawn(Today.instance.date);
        if (unlocked) {
          await Prefs.instance.unlock(Prefs.featureTarot, Today.instance.date);
        }
      });
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(),
          home: TarotScreen(
            profile: Profile(
              name: 'T',
              birth: DateTime(1990, 3, 22),
              gender: Gender.unspecified,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('열린 카드를 누르면 크게 보이고, 해석은 광고로 연 뒤에만 함께 보인다', (tester) async {
      for (final unlocked in [false, true]) {
        await mount(tester, unlocked: unlocked);
        final face = tester.widgetList<TarotFace>(find.byType(TarotFace)).first;
        final card = tarotDeck.firstWhere((c) => c.number == face.number);
        final meaning = face.isReversed ? card.reversed : card.upright;
        final meaningText =
            find.byWidgetPredicate((w) => w is Text && w.data == meaning);
        // 잠금 안내의 미리보기는 첫 줄을 흐리게만 보여 준다(읽히지도, 읽어 주지도 않는다).
        final blurred = find.descendant(
            of: find.descendant(
                of: find.byType(RewardGate),
                matching: find.byType(ImageFiltered)),
            matching: meaningText);
        int meaningCount() =>
            meaningText.evaluate().length - blurred.evaluate().length;
        // 해석 카드는 광고로 연 뒤에만 있다.
        expect(meaningCount(), unlocked ? 1 : 0);
        expect(blurred.evaluate().length, unlocked ? 0 : 1);
        expect(find.text('닫기'), findsNothing);
        final facesBefore = find.byType(TarotFace).evaluate().length;

        await tester.tap(find.byType(TarotFlipCard).first);
        await tester.pumpAndSettle();
        expect(find.text('닫기'), findsOneWidget);
        expect(
          find.byType(TarotFace).evaluate().length,
          facesBefore + 1,
          reason: '큰 카드가 하나 더 뜬다',
        );
        expect(
          find.textContaining('· ${card.keyword}'),
          findsWidgets,
          reason: '위치 · 키워드',
        );
        // 잠겨 있으면 크게 보기에도 해석이 없고, 열려 있으면 한 번 더 보인다.
        expect(meaningCount(), unlocked ? 2 : 0);

        await tester.tap(find.text('닫기'));
        await tester.pumpAndSettle();
        expect(find.text('닫기'), findsNothing);
        expect(find.byType(TarotFace).evaluate().length, facesBefore);
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });

    testWidgets('아직 안 연 카드를 누르면 열리기만 하고 크게 보기는 안 뜬다', (tester) async {
      tester.view
        ..physicalSize = const Size(390, 1800)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      await tester.runAsync(Prefs.init);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(),
          home: TarotScreen(
            profile: Profile(
              name: 'T',
              birth: DateTime(1990, 3, 22),
              gender: Gender.unspecified,
            ),
          ),
        ),
      );
      await tester.tap(find.byType(TarotFlipCard).first);
      await tester.pumpAndSettle();
      expect(find.text('닫기'), findsNothing);
      expect(find.byType(TarotFace), findsOneWidget);
    });
  });
}
