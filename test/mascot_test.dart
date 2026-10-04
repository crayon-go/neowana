import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/seed.dart';
import 'package:neowana/core/theme.dart';
import 'package:neowana/data/content/mascot_lines.dart';
import 'package:neowana/data/fortune_engine.dart';
import 'package:neowana/data/profile.dart';
import 'package:neowana/widgets/character_hop.dart' show SpriteFrame;
import 'package:neowana/widgets/inyeon_sky.dart';
import 'package:neowana/widgets/mascot.dart';

void main() {
  test('모든 포즈 그림이 있고 가로세로 비율이 enum과 같다', () async {
    for (final pose in MascotPose.values) {
      final file = File(pose.asset);
      expect(file.existsSync(), isTrue, reason: pose.asset);
      final codec = await ui.instantiateImageCodec(file.readAsBytesSync());
      final image = (await codec.getNextFrame()).image;
      expect(image.width / image.height, closeTo(pose.aspect, 0.001),
          reason: pose.asset);
      expect(pose.file.startsWith(pose.who.name), isTrue, reason: pose.file);
    }
  });

  group('홈 한마디', () {
    final profile = Profile(
      name: '하늘',
      birth: DateTime(1995, 4, 12),
      gender: Gender.female,
    );
    const engine = FortuneEngine();

    test('같은 날은 같은 말, 좋은 날은 가장 높은 분야, 주의인 날은 가장 낮은 분야를 짚는다', () {
      final seen = <FortuneTier>{};
      final lines = <String>{};
      for (var d = 0; d < 200; d++) {
        final date = DateTime(2026, 1, 1).add(Duration(days: d));
        final f = engine.generate(profile, date);
        String line() => homeMascotLine(
            f,
            Seed.rng(
                birth: profile.solarBirth, date: date, category: 'mascot_home'));
        final text = line();
        expect(line(), text);
        expect(text, isNot(contains(f.headline)));
        final scores = [for (final c in f.categories) c.score]..sort();
        final tier = FortuneTier.of(f.total);
        seen.add(tier);
        lines.add(text);
        if (tier == FortuneTier.caution) {
          final worst =
              f.categories.firstWhere((c) => c.score == scores.first);
          expect(text, contains(worst.kind.label));
        } else {
          final best = f.categories.firstWhere((c) => c.score == scores.last);
          expect(text, contains('${best.score}점'));
        }
      }
      expect(seen, containsAll(FortuneTier.values));
      // 매일 보는 자리라 같은 말이 너무 자주 돌아오면 안 된다.
      expect(lines.length, greaterThan(150));
    });
  });

  testWidgets('말풍선은 이름과 말을 한 덩어리로 읽어 준다', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.build(),
      home: const Scaffold(
        body: MascotSays(pose: MascotPose.chorongPoint, text: '여기부터 적어 주세요.'),
      ),
    ));
    expect(find.text('초롱'), findsOneWidget);
    expect(find.text(keepWords('여기부터 적어 주세요.')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('여기부터 적어 주세요.')), findsOneWidget);
    expect(tester.getSize(find.byType(MascotImage)),
        const Size(104 * 344 / 480, 104));
    expect(tester.takeException(), isNull);
  });

  testWidgets('그림을 끈 로딩은 원만 돌고 타이머를 남기지 않는다', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: MascotLoading()));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.pump(MascotLoading.patience * 2);
    expect(find.byType(MascotImage), findsNothing);
  });

  group('움직임', () {
    tearDown(() {
      InyeonMotion.debugStill = true;
      MascotArt.enabled = false;
      MascotImage.debugResetPlayed();
    });

    test('시트가 앱에 들어 있고, 첫 컷이 포즈 그림에 겹치도록 놓인다', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      var total = 0;
      for (final m in MascotMotion.values) {
        final data = await rootBundle.load(m.asset);
        expect(data.lengthInBytes, inInclusiveRange(200000, 520000),
            reason: m.asset);
        total += data.lengthInBytes;
        expect(m.frames, inInclusiveRange(12, 36));
        expect(m.spec.scale, inInclusiveRange(1.0, 1.5), reason: m.name);
        expect(m.spec.left, lessThan(0));
        expect(m.spec.top, lessThan(0));
      }
      expect(total, lessThan(1500000), reason: '앱 용량');
      // 초롱은 잠금이 열리는 막(1.8초) 안에서 끝나야 한다.
      expect(MascotMotion.chorongKey.duration + MascotMotion.settle,
          lessThanOrEqualTo(const Duration(milliseconds: 1800)));
    });

    Future<void> mount(WidgetTester tester, Widget child) async {
      tester.view
        ..physicalSize = const Size(780, 1200)
        ..devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.build(),
        home: Scaffold(body: Center(child: child)),
      ));
    }

    Future<void> load(WidgetTester tester) async {
      // 시트를 읽는 데 실제 시간이 든다.
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 600)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
    }

    testWidgets('움직임이 꺼져 있으면 시트를 읽지 않는다', (tester) async {
      MascotArt.enabled = true;
      await mount(
          tester,
          const MascotImage(MascotPose.daonGood,
              height: 104,
              motion: MascotMotion.daonWave,
              motionDelay: Duration.zero));
      await load(tester);
      expect(find.byType(SpriteFrame), findsNothing);
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('한 번 움직이고 정지 포즈로 돌아오며, 자리 크기는 그대로다', (tester) async {
      MascotArt.enabled = true;
      InyeonMotion.debugStill = false;
      const motion = MascotMotion.daonWave;
      await mount(
          tester,
          const MascotImage(MascotPose.daonGood,
              height: 104, motion: motion, motionDelay: Duration.zero));
      final size = tester.getSize(find.byType(MascotImage));
      await load(tester);
      expect(find.byType(SpriteFrame), findsOneWidget);
      expect(
          tester.widget<SpriteFrame>(find.byType(SpriteFrame)).asset,
          motion.asset);
      expect(tester.getSize(find.byType(MascotImage)), size);
      await tester.pump(motion.duration + MascotMotion.settle);
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byType(SpriteFrame), findsNothing);
      final still = tester.widget<Image>(find.byType(Image));
      expect((still.image as AssetImage).assetName, MascotPose.daonGood.asset);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('같은 키는 앱을 켠 동안 한 번만 움직인다', (tester) async {
      MascotArt.enabled = true;
      InyeonMotion.debugStill = false;
      const motion = MascotMotion.yeoniCelebrate;
      Widget image(Key key) => MascotImage(MascotPose.yeoniCelebrate,
          key: key,
          height: 96,
          motion: motion,
          motionOnce: 'test-once',
          motionDelay: Duration.zero);
      await mount(tester, image(const ValueKey(1)));
      await load(tester);
      expect(find.byType(SpriteFrame), findsOneWidget);
      await tester.pump(motion.duration + MascotMotion.settle);
      await tester.pump(const Duration(milliseconds: 50));

      await mount(tester, image(const ValueKey(2)));
      await load(tester);
      expect(find.byType(SpriteFrame), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });
  });
}
