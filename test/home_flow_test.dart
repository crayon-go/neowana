import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/day_key.dart';
import 'package:neowana/core/lang.dart';
import 'package:neowana/core/prefs.dart';
import 'package:neowana/core/record_store.dart';
import 'package:neowana/core/theme.dart';
import 'package:neowana/core/today.dart';
import 'package:neowana/data/birth_date.dart';
import 'package:neowana/data/profile.dart';
import 'package:neowana/screens/compat_screen.dart';
import 'package:neowana/screens/home_screen.dart';
import 'package:neowana/screens/onboarding_screen.dart';
import 'package:neowana/screens/root_shell.dart';
import 'package:neowana/screens/saju_screen.dart';
import 'package:neowana/screens/tarot_screen.dart';
import 'package:neowana/widgets/mascot.dart';
import 'package:neowana/widgets/sky_layers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'record_test_support.dart';

const _profile = Profile.fromBirthDate(
  name: '하늘',
  birth: BirthDate(1990, 3, 22),
  gender: Gender.unspecified,
);

void main() {
  setUpAll(() async {
    for (final family in ['Pretendard', 'MaterialIcons']) {
      final loader = FontLoader(family);
      if (family == 'Pretendard') {
        for (final weight in ['Regular', 'SemiBold', 'Bold']) {
          loader.addFont(
            rootBundle.load('assets/fonts/Pretendard-$weight.otf'),
          );
        }
      } else {
        loader.addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
      }
      await loader.load();
    }
  });
  setUp(() async {
    SharedPreferences.setMockInitialValues({'notify_enabled': false});
    await Prefs.init();
    await RecordStore.init();
    await Prefs.instance.saveProfile(_profile);
  });
  tearDown(() => applyLang(AppLang.ko));

  Future<void> mount(
    WidgetTester tester, {
    double scale = 1,
    Widget? home,
    GlobalKey? captureKey,
  }) async {
    tester.view
      ..physicalSize = scale == 1 ? const Size(390, 844) : const Size(320, 640)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final base = AppTheme.build();
    // Explicit button/AppBar styles use native fallback on devices. The test
    // renderer has only Ahem, so use the bundled font for those styles as well.
    ButtonStyle font(ButtonStyle style) => style.copyWith(
      textStyle: WidgetStateProperty.resolveWith(
        (states) => style.textStyle
            ?.resolve(states)
            ?.copyWith(fontFamily: 'Pretendard'),
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: base.copyWith(
          appBarTheme: base.appBarTheme.copyWith(
            titleTextStyle: base.appBarTheme.titleTextStyle!.copyWith(
              fontFamily: 'Pretendard',
            ),
          ),
          filledButtonTheme: FilledButtonThemeData(
            style: font(base.filledButtonTheme.style!),
          ),
          outlinedButtonTheme: OutlinedButtonThemeData(
            style: font(base.outlinedButtonTheme.style!),
          ),
          textButtonTheme: TextButtonThemeData(
            style: font(base.textButtonTheme.style!),
          ),
        ),
        locale: L.current.locale,
        supportedLocales: AppLang.values.map((lang) => lang.locale),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            disableAnimations: true,
            textScaler: TextScaler.linear(scale),
          ),
          child: RepaintBoundary(key: captureKey, child: child!),
        ),
        home: home ?? RootShell(onProfileChanged: () {}),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder homeScroll() => find
      .descendant(
        of: find.byType(HomeScreen),
        matching: find.byType(Scrollable),
      )
      .first;

  for (final lang in AppLang.values) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('home shortcuts open real screens at $scale in $lang', (
        tester,
      ) async {
        applyLang(lang);
        await mount(tester, scale: scale);
        final shortcuts = find.byKey(const ValueKey('home-shortcuts'));
        expect(tester.takeException(), isNull, reason: 'Home layout');
        for (final entry in [
          (tr('타로'), TarotScreen),
          (tr('궁합'), CompatScreen),
          (tr('내 사주'), SajuScreen),
        ]) {
          final button = find.descendant(
            of: shortcuts,
            matching: find.text(entry.$1),
          );
          expect(
            button.hitTestable(),
            findsOneWidget,
            reason: 'Main features are visible without scrolling',
          );
          await tester.tap(button);
          await tester.pumpAndSettle();
          expect(find.byType(entry.$2), findsOneWidget);
          await tester.tap(find.byType(BackButton));
          await tester.pumpAndSettle();
        }
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 3));
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('home diary retries failed save and stays in sync with records', (
    tester,
  ) async {
    final fake = RecordPreferencesFake({'notify_enabled': false})..install();
    await Prefs.init();
    await RecordStore.init();
    await Prefs.instance.saveProfile(_profile);
    await mount(tester);
    await tester.scrollUntilVisible(
      find.text('한 줄 남기기'),
      400,
      scrollable: homeScroll(),
    );
    await tester.tap(find.text('한 줄 남기기'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '친구와 산책한 하루');
    fake.beforeWrite = (key, _) => key != 'records_v1';
    await tester.tap(find.text('저장하기'));
    await tester.pumpAndSettle();
    expect(find.textContaining('내용을 유지했으니'), findsOneWidget);
    expect(find.text('친구와 산책한 하루'), findsOneWidget);
    expect(RecordStore.instance.get(Today.instance.key), isNull);
    fake.beforeWrite = null;
    await tester.tap(find.text('저장하기'));
    await tester.pumpAndSettle();
    expect(find.text('기록 수정하기'), findsOneWidget);
    expect(RecordStore.instance.get(Today.instance.key)!.diary, '친구와 산책한 하루');

    // 기록 탭에서 편집한 것처럼 저장소가 바뀌어도 홈 요약이 즉시 갱신된다.
    await RecordStore.instance.setDiary(dayKey(Today.instance.date), '수정한 하루');
    await tester.pumpAndSettle();
    expect(find.text('수정한 하루'), findsOneWidget);
    expect(find.text('친구와 산책한 하루'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3));
  });

  // Optional visual review of production widgets, without live SDKs or golden updates.
  // flutter test --dart-define=EXPORT_HOME_REVIEW=true test/home_flow_test.dart
  testWidgets('capture home and onboarding for visual review', (tester) async {
    SkyImages.enabled = true;
    MascotArt.enabled = true;
    addTearDown(() {
      SkyImages.enabled = false;
      MascotArt.enabled = false;
    });
    final key = GlobalKey();
    Future<void> capture(String name) async {
      for (var i = 0; i < 4; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 200)),
        );
        await tester.pump();
      }
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 2);
        try {
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          final parent = Directory('${Directory.systemTemp.path}/opencode');
          if (!await parent.exists()) {
            throw StateError('Review directory missing');
          }
          await File(
            '${parent.path}/neowana-review-$name.png',
          ).writeAsBytes(bytes!.buffer.asUint8List());
        } finally {
          image.dispose();
        }
      });
      expect(tester.takeException(), isNull);
    }

    await mount(tester, captureKey: key);
    await capture('home');
    await tester.scrollUntilVisible(
      find.text('한 줄 남기기'),
      400,
      scrollable: homeScroll(),
    );
    await capture('diary');
    await tester.pumpWidget(const SizedBox());
    await mount(
      tester,
      captureKey: key,
      home: OnboardingScreen(onDone: () {}),
    );
    await capture('onboarding');
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3));
  }, skip: !const bool.fromEnvironment('EXPORT_HOME_REVIEW'));
}
