import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../core/seed.dart';
import '../core/theme.dart';
import '../data/content/inyeon_story.dart';
import '../data/relation_role.dart';
import '../data/saju.dart';
import 'inyeon_sky.dart';

/// 인연 지도 하늘을 겹겹이 쌓는 조각들.
///
/// 아래에서 위로: 오늘의 하늘 색 → 성운·오로라 그림(천천히 흐름) → 방향별 분위기
/// → 관계선 → 사람 → 가운데 나의 궤도. 거리에는 아무 뜻도 싣지 않는다. 방향별
/// 분위기는 기운이 흐르는 쪽(들어옴·나감·서로)을 그대로 따라 움직여서, 이름표를
/// 읽지 않아도 그 자리가 어떤 관계인지 느껴지게 한다.

/// 바탕 그림을 깔지 말지. 테스트에서는 그림 디코딩이 가짜 시계를 못 넘으므로
/// `test/flutter_test_config.dart`에서 끈다.
class SkyImages {
  SkyImages._();
  static bool enabled = true;
}

/// 오늘 일진의 오행이 정하는 하늘 색. 모두 어두운 남색 계열이라 캐릭터 색이
/// 묻히지 않는다.
class SkyTone {
  const SkyTone({
    required this.top,
    required this.bottom,
    required this.glow,
    required this.aurora,
  });

  final Color top;
  final Color bottom;

  /// 성운 사이로 번지는 빛.
  final Color glow;

  /// 오로라 그림이 비치는 정도 0~1.
  final double aurora;

  static SkyTone of(Ohaeng day) => switch (day) {
    Ohaeng.wood => const SkyTone(
      top: Color(0xFF14404A),
      bottom: Color(0xFF0B1A28),
      glow: Color(0xFF4FB08A),
      aurora: 0.55,
    ),
    Ohaeng.fire => const SkyTone(
      top: Color(0xFF42204A),
      bottom: Color(0xFF180D24),
      glow: Color(0xFFE2745A),
      aurora: 0.0,
    ),
    Ohaeng.earth => const SkyTone(
      top: Color(0xFF3C3040),
      bottom: Color(0xFF181229),
      glow: Color(0xFFE2B871),
      aurora: 0.18,
    ),
    Ohaeng.metal => const SkyTone(
      top: Color(0xFF2B3766),
      bottom: Color(0xFF10142F),
      glow: Color(0xFFCBD3E2),
      aurora: 0.22,
    ),
    Ohaeng.water => const SkyTone(
      top: Color(0xFF153273),
      bottom: Color(0xFF0A1231),
      glow: Color(0xFF5B9BE0),
      aurora: 0.4,
    ),
  };
}

/// 캐릭터와 같은 오행 대표색.
Color ohaengTint(Ohaeng e) => switch (e) {
  Ohaeng.wood => const Color(0xFF86CFA0),
  Ohaeng.fire => const Color(0xFFF2996C),
  Ohaeng.earth => const Color(0xFFE2B871),
  Ohaeng.metal => const Color(0xFFCBD3E2),
  Ohaeng.water => const Color(0xFF7FB5E8),
};

/// 하늘 바탕. 색 → 성운 그림 → 오로라 그림 → 번지는 빛.
class SkyBackdrop extends StatelessWidget {
  const SkyBackdrop({
    super.key,
    required this.tone,
    this.clock,
    this.intensity = 1,
  });

  /// 성운·오로라 그림이 비치는 배수. 지도는 1, 글자가 적은 곳은 더 짙게 쓴다.
  final double intensity;

  final SkyTone tone;
  final Animation<double>? clock;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color.lerp(tone.top, tone.bottom, 0.2)!, tone.bottom],
            ),
          ),
        ),
        if (SkyImages.enabled) ...[
          _Drift(
            clock: clock,
            period: 60,
            dx: 16,
            dy: 10,
            offset: 0,
            child: _SkyImage(
              'assets/sky/nebula.webp',
              opacity: (0.165 * intensity).clamp(0.0, 1.0),
            ),
          ),
          if (tone.aurora > 0)
            _Drift(
              clock: clock,
              period: 30,
              dx: 22,
              dy: 6,
              offset: 0.3,
              child: _SkyImage(
                'assets/sky/aurora.webp',
                opacity: (tone.aurora * 0.44 * intensity).clamp(0.0, 1.0),
              ),
            ),
        ],
        CustomPaint(
          painter: _GlowPainter(tone: tone, clock: clock),
        ),
        // 가장자리를 눌러 가운데가 또렷하게 떠 보이게 한다. 뿌옇지 않게.
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              radius: 0.95,
              colors: [Colors.transparent, tone.bottom.withValues(alpha: 0.66)],
              stops: const [0.45, 1],
            ),
          ),
        ),
      ],
    );
  }
}

