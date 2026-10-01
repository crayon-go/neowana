import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../core/seed.dart';
import '../core/theme.dart';
import '../data/saju.dart';

/// 오행 캐릭터 — 사람 하나를 나타내는 작은 생물.
///
/// 인연 지도의 노드가 '김·이·박' 글자 원이었을 때는 지도가 명단처럼 보였다.
/// 캐릭터로 바꾸면서 **종족을 그 사람의 일간 오행으로** 정했다 — 목은 새싹,
/// 화는 불꽃, 토는 바위, 금은 별, 수는 물방울. 지도의 방향이 오행 관계이므로
/// 캐릭터가 오행을 보여주면 지도 자체가 사주를 설명한다.
///
/// 같은 사람은 언제 봐도 같은 얼굴이어야 한다. 눈 모양·볼터치·장식은
/// [seed]의 해시로 정하고 난수를 쓰지 않는다.
///
/// 움직임은 `flutter_animate`로 3.6초 주기 하나만 돈다 — 둥실거림과
/// 눈 깜빡임을 그 한 주기에서 뽑는다. [seed]마다 시작 위상이 달라 여러 명이
/// 한 박자로 움직이지 않는다. 테스트(`pumpAndSettle`)나 접근성
/// '애니메이션 끄기'에서는 [animate]가 false여야 한다.
class OhaengCharacter extends StatelessWidget {
  const OhaengCharacter({
    super.key,
    required this.element,
    required this.seed,
    this.size = 40,
    this.animate = true,
    this.ring,
    this.dashedRing = false,
    this.sparkle = false,
    this.drawBody = true,
  });

  final Ohaeng element;

  /// 사람마다 고정된 문자열(uid, 'contact:{id}'). 얼굴 변주와 위상의 재료.
  final String seed;
  final double size;
  final bool animate;

  /// 뒤에 두르는 링 색(오늘 점수 등급). null이면 링 없음.
  final Color? ring;

  /// 점선 링 — 수동 연락처(미가입 지인) 표시.
  final bool dashedRing;

  /// 눈에 반짝임 — 대길인 날.
  final bool sparkle;

  /// false면 링만 그린다. 스프라이트 영상이 몸을 대신 그리는 동안 쓴다.
  final bool drawBody;

