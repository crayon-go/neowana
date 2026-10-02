import 'package:flutter/material.dart';

import '../core/seed.dart';
import '../core/theme.dart';
import '../data/content/saju_text.dart';
import '../data/profile.dart';
import '../data/saju.dart';
import '../widgets/banner_ad_slot.dart';
import '../widgets/home_motion.dart';
import '../widgets/inyeon_sky.dart' show InyeonMotion;
import '../widgets/ohaeng_cycle.dart';
import '../widgets/ohaeng_character.dart';
import '../widgets/ui.dart';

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

  /// 오행 색. 나쁜 오행이라는 개념이 없으므로 경고색을 쓰지 않는다.
  static const _ohaengColor = <Ohaeng, Color>{
    Ohaeng.wood: Color(0xFF8FC7A8),
    Ohaeng.fire: Color(0xFFD98C82),
    Ohaeng.earth: AppTheme.gold,
    Ohaeng.metal: Color(0xFFC3C9DA),
    Ohaeng.water: Color(0xFF8AA6C9),
  };

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final chart = SajuChart.of(profile);
    final balance = chart.elements;
    final advice = Seed.identityRng(chart.solarBirth, 'saju').pick(sajuAdvicePool);

    return Scaffold(
      appBar: AppBar(title: const Text('내 사주 원국')),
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

                  const SectionHeader('네 기둥', subtitle: '태어난 해·월·일·시를 간지로 나타낸 값이에요.'),
                  StaggerIn(index: 1, child: _PillarRow(chart: chart, colors: _ohaengColor)),
                  if (!chart.hourKnown) ...[
                    const SizedBox(height: Sp.md),
                    const Footnote('설정에서 태어난 시간을 입력하면 시주까지 나옵니다.'),
                  ],
                  const SizedBox(height: Sp.section),

                  // 첫 화면(일간·네 기둥)은 스토어 사진과 같게 두고, 바로 아래에서
                  // "그래서 나는 평소에 어떤가"를 보여준다.
                  SectionHeader(
                    '이런 사람이에요',
                    subtitle: '${chart.self.label}${chart.self.ohaeng.label} 일간에게 자주 보이는 '
                        '장면이에요. 몇 개나 해당되나요?',
                  ),
                  StaggerIn(index: 2, child: _SceneCard(self: chart.self)),
                  const SizedBox(height: Sp.section),

                  const SectionHeader('오행 분포'),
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
                          '목 → 화 → 토 → 금 → 수 → 다시 목, 앞의 기운이 뒤의 기운을 '
                          '살려주는 순서예요. 없는 오행은 점선 구슬이고, 거기서는 기운이 흐르지 않아요.',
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
                        const Eyebrow('참고할 한마디'),
                        const SizedBox(height: Sp.md),
                        Text(advice, style: t.bodyLarge?.copyWith(color: AppTheme.goldSoft)),
                      ],
                    ),
                  ),
                  const SizedBox(height: Sp.section),

                  _NoticeCard(chart: chart),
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
    final b = chart.solarBirth;

    return AppCard(
      gradient: true,
      padding: const EdgeInsets.all(Sp.xxl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '양력 ${b.year}년 ${b.month}월 ${b.day}일'
            '${profile.lunar ? (profile.leapMonth ? ' (음력 윤달 입력)' : ' (음력 입력)') : ''}'
            '${chart.hourKnown ? ' · ${profile.birthTimeLabel} (${profile.sajuHour!.label})' : ' · 시 모름'}',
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
                      '${self.label}${self.ohaeng.label}'
                      ' (${self.hanja}${self.ohaeng.hanja})',
                      style: t.displaySmall?.copyWith(color: AppTheme.goldSoft, fontSize: 30),
                    ),
                    const SizedBox(height: Sp.xs),
                    Text('${text.nature} · ${chart.animal}띠', style: t.bodyMedium),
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
          const SizedBox(height: Sp.lg),
          Text(text.body, style: t.bodyLarge),
        ],
      ),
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
          _SceneLine(label: '이럴 때 힘이 나요', text: s.energized),
          const SizedBox(height: Sp.lg),
          _SceneLine(label: '이럴 때 지쳐요', text: s.drained),
          const SizedBox(height: Sp.lg),
          const Eyebrow('주변에서 자주 듣는 말'),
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
          const Eyebrow('이런 순간에 티가 나요'),
          const SizedBox(height: Sp.sm),
          for (final line in lines) ...[
            Text(line, style: t.bodyMedium),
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
          _PillarCell(label: '연주', pillar: chart.year, colors: colors),
          const SizedBox(width: Sp.sm),
          _PillarCell(label: '월주', pillar: chart.month, colors: colors),
          const SizedBox(width: Sp.sm),
          _PillarCell(
            label: '일주',
            pillar: chart.day,
            colors: colors,
            self: true,
          ),
          const SizedBox(width: Sp.sm),
          _PillarCell(label: '시주', pillar: chart.hour, colors: colors),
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
                child: Text('${e.label}(${e.hanja})', style: t.bodySmall?.copyWith(color: AppTheme.text)),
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
  const _NoticeCard({required this.chart});

  final SajuChart chart;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final lines = <String>[
      '연주와 월주는 절기(節氣)를 기준으로 바뀝니다. 생일이 입춘(2월 4일경) 전이면 '
          '사주에서는 앞 해의 간지를 씁니다. 그래서 양력 연도 기준 띠와 다를 수 있습니다.',
      if (chart.lateNightHour)
        '밤 11시대 출생은 기준에 따라 일주가 갈립니다. 이 앱은 밤 11시부터 다음 날 '
            '일주로 계산합니다. 다른 기준의 만세력과 하루 차이가 날 수 있습니다.',
      '한국 표준시를 기준으로 하며 출생지 경도·균시차는 보정하지 않습니다. '
          '입력한 시의 0분으로 계산하므로 절기 경계에서는 정확한 분에 따라 결과가 달라질 수 있습니다.',
      if (!chart.hourKnown) '시간 모름은 정오를 기준으로 계산하며 시주는 표시하지 않습니다.',
      '사주 해설은 오락 목적의 창작 콘텐츠이며 어떠한 사실도 예측하거나 '
          '보장하지 않습니다.',
    ];

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('계산 기준', style: t.titleSmall),
          const SizedBox(height: Sp.md),
          for (final line in lines) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('•  ', style: t.labelSmall),
                Expanded(child: Text(line, style: t.labelSmall)),
              ],
            ),
            if (line != lines.last) const SizedBox(height: Sp.sm),
          ],
        ],
      ),
    );
  }
}