class _SkyImage extends StatelessWidget {
  const _SkyImage(this.asset, {required this.opacity});

  final String asset;
  final double opacity;

  @override
  Widget build(BuildContext context) => Image.asset(
    asset,
    fit: BoxFit.cover,
    opacity: AlwaysStoppedAnimation(opacity),
    gaplessPlayback: true,
    excludeFromSemantics: true,
    errorBuilder: (_, _, _) => const SizedBox.shrink(),
  );
}

/// 그림을 1.25배로 키워 두고 천천히 흘려서 깊이를 만든다. 주기는 60초의 약수.
class _Drift extends StatelessWidget {
  const _Drift({
    required this.clock,
    required this.period,
    required this.dx,
    required this.dy,
    required this.offset,
    required this.child,
  });

  final Animation<double>? clock;
  final double period;
  final double dx;
  final double dy;
  final double offset;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final clock = this.clock;
    Widget shifted(double x, double y) => Transform.translate(
      offset: Offset(x, y),
      child: Transform.scale(scale: 1.25, child: child),
    );
    return RepaintBoundary(
      child: clock == null
          ? shifted(0, 0)
          : AnimatedBuilder(
              animation: clock,
              builder: (_, _) {
                final t = 2 * math.pi * loopPhase(clock, period, offset);
                return shifted(dx * math.sin(t), dy * math.cos(t));
              },
            ),
    );
  }
}

/// 성운 그림 위로 번지는 빛 두 덩이.
class _GlowPainter extends CustomPainter {
  _GlowPainter({required this.tone, this.clock}) : super(repaint: clock);

  final SkyTone tone;
  final Animation<double>? clock;

  @override
  void paint(Canvas canvas, Size size) {
    final c = clock;
    for (var i = 0; i < 2; i++) {
      final t = c == null ? i * 0.5 : loopPhase(c, i == 0 ? 60 : 30, i * 0.4);
      final a = 2 * math.pi * t;
      final center = Offset(
        size.width * (0.3 + 0.4 * i + 0.08 * math.sin(a)),
        size.height * (0.22 + 0.5 * i + 0.05 * math.cos(a)),
      );
      final r = size.shortestSide * (0.75 - 0.1 * i);
      canvas.drawCircle(
        center,
        r,
        Paint()
          ..shader = RadialGradient(
            colors: [
              tone.glow.withValues(alpha: (0.1 - 0.03 * i) * 0.55),
              tone.glow.withValues(alpha: 0),
            ],
          ).createShader(Rect.fromCircle(center: center, radius: r)),
      );
    }
  }

  @override
  bool shouldRepaint(_GlowPainter old) =>
      old.tone != tone || old.clock != clock;
}

/// 방향별 분위기. 기운이 흐르는 쪽으로 움직인다.
///
/// | 방향 | 흐름 | 분위기 |
/// |---|---|---|
/// | 나를 돕는 | 들어옴 | 위에서 내려오는 금빛 빛줄기와 가루 |
/// | 내가 돕는 | 나감 | 초록 반딧불이 바깥으로 |
/// | 함께 가는 | 서로 | 나란히 흐르는 푸른 물결 |
/// | 내가 이끄는 | 나감 | 빠르게 튀어 나가는 불씨 |
/// | 나를 키우는 | 들어옴 | 천천히 도는 보랏빛 안개 |
class ZoneMoodPainter extends CustomPainter {
  ZoneMoodPainter({
    required this.center,
    required this.inner,
    required this.radius,
    required this.angleOf,
    required this.half,
    required this.strength,
    this.clock,
  }) : super(repaint: clock);

  final Offset center;
  final double inner;
  final double radius;
  final double Function(RelationSector) angleOf;

  /// 한 방향이 차지하는 부채꼴 반각.
  final double half;

  /// 방향별 세기. 사람이 있는 방향을 더 또렷하게.
  final Map<RelationSector, double> strength;
  final Animation<double>? clock;

  @override
  void paint(Canvas canvas, Size size) {
    for (final s in RelationSector.values) {
      final k = strength[s] ?? 1;
      if (k <= 0) continue;
      final a = angleOf(s);
      final axis = Offset(math.cos(a), math.sin(a));
      final across = Offset(-axis.dy, axis.dx);
      switch (s) {
        case RelationSector.benefactor:
          _rays(canvas, axis, across, k);
          _dust(canvas, s, axis, across, k, tint: AppTheme.gold, count: 7);
        case RelationSector.nurture:
          _dust(
            canvas,
            s,
            axis,
            across,
            k,
            tint: AppTheme.tierGood,
            count: 7,
            glow: 7,
            period: 8,
          );
        case RelationSector.peer:
          _waves(canvas, axis, across, k);
        case RelationSector.drive:
          _embers(canvas, s, axis, across, k);
        case RelationSector.challenge:
          _fog(canvas, s, axis, across, k);
      }
    }
  }

