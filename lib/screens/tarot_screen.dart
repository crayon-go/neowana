import 'package:flutter/material.dart';

import '../core/ad_service.dart';
import '../core/day_key.dart';
import '../core/install_invite.dart';
import '../core/prefs.dart';
import '../core/seed.dart';
import '../core/theme.dart';
import '../core/today.dart';
import '../data/content/tarot_deck.dart';
import '../data/profile.dart';
import '../widgets/banner_ad_slot.dart';
import '../widgets/reward_gate.dart';
import '../widgets/share_card.dart';
import '../widgets/ui.dart';

String tarotShareText(List<String> cardNames) =>
    '오늘의 타로 세 장: ${cardNames.join(' · ')}\n'
    '내 카드도 뽑아 보기 ${InstallInvite.storeLink(source: 'tarot_share')}';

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
  late final _revealed =
      Prefs.instance.canDrawTarot(_today) ? <int>{} : <int>{0, 1, 2};

  late final DateTime _today = Today.instance.date;
  late final List<_DrawnCard> _cards = _draw();
  late bool _interpretUnlocked =
      Prefs.instance.isUnlocked(Prefs.featureTarot, _today);
  bool _loadingAd = false;

  /// 오늘의 카드는 시드로 정해진다 — 다시 들어와도 같은 카드가 나온다.
  List<_DrawnCard> _draw() {
    final rng = Seed.rng(
      birth: widget.profile.solarBirth,
      date: _today,
      category: 'tarot',
      hourBlock: widget.profile.sajuHour?.index,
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
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content:
                Text('카드는 확인했지만 뽑기 기록을 저장하지 못했어요. 같은 생년 정보로 다시 열면 같은 카드가 나와요.'),
          ));
        }
      }
    }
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
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text(RewardGate.loadFailMessage)),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('해석 열기 상태를 저장하지 못했어요. 다시 시도해 주세요.')));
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
        text: tarotShareText([for (final c in _cards) c.card.name]),
        type: 'tarot',
      );

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final allRevealed = _revealed.length == 3;

    return Scaffold(
      appBar: AppBar(title: const Text('오늘의 타로')),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: Sp.pageInsets,
                children: [
                  const SizedBox(height: Sp.sm),
                  Text(
                    allRevealed ? '오늘의 세 장' : '카드를 눌러 뒤집어보세요',
                    textAlign: TextAlign.center,
                    style: t.headlineSmall,
                  ),
                  const SizedBox(height: Sp.sm),
                  Text(
                    allRevealed
                        ? '같은 생년 정보로 다시 보면 오늘의 카드는 같아요'
                        : '세 장의 카드를 눌러 하나씩 확인해 보세요',
                    textAlign: TextAlign.center,
                    style: t.bodyMedium,
                  ),
                  const SizedBox(height: Sp.section),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final vertical = constraints.maxWidth < 300 ||
                          MediaQuery.textScalerOf(context).scale(16) > 16 * 1.2;
                      final tiles = [
                        for (var i = 0; i < 3; i++)
                          _CardTile(
                            drawn: _cards[i],
                            revealed: _revealed.contains(i),
                            onTap: () => _reveal(i),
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
                        icon: const Icon(Icons.ios_share_rounded,
                            size: 20, color: AppTheme.gold),
                        label: const Text('오늘의 카드 공유하기',
                            style: TextStyle(color: AppTheme.gold)),
                      ),
                    ),
                    const SizedBox(height: Sp.section),
                    if (_interpretUnlocked)
                      for (var i = 0; i < 3; i++) ...[
                        _Interpretation(drawn: _cards[i]),
                        if (i < 2) const SizedBox(height: Sp.md),
                      ]
                    else
                      AppCard(
                        gradient: true,
                        accent: true,
                        padding: const EdgeInsets.all(Sp.xxl),
                        child: RewardGate(
                          title: '세 장의 해석이 준비됐어요',
                          benefits: const ['카드의 의미', '정·역방향 해석'],
                          loading: _loadingAd,
                          onUnlock: _unlockInterpretation,
                          dense: true,
                        ),
                      ),
                  ],
                  const SizedBox(height: Sp.section),
                  const Footnote(
                      '과거·현재·미래는 카드를 읽는 관점이에요. '
                      '문구는 카드의 정·역방향에 따른 공통 해석이며, 실제 미래를 예측하지 않아요.',
                      center: true),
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
  String get orientation => isReversed ? '역방향' : '정방향';
}

/// 카드 한 장. 탭하면 3D로 뒤집힌다.
class _CardTile extends StatelessWidget {
  const _CardTile({
    required this.drawn,
    required this.revealed,
    required this.onTap,
    required this.naturalHeight,
  });

