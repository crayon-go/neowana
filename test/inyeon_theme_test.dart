import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/inyeon_theme.dart';
import 'package:neowana/screens/login_screen.dart';
import 'package:neowana/widgets/ui.dart';

void main() {
  test('approved palette has normal-text contrast on both surfaces', () {
    final scheme = InyeonTheme.build().colorScheme;
    for (final pair in [
      (scheme.onSurface, scheme.surface),
      (scheme.onSurfaceVariant, scheme.surface),
      (scheme.onSurfaceVariant, scheme.surfaceContainer),
      (scheme.primary, scheme.surface),
      (scheme.onPrimary, scheme.primary),
    ]) {
      final a = pair.$1.computeLuminance();
      final b = pair.$2.computeLuminance();
      expect((math.max(a, b) + .05) / (math.min(a, b) + .05),
          greaterThanOrEqualTo(4.5));
    }
  });

  testWidgets('Inyeon input labels grow with large text rather than clip',
      (tester) async {
    tester.view
      ..physicalSize = const Size(320, 640)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
        theme: InyeonTheme.build(),
        home: Scaffold(
          body: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(2)),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(children: [
                  const FieldLabel('이름 또는 별명', required: true),
                  TappableField(text: '2000년 윤12월 30일', onTap: () {}),
                  Row(children: [
                    SegmentChip(label: '양력', selected: true, onTap: () {}),
                    SegmentChip(label: '음력', selected: false, onTap: () {})
                  ]),
                ]),
              )),
        )));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(TappableField)).height, greaterThan(56));
  });

  testWidgets('login reached from Inyeon is readable at 320 and text scale 2',
      (tester) async {
    tester.view
      ..physicalSize = const Size(320, 640)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
        theme: InyeonTheme.build(),
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2)),
            child: child!),
        home: const LoginScreen()));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('이메일로 계속하기'), 180,
        scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text('이메일로 계속하기'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('비밀번호 재설정'), 180,
        scrollable: find.byType(Scrollable).first);
    expect(find.widgetWithText(TextField, '이메일'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