  double _phase(String key, double period) {
    final c = clock;
    final h = Seed.hashOf(key);
    final offset = (h % 1000) / 1000;
    return c == null ? offset : loopPhase(c, period, offset);
  }

  /// 축을 따라 [u](0=나 쪽, 1=바깥)와 가로로 [lateral](-1~1, 부채꼴 폭 비율).
  Offset _at(Offset axis, Offset across, double u, double lateral) {
    final dist = inner + (radius - inner) * u;
    return center +
        axis * dist +
        across * (lateral * dist * math.tan(half) * 0.8);
  }

  void _rays(Canvas canvas, Offset axis, Offset across, double k) {
    final c = clock;
    for (var i = 0; i < 3; i++) {
      final sway = c == null
          ? 0.0
          : math.sin(2 * math.pi * loopPhase(c, 12, i / 3)) * 0.12;
      final far = _at(axis, across, 1.0, (i - 1) * 0.7 + sway);
      final nearA = _at(axis, across, 0.22, (i - 1) * 0.7 - 0.12);
      final nearB = _at(axis, across, 0.22, (i - 1) * 0.7 + 0.12);
      canvas.drawPath(
        Path()
          ..moveTo(far.dx, far.dy)
          ..lineTo(nearA.dx, nearA.dy)
          ..lineTo(nearB.dx, nearB.dy)
          ..close(),
        Paint()
          ..shader = ui.Gradient.linear(far, (nearA + nearB) / 2, [
            AppTheme.gold.withValues(alpha: 0.18 * k * 0.775),
            AppTheme.gold.withValues(alpha: 0),
          ]),
      );
    }
  }

  void _dust(
    Canvas canvas,
    RelationSector s,
    Offset axis,
    Offset across,
    double k, {
    required Color tint,
    required int count,
    double glow = 6,
    double period = 7,
  }) {
    final inward = flowOf(s) == FlowDirection.inward;
    for (var i = 0; i < count; i++) {
      final p = _phase('dust|${s.name}|$i', period + (i % 3));
      final u = inward ? 1 - p : p;
      final lateral = ((Seed.hashOf('lat|${s.name}|$i') % 200) - 100) / 100;
      final at = _at(axis, across, 0.12 + 0.86 * u, lateral);
      final fade = math.sin(math.pi * p);
      canvas.drawCircle(
        at,
        glow * 0.8,
        Paint()..color = tint.withValues(alpha: 0.16 * fade * k * 0.55),
      );
      canvas.drawCircle(
        at,
        1.7,
        Paint()..color = tint.withValues(alpha: 0.85 * fade * k),
      );
    }
  }

  void _waves(Canvas canvas, Offset axis, Offset across, double k) {
    const tint = Color(0xFF8FB4E8);
    for (var line = 0; line < 2; line++) {
      final shift = _phase('wave|$line', 9);
      final path = Path();
      for (var i = 0; i <= 24; i++) {
        final u = 0.15 + 0.8 * i / 24;
        final wobble = math.sin(2 * math.pi * (u * 1.6 - shift + line * 0.25));
        final p = _at(axis, across, u, (line - 0.5) * 0.9 + wobble * 0.16);
        i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..strokeCap = StrokeCap.round
          ..color = tint.withValues(alpha: 0.26 * k),
      );
    }
  }

  void _embers(
    Canvas canvas,
    RelationSector s,
    Offset axis,
    Offset across,
    double k,
  ) {
    for (var i = 0; i < 6; i++) {
      final p = _phase('ember|$i', 3 + (i % 3) * 0.5);
      final lateral = ((Seed.hashOf('lat|${s.name}|$i') % 200) - 100) / 100;
      final head = _at(axis, across, 0.12 + 0.86 * p, lateral);
      final tail = _at(
        axis,
        across,
        0.12 + 0.86 * math.max(0.0, p - 0.07),
        lateral,
      );
      final fade = math.sin(math.pi * p);
      canvas.drawLine(
        tail,
        head,
        Paint()
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round
          ..color = AppTheme.goldSoft.withValues(alpha: 0.7 * fade * k),
      );
      canvas.drawCircle(
        head,
        4.5,
        Paint()..color = AppTheme.goldSoft.withValues(alpha: 0.18 * fade * k),
      );
    }
  }

