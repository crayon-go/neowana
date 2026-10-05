import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/lang.dart';
import '../core/seed.dart';
import '../core/theme.dart';
import '../core/today.dart';
import '../data/content/inyeon_story.dart';
import '../data/relation_role.dart';
import '../data/saju_card.dart';
import '../data/weekly_report.dart' show dayPillarOf;
import 'inyeon_sky.dart';
import 'relation_layout.dart';
import 'relation_map.dart' show MapNode;
import 'sky_layers.dart';

/// 별자리 인연 지도. 다섯 방향을 희미한 선으로 나눠 사람을 구역 전체에 흩뿌린다.
/// 거리는 궁합과 무관하다(점수는 목록에 있다). 선 위의 빛이 기운이 흐르는 쪽으로 움직인다.
class ConstellationMap extends StatelessWidget {
  const ConstellationMap({
    super.key,
    required this.centerLabel,
    required this.centerCard,
    required this.nodes,
    required this.onTapNode,
    this.onExpand,
    this.date,
  });

  final String centerLabel;
  final SajuCard centerCard;
  final List<MapNode> nodes;
  final ValueChanged<MapNode> onTapNode;
  final VoidCallback? onExpand;

  /// 하늘 색을 정하는 날. 없으면 오늘.
  final DateTime? date;

  /// 이보다 좁으면 지도를 빼고 목록만 둔다.
  static const minWidth = 300.0;

  static const _me = 64.0;
  static const _minRadius = 112.0;
  static const _inset = Sp.sm;

  /// 이름표 모서리가 경계선에서 떨어져 있어야 하는 각도.
  static const _tagMargin = 3 * math.pi / 180;

  /// 방향 순서. 위(받는 쪽)부터 시계방향으로 함께·주는·이끄는·키우는.
  /// 이름표가 위쪽 가운데·양옆 위·아래 두 모서리에 가도록 짝을 옆자리로 떨어뜨렸다.
  static const _slotOf = <RelationSector, int>{
    RelationSector.benefactor: 0,
    RelationSector.peer: 1,
    RelationSector.nurture: 2,
    RelationSector.drive: 3,
    RelationSector.challenge: 4,
  };

  static const _half = math.pi / 5;

  static double angleOf(RelationSector sector) =>
      -math.pi / 2 + _slotOf[sector]! * 2 * _half;

  /// 두 방향 사이 경계선의 각도들.
  static List<double> get dividerAngles => [
    for (final s in RelationSector.values) angleOf(s) + _half,
  ];

  /// [angle]이 [sector] 구역 안인지(경계선에서 [margin] 이상 안쪽).
  static bool inSector(
    RelationSector sector,
    double angle, {
    double margin = 0,
  }) {
    var d = angle - angleOf(sector);
    d = math.atan2(math.sin(d), math.cos(d));
    return d.abs() <= _half - margin;
  }

  /// 방향 이름표 자리(지도 카드 좌표). 위쪽 가운데와 아래 두 모서리는 넉넉하고,
  /// 양옆 위는 경계선이 모서리 가까이 지나가므로 선 안쪽으로 내려 둔다.
  static Map<RelationSector, Rect> tagRects({
    required Size card,
    required Offset center,
    required Map<RelationSector, Size> sizes,
  }) {
    final slope = math.tan(math.pi / 2 - _half - _tagMargin);
    Rect at(RelationSector s) {
      final size = sizes[s]!;
      final right = card.width - _inset - size.width;
      final bottom = card.height - _inset - size.height;
      final offset = switch (_slotOf[s]!) {
        0 => Offset(center.dx - size.width / 2, _inset),
        1 => Offset(
          right,
          math.max(_inset, center.dy - (right - center.dx) * slope),
        ),
        2 => Offset(right, bottom),
        3 => Offset(_inset, bottom),
        _ => Offset(
          _inset,
          math.max(
            _inset,
            center.dy - (center.dx - _inset - size.width) * slope,
          ),
        ),
      };
      return offset & size;
    }

    return {for (final s in RelationSector.values) s: at(s)};
  }

  /// '나를 돕는' → '나를\n돕는'. 좁은 모서리에도 들어가게 두 줄로 쓴다.
  /// 일본어는 띄어쓰기가 없어 두 줄로 나눌 자리가 없고, 그대로 쓰면 한 줄이 길어
  /// 모서리 이름표가 사람 자리를 가린다(넷만 있어도 한 명이 지도에서 빠졌다).
  /// 그래서 모서리에는 짧은 이름을 따로 쓴다.
  static String tagText(RelationSector sector) => L.ja
      ? _jaTags[sector]!
      : sectorShort[sector]!.replaceFirst(' ', '\n');

