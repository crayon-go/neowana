import 'package:flutter/material.dart';

import '../core/lang.dart';
import '../core/seed.dart';
import '../core/theme.dart';
import '../core/today.dart';
import '../data/content/saju_text.dart';
import '../data/new_year.dart';
import '../data/profile.dart';
import '../data/saju.dart';
import '../widgets/banner_ad_slot.dart';
import '../widgets/home_motion.dart';
import '../widgets/inyeon_sky.dart' show InyeonMotion;
import '../widgets/mascot.dart';
import '../widgets/ohaeng_cycle.dart';
import '../widgets/ohaeng_character.dart';
import '../widgets/saju_preview.dart' show ohaengColors;
import '../widgets/ui.dart';
import 'compat_screen.dart';
import 'new_year_screen.dart';

/// 내 사주 원국.
///
/// 평생 바뀌지 않는 화면이라 날짜를 받지 않는다. 이 앱의 다른 화면과 달리
/// 내용이 난수가 아니라 **실제 계산 결과**다. 스토어 제목에 이미 "사주"가
/// 들어가 있는데 정작 사주 기능이 없던 약속 불이행을 여기서 해소한다.
///
/// 광고를 걸지 않는다. 리워드는 궁합 상세에만 둔다.
class SajuScreen extends StatelessWidget {
  const SajuScreen({super.key, required this.profile});

  final Profile profile;

  /// 오행 색. 온보딩 미리보기와 같은 색을 쓴다.
  static const _ohaengColor = ohaengColors;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final chart = SajuChart.of(profile);
    final balance = chart.elements;
    final advice = Seed.identityRng(chart.solarBirth, 'saju').pick(sajuAdvicePool);
    final chapters = dayGanChapters[chart.self]!;

    return Scaffold(
      appBar: AppBar(title: Text(tr('내 사주 원국'))),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: Sp.pageInsets,
                children: [
                  StaggerIn(index: 0, child: _SelfCard(chart: chart, profile: profile)),
                  const SizedBox(height: Sp.section),

                  SectionHeader(tr('네 기둥'), subtitle: tr('태어난 해·월·일·시를 간지로 나타낸 값이에요.')),
                  StaggerIn(index: 1, child: _PillarRow(chart: chart, colors: _ohaengColor)),
                  if (!chart.hourKnown) ...[
                    const SizedBox(height: Sp.md),
                    Footnote(tr('설정에서 태어난 시간을 입력하면 시주까지 나옵니다.')),
                  ],
                  const SizedBox(height: Sp.section),

                  // 첫 화면(일간·네 기둥)은 스토어 사진과 같게 두고, 바로 아래부터
                  // 번호 붙은 장으로 "그래서 나는 어떤 사람인가"를 차례로 읽게 한다.
                  // 01~03은 장마다 다온이 할 일 하나로 끝낸다.
                  _ChapterHeader(
                    no: 1,
                    title: tr('나를 닮은 풍경'),
                    subtitle: tr('{gan}{ohaeng} 일간을 그림 한 장으로 보면 이래요.',
                        {'gan': chart.self.label, 'ohaeng': chart.self.ohaeng.label}),
                  ),
                  _Chapter(
                    text: chapters.scenery,
                    pose: MascotPose.daonScroll,
                    tip: chapters.sceneryTip,
                  ),
                  const SizedBox(height: Sp.section),

                  _ChapterHeader(no: 2, title: tr('이럴 때 빛나요')),
                  _Chapter(
                    text: chapters.strength,
                    pose: MascotPose.daonGood,
                    tip: chapters.strengthTip,
                  ),
                  const SizedBox(height: Sp.section),

                  _ChapterHeader(no: 3, title: tr('이럴 때 걸려요')),
                  _Chapter(
                    text: chapters.shadow,
                    pose: MascotPose.daonCheer,
                    tip: chapters.shadowTip,
                  ),
                  const SizedBox(height: Sp.section),

                  _ChapterHeader(
                    no: 4,
                    title: tr('이런 사람이에요'),
                    subtitle: tr('{gan}{ohaeng} 일간에게 자주 보이는 '
                        '장면이에요. 몇 개나 해당되나요?',
                        {'gan': chart.self.label, 'ohaeng': chart.self.ohaeng.label}),
                  ),
                  StaggerIn(index: 2, child: _SceneCard(self: chart.self)),
                  const SizedBox(height: Sp.section),

                  _ChapterHeader(no: 5, title: tr('오행 분포')),
                  AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // 다섯 구슬이 서로 살려주는 순서로 기운이 흐르는 고리.
                        OhaengCycle(
                          balance: balance,
                          colors: _ohaengColor,
                          self: chart.self.ohaeng,
                        ),
                        const SizedBox(height: Sp.sm),
                        Text(
                          tr('목 → 화 → 토 → 금 → 수 → 다시 목, 앞의 기운이 뒤의 기운을 '
                              '살려주는 순서예요. 없는 오행은 점선 구슬이고, 거기서는 기운이 흐르지 않아요.'),
                          textAlign: TextAlign.center,
                          style: t.bodySmall,
                        ),
                        const SizedBox(height: Sp.xl),
                        _OhaengBars(balance: balance, colors: _ohaengColor),
                        const SizedBox(height: Sp.xl),
                        Text(strongOhaengText[balance.strongest]!, style: t.bodyMedium),
                        const SizedBox(height: Sp.md),
                        if (balance.missing.isEmpty)
                          Text(balancedOhaengText, style: t.bodyMedium)
                        else
                          for (final e in balance.missing) ...[
                            Text(missingOhaengText[e]!, style: t.bodyMedium),
                            if (e != balance.missing.last)
                              const SizedBox(height: Sp.md),
                          ],
                        const SizedBox(height: Sp.lg),
                        _MomentBox(balance: balance),
                      ],
                    ),
                  ),
                  const SizedBox(height: Sp.md),

                  AppCard(
                    gradient: true,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Eyebrow(tr('참고할 한마디')),
                        const SizedBox(height: Sp.md),
                        Text(advice, style: t.bodyLarge?.copyWith(color: AppTheme.goldSoft)),
                      ],
                    ),
                  ),
                  const SizedBox(height: Sp.section),

                  // 다 읽은 자리에서 멈추지 않게, 내 사주를 그대로 쓰는 다음 화면 둘.
                  SectionHeader(tr('다음엔 어디로')),
                  _NextSteps(profile: profile),
                  const SizedBox(height: Sp.section),

                  _NoticeCard(chart: chart, profile: profile),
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

