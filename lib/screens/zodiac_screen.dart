import 'package:flutter/material.dart';

import '../core/seed.dart';
import '../core/theme.dart';
import '../data/profile.dart';
import '../data/zodiac.dart';
import '../data/zodiac_engine.dart';
import '../widgets/banner_ad_slot.dart';
import '../widgets/score_ring.dart';
import '../widgets/ui.dart';

/// 오늘의 띠·별자리 운세.
///
/// 이 앱의 다른 화면은 전부 "내 것"만 보여준다. 여기는 **12개를 한 번에
/// 순위로** 보여준다 — 사람들은 자기 띠를 확인한 다음 꼭 가족과 친구의 띠를
/// 찾아본다. 스토어에서 '띠별 운세', '별자리 운세'로 검색해 들어오는 사람도
/// 사주로 검색하는 사람과 겹치지 않는다.
///
/// 점수 계산은 `zodiac_engine.dart`에 있고, 근거(오늘 일진과의 관계)를
/// 화면에 그대로 적는다. 광고는 하단 배너만 — 12개를 훑어보는 화면에
/// 잠금을 걸면 훑어보는 재미가 사라진다.
class ZodiacScreen extends StatefulWidget {
  const ZodiacScreen({
    super.key,
    required this.profile,
    required this.date,
    this.initialKind = SignKind.animal,
  });

  final Profile profile;
  final DateTime date;
  final SignKind initialKind;

  @override
  State<ZodiacScreen> createState() => _ZodiacScreenState();
}

class _ZodiacScreenState extends State<ZodiacScreen> {
  late SignKind _kind = widget.initialKind;

  String get _myLabel => switch (_kind) {
        SignKind.animal => '${widget.profile.animalZhi.animal}띠',
        SignKind.star => widget.profile.star.label,
      };

  void _openSheet(SignFortune sign, int rank) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => SafeArea(
        child: Padding(
          padding: sheetInsets,
          child: SingleChildScrollView(
            child: _SignDetail(
              sign: sign,
              rank: rank,
              kind: _kind,
              mine: sign.label == _myLabel,
              compact: true,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final board = ZodiacEngine.boardOf(_kind, widget.date);
    final mine = board.byLabel(_myLabel);
    final myRank = board.rankOf(_myLabel);

    return Scaffold(
      appBar: AppBar(title: const Text('띠·별자리 운세')),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: Sp.pageInsets,
                children: [
                  _KindToggle(
                    value: _kind,
                    onChanged: (k) => setState(() => _kind = k),
                  ),
                  const SizedBox(height: Sp.xl),
                  Text(
                    '${widget.date.month}월 ${widget.date.day}일 · '
                    '오늘 일진 ${board.dayPillar.label}(${board.dayPillar.hanja})',
                    style: t.labelMedium,
                  ),
                  const SizedBox(height: Sp.md),
                  _MyCard(
                    sign: mine,
                    rank: myRank,
                    kind: _kind,
                    total: board.signs.length,
                  ),
                  const SizedBox(height: Sp.section),
                  SectionHeader(
                    '오늘의 ${_kind.label} 순위',
                    subtitle: '눌러서 12개 모두 볼 수 있어요.',
                  ),
                  for (var i = 0; i < board.signs.length; i++) ...[
                    _SignRow(
                      sign: board.signs[i],
                      rank: i + 1,
                      mine: board.signs[i].label == _myLabel,
                      onTap: () => _openSheet(board.signs[i], i + 1),
                    ),
                    if (i < board.signs.length - 1)
                      const SizedBox(height: Sp.sm),
                  ],
                  const SizedBox(height: Sp.xxl),
                  _Footnote(kind: _kind),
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

/// 띠 / 별자리 전환.
class _KindToggle extends StatelessWidget {
  const _KindToggle({required this.value, required this.onChanged});

  final SignKind value;
  final ValueChanged<SignKind> onChanged;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(Sp.xs),
      decoration: BoxDecoration(
        color: AppTheme.inkSoft,
        borderRadius: BorderRadius.circular(Rad.button),
      ),
      child: IntrinsicHeight(
          child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final kind in SignKind.values)
            Expanded(
              child: Semantics(
                  button: true,
                  selected: kind == value,
                  child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: () => onChanged(kind),
                        borderRadius: BorderRadius.circular(Rad.inner - 2),
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 48),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 10),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: kind == value
                                ? AppTheme.inkLift
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(Rad.inner - 2),
                          ),
                          child: Text(
                            kind == SignKind.animal ? '띠 운세' : '별자리 운세',
                            style: t.labelLarge?.copyWith(
                              color: kind == value
                                  ? AppTheme.goldSoft
                                  : AppTheme.textDim,
                            ),
                          ),
                        ),
                      ))),
            ),
        ],
      )),
    );
  }
}

