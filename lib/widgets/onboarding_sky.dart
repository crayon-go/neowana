import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../data/saju.dart';
import 'home_motion.dart';
import 'inyeon_sky.dart';
import 'ohaeng_character.dart';
import 'sky_layers.dart';

/// 첫 화면의 짧은 오프닝. 달이 떠오르고, 오행 다섯 캐릭터가 차례로 나타나 인사한다.
///
/// 앱 이름의 '너와 나'가 사람과 사람의 기운이라는 것, 그 기운을 다섯 가지 생물로 그린다는
/// 것을 글 없이 보여 준다. 끝나면 별이 반짝이고 가끔 유성이 지나가는 밤하늘이 남는다.
/// 움직임이 꺼져 있으면 처음부터 끝난 모습이다.
class OnboardingSky extends StatefulWidget {
  const OnboardingSky({super.key, this.height = 200});

  final double height;

  /// 오프닝이 끝나기까지 걸리는 시간.
  static const duration = Duration(milliseconds: 3400);

  @override
  State<OnboardingSky> createState() => _OnboardingSkyState();
}

class _OnboardingSkyState extends State<OnboardingSky>
    with SingleTickerProviderStateMixin {
  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: OnboardingSky.duration,
    value: 1,
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started || !InyeonMotion.enabledOf(context)) return;
    _started = true;
    _intro.forward(from: 0);
  }

  @override
  void dispose() {
    _intro.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final motion = InyeonMotion.enabledOf(context);
    final tone = SkyTone.of(Ohaeng.metal);
    final total = OnboardingSky.duration.inMilliseconds / 1000;
    return ExcludeSemantics(
      child: SizedBox(
        height: widget.height,
        width: double.infinity,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(Rad.card),
          child: SkyClock(
            builder: (context, clock) => AnimatedBuilder(
              animation: _intro,
              builder: (context, _) {
                final seconds = _intro.value * total;
                final moon = Curves.easeOutCubic.transform(
                  (seconds / 1.5).clamp(0.0, 1.0),
                );
                return LayoutBuilder(
                  builder: (context, c) {
                    final w = c.maxWidth;
                    final h = widget.height;
                    return Stack(
                      children: [
                        Positioned.fill(
                          child: SkyBackdrop(
                            tone: tone,
                            clock: clock,
                            intensity: 1.5,
                          ),
                        ),
                        Positioned.fill(
                          child: CustomPaint(
                            painter: StarFieldPainter(
                              seed: 'onboarding|sky',
                              clock: clock,
                              count: 44,
                            ),
                          ),
                        ),
                        Positioned.fill(
                          child: CustomPaint(
                            painter: ShootingStarPainter(clock: clock),
                          ),
                        ),
                        Positioned.fill(
                          child: CustomPaint(
                            painter: _MoonPainter(
                              rise: moon,
                              center: Offset(w * 0.5, h * 0.34),
                              radius: h * 0.17,
                            ),
                          ),
                        ),
                        for (var i = 0; i < Ohaeng.values.length; i++)
                          () {
                            final pop = Curves.easeOutBack.transform(
                              ((seconds - (1.0 + i * 0.28)) / 0.6).clamp(
                                0.0,
                                1.0,
                              ),
                            );
                            final x = w * (0.13 + 0.185 * i);
                            final y = h * 0.6 + 5 * math.pow(i - 2, 2);
                            return Positioned(
                              left: x - 22,
                              top: y,
                              child: Opacity(
                                opacity: math.min(1.0, pop * 1.6),
                                child: Transform.scale(
                                  scale: pop,
                                  alignment: Alignment.bottomCenter,
                                  child: OhaengCharacter(
                                    element: Ohaeng.values[i],
                                    seed: 'onboarding|$i',
                                    size: 44,
                                    animate: motion,
                                  ),
                                ),
                              ),
                            );
                          }(),
                      ],
                    );
                  },
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// 떠오르는 초승달. [rise]가 0이면 아래쪽 밖, 1이면 제자리.
class _MoonPainter extends CustomPainter {
  const _MoonPainter({
    required this.rise,
    required this.center,
    required this.radius,
  });

  final double rise;
  final Offset center;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final c = center + Offset(0, (1 - rise) * size.height * 0.9);
    final alpha = rise.clamp(0.0, 1.0);
    canvas.drawCircle(
      c,
      radius * 2.6,
      Paint()
        ..shader = RadialGradient(
          colors: [
            AppTheme.gold.withValues(alpha: 0.28 * alpha),
            AppTheme.gold.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: c, radius: radius * 2.6)),
    );
    final moon = Path.combine(
      PathOperation.difference,
      Path()..addOval(Rect.fromCircle(center: c, radius: radius)),
      Path()..addOval(
        Rect.fromCircle(
          center: c + Offset(radius * 0.42, -radius * 0.1),
          radius: radius * 0.86,
        ),
      ),
    );
    canvas.drawPath(
      moon,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppTheme.goldSoft, AppTheme.gold],
        ).createShader(Rect.fromCircle(center: c, radius: radius)),
    );
  }

  @override
  bool shouldRepaint(_MoonPainter old) =>
      old.rise != rise || old.center != center || old.radius != radius;
}
