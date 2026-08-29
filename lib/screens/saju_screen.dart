import 'package:flutter/material.dart';

import '../core/seed.dart';
import '../core/theme.dart';
import '../data/content/saju_text.dart';
import '../data/profile.dart';
import '../data/saju.dart';
import '../widgets/banner_ad_slot.dart';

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
    final chart = SajuChart.of(profile);
    final balance = chart.elements;
    final advice = Seed.identityRng(chart.solarBirth, 'saju').pick(sajuAdvicePool);

    return Scaffold(
      appBar: AppBar(
        title: const Text('내 사주 원국'),
        leading: const BackButton(color: AppTheme.textDim),
      ),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                children: [
                  _SelfCard(chart: chart, profile: profile),
                  const SizedBox(height: 22),

                  const _SectionTitle('네 기둥'),
                  _PillarRow(chart: chart, colors: _ohaengColor),
                  if (!chart.hourKnown) ...[
                    const SizedBox(height: 10),
                    const _Hint('설정에서 태어난 시간을 입력하면 시주까지 나옵니다.'),
                  ],
                  const SizedBox(height: 26),

                  const _SectionTitle('오행 분포'),
                  _OhaengBars(balance: balance, colors: _ohaengColor),
                  const SizedBox(height: 14),
                  _Paragraph(strongOhaengText[balance.strongest]!),
                  const SizedBox(height: 12),
                  if (balance.missing.isEmpty)
                    const _Paragraph(balancedOhaengText)
                  else
                    for (final e in balance.missing) ...[
                      _Paragraph(missingOhaengText[e]!),
                      const SizedBox(height: 12),
                    ],
                  const SizedBox(height: 14),

                  _AdviceCard(advice),
                  const SizedBox(height: 22),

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
    final self = chart.self;
    final text = dayGanText[self]!;
    final b = chart.solarBirth;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(
          colors: [Color(0xFF2E2A5C), Color(0xFF3E3468)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '양력 ${b.year}년 ${b.month}월 ${b.day}일'
            '${profile.lunar ? ' (음력 입력)' : ''}'
            '${chart.hourKnown ? ' · ${profile.sajuHour!.label}' : ' · 시 모름'}',
            style: const TextStyle(color: AppTheme.textDim, fontSize: 12.5),
          ),
          const SizedBox(height: 12),
          Text(
            '${self.label}${self.ohaeng.label}'
            ' (${self.hanja}${self.ohaeng.hanja})',
            style: const TextStyle(
              color: AppTheme.goldSoft,
              fontSize: 26,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${text.nature} · ${chart.animal}띠',
            style: const TextStyle(color: AppTheme.text, fontSize: 14),
          ),
          const SizedBox(height: 14),
          Text(
            text.body,
            style: const TextStyle(
              color: AppTheme.text,
              fontSize: 14.5,
              height: 1.7,
            ),
          ),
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
          const SizedBox(width: 8),
          _PillarCell(label: '월주', pillar: chart.month, colors: colors),
          const SizedBox(width: 8),
          _PillarCell(
            label: '일주',
            pillar: chart.day,
            colors: colors,
            self: true,
          ),
          const SizedBox(width: 8),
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
    final p = pillar;

    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: AppTheme.inkSoft,
          borderRadius: BorderRadius.circular(14),
          border: self ? Border.all(color: AppTheme.gold, width: 1.2) : null,
        ),
        child: Column(
          children: [
            Text(
              label,
              style: TextStyle(
                color: self ? AppTheme.gold : AppTheme.textDim,
                fontSize: 11.5,
                fontWeight: self ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
            const SizedBox(height: 8),
            if (p == null)
              const Text(
                '—',
                style: TextStyle(color: AppTheme.textDim, fontSize: 19),
              )
            else ...[
              Text(
                p.gan.hanja,
                style: TextStyle(
                  color: colors[p.gan.ohaeng],
                  fontSize: 21,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                p.zhi.hanja,
                style: TextStyle(
                  color: colors[p.zhi.ohaeng],
                  fontSize: 21,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                p.label,
                style: const TextStyle(color: AppTheme.textDim, fontSize: 11.5),
              ),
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
    // 여덟 글자(시 모름이면 여섯) 중 하나에 몰려도 막대가 꽉 차지 않게 4로 나눈다.
    const maxCount = 4;

    return Column(
      children: [
        for (final e in Ohaeng.values) ...[
          Row(
            children: [
              SizedBox(
                width: 44,
                child: Text(
                  '${e.label}(${e.hanja})',
                  style: const TextStyle(color: AppTheme.text, fontSize: 12.5),
                ),
              ),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: (balance[e] / maxCount).clamp(0.0, 1.0),
                    minHeight: 8,
                    backgroundColor: AppTheme.inkLift,
                    valueColor: AlwaysStoppedAnimation(colors[e]!),
                  ),
                ),
              ),
              SizedBox(
                width: 26,
                child: Text(
                  '${balance[e]}',
                  textAlign: TextAlign.end,
                  style: TextStyle(
                    color: balance[e] == 0 ? AppTheme.textDim : AppTheme.text,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(
        text,
        style: const TextStyle(
          color: AppTheme.text,
          fontSize: 15,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _Paragraph extends StatelessWidget {
  const _Paragraph(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        color: AppTheme.textDim,
        fontSize: 14,
        height: 1.7,
      ),
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(color: AppTheme.textDim, fontSize: 12.5),
    );
  }
}

class _AdviceCard extends StatelessWidget {
  const _AdviceCard(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppTheme.inkLift,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: AppTheme.goldSoft,
          fontSize: 14,
          height: 1.65,
        ),
      ),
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
    final lines = <String>[
      '연주와 월주는 절기(節氣)를 기준으로 바뀝니다. 생일이 입춘(2월 4일경) 전이면 '
          '사주에서는 앞 해의 간지를 씁니다. 그래서 달력 나이의 띠와 다를 수 있습니다.',
      if (chart.lateNightHour)
        '밤 11시대 출생은 유파에 따라 일주가 갈립니다. 이 앱은 11시부터 다음 날 '
            '일주로 보는 기준(정자시)을 씁니다. 다른 만세력과 하루 차이가 날 수 있습니다.',
      '경도·균시차 보정은 적용하지 않고 입력한 시간을 그대로 씁니다. '
          '국내 만세력 다수와 같은 기준입니다.',
      '사주 해설은 오락 목적의 창작 콘텐츠이며 어떠한 사실도 예측하거나 '
          '보장하지 않습니다.',
    ];

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppTheme.inkSoft,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '계산 기준',
            style: TextStyle(
              color: AppTheme.text,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 10),
          for (final line in lines) ...[
            Text(
              '• $line',
              style: const TextStyle(
                color: AppTheme.textDim,
                fontSize: 12.5,
                height: 1.65,
              ),
            ),
            if (line != lines.last) const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }
}
