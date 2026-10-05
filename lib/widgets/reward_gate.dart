import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../core/invite_pass.dart';
import '../core/lang.dart';
import '../core/prefs.dart';
import '../core/theme.dart';
import 'celebration.dart';
import 'inyeon_sky.dart' show InyeonMotion;
import 'mascot.dart';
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
    this.previews = const [],
    this.onLater,
    this.dense = false,
  });

  /// 얻는 것을 앞에 둔 제목. "상세 운세가 준비됐어요".
  final String title;

  /// 열리는 내용 2~3개. 칩으로 나열된다. [previews]가 있으면 그 밖의 것만 쓴다.
  final List<String> benefits;

  /// 안에 실제로 있는 섹션. 제목은 그대로, 첫 줄은 흐리게 보인다.
  final List<GatePreview> previews;
  final bool loading;
  final VoidCallback onUnlock;

  /// 있으면 '다음에 볼게요' 버튼이 생긴다(화면 전체를 덮는 경우).
  final VoidCallback? onLater;

  /// 카드 안에 들어갈 때 여백을 줄인다.
  final bool dense;

  /// 한국어 원문. 다른 화면의 `const SnackBar`·테스트가 쓰던 이름이라 남겨 둔다.
  /// 화면에 띄울 때는 지금 언어로 바꾼 [loadFailText]를 쓴다.
  static const loadFailMessage = '지금은 광고를 불러올 수 없어 그대로 열어드렸어요';

  /// [loadFailMessage]를 지금 언어로.
  static String get loadFailText => tr('지금은 광고를 불러올 수 없어 그대로 열어드렸어요');

  /// 광고 안내. 줄은 띄어쓰기에서만 바뀐다("자정까/지"처럼 끊기지 않게).
  static String get adNote => tr('광고 한 편을 시청하면 이 기능의 해설이 열려요.\n'
      '이 기기에서 로그인 상태·계정을 유지하면 오늘 자정까지 다시 볼 수 있어요.\n'
      '광고 길이는 제공되는 광고마다 달라요.');

  static String get inviteLabel => tr('💌 친구를 초대해 연결하면 '
      '{days}일 동안 광고 없이 열려요', {'days': Prefs.passDaysPerLink});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // 잠금 안내는 초롱이 맡는다. 쉿 — 안에 무엇이 있는지 귀띔만 한다.
        // 광고를 불러오는 동안에는 기다리는 포즈로 바뀐다.
        MascotImage(
          loading ? MascotPose.chorongWait : MascotPose.chorongShh,
          height: dense ? 88 : 112,
          idle: true,
        ),
        const SizedBox(height: Sp.md),
        Text(
          title,
          textAlign: TextAlign.center,
          style: dense ? t.titleSmall : t.titleLarge,
        ),
        if (previews.isNotEmpty) ...[
          const SizedBox(height: Sp.lg),
          _PreviewList(previews: previews),
        ],
        if (benefits.isNotEmpty) ...[
          const SizedBox(height: Sp.md),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: Sp.sm,
            runSpacing: Sp.sm,
            children: [
              for (final b in benefits) Pill(b, color: AppTheme.goldSoft)
            ],
          ),
        ],
        const SizedBox(height: Sp.lg),
        Text(
          keepWords(adNote),
          semanticsLabel: adNote,
          textAlign: TextAlign.center,
          style: t.bodyMedium,
        ),
        const SizedBox(height: Sp.xxl),
        FilledButton.icon(
          onPressed: loading ? null : onUnlock,
          icon: loading
              ? const ButtonSpinner()
              : const Icon(Icons.play_circle_fill_rounded, size: 22),
          label: Text(loading ? tr('광고 확인 중') : tr('광고 보고 열기')),
        ),
        const SizedBox(height: Sp.md),
        Text(
          tr('광고 수익으로 앱을 무료로 운영하고 있어요'),
          textAlign: TextAlign.center,
          style: t.labelSmall,
        ),
        const SizedBox(height: Sp.sm),
        // 광고가 망설여지는 바로 이 자리가 초대를 권하기 가장 좋은 때다.
        TextButton(
          onPressed: loading ? null : InvitePass.instance.requestInvite,
          child: Text(
            keepWords(inviteLabel),
            semanticsLabel: inviteLabel,
            textAlign: TextAlign.center,
            style: t.labelLarge?.copyWith(color: AppTheme.goldSoft),
          ),
        ),
        if (onLater != null) ...[
          const SizedBox(height: Sp.xs),
          TextButton(onPressed: onLater, child: Text(tr('다음에 볼게요'))),
        ],
      ],
    );
  }
}

