import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../core/invite_pass.dart';
import '../core/prefs.dart';
import '../core/theme.dart';
import 'celebration.dart';
import 'inyeon_sky.dart' show InyeonMotion;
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
          const LockBadge(),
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
class RewardOverlay extends StatefulWidget {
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
  State<RewardOverlay> createState() => _RewardOverlayState();
}

class _RewardOverlayState extends State<RewardOverlay>
    with SingleTickerProviderStateMixin {
  /// 광고를 보고 나면 자물쇠가 열리고 막이 걷힌다.
  late final AnimationController _open = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1250),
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

/// 광고를 보고 열린 순간의 막. 자물쇠가 열리며 금빛 가루가 터지고 막이 걷힌다.
class _OpeningVeil extends StatelessWidget {
  const _OpeningVeil({required this.progress, required this.radius});

  final Animation<double> progress;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: progress,
      builder: (context, _) {
        // 앞 55%는 자물쇠가 열리는 시간, 뒤 45%는 막이 걷히는 시간.
        final fade = 1 - Curves.easeIn.transform(
          ((progress.value - 0.55) / 0.45).clamp(0.0, 1.0),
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
                  child: const Center(child: LockBadge(open: true, size: 72)),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// 잠금 자물쇠. 잠겨 있을 때는 가끔 흔들리고 후광이 숨을 쉬고,
/// [open]이 되면 통통 튀며 열리고 금빛 가루가 터진다. 움직임이 꺼져 있으면 가만히 있다.
class LockBadge extends StatefulWidget {
  const LockBadge({super.key, this.open = false, this.size = 64});

  final bool open;
  final double size;

  @override
  State<LockBadge> createState() => _LockBadgeState();
}

class _LockBadgeState extends State<LockBadge>
    with TickerProviderStateMixin {
  late final AnimationController _idle = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 4),
  );
  late final AnimationController _pop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 650),
  );
  bool _motion = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final on = InyeonMotion.enabledOf(context);
    if (on == _motion && (_idle.isAnimating || !on)) return;
    _motion = on;
    if (on && !widget.open) {
      _idle.repeat();
    } else {
      _idle.stop();
    }
    if (on && widget.open && _pop.value == 0) _pop.forward();
  }

  @override
  void didUpdateWidget(LockBadge old) {
    super.didUpdateWidget(old);
    if (widget.open && !old.open) {
      _idle.stop();
      if (_motion) _pop.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _idle.dispose();
    _pop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.size;
    final badge = ExcludeSemantics(
      child: AnimatedBuilder(
        animation: Listenable.merge([_idle, _pop]),
        builder: (context, _) {
          final t = _idle.value;
          // 4초 중 앞 20%에서 종을 치듯 두 번 흔들린다.
          final shake = t < 0.2
              ? math.sin(t / 0.2 * 4 * math.pi) * (1 - t / 0.2) * 0.16
              : 0.0;
          final breath = 0.5 + 0.5 * math.sin(2 * math.pi * t);
          final pop = widget.open && _motion
              ? 1 + 0.28 * math.sin(math.pi * Curves.easeOut.transform(_pop.value))
              : 1.0;
          final glow = widget.open ? 0.3 : 0.08 + 0.1 * breath;
          return SizedBox.square(
            dimension: size,
            child: Stack(
              alignment: Alignment.center,
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: size * 1.9,
                  height: size * 1.9,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        AppTheme.gold.withValues(alpha: glow),
                        AppTheme.gold.withValues(alpha: 0),
                      ],
                    ),
                  ),
                ),
                Transform.scale(
                  scale: pop,
                  child: Transform.rotate(
                    angle: shake,
                    alignment: Alignment.topCenter,
                    child: Container(
                      width: size,
                      height: size,
                      decoration: BoxDecoration(
                        color: AppTheme.gold.withValues(alpha: 0.14),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        widget.open
                            ? Icons.lock_open_rounded
                            : Icons.lock_outline_rounded,
                        color: AppTheme.gold,
                        size: size * 0.44,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
    if (!widget.open) return badge;
    return CelebrationBurst(
      strength: 0.6,
      origin: Alignment.center,
      delay: const Duration(milliseconds: 120),
      child: badge,
    );
  }
}
