import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/analytics.dart';
import '../../core/auth_service.dart';
import '../../core/install_invite.dart';
import '../../core/kakao_share.dart';
import '../../core/lang.dart';
import '../../core/invite_pass.dart';
import '../../core/notifications.dart';
import '../../core/inyeon_theme.dart';
import '../../core/theme.dart';
import '../../core/today.dart';
import '../../core/prefs.dart';
import '../../data/profile.dart';
import '../../data/remote/connection_repo.dart';
import '../../data/remote/invite_repo.dart';
import '../../widgets/contact_ui.dart';
import '../../widgets/inyeon_sky.dart' show InyeonMotion;
import '../../widgets/mascot.dart';
import '../../widgets/ui.dart';
import '../profile_gate.dart';

/// 링크로 설치하면 코드가 자동으로 들어가고, 이미 앱이 있으면 코드를 직접 입력한다.
String inviteShareText(String name, String code) => tr(
        '{name}님이 \'너와 나의 운세\'에 초대했어요.\n'
        '아래 링크로 설치하면 초대코드가 자동으로 들어가서 '
        '우리 둘의 궁합과 인연 지도를 바로 볼 수 있어요.\n'
        '연결되면 우리 둘 다 {days}일 동안 광고 없이 해설을 볼 수 있어요 🎟\n'
        '{link}\n'
        '이미 앱이 있다면 인연 탭에서 초대코드 [{code}]를 입력해 주세요.',
        {
          'name': name,
          'days': Prefs.passDaysPerLink,
          'link': InstallInvite.storeLink(source: 'invite', invite: code),
          'code': code,
        });

/// 코드로 연결하고, QR은 선택적으로 표시한다. 앱 내 스캔 기능은 없다.
class InviteScreen extends StatelessWidget {
  const InviteScreen({super.key, required this.profile});

  final Profile profile;

  @override
  Widget build(BuildContext context) =>
      InyeonTheme.wrap(_InviteContent(profile: profile));
}

class _InviteContent extends StatefulWidget {
  const _InviteContent({required this.profile});
  final Profile profile;

  @override
  State<_InviteContent> createState() => _InviteScreenState();
}

class _InviteScreenState extends State<_InviteContent> {
  final _codeInput = TextEditingController();
  final _shareKey = GlobalKey();
  String? _viewerUid;
  bool _started = false;
  String? _myCode;
  bool _loadingCode = false;
  String? _codeError;
  bool _redeeming = false;
  bool _sending = false;
  InviteException? _incomplete;
  String? _connectionNotice;

  /// 연결 결과를 알려 주는 초롱의 표정. 실패는 미안해하고, 확인 중이면 기다리고,
  /// 정리가 끝났으면 됐다고 한다.
  MascotPose _noticePose = MascotPose.chorongSorry;
  final _noticeKey = GlobalKey();
  bool _fromInstall = false;