  final _DrawnCard drawn;
  final bool revealed;
  final VoidCallback onTap;
  final bool naturalHeight;

  @override
  Widget build(BuildContext context) {
    final Widget face = MediaQuery.disableAnimationsOf(context)
        ? (revealed ? _CardFront(drawn: drawn) : const _CardBack())
        : TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: revealed ? 1 : 0),
            duration: const Duration(milliseconds: 520),
            curve: Curves.easeInOutCubic,
            builder: (context, value, _) {
              // 0.5를 넘어가면 앞면으로 교체 — 그래야 글자가 뒤집혀 보이지 않는다
              final showFront = value >= 0.5;
              return Transform(
                alignment: Alignment.center,
                transform: Matrix4.identity()
                  ..setEntry(3, 2, 0.0012) // 원근감
                  ..rotateY(value * 3.14159),
                child: showFront
                    ? Transform(
                        alignment: Alignment.center,
                        transform: Matrix4.identity()..rotateY(3.14159),
                        child: _CardFront(drawn: drawn),
                      )
                    : const _CardBack(),
              );
            },
          );
    return Semantics(
      container: true,
      excludeSemantics: true,
      button: !revealed,
      label: revealed
          ? '${drawn.position} 카드, ${drawn.card.name}, ${drawn.orientation}'
          : '${drawn.position} 카드, 공개 전',
      hint: revealed ? null : '눌러서 카드 공개',
      onTap: revealed ? null : onTap,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: revealed ? null : onTap,
          canRequestFocus: !revealed,
          excludeFromSemantics: true,
          borderRadius: BorderRadius.circular(Rad.inner),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              naturalHeight
                  ? ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 160),
                      child: face,
                    )
                  : AspectRatio(aspectRatio: 0.6, child: face),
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

class _CardBack extends StatelessWidget {
  const _CardBack();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(Rad.inner),
        gradient: const LinearGradient(
          colors: [Color(0xFF2A2C58), Color(0xFF1B1D3D)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(color: AppTheme.gold.withValues(alpha: 0.35)),
      ),
      child: const Center(
        child: Text('✦', style: TextStyle(color: AppTheme.gold, fontSize: 28)),
      ),
    );
  }
}

class _CardFront extends StatelessWidget {
  const _CardFront({required this.drawn});
  final _DrawnCard drawn;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final tone = drawn.isReversed ? AppTheme.tierCaution : AppTheme.gold;
    return Container(
      padding: const EdgeInsets.all(Sp.md),
      decoration: BoxDecoration(
        color: AppTheme.inkLift,
        borderRadius: BorderRadius.circular(Rad.inner),
        border: Border.all(color: AppTheme.gold.withValues(alpha: 0.55)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text('${drawn.card.number}', style: t.labelMedium),
          const SizedBox(height: Sp.sm),
          // 방향은 화살표로 알려준다.
          //
          // 카드 이름을 180도 돌려 찍으면 "역방향"의 느낌은 사는데 정작
          // 무슨 카드를 뽑았는지 읽을 수 없다. 그림 없이 글자만 있는 카드라서
          // 이름이 유일한 식별 수단이므로, 이름은 똑바로 두고 방향만 따로 표시한다.
          Icon(
            drawn.isReversed ? Icons.south_rounded : Icons.north_rounded,
            size: 16,
            color: tone,
          ),
          const SizedBox(height: Sp.xs),
          Text(
            drawn.card.name,
            textAlign: TextAlign.center,
            style: t.titleSmall?.copyWith(height: 1.3),
          ),
          const SizedBox(height: Sp.sm),
          Text(drawn.orientation, style: t.labelMedium?.copyWith(color: tone)),
        ],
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
    return AppCard(
      gradient: true,
      padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.xxl, Sp.lg, Sp.xl),
      child: Column(
        children: [
          Text('${date.year}년 ${date.month}월 ${date.day}일',
              style: t.labelMedium),
          const SizedBox(height: Sp.sm),
          Text('오늘의 타로 세 장', style: t.titleMedium),
          const SizedBox(height: Sp.xl),
          // 이름이 두 줄인 카드가 있어도 세 장의 높이를 맞춘다.
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < cards.length; i++) ...[
                  Expanded(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 140),
                      child: _CardFront(drawn: cards[i]),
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

class _Interpretation extends StatelessWidget {
  const _Interpretation({required this.drawn});
  final _DrawnCard drawn;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Eyebrow(drawn.position, color: AppTheme.goldSoft),
          const SizedBox(height: Sp.sm),
          Wrap(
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
          const SizedBox(height: Sp.md),
          Text(drawn.meaning, style: t.bodyLarge),
        ],
      ),
    );
  }
}
