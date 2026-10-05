import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/lang.dart';
import '../core/theme.dart';
import 'character_hop.dart' show HopSpec, SpriteFrame;
import 'inyeon_sky.dart' show InyeonMotion;

/// 그림을 읽을지. 테스트 전역에서 false(`test/flutter_test_config.dart`) —
/// 그림 대신 같은 크기의 빈 칸을 둬서 레이아웃은 그대로 검사된다.
class MascotArt {
  MascotArt._();

  static bool enabled = true;
}

/// 화면 안내 마스코트. 오행 캐릭터(지도·목록·사주 카드의 '사람')와 달리
/// 앱이 사용자에게 말을 거는 목소리를 맡는다. 화면마다 맡은 사람이 정해져 있다.
enum Mascot {
  /// 운세·내 사주
  daon,

  /// 온보딩·광고 잠금·로딩·빈 화면·오류
  chorong,

  /// 인연·초대·궁합·도전장·주간 리포트·공유
  yeoni,

  /// 작은 소식·배지
  kkachi;

  /// 이름표. 문구 열쇠 도구가 원문을 모을 수 있게 tr()에 글자를 그대로 쓴다.
  String get label => switch (this) {
        daon => tr('다온'),
        chorong => tr('초롱'),
        yeoni => tr('연이'),
        kkachi => tr('까치'),
      };
}

/// 포즈 한 장. 캐릭터마다 같은 틀로 잘라 두었으므로 포즈를 바꿔도 키가 튀지 않는다.
/// [aspect]는 그림의 가로/세로 — 그림을 끈 테스트에서도 같은 자리를 차지하게 한다.
enum MascotPose {
  daonWave(Mascot.daon, 'daon_wave', 330 / 480),
  daonScroll(Mascot.daon, 'daon_scroll', 330 / 480),
  daonGood(Mascot.daon, 'daon_good', 330 / 480),
  daonWorried(Mascot.daon, 'daon_worried', 330 / 480),
  daonThinking(Mascot.daon, 'daon_thinking', 330 / 480),
  daonCelebrate(Mascot.daon, 'daon_celebrate', 330 / 480),
  daonCheer(Mascot.daon, 'daon_cheer', 330 / 480),
  daonBow(Mascot.daon, 'daon_bow', 330 / 480),
  chorongPoint(Mascot.chorong, 'chorong_point', 344 / 480),
  chorongWait(Mascot.chorong, 'chorong_wait', 344 / 480),
  chorongSleepy(Mascot.chorong, 'chorong_sleepy', 344 / 480),
  chorongSorry(Mascot.chorong, 'chorong_sorry', 344 / 480),
  chorongShh(Mascot.chorong, 'chorong_shh', 344 / 480),
  chorongKey(Mascot.chorong, 'chorong_key', 344 / 480),
  chorongSurprised(Mascot.chorong, 'chorong_surprised', 344 / 480),
  chorongOk(Mascot.chorong, 'chorong_ok', 344 / 480),
  yeoniLetter(Mascot.yeoni, 'yeoni_letter', 414 / 480),
  yeoniSendoff(Mascot.yeoni, 'yeoni_sendoff', 414 / 480),
  yeoniHeart(Mascot.yeoni, 'yeoni_heart', 414 / 480),
  yeoniCelebrate(Mascot.yeoni, 'yeoni_celebrate', 414 / 480),
  yeoniChallenge(Mascot.yeoni, 'yeoni_challenge', 414 / 480),
  kkachiFly(Mascot.kkachi, 'kkachi_fly', 367 / 360),
  kkachiWave(Mascot.kkachi, 'kkachi_wave', 440 / 360),
  kkachiStar(Mascot.kkachi, 'kkachi_star', 371 / 360);

  const MascotPose(this.who, this.file, this.aspect);
  final Mascot who;
  final String file;
  final double aspect;

  String get asset => 'assets/mascot/$file.webp';
}

/// 한 번 움직이는 포즈. 포즈 그림을 영상 모델로 움직인 36컷(6x6)을 크로마키로
/// 투명하게 뽑은 시트다. 첫 컷이 [pose] 그림과 겹치도록 [spec]으로 놓는다
/// (비율은 그림 높이 기준).
enum MascotMotion {
  /// 홈 첫 인사: 손을 두 번 흔들고 살짝 뛴다.
  daonWave(MascotPose.daonWave, HopSpec(1.1513, -0.2118, -0.1782)),

