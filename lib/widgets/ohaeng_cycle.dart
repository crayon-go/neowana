import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/lang.dart';
import '../core/theme.dart';
import '../data/saju.dart';
import 'inyeon_sky.dart';

/// 오행 상생 고리. 목→화→토→금→수→목, 앞의 것이 뒤의 것을 살려주는 순서로
/// 다섯 구슬을 오각형에 놓고, 기운이 그 순서로 흐른다.
///
/// 구슬이 차오른 정도는 내 사주에 그 오행이 몇 개 있는지다. **하나도 없는 오행은
/// 구슬이 비어 점선으로 그려지고, 거기서 나가는 선에는 기운이 흐르지 않는다** — 사주에서
/// '없는 오행'이 해설의 핵심이라, 끊긴 고리로 한눈에 보인다.
class OhaengCycle extends StatefulWidget {
  const OhaengCycle({
    super.key,
    required this.balance,
    required this.colors,
    required this.self,
  });

  final OhaengBalance balance;
  final Map<Ohaeng, Color> colors;

  /// 내 일간의 오행. 금빛 테두리로 '나'를 알린다.
  final Ohaeng self;

  /// 상생 순서(시계 방향). 위에서 시작한다.
  static const order = [
    Ohaeng.wood,
    Ohaeng.fire,
    Ohaeng.earth,
    Ohaeng.metal,
    Ohaeng.water,
  ];

  /// 구슬이 차오르는 비율. 하나면 조금, 넷 이상이면 가득.
  static double levelOf(int count) =>
      count <= 0 ? 0 : (0.25 + 0.75 * (count - 1) / 3).clamp(0.25, 1.0);

  @override
  State<OhaengCycle> createState() => _OhaengCycleState();
}