  void _fog(
    Canvas canvas,
    RelationSector s,
    Offset axis,
    Offset across,
    double k,
  ) {
    const tint = Color(0xFFB79CE8);
    for (var i = 0; i < 3; i++) {
      final a = 2 * math.pi * _phase('fog|$i', 30);
      final at = _at(
        axis,
        across,
        0.42 + 0.22 * i,
        math.sin(a) * 0.5 + (i - 1) * 0.25,
      );
      final r = 46.0 + 10 * i;
      canvas.drawCircle(
        at,
        r,
        Paint()
          ..shader = RadialGradient(
            colors: [
              tint.withValues(alpha: 0.2 * k * 0.55),
              tint.withValues(alpha: 0),
            ],
          ).createShader(Rect.fromCircle(center: at, radius: r)),
      );
    }
  }

  @override
  bool shouldRepaint(ZoneMoodPainter old) =>
      old.center != center ||
      old.radius != radius ||
      old.clock != clock ||
      old.strength != strength;
}

/// 가운데 나를 도는 작은 빛과, 오늘 일진이 나를 스치는 파동.
class CenterOrbitPainter extends CustomPainter {
  CenterOrbitPainter({
    required this.center,
    required this.radius,
    required this.tint,
    required this.ripple,
    this.clock,
  }) : super(repaint: clock);

  final Offset center;

  /// 캐릭터 반지름. 빛은 그 바깥을 돈다.
  final double radius;

  /// 내 오행 색.
  final Color tint;

  /// 오늘 일진 오행 색. 파동이 이 색으로 퍼진다.
  final Color ripple;
  final Animation<double>? clock;

  static const _orbs = 6;

  @override
  void paint(Canvas canvas, Size size) {
    final c = clock;
    for (var i = 0; i < _orbs; i++) {
      final base = i / _orbs;
      final t = c == null ? base : loopPhase(c, 15, base);
      final a = 2 * math.pi * t;
      final wobble = 1 + 0.1 * math.sin(2 * math.pi * (t * 3 + base));
      final at =
          center +
          Offset(math.cos(a), math.sin(a) * 0.78) * (radius * 1.35 * wobble);
      final twinkle = c == null
          ? 0.7
          : 0.5 + 0.5 * math.sin(2 * math.pi * loopPhase(c, 5, base));
      canvas.drawCircle(
        at,
        5,
        Paint()..color = tint.withValues(alpha: 0.14 * twinkle),
      );
      canvas.drawCircle(
        at,
        1.8,
        Paint()..color = Colors.white.withValues(alpha: 0.55 + 0.4 * twinkle),
      );
    }
    if (c == null) return;
    for (var k = 0; k < 2; k++) {
      final u = loopPhase(c, 6, k * 0.5);
      final r = radius * (0.9 + 1.6 * u);
      canvas.drawCircle(
        center,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = ripple.withValues(alpha: 0.32 * (1 - u) * (1 - u)),
      );
    }
  }

  @override
  bool shouldRepaint(CenterOrbitPainter old) =>
      old.center != center ||
      old.radius != radius ||
      old.tint != tint ||
      old.ripple != ripple ||
      old.clock != clock;
}

/// 처음 열릴 때 한 번 재생하는 등장 시계(0→1, 2.4초). 움직임이 꺼져 있으면
/// 컨트롤러를 만들지 않고 null을 넘긴다 — 받는 쪽은 null을 '다 나타남'으로 본다.
class MapReveal extends StatefulWidget {
  const MapReveal({super.key, required this.builder});

  final Widget Function(BuildContext context, Animation<double>? reveal)
  builder;

  static const duration = Duration(milliseconds: 2400);

  @override
  State<MapReveal> createState() => _MapRevealState();
}

class _MapRevealState extends State<MapReveal>
    with SingleTickerProviderStateMixin {
  AnimationController? _controller;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (InyeonMotion.enabledOf(context) && _controller == null) {
      _controller = AnimationController(
        vsync: this,
        duration: MapReveal.duration,
      )..forward();
    } else if (!InyeonMotion.enabledOf(context) && _controller != null) {
      _controller!.dispose();
      _controller = null;
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _controller);
}

/// 사람이 별처럼 태어난다 — 작게 시작해 살짝 넘쳤다가 자리 잡는다.
class StarBirth extends StatelessWidget {
  const StarBirth({
    super.key,
    required this.reveal,
    required this.from,
    required this.child,
  });

  final Animation<double>? reveal;
  final double from;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final reveal = this.reveal;
    if (reveal == null) return child;
    return AnimatedBuilder(
      animation: reveal,
      child: child,
      builder: (_, child) {
        final grow = revealStep(reveal, from, from + 0.3, Curves.easeOutBack);
        final fade = revealStep(reveal, from, from + 0.18, Curves.easeOut);
        return Opacity(
          opacity: fade,
          child: Transform.scale(scale: 0.2 + 0.8 * grow, child: child),
        );
      },
    );
  }
}
