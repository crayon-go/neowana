import 'dart:io' show Platform;

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../core/analytics.dart';
import '../core/auth_service.dart';
import '../core/lang.dart';
import '../core/theme.dart';
import '../widgets/ui.dart';

/// 로그인. 인연 탭에서 처음 필요할 때만 등장한다 — 운세·타로·사주는
/// 계정 없이도 전부 되기 때문에 앱 시작을 로그인으로 막지 않는다.
/// 성공하면 pop(true).
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _showEmailForm = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _run(String method, Future<void> Function() flow) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await flow();
      Analytics.login(method);
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.pop(context, true);
      }
    } on FirebaseAuthException catch (e) {
      _toast(_authMessage(e));
    } catch (e) {
      // 사용자가 로그인 창을 닫은 경우 등 — 조용히 제자리로.
      debugPrint('로그인 실패: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _emailFlow({required bool register}) async {
    final email = _email.text.trim();
    final password = _password.text;
    if (email.isEmpty || password.isEmpty) {
      _toast(tr('이메일과 비밀번호를 입력해 주세요.'));
      return;
    }
    await _run(register ? 'email_register' : 'email', () async {
      register
          ? await AuthService.instance.registerWithEmail(email, password)
          : await AuthService.instance.signInWithEmail(email, password);
    });
  }

  Future<void> _resetPassword() async {
    final email = _email.text.trim();
    if (email.isEmpty) {
      _toast(tr('비밀번호를 재설정할 이메일을 먼저 입력해 주세요.'));
      return;
    }
    try {
      await AuthService.instance.sendPasswordReset(email);
      _toast(tr('재설정 메일을 보냈어요. 받은편지함을 확인해 주세요.'));
    } on FirebaseAuthException catch (e) {
      _toast(_authMessage(e));
    }
  }

  static String _authMessage(FirebaseAuthException e) => switch (e.code) {
        'invalid-email' => tr('이메일 형식이 올바르지 않습니다.'),
        'user-not-found' ||
        'wrong-password' ||
        'invalid-credential' =>
          tr('이메일 또는 비밀번호가 맞지 않습니다.'),
        'email-already-in-use' => tr('이미 가입된 이메일입니다. 로그인해 주세요.'),
        'weak-password' => tr('비밀번호는 6자 이상이어야 합니다.'),
        'network-request-failed' => tr('네트워크 연결을 확인해 주세요.'),
        'too-many-requests' => tr('시도가 많았어요. 잠시 후 다시 해주세요.'),
        _ => tr('로그인에 실패했어요. 잠시 후 다시 시도해 주세요.'),
      };

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final colors = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: Text(tr('로그인'))),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(Sp.page, Sp.lg, Sp.page, 40),
          children: [
            Text(tr('인연을 계정에\n보관해요'), style: t.displaySmall),
            const SizedBox(height: Sp.md),
            Text(
              tr('로그인하면 등록한 인연을 불러오고, 초대코드로 친구와 연결할 수 있어요.'),
              style: t.bodyMedium,
            ),
            const SizedBox(height: Sp.section),
            _ProviderButton(
              label: tr('Google로 계속하기'),
              icon: Icons.g_mobiledata_rounded,
              onPressed: _busy
                  ? null
                  : () => _run('google', AuthService.instance.signInWithGoogle),
            ),
            if (Platform.isIOS) ...[
              const SizedBox(height: Sp.md),
              _ProviderButton(
                label: tr('Apple로 계속하기'),
                icon: Icons.apple_rounded,
                onPressed: _busy
                    ? null
                    : () => _run('apple', AuthService.instance.signInWithApple),
              ),
            ],
            if (AuthService.kakaoEnabled) ...[
              const SizedBox(height: Sp.md),
              _ProviderButton(
                label: tr('카카오로 계속하기'),
                icon: Icons.chat_bubble_rounded,
                onPressed: _busy
                    ? null
                    : () => _run('kakao', AuthService.instance.signInWithKakao),
              ),
            ],
            const SizedBox(height: Sp.xxl),
            Row(children: [
              const Expanded(child: Divider()),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: Sp.md),
                child: Text(tr('또는'), style: t.labelMedium),
              ),
              const Expanded(child: Divider()),
            ]),
            const SizedBox(height: Sp.xxl),
            if (!_showEmailForm)
              TextButton(
                onPressed: () => setState(() => _showEmailForm = true),
                child: Text(
                  tr('이메일로 계속하기'),
                  style: TextStyle(color: colors.primary, fontSize: 16),
                ),
              )
            else ...[
              TextField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                style: t.bodyLarge,
                decoration: InputDecoration(labelText: tr('이메일')),
              ),
              const SizedBox(height: Sp.md),
              TextField(
                controller: _password,
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                style: t.bodyLarge,
                decoration: InputDecoration(
                    labelText: tr('비밀번호'), helperText: tr('6자 이상')),
              ),
              const SizedBox(height: Sp.lg),
              FilledButton(
                onPressed: _busy ? null : () => _emailFlow(register: false),
                child: Text(tr('이메일로 로그인')),
              ),
              const SizedBox(height: Sp.sm),
              Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                children: [
                  TextButton(
                    onPressed: _busy ? null : () => _emailFlow(register: true),
                    child:
                        Text(tr('가입하기'), style: TextStyle(color: colors.primary)),
                  ),
                  Text('·', style: t.labelMedium),
                  TextButton(
                    onPressed: _busy ? null : _resetPassword,
                    child: Text(tr('비밀번호 재설정')),
                  ),
                ],
              ),
            ],
            if (_busy) ...[
              const SizedBox(height: Sp.xl),
              const Center(
                child: SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(strokeWidth: 2.4),
                ),
              ),
            ],
            const SizedBox(height: Sp.section),
            Footnote(
              tr('친구와 연결하면 이름과 사주 요약(일간·띠·오행)이 공유됩니다. '
                  '친구의 친구도 지도에서 요약을 볼 수 있습니다. '
                  '생년월일 원본은 다른 이용자에게 공개되지 않습니다.'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProviderButton extends StatelessWidget {
  const _ProviderButton({
    required this.label,
    required this.icon,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon:
          Icon(icon, color: Theme.of(context).colorScheme.onSurface, size: 24),
      label: Text(label),
    );
  }
}
