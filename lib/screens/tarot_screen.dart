import 'package:flutter/material.dart';

import '../core/ad_service.dart';
import '../core/day_key.dart';
import '../core/install_invite.dart';
import '../core/lang.dart';
import '../core/prefs.dart';
import '../core/seed.dart';
import '../core/theme.dart';
import '../core/today.dart';
import '../data/content/tarot_deck.dart';
import '../data/content/tarot_reading.dart';
import '../data/profile.dart';
import '../widgets/banner_ad_slot.dart';
import '../widgets/reward_gate.dart';
import '../widgets/share_card.dart';
import '../widgets/tarot_card_view.dart';
import '../widgets/ui.dart';
import '../widgets/share_frame.dart';

String tarotShareText(List<String> cardNames, {DateTime? date}) {
  final args = {
    'cards': cardNames.join(' · '),
    'link': InstallInvite.storeLink(source: 'tarot_share'),
  };
  if (date != null && dayKey(date) != Today.instance.key) {
    return tr('{m}월 {d}일의 타로 세 장: {cards}\n내 카드도 뽑아 보기 {link}', {
      ...args,
      'm': date.month,
      'd': date.day,
    });
  }
  return tr(
    '오늘의 타로 세 장: {cards}\n'
    '내 카드도 뽑아 보기 {link}',
    args,
  );
}

/// 타로 3장 뽑기.
///
/// 1일 1회 제한이 핵심이다. 무한히 뽑을 수 있으면 결과의 무게가 사라지고
/// 사용자는 원하는 답이 나올 때까지 돌리다가 흥미를 잃는다.
/// 제한이 있으면 매일 돌아올 이유가 된다.
class TarotScreen extends StatefulWidget {
  const TarotScreen({super.key, required this.profile});

  final Profile profile;

  @override
  State<TarotScreen> createState() => _TarotScreenState();
}

class _TarotScreenState extends State<TarotScreen> {
  /// 뒤집힌 카드 인덱스 (0,1,2 중 공개된 것)
  late final _revealed = Prefs.instance.canDrawTarot(_today)
      ? <int>{}
      : <int>{0, 1, 2};

  late final DateTime _today = Today.instance.date;
  late final List<_DrawnCard> _cards = _draw();
  late bool _interpretUnlocked = Prefs.instance.isUnlocked(
    Prefs.featureTarot,
    _today,
  );
  bool _loadingAd = false;

  /// 해석을 어떤 질문으로 읽을지. 세 장에 함께 적용된다.
  TarotTopic _topic = TarotTopic.love;

  bool get _isToday => dayKey(_today) == Today.instance.key;

  @override
  void initState() {
    super.initState();
    // 이 화면의 결과는 열었던 날에 고정하고, 새 날짜로 바꿀지는 사용자가 고른다.
    Today.instance.addListener(_dayChanged);
  }