  static const _jaTags = {
    RelationSector.benefactor: '恩人',
    RelationSector.nurture: '守る人',
    RelationSector.peer: '仲間',
    RelationSector.drive: '導く人',
    RelationSector.challenge: 'ライバル',
  };

  static TextStyle _tagStyle(TextTheme text) =>
      text.labelMedium!.copyWith(fontWeight: FontWeight.w600, height: 1.25);

  static const _tagPadding = EdgeInsets.symmetric(horizontal: 7, vertical: 5);

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scaler = MediaQuery.textScalerOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = math.min(constraints.maxWidth, 520.0);
        final h = w * 1.2;
        // 위쪽 가운데 이름표만큼 중심을 살짝 내린다.
        final center = Offset(w / 2, h / 2 + w * 0.03);
        final rim = w / 2 * 1.05;

        final tagStyle = _tagStyle(text);
        final tags = tagRects(
          card: Size(w, h),
          center: center,
          sizes: {
            for (final s in RelationSector.values)
              s:
                  (TextPainter(
                    text: TextSpan(text: tagText(s), style: tagStyle),
                    textAlign: TextAlign.center,
                    textDirection: TextDirection.ltr,
                    textScaler: scaler,
                  )..layout()).size +
                  // 테두리 1px씩 + 반올림 여유. 모자라면 한 글자가 줄바꿈돼 잘린다.
                  Offset(_tagPadding.horizontal + 3, _tagPadding.vertical + 2),
          },
        );

