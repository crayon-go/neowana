import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/data/birth_date.dart';
import 'package:neowana/data/profile.dart';
import 'package:neowana/data/remote/connection_repo.dart';
import 'package:neowana/data/saju_card.dart';

import 'auth_deletion_test_support.dart';
import 'invite_connection_test_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final identity = DeletionMocks();
  late RepoFirestoreMocks db;
  final repo = ConnectionRepo.instance;
  const connection = 'connections/actor_peer';
  const mirrors = ['users/actor/links/peer', 'users/peer/links/actor'];

  Future<void> confirmedDisconnect() async {
    final baseline = await repo.prepareDisconnect('peer', expectedUid: 'actor');
    await repo.disconnect('peer', baseline: baseline, expectedUid: 'actor');
  }

  setUpAll(identity.install);
  setUp(() {
    db = RepoFirestoreMocks(identity)..install();
    db.docs[connection] = {
      'uids': ['actor', 'peer']
    };
    for (final path in mirrors) {
      db.docs[path] = {'legacy': 'malformed mirror still removable'};
    }
    db.docs['connections/actor_unrelated'] = {
      'uids': ['actor', 'unrelated']
    };
    db.docs['users/actor/links/unrelated'] = {'name': 'Keep'};
  });

  for (final exists in [false, true]) {
    test(
        '${exists ? 'existing' : 'missing'} connection deletes exactly ${exists ? 3 : 2} docs, never unrelated docs',
        () async {
      if (!exists) db.docs.remove(connection);
      await confirmedDisconnect();
      expect(db.queryCount, 1);
      expect(db.reads, [
        'get:users/actor/links/peer',
        if (exists) 'tx1:connections/actor_peer',
        'tx1:users/actor/links/peer',
      ]);
      final writes = db.transactions.single;
      expect(writes.map((w) => w.path), [if (exists) connection, ...mirrors]);
      expect(writes.map((w) => w.type),
          everyElement(InternalTransactionType.deleteType));
      expect(
          db.docs.keys,
          unorderedEquals(
              ['connections/actor_unrelated', 'users/actor/links/unrelated']));
    });
  }

  for (final initiallyExists in [false, true]) {
    test(
        'permission denied re-queries but never adopts a newly created generation',
        () async {
      if (!initiallyExists) db.docs.remove(connection);
      db.beforeTransactionCommit = (_) {
        if (db.transactions.length != 1) return;
        if (initiallyExists) {
          db.docs.remove(connection);
        } else {
          db.docs[connection] = {
            'uids': ['actor', 'peer']
          };
        }
        throw PlatformException(code: 'permission-denied');
      };
      if (initiallyExists) {
        await confirmedDisconnect();
      } else {
        await expectLater(
            confirmedDisconnect(),
            throwsA(isA<InviteException>().having(
                (e) => e.reason, 'reason', InviteFailure.generationChanged)));
      }
      expect(db.queryCount, 2);
      expect(db.transactions.map((b) => b.length),
          initiallyExists ? [3, 2] : [2, 0]);
      expect(db.docs.containsKey(connection), !initiallyExists);
    });
  }

  test(
      'permission denied stops at three attempts and leaves all docs untouched',
      () async {
    final before = Map.of(db.docs);
    db.beforeTransactionCommit =
        (_) => throw PlatformException(code: 'permission-denied');
    await expectLater(
        confirmedDisconnect(),
        throwsA(isA<InviteException>()
            .having((e) => e.reason, 'reason', InviteFailure.responseUnknown)));
    expect(db.queryCount, 3);
    expect(db.transactions, hasLength(3));
    expect(db.docs, before);
  });

  test('non-permission transaction failure is not retried', () async {
    db.beforeTransactionCommit =
        (_) => throw PlatformException(code: 'unavailable');
    await expectLater(
        confirmedDisconnect(),
        throwsA(isA<InviteException>()
            .having((e) => e.reason, 'reason', InviteFailure.responseUnknown)));
    expect(db.queryCount, 1);
    expect(db.transactions, hasLength(1));
    expect(db.docs.containsKey(connection), isTrue);
  });

  test('third permitted attempt can succeed', () async {
    db.beforeTransactionCommit = (_) {
      if (db.transactions.length < 3) {
        throw PlatformException(code: 'permission-denied');
      }
    };
    await confirmedDisconnect();
    expect(db.queryCount, 3);
    expect(db.transactions, hasLength(3));
    expect(db.docs.containsKey(connection), isFalse);
  });

  test('actor change on retry query prevents a second delete batch', () async {
    db.beforeTransactionCommit =
        (_) => throw PlatformException(code: 'permission-denied');
    db.beforeQuery = () {
      if (db.queryCount == 2) {
        identity.auth.currentUser = identity.user(uid: 'other');
      }
    };
    await expectLater(
        confirmedDisconnect(),
        throwsA(isA<InviteException>()
            .having((e) => e.reason, 'reason', InviteFailure.accountChanged)));
    expect(db.queryCount, 2);
    expect(db.transactions, hasLength(1));
    expect(db.docs.containsKey(connection), isTrue);
  });

  test('query failure cannot fall through to orphan cleanup', () async {
    db.beforeQuery = () => throw PlatformException(code: 'permission-denied');
    await expectLater(confirmedDisconnect(), throwsA(isA<InviteException>()));
    expect(db.queryCount, 1);
    expect(db.batches, isEmpty);
  });

  test('actor change during query aborts without delete', () async {
    db.beforeQuery =
        () => identity.auth.currentUser = identity.user(uid: 'other');
    await expectLater(
        confirmedDisconnect(),
        throwsA(isA<InviteException>()
            .having((e) => e.reason, 'reason', InviteFailure.accountChanged)));
    expect(db.batches, isEmpty);
  });

  group('syncMyCard', () {
    const profile = Profile.fromBirthDate(
        name: 'Canonical', birth: BirthDate(2001, 3, 4), gender: Gender.female);
    const invitePath = 'inviteCodes/ABCDEF';
    const peers = ['peer', 'second', 'third'];
    final failure = isA<FirebaseException>()
        .having((e) => e.code, 'code', 'card-sync-failed')
        .having((e) => e.message, 'message', isNull);
    final accountChanged = isA<FirebaseAuthException>()
        .having((e) => e.code, 'code', 'account-changed');

    setUp(() {
      db.docs.clear();
      db.docs['users/actor'] = {
        ...profile.toJson(),
        'card': SajuCard.of(profile).toJson(),
        'inviteCode': 'ABCDEF',
      };
      db.docs[invitePath] = {
        'ownerUid': 'actor',
        'ownerName': 'Old',
        'ownerCard': <String, dynamic>{},
        'createdAt': 'preserved',
      };
      for (final peer in peers) {
        db.docs['users/actor/links/$peer'] = {'card': 'malformed'};
        db.docs['users/$peer/links/actor'] = {
          'name': 'Old',
          'card': <String, dynamic>{},
          'createdAt': 'preserved',
        };
      }
    });

    test('all succeed, including malformed own links, without root writes',
        () async {
      final root = Map.of(db.docs['users/actor']!);
      await repo.syncMyCard(profile);
      expect(db.reads, ['get:users/actor']);
      expect(db.queryCount, 1);
      expect(db.updates.map((w) => w.path), [
        invitePath,
        for (final peer in peers) 'users/$peer/links/actor',
      ]);
      expect(RepoFirestoreMocks.data(db.updates.first), {
        'ownerName': profile.name,
        'ownerCard': SajuCard.of(profile).toJson(),
      });
      for (final write in db.updates.skip(1)) {
        expect(RepoFirestoreMocks.data(write), {
          'name': profile.name,
          'card': SajuCard.of(profile).toJson(),
        });
        expect(db.docs[write.path]!['createdAt'], 'preserved');
      }
      expect(db.docs['users/actor'], root);
      expect(db.docs[invitePath]!['ownerUid'], 'actor');
      expect(db.docs[invitePath]!['createdAt'], 'preserved');
      expect(db.transactions, isEmpty);
      expect(db.batches, isEmpty);
    });

    test('one peer failure attempts all others and reports sanitized failure',
        () async {
      db.beforeUpdate = (path) {
        if (path == 'users/peer/links/actor') {
          throw PlatformException(code: 'permission-denied', message: 'PII');
        }
      };
      await expectLater(repo.syncMyCard(profile), throwsA(failure));
      expect(db.updates, hasLength(4));
      expect(db.docs['users/peer/links/actor']!['name'], 'Old');
      for (final peer in peers.skip(1)) {
        expect(db.docs['users/$peer/links/actor']!['name'], profile.name);
      }
    });

    for (final missing in [false, true]) {
      test(
          'invite ${missing ? 'missing' : 'denied'} reports failure after peers',
          () async {
        if (missing) {
          db.docs.remove(invitePath);
        } else {
          db.beforeUpdate = (path) {
            if (path == invitePath) {
              throw PlatformException(code: 'permission-denied');
            }
          };
        }
        await expectLater(repo.syncMyCard(profile), throwsA(failure));
        expect(db.updates, hasLength(4));
        for (final peer in peers) {
          expect(db.docs['users/$peer/links/actor']!['name'], profile.name);
        }
        if (missing) expect(db.docs.containsKey(invitePath), isFalse);
        expect(db.docs['users/actor']!['inviteCode'], 'ABCDEF');
      });
    }

    test('missing peer mirror after disconnect is not recreated', () async {
      db.beforeUpdate = (path) {
        if (path == 'users/peer/links/actor') {
          db.docs.remove(path);
          db.docs.remove('users/actor/links/peer');
        }
      };
      await repo.syncMyCard(profile);
      expect(db.updates, hasLength(4));
      expect(db.docs.containsKey('users/peer/links/actor'), isFalse);
    });

    for (final scenario in ['missing', 'changed', 'bad-card']) {
      test('$scenario root cannot propagate supplied profile', () async {
        if (scenario == 'missing') {
          db.docs.remove('users/actor');
        } else if (scenario == 'changed') {
          db.docs['users/actor']!['name'] = 'New canonical';
        } else {
          db.docs['users/actor']!['card'] = {};
        }
        await expectLater(repo.syncMyCard(profile), throwsA(failure));
        expect(db.updates, isEmpty);
        expect(db.queryCount, 0);
      });
    }

    test('root race denied by rules reports failure, still attempts each peer',
        () async {
      db.beforeUpdate = (path) {
        db.docs['users/actor']!['name'] = 'New canonical';
        throw PlatformException(code: 'permission-denied');
      };
      await expectLater(repo.syncMyCard(profile), throwsA(failure));
      expect(db.updates, hasLength(4));
      expect(db.docs['users/actor']!['name'], 'New canonical');
    });

    for (final stage in ['root', 'invite', 'query', 'peer']) {
      test('actor change during $stage stops before next write', () async {
        void change() =>
            identity.auth.currentUser = identity.user(uid: 'other');
        if (stage == 'root') db.beforeRead = (_, __) => change();
        if (stage == 'query') db.beforeQuery = change;
        db.beforeUpdate = (path) {
          if ((stage == 'invite' && path == invitePath) ||
              (stage == 'peer' && path == 'users/peer/links/actor')) {
            change();
            // Scope change wins even when the old request itself failed.
            throw PlatformException(code: 'permission-denied');
          }
        };
        await expectLater(repo.syncMyCard(profile), throwsA(accountChanged));
        expect(
            db.updates.length,
            stage == 'root'
                ? 0
                : stage == 'peer'
                    ? 2
                    : 1);
        expect(db.updates.any((w) => w.path.contains('/other')), isFalse);
      });
    }

    test('signed-out actor fails before any request', () async {
      identity.auth.currentUser = null;
      await expectLater(repo.syncMyCard(profile), throwsA(accountChanged));
      expect(db.reads, isEmpty);
      expect(db.updates, isEmpty);
      expect(db.queryCount, 0);
    });

    test('logout during a successful write stops remaining peer updates',
        () async {
      db.beforeUpdate = (_) => identity.auth.currentUser = null;
      await expectLater(repo.syncMyCard(profile), throwsA(accountChanged));
      expect(db.updates, hasLength(1));
      expect(db.queryCount, 0);
    });

    for (final query in [false, true]) {
      testWidgets('${query ? 'links' : 'root'} read times out after 12 seconds',
          (tester) async {
        final pending = Completer<void>();
        var waiting = false;
        if (query) {
          db.beforeQuery = () {
            waiting = true;
            return pending.future;
          };
        } else {
          db.beforeRead = (_, __) {
            waiting = true;
            return pending.future;
          };
        }
        var finished = false;
        final result = expectLater(repo.syncMyCard(profile), throwsA(failure))
            .then((_) => finished = true);
        await tester.pump();
        expect(db.queryCount, query ? 1 : 0);
        expect(waiting, isTrue);
        expect(finished, isFalse);
        await tester.pump(const Duration(seconds: 11));
        expect(finished, isFalse);
        await tester.pump(const Duration(seconds: 1));
        await result;
        expect(finished, isTrue);
        identity.auth.currentUser = identity.user(uid: 'other');
        pending.complete();
        await tester.pump();
        expect(db.updates, hasLength(query ? 1 : 0));
      });
    }
  });
}