  void _dayChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    Today.instance.removeListener(_dayChanged);
    super.dispose();
  }

  void _openToday() {
    if (_loadingAd || _isToday) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => TarotScreen(profile: widget.profile),
      ),
    );
  }

  /// 오늘의 카드는 시드로 정해진다 — 다시 들어와도 같은 카드가 나온다.
  List<_DrawnCard> _draw() {
    final rng = Seed.rng(
      birth: widget.profile.solarBirth,
      date: _today,
      category: 'tarot',
      hourBlock: widget.profile.hourSeedBlock,
    );

    // 같은 카드가 두 번 나오면 신뢰가 깨진다. 인덱스를 섞어서 앞 3개만 쓴다.
    final indices = List.generate(tarotDeck.length, (i) => i)..shuffle(rng);

    return [
      for (var i = 0; i < 3; i++)
        _DrawnCard(
          card: tarotDeck[indices[i]],
          // 역방향 확률을 35%로 둔다. 50%면 부정적 결과가 너무 자주 나온다.
          isReversed: rng.nextDouble() < 0.35,
          position: spreadPositions[i],
        ),
    ];
  }

  Future<void> _reveal(int index) async {
    if (_revealed.contains(index)) return;
    setState(() => _revealed.add(index));

    if (_revealed.length == 3) {
      try {
        await Prefs.instance.markTarotDrawn(_today);
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                tr('카드는 확인했지만 뽑기 기록을 저장하지 못했어요. 같은 생년 정보로 다시 열면 같은 카드가 나와요.'),
              ),
            ),
          );
        }
      }
    }
  }

  /// 열린 카드를 크게 본다. 해석은 광고로 연 뒤에만 함께 보인다.
  void _zoom(int index) {
    final drawn = _cards[index];
    showTarotZoom(
      context,
      number: drawn.card.number,
      name: drawn.card.name,
      isReversed: drawn.isReversed,
      orientation: drawn.orientation,
      position: drawn.position,
      keyword: drawn.card.keyword,
      meaning: _interpretUnlocked ? drawn.meaning : null,
    );
  }

  Future<void> _unlockInterpretation() async {
    if (_loadingAd || _interpretUnlocked) return;
    setState(() => _loadingAd = true);
    // 시작 전 재고 없음만 fail-open. 광고 취소·동의 철회와 구분한다.
    final hadReadyAd = AdService.instance.isRewardedReady;
    try {
      final earned = await AdService.instance.showRewarded();
      if (!mounted || (hadReadyAd && !earned)) return;
      await Prefs.instance.unlock(Prefs.featureTarot, _today);
      if (!mounted) return;
      setState(() => _interpretUnlocked = true);
      if (!earned) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(RewardGate.loadFailText)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr('해석 열기 상태를 저장하지 못했어요. 다시 시도해 주세요.'))),
        );
      }
    } finally {
      if (mounted) setState(() => _loadingAd = false);
    }
  }

  // 해석은 광고로 여는 부분이라 싣지 않고, 카드와 키워드만 보낸다.
  Future<void> _share() => showSharePreview(
    context,
    card: _TarotShareCard(date: _today, cards: _cards),
    fileName: 'neowana_tarot_${dayKey(_today)}',
    text: tarotShareText([for (final c in _cards) c.card.name], date: _today),
    type: 'tarot',
  );

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final allRevealed = _revealed.length == 3;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _isToday
              ? tr('오늘의 타로')
              : tr('{m}월 {d}일의 타로', {'m': _today.month, 'd': _today.day}),
        ),
      ),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: Sp.pageInsets,
                children: [
                  if (!_isToday) ...[
                    AppCard(
                      key: const ValueKey('tarot-new-day'),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(tr('날짜가 바뀌었어요'), style: t.titleSmall),
                          const SizedBox(height: Sp.sm),
                          Text(
                            tr('보고 있던 카드는 그대로 두었어요. 준비되면 오늘의 카드를 펼쳐보세요.'),
                            style: t.bodyMedium,
                          ),
                          const SizedBox(height: Sp.md),
                          FilledButton(
                            onPressed: _loadingAd ? null : _openToday,
                            child: Text(tr('오늘 카드 보기')),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: Sp.lg),
                  ],
                  const SizedBox(height: Sp.sm),
                  Text(
                    allRevealed
                        ? (_isToday ? tr('오늘의 세 장') : tr('뽑아 둔 세 장'))
                        : tr('카드를 눌러 뒤집어보세요'),
                    textAlign: TextAlign.center,
                    style: t.headlineSmall,
                  ),
                  const SizedBox(height: Sp.sm),
                  Text(
                    !_isToday
                        ? tr('이날의 카드를 계속 살펴볼 수 있어요')
                        : allRevealed
                        ? tr('같은 생년 정보로 다시 보면 오늘의 카드는 같아요')
                        : tr('세 장의 카드를 눌러 하나씩 확인해 보세요'),
                    textAlign: TextAlign.center,
                    style: t.bodyMedium,
                  ),
                  const SizedBox(height: Sp.section),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final vertical =
                          constraints.maxWidth < 300 ||
                          MediaQuery.textScalerOf(context).scale(16) > 16 * 1.2;
                      final tiles = [
                        for (var i = 0; i < 3; i++)
                          _CardTile(
                            index: i,
                            drawn: _cards[i],
                            revealed: _revealed.contains(i),
                            onTap: () => _reveal(i),
                            onZoom: () => _zoom(i),
                            naturalHeight: vertical,
                          ),
                      ];
                      return Flex(
                        direction: vertical ? Axis.vertical : Axis.horizontal,
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: vertical
                            ? CrossAxisAlignment.stretch
                            : CrossAxisAlignment.start,
                        children: [
                          for (var i = 0; i < tiles.length; i++) ...[
                            if (vertical)
                              tiles[i]
                            else
                              Expanded(child: tiles[i]),
                            if (i < tiles.length - 1)
                              SizedBox(
                                width: vertical ? 0 : Sp.md,
                                height: vertical ? Sp.md : 0,
                              ),
                          ],
                        ],
                      );
                    },
                  ),
                  if (allRevealed) ...[
                    const SizedBox(height: Sp.xl),
                    Center(
                      child: OutlinedButton.icon(
                        onPressed: _share,
                        icon: const Icon(
                          Icons.ios_share_rounded,
                          size: 20,
                          color: AppTheme.gold,
                        ),
                        label: Text(
                          _isToday ? tr('오늘의 카드 공유하기') : tr('이 카드 공유하기'),
                          style: const TextStyle(color: AppTheme.gold),
                        ),
                      ),
                    ),
                    const SizedBox(height: Sp.section),
                    if (_interpretUnlocked) ...[
                      _TopicPicker(
                        selected: _topic,
                        onSelect: (topic) => setState(() => _topic = topic),
                      ),
                      const SizedBox(height: Sp.lg),
                      for (var i = 0; i < 3; i++) ...[
                        _Interpretation(drawn: _cards[i], topic: _topic),
                        if (i < 2) const SizedBox(height: Sp.md),
                      ],
                    ] else
                      AppCard(
                        gradient: true,
                        accent: true,
                        padding: const EdgeInsets.all(Sp.xxl),
                        child: RewardGate(
                          title: tr('세 장의 해석이 준비됐어요'),
                          previews: [
                            for (final c in _cards)
                              GatePreview(
                                '${c.position} · ${c.card.name}',
                                c.meaning,
                              ),
                          ],
                          benefits: [tr('연애·일·돈 풀이'), tr('떠올릴 순간')],
                          loading: _loadingAd,
                          onUnlock: _unlockInterpretation,
                          dense: true,
                        ),
                      ),
                  ],
                  const SizedBox(height: Sp.section),
                  Footnote(
                    tr(
                      '과거·현재·미래는 카드를 읽는 관점이에요. '
                      '문구는 카드의 정·역방향에 따른 공통 해석이며, 실제 미래를 예측하지 않아요.',
                    ),
                    center: true,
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

class _DrawnCard {
  const _DrawnCard({
    required this.card,
    required this.isReversed,
    required this.position,
  });

  final TarotCard card;
  final bool isReversed;
  final String position;

  String get meaning => isReversed ? card.reversed : card.upright;
  TarotSide get side => tarotSideOf(card, reversed: isReversed);
  String get orientation => isReversed ? tr('역방향') : tr('정방향');
}

/// 카드 한 장. 탭하면 떠올라 3D로 돌며 열린다(연출은 [TarotFlipCard]).
class _CardTile extends StatelessWidget {
  const _CardTile({
    required this.index,
    required this.drawn,
    required this.revealed,
    required this.onTap,
    required this.onZoom,
    required this.naturalHeight,
  });

  final int index;
  final _DrawnCard drawn;
  final bool revealed;
  final VoidCallback onTap;
  final VoidCallback onZoom;
  final bool naturalHeight;

  @override
  Widget build(BuildContext context) {
    final Widget face = TarotFlipCard(
      index: index,
      revealed: revealed,
      back: const TarotBack(),
      front: TarotFace(
        number: drawn.card.number,
        name: drawn.card.name,
        isReversed: drawn.isReversed,
        orientation: drawn.orientation,
      ),
    );
    return Semantics(
      container: true,
      excludeSemantics: true,
      button: true,
      label: revealed
          ? tr('{position} 카드, {name}, {orientation}', {
              'position': drawn.position,
              'name': drawn.card.name,
              'orientation': drawn.orientation,
            })
          : tr('{position} 카드, 공개 전', {'position': drawn.position}),
      hint: revealed ? tr('눌러서 크게 보기') : tr('눌러서 카드 공개'),
      onTap: revealed ? onZoom : onTap,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: revealed ? onZoom : onTap,
          canRequestFocus: !revealed,
          excludeFromSemantics: true,
          borderRadius: BorderRadius.circular(Rad.inner),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              naturalHeight
                  // 글자를 키운 세로 배치에서는 카드가 화면 폭만큼 커지지 않게 한다.
                  ? Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 220),
                        child: AspectRatio(
                          aspectRatio: TarotArt.aspect,
                          child: face,
                        ),
                      ),
                    )
                  : AspectRatio(aspectRatio: TarotArt.aspect, child: face),
              const SizedBox(height: Sp.sm),
              // The caption also keeps focus feedback visible beside the face.
              Text(
                drawn.position,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.labelMedium,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TarotShareCard extends StatelessWidget {
  const _TarotShareCard({required this.date, required this.cards});

  final DateTime date;
  final List<_DrawnCard> cards;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return ShareCardFrame(
      theme: ShareTheme.tarot,
      padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.xxl, Sp.lg, Sp.xl),
      child: Column(
        children: [
          Text(
            tr('{y}년 {m}월 {d}일', {
              'y': date.year,
              'm': date.month,
              'd': date.day,
            }),
            style: t.labelMedium,
          ),
          const SizedBox(height: Sp.sm),
          Text(
            dayKey(date) == Today.instance.key
                ? tr('오늘의 타로 세 장')
                : tr('타로 세 장'),
            style: t.titleMedium,
          ),
          const SizedBox(height: Sp.xl),
          // 세 장 모두 같은 비율의 그림이라 높이가 저절로 맞는다.
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < cards.length; i++) ...[
                  Expanded(
                    child: AspectRatio(
                      aspectRatio: TarotArt.aspect,
                      child: TarotFace(
                        number: cards[i].card.number,
                        name: cards[i].card.name,
                        isReversed: cards[i].isReversed,
                        orientation: cards[i].orientation,
                        compact: true,
                      ),
                    ),
                  ),
                  if (i < cards.length - 1) const SizedBox(width: Sp.sm),
                ],
              ],
            ),
          ),
          const SizedBox(height: Sp.sm),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < cards.length; i++) ...[
                Expanded(
                  child: Column(
                    children: [
                      // 좁은 카드 폭에 '미래 · 생각해볼 방향'이 두 줄로 밀려 앞말만 싣는다.
                      Text(
                        cards[i].position.split(' · ').first,
                        style: t.labelMedium,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        cards[i].card.keyword,
                        textAlign: TextAlign.center,
                        style: t.labelSmall?.copyWith(color: AppTheme.goldSoft),
                      ),
                    ],
                  ),
                ),
                if (i < cards.length - 1) const SizedBox(width: Sp.sm),
              ],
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