/// 잠금 안의 섹션 하나. "오늘 이런 순간이 오면" + 그 섹션의 첫 줄.
class GatePreview {
  const GatePreview(this.title, this.line);

  final String title;
  final String line;
}

/// 섹션 제목은 읽히고 첫 줄은 흐려서 읽히지 않는 목록.
/// "무엇이 있는지는 알되 내용은 모르게" — 막 뒤의 흐린 화면보다 한 걸음 더 구체적이다.
class _PreviewList extends StatelessWidget {
  const _PreviewList({required this.previews});

  final List<GatePreview> previews;

  /// 글자 모양은 남고 낱말은 안 읽히는 정도.
  static const blur = 3.2;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: Sp.lg, vertical: Sp.md),
      decoration: BoxDecoration(
        color: AppTheme.inkSoft,
        borderRadius: BorderRadius.circular(Rad.inner),
        border: Border.all(color: AppTheme.accentBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(tr('쉿, 제목만 살짝 보여 드릴게요'),
              style: t.labelMedium?.copyWith(color: AppTheme.gold)),
          for (final p in previews) ...[
            const SizedBox(height: Sp.md),
            Row(
              children: [
                const Icon(Icons.lock_outline_rounded,
                    size: 14, color: AppTheme.goldSoft),
                const SizedBox(width: Sp.xs),
                Expanded(child: Text(p.title, style: t.titleSmall)),
              ],
            ),
            const SizedBox(height: Sp.xs),
            ExcludeSemantics(
              child: ImageFiltered(
                imageFilter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
                child: Text(
                  p.line,
                  maxLines: 1,
                  overflow: TextOverflow.clip,
                  softWrap: false,
                  style: t.bodySmall?.copyWith(color: AppTheme.textDim),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// 내용 위에 흐린 막을 덮고 그 위에 [RewardGate]를 올린다.
///
/// 잠금 화면 설계의 핵심은 "안에 무엇이 있는지 보여주되 읽히지는 않게" 하는 것이다.
/// 내용을 완전히 감추면 무엇을 얻는지 몰라 광고를 안 보고,
/// 다 보여주면 광고를 볼 이유가 없다. 그래서 블러 처리된 미리보기를 쓴다.
class RewardOverlay extends StatefulWidget {
  const RewardOverlay({
    super.key,
    required this.child,
    required this.unlocked,
    required this.title,
    required this.benefits,
    required this.loading,
    required this.onUnlock,
    this.previews = const [],
    this.onLater,
    this.radius = 0,
    this.dense = false,
  });

  final Widget child;
  final bool unlocked;
  final String title;
  final List<String> benefits;
  final List<GatePreview> previews;
  final bool loading;
  final VoidCallback onUnlock;
  final VoidCallback? onLater;

  /// 카드 하나만 덮을 때 카드 모서리에 맞춘다. 화면 전체면 0.
  final double radius;
  final bool dense;

  @override
  State<RewardOverlay> createState() => _RewardOverlayState();
}

class _RewardOverlayState extends State<RewardOverlay>
    with SingleTickerProviderStateMixin {
  /// 광고를 보고 나면 초롱이 열쇠를 들어 보이고 막이 걷힌다.
  late final AnimationController _open = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );

  /// 한 번이라도 잠겨 있었다면 위젯 구조를 끝까지 유지한다 — 열린 뒤에 감싸던 것을
  /// 걷어내면 안쪽 화면의 상태가 새로 만들어진다.
  late bool _lockedOnce = !widget.unlocked;

  @override
  void initState() {
    super.initState();
    _open.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) setState(() {});
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 열리는 순간 초롱이 바로 움직이게, 잠겨 있을 때 시트를 읽어 둔다.
    if (!widget.unlocked) MascotMotion.chorongKey.precache(context);
  }

  @override
  void didUpdateWidget(RewardOverlay old) {
    super.didUpdateWidget(old);
    if (!widget.unlocked) _lockedOnce = true;
    if (!old.unlocked && widget.unlocked && InyeonMotion.enabledOf(context)) {
      _open.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _open.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_lockedOnce) return widget.child;
    final locked = !widget.unlocked;
    final opening = widget.unlocked && _open.isAnimating;
    // passthrough: 잠근 적이 없을 때(child만 돌려줄 때)와 같은 제약을 준다.
    // 기본값(loose)이면 폭을 채우는 줄이 없는 내용이 줄어 왼쪽에 붙는다.
    return Stack(
      fit: StackFit.passthrough,
      children: [
        ExcludeFocus(
          excluding: locked,
          child: IgnorePointer(
            ignoring: locked,
            child: ExcludeSemantics(excluding: locked, child: widget.child),
          ),
        ),
        if (locked || opening)
          Positioned.fill(
            child: opening
                ? _OpeningVeil(progress: _open, radius: widget.radius)
                : _veil(),
          ),
      ],
    );
  }

  Widget _veil() => ClipRRect(
    borderRadius: BorderRadius.circular(widget.radius),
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
              title: widget.title,
              benefits: widget.benefits,
              previews: widget.previews,
              loading: widget.loading,
              onUnlock: widget.onUnlock,
              onLater: widget.onLater,
              dense: widget.dense,
            ),
          ),
        ),
      ),
    ),
  );
}

