import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/lang.dart';
import '../core/theme.dart';

/// 총운 점수를 보여주는 원형 게이지.
///
/// 첫 화면에서 가장 크고 눈에 띄는 요소다. 스토어 스크린샷의 주인공이기도
/// 하므로 애니메이션으로 채워지게 만들어 "결과가 방금 계산된" 느낌을 준다.
class ScoreRing extends StatefulWidget {
  const ScoreRing({
    super.key,
    required this.score,
    required this.label,
    this.size = 200,
  });

  final int score;
  final String label;
  final double size;

  @override
  State<ScoreRing> createState() => _ScoreRingState();
}

class _ScoreRingState extends State<ScoreRing> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    duration: const Duration(milliseconds: 1100),
    vsync: this,
  );

  late final Animation<double> _progress = CurvedAnimation(
    parent: _controller,
    // easeOutCubic은 빠르게 시작해 부드럽게 멈춘다. 게이지가 "차오르는"
    // 느낌에 가장 잘 맞는 커브다.
    curve: Curves.easeOutCubic,
  );

  @override
  void initState() {
    super.initState();
    _controller.forward();
  }

  @override
  void didUpdateWidget(ScoreRing oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.score != widget.score) {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = AppTheme.tierColor(widget.score);
    // 작은 게이지(140~160)에서는 숫자도 같이 줄어야 원 안에 들어간다.
    final numberSize = widget.size * 0.27;

    return AnimatedBuilder(
      animation: _progress,
      builder: (context, _) {
        final t = _progress.value;
        return SizedBox(
          width: widget.size,
          height: widget.size,
          child: CustomPaint(
            painter: _RingPainter(fraction: widget.score / 100 * t, color: color),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    widget.label,
                    style: TextStyle(
                      color: color,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.6,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        '${(widget.score * t).round()}',
                        style: TextStyle(
                          color: AppTheme.text,
                          fontSize: numberSize,
                          fontWeight: FontWeight.w700,
                          height: 1,
                          letterSpacing: -2,
                        ),
                      ),
                      const SizedBox(width: 2),
                      Text(
                        tr('점'),
                        style: const TextStyle(
                          color: AppTheme.textDim,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.fraction, required this.color});

  final double fraction;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 12.0;
    final rect = Rect.fromLTWH(0, 0, size.width, size.height).deflate(stroke / 2);
    const start = -math.pi / 2; // 12시 방향에서 시작

    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = AppTheme.inkLift;

    canvas.drawArc(rect, start, math.pi * 2, false, track);

    if (fraction <= 0) return;

    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..shader = SweepGradient(
        startAngle: 0,
        endAngle: math.pi * 2,
        colors: [color.withValues(alpha: 0.45), color],
        transform: const GradientRotation(start),
      ).createShader(rect);

    canvas.drawArc(rect, start, math.pi * 2 * fraction, false, arc);
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.fraction != fraction || old.color != color;
}
