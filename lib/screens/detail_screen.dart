import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../core/ad_service.dart';
import '../core/prefs.dart';
import '../core/theme.dart';
import '../data/fortune.dart';
import '../widgets/banner_ad_slot.dart';

/// 상세 운세. 리워드 광고로 잠금을 해제한다.
///
/// 잠금 화면 설계의 핵심은 "안에 무엇이 있는지 보여주되 읽히지는 않게" 하는 것이다.
/// 내용을 완전히 감추면 무엇을 얻는지 몰라 광고를 안 보고,
/// 다 보여주면 광고를 볼 이유가 없다. 그래서 블러 처리된 미리보기를 쓴다.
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
          const SnackBar(content: Text('지금은 영상을 불러올 수 없어 그대로 열어드렸어요')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.fortune.detail;
    final t = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('상세 운세'),
        leading: const BackButton(color: AppTheme.textDim),
      ),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Expanded(
              child: Stack(
                children: [
                  ListView(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                    physics: _unlocked
                        ? null
                        : const NeverScrollableScrollPhysics(), // 잠긴 동안 스크롤 차단
                    children: [
                      _Section(
                        title: '심층 해설',
                        child: Text(d.deepDive, style: t.bodyLarge),
                      ),
                      const SizedBox(height: 20),
                      _Section(
                        title: '시간대별 흐름',
                        child: Column(
                          children: [
                            for (final slot in d.timeline) ...[
                              _TimelineRow(slot: slot),
                              if (slot != d.timeline.last) const SizedBox(height: 14),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      _Section(
                        title: '오늘 피해야 할 것',
                        child: Row(
                          children: [
                            const Text('⚠️', style: TextStyle(fontSize: 15)),
                            const SizedBox(width: 8),
                            Expanded(child: Text(d.caution, style: t.bodyLarge)),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(22),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(20),
                          gradient: const LinearGradient(
                            colors: [Color(0xFF2E2A5C), Color(0xFF3E3468)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              '오늘의 조언',
                              style: TextStyle(
                                color: AppTheme.gold,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 1,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              d.advice,
                              style: const TextStyle(
                                color: AppTheme.text,
                                fontSize: 17,
                                height: 1.6,
                                fontWeight: FontWeight.w600,
                                letterSpacing: -0.3,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),

                  if (!_unlocked) _LockOverlay(onUnlock: _unlock, loading: _showingAd),
                ],
              ),
            ),
            if (_unlocked) const BannerAdSlot(),
          ],
        ),
      ),
    );
  }
}

/// 내용 위에 덮는 잠금 레이어.
class _LockOverlay extends StatelessWidget {
  const _LockOverlay({required this.onUnlock, required this.loading});

  final VoidCallback onUnlock;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: ClipRect(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 9, sigmaY: 9),
          child: Container(
            color: AppTheme.ink.withValues(alpha: 0.62),
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 62,
                  height: 62,
                  decoration: BoxDecoration(
                    color: AppTheme.gold.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.lock_outline_rounded,
                      color: AppTheme.gold, size: 27),
                ),
                const SizedBox(height: 22),
                Text(
                  '상세 운세가 준비되었어요',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 10),
                const Text(
                  '심층 해설 · 시간대별 흐름 · 오늘의 조언\n짧은 영상 하나를 보시면 오늘 하루 내내 열려 있습니다.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppTheme.textDim, fontSize: 14, height: 1.65),
                ),
                const SizedBox(height: 28),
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
                    label: Text(loading ? '불러오는 중...' : '영상 보고 전체 열기'),
                  ),
                ),
                const SizedBox(height: 12),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text(
                    '다음에 볼게요',
                    style: TextStyle(color: AppTheme.textDim, fontSize: 13.5),
                  ),
                ),
              ],
            ),
          ),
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
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppTheme.inkSoft,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: AppTheme.goldSoft,
              fontSize: 13,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.4,
            ),
          ),
          const SizedBox(height: 14),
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
    final color = AppTheme.tierColor(slot.score);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          margin: const EdgeInsets.only(top: 5),
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    slot.slot,
                    style: const TextStyle(
                      color: AppTheme.text,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${slot.score}점',
                    style: TextStyle(
                      color: color,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                slot.text,
                style: const TextStyle(
                  color: AppTheme.textDim,
                  fontSize: 13,
                  height: 1.55,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
