import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/ad_service.dart';
import 'package:neowana/core/record_store.dart';
import 'package:neowana/core/theme.dart';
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
  late RecordPreferencesFake fake;
  final diaryField = find.descendant(
      of: find.byType(BottomSheet), matching: find.byType(TextField));

  Future<void> mount(WidgetTester tester, Map<String, dynamic> records,
      {double textScale = 1}) async {
    expect(AdService.instance.requestsAllowed.value, isFalse);
    fake = RecordPreferencesFake({'records_v1': jsonEncode(records)})
      ..install();
    await RecordStore.init();
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.build(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: RecordScreen(profile: profile),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  tearDown(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('record history empty has no fabricated 30 days and offers dates',
      (tester) async {
    await mount(tester, {});
    expect(find.text('아직 남긴 기록이 없어요'), findsOneWidget);
    expect(find.text('기록 수정'), findsNothing);
    expect(find.text('평가하기'), findsNothing);
    expect(find.byType(TextField), findsNothing);
    await tap(tester, find.text('오늘 기록하기'));
    final today = Today.instance.date;
    expect(find.text('${today.month}월 ${today.day}일 한 줄 기록'), findsOneWidget);
    await tap(tester, find.text('닫기'));
    await tap(tester, find.text('다른 날짜 기록'));
    final picker =
        tester.widget<DatePickerDialog>(find.byType(DatePickerDialog));
    expect(picker.lastDate, today);
    expect(picker.firstDate.isBefore(DateTime(2020)), isTrue);
    await tap(tester, find.text('Cancel'));
    expect(RecordStore.instance.recentDescending(), isEmpty);
    expect(fake.writes, isEmpty);
  });

  testWidgets('record history old diaries sort and search all saved contents',
      (tester) async {
    await mount(tester, {
      '20200101': {'d': 'old needle'},
      '20210101': {'d': 'newer diary', 'h': 'so'},
      '20190101': {'t': 99},
    });
    expect(find.text('기록 수정'), findsNWidgets(2));
    expect(tester.getTopLeft(find.text('newer diary')).dy,
        lessThan(tester.getTopLeft(find.text('old needle')).dy));
    await tester.enterText(find.byType(TextField), ' NEEDLE ');
    await tester.pumpAndSettle();
    expect(find.text('old needle'), findsOneWidget);
    expect(find.text('newer diary'), findsNothing);
    await tester.enterText(find.byType(TextField), Hit.so.label);
    await tester.pumpAndSettle();
    expect(find.text('newer diary'), findsOneWidget);
    expect(find.text('old needle'), findsNothing);
    await tester.enterText(find.byType(TextField), 'not present');
    await tester.pumpAndSettle();
    expect(find.text('검색 결과가 없어요.'), findsOneWidget);
    expect(RecordStore.instance.stats.recordedDays, 2);
    expect(fake.writes, isEmpty);
  });

  testWidgets(
      'record history rating change and clear keep saved score and diary',
      (tester) async {
    await mount(tester, {
      '20200101': {'d': 'preserved diary', 'h': 'yes', 't': 1},
    });
    for (final hit in [Hit.no, null]) {
      await tap(tester, find.textContaining(' · 평가 수정'));
      await tap(
          tester,
          find.descendant(
              of: find.byType(SimpleDialog),
              matching: find.text(hit?.label ?? '평가 지우기')));
      final record = RecordStore.instance.get('20200101')!;
      expect(record.hit, hit);
      expect(record.diary, 'preserved diary');
      expect(record.total, 1);
      expect(find.text('저장된 총운 1점'), findsOneWidget);
      expect(find.text('preserved diary'), findsOneWidget);
    }
    expect(find.text('평가하기'), findsOneWidget);
    expect(RecordStore.instance.stats.ratedDays, 0);
    expect(RecordStore.instance.stats.averageTotal, 1);
    // No navigation/re-mount: a successful external write must rebuild history.
    await RecordStore.instance.setDiary('20200101', 'external saved update');
    await tester.pumpAndSettle();
    expect(find.text('external saved update'), findsOneWidget);
    expect(find.text('preserved diary'), findsNothing);
  });

  testWidgets(
      'record history null score stays null and metadata is not averaged',
      (tester) async {
    await mount(tester, {
      '20200101': {'d': 'no saved score'},
      '20190101': {'t': 99, 'future': 'metadata'},
    });
    expect(find.text('기록 수정'), findsOneWidget);
    expect(find.text('저장된 점수 없음'), findsOneWidget);
    expect(find.text('저장된 총운 99점'), findsNothing);
    await tap(tester, find.text('기록 수정'));
    await tester.enterText(diaryField, 'edited old diary');
    await tap(tester, find.text('저장하기'));
    await tap(tester, find.text('평가하기'));
    await tap(
        tester,
        find.descendant(
            of: find.byType(SimpleDialog), matching: find.text(Hit.yes.label)));
    expect(RecordStore.instance.get('20200101')!.total, isNull);
    expect(RecordStore.instance.get('20200101')!.diary, 'edited old diary');
    expect(RecordStore.instance.stats.recordedDays, 1);
    expect(RecordStore.instance.stats.averageTotal, isNull);
    await tap(tester, find.textContaining(' · 평가 수정'));
    await tap(tester, find.text('평가 지우기'));
    expect(RecordStore.instance.get('20200101')!.total, isNull);
    await tap(tester, find.text('기록 수정'));
    await tester.enterText(diaryField, '');
    await tap(tester, find.text('저장하기'));
    expect(find.text('아직 남긴 기록이 없어요'), findsOneWidget);
    expect(RecordStore.instance.stats.recordedDays, 0);
    expect(RecordStore.instance.stats.averageTotal, isNull);
    expect(RecordStore.instance.get('20190101')!.total, 99);
  });

  testWidgets(
      'record history cards wrap at 320 with large text without overflow',
      (tester) async {
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await mount(
        tester,
        {
          '20200101': {
            'd': '큰 글자에서도 오래된 기록과 평가 버튼을 읽을 수 있어야 해요.',
            'h': 'so',
            't': 100
          },
        },
        textScale: 2);
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text('${Hit.so.label} · 평가 수정'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text('평균 점수'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
