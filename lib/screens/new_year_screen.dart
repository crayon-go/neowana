import 'package:flutter/material.dart';

import '../core/analytics.dart';
import '../core/install_invite.dart';
import '../core/lang.dart';
import '../core/theme.dart';
import '../data/fortune.dart';
import '../data/content/new_year_text.dart';
import '../data/new_year.dart';
import '../data/profile.dart';
import '../widgets/banner_ad_slot.dart';
import '../widgets/score_ring.dart';
import '../widgets/share_card.dart';
import '../widgets/ui.dart';
import 'compat_screen.dart';
import '../widgets/share_frame.dart';
import '../widgets/celebration.dart';

String _months(List<MonthFortune> ms) =>
    ms.map((m) => tr('{m}월', {'m': m.month})).join(' · ');

String newYearShareText(String name, NewYearFortune f) {
  final who =
      name.trim().isEmpty ? '' : '${tr('{name}님', {'name': name.trim()})} ';
  return tr(
    '{who}{year} {yearName} 신년운세 {score}점 — "{headline}"\n'
    '좋은 달은 {months}\n'
    '내 신년운세도 보러 가기 {link}',
    {
      'who': who,
      'year': f.year,
      'yearName': f.yearName,
      'score': f.total,
      'headline': f.headline,
      'months': _months(f.bestMonths),
      'link': InstallInvite.storeLink(source: 'newyear_share'),
    },
  );
}

/// 신년운세. [date]가 10월 이후면 다음 해를 본다.
class NewYearScreen extends StatefulWidget {
  const NewYearScreen({super.key, required this.profile, required this.date});

  final Profile profile;
  final DateTime date;

  @override
  State<NewYearScreen> createState() => _NewYearScreenState();
}

class _NewYearScreenState extends State<NewYearScreen> {
  late final NewYearFortune _f = newYearFortuneOf(
    widget.profile,
    newYearOf(widget.date),
  );

  @override
  void initState() {
    super.initState();
    Analytics.log('new_year_open', {'year': _f.year});
  }

  String get _name => widget.profile.name.trim();

  Future<void> _share() => showSharePreview(
    context,
    card: NewYearShareCard(name: _name, fortune: _f),
    fileName: 'neowana_newyear_${_f.year}',
    text: newYearShareText(_name, _f),
    type: 'new_year',
  );

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final f = _f;
    final color = AppTheme.tierColor(f.total);
    final lucky = luckyOf(f.luckyOhaeng);

