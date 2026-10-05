import 'package:flutter/material.dart';

import '../../core/inyeon_theme.dart';
import '../../core/lang.dart';
import '../../core/theme.dart';
import '../../data/profile.dart';
import '../../data/remote/contact_repo.dart';
import '../../widgets/birth_input.dart';
import '../../widgets/contact_ui.dart';
import '../../widgets/ui.dart';

/// 사람 정보 입력 바텀시트. 수동 연락처 추가/수정에 쓴다.
/// 저장하면 [Profile]을 돌려주고, 닫으면 null.
/// [onSave]가 있으면 성공한 뒤에만 닫는다. 호출자는 반환 후 중복 저장하지 않는다.
Future<Profile?> showPersonInputSheet(
  BuildContext context, {
  Profile? initial,
  String? initialName,
  String? expectedUid,
  String? title,
  Future<void> Function(Profile)? onSave,
  Future<ContactWriteResult> Function(Profile)? onContactSave,
}) {
  assert(onContactSave == null || expectedUid != null);
  return showModalBottomSheet<Profile>(
    context: context,
    isScrollControlled: true,
    backgroundColor: InyeonTheme.background,
    constraints: BoxConstraints(
      maxWidth: 600,
      maxHeight: MediaQuery.sizeOf(context).height * 0.95,
    ),
    builder: (_) => InyeonTheme.wrap(_PersonSheet(
        initial: initial,
        initialName: initialName,
        expectedUid: expectedUid,
        title: title ?? tr('지인 등록'),
        onSave: onSave,
        onContactSave: onContactSave)),
  );
}

class _PersonSheet extends StatefulWidget {
  const _PersonSheet(
      {this.initial,
      this.initialName,
      this.expectedUid,
      required this.title,
      this.onSave,
      this.onContactSave});

  final Profile? initial;
  final String? initialName;
  final String? expectedUid;
  final String title;
  final Future<void> Function(Profile)? onSave;
  final Future<ContactWriteResult> Function(Profile)? onContactSave;

  @override
  State<_PersonSheet> createState() => _PersonSheetState();
}

class _PersonSheetState extends State<_PersonSheet> {
  late final _name = TextEditingController(
      text: widget.initial?.name ?? widget.initialName ?? '');
  late final _birthInput = BirthInputController(initial: widget.initial)
    ..addListener(_changed);
  bool _saving = false;
  String? _saveError;
  ContactOp? _pending;
  bool _conflict = false;
  bool _terminal = false;
  bool _differentPending = false;

  bool get _canWrite =>
      widget.expectedUid == null ||
      canWriteContacts(context, widget.expectedUid!);

  bool get _ownerCurrent =>
      widget.expectedUid == null ||
      contactOwnerIsCurrent(context, widget.expectedUid!);

  void _changed() => setState(() => _saveError = null);

