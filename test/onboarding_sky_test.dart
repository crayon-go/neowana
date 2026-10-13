import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/prefs.dart';
import 'package:neowana/core/theme.dart';
import 'package:neowana/data/profile.dart';
import 'package:neowana/data/saju.dart';
import 'package:neowana/screens/onboarding_screen.dart';
import 'package:neowana/widgets/inyeon_sky.dart';
import 'package:neowana/widgets/ohaeng_character.dart';
import 'package:neowana/widgets/onboarding_sky.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _pump(WidgetTester tester, {double scale = 1}) async {
  tester.view
    ..physicalSize = const Size(780, 1600)
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.build(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: const Scaffold(
        body: Padding(padding: EdgeInsets.all(24), child: OnboardingSky()),
      ),
    ),
  );
}

void main() {
  tearDown(() => InyeonMotion.debugStill = true);

  testWidgets('움직임이 꺼져 있으면 처음부터 다섯 캐릭터가 다 나와 있고 가만히 있다', (tester) async {
    await _pump(tester);
    final characters = tester.widgetList<OhaengCharacter>(
      find.byType(OhaengCharacter),
    );
    expect(characters.map((c) => c.element), Ohaeng.values);
    for (final c in characters) {
      expect(c.animate, isFalse);
    }
    for (final o in tester.widgetList<Opacity>(
      find.descendant(
        of: find.byType(OnboardingSky),
        matching: find.byType(Opacity),
      ),
    )) {
      expect(o.opacity, 1);
    }
    expect(tester.hasRunningAnimations, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('움직임이 켜져 있으면 캐릭터가 왼쪽부터 차례로 나타난다', (tester) async {
    InyeonMotion.debugStill = false;
    await _pump(tester);
    double opacityOf(int i) => tester
        .widget<Opacity>(
          find
              .ancestor(
                of: find.byType(OhaengCharacter).at(i),
                matching: find.byType(Opacity),
              )
              .first,
        )
        .opacity;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(
      [for (var i = 0; i < 5; i++) opacityOf(i)],
      everyElement(0),
      reason: '달이 뜨는 동안은 아직 아무도 없다',
    );
    await tester.pump(const Duration(milliseconds: 1700));
    final midway = [for (var i = 0; i < 5; i++) opacityOf(i)];
    expect(midway.first, greaterThan(midway.last));
    expect(midway.first, greaterThan(0));
    await tester.pump(OnboardingSky.duration);
    expect([for (var i = 0; i < 5; i++) opacityOf(i)], everyElement(1));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('글씨를 키워도 예외가 없다', (tester) async {
    await _pump(tester, scale: 1.3);
    expect(tester.takeException(), isNull);
  });

  testWidgets('첫 화면에는 오프닝이 있고, 정보 수정 화면에는 없다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.runAsync(Prefs.init);
    tester.view
      ..physicalSize = const Size(780, 2400)
      ..devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(),
        home: OnboardingScreen(onDone: () {}),
      ),
    );
    await tester.pump();
    expect(find.byType(OnboardingSky), findsOneWidget);
    expect(find.text('나의 오늘,\n우리의 궁합은?'), findsOneWidget);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(),
        home: OnboardingScreen(
          initial: Profile(
            name: '하늘',
            birth: DateTime(1994, 8, 9),
            gender: Gender.unspecified,
          ),
          onDone: () {},
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(OnboardingSky), findsNothing);
  });
}
