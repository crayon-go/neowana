import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../data/relation_role.dart';
import '../data/saju_card.dart';
import 'ohaeng_character.dart';
import 'relation_map.dart' show MapNode;

/// 주고받기 인연 지도. 위치가 곧 뜻이다 — 위에서 나에게 힘이 내려오고,
/// 나에게서 아래로 흘러가며, 옆은 나란히 가거나 내가 이끄는 사이다.
/// 화면 읽기 도구는 아래 전체 목록을 쓰므로 그림은 의미 트리에서 뺀다.
class GiveTakeMap extends StatelessWidget {
  const GiveTakeMap({
    super.key,
    required this.centerLabel,
    required this.centerCard,
    required this.nodes,
    required this.onTapNode,
  });

  final String centerLabel;
  final SajuCard centerCard;
  final List<MapNode> nodes;
  final ValueChanged<MapNode> onTapNode;

  static const minWidth = 300.0;
  static const _slotW = 76.0;
  static const _face = 44.0;
  static const _me = 68.0;
  static const _topFaceY = 54.0;
  static const _meY = 188.0;
  static const _bottomFaceY = 340.0;
  static const _height = 420.0;

  static Color tintOf(RelationSector sector) => switch (sector) {
        RelationSector.benefactor => AppTheme.gold,
        RelationSector.nurture => AppTheme.tierGood,
        RelationSector.peer => AppTheme.tierFair,
        RelationSector.drive => AppTheme.goldSoft,
        RelationSector.challenge => AppTheme.tierCaution,
      };

  static String captionOf(RelationSector sector) => switch (sector) {
        RelationSector.benefactor => '힘을 받아요',
        RelationSector.nurture => '힘이 되어줘요',
        RelationSector.peer => '나란히 가요',
        RelationSector.drive => '이끌어줘요',
        RelationSector.challenge => '부딪히며 배워요',
      };

  /// 오늘 점수가 높은 사람부터. 자리가 모자라면 앞사람만 그린다.
  List<MapNode> _group(RelationSector sector) => [
        for (final n in nodes)
          if (n.relation.sector == sector) n
      ]..sort((a, b) {
          final byScore = b.relation.score.compareTo(a.relation.score);
          return byScore != 0 ? byScore : a.id.compareTo(b.id);
        });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final w = math.min(constraints.maxWidth, 520.0);
      final cx = w / 2;
      final perRow = math.max(1, (w / _slotW).floor());
      final sideX = math.max(w * 0.15, 52.0);

      final top = _group(RelationSector.benefactor);
      final bottom = _group(RelationSector.nurture);
      final peer = _group(RelationSector.peer);
      final drive = _group(RelationSector.drive);
      final challenge = _group(RelationSector.challenge);

      final topSlots = _slots(top, perRow);
      final bottomSlots = _slots(bottom, perRow);
      double slotX(int i, int count) => cx + (i - (count - 1) / 2) * _slotW;

      final meCenter = Offset(cx, _meY);
      final lines = <_Link>[];
      for (var i = 0; i < topSlots.length; i++) {
        final from = Offset(slotX(i, topSlots.length), _topFaceY + 50);
        final dir = (meCenter - from) / (meCenter - from).distance;
        lines.add(_Link(from, meCenter - dir * (_me / 2 + 6),
            tintOf(RelationSector.benefactor),
            faint: top.isEmpty, headAtEnd: true));
      }
      final hub = Offset(cx, _meY + _me / 2 + 28);
      for (var i = 0; i < bottomSlots.length; i++) {
        final to = Offset(slotX(i, bottomSlots.length), _bottomFaceY - _face / 2 - 6);
        final dir = (to - hub) / (to - hub).distance;
        lines.add(_Link(hub + dir * 4, to, tintOf(RelationSector.nurture),
            faint: bottom.isEmpty, headAtEnd: true));
      }
      lines
        ..add(_Link(Offset(sideX + _face / 2 + 6, _meY),
            Offset(cx - _me / 2 - 6, _meY), tintOf(RelationSector.peer),
            faint: peer.isEmpty, headAtStart: true, headAtEnd: true))
        ..add(_Link(Offset(cx + _me / 2 + 6, _meY),
            Offset(w - sideX - _face / 2 - 6, _meY), tintOf(RelationSector.drive),
            faint: drive.isEmpty, headAtEnd: true));