  @override
  void dispose() {
    _name.dispose();
    _birthInput.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || _terminal || !_canWrite) return;
    final name = _name.text.trim();
    final profile = _birthInput.profile(
      name: name,
      gender: widget.initial?.gender ?? Gender.unspecified,
    );
    if (name.isEmpty || profile == null || !profile.isValid) return;
    setState(() {
      _saving = true;
      _saveError = null;
    });
    try {
      final ContactWriteResult? result;
      if (_pending != null) {
        final box = await ContactRepo.instance.pendingFor(widget.expectedUid!);
        if (!mounted || !_canWrite) return;
        // A native transaction can finish after the bounded UI waiter expires.
        // An acknowledged job must not be dispatched again from this stale form.
        if (box.corruption == null &&
            !box.pending.any((op) => op.id == _pending!.id)) {
          setState(() {
            _pending = null;
            _terminal = true;
            _conflict = false;
            _saveError = tr('이전 요청의 확인이 끝났어요. 목록에서 최신 저장 상태를 확인해 주세요.');
          });
          return;
        }
        result = await ContactRepo.instance
            .retryPending(_pending!, expectedUid: widget.expectedUid!);
      } else if (widget.onContactSave != null) {
        result = await widget.onContactSave!(profile);
      } else {
        await widget.onSave?.call(profile);
        result = null;
      }
      if (!mounted || !_canWrite) return;
      if (result?.status == ContactWriteStatus.superseded ||
          _differentPending) {
        setState(() {
          _terminal = true;
          _pending = null;
          _saveError = result?.status == ContactWriteStatus.superseded
              ? contactSupersededMessage
              : tr('이전 요청의 결과를 확인했어요. 지금 입력한 내용은 저장하지 않았어요. 목록에서 최신 정보를 다시 열어 주세요.');
        });
        return;
      }
      // A dismissed sheet must never pop the underlying detail route.
      if (ModalRoute.of(context)?.isCurrent == true) {
        Navigator.pop(context, profile);
      }
    } catch (error) {
      if (mounted && _ownerCurrent) {
        setState(() {
          _saveError = contactUserError(error);
          _pending = switch (error) {
            ContactUnconfirmedException() => error.op,
            ContactConflictException() => error.op,
            ContactPendingException() => error.pending,
            _ => _pending,
          };
          _conflict = error is ContactConflictException;
          if (error is ContactPendingException) _differentPending = true;
        });
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _keepServer() async {
    if (_saving || !_canWrite || _pending == null) return;
    setState(() => _saving = true);
    try {
      final result = await ContactRepo.instance
          .resolveConflict(_pending!, expectedUid: widget.expectedUid!);
      if (!mounted || !_canWrite) return;
      setState(() {
        _terminal = true;
        _pending = null;
        _conflict = false;
        _saveError = result.status == ContactWriteStatus.superseded
            ? contactSupersededMessage
            : tr('서버 정보를 유지했어요. 목록에서 최신 정보를 다시 확인해 주세요.');
      });
    } catch (error) {
      if (mounted && _canWrite) {
        setState(() => _saveError = contactUserError(error));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.expectedUid != null) {
      return ContactOwnerView(
          uid: widget.expectedUid!,
          builder: (context, canWrite) => _form(context, canWrite));
    }
    return _form(context, true);
  }

  Widget _form(BuildContext context, bool canWrite) {
    final t = Theme.of(context).textTheme;
    final profile = _birthInput.profile(name: _name.text.trim());
    final canSave = canWrite &&
        !_saving &&
        !_terminal &&
        _name.text.trim().isNotEmpty &&
        profile?.isValid == true;

    return SafeArea(
      child: AbsorbPointer(
        absorbing: _saving,
        child: Padding(
          padding:
              EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
          child: SingleChildScrollView(
            padding: sheetInsets,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(widget.title, style: t.titleMedium),
                const SizedBox(height: Sp.xs),
                Text(
                  tr('상대방의 동의를 받아 입력해 주세요. 입력한 정보는 본인 계정의 서버에 비공개로 저장되며, 다른 사람에게 공유되지 않아요.'),
                  style: t.bodySmall,
                ),
                const SizedBox(height: Sp.xxl),
                Text(tr('이름 또는 별명 (필수)'), style: t.titleSmall),
                const SizedBox(height: Sp.sm),
                TextField(
                  enabled:
                      !_saving && _pending == null && !_terminal && canWrite,
                  controller: _name,
                  onChanged: (_) => _changed(),
                  maxLength: 12,
                  style: t.titleSmall,
                  decoration: InputDecoration(
                    hintText: tr('목록에 표시할 이름'),
                    counterText: '',
                  ),
                ),
                const SizedBox(height: Sp.xxl),
                AbsorbPointer(
                    absorbing: _pending != null || _terminal || !canWrite,
                    child: BirthInputFields(controller: _birthInput)),
                const SizedBox(height: Sp.section),
                if (_saveError != null || profile?.validationError != null)
                  Text(_saveError ?? profile!.validationError!,
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.error)),
                FilledButton(
                  onPressed: canSave ? _save : null,
                  child: Text(_saving
                      ? tr('저장 결과 확인 중')
                      : _pending != null
                          ? tr('저장 결과 다시 확인')
                          : tr('저장')),
                ),
                if (!canWrite) Text(tr('계정과 서버 프로필을 확인한 뒤 저장 결과를 확인해 주세요.')),
                if (_conflict && _pending != null) ...[
                  Text(tr(
                      '서버 내용을 유지해요. 취소가 아니며 이전 요청이 더는 적용되지 않음이 확인될 때만 대기 기록을 정리해요.')),
                  TextButton(
                      onPressed: canWrite ? _keepServer : null,
                      child: Text(tr('서버 정보 유지'))),
                ],
                if (_pending != null || _terminal) ...[
                  Text(tr('닫아도 요청이 취소되지 않아요. 인연 목록에서 저장 상태를 다시 확인할 수 있어요.')),
                  TextButton(
                      onPressed: () {
                        if (ModalRoute.of(context)?.isCurrent == true) {
                          Navigator.pop(context);
                        }
                      },
                      child: Text(tr('목록에서 저장 상태 확인'))),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
