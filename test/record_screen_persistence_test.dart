import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/ad_service.dart';
import 'package:neowana/core/day_key.dart';
import 'package:neowana/core/prefs.dart';
import 'package:neowana/core/record_store.dart';
import 'package:neowana/core/today.dart';
import 'package:neowana/data/day_record.dart';
import 'package:neowana/data/profile.dart';
import 'package:neowana/screens/record_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'record_test_support.dart';

void main() {
  final profile = Profile(
    name: 'fixture',
    birth: DateTime(2001, 6, 15),
    gender: Gender.unspecified,
  );

  tearDown(() => SharedPreferences.setMockInitialValues({}));

  final diaryField = find.descendant(
      of: find.byType(BottomSheet), matching: find.byType(TextField));
  final saveDiary = find.descendant(
      of: find.byType(BottomSheet), matching: find.byType(FilledButton));

  testWidgets('record screen displays and edits the saved score snapshot',
      (tester) async {
    expect(AdService.instance.requestsAllowed.value, isFalse);
    final key = Today.instance.key;
    final fake = RecordPreferencesFake({
      'records_v1': jsonEncode({
        key: {'d': 'saved diary', 't': 1},
      }),
    })
      ..install();
    await RecordStore.init();
    await tester.pumpWidget(MaterialApp(home: RecordScreen(profile: profile)));
    expect(find.text('저장된 총운 1점'), findsOneWidget);
    await tester.tap(find.text('saved diary'));
    await tester.pumpAndSettle();
    await tester.enterText(diaryField, 'keep this draft');
    fake.beforeWrite = (_, __) => false;
    await tester.tap(saveDiary);
    await tester.pumpAndSettle();
    expect(diaryField, findsOneWidget);
    expect(tester.widget<TextField>(diaryField).controller!.text,
        'keep this draft');
    expect(find.textContaining('다시 시도해 주세요.'), findsOneWidget);
    expect(RecordStore.instance.get(key)!.diary, 'saved diary');
    fake.beforeWrite = null;
    await tester.tap(saveDiary);
    await tester.pumpAndSettle();
    expect(diaryField, findsNothing);
    expect(find.text('keep this draft'), findsOneWidget);
    expect(find.text('저장된 총운 1점'), findsOneWidget);
    expect(RecordStore.instance.get(key)!.total, 1);
    await tester.pumpWidget(const SizedBox());
  });

  for (final backupSucceeds in [false, true]) {
    testWidgets('recovery notice reflects persisted backup=$backupSucceeds',
        (tester) async {
      expect(AdService.instance.requestsAllowed.value, isFalse);
      final fake = RecordPreferencesFake({'records_v1': '{broken'})..install();
      fake.beforeWrite = (_, __) => backupSucceeds;
      await RecordStore.init();
      await tester
          .pumpWidget(MaterialApp(home: RecordScreen(profile: profile)));
      expect(find.textContaining('일부 기록을 읽지 못했습니다.'), findsOneWidget);
      expect(find.textContaining('원본은 보관되어 있습니다.'),
          backupSucceeds ? findsOneWidget : findsNothing);
      expect(find.textContaining('저장을 중단했습니다.'),
          backupSucceeds ? findsNothing : findsOneWidget);
      expect(await fake.persisted('records_recovery_v1'),
          backupSucceeds ? '{broken' : isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('failed hit shows an error without answering; retry succeeds',
      (tester) async {
    expect(AdService.instance.requestsAllowed.value, isFalse);
    final key = dayKey(Today.instance.date.subtract(const Duration(days: 1)));
    final fake = RecordPreferencesFake({
      'records_v1': jsonEncode({
        key: {'d': 'yesterday diary', 't': 42},
      }),
    })
      ..install();
    await RecordStore.init();
    fake.beforeWrite = (_, __) => false;
    await tester.pumpWidget(MaterialApp(home: RecordScreen(profile: profile)));
    await tester.ensureVisible(find.text('평가하기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('평가하기'));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(
        of: find.byType(SimpleDialog), matching: find.text(Hit.yes.label)));
    await tester.pumpAndSettle();
    expect(RecordStore.instance.get(key)!.hit, isNull);
    expect(RecordStore.instance.get(key)!.diary, 'yesterday diary');
    expect(RecordStore.instance.changes.value, 0);
    expect(find.text('평가하기'), findsOneWidget);
    expect(find.text('기록을 저장하지 못했습니다. 다시 시도해 주세요.'), findsOneWidget);
    expect(tester.takeException(), isNull);
    fake.beforeWrite = null;
    await tester.tap(find.text('평가하기'));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(
        of: find.byType(SimpleDialog), matching: find.text(Hit.yes.label)));
    await tester.pumpAndSettle();
    expect(RecordStore.instance.get(key)!.hit, Hit.yes);
    expect(RecordStore.instance.get(key)!.diary, 'yesterday diary');
    expect(RecordStore.instance.get(key)!.total, 42);
    expect(RecordStore.instance.changes.value, 1);
    expect(find.text('${Hit.yes.label} · 평가 수정'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('diary opened in A saves only to A after B becomes active',
      (tester) async {
    expect(AdService.instance.requestsAllowed.value, isFalse);
    final key = Today.instance.key;
    final aKey = Prefs.storageKey('records_v1', 'A');
    final bKey = Prefs.storageKey('records_v1', 'B');
    final bRaw = jsonEncode({
      key: {'d': 'B diary', 't': 60}
    });
    final fake = RecordPreferencesFake({
      aKey: jsonEncode({
        key: {'d': 'A diary', 't': 80}
      }),
      bKey: bRaw,
    })
      ..install();
    await RecordStore.init(accountUid: 'A');
    final a = RecordStore.instance;
    await tester.pumpWidget(MaterialApp(home: RecordScreen(profile: profile)));
    await tester.tap(find.text('A diary'));
    await tester.pumpAndSettle();
    await tester.enterText(diaryField, 'draft from A');
    await RecordStore.init(accountUid: 'B');
    final b = RecordStore.instance;
    await tester.tap(saveDiary);
    await tester.pumpAndSettle();
    expect(diaryField, findsNothing);
    expect(a.get(key)!.diary, 'draft from A');
    expect(a.get(key)!.total, 80);
    expect(b.get(key)!.diary, 'B diary');
    expect(identical(RecordStore.instance, b), isTrue);
    expect(await fake.persisted(bKey), bRaw);
    expect(fake.writes, [aKey]);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