  /// 잠금이 열릴 때: 열쇠를 들어 올리고 반짝. 막이 걷히는 동안만 보이므로 앞 20컷만 조금 빠르게.
  chorongKey(MascotPose.chorongKey, HopSpec(1.2364, -0.2690, -0.2459),
      frames: 20, fps: 13),

  /// 궁합이 아주 좋을 때: 두 팔을 들고 폴짝, 까치가 곁을 난다.
  yeoniCelebrate(MascotPose.yeoniCelebrate, HopSpec(1.2691, -0.2393, -0.2754));

  const MascotMotion(this.pose, this.spec, {this.frames = 36, this.fps = 9});

  final MascotPose pose;
  final HopSpec spec;
  final int frames;
  final int fps;

  String get asset => 'assets/sprites/mascot_${pose.file}.webp';

  Duration get duration => Duration(milliseconds: 1000 * frames ~/ fps);

  /// 끝 컷에서 정지 그림으로 넘어가는 시간. 끝 컷이 첫 컷과 조금 달라도 튀지 않는다.
  static const settle = Duration(milliseconds: 220);

  /// 움직일 자리가 곧 나타날 때 미리 읽어 둔다(열리는 순간 바로 움직이게).
  Future<void> precache(BuildContext context) async {
    if (!MascotArt.enabled || !InyeonMotion.enabledOf(context)) return;
    try {
      await precacheImage(AssetImage(asset), context);
    } catch (_) {}
  }
}

/// 포즈 그림 한 장. [idle]이면 움직임이 켜져 있을 때 천천히 둥실거린다.
///
/// [motion]이 있으면 나타날 때 그 움직임을 한 번 하고 [pose]로 돌아온다(움직임의
/// 포즈와 [pose]가 달라도 된다 — 인사를 하고 오늘의 표정으로). [motionOnce]를 주면
/// 같은 키는 앱을 켠 동안 한 번만 움직인다. 움직임이 꺼져 있으면 시트를 읽지도 않는다.
class MascotImage extends StatefulWidget {
  const MascotImage(
    this.pose, {
    super.key,
    required this.height,
    this.idle = false,
    this.motion,
    this.motionOnce,
    this.motionDelay = const Duration(milliseconds: 300),
  });

  final MascotPose pose;
  final double height;
  final bool idle;
  final MascotMotion? motion;
  final String? motionOnce;
  final Duration motionDelay;

  /// 둥실 한 번(위→아래→위)의 길이와 높이.
  static const bobPeriod = Duration(milliseconds: 3200);
  static const bobHeight = 3.0;

  static final _played = <String>{};

  @visibleForTesting
  static void debugResetPlayed() => _played.clear();

  @override
  State<MascotImage> createState() => _MascotImageState();
}

