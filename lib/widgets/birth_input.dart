import 'package:flutter/cupertino.dart'
    show CupertinoDatePicker, CupertinoDatePickerMode;
import 'package:flutter/material.dart';
import 'package:lunar/lunar.dart' as lc;

import '../core/lang.dart';
import '../core/theme.dart';
import '../core/today.dart';
import '../data/birth_date.dart';
import '../data/profile.dart';
import '../data/saju.dart' show BirthCountry, koreaOffsetMinutes, sajuHourAt;
import 'mascot.dart' show keepWords;
import 'ui.dart';

/// Shared draft; nothing is normalized or persisted until the form saves it.
class BirthInputController extends ChangeNotifier {
  BirthInputController({Profile? initial})
    : birth = initial?.birth,
      lunar = initial?.lunar ?? false,
      leapMonth = initial?.leapMonth ?? false,
      hour = initial?.birthHour,
      minute = initial?.birthMinute,
      needsReview = initial?.birthTimeNeedsReview ?? false,
      country = initial?.birthCountry ?? BirthCountry.forCurrentLang;

  BirthDate? birth;
  bool lunar;
  bool leapMonth;
  int? hour;
  int? minute;
  bool needsReview;

  /// 태어난 나라. 시주 보정 기준이 나라마다 다르다.
  BirthCountry country;

  Profile? profile({String name = '', Gender gender = Gender.unspecified}) =>
      birth == null
      ? null
      : Profile.fromBirthDate(
          name: name,
          birth: birth!,
          gender: gender,
          lunar: lunar,
          leapMonth: leapMonth,
          birthHour: hour,
          birthMinute: hour == null ? null : minute,
          birthTimeNeedsReview: needsReview,
          birthCountry: country,
        );

  /// 양력 생일. 아직 없거나 날짜가 잘못됐으면 null.
  DateTime? get solarDate {
    try {
      return profile()?.solarBirth;
    } on FormatException {
      return null;
    }
  }

  /// 고른 시각의 시진(보정 후). 생일 전이면 지금의 표준시로 본다.
  SajuHour? get sajuHour => hour == null
      ? null
      : sajuHourAt(solarDate ?? _standardEra, hour!, minute ?? 0, country);

  void changed() => notifyListeners();
}

/// 보정 폭이 지금(30분)과 같은 아무 날.
final _standardEra = DateTime(2000);

class BirthInputFields extends StatelessWidget {
  const BirthInputFields({super.key, required this.controller});

  final BirthInputController controller;

  Future<void> _pickBirth(BuildContext context) async {
    final c = controller;
    if (c.lunar) {
      final picked = await showDialog<(BirthDate, bool)>(
        context: context,
        builder: (_) => _LunarPicker(birth: c.birth, leapMonth: c.leapMonth),
      );
      if (!context.mounted || picked == null) return;
      c.birth = picked.$1;
      c.leapMonth = picked.$2;
    } else {
      final today = Today.instance.date;
      final b = c.birth;
      final valid =
          b != null && b.validationError(leapMonth: c.leapMonth) == null;
      final initial = valid ? b.toSolar() : null;
      final picked = await showDatePicker(
        context: context,
        // A missing/invalid/out-of-range draft requires an explicit selection.
        initialDate:
            initial != null &&
                !initial.isBefore(DateTime(1900)) &&
                !initial.isAfter(today)
            ? initial
            : null,
        currentDate: today,
        firstDate: DateTime(1900),
        lastDate: today,
        helpText: tr('양력 생년월일'),
        initialDatePickerMode: DatePickerMode.year,
      );
      if (!context.mounted || picked == null) return;
      c.birth = BirthDate.fromDateTime(picked);
      c.leapMonth = false;
    }
    c.changed();
  }

