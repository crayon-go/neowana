import 'package:flutter/material.dart';

import '../core/ad_service.dart';
import '../core/daily_notice.dart';
import '../core/day_key.dart';
import '../core/lang.dart';
import '../core/notifications.dart';
import '../core/prefs.dart';
import '../core/record_store.dart';
import '../core/seed.dart';
import '../core/theme.dart';
import '../data/content/mascot_lines.dart';
import '../data/day_record.dart';
import '../data/fortune.dart';
import '../data/fortune_engine.dart';
import '../data/profile.dart';
import '../data/score_reason.dart';
import '../widgets/banner_ad_slot.dart';
import '../widgets/mascot.dart';
import '../widgets/reward_gate.dart';
import '../widgets/score_limits.dart';
import '../widgets/ui.dart';
import 'compat_screen.dart';
import 'saju_screen.dart';

/// 상세 운세. 리워드 광고로 잠금을 해제한다.
///
/// 잠긴 동안 내용은 흐리게 비쳐 보인다([RewardOverlay]) — 무엇을 얻는지는
/// 보이되 읽히지는 않게. 광고 게이트 문구 원칙은 [RewardGate]에 있다.
class DetailScreen extends StatefulWidget {
  const DetailScreen({
    super.key,
    required this.fortune,
    required this.profile,
    this.people,
  });

  final DailyFortune fortune;

  /// 내일 미리보기를 만들 때 쓴다.
  final Profile profile;

  /// "오늘 잘 맞는 인연"을 고를 인연 목록. 없으면 알림이 받아 둔 목록을 쓴다.
  final List<NoticePerson>? people;

  /// 잠금 안내에 보이는 혜택. 홈의 잠금 카드도 여기서 앞의 셋을 쓴다.
  /// 상세 화면의 잠금 안내는 [lockPreviews]로 보이는 셋을 뺀 나머지를 칩으로 쓴다.
  static List<String> get benefits => [
        tr('상황별 가이드'),
        tr('분야별 경우의 수'),
        tr('오늘의 사람·말'),
        tr('시간대별 흐름'),
        tr('작은 미션'),
        tr('내일 미리보기'),
      ];

  @override
  State<DetailScreen> createState() => _DetailScreenState();
}

/// 잠금 안내의 미리보기. 아래 화면의 섹션 제목 그대로, 첫 줄은 흐리게 보인다.
List<GatePreview> lockPreviews(DetailFortune d) => [
      if (d.moments.isNotEmpty)
        GatePreview(tr('오늘 이런 순간이 오면'), d.moments.first.moment),
      if (d.timeline.isNotEmpty)
        GatePreview(tr('시간대별 흐름'),
            '${d.timeline.first.slot} · ${d.timeline.first.text}'),
      if (d.missions.isNotEmpty)
        GatePreview(tr('오늘의 작은 미션'), d.missions.first),
    ];

class _DetailScreenState extends State<DetailScreen> {
  late bool _unlocked =
      Prefs.instance.isUnlocked(Prefs.featureDetail, widget.fortune.date);
  bool _showingAd = false;

