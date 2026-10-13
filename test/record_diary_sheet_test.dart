import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/record_store.dart';
import 'package:neowana/core/lang.dart';
import 'package:neowana/core/theme.dart';
import 'package:neowana/widgets/diary_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'record_test_support.dart';

void main() {
  tearDown(() => SharedPreferences.setMockInitialValues({}));

  for (final lang in AppLang.values) {
    testWidgets('diary stays usable with keyboard and large text in $lang', (
      tester,
    ) async {
      applyLang(lang);
      addTearDown(() => applyLang(AppLang.ko));
      tester.view
        ..physicalSize = const Size(320, 640)
        ..devicePixelRatio = 1
        ..viewInsets = const FakeViewPadding(bottom: 280);
      addTearDown(tester.view.reset);
      String? saved;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showDiarySheet(
                  context,
                  title: tr('한 줄 기록'),
                  onSave: (text) async => saved = text,
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.enterText(find.byType(TextField), '기억하고 싶은 하루');
      final save = find.widgetWithText(FilledButton, tr('저장하기'));
      await tester.ensureVisible(save);
      await tester.pumpAndSettle();
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(saved, '기억하고 싶은 하루');
      expect(find.byType(TextField), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  for (final throws in [false, true]) {
    testWidgets(
      'save ${throws ? 'throw' : 'false'} retains draft and retries',
      (tester) async {
        final fake = RecordPreferencesFake({})..install();
        await RecordStore.init();
        final gate = Completer<bool>();
        fake.beforeWrite = (_, __) => gate.future;
        String? returned;
        var completed = false;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () async {
                    returned = await showDiarySheet(
                      context,
                      title: 'Fixture diary',
                      initial: 'original',
                      onSave: (text) =>
                          RecordStore.instance.setDiary('20260101', text),
                    );
                    completed = true;
                  },
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'my unsaved draft');
        await tester.tap(find.byType(FilledButton));
        await tester.pump();
        expect(completed, isFalse);
        expect(
          tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
          isNull,
        );
        expect(
          tester.widget<TextField>(find.byType(TextField)).readOnly,
          isTrue,
        );
        // Back, barrier taps, and drag must not lose a pending draft.
        await tester.binding.handlePopRoute();
        await tester.tapAt(const Offset(5, 5));
        await tester.pump();
        expect(find.byType(TextField), findsOneWidget);
        if (throws) {
          gate.completeError(StateError('fake persistence error'));
        } else {
          gate.complete(false);
        }
        await tester.pumpAndSettle();
        expect(completed, isFalse);
        expect(find.textContaining('다시 시도해 주세요.'), findsOneWidget);
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller!.text,
          'my unsaved draft',
        );
        expect(RecordStore.instance.get('20260101'), isNull);
        expect(await fake.persisted('records_v1'), isNull);
        fake.beforeWrite = null;
        await tester.tap(find.byType(FilledButton));
        await tester.pumpAndSettle();
        expect(find.byType(TextField), findsNothing);
        expect(returned, 'my unsaved draft');
        expect(completed, isTrue);
        expect(RecordStore.instance.get('20260101')!.diary, 'my unsaved draft');
      },
    );
  }

  testWidgets('optional callback preserves return-only caller contract', (
    tester,
  ) async {
    String? returned;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                returned = await showDiarySheet(
                  context,
                  title: 'Fixture diary',
                );
              },
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(returned, '');
    expect(find.byType(TextField), findsNothing);
  });
}
