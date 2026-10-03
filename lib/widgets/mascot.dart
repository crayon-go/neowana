import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/theme.dart';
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
  daon('다온'),

  /// 온보딩·광고 잠금·로딩·빈 화면·오류
  chorong('초롱'),

  /// 인연·초대·궁합·도전장·주간 리포트·공유
  yeoni('연이'),

  /// 작은 소식·배지
  kkachi('까치');

  const Mascot(this.label);
  final String label;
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

/// 포즈 그림 한 장. [idle]이면 움직임이 켜져 있을 때 천천히 둥실거린다.
class MascotImage extends StatefulWidget {
  const MascotImage(this.pose, {super.key, required this.height, this.idle = false});

  final MascotPose pose;
  final double height;
  final bool idle;

  /// 둥실 한 번(위→아래→위)의 길이와 높이.
  static const bobPeriod = Duration(milliseconds: 3200);
  static const bobHeight = 3.0;

  @override
  State<MascotImage> createState() => _MascotImageState();
}

class _MascotImageState extends State<MascotImage>
    with SingleTickerProviderStateMixin {
  AnimationController? _bob;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final moving = widget.idle && MascotArt.enabled && InyeonMotion.enabledOf(context);
    if (moving && _bob == null) {
      _bob = AnimationController(vsync: this, duration: MascotImage.bobPeriod)
        ..repeat();
    } else if (!moving && _bob != null) {
      _bob!.dispose();
      _bob = null;
    }
  }

  @override
  void dispose() {
    _bob?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = Size(widget.height * widget.pose.aspect, widget.height);
    if (!MascotArt.enabled) return SizedBox.fromSize(size: size);
    final image = Image.asset(
      widget.pose.asset,
      width: size.width,
      height: size.height,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      gaplessPlayback: true,
      excludeFromSemantics: true,
      errorBuilder: (_, _, _) => SizedBox.fromSize(size: size),
    );
    final bob = _bob;
    if (bob == null) return image;
    return AnimatedBuilder(
      animation: bob,
      builder: (context, child) => Transform.translate(
        offset: Offset(
            0, -MascotImage.bobHeight * math.sin(bob.value * 2 * math.pi)),
        child: child,
      ),
      child: image,
    );
  }
}

/// 한국어가 단어 가운데서 끊기지 않게 글자 사이에 단어 이음표(U+2060)를 넣는다.
/// 줄은 띄어쓰기에서만 바뀐다. 읽어 주는 말은 원문을 쓴다(`semanticsLabel`).
/// `unicode`가 있어야 이모지(서로게이트 쌍) 가운데에 끼워 넣어 글자를 깨뜨리지 않는다.
String keepWords(String text) => text.replaceAllMapped(
    RegExp(r'(?<=\S)(?=\S)', unicode: true), (_) => '\u2060');

/// 마스코트가 말풍선으로 한마디 한다. 그림은 왼쪽, 꼬리가 그림을 가리킨다.
class MascotSays extends StatelessWidget {
  const MascotSays({
    super.key,
    required this.pose,
    required this.text,
    this.height = 104,
  });

  final MascotPose pose;
  final String text;
  final double height;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return MergeSemantics(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          MascotImage(pose, height: height, idle: true),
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
  const MascotLoading({super.key, this.text = '불러오는 중이에요. 조금만 기다려 주세요.'});

  final String text;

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
              Text(widget.text, style: t.bodyMedium, textAlign: TextAlign.center),
            ],
          ],
        ),
      ),
    );
  }
}
