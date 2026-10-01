import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/seed.dart';
import '../core/theme.dart';
import '../data/saju.dart';
import 'inyeon_sky.dart';
import 'sky_layers.dart';

/// 홈 맨 위의 밤하늘. 인연 지도와 같은 성운 바탕 위에 별이 반짝이고 가끔 유성이
/// 지나간다. 스크롤하면 절반 속도로 따라 올라가 깊이가 생기고, 아래로 갈수록
/// 투명해져 카드가 올라오는 자리는 예전처럼 평평한 남색이다.
class HomeSky extends StatelessWidget {
  const HomeSky({
    super.key,
    required this.dayElement,
    required this.scroll,
    this.height = 520,
  });

  /// 오늘 일진의 오행. 하늘 색을 정한다.
  final Ohaeng dayElement;
  final ScrollController scroll;
  final double height;

  @override
  Widget build(BuildContext context) {
    final tone = SkyTone.of(dayElement);
    return IgnorePointer(
      child: ExcludeSemantics(
        child: SkyClock(
          builder: (context, clock) => AnimatedBuilder(
            animation: scroll,
            builder: (context, child) {
              final offset = scroll.hasClients ? scroll.offset : 0.0;
              return Transform.translate(
                offset: Offset(0, -math.max(0.0, offset) * 0.5),
                child: child,
              );
            },
            child: SizedBox(
              height: height,
              width: double.infinity,
              child: ShaderMask(
                blendMode: BlendMode.dstIn,
                shaderCallback: (rect) => const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.white, Colors.white, Colors.transparent],
                  stops: [0, 0.55, 1],
                ).createShader(rect),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    SkyBackdrop(tone: tone, clock: clock, intensity: 1.7),
                    CustomPaint(
                      painter: StarFieldPainter(
                        seed: 'home|sky',
                        clock: clock,
                        count: 52,
                      ),
                    ),
                    CustomPaint(painter: ShootingStarPainter(clock: clock)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 유성이 나타나는 때. 60초 시계 한 바퀴에 아홉 번, 간격이 5~8초 사이에서 들쭉날쭉하다.
///
/// 시계가 60초마다 돌아 0으로 가므로 마지막 간격까지 합쳐 정확히 60초가 되게 짠다
/// (돌아가는 이음매에서 간격이 튀지 않는다). 같은 시드면 늘 같은 일정이다.
class ShootingStarSchedule {
  ShootingStarSchedule._();

  static const count = 9;
  static const minGap = 5.0;
  static const maxGap = 8.0;

  /// 각 유성이 시작하는 초(0~60). 오름차순.
  static final List<double> starts = _build();

  /// [starts]의 간격들. 마지막은 60초를 돌아 첫 유성까지의 간격이다.
  static List<double> get gaps => [
    for (var i = 0; i < count; i++)
      (i + 1 < count ? starts[i + 1] : starts[0] + SkyClock.loopSeconds) -
          starts[i],
  ];

  static List<double> _build() {
    final rng = math.Random(Seed.hashOf('shoot|schedule'));
    while (true) {
      final gaps = [
        for (var i = 0; i < count; i++)
          minGap + (maxGap - minGap) * rng.nextDouble(),
      ];
      final sum = gaps.fold<double>(0, (a, b) => a + b);
      // 합이 60에 가까운 조합만 쓰고, 남는 차이는 모든 간격에 고르게 나눈다.
      if ((sum - SkyClock.loopSeconds).abs() > 2.5) continue;
      final shift = (SkyClock.loopSeconds - sum) / count;
      final fixed = [for (final g in gaps) g + shift];
      if (fixed.any((g) => g < minGap || g > maxGap)) continue;
      final out = <double>[];
      var t = 1.0 + rng.nextDouble() * 2;
      for (final g in fixed) {
        out.add(t);
        t += g;
      }
      return out;
    }
  }
}

/// 5~8초에 한 번, 1초 남짓 하늘을 가로지르는 유성. 자리는 번째마다 고정이다.
class ShootingStarPainter extends CustomPainter {
  ShootingStarPainter({this.clock}) : super(repaint: clock);

  final Animation<double>? clock;

  /// 한 번 지나가는 데 걸리는 초.
  static const duration = 1.1;

  @override
  void paint(Canvas canvas, Size size) {
    final c = clock;
    if (c == null) return;
    final now = c.value * SkyClock.loopSeconds;
    final starts = ShootingStarSchedule.starts;
    // 지금 날고 있는 유성. 시계가 돌아가는 이음매에서는 마지막 유성이 아직 날고 있을 수 있다.
    int? index;
    double? t;
    for (var i = 0; i < starts.length; i++) {
      var elapsed = now - starts[i];
      if (elapsed < 0) elapsed += SkyClock.loopSeconds;
      if (elapsed < duration) {
        index = i;
        t = elapsed / duration;
        break;
      }
    }
    if (index == null || t == null) return;
    final rng = math.Random(Seed.hashOf('shoot|$index'));
    final start = Offset(
      size.width * (0.45 + 0.5 * rng.nextDouble()),
      size.height * (0.03 + 0.2 * rng.nextDouble()),
    );
    final dir = Offset(-0.86, 0.5 + 0.15 * rng.nextDouble());
    final unit = dir / dir.distance;
    final head = start + unit * (size.width * 0.75 * t);
    final length = 110 * math.sin(math.pi * t);
    final tail = head - unit * length;
    final fade = math.sin(math.pi * t);
    canvas.drawLine(
      tail,
      head,
      Paint()
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..shader = LinearGradient(
          colors: [
            Colors.white.withValues(alpha: 0),
            Colors.white.withValues(alpha: 0.9 * fade),
          ],
        ).createShader(Rect.fromPoints(tail, head)),
    );
    canvas.drawCircle(
      head,
      5,
      Paint()..color = AppTheme.goldSoft.withValues(alpha: 0.35 * fade),
    );
    canvas.drawCircle(
      head,
      1.8,
      Paint()..color = Colors.white.withValues(alpha: fade),
    );
  }

  @override
  bool shouldRepaint(ShootingStarPainter old) => old.clock != clock;
}

/// 처음 그려질 때 아래에서 살짝 떠오르며 나타난다. [index]가 클수록 늦게 시작한다.
/// 움직임이 꺼져 있으면 그냥 [child]다. 한 번 재생하면 끝이라 다시 그려도 반복하지 않는다.
class StaggerIn extends StatefulWidget {
  const StaggerIn({super.key, required this.index, required this.child});

  final int index;
  final Widget child;

  static const step = Duration(milliseconds: 70);
  static const duration = Duration(milliseconds: 560);
  static const maxIndex = 9;

  @override
  State<StaggerIn> createState() => _StaggerInState();
}

class _StaggerInState extends State<StaggerIn>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration:
        StaggerIn.duration +
        StaggerIn.step * math.min(widget.index, StaggerIn.maxIndex),
  );
  late final Animation<double> _curve = CurvedAnimation(
    parent: _controller,
    curve: Interval(
      StaggerIn.step.inMilliseconds *
          math.min(widget.index, StaggerIn.maxIndex) /
          (StaggerIn.duration.inMilliseconds +
              StaggerIn.step.inMilliseconds *
                  math.min(widget.index, StaggerIn.maxIndex)),
      1,
      curve: Curves.easeOutCubic,
    ),
  );
  late final Animation<Offset> _slide = Tween(
    begin: const Offset(0, 0.06),
    end: Offset.zero,
  ).animate(_curve);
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
    // 끝난 뒤에도 같은 위젯 구조를 지킨다. 감싸던 것을 걷어내면 안쪽 화면의 상태가
    // 새로 만들어져(총운 링이 0부터 다시 차오르는 식으로) 두 번 움직인다.
    return FadeTransition(
      opacity: _curve,
      child: SlideTransition(position: _slide, child: widget.child),
    );
  }
}

/// 하단 탭을 바꿀 때 새 화면이 살짝 떠오르며 나타난다. [active]가 되는 순간 한 번.
class TabFade extends StatefulWidget {
  const TabFade({super.key, required this.active, required this.child});

  final bool active;
  final Widget child;

  @override
  State<TabFade> createState() => _TabFadeState();
}

class _TabFadeState extends State<TabFade> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
    value: 1,
  );
  late final Animation<double> _curve = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOutCubic,
  );
  late final Animation<double> _opacity = Tween(
    begin: 0.35,
    end: 1.0,
  ).animate(_curve);
  late final Animation<Offset> _slide = Tween(
    begin: const Offset(0, 0.02),
    end: Offset.zero,
  ).animate(_curve);

  @override
  void didUpdateWidget(TabFade old) {
    super.didUpdateWidget(old);
    if (widget.active && !old.active && InyeonMotion.enabledOf(context)) {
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
    // 구조를 바꾸지 않는다 — 안쪽 화면의 상태(스크롤·입력)가 탭 전환에 사라지면 안 된다.
    return FadeTransition(
      opacity: _opacity,
      child: SlideTransition(position: _slide, child: widget.child),
    );
  }
}

/// 탭 아이콘이 선택되는 순간 통통 튄다. 선택 아이콘이 새로 만들어질 때 한 번.
class PopIn extends StatefulWidget {
  const PopIn({super.key, required this.child});

  final Widget child;

  @override
  State<PopIn> createState() => _PopInState();
}

class _PopInState extends State<PopIn> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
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
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) => Transform.scale(
        scale: 0.55 + 0.45 * Curves.easeOutBack.transform(_controller.value),
        child: child,
      ),
    );
  }
}
