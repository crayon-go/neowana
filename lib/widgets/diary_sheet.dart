import 'package:flutter/material.dart';

import '../core/lang.dart';
import '../core/record_store.dart';
import '../core/theme.dart';
import 'ui.dart';

/// 그날 한 줄을 남기는 입력 시트.
///
/// 저장을 누르면 입력한 글을, 취소하거나 밖을 누르면 null을 돌려준다.
/// 빈 문자열을 돌려주는 것은 "지우기"를 뜻한다.
/// [onSave]가 있으면 저장 성공 후에만 닫고, 실패하면 초안을 유지한다.
Future<String?> showDiarySheet(
  BuildContext context, {
  required String title,
  String? initial,
  Future<void> Function(String)? onSave,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true, // 키보드가 올라와도 입력칸이 가려지지 않게
    isDismissible: onSave == null,
    enableDrag: onSave == null,
    builder: (_) => _DiarySheet(title: title, initial: initial, onSave: onSave),
  );
}

class _DiarySheet extends StatefulWidget {
  const _DiarySheet({required this.title, this.initial, this.onSave});

  final String title;
  final String? initial;
  final Future<void> Function(String)? onSave;

  @override
  State<_DiarySheet> createState() => _DiarySheetState();
}

class _DiarySheetState extends State<_DiarySheet> {
  late final TextEditingController _text = TextEditingController(
    text: widget.initial ?? '',
  );
  bool _saving = false;
  String? _error;

  Future<void> _save() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.onSave?.call(_text.text);
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = tr('기록을 저장하지 못했습니다. 내용을 유지했으니 다시 시도해 주세요.');
        });
      }
      return;
    }
    if (!mounted) return;
    setState(() => _saving = false);
    Navigator.pop(context, _text.text);
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return PopScope(
      canPop: !_saving,
      child: SafeArea(
        child: Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom,
          ),
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: sheetInsets,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(widget.title, style: t.titleMedium),
                const SizedBox(height: Sp.lg),
                TextField(
                  controller: _text,
                  readOnly: _saving,
                  autofocus: true,
                  maxLines: 4,
                  minLines: 3,
                  maxLength: RecordStore.diaryMaxLength,
                  textCapitalization: TextCapitalization.sentences,
                  style: t.bodyLarge,
                  decoration: InputDecoration(
                    labelText: tr('한 줄 기록'),
                    hintText: tr('오늘 어떤 일이 있었나요?'),
                    fillColor: AppTheme.inkLift,
                  ),
                ),
                const SizedBox(height: Sp.xs),
                Footnote(tr('기록은 이 기기에만 저장되고 어디에도 전송되지 않습니다.')),
                const SizedBox(height: Sp.xl),
                if (_error != null)
                  Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                FilledButton(
                  onPressed: _saving ? null : _save,
                  child: Text(_saving ? tr('저장 중...') : tr('저장하기')),
                ),
                const SizedBox(height: Sp.xs),
                TextButton(
                  onPressed: _saving ? null : () => Navigator.pop(context),
                  child: Text(tr('닫기')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