  Future<void> _unlock() async {
    if (_showingAd || _unlocked) return;
    setState(() => _showingAd = true);
    // 시작 전 재고 없음만 fail-open. 광고 취소·동의 철회와 구분한다.
    final hadReadyAd = AdService.instance.isRewardedReady;
    try {
      final earned = await AdService.instance.showRewarded();
      if (!mounted || (hadReadyAd && !earned)) return;
      await Prefs.instance.unlock(Prefs.featureDetail, widget.fortune.date);
      if (!mounted) return;
      setState(() => _unlocked = true);
      if (!earned) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text(RewardGate.loadFailMessage)),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(tr('해설 열기 상태를 저장하지 못했어요. 다시 시도해 주세요.'))));
      }
    } finally {
      if (mounted) setState(() => _showingAd = false);
    }
  }

  Future<void> _toggleMission(RecordStore store, int index, bool done) async {
    try {
      await store.setMission(
        dayKey(widget.fortune.date),
        index,
        done,
        total: widget.fortune.total,
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr('미션을 저장하지 못했어요. 다시 시도해 주세요.'))),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.fortune.detail;
    final t = Theme.of(context).textTheme;
    final date = widget.fortune.date;
    final inyeon = bestInyeonOf(
      me: widget.profile,
      people: widget.people ?? Notifications.instance.people,
      date: date,
    );
    final tomorrow = const FortuneEngine().generate(
      widget.profile,
      DateTime(date.year, date.month, date.day + 1),
    );

    return Scaffold(
      appBar: AppBar(title: Text(tr('상세 운세'))),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Expanded(
              child: RewardOverlay(
                unlocked: _unlocked,
                title: tr('상세 운세가 준비됐어요'),
                previews: lockPreviews(d),
                benefits: [tr('분야별 경우의 수'), tr('오늘의 사람·말'), tr('내일 미리보기')],
                loading: _showingAd,
                onUnlock: _unlock,
                onLater: () => Navigator.pop(context),
                child: ListView(
                  padding: Sp.pageInsets,
                  physics: _unlocked
                      ? null
                      : const NeverScrollableScrollPhysics(), // 잠긴 동안 스크롤 차단
                  children: [
                    _Section(
                      title: tr('심층 해설'),
                      child: Text(d.deepDive, style: t.bodyLarge),
                    ),
                    const SizedBox(height: Sp.md),
                    _ReasonSection(fortune: widget.fortune),
                    const SizedBox(height: Sp.md),
                    _Section(
                      title: tr('오늘 이런 순간이 오면'),
                      child: _Spaced([
                        for (final m in d.moments)
                          _Lead(
                            lead: m.emoji,
                            title: m.moment,
                            body: m.guide,
                          ),
                      ]),
                    ),
                    const SizedBox(height: Sp.md),
                    const MascotSays(
                      pose: MascotPose.daonThinking,
                      text: detailMomentsTip,
                      height: 96,
                    ),
                    const SizedBox(height: Sp.md),
                    _Section(
                      title: tr('분야별 경우의 수'),
                      child: _Spaced([
                        for (final c in d.cases) _CaseBlock(cases: c),
                      ]),
                    ),
                    const SizedBox(height: Sp.md),
                    _Section(
                      title: tr('오늘의 사람'),
                      child: _Spaced([
                        _Lead(
                          lead: '🤝',
                          label: tr('곁에 두면 좋은 사람'),
                          title: d.helper.who,
                          body: d.helper.why,
                        ),
                        _Lead(
                          lead: '🚪',
                          label: tr('한 걸음 거리를 둘 사람'),
                          title: d.distant.who,
                          body: d.distant.why,
                        ),
                        if (inyeon != null)
                          _Lead(
                            lead: '💫',
                            label: tr('오늘 잘 맞는 인연'),
                            title: '${_nameOf(inyeon.person.name)} · '
                                '${inyeon.relation.roleLabel}',
                            body: inyeon.relation.line,
                          ),
                      ]),
                    ),
                    const SizedBox(height: Sp.md),
                    _Section(
                      title: tr('오늘의 말'),
                      child: _Spaced([
                        _Lead(
                          lead: '🗣',
                          label: tr('하면 좋은 말'),
                          title: '"${d.say.phrase}"',
                          body: d.say.why,
                        ),
                        _Lead(
                          lead: '🤐',
                          label: tr('아껴 둘 말'),
                          title: '"${d.hold.phrase}"',
                          body: d.hold.why,
                        ),
                      ]),
                    ),
                    const SizedBox(height: Sp.md),
                    _Section(
                      title: tr('시간대별 흐름'),
                      child: _Spaced([
                        for (final slot in d.timeline) _TimelineRow(slot: slot),
                      ]),
                    ),
                    const SizedBox(height: Sp.md),
                    MascotSays(
                      pose: MascotPose.daonGood,
                      text: detailTimelineTip(d.timeline),
                      height: 96,
                    ),
                    const SizedBox(height: Sp.md),
                    _Section(
                      title: tr('오늘의 작은 미션'),
                      child: _Missions(
                        missions: d.missions,
                        date: date,
                        onToggle: _toggleMission,
                      ),
                    ),
                    const SizedBox(height: Sp.md),
                    const MascotSays(
                      pose: MascotPose.daonCheer,
                      text: detailMissionTip,
                      height: 96,
                    ),
                    const SizedBox(height: Sp.md),
                    _Section(
                      title: tr('오늘 피해야 할 것'),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('⚠️', style: TextStyle(fontSize: 16)),
                          const SizedBox(width: Sp.sm),
                          Expanded(child: Text(d.caution, style: t.bodyLarge)),
                        ],
                      ),
                    ),
                    const SizedBox(height: Sp.md),
                    AppCard(
                      gradient: true,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Eyebrow(tr('오늘의 조언')),
                          const SizedBox(height: Sp.md),
                          Text(
                            d.advice,
                            style: t.titleSmall
                                ?.copyWith(fontSize: 17, height: 1.6),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: Sp.md),
                    _Section(
                      title: tr('내일 미리보기'),
                      child: _Lead(
                        lead: '🌙',
                        title: tr("내일은 '{headline}'",
                            {'headline': tomorrow.headline}),
                        body: tomorrowTrend(widget.fortune.total, tomorrow.total),
                      ),
                    ),
                    const SizedBox(height: Sp.section),
                    SectionHeader(tr('다음엔 어디로')),
                    EntryTile(
                      leading:
                          const MascotImage(MascotPose.daonScroll, height: 44),
                      title: tr('내 사주 보기'),
                      subtitle: tr('날마다 바뀌지 않는 타고난 기운이에요'),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => SajuScreen(profile: widget.profile),
                        ),
                      ),
                    ),
                    const SizedBox(height: Sp.sm),
                    EntryTile(
                      leading:
                          const MascotImage(MascotPose.yeoniHeart, height: 44),
                      title: tr('궁합 보기'),
                      subtitle: tr('오늘 그 사람과 나는 어떨까요?'),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) =>
                              CompatScreen(profile: widget.profile, date: date),
                        ),
                      ),
                    ),
                    const SizedBox(height: Sp.lg),
                  ],
                ),
              ),
            ),
            if (_unlocked) const BannerAdSlot(),
          ],
        ),
      ),
    );
  }

  static String _nameOf(String name) =>
      name.trim().isEmpty ? tr('이름 미설정') : tr('{name}님', {'name': name.trim()});
}

