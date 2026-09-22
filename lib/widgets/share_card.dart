import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:share_plus/share_plus.dart';

import '../core/theme.dart';

/// 화면에 그려진 카드를 이미지로 떠서 공유 시트에 넘긴다.
///
/// 화면 밖(offstage)에 따로 렌더해서 캡처하는 방법도 있지만, 보이지 않는
/// 위젯은 레이아웃이 확정되지 않아 빈 이미지가 나오는 함정이 많다. 그래서
/// **화면에 실제로 보이는 카드를** [RepaintBoundary]로 감싸 그대로 뜬다.
/// 사용자가 공유하기 전에 무엇이 공유될지 미리 보는 이점도 있다.
///
/// 공유는 마케팅 장치이므로 **절대 광고로 막지 않는다.**
Future<ShareOutcome> shareBoundaryImage({
  required GlobalKey boundaryKey,
  required String fileName,
  required String text,
  required Rect? sharePositionOrigin,
  required bool Function() isCurrent,
}) async {
  try {
    if (!isCurrent()) return ShareOutcome.dismissed;
    final boundary = boundaryKey.currentContext?.findRenderObject();
    if (boundary is! RenderRepaintBoundary ||
        !boundary.attached ||
        sharePositionOrigin == null ||
        sharePositionOrigin.isEmpty ||
        !sharePositionOrigin.isFinite) {
      return ShareOutcome.failed;
    }

    // 3배로 떠야 카카오톡이 다시 압축해도 글자가 뭉개지지 않는다.
    final image = await boundary.toImage(pixelRatio: 3);
    final ByteData? bytes;
    try {
      if (!isCurrent()) return ShareOutcome.dismissed;
      bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      if (!isCurrent()) return ShareOutcome.dismissed;
    } finally {
      image.dispose();
    }
    if (bytes == null) return ShareOutcome.failed;

    // 네이티브 임시 파일은 share_plus가 관리한다.
    final params = ShareParams(
      files: [
        XFile.fromData(
          bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
          mimeType: 'image/png',
        ),
      ],
      fileNameOverrides: ['$fileName.png'],
      text: text,
      sharePositionOrigin: sharePositionOrigin,
    );
    if (!isCurrent()) return ShareOutcome.dismissed;
    final result = await SharePlus.instance.share(params);
    if (!isCurrent()) return ShareOutcome.dismissed;
    return switch (result.status) {
      ShareResultStatus.success => ShareOutcome.shared,
      ShareResultStatus.dismissed => ShareOutcome.dismissed,
      ShareResultStatus.unavailable => ShareOutcome.unconfirmed,
    };
  } catch (_) {
    // 공유 시트가 없는 기기, 캡처 실패, 디스크 가득 — 어느 쪽이든
    // 화면이 죽는 것보다 안내 문구가 낫다.
    return isCurrent() ? ShareOutcome.failed : ShareOutcome.dismissed;
  }
}

enum ShareOutcome { shared, dismissed, unconfirmed, failed }

/// 공유 이미지 하단 워터마크.
///
/// 이미지 한 장이 카카오톡 대화방을 돌아다닐 때 앱 이름이 없으면 유입이 0이다.
/// 캡처 영역 안에 들어가야 하므로 카드 내부에 둔다.
class ShareWatermark extends StatelessWidget {
  const ShareWatermark({super.key});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Text('🌙', style: TextStyle(fontSize: 12)),
        const SizedBox(width: 5),
        Text(
          '너와 나의 운세',
          style: TextStyle(
            color: AppTheme.goldSoft.withValues(alpha: 0.75),
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.3,
          ),
        ),
      ],
    );
  }
}