  Future<void> _pickHour(BuildContext context) async {
    final picked = await showModalBottomSheet<(int, int)?>(
      context: context,
      isScrollControlled: true,
      builder: (_) =>
          _TimeSheet(
            hour: controller.hour,
            minute: controller.minute,
            date: controller.solarDate,
            country: controller.country,
          ),
    );
    if (!context.mounted || picked == null) return;
    // (-1, -1)은 '모름'.
    controller.hour = picked.$1 < 0 ? null : picked.$1;
    controller.minute = picked.$1 < 0 ? null : picked.$2;
    controller.needsReview = false;
    controller.changed();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final c = controller;
      final b = c.birth;
      final error = c.profile()?.validationError;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FieldLabel(tr('생년월일'), required: true),
          TappableField(
            text: b == null
                ? tr('생년월일 선택')
                : c.leapMonth
                ? tr('{y}년 윤{m}월 {d}일', {'y': b.year, 'm': b.month, 'd': b.day})
                : tr('{y}년 {m}월 {d}일', {'y': b.year, 'm': b.month, 'd': b.day}),
            placeholder: b == null,
            icon: Icons.calendar_today_outlined,
            onTap: () => _pickBirth(context),
          ),
          const SizedBox(height: Sp.sm),
          Row(
            spacing: Sp.sm,
            children: [
              for (final lunar in [false, true])
                SegmentChip(
                  label: lunar ? tr('음력') : tr('양력'),
                  selected: c.lunar == lunar,
                  onTap: () {
                    c.lunar = lunar;
                    if (!lunar) c.leapMonth = false;
                    c.changed();
                  },
                ),
            ],
          ),
          // 한국어로 쓰는 사람은 거의 한국 출생이라, 일본어이거나 이미 일본으로 고른 때만 묻는다.
          if (L.ja || c.country != BirthCountry.kr) ...[
            const SizedBox(height: Sp.md),
            Wrap(
              spacing: Sp.sm,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(tr('태어난 나라'), style: Theme.of(context).textTheme.labelMedium),
                for (final country in BirthCountry.values)
                  SegmentChip(
                    label: country.label,
                    selected: c.country == country,
                    onTap: () {
                      c.country = country;
                      c.changed();
                    },
                  ),
              ],
            ),
          ],
          if (b == null)
            Padding(
              padding: const EdgeInsets.only(top: Sp.sm),
              child: Footnote(tr('생년월일을 선택해야 저장할 수 있어요.')),
            ),
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(top: Sp.sm),
              child: Text(
                tr('{error}\n입력된 원본을 표시하고 있어요. 직접 다시 선택해 주세요.',
                    {'error': error}),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          const SizedBox(height: Sp.xxl),
          FieldLabel(tr('태어난 시간')),
          TappableField(
            text: c.hour == null
                ? tr('모름')
                : c.minute == null
                ? tr('{h}시 · {block}', {'h': c.hour, 'block': c.sajuHour!.label})
                : tr('{h}시 {m}분 · {block}', {
                    'h': c.hour,
                    'm': c.minute,
                    'block': c.sajuHour!.label,
                  }),
            placeholder: c.hour == null,
            onTap: () => _pickHour(context),
          ),
          const SizedBox(height: Sp.sm),
          if (c.needsReview) ...[
            Footnote(
              tr('이전 입력은 정확한 시각 확인이 필요해요. 저장된 시간을 그대로 표시하며, 다시 선택하면 확인됩니다.'),
            ),
            const SizedBox(height: Sp.xs),
          ],
          Footnote(keepWords(c.country == BirthCountry.kr
              ? tr(
                  '한국 표준시는 해보다 30분 빨라서 시주는 30분 늦춰 나눠요(9시 30분부터 사시). '
                  '분까지 넣으면 경계 근처나 절기가 바뀌는 날에 태어난 경우도 정확하게 계산해요. '
                  '모르면 모름을 선택해 주세요.',
                )
              : tr(
                  '일본 표준시(동경 135도) 그대로 시주를 나눠요. 서머타임(1948~1951년)에 '
                  '태어났다면 한 시간을 되돌려 계산해요. 분까지 넣으면 경계 근처나 절기가 '
                  '바뀌는 날에 태어난 경우도 정확하게 계산해요. 모르면 모름을 선택해 주세요.',
                ))),
        ],
      );
    },
  );
}

/// 시·분 휠. 닫을 때 (시, 분)을, '모름'이면 (-1, -1)을 돌려준다.
class _TimeSheet extends StatefulWidget {
  const _TimeSheet({
    this.hour,
    this.minute,
    this.date,
    this.country = BirthCountry.kr,
  });
  final int? hour;
  final int? minute;
  final BirthCountry country;

  /// 양력 생일. 시대마다 보정 폭이 달라 시진을 고를 때 쓴다.
  final DateTime? date;

  @override
  State<_TimeSheet> createState() => _TimeSheetState();
}