  @override
  Widget build(BuildContext context) {
    final look = CharacterLook.of(element, seed);
    final reduce = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final still = CustomPaint(
      size: Size.square(size),
      painter: OhaengPainter(
        look: look,
        phase: 0,
        ring: ring,
        dashedRing: dashedRing,
        sparkle: sparkle,
        drawBody: drawBody,
      ),
    );
    if (!animate || reduce) return SizedBox.square(dimension: size, child: still);

    return SizedBox.square(
      dimension: size,
      child: Animate(
        onPlay: (c) => c.repeat(),
        effects: [
          CustomEffect(
            duration: 3600.ms,
            builder: (context, t, _) => CustomPaint(
              size: Size.square(size),
              painter: OhaengPainter(
                look: look,
                phase: (t + look.phaseOffset) % 1.0,
                ring: ring,
                dashedRing: dashedRing,
                sparkle: sparkle,
                drawBody: drawBody,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 한 사람의 고정된 생김새. 전부 해시에서 나온다.
class CharacterLook {
  const CharacterLook({
    required this.element,
    required this.eyeStyle,
    required this.blush,
    required this.accessory,
    required this.phaseOffset,
  });

  final Ohaeng element;

  /// 0 동그란 눈 · 1 웃는 눈(^^) · 2 반달 눈.
  final int eyeStyle;

  /// 볼터치 진하기 0.2~0.55.
  final double blush;

  /// 종족별 장식 변주 0~2 (새싹 잎 개수, 불꽃 갈래 수, 물방울 개수…).
  final int accessory;

  /// 애니메이션 시작 위상 0~1.
  final double phaseOffset;

  static CharacterLook of(Ohaeng element, String seed) {
    final h = Seed.hashOf('char|$seed');
    return CharacterLook(
      element: element,
      eyeStyle: h % 3,
      blush: 0.2 + ((h >> 3) % 8) / 8 * 0.35,
      accessory: (h >> 7) % 3,
      phaseOffset: ((h >> 10) % 100) / 100,
    );
  }
}

/// 오행의 대표색 — 캐릭터 몸 색과 같다. 에너지 흐름 입자가 같은 색을 쓴다.
Color ohaengTint(Ohaeng e) => _Palette.of(e).body;

/// 종족별 색. 사주 화면의 오행 색과 같은 계열이라 앱 안에서 뜻이 통한다.
class _Palette {
  const _Palette(this.body, this.shade, this.light);
  final Color body;
  final Color shade;
  final Color light;

  static _Palette of(Ohaeng e) => switch (e) {
        Ohaeng.wood => const _Palette(Color(0xFF86CFA0), Color(0xFF4F9E6E), Color(0xFFC5EDD2)),
        Ohaeng.fire => const _Palette(Color(0xFFF2996C), Color(0xFFD2664A), Color(0xFFFFD98A)),
        Ohaeng.earth => const _Palette(Color(0xFFE2B871), Color(0xFFB88C46), Color(0xFFF5DFB0)),
        Ohaeng.metal => const _Palette(Color(0xFFCBD3E2), Color(0xFF8E9BB5), Color(0xFFF2F5FA)),
        Ohaeng.water => const _Palette(Color(0xFF7FB5E8), Color(0xFF4C84C4), Color(0xFFC9E1F8)),
      };
}

/// 실제 그림. 모든 좌표는 한 변이 1인 정사각형 기준이고 [size]로 늘린다.
class OhaengPainter extends CustomPainter {
  OhaengPainter({
    required this.look,
    required this.phase,
    this.ring,
    this.dashedRing = false,
    this.sparkle = false,
    this.drawBody = true,
  });

  final CharacterLook look;

  /// 0~1 한 주기. 둥실거림은 sin, 깜빡임은 주기 끝 8%에서 한 번.
  final double phase;
  final Color? ring;
  final bool dashedRing;
  final bool sparkle;
  final bool drawBody;

  static const _ink = Color(0xFF1E1A2E);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final p = _Palette.of(look.element);

    // ── 링(점수 색) — 캐릭터보다 먼저, 움직이지 않는다 ──
    if (ring != null) {
      final c = Offset(s / 2, s / 2);
      canvas.drawCircle(
        c,
        s * 0.5,
        Paint()..color = ring!.withValues(alpha: 0.16),
      );
      final stroke = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.2, s * 0.035)
        ..color = ring!.withValues(alpha: dashedRing ? 0.75 : 0.55);
      if (dashedRing) {
        const n = 12;
        for (var i = 0; i < n; i++) {
          final a = i * 2 * math.pi / n;
          canvas.drawArc(
            Rect.fromCircle(center: c, radius: s * 0.5 - stroke.strokeWidth / 2),
            a,
            math.pi / n,
            false,
            stroke,
          );
        }
      } else {
        canvas.drawCircle(c, s * 0.5 - stroke.strokeWidth / 2, stroke);
      }
    }

    if (!drawBody) return;

    // ── 둥실거림: 위아래 ±3% ──
    final bob = math.sin(phase * 2 * math.pi) * s * 0.03;
    canvas.save();
    canvas.translate(0, bob);
    // 불꽃은 좌우로도 살짝 흔들린다.
    if (look.element == Ohaeng.fire) {
      final sway = math.sin(phase * 4 * math.pi) * 0.04;
      canvas.translate(s / 2, s * 0.8);
      canvas.rotate(sway);
      canvas.translate(-s / 2, -s * 0.8);
    }

    _body(canvas, s, p);
    _face(canvas, s, p);
    canvas.restore();
  }

  // ── 몸통 ────────────────────────────────────────────────

  void _body(Canvas canvas, double s, _Palette p) {
    final fill = Paint()..color = p.body;
    final shade = Paint()..color = p.shade;
    final light = Paint()..color = p.light;
    // 링 안에 여유를 두고 그린다.
    final inset = ring == null ? 0.06 : 0.14;

    switch (look.element) {
      case Ohaeng.wood:
        // 살짝 세로로 긴 동그란 몸 + 새싹
        final body = Rect.fromLTRB(s * (inset + 0.04), s * (inset + 0.16),
            s * (1 - inset - 0.04), s * (1 - inset));
        canvas.drawOval(body, fill);
        _bottomShade(canvas, body, shade);
        final top = Offset(s / 2, body.top + s * 0.01);
        final stem = Paint()
          ..color = p.shade
          ..strokeWidth = s * 0.035
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(top, top - Offset(0, s * 0.09), stem);
        _leaf(canvas, top - Offset(0, s * 0.08), s * 0.11, -0.9, shade..color = p.shade);
        if (look.accessory != 0) {
          _leaf(canvas, top - Offset(0, s * 0.08), s * 0.09, 0.9, Paint()..color = p.body);
        }
      case Ohaeng.fire:
        // 아래는 둥글고 위는 뾰족한 불꽃. 갈래 하나가 옆으로 삐죽.
        final path = Path();
        final l = s * (inset + 0.06), r = s * (1 - inset - 0.06);
        final bottom = s * (1 - inset), tip = s * (inset + 0.02);
        final cx = s / 2;
        path.moveTo(cx, tip);
        path.cubicTo(cx + s * 0.05, tip + s * 0.18, r, bottom - s * 0.45, r, bottom - s * 0.28);
        path.arcToPoint(Offset(l, bottom - s * 0.28),
            radius: Radius.circular((r - l) / 2), clockwise: true);
        path.cubicTo(l, bottom - s * 0.5, cx - s * 0.16, tip + s * 0.32, cx, tip);
        canvas.drawPath(path, fill);
        // 안쪽 밝은 불
        final inner = Path()
          ..moveTo(cx, tip + s * 0.3)
          ..cubicTo(cx + s * 0.12, tip + s * 0.42, cx + s * 0.16, bottom - s * 0.3, cx, bottom - s * 0.1)
          ..cubicTo(cx - s * 0.16, bottom - s * 0.3, cx - s * 0.12, tip + s * 0.42, cx, tip + s * 0.3);
        canvas.drawPath(inner, Paint()..color = p.light.withValues(alpha: 0.55));
        if (look.accessory != 0) {
          // 옆 갈래
          final side = Path()
            ..moveTo(r - s * 0.08, bottom - s * 0.5)
            ..quadraticBezierTo(r + s * 0.06, bottom - s * 0.62, r - s * 0.02, bottom - s * 0.7)
            ..quadraticBezierTo(r - s * 0.04, bottom - s * 0.58, r - s * 0.12, bottom - s * 0.5);
          canvas.drawPath(side, fill);
        }
      case Ohaeng.earth:
        // 둥근 네모 바위 + 풀 한 포기
        final body = RRect.fromRectAndRadius(
          Rect.fromLTRB(s * (inset + 0.02), s * (inset + 0.14),
              s * (1 - inset - 0.02), s * (1 - inset)),
          Radius.circular(s * 0.26),
        );
        canvas.drawRRect(body, fill);
        _bottomShade(canvas, body.outerRect, shade);
        // 왼쪽 위 작은 돌 하이라이트
        canvas.drawOval(
          Rect.fromCenter(
              center: Offset(body.left + s * 0.2, body.top + s * 0.14),
              width: s * 0.14,
              height: s * 0.08),
          Paint()..color = p.light.withValues(alpha: 0.7),
        );
        // 풀
        final grass = Paint()
          ..color = const Color(0xFF7FC59A)
          ..strokeWidth = s * 0.03
          ..strokeCap = StrokeCap.round;
        final gx = body.right - s * 0.22;
        final gy = body.top + s * 0.01;
        for (var i = -1; i <= 1; i++) {
          if (look.accessory == 0 && i != 0) continue;
          canvas.drawLine(Offset(gx, gy), Offset(gx + i * s * 0.06, gy - s * 0.1), grass);
        }
      case Ohaeng.metal:
        // 매끈한 구슬 + 별 반짝
        final c = Offset(s / 2, s * (0.5 + inset * 0.3));
        final r = s * (0.5 - inset - 0.03);
        canvas.drawCircle(c, r, fill);
        canvas.drawCircle(c, r, Paint()
          ..shader = RadialGradient(
            center: const Alignment(-0.4, -0.5),
            colors: [p.light.withValues(alpha: 0.9), p.body.withValues(alpha: 0)],
          ).createShader(Rect.fromCircle(center: c, radius: r)));
        _bottomShade(canvas, Rect.fromCircle(center: c, radius: r), shade);
        _star(canvas, Offset(c.dx + r * 0.72, c.dy - r * 0.78), s * 0.1, light..color = p.light);
        if (look.accessory != 0) {
          _star(canvas, Offset(c.dx - r * 0.85, c.dy - r * 0.35), s * 0.06, Paint()..color = p.light);
        }
      case Ohaeng.water:
        // 물방울(위가 뾰족) + 작은 방울
        final l = s * (inset + 0.08), r = s * (1 - inset - 0.08);
        final bottom = s * (1 - inset), tip = s * (inset + 0.02);
        final cx = s / 2;
        final rad = (r - l) / 2;
        final path = Path()
          ..moveTo(cx, tip)
          ..quadraticBezierTo(r, bottom - rad * 1.5, r, bottom - rad)
          ..arcToPoint(Offset(l, bottom - rad), radius: Radius.circular(rad), clockwise: true)
          ..quadraticBezierTo(l, bottom - rad * 1.5, cx, tip)
          ..close();
        canvas.drawPath(path, fill);
        _bottomShade(canvas, Rect.fromLTRB(l, bottom - rad * 2, r, bottom), shade);
        canvas.drawOval(
          Rect.fromCenter(
              center: Offset(cx - rad * 0.45, bottom - rad * 1.35),
              width: s * 0.1,
              height: s * 0.16),
          Paint()..color = p.light.withValues(alpha: 0.8),
        );
        if (look.accessory != 0) {
          canvas.drawCircle(Offset(r + s * 0.02, bottom - rad * 1.9), s * 0.045, fill);
        }
    }
  }

  /// 몸 아래쪽에 살짝 어두운 그림자 — 이게 있어야 납작해 보이지 않는다.
  void _bottomShade(Canvas canvas, Rect body, Paint shade) {
    canvas.save();
    canvas.clipPath(Path()..addOval(body.inflate(body.width * 0.05)));
    canvas.drawOval(
      Rect.fromLTRB(body.left, body.bottom - body.height * 0.22, body.right, body.bottom + body.height * 0.2),
      Paint()..color = shade.color.withValues(alpha: 0.45),
    );
    canvas.restore();
  }

  void _leaf(Canvas canvas, Offset base, double len, double angle, Paint paint) {
    canvas.save();
    canvas.translate(base.dx, base.dy);
    canvas.rotate(angle);
    final leaf = Path()
      ..moveTo(0, 0)
      ..quadraticBezierTo(len * 0.5, -len * 0.55, 0, -len)
      ..quadraticBezierTo(-len * 0.5, -len * 0.55, 0, 0);
    canvas.drawPath(leaf, paint);
    canvas.restore();
  }

  void _star(Canvas canvas, Offset c, double r, Paint paint) {
    final path = Path();
    for (var i = 0; i < 8; i++) {
      final a = -math.pi / 2 + i * math.pi / 4;
      final rr = i.isEven ? r : r * 0.4;
      final pt = c + Offset.fromDirection(a, rr);
      i == 0 ? path.moveTo(pt.dx, pt.dy) : path.lineTo(pt.dx, pt.dy);
    }
    path.close();
    canvas.drawPath(path, paint);
  }

  // ── 얼굴 ────────────────────────────────────────────────

  void _face(Canvas canvas, double s, _Palette p) {
    // 종족마다 얼굴 높이가 조금 다르다(불꽃·물방울은 몸 아래쪽이 넓다).
    final faceY = switch (look.element) {
      Ohaeng.fire || Ohaeng.water => s * 0.66,
      Ohaeng.wood => s * 0.6,
      _ => s * 0.58,
    };
    final eyeDx = s * 0.13;
    final eyeR = s * 0.055;
    final ink = Paint()..color = _ink;

    // 깜빡임: 주기의 마지막 8%에서 감았다 뜬다.
    final blinkT = phase > 0.92 ? (phase - 0.92) / 0.08 : 0.0;
    final open = blinkT == 0 ? 1.0 : (1 - math.sin(blinkT * math.pi)).clamp(0.08, 1.0);

    for (final side in [-1, 1]) {
      final c = Offset(s / 2 + side * eyeDx, faceY);
      switch (look.eyeStyle) {
        case 1:
          // 웃는 눈 ^^
          final arc = Paint()
            ..color = _ink
            ..style = PaintingStyle.stroke
            ..strokeWidth = eyeR * 0.7
            ..strokeCap = StrokeCap.round;
          canvas.drawArc(
            Rect.fromCenter(center: c + Offset(0, eyeR * 0.4), width: eyeR * 2.6, height: eyeR * 2.2 * open),
            math.pi * 1.15,
            math.pi * 0.7,
            false,
            arc,
          );
        case 2:
          // 반달 눈 — 아래가 평평
          canvas.save();
          canvas.clipRect(Rect.fromLTRB(c.dx - eyeR * 2, c.dy - eyeR * 2, c.dx + eyeR * 2, c.dy + eyeR * 0.3));
          canvas.drawOval(
            Rect.fromCenter(center: c, width: eyeR * 2.2, height: eyeR * 2.4 * open),
            ink,
          );
          canvas.restore();
        default:
          canvas.drawOval(
            Rect.fromCenter(center: c, width: eyeR * 2, height: eyeR * 2.3 * open),
            ink,
          );
          if (open > 0.5) {
            canvas.drawCircle(
              c + Offset(-eyeR * 0.3, -eyeR * 0.45),
              eyeR * 0.35,
              Paint()..color = Colors.white.withValues(alpha: 0.9),
            );
          }
      }
      if (sparkle && open > 0.5) {
        _star(canvas, c + Offset(side * eyeR * 1.4, -eyeR * 1.6), eyeR * 0.6,
            Paint()..color = AppTheme.goldSoft);
      }
    }

    // 볼터치
    final blush = Paint()..color = const Color(0xFFF08AA0).withValues(alpha: look.blush);
    for (final side in [-1, 1]) {
      canvas.drawOval(
        Rect.fromCenter(
            center: Offset(s / 2 + side * s * 0.2, faceY + s * 0.09),
            width: s * 0.12,
            height: s * 0.07),
        blush,
      );
    }

    // 입 — 작은 미소
    final mouth = Paint()
      ..color = _ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.028
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      Rect.fromCenter(center: Offset(s / 2, faceY + s * 0.09), width: s * 0.12, height: s * 0.08),
      math.pi * 0.15,
      math.pi * 0.7,
      false,
      mouth,
    );
  }

  @override
  bool shouldRepaint(OhaengPainter old) =>
      old.phase != phase ||
      old.look != look ||
      old.ring != ring ||
      old.dashedRing != dashedRing ||
      old.sparkle != sparkle ||
      old.drawBody != drawBody;
}
