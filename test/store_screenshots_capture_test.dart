// Offline production-widget renders, not device screenshots or golden updates.
// Default: flutter test --no-pub test/store_screenshots_capture_test.dart
// Export also requires --dart-define=EXPORT_STORE_SCREENSHOTS=true,
// --dart-define=STORE_SCREENSHOT_FONT_DIR=<existing temporary font directory>,
// --dart-define=STORE_SCREENSHOT_DIR=<existing approved temporary directory>/raw.
// ignore_for_file: depend_on_referenced_packages
import 'dart:io';
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/ad_service.dart';
import 'package:neowana/core/day_key.dart';
import 'package:neowana/core/inyeon_theme.dart';
import 'package:neowana/core/lang.dart';
import 'package:neowana/core/prefs.dart';
import 'package:neowana/core/record_store.dart';
import 'package:neowana/core/theme.dart';
import 'package:neowana/core/today.dart';
import 'package:neowana/core/seed.dart';
import 'package:neowana/data/birth_date.dart';
import 'package:neowana/data/compatibility.dart';
import 'package:neowana/data/content/relation_reading.dart';
import 'package:neowana/data/content/tarot_deck.dart';
import 'package:neowana/data/day_record.dart';
import 'package:neowana/data/fortune_engine.dart';
import 'package:neowana/data/profile.dart';
import 'package:neowana/data/saju.dart';
import 'package:neowana/screens/compat_screen.dart';
import 'package:neowana/screens/detail_screen.dart';
import 'package:neowana/screens/home_screen.dart';
import 'package:neowana/screens/inyeon/invite_screen.dart';
import 'package:neowana/screens/inyeon/relation_detail_screen.dart';
import 'package:neowana/screens/profile_gate.dart';
import 'package:neowana/screens/record_screen.dart';
import 'package:neowana/screens/root_shell.dart';
import 'package:neowana/screens/saju_screen.dart';
import 'package:neowana/screens/tarot_screen.dart';
import 'package:neowana/widgets/reward_gate.dart';
import 'package:neowana/widgets/mascot.dart';
import 'package:neowana/widgets/share_frame.dart';
import 'package:neowana/widgets/sky_layers.dart';
import 'package:neowana/widgets/tarot_card_view.dart';
import 'package:path/path.dart' as p;

import 'inyeon_directory_test_support.dart';

const _export = bool.fromEnvironment('EXPORT_STORE_SCREENSHOTS');
const _output = String.fromEnvironment('STORE_SCREENSHOT_DIR');
const _fontDir = String.fromEnvironment('STORE_SCREENSHOT_FONT_DIR');
// 일본어 스토어 사진: --dart-define=STORE_SCREENSHOT_LANG=ja (이름·일기도 일본어 fixture).
const _ja = String.fromEnvironment('STORE_SCREENSHOT_LANG') == 'ja';
final _approvedTemp = p.join(Directory.systemTemp.path, 'opencode');
const _me = Profile.fromBirthDate(
  name: _ja ? 'ひかり' : '하늘',
  birth: BirthDate(1990, 3, 22),
  gender: Gender.unspecified,
  birthHour: 9,
  birthCountry: _ja ? BirthCountry.jp : BirthCountry.kr,
);
// 이날 하늘과 '아주 좋은' 궁합(88점)이라 연이의 축하 포즈가 나온다.
const _partner = Profile.fromBirthDate(
  name: _ja ? 'さくら' : '보라',
  birth: BirthDate(1988, 3, 14),
  gender: Gender.unspecified,
);
const _fontFiles = {
  'StoreCaptureEmoji': 'Apple Color Emoji.ttc',
  'StoreCaptureCJK': 'NotoSansCJK-Regular.ttc',
  'StoreCaptureSymbols': 'NotoSansSymbols-Regular-Subsetted.ttf',
};
const _names = {
  'directory.png',
  'detail.png',
  'invite.png',
  'compat.png',
  'home.png',
  'sub.png',
  'saju.png',
  'tarot.png',
  'record.png',
};

const _diaries = _ja
    ? [
        '散歩しながら来週やりたいことを整理した。',
        '友だちの話を最後まで聞いたら、気持ちが落ち着いた。',
        '後回しにしていた本を読んで、静かな夜を過ごした。',
        '小さなことからひとつずつ片づけた一日だった。',
      ]
    : [
        '산책하며 다음 주에 하고 싶은 일을 정리했다.',
        '친구의 이야기를 끝까지 듣고 나니 마음이 편안했다.',
        '미뤄 둔 책을 읽으며 조용한 저녁을 보냈다.',
        '작은 일부터 하나씩 마무리한 하루였다.',
      ];
