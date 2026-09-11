import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../core/seed.dart';
import '../core/theme.dart';
import '../data/relation_role.dart';

/// 지도 위에서 나와 사람 사이를 오가는 기운.
///
/// 섹터 제목("나를 돕는 인연")은 읽어야 안다. 입자가 **어느 쪽으로 흐르는지**는
/// 읽지 않아도 보인다 — 사주의 생(生)이 원래 '기운을 준다'는 뜻이므로 은유도 맞다.
///
/// | 섹터 | 방향 | 입자 |
/// |---|---|---|
/// | 나를 돕는(benefactor) | 상대 → 나 | 상대 오행 색 |
/// | 내가 돕는(nurture) | 나 → 상대 | 내 오행 색 |
/// | 함께 가는(peer) | 양방향 | 두 색이 서로 지나침 |
/// | 내가 이끄는(drive) | 나 → 상대 | 금색 짧은 획 |
/// | 나를 키우는(challenge) | 상대 → 나 | 차분한 보라, 드물게 |
///
/// 점수가 높을수록 입자가 많다. 거리(점수)와 같은 정보지만 "많이 흐른다"가
/// "가깝다"보다 직관적이다.
class EnergyFlow extends StatelessWidget {
  const EnergyFlow({
    super.key,
    required this.size,
    required this.lines,
    this.idle = true,
  });

  final double size;
  final List<FlowLine> lines;
  final bool idle;

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (!idle || reduce) {
      return CustomPaint(
        size: Size.square(size),
        painter: EnergyFlowPainter(lines: lines, t: 0.3),
      );
    }
    // 노드 진입 애니메이션(0.5~1.3초)이 끝날 무렵 서서히 나타난다.
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 1400),
      curve: Curves.easeIn,
      builder: (context, fade, child) => Opacity(opacity: fade, child: child),
      child: Animate(
        onPlay: (c) => c.repeat(),
        effects: [
          CustomEffect(
            duration: 2800.ms,
            builder: (context, t, _) => CustomPaint(
              size: Size.square(size),
              painter: EnergyFlowPainter(lines: lines, t: t),
            ),
          ),
        ],
      ),
    );
  }
}

/// 나(from)와 사람(to) 사이 한 줄기.
class FlowLine {
  const FlowLine({
    required this.id,
    required this.from,
    required this.to,
    required this.sector,
    required this.score,
    required this.mine,
    required this.theirs,
  });

  /// 위상 시드. 줄기마다 입자가 어긋나 있어야 파도처럼 보이지 않는다.
  final String id;

  /// 내 캐릭터 가장자리.
  final Offset from;

  /// 상대 캐릭터 가장자리.
  final Offset to;
  final RelationSector sector;
  final int score;

  /// 내 오행 색(모르면 금색)과 상대 오행 색.
  final Color mine;
  final Color theirs;
}

class EnergyFlowPainter extends CustomPainter {
  EnergyFlowPainter({required this.lines, required this.t});

  final List<FlowLine> lines;

  /// 0~1 한 주기. 입자는 주기마다 정확히 한 번 왕복하므로 이어 붙어도 튀지 않는다.
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    for (final line in lines) {
      _paintLine(canvas, line);
    }
  }

  void _paintLine(Canvas canvas, FlowLine line) {
    final phase = (Seed.hashOf('flow|${line.id}') % 1000) / 1000;
    // 점수가 높을수록 많이 — 단, 점수가 높으면 줄기도 짧아지므로 24px에 하나를
    // 넘지 않게 한다. 안 그러면 짧은 줄기가 점선처럼 꽉 찬다.
    final wanted = 2 + (line.score >= 65 ? 1 : 0) + (line.score >= 80 ? 1 : 0);
    final fit = ((line.to - line.from).distance / 24).floor();
    final count = math.min(wanted, math.max(1, fit));

    // 흐름의 방향과 색.
    final (Offset a, Offset b, Color color) = switch (line.sector) {
      RelationSector.benefactor => (line.to, line.from, line.theirs),
      RelationSector.nurture => (line.from, line.to, line.mine),
      RelationSector.drive => (line.from, line.to, AppTheme.gold),
      RelationSector.challenge => (line.to, line.from, AppTheme.tierCaution),
      RelationSector.peer => (line.from, line.to, line.mine),
    };

    // 길 — 아주 옅게. 입자가 없으면 보이지 않을 정도.
    canvas.drawLine(
      line.from,
      line.to,
      Paint()
        ..color = color.withValues(alpha: 0.10)
        ..strokeWidth = 1,
    );

    switch (line.sector) {
      case RelationSector.peer:
        // 반은 이쪽으로, 반은 저쪽으로 — 두 색이 서로를 지나친다.
        _particles(canvas, a, b, line.mine, count ~/ 2 + 1, phase, dash: false);
        _particles(canvas, b, a, line.theirs, count ~/ 2 + 1, phase + 0.5, dash: false);
      case RelationSector.drive:
        _particles(canvas, a, b, color, count, phase, dash: true);
      case RelationSector.challenge:
        // 단련은 드물고 조용하다.
        _particles(canvas, a, b, color, math.max(1, count - 1), phase, dash: false, dim: 0.7);
      default:
        _particles(canvas, a, b, color, count, phase, dash: false);
    }
  }

  void _particles(
    Canvas canvas,
    Offset a,
    Offset b,
    Color color,
    int count,
    double phase, {
    required bool dash,
    double dim = 1,
  }) {
    final dir = (b - a);
    final len = dir.distance;
    if (len < 1) return;
    final unit = dir / len;

    for (var k = 0; k < count; k++) {
      final u = (t + phase + k / count) % 1.0;
      final pos = a + dir * u;
      // 양 끝에서 사라지고 가운데서 가장 밝다.
      final glow = math.sin(u * math.pi);
      final alpha = (0.15 + 0.75 * glow) * dim;

      if (dash) {
        canvas.drawLine(
          pos - unit * 3.5,
          pos + unit * 3.5,
          Paint()
            ..color = color.withValues(alpha: alpha)
            ..strokeWidth = 2.2
            ..strokeCap = StrokeCap.round,
        );
      } else {
        // 뒤에 옅은 꼬리를 남겨 움직이는 방향이 정지 화면에서도 읽힌다.
        canvas.drawCircle(pos - unit * 4, 1.4, Paint()..color = color.withValues(alpha: alpha * 0.35));
        canvas.drawCircle(pos, 2.4, Paint()..color = color.withValues(alpha: alpha));
        canvas.drawCircle(pos, 5, Paint()..color = color.withValues(alpha: alpha * 0.18));
      }
    }
  }

  @override
  bool shouldRepaint(EnergyFlowPainter old) => old.t != t || old.lines != lines;
}