/// 일간 = 나 자신. 사주 해설의 중심축이라 가장 크게 보여준다.
class _SelfCard extends StatelessWidget {
  const _SelfCard({required this.chart, required this.profile});

  final SajuChart chart;
  final Profile profile;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final self = chart.self;
    final text = dayGanText[self]!;
    final chapters = dayGanChapters[self]!;
    final b = chart.solarBirth;

    return AppCard(
      gradient: true,
      padding: const EdgeInsets.all(Sp.xxl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr('양력 {y}년 {m}월 {d}일', {'y': b.year, 'm': b.month, 'd': b.day}) +
                (profile.lunar
                    ? ' ${profile.leapMonth ? tr('(음력 윤달 입력)') : tr('(음력 입력)')}'
                    : '') +
                (chart.hourKnown
                    ? ' · ${profile.birthTimeLabel} (${profile.sajuHour!.label})'
                    : ' · ${tr('시 모름')}'),
            style: t.labelMedium,
          ),
          const SizedBox(height: Sp.md),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      // 일본어는 이름이 곧 한자라 한 번만 쓴다.
                      L.ja
                          ? '${self.hanja}${self.ohaeng.hanja}'
                          : '${self.label}${self.ohaeng.label}'
                              ' (${self.hanja}${self.ohaeng.hanja})',
                      style: t.displaySmall?.copyWith(color: AppTheme.goldSoft, fontSize: 30),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: Sp.md),
              // 일간 오행의 캐릭터.
              OhaengCharacter(
                element: self.ohaeng,
                seed: 'center|${profile.name}',
                size: 72,
              ),
            ],
          ),
          const SizedBox(height: Sp.md),
          // 원형 이름 · 비유 · 띠. 한눈에 "나는 이런 사람"을 잡게 하는 칩.
          // 캐릭터 옆이 아니라 카드 폭 전체를 써야 이름이 길어도 한 줄에 든다.
          Wrap(
            spacing: Sp.sm,
            runSpacing: Sp.sm,
            children: [
              Pill(chapters.archetype, filled: true),
              Pill(text.nature),
              Pill(tr('{animal}띠', {'animal': chart.animal})),
            ],
          ),
          const SizedBox(height: Sp.lg),
          Text(keepWords(chapters.tagline),
              semanticsLabel: chapters.tagline, style: t.bodyLarge),
        ],
      ),
    );
  }
}