      final text = Theme.of(context).textTheme;
      return ExcludeSemantics(
        child: Center(
          child: SizedBox(
            width: w,
            child: Column(
              children: [
                SizedBox(
                  width: w,
                  height: _height,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned.fill(
                          child: CustomPaint(painter: _LinkPainter(lines))),
                      const Positioned(
                        left: 0,
                        right: 0,
                        top: 0,
                        child: _BandTitle(RelationSector.benefactor,
                            icon: Icons.arrow_downward),
                      ),
                      for (var i = 0; i < topSlots.length; i++)
                        _place(topSlots[i], slotX(i, topSlots.length),
                            _topFaceY, RelationSector.benefactor),
                      _place(_side(peer), sideX, _meY, RelationSector.peer),
                      _place(
                          _side(drive), w - sideX, _meY, RelationSector.drive),
                      _sideTitle(RelationSector.peer, sideX, text),
                      _sideTitle(RelationSector.drive, w - sideX, text),
                      Positioned(
                        left: cx - 80,
                        width: 160,
                        top: _meY - _me / 2,
                        child: Column(
                          children: [
                            OhaengCharacter(
                              element: centerCard.gan.ohaeng,
                              seed: 'center|$centerLabel',
                              size: _me,
                              animate: false,
                              ring: AppTheme.gold,
                            ),
                            const SizedBox(height: Sp.xs),
                            Text(
                              centerLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: text.titleSmall,
                            ),
                          ],
                        ),
                      ),
                      for (var i = 0; i < bottomSlots.length; i++)
                        _place(bottomSlots[i], slotX(i, bottomSlots.length),
                            _bottomFaceY, RelationSector.nurture),
                      const Positioned(
                        left: 0,
                        right: 0,
                        top: _height - 26,
                        child: _BandTitle(RelationSector.nurture,
                            icon: Icons.arrow_downward),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: Sp.xl),
                _ChallengeCard(
                  people: challenge,
                  onTap: onTapNode,
                ),
              ],
            ),
          ),
        ),
      );
    });
  }

  /// 한 줄에 다 못 담으면 마지막 자리를 '+N'으로 바꾼다. 비어 있으면 빈 자리 하나.
  static List<_Slot> _slots(List<MapNode> people, int perRow) {
    if (people.isEmpty) return const [_Slot.empty()];
    if (people.length <= perRow) return [for (final p in people) _Slot(p)];
    return [
      for (final p in people.take(perRow - 1)) _Slot(p),
      _Slot.more(people.length - (perRow - 1)),
    ];
  }

  /// 옆자리는 한 명만 그리고 나머지 수는 얼굴 옆 배지로 알린다.
  static _Slot _side(List<MapNode> people) => people.isEmpty
      ? const _Slot.empty()
      : _Slot(people.first, extra: people.length - 1);

  Widget _place(_Slot slot, double x, double faceY, RelationSector sector) {
    return Positioned(
      left: x - _slotW / 2,
      top: faceY - _face / 2,
      width: _slotW,
      child: _SlotView(slot: slot, sector: sector, onTap: onTapNode),
    );
  }

  Widget _sideTitle(RelationSector sector, double x, TextTheme text) {
    return Positioned(
      left: x - 52,
      width: 104,
      top: _meY + _face / 2 + 32,
      child: Column(
        children: [
          Text(sector.title,
              textAlign: TextAlign.center,
              style: text.labelMedium!.copyWith(color: tintOf(sector))),
          Text(captionOf(sector),
              textAlign: TextAlign.center, style: text.labelSmall),
        ],
      ),
    );
  }
}

class _Slot {
  const _Slot(MapNode this.node, {this.extra = 0}) : more = 0;
  const _Slot.more(this.more)
      : node = null,
        extra = 0;
  const _Slot.empty()
      : node = null,
        more = 0,
        extra = 0;

  final MapNode? node;
  final int more;
  final int extra;
}

class _SlotView extends StatelessWidget {
  const _SlotView({required this.slot, required this.sector, required this.onTap});

