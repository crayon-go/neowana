import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/prefs.dart';
import 'package:neowana/core/record_store.dart';
import 'package:neowana/data/day_record.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'record_test_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const accountA = 'account/A::%';
  const accountB = 'account/B::%';
  const day = '20260101';
  String records(String? uid) => Prefs.storageKey('records_v1', uid);
  String recovery(String? uid) => Prefs.storageKey('records_recovery_v1', uid);

  tearDown(() => SharedPreferences.setMockInitialValues({}));

  test('A, B and guest restore independently without fallback or migration',
      () async {
    final guestRaw = jsonEncode({
      day: {'d': 'guest', 't': 70}
    });
    final fake = RecordPreferencesFake({records(null): guestRaw})..install();
    await Prefs.init();
    await Prefs.instance.activateAccount(accountA);
    // An omitted UID must not follow Prefs' active account.
    await RecordStore.init();
    expect(RecordStore.instance.get(day)!.diary, 'guest');
    await RecordStore.init(accountUid: accountA);
    expect(RecordStore.instance.recentDescending(), isEmpty);
    expect(await fake.persisted(records(accountA)), isNull);
    await RecordStore.instance.setDiary(day, 'A', total: 80);
    final aRaw = await fake.persisted(records(accountA));
    await RecordStore.init(accountUid: accountB);
    expect(RecordStore.instance.recentDescending(), isEmpty);
    expect(await fake.persisted(records(accountB)), isNull);
    await RecordStore.instance.setHit(day, Hit.no, total: 60);
    final bRaw = await fake.persisted(records(accountB));
    await RecordStore.init(accountUid: null);
    expect(RecordStore.instance.get(day)!.diary, 'guest');
    expect(RecordStore.instance.get(day)!.hit, isNull);
    expect(await fake.persisted(records(null)), guestRaw);
    expect(await fake.persisted(records(accountA)), aRaw);
    expect(await fake.persisted(records(accountB)), bRaw);
    await RecordStore.init(accountUid: accountA);
    expect(RecordStore.instance.get(day)!.diary, 'A');
    expect(RecordStore.instance.get(day)!.total, 80);
    expect(RecordStore.instance.get(day)!.hit, isNull);
    await RecordStore.init(accountUid: accountB);
    expect(RecordStore.instance.get(day)!.diary, isNull);
    expect(RecordStore.instance.get(day)!.hit, Hit.no);
    expect(RecordStore.instance.get(day)!.total, 60);
    expect(fake.writes, [records(accountA), records(accountB)]);
  });

  test('every scope keeps its own exact raw backup without replacing others',
      () async {
    final raws = <String?, String>{
      null: '{guest broken',
      accountA: '{A broken',
      accountB: '{B broken',
    };
    final fake = RecordPreferencesFake({
      for (final entry in raws.entries) records(entry.key): entry.value,
    })
      ..install();
    for (final uid in [accountA, accountB, null]) {
      await RecordStore.init(accountUid: uid);
      expect(RecordStore.instance.recoveryNotice, isTrue);
      expect(await fake.persisted(recovery(uid)), raws[uid]);
      await RecordStore.instance.setDiary(day, uid ?? 'guest');
    }
    for (final uid in raws.keys) {
      await RecordStore.init(accountUid: uid);
      expect(RecordStore.instance.get(day)!.diary, uid ?? 'guest');
      expect(await fake.persisted(recovery(uid)), raws[uid]);
      expect(fake.writes.where((key) => key == recovery(uid)), hasLength(1));
    }
  });

  test('A pending and queued writes complete after B init only in A', () async {
    final fake = RecordPreferencesFake({})..install();
    await RecordStore.init(accountUid: accountA);
    final a = RecordStore.instance;
    final started = Completer<void>();
    final gate = Completer<bool>();
    fake.beforeWrite = (key, _) {
      if (key == records(accountA) && !started.isCompleted) {
        started.complete();
        return gate.future;
      }
      return true;
    };
    final diary = a.setDiary(day, 'pending A', total: 80);
    final hit = a.setHit(day, Hit.yes, total: 50);
    await started.future;
    await RecordStore.init(accountUid: accountB);
    final b = RecordStore.instance;
    expect(b.recentDescending(), isEmpty);
    await b.setDiary(day, 'B', total: 60);
    final bRaw = await fake.persisted(records(accountB));
    gate.complete(true);
    await Future.wait([diary, hit]);
    expect(identical(RecordStore.instance, b), isTrue);
    expect(b.get(day)!.diary, 'B');
    expect(b.get(day)!.hit, isNull);
    expect(await fake.persisted(records(accountB)), bRaw);
    expect(await fake.persisted(records(null)), isNull);
    expect(
        fake.writes, [records(accountA), records(accountB), records(accountA)]);
    await RecordStore.init(accountUid: accountA);
    expect(RecordStore.instance.get(day)!.diary, 'pending A');
    expect(RecordStore.instance.get(day)!.hit, Hit.yes);
    expect(RecordStore.instance.get(day)!.total, 80);
    await RecordStore.init();
    expect(RecordStore.instance.recentDescending(), isEmpty);
    expect(await fake.persisted(records(accountA)), isNotNull);
    expect(await fake.persisted(records(accountB)), bRaw);
  });

  test('old A backup retry after switching to B cannot use B backup', () async {
    final fake = RecordPreferencesFake({
      records(accountA): '{A broken',
      records(accountB): '{B broken',
    })
      ..install();
    fake.beforeWrite = (key, _) => key != recovery(accountA);
    await RecordStore.init(accountUid: accountA);
    final a = RecordStore.instance;
    expect(a.recoveryNotice, isFalse);
    await RecordStore.init(accountUid: accountB);
    final b = RecordStore.instance;
    expect(b.recoveryNotice, isTrue);
    await expectLater(a.setDiary(day, 'A'), throwsStateError);
    expect(await fake.persisted(records(accountA)), '{A broken');
    expect(await fake.persisted(records(accountB)), '{B broken');
    fake.beforeWrite = null;
    await a.setDiary(day, 'A');
    expect(await fake.persisted(recovery(accountA)), '{A broken');
    expect(await fake.persisted(recovery(accountB)), '{B broken');
    expect(await fake.persisted(records(accountB)), '{B broken');
    expect(b.recentDescending(), isEmpty);
    expect(identical(RecordStore.instance, b), isTrue);
  });

  test('A to B to A shares the pending queue and preserves both new days',
      () async {
    final fake = RecordPreferencesFake({})..install();
    await RecordStore.init(accountUid: accountA);
    final a = RecordStore.instance;
    final started = Completer<void>();
    final gate = Completer<bool>();
    fake.beforeWrite = (key, _) {
      if (key == records(accountA) && !started.isCompleted) {
        started.complete();
        return gate.future;
      }
      return true;
    };
    final first = a.setDiary(day, 'first A');
    await started.future;
    await RecordStore.init(accountUid: accountB);
    await RecordStore.init(accountUid: accountA);
    final returned = RecordStore.instance;
    final second = returned.setDiary('20260102', 'second A');
    await Future<void>.delayed(Duration.zero);
    expect(fake.writes, [records(accountA)]);
    expect(identical(returned, a), isTrue);
    expect(returned.recentDescending(), isEmpty);
    gate.complete(true);
    await Future.wait([first, second]);
    final expected = {
      day: {'d': 'first A'},
      '20260102': {'d': 'second A'},
    };
    expect(jsonDecode((await fake.persisted(records(accountA)))! as String),
        expected);
    expect(returned.recentDescending(), hasLength(2));
    expect(await fake.persisted(records(accountB)), isNull);
    fake.install();
    await RecordStore.init(accountUid: accountA);
    expect(identical(RecordStore.instance, a), isFalse);
    expect(RecordStore.instance.get(day)!.diary, 'first A');
    expect(RecordStore.instance.get('20260102')!.diary, 'second A');
  });

  for (final throws in [false, true]) {
    test('failed A write stays uncommitted across B to A, throw=$throws',
        () async {
      final raw = jsonEncode({
        day: {'d': 'confirmed', 't': 80}
      });
      final fake = RecordPreferencesFake({records(accountA): raw})
        ..cacheBeforeCommit = true
        ..install();
      await RecordStore.init(accountUid: accountA);
      final a = RecordStore.instance;
      final confirmed = a.get(day);
      fake.beforeWrite = (_, __) {
        if (throws) throw StateError('native commit failed');
        return false;
      };
      await expectLater(a.setDiary(day, 'failed'), throwsStateError);
      final sp = await SharedPreferences.getInstance();
      await sp.reload();
      expect(jsonDecode(sp.getString(records(accountA))!)[day]['d'], 'failed');
      expect(await fake.persisted(records(accountA)), raw);
      final reads = fake.reads;
      await RecordStore.init(accountUid: accountB);
      await RecordStore.init(accountUid: accountA);
      expect(identical(RecordStore.instance, a), isTrue);
      expect(identical(RecordStore.instance.get(day), confirmed), isTrue);
      expect(fake.reads, reads);
      fake.beforeWrite = null;
      await RecordStore.instance.setHit('20260102', Hit.yes);
      expect(jsonDecode((await fake.persisted(records(accountA)))! as String), {
        day: {'d': 'confirmed', 't': 80},
        '20260102': {'h': 'yes'},
      });
      fake.install();
      await RecordStore.init(accountUid: accountA);
      expect(identical(RecordStore.instance, a), isFalse);
      expect(RecordStore.instance.get(day)!.diary, 'confirmed');
    });

    test('failed A backup remains unconfirmed across B to A, throw=$throws',
        () async {
      const raw = '{A broken';
      final fake = RecordPreferencesFake({records(accountA): raw})
        ..cacheBeforeCommit = true
        ..install();
      fake.beforeWrite = (_, __) {
        if (throws) throw StateError('native backup commit failed');
        return false;
      };
      await RecordStore.init(accountUid: accountA);
      final a = RecordStore.instance;
      expect(a.recoveryNotice, isFalse);
      final sp = await SharedPreferences.getInstance();
      await sp.reload();
      expect(sp.getString(recovery(accountA)), raw);
      expect(await fake.persisted(recovery(accountA)), isNull);
      final reads = fake.reads;
      await RecordStore.init(accountUid: accountB);
      await RecordStore.init(accountUid: accountA);
      expect(identical(RecordStore.instance, a), isTrue);
      expect(a.recoveryNotice, isFalse);
      expect(fake.reads, reads);
      expect(fake.writes, [recovery(accountA)]);
      await expectLater(
          RecordStore.instance.setDiary(day, 'new'), throwsStateError);
      expect(fake.writes, [recovery(accountA), recovery(accountA)]);
      expect(await fake.persisted(records(accountA)), raw);
      expect(a.recentDescending(), isEmpty);
      expect(a.recoveryNotice, isFalse);
      fake.beforeWrite = null;
      await RecordStore.instance.setDiary(day, 'retry');
      expect(a.recoveryNotice, isTrue);
      expect(await fake.persisted(recovery(accountA)), raw);
      expect(fake.writes, [
        recovery(accountA),
        recovery(accountA),
        recovery(accountA),
        records(accountA),
      ]);
      await RecordStore.init(accountUid: accountB);
      await RecordStore.init(accountUid: accountA);
      expect(identical(RecordStore.instance, a), isTrue);
      expect(a.recoveryNotice, isTrue);
      expect(a.get(day)!.diary, 'retry');
    });
  }

  test('concurrent initialization shares one load and one recovery attempt',
      () async {
    final fake = RecordPreferencesFake({records(accountA): '{broken'})
      ..install();
    final started = Completer<void>();
    final gate = Completer<bool>();
    fake.beforeWrite = (_, __) {
      if (!started.isCompleted) started.complete();
      return gate.future;
    };
    final first = RecordStore.init(accountUid: accountA);
    await started.future;
    final second = RecordStore.init(accountUid: accountA);
    await Future<void>.delayed(Duration.zero);
    expect(fake.writes, [recovery(accountA)]);
    gate.complete(true);
    await first;
    final a = RecordStore.instance;
    await second;
    expect(identical(RecordStore.instance, a), isTrue);
    expect(a.recoveryNotice, isTrue);
    expect(await fake.persisted(recovery(accountA)), '{broken');
  });

  test('new preferences identity resets all scopes and reads new fixtures',
      () async {
    final scopes = [accountA, accountB, null];
    RecordPreferencesFake({
      for (final uid in scopes)
        records(uid): jsonEncode({
          day: {'d': 'before-$uid'}
        }),
    }).install();
    final previous = <String?, RecordStore>{};
    for (final uid in scopes) {
      await RecordStore.init(accountUid: uid);
      previous[uid] = RecordStore.instance;
    }
    final fake = RecordPreferencesFake({
      for (final uid in scopes)
        records(uid): jsonEncode({
          day: {'d': 'after-$uid'}
        }),
    })
      ..install();
    for (final uid in scopes) {
      await RecordStore.init(accountUid: uid);
      expect(identical(RecordStore.instance, previous[uid]), isFalse);
      expect(RecordStore.instance.get(day)!.diary, 'after-$uid');
    }
    expect(fake.writes, isEmpty);
  });
}
