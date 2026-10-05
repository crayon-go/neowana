import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

import '../core/analytics.dart';
import '../core/auth_service.dart';
import '../core/consent.dart';
import '../core/firebase_boot.dart';
import '../core/notifications.dart';
import '../core/lang.dart';
import '../core/prefs.dart';
import '../core/record_store.dart';
import '../core/theme.dart';
import '../data/remote/user_repo.dart';
import '../widgets/ui.dart';
import '../widgets/record_export.dart';
import 'legal_screen.dart';
import 'login_screen.dart';
import 'onboarding_screen.dart';
import 'profile_gate.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.onProfileChanged});

  final VoidCallback onProfileChanged;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late bool _notify = Prefs.instance.notifyEnabled;
  late bool _analytics = Prefs.instance.analyticsEnabled;
  late int _hour = Prefs.instance.notifyHour;
  late int _minute = Prefs.instance.notifyMinute;
  bool _notificationBusy = false;
  String? _notificationError;
  bool? _retryNotificationEnabled;
  TimeOfDay? _retryNotificationTime;
  bool _privacyOptionsRequired = false;
  bool _deleting = false;

  @override
  void initState() {
    super.initState();
    ConsentManager.isPrivacyOptionsRequired().then((required) {
      if (mounted) setState(() => _privacyOptionsRequired = required);
    }).catchError((Object error) {
      debugPrint('광고 개인정보 설정 조회 실패: $error');
    });
  }

  static String _ampm(int hour, int minute) {
    final args = {'h': hour % 12 == 0 ? 12 : hour % 12, 'm': minute};
    if (hour < 12) {
      return minute == 0 ? tr('오전 {h}시', args) : tr('오전 {h}시 {m}분', args);
    }
    return minute == 0 ? tr('오후 {h}시', args) : tr('오후 {h}시 {m}분', args);
  }

  Future<void> _applyNotifications({bool? enabled, TimeOfDay? time}) async {
    if (_notificationBusy) return;
    setState(() {
      _notificationBusy = true;
      _notificationError = null;
      _retryNotificationEnabled = enabled;
      _retryNotificationTime = time;
    });
    var saved = false;
    try {
      if (enabled == true &&
          !await Notifications.instance.requestPermission()) {
        await Prefs.instance.setNotifyEnabled(false);
        saved = true;
        await Notifications.instance.cancelAll();
        _retryNotificationEnabled = true;
        _notificationError = tr('알림 권한이 없어요. 기기 설정에서 허용한 뒤 다시 켜 주세요.');
        return;
      }
      if (time != null) {
        await Prefs.instance.setNotifyTime(time.hour, time.minute);
      }
      if (enabled != null) await Prefs.instance.setNotifyEnabled(enabled);
      _retryNotificationEnabled = null;
      _retryNotificationTime = null;
      saved = true;
      final scheduled = await Notifications.instance.scheduleDaily();
      if (Prefs.instance.notifyEnabled && !scheduled) {
        await Prefs.instance.setNotifyEnabled(false);
        _retryNotificationEnabled = true;
        _notificationError = tr('알림을 예약하지 못했어요. 기기의 알림 권한과 지원 여부를 확인해 주세요.');
      }
    } catch (_) {
      _notificationError = saved
          ? tr('설정은 저장됐지만 알림 예약·취소 결과를 확인하지 못했어요. 다시 시도해 주세요.')
          : tr('알림 설정을 저장하지 못했어요. 다시 시도해 주세요.');
    } finally {
      if (mounted) {
        setState(() {
          _notify = Prefs.instance.notifyEnabled;
          _hour = Prefs.instance.notifyHour;
          _minute = Prefs.instance.notifyMinute;
          _notificationBusy = false;
        });
      }
    }
  }

  Future<void> _pickNotificationTime() async {
    if (_notificationBusy) return;
    setState(() => _notificationBusy = true);
    TimeOfDay? picked;
    try {
      picked = await showTimePicker(
          context: context,
          initialTime: TimeOfDay(hour: _hour, minute: _minute),
          helpText: tr('알림 받을 시간 (한국시간)'));
    } finally {
      if (mounted) setState(() => _notificationBusy = false);
    }
    if (mounted && picked != null) await _applyNotifications(time: picked);
  }

  static String _accountLabel(User user) {
    if (user.email != null && user.email!.isNotEmpty) return user.email!;
    final provider =
        user.providerData.isEmpty ? '' : user.providerData.first.providerId;
    return switch (provider) {
      'google.com' => tr('Google 계정'),
      'apple.com' => tr('Apple 계정'),
      'oidc.kakao' => tr('카카오 계정'),
      _ => tr('소셜 계정'),
    };
  }

  Future<void> _signOut() async {
    if (_deleting) return;
    await AuthService.instance.signOut();
    if (mounted) setState(() {});
  }

  Future<void> _deleteAccount() async {
    if (_deleting) return;
    final actor = AuthService.instance.user;
    if (actor == null) return;
    final uid = actor.uid;
    final records = RecordStore.current;
    final canExport = records != null &&
        records.ownerUid == uid &&
        Prefs.instance.activeUid == uid &&
        records.hasExportData;
    setState(() => _deleting = true);
    var accepted = false;
    var requesting = false;
    final acceptedMessage = tr('삭제 요청이 접수됐어요. 앱을 닫아도 서버에서 정리하고 '
        '실패한 작업은 재시도해요. 이 기기의 운세 기록은 남아 있어요.');
    try {
      final choice = await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
          scrollable: true,
          title: Text(tr('계정을 삭제할까요?')),
          content: Text(
            tr('친구 연결, 초대코드, 등록한 지인 등 서버 정보의 '
                    '삭제를 요청해요. 접수 후 서버에서 정리하며 되돌릴 수 없어요.\n\n'
                    '삭제 완료 후 재생성 방지를 위한 최소 처리 기록은 30일간 '
                    '보관해요. 기기의 기록을 자동으로 지우지는 않지만, 계정을 삭제하면 '
                    '해당 계정의 기록은 앱에서 다시 열 수 없어요.') +
                (canExport
                    ? '\n\n${tr('필요한 기록은 먼저 내보내 주세요. 내보내기 후 삭제를 원하면 다시 삭제를 선택해 주세요.')}'
                    : ''),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(tr('취소')),
            ),
            if (canExport)
              TextButton(
                onPressed: () => Navigator.pop(context, 'export'),
                child: Text(tr('기록 내보내기')),
              ),
            TextButton(
              onPressed: () => Navigator.pop(context, 'delete'),
              child: Text(tr('삭제'), style: const TextStyle(color: AppTheme.gold)),
            ),
          ],
        ),
      );
      AuthService.instance.requireUser(uid);
      if (!mounted) return;
      if (choice == 'export' && canExport) {
        await showRecordExport(context, store: records);
        return; // Sharing must never automatically continue into account deletion.
      }
      if (choice != 'delete') return;
      final providers = actor.providerData
          .map((p) => p.providerId)
          .where(
            (id) =>
                id == 'password' ||
                id == 'google.com' ||
                id == 'apple.com' ||
                id.startsWith('oidc.'),
          )
          .toSet();
      if (providers.isEmpty) {
        throw FirebaseAuthException(code: 'unsupported-provider');
      }
      final provider = await showDialog<String>(
        context: context,
        builder: (context) => SimpleDialog(
          title: Text(tr('본인 확인 방법')),
          children: [
            for (final id in providers)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(context, id),
                child: Text(switch (id) {
                  'password' => tr('이메일 · 비밀번호'),
                  'google.com' => 'Google',
                  'apple.com' => 'Apple',
                  'oidc.kakao' => tr('카카오'),
                  _ => id,
                }),
              ),
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context),
              child: Text(tr('취소')),
            ),
          ],
        ),
      );
      AuthService.instance.requireUser(uid);
      if (provider == null || !mounted) return;
      String? password;
      try {
        if (provider == 'password') {
          password = await showDialog<String>(
            context: context,
            builder: (_) => _DeletionPasswordDialog(email: actor.email ?? ''),
          );
          AuthService.instance.requireUser(uid);
          if (password == null || !mounted) return;
        }
        await AuthService.instance.reauthenticateForDeletion(
          expectedUid: uid,
          providerId: provider,
          password: password,
        );
      } finally {
        password = null;
      }
      AuthService.instance.requireUser(uid);
      if (!mounted) return;
      requesting = true;
      await UserRepo.instance.requestAccountDeletion(expectedUid: uid);
      accepted = true;
      AuthService.instance.requireUser(uid);
      // 접수 성공은 로그아웃 실패와 별개이며, 삭제 완료를 뜻하지 않는다.
      _showMessage(acceptedMessage);
      await AuthService.instance.signOut(expectedUid: uid);
    } on FirebaseAuthException catch (e) {
      _showMessage(accepted
          ? tr('{accepted} 로그아웃 상태를 확인해 주세요.',
              {'accepted': acceptedMessage})
          : switch (e.code) {
              'account-changed' => requesting
                  ? tr('로그인 계정이 변경됐어요. 현재 계정을 확인해 주세요.'
                      ' 이전 계정의 삭제 접수 여부는 확인하지 못했어요.')
                  : tr('로그인 계정이 변경됐어요. 현재 계정을 확인해 주세요.'),
              'wrong-password' ||
              'invalid-credential' =>
                tr('비밀번호 또는 인증 정보가 맞지 않아요. 다시 시도해 주세요.'),
              'unsupported-provider' =>
                tr('이 계정의 본인 확인 방법은 지원하지 않아요. 삭제 요청을 보내지 않았어요.'),
              'web-context-canceled' ||
              'popup-closed-by-user' ||
              'canceled' =>
                tr('본인 확인을 취소했어요. 삭제 요청을 보내지 않았어요.'),
              _ => tr('본인 확인에 실패했어요. 삭제 요청을 보내지 않았어요. 다시 시도해 주세요.'),
            });
    } on SignInWithAppleAuthorizationException catch (e) {
      _showMessage(e.code == AuthorizationErrorCode.canceled
          ? tr('본인 확인을 취소했어요. 삭제 요청을 보내지 않았어요.')
          : tr('Apple 본인 확인에 실패했어요. 삭제 요청을 보내지 않았어요.'));
    } on GoogleSignInException catch (e) {
      _showMessage(e.code == GoogleSignInExceptionCode.canceled
          ? tr('본인 확인을 취소했어요. 삭제 요청을 보내지 않았어요.')
          : tr('Google 본인 확인에 실패했어요. 삭제 요청을 보내지 않았어요.'));
    } on FirebaseFunctionsException catch (e) {
      _showMessage(switch (e.code) {
        'not-found' ||
        'unimplemented' =>
          tr('서버 삭제 기능이 아직 배포되지 않았거나 사용할 수 없어요. 삭제 요청에 실패했어요.'),
        'unauthenticated' ||
        'failed-precondition' =>
          tr('최근 본인 확인이 필요해요. 다시 인증하고 삭제 요청을 재시도해 주세요.'),
        'permission-denied' => tr('로그인 계정이 변경됐거나 인증 계정이 일치하지 않아요. '
            '이번 삭제 요청은 접수되지 않았어요. 이전에 접수된 작업은 취소되지 않아요.'),
        _ => tr('삭제 요청 접수를 확인하지 못했어요. 같은 계정으로 재시도해 주세요.'),
      });
    } catch (_) {
      _showMessage(accepted
          ? tr('{accepted} 로그아웃하지 못했어요.', {'accepted': acceptedMessage})
          : requesting
              ? tr('삭제 요청 접수를 확인하지 못했어요. 같은 계정으로 재시도해 주세요.')
              : tr('본인 확인에 실패했어요. 삭제 요청을 보내지 않았어요. 다시 시도해 주세요.'));
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  /// 언어를 바꾸면 앱이 첫 화면부터 그 언어로 다시 그려진다.
  Future<void> _pickLang() async {
    final saved = Prefs.instance.appLang;
    final picked = await showModalBottomSheet<String>(
      context: context,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (code, label) in [
              ('', tr('기기 언어 따르기')),
              for (final lang in AppLang.values) (lang.code, lang.nativeName),
            ])
              ListTile(
                title: Text(label),
                trailing: (saved ?? '') == code
                    ? const Icon(Icons.check_rounded, color: AppTheme.gold)
                    : null,
                onTap: () => Navigator.pop(sheet, code),
              ),
          ],
        ),
      ),
    );
    if (picked == null || !mounted || picked == (saved ?? '')) return;
    final code = picked.isEmpty ? null : picked;
    await Prefs.instance.setAppLang(code);
    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
    applyLang(L.resolve(code));
  }

  @override
  Widget build(BuildContext context) {
    final profile = Prefs.instance.profile;
    final saveProfile = profileSaveFor(context);

    return Scaffold(
      appBar: AppBar(title: Text(tr('설정'))),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: Sp.sm),
        children: [
          _SectionLabel(tr('내 정보')),
          _Row(
            title: tr('생년월일 · 이름'),
            subtitle: profile == null
                ? null
                : '${profile.birth.year}.${profile.birth.month}.${profile.birth.day}'
                    '${profile.lunar ? ' ${tr('(음력)')}' : ''}'
                    '${profile.sajuHour == null ? '' : ' ${profile.sajuHour!.label}'}'
                    '${profile.isValid ? ' · ${tr('{animal}띠', {'animal': profile.zodiacAnimal})} · ${profile.starSign}' : ' · ${tr('생일 확인 필요')}'}',
            onTap: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (routeContext) => OnboardingScreen(
                    initial: profile,
                    onSave: saveProfile,
                    onDone: () {
                      if (!mounted ||
                          !routeContext.mounted ||
                          ModalRoute.of(routeContext)?.isCurrent != true) {
                        return;
                      }
                      Navigator.pop(routeContext);
                      widget.onProfileChanged();
                    },
                  ),
                ),
              );
              if (mounted) setState(() {});
            },
          ),

          const _SectionLabel('언어 · 言語'),
          _Row(
            title: L.current.nativeName,
            subtitle: Prefs.instance.appLang == null
                ? tr('기기 언어를 따라요')
                : tr('직접 고른 언어예요'),
            onTap: _pickLang,
          ),

          if (FirebaseBoot.ready) ...[
            _SectionLabel(tr('계정')),
            if (AuthService.instance.signedIn) ...[
              _Row(
                title: tr('로그인됨'),
                subtitle: _accountLabel(AuthService.instance.user!),
              ),
              _Row(title: tr('로그아웃'), onTap: _deleting ? null : _signOut),
              _Row(
                title: tr('계정 삭제'),
                subtitle: _deleting
                    ? tr('본인 확인 · 삭제 접수 진행 중')
                    : tr('연결·초대코드 등 서버 데이터 삭제를 요청해요'),
                onTap: _deleting ? null : _deleteAccount,
              ),
            ] else
              _Row(
                title: tr('로그인'),
                subtitle: tr('인연 지도를 쓰려면 로그인이 필요해요'),
                onTap: () async {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const LoginScreen()),
                  );
                  if (mounted) setState(() {});
                },
              ),
          ],

          _SectionLabel(tr('알림')),
          SwitchListTile(
            value: _notify,
            activeThumbColor: AppTheme.gold,
            title: Text(tr('매일 운세 알림')),
            subtitle: Text(_notificationBusy
                ? tr('알림 설정 확인 중')
                : tr('한국시간 기준 · 기기 절전 상태에 따라 늦게 도착할 수 있어요')),
            onChanged: _notificationBusy
                ? null
                : (v) => _applyNotifications(enabled: v),
          ),
          if (_notify)
            _Row(
              title: tr('알림 시간'),
              subtitle: tr('{time} · 한국시간', {'time': _ampm(_hour, _minute)}),
              onTap: _notificationBusy ? null : _pickNotificationTime,
            ),
          if (_notificationError != null)
            Padding(
                padding: const EdgeInsets.symmetric(horizontal: Sp.page),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_notificationError!),
                      TextButton(
                          onPressed: _notificationBusy
                              ? null
                              : () => _applyNotifications(
                                  enabled: _retryNotificationEnabled,
                                  time: _retryNotificationTime),
                          child: Text(tr('알림 설정 다시 시도'))),
                    ])),

          _SectionLabel(tr('약관 및 정보')),
          // 앱 안에서 바로 보여준다. Play Console에 제출하는 공개 URL은
          // 같은 내용의 docs/privacy.html, docs/terms.html을 호스팅해 쓴다.
          _Row(
            title: tr('개인정보처리방침'),
            onTap: () => Navigator.push(context, LegalScreen.privacy()),
          ),
          _Row(
            title: tr('이용약관'),
            onTap: () => Navigator.push(context, LegalScreen.terms()),
          ),
          if (_privacyOptionsRequired)
            _Row(
              title: tr('광고 개인정보 설정'),
              subtitle: tr('맞춤 광고 동의를 변경할 수 있어요'),
              onTap: ConsentManager.showPrivacyOptions,
            ),
          SwitchListTile(
            value: _analytics,
            activeThumbColor: AppTheme.gold,
            title: Text(tr('이용 통계 보내기')),
            subtitle: Text(tr('이름·생년월일 없이 어떤 기능을 쓰는지만 보내요')),
            onChanged: (v) {
              setState(() => _analytics = v);
              Analytics.setEnabled(v).ignore();
            },
          ),
          _Row(title: tr('버전'), subtitle: '1.0.0'),

          const SizedBox(height: Sp.xxl),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Sp.page),
            child: Footnote(
              tr('본 서비스에서 제공하는 운세·타로·인연 지도 결과는 엔터테인먼트 목적의 '
                  '콘텐츠이며, 어떠한 사실이나 미래도 보장하지 않습니다. '
                  '로그인 없이 입력한 운세 정보와 기록은 앱에서 Firebase 서버로 '
                  '업로드하지 않으며, 광고·이용 통계 SDK 통신과 기기 백업은 별도입니다. '
                  '자세한 내용은 개인정보처리방침을 확인해 주세요.'),
            ),
          ),
          const SizedBox(height: Sp.section),
        ],
      ),
    );
  }
}

