import 'package:flutter/material.dart';

import '../core/lang.dart';
import '../core/theme.dart';
import '../data/profile.dart';
import '../data/saju.dart';
import 'inyeon_sky.dart' show InyeonMotion;
import 'mascot.dart';
import 'ui.dart';

/// 오행 색. 나쁜 오행이라는 개념이 없으므로 경고색을 쓰지 않는다.
const ohaengColors = <Ohaeng, Color>{
  Ohaeng.wood: Color(0xFF8FC7A8),
  Ohaeng.fire: Color(0xFFD98C82),
  Ohaeng.earth: AppTheme.gold,
  Ohaeng.metal: Color(0xFFC3C9DA),
  Ohaeng.water: Color(0xFF8AA6C9),
};

/// 입력이 저장할 수 있는 상태일 때만 사주를 계산한다. 아니면 null.
SajuChart? previewChartOf(Profile? profile) =>
    profile == null || !profile.isValid ? null : SajuChart.of(profile);

/// 생일을 고르는 동안 네 기둥과 오행 개수가 바로 바뀌는 카드.
///
/// 날짜를 하루 잘못 고르면 일주가 통째로 바뀐다. 저장한 뒤에 내 사주 화면에서야
/// 알아채는 것보다, 고르는 자리에서 글자가 바뀌는 걸 보는 편이 실수를 빨리 잡는다.
/// 분까지 넣으면 무엇이 달라지는지도 여기서 눈으로 보인다.
class SajuLivePreview extends StatelessWidget {
  const SajuLivePreview({super.key, required this.profile});

  /// 지금 입력된 값. 생일이 없거나 잘못됐으면 빈 칸으로 보인다.
  final Profile? profile;

  static String guideOf(Profile? profile, SajuChart? chart) {
    if (chart == null) {
      return profile == null
          ? tr('생년월일을 고르면 네 기둥이 여기 바로 나타나요.')
          : tr('생년월일을 다시 골라 주시면 네 기둥이 나타나요.');
    }
    if (!chart.hourKnown) return tr('태어난 시간을 넣으면 마지막 칸(시주)도 채워져요.');
    final self = chart.self;
    // 괄호 안 한자는 조사를 고를 때 빼고 본다(josaOf).
    return tr('테두리 친 일주의 {gan|이/가} 나를 나타내는 글자예요.', {
      'gan': '${self.label}(${self.hanja})',
    });
  }

