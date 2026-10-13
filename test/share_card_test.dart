import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/widgets/share_card.dart';
import 'package:neowana/core/prefs.dart';
import 'package:neowana/core/kakao_share.dart';
import 'package:neowana/core/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:share_plus/share_plus.dart';
// ignore: depend_on_referenced_packages
import 'package:share_plus_platform_interface/share_plus_platform_interface.dart'
    show SharePlatform;

class _SharePlatform extends SharePlatform {
  final calls = <ShareParams>[];
  ShareResultStatus status = ShareResultStatus.success;

  @override
  Future<ShareResult> share(ShareParams params) async {
    calls.add(params);
    return ShareResult('mock', status);
  }
}

class _Image extends Fake implements ui.Image {
  _Image({this.fail = false});
  final bool fail;
  bool disposed = false;

  @override
  Future<ByteData?> toByteData({
    ui.ImageByteFormat format = ui.ImageByteFormat.rawRgba,
  }) async {
    if (fail) throw StateError('mock encoding failure');
    return null;
  }

  @override
  void dispose() => disposed = true;
}

class _CaptureBoundary extends SingleChildRenderObjectWidget {
  const _CaptureBoundary({super.key, required this.capture})
    : super(child: const SizedBox(width: 80, height: 40));

  final Future<ui.Image> Function() capture;

  @override
  RenderRepaintBoundary createRenderObject(BuildContext context) =>
      _CaptureRenderBoundary(capture);
}

class _CaptureRenderBoundary extends RenderRepaintBoundary {
  _CaptureRenderBoundary(this.capture);
  final Future<ui.Image> Function() capture;

  @override
  Future<ui.Image> toImage({double pixelRatio = 1}) => capture();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final platform = _SharePlatform();
  final originalPlatform = SharePlatform.instance;
  const fallbackOrigin = Rect.fromLTWH(20, 100, 80, 40);

  setUpAll(() => SharePlatform.instance = platform);
  tearDownAll(() => SharePlatform.instance = originalPlatform);
  setUp(() {
    platform.calls.clear();
    platform.status = ShareResultStatus.success;
  });