        final dayOhaeng = dayPillarOf(date ?? Today.instance.date).gan.ohaeng;
        final tone = SkyTone.of(dayOhaeng);
        final byId = {for (final n in nodes) n.id: n};
        final layout = layoutRelationMap(
          people: [
            for (final n in byId.values)
              MapPerson(
                id: n.id,
                sector: n.relation.sector,
                score: n.relation.score,
              ),
          ],
          rim: rim,
          angleOf: angleOf,
          minRadius: _minRadius,
          byScore: false,
          bounds: (Offset.zero & Size(w, h)).deflate(Sp.xs).shift(-center),
          blocked: [for (final r in tags.values) r.shift(-center).inflate(4)],
          nodeBox: (chip) {
            final half = starWidthOf(chip) / 2;
            return Rect.fromLTRB(-half, -chip / 2, half, chip / 2 + 26);
          },
        );
        final face = layout.chipSize;
        // 이름표는 앞 세 글자만 — 말줄임표보다 알아보기 쉽고 이웃과 덜 겹친다.
        final starW = starWidthOf(face);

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
          links.add(
            FlowLink(
              from: flow == FlowDirection.outward ? meEdge : nodeEdge,
              to: flow == FlowDirection.outward ? nodeEdge : meEdge,
              color: sectorTint(node.relation.sector),
              seed: 'star|${node.id}',
              bend: h.isEven ? 0.1 : -0.1,
              both: flow == FlowDirection.both,
              pulses: node.relation.score >= 80 ? 2 : 1,
            ),
          );
        }

        final hidden = layout.hidden.length;
        return ExcludeSemantics(
          child: Center(
            child: SizedBox(
              width: w,
              child: Column(
                children: [
                  MapReveal(
                    builder: (context, reveal) => SkyClock(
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
                                  child: SkyBackdrop(tone: tone, clock: clock),
                                ),
                                Positioned.fill(
                                  child: CustomPaint(
                                    painter: StarFieldPainter(
                                      seed: 'star|$centerLabel',
                                      clock: clock,
                                      count: 64,
                                    ),
                                  ),
                                ),
                                Positioned.fill(
                                  child: CustomPaint(
                                    painter: _BackdropPainter(
                                      center: center,
                                      inner: _me / 2 + 12,
                                      outer: Offset(w, h).distance,
                                    ),
                                  ),
                                ),
                                Positioned.fill(
                                  child: CustomPaint(
                                    painter: ZoneMoodPainter(
                                      center: center,
                                      inner: _me / 2 + 12,
                                      radius: rim * 1.15,
                                      angleOf: angleOf,
                                      half: _half,
                                      strength: {
                                        for (final s in RelationSector.values)
                                          s: (counts[s] ?? 0) > 0 ? 1.0 : 0.4,
                                      },
                                      clock: clock,
                                    ),
                                  ),
                                ),
                                Positioned.fill(
                                  child: CustomPaint(
                                    painter: FlowPainter(
                                      links: links,
                                      clock: clock,
                                      reveal: reveal,
                                    ),
                                  ),
                                ),
                                Positioned.fill(
                                  child: CustomPaint(
                                    painter: CenterOrbitPainter(
                                      center: center,
                                      radius: _me / 2,
                                      tint: ohaengTint(centerCard.gan.ohaeng),
                                      ripple: tone.glow,
                                      clock: clock,
                                    ),
                                  ),
                                ),
                                for (final s in RelationSector.values)
                                  Positioned.fromRect(
                                    rect: tags[s]!,
                                    child: _SectorTag(
                                      key: ValueKey('sector-tag-${s.name}'),
                                      sector: s,
                                      empty: (counts[s] ?? 0) == 0,
                                      style: tagStyle,
                                    ),
                                  ),
                                Positioned(
                                  left: center.dx - 60,
                                  width: 120,
                                  top: center.dy - _me / 2,
                                  child: StarBirth(
                                    reveal: reveal,
                                    from: 0,
                                    child: CenterMoon(
                                      element: centerCard.gan.ohaeng,
                                      seed: 'center|$centerLabel',
                                      label: centerLabel,
                                      size: _me,
                                      clock: clock,
                                    ),
                                  ),
                                ),
                                for (final (i, p) in placed.indexed)
                                  Positioned(
                                    left: p.at.dx - starW / 2,
                                    top: p.at.dy - face / 2,
                                    width: starW,
                                    child: StarBirth(
                                      reveal: reveal,
                                      from: 0.1 + 0.45 * i / math.max(1, placed.length),
                                      child: PersonStar(
                                        node: p.node,
                                        face: face,
                                        width: starW,
                                        onTap: onTapNode,
                                        clock: clock,
                                        label: shortName(p.node),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    ),
                  ),
                  if (hidden > 0) ...[
                    const SizedBox(height: Sp.sm),
                    Text(tr('+{n}명은 아래 목록에서 볼 수 있어요', {'n': hidden}),
                        style: text.bodySmall),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  static double starWidthOf(double chip) => math.max(chip + 12, 56.0);

  static String shortName(MapNode node) {
    final name = node.displayName.characters.take(3).toString().trim();
    return node.isMe ? tr('{name}(나)', {'name': name}) : name;
  }
}

class _SectorTag extends StatelessWidget {
  const _SectorTag({
    super.key,
    required this.sector,
    required this.empty,
    required this.style,
  });

  final RelationSector sector;
  final bool empty;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final tint = sectorTint(sector);
    return Container(
      padding: ConstellationMap._tagPadding,
      decoration: BoxDecoration(
        color: AppTheme.ink.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(Rad.inner),
        border: Border.all(color: tint.withValues(alpha: empty ? 0.2 : 0.55)),
      ),
      child: Text(
        ConstellationMap.tagText(sector),
        textAlign: TextAlign.center,
        softWrap: false,
        style: style.copyWith(color: empty ? AppTheme.textDim : tint),
      ),
    );
  }
}

/// 다섯 방향의 은은한 부채꼴과 방향 사이 경계선.
class _BackdropPainter extends CustomPainter {
  _BackdropPainter({
    required this.center,
    required this.inner,
    required this.outer,
  });

  final Offset center;
  final double inner;
  final double outer;

  @override
  void paint(Canvas canvas, Size size) {
    const half = ConstellationMap._half;
    final rect = Rect.fromCircle(center: center, radius: outer);
    for (final s in RelationSector.values) {
      final a = ConstellationMap.angleOf(s);
      canvas.drawArc(
        rect,
        a - half,
        half * 2,
        true,
        Paint()
          ..shader = RadialGradient(
            colors: [
              sectorTint(s).withValues(alpha: 0.10),
              sectorTint(s).withValues(alpha: 0),
            ],
            stops: const [0, 0.7],
          ).createShader(rect),
      );
    }
    final divider = Paint()
      ..color = Colors.white.withValues(alpha: 0.16)
      ..strokeWidth = 1;
    for (final a in ConstellationMap.dividerAngles) {
      final edge = Offset(math.cos(a), math.sin(a));
      canvas.drawLine(center + edge * inner, center + edge * outer, divider);
    }
  }

  @override
  bool shouldRepaint(_BackdropPainter old) =>
      old.center != center || old.inner != inner || old.outer != outer;
}
