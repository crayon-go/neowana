import 'dart:ui' show PictureRecorder;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/theme.dart';
import 'package:neowana/data/saju.dart';
import 'package:neowana/widgets/ohaeng_character.dart';

/// 오행 캐릭터. 그림이라 눈으로 봐야 하지만, **같은 사람은 언제나 같은 얼굴**이라는
/// 성질과 다섯 종족·여러 크기·애니메이션 위상 전 구간에서 예외 없이 그려진다는
/// 것은 테스트로 잡을 수 있다.
void main() {
  test('생김새는 시드로 고정된다 — 같은 시드면 같은 얼굴, 다른 시드면 대체로 다른 얼굴', () {
    final a = CharacterLook.of(Ohaeng.wood, 'uid-1');
    final b = CharacterLook.of(Ohaeng.wood, 'uid-1');
    expect(a.eyeStyle, b.eyeStyle);
    expect(a.blush, b.blush);
    expect(a.accessory, b.accessory);
    expect(a.phaseOffset, b.phaseOffset);

    // 100명을 뽑으면 눈 모양 세 가지가 전부 나와야 한다(변주가 실제로 있다).
    final styles = {
      for (var i = 0; i < 100; i++) CharacterLook.of(Ohaeng.fire, 'u$i').eyeStyle,
    };
    expect(styles, {0, 1, 2});
  });

  test('다섯 종족 × 크기 × 위상 전 구간이 예외 없이 그려진다', () {
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);
    for (final e in Ohaeng.values) {
      for (final size in [24.0, 30.0, 40.0, 60.0, 96.0]) {
        for (var k = 0; k <= 20; k++) {
          for (final ring in [null, AppTheme.gold]) {
            OhaengPainter(
              look: CharacterLook.of(e, 'p$k'),
              phase: k / 20,
              ring: ring,
              dashedRing: k.isEven,
              sparkle: k % 3 == 0,
            ).paint(canvas, Size.square(size));
          }
        }
      }
    }
    recorder.endRecording().dispose();
  });

  testWidgets('animate: false면 애니메이션이 없어 pumpAndSettle이 끝난다', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.build(),
      home: const Scaffold(
        body: Center(
          child: OhaengCharacter(
            element: Ohaeng.water,
            seed: 'x',
            size: 48,
            animate: false,
            ring: AppTheme.tierGood,
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.byType(OhaengCharacter), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('animate: true면 프레임마다 다시 그려진다(둥실거림)', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.build(),
      home: const Scaffold(
        body: Center(
          child: OhaengCharacter(element: Ohaeng.fire, seed: 'y', size: 48),
        ),
      ),
    ));
    // 화면에는 Scaffold 등의 CustomPaint도 있으므로 우리 painter만 골라낸다.
    OhaengPainter painter() => find
        .byType(CustomPaint)
        .evaluate()
        .map((e) => (e.widget as CustomPaint).painter)
        .whereType<OhaengPainter>()
        .single;

    // Animate는 첫 프레임이 그려진 뒤 컨트롤러를 시작하므로 한 프레임 먼저 밀어준다.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final first = painter().phase;
    await tester.pump(const Duration(milliseconds: 900));
    expect(painter().phase, isNot(first));
    expect(tester.takeException(), isNull);
  });
}