  Future<void> preview(WidgetTester tester, FutureOr<String> text) async {
    SharedPreferences.setMockInitialValues({});
    await Prefs.init();
    KakaoShare.debugAvailable = () async => false;
    addTearDown(() => KakaoShare.debugAvailable = null);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(),
        home: Scaffold(
          body: SharePreviewSheet(
            card: const SizedBox(width: 100, height: 100),
            fileName: 'test',
            text: text,
            type: 'test',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('text failure before the sheet first frame is handled', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await Prefs.init();
    final text = Completer<String>();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showSharePreview(
                context,
                card: const SizedBox(height: 100),
                fileName: 'early',
                text: text.future,
                type: 'test',
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    expect(find.byType(SharePreviewSheet), findsNothing);
    text.completeError(StateError('failed before builder runs'));
    await tester.idle();
    expect(tester.takeException(), isNull);
    await tester.pumpAndSettle();
    expect(find.textContaining('공유 내용을 준비하지 못했어요'), findsOneWidget);
    expect(platform.calls, isEmpty);
  });

  testWidgets('failed text before tapping is handled and button recovers', (
    tester,
  ) async {
    final text = Completer<String>();
    await preview(tester, text.future);
    text.completeError(StateError('invite unavailable'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.textContaining('공유 내용을 준비하지 못했어요'), findsOneWidget);
    await tester.tap(find.text('공유하기'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNotNull,
    );
    expect(find.text('만드는 중…'), findsNothing);
    expect(platform.calls, isEmpty);
  });

  testWidgets('pending text times out without launching native sharing', (
    tester,
  ) async {
    final text = Completer<String>();
    await preview(tester, text.future);
    await tester.tap(find.text('공유하기'));
    await tester.pump();
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    await tester.pump(const Duration(seconds: 13));
    await tester.pumpAndSettle();
    expect(find.textContaining('공유 내용을 준비하지 못했어요'), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNotNull,
    );
    text.complete('late text');
    await tester.pumpAndSettle();
    expect(platform.calls, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('sheet cannot adopt account switched before share tap', (
    tester,
  ) async {
    await preview(tester, 'old account card');
    await Prefs.instance.activateAccount('another');
    await tester.tap(find.text('공유하기'));
    await tester.pumpAndSettle();
    expect(platform.calls, isEmpty);
    expect(find.text('만드는 중…'), findsNothing);
  });

  testWidgets('text completion after closing the sheet has no side effects', (
    tester,
  ) async {
    final text = Completer<String>();
    await preview(tester, text.future);
    await tester.tap(find.text('공유하기'));
    await tester.pumpWidget(const SizedBox());
    text.completeError(StateError('late failure'));
    await tester.pumpAndSettle();
    expect(platform.calls, isEmpty);
    expect(tester.takeException(), isNull);
  });

  Future<ShareOutcome> share(
    GlobalKey key, {
    Rect origin = fallbackOrigin,
    bool Function()? isCurrent,
  }) => shareBoundaryImage(
    boundaryKey: key,
    fileName: 'card',
    text: 'Visible test card',
    sharePositionOrigin: origin,
    isCurrent: isCurrent ?? () => true,
  );

  Future<Rect> paint(
    WidgetTester tester,
    GlobalKey key, {
    Future<ui.Image> Function()? capture,
  }) async {
    final buttonKey = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              if (capture == null)
                RepaintBoundary(
                  key: key,
                  child: const SizedBox(
                    width: 80,
                    height: 40,
                    child: ColoredBox(color: Colors.blue, child: Text('Card')),
                  ),
                )
              else
                _CaptureBoundary(key: key, capture: capture),
              OutlinedButton(
                key: buttonKey,
                onPressed: () {},
                child: const Text('Share'),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    return tester.getRect(find.byKey(buttonKey));
  }

  testWidgets('missing boundary fails without sharing', (tester) async {
    expect(await share(GlobalKey()), ShareOutcome.failed);
    expect(platform.calls, isEmpty);
  });

  testWidgets('visible boundary sends memory PNG and actual button origin', (
    tester,
  ) async {
    final key = GlobalKey();
    final origin = await paint(tester, key);
    expect(
      await tester.runAsync(() => share(key, origin: origin)),
      ShareOutcome.shared,
    );
    final params = platform.calls.single;
    expect(params.sharePositionOrigin, origin);
    expect(origin.isEmpty, isFalse);
    expect(params.fileNameOverrides, ['card.png']);
    expect(params.text, 'Visible test card');
    final file = params.files!.single;
    expect(file.mimeType, 'image/png');
    final bytes = await file.readAsBytes();
    expect(bytes.take(8), [137, 80, 78, 71, 13, 10, 26, 10]);
    final header = ByteData.sublistView(bytes);
    expect(header.getUint32(16), 240);
    expect(header.getUint32(20), 120);
  });

  testWidgets('dismissed and unavailable remain distinct', (tester) async {
    final key = GlobalKey();
    await paint(tester, key);
    for (final status in [
      ShareResultStatus.dismissed,
      ShareResultStatus.unavailable,
    ]) {
      platform.status = status;
      expect(
        await tester.runAsync(() => share(key)),
        status == ShareResultStatus.dismissed
            ? ShareOutcome.dismissed
            : ShareOutcome.unconfirmed,
      );
    }
    expect(platform.calls, hasLength(2));
  });

  testWidgets('invalid scope at entry or any await aborts silently', (
    tester,
  ) async {
    final key = GlobalKey();
    await paint(tester, key);
    // Entry, capture, encoding, immediately before share, and share result.
    for (var invalidAt = 1; invalidAt <= 5; invalidAt++) {
      platform.calls.clear();
      var checks = 0;
      expect(
        await tester.runAsync(
          () => share(key, isCurrent: () => ++checks < invalidAt),
        ),
        ShareOutcome.dismissed,
      );
      expect(platform.calls, hasLength(invalidAt == 5 ? 1 : 0));
    }
  });

  testWidgets('capture errors fail without sharing', (tester) async {
    final key = GlobalKey();
    await paint(
      tester,
      key,
      capture: () async => throw StateError('mock capture failure'),
    );
    expect(await tester.runAsync(() => share(key)), ShareOutcome.failed);
    expect(platform.calls, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('null or throwing PNG encoding always disposes image', (
    tester,
  ) async {
    for (final fail in [false, true]) {
      final image = _Image(fail: fail);
      final key = GlobalKey();
      await paint(tester, key, capture: () async => image);
      expect(await tester.runAsync(() => share(key)), ShareOutcome.failed);
      expect(image.disposed, isTrue);
    }
    expect(platform.calls, isEmpty);
    expect(tester.takeException(), isNull);
  });
}
