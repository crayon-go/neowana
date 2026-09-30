import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/analytics.dart';
import '../core/install_invite.dart';
import '../core/inyeon_theme.dart';
import '../core/prefs.dart';
import '../core/profile_session.dart';
import '../core/theme.dart';
import '../core/today.dart';
import '../data/compat_challenge.dart';
import 'challenge_screen.dart';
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
  int _index = InstallInvite.instance.takeLanding() ? 1 : 0;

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
  }

  @override
  void dispose() {
    InstallInvite.instance.challenge.removeListener(_landChallenge);
    super.dispose();
  }

  Future<void> _landChallenge() async {
    if (!mounted) return;
    final CompatChallenge? challenge =
        InstallInvite.instance.takeChallengeLanding();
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
                const ProfileNotice(
                  message:
                      '기록은 계정별로 구분해요. 이전 버전이나 로그인 없이 남긴 기록은 '
                      '로그아웃한 상태에서 확인할 수 있어요.',
                ),
              Expanded(
                child: IndexedStack(
                  index: _index,
                  children: [
                    TickerMode(
                      enabled: _index == 0,
                      child: Theme(
                        data: baseTheme,
                        child: HomeScreen(
                          key: ValueKey('home:$profileKey'),
                          onProfileChanged: widget.onProfileChanged,
                        ),
                      ),
                    ),
                    TickerMode(
                      enabled: _index == 1,
                      child: InyeonMapScreen(key: ValueKey('map:$profileKey')),
                    ),
                    TickerMode(
                      enabled: _index == 2,
                      child: Theme(
                        data: baseTheme,
                        child: RecordScreen(
                          key: ValueKey((profileKey, _recordKey)),
                          profile: profile,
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
            destinations: const [
              NavigationDestination(
                icon: Icon(
                  Icons.auto_awesome_outlined,
                  color: AppTheme.textDim,
                ),
                selectedIcon: Icon(
                  Icons.auto_awesome,
                  color: AppTheme.goldSoft,
                ),
                label: '오늘',
              ),
              NavigationDestination(
                icon: Icon(Icons.people_outline, color: AppTheme.textDim),
                selectedIcon: Icon(Icons.people, color: AppTheme.goldSoft),
                label: '인연',
              ),
              NavigationDestination(
                icon: Icon(Icons.book_outlined, color: AppTheme.textDim),
                selectedIcon: Icon(Icons.book, color: AppTheme.goldSoft),
                label: '기록',
              ),
            ],
          ),
        ),
      ),
    );
  }
}
