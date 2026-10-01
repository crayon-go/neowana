import 'package:flutter/material.dart';

import '../core/analytics.dart';
import '../core/daily_notice.dart';
import '../core/day_key.dart';
import '../core/install_invite.dart';
import '../core/theme.dart';
import '../data/profile.dart';
import '../data/weekly_report.dart';
import '../widgets/banner_ad_slot.dart';
import '../widgets/inyeon_sky.dart' show InyeonMotion;
import '../widgets/ohaeng_character.dart';
import '../widgets/share_card.dart';
import '../widgets/ui.dart';
import '../widgets/share_frame.dart';
import '../widgets/celebration.dart';

String _days(List<int> days) =>
    '${days.map((i) => weekdayNames[i]).join('·')}요일';

String weeklyShareText(String name, WeeklyReport r) {
  final who = name.trim().isEmpty ? '' : '${name.trim()}님의 ';
  final star = r.star;
  final top = r.top!;
  final line = star != null
      ? '기운이 오르는 인연은 ${star.called} (${_days(star.boostDays)})'
      : '가장 잘 맞는 인연은 ${top.called} (평균 ${top.average}점)';
  return '$who이번 주 인연 리포트 — $line\n'
      '나도 인연 리포트 받아보기 '
      '${InstallInvite.storeLink(source: 'weekly_share')}';
}

String _reasonText(DayPickReason reason) => switch (reason) {
  DayPickReason.boosts => '기운이 오르는 날',
  DayPickReason.matches => '같은 기운이 흐르는 날',
  DayPickReason.score => '궁합이 가장 좋은 날',
};

/// 주간 인연 리포트. 월요일 알림을 누르거나 인연 탭에서 연다.
class WeeklyReportScreen extends StatefulWidget {
  const WeeklyReportScreen({
    super.key,
    required this.profile,
    required this.date,
    required this.people,
    this.from = 'tab',
  });

  final Profile profile;
  final DateTime date;
  final List<NoticePerson> people;

  /// 'tab' 또는 'notice'. 이용 통계에만 쓴다.
  final String from;

  @override
  State<WeeklyReportScreen> createState() => _WeeklyReportScreenState();
}

class _WeeklyReportScreenState extends State<WeeklyReportScreen> {
  late final WeeklyReport _r = weeklyReportOf(
    me: widget.profile,
    people: widget.people,
    date: widget.date,
  );

  @override
  void initState() {
    super.initState();
    Analytics.log('weekly_report_open', {
      'from': widget.from,
      'people': widget.people.length,
    });
  }

  String get _name => widget.profile.name.trim();

  Future<void> _share() => showSharePreview(
    context,
    card: WeeklyShareCard(name: _name, report: _r),
    fileName: 'neowana_weekly_${dayKey(_r.start)}',
    text: weeklyShareText(_name, _r),
    type: 'weekly',
  );

