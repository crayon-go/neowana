import 'dart:async';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/prefs.dart';
import 'package:neowana/core/profile_session.dart';
import 'package:neowana/data/birth_date.dart';
import 'package:neowana/data/profile.dart';
import 'package:neowana/data/remote/user_repo.dart';
import 'package:neowana/data/saju_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_deletion_test_support.dart';
import 'record_test_support.dart';

Profile person(String name) => Profile.fromBirthDate(
    name: name, birth: const BirthDate(2000, 1, 1), gender: Gender.unspecified);

Map<String, dynamic> server(String name, [int revision = 1]) => {
      ...person(name).toJson(),
      'card': SajuCard.of(person(name)).toJson(),
      'profileRevision': revision,
    };

String cached(String name, {int? revision = 1, bool dirty = false}) =>
    jsonEncode({
      'profile': person(name).toJson(),
      'revision': revision,
      'needsSync': dirty,
    });

class SessionRepoFake extends UserRepo {
  final docs = <String, Map<String, dynamic>>{};
  final fetches = <String>[];
  final saves = <String>[];
  Future<RemoteProfile> Function(String)? onFetch;
  Future<void> Function()? beforeSave;

  @override
  Future<RemoteProfile> fetchProfile(String expectedUid) async {
    fetches.add(expectedUid);
    return onFetch != null
        ? onFetch!(expectedUid)
        : RemoteProfile.fromData(docs[expectedUid]);
  }

  @override
  Future<RemoteProfile> saveProfile(
    Profile p, {
    required String expectedUid,
    required int expectedRevision,
    Map<String, dynamic>? expectedRaw,
    bool allowCreate = false,
  }) async {
    saves.add(expectedUid);
    await beforeSave?.call();
    final current = RemoteProfile.fromData(docs[expectedUid]);
    if (current.revision != expectedRevision ||
        (!current.exists && !allowCreate) ||
        (current.exists && allowCreate) ||
        (current.exists &&
            !docs[expectedUid]!.containsKey('profileRevision') &&
            (expectedRaw == null ||
                RemoteProfile.fingerprint(current.raw) !=
                    RemoteProfile.fingerprint(expectedRaw)))) {
      throw ProfileConflictException(current);
    }
    if (expectedRevision > 0 &&
        current.matches(p) &&
        !current.cardNeedsRepair) {
      return current;
    }
    docs[expectedUid] = {
      ...p.toJson(),
      'card': SajuCard.of(p).toJson(),
      'profileRevision': expectedRevision + 1
    };
    return RemoteProfile.fromData(docs[expectedUid]);
  }
}

class SessionHarness {
  final repo = SessionRepoFake();
  final auth = StreamController<String?>.broadcast(sync: true);
  final records = <String?>[];
  final cards = <String>[];
  String? currentUid = 'A';
  late RecordPreferencesFake disk;
  late Prefs prefs;
  late ProfileSession session;
  Future<void> Function(String?)? onRecords;
  Future<void> Function(Profile)? onCard;
  Duration propagationTimeout = const Duration(seconds: 12);

  Future<void> init([Map<String, Object> initial = const {}]) async {
    disk = RecordPreferencesFake(initial)..install();
    await Prefs.init();
    prefs = Prefs.instance;
    session = ProfileSession(
      prefs: prefs,
      repo: repo,
      currentUid: () => currentUid,
      authChanges: auth.stream,
      propagationTimeout: propagationTimeout,
      initRecords: (uid) async {
        expectSync(session.loading, isTrue);
        expectSync(prefs.activeUid, uid);
        records.add(uid);
        await onRecords?.call(uid);
      },
      syncCard: (p) async {
        cards.add('$currentUid:${p.name}');
        await onCard?.call(p);
      },
    );
  }

  void select(String? uid) {
    currentUid = uid;
    auth.add(uid);
  }

