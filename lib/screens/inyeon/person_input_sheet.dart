import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../data/profile.dart';
import '../../widgets/ui.dart';

/// 사람 정보 입력 바텀시트. 수동 연락처 추가/수정에 쓴다.
/// 저장하면 [Profile]을 돌려주고, 닫으면 null.
Future<Profile?> showPersonInputSheet(
  BuildContext context, {
  Profile? initial,
  String title = '지인 등록',
}) {
  return showModalBottomSheet<Profile>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _PersonSheet(initial: initial, title: title),
  );
}

class _PersonSheet extends StatefulWidget {
  const _PersonSheet({this.initial, required this.title});

  final Profile? initial;
  final String title;

  @override
  State<_PersonSheet> createState() => _PersonSheetState();
}

class _PersonSheetState extends State<_PersonSheet> {
  late final _name = TextEditingController(text: widget.initial?.name ?? '');
  late DateTime? _birth = widget.initial?.birth;
  late bool _lunar = widget.initial?.lunar ?? false;
  late SajuHour? _hour = widget.initial?.sajuHour;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pickBirth() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _birth ?? DateTime(1995, 6, 15),
      firstDate: DateTime(1930),
      lastDate: DateTime.now(),
      helpText: '생년월일',
      initialDatePickerMode: DatePickerMode.year,
    );
    if (picked != null) setState(() => _birth = picked);
  }

  void _save() {
    final name = _name.text.trim();
    if (name.isEmpty || _birth == null) return;
    Navigator.pop(
      context,
      Profile(
        name: name,
        birth: _birth!,
        gender: widget.initial?.gender ?? Gender.unspecified,
        birthHour: _hour?.startHour,
        lunar: _lunar,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final canSave = _name.text.trim().isNotEmpty && _birth != null;
    final b = _birth;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: SingleChildScrollView(
          padding: sheetInsets,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(widget.title, style: t.titleMedium),
              const SizedBox(height: Sp.xs),
              Text(
                '이 정보는 내 계정에만 저장되고 누구에게도 보이지 않아요.',
                style: t.bodySmall,
              ),
              const SizedBox(height: Sp.xxl),

              const FieldLabel('이름 또는 별명', required: true),
              TextField(
                controller: _name,
                onChanged: (_) => setState(() {}),
                maxLength: 12,
                style: t.titleSmall,
                decoration: const InputDecoration(
                  hintText: '지도에 표시될 이름',
                  counterText: '',
                  fillColor: AppTheme.inkLift,
                ),
              ),

              const SizedBox(height: Sp.xxl),
              const FieldLabel('생년월일', required: true),
              TappableField(
                text: b == null ? '생년월일 선택' : '${b.year}년 ${b.month}월 ${b.day}일',
                placeholder: b == null,
                icon: Icons.calendar_today_outlined,
                fill: AppTheme.inkLift,
                onTap: _pickBirth,
              ),
              const SizedBox(height: Sp.sm),
              Row(
                children: [
                  SegmentChip(
                    label: '양력',
                    selected: !_lunar,
                    onTap: () => setState(() => _lunar = false),
                  ),
                  const SizedBox(width: Sp.sm),
                  SegmentChip(
                    label: '음력',
                    selected: _lunar,
                    onTap: () => setState(() => _lunar = true),
                  ),
                ],
              ),

              const SizedBox(height: Sp.xxl),
              const FieldLabel('태어난 시간'),
              DropdownButtonFormField<SajuHour?>(
                initialValue: _hour,
                dropdownColor: AppTheme.inkLift,
                borderRadius: BorderRadius.circular(Rad.inner),
                icon: const Icon(Icons.expand_more_rounded, color: AppTheme.textDim),
                decoration: const InputDecoration(fillColor: AppTheme.inkLift),
                style: t.titleSmall,
                items: [
                  DropdownMenuItem(
                    value: null,
                    child: Text('모름', style: t.bodyLarge?.copyWith(color: AppTheme.textDim)),
                  ),
                  for (final h in SajuHour.values)
                    DropdownMenuItem(
                      value: h,
                      child: Text('${h.label} · ${h.range}'),
                    ),
                ],
                onChanged: (v) => setState(() => _hour = v),
              ),

              const SizedBox(height: Sp.section),
              FilledButton(
                onPressed: canSave ? _save : null,
                child: const Text('저장'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
