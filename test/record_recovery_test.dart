import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/day_key.dart';
import 'package:neowana/core/record_store.dart';
import 'package:neowana/data/day_record.dart';
import 'package:neowana/data/fortune_engine.dart';
import 'package:neowana/data/profile.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'record_test_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late RecordPreferencesFake fake;

  Future<void> load(Map<String, Object> initial) async {
    fake = RecordPreferencesFake(initial)..install();
    await RecordStore.init();
  }

  Future<void> restart() async {
    fake.install();
    await RecordStore.init();
  }

  tearDown(() => SharedPreferences.setMockInitialValues({}));

  for (final broken in [
    {'h': 123},
    {'d': 123},
    {'t': '80'},
    {'t': 101},
    {
      'h': 'future-answer',
      'extension': [1, 2]
    },
    [1, 'unknown'],
    null,
  ]) {
    test('isolates $broken and preserves original through later saves',
        () async {
      final entries = {
        '20260101': {'d': 'first', 't': 80},
        '20260102': broken,
        '20260103': {'h': 'no', 'd': 'last', 't': 60},
      };
      final raw = jsonEncode(entries);
      await load({'records_v1': raw});
      final store = RecordStore.instance;
      expect(store.hadCorruption, isTrue);
      expect(store.recoveryNotice, isTrue);
      expect(
          store.recentDescending().map((r) => r.key), ['20260103', '20260101']);
      expect(store.stats.recordedDays, 2);
      expect(await fake.persisted('records_v1'), raw);
      expect(await fake.persisted('records_recovery_v1'), raw);
      await store.setDiary('20260104', 'new');
      await restart();
      await RecordStore.instance.setHit('20260105', Hit.yes);
      expect(jsonDecode((await fake.persisted('records_v1'))! as String), {
        ...entries,
        '20260104': {'d': 'new'},
        '20260105': {'h': 'yes'},
      });
      expect(await fake.persisted('records_recovery_v1'), raw);
      expect(
          fake.writes.where((k) => k == 'records_recovery_v1'), hasLength(1));
      await expectLater(RecordStore.instance.setDiary('20260102', 'replace'),
          throwsStateError);
    });
  }

  for (final raw in [' {not json\n', '[{"d":"keep"}]', 'null']) {
    test('whole corruption backs up exact raw once: $raw', () async {
      await load({'records_v1': raw});
      expect(RecordStore.instance.recentDescending(), isEmpty);
      expect(await fake.persisted('records_recovery_v1'), raw);
      expect(await fake.persisted('records_v1'), raw);
      await RecordStore.instance.setDiary('20260101', 'new');
      await restart();
      await RecordStore.instance.setHit('20260101', Hit.yes);
      expect(RecordStore.instance.get('20260101')!.diary, 'new');
      expect(await fake.persisted('records_recovery_v1'), raw);
      expect(fake.writes, ['records_recovery_v1', 'records_v1', 'records_v1']);
    });
  }

  test('existing different backup blocks whole-corruption overwrite', () async {
    await load({
      'records_v1': '{new broken',
      'records_recovery_v1': '{original broken',
    });
    expect(RecordStore.instance.hadCorruption, isTrue);
    expect(RecordStore.instance.recoveryNotice, isFalse);
    await expectLater(
        RecordStore.instance.setDiary('20260101', 'new'), throwsStateError);
    expect(fake.writes, isEmpty);
    expect(await fake.persisted('records_v1'), '{new broken');
    expect(await fake.persisted('records_recovery_v1'), '{original broken');
  });

  test('an identical persisted backup is reused without another backup write',
      () async {
    await load({
      'records_v1': '{same broken',
      'records_recovery_v1': '{same broken',
    });
    expect(RecordStore.instance.recoveryNotice, isTrue);
    expect(fake.writes, isEmpty);
    await RecordStore.instance.setDiary('20260101', 'new');
    expect(fake.writes, ['records_v1']);
    expect(await fake.persisted('records_recovery_v1'), '{same broken');
  });

  test('non-string source fails closed without touching it', () async {
    await load({'records_v1': 123});
    expect(RecordStore.instance.hadCorruption, isTrue);
    expect(RecordStore.instance.recoveryNotice, isFalse);
    await expectLater(
        RecordStore.instance.setHit('20260101', Hit.yes), throwsStateError);
    expect(fake.writes, isEmpty);
    expect(await fake.persisted('records_v1'), 123);
  });

  for (final throws in [false, true]) {
    for (final raw in ['{bad', '{"20260101":{"d":123}}']) {
      test('backup ${throws ? 'throw' : 'false'} blocks all writes: $raw',
          () async {
        fake = RecordPreferencesFake({'records_v1': raw})..install();
        fake.beforeWrite = (_, __) {
          if (throws) throw StateError('fake backup failure');
          return false;
        };
        await RecordStore.init();
        final store = RecordStore.instance;
        expect(store.hadCorruption, isTrue);
        expect(store.recoveryNotice, isFalse);
        final sp = await SharedPreferences.getInstance();
        // The plugin cache claims a backup exists, but the fake disk does not.
        expect(sp.getString('records_recovery_v1'), raw);
        expect(await fake.persisted('records_recovery_v1'), isNull);
        await expectLater(store.setDiary('20260102', 'new'), throwsStateError);
        expect(fake.writes, everyElement('records_recovery_v1'));
        expect(await fake.persisted('records_v1'), raw);
        expect(store.get('20260102'), isNull);
        fake.beforeWrite = null;
        await store.setDiary('20260102', 'retry');
        expect(store.recoveryNotice, isTrue);
        expect(await fake.persisted('records_recovery_v1'), raw);
        expect(fake.writes.sublist(fake.writes.length - 2),
            ['records_recovery_v1', 'records_v1']);
      });
    }

    for (final diary in [false, true]) {
      test(
          '${diary ? 'diary' : 'hit'} ${throws ? 'throw' : 'false'} keeps commit',
          () async {
        final raw = jsonEncode({
          '20260101': {'d': 'original', 'h': 'so', 't': 81},
        });
        await load({'records_v1': raw});
        final store = RecordStore.instance;
        final original = store.get('20260101');
        final gate = Completer<bool>();
        fake.beforeWrite = (_, __) => gate.future;
        final write = diary
            ? store.setDiary('20260101', '', total: 50)
            : store.setHit('20260101', Hit.no, total: 50);
        final failed = expectLater(write, throwsStateError);
        await Future<void>.delayed(Duration.zero);
        final sp = await SharedPreferences.getInstance();
        expect(sp.getString('records_v1'), isNot(raw));
        expect(await fake.persisted('records_v1'), raw);
        expect(identical(store.get('20260101'), original), isTrue);
        expect(store.stats.averageTotal, 81);
        if (throws) {
          gate.completeError(StateError('fake write failure'));
        } else {
          gate.complete(false);
        }
        await failed;
        expect(identical(store.get('20260101'), original), isTrue);
        expect(await fake.persisted('records_v1'), raw);
        fake.beforeWrite = null;
        await store.setHit('20260102', Hit.yes);
        expect(store.get('20260101')!.diary, 'original');
        expect(store.get('20260101')!.hit, Hit.so);
        await restart();
        expect(RecordStore.instance.get('20260101')!.diary, 'original');
        expect(RecordStore.instance.get('20260101')!.hit, Hit.so);
      });
    }
  }

  test('reinitialization ignores plugin cache after failed save', () async {
    await load({});
    fake.beforeWrite = (_, __) => false;
    await expectLater(
        RecordStore.instance.setDiary('20260101', 'failed'), throwsStateError);
    await RecordStore.init();
    expect(RecordStore.instance.recentDescending(), isEmpty);
    await restart();
    expect(RecordStore.instance.recentDescending(), isEmpty);
  });

  test('failed deletion retains a diary-only record and its statistics',
      () async {
    final raw = jsonEncode({
      '20260101': {'d': 'keep'}
    });
    await load({'records_v1': raw});
    fake.beforeWrite = (_, __) => false;
    await expectLater(
        RecordStore.instance.setDiary('20260101', ''), throwsStateError);
    expect(RecordStore.instance.get('20260101')!.diary, 'keep');
    expect(RecordStore.instance.stats.diaryDays, 1);
    expect(await fake.persisted('records_v1'), raw);
    fake.beforeWrite = null;
    await RecordStore.instance.setHit('20260101', Hit.yes);
    await restart();
    expect(RecordStore.instance.get('20260101')!.diary, 'keep');
  });

  for (final success in [false, true]) {
    test('serializes concurrent diary/hit after first success=$success',
        () async {
      await load({});
      final store = RecordStore.instance;
      final gate = Completer<bool>();
      fake.beforeWrite = (_, __) => gate.future;
      final diary = store.setDiary('20260101', 'first', total: 80);
      final first = success ? diary : expectLater(diary, throwsStateError);
      final hit = store.setHit('20260101', Hit.yes, total: 60);
      final other = store.setDiary('20260102', 'other');
      await Future<void>.delayed(Duration.zero);
      expect(fake.writes, ['records_v1']);
      expect(store.get('20260101'), isNull);
      fake.beforeWrite = null;
      gate.complete(success);
      await Future.wait([first, hit, other]);
      await restart();
      final record = RecordStore.instance.get('20260101')!;
      expect(record.diary, success ? 'first' : isNull);
      expect(record.hit, Hit.yes);
      expect(record.total, success ? 80 : 60);
      expect(RecordStore.instance.get('20260102')!.diary, 'other');
    });
  }

  test('preserves nested unknown fields on edits and diary deletion', () async {
    final extension = {
      'version': 2,
      'items': [null, 'opaque']
    };
    await load({
      'records_v1': jsonEncode({
        '20260101': {'d': 'old', 'extra': extension},
        'future-format': {'payload': extension},
      }),
    });
    await RecordStore.instance.setDiary('20260101', '');
    await RecordStore.instance.setHit('20260102', Hit.yes);
    expect(jsonDecode((await fake.persisted('records_v1'))! as String), {
      '20260101': {'extra': extension},
      '20260102': {'h': 'yes'},
      'future-format': {'payload': extension},
    });
    await restart();
    await RecordStore.instance.setHit('20260101', Hit.no);
    final stored = jsonDecode((await fake.persisted('records_v1'))! as String);
    expect(stored['20260101'], {'extra': extension, 'h': 'no'});
  });

  test('strict calendar keys, without imposing a profile or future range',
      () async {
    final invalid = [
      '20260230',
      '20260229',
      '20260431',
      '+20260101',
      '020260101',
      '20261301',
      '20260100',
      '00000101',
      'abcd0101'
    ];
    await load({
      'records_v1': jsonEncode({
        for (final key in invalid) key: {'d': 'preserve'},
        '20240229': {'d': 'leap'},
        '99991231': {'d': 'future'},
      }),
    });
    expect(RecordStore.instance.recentDescending().map((r) => r.key),
        ['99991231', '20240229']);
    for (final key in invalid) {
      expect(DayRecord(key: key).date, isNull);
      await expectLater(
          RecordStore.instance.setDiary(key, 'no'), throwsArgumentError);
    }
    await RecordStore.instance.setDiary('20240229', 'edited');
    final stored = jsonDecode((await fake.persisted('records_v1'))! as String);
    for (final key in invalid) {
      expect(stored[key], {'d': 'preserve'});
    }
  });

  test('historical total including null survives changed profile totals',
      () async {
    const engine = FortuneEngine();
    final original = Profile(
        name: 'fixture',
        birth: DateTime(2000, 1, 31),
        gender: Gender.unspecified);
    final edited = Profile(
        name: 'fixture',
        birth: DateTime(2001, 6, 15),
        gender: Gender.unspecified,
        birthHour: 9);
    final date = DateTime(2026, 1, 15);
    final before = engine.generate(original, date).total;
    final after = engine.generate(edited, date).total;
    expect(before, isNot(after));
    await load({});
    for (final total in [before, null]) {
      final key = total == null ? '20260116' : dayKey(date);
      await RecordStore.instance.setDiary(key, 'old', total: total);
      await RecordStore.instance.setDiary(key, 'edited', total: after);
      await RecordStore.instance.setHit(key, Hit.yes, total: after);
      await restart();
      expect(RecordStore.instance.get(key)!.total, total);
      expect(RecordStore.instance.get(key)!.diary, 'edited');
    }
    expect(RecordStore.instance.stats.averageTotal, before);
  });

  test('all 120 healthy records remain accessible by default', () async {
    final keys = List.generate(
        120, (i) => dayKey(DateTime(2020, 1, 1).add(Duration(days: i))));
    await load({
      'records_v1': jsonEncode({
        for (final key in keys) key: {'d': key}
      }),
    });
    expect(RecordStore.instance.hadCorruption, isFalse);
    expect(fake.writes, isEmpty);
    expect(RecordStore.instance.recentDescending().map((r) => r.key),
        keys.reversed);
    expect(RecordStore.instance.recentDescending(limit: 90), hasLength(90));
    expect(RecordStore.instance.recentDescending(limit: 0), isEmpty);
    await RecordStore.instance.setHit(keys.first, Hit.yes);
    await restart();
    expect(RecordStore.instance.recentDescending(), hasLength(120));
    expect(RecordStore.instance.stats.recordedDays, 120);
    expect(await fake.persisted('records_recovery_v1'), isNull);
  });
}