/// 내 띠·별자리 — 화면에서 가장 큰 카드.
class _MyCard extends StatelessWidget {
  const _MyCard({
    required this.sign,
    required this.rank,
    required this.kind,
    required this.total,
  });

  final SignFortune sign;
  final int rank;
  final SignKind kind;
  final int total;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return AppCard(
      accent: true,
      padding: const EdgeInsets.fromLTRB(Sp.xl, Sp.xxl, Sp.xl, Sp.xl),
      child: Column(
        children: [
          Text(sign.symbol, style: const TextStyle(fontSize: 36)),
          const SizedBox(height: Sp.sm),
          Text('내 ${kind.label} · ${sign.label}', style: t.titleMedium),
          const SizedBox(height: Sp.md),
          _RankPill(rank: rank, total: total),
          const SizedBox(height: Sp.xl),
          _SignDetail(sign: sign, rank: rank, kind: kind, mine: true),
        ],
      ),
    );
  }
}

/// '12개 중 3위'. 1~3위는 금색으로 자랑거리를 만든다.
class _RankPill extends StatelessWidget {
  const _RankPill({required this.rank, required this.total});

  final int rank;
  final int total;

  @override
  Widget build(BuildContext context) {
    final top = rank <= 3;
    return Pill(
      top ? '오늘 $total개 중 $rank위 🎉' : '오늘 $total개 중 $rank위',
      color: top ? AppTheme.gold : AppTheme.textDim,
    );
  }
}

/// 점수 + 제목 + 세 문장 + 근거. 내 카드와 목록 시트가 같이 쓴다.
class _SignDetail extends StatelessWidget {
  const _SignDetail({
    required this.sign,
    required this.rank,
    required this.kind,
    required this.mine,
    this.compact = false,
  });

  final SignFortune sign;
  final int rank;
  final SignKind kind;
  final bool mine;

  /// 바텀시트에서는 제목 줄을 직접 그린다(카드에는 이미 위에 있다).
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final color = AppTheme.tierColor(sign.score);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (compact) ...[
          Row(
            children: [
              Text(sign.symbol, style: const TextStyle(fontSize: 28)),
              const SizedBox(width: Sp.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      mine ? '${sign.label} (내 ${kind.label})' : sign.label,
                      style: t.titleMedium,
                    ),
                    const SizedBox(height: Sp.xs),
                    Text(sign.subtitle, style: t.bodySmall),
                  ],
                ),
              ),
              Pill('$rank위',
                  color: rank <= 3 ? AppTheme.gold : AppTheme.textDim),
            ],
          ),
          const SizedBox(height: Sp.xl),
        ],
        Center(
          child: ScoreRing(
            score: sign.score,
            label: FortuneTier.of(sign.score).label,
            size: compact ? 150 : 164,
          ),
        ),
        const SizedBox(height: Sp.lg),
        Center(
          child: Text(
            sign.headline,
            textAlign: TextAlign.center,
            style: t.titleMedium?.copyWith(color: color),
          ),
        ),
        const SizedBox(height: Sp.md),
        Text(sign.body, style: t.bodyLarge),
        const SizedBox(height: Sp.xl),
        _Row(icon: '🧭', label: '점수의 근거', value: sign.basis),
        const SizedBox(height: Sp.md),
        _Row(
          icon: '🤝',
          label: '오늘 잘 맞는 ${kind.label}',
          value: sign.matchLabel,
        ),
        const SizedBox(height: Sp.xl),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(Sp.lg),
          decoration: BoxDecoration(
            color: AppTheme.ink.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(Rad.inner),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Eyebrow('오늘의 한 마디'),
              const SizedBox(height: Sp.sm),
              Text(sign.advice, style: t.bodyLarge),
            ],
          ),
        ),
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.icon, required this.label, required this.value});

  final String icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(icon, style: const TextStyle(fontSize: 14)),
        const SizedBox(width: Sp.sm),
        SizedBox(
          width: 104,
          child: Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(label, style: t.labelMedium),
          ),
        ),
        Expanded(
          child:
              Text(value, style: t.bodySmall?.copyWith(color: AppTheme.text)),
        ),
      ],
    );
  }
}