  Future<void> dispose() async {
    session.dispose();
    await auth.close();
    SharedPreferences.setMockInitialValues({});
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SessionHarness h;
  setUp(() {
    h = SessionHarness();
    // Every external channel and HTTP operation is forbidden. Only the
    // injected repo, auth stream, card callback and preferences fake may run.
    DeletionMocks().blockNetwork();
  });
  tearDown(() => h.dispose());

  test('initial current user restores server first without an auth emission',
      () async {
    final guest = cached('Guest', dirty: true);
    await h.init({'profile': guest});
    h.repo.docs['A'] = server('Server', 8);
    final pending = Completer<RemoteProfile>();
    h.repo.onFetch = (_) => pending.future;
    final started = h.session.start();
    await Future<void>.delayed(Duration.zero);
    expect(h.session.loading, isTrue);
    expect(h.session.profile, isNull);
    expect(h.prefs.activeUid, 'A');
    pending.complete(RemoteProfile.fromData(h.repo.docs['A']));
    await started;
    expect(h.session.initialized, isTrue);
    expect(h.session.loading, isFalse);
    expect(h.session.profile!.name, 'Server');
    expect(h.prefs.profileRevision, 8);
    expect(h.repo.saves, isEmpty);
    expect(h.records, ['A']);
    expect(h.cards, ['A:Server']);
    expect(await h.disk.persisted('profile'), guest);
  });

  test('guest remains guest; sign-in never migrates guest data', () async {
    await h.init({'profile': cached('Guest', dirty: true)});
    h.currentUid = null;
    await h.session.start();
    expect(h.session.profile!.name, 'Guest');
    expect(h.repo.fetches, isEmpty);
    h.select('A');
    await h.session.refresh();
    expect(h.session.needsProfile, isTrue);
    expect(h.session.profile, isNull);
    expect(h.prefs.hasProfileData, isFalse);
    expect(h.repo.saves, isEmpty);
    expect(h.cards, isEmpty);
    h.select(null);
    await h.session.refresh();
    expect(h.session.profile!.name, 'Guest');
  });

  test('offline restores only matching UID cache and blocks social writes',
      () async {
    await h.init({'profile': cached('Guest'), 'profile::A': cached('CachedA')});
    h.repo.onFetch = (_) async =>
        throw FirebaseException(plugin: 'cloud_firestore', code: 'unavailable');
    await h.session.start();
    expect(h.session.profile!.name, 'CachedA');
    expect(h.session.offline, isTrue);
    expect(h.session.canUseSocial, isFalse);
    h.select('B');
    expect(h.session.loading, isTrue);
    expect(h.session.profile, isNull);
    await h.session.refresh();
    expect(h.session.profile, isNull);
    expect(h.session.cachedProfile, isNull);
    expect(h.session.offline, isTrue);
    h.select('A');
    await h.session.refresh();
    expect(h.session.profile!.name, 'CachedA');
    expect(h.repo.saves, isEmpty);
  });

  test('permission-denied is blocking, not an offline cache fallback',
      () async {
    await h.init({'profile::A': cached('Cached')});
    h.repo.onFetch = (_) async => throw FirebaseException(
        plugin: 'cloud_firestore', code: 'permission-denied');
    await h.session.start();
    expect(h.session.offline, isFalse);
    expect(h.session.profile, isNull);
    expect(h.session.error, isNotNull);
    expect(h.session.initialized, isTrue);
    expect(h.session.canUseSocial, isFalse);
  });

  test('TimeoutException uses the same-UID offline cache', () async {
    await h.init({'profile::A': cached('Cached')});
    h.repo.onFetch = (_) async => throw TimeoutException('read deadline');
    await h.session.start();
    expect(h.session.offline, isTrue);
    expect(h.session.profile!.name, 'Cached');
    expect(h.session.canUseSocial, isFalse);
  });

  test('restore repairs only a server-derived stale card once', () async {
    final guest = cached('Guest', dirty: true);
    await h.init({'profile': guest});
    h.repo.docs['A'] = {
      ...server('Server', 3),
      'card': {'name': 'Wrong'}
    };
    await h.session.start();
    expect(h.repo.saves, ['A']);
    expect(h.prefs.profileRevision, 4);
    expect(h.session.profile!.name, 'Server');
    expect(h.session.canUseSocial, isTrue);
    expect(h.cards, ['A:Server']);
    expect(h.repo.docs['A']!['card'], SajuCard.of(person('Server')).toJson());
    await h.session.refresh();
    expect(h.repo.saves, ['A']);
    expect(await h.disk.persisted('profile'), guest);
  });

  test('card repair permission failure is explicit and does not propagate',
      () async {
    await h.init();
    h.repo.docs['A'] = {
      ...server('Server', 3),
      'card': {'name': 'Wrong'}
    };
    h.repo.beforeSave = () async => throw FirebaseException(
        plugin: 'cloud_firestore', code: 'permission-denied');
    await h.session.start();
    expect(h.session.error, isNotNull);
    expect(h.session.offline, isFalse);
    expect(h.session.canUseSocial, isFalse);
    expect(h.cards, isEmpty);
    expect(h.repo.docs['A']!['profileRevision'], 3);
  });

  test('card repair cannot overwrite a newer server profile', () async {
    await h.init();
    h.repo.docs['A'] = {
      ...server('Server', 3),
      'card': {'name': 'Wrong'}
    };
    h.repo.beforeSave = () async {
      h.repo.docs['A'] = server('Newest', 4);
    };
    await h.session.start();
    expect(h.session.hasConflict, isTrue);
    expect(h.session.remoteProfile!.profile!.name, 'Newest');
    expect(h.repo.docs['A']!['name'], 'Newest');
    expect(h.cards, isEmpty);
    expect(h.prefs.hasProfileData, isFalse);
    await h.session.useServerProfile();
    expect(h.session.profile!.name, 'Newest');
    expect(h.session.hasConflict, isFalse);
  });

  testWidgets('initial restore becomes usable after the propagation deadline',
      (tester) async {
    await h.init();
    h.repo.docs['A'] = server('A');
    final propagation = Completer<void>();
    h.onCard = (_) => propagation.future;
    var notifications = 0;
    h.session.addListener(() => notifications++);
    var finished = false;
    final started = h.session.start().then((_) => finished = true);
    await tester.pump();
    expect(h.cards, ['A:A']);
    expect(h.session.loading, isTrue);
    await tester.pump(const Duration(seconds: 11));
    expect(finished, isFalse);
    await tester.pump(const Duration(seconds: 2));
    await started;

    expect(finished, isTrue);
    expect(h.session.loading, isFalse);
    expect(h.session.initialized, isTrue);
    expect(h.session.profile!.name, 'A');
    expect(h.prefs.profileNeedsSync, isFalse);
    expect(h.session.canUseSocial, isTrue);
    expect(h.session.error, isNull);
    expect(h.session.offline, isFalse);
    expect(h.session.notice, contains('갱신 여부를 확인하지 못했어요'));
    final notice = h.session.notice;
    final settledNotifications = notifications;
    propagation.complete();
    await tester.pump();
    expect(notifications, settledNotifications);
    expect(h.session.notice, notice);

    h.onCard = null;
    await h.session.refresh();
    expect(h.session.notice, isNull);
    expect(h.cards, ['A:A', 'A:A']);
    expect(h.records, ['A']);
  });

  for (final lateFailure in [false, true]) {
    testWidgets(
        'A propagation timeout releases B; late ${lateFailure ? 'failure' : 'success'} cannot publish',
        (tester) async {
      await h.init();
      h.repo.docs['A'] = server('A');
      h.repo.docs['B'] = server('B');
      final propagation = Completer<void>();
      h.onCard =
          (p) => p.name == 'A' ? propagation.future : Future<void>.value();
      var notifications = 0;
      h.session.addListener(() => notifications++);
      final started = h.session.start();
      await tester.pump();
      expect(h.cards, ['A:A']);
      h.select('B');
      final refreshed = h.session.refresh();
      expect(h.session.loading, isTrue);
      expect(h.session.initialized, isFalse);
      expect(h.session.profile, isNull);
      expect(h.records, ['A']);

      await tester.pump(const Duration(seconds: 13));
      await started;
      await refreshed;
      expect(propagation.isCompleted, isFalse);
      expect(h.session.uid, 'B');
      expect(h.session.profile!.name, 'B');
      expect(h.session.initialized, isTrue);
      expect(h.session.loading, isFalse);
      expect(h.session.notice, isNull);
      expect(h.session.error, isNull);
      expect(h.records, ['A', 'B']);
      final settledNotifications = notifications;
      if (lateFailure) {
        propagation.completeError(StateError('late A mirror failure'));
      } else {
        propagation.complete();
      }
      await tester.pump();
      expect(notifications, settledNotifications);
      expect(h.session.profile!.name, 'B');
      expect(h.prefs.activeUid, 'B');
      expect(h.session.notice, isNull);
      expect(h.session.error, isNull);
    });
  }

  testWidgets('save completes after the configurable propagation deadline',
      (tester) async {
    h.propagationTimeout = const Duration(seconds: 2);
    await h.init();
    h.repo.docs['A'] = server('Original');
    await h.session.start();
    final propagation = Completer<void>();
    h.onCard = (_) => propagation.future;
    var finished = false;
    final saving =
        h.session.save(person('Edited')).then((_) => finished = true);
    await tester.pump();
    expect(finished, isFalse);
    expect(h.repo.docs['A']!['name'], 'Edited');
    expect(h.prefs.profileNeedsSync, isFalse);
    await tester.pump(const Duration(seconds: 3));
    await saving;
    expect(finished, isTrue);
    expect(propagation.isCompleted, isFalse);
    expect(h.session.loading, isFalse);
    expect(h.session.profile!.name, 'Edited');
    expect(h.prefs.profileRevision, 2);
    expect(h.session.error, isNull);
    expect(h.session.notice, contains('갱신 여부를 확인하지 못했어요'));
    propagation.complete();
    await tester.pump();
  });

  test('same UID refresh preserves RecordStore and retries card propagation',
      () async {
    await h.init();
    h.repo.docs['A'] = server('Server');
    h.onCard = (_) async => throw StateError('mirror failed');
    await h.session.start();
    expect(h.session.notice, isNotNull);
    expect(h.session.error, isNull);
    expect(h.session.canUseSocial, isTrue);
    h.onCard = null;
    h.auth.add('A');
    await h.session.refresh();
    expect(h.records, ['A']);
    expect(h.cards, ['A:Server', 'A:Server']);
    expect(h.session.notice, isNull);
  });

  test('late A fetch never caches into B or propagates an old card', () async {
    await h.init();
    final fetched = Completer<void>();
    final a = Completer<RemoteProfile>();
    h.repo.onFetch = (uid) {
      if (uid == 'A') {
        fetched.complete();
        return a.future;
      }
      return Future.value(RemoteProfile.fromData(server('B')));
    };
    final started = h.session.start();
    await fetched.future;
    h.select('B');
    final refreshed = h.session.refresh();
    a.complete(RemoteProfile.fromData(server('OldA')));
    await started;
    await refreshed;
    expect(h.session.uid, 'B');
    expect(h.prefs.activeUid, 'B');
    expect(h.session.profile!.name, 'B');
    expect(await h.disk.persisted('profile::A'), isNull);
    expect(h.cards, everyElement('B:B'));
    expect(h.records, ['A', 'B']);
  });

  test('asynchronous A record initialization finishes before B initialization',
      () async {
    await h.init();
    final entered = Completer<void>();
    final release = Completer<void>();
    final completed = <String?>[];
    h.onRecords = (uid) async {
      if (uid == 'A') {
        entered.complete();
        await release.future;
      }
      completed.add(uid);
    };
    h.repo.docs['B'] = server('B');
    final started = h.session.start();
    await entered.future;
    h.select('B');
    final refreshed = h.session.refresh();
    expect(completed, isEmpty);
    expect(h.session.profile, isNull);
    release.complete();
    await started;
    await refreshed;
    expect(completed, ['A', 'B']);
    expect(h.repo.fetches, everyElement('B'));
    expect(h.session.profile!.name, 'B');
  });

  test('currentUser changes without a stream event still invalidate completion',
      () async {
    await h.init();
    h.repo.onFetch = (uid) async {
      if (uid == 'A') h.currentUid = 'B';
      return RemoteProfile.fromData(server(uid));
    };
    await h.session.start();
    await h.session.refresh();
    expect(h.session.uid, 'B');
    expect(h.session.profile!.name, 'B');
    expect(h.cards, everyElement('B:B'));
    expect(await h.disk.persisted('profile::A'), isNull);
  });

  test('delayed intermediate auth event invalidates an A-to-B-to-A fetch',
      () async {
    await h.init();
    final entered = Completer<void>();
    final release = Completer<RemoteProfile>();
    var first = true;
    h.repo.onFetch = (_) {
      if (first) {
        first = false;
        entered.complete();
        return release.future;
      }
      return Future.value(RemoteProfile.fromData(server('CurrentA', 2)));
    };
    final started = h.session.start();
    await entered.future;
    // Native currentUser has already returned to A when the B event arrives.
    h.auth.add('B');
    h.auth.add('A');
    final refreshed = h.session.refresh();
    release.complete(RemoteProfile.fromData(server('StaleA')));
    await started;
    await refreshed;
    expect(h.session.profile!.name, 'CurrentA');
    expect(h.cards, everyElement('A:CurrentA'));
    expect(h.records, ['A']);
  });

  test('late cloud commit after account switch cannot clean or propagate in B',
      () async {
    await h.init();
    h.repo.docs['A'] = server('Original');
    h.repo.docs['B'] = server('B');
    await h.session.start();
    h.cards.clear();
    final entered = Completer<void>();
    final release = Completer<void>();
    h.repo.beforeSave = () async {
      entered.complete();
      await release.future;
    };
    final saving = h.session.save(person('Draft'));
    await entered.future;
    h.select('B');
    final refreshed = h.session.refresh();
    release.complete();
    await saving;
    await refreshed;
    expect(h.session.profile!.name, 'B');
    expect(h.cards, everyElement('B:B'));
    final a = jsonDecode((await h.disk.persisted('profile::A'))! as String);
    expect(a['needsSync'], isTrue);
    expect(a['profile']['name'], 'Draft');
  });

  for (final malformed in [
    {'birth': '2000-02-30T00:00:00.000'},
    {
      'gender': ['unexpected', 3]
    },
  ]) {
    test('malformed server is preserved for recovery: ${malformed.keys.single}',
        () async {
      await h.init({'profile': cached('Guest')});
      h.repo.docs['A'] = {...server('Broken', 7), ...malformed};
      await h.session.start();
      expect(h.session.profile, isNull);
      expect(h.session.error, isNotNull);
      expect(h.prefs.hasProfileData, isTrue);
      expect(h.prefs.profileError, isNotNull);
      final raw = jsonDecode((await h.disk.persisted('profile::A'))! as String);
      expect(raw['profile'][malformed.keys.single], malformed.values.single);
      expect(raw['revision'], 7);
      expect(raw['needsSync'], isFalse);
      expect(h.repo.saves, isEmpty);
      expect(h.cards, isEmpty);
    });
  }

  test('non-JSON raw data fails closed without replacing cached data',
      () async {
    final before = cached('Cached');
    await h.init({'profile::A': before});
    h.repo.docs['A'] = {...server('Broken'), 'name': Object()};
    await h.session.start();
    expect(h.session.profile, isNull);
    expect(h.session.error, isNotNull);
    expect(await h.disk.persisted('profile::A'), before);
    expect(h.repo.saves, isEmpty);
  });

  test('missing root is never created by restore, only explicit first save',
      () async {
    await h.init();
    await h.session.start();
    expect(h.session.needsProfile, isTrue);
    expect(h.repo.saves, isEmpty);
    await h.session.save(person('First'));
    expect(h.repo.docs['A']!['profileRevision'], 1);
    expect(h.prefs.profileNeedsSync, isFalse);
    expect(h.session.needsProfile, isFalse);
    expect(h.session.profile!.name, 'First');
  });

  test('dirty same-base cache resumes upload, matching remote only marks clean',
      () async {
    await h.init({'profile::A': cached('Draft', revision: 3, dirty: true)});
    h.repo.docs['A'] = server('Original', 3);
    await h.session.start();
    expect(h.repo.saves, ['A']);
    expect(h.prefs.profileRevision, 4);
    expect(h.prefs.profileNeedsSync, isFalse);
    await h.prefs.saveProfile(person('Draft'), revision: 3);
    await h.session.refresh();
    expect(h.repo.saves, ['A']);
    expect(h.prefs.profileRevision, 4);
    expect(h.prefs.profileNeedsSync, isFalse);
  });

  test('missing root with an old dirty cache requires an explicit first save',
      () async {
    await h.init({'profile::A': cached('Old', revision: 3, dirty: true)});
    await h.session.start();
    expect(h.session.needsProfile, isTrue);
    expect(h.session.hasConflict, isTrue);
    expect(h.repo.saves, isEmpty);
    await h.session.save(person('First'));
    expect(h.prefs.profileRevision, 1);
    expect(h.prefs.profileNeedsSync, isFalse);
    expect(h.session.hasConflict, isFalse);
  });

  test('queued refresh clears an earlier operation offline failure', () async {
    await h.init();
    h.repo.docs['A'] = server('Original');
    await h.session.start();
    final entered = Completer<void>();
    final release = Completer<RemoteProfile>();
    h.repo.onFetch = (_) {
      entered.complete();
      return release.future;
    };
    final saving = h.session.save(person('Draft'));
    final failed = expectLater(saving, throwsA(isA<FirebaseException>()));
    await entered.future;
    final refreshing = h.session.refresh();
    h.repo.onFetch = null;
    release.completeError(
        FirebaseException(plugin: 'cloud_firestore', code: 'unavailable'));
    await failed;
    await refreshing;
    expect(h.session.offline, isFalse);
    expect(h.session.error, isNull);
    expect(h.session.profile!.name, 'Draft');
    expect(h.session.canUseSocial, isTrue);
  });

  test('dirty higher-revision conflict holds draft until explicit local choice',
      () async {
    await h.init({'profile::A': cached('Draft', revision: 3, dirty: true)});
    h.repo.docs['A'] = server('Remote', 4);
    await h.session.start();
    expect(h.session.hasConflict, isTrue);
    expect(h.prefs.profile!.name, 'Draft');
    expect(h.prefs.profileRevision, 3);
    expect(h.repo.saves, isEmpty);
    await h.session.keepLocalProfile();
    expect(h.repo.docs['A']!['name'], 'Draft');
    expect(h.prefs.profileRevision, 5);
    expect(h.session.hasConflict, isFalse);
    final backup = jsonDecode(
        (await h.disk.persisted('profile_recovery_v1::A'))! as String);
    expect(backup['profile']['name'], 'Remote');
    expect(backup['revision'], 4);
  });

  test('explicit server choice discards local draft only after fresh read',
      () async {
    await h.init({'profile::A': cached('Draft', revision: 3, dirty: true)});
    h.repo.docs['A'] = server('Remote', 4);
    await h.session.start();
    h.repo.docs['A'] = server('Newest', 5);
    await h.session.useServerProfile();
    expect(h.prefs.profile!.name, 'Newest');
    expect(h.prefs.profileRevision, 5);
    expect(h.prefs.profileNeedsSync, isFalse);
    expect(h.repo.saves, isEmpty);
    final backup = jsonDecode(
        (await h.disk.persisted('profile_recovery_v1::A'))! as String);
    expect(backup['profile']['name'], 'Draft');
    expect(backup['needsSync'], isTrue);
  });

  test('failed conflict backup leaves original draft base and server untouched',
      () async {
    await h.init({'profile::A': cached('Draft', revision: 3, dirty: true)});
    h.repo.docs['A'] = server('Remote', 4);
    await h.session.start();
    h.disk.beforeWrite = (key, _) => key != 'profile_recovery_v1::A';
    await expectLater(h.session.keepLocalProfile(), throwsStateError);
    expect(h.prefs.profileRevision, 3);
    expect(h.prefs.profileNeedsSync, isTrue);
    expect(h.prefs.profile!.name, 'Draft');
    expect(h.repo.saves, isEmpty);
    expect(h.repo.docs['A']!['name'], 'Remote');
  });

  test('account switch during source backup cannot commit into a new scope',
      () async {
    await h.init({'profile::A': cached('Draft', revision: 3, dirty: true)});
    h.repo.docs['A'] = server('Remote', 4);
    h.repo.docs['B'] = server('B');
    await h.session.start();
    final entered = Completer<void>();
    final release = Completer<bool>();
    h.disk.beforeWrite = (key, _) {
      if (key != 'profile_recovery_v1::A') return true;
      entered.complete();
      return release.future;
    };
    final saving = h.session.keepLocalProfile();
    await entered.future;
    h.select('B');
    final refreshed = h.session.refresh();
    release.complete(true);
    await saving;
    await refreshed;
    expect(h.repo.saves, isEmpty);
    expect(h.session.profile!.name, 'B');
    expect(await h.disk.persisted('profile_recovery_v1::B'), isNull);
    final a = jsonDecode((await h.disk.persisted('profile::A'))! as String);
    expect(a['revision'], 3);
  });

  test('repairing malformed legacy data preserves its raw source before commit',
      () async {
    await h.init();
    final raw = {
      ...person('Broken').toJson(),
      'gender': ['unexpected']
    };
    h.repo.docs['A'] = raw;
    await h.session.start();
    expect(h.session.error, isNotNull);
    final baseline = h.session.remoteProfile!;
    await h.session.refresh();
    await h.session.save(person('Fixed'), baseline: baseline);
    expect(h.prefs.profileRevision, 1);
    expect(h.prefs.profileNeedsSync, isFalse);
    final backup = jsonDecode(
        (await h.disk.persisted('profile_recovery_v1::A'))! as String);
    expect(backup['profile'], raw);
    expect(backup['revision'], 0);
    expect(h.session.profile!.name, 'Fixed');
  });

  test('explicit keep-local on an equal profile leaves server revision intact',
      () async {
    await h.init();
    h.repo.docs['A'] = server('Same', 4);
    await h.session.start();
    await h.session.keepLocalProfile();
    expect(h.prefs.profileRevision, 4);
    expect(h.repo.docs['A']!['profileRevision'], 4);
    expect(h.prefs.profileNeedsSync, isFalse);
  });

  test('explicit local choice still checks transaction for a concurrent edit',
      () async {
    await h.init({'profile::A': cached('Draft', revision: 3, dirty: true)});
    h.repo.docs['A'] = server('Remote', 4);
    await h.session.start();
    h.repo.beforeSave = () async {
      h.repo.docs['A'] = server('Concurrent', 5);
    };
    await expectLater(
        h.session.keepLocalProfile(), throwsA(isA<ProfileConflictException>()));
    expect(h.session.hasConflict, isTrue);
    expect(h.prefs.profileNeedsSync, isTrue);
    expect(h.prefs.profile!.name, 'Draft');
    expect(h.repo.docs['A']!['name'], 'Concurrent');
  });

  test('dirty legacy revision 0 cannot auto-upgrade without original snapshot',
      () async {
    await h.init({'profile::A': cached('Draft', revision: 0, dirty: true)});
    h.repo.docs['A'] = person('Legacy').toJson();
    await h.session.start();
    expect(h.session.hasConflict, isTrue);
    expect(h.repo.saves, isEmpty);
    await h.session.keepLocalProfile();
    expect(h.prefs.profileRevision, 1);
  });

  for (final backgroundSave in [false, true]) {
    test(
        'open form keeps revision 3 after background ${backgroundSave ? 'save' : 'refresh'} advances to 4',
        () async {
      await h.init();
      h.repo.docs['A'] = server('Original', 3);
      await h.session.start();
      final baseline = h.session.remoteProfile!;
      if (backgroundSave) {
        await h.session.save(person('Background'));
      } else {
        h.repo.docs['A'] = server('Background', 4);
        await h.session.refresh();
      }
      expect(h.session.remoteProfile!.revision, 4);
      expect(h.prefs.profileRevision, 4);
      final savesBefore = h.repo.saves.length;

      await expectLater(h.session.save(person('FormDraft'), baseline: baseline),
          throwsA(isA<ProfileConflictException>()));

      expect(h.prefs.profile!.name, 'FormDraft');
      expect(h.prefs.profileRevision, 3);
      expect(h.prefs.profileNeedsSync, isTrue);
      expect(h.session.hasConflict, isTrue);
      expect(h.repo.saves, hasLength(savesBefore));
      expect(h.repo.docs['A']!['name'], 'Background');
      expect(h.repo.docs['A']!['profileRevision'], 4);
      expect(h.records, ['A']);
    });
  }

  test('open legacy form compares original raw fields after revision-0 refresh',
      () async {
    await h.init();
    h.repo.docs['A'] = server('Original')..remove('profileRevision');
    await h.session.start();
    final baseline = h.session.remoteProfile!;
    expect(baseline.revision, 0);
    h.repo.docs['A'] = server('Background')..remove('profileRevision');
    await h.session.refresh();
    expect(h.session.remoteProfile!.revision, 0);
    expect(h.session.remoteProfile!.profile!.name, 'Background');

    await expectLater(h.session.save(person('FormDraft'), baseline: baseline),
        throwsA(isA<ProfileConflictException>()));

    expect(h.prefs.profileRevision, 0);
    expect(h.prefs.profileNeedsSync, isTrue);
    expect(h.prefs.profile!.name, 'FormDraft');
    expect(h.repo.saves, isEmpty);
    expect(h.repo.docs['A']!['name'], 'Background');
    expect(h.repo.docs['A']!.containsKey('profileRevision'), isFalse);
  });

  test(
      'old form baseline accepts an identical newer server profile without writes',
      () async {
    await h.init();
    h.repo.docs['A'] = server('Original', 3);
    await h.session.start();
    final baseline = h.session.remoteProfile!;
    h.repo.docs['A'] = server('FormDraft', 4);
    await h.session.refresh();

    await h.session.save(person('FormDraft'), baseline: baseline);

    expect(h.repo.saves, isEmpty);
    expect(h.prefs.profileRevision, 4);
    expect(h.prefs.profileNeedsSync, isFalse);
    expect(h.session.hasConflict, isFalse);
  });

  test('offline form cache snapshot remains the base after server recovery',
      () async {
    await h.init({'profile::A': cached('Cached', revision: 3)});
    h.repo.onFetch = (_) async =>
        throw FirebaseException(plugin: 'cloud_firestore', code: 'unavailable');
    await h.session.start();
    expect(h.session.remoteProfile, isNull);
    final baseline = RemoteProfile.fromData({
      ...h.prefs.profile!.toJson(),
      'profileRevision': h.prefs.profileRevision,
    });
    h.repo.onFetch = null;
    h.repo.docs['A'] = server('Background', 4);
    await h.session.refresh();

    await expectLater(h.session.save(person('FormDraft'), baseline: baseline),
        throwsA(isA<ProfileConflictException>()));

    expect(h.prefs.profileRevision, 3);
    expect(h.prefs.profileNeedsSync, isTrue);
    expect(h.repo.saves, isEmpty);
    expect(h.repo.docs['A']!['name'], 'Background');
  });

  test('local failure prevents all remote save attempts', () async {
    await h.init();
    h.repo.docs['A'] = server('Original');
    await h.session.start();
    h.disk.beforeWrite = (_, __) => false;
    await expectLater(h.session.save(person('Draft')), throwsStateError);
    expect(h.repo.saves, isEmpty);
    expect(h.prefs.profile!.name, 'Original');
    expect(h.session.error, isNotNull);
  });

  test('offline save keeps durable intent and same base for refresh retry',
      () async {
    await h.init();
    h.repo.docs['A'] = server('Original', 3);
    await h.session.start();
    h.repo.onFetch = (_) async =>
        throw FirebaseException(plugin: 'cloud_firestore', code: 'unavailable');
    await expectLater(
        h.session.save(person('Draft')), throwsA(isA<FirebaseException>()));
    expect(h.prefs.profileNeedsSync, isTrue);
    expect(h.prefs.profileRevision, 3);
    expect(h.session.profile!.name, 'Draft');
    h.repo.onFetch = null;
    await h.session.refresh();
    expect(h.repo.docs['A']!['name'], 'Draft');
    expect(h.prefs.profileNeedsSync, isFalse);
  });

  test('unverified existing server cannot be overwritten by a new local draft',
      () async {
    await h.init();
    h.repo.onFetch = (_) async =>
        throw FirebaseException(plugin: 'cloud_firestore', code: 'unavailable');
    await h.session.start();
    h.repo.onFetch = null;
    h.repo.docs['A'] = server('Existing', 8);
    await expectLater(h.session.save(person('Draft')),
        throwsA(isA<ProfileConflictException>()));
    expect(h.repo.saves, isEmpty);
    expect(h.prefs.profileNeedsSync, isTrue);
    expect(h.prefs.profile!.name, 'Draft');
    expect(h.session.remoteProfile!.profile!.name, 'Existing');
  });

  test('cloud success/local clean failure retries without a second cloud save',
      () async {
    await h.init();
    h.repo.docs['A'] = server('Original', 3);
    await h.session.start();
    h.disk.beforeWrite = (key, value) =>
        key != 'profile::A' ||
        (jsonDecode(value as String)['needsSync'] == true);
    await expectLater(h.session.save(person('Draft')), throwsStateError);
    expect(h.repo.docs['A']!['profileRevision'], 4);
    expect(h.prefs.profileRevision, 3);
    expect(h.prefs.profileNeedsSync, isTrue);
    h.disk.beforeWrite = null;
    await h.session.refresh();
    expect(h.repo.saves, ['A']);
    expect(h.prefs.profileRevision, 4);
    expect(h.prefs.profileNeedsSync, isFalse);
    expect(h.session.error, isNull);
  });

  test('malformed remote during dirty conflict never destroys local intent',
      () async {
    await h.init({'profile::A': cached('Draft', revision: 3, dirty: true)});
    h.repo.docs['A'] = {
      ...server('Remote', 4),
      'gender': ['broken']
    };
    await h.session.start();
    expect(h.session.hasConflict, isTrue);
    expect(h.prefs.profile!.name, 'Draft');
    expect(h.prefs.profileNeedsSync, isTrue);
    expect(h.session.remoteProfile!.raw['gender'], ['broken']);
    expect(h.repo.saves, isEmpty);
  });
}
