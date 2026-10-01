import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/theme.dart';
import 'package:neowana/data/saju.dart';
import 'package:neowana/widgets/character_hop.dart';
import 'package:neowana/widgets/inyeon_sky.dart';
import 'package:neowana/widgets/ohaeng_character.dart';

Future<void> _pump(WidgetTester tester, Widget child) async {
  tester.view
    ..physicalSize = const Size(780, 1200)
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.build(),
      home: Scaffold(body: Center(child: child)),
    ),
  );
}

void main() {
  tearDown(() => InyeonMotion.debugStill = true);

  group('시트', () {
    test('오행 다섯 종의 시트가 앱에 들어 있고 가볍다', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      var total = 0;
      for (final e in Ohaeng.values) {
        final data = await rootBundle.load(CharacterHop.assetOf(e));
        expect(
          data.lengthInBytes,
          inInclusiveRange(60000, 200000),
          reason: e.name,
        );
        total += data.lengthInBytes;
        final spec = CharacterHop.specs[e]!;
        expect(spec.scale, inInclusiveRange(1.1, 1.8), reason: e.name);
        expect(spec.left, lessThan(0));
        expect(spec.top, lessThan(0));
      }
      expect(total, lessThan(900000), reason: '앱 용량');
      expect(CharacterHop.specs.keys.toSet(), Ohaeng.values.toSet());
    });

    test('36컷이 9프레임이면 4초', () {
      expect(CharacterHop.frames, CharacterHop.columns * CharacterHop.rows);
      expect(CharacterHop.duration, const Duration(seconds: 4));
    });
  });

  group('폴짝', () {
    testWidgets('움직임이 꺼져 있으면 시트를 읽지도 않고 캐릭터만 있다', (tester) async {
      await _pump(
        tester,
        const CharacterHop(element: Ohaeng.fire, seed: 's', size: 88),
      );
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(OhaengCharacter), findsOneWidget);
      expect(find.byType(Image), findsNothing);
      expect(tester.hasRunningAnimations, isFalse);
      final c = tester.widget<OhaengCharacter>(find.byType(OhaengCharacter));
      expect(c.drawBody, isTrue);
    });

    testWidgets('움직임이 켜져 있으면 뛰는 동안 몸을 시트가 그리고, 끝나면 돌아온다', (tester) async {
      InyeonMotion.debugStill = false;
      await _pump(
        tester,
        const CharacterHop(
          element: Ohaeng.water,
          seed: 's',
          size: 88,
          delay: Duration.zero,
        ),
      );
      // 시트를 읽는 데 실제 시간이 든다.
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 500)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(Image), findsOneWidget);
      final asset =
          (tester.widget<Image>(find.byType(Image)).image as AssetImage)
              .assetName;
      expect(asset, CharacterHop.assetOf(Ohaeng.water));
      expect(
        tester.widget<OhaengCharacter>(find.byType(OhaengCharacter)).drawBody,
        isFalse,
        reason: '뛰는 동안에는 몸을 시트가 대신한다',
      );
      await tester.pump(CharacterHop.duration + const Duration(seconds: 1));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(Image), findsNothing);
      expect(
        tester.widget<OhaengCharacter>(find.byType(OhaengCharacter)).drawBody,
        isTrue,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('링이 있으면 링은 뛰는 동안에도 남고 시트는 몸 크기만큼 줄어든다', (tester) async {
      InyeonMotion.debugStill = false;
      await _pump(
        tester,
        const CharacterHop(
          element: Ohaeng.earth,
          seed: 's',
          size: 88,
          ring: Colors.amber,
          delay: Duration.zero,
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 500)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      final c = tester.widget<OhaengCharacter>(find.byType(OhaengCharacter));
      expect(c.ring, Colors.amber);
      expect(c.drawBody, isFalse);
      final scale = tester
          .widgetList<Transform>(
            find.descendant(
              of: find.byType(CharacterHop),
              matching: find.byType(Transform),
            ),
          )
          .map((t) => t.transform.entry(0, 0))
          .where((v) => (v - CharacterHop.ringedBodyScale).abs() < 1e-6);
      expect(scale, isNotEmpty);
      await tester.pump(CharacterHop.duration + const Duration(seconds: 1));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('뛰는 동안에도 누르기는 아래로 통과한다', (tester) async {
      InyeonMotion.debugStill = false;
      var taps = 0;
      await _pump(
        tester,
        GestureDetector(
          onTap: () => taps++,
          child: const CharacterHop(
            element: Ohaeng.metal,
            seed: 's',
            size: 88,
            delay: Duration.zero,
          ),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 500)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.byType(CharacterHop));
      expect(taps, 1);
      await tester.pump(CharacterHop.duration + const Duration(seconds: 1));
      await tester.pumpWidget(const SizedBox());
    });
  });

  test('몸 없이 링만 그리는 모드가 있다', () {
    const c = OhaengCharacter(element: Ohaeng.fire, seed: 's', drawBody: false);
    expect(c.drawBody, isFalse);
  });
}
