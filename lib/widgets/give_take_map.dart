import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../data/relation_role.dart';
import '../data/saju_card.dart';
import 'inyeon_sky.dart';
import 'relation_map.dart' show MapNode;

/// 주고받기 인연 지도. 위치가 곧 뜻이다 — 위에서 나에게 힘이 내려오고,
/// 나에게서 아래로 흘러가며, 옆은 나란히 가거나 내가 이끄는 사이다.
/// 선 위의 빛이 기운이 흐르는 쪽으로 움직여서 화살표를 읽지 않아도 된다.
/// 화면 읽기 도구는 아래 전체 목록을 쓰므로 그림은 의미 트리에서 뺀다.
class GiveTakeMap extends StatelessWidget {
  const GiveTakeMap({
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

  /// 얼굴이 아닌 빈 하늘을 누르면 부른다(크게 보기).
  final VoidCallback? onExpand;

  static const minWidth = 300.0;
  static const _slotW = 76.0;
  static const _face = 44.0;
  static const _me = 68.0;
  static const _topFaceY = 62.0;
  static const _meY = 196.0;
  static const _bottomFaceY = 348.0;
  static const _height = 432.0;

  static Color tintOf(RelationSector sector) => sectorTint(sector);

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
      final peerSlot = _side(peer);
      final driveSlot = _side(drive);
      double slotX(int i, int count) => cx + (i - (count - 1) / 2) * _slotW;
      int pulsesOf(_Slot slot) =>
          (slot.node?.relation.score ?? 0) >= 80 ? 2 : 1;

      final meCenter = Offset(cx, _meY);
      final lines = <FlowLink>[];
      for (var i = 0; i < topSlots.length; i++) {
        final from = Offset(slotX(i, topSlots.length), _topFaceY + 50);
        final dir = (meCenter - from) / (meCenter - from).distance;
        lines.add(FlowLink(
          from: from,
          to: meCenter - dir * (_me / 2 + 8),
          color: tintOf(RelationSector.benefactor),
          seed: 'top|${topSlots[i].key}',
          bend: 0.06 * (i.isEven ? 1 : -1),
          faint: top.isEmpty,
          pulses: pulsesOf(topSlots[i]),
        ));
      }
      final hub = Offset(cx, _meY + _me / 2 + 30);
      for (var i = 0; i < bottomSlots.length; i++) {
        final to = Offset(slotX(i, bottomSlots.length), _bottomFaceY - _face / 2 - 8);
        final dir = (to - hub) / (to - hub).distance;
        lines.add(FlowLink(
          from: hub + dir * 4,
          to: to,
          color: tintOf(RelationSector.nurture),
          seed: 'bottom|${bottomSlots[i].key}',
          bend: 0.06 * (i.isEven ? -1 : 1),
          faint: bottom.isEmpty,
          pulses: pulsesOf(bottomSlots[i]),
        ));
      }
      lines
        ..add(FlowLink(
          from: Offset(sideX + _face / 2 + 8, _meY),
          to: Offset(cx - _me / 2 - 8, _meY),
          color: tintOf(RelationSector.peer),
          seed: 'peer|${peerSlot.key}',
          bend: 0.08,
          both: true,
          faint: peer.isEmpty,
          pulses: pulsesOf(peerSlot),
        ))
        ..add(FlowLink(
          from: Offset(cx + _me / 2 + 8, _meY),
          to: Offset(w - sideX - _face / 2 - 8, _meY),
          color: tintOf(RelationSector.drive),
          seed: 'drive|${driveSlot.key}',
          bend: 0.08,
          faint: drive.isEmpty,
          pulses: pulsesOf(driveSlot),
        ));

      final text = Theme.of(context).textTheme;
      return ExcludeSemantics(
        child: Center(
          child: SizedBox(
            width: w,
            child: SkyClock(
              builder: (context, clock) => GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onExpand,
                child: DecoratedBox(
                  decoration: skyDecoration,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(Rad.card),
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: CustomPaint(
                            painter: StarFieldPainter(
                                seed: 'give|$centerLabel', clock: clock),
                          ),
                        ),
                        Column(
                          children: [
                            SizedBox(
                              width: w,
                              height: _height,
                              child: Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  Positioned.fill(
                                    child: CustomPaint(
                                        painter: FlowPainter(
                                            links: lines, clock: clock)),
                                  ),
                                  const Positioned(
                                    left: 0,
                                    right: 0,
                                    top: Sp.md,
                                    child: _BandTitle(RelationSector.benefactor,
                                        icon: Icons.arrow_downward),
                                  ),
                                  for (var i = 0; i < topSlots.length; i++)
                                    _place(topSlots[i], slotX(i, topSlots.length),
                                        _topFaceY, RelationSector.benefactor, clock),
                                  _place(peerSlot, sideX, _meY,
                                      RelationSector.peer, clock),
                                  _place(driveSlot, w - sideX, _meY,
                                      RelationSector.drive, clock),
                                  _sideTitle(RelationSector.peer, sideX, text),
                                  _sideTitle(
                                      RelationSector.drive, w - sideX, text),
                                  Positioned(
                                    left: cx - 80,
                                    width: 160,
                                    top: _meY - _me / 2,
                                    child: CenterMoon(
                                      element: centerCard.gan.ohaeng,
                                      seed: 'center|$centerLabel',
                                      label: centerLabel,
                                      size: _me,
                                      clock: clock,
                                    ),
                                  ),
                                  for (var i = 0; i < bottomSlots.length; i++)
                                    _place(
                                        bottomSlots[i],
                                        slotX(i, bottomSlots.length),
                                        _bottomFaceY,
                                        RelationSector.nurture,
                                        clock),
                                  const Positioned(
                                    left: 0,
                                    right: 0,
                                    top: _height - 32,
                                    child: _BandTitle(RelationSector.nurture,
                                        icon: Icons.arrow_downward),
                                  ),
                                ],
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(
                                  Sp.md, Sp.sm, Sp.md, Sp.md),
                              child: _ChallengeCard(
                                people: challenge,
                                onTap: onTapNode,
                                clock: clock,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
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

  Widget _place(_Slot slot, double x, double faceY, RelationSector sector,
      Animation<double>? clock) {
    return Positioned(
      left: x - _slotW / 2,
      top: faceY - _face / 2,
      width: _slotW,
      child: _SlotView(
          slot: slot, sector: sector, onTap: onTapNode, clock: clock),
    );
  }

  Widget _sideTitle(RelationSector sector, double x, TextTheme text) {
    return Positioned(
      left: x - 52,
      width: 104,
      top: _meY + _face / 2 + 34,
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

  String get key => node?.id ?? (more > 0 ? 'more' : 'empty');
}

class _SlotView extends StatelessWidget {
  const _SlotView({
    required this.slot,
    required this.sector,
    required this.onTap,
    required this.clock,
  });

  final _Slot slot;
  final RelationSector sector;
  final ValueChanged<MapNode> onTap;
  final Animation<double>? clock;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final tint = GiveTakeMap.tintOf(sector);
    const face = GiveTakeMap._face;
    if (slot.node case final node?) {
      final person = PersonStar(
          node: node,
          face: face,
          width: GiveTakeMap._slotW,
          onTap: onTap,
          clock: clock);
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
  const _ChallengeCard({
    required this.people,
    required this.onTap,
    required this.clock,
  });

  final List<MapNode> people;
  final ValueChanged<MapNode> onTap;
  final Animation<double>? clock;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    const sector = RelationSector.challenge;
    final tint = GiveTakeMap.tintOf(sector);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(Sp.md),
      decoration: BoxDecoration(
        color: AppTheme.ink.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(Rad.inner),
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
                for (final p in people)
                  PersonStar(
                    node: p,
                    face: GiveTakeMap._face,
                    width: GiveTakeMap._slotW,
                    onTap: onTap,
                    clock: clock,
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