class _DeletionPasswordDialog extends StatefulWidget {
  const _DeletionPasswordDialog({required this.email});
  final String email;

  @override
  State<_DeletionPasswordDialog> createState() =>
      _DeletionPasswordDialogState();
}

class _DeletionPasswordDialogState extends State<_DeletionPasswordDialog> {
  final _password = TextEditingController();

  void _close({bool submit = false}) {
    final value = submit ? _password.text : null;
    if (submit && value!.isEmpty) return;
    _password.clear();
    Navigator.pop(context, value);
  }

  @override
  void dispose() {
    _password.clear();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(tr('비밀번호로 본인 확인')),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(widget.email),
            TextField(
              controller: _password,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(labelText: tr('비밀번호')),
              onSubmitted: (_) => _close(submit: true),
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: _close, child: Text(tr('취소'))),
          TextButton(
              onPressed: () => _close(submit: true), child: Text(tr('인증'))),
        ],
      );
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(Sp.page, Sp.xxl, Sp.page, Sp.xs),
      child: Eyebrow(text),
    );
  }
}

/// 설정 한 줄. 글자·여백은 테마(listTileTheme)에 있다.
class _Row extends StatelessWidget {
  const _Row({required this.title, this.subtitle, this.onTap});

  final String title;
  final String? subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      title: Text(title),
      subtitle: subtitle == null ? null : Text(subtitle!),
      trailing: onTap == null
          ? null
          : const Icon(Icons.chevron_right_rounded,
              color: AppTheme.textDim, size: 22),
    );
  }
}
