import 'package:flutter/material.dart';

import '../core/lang.dart';
import '../core/theme.dart';
import 'mascot.dart' show keepWords;

/// 점수 설명 끝의 '점수가 말해 주지 않는 것'. 점수를 예언이나 보증으로 읽지 않게
/// 점수 바로 옆(펼친 설명 안)에서 한 번 더 말한다.
class ScoreLimits extends StatelessWidget {
  const ScoreLimits({super.key, required this.lines});

  final List<String> lines;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(tr('점수가 말해 주지 않는 것'),
            style: t.titleSmall?.copyWith(color: AppTheme.goldSoft)),
        const SizedBox(height: Sp.sm),
        for (final line in lines) ...[
          Text(keepWords('• $line'), semanticsLabel: line, style: t.bodyMedium),
          const SizedBox(height: Sp.sm),
        ],
      ],
    );
  }
}
