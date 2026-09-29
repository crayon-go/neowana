import 'package:flutter/material.dart';

import '../core/analytics.dart';
import '../core/auth_service.dart';
import '../core/firebase_boot.dart';
import '../core/prefs.dart';
import '../core/profile_session.dart';
import '../data/profile.dart';
import '../data/remote/profile_remote.dart';
import 'onboarding_screen.dart';
import 'root_shell.dart';

/// Also wraps the Navigator so pushed editing routes use the same session.
class ProfileSessionScope extends InheritedNotifier<ProfileSession> {
  const ProfileSessionScope({
    super.key,
    required ProfileSession? session,
    required super.child,
  }) : super(notifier: session);

  static ProfileSession? of(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<ProfileSessionScope>()
          ?.notifier ??
      (FirebaseBoot.ready ? ProfileSession.instance : null);
}

/// Capture the account and server baseline when opening a form, not on save.
Future<void> Function(Profile) profileSaveFor(BuildContext context) {
  final session = ProfileSessionScope.of(context);
  final prefs = Prefs.instance;
  final uid = prefs.activeUid;
  final cached = session?.cachedProfile;
  final baseline = session?.remoteProfile ??
      (session?.uid != null && cached != null
          ? RemoteProfile.fromData({
              ...cached.toJson(),
              'profileRevision': prefs.profileRevision,
            })
          : null);
  return (profile) async {
    if (prefs.activeUid != uid || (session != null && session.uid != uid)) {
      throw StateError('로그인 계정이 변경됐어요.');
    }
    if (FirebaseBoot.ready && uid != null) {
      AuthService.instance.requireUser(uid);
    }
    if (session != null) {
      if (!session.initialized) throw StateError('계정을 확인 중이에요.');
      await session.save(profile, baseline: baseline);
    } else {
      await prefs.saveProfile(profile, needsSync: false);
    }
  };
}

class ProfileGate extends StatefulWidget {
  const ProfileGate({super.key, this.session, required this.onProfileChanged});
  final ProfileSession? session;
  final VoidCallback onProfileChanged;

  @override
  State<ProfileGate> createState() => _ProfileGateState();
}

class _ProfileGateState extends State<ProfileGate> {
  bool _editing = false;
  bool _editingMissing = false;
  Profile? _initial;
  // Refreshes may replace the session snapshot, never an open form's baseline.
  late Future<void> Function(Profile) _saveCallback;

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    final prefs = Prefs.instance;
    if (session != null && !session.initialized) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }
    final cached = session == null ? prefs.profile : session.cachedProfile;
    final remote = session?.remoteProfile;
    final conflict = session?.hasConflict == true;
    final unsupported = remote?.exists == true && remote?.revision == null;
    final invalid = prefs.profileError != null ||
        (remote?.exists == true && remote?.isValid == false);
    final needsProfile = session?.needsProfile ?? (cached == null);
    final valid = cached?.isValid == true;
    final canShowRoot = valid &&
        !needsProfile &&
        (session == null ||
            session.loading ||
            session.offline ||
            session.profile?.isValid == true);

    if (!_editing &&
        !conflict &&
        !unsupported &&
        (invalid || needsProfile) &&
        session?.loading != true) {
      _editing = true;
      // Missing server profiles require explicit fresh input, never guest data.
      _initial =
          session?.uid != null && remote?.exists == false ? null : cached;
      _saveCallback = profileSaveFor(context);
    }

