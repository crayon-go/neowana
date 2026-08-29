import 'package:flutter/material.dart';

import '../core/prefs.dart';
import '../core/theme.dart';
import 'home_screen.dart';
import 'inyeon/map_screen.dart';
import 'record_screen.dart';

/// 하단 3탭 — 오늘(운세) · 인연(지도) · 기록.
///
/// 인연 지도는 홈 안의 목록 한 줄로 두기엔 이 앱의 정체성이라 탭으로
/// 승격했다. IndexedStack이라 탭을 오가도 각 화면의 스크롤·상태가 유지된다.
class RootShell extends StatefulWidget {
  const RootShell({super.key, required this.onProfileChanged});

  final VoidCallback onProfileChanged;

  @override
  State<RootShell> createState() => _RootShellState();
}

class _RootShellState extends State<RootShell> {
  int _index = 0;

  /// 기록 탭에 들어올 때마다 새로 만든다 — 홈에서 남긴 적중 답변이
  /// 탭 전환만으로는 갱신되지 않기 때문이다.
  Key _recordKey = UniqueKey();

  @override
  Widget build(BuildContext context) {
    final profile = Prefs.instance.profile!;

    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: [
          HomeScreen(onProfileChanged: widget.onProfileChanged),
          const InyeonMapScreen(),
          RecordScreen(key: _recordKey, profile: profile),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() {
          if (i == 2 && _index != 2) _recordKey = UniqueKey();
          _index = i;
        }),
        backgroundColor: AppTheme.inkSoft,
        indicatorColor: AppTheme.gold.withValues(alpha: 0.22),
        surfaceTintColor: Colors.transparent,
        height: 64,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.auto_awesome_outlined, color: AppTheme.textDim),
            selectedIcon: Icon(Icons.auto_awesome, color: AppTheme.goldSoft),
            label: '오늘',
          ),
          NavigationDestination(
            icon: Icon(Icons.hub_outlined, color: AppTheme.textDim),
            selectedIcon: Icon(Icons.hub, color: AppTheme.goldSoft),
            label: '인연',
          ),
          NavigationDestination(
            icon: Icon(Icons.book_outlined, color: AppTheme.textDim),
            selectedIcon: Icon(Icons.book, color: AppTheme.goldSoft),
            label: '기록',
          ),
        ],
      ),
    );
  }
}
