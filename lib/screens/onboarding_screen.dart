import 'package:flutter/material.dart';

import '../core/prefs.dart';
import '../core/theme.dart';
import '../data/profile.dart';

/// 온보딩.
///
/// 여기서 이탈하면 그 사용자는 영원히 잃는다. 그래서 원칙은 하나다:
/// **최소한만 묻는다.** 이름은 선택, 태어난 시간은 선택, 필수는 생년월일뿐이다.
/// 회원가입도 로그인도 없다.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key, required this.onDone, this.initial});

  final VoidCallback onDone;

  /// 설정에서 프로필을 수정할 때 기존 값
  final Profile? initial;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  late final TextEditingController _name =
      TextEditingController(text: widget.initial?.name ?? '');

  late DateTime _birth = widget.initial?.birth ?? DateTime(1995, 1, 1);
  late Gender _gender = widget.initial?.gender ?? Gender.unspecified;
  late bool _lunar = widget.initial?.lunar ?? false;
  late int? _birthHour = widget.initial?.birthHour;

  bool get _isEditing => widget.initial != null;

  String get _hourLabel {
    final h = _birthHour;
    if (h == null) return '모름';
    final saju = SajuHour.of(h);
    return '${saju.label} · ${saju.range}';
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pickBirth() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _birth,
      firstDate: DateTime(1930),
      lastDate: DateTime.now(),
      helpText: '생년월일을 선택하세요',
      // 연도부터 고르게 한다. 기본값(일 단위)에서 1995년까지 스크롤하는 것은
      // 사용자에게 고문이다.
      initialDatePickerMode: DatePickerMode.year,
    );
    if (picked != null) setState(() => _birth = picked);
  }

  Future<void> _save() async {
    final profile = Profile(
      name: _name.text.trim(),
      birth: _birth,
      gender: _gender,
      birthHour: _birthHour,
      lunar: _lunar,
    );
    await Prefs.instance.saveProfile(profile);
    widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;

    return Scaffold(
      appBar: _isEditing ? AppBar(title: const Text('내 정보 수정')) : null,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 40),
          children: [
            if (!_isEditing) ...[
              const SizedBox(height: 24),
              const Text('🌙', style: TextStyle(fontSize: 44)),
              const SizedBox(height: 20),
              Text('오늘의 운세를\n확인해볼까요?', style: t.displaySmall),
              const SizedBox(height: 12),
              Text(
                '생년월일만 알려주시면 됩니다.\n입력한 정보는 이 기기에 저장되고, 나중에 인연 지도에 로그인할 때만 서버에 올라갑니다.',
                style: t.bodyMedium,
              ),
              const SizedBox(height: 36),
            ],

            const _Label('생년월일', required: true),
            const SizedBox(height: 8),
            _Tappable(
              onTap: _pickBirth,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${_birth.year}년 ${_birth.month}월 ${_birth.day}일',
                      style: t.titleMedium,
                    ),
                  ),
                  const Icon(Icons.calendar_today_outlined,
                      size: 19, color: AppTheme.textDim),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                _Chip(
                  label: '양력',
                  selected: !_lunar,
                  onTap: () => setState(() => _lunar = false),
                ),
                const SizedBox(width: 8),
                _Chip(
                  label: '음력',
                  selected: _lunar,
                  onTap: () => setState(() => _lunar = true),
                ),
              ],
            ),

            const SizedBox(height: 28),
            const _Label('이름 또는 닉네임'),
            const SizedBox(height: 8),
            TextField(
              controller: _name,
              maxLength: 12,
              textInputAction: TextInputAction.done,
              style: t.titleMedium,
              decoration: InputDecoration(
                hintText: '비워두어도 괜찮아요',
                hintStyle: const TextStyle(color: AppTheme.textDim, fontSize: 15),
                counterText: '',
                filled: true,
                fillColor: AppTheme.inkSoft,
                contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none,
                ),
              ),
            ),

            const SizedBox(height: 20),
            const _Label('성별'),
            const SizedBox(height: 8),
            Row(
              children: [
                for (final g in Gender.values) ...[
                  _Chip(
                    label: g.label,
                    selected: _gender == g,
                    onTap: () => setState(() => _gender = g),
                  ),
                  if (g != Gender.values.last) const SizedBox(width: 8),
                ],
              ],
            ),

            const SizedBox(height: 20),
            const _Label('태어난 시간'),
            const SizedBox(height: 8),
            _Tappable(
              onTap: () async {
                final picked = await showModalBottomSheet<int?>(
                  context: context,
                  backgroundColor: AppTheme.inkSoft,
                  isScrollControlled: true,
                  shape: const RoundedRectangleBorder(
                    borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
                  ),
                  builder: (_) => const _HourPicker(),
                );
                if (picked != null) {
                  setState(() => _birthHour = picked == -1 ? null : picked);
                }
              },
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _hourLabel,
                      style: _birthHour == null
                          ? const TextStyle(color: AppTheme.textDim, fontSize: 15)
                          : t.titleMedium,
                    ),
                  ),
                  const Icon(Icons.expand_more, size: 20, color: AppTheme.textDim),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '사주는 하루를 두 시간씩 열두 시진으로 나눠 봅니다. '
              '분 단위까지 몰라도 괜찮고, 모르면 비워두셔도 됩니다.',
              style: t.labelSmall,
            ),

            const SizedBox(height: 40),
            FilledButton(
              onPressed: _save,
              child: Text(_isEditing ? '저장하기' : '내 운세 보기'),
            ),
            const SizedBox(height: 16),
            Text(
              '본 서비스는 엔터테인먼트 목적으로 제공되며, 결과는 어떠한 사실도 보장하지 않습니다.',
              textAlign: TextAlign.center,
              style: t.labelSmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text, {this.required = false});
  final String text;
  final bool required;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(
          text,
          style: const TextStyle(
            color: AppTheme.text,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
        if (required)
          const Text(' *', style: TextStyle(color: AppTheme.gold, fontSize: 14))
        else
          const Text(
            '  선택',
            style: TextStyle(color: AppTheme.textDim, fontSize: 12),
          ),
      ],
    );
  }
}

