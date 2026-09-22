import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/prefs.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'record_test_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const timeKey = 'notify_minutes_since_midnight';

  Future<RecordPreferencesFake> load(Map<String, Object> initial) async {
    final fake = RecordPreferencesFake(initial)..install();
    await Prefs.init();
    return fake;
  }

  tearDown(() => SharedPreferences.setMockInitialValues({}));

  test('default and legacy hours safely fall back with minute zero', () async {
    for (final value in <Object?>[null, 0, 23, -1, 24, '9', true]) {
      final fake = await load({if (value != null) 'notify_hour': value});
      expect(Prefs.instance.notifyHour,
          value is int && value >= 0 && value < 24 ? value : 8);
      expect(Prefs.instance.notifyMinute, 0);
      expect(fake.writes, isEmpty);
    }
    for (final value in <Object>[-1, 1440, '510', true]) {
      await load({timeKey: value, 'notify_hour': 9});
      expect(Prefs.instance.notifyHour, 9);
      expect(Prefs.instance.notifyMinute, 0);
    }
  });

  test('time commits in one global key, survives reload and preserves scopes',
      () async {
    final fake = await load({
      'notify_hour': 7,
      'notify_hour::A': 4,
      'profile::A': 'untouched',
    });
    await Prefs.instance.activateAccount('A');
    await Prefs.instance.setNotifyTime(23, 59);
    expect(fake.writes, [timeKey]);
    expect(await fake.persisted(timeKey), 1439);
    expect(await fake.persisted('notify_hour'), 7);
    expect(await fake.persisted('notify_hour::A'), 4);
    expect(await fake.persisted('profile::A'), 'untouched');
    await Prefs.init();
    for (final uid in <String?>[null, 'A', 'B']) {
      await Prefs.instance.activateAccount(uid);
      expect(Prefs.instance.notifyHour, 23);
      expect(Prefs.instance.notifyMinute, 59);
    }
  });

  test('invalid arguments reject without writing either time component',
      () async {
    final fake = await load({timeKey: 8 * 60 + 15});
    for (final time in [(24, 0), (-1, 0), (8, -1), (8, 60)]) {
      await expectLater(
          Prefs.instance.setNotifyTime(time.$1, time.$2), throwsRangeError);
    }
    await expectLater(Prefs.instance.setNotifyHour(24), throwsRangeError);
    expect(fake.writes, isEmpty);
    expect(Prefs.instance.notifyHour, 8);
    expect(Prefs.instance.notifyMinute, 15);
  });

  test('failed atomic write keeps committed time and queue accepts retry',
      () async {
    final fake = await load({'notify_hour': 7});
    final entered = Completer<void>();
    final save = Completer<bool>();
    fake.beforeWrite = (_, __) {
      entered.complete();
      return save.future;
    };
    final write = Prefs.instance.setNotifyTime(10, 45);
    final failure = expectLater(write, throwsStateError);
    await entered.future;
    expect(Prefs.instance.notifyHour, 7);
    expect(Prefs.instance.notifyMinute, 0);
    save.complete(false);
    await failure;
    expect(Prefs.instance.notifyHour, 7);
    expect(Prefs.instance.notifyMinute, 0);
    expect(await fake.persisted(timeKey), isNull);
    fake.install();
    await Prefs.init();
    expect(Prefs.instance.notifyHour, 7);
    fake.beforeWrite = null;
    await Prefs.instance.setNotifyTime(10, 45);
    expect(Prefs.instance.notifyHour, 10);
    expect(Prefs.instance.notifyMinute, 45);
    fake.beforeWrite = (_, __) => false;
    await expectLater(Prefs.instance.setNotifyTime(22, 5), throwsStateError);
    expect(Prefs.instance.notifyHour, 10);
    expect(Prefs.instance.notifyMinute, 45);
  });

  test('legacy hour setter delegates without discarding saved minutes',
      () async {
    final fake = await load({});
    await Prefs.instance.setNotifyHour(9);
    expect(Prefs.instance.notifyMinute, 0);
    await Prefs.instance.setNotifyTime(8, 35);
    await Prefs.instance.setNotifyHour(11);
    expect(Prefs.instance.notifyHour, 11);
    expect(Prefs.instance.notifyMinute, 35);
    expect(fake.writes, [timeKey, timeKey, timeKey]);
    expect(await fake.persisted(timeKey), 11 * 60 + 35);
  });
}
