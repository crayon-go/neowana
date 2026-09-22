import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart'
    show FirebaseFirestore, GetOptions, Source, Timestamp;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/data/birth_date.dart';
import 'package:neowana/data/profile.dart';
import 'package:neowana/data/remote/connection_repo.dart';
import 'package:neowana/data/remote/invite_repo.dart';
import 'package:neowana/data/saju_card.dart';

import 'auth_deletion_test_support.dart';
import 'invite_connection_test_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final identity = DeletionMocks();
  final invites = InviteRepo.instance;
  final links = ConnectionRepo.instance;
  late RepoFirestoreMocks db;
  const root = 'connections/actor_peer';
  const own = 'users/actor/links/peer';
  const peer = 'users/peer/links/actor';
  const code = 'GHJKLM';
  final oldStamp = Timestamp(42, 0);
  final newStamp = Timestamp(123, 0);
  const me = Profile.fromBirthDate(
      name: 'Actor', birth: BirthDate(2000, 1, 1), gender: Gender.female);
  const other = Profile.fromBirthDate(
      name: 'Peer', birth: BirthDate(2001, 2, 3), gender: Gender.male);

  Map<String, dynamic> mirror(Profile profile, Timestamp stamp) => {
        'name': profile.name,
        'card': SajuCard.of(profile).toJson(),
        'createdAt': stamp,
      };
  void connected(Timestamp stamp) {
    db.docs[root] = {
      'uids': ['actor', 'peer'],
      'inviteCode': code,
      'createdAt': stamp
    };
    db.docs[own] = mirror(other, stamp);
    db.docs[peer] = mirror(me, stamp);
  }

  Matcher failure(InviteFailure reason) =>
      throwsA(isA<InviteException>().having((e) => e.reason, 'reason', reason));

  Future<LinkPerson> readRow() async =>
      LinkPerson.fromDoc(await FirebaseFirestore.instance
          .doc(own)
          .get(const GetOptions(source: Source.server)))!;

  setUpAll(identity.install);
  setUp(() {
    db = RepoFirestoreMocks(identity)..install();
    db.retryReadConflicts = true;
    db.docs['users/actor'] = {
      ...me.toJson(),
      'card': SajuCard.of(me).toJson(),
      'inviteCode': 'ABCDEF'
    };
    db.docs['inviteCodes/ABCDEF'] = {
      'ownerUid': 'actor',
      'ownerName': me.name,
      'ownerCard': SajuCard.of(me).toJson(),
      'createdAt': oldStamp,
    };
    db.docs['inviteCodes/$code'] = {
      'ownerUid': 'peer',
      'ownerName': other.name,
      'ownerCard': SajuCard.of(other).toJson(),
      'createdAt': oldStamp,
    };
  });

  test(
      'issuance uses root pointer changed before transaction, not stale preflight',
      () async {
    db.docs['users/actor']!.remove('inviteCode');
    db.beforeRead = (path, tx) {
      if (tx && path == 'users/actor') db.docs[path]!['inviteCode'] = 'ABCDEF';
    };
    expect(await invites.ensureMyCode(), 'ABCDEF');
    expect(db.transactions.single.single.path, 'inviteCodes/ABCDEF');
  });

  test('issuance restores missing code at persisted pointer without new code',
      () async {
    db.docs.remove('inviteCodes/ABCDEF');
    expect(await invites.ensureMyCode(), 'ABCDEF');
    expect(db.transactions.single.single.path, 'inviteCodes/ABCDEF');
    expect(db.docs['users/actor']!['inviteCode'], 'ABCDEF');
  });

  test('issuance bounded collisions do not update root pointer', () async {
    db.docs['users/actor']!.remove('inviteCode');
    db.beforeRead = (path, tx) {
      if (tx && path.startsWith('inviteCodes/')) {
        db.docs[path] = {'ownerUid': 'unrelated'};
      }
    };
    await expectLater(invites.ensureMyCode(), throwsA(isA<InviteException>()));
    expect(db.transactionCount, 10);
    expect(db.transactions, everyElement(isEmpty));
    expect(db.docs['users/actor']!.containsKey('inviteCode'), isFalse);
  });

  for (final missing in [false, true]) {
    test('issuance ${missing ? 'missing' : 'invalid'} root has no writes',
        () async {
      if (missing) {
        db.docs.remove('users/actor');
      } else {
        db.docs['users/actor']!['card'] = {};
      }
      await expectLater(
          invites.ensureMyCode(), failure(InviteFailure.profileChanged));
      expect(db.transactions, isEmpty);
    });
  }

  test(
      'same actor/code concurrent calls share one creation and actual generation',
      () async {
    final entered = Completer<void>();
    final release = Completer<void>();
    db.beforeTransactionCommit = (writes) {
      if (writes.length == 3) {
        entered.complete();
        return release.future;
      }
    };
    final first = invites.redeem(code);
    await entered.future;
    final second = invites.redeem(' gh-jklm ');
    release.complete();
    final people = await Future.wait([first, second]);
    expect(
        people.every(
            (person) => person.uid == 'peer' && person.createdAt == newStamp),
        isTrue);
    expect(db.transactions.where((writes) => writes.isNotEmpty), hasLength(1));
    expect(db.batches, isEmpty);
    expect(db.transactionTimeouts, everyElement(20000));
  });

  test(
      'other client wins create: permission denied reconciles current mirrors, not invite cards',
      () async {
    const latest = Profile.fromBirthDate(
        name: 'Current', birth: BirthDate(2004, 4, 4), gender: Gender.male);
    var raced = false;
    db.beforeTransactionCommit = (writes) {
      if (writes.isEmpty || raced) return;
      raced = true;
      connected(newStamp);
      db.docs[own] = mirror(latest, newStamp);
      throw PlatformException(code: 'permission-denied');
    };
    final result = await invites.redeem(code);
    expect(result.name, 'Current');
    expect(result.card.toJson(), SajuCard.of(latest).toJson());
    expect(result.createdAt, newStamp);
    expect(db.transactions.where((writes) => writes.isNotEmpty), hasLength(1));
    expect(db.reads.any((path) => path.endsWith(':users/peer')), isFalse);
  });

  test(
      'existing complete connection is idempotent even with stale valid invite',
      () async {
    connected(oldStamp);
    db.docs['inviteCodes/$code']!['ownerName'] = me.name;
    db.docs['inviteCodes/$code']!['ownerCard'] = SajuCard.of(me).toJson();
    final before = db.docs.toString();
    final result = await invites.redeem(code);
    expect(result.name, other.name);
    expect(result.createdAt, oldStamp);
    expect(db.docs.toString(), before);
    expect(db.transactions, everyElement(isEmpty));
  });

  for (final missing in [root, own, peer]) {
    test('partial missing $missing is actionable and never repaired implicitly',
        () async {
      connected(oldStamp);
      db.docs.remove(missing);
      final before = db.docs.toString();
      await expectLater(
          invites.redeem(code),
          throwsA(isA<InviteException>()
              .having(
                  (e) => e.reason, 'reason', InviteFailure.incompleteConnection)
              .having((e) => e.incompletePeerUid, 'repair uid', 'peer')
              .having(
                  (e) => e.expectedCreatedAt, 'repair generation', oldStamp)));
      expect(db.docs.toString(), before);
      expect(db.transactions, everyElement(isEmpty));
      if (missing == root) {
        expect(
            db.reads.any(
                (path) => path.endsWith(':$peer') || path.endsWith(':$root')),
            isFalse);
      }
    });
  }

  test('peer-only orphan cannot be read privately or silently overwritten',
      () async {
    db.docs[peer] = mirror(me, oldStamp);
    db.beforeTransactionCommit = (writes) {
      if (writes.isNotEmpty) throw PlatformException(code: 'permission-denied');
    };
    await expectLater(
        invites.redeem(code),
        throwsA(isA<InviteException>()
            .having(
                (e) => e.reason, 'reason', InviteFailure.incompleteConnection)
            .having((e) => e.incompletePeerUid, 'repair uid', 'peer')));
    expect(db.docs.containsKey(root), isFalse);
    expect(db.docs[peer]!['createdAt'], oldStamp);
    expect(db.reads.any((path) => path.endsWith(':$peer')), isFalse);
  });

  test('malformed own mirror preserves raw repair stamp without parsing card',
      () async {
    connected(oldStamp);
    db.docs[own]!['card'] = 'invalid';
    await expectLater(
        invites.redeem(code),
        throwsA(isA<InviteException>()
            .having((e) => e.expectedCreatedAt, 'stamp', oldStamp)
            .having((e) => e.safePeerName, 'name', other.name)));
    expect(db.transactions, everyElement(isEmpty));
  });

  for (final field in ['ownerUid', 'ownerName', 'ownerCard']) {
    test('malformed invite $field is typed and has no writes', () async {
      db.docs['inviteCodes/$code']![field] = 123;
      await expectLater(
          invites.redeem(code), failure(InviteFailure.profileChanged));
      expect(db.transactions, isEmpty);
      expect(db.batches, isEmpty);
    });
  }

  test('profile changes after transactional read retry with actual source card',
      () async {
    var changed = false;
    db.beforeTransactionCommit = (writes) {
      if (changed || writes.isEmpty) return;
      changed = true;
      db.docs['users/actor'] = {
        ...other.toJson(),
        'card': SajuCard.of(other).toJson()
      };
    };
    await invites.redeem(code);
    expect(db.docs[peer]!['name'], other.name);
    expect(db.docs[peer]!['card'], SajuCard.of(other).toJson());
    expect(db.transactions.where((writes) => writes.isNotEmpty), hasLength(2));
  });

  test(
      'stale owner source rejected at commit gives actionable error, no fake success',
      () async {
    db.beforeTransactionCommit = (writes) {
      if (writes.isNotEmpty) {
        throw PlatformException(
            code: 'permission-denied', message: 'private raw detail');
      }
    };
    await expectLater(
        invites.redeem(code), failure(InviteFailure.incompleteConnection));
    expect(db.docs.containsKey(root), isFalse);
    expect(db.transactions.where((writes) => writes.isNotEmpty), hasLength(1));
  });

  for (final path in ['users/actor', 'inviteCodes/$code', own, root, peer]) {
    test(
        'redeem account switch during read $path cannot return old-account data',
        () async {
      connected(oldStamp);
      db.beforeRead = (read, _) {
        if (read == path) {
          identity.auth.currentUser = identity.user(uid: 'other');
        }
      };
      await expectLater(
          invites.redeem(code), failure(InviteFailure.accountChanged));
      expect(db.transactions, everyElement(isEmpty));
    });
  }

  test('explicit expected UID blocks a stale UI before all repo operations',
      () async {
    identity.auth.currentUser = identity.user(uid: 'other');
    await expectLater(invites.ensureMyCode(expectedUid: 'actor'),
        failure(InviteFailure.accountChanged));
    await expectLater(invites.redeem(code, expectedUid: 'actor'),
        failure(InviteFailure.accountChanged));
    await expectLater(links.disconnect('peer', expectedUid: 'actor'),
        failure(InviteFailure.accountChanged));
    await expectLater(links.prepareDisconnect('peer', expectedUid: 'actor'),
        failure(InviteFailure.accountChanged));
    expect(db.reads, isEmpty);
    expect(db.queryCount, 0);
  });

  test('old UI generation cannot disconnect an already reconnected pair',
      () async {
    connected(newStamp);
    await expectLater(links.disconnect('peer', expectedCreatedAt: oldStamp),
        failure(InviteFailure.generationChanged));
    expect(db.transactions, isEmpty);
    expect(db.docs[root]!['createdAt'], newStamp);
  });

  test(
      'legacy row raw rejects a reconnect before confirmation; null proof cannot delete',
      () async {
    connected(oldStamp);
    db.docs[own]!.remove('createdAt');
    final row = await readRow();
    expect(row.createdAt, isNull);
    connected(newStamp);
    await expectLater(
        links.prepareDisconnect('peer',
            expectedUid: 'actor',
            expectedCreatedAt: row.createdAt,
            expectedLinkRaw: row.raw),
        failure(InviteFailure.generationChanged));
    await expectLater(
        links.disconnect('peer'), failure(InviteFailure.generationChanged));
    expect(db.transactions, isEmpty);
    expect(db.docs[root]!['createdAt'], newStamp);
  });

  test(
      'LinkPerson raw preserves unknown archived fields and native timestamps immutably',
      () async {
    connected(oldStamp);
    db.docs[own]!['engineBornArchive'] = {
      'unknown': [
        oldStamp,
        {'version': 1}
      ]
    };
    final row = await readRow();
    final archived = row.raw!['engineBornArchive'] as Map;
    expect((archived['unknown'] as List).first, oldStamp);
    expect(() => row.raw!['name'] = 'changed', throwsUnsupportedError);
    expect(() => (archived['unknown'] as List).add(2), throwsUnsupportedError);
    expect(() => ((archived['unknown'] as List).last as Map)['version'] = 2,
        throwsUnsupportedError);
    db.docs[own]!['engineBornArchive'] = {};
    expect((row.raw!['engineBornArchive'] as Map)['unknown'], isNotEmpty);
  });

  test(
      'mismatched T2 root/T1 mirror requires fresh cleanup confirmation, then deletes both',
      () async {
    connected(oldStamp);
    db.docs[root]!['createdAt'] = newStamp;
    await expectLater(
        invites.redeem(code), failure(InviteFailure.incompleteConnection));
    await expectLater(
        links.prepareDisconnect('peer',
            expectedUid: 'actor', expectedCreatedAt: oldStamp),
        failure(InviteFailure.generationChanged));
    final baseline =
        await links.prepareDisconnect('peer', expectedUid: 'actor');
    expect(baseline.connectionCreatedAt, newStamp);
    expect(baseline.ownLinkCreatedAt, oldStamp);
    expect(() => baseline.connectionRaw!['createdAt'] = oldStamp,
        throwsUnsupportedError);
    expect(() => (baseline.ownLinkRaw!['card'] as Map)['name'] = 'changed',
        throwsUnsupportedError);
    expect(db.transactions, everyElement(isEmpty));
    await links.disconnect('peer', baseline: baseline, expectedUid: 'actor');
    expect(db.docs.containsKey(root), isFalse);
    expect(db.docs.containsKey(own), isFalse);
    expect(db.docs.containsKey(peer), isFalse);
  });

  for (final side in [root, own]) {
    test(
        'confirmed broken pair rejects later replacement of $side independently',
        () async {
      connected(oldStamp);
      db.docs[root]!['createdAt'] = newStamp;
      final baseline =
          await links.prepareDisconnect('peer', expectedUid: 'actor');
      db.docs[side]!['createdAt'] = Timestamp(321, 0);
      await expectLater(links.disconnect('peer', baseline: baseline),
          failure(InviteFailure.generationChanged));
      expect(db.transactions, everyElement(isEmpty));
      expect(db.docs.containsKey(root), isTrue);
    });
  }

  test('peer-only cleanup prepares without pretending to read the private peer',
      () async {
    db.docs[peer] = mirror(me, oldStamp);
    db.beforeTransactionCommit = (writes) {
      if (writes.any((write) => write.type == InternalTransactionType.set)) {
        throw PlatformException(code: 'permission-denied');
      }
    };
    await expectLater(
        invites.redeem(code), failure(InviteFailure.incompleteConnection));
    final baseline =
        await links.prepareDisconnect('peer', expectedUid: 'actor');
    expect(baseline.connectionRaw, isNull);
    expect(baseline.ownLinkRaw, isNull);
    await links.disconnect('peer', baseline: baseline);
    expect(db.docs.containsKey(peer), isFalse);
    expect(db.reads.any((path) => path.endsWith(':$peer')), isFalse);
  });

  testWidgets(
      'different confirmed baselines do not join a pending old-generation delete',
      (tester) async {
    connected(oldStamp);
    final firstBaseline =
        await links.prepareDisconnect('peer', expectedUid: 'actor');
    final release = Completer<void>();
    var first = true;
    db.afterTransactionCommit = (_) {
      if (first) {
        first = false;
        return release.future;
      }
    };
    final pending = links.disconnect('peer', baseline: firstBaseline);
    await tester.pump();
    connected(newStamp);
    final secondBaseline =
        await links.prepareDisconnect('peer', expectedUid: 'actor');
    final second = links.disconnect('peer', baseline: secondBaseline);
    await tester.pump();
    await second;
    expect(db.transactionCount, 2);
    expect(db.docs.containsKey(root), isFalse);
    release.complete();
    await tester.pump();
    await pending;
  });

  for (final stage in [
    'ensure-root',
    'redeem-root',
    'redeem-invite',
    'redeem-query',
    'redeem-reconcile',
    'prepare-query',
    'prepare-own',
    'disconnect-query',
    'disconnect-own'
  ]) {
    testWidgets(
        '$stage never-ending preflight releases retry and cannot start late mutation',
        (tester) async {
      if (stage.startsWith('disconnect') || stage.startsWith('prepare')) {
        connected(oldStamp);
      }
      final release = Completer<void>();
      var blocked = false;
      if (stage.endsWith('query') || stage == 'redeem-reconcile') {
        db.beforeQuery = () {
          if (!blocked &&
              (stage != 'redeem-reconcile' || db.transactions.isNotEmpty)) {
            blocked = true;
            return release.future;
          }
        };
      } else {
        final path = stage.endsWith('root')
            ? 'users/actor'
            : stage.endsWith('invite')
                ? 'inviteCodes/$code'
                : own;
        db.beforeRead = (read, tx) {
          if (!tx && read == path && !blocked) {
            blocked = true;
            return release.future;
          }
        };
      }
      Future<Object?> action() {
        if (stage.startsWith('ensure')) return invites.ensureMyCode();
        if (stage.startsWith('redeem')) return invites.redeem(code);
        if (stage.startsWith('prepare')) {
          return links.prepareDisconnect('peer', expectedUid: 'actor');
        }
        return links.disconnect('peer', expectedCreatedAt: oldStamp);
      }

      final first =
          expectLater(action(), failure(InviteFailure.responseUnknown));
      await tester.pump();
      expect(blocked, isTrue);
      final readCount = db.reads.length + db.queryCount;
      await tester.pump(const Duration(seconds: 12));
      await first;
      expect(db.transactions, hasLength(stage == 'redeem-reconcile' ? 1 : 0));
      final retry = action();
      await tester.pump();
      await retry;
      expect(db.reads.length + db.queryCount, greaterThan(readCount));
      final mutations =
          db.transactions.where((writes) => writes.isNotEmpty).length;
      release.complete();
      await tester.pump();
      expect(db.transactions.where((writes) => writes.isNotEmpty),
          hasLength(mutations));
    });
  }

  for (final operation in ['ensure', 'redeem', 'disconnect']) {
    testWidgets(
        '$operation final transaction read completing after deadline emits no write',
        (tester) async {
      if (operation == 'disconnect') connected(oldStamp);
      final release = Completer<void>();
      final path = operation == 'ensure'
          ? 'inviteCodes/ABCDEF'
          : operation == 'redeem'
              ? 'users/actor'
              : own;
      db.beforeRead = (read, tx) {
        if (tx && read == path) return release.future;
      };
      final Future<Object?> pending = operation == 'ensure'
          ? invites.ensureMyCode()
          : operation == 'redeem'
              ? invites.redeem(code)
              : links.disconnect('peer', expectedCreatedAt: oldStamp);
      final result =
          expectLater(pending, failure(InviteFailure.responseUnknown));
      await tester.pump();
      await tester.pump(const Duration(seconds: 12));
      await result;
      release.complete();
      await tester.pump();
      expect(db.transactions, everyElement(isEmpty));
    });
  }

  for (final nativeRetry in [false, true]) {
    test(
        'reconnect during ${nativeRetry ? 'native read-conflict retry' : 'discovery'} never adopts newer generation',
        () async {
      connected(oldStamp);
      var changed = false;
      if (nativeRetry) {
        db.beforeTransactionCommit = (_) {
          if (changed) return;
          changed = true;
          connected(newStamp);
        };
      } else {
        db.beforeRead = (path, tx) {
          if (tx && path == root) connected(newStamp);
        };
      }
      await expectLater(links.disconnect('peer', expectedCreatedAt: oldStamp),
          failure(InviteFailure.generationChanged));
      expect(db.docs[root]!['createdAt'], newStamp);
      expect(db.docs[own]!['createdAt'], newStamp);
      expect(db.docs[peer]!['createdAt'], newStamp);
    });
  }

  test(
      'known root disappearing yields bounded requery, never private missing get again',
      () async {
    connected(oldStamp);
    db.beforeRead = (path, tx) {
      if (tx && path == root) {
        db.docs.remove(root);
        throw PlatformException(code: 'permission-denied');
      }
    };
    await links.disconnect('peer', expectedCreatedAt: oldStamp);
    expect(db.queryCount, 2);
    expect(db.reads.where((path) => path.endsWith(':$root')), hasLength(1));
    expect(db.reads.any((path) => path.endsWith(':$peer')), isFalse);
    expect(db.docs.containsKey(own), isFalse);
    expect(db.docs.containsKey(peer), isFalse);
  });

  test('orphan query missing new root is guarded by own-link transaction read',
      () async {
    db.docs[own] = mirror(other, oldStamp);
    var changed = false;
    db.beforeTransactionCommit = (_) {
      if (changed) return;
      changed = true;
      connected(newStamp);
    };
    await expectLater(links.disconnect('peer', expectedCreatedAt: oldStamp),
        failure(InviteFailure.generationChanged));
    expect(db.docs[root]!['createdAt'], newStamp);
  });

  test(
      'orphan both mirrors absent still reads own missing link; final-root guard blocks race',
      () async {
    db.beforeTransactionCommit = (_) {
      connected(newStamp);
      throw PlatformException(code: 'permission-denied');
    };
    final baseline =
        await links.prepareDisconnect('peer', expectedUid: 'actor');
    await expectLater(links.disconnect('peer', baseline: baseline),
        failure(InviteFailure.generationChanged));
    expect(db.reads, contains('tx1:$own'));
    expect(db.docs[root]!['createdAt'], newStamp);
  });

  test('legacy raw fingerprint changes fail closed without deleting newer pair',
      () async {
    connected(oldStamp);
    db.docs[root]!.remove('createdAt');
    db.docs[own]!.remove('createdAt');
    final baseline =
        await links.prepareDisconnect('peer', expectedUid: 'actor');
    db.beforeRead = (path, tx) {
      if (tx && path == own) db.docs[own]!['legacyExtra'] = 'changed';
    };
    await expectLater(links.disconnect('peer', baseline: baseline),
        failure(InviteFailure.generationChanged));
    expect(db.docs.containsKey(root), isTrue);
    expect(db.transactions, everyElement(isEmpty));
  });

  test('complete disconnect followed by explicit redeem reconnects normally',
      () async {
    connected(oldStamp);
    await links.disconnect('peer', expectedCreatedAt: oldStamp);
    final result = await invites.redeem(code);
    expect(result.createdAt, newStamp);
    expect(db.docs[root]!['createdAt'], newStamp);
  });

  for (var state = 0; state < 8; state++) {
    test(
        'disconnect safely cleans partial state bitmask $state without peer reads',
        () async {
      connected(oldStamp);
      if (state & 1 == 0) db.docs.remove(root);
      if (state & 2 == 0) db.docs.remove(own);
      if (state & 4 == 0) db.docs.remove(peer);
      final baseline =
          await links.prepareDisconnect('peer', expectedUid: 'actor');
      await links.disconnect('peer', baseline: baseline);
      expect(db.docs.containsKey(root), isFalse);
      expect(db.docs.containsKey(own), isFalse);
      expect(db.docs.containsKey(peer), isFalse);
      expect(db.reads.any((path) => path.endsWith(':$peer')), isFalse);
    });
  }

  for (final stage in ['query', 'own', 'connection']) {
    test('disconnect account switch during $stage preserves every document',
        () async {
      connected(oldStamp);
      void change() => identity.auth.currentUser = identity.user(uid: 'other');
      if (stage == 'query') db.beforeQuery = change;
      db.beforeRead = (path, tx) {
        if ((stage == 'own' && path == own) ||
            (stage == 'connection' && tx && path == root)) {
          change();
        }
      };
      await expectLater(links.disconnect('peer', expectedCreatedAt: oldStamp),
          failure(InviteFailure.accountChanged));
      expect(db.transactions, everyElement(isEmpty));
      expect(db.docs.containsKey(root), isTrue);
    });
  }

  for (final operation in ['ensure', 'redeem', 'disconnect']) {
    testWidgets(
        '$operation timeout then retry shares native request until late acknowledgement',
        (tester) async {
      if (operation == 'disconnect') connected(oldStamp);
      if (operation == 'ensure') {
        db.docs['users/actor']!.remove('inviteCode');
        db.docs.remove('inviteCodes/ABCDEF');
      }
      final release = Completer<void>();
      var waiting = false;
      db.afterTransactionCommit = (writes) async {
        if (writes.isEmpty) return;
        waiting = true;
        await release.future;
      };
      Future<Object?> action() => switch (operation) {
            'ensure' => invites.ensureMyCode(),
            'redeem' => invites.redeem(code),
            _ => links.disconnect('peer', expectedCreatedAt: oldStamp),
          };
      final first =
          expectLater(action(), failure(InviteFailure.responseUnknown));
      await tester.pump();
      expect(waiting, isTrue);
      await tester.pump(const Duration(seconds: 12));
      await first;
      final count = db.transactionCount;
      final retry = operation == 'redeem'
          ? expectLater(action(), failure(InviteFailure.responseUnknown))
          : action();
      await tester.pump();
      expect(db.transactionCount, count);
      release.complete();
      await tester.pump();
      await retry;
      if (operation == 'redeem') {
        expect((await invites.redeem(code)).createdAt, newStamp);
      }
      expect(
          db.transactions.where((writes) => writes.isNotEmpty), hasLength(1));
      expect(db.transactionTimeouts, everyElement(20000));
    });
  }

  testWidgets(
      'late disconnect rejection after timeout never automatically replays delete',
      (tester) async {
    connected(oldStamp);
    final release = Completer<void>();
    db.beforeTransactionCommit = (_) async {
      await release.future;
      throw PlatformException(code: 'permission-denied');
    };
    final first = expectLater(
        links.disconnect('peer', expectedCreatedAt: oldStamp),
        failure(InviteFailure.responseUnknown));
    await tester.pump();
    await tester.pump(const Duration(seconds: 12));
    await first;
    final retry = expectLater(
        links.disconnect('peer', expectedCreatedAt: oldStamp),
        failure(InviteFailure.responseUnknown));
    release.complete();
    await tester.pump();
    await retry;
    expect(db.queryCount, 1);
    expect(db.transactionCount, 1);
    expect(db.docs[root]!['createdAt'], oldStamp);
  });

  testWidgets(
      'ensure slow transaction read expires and cannot emit late writes',
      (tester) async {
    final release = Completer<void>();
    db.beforeRead = (path, tx) {
      if (tx && path == 'users/actor') return release.future;
    };
    final first = expectLater(
        invites.ensureMyCode(), failure(InviteFailure.responseUnknown));
    await tester.pump();
    await tester.pump(const Duration(seconds: 12));
    await first;
    db.beforeRead = null;
    final retry = invites.ensureMyCode();
    await tester.pump();
    expect(db.transactionCount, 2);
    release.complete();
    await tester.pump();
    await retry;
    expect(db.transactions.where((writes) => writes.isNotEmpty), hasLength(1));
  });
}