String _friend(String ko, String ja) => _ja ? ja : ko;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final identity = DirectoryIdentity();
  late DirectoryHarness h;
  Directory? output;

  setUpAll(() async {
    if (_ja) applyLang(AppLang.ja);
    identity.install();
    await DirectoryHarness.loadFonts();
    if (!_export) return;
    // 스토어 사진에는 바탕·타로·마스코트 그림이 들어가야 한다. 기본 테스트는 끈 채로 둔다.
    SkyImages.enabled = true;
    TarotArt.enabled = true;
    ShareArt.enabled = true;
    MascotArt.enabled = true;
    if (!p.isAbsolute(_output) || p.basename(_output) != 'raw') {
      throw StateError(
        'STORE_SCREENSHOT_DIR must be an absolute raw directory',
      );
    }
    final directory = Directory(_output);
    if (!await directory.exists()) {
      throw StateError('The caller must create STORE_SCREENSHOT_DIR first');
    }
    final canonical = await directory.resolveSymbolicLinks();
    final approved = await Directory(_approvedTemp).resolveSymbolicLinks();
    if (!p.isWithin(approved, canonical) || p.basename(canonical) != 'raw') {
      throw StateError('Export is restricted to raw under $_approvedTemp');
    }
    output = Directory(canonical);
    for (final name in _names) {
      if (await FileSystemEntity.type(
            p.join(canonical, name),
            followLinks: false,
          ) !=
          FileSystemEntityType.notFound) {
        throw StateError('Refusing to overwrite $name; use a fresh directory');
      }
    }
    if (!p.isAbsolute(_fontDir) || !await Directory(_fontDir).exists()) {
      throw StateError(
        'Export requires an existing absolute STORE_SCREENSHOT_FONT_DIR',
      );
    }
    final fonts = await Directory(_fontDir).resolveSymbolicLinks();
    if (!p.isWithin(approved, fonts)) {
      throw StateError('Capture fonts must be under $_approvedTemp');
    }
    // Temporary host-compatible fonts, never app assets. Noto supplies CJK
    // and symbols; the macOS host supplies its colour-emoji fallback.
    // Explicit fallback order prevents the widget-test Ahem fallback winning.
    for (final entry in _fontFiles.entries) {
      final file = File(p.join(fonts, entry.value));
      final canonicalFont = await file.resolveSymbolicLinks();
      if (!p.isWithin(fonts, canonicalFont)) {
        throw StateError(
          'Font file must remain inside STORE_SCREENSHOT_FONT_DIR',
        );
      }
      await (FontLoader(
        entry.key,
      )..addFont(file.readAsBytes().then(ByteData.sublistView))).load();
    }
    // Android COLRv1 fonts can load on macOS yet paint nothing. Probe the actual
    // heart glyph before any export; this is not an overlay on production UI.
    final painter = TextPainter(
      text: const TextSpan(
        text: '\u{1F497}',
        style: TextStyle(
          fontFamily: 'StoreCaptureEmoji',
          fontSize: 24,
          color: Colors.white,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final recorder = ui.PictureRecorder();
    painter.paint(Canvas(recorder), Offset.zero);
    final picture = recorder.endRecording();
    final probe = await picture.toImage(64, 64);
    try {
      final pixels = (await probe.toByteData())!;
      final painted = Iterable.generate(64 * 64).any((i) {
        final r = pixels.getUint8(i * 4);
        final g = pixels.getUint8(i * 4 + 1);
        final b = pixels.getUint8(i * 4 + 2);
        return pixels.getUint8(i * 4 + 3) != 0 &&
            ((r - g).abs() > 20 || (g - b).abs() > 20);
      });
      if (!painted) {
        throw StateError(
          'The emoji font loads but cannot paint a coloured heart on '
          'this host. Supply a renderer-compatible emoji font before export.',
        );
      }
    } finally {
      probe.dispose();
      picture.dispose();
      painter.dispose();
    }
  });
  tearDownAll(() {
    InyeonTheme.debugTransform = null;
    return identity.auth.changes.close();
  });

  setUp(() async {
    h = DirectoryHarness(identity, profile: _me);
    await withClock(Clock.fixed(directoryDate), () async {
      await h.install();
      expect(AdService.instance.requestsAllowed.value, isFalse);
      expect(RecordStore.instance.ownerUid, 'actor');
      // Synthetic journal entries, saved through the actual account-scoped API.
      const diaries = _diaries;
      for (var i = 0; i < diaries.length; i++) {
        final date = directoryDate.subtract(Duration(days: i));
        final total = const FortuneEngine().generate(_me, date).total;
        await RecordStore.instance.setDiary(
          dayKey(date),
          diaries[i],
          total: total,
        );
        await RecordStore.instance.setHit(dayKey(date), Hit.values[i % 3]);
      }
      for (final feature in [Prefs.featureDetail, Prefs.featureTarot]) {
        await Prefs.instance.unlock(feature, directoryDate);
      }
      await Prefs.instance.markTarotDrawn(directoryDate);
      await Prefs.instance.rememberPartner(_partner);
    });
    addTearDown(() {
      expect(AdService.instance.requestsAllowed.value, isFalse);
      expect(identity.forbidden, isEmpty);
      expect(identity.events, isEmpty);
      expect(identity.requests, isEmpty);
      expect(
        h.notificationCalls,
        isNot(contains('requestNotificationsPermission')),
      );
      expect(Prefs.instance.activeUid, 'actor');
      expect(Prefs.instance.profile!.toJson(), _me.toJson());
    });
  });

  // Character animations repeat forever. Advance a bounded, reproducible number
  // of frames instead of settling an active production animation.
  Future<void> frames(WidgetTester tester) async {
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    if (_export) {
      // 그림 디코딩은 실제 시계로만 끝난다.
      for (var i = 0; i < 3; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 250)),
        );
        await tester.pump();
      }
    }
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(tester.takeException(), isNull);
  }

  ThemeData captureTheme([ThemeData? base]) {
    final theme = base ?? AppTheme.build();
    final fallback = _export ? _fontFiles.keys.toList() : <String>[];
    ButtonStyle bundledFont(ButtonStyle style) => style.copyWith(
      textStyle: WidgetStateProperty.resolveWith(
        (states) => style.textStyle
            ?.resolve(states)
            ?.copyWith(fontFamily: 'Pretendard', fontFamilyFallback: fallback),
      ),
    );
    // Explicit AppBar/button styles do not inherit ThemeData.fontFamily in
    // tests. Keep production metrics/colors, with the same fallback everywhere.
    return theme.copyWith(
      textTheme: theme.textTheme.apply(fontFamilyFallback: fallback),
      primaryTextTheme: theme.primaryTextTheme.apply(
        fontFamilyFallback: fallback,
      ),
      appBarTheme: theme.appBarTheme.copyWith(
        titleTextStyle: theme.appBarTheme.titleTextStyle!.copyWith(
          fontFamily: 'Pretendard',
          fontFamilyFallback: fallback,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: bundledFont(theme.filledButtonTheme.style!),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: bundledFont(theme.outlinedButtonTheme.style!),
      ),
      textButtonTheme: TextButtonThemeData(
        style: bundledFont(theme.textButtonTheme.style!),
      ),
    );
  }

  Future<void> mount(WidgetTester tester, Widget screen) async {
    await h.finish(tester);
    await tester.pumpWidget(
      ProfileSessionScope(
        session: h.session,
        child: MaterialApp(
          theme: captureTheme(),
          locale: const Locale('ko'),
          supportedLocales: const [Locale('ko')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.noScaling,
              padding: EdgeInsets.zero,
              viewPadding: EdgeInsets.zero,
              viewInsets: EdgeInsets.zero,
            ),
            child: RepaintBoundary(key: h.projectionKey, child: child!),
          ),
          home: screen,
        ),
      ),
    );
    await frames(tester);
  }

  testWidgets('nine store screens use offline production content safely', (
    tester,
  ) async {
    // 인연 화면은 자기 테마를 쓰므로 같은 글꼴 대체 목록을 넣어 준다.
    if (_export) InyeonTheme.debugTransform = captureTheme;
    await withClock(Clock.fixed(directoryDate), () async {
      final captured = <String>{};
      Future<void> capture(String name) async {
        expect(_names, contains(name));
        expect(captured.add(name), isTrue, reason: 'No duplicate exports');
        await frames(tester);
        expect(Today.instance.date, directoryDate);
        expect(clock.now(), directoryDate);
        expect(AdService.instance.requestsAllowed.value, isFalse);
        final context = h.projectionKey.currentContext!;
        final media = MediaQuery.of(context);
        expect(media.size, const Size(390, 844));
        expect(media.padding, EdgeInsets.zero);
        expect(media.viewPadding, EdgeInsets.zero);
        expect(media.viewInsets, EdgeInsets.zero);
        final boundary = context.findRenderObject()! as RenderRepaintBoundary;
        expect(boundary.size, const Size(390, 844));
        expect(boundary.debugNeedsPaint, isFalse);
        if (!_export) return; // No file operations or raster export by default.
        await tester.runAsync(() async {
          final image = await boundary.toImage(pixelRatio: 3);
          try {
            expect(image.width, 1170);
            expect(image.height, 2532);
            final bytes = await image.toByteData(
              format: ui.ImageByteFormat.png,
            );
            final file = File(p.join(output!.path, name));
            await file.create(exclusive: true);
            await file.writeAsBytes(
              bytes!.buffer.asUint8List(
                bytes.offsetInBytes,
                bytes.lengthInBytes,
              ),
              flush: true,
            );
          } finally {
            image.dispose();
          }
        });
      }

      await h.mount(tester, root: true, theme: captureTheme());
      h.snapshots.emit(DirectorySnapshots.links, {
        'peer': directoryLink(directoryPerson(_friend('가람', 'はると'))),
        'narae': directoryLink(
            directoryPerson(_friend('나래', 'ゆい'), year: 1995, month: 4)),
        'dawon': directoryLink(
            directoryPerson(_friend('다온', 'そら'), year: 1991, month: 9)),
      });
      h.snapshots.emit(DirectorySnapshots.contacts, {
        'raon': directoryPerson(_friend('라온', 'みお'), year: 1988, month: 2)
            .toJson(),
      });
      await frames(tester);
      expect(find.byType(RootShell), findsOneWidget);
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.text(tr('{name}님의 운세', {'name': _me.name})), findsOneWidget);
      await capture('home.png');

      final nav = find.byType(NavigationBar);
      await tester.tap(find.descendant(of: nav, matching: find.text(tr('인연'))));
      await frames(tester);
      expect(tester.widget<NavigationBar>(nav).selectedIndex, 1);
      expect(find.text(tr('전체 {n}', {'n': 4})), findsOneWidget);
      expect(find.byKey(const ValueKey('inyeon-map-graph')), findsOneWidget);
      for (final id in ['peer', 'narae', 'dawon', 'contact:raon']) {
        expect(
          // 일본어 이름은 자리 시드가 달라 겹치는 얼굴이 생길 수 있어 존재만 본다.
          _ja
              ? find.byKey(ValueKey('map-person-$id'))
              : find.byKey(ValueKey('map-person-$id')).hitTestable(),
          findsOneWidget,
        );
      }
      h.verifyColors(tester, find.byKey(const ValueKey('inyeon-search')));
      if (_export) {
        // 지도가 아래 탭에 가리지 않게 올려 둔다.
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -140));
        await frames(tester);
      }
      await capture('directory.png');
      if (_export) {
        await tester.drag(find.byType(Scrollable).first, const Offset(0, 600));
        await frames(tester);
      }

      await DirectoryHarness.showList(tester);
      await frames(tester);
      await tester.tap(find.byKey(const ValueKey('person-peer')));
      await frames(tester);
      final detail = tester.widget<RelationDetailScreen>(
        find.byType(RelationDetailScreen),
      );
      expect(detail.me.toJson(), _me.toJson());
      expect(detail.date, directoryDate);
      expect(detail.node.name, _friend('가람', 'はると'));
      expect(detail.node.link!.uid, 'peer');
      expect(
        find.text(detail.node.relation.sector.readingTitle),
        findsOneWidget,
      );
      expect(
        find.text(detail.node.relation.sector.readingAdvice),
        findsOneWidget,
      );
      expect(
        find.text(detail.node.relation.compat.factors.first.text),
        findsNothing,
      );
      expect(
        tester
            .state<ScrollableState>(find.byType(Scrollable).first)
            .position
            .pixels,
        0,
      );
      await capture('detail.png');

      await tester.tap(find.byType(BackButton));
      await frames(tester);
      await tester.tap(find.text(tr('추가')));
      await frames(tester);
      h.allowInviteWrites = true; // Only the mock ABCDEF owner-card refresh.
      await tester.tap(find.text(tr('초대코드로 연결')));
      await frames(tester);
      expect(find.byType(InviteScreen), findsOneWidget);
      expect(
        tester.widget<InviteScreen>(find.byType(InviteScreen)).profile.toJson(),
        _me.toJson(),
      );
      expect(find.text('ABCDEF'), findsOneWidget);
      expect(find.byType(TextField), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty,
      );
      await capture('invite.png');

      await mount(
        tester,
        CompatScreen(profile: _me, date: directoryDate),
      );
      await tester.tap(find.text(_partner.name));
      await frames(tester);
      final compat = compatibilityOf(
        me: _me,
        partner: _partner,
        date: directoryDate,
      );
      expect(compat.tier, FortuneTier.great);
      expect(find.text(tr('이 점수인 이유')), findsOneWidget);
      if (_export) {
        // 점수 카드 아래의 이유와 연이 한마디까지 보이게 올린다.
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -40));
        await frames(tester);
      }
      expect(find.byType(MascotSays).hitTestable(), findsOneWidget);
      await capture('compat.png');

      final fortune = const FortuneEngine().generate(_me, directoryDate);
      await mount(tester, DetailScreen(fortune: fortune, profile: _me));
      expect(find.text(fortune.detail.deepDive), findsOneWidget);
      expect(
        tester.widget<RewardOverlay>(find.byType(RewardOverlay)).unlocked,
        isTrue,
      );
      await capture('sub.png');

      await mount(tester, const SajuScreen(profile: _me));
      expect(_me.birthHour, 9);
      expect(find.textContaining(tr('시 모름')), findsNothing);
      expect(find.textContaining(_ja ? '9時' : '9시'), findsOneWidget);
      expect(find.text(tr('네 기둥')), findsOneWidget);
      await capture('saju.png');

      await mount(tester, const TarotScreen(profile: _me));
      expect(Prefs.instance.canDrawTarot(directoryDate), isFalse);
      expect(find.text(tr('오늘의 세 장')), findsOneWidget);
      expect(find.byType(RewardGate), findsNothing);
      final cards = find.byWidgetPredicate(
        (widget) =>
            widget is Semantics &&
            RegExp(
              _ja
                  ? r'^(過去|現在|未来).+のカード、.+、(正位置|逆位置)$'
                  : r'^(과거|현재|미래).+ 카드, .+, (정방향|역방향)$',
            ).hasMatch(widget.properties.label ?? ''),
      );
      expect(cards, findsNWidgets(3));
      for (final element in cards.evaluate()) {
        expect(
          tester.getRect(find.byWidget(element.widget)).bottom,
          lessThan(844),
        );
      }
      // A revealed card title appears again in its actual interpretation below.
      final firstLabel = tester
          .widget<Semantics>(cards.first)
          .properties
          .label!;
      final firstName = firstLabel.split(_ja ? '、' : ', ')[1];
      expect(find.text(firstName), findsNWidgets(2));
      final firstCard = tarotDeck.singleWhere((card) => card.name == firstName);
      final meaning = firstLabel.endsWith(_ja ? '逆位置' : '역방향')
          ? firstCard.reversed
          : firstCard.upright;
      expect(find.text(meaning).hitTestable(), findsOneWidget);
      await capture('tarot.png');

      await mount(tester, const RecordScreen(profile: _me));
      expect(RecordStore.instance.recentDescending(), hasLength(4));
      expect(find.text(tr('남긴 기록')), findsOneWidget);
      expect(find.text(tr('{n}일', {'n': 4})), findsWidgets);
      expect(find.text(_diaries[0]), findsOneWidget);
      expect(find.text(_diaries[1]), findsOneWidget);
      await capture('record.png');

      expect(captured, unorderedEquals(_names));
      expect(h.notificationCalls, contains('cancelAll'));
      await h.finish(tester);
      expect(h.snapshots.requests, hasLength(2));
      expect(
        h.snapshots.cancellations,
        unorderedEquals([
          DirectorySnapshots.links,
          DirectorySnapshots.contacts,
        ]),
      );
    });
  });
}