    if (remote?.exists != false) _editingMissing = false;
    final showRecovery = unsupported || (conflict && !_editingMissing);
    if (_editing) {
      return Stack(children: [
        Offstage(
          offstage: showRecovery,
          child: Column(children: [
            if (invalid || session?.uid != null)
              ProfileNotice(
                message: invalid
                    ? '기존 데이터를 지우지 않고 생일 정보를 확인해 수정해 주세요.'
                    : _editingMissing
                        ? '이 계정의 미완료 프로필을 확인하고 저장하면 등록을 다시 시도합니다.'
                        : '이 계정에서 사용할 새 프로필을 직접 입력해 주세요.',
                session: session,
                signOut: session?.uid != null,
              ),
            Expanded(
                child: OnboardingScreen(
              key: ObjectKey(_initial),
              initial: _initial,
              onSave: _saveCallback,
              onDone: () {
                Analytics.log('onboarding_complete');
                if (!mounted) return;
                setState(() {
                  _editing = false;
                  _editingMissing = false;
                });
                widget.onProfileChanged();
              },
            )),
          ]),
        ),
        if (showRecovery) _recovery(session!, unsupported),
      ]);
    }
    if (conflict || unsupported) return _recovery(session!, unsupported);
    if (canShowRoot) {
      return RootShell(
        onProfileChanged: widget.onProfileChanged,
        notice: session?.error ?? session?.notice,
        session: session,
      );
    }
    return Scaffold(
        body: Center(
            child: ProfileNotice(
      message: session?.error ?? '프로필을 확인하지 못했어요. 다시 시도해 주세요.',
      session: session,
      signOut: session?.uid != null,
    )));
  }

  Widget _recovery(ProfileSession session, bool unsupported) {
    final local = session.cachedProfile?.toJson();
    final remote = session.remoteProfile;
    String summary(Map<String, dynamic>? raw) => raw == null
        ? '정보 없음'
        : '${raw['name'] ?? ''}\n생일: ${raw['birth'] ?? '확인 필요'}';
    return Scaffold(
        body: SafeArea(
            child: ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text(unsupported ? '프로필 복구 지원이 필요해요' : '사용할 프로필을 선택해 주세요',
            style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 24),
        Text('이 기기\n${summary(local)}'),
        const SizedBox(height: 24),
        Text('서버\n${summary(remote?.raw)}'),
        const SizedBox(height: 24),
        if (unsupported)
          const Text('서버 정보의 버전을 확인할 수 없어 안전하게 저장할 수 없어요. '
              '다시 시도해도 같다면 고객 지원에 문의해 주세요. 기존 데이터는 삭제하지 않습니다.')
        else ...[
          if (remote?.exists == false && session.uid != null)
            FilledButton(
              onPressed: session.loading || session.cachedProfile == null
                  ? null
                  : () => setState(() {
                        _initial = session.cachedProfile;
                        _saveCallback = profileSaveFor(context);
                        _editing = true;
                        _editingMissing = true;
                      }),
              child: const Text('프로필 확인하고 등록'),
            ),
          FilledButton(
            onPressed: session.loading || remote?.exists != true
                ? null
                : () => _choose(session.useServerProfile),
            child: const Text('서버 정보 사용'),
          ),
          OutlinedButton(
            onPressed: session.loading ||
                    session.cachedProfile?.isValid != true ||
                    remote?.exists != true
                ? null
                : () => _choose(session.keepLocalProfile),
            child: const Text('이 기기 수정본 저장'),
          ),
        ],
        ProfileNotice(
          message: session.error ?? '기존 데이터를 지우지 않고 선택한 정보를 적용합니다.',
          session: session,
          signOut: true,
        ),
      ],
    )));
  }

  Future<void> _choose(Future<void> Function() action) async {
    try {
      await action();
      if (mounted) {
        setState(() {
          _editing = false;
          _editingMissing = false;
        });
      }
    } catch (_) {
      // The notifier exposes the failure and leaves both choices available.
    }
  }
}

class ProfileNotice extends StatefulWidget {
  const ProfileNotice(
      {super.key, required this.message, this.session, this.signOut = false});
  final String message;
  final ProfileSession? session;
  final bool signOut;

  @override
  State<ProfileNotice> createState() => _ProfileNoticeState();
}

class _ProfileNoticeState extends State<ProfileNotice> {
  bool _busy = false;
  String? _error;

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } catch (_) {
      if (mounted) setState(() => _error = '요청을 완료하지 못했어요. 다시 시도해 주세요.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = _busy || widget.session?.loading == true;
    return Material(
        child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(_error ?? widget.message),
                if (widget.session != null)
                  Wrap(spacing: 16, children: [
                    TextButton(
                      onPressed:
                          busy ? null : () => _run(widget.session!.refresh),
                      child: const Text('다시 시도'),
                    ),
                    if (widget.signOut)
                      TextButton(
                        onPressed: busy
                            ? null
                            : () => _run(() => AuthService.instance
                                .signOut(expectedUid: widget.session!.uid)),
                        child: const Text('로그아웃'),
                      ),
                  ]),
              ]),
            )));
  }
}
