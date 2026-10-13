import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/analytics.dart';
import '../core/install_invite.dart';
import '../core/invite_pass.dart';
import '../core/inyeon_theme.dart';
import '../core/lang.dart';
import '../core/prefs.dart';
import '../core/profile_session.dart';
import '../core/theme.dart';
import '../core/today.dart';
import '../core/weekly_landing.dart';
import '../data/compat_challenge.dart';
import 'challenge_screen.dart';
import '../widgets/home_motion.dart';
import 'home_screen.dart';
import 'inyeon/map_screen.dart';
import 'record_screen.dart';
import 'profile_gate.dart';

/// 하단 3탭 — 오늘(운세) · 인연(지도) · 기록.
///
/// 인연 지도는 홈 안의 목록 한 줄로 두기엔 이 앱의 정체성이라 탭으로
/// 승격했다. IndexedStack이라 탭을 오가도 각 화면의 스크롤·상태가 유지된다.
class RootShell extends StatefulWidget {
  const RootShell({
    super.key,
    required this.onProfileChanged,
    this.notice,
    this.session,
  });

  final VoidCallback onProfileChanged;
  final String? notice;
  final ProfileSession? session;

  @override
  State<RootShell> createState() => _RootShellState();
}

class _RootShellState extends State<RootShell> {
  int _index =
      InstallInvite.instance.takeLanding() ||
          InstallInvite.instance.takeLinkLanding() ||
          WeeklyLanding.instance.pending.value
      ? 1
      : 0;

  /// 기록 탭에 들어올 때마다 새로 만든다 — 홈에서 남긴 적중 답변이
  /// 탭 전환만으로는 갱신되지 않기 때문이다.
  Key _recordKey = UniqueKey();

  static const _screens = ['today', 'inyeon', 'record'];

  @override
  void initState() {
    super.initState();
    Analytics.screen(_screens[_index]);
    // 설치 링크 확인이 첫 화면보다 늦게 끝날 수도 있어 도착을 기다린다.
    InstallInvite.instance.challenge.addListener(_landChallenge);
    WidgetsBinding.instance.addPostFrameCallback((_) => _landChallenge());
    InvitePass.instance.news.addListener(_announcePass);
    InvitePass.instance.inviteRequests.addListener(_goInvite);
    WeeklyLanding.instance.pending.addListener(_goWeekly);
    InstallInvite.instance.linkInvites.addListener(_goLinkInvite);
  }

  @override
  void dispose() {
    InstallInvite.instance.challenge.removeListener(_landChallenge);
    InvitePass.instance.news.removeListener(_announcePass);
    InvitePass.instance.inviteRequests.removeListener(_goInvite);
    WeeklyLanding.instance.pending.removeListener(_goWeekly);
    InstallInvite.instance.linkInvites.removeListener(_goLinkInvite);
    super.dispose();
  }

  /// 카카오톡 초대 링크로 열렸다. 인연 탭이 받은 초대코드로 연결을 권한다.
  void _goLinkInvite() {
    if (!mounted || !InstallInvite.instance.takeLinkLanding()) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
    if (_index == 1) return;
    Analytics.screen(_screens[1]);
    setState(() => _index = 1);
  }

  void _announcePass() {
    final news = InvitePass.instance.news.value;
    if (!mounted || news == null) return;
    InvitePass.instance.news.value = null;
    Analytics.log('invite_pass_grant', {'others': news.others});
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('🎟 ${news.message}')));
  }

  /// 잠금 화면에서 '친구 초대'를 누르면 떠 있는 화면을 닫고 인연 탭으로 간다.
  void _goInvite() {
    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
    Analytics.log('invite_pass_tap');
    if (_index == 1) return;
    Analytics.screen(_screens[1]);
    setState(() => _index = 1);
  }

  /// 주간 리포트 알림을 눌렀다. 인연 탭으로 옮기면 인연 화면이 리포트를 연다.
  void _goWeekly() {
    if (!mounted || !WeeklyLanding.instance.pending.value) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
    if (_index == 1) return;
    Analytics.screen(_screens[1]);
    setState(() => _index = 1);
  }

  Future<void> _landChallenge() async {
    if (!mounted) return;
    final CompatChallenge? challenge = InstallInvite.instance
        .takeChallengeLanding();
    if (challenge == null) return;
    final connect = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => ChallengeScreen(
          profile: Prefs.instance.profile!,
          challenge: challenge,
          date: Today.instance.date,
        ),
      ),
    );
    if (!mounted || connect != true || _index == 1) return;
    Analytics.screen(_screens[1]);
    setState(() => _index = 1);
  }

  @override
  Widget build(BuildContext context) {
    final profile = Prefs.instance.profile!;
    final profileKey = jsonEncode(profile.toJson());
    final baseTheme = Theme.of(context);
    final inyeon = _index == 1;

    return Theme(
      data: inyeon ? InyeonTheme.build() : baseTheme,
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: InyeonTheme.overlay,
        child: Scaffold(
          body: Column(
            children: [
              if (widget.notice != null)
                ProfileNotice(message: widget.notice!, session: widget.session),
              if (_index == 2 && Prefs.instance.activeUid != null)
                ProfileNotice(
                  message: tr(
                    '기록은 계정별로 구분해요. 이전 버전이나 로그인 없이 남긴 기록은 '
                    '로그아웃한 상태에서 확인할 수 있어요.',
                  ),
                ),
              Expanded(
                child: IndexedStack(
                  index: _index,
                  children: [
                    TabFade(
                      active: _index == 0,
                      child: TickerMode(
                        enabled: _index == 0,
                        child: Theme(
                          data: baseTheme,
                          child: HomeScreen(
                            key: ValueKey(
                              'home:$profileKey:${Today.instance.key}',
                            ),
                            onProfileChanged: widget.onProfileChanged,
                          ),
                        ),
                      ),
                    ),
                    TabFade(
                      active: _index == 1,
                      child: TickerMode(
                        enabled: _index == 1,
                        child: InyeonMapScreen(
                          key: ValueKey(
                            'map:$profileKey:${Today.instance.key}',
                          ),
                        ),
                      ),
                    ),
                    TabFade(
                      active: _index == 2,
                      child: TickerMode(
                        enabled: _index == 2,
                        child: Theme(
                          data: baseTheme,
                          child: RecordScreen(
                            key: ValueKey((profileKey, _recordKey)),
                            profile: profile,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          // 색·높이·글자는 테마(navigationBarTheme)에 있다.
          bottomNavigationBar: NavigationBar(
            selectedIndex: _index,
            onDestinationSelected: (i) => setState(() {
              if (i == 2 && _index != 2) _recordKey = UniqueKey();
              if (i != _index) Analytics.screen(_screens[i]);
              _index = i;
            }),
            labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
            destinations: [
              NavigationDestination(
                icon: const Icon(
                  Icons.auto_awesome_outlined,
                  color: AppTheme.textDim,
                ),
                selectedIcon: const PopIn(
                  child: Icon(Icons.auto_awesome, color: AppTheme.goldSoft),
                ),
                label: tr('오늘'),
              ),
              NavigationDestination(
                icon: const Icon(Icons.people_outline, color: AppTheme.textDim),
                selectedIcon: const PopIn(
                  child: Icon(Icons.people, color: AppTheme.goldSoft),
                ),
                label: tr('인연'),
              ),
              NavigationDestination(
                icon: const Icon(Icons.book_outlined, color: AppTheme.textDim),
                selectedIcon: const PopIn(
                  child: Icon(Icons.book, color: AppTheme.goldSoft),
                ),
                label: tr('기록'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
