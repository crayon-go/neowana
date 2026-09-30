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
    if (_showingAd || _unlocked) return;
    setState(() => _showingAd = true);
    // 시작 전 재고 없음만 fail-open. 광고 취소·동의 철회와 구분한다.
    final hadReadyAd = AdService.instance.isRewardedReady;
    try {
      final earned = await AdService.instance.showRewarded();
      if (!mounted || (hadReadyAd && !earned)) return;
      await Prefs.instance.unlock(Prefs.featureDetail, widget.fortune.date);
      if (!mounted) return;
      setState(() => _unlocked = true);
      if (!earned) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text(RewardGate.loadFailMessage)),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('해설 열기 상태를 저장하지 못했어요. 다시 시도해 주세요.')));
      }
    } finally {
      if (mounted) setState(() => _showingAd = false);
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
                            if (slot != d.timeline.last)
                              const SizedBox(height: Sp.lg),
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
                            style: t.titleSmall
                                ?.copyWith(fontSize: 17, height: 1.6),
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
              // 큰 글씨에서 시간대 이름이 길면 점수를 다음 줄로 넘긴다.
              Wrap(
                spacing: Sp.sm,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(slot.slot, style: t.titleSmall),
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
