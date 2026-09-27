import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/seed.dart';
import '../core/theme.dart';
import '../data/content/inyeon_story.dart';
import '../data/relation_role.dart';
import '../data/saju_card.dart';
import 'inyeon_sky.dart';
import 'relation_layout.dart';
import 'relation_map.dart' show MapNode;

/// 별자리 인연 지도. 다섯 방향에 사람을 흩뿌리고, 가운데(나)에 가까울수록
/// 오늘 궁합이 좋다. 선 위의 빛이 기운이 흐르는 쪽으로 움직인다.
class ConstellationMap extends StatelessWidget {
  const ConstellationMap({
    super.key,
    required this.centerLabel,
    required this.centerCard,
    required this.nodes,
    required this.onTapNode,
    this.onExpand,
  });

  final String centerLabel;
  final SajuCard centerCard;
  final List<MapNode> nodes;
  final ValueChanged<MapNode> onTapNode;
  final VoidCallback? onExpand;

  static const _me = 64.0;
  static const _minRadius = 96.0;

  /// 방향 순서. 위(받는 쪽)부터 시계방향으로 함께·주는·이끄는·키우는.
  /// 라벨이 네 모서리에 가도록 주고받기 짝을 옆자리로 떨어뜨렸다.
  static const _slotOf = <RelationSector, int>{
    RelationSector.benefactor: 0,
    RelationSector.peer: 1,
    RelationSector.nurture: 2,
    RelationSector.drive: 3,
    RelationSector.challenge: 4,
  };

  static double angleOf(RelationSector sector) =>
      -math.pi / 2 + _slotOf[sector]! * 2 * math.pi / 5;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final w = math.min(constraints.maxWidth, 520.0);
      final h = w * 1.2;
      // 위쪽 가운데 이름표만큼 중심을 살짝 내린다.
      final center = Offset(w / 2, h / 2 + w * 0.03);
      final rim = w / 2 * 1.05;
      final byId = {for (final n in nodes) n.id: n};
      final layout = layoutRelationMap(
        people: [
          for (final n in byId.values)
            MapPerson(id: n.id, sector: n.relation.sector, score: n.relation.score)
        ],
        rim: rim,
        angleOf: angleOf,
        minRadius: _minRadius,
      );
      final rMin = math.max(rim * 0.34, _minRadius);
      final rMax = math.max(rMin, rim * 0.80);
      final face = layout.chipSize;
      // 이름표는 앞 세 글자만 — 말줄임표보다 알아보기 쉽고 이웃과 덜 겹친다.
      final starW = math.max(layout.minSeparation - 2, 56.0);

      final counts = <RelationSector, int>{};
      for (final n in byId.values) {
        counts[n.relation.sector] = (counts[n.relation.sector] ?? 0) + 1;
      }

      final placed = <({MapNode node, Offset at})>[];
      final links = <FlowLink>[];
      for (final spot in layout.spots) {
        final node = byId[spot.id]!;
        final o = spot.offset;
        final at = center + Offset(o.dx, o.dy);
        placed.add((node: node, at: at));
        final toMe = center - at;
        final dir = toMe / toMe.distance;
        // 이름표가 얼굴 아래에 붙으므로, 가운데가 아래쪽이면 이름표 밑에서 선을 뗀다.
        final pillGap = dir.dy > 0.3 ? 24 * dir.dy : 0.0;
        final nodeEdge = at + dir * (face / 2 + 6 + pillGap);
        final meEdge = center - dir * (_me / 2 + 8);
        final flow = flowOf(node.relation.sector);
        final h = Seed.hashOf('bend|${node.id}');
        links.add(FlowLink(
          from: flow == FlowDirection.outward ? meEdge : nodeEdge,
          to: flow == FlowDirection.outward ? nodeEdge : meEdge,
          color: sectorTint(node.relation.sector),
          seed: 'star|${node.id}',
          bend: h.isEven ? 0.1 : -0.1,
          both: flow == FlowDirection.both,
          pulses: node.relation.score >= 80 ? 2 : 1,
        ));
      }

