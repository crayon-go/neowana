import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../data/day_record.dart';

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
          Expanded(
            child: InkWell(
              onTap: () => onSelect(hit),
              borderRadius: BorderRadius.circular(12),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                padding: const EdgeInsets.symmetric(vertical: 12),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: selected == hit ? AppTheme.gold : AppTheme.inkLift,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  hit.label,
                  style: TextStyle(
                    color: selected == hit ? AppTheme.ink : AppTheme.textDim,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
          if (hit != Hit.values.last) const SizedBox(width: 8),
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

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        hit.label,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
