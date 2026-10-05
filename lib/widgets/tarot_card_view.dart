import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/lang.dart';
import '../core/seed.dart';
import '../core/theme.dart';
import 'inyeon_sky.dart' show InyeonMotion;

/// 타로 메이저 아르카나 그림. 힉스필드로 만든 22장과 카드 뒷면이고, 번호(0~21)가
/// 파일 이름이다.
class TarotArt {
  TarotArt._();

  /// 그림을 깔지 말지. 테스트에서는 그림 디코딩이 가짜 시계를 못 넘으므로
  /// `test/flutter_test_config.dart`에서 끈다. 꺼져 있어도 카드 이름은 그대로 보인다.
  static bool enabled = true;

  static String assetOf(int number) =>
      'assets/tarot/${number.toString().padLeft(2, '0')}.webp';

  static const back = 'assets/tarot/back.webp';

  /// 카드 그림의 가로:세로.
  static const aspect = 2 / 3;
}

Widget _art(String asset, {bool upsideDown = false, Widget? fallback}) {
  final image = Image.asset(
    asset,
    fit: BoxFit.cover,
    gaplessPlayback: true,
    excludeFromSemantics: true,
    errorBuilder: (_, _, _) => fallback ?? const SizedBox.shrink(),
  );
  return upsideDown ? Transform.rotate(angle: math.pi, child: image) : image;
}

/// 카드 앞면. 그림 위에 이름과 방향을 얹는다. 역방향은 **그림만** 거꾸로 뒤집고
/// 이름은 똑바로 둔다 — 무슨 카드인지 읽을 수 있어야 해서다.
class TarotFace extends StatelessWidget {
  const TarotFace({
    super.key,
    required this.number,
    required this.name,
    required this.isReversed,
    required this.orientation,
    this.compact = false,
    this.large = false,
  });

  final int number;
  final String name;
  final bool isReversed;

  /// '정방향' 또는 '역방향'.
  final String orientation;

  /// 공유 카드처럼 작게 쓸 때.
  final bool compact;

  /// 크게 보기 화면처럼 크게 쓸 때.
  final bool large;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final tone = isReversed ? AppTheme.tierCaution : AppTheme.gold;
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.15,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(Rad.inner),
        child: Stack(
          fit: StackFit.expand,
          children: [
            DecoratedBox(
              decoration: const BoxDecoration(color: AppTheme.inkLift),
              child: TarotArt.enabled
                  ? _art(TarotArt.assetOf(number), upsideDown: isReversed)
                  : Center(
                      child: Text(
                        '$number',
                        style: t.displaySmall?.copyWith(
                          color: AppTheme.gold.withValues(alpha: 0.35),
                        ),
                      ),
                    ),
            ),
            Align(
              alignment: Alignment.bottomCenter,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.transparent,
                      AppTheme.ink.withValues(alpha: 0.86),
                    ],
                  ),
                ),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    Sp.xs,
                    compact ? Sp.lg : Sp.xxl,
                    Sp.xs,
                    compact ? Sp.sm : Sp.md,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style:
                            (compact
                                    ? t.labelLarge
                                    : large
                                    ? t.titleLarge
                                    : t.titleSmall)
                                ?.copyWith(height: 1.25, color: AppTheme.text),
                      ),
                      SizedBox(height: compact ? 2 : Sp.xs),
                      Text(
                        orientation,
                        style: (large ? t.labelLarge : t.labelSmall)?.copyWith(
                          color: tone,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(Rad.inner),
                border: Border.all(color: tone.withValues(alpha: 0.55)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 카드 뒷면.
class TarotBack extends StatelessWidget {
  const TarotBack({super.key});

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(Rad.inner),
      child: Stack(
        fit: StackFit.expand,
        children: [
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [Color(0xFF2A2C58), Color(0xFF1B1D3D)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: Center(
              child: Text(
                '✦',
                style: TextStyle(color: AppTheme.gold, fontSize: 28),
              ),
            ),
          ),
          if (TarotArt.enabled) _art(TarotArt.back),
          DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(Rad.inner),
              border: Border.all(color: AppTheme.gold.withValues(alpha: 0.35)),
            ),
          ),
        ],
      ),
    );
  }
}

