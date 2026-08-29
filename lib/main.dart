import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart';

import 'core/ad_service.dart';
import 'core/consent.dart';
import 'core/firebase_boot.dart';
import 'core/notifications.dart';
import 'core/prefs.dart';
import 'core/record_store.dart';
import 'core/theme.dart';
import 'core/today.dart';
import 'screens/onboarding_screen.dart';
import 'screens/root_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 기기 언어가 무엇이든 한국어로 고정한다. 한국어 콘텐츠뿐인 앱이라
  // 기기 설정을 따라가면 날짜 표기만 영어로 섞여 나온다.
  Intl.defaultLocale = 'ko_KR';

  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: AppTheme.ink,
  ));

  // 저장소는 첫 프레임 전에 준비돼야 한다 (온보딩 여부를 즉시 판단해야 함).
  await Prefs.init();
  await RecordStore.init();

  // 실패해도 그냥 지나간다 — 인연 지도만 비활성화되고 나머지는 전부 로컬.
  await FirebaseBoot.init();

  await Notifications.instance.init();

  // 동의 → 광고 초기화 순서를 지켜야 한다.
  // 반대로 하면 EEA 사용자에게 동의 없이 맞춤 광고가 나가 정책 위반이 된다.
  //
  // 두 작업 모두 첫 프레임을 막지 않는다. 광고는 조금 늦게 떠도 되지만
  // 앱이 흰 화면으로 멈춰 있으면 그대로 이탈한다.
  ConsentManager.gather().then((_) => AdService.instance.init());

  runApp(const NeowanaApp());
}

class NeowanaApp extends StatefulWidget {
  const NeowanaApp({super.key});

  @override
  State<NeowanaApp> createState() => _NeowanaAppState();
}

class _NeowanaAppState extends State<NeowanaApp> with WidgetsBindingObserver {
  /// 온보딩 완료 후 홈으로 교체하기 위한 키.
  /// 날짜가 넘어갈 때도 같은 방식으로 트리를 새로 만든다.
  int _rebuildToken = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Today.instance.addListener(_refresh);
    Today.instance.scheduleMidnightTick();
  }

  @override
  void dispose() {
    Today.instance.removeListener(_refresh);
    Today.instance.cancelMidnightTick();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// 백그라운드에 있는 동안에는 자정 타이머가 돌지 않는다(OS가 재운다).
  /// 그래서 돌아올 때마다 날짜를 다시 확인해야 한다.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      Today.instance.refresh();
      Today.instance.scheduleMidnightTick();
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasProfile = Prefs.instance.profile != null;

    return MaterialApp(
      title: '너와 나의 운세',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.build(),
      locale: const Locale('ko', 'KR'),
      supportedLocales: const [Locale('ko', 'KR')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: KeyedSubtree(
        key: ValueKey(_rebuildToken),
        child: hasProfile
            ? RootShell(onProfileChanged: _refresh)
            : OnboardingScreen(onDone: _refresh),
      ),
    );
  }

  void _refresh() => setState(() => _rebuildToken++);
}
