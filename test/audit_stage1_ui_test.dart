// Offline rendering audit. No main(), FirebaseBoot, or AdService initialization.
// PNG/JSON artifacts are opt-in and never written into the repository:
// flutter test --no-pub --dart-define=AUDIT_STAGE1_SCREENSHOTS=true \
//   test/audit_stage1_ui_test.dart
@Tags(['audit-stage1'])
library;

import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/day_key.dart';
import 'package:neowana/core/prefs.dart';
import 'package:neowana/core/record_store.dart';
import 'package:neowana/core/theme.dart';
import 'package:neowana/core/today.dart';
import 'package:neowana/data/day_record.dart';
import 'package:neowana/data/profile.dart';
import 'package:neowana/data/relation_role.dart';
import 'package:neowana/data/remote/connection_repo.dart';
import 'package:neowana/data/remote/contact_repo.dart';
import 'package:neowana/data/saju.dart';
import 'package:neowana/data/saju_card.dart';
import 'package:neowana/screens/compat_screen.dart';
import 'package:neowana/screens/home_screen.dart';
import 'package:neowana/screens/inyeon/relation_detail_screen.dart';
import 'package:neowana/screens/onboarding_screen.dart';
import 'package:neowana/screens/record_screen.dart';
import 'package:neowana/screens/saju_screen.dart';
import 'package:neowana/screens/tarot_screen.dart';
import 'package:neowana/screens/zodiac_screen.dart';
import 'package:neowana/widgets/relation_map.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _screenshots = bool.fromEnvironment('AUDIT_STAGE1_SCREENSHOTS');
final _artifactParent = Directory.systemTemp.path;

class _NoHttp extends HttpOverrides {
  final attempts = <String>[];

  @override
  HttpClient createHttpClient(SecurityContext? context) {
    attempts.add('HttpClient');
    throw StateError('UI audit forbids all HTTP clients');
  }
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  final reports = <Map<String, Object?>>[];
  Directory? artifacts;
  final profile = Profile(
    name: '가상민수',
    birth: DateTime(1990, 3, 22),
    birthHour: 9,
    gender: Gender.male,
  );
  final partner = Profile(
    name: '가상서연',
    birth: DateTime(1993, 7, 15),
    gender: Gender.female,
  );
  final date = DateTime(2026, 9, 19);
  final me = SajuCard.of(profile);
  final nodes = <MapNode>[
    for (var i = 0; i < 14; i++)
      (() {
        final card = SajuCard(
          name: '가상친구${i + 1}',
          gan: Gan.values[i % Gan.values.length],
          yearZhi: Zhi.values[i % Zhi.values.length],
          elementCounts: const [2, 2, 2, 1, 1],
        );
        return MapNode(
          id: 'audit-link-$i',
          name: card.name,
          card: card,
          relation: dailyRelationOf(
            me: me,
            other: card,
            pairKey: 'audit-link-$i',
            date: date,
          ),
          link: LinkPerson(uid: 'audit-link-$i', name: card.name, card: card),
          changed: i == 0,
        );
      })(),
  ];
  final contact = MapNode(
    id: 'contact:audit-only',
    name: partner.name,
    card: SajuCard.of(partner),
    relation: dailyRelationOf(
      me: me,
      other: SajuCard.of(partner),
      pairKey: 'audit-contact',
      date: date,
    ),
    isContact: true,
    contact: ManualContact(id: 'audit-only', profile: partner),
  );

  setUpAll(() async {
    // FontLoader uses the real bundled OTFs, not Flutter test's Ahem font.
    final fonts = FontLoader('Pretendard');
    for (final weight in ['Regular', 'SemiBold', 'Bold']) {
      fonts.addFont(rootBundle.load('assets/fonts/Pretendard-$weight.otf'));
    }
    await fonts.load();
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icons.load();
    if (_screenshots) {
      expect(Directory(_artifactParent).existsSync(), isTrue);
      artifacts =
          Directory(_artifactParent).createTempSync('stage1-ui-offline-');
      debugPrint('AUDIT_ARTIFACTS=${artifacts!.path}');
    }
  });

