import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../core/auth_service.dart';
import '../core/firebase_boot.dart';
import '../core/lang.dart';
import '../core/prefs.dart';
import '../core/record_store.dart';
import '../data/day_record.dart';

/// Shares a local backup, not proof of durable storage. Callers must separately
/// confirm any subsequent deletion, even when the native share reports success.
Future<void> showRecordExport(
  BuildContext context, {
  required RecordStore store,
}) =>
    _showRecordExport(context, store: store, share: SharePlus.instance.share);

@visibleForTesting
Future<void> showRecordExportForTesting(
  BuildContext context, {
  required RecordStore store,
  required Future<ShareResult> Function(ShareParams) share,
}) =>
    _showRecordExport(context, store: store, share: share);

enum _ExportFormat { json, csv }

Future<void> _showRecordExport(
  BuildContext context, {
  required RecordStore store,
  required Future<ShareResult> Function(ShareParams) share,
}) async {
  final prefs = Prefs.instance;
  final uid = store.ownerUid;
  var invalidated = false;
  bool scopeIsCurrent() {
    if (invalidated || !context.mounted) return false;
    try {
      return identical(prefs, Prefs.instance) &&
          prefs.activeUid == uid &&
          identical(RecordStore.current, store) &&
          (!FirebaseBoot.ready || AuthService.instance.user?.uid == uid);
    } catch (_) {
      return false;
    }
  }

  if (!scopeIsCurrent()) return;
  void checkScope() {
    if (!scopeIsCurrent()) invalidated = true;
  }

  void notice(String message) {
    if (!scopeIsCurrent()) return;
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text(message)));
  }

  prefs.profileChanges.addListener(checkScope);
  StreamSubscription<dynamic>? authChanges;
  try {
    if (FirebaseBoot.ready) {
      authChanges = AuthService.instance.authState.listen((user) {
        if (user?.uid != uid) invalidated = true;
      }, onError: (Object _) => invalidated = true);
    }
    Rect? origin;
    final format = await showDialog<_ExportFormat>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        constraints: const BoxConstraints(maxWidth: 480),
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        scrollable: true,
        title: Text(tr('기록 내보내기')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(uid == null
                ? tr('이 기기의 게스트 기록만 내보냅니다.')
                : tr('현재 계정의 이 기기 기록만 내보냅니다.')),
            const SizedBox(height: 12),
            Text(tr('민감한 일기가 포함되며 파일은 암호화되지 않습니다. '
                '전달할 앱과 보관 위치를 신중하게 선택해 주세요.')),
            const SizedBox(height: 12),
            Text(tr('JSON: 읽을 수 없는 항목과 복구 원본을 포함한 백업\n'
                'CSV: 유효한 기록의 날짜, 평가, 저장점수, 일기')),
            Text(tr('내보낸 파일을 앱에 다시 가져오는 기능은 아직 제공하지 않아요.')),
            const SizedBox(height: 12),
            Text(tr('CSV에는 복구 원본이 포함되지 않습니다. '
                '손상된 기록이 있다면 JSON 백업을 권장합니다.')),
            const SizedBox(height: 12),
            Text(tr('공유 화면에서 파일 앱 등 보관할 앱을 선택할 수 있습니다. '
                '파일 전달 후 선택한 앱에서 저장 여부를 확인해 주세요.')),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(tr('취소')),
          ),
          for (final format in _ExportFormat.values)
            Builder(builder: (buttonContext) {
              return TextButton(
                onPressed: () {
                  // Capture the live button before the dialog route disappears.
                  final box = buttonContext.findRenderObject();
                  if (box is RenderBox && box.hasSize && !box.size.isEmpty) {
                    origin = box.localToGlobal(Offset.zero) & box.size;
                  }
                  Navigator.pop(dialogContext, format);
                },
                child: Text(format.name.toUpperCase()),
              );
            }),
        ],
      ),
    );
    if (format == null || !scopeIsCurrent()) return;
    final snapshot = await store.exportSnapshot();
    if (!scopeIsCurrent()) return;
    if (!store.hasExportData) {
      notice(tr('내보낼 기록이 없어요.'));
      return;
    }
    if (format == _ExportFormat.csv && store.stats.recordedDays == 0) {
      notice(tr('CSV로 내보낼 일기나 평가가 없어요. 복구 원본은 JSON으로 보관할 수 있어요.'));
      return;
    }
    final bytes = format == _ExportFormat.json
        ? Uint8List.fromList(utf8.encode(jsonEncode(snapshot)))
        : recordExportCsv(snapshot);
    final params = ShareParams(
      files: [
        XFile.fromData(bytes,
            mimeType:
                format == _ExportFormat.json ? 'application/json' : 'text/csv'),
      ],
      fileNameOverrides: ['records.${format.name}'],
      sharePositionOrigin: origin,
    );
    if (!scopeIsCurrent()) return;
    if (origin == null || origin!.isEmpty) {
      notice(tr('공유 위치를 확인하지 못했어요. 다시 시도해 주세요.'));
      return;
    }
    final result = await share(params);
    if (!scopeIsCurrent()) return;
    notice(switch (result.status) {
      ShareResultStatus.success => tr('파일을 전달했어요. 선택한 앱에서 저장 여부를 확인해 주세요.'),
      ShareResultStatus.dismissed => tr('파일 전달을 취소했어요. 저장 여부는 확인되지 않았어요.'),
      ShareResultStatus.unavailable =>
        tr('파일 전달 결과를 확인할 수 없어요. 선택한 앱에서 저장 여부를 확인해 주세요.'),
    });
  } catch (_) {
    notice(tr('기록 파일을 준비하거나 전달하지 못했어요. 다시 시도해 주세요.'));
  } finally {
    prefs.profileChanges.removeListener(checkScope);
    await authChanges?.cancel();
  }
}

@visibleForTesting
Uint8List recordExportCsv(Map<String, dynamic> snapshot) {
  String cell(String value) {
    // Quoting alone does not stop spreadsheets from evaluating a formula.
    if (RegExp(r'^[\s\x00-\x1f\x7f\ufeff]*[=+\-@＝＋－＠]').hasMatch(value) ||
        RegExp(r'^[\t\r\n]').hasMatch(value)) {
      value = "'$value";
    }
    return '"${value.replaceAll('"', '""')}"';
  }

  final rows = <String>[tr('날짜,평가,저장점수,일기')];
  final records = snapshot['validRecords'] as Map<String, dynamic>;
  final keys = records.keys.toList()..sort();
  for (final key in keys) {
    final record =
        DayRecord.fromJson(key, records[key] as Map<String, dynamic>);
    if (record.isEmpty) continue;
    rows.add([
      '${key.substring(0, 4)}-${key.substring(4, 6)}-${key.substring(6, 8)}',
      record.hit?.label ?? '',
      record.total?.toString() ?? '',
      record.diary ?? '',
    ].map(cell).join(','));
  }
  return Uint8List.fromList(utf8.encode('\ufeff${rows.join('\r\n')}\r\n'));
}
