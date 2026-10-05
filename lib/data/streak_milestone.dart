/// 연속 방문 기념. 연속일수는 [Prefs.streak]가 세고, 여기서는 어떤 날이
/// 기념일인지와 문구만 정한다. 보상은 없다 — 광고 잠금은 건드리지 않고
/// 축하와 공유 카드만 준다.
library;

import '../core/lang.dart';

class StreakMilestone {
  const StreakMilestone(this.days, this.title, this.line);

  final int days;

  /// 예: '일주일 연속'
  final String title;
  final String line;
}

List<StreakMilestone> get streakMilestones => [
  StreakMilestone(
    3,
    tr('사흘 연속'),
    tr('운세와 사흘째 만났어요. 작은 습관이 시작됐어요.'),
  ),
  StreakMilestone(
    7,
    tr('일주일 연속'),
    tr('일주일을 한결같이 찾아왔어요. 하루의 기운을 챙기는 일이 자리 잡았어요.'),
  ),
  StreakMilestone(
    14,
    tr('2주 연속'),
    tr('벌써 2주예요. 매일의 흐름이 눈에 익기 시작했을 거예요.'),
  ),
  StreakMilestone(
    30,
    tr('한 달 연속'),
    tr('한 달 내내 하루를 열어 봤어요. 꾸준함이 가장 든든한 힘이에요.'),
  ),
  StreakMilestone(
    50,
    tr('50일 연속'),
    tr('50일 동안 하루도 빠지지 않았어요.'),
  ),
  StreakMilestone(
    100,
    tr('100일 연속'),
    tr('100일이에요. 이제 운세 보는 일이 일상이 됐어요.'),
  ),
  StreakMilestone(
    200,
    tr('200일 연속'),
    tr('200일을 함께했어요. 정말 오래 곁에 있어 주셨어요.'),
  ),
  StreakMilestone(
    365,
    tr('1년 연속'),
    tr('1년 내내 찾아 주셨어요. 고마워요.'),
  ),
];

/// [streak]일째가 기념일이면 그 기념, 아니면 null.
StreakMilestone? streakMilestoneAt(int streak) {
  for (final m in streakMilestones) {
    if (m.days == streak) return m;
  }
  return null;
}

/// [streak]보다 뒤에 오는 가장 가까운 기념. 마지막을 넘으면 null.
StreakMilestone? nextStreakMilestone(int streak) {
  for (final m in streakMilestones) {
    if (m.days > streak) return m;
  }
  return null;
}