/// 장 머리. 번호를 금색으로 앞에 세워 "몇 장째 읽는 중"인지 보이게 한다.
class _ChapterHeader extends StatelessWidget {
  const _ChapterHeader({required this.no, required this.title, this.subtitle});

  final int no;
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: Sp.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(no.toString().padLeft(2, '0'),
                  style: t.titleMedium?.copyWith(color: AppTheme.gold)),
              const SizedBox(width: Sp.sm),
              Text(title, style: t.titleMedium),
            ],
          ),
          if (subtitle != null) ...[
            const SizedBox(height: Sp.xs),
            Text(subtitle!, style: t.bodySmall),
          ],
        ],
      ),
    );
  }
}

/// 장 본문 한 장 + 다온의 한마디.
class _Chapter extends StatelessWidget {
  const _Chapter({required this.text, required this.pose, required this.tip});

  final String text;
  final MascotPose pose;
  final String tip;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppCard(
          child: Text(keepWords(text), semanticsLabel: text, style: t.bodyLarge),
        ),
        const SizedBox(height: Sp.md),
        MascotSays(pose: pose, text: tip, height: 96),
      ],
    );
  }
}

/// 다음엔 어디로 — 궁합과 신년운세. 둘 다 내 사주를 그대로 이어서 쓴다.
class _NextSteps extends StatelessWidget {
  const _NextSteps({required this.profile});

  final Profile profile;

  @override
  Widget build(BuildContext context) {
    final today = Today.instance.date;
    final year = newYearOf(today);
    return Column(
      children: [
        EntryTile(
          leading: const MascotImage(MascotPose.yeoniHeart, height: 44),
          title: tr('궁합 보기'),
          subtitle: tr('그 사람과 내 사주는 어떻게 만날까요?'),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => CompatScreen(profile: profile, date: today),
            ),
          ),
        ),
        const SizedBox(height: Sp.md),
        EntryTile(
          leading: const MascotImage(MascotPose.daonScroll, height: 44),
          title: tr('{year} 신년운세', {'year': year}),
          subtitle: tr('{label}년, 이 사주에는 어떤 해일까요?',
              {'label': yearPillarOf(year).label}),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => NewYearScreen(profile: profile, date: today),
            ),
          ),
        ),
      ],
    );
  }
}

/// 일간이 평소에 드러나는 장면. 해설을 읽고 "그래서 나는?"에 답하는 자리라
/// 해설 바로 아래에 둔다. 체크 표시는 "나도 그래" 하고 세어 보게 하려는 것.
class _SceneCard extends StatelessWidget {
  const _SceneCard({required this.self});

  final Gan self;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final s = dayGanScenes[self]!;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final scene in s.scenes) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 2),
                  child: Icon(Icons.check_rounded, size: 18, color: AppTheme.gold),
                ),
                const SizedBox(width: Sp.sm),
                Expanded(child: Text(scene, style: t.bodyMedium)),
              ],
            ),
            if (scene != s.scenes.last) const SizedBox(height: Sp.md),
          ],
          const SizedBox(height: Sp.lg),
          const Divider(),
          const SizedBox(height: Sp.lg),
          _SceneLine(label: tr('이럴 때 힘이 나요'), text: s.energized),
          const SizedBox(height: Sp.lg),
          _SceneLine(label: tr('이럴 때 지쳐요'), text: s.drained),
          const SizedBox(height: Sp.lg),
          Eyebrow(tr('주변에서 자주 듣는 말')),
          const SizedBox(height: Sp.sm),
          Text(
            '“${s.heard}”',
            style: t.titleSmall?.copyWith(color: AppTheme.goldSoft, fontSize: 17),
          ),
        ],
      ),
    );
  }
}