/// 해석을 읽을 질문(연애·일·돈)을 고른다.
class _TopicPicker extends StatelessWidget {
  const _TopicPicker({required this.selected, required this.onSelect});

  final TarotTopic selected;
  final ValueChanged<TarotTopic> onSelect;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(tr('무엇이 궁금하세요?'), style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: Sp.sm),
        Row(
          children: [
            for (final topic in TarotTopic.values) ...[
              SegmentChip(
                label: topic.label,
                selected: topic == selected,
                onTap: () => onSelect(topic),
                idleColor: AppTheme.inkSoft,
              ),
              if (topic != TarotTopic.values.last) const SizedBox(width: Sp.sm),
            ],
          ],
        ),
      ],
    );
  }
}

class _Interpretation extends StatelessWidget {
  const _Interpretation({required this.drawn, required this.topic});
  final _DrawnCard drawn;
  final TarotTopic topic;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Eyebrow(drawn.position, color: AppTheme.goldSoft),
          const SizedBox(height: Sp.sm),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (TarotArt.enabled) ...[
                // 해석을 읽는 동안 어떤 카드인지 그림으로 다시 보인다.
                SizedBox(
                  width: 64,
                  child: AspectRatio(
                    aspectRatio: TarotArt.aspect,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(Rad.inner / 2),
                      child: Transform.rotate(
                        angle: drawn.isReversed ? 3.14159265 : 0,
                        child: Image.asset(
                          TarotArt.assetOf(drawn.card.number),
                          fit: BoxFit.cover,
                          excludeFromSemantics: true,
                          errorBuilder: (_, _, _) => const SizedBox.shrink(),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: Sp.md),
              ],
              Expanded(
                child: Wrap(
                  spacing: Sp.sm,
                  runSpacing: Sp.sm,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(drawn.card.name, style: t.titleMedium),
                    Pill(
                      '${drawn.orientation} · ${drawn.card.keyword}',
                      color: AppTheme.textDim,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: Sp.md),
          Text(drawn.meaning, style: t.bodyLarge),
          const SizedBox(height: Sp.lg),
          _TopicReading(side: drawn.side, topic: topic),
          const SizedBox(height: Sp.lg),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 카드 뒷면 무늬(✦)와 헷갈리지 않게 아이콘을 쓴다.
              const Padding(
                padding: EdgeInsets.only(top: 2),
                child: Icon(
                  Icons.auto_awesome_rounded,
                  size: 16,
                  color: AppTheme.gold,
                ),
              ),
              const SizedBox(width: Sp.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(tr('오늘 이런 순간에 떠올리세요'), style: t.labelMedium),
                    const SizedBox(height: 2),
                    Text(drawn.side.moment, style: t.bodyMedium),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 고른 질문으로 읽은 카드. 연애는 혼자인 사람과 만나는 사람이 있는 사람 둘 다
/// 자기 줄을 찾게 두 갈래로 보인다.
class _TopicReading extends StatelessWidget {
  const _TopicReading({required this.side, required this.topic});

  final TarotSide side;
  final TarotTopic topic;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final lines = switch (topic) {
      TarotTopic.love => [
        (tr('혼자라면'), side.single),
        (tr('만나는 사람이 있다면'), side.couple),
      ],
      TarotTopic.work => [(null, side.work)],
      TarotTopic.money => [(null, side.money)],
    };
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(Sp.lg),
      decoration: BoxDecoration(
        color: AppTheme.inkLift,
        borderRadius: BorderRadius.circular(Rad.inner),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${topic.emoji} ${topic.label}',
            style: t.labelLarge?.copyWith(color: AppTheme.goldSoft),
          ),
          for (final (label, text) in lines) ...[
            const SizedBox(height: Sp.sm),
            if (label != null) ...[
              Text(label, style: t.labelMedium),
              const SizedBox(height: 2),
            ],
            Text(text, style: t.bodyMedium),
          ],
        ],
      ),
    );
  }
}
