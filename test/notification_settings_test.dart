import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:neowana/core/notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/firebase_boot.dart';
import 'package:neowana/core/prefs.dart';
import 'package:neowana/screens/settings_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_deletion_test_support.dart';
import 'record_test_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('dexterous.com/flutter/local_notifications');
  const timeKey = 'notify_minutes_since_midnight';
  const retry = '알림 설정 다시 시도';
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final mocks = DeletionMocks();
  late RecordPreferencesFake preferences;
  late List<MethodCall> calls;
  late Map<String, FutureOr<Object?> Function(MethodCall)> replies;

  setUp(() async {
    mocks.reset();
    mocks.blockNetwork();
    FirebaseBoot.ready = false;
    expect(defaultTargetPlatform, TargetPlatform.android);
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    calls = [];
    replies = {
      // The production singleton can already be initialized by another test.
      'initialize': (_) => true,
      'areNotificationsEnabled': (_) => true,
      'requestNotificationsPermission': (_) => true,
      'zonedSchedule': (_) => null,
      'cancelAll': (_) => null,
    };
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      final reply = replies[call.method];
      if (reply == null) mocks.reject('notification ${call.method}');
      return await reply(call);
    });
    final frameworkMethods = {
      SystemChannels.platform: {
        'SystemChrome.setApplicationSwitcherDescription',
        'SystemChrome.setSystemUIOverlayStyle',
        'SystemSound.play',
        'HapticFeedback.vibrate',
      },
      SystemChannels.navigation: {
        'selectSingleEntryHistory',
        'routeInformationUpdated',
      },
    };
    for (final entry in frameworkMethods.entries) {
      messenger.setMockMethodCallHandler(entry.key, (call) async {
        if (!entry.value.contains(call.method)) {
          mocks.reject('${entry.key.name} ${call.method}');
        }
        return null;
      });
    }
    messenger.setMockDecodedMessageHandler<Object?>(
        SystemChannels.accessibility, (message) async {
      if (message is! Map || !{'tap', 'announce'}.contains(message['type'])) {
        mocks.reject('accessibility $message');
      }
      return null;
    });
    // Only installed test handlers may run; never fall through to native code.
    messenger.allMessagesHandler = (name, handler, message) {
      if (handler != null &&
          (name == channel.name ||
              name == 'plugins.flutter.io/google_mobile_ads/ump' ||
              name == 'flutter/assets' ||
              name == 'flutter/platform' ||
              name == 'flutter/navigation' ||
              name == 'flutter/accessibility' ||
              name == 'flutter/restoration')) {
        return handler(message);
      }
      return mocks.reject('platform channel $name');
    };
    addTearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
      for (final frameworkChannel in frameworkMethods.keys) {
        messenger.setMockMethodCallHandler(frameworkChannel, null);
      }
      messenger.setMockDecodedMessageHandler<Object?>(
          SystemChannels.accessibility, null);
      SharedPreferences.setMockInitialValues({});
      expect(mocks.events, isEmpty);
    });
    preferences = RecordPreferencesFake({
      'notify_enabled': true,
      timeKey: 8 * 60 + 15,
    })
      ..install();
    await Prefs.init();
  });

  // One scheduling pass: the dated batch plus the repeating fallback.
  const batch = Notifications.batchDays + 1;

  List<MethodCall> methodCalls(String method) =>
      calls.where((call) => call.method == method).toList();

  SwitchListTile toggle(WidgetTester tester) =>
      tester.widget<SwitchListTile>(
          find.widgetWithText(SwitchListTile, '매일 운세 알림'));

  Future<void> mount(WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      home: SettingsScreen(
          onProfileChanged: () => mocks.reject('profile change')),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(calls, isEmpty);
  }

  Future<void> tap(WidgetTester tester, String label) async {
    await tester.ensureVisible(find.text(label));
    await tester.pumpAndSettle();
    // Keep singleton queues in the real zone, not a previous test's fake clock.
    await tester.runAsync(() => tester.tap(find.text(label)));
    await tester.pumpAndSettle();
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
  }

  Future<void> chooseTime(WidgetTester tester) async {
    await tap(tester, '알림 시간');
    final dialog = find.byType(TimePickerDialog);
    expect(tester.widget<TimePickerDialog>(dialog).initialTime,
        const TimeOfDay(hour: 8, minute: 15));
    expect(toggle(tester).onChanged, isNull);
    await tester.runAsync(() async {
      Navigator.pop(
          tester.element(dialog), const TimeOfDay(hour: 9, minute: 35));
    });
    await tester.pumpAndSettle();
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
  }

  testWidgets('09:35 persists, schedules in Seoul and reopens at 09:35',
      (tester) async {
    await mount(tester);
    await chooseTime(tester);

    expect(Prefs.instance.notifyHour, 9);
    expect(Prefs.instance.notifyMinute, 35);
    expect(await preferences.persisted(timeKey), 9 * 60 + 35);
    expect(find.text('오전 9시 35분 · 한국시간'), findsOneWidget);
    final args = methodCalls('zonedSchedule').first.arguments as Map;
    final date = DateTime.parse(args['scheduledDateTime'] as String);
    expect((date.hour, date.minute, date.second), (9, 35, 0));
    expect(args['timeZoneName'], 'Asia/Seoul');
    expect(methodCalls('zonedSchedule'), hasLength(batch));
    expect(methodCalls('requestNotificationsPermission'), isEmpty);
    expect(methodCalls('cancelAll'), isEmpty);

    await tap(tester, '알림 시간');
    final dialog = find.byType(TimePickerDialog);
    expect(tester.widget<TimePickerDialog>(dialog).initialTime,
        const TimeOfDay(hour: 9, minute: 35));
    await tester.runAsync(() async => Navigator.pop(tester.element(dialog)));
    await tester.pumpAndSettle();
    expect(methodCalls('zonedSchedule'), hasLength(batch));
    expect(toggle(tester).onChanged, isNotNull);
  });

  testWidgets('permission false keeps toggle off, cancels and explains denial',
      (tester) async {
    await tester.runAsync(() => Prefs.instance.setNotifyEnabled(false));
    replies['requestNotificationsPermission'] = (_) => false;
    await mount(tester);
    await tap(tester, '매일 운세 알림');

    expect(Prefs.instance.notifyEnabled, isFalse);
    expect(await preferences.persisted('notify_enabled'), isFalse);
    expect(toggle(tester).value, isFalse);
    expect(toggle(tester).onChanged, isNotNull);
    expect(find.text('알림 시간'), findsNothing);
    expect(find.text('알림 권한이 없어요. 기기 설정에서 허용한 뒤 다시 켜 주세요.'), findsOneWidget);
    expect(methodCalls('requestNotificationsPermission'), hasLength(1));
    expect(methodCalls('zonedSchedule'), isEmpty);
    expect(methodCalls('cancelAll'), hasLength(1));
    replies['requestNotificationsPermission'] = (_) => true;
    await tap(tester, retry);
    expect(Prefs.instance.notifyEnabled, isTrue);
    expect(toggle(tester).value, isTrue);
    expect(methodCalls('zonedSchedule'), hasLength(batch));
  });

  testWidgets('schedule failure restores saved UI and needs explicit retry',
      (tester) async {
    await tester.runAsync(() => Prefs.instance.setNotifyEnabled(false));
    final scheduled = (await tester.runAsync(() async => Completer<void>()))!;
    replies['zonedSchedule'] = (_) => scheduled.future;
    await mount(tester);
    await tap(tester, '매일 운세 알림');

    expect(methodCalls('zonedSchedule'), hasLength(1));
    expect(find.text('알림 설정 확인 중'), findsOneWidget);
    expect(toggle(tester).onChanged, isNull);
    await tester.tap(find.text('매일 운세 알림'));
    await tester.pump();
    expect(methodCalls('requestNotificationsPermission'), hasLength(1));
    expect(methodCalls('zonedSchedule'), hasLength(1));

    await tester.runAsync(() async {
      scheduled.completeError(PlatformException(code: 'schedule-failed'));
    });
    await tester.pumpAndSettle();
    const error = '설정은 저장됐지만 알림 예약·취소 결과를 확인하지 못했어요. 다시 시도해 주세요.';
    expect(find.text(error), findsOneWidget);
    expect(Prefs.instance.notifyEnabled, isTrue);
    expect(await preferences.persisted('notify_enabled'), isTrue);
    expect(toggle(tester).value, isTrue);
    expect(toggle(tester).onChanged, isNotNull);
    expect(find.text('알림 시간'), findsOneWidget);
    expect(find.text(retry), findsOneWidget);
    expect(tester.takeException(), isNull);

    replies['zonedSchedule'] = (_) => null;
    await tester.pump(const Duration(seconds: 1));
    expect(methodCalls('zonedSchedule'), hasLength(1));
    await tap(tester, retry);
    expect(methodCalls('zonedSchedule'), hasLength(1 + batch));
    expect(methodCalls('requestNotificationsPermission'), hasLength(1));
    expect(methodCalls('cancelAll'), isEmpty);
    expect(find.text(error), findsNothing);
    expect(find.text(retry), findsNothing);
    expect(toggle(tester).value, isTrue);
    expect(toggle(tester).onChanged, isNotNull);
  });

  testWidgets('false time write preserves old time without scheduling',
      (tester) async {
    preferences.beforeWrite = (key, value) {
      if (key != timeKey) mocks.reject('preference write $key');
      return false;
    };
    await mount(tester);
    await chooseTime(tester);

    expect(preferences.writes, [timeKey]);
    expect(Prefs.instance.notifyHour, 8);
    expect(Prefs.instance.notifyMinute, 15);
    expect(await preferences.persisted(timeKey), 8 * 60 + 15);
    expect(find.text('오전 8시 15분 · 한국시간'), findsOneWidget);
    expect(find.text('알림 설정을 저장하지 못했어요. 다시 시도해 주세요.'), findsOneWidget);
    expect(toggle(tester).value, isTrue);
    expect(toggle(tester).onChanged, isNotNull);
    expect(calls, isEmpty);

    await tap(tester, '알림 시간');
    final dialog = find.byType(TimePickerDialog);
    expect(tester.widget<TimePickerDialog>(dialog).initialTime,
        const TimeOfDay(hour: 8, minute: 15));
    await tester.runAsync(() async => Navigator.pop(tester.element(dialog)));
    await tester.pumpAndSettle();
    preferences.beforeWrite = null;
    await tap(tester, retry);
    expect(Prefs.instance.notifyHour, 9);
    expect(Prefs.instance.notifyMinute, 35);
    expect(methodCalls('zonedSchedule'), hasLength(batch));
  });

  testWidgets('turning notifications off cancels exactly once without prompt',
      (tester) async {
    await mount(tester);
    await tap(tester, '매일 운세 알림');

    expect(Prefs.instance.notifyEnabled, isFalse);
    expect(await preferences.persisted('notify_enabled'), isFalse);
    expect(toggle(tester).value, isFalse);
    expect(toggle(tester).onChanged, isNotNull);
    expect(find.text('알림 시간'), findsNothing);
    expect(find.text(retry), findsNothing);
    expect(calls.map((call) => call.method), ['cancelAll']);
  });
}
