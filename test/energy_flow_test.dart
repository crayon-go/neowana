import 'dart:ui' show PictureRecorder;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/theme.dart';
import 'package:neowana/data/relation_role.dart';
import 'package:neowana/widgets/energy_flow.dart';

/// 기운 흐름. 다섯 섹터·점수 구간·위상 전부에서 예외 없이 그려지고,
/// 입자 수는 점수에 따라 늘어야 한다(그게 이 장치의 존재 이유다).
void main() {
  FlowLine line(RelationSector s, int score) => FlowLine(
        id: 'p-${s.name}-$score',
        from: const Offset(160, 160),
        to: const Offset(40, 60),
        sector: s,
        score: score,
        mine: AppTheme.gold,
        theirs: AppTheme.tierGood,
      );

  test('다섯 섹터 × 점수 × 위상 전 구간이 예외 없이 그려진다', () {
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);
    for (final s in RelationSector.values) {
      for (final score in [40, 52, 65, 80, 97]) {
        for (var k = 0; k <= 10; k++) {
          EnergyFlowPainter(lines: [line(s, score)], t: k / 10)
              .paint(canvas, const Size.square(320));
        }
      }
    }
    // 길이 0인 줄기(같은 자리)도 죽지 않는다.
    EnergyFlowPainter(
      lines: const [
        FlowLine(
          id: 'zero',
          from: Offset(10, 10),
          to: Offset(10, 10),
          sector: RelationSector.peer,
          score: 70,
          mine: AppTheme.gold,
          theirs: AppTheme.gold,
        ),
      ],
      t: 0.5,
    ).paint(canvas, const Size.square(320));
    recorder.endRecording().dispose();
  });

  testWidgets('idle: false면 정지 프레임 하나만 그려 pumpAndSettle이 끝난다', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.build(),
      home: Scaffold(
        body: EnergyFlow(
          size: 320,
          idle: false,
          lines: [line(RelationSector.benefactor, 88)],
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.byType(EnergyFlow), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