/// 순위 목록의 한 줄.
class _SignRow extends StatelessWidget {
  const _SignRow({
    required this.sign,
    required this.rank,
    required this.mine,
    required this.onTap,
  });

  final SignFortune sign;
  final int rank;
  final bool mine;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final color = AppTheme.tierColor(sign.score);
    final large = MediaQuery.textScalerOf(context).scale(16) > 20;
    return AppCard(
      onTap: onTap,
      accent: mine,
      padding: const EdgeInsets.symmetric(horizontal: Sp.lg, vertical: Sp.md),
      child: large
          ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Wrap(
                  spacing: Sp.md,
                  runSpacing: Sp.sm,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text('$rank위', style: t.titleSmall),
                    Text(sign.label, style: t.titleMedium),
                    if (mine) const Pill('내 것'),
                    Text('${sign.score}점',
                        style: t.titleMedium?.copyWith(color: color)),
                  ]),
              const SizedBox(height: Sp.sm),
              Text(sign.headline, style: t.bodySmall),
            ])
          : Row(
              children: [
                SizedBox(
                  width: 24,
                  child: Text(
                    '$rank',
                    textAlign: TextAlign.center,
                    style: t.titleSmall?.copyWith(
                      color: rank <= 3 ? AppTheme.gold : AppTheme.textDim,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: Sp.md),
                Text(sign.symbol, style: const TextStyle(fontSize: 22)),
                const SizedBox(width: Sp.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: Sp.sm,
                        runSpacing: Sp.xs,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(sign.label, style: t.titleSmall),
                          if (mine) ...[
                            const Pill('내 것'),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        sign.headline,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.bodySmall,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: Sp.md),
                Text('${sign.score}',
                    style: t.titleMedium?.copyWith(color: color)),
              ],
            ),
    );
  }
}

/// 띠가 사주 원국의 연지와 다를 수 있다는 것은 반드시 밝힌다 —
/// 조용히 다르면 사주를 아는 사용자가 버그로 읽는다.
class _Footnote extends StatelessWidget {
  const _Footnote({required this.kind});

  final SignKind kind;

  @override
  Widget build(BuildContext context) {
    final text = kind == SignKind.animal
        ? '띠는 양력 연도(1월 1일)를 기준으로 봅니다. 사주는 입춘을 기준으로 해가 '
            '바뀌므로, 1~2월 초에 태어났다면 내 사주 원국의 연지와 다를 수 있어요.\n\n'
            '점수는 오늘의 일진과 각 띠의 관계(삼합·육합·충·원진)와 오행 생극으로 '
            '계산하고 날짜별 고정 변동값(-5~+5점)을 반영해요. 같은 날 다시 보면 순위는 그대로예요.'
        : '별자리는 앱에 정한 양력 날짜표로 분류해요. 4원소를 오행에 대응시켜 '
            '오늘의 일진과 비교하고 날짜별 고정 변동값(-5~+5점)을 반영해요. '
            '천체의 위치를 직접 계산하는 방식은 아니에요.\n\n'
            '같은 날 다시 보면 순위는 그대로예요.';
    return Footnote(text);
  }
}