class _Tappable extends StatelessWidget {
  const _Tappable({required this.child, required this.onTap});
  final Widget child;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
        decoration: BoxDecoration(
          color: AppTheme.inkSoft,
          borderRadius: BorderRadius.circular(16),
        ),
        child: child,
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(vertical: 13),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? AppTheme.gold : AppTheme.inkSoft,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? AppTheme.ink : AppTheme.textDim,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

class _HourPicker extends StatelessWidget {
  const _HourPicker();

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ConstrainedBox(
        // 13줄이라 제한하지 않으면 시트가 화면을 넘겨 위아래가 잘린다.
        constraints:
            BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.72),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 20, 20, 4),
              child: Text(
                '태어난 시간',
                style: TextStyle(
                  color: AppTheme.gold,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.only(bottom: 12),
                children: [
                  const _HourTile(
                    label: '모름',
                    sub: '시간을 빼고 봅니다',
                    value: -1,
                  ),
                  for (final saju in SajuHour.values)
                    _HourTile(
                      label: saju.label,
                      sub: saju.range,
                      value: saju.startHour,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HourTile extends StatelessWidget {
  const _HourTile({required this.label, required this.sub, required this.value});

  final String label;
  final String sub;
  final int value;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      dense: true,
      visualDensity: VisualDensity.compact,
      title: Text(label,
          style: const TextStyle(color: AppTheme.text, fontSize: 15)),
      subtitle: Text(sub,
          style: const TextStyle(color: AppTheme.textDim, fontSize: 12.5)),
      onTap: () => Navigator.pop(context, value),
    );
  }
}