/// 내일 미리보기 문장. 점수는 내일 열어 볼 몫으로 남기고 오늘과의 차이만 말한다.
String tomorrowTrend(int today, int tomorrow) {
  final delta = tomorrow - today;
  if (delta > 5) return tr('오늘보다 흐름이 올라가요. 오늘 미룬 일은 내일 꺼내도 좋아요.');
  if (delta < -5) return tr('오늘보다 조금 차분해져요. 중요한 일은 오늘 끝내 두세요.');
  return tr('오늘과 비슷한 흐름이 이어져요. 오늘 잘된 방식을 내일도 그대로 써 보세요.');
}

/// 이 점수인 이유. 오늘 점수는 사주 계산이 아니라 시드로 정해지므로
/// 구간과 분야별 높낮이만 말하고, 정하는 방식은 펼쳐서 있는 그대로 보여준다.
class _ReasonSection extends StatelessWidget {
  const _ReasonSection({required this.fortune});
  final DailyFortune fortune;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final reason = fortuneReasonLine(fortune);
    return AppCard(
      padding: const EdgeInsets.fromLTRB(Sp.xl, Sp.xl, Sp.xl, Sp.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Eyebrow(tr('이 점수인 이유'), color: AppTheme.goldSoft),
          const SizedBox(height: Sp.lg),
          Text(keepWords(reason), semanticsLabel: reason, style: t.bodyLarge),
          const SizedBox(height: Sp.sm),
          Disclosure(
            label: tr('점수는 어떻게 정해지나요?'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final line in fortuneScoreMethod) ...[
                  Text(keepWords('• $line'),
                      semanticsLabel: line, style: t.bodyMedium),
                  const SizedBox(height: Sp.sm),
                ],
                const SizedBox(height: Sp.xs),
                _TierScale(current: FortuneTier.of(fortune.total)),
                const SizedBox(height: Sp.lg),
                const ScoreLimits(lines: fortuneScoreLimits),
                const SizedBox(height: Sp.md),
                Footnote(keepWords(tr("타고난 사주 풀이는 '내 사주'에서 따로 볼 수 있어요. "
                    '운세는 재미로 보는 창작 콘텐츠예요.'))),
                const SizedBox(height: Sp.md),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 네 구간을 한 줄에 나란히 놓고 오늘 구간만 칠한다.
class _TierScale extends StatelessWidget {
  const _TierScale({required this.current});
  final FortuneTier current;

  /// 칸이 좁아 범위는 짧게 쓴다. 문장에는 [tierRange]를 쓴다.
  static Map<FortuneTier, String> get _short => {
        FortuneTier.great: tr('80점~'),
        FortuneTier.good: tr('65~79점'),
        FortuneTier.fair: tr('52~64점'),
        FortuneTier.caution: tr('~51점'),
      };

  /// 구간 색을 고르려고 구간 안의 점수 하나를 댄다.
  static const _floor = {
    FortuneTier.great: 80,
    FortuneTier.good: 65,
    FortuneTier.fair: 52,
    FortuneTier.caution: 40,
  };

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Row(
      children: [
        for (final (i, tier) in FortuneTier.values.indexed) ...[
          if (i > 0) const SizedBox(width: Sp.xs),
          Expanded(
            child: Semantics(
              selected: tier == current,
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: Sp.sm),
                decoration: BoxDecoration(
                  color: tier == current
                      ? AppTheme.tierColor(_floor[tier]!)
                      : AppTheme.inkLift,
                  borderRadius: BorderRadius.circular(Rad.inner),
                ),
                child: Column(
                  children: [
                    Text(
                      tier.label,
                      style: t.labelMedium?.copyWith(
                        color: tier == current
                            ? AppTheme.ink
                            : AppTheme.tierColor(_floor[tier]!),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        _short[tier]!,
                        maxLines: 1,
                        style: t.labelSmall?.copyWith(
                          color: tier == current ? AppTheme.ink : null,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Eyebrow(title, color: AppTheme.goldSoft),
          const SizedBox(height: Sp.lg),
          child,
        ],
      ),
    );
  }
}

class _TimelineRow extends StatelessWidget {
  const _TimelineRow({required this.slot});
  final TimeSlotFortune slot;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final color = AppTheme.tierColor(slot.score);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          margin: const EdgeInsets.only(top: 7),
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: Sp.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 큰 글씨에서 시간대 이름이 길면 점수를 다음 줄로 넘긴다.
              Wrap(
                spacing: Sp.sm,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(slot.slot, style: t.titleSmall),
                  Text(
                    tr('{score}점', {'score': slot.score}),
                    style: t.labelMedium?.copyWith(color: color),
                  ),
                ],
              ),
              const SizedBox(height: Sp.xs),
              Text(slot.text, style: t.bodyMedium),
              const SizedBox(height: Sp.xs),
              Text(
                '→ ${slot.action}',
                style: t.bodyMedium?.copyWith(color: AppTheme.goldSoft),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// 항목 사이에 같은 간격을 둔다.
class _Spaced extends StatelessWidget {
  const _Spaced(this.children);
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, c) in children.indexed) ...[
          if (i > 0) const SizedBox(height: Sp.lg),
          c,
        ],
      ],
    );
  }
}

/// 이모지 하나를 앞에 두고 (작은 이름표) · 굵은 한 줄 · 풀이를 쌓는다.
class _Lead extends StatelessWidget {
  const _Lead({
    required this.lead,
    required this.title,
    required this.body,
    this.label,
  });
  final String lead;
  final String? label;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ExcludeSemantics(
          child: Text(lead, style: const TextStyle(fontSize: 18)),
        ),
        const SizedBox(width: Sp.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (label != null) ...[
                Text(
                  label!,
                  style: t.labelMedium?.copyWith(color: AppTheme.gold),
                ),
                const SizedBox(height: 2),
              ],
              Text(title, style: t.titleSmall),
              const SizedBox(height: Sp.xs),
              Text(keepWords(body), semanticsLabel: body, style: t.bodyMedium),
            ],
          ),
        ),
      ],
    );
  }
}

