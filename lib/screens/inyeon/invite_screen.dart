import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/theme.dart';
import '../../data/profile.dart';
import '../../data/remote/invite_repo.dart';
import '../../widgets/ui.dart';

/// 초대 — 내 코드 보여주기 + 받은 코드 입력하기.
///
/// 딥링크 대신 6자 코드를 쓴다. Firebase Dynamic Links는 종료됐고,
/// 코드는 말로도 전화로도 전달되는 가장 낮은 마찰의 통로다.
/// QR은 표시만 한다 — 스캔 기능을 넣으면 카메라 권한이 생겨
/// 스토어 심사 항목만 늘어난다(상대가 코드를 눈으로 읽으면 된다).
class InviteScreen extends StatefulWidget {
  const InviteScreen({super.key, required this.profile});

  final Profile profile;

  @override
  State<InviteScreen> createState() => _InviteScreenState();
}

class _InviteScreenState extends State<InviteScreen> {
  final _codeInput = TextEditingController();
  String? _myCode;
  bool _redeeming = false;

  @override
  void initState() {
    super.initState();
    InviteRepo.instance.ensureMyCode(widget.profile).then((code) {
      if (mounted) setState(() => _myCode = code);
    }).catchError((e) {
      if (mounted) _toast('초대코드를 불러오지 못했어요. 네트워크를 확인해 주세요.');
    });
  }

  @override
  void dispose() {
    _codeInput.dispose();
    super.dispose();
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _copy() async {
    final code = _myCode;
    if (code == null) return;
    await Clipboard.setData(ClipboardData(text: code));
    _toast('초대코드를 복사했어요');
  }

  Future<void> _share() async {
    final code = _myCode;
    if (code == null) return;
    final name = widget.profile.name.isEmpty ? '친구' : widget.profile.name;
    await SharePlus.instance.share(ShareParams(
      text: '$name님이 \'너와 나의 운세\'에 초대했어요.\n'
          '앱에서 초대코드 [$code]를 입력하면 우리 둘의 오늘 궁합과 '
          '인연 지도를 볼 수 있어요.\n'
          'https://play.google.com/store/apps/details?id=com.mintchoco.neowana',
    ));
  }

  Future<void> _redeem() async {
    if (_redeeming) return;
    setState(() => _redeeming = true);
    try {
      final owner =
          await InviteRepo.instance.redeem(_codeInput.text, widget.profile);
      if (!mounted) return;
      Navigator.pop(context, owner.name);
    } on InviteException catch (e) {
      _toast(e.message);
    } catch (_) {
      _toast('연결에 실패했어요. 잠시 후 다시 시도해 주세요.');
    } finally {
      if (mounted) setState(() => _redeeming = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final code = _myCode;

    return Scaffold(
      appBar: AppBar(title: const Text('인연 초대')),
      body: SafeArea(
        child: ListView(
          padding: Sp.pageInsets,
          children: [
            // ── 내 코드 ────────────────────────────────
            AppCard(
              accent: true,
              padding: const EdgeInsets.all(Sp.xxl),
              child: Column(
                children: [
                  const Eyebrow('내 초대코드'),
                  const SizedBox(height: Sp.md),
                  if (code == null)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: Sp.xl),
                      child: CircularProgressIndicator(strokeWidth: 2.4),
                    )
                  else ...[
                    Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: _copy,
                        borderRadius: BorderRadius.circular(Rad.inner),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: Sp.lg,
                            vertical: Sp.sm,
                          ),
                          child: Text(
                            code.split('').join(' '),
                            style: const TextStyle(
                              color: AppTheme.goldSoft,
                              fontSize: 36,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 2,
                            ),
                          ),
                        ),
                      ),
                    ),
                    Text('탭하면 복사돼요', style: t.labelSmall),
                    const SizedBox(height: Sp.xl),
                    Container(
                      padding: const EdgeInsets.all(Sp.md),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(Rad.inner),
                      ),
                      child: QrImageView(
                        data: code,
                        size: 140,
                        backgroundColor: Colors.white,
                      ),
                    ),
                    const SizedBox(height: Sp.xl),
                    FilledButton.icon(
                      onPressed: _share,
                      icon: const Icon(Icons.ios_share_rounded, size: 20),
                      label: const Text('초대장 보내기'),
                    ),
                  ],
                ],
              ),
            ),

            const SizedBox(height: Sp.section),

            // ── 받은 코드 입력 ─────────────────────────
            const SectionHeader('받은 초대코드가 있나요?'),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextField(
                    controller: _codeInput,
                    textCapitalization: TextCapitalization.characters,
                    maxLength: InviteRepo.codeLength,
                    style: const TextStyle(
                      color: AppTheme.text,
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 3,
                    ),
                    decoration: const InputDecoration(
                      counterText: '',
                      hintText: 'ABC123',
                      hintStyle: TextStyle(
                        color: AppTheme.textDim,
                        fontSize: 20,
                        letterSpacing: 3,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: Sp.md),
                FilledButton(
                  onPressed: _redeeming ? null : _redeem,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(96, 56),
                    padding: const EdgeInsets.symmetric(horizontal: Sp.xl),
                  ),
                  child: _redeeming ? const ButtonSpinner() : const Text('연결'),
                ),
              ],
            ),

            const SizedBox(height: Sp.xxl),
            const Footnote(
              '연결되면 서로의 지도에 상대가 나타나고, 이름과 사주 요약'
              '(일간·띠·오행)이 공유돼요. 생년월일은 공개되지 않아요.',
            ),
          ],
        ),
      ),
    );
  }
}
