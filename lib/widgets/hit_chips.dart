import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../data/day_record.dart';
import 'ui.dart';

/// "어제 운세가 맞았나요?" 3단계 답 버튼.
class HitChips extends StatelessWidget {
  const HitChips({super.key, this.selected, required this.onSelect});

  final Hit? selected;
  final ValueChanged<Hit> onSelect;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (final hit in Hit.values) ...[
          SegmentChip(
            label: hit.label,
            selected: selected == hit,
            onTap: () => onSelect(hit),
          ),
          if (hit != Hit.values.last) const SizedBox(width: Sp.sm),
        ],
      ],
    );
  }
}

/// 이미 답한 결과를 보여주는 작은 배지.
class HitBadge extends StatelessWidget {
  const HitBadge({super.key, required this.hit});
  final Hit hit;

  @override
  Widget build(BuildContext context) {
    final color = switch (hit) {
      Hit.yes => AppTheme.gold,
      Hit.so => AppTheme.goldSoft,
      Hit.no => AppTheme.textDim,
    };
    return Pill(hit.label, color: color);
  }
}