    return Scaffold(
      appBar: AppBar(title: Text(tr('{year} 신년운세', {'year': f.year}))),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: Sp.pageInsets,
                children: [
                  CelebrationBurst(
                    bursts: 3,
                    strength: 1.1,
                    origin: const Alignment(0, -0.1),
                    child: ShareCardFrame(
                      theme: ShareTheme.newYear,
                      padding: const EdgeInsets.fromLTRB(
                        Sp.xl,
                        Sp.xxl,
                        Sp.xl,
                        Sp.xl,
                      ),
                      child: Column(
                        children: [
                          Text(
                            '${f.yearName} · ${f.yearNick}',
                            style: t.labelLarge?.copyWith(color: AppTheme.gold),
                          ),
                          const SizedBox(height: Sp.sm),
                          Text(
                            _name.isEmpty
                                ? tr('나의 신년운세')
                                : tr('{name}님의 신년운세', {'name': _name}),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: t.titleMedium,
                          ),
                          const SizedBox(height: Sp.xl),
                          ScoreRing(
                              score: f.total, label: tr('올해 총운'), size: 180),
                          const SizedBox(height: Sp.md),
                          Text(
                            f.tier.label,
                            style: t.labelMedium?.copyWith(
                              color: color,
                              letterSpacing: 1.4,
                            ),
                          ),
                          const SizedBox(height: Sp.md),
                          Text(
                            f.headline,
                            textAlign: TextAlign.center,
                            style: t.titleSmall?.copyWith(
                              fontSize: 17,
                              height: 1.5,
                            ),
                          ),
                          const SizedBox(height: Sp.lg),
                          Wrap(
                            alignment: WrapAlignment.center,
                            spacing: Sp.sm,
                            runSpacing: Sp.sm,
                            children: [
                              Pill(
                                tr('{tenGod}의 해', {'tenGod': f.tenGod.label}),
                                color: AppTheme.goldSoft,
                              ),
                              Pill(
                                tr('좋은 달 {months}',
                                    {'months': _months(f.bestMonths)}),
                                color: AppTheme.goldSoft,
                              ),
                              if (f.samjae != null)
                                Pill(f.samjae!.label, color: AppTheme.textDim),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: Sp.md),
                  OutlinedButton.icon(
                    onPressed: _share,
                    icon: const Icon(
                      Icons.ios_share_rounded,
                      size: 20,
                      color: AppTheme.gold,
                    ),
                    label: Text(
                      tr('신년운세 공유하기'),
                      style: const TextStyle(color: AppTheme.gold),
                    ),
                  ),
                  const SizedBox(height: Sp.section),
                  SectionHeader(tr('올해의 흐름')),
                  AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(f.summary, style: t.bodyMedium),
                        const SizedBox(height: Sp.lg),
                        _SceneBox(
                            title: tr('예를 들면 이런 일이 있어요'),
                            lines: f.examples),
                      ],
                    ),
                  ),
                  const SizedBox(height: Sp.section),
                  SectionHeader(tr('분야별 운세')),
                  for (final c in f.categories) ...[
                    _CategoryCard(category: c, scene: f.scenes[c.kind]!),
                    if (c != f.categories.last) const SizedBox(height: Sp.md),
                  ],
                  const SizedBox(height: Sp.section),
                  SectionHeader(
                    tr('월별 흐름'),
                    subtitle: tr('좋은 달 {months} · 조심할 달 {caution}월', {
                      'months': _months(f.bestMonths),
                      'caution': f.cautionMonth.month,
                    }),
                  ),
                  AppCard(
                    padding: const EdgeInsets.fromLTRB(
                      Sp.lg,
                      Sp.xl,
                      Sp.lg,
                      Sp.lg,
                    ),
                    child: _MonthChart(fortune: f),
                  ),
                  const SizedBox(height: Sp.md),
                  AppCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: Sp.xl,
                      vertical: Sp.xs,
                    ),
                    child: Column(
                      children: [
                        for (final m in f.months) ...[
                          _MonthRow(
                            month: m,
                            best: f.bestMonths.contains(m),
                            caution: m == f.cautionMonth,
                          ),
                          if (m != f.months.last) const Divider(),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: Sp.md),
                  AppCard(
                    child: _SceneBox(
                      title: tr('⚠️ {m}월엔 이런 일을 조심하세요',
                          {'m': f.cautionMonth.month}),
                      lines: f.cautionScenes,
                    ),
                  ),
                  const SizedBox(height: Sp.section),
                  SectionHeader(
                    tr('올해의 행운'),
                    subtitle: tr('내 사주에 가장 적은 {ohaeng}({hanja}) 기운을 채워요', {
                      'ohaeng': f.luckyOhaeng.label,
                      'hanja': f.luckyOhaeng.hanja,
                    }),
                  ),
                  AppCard(
                    child: Row(
                      children: [
                        Expanded(
                          child: _LuckyItem(
                            label: tr('색'),
                            value: lucky.color,
                            swatch: Color(lucky.swatch),
                          ),
                        ),
                        Expanded(
                          child:
                              _LuckyItem(label: tr('숫자'), value: lucky.numbers),
                        ),
                        Expanded(
                          child: _LuckyItem(
                            label: tr('방향'),
                            value: lucky.direction,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: Sp.section),
                  SectionHeader(tr('이 점수의 근거')),
                  AppCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: Sp.xl,
                      vertical: Sp.xs,
                    ),
                    child: Column(
                      children: [
                        for (final factor in f.factors) ...[
                          CompatFactorRow(factor: factor),
                          if (factor != f.factors.last) const Divider(),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: Sp.md),
                  Footnote(
                    tr(
                      '{year}년 연주 {pillar}({hanja})와 '
                      '내 사주 원국의 관계로 계산해요. 명리에서는 입춘(2월 4일 무렵)부터 '
                      '새해로 보고, 월별 흐름은 절기 기준 월주를 써요. 결과는 오락용 '
                      '콘텐츠예요.',
                      {
                        'year': f.year,
                        'pillar': f.pillar.label,
                        'hanja': f.pillar.hanja,
                      },
                    ),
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

class _CategoryCard extends StatelessWidget {
  const _CategoryCard({required this.category, required this.scene});
  final CategoryFortune category;
  final YearScene scene;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = category;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(c.kind.emoji, style: const TextStyle(fontSize: 18)),
              const SizedBox(width: Sp.sm),
              Text(c.kind.label, style: t.titleSmall),
              const Spacer(),
              Text(
                '${c.score}',
                style: t.titleMedium?.copyWith(
                  color: AppTheme.tierColor(c.score),
                ),
              ),
            ],
          ),
          const SizedBox(height: Sp.md),
          Text(c.text, style: t.bodyMedium),
          const SizedBox(height: Sp.lg),
          _YearSceneBox(kind: c.kind, scene: scene),
        ],
      ),
    );
  }
}

/// 분야 카드 아래의 "올해 이런 장면" 상자. 두 갈래 중 내 경우를 골라 읽는다.
class _YearSceneBox extends StatelessWidget {
  const _YearSceneBox({required this.kind, required this.scene});
  final CategoryKind kind;
  final YearScene scene;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final (a, b) = yearSceneCases[kind]!;
    final who = t.bodyMedium?.copyWith(
      color: AppTheme.goldSoft,
      fontWeight: FontWeight.w600,
    );
    return _Inset(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr('올해 이런 장면이 와요'),
            style: t.labelMedium?.copyWith(color: AppTheme.goldSoft),
          ),
          const SizedBox(height: Sp.xs),
          Text(scene.scene, style: t.bodyMedium),
          for (final (label, tip) in [(a, scene.a), (b, scene.b)]) ...[
            const SizedBox(height: Sp.sm),
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: '$label  ', style: who),
                  TextSpan(text: tip),
                ],
              ),
              style: t.bodyMedium,
            ),
          ],
        ],
      ),
    );
  }
}