  @override
  Widget build(BuildContext context) {
    final r = _r;
    final top = r.top;
    return Scaffold(
      appBar: AppBar(title: const Text('이번 주 인연 리포트')),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Expanded(
              child: top == null
                  ? const _Empty()
                  : ListView(
                      padding: Sp.pageInsets,
                      children: [
                        _Hero(report: r),
                        const SizedBox(height: Sp.md),
                        OutlinedButton.icon(
                          onPressed: _share,
                          icon: const Icon(
                            Icons.ios_share_rounded,
                            size: 20,
                            color: AppTheme.gold,
                          ),
                          label: const Text(
                            '리포트 공유하기',
                            style: TextStyle(color: AppTheme.gold),
                          ),
                        ),
                        const SizedBox(height: Sp.section),
                        const SectionHeader(
                          '요일별로 챙기면 좋은 인연',
                          subtitle: '그날의 일진이 기운을 북돋는 사람이에요',
                        ),
                        AppCard(
                          padding: const EdgeInsets.symmetric(
                            horizontal: Sp.xl,
                            vertical: Sp.xs,
                          ),
                          child: Column(
                            children: [
                              for (final d in r.days) ...[
                                _DayRow(
                                  day: d,
                                  today: d.date == dayStart(widget.date),
                                ),
                                if (d != r.days.last) const Divider(),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: Sp.section),
                        SectionHeader(
                          '이번 주 나의 흐름',
                          subtitle:
                              '오늘의 운세 총운 · 가장 좋은 날은 '
                              '${r.myBestDay.weekday}요일',
                        ),
                        AppCard(
                          padding: const EdgeInsets.fromLTRB(
                            Sp.lg,
                            Sp.xl,
                            Sp.lg,
                            Sp.lg,
                          ),
                          child: _WeekChart(
                            report: r,
                            today: dayStart(widget.date),
                          ),
                        ),
                        const SizedBox(height: Sp.section),
                        const SectionHeader(
                          '이번 주 궁합 순위',
                          subtitle: '월~일 7일 평균 · 지난주와 비교',
                        ),
                        AppCard(
                          padding: const EdgeInsets.symmetric(
                            horizontal: Sp.xl,
                            vertical: Sp.xs,
                          ),
                          child: Column(
                            children: [
                              for (final (i, p) in r.people.indexed) ...[
                                _RankRow(
                                  rank: i + 1,
                                  person: p,
                                  rising: identical(p, r.rising),
                                ),
                                if (i != r.people.length - 1) const Divider(),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: Sp.md),
                        const Footnote(
                          '궁합 점수는 인연 화면과 같아요. 두 사람의 사주 요약에 그날 '
                          '일진의 오행을 더해 계산하고, 순위는 월요일부터 일요일까지 '
                          '7일 평균이에요. 결과는 오락용 콘텐츠예요.',
                        ),
                      ],
                    ),
            ),
            const BannerAdSlot(),
          ],
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(Sp.page),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const EmojiBadge('📮'),
            const SizedBox(height: Sp.lg),
            Text('아직 인연이 없어요', style: t.titleMedium),
            const SizedBox(height: Sp.sm),
            Text(
              '친구를 연결하거나 지인을 등록하면\n매주 월요일 인연 리포트가 와요.',
              textAlign: TextAlign.center,
              style: t.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.report});
  final WeeklyReport report;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final r = report;
    final star = r.star;
    final p = star ?? r.top!;
    final best = p.days[p.bestDay];
    return CelebrationBurst(
        bursts: 1,
        strength: 0.85,
        origin: const Alignment(0, -0.15),
        child: ShareCardFrame(
      theme: ShareTheme.weekly,
      padding: const EdgeInsets.fromLTRB(Sp.xl, Sp.xxl, Sp.xl, Sp.xl),
      child: Column(
        children: [
          Text(
            r.rangeLabel,
            style: t.labelLarge?.copyWith(color: AppTheme.gold),
          ),
          const SizedBox(height: Sp.sm),
          Text(
            star != null ? '이번 주 기운이 오르는 인연' : '이번 주 가장 잘 맞는 인연',
            style: t.titleMedium,
          ),
          const SizedBox(height: Sp.xl),
          JumpOnce(child: OhaengCharacter(
            element: p.person.card.gan.ohaeng,
            seed: p.person.pairKey,
            size: 88,
            animate: InyeonMotion.enabledOf(context),
            ring: AppTheme.tierColor(p.average),
          )),
          const SizedBox(height: Sp.lg),
          Text(
            p.called,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: t.headlineSmall,
          ),
          const SizedBox(height: Sp.sm),
          Text(
            star != null
                ? '${_days(star.boostDays)}, 그날의 일진이 ${p.called}의 '
                      '기운을 북돋아요. 연락하거나 만나기 좋은 날이에요.'
                : '이번 주 내내 궁합이 가장 좋아요. '
                      '${weekdayNames[p.bestDay]}요일에 특히 잘 맞아요.',
            textAlign: TextAlign.center,
            style: t.bodyMedium,
          ),
          const SizedBox(height: Sp.lg),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: Sp.sm,
            runSpacing: Sp.sm,
            children: [
              Pill('이번 주 평균 ${p.average}점', color: AppTheme.goldSoft),
              Pill(
                '${weekdayNames[p.bestDay]}요일 ${best.score}점',
                color: AppTheme.goldSoft,
              ),
              if (p.delta != 0)
                Pill(
                  '지난주보다 ${p.delta > 0 ? '+' : ''}${p.delta}',
                  color: p.delta > 0 ? AppTheme.goldSoft : AppTheme.textDim,
                ),
            ],
          ),
        ],
      ),
    ),
      );
  }
}

class _DayRow extends StatelessWidget {
  const _DayRow({required this.day, required this.today});
  final WeeklyDay day;
  final bool today;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final d = day;
    final pick = d.pick!;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Sp.md),
      child: Row(
        children: [
          SizedBox(
            width: 48,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  d.weekday,
                  style: t.titleSmall?.copyWith(
                    color: today ? AppTheme.gold : null,
                  ),
                ),
                Text(
                  today ? '오늘' : '${d.date.month}/${d.date.day}',
                  style: t.labelSmall?.copyWith(
                    color: today ? AppTheme.gold : null,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  pick.called,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.bodyLarge,
                ),
                const SizedBox(height: 2),
                Text(
                  '${d.pillar.label}일 · ${_reasonText(d.reason)}',
                  style: t.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(width: Sp.md),
          Text(
            '${d.pickScore}',
            style: t.titleSmall?.copyWith(
              color: AppTheme.tierColor(d.pickScore),
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

/// 이번 주 내 총운 막대. 가장 좋은 날은 금색, 오늘은 굵게.
class _WeekChart extends StatelessWidget {
  const _WeekChart({required this.report, required this.today});
  final WeeklyReport report;
  final DateTime today;

  static const _height = 88.0;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final best = report.myBestDay;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (final d in report.days)
          Expanded(
            child: Semantics(
              label: '${d.weekday}요일 ${d.myScore}점',
              excludeSemantics: true,
              child: Column(
                children: [
                  Text(
                    '${d.myScore}',
                    style: t.labelSmall?.copyWith(
                      color: d == best ? AppTheme.gold : AppTheme.textDim,
                    ),
                  ),
                  const SizedBox(height: Sp.xs),
                  Container(
                    width: 16,
                    // 30점을 바닥으로 두어 날 사이 차이가 눈에 보이게 한다.
                    height: _height * ((d.myScore - 30) / 70).clamp(0.1, 1.0),
                    decoration: BoxDecoration(
                      color: AppTheme.tierColor(d.myScore),
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  const SizedBox(height: Sp.sm),
                  Text(
                    d.weekday,
                    style: t.labelSmall?.copyWith(
                      color: d == best
                          ? AppTheme.gold
                          : d.date == today
                          ? AppTheme.text
                          : null,
                      fontWeight: d == best || d.date == today
                          ? FontWeight.w700
                          : null,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _RankRow extends StatelessWidget {
  const _RankRow({
    required this.rank,
    required this.person,
    required this.rising,
  });

  final int rank;
  final WeeklyPerson person;
  final bool rising;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final p = person;
    final delta = p.delta;
    // 가장 좋은 요일은 그날 일진을 다 같이 받아 여럿이 겹치기 쉽다. 사람마다
    // 다른 북돋는 요일을 먼저 보여준다.
    final when = p.boostDays.isNotEmpty
        ? '${_days(p.boostDays)}에 기운이 올라요'
        : '${weekdayNames[p.bestDay]}요일이 가장 좋아요';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Sp.md),
      child: Row(
        children: [
          SizedBox(
            width: 24,
            child: Text(
              '$rank',
              style: t.titleSmall?.copyWith(
                color: rank == 1 ? AppTheme.gold : AppTheme.textDim,
              ),
            ),
          ),
          OhaengCharacter(
            element: p.person.card.gan.ohaeng,
            seed: p.person.pairKey,
            size: 36,
            animate: false,
          ),
          const SizedBox(width: Sp.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  p.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.bodyLarge,
                ),
                const SizedBox(height: 2),
                Text(
                  rising ? '지난주보다 가까워졌어요 · $when' : when,
                  style: t.bodySmall?.copyWith(
                    color: rising ? AppTheme.gold : null,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: Sp.md),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${p.average}',
                style: t.titleSmall?.copyWith(
                  color: AppTheme.tierColor(p.average),
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                delta > 0
                    ? '▲$delta'
                    : delta < 0
                    ? '▼${-delta}'
                    : '–',
                style: t.labelSmall?.copyWith(
                  color: delta > 0 ? AppTheme.gold : AppTheme.textDim,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 주간 인연 리포트 공유 이미지.
class WeeklyShareCard extends StatelessWidget {
  const WeeklyShareCard({super.key, required this.name, required this.report});

  final String name;
  final WeeklyReport report;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final r = report;
    final star = r.star;
    final p = star ?? r.top!;
    final who = name.trim().isEmpty ? '나의 이번 주 인연' : '${name.trim()}님의 이번 주 인연';
    final myBest = r.myBestDay;
    return ShareCardFrame(
      theme: ShareTheme.weekly,
      padding: const EdgeInsets.fromLTRB(Sp.xxl, Sp.xxl, Sp.xxl, Sp.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            r.rangeLabel,
            style: t.labelMedium?.copyWith(color: AppTheme.gold),
          ),
          const SizedBox(height: Sp.sm),
          Text(
            who,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: t.titleSmall,
          ),
          const SizedBox(height: Sp.xl),
          OhaengCharacter(
            element: p.person.card.gan.ohaeng,
            seed: p.person.pairKey,
            size: 72,
            animate: false,
            ring: AppTheme.tierColor(p.average),
          ),
          const SizedBox(height: Sp.md),
          Text(
            star != null ? '기운이 오르는 인연' : '가장 잘 맞는 인연',
            style: t.labelMedium,
          ),
          const SizedBox(height: Sp.xs),
          Text(
            p.called,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: t.titleLarge,
          ),
          const SizedBox(height: Sp.xs),
          Text(
            star != null ? _days(star.boostDays) : '평균 ${p.average}점',
            style: t.bodySmall?.copyWith(color: AppTheme.goldSoft),
          ),
          const SizedBox(height: Sp.xl),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: Sp.lg,
              vertical: Sp.sm,
            ),
            decoration: BoxDecoration(
              color: AppTheme.ink.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(Rad.inner),
            ),
            child: Column(
              children: [
                for (final (i, q) in r.people.take(3).indexed)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: Sp.xs),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 20,
                          child: Text(
                            '${i + 1}',
                            style: t.labelMedium?.copyWith(
                              color: i == 0 ? AppTheme.gold : null,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            q.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: t.bodyMedium?.copyWith(color: AppTheme.text),
                          ),
                        ),
                        Text(
                          '${q.average}점',
                          style: t.labelLarge?.copyWith(
                            color: AppTheme.tierColor(q.average),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: Sp.md),
          Pill(
            '내 최고의 날 · ${myBest.weekday}요일 ${myBest.myScore}점',
            color: AppTheme.goldSoft,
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
