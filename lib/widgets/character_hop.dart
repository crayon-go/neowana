import 'package:flutter/material.dart';

import '../data/saju.dart';
import 'inyeon_sky.dart' show InyeonMotion;
import 'ohaeng_character.dart';

/// 스프라이트 시트 한 장이 캐릭터 옆에서 어디에 어떻게 놓이는지.
///
/// 시트의 한 칸은 폴짝 뛰는 높이까지 담느라 캐릭터보다 훨씬 크다. 칸을 위젯 크기의
/// [scale]배로 그리고 (left, top)을 위젯 크기 비율로 옮기면, 가만히 서 있는 첫 컷의
/// 캐릭터가 코드로 그린 캐릭터와 정확히 겹친다.
class HopSpec {
  const HopSpec(this.scale, this.left, this.top);

  final double scale;
  final double left;
  final double top;
}

/// 오행 캐릭터가 열릴 때 한 번 폴짝 뛰는 스프라이트 애니메이션.
///
/// 코드로 그린 캐릭터를 영상 모델로 움직인 36컷(6x6)을 크로마키로 투명하게 뽑은
/// 시트를 쓴다. 뛰는 동안에는 몸을 시트가 대신 그리고(링은 코드가 계속 그린다),
/// 끝나면 원래 캐릭터로 돌아온다. 움직임이 꺼져 있으면 시트를 읽지도 않는다.
class CharacterHop extends StatefulWidget {
  const CharacterHop({
    super.key,
    required this.element,
    required this.seed,
    required this.size,
    this.ring,
    this.delay = const Duration(milliseconds: 350),
  });

  final Ohaeng element;
  final String seed;
  final double size;

  /// 링 색. 링이 있으면 몸이 링 안쪽으로 작아지므로 시트도 그만큼 줄여 그린다.
  final Color? ring;
  final Duration delay;

  static const columns = 6;
  static const rows = 6;
  static const frames = 36;
  static const fps = 9;
  static const duration = Duration(milliseconds: 1000 * frames ~/ fps);

  /// 링이 있을 때 몸이 작아지는 비율((1-2x0.14)/(1-2x0.06)).
  static const ringedBodyScale = 0.82;

  static String assetOf(Ohaeng e) => 'assets/sprites/hop_${e.name}.webp';

  static const specs = <Ohaeng, HopSpec>{
    Ohaeng.wood: HopSpec(1.3573, -0.1786, -0.3384),
    Ohaeng.fire: HopSpec(1.3705, -0.1835, -0.3327),
    Ohaeng.earth: HopSpec(1.4467, -0.2217, -0.4227),
    Ohaeng.metal: HopSpec(1.3536, -0.1784, -0.3431),
    Ohaeng.water: HopSpec(1.4574, -0.2093, -0.4423),
  };

  @override
  State<CharacterHop> createState() => _CharacterHopState();
}

class _CharacterHopState extends State<CharacterHop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: CharacterHop.duration,
  );
  bool _started = false;
  bool _playing = false;

  @override
  void initState() {
    super.initState();
    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) {
        setState(() => _playing = false);
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started || !InyeonMotion.enabledOf(context)) return;
    _started = true;
    _play();
  }

  /// 시트를 미리 읽어 둔 뒤에 시작한다. 못 읽으면 조용히 가만히 있는다.
  Future<void> _play() async {
    try {
      await precacheImage(
        AssetImage(CharacterHop.assetOf(widget.element)),
        context,
      );
      await Future<void>.delayed(widget.delay);
    } catch (_) {
      return;
    }
    if (!mounted) return;
    setState(() => _playing = true);
    _controller.forward(from: 0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.size;
    final spec = CharacterHop.specs[widget.element]!;
    final ringed = widget.ring != null;
    return SizedBox.square(
      dimension: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // 뛰는 동안에는 몸을 빼고 링만 남긴다.
          OhaengCharacter(
            element: widget.element,
            seed: widget.seed,
            size: size,
            ring: widget.ring,
            animate: InyeonMotion.enabledOf(context),
            drawBody: !_playing,
          ),
          if (_playing)
            Positioned.fill(
              child: IgnorePointer(
                child: ExcludeSemantics(
                  child: Transform.scale(
                    scale: ringed ? CharacterHop.ringedBodyScale : 1,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Positioned(
                          left: spec.left * size,
                          top: spec.top * size,
                          width: spec.scale * size,
                          height: spec.scale * size,
                          child: AnimatedBuilder(
                            animation: _controller,
                            builder: (context, _) => SpriteFrame(
                              asset: CharacterHop.assetOf(widget.element),
                              index: (_controller.value * CharacterHop.frames)
                                  .floor()
                                  .clamp(0, CharacterHop.frames - 1),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// 6x6 시트에서 [index]번째 칸만 보여 준다. 마스코트 움직임도 같은 틀을 쓴다.
class SpriteFrame extends StatelessWidget {
  const SpriteFrame({super.key, required this.asset, required this.index});

  final String asset;
  final int index;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final cell = c.maxWidth;
        final col = index % CharacterHop.columns;
        final row = index ~/ CharacterHop.columns;
        return ClipRect(
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: -col * cell,
                top: -row * cell,
                width: cell * CharacterHop.columns,
                height: cell * CharacterHop.rows,
                child: Image.asset(
                  asset,
                  fit: BoxFit.fill,
                  filterQuality: FilterQuality.medium,
                  gaplessPlayback: true,
                  excludeFromSemantics: true,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