class _OhaengCycleState extends State<OhaengCycle>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fill = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
    value: 1,
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started || !InyeonMotion.enabledOf(context)) return;
    _started = true;
    _fill.forward(from: 0);
  }

  @override
  void dispose() {
    _fill.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final b = widget.balance;
    return Semantics(
      container: true,
      label: tr('오행 상생 순환, {counts}', {
        'counts': [
          for (final e in OhaengCycle.order)
            tr('{element} {n}개', {'element': e.label, 'n': b[e]}),
        ].join(', '),
      }),
      child: ExcludeSemantics(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final w = math.min(constraints.maxWidth, 320.0);
            final h = w * 0.94;
            final center = Offset(w / 2, h * 0.52);
            final ring = w * 0.33;
            final r = w * 0.085;
            Offset at(int i) {
              final a = -math.pi / 2 + i * 2 * math.pi / 5;
              return center + Offset(math.cos(a), math.sin(a)) * ring;
            }

            final links = <FlowLink>[
              for (var i = 0; i < 5; i++)
                () {
                  final from = at(i);
                  final to = at((i + 1) % 5);
                  final dir = (to - from) / (to - from).distance;
                  final source = OhaengCycle.order[i];
                  final n = b[source];
                  return FlowLink(
                    from: from + dir * (r + 8),
                    to: to - dir * (r + 10),
                    color: widget.colors[source]!,
                    seed: 'cycle|${source.name}',
                    bend: 0.12,
                    faint: n == 0,
                    pulses: n >= 3 ? 2 : 1,
                  );
                }(),
            ];

            // heightFactor: 세로가 넉넉한 곳에서도 고리 높이만큼만 차지한다.
            return Center(
              heightFactor: 1,
              child: SizedBox(
                width: w,
                height: h,
                child: SkyClock(
                  builder: (context, clock) => Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned.fill(
                        child: CustomPaint(
                          painter: FlowPainter(links: links, clock: clock),
                        ),
                      ),
                      for (var i = 0; i < 5; i++) ...[
                        () {
                          final e = OhaengCycle.order[i];
                          final p = at(i);
                          final count = b[e];
                          final isSelf = e == widget.self;
                          return Positioned(
                            left: p.dx - r - 24,
                            top: p.dy - r,
                            width: 2 * r + 48,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                SizedBox.square(
                                  dimension: 2 * r,
                                  child: AnimatedBuilder(
                                    animation: _fill,
                                    builder: (context, child) => CustomPaint(
                                      painter: _OrbPainter(
                                        color: widget.colors[e]!,
                                        level:
                                            OhaengCycle.levelOf(count) *
                                            Curves.easeOutCubic.transform(
                                              ((_fill.value * 1.4 - i * 0.08)
                                                  .clamp(0.0, 1.0)),
                                            ),
                                        present: count > 0,
                                        isSelf: isSelf,
                                        clock: clock,
                                        seed: i,
                                      ),
                                      child: child,
                                    ),
                                    child: Center(
                                      child: Text(
                                        '$count',
                                        style: t.titleMedium?.copyWith(
                                          color: count == 0
                                              ? AppTheme.textDim
                                              : AppTheme.text,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: Sp.xs),
                                Text(
                                  isSelf
                                      ? tr('{element}({hanja}) · 나',
                                          {'element': e.label, 'hanja': e.hanja})
                                      : '${e.label}(${e.hanja})',
                                  maxLines: 1,
                                  softWrap: false,
                                  overflow: TextOverflow.visible,
                                  style: t.labelMedium?.copyWith(
                                    color: isSelf
                                        ? AppTheme.goldSoft
                                        : count == 0
                                        ? AppTheme.textDim
                                        : AppTheme.text,
                                  ),
                                ),
                              ],
                            ),
                          );
                        }(),
                      ],
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// 구슬 하나. 차오른 물결, 테두리, 후광. 비어 있으면 점선이다.
class _OrbPainter extends CustomPainter {
  _OrbPainter({
    required this.color,
    required this.level,
    required this.present,
    required this.isSelf,
    required this.seed,
    this.clock,
  }) : super(repaint: clock);

  final Color color;
  final double level;
  final bool present;
  final bool isSelf;
  final int seed;
  final Animation<double>? clock;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    final c = Offset(r, r);
    if (present) {
      canvas.drawCircle(
        c,
        r * 1.7,
        Paint()
          ..shader = RadialGradient(
            colors: [color.withValues(alpha: 0.2), color.withValues(alpha: 0)],
          ).createShader(Rect.fromCircle(center: c, radius: r * 1.7)),
      );
    }
    canvas.drawCircle(c, r, Paint()..color = AppTheme.inkLift);
    if (present && level > 0) {
      canvas.save();
      canvas.clipPath(
        Path()..addOval(Rect.fromCircle(center: c, radius: r - 1)),
      );
      final top = size.height * (1 - level);
      final phase =
          (clock == null ? seed * 0.7 : loopPhase(clock!, 5, seed * 0.17)) *
          2 *
          math.pi;
      final wave = Path()..moveTo(0, size.height);
      for (var x = 0.0; x <= size.width; x += 2) {
        wave.lineTo(
          x,
          top + math.sin(x / size.width * 2 * math.pi * 1.5 + phase) * 2.2,
        );
      }
      wave
        ..lineTo(size.width, size.height)
        ..close();
      canvas.drawPath(
        wave,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              color.withValues(alpha: 0.95),
              color.withValues(alpha: 0.55),
            ],
          ).createShader(Offset.zero & size),
      );
      canvas.restore();
    }
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = color.withValues(alpha: present ? 0.95 : 0.4);
    if (present) {
      canvas.drawCircle(c, r - 1, edge);
    } else {
      const dashes = 18;
      for (var i = 0; i < dashes; i++) {
        canvas.drawArc(
          Rect.fromCircle(center: c, radius: r - 1),
          i * 2 * math.pi / dashes,
          math.pi / dashes * 0.9,
          false,
          edge,
        );
      }
    }
    if (isSelf) {
      canvas.drawCircle(
        c,
        r + 5,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = AppTheme.gold.withValues(alpha: 0.9),
      );
    }
  }

  @override
  bool shouldRepaint(_OrbPainter old) =>
      old.color != color ||
      old.level != level ||
      old.present != present ||
      old.isSelf != isSelf ||
      old.clock != clock;
}