class _SceneLine extends StatelessWidget {
  const _SceneLine({required this.label, required this.text});

  final String label;
  final String text;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Eyebrow(label),
        const SizedBox(height: Sp.xs),
        Text(text, style: t.bodyMedium),
      ],
    );
  }
}

/// 오행 해설 아래, 많은·없는 오행이 일상에서 티 나는 순간.
class _MomentBox extends StatelessWidget {
  const _MomentBox({required this.balance});

  final OhaengBalance balance;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final lines = [
      strongOhaengMoment[balance.strongest]!,
      if (balance.missing.isEmpty)
        balancedOhaengMoment
      else
        for (final e in balance.missing) missingOhaengMoment[e]!,
    ];

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(Sp.lg),
      decoration: BoxDecoration(
        color: AppTheme.inkSoft,
        borderRadius: BorderRadius.circular(Rad.inner),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Eyebrow(tr('이런 순간에 티가 나요')),
          const SizedBox(height: Sp.sm),
          for (final line in lines) ...[
            Text(keepWords(line), semanticsLabel: line, style: t.bodyMedium),
            if (line != lines.last) const SizedBox(height: Sp.sm),
          ],
        ],
      ),
    );
  }
}

class _PillarRow extends StatelessWidget {
  const _PillarRow({required this.chart, required this.colors});

  final SajuChart chart;
  final Map<Ohaeng, Color> colors;

  @override
  Widget build(BuildContext context) {
    // 시 모름이면 시주 칸의 내용이 짧아 카드 높이가 혼자 줄어든다.
    // IntrinsicHeight로 행 높이를 확정해야 stretch가 먹는다.
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _PillarCell(label: tr('연주'), pillar: chart.year, colors: colors),
          const SizedBox(width: Sp.sm),
          _PillarCell(label: tr('월주'), pillar: chart.month, colors: colors),
          const SizedBox(width: Sp.sm),
          _PillarCell(
            label: tr('일주'),
            pillar: chart.day,
            colors: colors,
            self: true,
          ),
          const SizedBox(width: Sp.sm),
          _PillarCell(label: tr('시주'), pillar: chart.hour, colors: colors),
        ],
      ),
    );
  }
}

class _PillarCell extends StatelessWidget {
  const _PillarCell({
    required this.label,
    required this.pillar,
    required this.colors,
    this.self = false,
  });

  final String label;
  final Pillar? pillar;
  final Map<Ohaeng, Color> colors;

  /// 일주는 '나'라서 테두리로 구분해준다.
  final bool self;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final p = pillar;

    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: Sp.lg),
        decoration: BoxDecoration(
          color: AppTheme.inkSoft,
          borderRadius: BorderRadius.circular(Rad.inner),
          border: self ? Border.all(color: AppTheme.gold, width: 1.2) : null,
        ),
        child: Column(
          children: [
            Text(
              label,
              style: t.labelMedium?.copyWith(
                color: self ? AppTheme.gold : AppTheme.textDim,
              ),
            ),
            const SizedBox(height: Sp.sm),
            if (p == null)
              Text('—', style: t.headlineSmall?.copyWith(color: AppTheme.textDim))
            else ...[
              Text(
                p.gan.hanja,
                style: t.headlineSmall?.copyWith(color: colors[p.gan.ohaeng]),
              ),
              Text(
                p.zhi.hanja,
                style: t.headlineSmall?.copyWith(color: colors[p.zhi.ohaeng]),
              ),
              const SizedBox(height: Sp.sm),
              Text(p.label, style: t.labelSmall),
            ],
          ],
        ),
      ),
    );
  }
}

class _OhaengBars extends StatelessWidget {
  const _OhaengBars({required this.balance, required this.colors});

  final OhaengBalance balance;
  final Map<Ohaeng, Color> colors;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final total = balance.total;

