import 'package:flutter/material.dart';

import '../core/record_store.dart';
import '../core/theme.dart';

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
    backgroundColor: AppTheme.inkSoft,
    isScrollControlled: true, // 키보드가 올라와도 입력칸이 가려지지 않게
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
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
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.title,
            style: const TextStyle(
              color: AppTheme.gold,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _text,
            autofocus: true,
            maxLines: 4,
            minLines: 3,
            maxLength: RecordStore.diaryMaxLength,
            textCapitalization: TextCapitalization.sentences,
            style: const TextStyle(color: AppTheme.text, fontSize: 15, height: 1.5),
            decoration: InputDecoration(
              hintText: '오늘 어떤 일이 있었나요?',
              hintStyle: const TextStyle(color: AppTheme.textDim, fontSize: 14),
              counterStyle: const TextStyle(color: AppTheme.textDim, fontSize: 11),
              filled: true,
              fillColor: AppTheme.inkLift,
              contentPadding: const EdgeInsets.all(16),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            '기록은 이 기기에만 저장되고 어디에도 전송되지 않습니다.',
            style: TextStyle(color: AppTheme.textDim, fontSize: 11.5),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () => Navigator.pop(context, _text.text),
            child: const Text('저장하기'),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text(
              '닫기',
              style: TextStyle(color: AppTheme.textDim, fontSize: 13.5),
            ),
          ),
        ],
      ),
    );
  }
}