/// 카드를 뒤집는 연출을 가진 카드 한 장.
///
/// - 처음 깔릴 때: 아래에서 부채꼴로 하나씩 올라온다.
/// - 뒤집기 전: 살짝 떠다니며 가끔 빛이 지나간다.
/// - 뒤집을 때: 떠오르며 3D로 돌아 열리고, 열리는 순간 금가루가 흩어지고 빛이 쓸고 간다.
/// - 뒤집은 뒤: 손가락을 대면 카드가 기울고 그쪽으로 빛이 따라온다.
///
/// 손가락 추적은 [Listener]로 받아서 스크롤 제스처를 막지 않는다. 움직임이 꺼져
/// 있으면(접근성·테스트) 연출 없이 바로 결과 상태를 보여 준다.
class TarotFlipCard extends StatefulWidget {
  const TarotFlipCard({
    super.key,
    required this.revealed,
    required this.front,
    required this.back,
    this.index = 0,
  });

  final bool revealed;
  final Widget front;
  final Widget back;

  /// 왼쪽부터 0. 깔리는 순서와 떠다니는 박자를 다르게 한다.
  final int index;

  @override
  State<TarotFlipCard> createState() => _TarotFlipCardState();
}

class _TarotFlipCardState extends State<TarotFlipCard>
    with TickerProviderStateMixin {
  late final _deal = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  );
  late final _flip = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 720),
  )..value = widget.revealed ? 1 : 0;
  late final _burst = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  );
  late final _idle = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 6),
  );
  late final _settle = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );

  bool _initialized = false;
  bool _motion = false;
  bool _burstStarted = false;
  Offset _tilt = Offset.zero;
  Offset _tiltFrom = Offset.zero;
  bool _touching = false;

  @override
  void initState() {
    super.initState();
    _flip.addListener(() {
      if (!_burstStarted && _flip.value >= 0.5 && widget.revealed) {
        _burstStarted = true;
        _burst.forward(from: 0);
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final on = InyeonMotion.enabledOf(context);
    if (_initialized && on == _motion) return;
    _initialized = true;
    _motion = on;
    if (on) {
      if (_deal.value < 1) _deal.forward();
      if (!widget.revealed) _idle.repeat();
    } else {
      _deal.value = 1;
      _idle.stop();
    }
  }

  @override
  void didUpdateWidget(TarotFlipCard old) {
    super.didUpdateWidget(old);
    if (widget.revealed == old.revealed) return;
    if (widget.revealed) {
      _idle.stop();
      _burstStarted = false;
      if (_motion) {
        _flip.forward(from: 0);
      } else {
        _flip.value = 1;
      }
    } else {
      _flip.value = 0;
      if (_motion) _idle.repeat();
    }
  }

  @override
  void dispose() {
    _deal.dispose();
    _flip.dispose();
    _burst.dispose();
    _idle.dispose();
    _settle.dispose();
    super.dispose();
  }

  void _track(PointerEvent e) {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize || !_canTilt) return;
    final size = box.size;
    final at = box.globalToLocal(e.position);
    setState(() {
      _touching = true;
      _tilt = Offset(
        (at.dx / size.width * 2 - 1).clamp(-1.0, 1.0),
        (at.dy / size.height * 2 - 1).clamp(-1.0, 1.0),
      );
    });
  }

  void _release(PointerEvent _) {
    if (!_touching) return;
    _tiltFrom = _tilt;
    _touching = false;
    _settle.forward(from: 0);
  }

  bool get _canTilt => _motion && widget.revealed && _flip.value >= 1;

  Offset get _currentTilt {
    if (_touching) return _tilt;
    if (!_settle.isAnimating && _settle.value >= 1) return Offset.zero;
    return _tiltFrom * (1 - Curves.easeOutBack.transform(_settle.value));
  }

  @override
  Widget build(BuildContext context) {
    // 움직임이 꺼져 있으면 돌리지도 띄우지도 않고 앞뒷면만 바꾼다.
    if (!_motion) return widget.revealed ? widget.front : widget.back;
    return Listener(
      onPointerDown: _track,
      onPointerMove: _track,
      onPointerUp: _release,
      onPointerCancel: _release,
      child: AnimatedBuilder(
        animation: Listenable.merge([_deal, _flip, _burst, _idle, _settle]),
        builder: (context, _) {
          final dealt = Interval(
            0.12 * widget.index,
            0.12 * widget.index + 0.55,
            curve: Curves.easeOutCubic,
          ).transform(_deal.value);
          final v = Curves.easeInOutCubic.transform(_flip.value);
          final lift = math.sin(math.pi * v);
          final floatPhase = 2 * math.pi * (_idle.value + widget.index / 3);
          final float = widget.revealed || !_motion
              ? 0.0
              : 3.0 * math.sin(floatPhase);
          final tilt = _currentTilt;
          final showFront = v >= 0.5;

          final face = Stack(
            fit: StackFit.expand,
            children: [
              showFront
                  ? Transform(
                      alignment: Alignment.center,
                      transform: Matrix4.identity()..rotateY(math.pi),
                      child: widget.front,
                    )
                  : widget.back,
              IgnorePointer(
                child: CustomPaint(
                  painter: _SheenPainter(
                    sweep: _burst.isAnimating ? _burst.value : -1,
                    tilt: tilt,
                    active: showFront,
                    idle: !widget.revealed && _motion ? _idle.value : -1,
                  ),
                ),
              ),
            ],
          );

          return Opacity(
            opacity: dealt,
            child: Transform(
              alignment: Alignment.center,
              transform: Matrix4.identity()
                ..setEntry(3, 2, 0.0012)
                ..translateByDouble(
                  0,
                  (1 - dealt) * 44 - 14 * lift + float,
                  0,
                  1,
                )
                ..rotateZ((1 - dealt) * (widget.index - 1) * 0.14)
                ..scaleByDouble(1 + 0.1 * lift, 1 + 0.1 * lift, 1, 1)
                ..rotateX(-tilt.dy * 0.2)
                ..rotateY(v * math.pi + tilt.dx * 0.26),
              child: Stack(
                clipBehavior: Clip.none,
                fit: StackFit.expand,
                children: [
                  face,
                  if (_burst.isAnimating)
                    IgnorePointer(
                      child: CustomPaint(
                        painter: _GoldDustPainter(
                          progress: _burst.value,
                          seed: 'dust|${widget.index}',
                        ),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// 카드 위를 비스듬히 쓸고 가는 빛. 열리는 순간([sweep]), 기울일 때([tilt]),
/// 뒷면에서 가끔([idle]) 쓰인다. 음수면 그리지 않는다.
class _SheenPainter extends CustomPainter {
  const _SheenPainter({
    required this.sweep,
    required this.tilt,
    required this.active,
    required this.idle,
  });

  final double sweep;
  final Offset tilt;
  final bool active;
  final double idle;

  @override
  void paint(Canvas canvas, Size size) {
    void band(double center, double strength, {double width = 0.28}) {
      if (strength <= 0.005) return;
      final rect = Offset.zero & size;
      canvas.save();
      canvas.clipRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(Rad.inner)),
      );
      canvas.drawRect(
        rect,
        Paint()
          ..blendMode = BlendMode.plus
          ..shader = LinearGradient(
            begin: const Alignment(-1, -0.4),
            end: const Alignment(1, 0.4),
            colors: [
              Colors.transparent,
              const Color(0xFFFFE9B8).withValues(alpha: strength),
              Colors.transparent,
            ],
            stops: [
              (center - width).clamp(0.0, 1.0),
              center.clamp(0.0, 1.0),
              (center + width).clamp(0.0, 1.0),
            ],
          ).createShader(rect),
      );
      canvas.restore();
    }

    if (sweep >= 0 && active) {
      final t = Curves.easeInOut.transform(sweep);
      band(-0.3 + 1.6 * t, 0.42 * math.sin(math.pi * sweep).clamp(0.0, 1.0));
    }
    if (active && tilt != Offset.zero) {
      band(
        ((tilt.dx + 1) / 2).clamp(0.0, 1.0),
        0.2 * tilt.distance.clamp(0.0, 1.0),
        width: 0.34,
      );
    }
    if (idle >= 0 && !active) {
      // 6초 주기 중 앞 25%에서 한 번 지나간다.
      final p = (idle * 4).clamp(0.0, 1.0);
      if (idle < 0.25) {
        band(-0.3 + 1.6 * p, 0.22 * math.sin(math.pi * p));
      }
    }
  }

  @override
  bool shouldRepaint(_SheenPainter old) =>
      old.sweep != sweep ||
      old.tilt != tilt ||
      old.active != active ||
      old.idle != idle;
}

/// 카드가 열리는 순간 가운데에서 튀어 나가는 금가루.
class _GoldDustPainter extends CustomPainter {
  const _GoldDustPainter({required this.progress, required this.seed});

  final double progress;
  final String seed;

  static const _count = 30;

  @override
  void paint(Canvas canvas, Size size) {
    final rng = math.Random(Seed.hashOf(seed));
    final center = Offset(size.width / 2, size.height * 0.45);
    final t = progress;
    for (var i = 0; i < _count; i++) {
      final angle = rng.nextDouble() * 2 * math.pi;
      final speed = (0.55 + rng.nextDouble() * 0.9) * size.width;
      final r = 1.2 + rng.nextDouble() * 2.2;
      final color = switch (i % 3) {
        0 => AppTheme.gold,
        1 => AppTheme.goldSoft,
        _ => Colors.white,
      };
      final ease = 1 - math.pow(1 - t, 2.2);
      final at =
          center +
          Offset(math.cos(angle), math.sin(angle)) * speed * ease.toDouble() +
          Offset(0, size.height * 0.28 * t * t);
      final fade = math.pow(1 - t, 1.3).toDouble();
      canvas.drawCircle(
        at,
        r * 2.6,
        Paint()..color = color.withValues(alpha: 0.16 * fade),
      );
      canvas.drawCircle(
        at,
        r,
        Paint()..color = color.withValues(alpha: 0.95 * fade),
      );
      if (i % 5 == 0) {
        final arm = r * 3.2 * fade;
        final p = Paint()
          ..color = Colors.white.withValues(alpha: 0.8 * fade)
          ..strokeWidth = 1
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(at - Offset(arm, 0), at + Offset(arm, 0), p);
        canvas.drawLine(at - Offset(0, arm), at + Offset(0, arm), p);
      }
    }
  }

  @override
  bool shouldRepaint(_GoldDustPainter old) =>
      old.progress != progress || old.seed != seed;
}


/// 열린 카드를 크게 본다. 손가락으로 카드를 기울이면 빛이 따라온다.
///
/// 해석([meaning])은 보상형 광고로 여는 부분이라, 열려 있을 때만 넘긴다.
/// 키워드까지는 공유 카드에도 나가는 공개 정보다.
Future<void> showTarotZoom(
  BuildContext context, {
  required int number,
  required String name,
  required bool isReversed,
  required String orientation,
  required String position,
  required String keyword,
  String? meaning,
}) {
  final motion = InyeonMotion.enabledOf(context);
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: tr('닫기'),
    barrierColor: Colors.black.withValues(alpha: 0.94),
    transitionDuration: motion
        ? const Duration(milliseconds: 320)
        : Duration.zero,
    pageBuilder: (context, _, _) => _TarotZoom(
      number: number,
      name: name,
      isReversed: isReversed,
      orientation: orientation,
      position: position,
      keyword: keyword,
      meaning: meaning,
      motion: motion,
    ),
    transitionBuilder: (context, animation, _, child) => FadeTransition(
      opacity: animation,
      child: ScaleTransition(
        scale: Tween(begin: 0.88, end: 1.0).animate(
          CurvedAnimation(parent: animation, curve: Curves.easeOutBack),
        ),
        child: child,
      ),
    ),
  );
}

class _TarotZoom extends StatelessWidget {
  const _TarotZoom({
    required this.number,
    required this.name,
    required this.isReversed,
    required this.orientation,
    required this.position,
    required this.keyword,
    required this.meaning,
    required this.motion,
  });

  final int number;
  final String name;
  final bool isReversed;
  final String orientation;
  final String position;
  final String keyword;
  final String? meaning;
  final bool motion;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Material(
      type: MaterialType.transparency,
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(
              horizontal: Sp.page,
              vertical: Sp.lg,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 340),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Semantics(
                    container: true,
                    label: tr('{position} 카드, {name}, {orientation}', {
                      'position': position,
                      'name': name,
                      'orientation': orientation,
                    }),
                    child: ExcludeSemantics(
                      child: AspectRatio(
                        aspectRatio: TarotArt.aspect,
                        child: TarotFlipCard(
                          revealed: true,
                          back: const TarotBack(),
                          front: TarotFace(
                            number: number,
                            name: name,
                            isReversed: isReversed,
                            orientation: orientation,
                            large: true,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: Sp.lg),
                  Text(
                    '$position · $keyword',
                    textAlign: TextAlign.center,
                    style: t.titleSmall?.copyWith(color: AppTheme.goldSoft),
                  ),
                  if (meaning != null) ...[
                    const SizedBox(height: Sp.md),
                    Text(
                      meaning!,
                      textAlign: TextAlign.center,
                      style: t.bodyLarge,
                    ),
                  ],
                  if (motion) ...[
                    const SizedBox(height: Sp.md),
                    Text(
                      tr('카드에 손가락을 대고 움직여 보세요'),
                      textAlign: TextAlign.center,
                      style: t.bodySmall,
                    ),
                  ],
                  const SizedBox(height: Sp.lg),
                  OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(tr('닫기')),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
