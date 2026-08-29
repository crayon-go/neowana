import 'package:flutter/material.dart';

import '../core/ad_service.dart';
import '../core/prefs.dart';
import '../core/seed.dart';
import '../core/theme.dart';
import '../core/today.dart';
import '../data/content/tarot_deck.dart';
import '../data/profile.dart';
import '../widgets/banner_ad_slot.dart';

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
  final _revealed = <int>{};

  late final DateTime _today = Today.instance.date;
  late final List<_DrawnCard> _cards = _draw();
  late bool _interpretUnlocked =
      Prefs.instance.isUnlocked(Prefs.featureTarot, _today);
  bool _loadingAd = false;

  /// 오늘의 카드는 시드로 정해진다 — 다시 들어와도 같은 카드가 나온다.
  List<_DrawnCard> _draw() {
    final rng = Seed.rng(
      birth: widget.profile.birth,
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
      await Prefs.instance.markTarotDrawn(_today);
    }
  }

  Future<void> _unlockInterpretation() async {
    setState(() => _loadingAd = true);
    final earned = await AdService.instance.showRewarded();
    if (!mounted) return;
    setState(() => _loadingAd = false);

    if (earned || !AdService.instance.isRewardedReady) {
      await Prefs.instance.unlock(Prefs.featureTarot, _today);
      if (mounted) setState(() => _interpretUnlocked = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final allRevealed = _revealed.length == 3;

    return Scaffold(
      appBar: AppBar(
        title: const Text('오늘의 타로'),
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
                  Text(
                    allRevealed ? '오늘의 세 장' : '카드를 눌러 뒤집어보세요',
                    textAlign: TextAlign.center,
                    style: t.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    allRevealed
                        ? '오늘 뽑은 카드는 자정까지 유지됩니다'
                        : '마음을 정하고 순서대로 세 장을 뒤집으세요',
                    textAlign: TextAlign.center,
                    style: t.bodyMedium,
                  ),
                  const SizedBox(height: 28),

                  Row(
                    children: [
                      for (var i = 0; i < 3; i++) ...[
                        Expanded(
                          child: _CardTile(
                            drawn: _cards[i],
                            revealed: _revealed.contains(i),
                            onTap: () => _reveal(i),
                          ),
                        ),
                        if (i < 2) const SizedBox(width: 10),
                      ],
                    ],
                  ),

                  if (allRevealed) ...[
                    const SizedBox(height: 30),
                    if (_interpretUnlocked)
                      for (var i = 0; i < 3; i++) ...[
                        _Interpretation(drawn: _cards[i]),
                        const SizedBox(height: 12),
                      ]
                    else
                      _InterpretLock(
                        loading: _loadingAd,
                        onUnlock: _unlockInterpretation,
                      ),
                  ],

                  const SizedBox(height: 24),
                  Text(
                    '본 서비스는 엔터테인먼트 목적으로 제공됩니다.',
                    textAlign: TextAlign.center,
                    style: t.labelSmall,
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
  String get orientation => isReversed ? '역방향' : '정방향';
}

/// 카드 한 장. 탭하면 3D로 뒤집힌다.
class _CardTile extends StatelessWidget {
  const _CardTile({
    required this.drawn,
    required this.revealed,
    required this.onTap,
  });

  final _DrawnCard drawn;
  final bool revealed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AspectRatio(
        aspectRatio: 0.6,
        // 카드가 뒤집히는 연출은 이 화면의 유일한 재미 요소다.
        // 즉시 결과를 보여주면 "그래서?"로 끝난다.
        child: TweenAnimationBuilder<double>(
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
        borderRadius: BorderRadius.circular(14),
        gradient: const LinearGradient(
          colors: [Color(0xFF2A2C58), Color(0xFF1B1D3D)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(color: AppTheme.gold.withValues(alpha: 0.35)),
      ),
      child: const Center(
        child: Text('✦', style: TextStyle(color: AppTheme.gold, fontSize: 26)),
      ),
    );
  }
}

class _CardFront extends StatelessWidget {
  const _CardFront({required this.drawn});
  final _DrawnCard drawn;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppTheme.inkLift,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.gold.withValues(alpha: 0.55)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            '${drawn.card.number}',
            style: const TextStyle(color: AppTheme.textDim, fontSize: 11),
          ),
          const SizedBox(height: 6),
          // 방향은 화살표로 알려준다.
          //
          // 카드 이름을 180도 돌려 찍으면 "역방향"의 느낌은 사는데 정작
          // 무슨 카드를 뽑았는지 읽을 수 없다. 그림 없이 글자만 있는 카드라서
          // 이름이 유일한 식별 수단이므로, 이름은 똑바로 두고 방향만 따로 표시한다.
          Icon(
            drawn.isReversed ? Icons.south_rounded : Icons.north_rounded,
            size: 15,
            color: drawn.isReversed ? AppTheme.tierCaution : AppTheme.gold,
          ),
          const SizedBox(height: 4),
          Text(
            drawn.card.name,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppTheme.text,
              fontSize: 14,
              fontWeight: FontWeight.w700,
              height: 1.3,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            drawn.orientation,
            style: TextStyle(
              color: drawn.isReversed ? AppTheme.tierCaution : AppTheme.gold,
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
            ),
          ),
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
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppTheme.inkSoft,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            drawn.position,
            style: const TextStyle(
              color: AppTheme.goldSoft,
              fontSize: 12,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.3,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Text(
                drawn.card.name,
                style: const TextStyle(
                  color: AppTheme.text,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: AppTheme.inkLift,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '${drawn.orientation} · ${drawn.card.keyword}',
                  style: const TextStyle(color: AppTheme.textDim, fontSize: 11),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            drawn.meaning,
            style: const TextStyle(color: AppTheme.text, fontSize: 14, height: 1.65),
          ),
        ],
      ),
    );
  }
}

class _InterpretLock extends StatelessWidget {
  const _InterpretLock({required this.loading, required this.onUnlock});

  final bool loading;
  final VoidCallback onUnlock;

  @override
  Widget build(BuildContext context) {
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
        border: Border.all(color: AppTheme.gold.withValues(alpha: 0.28)),
      ),
      child: Column(
        children: [
          const Text(
            '세 장의 해석이 준비되었어요',
            style: TextStyle(
              color: AppTheme.text,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            '과거 · 현재 · 미래 카드의 의미를\n짧은 영상 하나로 모두 확인하세요',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppTheme.textDim, fontSize: 13.5, height: 1.6),
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: loading ? null : onUnlock,
              icon: loading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppTheme.ink,
                      ),
                    )
                  : const Icon(Icons.play_circle_fill_rounded, size: 21),
              label: Text(loading ? '불러오는 중...' : '영상 보고 해석 보기'),
            ),
          ),
        ],
      ),
    );
  }
}
