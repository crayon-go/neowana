import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/inyeon_theme.dart';
import '../core/lang.dart';
import '../core/theme.dart';
import '../data/content/inyeon_story.dart';
import '../data/content/saju_text.dart';
import '../data/relation_role.dart';
import '../data/saju_card.dart';
import 'constellation_map.dart';
import 'inyeon_person_sheet.dart';
import 'inyeon_sky.dart';
import 'relation_map.dart';

/// 인연 지도 화면 본문 — 칭호, 한줄평, 살아있는 지도, 오늘 궁합순 목록. 라우트 없음.
/// 큰 글자·좁은 화면에서는 지도를 빼고 목록만 둔다(목록은 항상 전원).
class InyeonMapView extends StatelessWidget {
  const InyeonMapView({
    super.key,
    required this.centerLabel,
    required this.centerCard,
    required this.nodes,
    required this.onTapNode,
    this.centerCaption,
    this.personSheet = true,
    this.date,
  });

  final String centerLabel;
  final SajuCard centerCard;
  final List<MapNode> nodes;
  final ValueChanged<MapNode> onTapNode;
  final String? centerCaption;

  /// 지도 얼굴을 누르면 요약 시트를 먼저 띄운다. false면 바로 [onTapNode].
  final bool personSheet;

  /// 하늘빛을 정하는 날(그날 일간의 오행). 없으면 오늘. 골든 테스트가 날짜를 고정한다.
  final DateTime? date;

  String get _label => centerLabel.trim().isEmpty ? '이름 미설정' : centerLabel;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final label = _label;
    final counts = {
      for (final s in RelationSector.values)
        s: nodes.where((n) => n.relation.sector == s).length,
    };
    final summary = mapSummaryOf(counts);
    return SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final scaled = InyeonMapGraph.textScaled(context);
          final showGraph = InyeonMapGraph.fits(
            context,
            constraints.maxWidth - 40,
          );
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              Sp.page,
              Sp.md,
              Sp.page,
              Sp.section,
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _Hero(label: label, card: centerCard),
                    const SizedBox(height: Sp.md),
                    Text(
                      centerCaption ?? tr('방향은 {name}님을 기준으로 읽어요.', {'name': label}),
                      style: text.bodyMedium,
                    ),
                    const SizedBox(height: Sp.lg),
                    _SummaryCard(
                      headline: summary.headline,
                      body: summary.body,
                      note: elementNoteOf(label, centerCard.elements),
                    ),
                    if (showGraph) ...[
                      const SizedBox(height: Sp.xl),
                      InyeonMapGraph(
                        centerLabel: centerLabel,
                        centerCard: centerCard,
                        nodes: nodes,
                        onTapNode: onTapNode,
                        personSheet: personSheet,
                        date: date,
                      ),
                      const SizedBox(height: Sp.md),
                      Text(
                        tr('후광이 밝을수록 오늘 궁합이 좋아요. '
                            '빛은 기운이 흐르는 쪽으로 움직여요.'),
                        style: text.bodySmall,
                      ),
                      const SizedBox(height: Sp.xs),
                      Text(
                        nodes.isEmpty
                            ? tr('지도를 누르면 크게 볼 수 있어요.')
                            : tr('얼굴을 누르면 자세히, 지도를 누르면 크게 볼 수 있어요.'),
                        style: text.bodySmall,
                      ),
                    ] else ...[
                      const SizedBox(height: Sp.xl),
                      Text(
                        scaled
                            ? tr('큰 글자에서는 지도를 생략해요. 아래 목록에서 모든 인연과 방향을 확인할 수 있어요.')
                            : tr('좁은 화면에서는 지도를 생략해요. 아래 목록에서 모든 인연과 방향을 확인할 수 있어요.'),
                        style: text.bodyMedium,
                      ),
                    ],
                    const SizedBox(height: Sp.lg),
                    _CountChips(counts: counts),
                    const SizedBox(height: Sp.sm),
                    InyeonFold(
                      title: tr('관계 이름은 무슨 뜻인가요?'),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(sectorMeaningIntro, style: text.bodyMedium),
                          for (final s in RelationSector.values) ...[
                            const SizedBox(height: Sp.md),
                            Text(
                              s.title,
                              style: text.titleSmall!.copyWith(
                                color: sectorTint(s),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(sectorMeaning[s]!, style: text.bodyMedium),
                          ],
                        ],
                      ),
                    ),
                    Text(
                      tr('방향은 두 사람의 오행이 서로 돕거나 누르는 관계로 나눈 것이에요. '
                          '실제 관계를 예측하거나 평가하지 않아요.'),
                      style: text.bodySmall,
                    ),
                    const SizedBox(height: Sp.section),
                    _RankedList(nodes: nodes, onTap: onTapNode),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// 별자리 지도 한 장. 얼굴을 누르면 요약 시트, 빈 곳을 누르면 크게 보기.
class InyeonMapGraph extends StatelessWidget {
  const InyeonMapGraph({
    super.key,
    required this.centerLabel,
    required this.centerCard,
    required this.nodes,
    required this.onTapNode,
    this.personSheet = true,
    this.date,
  });

