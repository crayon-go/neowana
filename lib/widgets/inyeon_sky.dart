import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/lang.dart';
import '../core/seed.dart';
import '../core/theme.dart';
import '../data/compatibility.dart' show compatMaxScore, compatMinScore;
import '../data/relation_role.dart';
import '../data/saju.dart';
import 'ohaeng_character.dart';
import 'relation_map.dart' show MapNode;

/// 인연 지도의 움직임 스위치.
class InyeonMotion {
  InyeonMotion._();

  /// 테스트 전역에서 true(`test/flutter_test_config.dart`) — 무한 애니메이션은
  /// `pumpAndSettle`을 끝내지 못한다.
  static bool debugStill = false;

  static bool enabledOf(BuildContext context) =>
      !debugStill && !(MediaQuery.maybeDisableAnimationsOf(context) ?? false);
}

/// 지도 전체가 공유하는 60초 시계. 빛 입자·별·캐릭터 주기를 전부 60초의
/// 약수로 잡아서 한 바퀴가 돌아 0으로 돌아갈 때 튀는 장면이 없다.
/// 움직임이 꺼져 있으면 컨트롤러를 만들지 않고 null을 넘긴다.
class SkyClock extends StatefulWidget {
  const SkyClock({super.key, required this.builder});

  final Widget Function(BuildContext context, Animation<double>? clock) builder;

  static const loopSeconds = 60.0;

  @override
  State<SkyClock> createState() => _SkyClockState();
}

class _SkyClockState extends State<SkyClock> with TickerProviderStateMixin {
  AnimationController? _controller;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final on = InyeonMotion.enabledOf(context);
    if (on && _controller == null) {
      _controller = AnimationController(
          vsync: this,
          duration: Duration(seconds: SkyClock.loopSeconds.toInt()))
        ..repeat();
    } else if (!on && _controller != null) {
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

/// [period]초 주기의 0~1 위상.
double loopPhase(Animation<double> clock, double period, double offset) {
  final v = clock.value * SkyClock.loopSeconds / period + offset;
  return v - v.floorToDouble();
}

/// [reveal] 구간 [from]~[to]를 0~1로 펴고 [curve]를 입힌다. reveal이 null이면 1.
double revealStep(
  Animation<double>? reveal,
  double from,
  double to, [
  Curve curve = Curves.easeOutCubic,
]) {
  if (reveal == null) return 1;
  final t = ((reveal.value - from) / (to - from)).clamp(0.0, 1.0);
  return curve.transform(t);
}

/// 밤하늘 카드 배경.
const skyDecoration = BoxDecoration(
  gradient: LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF1B1E4A), Color(0xFF0F1028)],
  ),
  borderRadius: BorderRadius.all(Radius.circular(Rad.card)),
  border: Border.fromBorderSide(BorderSide(color: Color(0x1FE3B778))),
);

/// 섹터 색. 두 지도와 목록·시트가 같은 색을 쓴다.
Color sectorTint(RelationSector sector) => switch (sector) {
      RelationSector.benefactor => AppTheme.gold,
      RelationSector.nurture => AppTheme.tierGood,
      RelationSector.peer => AppTheme.tierFair,
      RelationSector.drive => AppTheme.goldSoft,
      RelationSector.challenge => AppTheme.tierCaution,
    };

/// 반짝이는 별. 자리는 [seed]로 고정이라 화면을 다시 열어도 같은 하늘이다.
class StarFieldPainter extends CustomPainter {
  StarFieldPainter({required this.seed, this.clock, this.count = 46})
      : super(repaint: clock);

  final String seed;
  final Animation<double>? clock;
  final int count;

  static const _periods = [3.0, 4.0, 5.0, 6.0];

