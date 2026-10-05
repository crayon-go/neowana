import 'package:flutter/material.dart';

import '../core/analytics.dart';
import '../core/auth_service.dart';
import '../core/firebase_boot.dart';
import '../core/lang.dart';
import '../core/prefs.dart';
import '../core/profile_session.dart';
import '../core/theme.dart';
import '../data/profile.dart';
import '../data/remote/profile_remote.dart';
import '../widgets/mascot.dart';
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
      throw StateError(tr('로그인 계정이 변경됐어요.'));
    }
    if (FirebaseBoot.ready && uid != null) {
      AuthService.instance.requireUser(uid);
    }
    if (session != null) {
      if (!session.initialized) throw StateError(tr('계정을 확인 중이에요.'));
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
                    ? tr('기존 데이터를 지우지 않고 생일 정보를 확인해 수정해 주세요.')
                    : _editingMissing
                        ? tr('이 계정의 미완료 프로필을 확인하고 저장하면 등록을 다시 시도합니다.')
                        : tr('이 계정에서 사용할 새 프로필을 직접 입력해 주세요.'),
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
    // 프로필을 못 연 화면 전체를 초롱이 맡는다. 다시 확인하는 동안에는 기다린다.
    final checking = session?.loading == true;
    return Scaffold(
        body: SafeArea(
            child: Center(
                child: SingleChildScrollView(
                    padding: const EdgeInsets.all(Sp.page),
                    child: ProfileNotice(
                      message:
                          session?.error ?? tr('프로필을 확인하지 못했어요. 다시 시도해 주세요.'),
                      session: session,
                      signOut: session?.uid != null,
                      mascot: checking
                          ? MascotPose.chorongWait
                          : MascotPose.chorongSorry,
                      title: checking ? tr('프로필을 확인하고 있어요') : tr('프로필을 열지 못했어요'),
                    )))));
  }

  Widget _recovery(ProfileSession session, bool unsupported) {
    final local = session.cachedProfile?.toJson();
    final remote = session.remoteProfile;
    String summary(Map<String, dynamic>? raw) => raw == null
        ? tr('정보 없음')
        : tr('{name}\n생일: {birth}', {
            'name': raw['name'] ?? '',
            'birth': raw['birth'] ?? tr('확인 필요'),
          });
    // 충돌·복구도 초롱이 안내한다. 고를 거리(두 요약과 버튼)는 그 아래 행동 자리에 둔다.
    return Scaffold(
        body: SafeArea(
            child: ListView(
      padding: const EdgeInsets.all(24),
      children: [
        MascotState(
          pose: unsupported
              ? MascotPose.chorongSorry
              : MascotPose.chorongSurprised,
          title: unsupported ? tr('프로필 복구 지원이 필요해요') : tr('사용할 프로필을 선택해 주세요'),
          body: unsupported ? _unsupportedText : null,
          center: false,
          height: 112,
          action: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(tr('이 기기\n{summary}', {'summary': summary(local)})),
              const SizedBox(height: Sp.xxl),
              Text(tr('서버\n{summary}', {'summary': summary(remote?.raw)})),
              if (!unsupported) ...[
                const SizedBox(height: Sp.xxl),
                ..._recoveryChoices(session),
              ],
            ],
          ),
        ),
        const SizedBox(height: Sp.lg),
        ProfileNotice(
          message: session.error ?? tr('기존 데이터를 지우지 않고 선택한 정보를 적용합니다.'),
          session: session,
          signOut: true,
        ),
      ],
    )));
  }

  static String get _unsupportedText => tr('서버 정보의 버전을 확인할 수 없어 안전하게 저장할 수 없어요. '
      '다시 시도해도 같다면 고객 지원에 문의해 주세요. 기존 데이터는 삭제하지 않습니다.');

  /// 충돌 때 고르는 버튼들. 순서·조건은 예전 그대로, 사이만 띄운다.
  List<Widget> _recoveryChoices(ProfileSession session) {
    final remote = session.remoteProfile;
    return [
      if (remote?.exists == false && session.uid != null) ...[
        FilledButton(
          onPressed: session.loading || session.cachedProfile == null
              ? null
              : () => setState(() {
                    _initial = session.cachedProfile;
                    _saveCallback = profileSaveFor(context);
                    _editing = true;
                    _editingMissing = true;
                  }),
          child: Text(tr('프로필 확인하고 등록')),
        ),
        const SizedBox(height: Sp.sm),
      ],
      FilledButton(
        onPressed: session.loading || remote?.exists != true
            ? null
            : () => _choose(session.useServerProfile),
        child: Text(tr('서버 정보 사용')),
      ),
      const SizedBox(height: Sp.sm),
      OutlinedButton(
        onPressed: session.loading ||
                session.cachedProfile?.isValid != true ||
                remote?.exists != true
            ? null
            : () => _choose(session.keepLocalProfile),
        child: Text(tr('이 기기 수정본 저장')),
      ),
    ];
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
      {super.key,
      required this.message,
      this.session,
      this.signOut = false,
      this.mascot,
      this.title})
      : assert(mascot == null || title != null);
  final String message;
  final ProfileSession? session;
  final bool signOut;

  /// 있으면 화면 전체를 맡는 안내가 된다: 초롱 → [title] → 메시지 → 버튼.
  /// 없으면 다른 화면 위에 얹는 한 줄 알림 그대로다.
  final MascotPose? mascot;
  final String? title;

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
      if (mounted) setState(() => _error = tr('요청을 완료하지 못했어요. 다시 시도해 주세요.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = _busy || widget.session?.loading == true;
    final actions = widget.session == null
        ? null
        : Wrap(alignment: WrapAlignment.center, spacing: 16, children: [
            TextButton(
              onPressed: busy ? null : () => _run(widget.session!.refresh),
              child: Text(tr('다시 시도')),
            ),
            if (widget.signOut)
              TextButton(
                onPressed: busy
                    ? null
                    : () => _run(() => AuthService.instance
                        .signOut(expectedUid: widget.session!.uid)),
                child: Text(tr('로그아웃')),
              ),
          ]);
    final mascot = widget.mascot;
    if (mascot != null) {
      // 다시 시도하는 동안은 기다리고, 실패하면 미안한 얼굴로 돌아온다.
      return MascotState(
        pose: _busy
            ? MascotPose.chorongWait
            : _error != null
                ? MascotPose.chorongSorry
                : mascot,
        title: widget.title!,
        body: _error ?? widget.message,
        action: actions,
      );
    }
    return Material(
        child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(_error ?? widget.message),
                ?actions,
              ]),
            )));
  }
}
