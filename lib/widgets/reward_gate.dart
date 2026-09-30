import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../core/invite_pass.dart';
import '../core/prefs.dart';
import '../core/theme.dart';
import 'ui.dart';

/// 리워드 광고로 여는 잠금 — 상세 운세·타로 해석·궁합 해설·인연 해설이 전부 이것 하나를 쓴다.
///
/// 문구 원칙 세 가지. 전부 이탈을 줄이기 위한 것이다.
///
/// 1. **"광고"라고 분명히 쓴다.** 예전 문구는 "짧은 영상 하나"였는데, 무슨 영상인지
///    모르는 사용자는 누르지 않고 나간다. 광고라고 미리 알려주면 "그 정도야"
///    하고 본다 — 속았다는 느낌이 없어야 두 번째도 본다.
/// 2. 광고 길이는 제공되는 광고마다 다르므로 고정 시간을 약속하지 않는다.
/// 3. 해제 범위는 같은 기기·로그인 상태의 해당 기능이며, 오늘 자정까지다.
///
/// 광고 재고가 없을 때는 호출하는 쪽이 그냥 열어주고 [loadFailMessage]를 띄운다.
class RewardGate extends StatelessWidget {
  const RewardGate({
    super.key,
    required this.title,
    required this.benefits,
    required this.loading,
    required this.onUnlock,
    this.onLater,
    this.dense = false,
  });

  /// 얻는 것을 앞에 둔 제목. "상세 운세가 준비됐어요".
  final String title;

  /// 열리는 내용 2~3개. 칩으로 나열된다.
  final List<String> benefits;
  final bool loading;
  final VoidCallback onUnlock;

  /// 있으면 '다음에 볼게요' 버튼이 생긴다(화면 전체를 덮는 경우).
  final VoidCallback? onLater;

  /// 카드 안에 들어갈 때 여백을 줄인다.
  final bool dense;

  static const loadFailMessage = '지금은 광고를 불러올 수 없어 그대로 열어드렸어요';

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!dense) ...[
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: AppTheme.gold.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.lock_outline_rounded,
                color: AppTheme.gold, size: 28),
          ),
          const SizedBox(height: Sp.xl),
        ],
        Text(
          title,
          textAlign: TextAlign.center,
          style: dense ? t.titleSmall : t.titleLarge,
        ),
        const SizedBox(height: Sp.md),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: Sp.sm,
          runSpacing: Sp.sm,
          children: [
            for (final b in benefits) Pill(b, color: AppTheme.goldSoft)
          ],
        ),
        const SizedBox(height: Sp.lg),
        Text(
          '광고 한 편을 시청하면 이 기능의 해설이 열려요.\n'
          '이 기기에서 로그인 상태·계정을 유지하면 오늘 자정까지 다시 볼 수 있어요.\n'
          '광고 길이는 제공되는 광고마다 달라요.',
          textAlign: TextAlign.center,
          style: t.bodyMedium,
        ),
        const SizedBox(height: Sp.xxl),
        FilledButton.icon(
          onPressed: loading ? null : onUnlock,
          icon: loading
              ? const ButtonSpinner()
              : const Icon(Icons.play_circle_fill_rounded, size: 22),
          label: Text(loading ? '광고 확인 중' : '광고 보고 열기'),
        ),
        const SizedBox(height: Sp.md),
        Text(
          '광고 수익으로 앱을 무료로 운영하고 있어요',
          textAlign: TextAlign.center,
          style: t.labelSmall,
        ),
        const SizedBox(height: Sp.sm),
        // 광고가 망설여지는 바로 이 자리가 초대를 권하기 가장 좋은 때다.
        TextButton(
          onPressed: loading ? null : InvitePass.instance.requestInvite,
          child: Text(
            '💌 친구를 초대해 연결하면 '
            '${Prefs.passDaysPerLink}일 동안 광고 없이 열려요',
            textAlign: TextAlign.center,
            style: t.labelLarge?.copyWith(color: AppTheme.goldSoft),
          ),
        ),
        if (onLater != null) ...[
          const SizedBox(height: Sp.xs),
          TextButton(onPressed: onLater, child: const Text('다음에 볼게요')),
        ],
      ],
    );
  }
}

/// 내용 위에 흐린 막을 덮고 그 위에 [RewardGate]를 올린다.
///
/// 잠금 화면 설계의 핵심은 "안에 무엇이 있는지 보여주되 읽히지는 않게" 하는 것이다.
/// 내용을 완전히 감추면 무엇을 얻는지 몰라 광고를 안 보고,
/// 다 보여주면 광고를 볼 이유가 없다. 그래서 블러 처리된 미리보기를 쓴다.
class RewardOverlay extends StatelessWidget {
  const RewardOverlay({
    super.key,
    required this.child,
    required this.unlocked,
    required this.title,
    required this.benefits,
    required this.loading,
    required this.onUnlock,
    this.onLater,
    this.radius = 0,
    this.dense = false,
  });

  final Widget child;
  final bool unlocked;
  final String title;
  final List<String> benefits;
  final bool loading;
  final VoidCallback onUnlock;
  final VoidCallback? onLater;

  /// 카드 하나만 덮을 때 카드 모서리에 맞춘다. 화면 전체면 0.
  final double radius;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    if (unlocked) return child;
    return Stack(
      children: [
        ExcludeFocus(
            child: IgnorePointer(child: ExcludeSemantics(child: child))),
        Positioned.fill(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(radius),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
              child: Container(
                color: AppTheme.ink.withValues(alpha: 0.64),
                padding: const EdgeInsets.all(Sp.xxl),
                // Center 안에 두어야 스크롤 뷰가 내용 크기로 줄어들어
                // 게이트가 세로 가운데에 놓인다(아니면 위에 붙는다).
                child: Center(
                  child: SingleChildScrollView(
                    child: RewardGate(
                      title: title,
                      benefits: benefits,
                      loading: loading,
                      onUnlock: onUnlock,
                      onLater: onLater,
                      dense: dense,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
