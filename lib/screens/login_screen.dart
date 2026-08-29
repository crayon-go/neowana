import 'dart:io' show Platform;

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../core/auth_service.dart';
import '../core/theme.dart';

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

  Future<void> _run(Future<void> Function() flow) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await flow();
      if (mounted) Navigator.pop(context, true);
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
      _toast('이메일과 비밀번호를 입력해 주세요.');
      return;
    }
    await _run(() async {
      register
          ? await AuthService.instance.registerWithEmail(email, password)
          : await AuthService.instance.signInWithEmail(email, password);
    });
  }

  Future<void> _resetPassword() async {
    final email = _email.text.trim();
    if (email.isEmpty) {
      _toast('비밀번호를 재설정할 이메일을 먼저 입력해 주세요.');
      return;
    }
    try {
      await AuthService.instance.sendPasswordReset(email);
      _toast('재설정 메일을 보냈어요. 받은편지함을 확인해 주세요.');
    } on FirebaseAuthException catch (e) {
      _toast(_authMessage(e));
    }
  }

  static String _authMessage(FirebaseAuthException e) => switch (e.code) {
        'invalid-email' => '이메일 형식이 올바르지 않습니다.',
        'user-not-found' ||
        'wrong-password' ||
        'invalid-credential' =>
          '이메일 또는 비밀번호가 맞지 않습니다.',
        'email-already-in-use' => '이미 가입된 이메일입니다. 로그인해 주세요.',
        'weak-password' => '비밀번호는 6자 이상이어야 합니다.',
        'network-request-failed' => '네트워크 연결을 확인해 주세요.',
        'too-many-requests' => '시도가 많았어요. 잠시 후 다시 해주세요.',
        _ => '로그인에 실패했어요. 잠시 후 다시 시도해 주세요.',
      };

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('로그인')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
          children: [
            const SizedBox(height: 8),
            Text('나와 주변 사람들의\n인연 지도를 만들어요', style: t.displaySmall),
            const SizedBox(height: 10),
            Text(
              '계정이 있어야 친구와 연결되고, 폰을 바꿔도\n인연 지도가 그대로 돌아옵니다.',
              style: t.bodyMedium,
            ),
            const SizedBox(height: 28),

            _ProviderButton(
              label: 'Google로 계속하기',
              icon: Icons.g_mobiledata_rounded,
              onPressed: _busy
                  ? null
                  : () => _run(() => AuthService.instance.signInWithGoogle()),
            ),
            if (Platform.isIOS) ...[
              const SizedBox(height: 10),
              _ProviderButton(
                label: 'Apple로 계속하기',
                icon: Icons.apple_rounded,
                onPressed: _busy
                    ? null
                    : () => _run(() => AuthService.instance.signInWithApple()),
              ),
            ],
            if (AuthService.kakaoEnabled) ...[
              const SizedBox(height: 10),
              _ProviderButton(
                label: '카카오로 계속하기',
                icon: Icons.chat_bubble_rounded,
                onPressed: _busy
                    ? null
                    : () => _run(() => AuthService.instance.signInWithKakao()),
              ),
            ],

            const SizedBox(height: 22),
            Row(children: [
              const Expanded(child: Divider(color: AppTheme.inkLift)),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text('또는', style: t.labelSmall),
              ),
              const Expanded(child: Divider(color: AppTheme.inkLift)),
            ]),
            const SizedBox(height: 18),

            if (!_showEmailForm)
              TextButton(
                onPressed: () => setState(() => _showEmailForm = true),
                child: const Text(
                  '이메일로 계속하기',
                  style: TextStyle(color: AppTheme.goldSoft, fontSize: 15),
                ),
              )
            else ...[
              TextField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                style: const TextStyle(color: AppTheme.text),
                decoration: _inputDecoration('이메일'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _password,
                obscureText: true,
                style: const TextStyle(color: AppTheme.text),
                decoration: _inputDecoration('비밀번호 (6자 이상)'),
              ),
              const SizedBox(height: 14),
              FilledButton(
                onPressed: _busy ? null : () => _emailFlow(register: false),
                child: const Text('이메일로 로그인'),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  TextButton(
                    onPressed: _busy ? null : () => _emailFlow(register: true),
                    child: const Text('가입하기',
                        style:
                            TextStyle(color: AppTheme.goldSoft, fontSize: 13.5)),
                  ),
                  Text('·', style: t.labelSmall),
                  TextButton(
                    onPressed: _busy ? null : _resetPassword,
                    child: const Text('비밀번호 재설정',
                        style:
                            TextStyle(color: AppTheme.textDim, fontSize: 13.5)),
                  ),
                ],
              ),
            ],

            if (_busy) ...[
              const SizedBox(height: 20),
              const Center(
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                      strokeWidth: 2.4, color: AppTheme.gold),
                ),
              ),
            ],

            const SizedBox(height: 28),
            Text(
              '로그인하면 이름과 사주 요약(일간·띠·오행)이 연결된 친구에게 '
              '보여집니다. 생년월일 자체는 누구에게도 공개되지 않습니다.',
              style: t.labelSmall?.copyWith(height: 1.6),
            ),
          ],
        ),
      ),
    );
  }

  static InputDecoration _inputDecoration(String hint) => InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: AppTheme.textDim, fontSize: 14),
        filled: true,
        fillColor: AppTheme.inkSoft,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
      );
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
      icon: Icon(icon, color: AppTheme.text, size: 22),
      label: Text(
        label,
        style: const TextStyle(
          color: AppTheme.text,
          fontSize: 15.5,
          fontWeight: FontWeight.w600,
        ),
      ),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        side: const BorderSide(color: AppTheme.inkLift),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    );
  }
}
