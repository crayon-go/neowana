import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../data/profile.dart';

/// 사람 정보 입력 바텀시트. 수동 연락처 추가/수정에 쓴다.
/// 저장하면 [Profile]을 돌려주고, 닫으면 null.
Future<Profile?> showPersonInputSheet(
  BuildContext context, {
  Profile? initial,
  String title = '지인 등록',
}) {
  return showModalBottomSheet<Profile>(
    context: context,
    backgroundColor: AppTheme.inkSoft,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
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

    return Padding(
      padding: EdgeInsets.only(
        left: 24,
        right: 24,
        top: 24,
        bottom: 24 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.title, style: t.titleLarge),
          const SizedBox(height: 6),
          Text(
            '이 정보는 내 계정에만 저장되고 누구에게도 보이지 않아요.',
            style: t.labelSmall,
          ),
          const SizedBox(height: 18),

          TextField(
            controller: _name,
            onChanged: (_) => setState(() {}),
            style: const TextStyle(color: AppTheme.text),
            decoration: const InputDecoration(
              hintText: '이름 또는 별명',
              hintStyle: TextStyle(color: AppTheme.textDim, fontSize: 14),
              filled: true,
              fillColor: AppTheme.ink,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.all(Radius.circular(14)),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 10),

          InkWell(
            onTap: _pickBirth,
            borderRadius: BorderRadius.circular(14),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
              decoration: BoxDecoration(
                color: AppTheme.ink,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                _birth == null
                    ? '생년월일 선택'
                    : '${_birth!.year}년 ${_birth!.month}월 ${_birth!.day}일',
                style: TextStyle(
                  color: _birth == null ? AppTheme.textDim : AppTheme.text,
                  fontSize: 14.5,
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),

          SwitchListTile(
            value: _lunar,
            activeThumbColor: AppTheme.gold,
            contentPadding: EdgeInsets.zero,
            title: const Text('음력 생일',
                style: TextStyle(color: AppTheme.text, fontSize: 14.5)),
            onChanged: (v) => setState(() => _lunar = v),
          ),

          DropdownButtonFormField<SajuHour?>(
            initialValue: _hour,
            dropdownColor: AppTheme.inkLift,
            decoration: const InputDecoration(
              filled: true,
              fillColor: AppTheme.ink,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.all(Radius.circular(14)),
                borderSide: BorderSide.none,
              ),
            ),
            style: const TextStyle(color: AppTheme.text, fontSize: 14.5),
            items: [
              const DropdownMenuItem(value: null, child: Text('태어난 시간 모름')),
              for (final h in SajuHour.values)
                DropdownMenuItem(
                  value: h,
                  child: Text('${h.label} (${h.range})'),
                ),
            ],
            onChanged: (v) => setState(() => _hour = v),
          ),

          const SizedBox(height: 20),
          FilledButton(
            onPressed: canSave ? _save : null,
            child: const Text('저장'),
          ),
        ],
      ),
    );
  }
}
