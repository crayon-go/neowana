import 'package:flutter/material.dart';

import '../core/ad_service.dart';
import '../core/prefs.dart';
import '../core/theme.dart';
import '../data/fortune.dart';
import '../widgets/banner_ad_slot.dart';
import '../widgets/reward_gate.dart';
import '../widgets/ui.dart';

/// 상세 운세. 리워드 광고로 잠금을 해제한다.
///
/// 잠긴 동안 내용은 흐리게 비쳐 보인다([RewardOverlay]) — 무엇을 얻는지는
/// 보이되 읽히지는 않게. 광고 게이트 문구 원칙은 [RewardGate]에 있다.
class DetailScreen extends StatefulWidget {
  const DetailScreen({super.key, required this.fortune});

  final DailyFortune fortune;

  @override
  State<DetailScreen> createState() => _DetailScreenState();
}

class _DetailScreenState extends State<DetailScreen> {
  late bool _unlocked =
      Prefs.instance.isUnlocked(Prefs.featureDetail, widget.fortune.date);
  bool _showingAd = false;

  Future<void> _unlock() async {
    setState(() => _showingAd = true);

    final earned = await AdService.instance.showRewarded();

    if (!mounted) return;
    setState(() => _showingAd = false);

    if (earned) {
      await Prefs.instance.unlock(Prefs.featureDetail, widget.fortune.date);
      if (mounted) setState(() => _unlocked = true);
      return;
    }

    // 광고 재고가 없을 때가 실제로 자주 있다 (특히 신규 앱, 새벽 시간).
    // 이때 사용자를 막아버리면 "고장난 앱"으로 인식되어 이탈한다.
    // 수익보다 신뢰가 중요한 케이스라 그냥 열어준다.
    if (!AdService.instance.isRewardedReady) {
      await Prefs.instance.unlock(Prefs.featureDetail, widget.fortune.date);
      if (mounted) {
        setState(() => _unlocked = true);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text(RewardGate.loadFailMessage)),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.fortune.detail;
    final t = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('상세 운세')),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Expanded(
              child: RewardOverlay(
                unlocked: _unlocked,
                title: '상세 운세가 준비됐어요',
                benefits: const ['심층 해설', '시간대별 흐름', '오늘의 조언'],
                loading: _showingAd,
                onUnlock: _unlock,
                onLater: () => Navigator.pop(context),
                child: ListView(
                  padding: Sp.pageInsets,
                  physics: _unlocked
                      ? null
                      : const NeverScrollableScrollPhysics(), // 잠긴 동안 스크롤 차단
                  children: [
                    _Section(
                      title: '심층 해설',
                      child: Text(d.deepDive, style: t.bodyLarge),
                    ),
                    const SizedBox(height: Sp.md),
                    _Section(
                      title: '시간대별 흐름',
                      child: Column(
                        children: [
                          for (final slot in d.timeline) ...[
                            _TimelineRow(slot: slot),
                            if (slot != d.timeline.last) const SizedBox(height: Sp.lg),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: Sp.md),
                    _Section(
                      title: '오늘 피해야 할 것',
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('⚠️', style: TextStyle(fontSize: 16)),
                          const SizedBox(width: Sp.sm),
                          Expanded(child: Text(d.caution, style: t.bodyLarge)),
                        ],
                      ),
                    ),
                    const SizedBox(height: Sp.md),
                    AppCard(
                      gradient: true,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Eyebrow('오늘의 조언'),
                          const SizedBox(height: Sp.md),
                          Text(
                            d.advice,
                            style: t.titleSmall?.copyWith(fontSize: 17, height: 1.6),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (_unlocked) const BannerAdSlot(),
          ],
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Eyebrow(title, color: AppTheme.goldSoft),
          const SizedBox(height: Sp.lg),
          child,
        ],
      ),
    );
  }
}

class _TimelineRow extends StatelessWidget {
  const _TimelineRow({required this.slot});
  final TimeSlotFortune slot;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final color = AppTheme.tierColor(slot.score);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          margin: const EdgeInsets.only(top: 7),
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: Sp.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(slot.slot, style: t.titleSmall),
                  const SizedBox(width: Sp.sm),
                  Text(
                    '${slot.score}점',
                    style: t.labelMedium?.copyWith(color: color),
                  ),
                ],
              ),
              const SizedBox(height: Sp.xs),
              Text(slot.text, style: t.bodyMedium),
            ],
          ),
        ),
      ],
    );
  }
}
