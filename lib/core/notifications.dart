import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'prefs.dart';

/// 매일 아침 알림.
///
/// 이 앱에서 DAU를 만드는 진짜 엔진이다. 운세 콘텐츠가 좋아서 매일 여는
/// 사용자는 소수고, 대부분은 알림을 보고 들어온다. 알림 허용률과 알림 문구가
/// 곧 광고 노출 횟수이고 곧 매출이다.
///
/// 그래서 두 가지를 지킨다:
/// - 알림 권한은 첫 실행에 바로 묻지 않는다. 운세를 한 번 보여준 뒤에 묻는다.
///   (가치를 먼저 보여주면 허용률이 크게 오른다)
/// - 문구는 매일 다르게 한다. 같은 문구가 반복되면 알림을 끈다.
class Notifications {
  Notifications._();
  static final instance = Notifications._();

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  static const _channelId = 'daily_fortune';
  static const _notificationId = 1001;

  Future<void> init() async {
    if (_ready) return;

    tzdata.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('Asia/Seoul'));

    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          // 권한은 나중에 따로 요청한다 (가치를 먼저 보여주기 위해)
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
    );

    _ready = true;
  }

  /// 운세를 한 번 보여준 뒤 호출한다.
  Future<bool> requestPermission() async {
    await init();

    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (android != null) {
      final granted = await android.requestNotificationsPermission();
      return granted ?? false;
    }

    final ios = _plugin.resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin>();
    if (ios != null) {
      final granted = await ios.requestPermissions(alert: true, badge: true, sound: true);
      return granted ?? false;
    }

    return false;
  }

  /// 매일 같은 시각에 반복되는 알림을 등록한다.
  Future<void> scheduleDaily() async {
    await init();
    await cancelAll();

    if (!Prefs.instance.notifyEnabled) return;

    final hour = Prefs.instance.notifyHour;
    final name = Prefs.instance.profile?.name ?? '';

    await _plugin.zonedSchedule(
      id: _notificationId,
      title: _title(name),
      body: _body(),
      scheduledDate: _nextInstanceOf(hour),
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          '오늘의 운세',
          channelDescription: '매일 아침 오늘의 운세를 알려드립니다',
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: DarwinNotificationDetails(),
      ),
      // inexact를 쓰는 이유: exact 알람은 Android 13+에서 별도 권한
      // (SCHEDULE_EXACT_ALARM)이 필요하고 Play 심사에서 사용 근거를 요구한다.
      // 운세 알림은 몇 분 늦어도 아무 문제가 없으므로 권한을 피하는 쪽이 낫다.
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.time, // 매일 같은 시각 반복
    );

    debugPrint('매일 $hour시 알림 등록 완료');
  }

  Future<void> cancelAll() => _plugin.cancelAll();

  tz.TZDateTime _nextInstanceOf(int hour) {
    final now = tz.TZDateTime.now(tz.local);
    var scheduled = tz.TZDateTime(tz.local, now.year, now.month, now.day, hour);
    if (!scheduled.isAfter(now)) {
      scheduled = scheduled.add(const Duration(days: 1));
    }
    return scheduled;
  }

  // 문구 풀 — 요일에 따라 돌려 쓴다. 매일 같은 문구는 알림 차단으로 직행한다.
  //
  // 주의: zonedSchedule은 등록 시점의 문구를 고정한다. 앱을 실행할 때마다
  // scheduleDaily()를 다시 호출하므로 실제로는 문구가 바뀌지만,
  // 사용자가 며칠 앱을 열지 않으면 같은 문구가 반복된다.
  // 완전히 해결하려면 서버 푸시(FCM)가 필요하고, 그건 운영비가 든다.
  // MVP 단계에서는 이 절충이 맞다.
  static const _titles = [
    '오늘의 운세가 도착했어요',
    '오늘 당신의 귀인이 바뀌었어요',
    '새로운 하루, 새로운 운세',
    '오늘의 흐름을 확인해보세요',
    '오늘은 누가 나의 귀인일까요?',
    '오늘의 행운은 어디에?',
    '주말의 운세가 궁금하지 않으세요?',
  ];

  static const _bodies = [
    '총운·애정운·금전운을 확인해보세요',
    '일진이 바뀌면 인연 지도도 다시 그려져요',
    '시간대별 흐름까지 알려드려요',
    '오늘 피해야 할 것 하나만 기억하세요',
    '30초면 하루 준비가 끝납니다',
    '오늘의 인연 지도를 펼쳐보세요',
    '오늘의 조언 한 줄이 기다려요',
  ];

  String _title(String name) {
    final i = DateTime.now().weekday % _titles.length;
    final base = _titles[i];
    return name.isEmpty ? base : '$name님, $base';
  }

  String _body() => _bodies[DateTime.now().weekday % _bodies.length];
}
