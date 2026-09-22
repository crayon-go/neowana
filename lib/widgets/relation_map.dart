import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../data/relation_role.dart';
import '../data/remote/connection_repo.dart';
import '../data/remote/contact_repo.dart';
import '../data/saju_card.dart';
import 'energy_flow.dart';
import 'ohaeng_character.dart';
import 'relation_layout.dart';

/// 지도 위의 한 사람.
class MapNode {
  const MapNode({
    required this.id,
    required this.name,
    required this.card,
    required this.relation,
    this.isContact = false,
    this.isMe = false,
    this.changed = false,
    this.link,
    this.contact,
  });

  /// 회원은 uid, 수동 연락처는 'contact:{docId}'. 각도 오프셋과 문장
  /// 시드의 재료라 안정적이어야 한다(이름은 바뀔 수 있으므로 못 쓴다).
  final String id;
  final String name;
  final SajuCard card;
  final DailyRelation relation;
  final bool isContact;

  /// 친구 지도에서 내 노드 표시용.
  final bool isMe;

  /// 어제와 오늘의 역할이 다르다 — "달라졌어요" 배지.
  final bool changed;

  final LinkPerson? link;
  final ManualContact? contact;

  /// 이름을 안 정한 회원이 실제로 있다 — 화면 곳곳에서 빈 제목이 되지 않게.
  String get displayName => name.trim().isEmpty ? '이름 미설정' : name;
}

/// 360도 인연 지도.
///
/// 각도(섹터)는 원국 관계라 날이 바뀌어도 고정이고, 중심으로부터의
/// 거리만 오늘의 점수로 매일 달라진다(가까울수록 좋은 날). 노드의
/// 섹터 안 각도 오프셋은 id 해시로 정해 앱을 다시 켜도 같은 자리에 있다.
class RelationMap extends StatelessWidget {
  const RelationMap({
    super.key,
    required this.centerLabel,
    required this.nodes,
    required this.onTapNode,
    this.centerCard,
    this.overflowSuffix,
    this.idle = true,
    this.minimal = false,
  });

  final String centerLabel;
  final List<MapNode> nodes;
  final ValueChanged<MapNode> onTapNode;

  /// 중심 인물의 사주 카드. 있으면 중심도 오행 캐릭터로 그린다.
  final SajuCard? centerCard;

  /// 캐릭터 둥실거림. 테스트에서는 false — 무한 애니메이션은
  /// `pumpAndSettle`이 끝나지 않는다.
  final bool idle;

  /// Static, decorative numbered diagram. Callers must provide a complete,
  /// accessible list for names and actions; small diagram nodes are not targets.
  final bool minimal;

  /// 자리가 좁아 지도에 못 담은 사람이 있을 때 안내에 덧붙일 말.
  /// 내 지도는 아래에 전체 목록이 있어 그리로 안내하고, 친구 지도는 목록이 없다.
  final String? overflowSuffix;

  /// 섹터 중심각(라디안). 12시 방향부터 시계방향, enum 선언 순서.
  static double sectorAngle(RelationSector sector) => sectorAngleOf(sector);