  @override
  Widget build(BuildContext context) {
    final chart = previewChartOf(profile);
    final guide = guideOf(profile, chart);
    return AppCard(
      accent: true,
      padding: const EdgeInsets.all(Sp.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 좁은 화면·큰 글씨에서는 안내가 아래 줄로 내려간다.
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: Sp.sm,
            runSpacing: Sp.xs,
            children: [
              Eyebrow(tr('내 사주 미리보기')),
              Footnote(tr('바꾸면 바로 다시 계산해요')),
            ],
          ),
          const SizedBox(height: Sp.md),
          SajuPillarStrip(chart: chart),
          const SizedBox(height: Sp.md),
          OhaengStrip(balance: chart?.elements),
          const SizedBox(height: Sp.md),
          Text(
            keepWords(guide),
            semanticsLabel: guide,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

/// 네 기둥 한 줄. 일주는 '나'라서 금색 테두리. 글자가 바뀌면 살짝 떠오르며 바뀐다.
class SajuPillarStrip extends StatelessWidget {
  const SajuPillarStrip({super.key, required this.chart});

  /// null이면 네 칸 모두 비어 있다.
  final SajuChart? chart;

  @override
  Widget build(BuildContext context) {
    final c = chart;
    return Row(
      spacing: Sp.sm,
      children: [
        _Cell(label: tr('연주'), pillar: c?.year, empty: c == null),
        _Cell(label: tr('월주'), pillar: c?.month, empty: c == null),
        _Cell(label: tr('일주'), pillar: c?.day, empty: c == null, self: true),
        _Cell(label: tr('시주'), pillar: c?.hour, empty: c == null),
      ],
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell({
    required this.label,
    required this.pillar,
    required this.empty,
    this.self = false,
  });

  final String label;
  final Pillar? pillar;

  /// 생일이 아직 없어 계산 전. 시 모름과 달리 아래에 '모름'을 쓰지 않는다.
  final bool empty;
  final bool self;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final p = pillar;
    final glyph = t.titleLarge;
    final Widget body = p == null
        ? Column(
            key: ValueKey(empty ? 'empty' : 'unknown'),
            children: [
              // 채워졌을 때처럼 천간·지지 두 줄 자리를 같이 비워 둔다.
              for (var i = 0; i < 2; i++)
                Text('?', style: glyph?.copyWith(color: AppTheme.textDim)),
              Text(empty ? ' ' : tr('모름'), style: t.labelSmall),
            ],
          )
        : Column(
            key: ValueKey(p.hanja),
            children: [
              Text(
                p.gan.hanja,
                style: glyph?.copyWith(color: ohaengColors[p.gan.ohaeng]),
              ),
              Text(
                p.zhi.hanja,
                style: glyph?.copyWith(color: ohaengColors[p.zhi.ohaeng]),
              ),
              Text(p.label, style: t.labelSmall),
            ],
          );
    final semantics = p == null
        ? (empty
              ? tr('{label} 계산 전', {'label': label})
              : tr('{label} 모름', {'label': label}))
        : '$label ${p.label}';
    return Expanded(
      child: Semantics(
        label: semantics,
        excludeSemantics: true,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: Sp.md),
          decoration: BoxDecoration(
            color: AppTheme.inkLift,
            borderRadius: BorderRadius.circular(Rad.inner),
            border: self ? Border.all(color: AppTheme.gold, width: 1.2) : null,
          ),
          child: Column(
            children: [
              Text(
                label,
                style: t.labelSmall?.copyWith(
                  color: self ? AppTheme.gold : AppTheme.textDim,
                ),
              ),
              const SizedBox(height: Sp.xs),
              AnimatedSwitcher(
                duration: InyeonMotion.enabledOf(context)
                    ? const Duration(milliseconds: 320)
                    : Duration.zero,
                transitionBuilder: (child, animation) => FadeTransition(
                  opacity: animation,
                  child: SlideTransition(
                    position:
                        Tween(
                          begin: const Offset(0, 0.12),
                          end: Offset.zero,
                        ).animate(
                          CurvedAnimation(
                            parent: animation,
                            curve: Curves.easeOutCubic,
                          ),
                        ),
                    child: child,
                  ),
                ),
                child: body,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 오행 다섯 개의 개수. 없는 오행은 흐리게.
class OhaengStrip extends StatelessWidget {
  const OhaengStrip({super.key, required this.balance});

  /// null이면 계산 전이라 모두 흐리다.
  final OhaengBalance? balance;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Row(
      spacing: Sp.xs,
      children: [
        for (final e in Ohaeng.values)
          Expanded(
            child: Builder(
              builder: (context) {
                final n = balance?[e];
                final on = n != null && n > 0;
                final color = ohaengColors[e]!;
                return Container(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  decoration: BoxDecoration(
                    color: on
                        ? color.withValues(alpha: 0.16)
                        : AppTheme.inkLift,
                    borderRadius: BorderRadius.circular(Rad.pill),
                  ),
                  alignment: Alignment.center,
                  // 큰 글씨에서도 '목 2'가 두 줄로 갈라지지 않게 줄여서 넣는다.
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '${e.label} ${n ?? '·'}',
                      semanticsLabel: n == null
                          ? null
                          : tr('{element} {n}개', {'element': e.label, 'n': n}),
                      style: t.labelMedium?.copyWith(
                        color: on ? color : AppTheme.textDim,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}

/// 저장 직전, 사주가 정해지는 값을 한 번 더 보여 주는 시트. '맞아요'를 누르면 true.
///
/// 잠그는 확인이 아니다 — 설정에서 언제든 고칠 수 있다. 다만 생일 하루, 음력·양력
/// 하나가 틀리면 일주부터 모든 풀이가 바뀌므로 첫 화면을 보기 전에 한 번만 묻는다.
Future<bool?> showBirthConfirmSheet(
  BuildContext context, {
  required Profile profile,
  bool editing = false,
}) => showModalBottomSheet<bool>(
  context: context,
  isScrollControlled: true,
  constraints: BoxConstraints(
    maxWidth: 600,
    maxHeight: MediaQuery.sizeOf(context).height * 0.92,
  ),
  builder: (_) => BirthConfirmSheet(profile: profile, editing: editing),
);

class BirthConfirmSheet extends StatelessWidget {
  const BirthConfirmSheet({
    super.key,
    required this.profile,
    this.editing = false,
  });

  final Profile profile;
  final bool editing;

  static String get mascotLine => tr('생일이 하루만 달라도 일주가 바뀌어요. 한 번만 같이 봐 주세요!');

  static String birthLine(Profile p) {
    final b = p.birth;
    final raw = p.leapMonth
        ? tr('{y}년 윤{m}월 {d}일', {'y': b.year, 'm': b.month, 'd': b.day})
        : tr('{y}년 {m}월 {d}일', {'y': b.year, 'm': b.month, 'd': b.day});
    if (!p.lunar) return tr('양력 {date}', {'date': raw});
    final s = p.solarBirth;
    // 변환한 양력은 줄을 따로 둔다. 한 줄에 이어 쓰면 날짜 중간에서 끊긴다.
    return tr('음력 {date}\n(양력 {solar})', {
      'date': raw,
      'solar': tr('{y}년 {m}월 {d}일', {'y': s.year, 'm': s.month, 'd': s.day}),
    });
  }

  static String timeLine(Profile p) {
    final label = p.birthTimeLabel;
    if (label == null) return tr('모름 · 시주 없이 볼게요');
    return '$label · ${p.sajuHour!.label}';
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final chart = SajuChart.of(profile);
    return SafeArea(
      child: SingleChildScrollView(
        padding: sheetInsets,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            MascotSays(pose: MascotPose.chorongOk, text: mascotLine),
            const SizedBox(height: Sp.lg),
            Text(tr('이 정보로 볼까요?'), style: t.titleLarge),
            const SizedBox(height: Sp.md),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: Sp.lg,
                vertical: Sp.sm,
              ),
              decoration: BoxDecoration(
                color: AppTheme.inkSoft,
                borderRadius: BorderRadius.circular(Rad.inner),
                border: Border.all(color: AppTheme.accentBorder),
              ),
              child: Column(
                children: [
                  _Row(tr('이름'), profile.name),
                  _Row(tr('생년월일'), birthLine(profile)),
                  _Row(tr('태어난 나라'), profile.birthCountry.label),
                  _Row(tr('태어난 시간'), timeLine(profile)),
                  _Row(tr('성별'), profile.gender.label),
                ],
              ),
            ),
            const SizedBox(height: Sp.lg),
            SajuPillarStrip(chart: chart),
            if (chart.lateNightNote case final note?) ...[
              const SizedBox(height: Sp.sm),
              Footnote(note),
            ],
            const SizedBox(height: Sp.xxl),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(editing ? tr('맞아요, 저장할게요') : tr('맞아요, 이대로 볼게요')),
            ),
            const SizedBox(height: Sp.sm),
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(tr('고칠게요')),
            ),
            const SizedBox(height: Sp.xs),
            Footnote(tr('나중에 설정에서 언제든 고칠 수 있어요.'), center: true),
          ],
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Sp.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 84,
            child: Text(
              label,
              style: t.labelMedium?.copyWith(color: AppTheme.textDim),
            ),
          ),
          Expanded(
            child: Text(
              keepWords(value),
              semanticsLabel: value,
              style: t.titleSmall,
            ),
          ),
        ],
      ),
    );
  }
}