  final String centerLabel;
  final SajuCard centerCard;
  final List<MapNode> nodes;
  final ValueChanged<MapNode> onTapNode;

  /// 얼굴을 누르면 요약 시트를 먼저 띄운다. false면 바로 [onTapNode].
  final bool personSheet;

  /// [InyeonMapView.date]와 같다.
  final DateTime? date;

  static const _mapKey = ValueKey('inyeon-map-graph');

  static bool textScaled(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(16) > 16;

  /// 큰 글자이거나 [width]가 좁으면 지도 대신 목록을 보여야 읽힌다.
  static bool fits(BuildContext context, double width) =>
      !textScaled(context) && width >= ConstellationMap.minWidth;

  String get _label => centerLabel.trim().isEmpty ? '이름 미설정' : centerLabel;

  void _tapFace(BuildContext context, MapNode node) {
    if (!personSheet) return onTapNode(node);
    showInyeonPersonSheet(
      context,
      centerLabel: _label,
      centerCard: centerCard,
      node: node,
      onDetail: onTapNode,
    );
  }

  Widget _map(BuildContext context, {VoidCallback? onExpand}) =>
      ConstellationMap(
        centerLabel: _label,
        centerCard: centerCard,
        nodes: nodes,
        onTapNode: (n) => _tapFace(context, n),
        onExpand: onExpand,
        date: date,
      );

  void _expand(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => InyeonTheme.wrap(
          Builder(builder: (context) => _FullMap(map: _map(context))),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    key: _mapKey,
    child: _map(context, onExpand: () => _expand(context)),
  );
}

class _Hero extends StatelessWidget {
  const _Hero({required this.label, required this.card});

  final String label;
  final SajuCard card;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final persona = ganPersona[card.gan]!;
    final gan = dayGanText[card.gan]!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            SkyClock(
              builder: (context, clock) => CustomPaint(
                size: const Size.square(64),
                painter: FloatingCharacterPainter(
                  element: card.gan.ohaeng,
                  seed: 'hero|$label',
                  clock: clock,
                  halo: AppTheme.goldSoft,
                  glow: 0.8,
                ),
              ),
            ),
            const SizedBox(width: Sp.lg),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(tr('{name}님의 인연 지도', {'name': label}),
                      style: text.bodyMedium),
                  const SizedBox(height: 2),
                  Semantics(
                    header: true,
                    child: Text(
                      persona.title,
                      style: text.headlineSmall!.copyWith(
                        color: AppTheme.goldSoft,
                      ),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(persona.tagline, style: text.bodyMedium),
                ],
              ),
            ),
          ],
        ),
        InyeonFold(
          title: tr('왜 이런 칭호일까요?'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr('일간이 {gan}{ohaeng}, {nature|이에요/예요}. '
                    '사주에서 일간은 나 자신을 뜻해요.', {
                  'gan': card.gan.label,
                  'ohaeng': card.gan.ohaeng.label,
                  'nature': gan.nature,
                }),
                style: text.titleSmall,
              ),
              const SizedBox(height: Sp.xs),
              Text(gan.body, style: text.bodyMedium),
            ],
          ),
        ),
      ],
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.headline,
    required this.body,
    required this.note,
  });

  final String headline;
  final String body;
  final String note;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(Sp.lg),
      decoration: BoxDecoration(
        color: AppTheme.inkSoft,
        borderRadius: BorderRadius.circular(Rad.card),
        border: Border.all(color: AppTheme.gold.withValues(alpha: 0.18)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr('지도 한줄평'),
            style: text.labelMedium!.copyWith(color: AppTheme.gold),
          ),
          const SizedBox(height: Sp.xs),
          Text(headline, style: text.titleMedium),
          const SizedBox(height: Sp.xs),
          Text(body, style: text.bodyMedium),
          const SizedBox(height: Sp.md),
          Text(note, style: text.bodySmall),
        ],
      ),
    );
  }
}

class _CountChips extends StatelessWidget {
  const _CountChips({required this.counts});

  final Map<RelationSector, int> counts;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Wrap(
      spacing: Sp.sm,
      runSpacing: Sp.sm,
      children: [
        for (final s in RelationSector.values)
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: Sp.md,
              vertical: Sp.xs,
            ),
            decoration: BoxDecoration(
              color: sectorTint(s).withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(Rad.pill),
            ),
            child: Text(
              tr('{sector} {n}명', {'sector': sectorShort[s], 'n': counts[s]}),
              style: text.labelMedium!.copyWith(
                color: counts[s] == 0 ? AppTheme.textDim : sectorTint(s),
              ),
            ),
          ),
      ],
    );
  }
}

