import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/seed.dart';
import '../core/theme.dart';
import '../data/relation_role.dart';
import '../data/remote/connection_repo.dart';
import '../data/remote/contact_repo.dart';
import '../data/saju_card.dart';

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
  });

  final String centerLabel;
  final List<MapNode> nodes;
  final ValueChanged<MapNode> onTapNode;

  static const _sectorCount = 5;

  /// 섹터 중심각(라디안). 12시 방향부터 시계방향, enum 선언 순서.
  static double sectorAngle(RelationSector sector) =>
      -math.pi / 2 + sector.index * 2 * math.pi / _sectorCount;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1,
      child: LayoutBuilder(builder: (context, constraints) {
        final size = constraints.biggest.shortestSide;
        final center = Offset(size / 2, size / 2);
        final rim = size / 2;

        return Stack(
          clipBehavior: Clip.none,
          children: [
            CustomPaint(
              size: Size.square(size),
              painter: _MapBackgroundPainter(),
            ),
            for (final sector in RelationSector.values)
              _sectorTitle(sector, center, rim),
            for (var i = 0; i < nodes.length; i++)
              _node(nodes[i], i, center, rim),
            // 중심의 나 — 노드 위에 그려 겹쳐도 내가 보이게 한다.
            Positioned(
              left: center.dx - 27,
              top: center.dy - 27,
              child: _CenterAvatar(label: centerLabel),
            ),
          ],
        );
      }),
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
            color: AppTheme.goldSoft.withValues(alpha: 0.55),
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.2,
          ),
        ),
      ),
    );
  }

  Widget _node(MapNode node, int index, Offset center, double rim) {
    final sectorCenter = sectorAngle(node.relation.sector);
    // 섹터 폭 72° 중 가운데 56°만 쓴다 — 경계선에 걸치면 어느 방향인지 모호해진다.
    final frac = (Seed.hashOf(node.id) % 1000) / 999.0;
    final angle = sectorCenter + (frac * 2 - 1) * (28 * math.pi / 180);

    // 점수가 높을수록 중심(나)에 가깝다.
    final t = (97 - node.relation.score) / 63.0;
    final radius = rim * (0.34 + t.clamp(0.0, 1.0) * 0.46);
    final target = center + Offset.fromDirection(angle, radius);

    return TweenAnimationBuilder<double>(
      key: ValueKey('${node.id}|${node.relation.roleLabel}'),
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 500 + index * 70),
      curve: Curves.easeOutCubic,
      builder: (context, v, child) {
        final pos = Offset.lerp(center, target, v)!;
        return Positioned(
          left: pos.dx - 30,
          top: pos.dy - 22,
          child: Opacity(opacity: v, child: child),
        );
      },
      child: GestureDetector(
        onTap: () => onTapNode(node),
        child: _NodeChip(node: node),
      ),
    );
  }
}

class _CenterAvatar extends StatelessWidget {
  const _CenterAvatar({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 54,
      height: 54,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppTheme.ink,
        border: Border.all(color: AppTheme.gold, width: 2),
        boxShadow: [
          BoxShadow(
            color: AppTheme.gold.withValues(alpha: 0.35),
            blurRadius: 18,
          ),
        ],
      ),
      child: Text(
        label.isEmpty ? '나' : label.characters.first,
        style: const TextStyle(
          color: AppTheme.goldSoft,
          fontSize: 18,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _NodeChip extends StatelessWidget {
  const _NodeChip({required this.node});
  final MapNode node;

  @override
  Widget build(BuildContext context) {
    final color = node.isMe ? AppTheme.gold : AppTheme.tierColor(node.relation.score);
    final initial = node.name.isEmpty ? '?' : node.name.characters.first;

    return SizedBox(
      width: 60,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  // 수동 연락처는 속을 비워 회원과 구별한다.
                  color: node.isContact ? Colors.transparent : color,
                  border: Border.all(
                    color: node.isContact
                        ? color.withValues(alpha: 0.8)
                        : Colors.transparent,
                    width: 1.6,
                  ),
                ),
                child: Text(
                  node.isMe ? '나' : initial,
                  style: TextStyle(
                    color: node.isContact ? color : AppTheme.ink,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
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
            node.isMe ? '나' : node.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppTheme.text,
              fontSize: 11,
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
