import 'package:flutter/material.dart';

import '../core/analytics.dart';
import '../core/day_key.dart';
import '../core/install_invite.dart';
import '../core/lang.dart';
import '../core/theme.dart';
import '../core/today.dart';
import '../data/profile.dart';
import '../data/saju_card.dart';
import '../data/streak_milestone.dart';
import 'celebration.dart';
import 'share_frame.dart';
import 'share_card.dart';
import 'ui.dart';
import 'character_hop.dart';

String streakShareText(String name, int streak) {
  final args = {
    'name': name.trim(),
    'n': streak,
    'link': InstallInvite.storeLink(source: 'streak_share'),
  };
  return name.trim().isEmpty
      ? tr('너와 나의 운세를 {n}일 연속으로 열었어요. '
          '나도 오늘의 운세 보기 {link}', args)
      : tr('{name}님은 너와 나의 운세를 {n}일 연속으로 열었어요. '
          '나도 오늘의 운세 보기 {link}', args);
}

/// 연속 방문 기념 시트. 기념일이면 처음 열릴 때 축하로, 아니면 홈의
/// '🔥 N일 연속'을 눌렀을 때 지금까지와 다음 기념을 보여준다.
/// 공유는 광고로 막지 않는다.
Future<void> showStreakSheet(
  BuildContext context, {
  required Profile profile,
  required int streak,
}) {
  final milestone = streakMilestoneAt(streak);
  Analytics.log(milestone != null ? 'streak_milestone' : 'streak_open', {
    'days': streak,
  });
  return showSharePreview(
    context,
    card: StreakShareCard(name: profile.name, streak: streak, profile: profile),
    fileName: 'neowana_streak_${dayKey(Today.instance.date)}',
    text: streakShareText(profile.name, streak),
    type: 'streak',
    title: milestone != null
        ? tr('{title}을 채웠어요', {'title': milestone.title})
        : tr('{n}일 연속으로 만나고 있어요', {'n': streak}),
  );
}

class StreakShareCard extends StatelessWidget {
  const StreakShareCard({
    super.key,
    required this.name,
    required this.streak,
    required this.profile,
  });

  final String name;
  final int streak;
  final Profile profile;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final milestone = streakMilestoneAt(streak);
    final next = nextStreakMilestone(streak);
    final who = name.trim().isEmpty
        ? tr('나와 운세')
        : tr('{name}님과 운세', {'name': name.trim()});
    final frame = ShareCardFrame(
      theme: ShareTheme.streak,
      padding: const EdgeInsets.fromLTRB(Sp.xxl, Sp.xxl, Sp.xxl, Sp.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            milestone != null ? tr('연속 방문 기념') : tr('연속 방문'),
            style: t.labelMedium?.copyWith(color: AppTheme.gold),
          ),
          const SizedBox(height: Sp.xl),
          CharacterHop(
            element: SajuCard.of(profile).gan.ohaeng,
            seed: 'streak',
            size: 88,
            ring: AppTheme.gold,
          ),
          const SizedBox(height: Sp.lg),
          Text(
            milestone?.title ?? tr('{n}일 연속', {'n': streak}),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: t.headlineSmall,
          ),
          const SizedBox(height: Sp.xs),
          Text(
            who,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: t.bodyMedium?.copyWith(color: AppTheme.goldSoft),
          ),
          const SizedBox(height: Sp.md),
          Text(
            milestone?.line ?? tr('하루도 거르지 않고 오늘의 운세를 열었어요.'),
            textAlign: TextAlign.center,
            style: t.bodyMedium,
          ),
          const SizedBox(height: Sp.lg),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: Sp.sm,
            runSpacing: Sp.sm,
            children: [
              Pill(tr('{n}일째', {'n': streak}), color: AppTheme.goldSoft),
              if (next != null)
                Pill(
                  tr('{title} 기념까지 {n}일',
                      {'title': next.title, 'n': next.days - streak}),
                  color: AppTheme.textDim,
                ),
            ],
          ),
          const SizedBox(height: Sp.xl),
          Divider(color: AppTheme.text.withValues(alpha: 0.08)),
          const SizedBox(height: Sp.md),
          const ShareWatermark(),
        ],
      ),
    );
    // 기념일에만 금빛 가루가 한 번 터진다. 그냥 열어 본 날은 조용하다.
    return milestone == null
        ? frame
        : CelebrationBurst(origin: const Alignment(0, -0.3), child: frame);
  }
}