class _TimeSheetState extends State<_TimeSheet> {
  late int _hour = widget.hour ?? 12;
  late int _minute = widget.minute ?? 0;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final date = widget.date ?? _standardEra;
    final block = sajuHourAt(date, _hour, _minute, widget.country);
    final at = DateTime(date.year, date.month, date.day, _hour, _minute);
    // 범위 글은 지금 표준시 기준이라, 보정 폭이 다른 시대에는 이름만 보인다.
    final range =
        widget.country == BirthCountry.kr && koreaOffsetMinutes(at) == 540
        ? '(${block.range})'
        : '';
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Sp.page, Sp.xl, Sp.page, Sp.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(tr('태어난 시간'), style: t.titleMedium),
            const SizedBox(height: Sp.xs),
            Text(
              tr('{h}시 {m}분 · {block}{range}', {
                'h': _hour,
                'm': _minute,
                'block': block.label,
                'range': range,
              }),
              style: t.bodyMedium,
            ),
            const SizedBox(height: Sp.md),
            SizedBox(
              height: 200,
              child: MediaQuery.withNoTextScaling(
                child: CupertinoDatePicker(
                  key: const ValueKey('birth-time-wheel'),
                  mode: CupertinoDatePickerMode.time,
                  use24hFormat: true,
                  initialDateTime: DateTime(2000, 1, 1, _hour, _minute),
                  onDateTimeChanged: (v) => setState(() {
                    _hour = v.hour;
                    _minute = v.minute;
                  }),
                ),
              ),
            ),
            const SizedBox(height: Sp.lg),
            Row(
              spacing: Sp.sm,
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context, (-1, -1)),
                    child: Text(tr('모름')),
                  ),
                ),
                Expanded(
                  child: FilledButton(
                    key: const ValueKey('birth-time-confirm'),
                    onPressed: () => Navigator.pop(context, (_hour, _minute)),
                    child: Text(tr('선택')),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _LunarPicker extends StatefulWidget {
  const _LunarPicker({this.birth, required this.leapMonth});
  final BirthDate? birth;
  final bool leapMonth;

  @override
  State<_LunarPicker> createState() => _LunarPickerState();
}

class _LunarPickerState extends State<_LunarPicker> {
  int? _year;
  int? _month;
  int? _day;

  @override
  void initState() {
    super.initState();
    final b = widget.birth;
    if (b == null || b.year < 1900 || b.year > Today.instance.date.year) return;
    _year = b.year;
    if (b.month < 1 || b.month > 12) return;
    final month = widget.leapMonth ? -b.month : b.month;
    final actual = lc.LunarYear.fromYear(b.year).getMonth(month);
    if (actual == null) return;
    _month = month;
    if (b.day >= 1 && b.day <= actual.getDayCount()) _day = b.day;
  }

  @override
  Widget build(BuildContext context) {
    final months = _year == null
        ? <lc.LunarMonth>[]
        : lc.LunarYear.fromYear(_year!).getMonthsInYear();
    final days = _month == null
        ? 0
        : months.firstWhere((m) => m.getMonth() == _month).getDayCount();
    final birth = _year == null || _month == null || _day == null
        ? null
        : BirthDate(_year!, _month!.abs(), _day!);
    final profile = birth == null
        ? null
        : Profile.fromBirthDate(
            name: '',
            birth: birth,
            gender: Gender.unspecified,
            lunar: true,
            leapMonth: _month! < 0,
          );
    final error = profile?.validationError;
    return AlertDialog(
      title: Text(tr('음력 생년월일')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(tr('해당 연도의 실제 음력 월과 날짜를 선택해 주세요. 윤달이 있는 해에는 윤월이 함께 표시됩니다.')),
            DropdownButton<int>(
              key: const ValueKey('lunar-year'),
              isExpanded: true,
              value: _year,
              hint: Text(tr('연도 선택')),
              items: [
                for (var y = Today.instance.date.year; y >= 1900; y--)
                  DropdownMenuItem(value: y, child: Text(tr('{y}년', {'y': y}))),
              ],
              onChanged: (v) => setState(() {
                _year = v;
                _month = null;
                _day = null;
              }),
            ),
            DropdownButton<int>(
              key: const ValueKey('lunar-month'),
              isExpanded: true,
              value: _month,
              hint: Text(tr('월 선택')),
              items: [
                for (final m in months)
                  DropdownMenuItem(
                    value: m.getMonth(),
                    child: Text(
                      m.getMonth() < 0
                          ? tr('윤{m}월', {'m': m.getMonth().abs()})
                          : tr('{m}월', {'m': m.getMonth()}),
                    ),
                  ),
              ],
              onChanged: months.isEmpty
                  ? null
                  : (v) => setState(() {
                      _month = v;
                      _day = null;
                    }),
            ),
            DropdownButton<int>(
              key: const ValueKey('lunar-day'),
              isExpanded: true,
              value: _day,
              hint: Text(tr('일 선택')),
              items: [
                for (var d = 1; d <= days; d++)
                  DropdownMenuItem(value: d, child: Text(tr('{d}일', {'d': d}))),
              ],
              onChanged: days == 0 ? null : (v) => setState(() => _day = v),
            ),
            if (error != null)
              Text(
                error,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(tr('취소')),
        ),
        TextButton(
          onPressed: profile?.isValid == true
              ? () => Navigator.pop(context, (birth!, _month! < 0))
              : null,
          child: Text(tr('선택')),
        ),
      ],
    );
  }
}