  final _Slot slot;
  final RelationSector sector;
  final ValueChanged<MapNode> onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final tint = GiveTakeMap.tintOf(sector);
    const face = GiveTakeMap._face;
    if (slot.node case final node?) {
      final person = _PersonFace(node: node, onTap: onTap);
      if (slot.extra == 0) return person;
      return Stack(
        clipBehavior: Clip.none,
        children: [
          person,
          Positioned(
            right: 4,
            top: -4,
            child: IgnorePointer(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: tint,
                  borderRadius: BorderRadius.circular(Rad.pill),
                ),
                child: Text('+${slot.extra}',
                    style: text.labelMedium!.copyWith(color: AppTheme.ink)),
              ),
            ),
          ),
        ],
      );
    }
    final circle = Container(
      width: face,
      height: face,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: slot.more > 0 ? tint.withValues(alpha: 0.16) : null,
        border: Border.all(
            color: tint.withValues(alpha: slot.more > 0 ? 0.6 : 0.25)),
      ),
      child: slot.more > 0
          ? Text('+${slot.more}',
              style: text.labelLarge!.copyWith(color: tint))
          : null,
    );
    return Column(
      children: [
        circle,
        const SizedBox(height: 6),
        Text(slot.more > 0 ? '아래 목록' : '아직 없어요',
            maxLines: 1, style: text.labelSmall),
      ],
    );
  }
}

class _PersonFace extends StatelessWidget {
  const _PersonFace({required this.node, required this.onTap});

  final MapNode node;
  final ValueChanged<MapNode> onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: ValueKey('map-person-${node.id}'),
        borderRadius: BorderRadius.circular(Rad.inner),
        onTap: () => onTap(node),
        child: SizedBox(
          width: GiveTakeMap._slotW,
          child: Column(
            children: [
              OhaengCharacter(
                element: node.card.gan.ohaeng,
                seed: node.id,
                size: GiveTakeMap._face,
                animate: false,
                dashedRing: node.isContact,
              ),
              const SizedBox(height: 6),
              Text(
                node.isMe ? '${node.displayName}(나)' : node.displayName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: text.labelMedium!.copyWith(color: AppTheme.text),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BandTitle extends StatelessWidget {
  const _BandTitle(this.sector, {required this.icon});

  final RelationSector sector;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final tint = GiveTakeMap.tintOf(sector);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(icon, size: 16, color: tint),
        const SizedBox(width: Sp.xs),
        Text(sector.title, style: text.titleSmall!.copyWith(color: tint)),
        const SizedBox(width: Sp.sm),
        Text(GiveTakeMap.captionOf(sector), style: text.bodySmall),
      ],
    );
  }
}

/// 나를 키우는 인연은 화살표 구도 밖에서 따로 모은다 — 주고받기가 아니라
/// 긴장 속에서 배우는 사이라서 같은 축에 두면 뜻이 흐려진다.
class _ChallengeCard extends StatelessWidget {
  const _ChallengeCard({required this.people, required this.onTap});

  final List<MapNode> people;
  final ValueChanged<MapNode> onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    const sector = RelationSector.challenge;
    final tint = GiveTakeMap.tintOf(sector);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(Sp.lg),
      decoration: BoxDecoration(
        color: AppTheme.inkSoft,
        borderRadius: BorderRadius.circular(Rad.card),
        border: Border.all(color: tint.withValues(alpha: 0.28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.bolt, size: 16, color: tint),
              const SizedBox(width: Sp.xs),
              Text(sector.title, style: text.titleSmall!.copyWith(color: tint)),
              const SizedBox(width: Sp.sm),
              Text(GiveTakeMap.captionOf(sector), style: text.bodySmall),
            ],
          ),
          const SizedBox(height: Sp.md),
          if (people.isEmpty)
            Text('아직 없어요', style: text.bodySmall)
          else
            Wrap(
              spacing: 0,
              runSpacing: Sp.md,
              children: [
                for (final p in people) _PersonFace(node: p, onTap: onTap),
              ],
            ),
        ],
      ),
    );
  }
}

class _Link {
  const _Link(this.from, this.to, this.color,
      {this.faint = false, this.headAtStart = false, this.headAtEnd = false});

  final Offset from;
  final Offset to;
  final Color color;
  final bool faint;
  final bool headAtStart;
  final bool headAtEnd;
}

class _LinkPainter extends CustomPainter {
  const _LinkPainter(this.links);

  final List<_Link> links;

  @override
  void paint(Canvas canvas, Size size) {
    for (final link in links) {
      final color = link.color.withValues(alpha: link.faint ? 0.18 : 0.7);
      final stroke = Paint()
        ..color = color
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(link.from, link.to, stroke);
      final fill = Paint()..color = color;
      if (link.headAtEnd) _head(canvas, link.from, link.to, fill);
      if (link.headAtStart) _head(canvas, link.to, link.from, fill);
    }
  }

  void _head(Canvas canvas, Offset from, Offset tip, Paint paint) {
    final angle = (tip - from).direction;
    const len = 9.0;
    const spread = 0.45;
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
  bool shouldRepaint(covariant _LinkPainter oldDelegate) =>
      oldDelegate.links != links;
}