class _MascotImageState extends State<MascotImage>
    with TickerProviderStateMixin {
  AnimationController? _bob;
  AnimationController? _sheet;
  bool _started = false;

  /// 시트를 읽는 동안. 이때는 움직임의 첫 포즈로 서 있어야 시작할 때 그림이 튀지 않는다.
  bool _waiting = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final motionOn = MascotArt.enabled && InyeonMotion.enabledOf(context);
    final moving = widget.idle && motionOn;
    if (moving && _bob == null) {
      _bob = AnimationController(vsync: this, duration: MascotImage.bobPeriod)
        ..repeat();
    } else if (!moving && _bob != null) {
      _bob!.dispose();
      _bob = null;
    }
    final motion = widget.motion;
    if (_started || motion == null || !motionOn) return;
    _started = true;
    final once = widget.motionOnce;
    if (once != null && !MascotImage._played.add(once)) return;
    _waiting = true;
    _play(motion);
  }

  /// 시트를 미리 읽어 둔 뒤에 시작한다. 못 읽으면 조용히 정지 그림으로 둔다.
  Future<void> _play(MascotMotion motion) async {
    try {
      await precacheImage(AssetImage(motion.asset), context);
      await Future<void>.delayed(widget.motionDelay);
    } catch (_) {
      if (mounted) setState(() => _waiting = false);
      return;
    }
    if (!mounted) return;
    final sheet = AnimationController(
      vsync: this,
      duration: motion.duration + MascotMotion.settle,
    );
    sheet.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) {
        setState(() => _sheet = null);
        // 이번 프레임의 AnimatedBuilder가 구독을 풀고 난 뒤에 버린다.
        WidgetsBinding.instance.addPostFrameCallback((_) => sheet.dispose());
      }
    });
    setState(() {
      _waiting = false;
      _sheet = sheet;
    });
    sheet.forward();
  }

  @override
  void dispose() {
    _bob?.dispose();
    _sheet?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = Size(widget.height * widget.pose.aspect, widget.height);
    if (!MascotArt.enabled) return SizedBox.fromSize(size: size);
    final motion = widget.motion;
    if (_waiting && motion != null) {
      return SizedBox.fromSize(
        size: size,
        child: Center(
          child: _still(
              Size(widget.height * motion.pose.aspect, widget.height),
              motion.pose,
              bob: false),
        ),
      );
    }
    final still = _still(size, widget.pose);
    final sheet = _sheet;
    if (sheet == null || motion == null) return still;
    final h = widget.height;
    final spec = motion.spec;
    // 움직임 포즈와 정지 포즈의 폭이 다르면 가운데를 맞춘다.
    final dx = (size.width - h * motion.pose.aspect) / 2;
    final playMs = motion.duration.inMilliseconds;
    final totalMs = playMs + MascotMotion.settle.inMilliseconds;
    return AnimatedBuilder(
      animation: sheet,
      builder: (context, _) {
        final ms = sheet.value * totalMs;
        final index = (ms / playMs * motion.frames)
            .floor()
            .clamp(0, motion.frames - 1);
        final settle = ((ms - playMs) / MascotMotion.settle.inMilliseconds)
            .clamp(0.0, 1.0);
        return SizedBox.fromSize(
          size: size,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Opacity(opacity: settle, child: still),
              Positioned(
                left: dx + spec.left * h,
                top: spec.top * h,
                width: spec.scale * h,
                height: spec.scale * h,
                child: IgnorePointer(
                  child: Opacity(
                    opacity: 1 - settle,
                    child: SpriteFrame(asset: motion.asset, index: index),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _still(Size size, MascotPose pose, {bool bob = true}) {
    final image = Image.asset(
      pose.asset,
      width: size.width,
      height: size.height,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      gaplessPlayback: true,
      excludeFromSemantics: true,
      errorBuilder: (_, _, _) => SizedBox.fromSize(size: size),
    );
    final idle = bob ? _bob : null;
    if (idle == null) return image;
    return AnimatedBuilder(
      animation: idle,
      builder: (context, child) => Transform.translate(
        offset: Offset(
            0, -MascotImage.bobHeight * math.sin(idle.value * 2 * math.pi)),
        child: child,
      ),
      child: image,
    );
  }
}

/// 한국어가 단어 가운데서 끊기지 않게 글자 사이에 단어 이음표(U+2060)를 넣는다.
/// 줄은 띄어쓰기에서만 바뀐다. 읽어 주는 말은 원문을 쓴다(`semanticsLabel`).
/// `unicode`가 있어야 이모지(서로게이트 쌍) 가운데에 끼워 넣어 글자를 깨뜨리지 않는다.
/// 일본어는 띄어쓰기 없이 글자마다 줄을 바꾸는 글이라 그대로 둔다(줄바꿈 금칙은 ICU가 처리).
String keepWords(String text) => L.ja
    ? text
    : text.replaceAllMapped(
    RegExp(r'(?<=\S)(?=\S)', unicode: true), (_) => '\u2060');

/// 마스코트가 말풍선으로 한마디 한다. 그림은 왼쪽, 꼬리가 그림을 가리킨다.
class MascotSays extends StatelessWidget {
  const MascotSays({
    super.key,
    required this.pose,
    required this.text,
    this.height = 104,
    this.motion,
    this.motionOnce,
    this.motionDelay = const Duration(milliseconds: 300),
  });

  final MascotPose pose;
  final String text;
  final double height;

  /// [MascotImage]의 같은 이름 값으로 넘긴다.
  final MascotMotion? motion;
  final String? motionOnce;
  final Duration motionDelay;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return MergeSemantics(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          MascotImage(pose,
              height: height,
              idle: true,
              motion: motion,
              motionOnce: motionOnce,
              motionDelay: motionDelay),
          const SizedBox(width: Sp.xs),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: height * 0.18),
              child: CustomPaint(
                painter: _BubblePainter(
                  fill: AppTheme.inkSoft,
                  stroke: AppTheme.accentBorder,
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                      Sp.lg + _BubblePainter.tail, Sp.md, Sp.lg, Sp.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(pose.who.label,
                          style: t.labelMedium?.copyWith(color: AppTheme.gold)),
                      const SizedBox(height: Sp.xs),
                      Text(keepWords(text),
                          semanticsLabel: text,
                          style: t.bodyMedium?.copyWith(color: AppTheme.text)),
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

/// 둥근 말풍선 + 왼쪽 아래의 꼬리를 한 획으로 그린다(꼬리와 몸 사이에 선이 안 생긴다).
class _BubblePainter extends CustomPainter {
  _BubblePainter({required this.fill, required this.stroke});

  final Color fill;
  final Color stroke;

  /// 꼬리 길이. 몸은 이만큼 오른쪽에서 시작한다.
  static const tail = 8.0;

  @override
  void paint(Canvas canvas, Size size) {
    const r = Rad.card;
    final body = RRect.fromLTRBR(tail, 0, size.width, size.height,
        const Radius.circular(r));
    final tailY = size.height - r - Sp.xs;
    final tailPath = Path()
      ..moveTo(tail + 1, tailY - 10)
      ..quadraticBezierTo(tail * 0.4, tailY + 2, 0, tailY + 8)
      ..quadraticBezierTo(tail * 0.9, tailY + 6, tail + 1, tailY + 2)
      ..close();
    final merged =
        Path.combine(PathOperation.union, Path()..addRRect(body), tailPath);
    canvas.drawPath(merged, Paint()..color = fill);
    canvas.drawPath(
        merged,
        Paint()
          ..color = stroke
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1);
  }

  @override
  bool shouldRepaint(_BubblePainter old) =>
      old.fill != fill || old.stroke != stroke;
}

/// 빈 화면·오류 화면. 그림 → 제목 → 설명 → (버튼) 순서.
/// [center]가 false면 왼쪽 정렬 목록 화면 안에 끼워 쓴다.
class MascotState extends StatelessWidget {
  const MascotState({
    super.key,
    required this.pose,
    required this.title,
    this.body,
    this.action,
    this.center = true,
    this.height = 132,
  });

  final MascotPose pose;
  final String title;
  final String? body;
  final Widget? action;
  final bool center;
  final double height;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final align = center ? TextAlign.center : TextAlign.start;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment:
          center ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      children: [
        MascotImage(pose, height: height),
        const SizedBox(height: Sp.lg),
        Text(title, style: t.titleMedium, textAlign: align),
        if (body != null) ...[
          const SizedBox(height: Sp.sm),
          Text(keepWords(body!),
              semanticsLabel: body, style: t.bodyMedium, textAlign: align),
        ],
        if (action != null) ...[
          const SizedBox(height: Sp.xl),
          action!,
        ],
      ],
    );
  }
}

/// 불러오는 중. 처음엔 작은 원만 돌고, [patience]가 지나도 안 끝나면
/// 초롱이 나와 기다려 달라고 한다 — 짧은 로딩에서 그림이 깜빡이지 않게.
class MascotLoading extends StatefulWidget {
  const MascotLoading({super.key, this.text});

  /// 비우면 기본 안내('불러오는 중이에요. 조금만 기다려 주세요.').
  final String? text;

  static const patience = Duration(milliseconds: 700);

  @override
  State<MascotLoading> createState() => _MascotLoadingState();
}

class _MascotLoadingState extends State<MascotLoading> {
  Timer? _timer;
  bool _waited = false;

  @override
  void initState() {
    super.initState();
    // 그림을 끈 테스트에서는 타이머를 걸지 않는다(끝난 테스트에 타이머가 남으면 실패한다).
    if (MascotArt.enabled) {
      _timer = Timer(MascotLoading.patience, () {
        if (mounted) setState(() => _waited = true);
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(Sp.page),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 280),
              child: _waited
                  ? const MascotImage(MascotPose.chorongWait,
                      height: 120, idle: true)
                  : const SizedBox.shrink(),
            ),
            if (_waited) const SizedBox(height: Sp.md),
            const SizedBox.square(
              dimension: 28,
              child: CircularProgressIndicator(strokeWidth: 2.4),
            ),
            if (_waited) ...[
              const SizedBox(height: Sp.md),
              Text(widget.text ?? tr('불러오는 중이에요. 조금만 기다려 주세요.'),
                  style: t.bodyMedium, textAlign: TextAlign.center),
            ],
          ],
        ),
      ),
    );
  }
}
