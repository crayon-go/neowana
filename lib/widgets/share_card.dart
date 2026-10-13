import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:share_plus/share_plus.dart';

import '../core/analytics.dart';
import '../core/auth_service.dart';
import '../core/firebase_boot.dart';
import '../core/kakao_share.dart';
import '../core/lang.dart';
import '../core/prefs.dart';
import '../core/theme.dart';
import 'ui.dart';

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

/// 카카오톡 카드용으로 뜬다. 카카오톡은 세로가 가로의 4/3을 넘는 그림의 위아래를
/// 잘라 보여 주므로, 긴 카드는 양옆에 바탕색을 덧대 비율을 맞춘다.
Future<(Uint8List, Size)?> captureForKakao(GlobalKey boundaryKey) async {
  final boundary = boundaryKey.currentContext?.findRenderObject();
  if (boundary is! RenderRepaintBoundary || !boundary.attached) return null;
  final card = await boundary.toImage(pixelRatio: 2.5);
  try {
    final w = card.width.toDouble();
    final h = card.height.toDouble();
    final width = h > w * 4 / 3 ? h * 3 / 4 : w;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawColor(AppTheme.ink, BlendMode.src);
    canvas.drawImage(card, Offset((width - w) / 2, 0), Paint());
    final picture = recorder.endRecording();
    final framed = await picture.toImage(width.round(), h.round());
    picture.dispose();
    try {
      final bytes = await framed.toByteData(format: ui.ImageByteFormat.png);
      if (bytes == null) return null;
      return (
        bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
        Size(width, h),
      );
    } finally {
      framed.dispose();
    }
  } finally {
    card.dispose();
  }
}

/// 공유될 이미지를 바텀시트로 먼저 보여주고, 그 카드를 그대로 떠서 공유한다.
///
/// 화면의 점수는 `ScoreRing`처럼 움직이므로 바로 뜨면 반쯤 찬 게이지가 나간다.
/// 공유용 정지 카드를 따로 그려 보여주는 편이 안전하고, 무엇이 나가는지도 보인다.
/// [type]은 이용 통계의 고정 라벨이다(이름·생일을 넣지 않는다).
Future<void> showSharePreview(
  BuildContext context, {
  required Widget card,
  required String fileName,
  required FutureOr<String> text,
  required String type,
  String? footnote,
  String? title,
}) {
  // Future는 시트의 첫 프레임보다 먼저 실패할 수 있다. 위젯을 지금 만들어
  // 오류 처리를 즉시 연결한다(빌더가 호출될 때까지 기다리지 않는다).
  final sheet = SharePreviewSheet(
    card: card,
    fileName: fileName,
    text: text,
    type: type,
    footnote: footnote,
    title: title,
  );
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => sheet,
  );
}

class SharePreviewSheet extends StatefulWidget {
  SharePreviewSheet({
    super.key,
    required this.card,
    required this.fileName,
    required this.text,
    required this.type,
    this.footnote,
    this.title,
  }) : _preparedText = _prepareText(text);

  static Future<String?> _prepareText(FutureOr<String> text) =>
      Future<String>.value(text)
          .timeout(const Duration(seconds: 12))
          .then<String?>(
            (value) => value,
            onError: (Object _, StackTrace __) => null,
          );

  final Future<String?> _preparedText;

  final Widget card;

  /// 시트 맨 위 문구. 기념일처럼 '공유'보다 '축하'가 먼저인 때 바꾼다.
  /// 비우면 '이 이미지로 공유해요'.
  final String? title;
  final String fileName;

  /// 초대코드처럼 서버에서 받아야 하는 값이 있으면 시트를 연 뒤에 채워진다.
  final FutureOr<String> text;
  final String type;

  /// 이미지 밖에서 알려야 할 것(링크에 무엇이 담기는지 등).
  final String? footnote;

  @override
  State<SharePreviewSheet> createState() => _SharePreviewSheetState();
}

class _SharePreviewSheetState extends State<SharePreviewSheet> {
  final _cardKey = GlobalKey();
  final _buttonKey = GlobalKey();
  bool _sharing = false;
  late final Prefs _prefs;
  late final String? _uid;
  late final Future<String?> _text;

  /// 카카오톡이 깔려 있으면 카드 메시지 버튼을 먼저 보인다.
  bool _kakao = false;

  @override
  void initState() {
    super.initState();
    // 시트가 열린 계정에 묶는다. 누르기 전 계정이 바뀌어도 옛 카드를 보내지 않는다.
    _prefs = Prefs.instance;
    _uid = _prefs.activeUid;
    // 버튼을 누르기 전에 Future가 실패해도 처리한다. 공유 시트를 켜 둔 채
    // 초대코드 응답을 기다리다가 무한 대기하는 일도 없도록 한다.
    _text = widget._preparedText.then((text) {
      if (text == null && mounted) setState(() => _notice = _textFailure);
      return text;
    });
    KakaoShare.available()
        .then((ok) {
          if (mounted && ok) setState(() => _kakao = true);
        })
        .catchError((Object _) {});
  }

