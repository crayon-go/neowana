import 'package:flutter/material.dart';

import '../core/lang.dart';
import '../data/remote/contact_repo.dart';
import 'contact_ui.dart';

class ContactPendingPanel extends StatefulWidget {
  const ContactPendingPanel({super.key, required this.uid, this.contactId});
  final String uid;
  final String? contactId;

  @override
  State<ContactPendingPanel> createState() => _ContactPendingPanelState();
}

class _ContactPendingPanelState extends State<ContactPendingPanel> {
  Future<ContactOutbox>? _opening;
  final _busy = <String>{};
  final _conflicts = <String>{};
  final _messages = <String, String>{};
  String? _notice;

  @override
  void didUpdateWidget(ContactPendingPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.uid != widget.uid) {
      _opening = null;
      _busy.clear();
      _conflicts.clear();
      _messages.clear();
      _notice = null;
    }
  }

  Future<void> _retry(ContactOp op, {bool keepServer = false}) async {
    final uid = widget.uid;
    if (_busy.contains(op.id) || !canWriteContacts(context, uid)) return;
    setState(() {
      _busy.add(op.id);
      _messages.remove(op.id);
    });
    try {
      final result = keepServer
          ? await ContactRepo.instance.resolveConflict(op, expectedUid: uid)
          : await ContactRepo.instance.retryPending(op, expectedUid: uid);
      if (!mounted || widget.uid != uid || !canWriteContacts(context, uid)) {
        return;
      }
      setState(() {
        _conflicts.remove(op.id);
        _notice = result.status == ContactWriteStatus.superseded
            ? contactSupersededMessage
            : keepServer
                ? tr('서버 정보를 확인했어요. 확인이 끝난 대기 요청만 정리했어요.')
                : tr('저장 결과를 확인했어요.');
      });
    } catch (error) {
      if (!mounted || widget.uid != uid || !canWriteContacts(context, uid)) {
        return;
      }
      setState(() {
        _messages[op.id] = contactUserError(error);
        if (error is ContactConflictException) _conflicts.add(op.id);
      });
    } finally {
      if (mounted && widget.uid == uid) setState(() => _busy.remove(op.id));
    }
  }

  @override
  Widget build(BuildContext context) => ContactOwnerView(
        uid: widget.uid,
        builder: (context, canWrite) {
          // Opening the journal is local and read-only, never a replay trigger.
          _opening ??= ContactRepo.instance.pendingFor(widget.uid);
          return FutureBuilder<ContactOutbox>(
            key: ValueKey(widget.uid),
            future: _opening,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Text(tr('저장 대기 기록을 읽지 못했어요. 원본을 보존하며 고객지원에 문의해 주세요.'));
              }
              final box = snapshot.data;
              if (box == null || box.uid != widget.uid) {
                return const SizedBox.shrink();
              }
              return ValueListenableBuilder<int>(
                valueListenable: box.changes,
                builder: (context, _, child) {
                  if (box.corruption != null) {
                    return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        child: Text(tr(
                            '저장 대기 기록이 손상되어 원본을 보존했어요. 자동 삭제하거나 재전송하지 않아요. 고객지원에 문의해 주세요.')));
                  }
                  final pending = box.pending
                      .where((op) =>
                          widget.contactId == null ||
                          op.contactId == widget.contactId)
                      .toList();
                  if (pending.isEmpty && _notice == null) {
                    return const SizedBox.shrink();
                  }
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_notice != null) Text(_notice!),
                        if (pending.isNotEmpty) ...[
                          Text(
                              tr('저장 결과 확인이 필요한 요청 {n}건',
                                  {'n': pending.length}),
                              style: Theme.of(context).textTheme.titleMedium),
                          Text(tr(
                              '화면을 닫아도 요청이 취소되지 않아요. 자동 재시도하지 않으며 직접 결과를 확인할 수 있어요.')),
                          if (!canWrite)
                            Text(tr('계정과 서버 프로필을 확인한 뒤 다시 확인할 수 있어요.')),
                        ],
                        for (final op in pending)
                          Padding(
                            key: ValueKey('pending-${op.id}'),
                            padding: const EdgeInsets.only(top: 12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(op.label),
                                if ((op.profile ?? op.expectedRaw)?['name']
                                    case final String name)
                                  Text(String.fromCharCodes(
                                      name.trim().runes.take(12))),
                                if (_messages[op.id] != null)
                                  Text(_messages[op.id]!),
                                OutlinedButton(
                                    onPressed:
                                        !canWrite || _busy.contains(op.id)
                                            ? null
                                            : () => _retry(op),
                                    child: Text(_busy.contains(op.id)
                                        ? tr('결과 확인 중')
                                        : tr('저장 결과 다시 확인'))),
                                if (_conflicts.contains(op.id)) ...[
                                  Text(tr(
                                      '서버 내용은 그대로 유지해요. 취소가 아니며, 이전 요청이 더는 적용되지 않음이 확인될 때만 대기 기록을 정리해요.')),
                                  TextButton(
                                      onPressed: !canWrite ||
                                              _busy.contains(op.id)
                                          ? null
                                          : () => _retry(op, keepServer: true),
                                      child: Text(tr('서버 정보 유지'))),
                                ],
                              ],
                            ),
                          ),
                      ],
                    ),
                  );
                },
              );
            },
          );
        },
      );
}
