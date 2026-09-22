import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/prefs.dart';
import 'package:neowana/data/birth_date.dart';
import 'package:neowana/data/profile.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'record_test_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late RecordPreferencesFake fake;
  late Prefs prefs;

  Profile person(String name,
          {BirthDate birth = const BirthDate(2000, 1, 1),
          bool lunar = false,
          bool leap = false,
          int? hour}) =>
      Profile.fromBirthDate(
        name: name,
        birth: birth,
        gender: Gender.unspecified,
        lunar: lunar,
        leapMonth: leap,
        birthHour: hour,
      );

  Future<void> load([Map<String, Object> initial = const {}]) async {
    fake = RecordPreferencesFake(initial)..install();
    await Prefs.init();
    prefs = Prefs.instance;
  }

  tearDown(() => SharedPreferences.setMockInitialValues({}));

  test('key contract encodes uid and never restores a previous selector',
      () async {
    await load({'active_uid': 'previous'});
    expect(prefs.activeUid, isNull);
    expect(prefs.scopedKey('records_v1'), 'records_v1');
    expect(Prefs.storageKey('profile', null), 'profile');
    const uid = 'a/b::c %';
    await prefs.activateAccount(uid);
    expect(prefs.activeUid, uid);
    expect(prefs.scopedKey('records_v1'), 'records_v1::a%2Fb%3A%3Ac%20%25');
    expect(prefs.scopedKey('profile', uid: 'other'), 'profile::other');
    expect(Prefs.storageKey('profile', ''), 'profile::');
    expect(fake.writes, isEmpty);
    await Prefs.init();
    expect(Prefs.instance.activeUid, isNull);
  });

  test('all personal preferences isolate guest, A and B; notifications global',
      () async {
    final raw = jsonEncode(person('guest').toJson());
    await load({'profile': raw, 'records_v1': '{guest records}'});
    final day = DateTime(2026, 1, 2);
    await prefs.rememberPartner(person('guestFriend'));
    await prefs.markPartnersImported();
    await prefs.unlock(Prefs.featureTarot, day);
    await prefs.markTarotDrawn(day);
    await prefs.touchStreak(day.subtract(const Duration(days: 1)));
    await prefs.touchStreak(day);
    await prefs.setNotifyEnabled(false);
    await prefs.setNotifyHour(11);

    for (final uid in ['A', 'B']) {
      await prefs.activateAccount(uid);
      expect(prefs.profile, isNull);
      expect(prefs.hasProfileData, isFalse);
      expect(prefs.profileError, isNull);
      expect(prefs.profileNeedsSync, isFalse);
      expect(prefs.profileRevision, isNull);
      expect(prefs.partners, isEmpty);
      expect(prefs.partnersImported, isFalse);
      expect(prefs.isUnlocked(Prefs.featureTarot, day), isFalse);
      expect(prefs.canDrawTarot(day), isTrue);
      expect(prefs.streak, 0);
      expect(prefs.lastOpenKey, isNull);
      expect(prefs.notifyEnabled, isFalse);
      expect(prefs.notifyHour, 11);
      await prefs.saveProfile(person(uid), revision: uid == 'A' ? 7 : 8);
      await prefs.rememberPartner(person('${uid}Friend'));
      await prefs.touchStreak(day);
      if (uid == 'A') {
        await prefs.markPartnersImported();
        await prefs.unlock(Prefs.featureTarot, day);
        await prefs.markTarotDrawn(day);
      }
    }
    await prefs.activateAccount('A');
    expect(prefs.profile!.name, 'A');
    expect(prefs.profileRevision, 7);
    expect(prefs.partners.single.name, 'AFriend');
    expect(prefs.partnersImported, isTrue);
    expect(prefs.isUnlocked(Prefs.featureTarot, day), isTrue);
    expect(prefs.canDrawTarot(day), isFalse);
    expect(prefs.streak, 1);
    expect(prefs.lastOpenKey, '20260102');
    await prefs.activateAccount(null);
    expect(prefs.profile!.name, 'guest');
    expect(prefs.partners.single.name, 'guestFriend');
    expect(prefs.partnersImported, isTrue);
    expect(prefs.isUnlocked(Prefs.featureTarot, day), isTrue);
    expect(prefs.canDrawTarot(day), isFalse);
    expect(prefs.streak, 2);
    expect(await fake.persisted('profile'), raw);
    expect(await fake.persisted('records_v1'), '{guest records}');
    expect(await fake.persisted('notify_hour::A'), isNull);
  });

  test('legacy unlock migration stays guest-only', () async {
    await load({
      'unlocked_dates': <String>['20260102']
    });
    final date = DateTime(2026, 1, 2);
    expect(prefs.isUnlocked(Prefs.featureDetail, date), isTrue);
    expect(prefs.isUnlocked(Prefs.featureTarot, date), isFalse);
    await prefs.activateAccount('A');
    expect(prefs.isUnlocked(Prefs.featureDetail, date), isFalse);
    expect(await fake.persisted('unlock_detail'), ['20260102']);
    expect(await fake.persisted('unlock_detail::A'), isNull);
    expect(await fake.persisted('unlocked_dates'), isNull);
  });

  test('legacy root profile is readable without writing or calendar gating',
      () async {
    final p = person('draft', birth: const BirthDate(2000, 2, 30));
    final raw = jsonEncode(p.toJson());
    await load({'profile': raw});
    expect(prefs.profile!.birth, p.birth);
    expect(prefs.profileError, p.validationError);
    expect(prefs.hasProfileData, isTrue);
    expect(prefs.profileRevision, isNull);
    expect(prefs.profileNeedsSync, isTrue);
    expect(fake.writes, isEmpty);
    expect(await fake.persisted('profile'), raw);
    await prefs.saveProfile(person('fixed'));
    expect(await fake.persisted('profile_recovery_v1'), raw);
  });

  test('profile and sync metadata commit in one envelope and survive init',
      () async {
    await load();
    await prefs.activateAccount('A');
    final p = person('local');
    await prefs.saveProfile(p, needsSync: false, revision: 3);
    expect(fake.writes, ['profile::A']);
    expect(jsonDecode((await fake.persisted('profile::A'))! as String), {
      'profile': p.toJson(),
      'revision': 3,
      'needsSync': false,
    });
    await Prefs.init();
    prefs = Prefs.instance;
    expect(prefs.profile, isNull);
    await prefs.activateAccount('A');
    expect(prefs.profile!.toJson(), p.toJson());
    expect(prefs.profileRevision, 3);
    expect(prefs.profileNeedsSync, isFalse);
    await prefs.saveProfile(person('edit'), revision: 3);
    expect(prefs.profileRevision, 3);
    expect(prefs.profileNeedsSync, isTrue);
  });

  for (final raw in <Object>[
    ' {not json\n',
    'null',
    '[]',
    '{}',
    '{"profile":null,"revision":2,"needsSync":false}',
    '{"profile":{},"revision":"2","needsSync":false}',
    123,
    <String>['unexpected'],
  ]) {
    test('malformed profile remains untouched and yields friendly error: $raw',
        () async {
      await load({'profile': raw});
      expect(prefs.hasProfileData, isTrue);
      expect(prefs.profile, isNull);
      expect(prefs.profileError, isNotEmpty);
      expect(prefs.profileNeedsSync, isFalse);
      expect(prefs.profileRevision, isNull);
      expect(fake.writes, isEmpty);
      if (raw is String) {
        await prefs.saveProfile(person('repair'));
        expect(await fake.persisted('profile_recovery_v1'), raw);
        expect(fake.writes, ['profile_recovery_v1', 'profile']);
        await prefs.saveProfile(person('next'));
        expect(await fake.persisted('profile_recovery_v1'), raw);
      } else {
        await expectLater(
            prefs.saveProfile(person('repair')), throwsStateError);
        expect(fake.writes, isEmpty);
        expect(await fake.persisted('profile'), raw);
      }
    });
  }

  test('recovery is scoped and keeps the first exact snapshot', () async {
    await load({
      'profile': '{guest',
      'profile::A': '{account',
      'profile_recovery_v1::A': 'first backup',
    });
    await prefs.activateAccount('A');
    await prefs.saveProfile(person('A'));
    expect(await fake.persisted('profile_recovery_v1::A'), 'first backup');
    expect(await fake.persisted('profile'), '{guest');
    expect(await fake.persisted('profile_recovery_v1'), isNull);
    await prefs.activateAccount(null);
    await prefs.saveProfile(person('guest'));
    expect(await fake.persisted('profile_recovery_v1'), '{guest');
  });

  test('save validates dates, times and Unicode code-point name length',
      () async {
    await load();
    final valid = person(List.filled(12, '\u{1F600}').join());
    await prefs.saveProfile(valid);
    final writes = fake.writes.length;
    final notices = prefs.profileChanges.value;
    for (final p in [
      person('invalid', birth: const BirthDate(2000, 2, 30)),
      person('invalid', birth: const BirthDate(2000, 1, 31), lunar: true),
      person('invalid', birth: const BirthDate(9999, 1, 1)),
      person('invalid', hour: 24),
      person('invalid', leap: true),
      person(List.filled(13, '\u{1F600}').join()),
    ]) {
      await expectLater(prefs.saveProfile(p), throwsFormatException);
      expect(prefs.profile!.name, valid.name);
    }
    expect(fake.writes, hasLength(writes));
    expect(prefs.profileChanges.value, notices);
  });

  test('server invalid draft is editable and preserves the old cached profile',
      () async {
    await load();
    await prefs.activateAccount('A');
    await prefs.saveProfile(person('old'), revision: 1);
    final old = await fake.persisted('profile::A');
    final draft = person('server', birth: const BirthDate(2023, 2, 30));
    await prefs.restoreProfile(draft, revision: 2);
    expect(prefs.profile!.birth, draft.birth);
    expect(prefs.profileError, draft.validationError);
    expect(prefs.profileNeedsSync, isFalse);
    expect(prefs.profileRevision, 2);
    expect(await fake.persisted('profile_recovery_v1::A'), old);
    await prefs.saveProfile(person('fixed'), revision: 2);
    expect(prefs.profileError, isNull);
    expect(prefs.profileNeedsSync, isTrue);
    expect(await fake.persisted('profile_recovery_v1::A'), old);
    await prefs.activateAccount('B');
    await prefs.cacheServerProfile(draft);
    expect(prefs.profile!.birth, draft.birth);
    expect(prefs.profileNeedsSync, isFalse);
    expect(prefs.profileRevision, isNull);
    expect(await fake.persisted('profile_recovery_v1::B'), isNull);
  });

  test('raw server envelopes retain bad fields, JSON extensions and metadata',
      () async {
    for (final fields in <Map<String, dynamic>>[
      {},
      {'name': null},
      {'name': 123},
      {'birth': 'not-a-date'},
      {'birth': '2000-01-01\n'},
      {'lunar': 'false'},
    ]) {
      await load();
      final data = <String, dynamic>{
        ...person('server').toJson(),
        ...fields,
        'unknown': {
          'nested': [null, true, 3, 1.5, 'value', <String, dynamic>{}],
        },
      };
      await prefs.cacheServerProfileData(data, revision: 12);
      expect(prefs.hasProfileData, isTrue);
      expect(prefs.profileNeedsSync, isFalse);
      expect(prefs.profileRevision, 12);
      expect(prefs.profileError, fields.isEmpty ? isNull : isNotEmpty);
      expect(jsonDecode((await fake.persisted('profile'))! as String), {
        'profile': data,
        'needsSync': false,
        'revision': 12,
      });
      expect(fake.writes, ['profile']);
      await Prefs.init();
      prefs = Prefs.instance;
      expect(prefs.profileRevision, 12);
      expect(prefs.profileError, fields.isEmpty ? isNull : isNotEmpty);
      final original = await fake.persisted('profile');
      await prefs.saveProfile(person('fixed'), revision: 12);
      expect(prefs.profileError, isNull);
      expect(prefs.profileNeedsSync, isTrue);
      if (fields.isNotEmpty) {
        expect(await fake.persisted('profile_recovery_v1'), original);
      }
    }
    await load();
    await prefs.cacheServerProfileData({});
    expect(prefs.hasProfileData, isTrue);
    expect(prefs.profile, isNull);
    expect(prefs.profileError, isNotEmpty);
  });

  test(
      'both raw APIs reject non-JSON values without invoking toJson or writing',
      () async {
    final cycle = <Object?>[];
    cycle.add(cycle);
    for (final unsupported in <Object>[
      Object(),
      person('hasToJson'),
      DateTime(2000),
      BigInt.one,
      double.nan,
      double.infinity,
      {1: 'non-string key'},
      {1, 2},
      cycle,
    ]) {
      await load();
      await prefs.saveProfile(person('local'), revision: 3);
      final original = await fake.persisted('profile');
      final data = <String, dynamic>{
        ...person('remote').toJson(),
        'unknown': [
          null,
          {'value': unsupported}
        ],
      };
      await expectLater(
          prefs.cacheServerProfileData(data), throwsFormatException);
      await expectLater(
          prefs.preserveProfileSource(data), throwsFormatException);
      expect(fake.writes, ['profile']);
      expect(await fake.persisted('profile'), original);
      expect(prefs.profile!.name, 'local');
      expect(prefs.profileRevision, 3);
      expect(prefs.profileNeedsSync, isTrue);
      expect(prefs.profileChanges.value, 1);
    }
  });

  test('preserving remote source leaves local draft and all metadata intact',
      () async {
    await load();
    await prefs.activateAccount('A');
    await prefs.saveProfile(person('local'), revision: 2);
    final original = await fake.persisted('profile::A');
    final changes = prefs.profileChanges.value;
    final remote = <String, dynamic>{
      'birth': null,
      'unknown': {
        'a': [null]
      }
    };
    await prefs.preserveProfileSource(remote, revision: 3);
    expect(await fake.persisted('profile::A'), original);
    expect(prefs.profile!.name, 'local');
    expect(prefs.profileRevision, 2);
    expect(prefs.profileNeedsSync, isTrue);
    expect(prefs.profileChanges.value, changes);
    final backup = await fake.persisted('profile_recovery_v1::A');
    expect(jsonDecode(backup! as String), {
      'profile': remote,
      'revision': 3,
      'needsSync': false,
    });
    await prefs.saveProfile(person('edited'), revision: 3);
    await Prefs.init();
    expect(await fake.persisted('profile_recovery_v1::A'), backup);
  });

  test(
      'cache APIs back up different dirty drafts, but not matching or clean ones',
      () async {
    for (final rawApi in [false, true]) {
      await load();
      await prefs.saveProfile(person('local'), revision: 1);
      final original = await fake.persisted('profile');
      final remote = person('remote');
      if (rawApi) {
        await prefs.cacheServerProfileData(remote.toJson(), revision: 2);
      } else {
        await prefs.cacheServerProfile(remote, revision: 2);
      }
      expect(await fake.persisted('profile_recovery_v1'), original);
      expect(prefs.profile!.name, 'remote');
      expect(prefs.profileNeedsSync, isFalse);
      await prefs.cacheServerProfile(person('newRemote'), revision: 3);
      expect(await fake.persisted('profile_conflicts_v1'), isNull);
      expect(await fake.persisted('profile_recovery_v1'), original);
    }

    final p = person('same');
    await load({
      'profile': jsonEncode({
        ...p.toJson(),
        'birth': '2000-01-01T00:00:00.000',
      }),
    });
    await prefs.cacheServerProfileData(
        Map.fromEntries(p.toJson().entries.toList().reversed),
        revision: 5);
    expect(fake.writes, ['profile']);
    expect(prefs.profileNeedsSync, isFalse);
    expect(prefs.profileRevision, 5);
    await prefs.saveProfile(p, revision: 5);
    await prefs.cacheServerProfile(p, revision: 6);
    expect(await fake.persisted('profile_recovery_v1'), isNull);
  });

  test('first damaged raw and later versions survive in append-only backups',
      () async {
    const damaged = ' {legacy broken\n';
    await load({'profile': damaged});
    await prefs.saveProfile(person('local'), revision: 1);
    final local = await fake.persisted('profile');
    final remote = <String, dynamic>{'birth': false, 'future': null};
    await prefs.preserveProfileSource(remote, revision: 2);
    final backups =
        await fake.persisted('profile_conflicts_v1') as List<String>;
    expect(backups, hasLength(1));
    expect(jsonDecode(backups.single)['profile'], remote);
    await prefs.cacheServerProfileData(remote, revision: 2);
    expect(await fake.persisted('profile_conflicts_v1'), [...backups, local]);
    await prefs.saveProfile(person('fixed'), revision: 2);
    // The raw invalid server envelope was already preserved before replacement.
    expect(await fake.persisted('profile_conflicts_v1'), [...backups, local]);
    expect(await fake.persisted('profile_recovery_v1'), damaged);
  });

  test(
      'full backups reject new versions without dropping old ones; duplicates pass',
      () async {
    await load();
    await prefs.saveProfile(person('local'), revision: 1);
    final original = await fake.persisted('profile');
    for (var i = 0; i < 11; i++) {
      await prefs.preserveProfileSource({'version': i}, revision: i);
    }
    final first = await fake.persisted('profile_recovery_v1');
    final conflicts = await fake.persisted('profile_conflicts_v1');
    expect(conflicts, hasLength(10));
    final writes = fake.writes.length;
    await prefs.preserveProfileSource({'version': 0}, revision: 0);
    await prefs.preserveProfileSource({'version': 10}, revision: 10);
    final full = throwsA(isA<StateError>()
        .having((e) => e.message, 'message', contains('프로필 원본보관공간을 확인')));
    await expectLater(prefs.preserveProfileSource({'new': null}), full);
    await expectLater(prefs.cacheServerProfile(person('remote')), full);
    await expectLater(prefs.cacheServerProfileData({'bad': true}), full);
    expect(fake.writes, hasLength(writes));
    expect(await fake.persisted('profile_recovery_v1'), first);
    expect(await fake.persisted('profile_conflicts_v1'), conflicts);
    expect(await fake.persisted('profile'), original);
    expect(prefs.profile!.name, 'local');
    expect(prefs.profileRevision, 1);
    expect(prefs.profileNeedsSync, isTrue);
    expect(prefs.profileChanges.value, 1);
    // Merely acknowledging the same profile needs no backup capacity.
    await prefs.cacheServerProfile(person('local'), revision: 2);
    expect(prefs.profileNeedsSync, isFalse);
  });

  for (final throws in [false, true]) {
    for (final backupKey in ['profile_recovery_v1', 'profile_conflicts_v1']) {
      test('raw cache backup $backupKey failure ($throws) is fail-closed',
          () async {
        await load(backupKey == 'profile_conflicts_v1'
            ? {
                'profile_recovery_v1': 'first',
                'profile_conflicts_v1': ['prior']
              }
            : {});
        await prefs.saveProfile(person('local'), revision: 1);
        final original = await fake.persisted('profile');
        final prior = await fake.persisted(backupKey);
        fake.beforeWrite = (_, __) {
          if (throws) throw StateError('mock backup failure');
          return false;
        };
        await expectLater(
            prefs.cacheServerProfileData({'birth': null}, revision: 2),
            throwsStateError);
        await expectLater(
            prefs.preserveProfileSource({'birth': null}, revision: 2),
            throwsStateError);
        expect(await fake.persisted(backupKey), prior);
        expect(await fake.persisted('profile'), original);
        expect(prefs.profile!.name, 'local');
        expect(prefs.profileRevision, 1);
        expect(prefs.profileNeedsSync, isTrue);
        expect(prefs.profileChanges.value, 1);
        fake.beforeWrite = null;
        await prefs.cacheServerProfileData({'birth': null}, revision: 2);
        expect(prefs.profile, isNull);
        expect(prefs.profileRevision, 2);
        expect(prefs.profileNeedsSync, isFalse);
        expect(
            await fake.persisted(backupKey),
            backupKey == 'profile_recovery_v1'
                ? original
                : ['prior', original]);
      });
    }

    test(
        'raw profile commit failure ($throws) keeps backup but not new metadata',
        () async {
      await load();
      await prefs.saveProfile(person('local'), revision: 1);
      final original = await fake.persisted('profile');
      fake.beforeWrite = (key, _) {
        if (key != 'profile') return true;
        if (throws) throw StateError('mock profile failure');
        return false;
      };
      await expectLater(
          prefs.cacheServerProfileData({'name': null}, revision: 2),
          throwsStateError);
      expect(await fake.persisted('profile_recovery_v1'), original);
      expect(await fake.persisted('profile'), original);
      expect(prefs.profile!.name, 'local');
      expect(prefs.profileRevision, 1);
      expect(prefs.profileNeedsSync, isTrue);
      expect(prefs.profileChanges.value, 1);
      fake.beforeWrite = null;
      await prefs.cacheServerProfileData({'name': null}, revision: 2);
      expect(await fake.persisted('profile_conflicts_v1'), isNull);
      expect(prefs.profileRevision, 2);
      expect(prefs.profileNeedsSync, isFalse);
      expect(prefs.profileError, isNotEmpty);
    });
  }

  test('raw APIs snapshot UID and nested data before queued writes', () async {
    await load();
    await prefs.activateAccount('A');
    final gate = Completer<bool>();
    fake.beforeWrite = (_, __) => gate.future;
    final nested = <String, dynamic>{
      'value': [null, 1]
    };
    final data = <String, dynamic>{'unknown': nested};
    final preserve = prefs.preserveProfileSource(data, revision: 5);
    final cache = prefs.cacheServerProfileData(data, revision: 5);
    nested['value'] = Object();
    data['unknown'] = false;
    await prefs.activateAccount('B');
    final changes = prefs.profileChanges.value;
    await Future<void>.delayed(Duration.zero);
    fake.beforeWrite = null;
    gate.complete(true);
    await Future.wait([preserve, cache]);
    expect(prefs.hasProfileData, isFalse);
    expect(prefs.profileChanges.value, changes);
    expect(fake.writes, ['profile_recovery_v1::A', 'profile::A']);
    expect(await fake.persisted('profile::A'),
        await fake.persisted('profile_recovery_v1::A'));
    final envelope =
        jsonDecode((await fake.persisted('profile::A'))! as String);
    expect(envelope['profile'], {
      'unknown': {
        'value': [null, 1]
      }
    });
    await prefs.activateAccount('A');
    expect(prefs.hasProfileData, isTrue);
    expect(prefs.profileRevision, 5);
    expect(prefs.profileError, isNotEmpty);
  });

  for (final throws in [false, true]) {
    test('failed profile write ($throws) retains committed data and metadata',
        () async {
      await load();
      await prefs.activateAccount('A');
      await prefs.cacheServerProfile(person('committed'), revision: 1);
      final raw = await fake.persisted('profile::A');
      final notices = prefs.profileChanges.value;
      final gate = Completer<bool>();
      fake.beforeWrite = (_, __) => gate.future;
      final save = prefs.saveProfile(person('failed'), revision: 2);
      final failed = expectLater(save, throwsStateError);
      await Future<void>.delayed(Duration.zero);
      final sp = await SharedPreferences.getInstance();
      expect(sp.getString('profile::A'), isNot(raw));
      expect(prefs.profile!.name, 'committed');
      expect(prefs.profileRevision, 1);
      expect(prefs.profileNeedsSync, isFalse);
      if (throws) {
        gate.completeError(StateError('mock disk failure'));
      } else {
        gate.complete(false);
      }
      await failed;
      expect(prefs.profileChanges.value, notices);
      await prefs.activateAccount('B');
      await prefs.activateAccount('A');
      expect(prefs.profile!.name, 'committed');
      expect(await fake.persisted('profile::A'), raw);
      await Prefs.init();
      prefs = Prefs.instance;
      await prefs.activateAccount('A');
      expect(prefs.profile!.name, 'committed');
      fake.beforeWrite = null;
      await prefs.saveProfile(person('retry'), revision: 1);
      expect(prefs.profile!.name, 'retry');
    });

    test(
        'backup failure ($throws) blocks commit and retries despite eager cache',
        () async {
      const raw = ' {malformed\n';
      await load({'profile': raw});
      fake.beforeWrite = (_, __) {
        if (throws) throw StateError('mock backup failure');
        return false;
      };
      await expectLater(prefs.saveProfile(person('new')), throwsStateError);
      expect(fake.writes, ['profile_recovery_v1']);
      expect(prefs.profileChanges.value, 0);
      expect(prefs.profile, isNull);
      expect(await fake.persisted('profile'), raw);
      expect(await fake.persisted('profile_recovery_v1'), isNull);
      expect(
          (await SharedPreferences.getInstance())
              .getString('profile_recovery_v1'),
          raw);
      fake.beforeWrite = null;
      await prefs.saveProfile(person('retry'));
      expect(fake.writes,
          ['profile_recovery_v1', 'profile_recovery_v1', 'profile']);
      expect(await fake.persisted('profile_recovery_v1'), raw);
      expect(prefs.profileChanges.value, 1);
    });
  }

  test('queued writes keep their invocation scope across account switches',
      () async {
    await load();
    await prefs.activateAccount('A');
    final gate = Completer<bool>();
    fake.beforeWrite = (_, __) => gate.future;
    final first = prefs.saveProfile(person('first'), revision: 1);
    final second = prefs.saveProfile(person('second'), revision: 2);
    final partner = prefs.rememberPartner(person('friend'));
    final imported = prefs.markPartnersImported();
    final unlock = prefs.unlock(Prefs.featureDetail, DateTime(2026, 1, 2));
    final tarot = prefs.markTarotDrawn(DateTime(2026, 1, 2));
    final streak = prefs.touchStreak(DateTime(2026, 1, 2));
    await Future<void>.delayed(Duration.zero);
    expect(fake.writes, ['profile::A']);
    await prefs.activateAccount('B');
    final notices = prefs.profileChanges.value;
    fake.beforeWrite = null;
    gate.complete(true);
    await Future.wait([first, second, partner, imported, unlock, tarot]);
    expect(await streak, 1);
    expect(prefs.profileChanges.value, notices);
    expect(prefs.profile, isNull);
    expect(prefs.partners, isEmpty);
    expect(prefs.partnersImported, isFalse);
    expect(prefs.streak, 0);
    expect(fake.writes, everyElement(endsWith('::A')));
    await prefs.activateAccount('A');
    expect(prefs.profile!.name, 'second');
    expect(prefs.profileRevision, 2);
    expect(prefs.partners.single.name, 'friend');
    expect(prefs.partnersImported, isTrue);
    expect(prefs.streak, 1);
    expect(prefs.lastOpenKey, '20260102');
    expect(prefs.isUnlocked(Prefs.featureDetail, DateTime(2026, 1, 2)), isTrue);
    expect(prefs.canDrawTarot(DateTime(2026, 1, 2)), isFalse);
  });

  test('a rejected queued save does not poison later saves', () async {
    await load();
    final gate = Completer<bool>();
    fake.beforeWrite = (_, __) => gate.future;
    final failed = expectLater(
        prefs.saveProfile(person('failed'), revision: 1), throwsStateError);
    final next = prefs.saveProfile(person('next'), revision: 2);
    await Future<void>.delayed(Duration.zero);
    fake.beforeWrite = null;
    gate.complete(false);
    await failed;
    await next;
    expect(prefs.profile!.name, 'next');
    expect(prefs.profileRevision, 2);
    expect(prefs.profileChanges.value, 1);
  });

  test('only profile commits and actual scope changes notify', () async {
    await load();
    var notifications = 0;
    prefs.profileChanges.addListener(() => notifications++);
    await prefs.activateAccount(null);
    await prefs.setNotifyHour(9);
    await prefs.setNotifyEnabled(false);
    await prefs.rememberPartner(person('friend'));
    await prefs.markPartnersImported();
    await prefs.markTarotDrawn(DateTime(2026, 1, 1));
    await prefs.touchStreak(DateTime(2026, 1, 1));
    expect(notifications, 0);
    await prefs.saveProfile(person('guest'));
    expect(notifications, 1);
    await prefs.activateAccount('A');
    await prefs.activateAccount('A');
    expect(notifications, 2);
  });

  test('partners keep opaque and invalid entries through remember, cap, forget',
      () async {
    const malformed = ' {invalid\n';
    final invalid = jsonEncode(
        person('draft', birth: const BirthDate(2000, 2, 30)).toJson());
    final opaque = jsonEncode({
      ...person('old').toJson(),
      'extension': [1, 2]
    });
    await load({
      'compat_partners': [malformed, invalid, opaque],
    });
    expect(prefs.partners.single.name, 'old');
    await prefs.rememberPartner(person('new'));
    expect(await fake.persisted('compat_partners'), contains(opaque));
    for (var i = 0; i < 7; i++) {
      await prefs.rememberPartner(person('friend$i'));
    }
    expect(prefs.partners, hasLength(5));
    expect(await fake.persisted('compat_partners'), contains(malformed));
    expect(await fake.persisted('compat_partners'), contains(invalid));
    await prefs.forgetPartner(person('friend6'));
    expect(prefs.partners, hasLength(4));
    expect(await fake.persisted('compat_partners'), contains(malformed));
    expect(await fake.persisted('compat_partners'), contains(invalid));
  });

  test('partner identity includes calendar and leap flag, not birth hour',
      () async {
    await load();
    const birth = BirthDate(2023, 2, 1);
    await prefs.rememberPartner(person('same', birth: birth));
    await prefs.rememberPartner(person('same', birth: birth, lunar: true));
    await prefs
        .rememberPartner(person('same', birth: birth, lunar: true, leap: true));
    await prefs.rememberPartner(person('same', birth: birth, hour: 9));
    expect(prefs.partners, hasLength(3));
    expect(prefs.partners.first.birthHour, 9);
    await prefs.forgetPartner(person('same', birth: birth, lunar: true));
    expect(prefs.partners, hasLength(2));
    expect(prefs.partners.last.leapMonth, isTrue);
    final lunar30 =
        person('lunar30', birth: const BirthDate(2023, 2, 30), lunar: true);
    await prefs.rememberPartner(lunar30);
    expect(prefs.partners.first.birth.dateKey, '20230230');
  });
}