/// 제목 아래 장면 몇 줄을 점으로 늘어놓는 상자.
class _SceneBox extends StatelessWidget {
  const _SceneBox({required this.title, required this.lines});
  final String title;
  final List<String> lines;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return _Inset(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: t.labelMedium?.copyWith(color: AppTheme.goldSoft)),
          for (final line in lines) ...[
            const SizedBox(height: Sp.sm),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '·  ',
                  style: t.bodyMedium?.copyWith(color: AppTheme.gold),
                ),
                Expanded(child: Text(line, style: t.bodyMedium)),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _Inset extends StatelessWidget {
  const _Inset({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(Sp.md),
    decoration: BoxDecoration(
      color: AppTheme.inkLift.withValues(alpha: 0.6),
      borderRadius: BorderRadius.circular(Rad.inner),
    ),
    child: child,
  );
}

/// 열두 달 점수 막대. 좋은 달은 금색 이름으로 짚는다.
class _MonthChart extends StatelessWidget {
  const _MonthChart({required this.fortune});
  final NewYearFortune fortune;

  static const _height = 96.0;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final best = fortune.bestMonths;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (final m in fortune.months)
          Expanded(
            child: Semantics(
              label: tr('{m}월 {score}점', {'m': m.month, 'score': m.score}),
              excludeSemantics: true,
              child: Column(
                children: [
                  Text(
                    '${m.score}',
                    style: t.labelSmall?.copyWith(
                      fontSize: 10,
                      color: best.contains(m)
                          ? AppTheme.gold
                          : AppTheme.textDim,
                    ),
                  ),
                  const SizedBox(height: Sp.xs),
                  Container(
                    width: 12,
                    // 40점을 바닥으로 두어 달 사이 차이가 눈에 보이게 한다.
                    height: _height * ((m.score - 30) / 70).clamp(0.1, 1.0),
                    decoration: BoxDecoration(
                      color: AppTheme.tierColor(m.score),
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                  const SizedBox(height: Sp.sm),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '${m.month}',
                      style: t.labelSmall?.copyWith(
                        color: best.contains(m) ? AppTheme.gold : null,
                        fontWeight: best.contains(m) ? FontWeight.w700 : null,
                      ),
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

class _MonthRow extends StatelessWidget {
  const _MonthRow({
    required this.month,
    required this.best,
    required this.caution,
  });

  final MonthFortune month;
  final bool best;
  final bool caution;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final m = month;
    final mark = best
        ? ' · ${tr('좋은 달')}'
        : caution
        ? ' · ${tr('조심할 달')}'
        : '';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Sp.md),
      child: Row(
        children: [
          SizedBox(
            width: 44,
            child: Text(
              tr('{m}월', {'m': m.month}),
              style: t.titleSmall?.copyWith(color: best ? AppTheme.gold : null),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(m.scene, style: t.bodyMedium),
                const SizedBox(height: 2),
                Text(
                  tr('{pillar}월 · {tenGod} · {theme}', {
                        'pillar': m.pillar.label,
                        'tenGod': m.tenGod.label,
                        'theme': m.theme,
                      }) +
                      mark,
                  style: t.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(width: Sp.md),
          Text(
            '${m.score}',
            style: t.titleSmall?.copyWith(
              color: AppTheme.tierColor(m.score),
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _LuckyItem extends StatelessWidget {
  const _LuckyItem({required this.label, required this.value, this.swatch});

  final String label;
  final String value;
  final Color? swatch;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: t.labelMedium),
        const SizedBox(height: 6),
        Row(
          children: [
            if (swatch != null) ...[
              Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: swatch,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
            ],
            Flexible(
              child: Text(
                value,
                overflow: TextOverflow.ellipsis,
                style: t.titleSmall,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// 신년운세 공유 이미지.
class NewYearShareCard extends StatelessWidget {
  const NewYearShareCard({
    super.key,
    required this.name,
    required this.fortune,
  });

  final String name;
  final NewYearFortune fortune;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final f = fortune;
    final color = AppTheme.tierColor(f.total);
    final who = name.trim().isEmpty
        ? tr('나의 신년운세')
        : tr('{name}님의 신년운세', {'name': name.trim()});

    return ShareCardFrame(
      theme: ShareTheme.newYear,
      padding: const EdgeInsets.fromLTRB(Sp.xxl, Sp.xxl, Sp.xxl, Sp.xl),
      child: Column(
        children: [
          Text(
            '${f.year} ${f.yearName} · ${f.yearNick}',
            style: t.labelMedium?.copyWith(color: AppTheme.gold),
          ),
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
            tr('올해 총운 · {tier}', {'tier': f.tier.label}),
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
                  Expanded(
                    child: Column(
                      children: [
                        Text(
                          c.kind.emoji,
                          style: const TextStyle(fontSize: 18),
                        ),
                        const SizedBox(height: Sp.xs),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            c.kind.label.replaceAll('운', ''),
                            style: t.labelSmall,
                          ),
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
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: Sp.md),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: Sp.sm,
            runSpacing: Sp.sm,
            children: [
              Pill(tr('{tenGod}의 해', {'tenGod': f.tenGod.label}),
                  color: AppTheme.goldSoft),
              Pill(tr('좋은 달 {months}', {'months': _months(f.bestMonths)}),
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
