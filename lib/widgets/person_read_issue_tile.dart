import 'package:flutter/material.dart';

import '../core/lang.dart';
import '../data/remote/connection_repo.dart';
import '../data/remote/contact_repo.dart';
import '../data/remote/people_snapshot.dart';
import '../screens/inyeon/person_input_sheet.dart';
import 'contact_ui.dart';

class PersonReadIssueTile extends StatefulWidget {
  const PersonReadIssueTile(
      {super.key,
      required this.uid,
      required this.issue,
      required this.onRetry});
  final String uid;
  final PersonReadIssue issue;
  final VoidCallback onRetry;

  @override
  State<PersonReadIssueTile> createState() => _PersonReadIssueTileState();
}

class _PersonReadIssueTileState extends State<PersonReadIssueTile> {
  bool _busy = false;
  String? _message;

  Future<void> _repair() async {
    final uid = widget.uid;
    final issue = widget.issue;
    if (_busy || !issue.canRepair || !canWriteContacts(context, uid)) return;
    setState(() => _busy = true);
    try {
      await showPersonInputSheet(context,
          expectedUid: uid,
          initial: issue.draft,
          initialName: issue.raw['name'] is String
              ? String.fromCharCodes(
                  (issue.raw['name'] as String).trim().runes.take(12))
              : null,
          title: tr('지인 정보 확인 및 복구'),
          onContactSave: (profile) => ContactRepo.instance.repair(
              issue.id, profile,
              expectedRaw: issue.raw,
              expectedVersion: issue.version!,
              expectedUid: uid));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _remove() async {
    final uid = widget.uid;
    final issue = widget.issue;
    final link = issue.kind == PersonReadKind.link;
    if (_busy ||
        (!link && !issue.canDelete) ||
        !canWriteContacts(context, uid)) {
      return;
    }
    setState(() => _busy = true);
    try {
      final baseline = link
          ? await ConnectionRepo.instance
              .prepareDisconnect(issue.id, expectedUid: uid)
          : null;
      if (!mounted || !canWriteContacts(context, uid)) return;
      final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialog) => ContactOwnerView(
              uid: uid,
              builder: (context, canWrite) => AlertDialog(
                    title: Text(link ? tr('연결을 끊을까요?') : tr('지인을 삭제할까요?')),
                    content: Text(link
                        ? tr(
                            '현재 서버에서 다시 확인한 {name}님과의 연결을 정리해요. 연결 원본과 양쪽 목록의 연결 정보가 삭제돼요. 다시 연결하려면 새 초대가 필요해요.',
                            {'name': issue.safeName})
                        : tr(
                            '{name}님의 직접 등록한 정보를 삭제해요. 복구하려면 삭제 대신 정보 확인을 선택해 주세요.',
                            {'name': issue.safeName})),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(dialog, false),
                          child: Text(tr('돌아가기'))),
                      TextButton(
                          onPressed: canWrite
                              ? () => Navigator.pop(dialog, true)
                              : null,
                          child: Text(link ? tr('연결 끊기') : tr('삭제'))),
                    ],
                  )));
      if (!mounted || confirmed != true || !canWriteContacts(context, uid)) {
        return;
      }
      String message;
      if (link) {
        await ConnectionRepo.instance
            .disconnect(issue.id, baseline: baseline, expectedUid: uid);
        message = tr('연결 해제를 확인했어요.');
      } else {
        final result = await ContactRepo.instance.removeUnreadable(issue.id,
            expectedRaw: issue.raw,
            expectedVersion: issue.version!,
            expectedUid: uid);
        message = result.status == ContactWriteStatus.superseded
            ? contactSupersededMessage
            : tr('삭제 결과를 확인했어요.');
      }
      if (!mounted || !canWriteContacts(context, uid)) return;
      setState(() => _message = message);
    } catch (error) {
      if (mounted && canWriteContacts(context, uid)) {
        setState(() => _message = contactUserError(error));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ContactOwnerView(
      uid: widget.uid,
      builder: (context, canWrite) {
        final issue = widget.issue;
        final link = issue.kind == PersonReadKind.link;
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(issue.safeName,
                style: Theme.of(context).textTheme.titleMedium),
            Text(issue.label),
            if (_message != null) Text(_message!),
            if (link) ...[
              Text(tr(
                  '상대방에게 본인 프로필을 다시 저장해 달라고 요청한 뒤 목록을 다시 확인해 주세요. 다른 사람의 프로필은 수정할 수 없어요.')),
              TextButton(
                  onPressed: _busy ? null : widget.onRetry,
                  child: Text(tr('목록 다시 확인'))),
            ] else if (issue.canRepair) ...[
              Text(tr(
                  '기존 원본을 보존한 뒤 직접 확인한 정보로 복구해요. 생년월일을 읽을 수 없으면 새로 선택해야 해요.')),
              TextButton(
                  onPressed: _busy || !canWrite ? null : _repair,
                  child: Text(tr('정보 확인 및 복구'))),
            ],
            if (!link && (!issue.canRepair || !issue.canDelete))
              Text(tr('안전하게 처리할 수 없는 저장 상태예요. 원본을 보존하며 고객지원에 문의해 주세요.')),
            if (link || issue.canDelete)
              TextButton(
                  onPressed: _busy || !canWrite ? null : _remove,
                  child: Text(link ? tr('연결 끊기') : tr('지인 삭제'))),
          ]),
        );
      });
}