      final text = Theme.of(context).textTheme;
      final hidden = layout.hidden.length;
      return ExcludeSemantics(
        child: Center(
          child: SizedBox(
            width: w,
            child: Column(
              children: [
                SkyClock(
                  builder: (context, clock) => GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onExpand,
                    child: DecoratedBox(
                      decoration: skyDecoration,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(Rad.card),
                        child: SizedBox(
                          width: w,
                          height: h,
                          child: Stack(
                            children: [
                              Positioned.fill(
                                child: CustomPaint(
                                  painter: StarFieldPainter(
                                      seed: 'star|$centerLabel', clock: clock),
                                ),
                              ),
                              Positioned.fill(
                                child: CustomPaint(
                                  painter: _BackdropPainter(
                                    center: center,
                                    rings: [rMin, (rMin + rMax) / 2, rMax],
                                    outer: rim * 1.2,
                                  ),
                                ),
                              ),
                              Positioned.fill(
                                child: CustomPaint(
                                    painter:
                                        FlowPainter(links: links, clock: clock)),
                              ),
                              for (final s in RelationSector.values)
                                _label(s, counts[s] ?? 0, w, h),
                              Positioned(
                                left: center.dx - 60,
                                width: 120,
                                top: center.dy - _me / 2,
                                child: CenterMoon(
                                  element: centerCard.gan.ohaeng,
                                  seed: 'center|$centerLabel',
                                  label: centerLabel,
                                  size: _me,
                                  clock: clock,
                                ),
                              ),
                              for (final p in placed)
                                Positioned(
                                  left: p.at.dx - starW / 2,
                                  top: p.at.dy - face / 2,
                                  width: starW,
                                  child: PersonStar(
                                    node: p.node,
                                    face: face,
                                    width: starW,
                                    onTap: onTapNode,
                                    clock: clock,
                                    label: shortName(p.node),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (hidden > 0) ...[
                  const SizedBox(height: Sp.sm),
                  Text('+$hidden명은 아래 목록에서 볼 수 있어요',
                      style: text.bodySmall),
                ],
              ],
            ),
          ),
        ),
      );
    });
  }

  static String shortName(MapNode node) {
    final name = node.displayName.characters.take(3).toString().trim();
    return node.isMe ? '$name(나)' : name;
  }

  /// 방향 이름표. 위쪽 가운데와 네 모서리에 둬서 사람 이름과 안 겹친다.
  Widget _label(RelationSector sector, int count, double w, double h) {
    const inset = Sp.md;
    final pill = _SectorPill(sector: sector, count: count);
    return switch (_slotOf[sector]!) {
      0 => Positioned(
          left: 0, right: 0, top: inset, child: Center(child: pill)),
      1 => Positioned(right: inset, top: inset, child: pill),
      2 => Positioned(right: inset, bottom: inset, child: pill),
      3 => Positioned(left: inset, bottom: inset, child: pill),
      _ => Positioned(left: inset, top: inset, child: pill),
    };
  }
}

class _SectorPill extends StatelessWidget {
  const _SectorPill({required this.sector, required this.count});

  final RelationSector sector;
  final int count;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final tint = sectorTint(sector);
    final faint = count == 0;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Sp.sm, vertical: 3),
      decoration: BoxDecoration(
        color: AppTheme.ink.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(Rad.pill),
        border: Border.all(color: tint.withValues(alpha: faint ? 0.2 : 0.55)),
      ),
      child: Text(
        '${sectorShort[sector]} $count',
        style: text.labelMedium!.copyWith(
            color: faint ? AppTheme.textDim : tint),
      ),
    );
  }
}

/// 점선 고리(궁합 거리)와 다섯 방향의 은은한 부채꼴.
class _BackdropPainter extends CustomPainter {
  _BackdropPainter({
    required this.center,
    required this.rings,
    required this.outer,
  });

  final Offset center;
  final List<double> rings;
  final double outer;

  @override
  void paint(Canvas canvas, Size size) {
    const half = math.pi / 5;
    for (final s in RelationSector.values) {
      final a = ConstellationMap.angleOf(s);
      final rect = Rect.fromCircle(center: center, radius: outer);
      canvas.drawArc(
        rect,
        a - half,
        half * 2,
        true,
        Paint()
          ..shader = RadialGradient(colors: [
            sectorTint(s).withValues(alpha: 0.08),
            sectorTint(s).withValues(alpha: 0),
          ]).createShader(rect),
      );
      final edge = Offset(math.cos(a + half), math.sin(a + half));
      canvas.drawLine(
        center + edge * rings.first * 0.7,
        center + edge * outer,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.04)
          ..strokeWidth = 1,
      );
    }
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = AppTheme.goldSoft.withValues(alpha: 0.10);
    for (final r in rings) {
      const dashes = 72;
      for (var i = 0; i < dashes; i += 2) {
        canvas.drawArc(Rect.fromCircle(center: center, radius: r),
            i * 2 * math.pi / dashes, 2 * math.pi / dashes, false, ring);
      }
    }
  }

  @override
  bool shouldRepaint(_BackdropPainter old) =>
      old.center != center || old.outer != outer || old.rings != rings;
}
