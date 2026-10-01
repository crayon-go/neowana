import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/seed.dart';
import '../core/theme.dart';
import 'inyeon_sky.dart' show InyeonMotion;

/// 기념·공개 순간에 한 번 터지는 금빛 가루. 카드 위에 겹쳐 그리고 터치는 막지 않는다.
///
/// 움직임이 꺼져 있으면(접근성·테스트) 아무것도 하지 않고 [child]만 보인다.
/// 한 번 재생하면 그리기도 멈춘다.
class CelebrationBurst extends StatefulWidget {
  const CelebrationBurst({
    super.key,
    required this.child,
    this.origin = const Alignment(0, -0.35),
    this.bursts = 1,
    this.strength = 1,
    this.delay = const Duration(milliseconds: 250),
  });

  final Widget child;

  /// 터지는 자리. 카드 안의 상대 위치.
  final Alignment origin;

  /// 몇 번 이어서 터지는지. 신년처럼 크게 축하할 때 늘린다.
  final int bursts;

  /// 가루의 양과 세기 배수.
  final double strength;

  /// 화면이 뜬 뒤 터지기까지 기다리는 시간.
  final Duration delay;

  static const total = Duration(milliseconds: 2600);

  @override
  State<CelebrationBurst> createState() => _CelebrationBurstState();
}

class _CelebrationBurstState extends State<CelebrationBurst>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: CelebrationBurst.total + widget.delay,
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started || !InyeonMotion.enabledOf(context)) return;
    _started = true;
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_started) return widget.child;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        widget.child,
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedBuilder(
              animation: _controller,
              builder: (context, _) {
                if (_controller.isCompleted) return const SizedBox.shrink();
                final t =
                    ((_controller.value * _controller.duration!.inMilliseconds -
                                widget.delay.inMilliseconds) /
                            CelebrationBurst.total.inMilliseconds)
                        .clamp(0.0, 1.0);
                return CustomPaint(
                  painter: BurstPainter(
                    progress: t,
                    origin: widget.origin,
                    bursts: widget.bursts,
                    strength: widget.strength,
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

/// 위로 솟았다가 떨어지는 가루·색종이·반짝임.
class BurstPainter extends CustomPainter {
  const BurstPainter({
    required this.progress,
    required this.origin,
    required this.bursts,
    required this.strength,
  });

  final double progress;
  final Alignment origin;
  final int bursts;
  final double strength;

  static const _palette = [
    AppTheme.gold,
    AppTheme.goldSoft,
    Color(0xFFFFFFFF),
    AppTheme.tierGood,
    Color(0xFFF2A0B8),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0) return;
    final base = Offset(
      size.width * (origin.x + 1) / 2,
      size.height * (origin.y + 1) / 2,
    );
    final count = (28 * strength).round();
    for (var b = 0; b < bursts; b++) {
      // 터지는 때를 어긋나게 하고 자리도 조금씩 옮긴다.
      final start = b * 0.22;
      final t = ((progress - start) / (1 - start * 1.2)).clamp(0.0, 1.0);
      if (t <= 0) continue;
      final rng = math.Random(Seed.hashOf('burst|$b'));
      final shift = bursts == 1
          ? Offset.zero
          : Offset(
              (b - (bursts - 1) / 2) * size.width * 0.26,
              b.isOdd ? -14 : 0,
            );
      final at = base + shift;
      for (var i = 0; i < count; i++) {
        final angle = -math.pi / 2 + (rng.nextDouble() - 0.5) * math.pi * 1.25;
        final speed =
            (0.5 + rng.nextDouble() * 0.9) * size.height * 0.9 * strength;
        final spin = rng.nextDouble() * 2 * math.pi;
        final color = _palette[rng.nextInt(_palette.length)];
        final kind = rng.nextInt(5);
        final gravity = size.height * 1.5;
        final p =
            at +
            Offset(
              math.cos(angle) * speed * t,
              math.sin(angle) * speed * t + gravity * t * t * 0.5,
            );
        final fade = math.pow(1 - t, 0.8).toDouble();
        final paint = Paint()..color = color.withValues(alpha: 0.95 * fade);
        switch (kind) {
          case 0 || 1:
            canvas.drawCircle(p, 2.2 + rng.nextDouble() * 2, paint);
          case 2 || 3:
            canvas.save();
            canvas.translate(p.dx, p.dy);
            canvas.rotate(spin + t * 9);
            canvas.drawRRect(
              RRect.fromRectAndRadius(
                const Rect.fromLTWH(-3.5, -1.6, 7, 3.2),
                const Radius.circular(1),
              ),
              paint,
            );
            canvas.restore();
          default:
            final arm = 3 + rng.nextDouble() * 2.5;
            final line = Paint()
              ..color = Colors.white.withValues(alpha: 0.9 * fade)
              ..strokeWidth = 1
              ..strokeCap = StrokeCap.round;
            canvas.drawLine(p - Offset(arm, 0), p + Offset(arm, 0), line);
            canvas.drawLine(p - Offset(0, arm), p + Offset(0, arm), line);
        }
      }
    }
  }

  @override
  bool shouldRepaint(BurstPainter old) =>
      old.progress != progress ||
      old.origin != origin ||
      old.bursts != bursts ||
      old.strength != strength;
}

/// 한 번 폴짝 뛴다. 캐릭터가 축하하는 느낌. 움직임이 꺼져 있으면 가만히 있다.
class JumpOnce extends StatefulWidget {
  const JumpOnce({
    super.key,
    required this.child,
    this.height = 18,
    this.delay = const Duration(milliseconds: 350),
  });

  final Widget child;
  final double height;
  final Duration delay;

  @override
  State<JumpOnce> createState() => _JumpOnceState();
}

class _JumpOnceState extends State<JumpOnce>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900) + widget.delay,
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started || !InyeonMotion.enabledOf(context)) return;
    _started = true;
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// 0~1 중 큰 폴짝 하나와 작은 폴짝 하나.
  double _lift(double t) {
    if (t < 0.6) return math.sin(math.pi * t / 0.6);
    return 0.35 * math.sin(math.pi * (t - 0.6) / 0.4);
  }

  @override
  Widget build(BuildContext context) {
    if (!_started) return widget.child;
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        final ms = _controller.value * _controller.duration!.inMilliseconds;
        final t = ((ms - widget.delay.inMilliseconds) / 900).clamp(0.0, 1.0);
        final lift = _lift(t);
        // 착지할 때 살짝 납작해진다.
        final squash = t > 0 && t < 1
            ? 1 - 0.06 * (1 - lift) * (t > 0.5 ? 1 : 0)
            : 1.0;
        return Transform.translate(
          offset: Offset(0, -widget.height * lift),
          child: Transform.scale(
            scaleY: squash,
            alignment: Alignment.bottomCenter,
            child: child,
          ),
        );
      },
    );
  }
}