/// 오늘 궁합순 전체 목록. 같은 점수는 같은 순위(1, 2, 2, 4).
class _RankedList extends StatelessWidget {
  const _RankedList({required this.nodes, required this.onTap});

  final List<MapNode> nodes;
  final ValueChanged<MapNode> onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final colors = Theme.of(context).colorScheme;
    final sorted = [...nodes]
      ..sort((a, b) {
        final byScore = b.relation.score.compareTo(a.relation.score);
        return byScore != 0 ? byScore : a.id.compareTo(b.id);
      });
    final ranks = <int>[];
    for (var i = 0; i < sorted.length; i++) {
      ranks.add(
        i > 0 && sorted[i].relation.score == sorted[i - 1].relation.score
            ? ranks[i - 1]
            : i + 1,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            tr('전체 인연 {n}명 · 오늘 궁합순', {'n': nodes.length}),
            style: text.titleLarge,
          ),
        ),
        const SizedBox(height: Sp.sm),
        if (nodes.isEmpty) ...[
          const SizedBox(height: Sp.xs),
          Text(tr('아직 연결된 인연이 없어요.'), style: text.bodyLarge),
        ],
        for (var i = 0; i < sorted.length; i++) ...[
          if (i > 0) const Divider(height: 1),
          Semantics(
            button: true,
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                key: ValueKey('inyeon-person-${sorted[i].id}'),
                onTap: () => onTap(sorted[i]),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: Sp.md),
                    child: Row(
                      children: [
                        _RankBadge(ranks[i]),
                        const SizedBox(width: Sp.sm),
                        ExcludeSemantics(
                          child: CustomPaint(
                            size: const Size.square(40),
                            painter: FloatingCharacterPainter(
                              element: sorted[i].card.gan.ohaeng,
                              seed: sorted[i].id,
                              halo: sectorTint(sorted[i].relation.sector),
                              glow: glowOf(sorted[i].relation.score),
                            ),
                          ),
                        ),
                        const SizedBox(width: Sp.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                sorted[i].isMe
                                    ? tr('{name} (나)', {'name': sorted[i].displayName})
                                    : sorted[i].displayName,
                                style: text.titleSmall,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${sorted[i].relation.sector.title} · '
                                '${ganPersona[sorted[i].card.gan]!.title}',
                                style: text.bodySmall!.copyWith(
                                  color: sectorTint(sorted[i].relation.sector),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: Sp.sm),
                        Text(
                          tr('{n}점', {'n': sorted[i].relation.score}),
                          style: text.titleSmall!.copyWith(
                            color: AppTheme.tierColor(sorted[i].relation.score),
                          ),
                        ),
                        Icon(
                          Icons.chevron_right,
                          color: colors.onSurfaceVariant,
                          size: 24,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _RankBadge extends StatelessWidget {
  const _RankBadge(this.rank);

  final int rank;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final top = rank <= 3;
    return Semantics(
      label: tr('{rank}위', {'rank': rank}),
      child: ExcludeSemantics(
        child: Container(
          width: 28,
          height: 28,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: top ? AppTheme.gold.withValues(alpha: 0.18) : null,
            border: Border.all(color: top ? AppTheme.gold : AppTheme.inkLift),
          ),
          child: Text(
            '$rank',
            style: text.labelMedium!.copyWith(
              color: top ? AppTheme.goldSoft : AppTheme.textDim,
            ),
          ),
        ),
      ),
    );
  }
}

/// 크게 보기. 두 손가락으로 벌려 더 키울 수 있고, 얼굴은 그대로 눌린다.
class _FullMap extends StatelessWidget {
  const _FullMap({required this.map});

  final Widget map;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final width = math.min(MediaQuery.sizeOf(context).width - Sp.lg * 2, 520.0);
    return Scaffold(
      key: const ValueKey('inyeon-map-full'),
      backgroundColor: AppTheme.ink,
      appBar: AppBar(
        backgroundColor: AppTheme.ink,
        title: Text(tr('인연 지도')),
        leading: IconButton(
          tooltip: tr('닫기'),
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: InteractiveViewer(
                maxScale: 3,
                boundaryMargin: const EdgeInsets.all(Sp.section * 2),
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: SizedBox(width: width, child: map),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(Sp.lg),
              child: Text(tr('두 손가락으로 벌리면 더 크게 볼 수 있어요.'),
                  style: text.bodySmall),
            ),
          ],
        ),
      ),
    );
  }
}
