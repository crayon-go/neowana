import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/seed.dart';
import 'package:neowana/core/theme.dart';
import 'package:neowana/data/content/mascot_lines.dart';
import 'package:neowana/data/fortune_engine.dart';
import 'package:neowana/data/profile.dart';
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
}
