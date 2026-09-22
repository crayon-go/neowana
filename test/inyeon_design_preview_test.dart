import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/data/profile.dart';

import '../tool/design_preview/inyeon_preview.dart';

const exportPreviews = bool.fromEnvironment('EXPORT_INYEON_PREVIEWS');
const output = 'docs/inyeon-stage4';

class _NoHttp extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      throw StateError('Design previews must not make network requests');
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  final mainImages = <InyeonDirection, ui.Image>{};

  setUpAll(() async {
    final fonts = FontLoader('Pretendard');
    for (final weight in ['Regular', 'SemiBold', 'Bold']) {
      fonts.addFont(rootBundle.load('assets/fonts/Pretendard-$weight.otf'));
    }
    await fonts.load();
    await (FontLoader('MaterialIcons')
          ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
        .load();
    if (exportPreviews) {
      expect(Directory('docs').existsSync(), isTrue);
      Directory(output).createSync(recursive: true);
    }
  });

  setUp(() {
    final previous = HttpOverrides.current;
    HttpOverrides.global = _NoHttp();
    final messenger = binding.defaultBinaryMessenger;
    final original = messenger.allMessagesHandler;
    final forbidden = <String>[];
    messenger.allMessagesHandler = (channel, handler, message) {
      if (!channel.startsWith('flutter/')) {
        forbidden.add(channel);
        throw StateError('No native service in preview: $channel');
      }
      return handler != null
          ? handler(message)
          : messenger.delegate.send(channel, message);
    };
    addTearDown(() {
      messenger.allMessagesHandler = original;
      HttpOverrides.global = previous;
      expect(forbidden, isEmpty);
    });
  });

  Future<GlobalKey> open(WidgetTester tester, InyeonDirection direction,
      {Size size = const Size(390, 844),
      double scale = 1,
      PreviewContent content = PreviewContent.people,
      List<PreviewPerson>? people}) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final key = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(
        key: key,
        child: InyeonPreviewApp(
          direction: direction,
          content: content,
          textScale: scale,
          people: people,
        )));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    return key;
  }

  Future<ui.Image?> capture(
      WidgetTester tester, GlobalKey key, String name) async {
    if (!exportPreviews) return null;
    return tester.runAsync(() async {
      final image = await (key.currentContext!.findRenderObject()!
              as RenderRepaintBoundary)
          .toImage(pixelRatio: 1);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      await File('$output/$name.png').writeAsBytes(png!.buffer.asUint8List());
      return image;
    });
  }

  Future<void> reveal(WidgetTester tester, Finder target) async {
    if (target.evaluate().isEmpty) {
      tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position
          .jumpTo(0);
      await tester.pumpAndSettle();
      if (target.evaluate().isEmpty) {
        await tester.scrollUntilVisible(target, 200,
            scrollable: find.byType(Scrollable).first);
      }
    }
    await tester.ensureVisible(target.first);
    await tester.pumpAndSettle();
  }

  for (final direction in InyeonDirection.values) {
    final prefix = direction == InyeonDirection.directory ? 'a' : 'b';
    for (final spec in <(Size, double)>[
      (const Size(390, 844), 1),
      (const Size(320, 640), 1),
      (const Size(430, 932), 1),
      (const Size(320, 640), 2),
      (const Size(768, 1024), 1),
    ]) {
      testWidgets('$prefix list and detail ${spec.$1} text ${spec.$2}',
          (tester) async {
        final key =
            await open(tester, direction, size: spec.$1, scale: spec.$2);
        if (spec.$1.width == 390) {
          final image = await capture(tester, key, '$prefix-main');
          if (image != null) mainImages[direction] = image;
        } else if (spec.$2 == 2) {
          (await capture(tester, key, '$prefix-large'))?.dispose();
          await reveal(tester, find.byKey(const ValueKey('person-seoyeon')));
          (await capture(tester, key, '$prefix-large-list'))?.dispose();
        }
        await reveal(tester, find.byKey(const ValueKey('person-doyun')));
        expect(find.byKey(const ValueKey('person-doyun')).hitTestable(),
            findsOneWidget);
        expect(tester.takeException(), isNull);
        await reveal(tester, find.byKey(const ValueKey('person-seoyeon')));
        await tester.tap(find.byKey(const ValueKey('person-seoyeon')));
        await tester.pumpAndSettle();
        expect(find.text('관계 해석'), findsOneWidget);
        expect(find.text('김서연'), findsOneWidget);
        if (spec.$1.width == 390) {
          (await capture(tester, key, '$prefix-detail'))?.dispose();
        } else if (spec.$2 == 2) {
          (await capture(tester, key, '$prefix-large-detail'))?.dispose();
        }
        await reveal(tester, find.text('점수 계산 기준'));
        await tester.tap(find.text('점수 계산 기준'));
        await tester.pumpAndSettle();
        await reveal(tester, find.text('광고 후 상세 해석 보기'));
        await tester.tap(find.text('광고 후 상세 해석 보기'));
        await tester.pumpAndSettle();
        expect(find.textContaining('실제 광고는 요청하거나'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets(
        '$prefix search and connection filters are real local interactions',
        (tester) async {
      await open(tester, direction);
      await reveal(tester, find.text('직접 등록'));
      await tester.tap(find.text('직접 등록'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('person-seoyeon')), findsNothing);
      expect(find.byKey(const ValueKey('person-subin')), findsOneWidget);
      await reveal(tester, find.byKey(const ValueKey('name-search')));
      await tester.enterText(find.byKey(const ValueKey('name-search')), '없는이름');
      await tester.pumpAndSettle();
      await reveal(tester, find.text('검색 결과가 없어요'));
      expect(find.text('검색 결과가 없어요'), findsOneWidget);
      await reveal(tester, find.byKey(const ValueKey('name-search')));
      await tester.enterText(find.byKey(const ValueKey('name-search')), '수빈');
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('person-subin')), findsOneWidget);
      expect(find.byKey(const ValueKey('person-doyun')), findsNothing);
    });

    for (final content in [PreviewContent.empty, PreviewContent.error]) {
      testWidgets('$prefix ${content.name} at narrow large text',
          (tester) async {
        final key = await open(tester, direction,
            size: const Size(320, 640), scale: 2, content: content);
        (await capture(tester, key, '$prefix-${content.name}'))?.dispose();
        final label = content == PreviewContent.empty ? '인연 추가' : '다시 시도';
        await reveal(tester, find.text(label));
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
        if (content == PreviewContent.empty) {
          expect(find.text('지인 직접 등록'), findsOneWidget);
          expect(find.text('초대코드로 연결'), findsOneWidget);
        } else {
          await reveal(tester, find.byKey(const ValueKey('person-seoyeon')));
          expect(find.byKey(const ValueKey('person-seoyeon')), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('$prefix long names wrap and expose actionable semantics',
        (tester) async {
      final semantics = tester.ensureSemantics();
      try {
        await open(tester, direction,
            size: const Size(320, 640),
            scale: 2,
            people: [
              PreviewPerson(
                  'long',
                  Profile(
                      name: '가나다라마바사아자차카타',
                      birth: DateTime(1990, 1, 1),
                      gender: Gender.unspecified),
                  connected: true),
            ]);
        await reveal(tester, find.byKey(const ValueKey('person-long')));
        expect(find.text('가나다라마바사아자차카타'), findsWidgets);
        final node =
            tester.getSemantics(find.byKey(const ValueKey('person-long')));
        expect(
            node.getSemanticsData().hasAction(ui.SemanticsAction.tap), isTrue);
        expect(tester.takeException(), isNull);
      } finally {
        semantics.dispose();
      }
    });

    test('$prefix text and control colors meet normal-text contrast', () {
      final colors = previewTheme(direction).colorScheme;
      double contrast(Color a, Color b) {
        final x = a.computeLuminance();
        final y = b.computeLuminance();
        return (math.max(x, y) + .05) / (math.min(x, y) + .05);
      }

      for (final pair in [
        (colors.onSurface, colors.surface),
        (colors.onSurfaceVariant, colors.surface),
        (colors.onSurfaceVariant, colors.surfaceContainer),
        (colors.primary, colors.surface),
        (colors.onPrimary, colors.primary),
      ]) {
        expect(contrast(pair.$1, pair.$2), greaterThanOrEqualTo(4.5));
      }
    });
  }

  tearDownAll(() async {
    if (exportPreviews && mainImages.length == 2) {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.drawColor(const Color(0xFFE8EEF1), BlendMode.src);
      void label(String value, Offset at, double size, {bool bold = false}) {
        final text = TextPainter(
            textDirection: TextDirection.ltr,
            text: TextSpan(
              text: value,
              style: TextStyle(
                  fontFamily: 'Pretendard',
                  fontSize: size,
                  fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
                  color: const Color(0xFF22343F)),
            ))
          ..layout(maxWidth: 390);
        text.paint(canvas, at);
      }

      label('인연 탭 · 두 가지 방향', const Offset(32, 25), 26, bold: true);
      label('A  밝은 목록형', const Offset(32, 78), 18, bold: true);
      label('B  남색 요약형', const Offset(462, 78), 18, bold: true);
      canvas.drawImage(mainImages[InyeonDirection.directory]!,
          const Offset(32, 112), Paint());
      canvas.drawImage(mainImages[InyeonDirection.briefing]!,
          const Offset(462, 112), Paint());
      label('이름과 짧은 해석을 빠르게 찾기', const Offset(32, 978), 16);
      label('한 사람의 해석을 먼저 읽기', const Offset(462, 978), 16);
      label('가상 인물 · 실제 Flutter 렌더 · 운영 화면 미변경', const Offset(32, 1020), 13);
      final picture = recorder.endRecording();
      final image = await picture.toImage(884, 1060);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      await File('$output/comparison.png')
          .writeAsBytes(png!.buffer.asUint8List());
      image.dispose();
      picture.dispose();
    }
    for (final image in mainImages.values) {
      image.dispose();
    }
  });
}
