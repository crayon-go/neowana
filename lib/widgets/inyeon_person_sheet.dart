import 'package:flutter/material.dart';

import '../core/inyeon_theme.dart';
import '../core/lang.dart';
import '../core/theme.dart';
import '../data/content/inyeon_story.dart';
import '../data/content/saju_text.dart';
import '../data/saju_card.dart';
import 'inyeon_sky.dart';
import 'relation_map.dart' show MapNode;

/// 지도에서 얼굴을 누르면 뜨는 한 사람 요약. 자세한 해석은 [onDetail]로 넘긴다.
Future<void> showInyeonPersonSheet(
  BuildContext context, {
  required String centerLabel,
  required SajuCard centerCard,
  required MapNode node,
  required ValueChanged<MapNode> onDetail,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppTheme.inkSoft,
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(Rad.sheet))),
    builder: (sheetContext) => InyeonTheme.wrap(
      SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.85),
          child: InyeonPersonSheet(
            centerLabel: centerLabel,
            centerCard: centerCard,
            node: node,
            onDetail: () {
              Navigator.of(sheetContext).pop();
              onDetail(node);
            },
          ),
        ),
      ),
    ),
  );
}

class InyeonPersonSheet extends StatelessWidget {
  const InyeonPersonSheet({
    super.key,
    required this.centerLabel,
    required this.centerCard,
    required this.node,
    required this.onDetail,
  });

  final String centerLabel;
  final SajuCard centerCard;
  final MapNode node;
  final VoidCallback onDetail;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final relation = node.relation;
    final sector = relation.sector;
    final tint = sectorTint(sector);
    final persona = ganPersona[node.card.gan]!;
    final mine = centerCard.gan.ohaeng;
    final theirs = node.card.gan.ohaeng;
    final gan = dayGanText[node.card.gan]!;
    return SingleChildScrollView(
      key: const ValueKey('inyeon-person-sheet'),
      padding: const EdgeInsets.fromLTRB(Sp.xxl, Sp.md, Sp.xxl, Sp.section),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              CustomPaint(
                size: const Size.square(56),
                painter: FloatingCharacterPainter(
                  element: theirs,
                  seed: node.id,
                  halo: tint,
                  glow: glowOf(relation.score),
                ),
              ),
              const SizedBox(width: Sp.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                        node.isMe
                            ? tr('{name} (나)', {'name': node.displayName})
                            : node.displayName,
                        style: text.titleLarge),
                    const SizedBox(height: 2),
                    Text(persona.title,
                        style: text.titleSmall!.copyWith(color: AppTheme.goldSoft)),
                    Text(persona.tagline, style: text.bodySmall),
                  ],
                ),
              ),
              const SizedBox(width: Sp.sm),
              Column(
                children: [
                  Text('${relation.score}',
                      style: text.headlineSmall!
                          .copyWith(color: AppTheme.tierColor(relation.score))),
                  Text(tr('오늘 궁합'), style: text.labelSmall),
                ],
              ),
            ],
          ),
          const SizedBox(height: Sp.xl),
          Container(
            padding: const EdgeInsets.all(Sp.lg),
            decoration: BoxDecoration(
              color: AppTheme.ink.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(Rad.inner),
              border: Border.all(color: tint.withValues(alpha: 0.3)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tr('{name}님 기준으로 본 관계예요', {'name': centerLabel}),
                    style: text.bodySmall),
                const SizedBox(height: Sp.sm),
                Text(sector.title, style: text.titleMedium!.copyWith(color: tint)),
                const SizedBox(height: 2),
                Text(tr('오늘은 {role}', {'role': relation.roleLabel}),
                    style: text.bodyMedium),
                const SizedBox(height: Sp.md),
                Text(bondImageOf(sector, mine, theirs), style: text.bodyLarge),
                const SizedBox(height: Sp.sm),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: Sp.sm, vertical: 2),
                  decoration: BoxDecoration(
                    color: tint.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(Rad.pill),
                  ),
                  child: Text(bondCodeOf(sector, mine, theirs),
                      style: text.labelMedium!.copyWith(color: tint)),
                ),
                const SizedBox(height: Sp.md),
                Text(relation.line, style: text.bodyMedium),
                const SizedBox(height: Sp.md),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.lightbulb_outline,
                        size: 18, color: AppTheme.goldSoft),
                    const SizedBox(width: Sp.sm),
                    Expanded(
                        child: Text(bondTip[sector]!, style: text.bodyMedium)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: Sp.md),
          InyeonFold(
            title: tr("왜 '{title}'일까요?", {'title': persona.title}),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr('{name}님의 일간은 {gan}{ohaeng}, {nature|이에요/예요}.', {
                    'name': node.displayName,
                    'gan': node.card.gan.label,
                    'ohaeng': node.card.gan.ohaeng.label,
                    'nature': gan.nature,
                  }),
                  style: text.titleSmall,
                ),
                const SizedBox(height: Sp.xs),
                Text(gan.body, style: text.bodyMedium),
              ],
            ),
          ),
          InyeonFold(title: tr('오늘 궁합은 어떻게 보나요?'), body: scoreMeaning),
          const SizedBox(height: Sp.lg),
          FilledButton(
            onPressed: onDetail,
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
            child: Text(tr('관계 해석 자세히 보기')),
          ),
        ],
      ),
    );
  }
}

/// 접었다 펴는 설명 한 칸.
class InyeonFold extends StatelessWidget {
  const InyeonFold({super.key, required this.title, this.body, this.child});

  final String title;
  final String? body;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: EdgeInsets.zero,
        childrenPadding: const EdgeInsets.only(bottom: Sp.md),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        iconColor: AppTheme.goldSoft,
        collapsedIconColor: AppTheme.textDim,
        title: Text(title, style: text.titleSmall),
        children: [
          if (body case final b?) Text(b, style: text.bodyMedium),
          ?child,
        ],
      ),
    );
  }
}