  @override
  void paint(Canvas canvas, Size size) {
    final rng = math.Random(Seed.hashOf('sky|$seed'));
    final paint = Paint();
    for (var i = 0; i < count; i++) {
      final x = rng.nextDouble() * size.width;
      final y = rng.nextDouble() * size.height;
      final r = 0.6 + rng.nextDouble() * 1.0;
      final base = 0.18 + rng.nextDouble() * 0.45;
      final period = _periods[rng.nextInt(_periods.length)];
      final offset = rng.nextDouble();
      final c = clock;
      final alpha = c == null
          ? base * 0.8
          : base *
              (0.45 + 0.55 * (0.5 + 0.5 * math.sin(2 * math.pi * loopPhase(c, period, offset))));
      paint.color = Colors.white.withValues(alpha: alpha);
      canvas.drawCircle(Offset(x, y), r, paint);
    }
  }

  @override
  bool shouldRepaint(StarFieldPainter old) =>
      old.seed != seed || old.clock != clock || old.count != count;
}

/// 사람과 사람 사이의 선 하나. [from]에서 [to]로 기운이 흐른다.
class FlowLink {
  const FlowLink({
    required this.from,
    required this.to,
    required this.color,
    required this.seed,
    this.bend = 0,
    this.both = false,
    this.faint = false,
    this.pulses = 1,
  });

  final Offset from;
  final Offset to;
  final Color color;

  /// 주기와 시작 위상의 재료.
  final String seed;

  /// 선 길이 대비 휘는 정도. 부호가 휘는 쪽.
  final double bend;

  /// 서로 주고받는 사이 — 양쪽으로 빛이 오간다.
  final bool both;

  /// 빈자리로 가는 선. 흐리게 그리고 빛은 없다.
  final bool faint;

  /// 한 주기에 지나가는 빛 개수. 궁합이 좋은 날은 둘.
  final int pulses;

  Offset get control {
    final mid = (from + to) / 2;
    final d = to - from;
    return mid + Offset(-d.dy, d.dx) * bend;
  }

  Offset at(double t) {
    final c = control;
    final u = 1 - t;
    return from * (u * u) + c * (2 * u * t) + to * (t * t);
  }

  Offset tangentAt(double t) {
    final c = control;
    return (c - from) * (2 * (1 - t)) + (to - c) * (2 * t);
  }
}

/// 선과, 선을 따라 흐르는 빛. 움직임이 꺼져 있으면 빛 대신 끝에 작은
/// 화살촉만 남아 방향을 알린다.
class FlowPainter extends CustomPainter {
  FlowPainter({required this.links, this.clock, this.reveal})
      : super(repaint: Listenable.merge([clock, reveal]));

  final List<FlowLink> links;
  final Animation<double>? clock;

  /// 처음 열릴 때 선이 하나씩 그려지는 시계. null이면 다 그려진 상태.
  final Animation<double>? reveal;

  static const _periods = [2.5, 3.0, 3.75, 4.0];

