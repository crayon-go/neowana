import 'package:flutter/cupertino.dart' show CupertinoDatePicker;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/theme.dart';
import 'package:neowana/core/today.dart';
import 'package:neowana/data/birth_date.dart';
import 'package:neowana/data/profile.dart';
import 'package:neowana/widgets/birth_input.dart';
import 'package:neowana/widgets/ui.dart';

void main() {
  Future<void> mount(
      WidgetTester tester, BirthInputController controller) async {
    tester.view
      ..physicalSize = const Size(390, 844)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(controller.dispose);
    await tester.pumpWidget(MaterialApp(
        theme: AppTheme.build(),
        home: Scaffold(
          body: SingleChildScrollView(
              child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: BirthInputFields(controller: controller))),
        )));
  }

  testWidgets('new solar picker has no selected fallback and uses shared Today',
      (tester) async {
    final c = BirthInputController();
    await mount(tester, c);
    expect(c.profile(), isNull);
    await tester.tap(find.text('생년월일 선택'));
    await tester.pumpAndSettle();
    final picker =
        tester.widget<DatePickerDialog>(find.byType(DatePickerDialog));
    expect(picker.initialDate, isNull);
    expect(picker.currentDate, Today.instance.date);
    expect(picker.firstDate, DateTime(1900));
    expect(picker.lastDate, Today.instance.date);
    Navigator.of(tester.element(find.byType(DatePickerDialog))).pop();
    await tester.pumpAndSettle();
    expect(c.profile(), isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'invalid Gregorian raw stays visible and cannot become implicit fallback',
      (tester) async {
    final c = BirthInputController(
        initial: const Profile.fromBirthDate(
            name: '',
            birth: BirthDate(2000, 2, 30),
            gender: Gender.unspecified));
    await mount(tester, c);
    expect(find.text('2000년 2월 30일'), findsOneWidget);
    expect(find.textContaining('원본'), findsOneWidget);
    await tester.tap(find.text('2000년 2월 30일'));
    await tester.pumpAndSettle();
    expect(
        tester
            .widget<DatePickerDialog>(find.byType(DatePickerDialog))
            .initialDate,
        isNull);
    Navigator.of(tester.element(find.byType(DatePickerDialog))).pop();
    await tester.pumpAndSettle();
    expect(c.birth, const BirthDate(2000, 2, 30));
    expect(c.profile()!.isValid, isFalse);
  });

  testWidgets('lunar picker has actual leap months and month day counts',
      (tester) async {
    final c = BirthInputController(
        initial: const Profile.fromBirthDate(
            name: '',
            birth: BirthDate(2023, 2, 30),
            gender: Gender.unspecified,
            lunar: true));
    await mount(tester, c);
    await tester.tap(find.text('2023년 2월 30일'));
    await tester.pumpAndSettle();
    DropdownButton<int> dropdown(String key) =>
        tester.widget<DropdownButton<int>>(find.byKey(ValueKey(key)));
    expect(dropdown('lunar-month').items!.map((i) => i.value), contains(-2));
    expect(dropdown('lunar-day').items!.length, 30);
    dropdown('lunar-month').onChanged!(-2);
    await tester.pumpAndSettle();
    expect(dropdown('lunar-day').value, isNull);
    expect(dropdown('lunar-day').items!.length, 29);
    expect(
        tester
            .widget<TextButton>(find.widgetWithText(TextButton, '선택'))
            .onPressed,
        isNull);
    dropdown('lunar-day').onChanged!(1);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, '선택'));
    await tester.pumpAndSettle();
    expect(c.birth, const BirthDate(2023, 2, 1));
    expect(c.leapMonth, isTrue);
    expect(c.profile()!.solarBirth, DateTime(2023, 3, 22));

    await tester.tap(find.byType(TappableField).first);
    await tester.pumpAndSettle();
    dropdown('lunar-year').onChanged!(2024);
    await tester.pumpAndSettle();
    expect(dropdown('lunar-month').items!.any((i) => i.value! < 0), isFalse);
    expect(dropdown('lunar-month').value, isNull);
    await tester.tap(find.text('취소'));
    await tester.pumpAndSettle();
    expect(c.leapMonth, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'invalid lunar day and missing leap month have no selected fallback',
      (tester) async {
    final c = BirthInputController(
        initial: const Profile.fromBirthDate(
            name: '',
            birth: BirthDate(2000, 1, 31),
            gender: Gender.unspecified,
            lunar: true));
    await mount(tester, c);
    await tester.tap(find.byType(TappableField).first);
    await tester.pumpAndSettle();
    expect(
        tester
            .widget<DropdownButton<int>>(
                find.byKey(const ValueKey('lunar-day')))
            .value,
        isNull);
    await tester.tap(find.text('취소'));
    await tester.pumpAndSettle();
    c
      ..birth = const BirthDate(2024, 2, 1)
      ..leapMonth = true
      ..changed();
    await tester.pump();
    await tester.tap(find.byType(TappableField).first);
    await tester.pumpAndSettle();
    expect(
        tester
            .widget<DropdownButton<int>>(
                find.byKey(const ValueKey('lunar-month')))
            .value,
        isNull);
    await tester.tap(find.text('취소'));
    await tester.pumpAndSettle();
    expect(c.birth, const BirthDate(2024, 2, 1));
    expect(c.leapMonth, isTrue);
  });

  testWidgets(
      'hour choice distinguishes midnight and 23 and clears review only on selection',
      (tester) async {
    final initial = Profile.fromJson({
      'name': '',
      'birth': '2000-01-01',
      'gender': 'unspecified',
      'birthHour': 23,
    });
    final c = BirthInputController(initial: initial);
    await mount(tester, c);
    expect(c.profile(name: '이름만 수정')!.birthTimeNeedsReview, isTrue);
    expect(c.profile(name: '이름만 수정')!.birthHour, 23);
    Future<void> pick(int hour, int minute) async {
      tester
          .widget<CupertinoDatePicker>(
              find.byKey(const ValueKey('birth-time-wheel')))
          .onDateTimeChanged(DateTime(2000, 1, 1, hour, minute));
      await tester.pump();
    }

    final field = find.byType(TappableField).last;
    // 30분 보정: 23시는 해시, 0시 5분은 자시.
    expect(find.text('23시 · 해시'), findsOneWidget);
    await tester.tap(field);
    await tester.pumpAndSettle();
    await pick(0, 5);
    expect(find.textContaining('0시 5분 · 자시'), findsOneWidget);
    // Dismissing keeps the stored time and its review flag.
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect((c.hour, c.minute, c.needsReview), (23, null, true));
    await tester.tap(field);
    await tester.pumpAndSettle();
    await pick(0, 5);
    await tester.tap(find.byKey(const ValueKey('birth-time-confirm')));
    await tester.pumpAndSettle();
    expect((c.hour, c.minute, c.needsReview), (0, 5, false));
    expect(find.text('0시 5분 · 자시'), findsOneWidget);
    expect(c.profile()!.birthMinute, 5);
    await tester.tap(field);
    await tester.pumpAndSettle();
    await pick(23, 59);
    await tester.tap(find.byKey(const ValueKey('birth-time-confirm')));
    await tester.pumpAndSettle();
    expect((c.hour, c.minute), (23, 59));
    await tester.tap(field);
    await tester.pumpAndSettle();
    await tester.tap(find.text('모름'));
    await tester.pumpAndSettle();
    expect(c.hour, isNull);
    expect(c.minute, isNull);
    expect(c.profile()!.birthMinute, isNull);
    expect(c.needsReview, isFalse);
  });
}
