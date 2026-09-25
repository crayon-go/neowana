import 'package:flutter/material.dart';
import 'package:lunar/lunar.dart' as lc;

import '../core/theme.dart';
import '../core/today.dart';
import '../data/birth_date.dart';
import '../data/profile.dart';
import 'ui.dart';

/// Shared draft; nothing is normalized or persisted until the form saves it.
class BirthInputController extends ChangeNotifier {
  BirthInputController({Profile? initial})
    : birth = initial?.birth,
      lunar = initial?.lunar ?? false,
      leapMonth = initial?.leapMonth ?? false,
      hour = initial?.birthHour,
      needsReview = initial?.birthTimeNeedsReview ?? false;

  BirthDate? birth;
  bool lunar;
  bool leapMonth;
  int? hour;
  bool needsReview;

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
          birthTimeNeedsReview: needsReview,
        );

  void changed() => notifyListeners();
}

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
        helpText: '양력 생년월일',
        initialDatePickerMode: DatePickerMode.year,
      );
      if (!context.mounted || picked == null) return;
      c.birth = BirthDate.fromDateTime(picked);
      c.leapMonth = false;
    }
    c.changed();
  }

  Future<void> _pickHour(BuildContext context) async {
    final picked = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.72,
          child: ListView(
            children: [
              const Padding(
                padding: EdgeInsets.all(Sp.page),
                child: FieldLabel('태어난 시간'),
              ),
              ListTile(
                title: const Text('모름'),
                onTap: () => Navigator.pop(context, -1),
              ),
              for (var hour = 0; hour < 24; hour++)
                ListTile(
                  title: Text(
                    '$hour시${hour == 0
                        ? ' (자정)'
                        : hour == 23
                        ? ' (밤 11시)'
                        : ''}',
                  ),
                  subtitle: Text(SajuHour.of(hour).label),
                  selected: controller.hour == hour,
                  onTap: () => Navigator.pop(context, hour),
                ),
            ],
          ),
        ),
      ),
    );
    if (!context.mounted || picked == null) return;
    controller.hour = picked == -1 ? null : picked;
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
          const FieldLabel('생년월일', required: true),
          TappableField(
            text: b == null
                ? '생년월일 선택'
                : '${b.year}년 ${c.leapMonth ? '윤' : ''}${b.month}월 ${b.day}일',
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
                  label: lunar ? '음력' : '양력',
                  selected: c.lunar == lunar,
                  onTap: () {
                    c.lunar = lunar;
                    if (!lunar) c.leapMonth = false;
                    c.changed();
                  },
                ),
            ],
          ),
          if (b == null)
            const Padding(
              padding: EdgeInsets.only(top: Sp.sm),
              child: Footnote('생년월일을 선택해야 저장할 수 있어요.'),
            ),
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(top: Sp.sm),
              child: Text(
                '$error\n입력된 원본을 표시하고 있어요. 직접 다시 선택해 주세요.',
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          const SizedBox(height: Sp.xxl),
          const FieldLabel('태어난 시간'),
          TappableField(
            text: c.hour == null ? '모름' : '${c.hour}시',
            placeholder: c.hour == null,
            onTap: () => _pickHour(context),
          ),
          const SizedBox(height: Sp.sm),
          if (c.needsReview)
            const Footnote(
              '이전 입력은 정확한 시각 확인이 필요해요. 저장된 시간을 그대로 표시하며, 다시 선택하면 확인됩니다.',
            ),
          const Footnote(
            '시 단위로 계산합니다. 절기 경계에서는 정확한 분에 따라 결과가 달라질 수 있어요. 모르면 모름을 선택해 주세요.',
          ),
        ],
      );
    },
  );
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
      title: const Text('음력 생년월일'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('해당 연도의 실제 음력 월과 날짜를 선택해 주세요. 윤달이 있는 해에는 윤월이 함께 표시됩니다.'),
            DropdownButton<int>(
              key: const ValueKey('lunar-year'),
              isExpanded: true,
              value: _year,
              hint: const Text('연도 선택'),
              items: [
                for (var y = Today.instance.date.year; y >= 1900; y--)
                  DropdownMenuItem(value: y, child: Text('$y년')),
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
              hint: const Text('월 선택'),
              items: [
                for (final m in months)
                  DropdownMenuItem(
                    value: m.getMonth(),
                    child: Text(
                      '${m.getMonth() < 0 ? '윤' : ''}${m.getMonth().abs()}월',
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
              hint: const Text('일 선택'),
              items: [
                for (var d = 1; d <= days; d++)
                  DropdownMenuItem(value: d, child: Text('$d일')),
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
          child: const Text('취소'),
        ),
        TextButton(
          onPressed: profile?.isValid == true
              ? () => Navigator.pop(context, (birth!, _month! < 0))
              : null,
          child: const Text('선택'),
        ),
      ],
    );
  }
}