class _CaseBlock extends StatelessWidget {
  const _CaseBlock({required this.cases});
  final CategoryCases cases;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final color = AppTheme.tierColor(cases.score);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: Sp.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              '${cases.kind.emoji} ${cases.kind.label}',
              style: t.titleSmall,
            ),
            Text(
              tr('{score}점', {'score': cases.score}),
              style: t.labelMedium?.copyWith(color: color),
            ),
          ],
        ),
        for (final b in cases.branches) ...[
          const SizedBox(height: Sp.sm),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(Sp.md),
            decoration: BoxDecoration(
              color: AppTheme.inkLift,
              borderRadius: BorderRadius.circular(Rad.inner),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  b.label,
                  style: t.labelMedium?.copyWith(color: AppTheme.gold),
                ),
                const SizedBox(height: Sp.xs),
                Text(b.text, style: t.bodyMedium),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// 오늘의 작은 미션. 체크한 번호는 기록 탭의 그날 기록에 남는다.
/// 기록 저장소가 아직 열리지 않았으면 체크할 수 없다.
class _Missions extends StatelessWidget {
  const _Missions({
    required this.missions,
    required this.date,
    required this.onToggle,
  });
  final List<String> missions;
  final DateTime date;
  final Future<void> Function(RecordStore store, int index, bool done) onToggle;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final store = RecordStore.current;
    Widget list(Set<int> done) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, m) in missions.indexed)
          Semantics(
            checked: done.contains(i),
            enabled: store != null,
            child: InkWell(
              borderRadius: BorderRadius.circular(Rad.inner),
              onTap: store == null
                  ? null
                  : () => onToggle(store, i, !done.contains(i)),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: Sp.sm),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      done.contains(i)
                          ? Icons.check_circle_rounded
                          : Icons.radio_button_unchecked_rounded,
                      size: 22,
                      color: done.contains(i)
                          ? AppTheme.gold
                          : AppTheme.textDim,
                    ),
                    const SizedBox(width: Sp.md),
                    Expanded(
                      child: Text(
                        m,
                        style: t.bodyLarge?.copyWith(
                          color: done.contains(i)
                              ? AppTheme.textDim
                              : null,
                          decoration: done.contains(i)
                              ? TextDecoration.lineThrough
                              : null,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        const SizedBox(height: Sp.sm),
        Footnote(
          store == null
              ? tr('기록을 불러오는 중이라 아직 체크할 수 없어요.')
              : tr('체크한 미션은 기록 탭의 오늘 기록에 {done}/{total}로 남아요.',
                  {'done': done.length, 'total': DayRecord.missionCount}),
        ),
      ],
    );

    if (store == null) return list(const {});
    return ValueListenableBuilder<int>(
      valueListenable: store.changes,
      builder: (context, _, _) =>
          list(store.get(dayKey(date))?.missions ?? const {}),
    );
  }
}