  setUp(() {
    // Register only the Dart implementation; every native call is intercepted.
    AndroidFlutterLocalNotificationsPlugin.registerWith();
  });

  tearDownAll(() {
    if (artifacts != null) {
      File('${artifacts!.path}/report.json').writeAsStringSync(
        const JsonEncoder.withIndent('  ').convert({
          'font': 'Pretendard Regular/SemiBold/Bold + MaterialIcons',
          'dateForExplicitInputs': dayKey(date),
          'dateForTodaySingleton': Today.instance.key,
          'platform': 'headless Flutter widget test; Android theme; DPR 1',
          'limitations': [
            'No Firebase, login, ads, sharing, deletion, or desktop interaction.',
            'RelationMap is the real widget in an audit Scaffold, not the authenticated map screen.',
            'No OS keyboard, system bars, native plugins, or device accessibility validation.',
            'Home, record and tarot use the same fixed audit date through clock injection.',
            'RenderFlex diagnostics do not detect all clipping or overlapping labels.',
            'AppBar title style has no font family in AppTheme; the harness assigns Pretendard only to that style to replace Ahem.',
            'Unbundled emoji/Hanja fallback glyphs are not representative of a device.',
          ],
          'scenarios': reports,
        }),
      );
    }
  });

  const scenarios = [
    'home',
    'record',
    'record_empty',
    'onboarding',
    'onboarding_edit',
    'saju',
    'compat_picker',
    'compat_result',
    'compat_unlocked',
    'tarot',
    'tarot_revealed',
    'tarot_unlocked',
    'zodiac',
    'zodiac_star',
    'relation_link',
    'relation_unlocked',
    'relation_contact',
    'map_empty',
    'map_five',
    'map_crowded',
  ];
  for (final size in [const Size(360, 800), const Size(320, 640)]) {
    for (final scale in [1.0, 2.0]) {
      for (final scenario in scenarios) {
        final id =
            '${scenario}_${size.width.toInt()}x${size.height.toInt()}_text$scale';
        testWidgets(
            id,
            (tester) => withClock(Clock.fixed(date), () async {
                  Today.instance.refresh();
                  tester.view
                    ..physicalSize = size
                    ..devicePixelRatio = 1;
                  addTearDown(tester.view.reset);
                  final messenger = binding.defaultBinaryMessenger;
                  final oldMessages = messenger.allMessagesHandler;
                  final oldHttp = HttpOverrides.current;
                  final noHttp = _NoHttp();
                  HttpOverrides.global = noHttp;
                  final forbiddenChannels = <String>[];
                  final notificationCalls = <String>[];
                  const notificationChannel = MethodChannel(
                      'dexterous.com/flutter/local_notifications');
                  messenger.setMockMethodCallHandler(notificationChannel,
                      (call) async {
                    notificationCalls.add(call.method);
                    // Only initialization/permission refusal/cancellation, never scheduling.
                    expect([
                      'initialize',
                      'requestNotificationsPermission',
                      'cancelAll'
                    ], contains(call.method));
                    return call.method == 'requestNotificationsPermission'
                        ? false
                        : true;
                  });
                  messenger.allMessagesHandler = (channel, handler, message) {
                    if (channel.startsWith('flutter/') ||
                        channel == notificationChannel.name) {
                      return handler != null
                          ? handler(message)
                          : messenger.delegate.send(channel, message);
                    }
                    forbiddenChannels.add(channel);
                    throw StateError(
                        'UI audit blocked platform channel: $channel');
                  };
                  addTearDown(() {
                    messenger.allMessagesHandler = oldMessages;
                    messenger.setMockMethodCallHandler(
                        notificationChannel, null);
                    HttpOverrides.global = oldHttp;
                    Today.instance.cancelMidnightTick();
                    expect(forbiddenChannels, isEmpty);
                    expect(noHttp.attempts, isEmpty);
                  });

                  SharedPreferences.setMockInitialValues(
                      {'notify_enabled': false});
                  await Prefs.init();
                  await RecordStore.init();
                  await Prefs.instance.saveProfile(profile);
                  await Prefs.instance.rememberPartner(partner);
                  if (scenario != 'record_empty') {
                    for (var i = 1; i <= 7; i++) {
                      final key = dayKey(
                          Today.instance.date.subtract(Duration(days: i)));
                      await RecordStore.instance.setHit(
                          key, Hit.values[i % Hit.values.length],
                          total: 70 + i);
                      await RecordStore.instance
                          .setDiary(key, '합성 기록 $i: 산책하며 마음을 정리했어요.');
                    }
                  }
                  if (scenario.endsWith('unlocked') ||
                      scenario == 'relation_contact') {
                    for (final feature in [
                      Prefs.featureCompat,
                      Prefs.featureTarot,
                      Prefs.featureRelation
                    ]) {
                      await Prefs.instance.unlock(feature, date);
                      await Prefs.instance.unlock(feature, Today.instance.date);
                    }
                  }

                  final overflows = <Map<String, Object?>>[];
                  final originalError = FlutterError.onError!;
                  var phase = 'initial';
                  FlutterError.onError = (details) {
                    final message = details.exceptionAsString();
                    final match = RegExp(
                            r'^A RenderFlex overflowed by ([\d.]+) pixels on the (right|bottom)\.$')
                        .firstMatch(message);
                    if (phase != 'teardown' &&
                        details.exception is FlutterError &&
                        details.library == 'rendering library' &&
                        match != null) {
                      final diagnostics = details.toString();
                      final source = RegExp(r'lib/[a-z_/]+\.dart:\d+:\d+')
                          .firstMatch(diagnostics)
                          ?.group(0);
                      overflows.add({
                        'phase': phase,
                        'source': source,
                        'pixels': double.parse(match[1]!),
                        'edge': match[2],
                        'diagnostics': diagnostics,
                      });
                    } else {
                      // Non-overflow exceptions remain real test failures.
                      originalError(details);
                    }
                  };
                  addTearDown(() => FlutterError.onError = originalError);
                  final boundaryKey = GlobalKey();
                  final appTheme = AppTheme.build();
                  // AppTheme's AppBar TextStyle has no family and bypasses textTheme.
                  // Supply the audit font, not Ahem, without changing sizes or layout.
                  final auditTheme = appTheme.copyWith(
                    appBarTheme: appTheme.appBarTheme.copyWith(
                      titleTextStyle: appTheme.appBarTheme.titleTextStyle!
                          .copyWith(fontFamily: 'Pretendard'),
                    ),
                  );
                  MapNode? tapped;
                  final Widget screen;
                  if (scenario.startsWith('map_')) {
                    screen = Scaffold(
                      appBar: AppBar(title: const Text('인연 지도 · 합성 데이터')),
                      body: ListView(padding: Sp.pageInsets, children: [
                        RelationMap(
                          centerLabel: profile.name,
                          centerCard: me,
                          nodes: scenario == 'map_empty'
                              ? const []
                              : scenario == 'map_five'
                                  ? [
                                      for (final i in [0, 2, 4, 6, 8]) nodes[i]
                                    ]
                                  : nodes,
                          onTapNode: (node) => tapped = node,
                          idle: false,
                        ),
                      ]),
                    );
                  } else {
                    screen = switch (scenario) {
                      'home' => HomeScreen(onProfileChanged: () {}),
                      'record' ||
                      'record_empty' =>
                        RecordScreen(profile: profile),
                      'onboarding' => OnboardingScreen(onDone: () {}),
                      'onboarding_edit' =>
                        OnboardingScreen(initial: profile, onDone: () {}),
                      'saju' => SajuScreen(profile: profile),
                      'compat_picker' ||
                      'compat_result' ||
                      'compat_unlocked' =>
                        CompatScreen(profile: profile, date: date),
                      'tarot' ||
                      'tarot_revealed' ||
                      'tarot_unlocked' =>
                        TarotScreen(profile: profile),
                      'zodiac' ||
                      'zodiac_star' =>
                        ZodiacScreen(profile: profile, date: date),
                      _ => RelationDetailScreen(
                          me: profile,
                          node: scenario == 'relation_contact'
                              ? contact
                              : nodes.first,
                          date: date),
                    };
                  }

                  Future<void> capture(String suffix) async {
                    if (artifacts == null) return;
                    final boundary = boundaryKey.currentContext!
                        .findRenderObject()! as RenderRepaintBoundary;
                    await tester.runAsync(() async {
                      final image = await boundary.toImage(pixelRatio: 1);
                      try {
                        expect(image.width, size.width.toInt());
                        expect(image.height, size.height.toInt());
                        final png = await image.toByteData(
                            format: ui.ImageByteFormat.png);
                        await File('${artifacts!.path}/${id}_$suffix.png')
                            .writeAsBytes(png!.buffer.asUint8List());
                      } finally {
                        image.dispose();
                      }
                    });
                  }

                  try {
                    await tester.pumpWidget(RepaintBoundary(
                      key: boundaryKey,
                      child: MaterialApp(
                        theme: auditTheme,
                        debugShowCheckedModeBanner: false,
                        locale: const Locale('ko'),
                        supportedLocales: const [Locale('ko')],
                        localizationsDelegates:
                            GlobalMaterialLocalizations.delegates,
                        builder: (context, child) => MediaQuery(
                          data: MediaQuery.of(context)
                              .copyWith(textScaler: TextScaler.linear(scale)),
                          child: child!,
                        ),
                        home: screen,
                      ),
                    ));
                    // Bounded pumps allow real infinite character animations without hanging.
                    await tester.pump(const Duration(seconds: 3));
                    await tester.pump(const Duration(milliseconds: 100));
                    expect(find.byWidget(screen), findsOneWidget);
                    final screenContext = tester.element(find.byWidget(screen));
                    expect(MediaQuery.sizeOf(screenContext), size);
                    expect(MediaQuery.textScalerOf(screenContext).scale(10),
                        10 * scale);
                    expect(
                        Theme.of(screenContext).textTheme.bodyLarge!.fontFamily,
                        'Pretendard');

                    phase = 'interaction';
                    if (scenario == 'compat_result' ||
                        scenario == 'compat_unlocked') {
                      await tester.scrollUntilVisible(
                          find.text(partner.name), 200,
                          scrollable: find.byType(Scrollable).first);
                      await tester.ensureVisible(find.text(partner.name));
                      expect(find.text(partner.name).hitTestable(),
                          findsOneWidget);
                      await tester.tap(find.text(partner.name));
                      await tester.pump();
                      await tester.pump(const Duration(seconds: 1));
                      expect(find.byTooltip('다른 상대'), findsOneWidget);
                    }
                    if (scenario == 'tarot_revealed' ||
                        scenario == 'tarot_unlocked') {
                      for (var i = 0; i < 3; i++) {
                        final back = find.text('✦').first;
                        await tester.ensureVisible(back);
                        await tester.tap(back);
                        await tester.pump();
                        await tester.pump(const Duration(milliseconds: 600));
                      }
                      tester
                          .state<ScrollableState>(find.byType(Scrollable).first)
                          .position
                          .jumpTo(0);
                      await tester.pump();
                      expect(find.text('오늘의 세 장'), findsOneWidget);
                      expect(Prefs.instance.canDrawTarot(Today.instance.date),
                          isFalse);
                    }
                    if (scenario == 'zodiac_star') {
                      await tester.tap(find.text('별자리 운세'));
                      await tester.pump();
                      await tester.pump(const Duration(seconds: 1));
                      expect(find.text('내 별자리 · 양자리'), findsOneWidget);
                    }
                    if (scenario == 'map_five') {
                      for (final sector in RelationSector.values) {
                        expect(find.text(sector.title), findsOneWidget);
                      }
                      for (final i in [0, 2, 4, 6, 8]) {
                        expect(find.text(nodes[i].name), findsOneWidget);
                      }
                      await tester.tap(find.text(nodes.first.name));
                      expect(tapped, same(nodes.first));
                    }
                    final scroll = tester
                        .state<ScrollableState>(find.byType(Scrollable).first)
                        .position;
                    scroll.jumpTo(0);
                    await tester.pump(const Duration(milliseconds: 100));
                    await capture('top');

                    // Flex overflow is not a collision detector. Record actual text box
                    // intersections separately, rather than calling a crowded map clean.
                    final mapLabelOverlaps = <String>[];
                    if (scenario.startsWith('map_')) {
                      final labels = <String, Rect>{
                        for (final sector in RelationSector.values)
                          sector.title: tester.getRect(find.text(sector.title)),
                        for (final node in nodes)
                          if (find.text(node.name).evaluate().isNotEmpty)
                            node.name: tester.getRect(find.text(node.name)),
                        if (find
                            .textContaining('명은 자리가 좁아')
                            .evaluate()
                            .isNotEmpty)
                          'hidden-node notice':
                              tester.getRect(find.textContaining('명은 자리가 좁아')),
                      };
                      final entries = labels.entries.toList();
                      for (var i = 0; i < entries.length; i++) {
                        for (var j = i + 1; j < entries.length; j++) {
                          if (entries[i].value.overlaps(entries[j].value)) {
                            mapLabelOverlaps
                                .add('${entries[i].key} / ${entries[j].key}');
                          }
                        }
                      }
                    }

                    phase = 'scroll';
                    var steps = 0;
                    final capturedSources = <Object?>{};
                    // Visit lazy children with overlapping viewports, including all 30 record rows.
                    while (
                        scroll.pixels < scroll.maxScrollExtent && steps < 160) {
                      scroll.jumpTo((scroll.pixels + size.height * .65)
                          .clamp(0, scroll.maxScrollExtent));
                      await tester.pump();
                      await tester.pump(const Duration(milliseconds: 950));
                      for (final source
                          in overflows.map((o) => o['source']).toSet()) {
                        if (capturedSources.add(source)) {
                          await capture('finding${capturedSources.length}');
                        }
                      }
                      steps++;
                    }
                    expect(steps, lessThan(160),
                        reason: 'Scroll audit must reach the end');
                    expect(scroll.extentAfter, 0);
                    await capture('bottom');
                    expect(tester.takeException(), isNull);
                    expect(forbiddenChannels, isEmpty);
                    expect(noHttp.attempts, isEmpty);
                    reports.add({
                      'id': id,
                      'screen': screen.runtimeType.toString(),
                      'width': size.width,
                      'height': size.height,
                      'textScale': scale,
                      'scrollSteps': steps,
                      'overflows': overflows,
                      'renderFlexStatus': overflows.isEmpty
                          ? 'none observed'
                          : 'overflow detected',
                      'mapLabelBoxIntersections': mapLabelOverlaps,
                      'forbiddenChannels': forbiddenChannels,
                      'httpAttempts': noHttp.attempts,
                      'mockNotifications': notificationCalls,
                    });
                    debugPrint(
                        'AUDIT $id: ${overflows.length} overflow(s), $steps scroll steps');
                    for (final overflow in overflows) {
                      debugPrint(
                          '  ${overflow['source']} ${overflow['edge']} ${overflow['pixels']}px (${overflow['phase']})');
                    }
                    if (mapLabelOverlaps.isNotEmpty) {
                      debugPrint(
                          '  MAP_LABEL_INTERSECTIONS: ${mapLabelOverlaps.length}');
                    }
                    // Stage 10 removes the remaining characterized flex overflows.
                    // Map-label intersections above remain a separate limitation.
                    expect(overflows, isEmpty,
                        reason: 'RenderFlex overflow in $id');
                  } finally {
                    phase = 'teardown';
                    await tester.pumpWidget(const SizedBox.shrink());
                    await tester.pump(const Duration(seconds: 4));
                  }
                }));
      }
    }
  }
}