    return Column(
      children: [
        for (final e in Ohaeng.values) ...[
          Row(
            children: [
              SizedBox(
                width: 52,
                child: Text(withHanja(e.label, e.hanja), style: t.bodySmall?.copyWith(color: AppTheme.text)),
              ),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  // 열릴 때 막대가 차오른다. 움직임이 꺼져 있으면 바로 채운다.
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(
                      begin: 0,
                      end: total == 0 ? 0 : balance[e] / total,
                    ),
                    duration: InyeonMotion.enabledOf(context)
                        ? Duration(milliseconds: 700 + 120 * e.index)
                        : Duration.zero,
                    curve: Curves.easeOutCubic,
                    builder: (context, value, _) => LinearProgressIndicator(
                      value: value,
                      minHeight: 8,
                      backgroundColor: AppTheme.inkLift,
                      valueColor: AlwaysStoppedAnimation(colors[e]!),
                    ),
                  ),
                ),
              ),
              SizedBox(
                width: 28,
                child: Text(
                  '${balance[e]}',
                  textAlign: TextAlign.end,
                  style: t.titleSmall?.copyWith(
                    color: balance[e] == 0 ? AppTheme.textDim : AppTheme.text,
                  ),
                ),
              ),
            ],
          ),
          if (e != Ohaeng.values.last) const SizedBox(height: Sp.md),
        ],
      ],
    );
  }
}

/// 계산 기준 고지.
///
/// 명리 실무에서 갈리는 지점을 침묵하면 "틀렸다"는 항의를 받는다.
/// 무엇을 기준으로 삼았는지 밝히는 것이 별 하나 리뷰에 대한 방어다.
class _NoticeCard extends StatelessWidget {
  const _NoticeCard({required this.chart, required this.profile});

  final SajuChart chart;
  final Profile profile;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final lines = <String>[
      tr('연주와 월주는 절기(節氣)를 기준으로 바뀝니다. 생일이 입춘(2월 4일경) 전이면 '
          '사주에서는 앞 해의 간지를 씁니다. 그래서 양력 연도 기준 띠와 다를 수 있습니다.'),
      if (chart.lateNightHour)
        tr('밤 11시대(자시) 출생은 기준에 따라 일주가 갈립니다. 이 앱은 자시부터 다음 날 '
            '일주로 계산합니다. 다른 기준의 만세력과 하루 차이가 날 수 있습니다.'),
      if (profile.birthCountry == BirthCountry.kr)
        tr('한국 표준시는 동경 135도 기준이라 실제 해보다 약 30분 빠릅니다. 그래서 일주·시주는 '
            '동경 127.5도 기준 시각으로 계산합니다(지금은 30분, 1954~1961년은 보정 없음, '
            '서머타임 기간은 한 시간 더 당김). 출생지별 경도·균시차는 보정하지 않습니다.')
      else
        tr('일본에서 태어난 사람은 일본 표준시(동경 135도) 그대로 일주·시주를 계산합니다'
            '(1948~1951년 서머타임 기간은 한 시간 되돌림). 출생지별 경도·균시차는 보정하지 않습니다.'),
      if (chart.solarTime case final t? when chart.solarShift > 0)
        tr('입력한 {time|을/를} {shift} 당긴 {h}시 {min}분으로 시주를 정했어요.', {
          'time': profile.birthTimeLabel,
          'shift': chart.shiftLabel,
          'h': t.hour,
          'min': t.minute,
        }),
      if (chart.hourKnown && profile.birthMinute == null)
        tr('분을 모르면 정시(0분)로 계산합니다. 경계 근처라면 분까지 넣어 주세요.'),
      if (!chart.hourKnown) tr('시간 모름은 정오를 기준으로 계산하며 시주는 표시하지 않습니다.'),
      tr('사주 해설은 오락 목적의 창작 콘텐츠이며 어떠한 사실도 예측하거나 '
          '보장하지 않습니다.'),
    ];

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(tr('계산 기준'), style: t.titleSmall),
          const SizedBox(height: Sp.md),
          for (final line in lines) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('•  ', style: t.labelSmall),
                Expanded(
                  child: Text(keepWords(line),
                      semanticsLabel: line, style: t.labelSmall),
                ),
              ],
            ),
            if (line != lines.last) const SizedBox(height: Sp.sm),
          ],
        ],
      ),
    );
  }
}