  @override
  void paint(Canvas canvas, Size size) {
    for (final (i, link) in links.indexed) {
      // 선은 사람이 태어난 뒤에 하나씩 그려진다.
      final start = 0.3 + 0.4 * i / math.max(1, links.length);
      final drawn = revealStep(reveal, start, start + 0.3);
      if (drawn <= 0) continue;
      final c = link.control;
      final full = Path()
        ..moveTo(link.from.dx, link.from.dy)
        ..quadraticBezierTo(c.dx, c.dy, link.to.dx, link.to.dy);
      final path = drawn >= 1
          ? full
          : (() {
              final metric = full.computeMetrics().first;
              return metric.extractPath(0, metric.length * drawn);
            })();
      // 선 둘레의 은은한 번짐. 블러 없이 굵은 반투명 선을 겹친다.
      if (!link.faint) {
        for (final (width, alpha) in [(7.0, 0.05), (3.6, 0.09)]) {
          canvas.drawPath(
            path,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = width
              ..strokeCap = StrokeCap.round
              ..color = link.color.withValues(alpha: alpha),
          );
        }
      }
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..strokeCap = StrokeCap.round
          ..color = link.color.withValues(alpha: link.faint ? 0.14 : 0.42),
      );
      if (drawn < 1) continue;
      final head = Paint()
        ..color = link.color.withValues(alpha: link.faint ? 0.18 : 0.6);
      _head(canvas, link.to, link.tangentAt(1), head);
      if (link.both) _head(canvas, link.from, -link.tangentAt(0), head);

      final clock = this.clock;
      if (clock == null || link.faint) continue;
      final h = Seed.hashOf('flow|${link.seed}');
      final period = _periods[h % _periods.length];
      final offset = ((h >> 3) % 100) / 100;
      for (var k = 0; k < link.pulses; k++) {
        final u = loopPhase(clock, period, offset + k / link.pulses);
        _comet(canvas, link, u, false);
        if (link.both) {
          final back = loopPhase(clock, period, offset + 0.5 + k / link.pulses);
          _comet(canvas, link, back, true);
        }
      }
    }
  }

  /// 꼬리를 끌며 지나가는 빛. [reverse]면 to에서 from으로.
  void _comet(Canvas canvas, FlowLink link, double u, bool reverse) {
    for (var j = 5; j >= 0; j--) {
      final back = (u - j * 0.02).clamp(0.0, 1.0);
      final at = link.at(reverse ? 1 - back : back);
      final fade = math.sin(math.pi * u) * (1 - j / 6);
      if (j == 0) {
        _pulse(canvas, at, u, link.color);
      } else {
        canvas.drawCircle(
          at,
          2.4 - j * 0.3,
          Paint()..color = link.color.withValues(alpha: 0.5 * fade),
        );
      }
    }
  }

  void _pulse(Canvas canvas, Offset p, double u, Color color) {
    final fade = math.sin(math.pi * u);
    canvas.drawCircle(p, 7, Paint()..color = color.withValues(alpha: 0.28 * fade));
    canvas.drawCircle(p, 2.8, Paint()..color = color.withValues(alpha: fade));
    canvas.drawCircle(
        p, 1.3, Paint()..color = Colors.white.withValues(alpha: 0.9 * fade));
  }

  void _head(Canvas canvas, Offset tip, Offset direction, Paint paint) {
    if (direction.distance == 0) return;
    final angle = direction.direction;
    const len = 7.0;
    const spread = 0.5;
    canvas.drawPath(
      Path()
        ..moveTo(tip.dx, tip.dy)
        ..lineTo(tip.dx - len * math.cos(angle - spread),
            tip.dy - len * math.sin(angle - spread))
        ..lineTo(tip.dx - len * math.cos(angle + spread),
            tip.dy - len * math.sin(angle + spread))
        ..close(),
      paint,
    );
  }

  @override
  bool shouldRepaint(FlowPainter old) =>
      old.links != links || old.clock != clock || old.reveal != reveal;
}

/// 궁합이 좋을수록 밝은 후광. 0~1.
double glowOf(int score) =>
    ((score - compatMinScore) / (compatMaxScore - compatMinScore)).clamp(0.0, 1.0);

/// 둥실 떠 있는 캐릭터와 후광. 캐릭터 크기는 [size]이고 후광은 그 밖으로
/// 번진다(자리 계산은 캐릭터 크기로만 한다).
class FloatingCharacterPainter extends CustomPainter {
  FloatingCharacterPainter({
    required this.element,
    required this.seed,
    this.clock,
    this.halo,
    this.glow = 0.5,
    this.ring,
  })  : look = CharacterLook.of(element, seed),
        super(repaint: clock);

  final Ohaeng element;
  final String seed;
  final Animation<double>? clock;
  final Color? halo;
  final double glow;
  final Color? ring;
  final CharacterLook look;

  static const _period = 4.0;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final center = Offset(size.width / 2, size.height / 2);
    // 궁합이 아주 좋은 날은 후광이 숨을 쉰다.
    final pulse = clock;
    final breath = (pulse == null || glow < 0.75)
        ? 0.0
        : 0.5 + 0.5 * math.sin(2 * math.pi * loopPhase(pulse, 3.0, look.phaseOffset));
    if (halo case final tint?) {
      final r = s * (0.78 + 0.22 * glow + 0.1 * breath);
      canvas.drawCircle(
        center,
        r,
        Paint()
          ..shader = RadialGradient(colors: [
            tint.withValues(alpha: 0.12 + 0.34 * glow + 0.1 * breath),
            tint.withValues(alpha: 0),
          ]).createShader(Rect.fromCircle(center: center, radius: r)),
      );
    }
    final c = clock;
    final phase = c == null ? 0.0 : loopPhase(c, _period, look.phaseOffset);
    final lift = c == null ? 0.0 : 3.5 * (0.5 - 0.5 * math.cos(2 * math.pi * phase));
    canvas.save();
    canvas.translate(0, -lift);
    OhaengPainter(look: look, phase: phase, ring: ring).paint(canvas, size);
    canvas.restore();
  }

  @override
  bool shouldRepaint(FloatingCharacterPainter old) =>
      old.element != element ||
      old.seed != seed ||
      old.clock != clock ||
      old.halo != halo ||
      old.glow != glow ||
      old.ring != ring;
}

