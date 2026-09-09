import 'package:flutter/material.dart';

import '../core/seed.dart';
import '../core/theme.dart';
import '../data/profile.dart';
import '../data/zodiac.dart';
import '../data/zodiac_engine.dart';
import '../widgets/banner_ad_slot.dart';
import '../widgets/score_ring.dart';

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
      backgroundColor: AppTheme.inkSoft,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 18, 22, 22),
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
      appBar: AppBar(
        title: const Text('띠·별자리 운세'),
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
                  _KindToggle(
                    value: _kind,
                    onChanged: (k) => setState(() => _kind = k),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    '${widget.date.month}월 ${widget.date.day}일 · '
                    '오늘 일진 ${board.dayPillar.label}(${board.dayPillar.hanja})',
                    style: t.labelSmall,
                  ),
                  const SizedBox(height: 14),

                  _MyCard(
                    sign: mine,
                    rank: myRank,
                    kind: _kind,
                    total: board.signs.length,
                  ),
                  const SizedBox(height: 26),

                  Text('오늘의 ${_kind.label} 순위', style: t.titleMedium),
                  const SizedBox(height: 4),
                  Text('눌러서 12개 모두 볼 수 있어요.', style: t.labelSmall),
                  const SizedBox(height: 12),
                  for (var i = 0; i < board.signs.length; i++) ...[
                    _SignRow(
                      sign: board.signs[i],
                      rank: i + 1,
                      mine: board.signs[i].label == _myLabel,
                      onTap: () => _openSheet(board.signs[i], i + 1),
                    ),
                    const SizedBox(height: 8),
                  ],

                  const SizedBox(height: 18),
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
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppTheme.inkSoft,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          for (final kind in SignKind.values)
            Expanded(
              child: GestureDetector(
                onTap: () => onChanged(kind),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: kind == value ? AppTheme.inkLift : Colors.transparent,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Text(
                    kind == SignKind.animal ? '띠 운세' : '별자리 운세',
                    style: TextStyle(
                      color: kind == value ? AppTheme.goldSoft : AppTheme.textDim,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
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
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
      decoration: BoxDecoration(
        color: AppTheme.inkSoft,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppTheme.gold.withValues(alpha: 0.28)),
      ),
      child: Column(
        children: [
          Text(sign.symbol, style: const TextStyle(fontSize: 34)),
          const SizedBox(height: 6),
          Text(
            '내 ${kind.label} · ${sign.label}',
            style: const TextStyle(
              color: AppTheme.text,
              fontSize: 17,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 14),
          _RankPill(rank: rank, total: total),
          const SizedBox(height: 16),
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
    final color = top ? AppTheme.gold : AppTheme.textDim;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        top ? '오늘 $total개 중 $rank위 🎉' : '오늘 $total개 중 $rank위',
        style: TextStyle(
          color: color,
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
        ),
      ),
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
    final color = AppTheme.tierColor(sign.score);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (compact) ...[
          Row(
            children: [
              Text(sign.symbol, style: const TextStyle(fontSize: 24)),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      mine ? '${sign.label} (내 ${kind.label})' : sign.label,
                      style: const TextStyle(
                        color: AppTheme.text,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      sign.subtitle,
                      style: const TextStyle(
                          color: AppTheme.textDim, fontSize: 12),
                    ),
                  ],
                ),
              ),
              Text(
                '$rank위',
                style: const TextStyle(
                    color: AppTheme.textDim,
                    fontSize: 13,
                    fontWeight: FontWeight.w600),
              ),
            ],
          ),
          const SizedBox(height: 16),
        ],

        Center(
          child: ScoreRing(
            score: sign.score,
            label: FortuneTier.of(sign.score).label,
            size: compact ? 140 : 156,
          ),
        ),
        const SizedBox(height: 16),
        Center(
          child: Text(
            sign.headline,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: color,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          sign.body,
          style: const TextStyle(
            color: AppTheme.text,
            fontSize: 14,
            height: 1.7,
          ),
        ),
        const SizedBox(height: 16),
        _Row(icon: '🧭', label: '점수의 근거', value: sign.basis),
        const SizedBox(height: 8),
        _Row(
          icon: '🤝',
          label: '오늘 잘 맞는 ${kind.label}',
          value: sign.matchLabel,
        ),
        const SizedBox(height: 16),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppTheme.ink.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '오늘의 한 마디',
                style: TextStyle(
                  color: AppTheme.gold,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.4,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                sign.advice,
                style: const TextStyle(
                    color: AppTheme.text, fontSize: 13.5, height: 1.6),
              ),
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
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(icon, style: const TextStyle(fontSize: 13)),
        const SizedBox(width: 8),
        SizedBox(
          width: 92,
          child: Text(
            label,
            style: const TextStyle(color: AppTheme.textDim, fontSize: 12.5),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(
              color: AppTheme.text,
              fontSize: 12.5,
              height: 1.5,
              fontWeight: FontWeight.w600,
            ),
          ),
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
    final color = AppTheme.tierColor(sign.score);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: AppTheme.inkSoft,
          borderRadius: BorderRadius.circular(16),
          border: mine
              ? Border.all(color: AppTheme.gold.withValues(alpha: 0.55))
              : null,
        ),
        child: Row(
          children: [
            SizedBox(
              width: 22,
              child: Text(
                '$rank',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: rank <= 3 ? AppTheme.gold : AppTheme.textDim,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(sign.symbol, style: const TextStyle(fontSize: 20)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        sign.label,
                        style: const TextStyle(
                          color: AppTheme.text,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (mine)
                        const Padding(
                          padding: EdgeInsets.only(left: 6),
                          child: Text(
                            '내 것',
                            style: TextStyle(
                                color: AppTheme.gold,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    sign.headline,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: AppTheme.textDim, fontSize: 12),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '${sign.score}',
              style: TextStyle(
                  color: color, fontSize: 16, fontWeight: FontWeight.w700),
            ),
          ],
        ),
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
        ? '띠는 달력 해(1월 1일)를 기준으로 봅니다. 사주는 입춘을 기준으로 해가 '
            '바뀌므로, 1~2월 초에 태어났다면 내 사주 원국의 연지와 다를 수 있어요.\n\n'
            '점수는 오늘의 일진과 각 띠의 관계(삼합·육합·충·원진)와 오행 생극으로 '
            '계산합니다. 같은 날 다시 보면 순위는 그대로예요.'
        : '별자리 날짜는 널리 쓰이는 기준을 따랐습니다. 사주는 오행으로 보고 '
            '별자리는 4원소로 보기 때문에, 이 앱에서는 원소를 오행에 맞춰 오늘의 '
            '일진과 견줍니다.\n\n'
            '같은 날 다시 보면 순위는 그대로예요.';
    return Text(
      text,
      style: Theme.of(context).textTheme.labelSmall?.copyWith(height: 1.6),
    );
  }
}