  /// 카카오톡이 깔려 있으면 초대장을 카드 메시지로 먼저 권한다.
  bool _kakao = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      KakaoShare.available().then((ok) {
        if (mounted && ok) setState(() => _kakao = true);
      });
      // An open screen never adopts a later account's identity or invitation.
      _viewerUid = ProfileSessionScope.of(context)?.uid;
      final invited = InstallInvite.instance.pending.value;
      if (invited != null) {
        _codeInput.text = invited;
        _fromInstall = true;
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _loadCode();
      });
    }
  }

  bool get _canUseInvite {
    if (!mounted || _viewerUid == null) return false;
    final session = ProfileSessionScope.of(context);
    return session?.canUseSocial == true &&
        session?.uid == _viewerUid &&
        Prefs.instance.activeUid == _viewerUid &&
        AuthService.instance.user?.uid == _viewerUid;
  }

  Future<void> _loadCode() async {
    if (_loadingCode || !_canUseInvite) return;
    setState(() {
      _loadingCode = true;
      _codeError = null;
    });
    try {
      final code =
          await InviteRepo.instance.ensureMyCode(expectedUid: _viewerUid!);
      if (!_canUseInvite) return;
      setState(() {
        _myCode = code;
        if (_fromInstall && _codeInput.text == code) {
          _codeInput.clear();
          _fromInstall = false;
          InstallInvite.instance.consume().ignore();
        }
      });
    } on InviteException catch (error) {
      if (_canUseInvite) setState(() => _codeError = contactUserError(error));
    } catch (_) {
      if (_canUseInvite) {
        setState(() => _codeError = tr('초대코드를 불러오지 못했어요. 계정과 네트워크 상태를 확인해 주세요.'));
      }
    } finally {
      if (mounted) setState(() => _loadingCode = false);
    }
  }

  @override
  void dispose() {
    _codeInput.dispose();
    super.dispose();
  }

  void _toast(String message) {
    if (!_canUseInvite) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _copy() async {
    final code = _myCode;
    if (code == null || _sending || !_canUseInvite) return;
    setState(() => _sending = true);
    try {
      await Clipboard.setData(ClipboardData(text: code));
      if (!_canUseInvite) return;
      _toast(tr('초대코드를 복사했어요'));
    } catch (_) {
      _toast(tr('복사하지 못했어요. 다시 시도해 주세요.'));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  /// 초대장을 카카오톡 카드로 보낸다. 앱이 있는 친구는 '앱에서 보기'로 코드가 채워진다.
  Future<void> _shareKakao() async {
    final code = _myCode;
    if (code == null || _sending || !_canUseInvite) return;
    final name = widget.profile.name.isEmpty ? tr('친구') : widget.profile.name;
    final message = KakaoMessage.fromShareText(
      inviteShareText(name, code),
      imageUrl: KakaoShare.inviteImage,
      imageSize: const Size(1000, 500),
    );
    if (message == null) return;
    setState(() => _sending = true);
    try {
      await KakaoShare.send(message);
      if (!_canUseInvite) return;
      Analytics.share('invite');
      Notifications.instance
          .requestPermission()
          .then<void>((_) {}, onError: (Object _) {});
    } catch (_) {
      _toast(tr('카카오톡으로 보내지 못했어요. 다른 앱으로 보내 주세요.'));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _share() async {
    final code = _myCode;
    if (code == null || _sending || !_canUseInvite) return;
    final name = widget.profile.name.isEmpty ? tr('친구') : widget.profile.name;
    final box = _shareKey.currentContext?.findRenderObject() as RenderBox?;
    final origin = box != null && box.hasSize
        ? box.localToGlobal(Offset.zero) & box.size
        : null;
    setState(() => _sending = true);
    try {
      final result = await SharePlus.instance.share(ShareParams(
        text: inviteShareText(name, code),
        sharePositionOrigin: origin,
      ));
      if (!_canUseInvite) return;
      if (result.status == ShareResultStatus.success) {
        Analytics.share('invite');
        _toast(tr('초대코드를 공유했어요'));
        // Ask now so the "friend connected" push can actually be shown.
        Notifications.instance
            .requestPermission()
            .then<void>((_) {}, onError: (Object _) {});
      }
    } catch (_) {
      _toast(tr('초대코드를 보내지 못했어요. 다시 시도해 주세요.'));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  /// 연결 버튼 아래에 초롱의 말을 띄운다. 버튼이 화면 끝에 있으면 말이 화면 밖에
  /// 생기므로, 보이는 데까지만 살짝 굴린다(이미 보이면 그대로 둔다).
  void _notify(String message, MascotPose pose) {
    setState(() {
      _connectionNotice = message;
      _noticePose = pose;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _noticeKey.currentContext;
      if (!mounted || target == null) return;
      Scrollable.ensureVisible(
        target,
        duration: InyeonMotion.enabledOf(context)
            ? const Duration(milliseconds: 240)
            : Duration.zero,
        curve: Curves.easeOutCubic,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      ).ignore();
    });
  }

  Future<void> _redeem() async {
    if (_redeeming || !_canUseInvite) return;
    setState(() => _redeeming = true);
    try {
      final owner = await InviteRepo.instance
          .redeem(_codeInput.text, expectedUid: _viewerUid!);
      Analytics.log('invite_redeem', {'from_install': _fromInstall ? 1 : 0});
      InstallInvite.instance.consume().ignore();
      // 지도 스트림보다 먼저 알려 두면 이용권 소식이 연결 토스트와 겹치지 않는다.
      InvitePass.instance.observe(_viewerUid!, [owner]).ignore();
      if (!mounted || !_canUseInvite) return;
      if (ModalRoute.of(context)?.isCurrent == true) {
        Navigator.pop(context, owner.name);
      }
    } on InviteException catch (e) {
      if (_canUseInvite) {
        _incomplete =
            e.reason == InviteFailure.incompleteConnection ? e : null;
        // 결과를 아직 모르는 건 실패가 아니라 기다리는 중이다.
        _notify(
            contactUserError(e),
            e.reason == InviteFailure.responseUnknown
                ? MascotPose.chorongWait
                : MascotPose.chorongSorry);
      }
    } catch (_) {
      if (_canUseInvite) {
        _notify(tr('연결 결과를 아직 확인하지 못했어요. 연결 상태를 다시 확인해 주세요.'),
            MascotPose.chorongSorry);
      }
    } finally {
      if (mounted) setState(() => _redeeming = false);
    }
  }

  Future<void> _cleanConnection() async {
    final issue = _incomplete;
    final uid = _viewerUid;
    if (_redeeming ||
        !_canUseInvite ||
        issue?.incompletePeerUid == null ||
        uid == null) {
      return;
    }
    setState(() => _redeeming = true);
    try {
      final baseline = await ConnectionRepo.instance
          .prepareDisconnect(issue!.incompletePeerUid!, expectedUid: uid);
      if (!mounted || !_canUseInvite) return;
      final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialog) => ContactOwnerView(
              uid: uid,
              builder: (context, canWrite) => AlertDialog(
                    title: Text(tr('연결 정보를 정리할까요?')),
                    content: Text(tr(
                        '현재 서버에서 다시 확인한 {name}님과의 연결을 정리해요. 연결 원본과 양쪽 목록의 연결 정보를 모두 삭제해요. 입력한 코드는 유지되며, 정리 후 직접 연결 버튼을 눌러야 다시 연결돼요.',
                        {'name': issue.safePeerName ?? tr('상대방')})),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(dialog, false),
                          child: Text(tr('돌아가기'))),
                      TextButton(
                          onPressed: canWrite
                              ? () => Navigator.pop(dialog, true)
                              : null,
                          child: Text(tr('연결 정보 정리'))),
                    ],
                  )));
      if (confirmed != true || !_canUseInvite) return;
      await ConnectionRepo.instance.disconnect(issue.incompletePeerUid!,
          baseline: baseline, expectedUid: uid);
      if (!_canUseInvite) return;
      _incomplete = null;
      _notify(tr('연결 정보를 정리했어요. 코드를 확인하고 연결 버튼을 다시 눌러 주세요.'),
          MascotPose.chorongOk);
    } catch (error) {
      if (_canUseInvite) {
        _notify(contactUserError(error), MascotPose.chorongSorry);
      }
    } finally {
      if (mounted) setState(() => _redeeming = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final colors = Theme.of(context).colorScheme;
    final session = ProfileSessionScope.of(context);
    final canUse = _canUseInvite;
    final code = canUse ? _myCode : null;
    // 오류 알림의 초롱. 말풍선이 두세 줄이면 그림과 높이가 비슷해진다.
    const noticeHeight = 80.0;

    return Scaffold(
      appBar: AppBar(title: Text(tr('인연 초대'))),
      body: ContactOwnerView(
          uid: _viewerUid ?? '',
          builder: (context, _) => SafeArea(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 600),
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
                      children: [
                        Text(tr('코드로 인연을 연결해요'), style: t.headlineSmall),
                        const SizedBox(height: 10),
                        Text(tr('내 코드를 보내거나, 상대방에게 받은 코드를 입력해 주세요.'),
                            style: t.bodyLarge),
                        const SizedBox(height: 28),
                        if (!canUse)
                          ProfileNotice(
                            message: session?.error ??
                                tr('계정과 서버 프로필을 확인한 뒤 초대 화면을 다시 열어 주세요.'),
                            session: session,
                          )
                        else ...[
                          Material(
                            color: colors.surfaceContainer,
                            borderRadius: BorderRadius.circular(12),
                            child: Padding(
                                padding: const EdgeInsets.all(20),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Text(tr('내 초대코드'), style: t.titleMedium),
                                    const SizedBox(height: 16),
                                    if (_codeError != null) ...[
                                      MascotSays(
                                          pose: MascotPose.chorongSorry,
                                          text: _codeError!,
                                          height: noticeHeight),
                                      const SizedBox(height: 12),
                                      OutlinedButton(
                                          onPressed: _loadCode,
                                          child: Text(tr('다시 시도'))),
                                    ] else if (_loadingCode)
                                      const Center(
                                          child: CircularProgressIndicator())
                                    else if (code == null)
                                      OutlinedButton(
                                          onPressed: _loadCode,
                                          child: Text(tr('내 초대코드 확인')))
                                    else ...[
                                      Semantics(
                                        label: tr('내 초대코드 {code}', {'code': code}),
                                        excludeSemantics: true,
                                        child: Wrap(
                                          spacing: 8,
                                          runSpacing: 4,
                                          children: [
                                            for (final character
                                                in code.split(''))
                                              Text(character,
                                                  style: t.headlineLarge
                                                      ?.copyWith(
                                                          color:
                                                              colors.primary)),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(height: 20),
                                      OutlinedButton(
                                        onPressed: _sending ? null : _copy,
                                        child: Text(tr('초대코드 복사')),
                                      ),
                                      const SizedBox(height: 8),
                                      if (_kakao) ...[
                                        FilledButton.icon(
                                          key: const ValueKey('invite-kakao'),
                                          onPressed:
                                              _sending ? null : _shareKakao,
                                          icon: const Icon(
                                              Icons.chat_bubble_rounded,
                                              size: 20),
                                          label: Text(tr('카카오톡으로 초대하기')),
                                        ),
                                        const SizedBox(height: 8),
                                        OutlinedButton(
                                          key: _shareKey,
                                          onPressed: _sending ? null : _share,
                                          child: Text(tr('다른 앱으로 보내기')),
                                        ),
                                      ] else
                                        FilledButton(
                                          key: _shareKey,
                                          onPressed: _sending ? null : _share,
                                          child: Text(tr('초대코드 보내기')),
                                        ),
                                      const SizedBox(height: Sp.sm),
                                      const InvitePassNote(),
                                      const SizedBox(height: 8),
                                      ExpansionTile(
                                        tilePadding: EdgeInsets.zero,
                                        title: Text(tr('QR 코드 보기'),
                                            style: t.bodyLarge),
                                        children: [
                                          QrImageView(
                                              data: code,
                                              size: 132,
                                              backgroundColor: Colors.white),
                                          const SizedBox(height: 8),
                                          Text(
                                              tr('초대코드를 표시하는 QR이에요. 앱 내 스캔 기능은 없어요.'),
                                              style: t.bodySmall),
                                        ],
                                      ),
                                    ],
                                  ],
                                )),
                          ),
                          const SizedBox(height: 28),
                          Text(tr('받은 초대코드가 있나요?'), style: t.titleMedium),
                          const SizedBox(height: 16),
                          TextField(
                            enabled: !_redeeming,
                            controller: _codeInput,
                            textCapitalization: TextCapitalization.characters,
                            maxLength: InviteRepo.codeLength,
                            autocorrect: false,
                            style: t.titleMedium,
                            decoration: InputDecoration(
                              labelText: tr('초대코드'),
                              floatingLabelBehavior:
                                  FloatingLabelBehavior.always,
                              hintText: 'ABCDEF',
                              counterText: '',
                            ),
                          ),
                          if (_fromInstall) ...[
                            const SizedBox(height: Sp.xs),
                            Footnote(tr('초대 링크로 설치해서 받은 코드를 넣어 뒀어요. 연결만 누르면 돼요.')),
                          ],
                          const SizedBox(height: 12),
                          FilledButton(
                            onPressed: _redeeming ? null : _redeem,
                            child: Text(_redeeming ? tr('연결 중') : tr('초대코드로 연결')),
                          ),
                          // 연결 버튼 바로 아래에서 초롱이 결과를 말한다. 그림을 작게 둬서
                          // 알림이 생겨도 아래 안내가 크게 밀리지 않고, 정리 버튼까지
                          // 한 덩어리로 둬야 함께 보이게 굴릴 수 있다.
                          Column(
                            key: _noticeKey,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (_connectionNotice != null) ...[
                                const SizedBox(height: Sp.md),
                                MascotSays(
                                    pose: _noticePose,
                                    text: _connectionNotice!,
                                    height: noticeHeight),
                              ],
                              if (_incomplete?.incompletePeerUid != null) ...[
                                const SizedBox(height: Sp.sm),
                                OutlinedButton(
                                    onPressed:
                                        _redeeming ? null : _cleanConnection,
                                    child: Text(tr('연결 정보 정리'))),
                              ],
                            ],
                          ),
                        ],
                        const SizedBox(height: 24),
                        Text(
                          tr('연결하면 이름과 사주 요약(일간·띠·오행)이 상대에게 공유돼요. '
                              '상대의 연결된 친구도 지도에서 내 이름과 요약을 볼 수 있어요. '
                              '생년월일 원본은 공개되지 않아요.'),
                          style: t.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ),
              )),
    );
  }
}

/// 초대 이용권 한 줄 안내. 이용권이 남아 있으면 마지막 날을 보여준다.
class InvitePassNote extends StatelessWidget {
  const InvitePassNote({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: InvitePass.instance,
        builder: (context, _) {
          final today = Today.instance.date;
          final last = Prefs.instance.passCovers(today)
              ? Prefs.instance.passLastDay
              : null;
          const days = Prefs.passDaysPerLink;
          return Footnote(
            last == null
                ? tr('🎟 연결되면 둘 다 {days}일 동안 광고 없이 해설을 봐요',
                    {'days': days})
                : tr('🎟 {until}까지 광고 없이 열려요\n'
                    '또 연결되면 둘 다 {days}일씩 늘어나요',
                    {'until': passUntilLabel(last), 'days': days}),
            center: true,
          );
        },
      );
}
