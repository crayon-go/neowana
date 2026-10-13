import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/ad_service.dart';
import 'core/analytics.dart';
import 'core/consent.dart';
import 'core/firebase_boot.dart';
import 'core/install_invite.dart';
import 'core/kakao_share.dart';
import 'core/lang.dart';
import 'core/daily_notice.dart';
import 'core/notice_people.dart';
import 'core/notifications.dart';
import 'core/prefs.dart';
import 'core/profile_session.dart';
import 'core/push_tokens.dart';
import 'core/record_store.dart';
import 'core/theme.dart';
import 'core/today.dart';
import 'screens/profile_gate.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: AppTheme.ink,
    ),
  );

  // 저장소는 첫 프레임 전에 준비돼야 한다 (온보딩 여부를 즉시 판단해야 함).
  await Prefs.init();
  // 설정에서 고른 언어, 없으면 기기 언어(일본어가 아니면 한국어).
  // 지원하지 않는 기기 언어를 따라가면 날짜 표기만 그 언어로 섞여 나오므로
  // 날짜 형식도 앱 언어에 맞춘다.
  applyLang(L.resolve(Prefs.instance.appLang));
  await RecordStore.init();
  unawaited(
    InstallInvite.instance.capture().catchError((Object _) {
      debugPrint('설치 초대 정보를 저장하지 못했어요. 다음 실행에서 다시 확인해요.');
    }),
  );
  // 카카오톡 링크로 켜졌으면 초대코드·도전장을 받는다. 설치 기록 확인과 별개다.
  unawaited(KakaoShare.init());

  // 실패해도 그냥 지나간다 — 인연 지도만 비활성화되고 나머지는 전부 로컬.
  await FirebaseBoot.init();
  unawaited(Analytics.init());

  // Reconcile existing schedules without prompting or blocking the first frame.
  unawaited(
    Notifications.instance.scheduleDaily().then<void>((_) {}).catchError((
      Object _,
    ) {
      debugPrint('알림 예약 확인 실패: 앱은 계속 사용할 수 있어요.');
    }),
  );
  unawaited(
    Notifications.instance.checkLaunch().catchError((Object _) {
      debugPrint('알림으로 열었는지 확인하지 못했어요.');
    }),
  );

  // 동의 → 광고 초기화 순서를 지켜야 한다.
  // 반대로 하면 EEA 사용자에게 동의 없이 맞춤 광고가 나가 정책 위반이 된다.
  //
  // 두 작업 모두 첫 프레임을 막지 않는다. 광고는 조금 늦게 떠도 되지만
  // 앱이 흰 화면으로 멈춰 있으면 그대로 이탈한다.
  // 먼저 동의 변경을 구독한다. 타임아웃 이후의 늦은 승인도 반영한다.
  unawaited(AdService.instance.init());
  unawaited(ConsentManager.gather());

  runApp(const NeowanaApp());
}

class NeowanaApp extends StatefulWidget {
  const NeowanaApp({super.key, this.profileSession});

  /// Optional controlled session for SDK-free integration tests.
  final ProfileSession? profileSession;

  @override
  State<NeowanaApp> createState() => _NeowanaAppState();
}

class _NeowanaAppState extends State<NeowanaApp> with WidgetsBindingObserver {
  int _accountGeneration = 0;
  bool _resettingNavigation = false;
  final _navigatorKey = GlobalKey<NavigatorState>();
  late final ProfileSession? _session =
      widget.profileSession ??
      (FirebaseBoot.ready ? ProfileSession.instance : null);
  String? _uid;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Today.instance.addListener(_refresh);
    Today.instance.scheduleMidnightTick();
    Prefs.instance.profileChanges.addListener(_refresh);
    L.changes.addListener(_refresh);
    _session?.addListener(_sessionChanged);
    _uid = _session?.uid;
    if (_session != null) unawaited(_session.start());
    if (_uid != null) {
      unawaited(_syncNotices());
      unawaited(_attachPush());
    }
  }

  @override
  void dispose() {
    Today.instance.removeListener(_refresh);
    Today.instance.cancelMidnightTick();
    Prefs.instance.profileChanges.removeListener(_refresh);
    L.changes.removeListener(_refresh);
    _session?.removeListener(_sessionChanged);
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
      unawaited(_session?.refresh());
      final loaded = _noticesLoadedAt;
      if (_uid != null &&
          (loaded == null ||
              clock.now().difference(loaded) > const Duration(minutes: 30))) {
        unawaited(_syncNotices());
      }
    }
  }

  int _noticeGeneration = 0;
  DateTime? _noticesLoadedAt;

  /// 알림 문구에 인연 이름을 넣으려고 목록을 한 번 읽는다. 실패하면 운세 문구만 쓴다.
  Future<void> _attachPush() async {
    try {
      await PushTokens.instance.attach(_uid);
    } catch (e) {
      debugPrint('push token: $e');
    }
  }

  Future<void> _syncNotices() async {
    final token = ++_noticeGeneration;
    final uid = _uid;
    var people = const <NoticePerson>[];
    if (uid != null && FirebaseBoot.ready) {
      try {
        people = await fetchNoticePeople(
          uid,
        ).timeout(const Duration(seconds: 15));
      } catch (_) {
        debugPrint('알림용 인연 목록을 읽지 못했어요.');
      }
    }
    if (!mounted || token != _noticeGeneration) return;
    _noticesLoadedAt = clock.now();
    Notifications.instance.setPeople(people);
    try {
      await Notifications.instance.scheduleDaily();
    } catch (_) {
      debugPrint('알림 예약 확인 실패: 앱은 계속 사용할 수 있어요.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: _navigatorKey,
      builder: (context, child) => ProfileSessionScope(
        session: _session,
        child: Stack(
          children: [
            Offstage(
              offstage:
                  _resettingNavigation ||
                  (_session != null && !_session.initialized),
              child: child!,
            ),
            if (_resettingNavigation ||
                (_session != null && !_session.initialized))
              const Scaffold(body: Center(child: CircularProgressIndicator())),
          ],
        ),
      ),
      title: appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.build(),
      locale: L.current.locale,
      supportedLocales: [for (final lang in AppLang.values) lang.locale],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: ProfileGate(
        // 날짜 변경은 입력 초안과 선택한 탭을 버리지 않는다.
        // 날짜별 결과는 RootShell 안에서 갱신한다.
        key: ValueKey((_uid, L.current)),
        session: _session,
        onProfileChanged: _refresh,
      ),
    );
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  void _sessionChanged() {
    if (_uid != _session?.uid) {
      _uid = _session?.uid;
      unawaited(_syncNotices());
      unawaited(_attachPush());
      final token = ++_accountGeneration;
      _resettingNavigation = true;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted || token != _accountGeneration) return;
        final removed = <Future<dynamic>>[];
        _navigatorKey.currentState?.popUntil((route) {
          if (!route.isFirst && route is TransitionRoute) {
            removed.add(route.completed);
          }
          return route.isFirst;
        });
        // A fast restore must not reveal the old account's reverse animation.
        await Future.wait(removed);
        if (mounted && token == _accountGeneration) {
          setState(() => _resettingNavigation = false);
        }
      });
    }
    _refresh();
  }
}
