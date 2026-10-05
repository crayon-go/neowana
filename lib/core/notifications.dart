import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'daily_notice.dart';
import 'lang.dart';
import 'prefs.dart';
import 'weekly_landing.dart';

/// 한국 시간 기준으로 매일 같은 시각에 오는 로컬 알림. 문구는 날마다 다르다.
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

  /// 주간 인연 리포트 알림. 누르면 리포트가 열린다.
  static const weeklyPayload = 'weekly';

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
        onDidReceiveNotificationResponse: (r) => _opened(r.payload),
      );
      if (initialized != true) {
        throw StateError('Notification initialization failed');
      }
      _ready = true;
    } finally {
      _initializing = null;
    }
  }

  static void _opened(String? payload) {
    if (payload == weeklyPayload) WeeklyLanding.instance.request();
  }

  /// 꺼져 있던 앱을 알림으로 열었는지 본다. 켜져 있을 때 누른 것은 initialize의
  /// 콜백이 받는다.
  Future<void> checkLaunch() async {
    if (!_supported) return;
    await init();
    final launch = await _plugin.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp == true) {
      _opened(launch!.notificationResponse?.payload);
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
        final first = nextDailyTime(
          now: clock.now(),
          hour: Prefs.instance.notifyHour,
          minute: Prefs.instance.notifyMinute,
        );
        // iOS calendar triggers ignore the start date, so a repeating fallback
        // would double up with the per-day batch there.
        if (android == null) {
          await _schedule(_notificationId, genericNotice, first, repeat: true);
          return true;
        }
        final me = Prefs.instance.profile;
        for (var i = 0; i < batchDays; i++) {
          final at = _addDays(first, i);
          final date = DateTime(at.year, at.month, at.day);
          await _schedule(
              _dayId(date), dailyNotice(me: me, people: _people, date: date), at,
              payload: isWeeklyNoticeDay(me: me, people: _people, date: date)
                  ? weeklyPayload
                  : null);
        }
        await _schedule(
            _notificationId, genericNotice, _addDays(first, batchDays),
            repeat: true);
        return true;
      });

  /// 앱을 열 때마다 다시 채운다. 그 사이 안 열면 반복 기본 문구가 이어받는다.
  static const batchDays = 14;

  // Date-keyed IDs: a partial failure leaves older entries on their own dates
  // instead of duplicating a day.
  static int _dayId(DateTime date) =>
      1100 +
      (DateTime.utc(date.year, date.month, date.day).millisecondsSinceEpoch ~/
              Duration.millisecondsPerDay) %
          batchDays;

  static tz.TZDateTime _addDays(tz.TZDateTime t, int days) => tz.TZDateTime(
      t.location, t.year, t.month, t.day + days, t.hour, t.minute);

  List<NoticePerson> _people = const [];

  /// 다음 [scheduleDaily]부터 문구에 반영할 인연. 계정이 바뀌면 빈 목록으로 비운다.
  /// 마지막으로 받은 인연 목록. 상세 운세의 "오늘 잘 맞는 인연"이 따로 불러오지
  /// 않고 쓴다.
  List<NoticePerson> get people => _people;

  void setPeople(List<NoticePerson> people) =>
      _people = List.unmodifiable(people);

  Future<void> _schedule(int id, NoticeCopy copy, tz.TZDateTime at,
          {bool repeat = false, String? payload}) =>
      _plugin.zonedSchedule(
        id: id,
        title: copy.title,
        body: copy.body,
        payload: payload,
        scheduledDate: at,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            _channelId,
            tr('오늘의 운세'),
            channelDescription: tr('매일 오늘의 운세를 알려드립니다'),
            importance: Importance.high,
            priority: Priority.high,
            // Names can appear; secure lock screens hide it if the user chose so.
            visibility: NotificationVisibility.private,
          ),
          iOS: const DarwinNotificationDetails(),
        ),
        // Inexact delivery can be delayed; no exact-alarm permission is needed.
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: repeat ? DateTimeComponents.time : null,
      );

  static AndroidNotificationChannel get _connectionChannel =>
      AndroidNotificationChannel(
        'connections',
        tr('인연 연결'),
        description: tr('친구가 내 초대로 연결되면 알려드립니다'),
        importance: Importance.high,
      );
  static const _connectionId = 1200;

  /// 서버 푸시가 앱이 꺼져 있을 때 쓸 채널. 앱 설정에서 따로 끌 수 있다.
  Future<void> ensureConnectionChannel() async {
    await _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(_connectionChannel);
  }

  /// 앱이 켜져 있으면 시스템이 푸시를 띄우지 않으므로 직접 보여준다.
  Future<void> showConnection(String? title, String? body) async {
    if (!_supported) return;
    await init();
    await _plugin.show(
      id: _connectionId,
      title: title,
      body: body,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          _connectionChannel.id,
          _connectionChannel.name,
          channelDescription: _connectionChannel.description,
          importance: Importance.high,
          priority: Priority.high,
          visibility: NotificationVisibility.private,
        ),
      ),
    );
  }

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
