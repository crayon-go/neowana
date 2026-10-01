import 'dart:async';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/daily_notice.dart';
import 'package:neowana/core/notifications.dart';
import 'package:neowana/core/prefs.dart';
import 'package:neowana/core/weekly_landing.dart';
import 'package:neowana/data/profile.dart';
import 'package:neowana/data/saju_card.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('dexterous.com/flutter/local_notifications');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late Notifications notifications;
  late List<MethodCall> calls;
  late Map<String, FutureOr<Object?> Function(MethodCall)> replies;

  setUp(() async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    SharedPreferences.setMockInitialValues({});
    await Prefs.init();
    notifications = Notifications.test();
    calls = [];
    replies = {
      'initialize': (_) => true,
      'areNotificationsEnabled': (_) => true,
      'checkPermissions': (_) => {'isEnabled': true},
      'requestNotificationsPermission': (_) => true,
      'requestPermissions': (_) => true,
      'zonedSchedule': (_) => null,
      'cancelAll': (_) => null,
    };
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      final reply = replies[call.method];
      if (reply == null) throw StateError('Unexpected call: ${call.method}');
      return await reply(call);
    });
    tzdata.initializeTimeZones();
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    debugDefaultTargetPlatformOverride = null;
    SharedPreferences.setMockInitialValues({});
    tz.setLocalLocation(tz.UTC);
  });

  test('next minute is calculated in Seoul regardless of local timezone', () {
    tz.setLocalLocation(tz.getLocation('America/New_York'));
    final next = Notifications.nextDailyTime(
        now: DateTime.utc(2026, 9, 21, 23, 14, 59), hour: 8, minute: 15);
    expect(next.location.name, 'Asia/Seoul');
    expect(next.toUtc(), DateTime.utc(2026, 9, 21, 23, 15));
    expect(next.day, 22);
  });

  test('exact time and passed time advance across month/year boundaries', () {
    for (final now in [
      DateTime.utc(2026, 12, 30, 23, 15),
      DateTime.utc(2026, 12, 31, 14, 59, 59),
    ]) {
      final next = Notifications.nextDailyTime(now: now, hour: 8, minute: 15);
      expect(next.year, 2027);
      expect(next.month, 1);
      expect(next.day, 1);
      expect(next.hour, 8);
      expect(next.minute, 15);
    }
  });

  test('initialization is single-flight and false/null/errors permit retry',
      () async {
    for (final failure in <Object?>[
      false,
      null,
      StateError('native failure')
    ]) {
      notifications = Notifications.test();
      calls.clear();
      final gate = Completer<Object?>();
      replies['initialize'] = (_) => gate.future;
      final first = notifications.init();
      final second = notifications.init();
      expect(identical(first, second), isTrue);
      final checks = [
        expectLater(first, throwsA(anything)),
        expectLater(second, throwsA(anything)),
      ];
      if (failure is StateError) {
        gate.completeError(failure);
      } else {
        gate.complete(failure);
      }
      await Future.wait(checks);
      expect(calls.map((c) => c.method), ['initialize']);
      replies['initialize'] = (_) => true;
      await notifications.init();
      await notifications.init();
      expect(calls.map((c) => c.method), ['initialize', 'initialize']);
    }
  });

  test('missing platform implementation never claims scheduling or permission',
      () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    // Android is still registered: resolving a usable iOS implementation fails.
    expect(await notifications.scheduleDaily(), isFalse);
    expect(await notifications.requestPermission(), isFalse);
    await expectLater(notifications.init(), throwsStateError);
    expect(calls, isEmpty);
    IOSFlutterLocalNotificationsPlugin.registerWith();
    await notifications.init();
    expect(calls.single.method, 'initialize');
  });

  test('Android/iOS denied or unknown status cancels without prompting',
      () async {
    for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
      debugDefaultTargetPlatformOverride = platform;
      if (platform == TargetPlatform.android) {
        AndroidFlutterLocalNotificationsPlugin.registerWith();
      } else {
        IOSFlutterLocalNotificationsPlugin.registerWith();
      }
      for (final denied in <Object?>[false, null]) {
        notifications = Notifications.test();
        calls.clear();
        final statusMethod = platform == TargetPlatform.android
            ? 'areNotificationsEnabled'
            : 'checkPermissions';
        replies[statusMethod] = (_) =>
            platform == TargetPlatform.iOS && denied != null
                ? {'isEnabled': denied}
                : denied;
        expect(await notifications.scheduleDaily(), isFalse);
        expect(calls.map((c) => c.method),
            ['initialize', statusMethod, 'cancelAll']);
      }
    }
  });

  test('disabled settings cancel existing notifications without initialization',
      () async {
    await Prefs.instance.setNotifyEnabled(false);
    expect(await notifications.scheduleDaily(), isFalse);
    expect(calls.map((c) => c.method), ['cancelAll']);
  });

  test(
      'Android schedules 14 dated copies then a generic repeat; failure never cancels',
      () async {
    await Prefs.instance.saveProfile(Profile(
      name: '지수',
      birth: DateTime(2000, 1, 1),
      gender: Gender.unspecified,
    ));
    await Prefs.instance.setNotifyTime(8, 35);
    await withClock(Clock.fixed(DateTime.utc(2026, 9, 21, 23, 34)), () async {
      expect(await notifications.scheduleDaily(), isTrue);
    });
    final scheduled = [
      for (final c in calls.where((c) => c.method == 'zonedSchedule'))
        c.arguments as Map
    ];
    expect(scheduled, hasLength(Notifications.batchDays + 1));
    for (var i = 0; i < Notifications.batchDays; i++) {
      final args = scheduled[i];
      final date = DateTime(2026, 9, 22 + i);
      final copy = dailyNotice(
          me: Prefs.instance.profile, people: const [], date: date);
      expect(args['title'], copy.title);
      expect(args['body'], copy.body);
      expect(args['title'], startsWith('지수님, 오늘 총운 '));
      expect(args['timeZoneName'], 'Asia/Seoul');
      expect(args['scheduledDateTime'],
          '${date.toIso8601String().substring(0, 10)}T08:35:00');
      expect(args['matchDateTimeComponents'], isNull);
      expect((args['platformSpecifics'] as Map)['scheduleMode'],
          'inexactAllowWhileIdle');
    }
    expect(scheduled.take(Notifications.batchDays).map((a) => a['id']).toSet(),
        hasLength(Notifications.batchDays));
    expect(scheduled.map((a) => a['body']).toSet().length, greaterThan(3));
    final fallback = scheduled.last;
    expect(fallback['id'], 1001);
    expect(fallback['title'], genericNotice.title);
    expect(fallback['scheduledDateTime'], '2026-10-06T08:35:00');
    expect(fallback['matchDateTimeComponents'], DateTimeComponents.time.index);

    final ids = scheduled.map((a) => a['id']).toList();
    replies['zonedSchedule'] = (_) => throw PlatformException(code: 'failed');
    await expectLater(
        notifications.scheduleDaily(), throwsA(isA<PlatformException>()));
    replies['zonedSchedule'] = (_) => null;
    calls.clear();
    await withClock(Clock.fixed(DateTime.utc(2026, 9, 21, 23, 34)), () async {
      expect(await notifications.scheduleDaily(), isTrue);
    });
    expect(calls.where((c) => c.method == 'cancelAll'), isEmpty);
    expect(
        calls
            .where((c) => c.method == 'zonedSchedule')
            .map((c) => (c.arguments as Map)['id']),
        ids);
  });

  test('people set for notices reach the scheduled copy', () async {
    final me = Profile(
        name: '지수', birth: DateTime(1990, 5, 3), gender: Gender.female);
    await Prefs.instance.saveProfile(me);
    final people = [
      for (var i = 0; i < 5; i++)
        NoticePerson(
          name: '친구$i',
          card: SajuCard.of(Profile(
              name: '친구$i',
              birth: DateTime(1985 + i * 3, 1 + i * 2, 5 + i * 5),
              gender: Gender.male)),
          pairKey: 'p$i',
        ),
    ];
    notifications.setPeople(people);
    await withClock(Clock.fixed(DateTime.utc(2026, 9, 21, 23, 34)), () async {
      expect(await notifications.scheduleDaily(), isTrue);
    });
    final titles = [
      for (final c in calls.where((c) => c.method == 'zonedSchedule'))
        (c.arguments as Map)['title'] as String
    ];
    expect(titles.where((t) => t.contains('님과 궁합')), isNotEmpty);
    expect(titles.where((t) => t.contains('총운')), isNotEmpty);
  });

  test('Monday copies carry the weekly payload only when there are people',
      () async {
    await Prefs.instance.saveProfile(Profile(
        name: '지수', birth: DateTime(1990, 5, 3), gender: Gender.female));
    Future<List<Map>> schedule() async {
      calls.clear();
      await withClock(Clock.fixed(DateTime.utc(2026, 9, 21, 23, 34)),
          () async {
        expect(await notifications.scheduleDaily(), isTrue);
      });
      return [
        for (final c in calls.where((c) => c.method == 'zonedSchedule'))
          c.arguments as Map
      ];
    }

    final alone = await schedule();
    expect(alone.map((a) => a['payload']).toSet(), {''});

    notifications.setPeople([
      NoticePerson(
        name: '민지',
        card: SajuCard.of(Profile(
            name: '민지', birth: DateTime(1993, 2, 8), gender: Gender.male)),
        pairKey: 'p0',
      ),
    ]);
    final scheduled = await schedule();
    for (final args in scheduled.take(Notifications.batchDays)) {
      final monday = DateTime.parse(args['scheduledDateTime'] as String)
              .weekday ==
          DateTime.monday;
      expect(args['payload'], monday ? Notifications.weeklyPayload : '');
      expect(args['title'] == '지수님의 이번 주 인연 리포트', monday);
    }
    expect(
        scheduled
            .where((a) => a['payload'] == Notifications.weeklyPayload)
            .length,
        2,
        reason: '9/28, 10/5');
    expect(scheduled.last['payload'], '', reason: '반복 기본 문구');
  });

  test('a weekly notice that launched the app requests the report', () async {
    addTearDown(() => WeeklyLanding.instance.pending.value = false);
    Object? launch(String? payload) => {
          'notificationLaunchedApp': payload != null,
          if (payload != null)
            'notificationResponse': {
              'notificationId': 1103,
              'notificationResponseType': 0,
              'payload': payload,
            },
        };
    for (final (payload, opens) in [
      (null, false),
      ('', false),
      (Notifications.weeklyPayload, true),
    ]) {
      notifications = Notifications.test();
      replies['getNotificationAppLaunchDetails'] = (_) => launch(payload);
      await notifications.checkLaunch();
      expect(WeeklyLanding.instance.take(), opens, reason: '$payload');
    }
  });

  test('queued schedule/cancel reads latest settings and rapid off wins',
      () async {
    final entered = Completer<void>();
    final scheduled = Completer<void>();
    replies['zonedSchedule'] = (_) {
      if (!entered.isCompleted) entered.complete();
      return scheduled.future;
    };
    final first = notifications.scheduleDaily();
    await entered.future;
    final cancel = notifications.cancelAll();
    final staleOn = notifications.scheduleDaily();
    await Prefs.instance.setNotifyEnabled(false);
    final off = notifications.scheduleDaily();
    expect(calls.where((c) => c.method == 'cancelAll'), isEmpty);
    scheduled.complete();
    expect(await first, isTrue);
    await cancel;
    expect(await staleOn, isFalse);
    expect(await off, isFalse);
    expect(calls.map((c) => c.method), [
      'initialize',
      'areNotificationsEnabled',
      for (var i = 0; i <= Notifications.batchDays; i++) 'zonedSchedule',
      'cancelAll',
      'cancelAll',
      'cancelAll',
    ]);
  });

  test('explicit permission API remains bool and iOS granted schedules',
      () async {
    replies['requestNotificationsPermission'] = (_) => null;
    expect(await notifications.requestPermission(), isFalse);
    replies['requestNotificationsPermission'] = (_) => true;
    expect(await notifications.requestPermission(), isTrue);
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    IOSFlutterLocalNotificationsPlugin.registerWith();
    notifications = Notifications.test();
    calls.clear();
    expect(await notifications.requestPermission(), isTrue);
    expect(await notifications.scheduleDaily(), isTrue);
    expect(calls.map((c) => c.method), [
      'initialize',
      'requestPermissions',
      'checkPermissions',
      'zonedSchedule'
    ]);
    final initialization = calls.first.arguments as Map;
    expect(initialization['requestAlertPermission'], isFalse);
    expect(initialization['requestBadgePermission'], isFalse);
    expect(initialization['requestSoundPermission'], isFalse);
  });

  test('manifest declares private receivers without exact alarm permissions',
      () {
    final xml =
        File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    for (final receiver in [
      'ScheduledNotificationReceiver',
      'ScheduledNotificationBootReceiver',
    ]) {
      expect(RegExp('$receiver"\\s+android:exported="false"').hasMatch(xml),
          isTrue);
    }
    expect(xml, contains('com.htc.intent.action.QUICKBOOT_POWERON'));
    expect(xml, isNot(contains('android.permission.SCHEDULE_EXACT_ALARM')));
    expect(xml, isNot(contains('android.permission.USE_EXACT_ALARM')));
  });
}
