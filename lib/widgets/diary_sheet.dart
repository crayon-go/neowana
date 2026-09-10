import 'package:flutter/material.dart';

import '../core/record_store.dart';
import '../core/theme.dart';
import 'ui.dart';

/// 그날 한 줄을 남기는 입력 시트.
///
/// 저장을 누르면 입력한 글을, 취소하거나 밖을 누르면 null을 돌려준다.
/// 빈 문자열을 돌려주는 것은 "지우기"를 뜻한다.
Future<String?> showDiarySheet(
  BuildContext context, {
  required String title,
  String? initial,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true, // 키보드가 올라와도 입력칸이 가려지지 않게
    builder: (_) => _DiarySheet(title: title, initial: initial),
  );
}

class _DiarySheet extends StatefulWidget {
  const _DiarySheet({required this.title, this.initial});

  final String title;
  final String? initial;

  @override
  State<_DiarySheet> createState() => _DiarySheetState();
}

class _DiarySheetState extends State<_DiarySheet> {
  late final TextEditingController _text =
      TextEditingController(text: widget.initial ?? '');

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: Padding(
          padding: sheetInsets,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(widget.title, style: t.titleMedium),
              const SizedBox(height: Sp.lg),
              TextField(
                controller: _text,
                autofocus: true,
                maxLines: 4,
                minLines: 3,
                maxLength: RecordStore.diaryMaxLength,
                textCapitalization: TextCapitalization.sentences,
                style: t.bodyLarge,
                decoration: const InputDecoration(
                  hintText: '오늘 어떤 일이 있었나요?',
                  fillColor: AppTheme.inkLift,
                ),
              ),
              const SizedBox(height: Sp.xs),
              const Footnote('기록은 이 기기에만 저장되고 어디에도 전송되지 않습니다.'),
              const SizedBox(height: Sp.xl),
              FilledButton(
                onPressed: () => Navigator.pop(context, _text.text),
                child: const Text('저장하기'),
              ),
              const SizedBox(height: Sp.xs),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('닫기'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
