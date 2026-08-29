import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../core/auth_service.dart';
import '../core/consent.dart';
import '../core/firebase_boot.dart';
import '../core/notifications.dart';
import '../core/prefs.dart';
import '../core/theme.dart';
import '../data/remote/connection_repo.dart';
import '../data/remote/user_repo.dart';
import 'legal_screen.dart';
import 'login_screen.dart';
import 'onboarding_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.onProfileChanged});

  final VoidCallback onProfileChanged;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late bool _notify = Prefs.instance.notifyEnabled;
  late int _hour = Prefs.instance.notifyHour;
  bool _privacyOptionsRequired = false;

  @override
  void initState() {
    super.initState();
    ConsentManager.isPrivacyOptionsRequired().then((required) {
      if (mounted) setState(() => _privacyOptionsRequired = required);
    });
  }

  static String _ampm(int hour) =>
      hour < 12 ? '오전 ${hour == 0 ? 12 : hour}시' : '오후 ${hour == 12 ? 12 : hour - 12}시';

  static String _accountLabel(User user) {
    if (user.email != null && user.email!.isNotEmpty) return user.email!;
    final provider =
        user.providerData.isEmpty ? '' : user.providerData.first.providerId;
    return switch (provider) {
      'google.com' => 'Google 계정',
      'apple.com' => 'Apple 계정',
      'oidc.kakao' => '카카오 계정',
      _ => '소셜 계정',
    };
  }

  /// 프로필을 고치면 서버 원본과 친구들 지도의 내 카드에도 전파한다.
  Future<void> _syncProfileToServer() async {
    final updated = Prefs.instance.profile;
    if (updated == null ||
        !FirebaseBoot.ready ||
        !AuthService.instance.signedIn) {
      return;
    }
    try {
      await UserRepo.instance.upsertProfile(updated);
      await ConnectionRepo.instance.syncMyCard(updated);
    } catch (_) {
      // 오프라인 — 다음 인연 탭 진입 때 다시 전파된다.
    }
  }

  Future<void> _signOut() async {
    await AuthService.instance.signOut();
    if (mounted) setState(() {});
  }

  Future<void> _deleteAccount() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppTheme.inkSoft,
        title: const Text('계정을 삭제할까요?',
            style: TextStyle(color: AppTheme.text)),
        content: const Text(
          '친구 연결, 초대코드, 등록한 지인 등 서버의 모든 데이터가 '
          '즉시 삭제되며 되돌릴 수 없어요.\n\n'
          '이 기기에 저장된 운세 기록은 남아 있어요.',
          style: TextStyle(color: AppTheme.textDim, height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('취소', style: TextStyle(color: AppTheme.textDim)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('삭제', style: TextStyle(color: AppTheme.gold)),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      // 순서 중요 — Auth 계정이 먼저 사라지면 규칙상 Firestore를 못 지운다.
      await UserRepo.instance.deleteAllData();
      await AuthService.instance.deleteAccount();
      if (mounted) setState(() {});
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      final message = e.code == 'requires-recent-login'
          ? '보안을 위해 다시 로그인한 뒤 삭제할 수 있어요. 로그아웃 후 로그인해 주세요.'
          : '계정을 삭제하지 못했어요. 잠시 후 다시 시도해 주세요.';
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('계정을 삭제하지 못했어요. 네트워크를 확인해 주세요.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = Prefs.instance.profile;

    return Scaffold(
      appBar: AppBar(title: const Text('설정')),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: [
          const _SectionLabel('내 정보'),
          _Row(
            title: '생년월일 · 이름',
            subtitle: profile == null
                ? null
                : '${profile.birth.year}.${profile.birth.month}.${profile.birth.day}'
                    '${profile.lunar ? ' (음력)' : ''}'
                    '${profile.sajuHour == null ? '' : ' ${profile.sajuHour!.label}'}'
                    ' · ${profile.zodiacAnimal}띠 · ${profile.starSign}',
            onTap: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => OnboardingScreen(
                    initial: profile,
                    onDone: () {
                      Navigator.pop(context);
                      widget.onProfileChanged();
                    },
                  ),
                ),
              );
              if (mounted) setState(() {});
              await _syncProfileToServer();
            },
          ),

          if (FirebaseBoot.ready) ...[
            const SizedBox(height: 12),
            const _SectionLabel('계정'),
            if (AuthService.instance.signedIn) ...[
              _Row(
                title: '로그인됨',
                subtitle: _accountLabel(AuthService.instance.user!),
              ),
              _Row(title: '로그아웃', onTap: _signOut),
              _Row(
                title: '계정 삭제',
                subtitle: '연결·초대코드 등 서버의 모든 데이터가 지워져요',
                onTap: _deleteAccount,
              ),
            ] else
              _Row(
                title: '로그인',
                subtitle: '인연 지도를 쓰려면 로그인이 필요해요',
                onTap: () async {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const LoginScreen()),
                  );
                  if (mounted) setState(() {});
                },
              ),
          ],

          const SizedBox(height: 12),
          const _SectionLabel('알림'),
          SwitchListTile(
            value: _notify,
            activeThumbColor: AppTheme.gold,
            title: const Text('매일 운세 알림',
                style: TextStyle(color: AppTheme.text, fontSize: 15)),
            subtitle: const Text('아침에 오늘의 운세를 알려드려요',
                style: TextStyle(color: AppTheme.textDim, fontSize: 13)),
            onChanged: (v) async {
              setState(() => _notify = v);
              await Prefs.instance.setNotifyEnabled(v);
              if (v) {
                await Notifications.instance.requestPermission();
                await Notifications.instance.scheduleDaily();
              } else {
                await Notifications.instance.cancelAll();
              }
            },
          ),
          if (_notify)
            _Row(
              title: '알림 시간',
              subtitle: _ampm(_hour),
              onTap: () async {
                final picked = await showTimePicker(
                  context: context,
                  initialTime: TimeOfDay(hour: _hour, minute: 0),
                  helpText: '알림 받을 시간',
                );
                if (picked == null) return;
                setState(() => _hour = picked.hour);
                await Prefs.instance.setNotifyHour(picked.hour);
                await Notifications.instance.scheduleDaily();
              },
            ),

          const SizedBox(height: 12),
          const _SectionLabel('약관 및 정보'),
          // 앱 안에서 바로 보여준다. Play Console에 제출하는 공개 URL은
          // 같은 내용의 docs/privacy.html, docs/terms.html을 호스팅해 쓴다.
          _Row(
            title: '개인정보처리방침',
            onTap: () => Navigator.push(context, LegalScreen.privacy()),
          ),
          _Row(
            title: '이용약관',
            onTap: () => Navigator.push(context, LegalScreen.terms()),
          ),
          if (_privacyOptionsRequired)
            const _Row(
              title: '광고 개인정보 설정',
              subtitle: '맞춤 광고 동의를 변경할 수 있어요',
              onTap: ConsentManager.showPrivacyOptions,
            ),
          const _Row(title: '버전', subtitle: '1.0.0'),

          const SizedBox(height: 24),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 20),
            child: Text(
              '본 서비스에서 제공하는 운세·타로·인연 지도 결과는 엔터테인먼트 목적의 '
              '콘텐츠이며, 어떠한 사실이나 미래도 보장하지 않습니다. '
              '인연 지도(로그인)를 사용하지 않으면 입력한 정보는 이 기기에만 저장됩니다. '
              '자세한 내용은 개인정보처리방침을 확인해 주세요.',
              style: TextStyle(color: AppTheme.textDim, fontSize: 12, height: 1.65),
            ),
          ),
          const SizedBox(height: 32),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
      child: Text(
        text,
        style: const TextStyle(
          color: AppTheme.gold,
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.4,
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.title, this.subtitle, this.onTap});

  final String title;
  final String? subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      title: Text(title, style: const TextStyle(color: AppTheme.text, fontSize: 15)),
      subtitle: subtitle == null
          ? null
          : Text(subtitle!,
              style: const TextStyle(color: AppTheme.textDim, fontSize: 13)),
      trailing: onTap == null
          ? null
          : const Icon(Icons.chevron_right, color: AppTheme.textDim, size: 20),
    );
  }
}