  String get _textFailure => tr('공유 내용을 준비하지 못했어요. 창을 닫고 다시 열어 주세요.');

  bool _isCurrent(Prefs prefs, String? uid) {
    try {
      return mounted &&
          identical(prefs, Prefs.instance) &&
          prefs.activeUid == uid &&
          (!FirebaseBoot.ready || AuthService.instance.user?.uid == uid);
    } catch (_) {
      return false;
    }
  }

  Future<void> _shareKakao() async {
    if (_sharing || !_isCurrent(_prefs, _uid)) return;
    setState(() {
      _sharing = true;
      _notice = null;
    });
    var sent = false;
    try {
      final text = await _text;
      if (!_isCurrent(_prefs, _uid)) return;
      if (text == null) {
        setState(() => _notice = _textFailure);
        return;
      }
      final shot = await captureForKakao(_cardKey);
      final message = KakaoMessage.fromShareText(text, imageSize: shot?.$2);
      if (!_isCurrent(_prefs, _uid)) return;
      if (message != null && shot != null) {
        await KakaoShare.send(message, image: shot.$1);
        sent = true;
      }
    } catch (_) {
      // 아래에서 안내한다.
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
    if (!mounted || !_isCurrent(_prefs, _uid)) return;
    if (sent) {
      Analytics.share(widget.type);
      Navigator.pop(context);
      return;
    }
    setState(() {
      _sharing = false;
      _notice = tr('카카오톡으로 보내지 못했어요. 다른 앱으로 공유해 주세요.');
    });
  }

  // 시트 뒤의 스낵바는 가려지므로 안내는 시트 안에 쓴다.
  String? _notice;

  Future<void> _share() async {
    if (_sharing || !_isCurrent(_prefs, _uid)) return;
    bool isCurrent() => _isCurrent(_prefs, _uid);

    final box = _buttonKey.currentContext?.findRenderObject();
    final origin = box is RenderBox && box.attached && box.hasSize
        ? box.localToGlobal(Offset.zero) & box.size
        : null;
    setState(() {
      _sharing = true;
      _notice = null;
    });
    ShareOutcome outcome;
    try {
      final text = await _text;
      if (!isCurrent()) return;
      if (text == null) {
        setState(() => _notice = _textFailure);
        return;
      }
      outcome = await shareBoundaryImage(
        boundaryKey: _cardKey,
        fileName: widget.fileName,
        text: text,
        sharePositionOrigin: origin,
        isCurrent: isCurrent,
      );
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
    if (!isCurrent()) return;
    if (outcome == ShareOutcome.shared) Analytics.share(widget.type);
    if (!mounted) return;
    if (outcome == ShareOutcome.shared) {
      Navigator.pop(context);
      return;
    }
    setState(() {
      _sharing = false;
      _notice = switch (outcome) {
        ShareOutcome.failed => tr('이미지를 만들거나 공유하지 못했어요. 잠시 후 다시 시도해 주세요.'),
        ShareOutcome.unconfirmed => tr('공유 결과를 확인할 수 없어요. 선택한 앱에서 확인해 주세요.'),
        _ => null,
      };
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.88,
        ),
        child: Padding(
          padding: sheetInsets,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(widget.title ?? tr('이 이미지로 공유해요'), style: t.titleMedium),
              const SizedBox(height: Sp.lg),
              Flexible(
                child: SingleChildScrollView(
                  child: RepaintBoundary(key: _cardKey, child: widget.card),
                ),
              ),
              if (widget.footnote != null) ...[
                const SizedBox(height: Sp.md),
                Footnote(widget.footnote!, center: true),
              ],
              if (_notice != null) ...[
                const SizedBox(height: Sp.md),
                Text(
                  _notice!,
                  style: t.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.error,
                  ),
                ),
              ],
              const SizedBox(height: Sp.xl),
              if (_kakao) ...[
                FilledButton.icon(
                  key: const ValueKey('share-kakao'),
                  onPressed: _sharing ? null : _shareKakao,
                  icon: _sharing
                      ? const ButtonSpinner()
                      : const Icon(Icons.chat_bubble_rounded, size: 20),
                  label: Text(_sharing ? tr('만드는 중…') : tr('카카오톡으로 보내기')),
                ),
                const SizedBox(height: Sp.sm),
                OutlinedButton.icon(
                  key: _buttonKey,
                  onPressed: _sharing ? null : _share,
                  icon: const Icon(
                    Icons.ios_share_rounded,
                    size: 20,
                    color: AppTheme.gold,
                  ),
                  label: Text(
                    tr('다른 앱으로 공유'),
                    style: const TextStyle(color: AppTheme.gold),
                  ),
                ),
              ] else
                FilledButton.icon(
                  key: _buttonKey,
                  onPressed: _sharing ? null : _share,
                  icon: _sharing
                      ? const ButtonSpinner()
                      : const Icon(Icons.ios_share_rounded, size: 20),
                  label: Text(_sharing ? tr('만드는 중…') : tr('공유하기')),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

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
          appName,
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
