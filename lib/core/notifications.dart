import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'prefs.dart';

/// 한국 시간 기준으로 매일 같은 시각에 반복되는 로컬 알림.
class Notifications {
  Notifications._();
  static final instance = Notifications._();

  @visibleForTesting
  Notifications.test();

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  Future<void>? _initializing;
  Future<void> _pending = Future<void>.value();

  static const _channelId = 'daily_fortune';
  static const _notificationId = 1001;

  bool get _supported =>
      !kIsWeb &&
      (_plugin.resolvePlatformSpecificImplementation<
                  AndroidFlutterLocalNotificationsPlugin>() !=
              null ||
          _plugin.resolvePlatformSpecificImplementation<
                  IOSFlutterLocalNotificationsPlugin>() !=
              null);

  Future<void> init() {
    if (_ready) return Future<void>.value();
    if (!_supported) {
      return Future<void>.error(StateError('Notifications are not supported'));
    }
    return _initializing ??= _initialize();
  }

  Future<void> _initialize() async {
    try {
      tzdata.initializeTimeZones();
      final initialized = await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
        ),
      );
      if (initialized != true) {
        throw StateError('Notification initialization failed');
      }
      _ready = true;
    } finally {
      _initializing = null;
    }
  }

  /// 운세를 한 번 보여준 뒤 호출한다. 예약 시에는 권한을 요청하지 않는다.
  Future<bool> requestPermission() async {
    if (!_supported) return false;
    await init();
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (android != null) {
      return await android.requestNotificationsPermission() ?? false;
    }
    final ios = _plugin.resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin>();
    return await ios?.requestPermissions(
            alert: true, badge: true, sound: true) ??
        false;
  }

  Future<T> _enqueue<T>(Future<T> Function() operation) {
    final result = _pending.then((_) => operation());
    _pending = result.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return result;
  }

  /// true: 예약 완료. false: 설정 꺼짐, 권한 없음 또는 미지원 환경.
  /// 초기화/플랫폼 오류는 전달하며, 교체 실패 전에 기존 예약을 취소하지 않는다.
  Future<bool> scheduleDaily() => _enqueue(() async {
        if (!_supported) return false;
        if (!Prefs.instance.notifyEnabled) {
          await _plugin.cancelAll();
          return false;
        }
        await init();
        final android = _plugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
        final ios = _plugin.resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin>();
        final granted = android != null
            ? await android.areNotificationsEnabled() == true
            : (await ios?.checkPermissions())?.isEnabled == true;
        // Settings may have changed while initialization/permission checks ran.
        if (!granted || !Prefs.instance.notifyEnabled) {
          await _plugin.cancelAll();
          return false;
        }
        await _plugin.zonedSchedule(
          id: _notificationId,
          title: '오늘의 운세를 확인해보세요',
          body: '총운·애정운·금전운을 확인해보세요',
          scheduledDate: nextDailyTime(
            now: clock.now(),
            hour: Prefs.instance.notifyHour,
            minute: Prefs.instance.notifyMinute,
          ),
          notificationDetails: const NotificationDetails(
            android: AndroidNotificationDetails(
              _channelId,
              '오늘의 운세',
              channelDescription: '매일 오늘의 운세를 알려드립니다',
              importance: Importance.high,
              priority: Priority.high,
            ),
            iOS: DarwinNotificationDetails(),
          ),
          // Inexact delivery can be delayed; no exact-alarm permission is needed.
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          matchDateTimeComponents: DateTimeComponents.time,
        );
        return true;
      });

  // Call the plugin directly inside queued operations to avoid queue recursion.
  Future<void> cancelAll() => _enqueue(() async {
        if (_supported) await _plugin.cancelAll();
      });

  /// Requires timezone data initialized by init (or the caller in a pure test).
  static tz.TZDateTime nextDailyTime({
    required DateTime now,
    required int hour,
    required int minute,
  }) {
    RangeError.checkValueInInterval(hour, 0, 23, 'hour');
    RangeError.checkValueInInterval(minute, 0, 59, 'minute');
    final location = tz.getLocation('Asia/Seoul');
    final localNow = tz.TZDateTime.from(now, location);
    final scheduled = tz.TZDateTime(
        location, localNow.year, localNow.month, localNow.day, hour, minute);
    return scheduled.isAfter(localNow)
        ? scheduled
        : tz.TZDateTime(location, localNow.year, localNow.month,
            localNow.day + 1, hour, minute);
  }
}
