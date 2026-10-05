import 'package:flutter/material.dart';

import '../core/day_key.dart';
import '../core/install_invite.dart';
import '../core/lang.dart';
import '../core/seed.dart';
import '../core/theme.dart';
import '../data/profile.dart';
import '../data/zodiac.dart';
import '../data/zodiac_engine.dart';
import '../widgets/banner_ad_slot.dart';
import '../widgets/score_ring.dart';
import '../widgets/share_card.dart';
import '../widgets/ui.dart';
import '../widgets/share_frame.dart';

/// 라벨이 전부 '띠'·'자리'로 끝나 받침이 없으므로 조사는 '는'으로 고정이다.
String zodiacShareText(SignBoard board, String myLabel) => tr(
      '오늘 {kind} 운세 1위는 {first}! 내 {mine}는 {rank}위\n'
      '12개 순위 전체 보기 {link}',
      {
        'kind': board.kind == SignKind.animal ? tr('띠별') : tr('별자리'),
        'first': board.signs.first.label,
        'mine': myLabel,
        'rank': board.rankOf(myLabel),
        'link': InstallInvite.storeLink(source: 'zodiac_share'),
      },
    );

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

  /// 순위표에서 내 것을 찾는 열쇠. 순위표 이름(SignFortune.label)과 같은 말로 만든다.
  String get _myLabel => switch (_kind) {
        SignKind.animal =>
          tr('{animal}띠', {'animal': widget.profile.animalZhi.animal}),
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

  // 대화방에서 각자 자기 띠를 찾아보도록 12개 순위를 통째로 보낸다.
  Future<void> _share(SignBoard board) => showSharePreview(
        context,
        card: ZodiacShareCard(board: board, myLabel: _myLabel),
        fileName: 'neowana_${board.kind.name}_${dayKey(board.date)}',
        text: zodiacShareText(board, _myLabel),
        type: 'zodiac',
      );

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final board = ZodiacEngine.boardOf(_kind, widget.date);
    final mine = board.byLabel(_myLabel);
    final myRank = board.rankOf(_myLabel);

    return Scaffold(
      appBar: AppBar(title: Text(tr('띠·별자리 운세'))),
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
                    tr('{m}월 {d}일 · 오늘 일진 {pillar}({hanja})', {
                      'm': widget.date.month,
                      'd': widget.date.day,
                      'pillar': board.dayPillar.label,
                      'hanja': board.dayPillar.hanja,
                    }),
                    style: t.labelMedium,
                  ),
                  const SizedBox(height: Sp.md),
                  _MyCard(
                    sign: mine,
                    rank: myRank,
                    kind: _kind,
                    total: board.signs.length,
                  ),
                  const SizedBox(height: Sp.md),
                  OutlinedButton.icon(
                    onPressed: () => _share(board),
                    icon: const Icon(Icons.ios_share_rounded,
                        size: 20, color: AppTheme.gold),
                    label: Text(
                        tr('오늘 {kind} 순위 공유하기', {'kind': _kind.label}),
                        style: const TextStyle(color: AppTheme.gold)),
                  ),
                  const SizedBox(height: Sp.section),
                  SectionHeader(
                    tr('오늘의 {kind} 순위', {'kind': _kind.label}),
                    subtitle: tr('눌러서 12개 모두 볼 수 있어요.'),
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
                            kind == SignKind.animal
                                ? tr('띠 운세')
                                : tr('별자리 운세'),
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
          Text(tr('내 {kind} · {label}', {'kind': kind.label, 'label': sign.label}),
              style: t.titleMedium),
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
      top
          ? tr('오늘 {total}개 중 {rank}위 🎉', {'total': total, 'rank': rank})
          : tr('오늘 {total}개 중 {rank}위', {'total': total, 'rank': rank}),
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
                      mine
                          ? tr('{label} (내 {kind})',
                              {'label': sign.label, 'kind': kind.label})
                          : sign.label,
                      style: t.titleMedium,
                    ),
                    const SizedBox(height: Sp.xs),
                    Text(sign.subtitle, style: t.bodySmall),
                  ],
                ),
              ),
              Pill(tr('{rank}위', {'rank': rank}),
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
        _Row(icon: '🧭', label: tr('점수의 근거'), value: sign.basis),
        const SizedBox(height: Sp.md),
        _Row(
          icon: '🤝',
          label: tr('오늘 잘 맞는 {kind}', {'kind': kind.label}),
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
              Eyebrow(tr('오늘의 한 마디')),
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
                    Text(tr('{rank}위', {'rank': rank}), style: t.titleSmall),
                    Text(sign.label, style: t.titleMedium),
                    if (mine) Pill(tr('내 것')),
                    Text(tr('{score}점', {'score': sign.score}),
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
                            Pill(tr('내 것')),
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

/// 공유 이미지. 점수 게이지([ScoreRing])는 움직이므로 숫자로만 그린다.
class ZodiacShareCard extends StatelessWidget {
  const ZodiacShareCard({
    super.key,
    required this.board,
    required this.myLabel,
  });

  final SignBoard board;
  final String myLabel;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final mine = board.byLabel(myLabel);
    final rank = board.rankOf(myLabel);
    final color = AppTheme.tierColor(mine.score);
    final d = board.date;
    final half = (board.signs.length / 2).ceil();

    return ShareCardFrame(
      theme: ShareTheme.zodiac,
      padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.xxl, Sp.lg, Sp.xl),
      child: Column(
        children: [
          Text(tr('{y}년 {m}월 {d}일', {'y': d.year, 'm': d.month, 'd': d.day}),
              style: t.labelMedium),
          const SizedBox(height: Sp.sm),
          Text(tr('오늘의 {kind} 운세 순위', {'kind': board.kind.label}),
              style: t.titleMedium),
          const SizedBox(height: Sp.xl),
          Text(mine.symbol, style: const TextStyle(fontSize: 32)),
          const SizedBox(height: Sp.xs),
          Text(
              tr('내 {kind} · {label}',
                  {'kind': board.kind.label, 'label': myLabel}),
              style: t.titleSmall),
          const SizedBox(height: Sp.sm),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                '${mine.score}',
                style: TextStyle(
                  color: color,
                  fontSize: 48,
                  fontWeight: FontWeight.w700,
                  height: 1,
                  letterSpacing: -2,
                ),
              ),
              const SizedBox(width: 2),
              Text(tr('점'), style: t.titleSmall?.copyWith(color: AppTheme.textDim)),
            ],
          ),
          const SizedBox(height: Sp.sm),
          _RankPill(rank: rank, total: board.signs.length),
          const SizedBox(height: Sp.md),
          Text(
            mine.headline,
            textAlign: TextAlign.center,
            style: t.titleSmall?.copyWith(color: color, height: 1.5),
          ),
          const SizedBox(height: Sp.xl),
          Container(
            padding: const EdgeInsets.all(Sp.sm),
            decoration: BoxDecoration(
              color: AppTheme.ink.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(Rad.inner),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final start in [0, half]) ...[
                  if (start > 0) const SizedBox(width: Sp.sm),
                  Expanded(
                    child: Column(
                      children: [
                        for (var i = start;
                            i < start + half && i < board.signs.length;
                            i++)
                          _ShareRankRow(
                            sign: board.signs[i],
                            rank: i + 1,
                            mine: board.signs[i].label == myLabel,
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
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

class _ShareRankRow extends StatelessWidget {
  const _ShareRankRow({
    required this.sign,
    required this.rank,
    required this.mine,
  });

  final SignFortune sign;
  final int rank;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Sp.sm, vertical: 6),
      decoration: mine
          ? BoxDecoration(
              color: AppTheme.gold.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(Rad.inner - 4),
            )
          : null,
      child: Row(
        children: [
          SizedBox(
            width: 20,
            child: Text(
              '$rank',
              textAlign: TextAlign.center,
              style: t.labelMedium?.copyWith(
                color: rank <= 3 ? AppTheme.gold : AppTheme.textDim,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: Sp.xs),
          Text(sign.symbol, style: const TextStyle(fontSize: 15)),
          const SizedBox(width: Sp.xs),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                sign.label,
                style: t.labelMedium?.copyWith(
                  color: mine ? AppTheme.goldSoft : AppTheme.text,
                  fontWeight: mine ? FontWeight.w700 : null,
                ),
              ),
            ),
          ),
          const SizedBox(width: Sp.xs),
          Text(
            '${sign.score}',
            style: t.labelMedium?.copyWith(
              color: AppTheme.tierColor(sign.score),
              fontWeight: FontWeight.w700,
            ),
          ),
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
        ? tr('띠는 양력 연도(1월 1일)를 기준으로 봅니다. 사주는 입춘을 기준으로 해가 '
            '바뀌므로, 1~2월 초에 태어났다면 내 사주 원국의 연지와 다를 수 있어요.\n\n'
            '점수는 오늘의 일진과 각 띠의 관계(삼합·육합·충·원진)와 오행 생극으로 '
            '계산하고 날짜별 고정 변동값(-5~+5점)을 반영해요. 같은 날 다시 보면 순위는 그대로예요.')
        : tr('별자리는 앱에 정한 양력 날짜표로 분류해요. 4원소를 오행에 대응시켜 '
            '오늘의 일진과 비교하고 날짜별 고정 변동값(-5~+5점)을 반영해요. '
            '천체의 위치를 직접 계산하는 방식은 아니에요.\n\n'
            '같은 날 다시 보면 순위는 그대로예요.');
    return Footnote(text);
  }
}