  @override
  Widget build(BuildContext context) {
    // 지도는 정사각형이고 세로 스크롤 안에 들어가므로 너비가 기준이다.
    return LayoutBuilder(builder: (context, constraints) {
      final maxW = constraints.maxWidth.isFinite ? constraints.maxWidth : 320.0;
      // 세로가 정해진 곳(태블릿 분할·테스트)에서는 아래 안내 한 줄(22)까지
      // 들어갈 자리를 남긴다. 세로 스크롤 안에서는 무한이라 너비가 그대로 쓰인다.
      final size = constraints.maxHeight.isFinite
          ? math.min(maxW, math.max(80.0, constraints.maxHeight - 22))
          : maxW;
      final center = Offset(size / 2, size / 2);
      final rim = size / 2;

      final layout = layoutRelationMap(
        people: [
          for (final n in nodes)
            MapPerson(
              id: n.id,
              sector: n.relation.sector,
              score: n.relation.score,
            ),
        ],
        rim: rim,
      );
      final byId = {for (final n in nodes) n.id: n};

      if (minimal) {
        final colors = Theme.of(context).colorScheme;
        return Column(
          children: [
            ExcludeSemantics(
              child: IgnorePointer(
                child: SizedBox(
                  width: size,
                  height: size,
                  child: Stack(
                    children: [
                      CustomPaint(
                        size: Size.square(size),
                        painter:
                            _MinimalMapPainter(layout, colors.outlineVariant),
                      ),
                      for (final spot in layout.spots)
                        Positioned(
                          left:
                              center.dx + spot.offset.dx - layout.chipSize / 2,
                          top: center.dy + spot.offset.dy - layout.chipSize / 2,
                          child: Container(
                            key: ValueKey('map-marker-${spot.id}'),
                            width: layout.chipSize,
                            height: layout.chipSize,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: colors.surface,
                              shape: BoxShape.circle,
                              border: Border.all(color: colors.outline),
                            ),
                            child: Text(
                              '${nodes.indexWhere((node) => node.id == spot.id) + 1}',
                              style: TextStyle(
                                color: colors.onSurface,
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      Positioned(
                        left: center.dx - 26,
                        top: center.dy - 26,
                        child: Container(
                          width: 52,
                          height: 52,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: colors.primary,
                            shape: BoxShape.circle,
                          ),
                          child: Text(
                            centerLabel.trim().isEmpty
                                ? '나'
                                : centerLabel.trim().characters.first,
                            style: TextStyle(
                                color: colors.onPrimary, fontSize: 18),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (layout.hidden.isNotEmpty)
              Text(
                '${layout.hidden.length}명은 자리가 좁아 지도에 못 담았어요. 아래 전체 목록에서 확인해 주세요.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
          ],
        );
      }

      // 기운 줄기 — 내 캐릭터 가장자리에서 상대 캐릭터 가장자리까지.
      final myTint = centerCard == null
          ? AppTheme.gold
          : ohaengTint(centerCard!.gan.ohaeng);
      final flows = <FlowLine>[
        for (final spot in layout.spots)
          if (byId[spot.id] case final node?)
            FlowLine(
              id: node.id,
              from: center +
                  Offset.fromDirection(spot.angle, _CenterAvatar.size / 2 + 2),
              to: center +
                  Offset.fromDirection(
                      spot.angle, spot.radius - layout.chipSize / 2 - 2),
              sector: node.relation.sector,
              score: node.relation.score,
              mine: myTint,
              theirs: ohaengTint(node.card.gan.ohaeng),
            ),
      ];

      return Column(
        children: [
          SizedBox(
            width: size,
            height: size,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                CustomPaint(
                  size: Size.square(size),
                  painter: _MapBackgroundPainter(),
                ),
                if (flows.isNotEmpty)
                  EnergyFlow(
                    // 사람이 바뀌면 처음부터 다시 나타난다.
                    key: ValueKey(flows.map((f) => f.id).join(',')),
                    size: size,
                    lines: flows,
                    idle: idle,
                  ),
                for (final sector in RelationSector.values)
                  _sectorTitle(sector, center, rim),
                for (var i = 0; i < layout.spots.length; i++)
                  if (byId[layout.spots[i].id] case final node?)
                    _node(node, i, layout.spots[i], center, layout),
                // 중심의 나 — 노드 위에 그려 겹쳐도 내가 보이게 한다.
                Positioned(
                  left: center.dx - _CenterAvatar.size / 2,
                  top: center.dy - _CenterAvatar.size / 2,
                  child: _CenterAvatar(
                    label: centerLabel,
                    card: centerCard,
                    idle: idle,
                  ),
                ),
              ],
            ),
          ),
          if (layout.hidden.isNotEmpty) _hiddenNote(layout.hidden.length),
        ],
      );
    });
  }

  /// 지도에 자리가 없어 빠진 사람이 있으면 숨기지 않고 알려준다 —
  /// 내 지도에서는 아래 "오늘의 관계" 목록에 전원이 점수 순으로 그대로 있다.
  Widget _hiddenNote(int count) {
    final suffix = overflowSuffix;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Text(
        '$count명은 자리가 좁아 지도에 못 담았어요'
        '${suffix == null ? '' : ' · $suffix'}',
        textAlign: TextAlign.center,
        style: TextStyle(
          color: AppTheme.textDim.withValues(alpha: 0.9),
          fontSize: 13,
        ),
      ),
    );
  }

  Widget _sectorTitle(RelationSector sector, Offset center, double rim) {
    final angle = sectorAngle(sector);
    final pos = center + Offset.fromDirection(angle, rim * 0.99);
    // 좌우 섹터 제목은 원 밖으로 44 나가서 화면 가장자리에서 잘렸다.
    // 부모 여백(20) 안에서만 넘치도록 묶어둔다.
    const bleed = 16.0;
    final left = (pos.dx - 44).clamp(-bleed, rim * 2 - 88 + bleed);
    return Positioned(
      left: left,
      top: pos.dy - 8,
      child: SizedBox(
        width: 88,
        child: Text(
          sector.title,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: AppTheme.goldSoft.withValues(alpha: 0.6),
            fontSize: 12,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.2,
          ),
        ),
      ),
    );
  }

  Widget _node(
    MapNode node,
    int index,
    MapSpot spot,
    Offset center,
    MapLayout layout,
  ) {
    // 각도·거리 계산은 relation_layout.dart에 있다 — 겹침을 테스트로
    // 잡으려면 위젯 밖에 있어야 했다.
    final target = center + Offset.fromDirection(spot.angle, spot.radius);

    return TweenAnimationBuilder<double>(
      key: ValueKey('${node.id}|${node.relation.roleLabel}'),
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 500 + index * 70),
      curve: Curves.easeOutCubic,
      builder: (context, v, child) {
        final pos = Offset.lerp(center, target, v)!;
        return Positioned(
          left: pos.dx - layout.chipWidth / 2,
          top: pos.dy - layout.chipSize / 2,
          child: Opacity(opacity: v, child: child),
        );
      },
      child: GestureDetector(
        onTap: () => onTapNode(node),
        child: _NodeChip(
          node: node,
          size: layout.chipSize,
          width: layout.chipWidth,
          idle: idle,
        ),
      ),
    );
  }
}

class _MinimalMapPainter extends CustomPainter {
  const _MinimalMapPainter(this.layout, this.color);

  final MapLayout layout;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final rim = size.shortestSide / 2;
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = color;
    for (final fraction in [0.34, 0.57, 0.80]) {
      canvas.drawCircle(center, rim * fraction, pen);
    }
    for (final spot in layout.spots) {
      canvas.drawLine(
        center,
        center + Offset(spot.offset.dx, spot.offset.dy),
        pen,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _MinimalMapPainter oldDelegate) =>
      oldDelegate.layout != layout || oldDelegate.color != color;
}

class _CenterAvatar extends StatelessWidget {
  const _CenterAvatar({required this.label, this.card, this.idle = true});

  final String label;
  final SajuCard? card;
  final bool idle;

  static const size = 60.0;

  @override
  Widget build(BuildContext context) {
    final glow = BoxDecoration(
      shape: BoxShape.circle,
      boxShadow: [
        BoxShadow(color: AppTheme.gold.withValues(alpha: 0.35), blurRadius: 20),
      ],
    );

    // 카드를 모르면(테스트·구버전 호출) 예전처럼 글자 원.
    if (card == null) {
      return Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: glow.copyWith(
          color: AppTheme.ink,
          border: Border.all(color: AppTheme.gold, width: 2),
        ),
        child: Text(
          label.trim().isEmpty ? '나' : label.trim().characters.first,
          style: const TextStyle(
            color: AppTheme.goldSoft,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
      );
    }

    return DecoratedBox(
      decoration: glow.copyWith(color: AppTheme.ink),
      child: OhaengCharacter(
        element: card!.gan.ohaeng,
        seed: 'center|$label',
        size: size,
        ring: AppTheme.gold,
        animate: idle,
      ),
    );
  }
}

class _NodeChip extends StatelessWidget {
  const _NodeChip({
    required this.node,
    required this.size,
    required this.width,
    required this.idle,
  });

  final MapNode node;

  /// 캐릭터 한 변. 사람이 많으면 작아진다.
  final double size;
  final double width;
  final bool idle;

  @override
  Widget build(BuildContext context) {
    final color =
        node.isMe ? AppTheme.gold : AppTheme.tierColor(node.relation.score);

    return SizedBox(
      width: width,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              OhaengCharacter(
                element: node.card.gan.ohaeng,
                seed: node.id,
                size: size,
                ring: color,
                // 수동 연락처(미가입)는 점선 링으로 회원과 구별한다.
                dashedRing: node.isContact,
                sparkle: node.relation.score >= 80,
                animate: idle,
              ),
              if (node.changed)
                const Positioned(
                  right: -4,
                  top: -4,
                  child: Text('✨', style: TextStyle(fontSize: 12)),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            node.isMe ? '나' : node.displayName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppTheme.text,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// 배경: 동심원 + 섹터 경계선. 별자리판처럼 은은해야 노드가 주인공이 된다.
class _MapBackgroundPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final rim = size.shortestSide / 2;

    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = AppTheme.inkLift.withValues(alpha: 0.55);
    for (final r in [0.34, 0.57, 0.80]) {
      canvas.drawCircle(center, rim * r, ring);
    }

    final spoke = Paint()
      ..strokeWidth = 1
      ..color = AppTheme.inkLift.withValues(alpha: 0.4);
    for (var k = 0; k < 5; k++) {
      // 경계선은 섹터 중심에서 36° 돌아간 곳.
      final angle = -math.pi / 2 + (2 * k + 1) * math.pi / 5;
      canvas.drawLine(
        center + Offset.fromDirection(angle, rim * 0.16),
        center + Offset.fromDirection(angle, rim * 0.88),
        spoke,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _MapBackgroundPainter oldDelegate) => false;
}