/// 광고를 보고 열린 순간의 막. 초롱이 열쇠를 들어 보이며 금빛 가루가 터지고 막이 걷힌다.
class _OpeningVeil extends StatelessWidget {
  const _OpeningVeil({required this.progress, required this.radius});

  final Animation<double> progress;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: progress,
      builder: (context, _) {
        // 앞 62%는 초롱이 열쇠를 들어 보이는 시간, 뒤 38%는 막이 걷히는 시간.
        final fade = 1 - Curves.easeIn.transform(
          ((progress.value - 0.62) / 0.38).clamp(0.0, 1.0),
        );
        return IgnorePointer(
          child: Opacity(
            opacity: fade,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(radius),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                child: Container(
                  color: AppTheme.ink.withValues(alpha: 0.64),
                  // 덮인 곳이 작아도(카드 한 장) 넘치지 않게 줄여서 넣는다.
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: _OpenedChorong(progress: progress),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// 열린 순간의 초롱. 톡 튀어나오며 열쇠를 들어 보이고, 주위로 금빛 가루가 터진다.
class _OpenedChorong extends StatelessWidget {
  const _OpenedChorong({required this.progress});

  final Animation<double> progress;

  @override
  Widget build(BuildContext context) {
    // 앞 20% 동안 작게 시작해 살짝 넘치게 커졌다가 제자리로.
    final pop = Curves.easeOutBack
        .transform((progress.value / 0.2).clamp(0.0, 1.0));
    return CelebrationBurst(
      strength: 0.6,
      origin: Alignment.center,
      delay: const Duration(milliseconds: 120),
      child: Transform.scale(
        scale: 0.72 + 0.28 * pop,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const MascotImage(MascotPose.chorongKey,
                height: 128,
                motion: MascotMotion.chorongKey,
                motionDelay: Duration.zero),
            const SizedBox(height: Sp.md),
            Text(tr('열렸어요'),
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(color: AppTheme.gold)),
          ],
        ),
      ),
    );
  }
}