/// 지도 위의 한 사람 — 후광, 떠 있는 캐릭터, 이름표. 누르면 [onTap].
class PersonStar extends StatelessWidget {
  const PersonStar({
    super.key,
    required this.node,
    required this.face,
    required this.width,
    required this.onTap,
    this.clock,
    this.label,
  });

  final MapNode node;
  final double face;
  final double width;
  final ValueChanged<MapNode> onTap;
  final Animation<double>? clock;

  /// 이름표 글자. 없으면 전체 이름(넘치면 말줄임).
  final String? label;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: ValueKey('map-person-${node.id}'),
        borderRadius: BorderRadius.circular(Rad.inner),
        onTap: () => onTap(node),
        child: _Pressable(
          child: SizedBox(
            width: width,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CustomPaint(
                  size: Size.square(face),
                  painter: FloatingCharacterPainter(
                    element: node.card.gan.ohaeng,
                    seed: node.id,
                    clock: clock,
                    halo: sectorTint(node.relation.sector),
                    glow: glowOf(node.relation.score),
                  ),
                ),
                const SizedBox(height: Sp.xs),
                NamePill(label ??
                    (node.isMe
                        ? tr('{name}(나)', {'name': node.displayName})
                        : node.displayName)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 누르는 동안 살짝 눌렸다가 통통 튀며 돌아온다.
class _Pressable extends StatefulWidget {
  const _Pressable({required this.child});

  final Widget child;

  @override
  State<_Pressable> createState() => _PressableState();
}

class _PressableState extends State<_Pressable> {
  bool _down = false;

  void _set(bool down) {
    if (_down != down) setState(() => _down = down);
  }

  @override
  Widget build(BuildContext context) => Listener(
        onPointerDown: (_) => _set(true),
        onPointerUp: (_) => _set(false),
        onPointerCancel: (_) => _set(false),
        child: AnimatedScale(
          scale: _down ? 0.88 : 1,
          duration: Duration(milliseconds: _down ? 90 : 320),
          curve: _down ? Curves.easeOut : Curves.easeOutBack,
          child: widget.child,
        ),
      );
}

class NamePill extends StatelessWidget {
  const NamePill(this.label, {super.key, this.strong = false});

  final String label;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: AppTheme.ink.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(Rad.pill),
        border: strong
            ? Border.all(color: AppTheme.gold.withValues(alpha: 0.5))
            : null,
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.center,
        style: (strong ? text.labelLarge : text.labelMedium)!
            .copyWith(color: strong ? AppTheme.goldSoft : AppTheme.text),
      ),
    );
  }
}

/// 가운데 인물. 달처럼 은은한 금빛 후광 위에 떠 있다.
class CenterMoon extends StatelessWidget {
  const CenterMoon({
    super.key,
    required this.element,
    required this.seed,
    required this.label,
    required this.size,
    this.clock,
  });

  final Ohaeng element;
  final String seed;
  final String label;
  final double size;
  final Animation<double>? clock;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        CustomPaint(
          size: Size.square(size),
          painter: FloatingCharacterPainter(
            element: element,
            seed: seed,
            clock: clock,
            halo: AppTheme.goldSoft,
            glow: 1,
            ring: AppTheme.gold,
          ),
        ),
        const SizedBox(height: Sp.xs),
        NamePill(label, strong: true),
      ],
    );
  }
}
