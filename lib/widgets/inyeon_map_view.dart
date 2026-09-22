import 'package:flutter/material.dart';

import '../data/content/relation_reading.dart';
import '../data/relation_role.dart';
import '../data/saju_card.dart';
import 'relation_map.dart';

/// Auxiliary diagram and its complete, scalable alternative. No route scaffold.
class InyeonMapView extends StatelessWidget {
  const InyeonMapView({
    super.key,
    required this.centerLabel,
    required this.centerCard,
    required this.nodes,
    required this.onTapNode,
    this.centerCaption,
  });

  final String centerLabel;
  final SajuCard centerCard;
  final List<MapNode> nodes;
  final ValueChanged<MapNode> onTapNode;
  final String? centerCaption;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final colors = Theme.of(context).colorScheme;
    final label = centerLabel.trim().isEmpty ? '이름 미설정' : centerLabel;
    return SafeArea(
      child: LayoutBuilder(builder: (context, constraints) {
        final scaled = MediaQuery.textScalerOf(context).scale(16) > 16;
        final showGraph =
            !scaled && constraints.maxWidth - 40 >= 340 && nodes.length <= 12;
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('$label님의 인연', style: text.headlineSmall),
                  const SizedBox(height: 8),
                  Text(
                    centerCaption ?? '방향은 $label님을 기준으로 읽어요.',
                    style: text.bodyMedium,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '방향은 오행 관계를 분류한 것으로 실제 관계를 예측하지 않아요. '
                    '배치를 위해 위치가 조정되며, 거리와 번호는 실제 관계의 가치나 순위가 아니에요.',
                    style: text.bodySmall,
                  ),
                  if (showGraph) ...[
                    const SizedBox(height: 12),
                    RelationMap(
                      centerLabel: label,
                      centerCard: centerCard,
                      nodes: nodes,
                      onTapNode: onTapNode,
                      minimal: true,
                    ),
                    const SizedBox(height: 8),
                    Text('지도 번호의 이름과 방향은 아래 전체 목록에서 확인해 주세요.',
                        style: text.bodySmall),
                  ] else ...[
                    const SizedBox(height: 20),
                    Text(
                      scaled
                          ? '큰 글자에서는 지도를 생략해요. 아래 목록에서 모든 인연과 방향을 확인할 수 있어요.'
                          : nodes.length > 12
                              ? '인연이 많아 지도를 생략해요. 아래 목록에 모든 인연을 담았어요.'
                              : '좁은 화면에서는 지도를 생략해요. 아래 목록에서 모든 인연과 방향을 확인할 수 있어요.',
                      style: text.bodyMedium,
                    ),
                  ],
                  const SizedBox(height: 28),
                  Semantics(
                    header: true,
                    child:
                        Text('전체 인연 ${nodes.length}명', style: text.titleLarge),
                  ),
                  if (nodes.isEmpty) ...[
                    const SizedBox(height: 12),
                    Text('아직 연결된 인연이 없어요.', style: text.bodyLarge),
                  ],
                  for (final sector in RelationSector.values) ...[
                    const SizedBox(height: 24),
                    Semantics(
                        header: true,
                        child: Text(sector.title, style: text.titleMedium)),
                    const SizedBox(height: 8),
                    const Divider(),
                    if (!nodes.any((node) => node.relation.sector == sector))
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child:
                            Text('이 방향의 인연은 아직 없어요.', style: text.bodyMedium),
                      ),
                    for (var i = 0; i < nodes.length; i++)
                      if (nodes[i].relation.sector == sector)
                        Semantics(
                          button: true,
                          child: Material(
                            color: Colors.transparent,
                            child: InkWell(
                              key: ValueKey('inyeon-person-${nodes[i].id}'),
                              onTap: () => onTapNode(nodes[i]),
                              child: ConstrainedBox(
                                constraints:
                                    const BoxConstraints(minHeight: 48),
                                child: Padding(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 16),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text('${i + 1}.', style: text.bodyMedium),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              '${nodes[i].displayName}${nodes[i].isMe ? ' (나)' : ''}',
                                              style: text.titleSmall,
                                            ),
                                            const SizedBox(height: 4),
                                            Text(sector.readingTitle,
                                                style: text.bodyMedium),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Icon(Icons.chevron_right,
                                          color: colors.onSurfaceVariant,
                                          size: 24),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                  ],
                ],
              ),
            ),
          ),
        );
      }),
    );
  }
}
