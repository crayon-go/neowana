import 'package:flutter/material.dart';

import '../core/install_invite.dart';
import '../core/lang.dart';
import '../core/seed.dart';
import '../core/theme.dart';
import '../data/fortune.dart';
import 'share_card.dart';
import 'ui.dart';
import 'share_frame.dart';

String dailyShareText(String name, DailyFortune fortune) {
  final args = {
    'name': name.trim(),
    'score': fortune.total,
    'headline': fortune.headline,
    'link': InstallInvite.storeLink(source: 'daily_share'),
  };
  return name.trim().isEmpty
      ? tr('오늘 총운 {score}점 — "{headline}"\n'
          '오늘 내 운세도 보러 가기 {link}', args)
      : tr('{name}님 오늘 총운 {score}점 — "{headline}"\n'
          '오늘 내 운세도 보러 가기 {link}', args);
}

/// 오늘 운세 공유 이미지. 상세 해설(광고로 여는 부분)은 싣지 않는다.
class DailyShareCard extends StatelessWidget {
  const DailyShareCard({super.key, required this.name, required this.fortune});

  final String name;
  final DailyFortune fortune;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final f = fortune;
    final color = AppTheme.tierColor(f.total);
    final d = f.date;
    final who = name.trim().isEmpty
        ? tr('오늘의 운세')
        : tr('{name}님의 오늘', {'name': name.trim()});

    return ShareCardFrame(
      theme: ShareTheme.daily,
      padding: const EdgeInsets.fromLTRB(Sp.xxl, Sp.xxl, Sp.xxl, Sp.xl),
      child: Column(
        children: [
          Text(tr('{y}년 {m}월 {d}일', {'y': d.year, 'm': d.month, 'd': d.day}),
              style: t.labelMedium),
          const SizedBox(height: Sp.sm),
          Text(
            who,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: t.titleSmall,
          ),
          const SizedBox(height: Sp.lg),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                '${f.total}',
                style: TextStyle(
                  color: color,
                  fontSize: 60,
                  fontWeight: FontWeight.w700,
                  height: 1,
                  letterSpacing: -2.5,
                ),
              ),
              const SizedBox(width: 2),
              Text(tr('점'), style: t.titleSmall?.copyWith(color: AppTheme.textDim)),
            ],
          ),
          const SizedBox(height: Sp.sm),
          Text(
            tr('총운 · {tier}', {'tier': FortuneTier.of(f.total).label}),
            style: t.labelMedium?.copyWith(color: color, letterSpacing: 1.4),
          ),
          const SizedBox(height: Sp.lg),
          Text(
            f.headline,
            textAlign: TextAlign.center,
            style: t.titleSmall?.copyWith(fontSize: 17, height: 1.5),
          ),
          const SizedBox(height: Sp.xl),
          Container(
            padding: const EdgeInsets.symmetric(vertical: Sp.md),
            decoration: BoxDecoration(
              color: AppTheme.ink.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(Rad.inner),
            ),
            child: Row(
              children: [
                for (final c in f.categories)
                  Expanded(child: _Category(category: c)),
              ],
            ),
          ),
          const SizedBox(height: Sp.md),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: Sp.sm,
            runSpacing: Sp.sm,
            children: [
              Pill(tr('행운의 색 {color}', {'color': f.lucky.color.name}),
                  color: AppTheme.goldSoft),
              Pill(tr('행운의 숫자 {n}', {'n': f.lucky.number}),
                  color: AppTheme.goldSoft),
            ],
          ),
          const SizedBox(height: Sp.xl),
          Divider(color: AppTheme.text.withValues(alpha: 0.08)),
          const SizedBox(height: Sp.md),
          const ShareWatermark(),
        ],
      ),
    );
  }
}

class _Category extends StatelessWidget {
  const _Category({required this.category});
  final CategoryFortune category;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = category;
    return Column(
      children: [
        Text(c.kind.emoji, style: const TextStyle(fontSize: 18)),
        const SizedBox(height: Sp.xs),
        // 네 칸에 '직장·학업운'이 다 들어가지 않아 '운'을 떼고 줄인다.
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(c.kind.label.replaceAll('운', ''), style: t.labelSmall),
        ),
        const SizedBox(height: 2),
        Text(
          '${c.score}',
          style: t.titleSmall?.copyWith(
            color: AppTheme.tierColor(c.score),
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}
