import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/data/profile.dart';
import 'package:neowana/data/remote/contact_repo.dart';

import 'auth_deletion_test_support.dart';
import 'contact_mutation_test_support.dart';
import 'record_test_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final identity = DeletionMocks();
  final repo = ContactRepo.instance;
  final profile = Profile(
      name: 'Fixed', birth: DateTime(1990, 1, 2), gender: Gender.unspecified);
  final other = Profile(
      name: 'Other', birth: DateTime(1991, 2, 3), gender: Gender.female);
  const path = 'users/actor/contacts/broken';
  late ContactMutationMocks db;
  late RecordPreferencesFake disk;
  Map<String, dynamic> source() => {...profile.toJson(), 'birth': 'not-a-date'};
  Future<ContactOutbox> box() => repo.pendingFor('actor');
  Future<ContactWriteResult> repair(Map<String, dynamic> raw,
          {int version = 0, Profile? replacement}) =>
      repo.repair('broken', replacement ?? profile,
          expectedRaw: raw, expectedVersion: version, expectedUid: 'actor');
  Future<ContactWriteResult> remove(Map<String, dynamic> raw,
          {int version = 0}) =>
      repo.removeUnreadable('broken',
          expectedRaw: raw, expectedVersion: version, expectedUid: 'actor');
  final conflict = throwsA(isA<ContactConflictException>());
  final unconfirmed = throwsA(isA<ContactUnconfirmedException>());

  setUpAll(identity.install);
  setUp(() {
    db = ContactMutationMocks(identity)..install();
    disk = RecordPreferencesFake({})..install();
  });

  for (final (label, fields) in [
    ('calendar', {'birth': '1990-02-30'}),
    ('syntax', {'birth': 'broken'}),
    ('primitive name', {'name': 12}),
  ]) {
    test(
        'repair $label retains actual server raw and removes poisoned top-level fields',
        () async {
      final raw = {
        ...profile.toJson(),
        ...fields,
        'profileRevision': 'bad',
        'profileUpdatedAt': false,
        'card': 'bad',
        'unknown': {
          'nested': [Timestamp(12, 34), const GeoPoint(1, 2), double.nan]
        }
      };
      db.docs[path] = raw;
      // Unknown fields are backed up from the transaction, not the caller's copy.
      db.beforeRead = (_) {
        db.docs[path] = {...raw, 'lateUnknown': 'server-only'};
      };
      expect((await repair(raw)).status, ContactWriteStatus.applied);
      final data = db.docs[path]!;
      expect(contactSource(data), profile.toJson());
      expect(data.keys.toSet(), {
        ...profile.toJson().keys,
        'contactVersion',
        'mutationId',
        'creationId',
        'contactDeleted',
        'contactRecovery'
      });
      expect(data['contactVersion'], 1);
      expect(data['creationId'], isNull);
      expect(
          sameContactData((data['contactRecovery'] as List).single,
              {...raw, 'lateUnknown': 'server-only'}),
          isTrue);
      expect((await box()).pending, isEmpty);
    });
  }

  test(
      'repair preserves valid creation metadata while backing up malformed profile',
      () async {
    final raw = {
      ...source(),
      'contactVersion': 4,
      'creationId': 'broken',
      'mutationId': 'old',
      'contactDeleted': false
    };
    db.docs[path] = raw;
    await repair(raw, version: 4);
    expect(db.docs[path]!['creationId'], 'broken');
    expect(db.docs[path]!['contactVersion'], 5);
    expect((db.docs[path]!['contactRecovery'] as List).single, raw);
  });

  test(
      'repair restart retains exact operation ID, raw selection and replacement',
      () async {
    final raw = {...source(), 'opaqueTimestamp': Timestamp(1, 0)};
    db.docs[path] = raw;
    db.failCommit = true;
    await expectLater(repair(raw), unconfirmed);
    final op = (await box()).pending.single;
    expect(op.kind, ContactOpKind.repair);
    expect(op.expectedRaw, contactSource(raw));
    expect(op.label, '지인 정보 복구 결과 확인');
    expect(op.toJson().toString(), isNot(contains('opaqueTimestamp')));
    disk.install();
    final restored = (await box()).pending.single;
    expect(restored.toJson(), op.toJson());
    db.failCommit = false;
    await repo.retryPending(restored, expectedUid: 'actor');
    expect(db.docs[path]!['mutationId'], op.id);
    expect(db.writes, hasLength(1));
  });

  test(
      'lost local acknowledgement retries receipt without another backup or mutation',
      () async {
    final raw = source();
    db.docs[path] = raw;
    var writes = 0;
    disk.beforeWrite = (_, __) => ++writes != 2;
    await expectLater(repair(raw), unconfirmed);
    final op = (await box()).pending.single;
    disk.beforeWrite = null;
    disk.install();
    expect(
        (await repo.retryPending((await box()).pending.single,
                expectedUid: 'actor'))
            .status,
        ContactWriteStatus.alreadyApplied);
    expect(db.docs[path]!['mutationId'], op.id);
    expect(db.docs[path]!['contactRecovery'], hasLength(1));
    expect(db.writes, hasLength(1));
  });

  test(
      'same pending repair reuses ID; changed replacement/base/kind cannot overwrite journal',
      () async {
    final raw = source();
    db.docs[path] = raw;
    db.failCommit = true;
    await expectLater(repair(raw), unconfirmed);
    final op = (await box()).pending.single;
    await expectLater(repair(raw, replacement: other),
        throwsA(isA<ContactPendingException>()));
    await expectLater(
        repair(raw, version: 1), throwsA(isA<ContactPendingException>()));
    await expectLater(repair({...raw, 'birth': 'another'}),
        throwsA(isA<ContactPendingException>()));
    await expectLater(remove(raw), throwsA(isA<ContactPendingException>()));
    expect((await box()).pending.single.toJson(), op.toJson());
    expect(db.transactionCount, 1);
    db.failCommit = false;
    await repair(raw);
    expect(db.docs[path]!['mutationId'], op.id);
  });

  for (final version in [0, 2]) {
    test(
        'repair compares selected raw at version $version without overwriting other edits',
        () async {
      final raw = {...source(), if (version > 0) 'contactVersion': version};
      db.docs[path] = {...raw, 'name': 'concurrent'};
      await expectLater(repair(raw, version: version), conflict);
      expect(db.docs[path]!['name'], 'concurrent');
      expect(db.writes, isEmpty);
      expect((await box()).pending, hasLength(1));
    });
  }

  test('repair version mismatch does not mutate even when raw matches',
      () async {
    final raw = {...source(), 'contactVersion': 2};
    db.docs[path] = raw;
    await expectLater(repair(raw, version: 1), conflict);
    expect(db.writes, isEmpty);
  });

  test('successive repairs retain flat immutable prior snapshots', () async {
    final original = source();
    db.docs[path] = original;
    await repair(original);
    final second = {
      ...db.docs[path]!,
      'birth': 'bad-again',
      'contactVersion': 2,
      'mutationId': 'other'
    };
    db.docs[path] = second;
    await repair(second, version: 2);
    final copies = db.docs[path]!['contactRecovery'] as List;
    expect(copies, hasLength(2));
    expect(copies.first, original);
    expect(copies.last,
        Map<String, dynamic>.of(second)..remove('contactRecovery'));
    expect(
        copies.every((entry) => !(entry as Map).containsKey('contactRecovery')),
        isTrue);
  });

  test('full recovery deduplicates deeply equal SDK-valued current snapshot',
      () async {
    final original = {
      ...source(),
      'unknown': [
        Timestamp(1, 2),
        const GeoPoint(3, 4),
        {'n': double.nan}
      ]
    };
    final reordered = {
      for (final key in original.keys.toList().reversed) key: original[key]
    };
    db.docs[path] = {
      ...original,
      'contactRecovery': [
        {'first': true},
        reordered,
        {'third': true}
      ]
    };
    expect(contactRecoveryCanAppend(db.docs[path]!), isTrue);
    await repair(db.docs[path]!);
    expect(db.docs[path]!['contactRecovery'], hasLength(3));
    expect(
        sameContactData(
            (db.docs[path]!['contactRecovery'] as List)[1], original),
        isTrue);
  });

  for (final (label, recovery) in [
    (
      'full',
      [
        {'one': 1},
        {'two': 2},
        {'three': 3}
      ]
    ),
    ('oversized', [{}, {}, {}, {}]),
    ('null', null),
    ('map', {'old': 'bad'}),
    ('primitive entry', ['not-a-map']),
    (
      'nested recovery',
      [
        {'contactRecovery': []}
      ]
    ),
  ]) {
    test(
        '$label recovery preflight rejects before journal or dispatch without blocking delete',
        () async {
      final raw = {...source(), 'contactRecovery': recovery};
      db.docs[path] = raw;
      expect(contactRecoveryCanAppend(raw), isFalse);
      await expectLater(repair(raw), throwsA(isA<ContactLocalException>()));
      expect(sameContactData(db.docs[path], raw), isTrue);
      expect(db.writes, isEmpty);
      expect(db.transactionCount, 0);
      expect(disk.writes, isEmpty);
      expect((await box()).pending, isEmpty);
      await remove(raw);
      expect(db.docs[path]!['contactDeleted'], isTrue);
    });
  }

  test('recovery helper is pure and accepts absent or available capacity', () {
    final raw = source();
    expect(contactRecoveryCanAppend(raw), isTrue);
    expect(raw.containsKey('contactRecovery'), isFalse);
    final prior = [
      {'first': Timestamp(1, 2)},
      {'second': const GeoPoint(1, 2)}
    ];
    final withRecovery = {...raw, 'contactRecovery': prior};
    expect(contactRecoveryCanAppend(withRecovery), isTrue);
    expect(identical(withRecovery['contactRecovery'], prior), isTrue);
    expect(prior, hasLength(2));
  });

  for (final version in [0, 2]) {
    for (final recovery in [
      null,
      {'bad': 'shape'},
      [{}, {}, {}]
    ]) {
      test(
          'old pending repair version $version with $recovery fences intact raw then permits delete',
          () async {
        final raw = {
          ...source(),
          'name': 123,
          'profileRevision': 'bad',
          'unknown': {'sdk': Timestamp(1, 2)},
          'contactRecovery': recovery,
          if (version > 0) 'contactVersion': version
        };
        db.docs[path] = raw;
        final op = ContactOp(
            uid: 'actor',
            id: 'old-pending',
            contactId: 'broken',
            kind: ContactOpKind.repair,
            profile: profile.toJson(),
            expectedVersion: version,
            expectedRaw: contactSource(raw));
        await (await box()).put(op);
        disk.install(); // Pending records from before preflight was introduced.
        await expectLater(
            repo.retryPending((await box()).pending.single,
                expectedUid: 'actor'),
            conflict);
        expect(db.writes, isEmpty);
        final result = await repo.resolveConflict(op, expectedUid: 'actor');
        expect(result.status, ContactWriteStatus.conflict);
        final fenced = db.docs[path]!;
        expect(fenced['contactVersion'], version + 1);
        expect(fenced['mutationId'], isNot(op.id));
        expect(
            sameContactData(fenced, {
              ...raw,
              'contactVersion': version + 1,
              'mutationId': fenced['mutationId'],
              'creationId': null,
              'contactDeleted': false
            }),
            isTrue);
        expect((await box()).pending, isEmpty);
        await remove(fenced, version: version + 1);
        expect(db.docs[path]!['contactDeleted'], isTrue);
        expect(db.docs[path]!.containsKey('contactRecovery'), isFalse);
      });
    }
  }

  test(
      'recovery changed after preflight is kept and fenced on explicit resolution',
      () async {
    final raw = source();
    db.docs[path] = raw;
    db.beforeRead = (_) {
      db.docs[path] = {
        ...raw,
        'contactRecovery': [
          {'one': 1},
          {'two': 2},
          {'three': 3}
        ]
      };
    };
    await expectLater(repair(raw), conflict);
    final op = (await box()).pending.single;
    final changed = db.docs[path]!;
    expect(db.writes, isEmpty);
    db.beforeRead = null;
    await repo.resolveConflict(op, expectedUid: 'actor');
    expect(db.docs[path]!['contactRecovery'], changed['contactRecovery']);
    expect(contactSource(db.docs[path]!), contactSource(raw));
    expect(db.docs[path]!['contactVersion'], 1);
    expect((await box()).pending, isEmpty);
  });

  for (final kind in [
    ContactOpKind.update,
    ContactOpKind.delete,
    ContactOpKind.repair
  ]) {
    test(
        'keep-server fences still-applicable $kind without applying its payload',
        () async {
      final raw = {
        ...profile.toJson(),
        'contactVersion': 4,
        'creationId': 'broken',
        'contactDeleted': false,
        'mutationId': 'before'
      };
      db.docs[path] = raw;
      final op = ContactOp(
          uid: 'actor',
          id: 'pending',
          contactId: 'broken',
          kind: kind,
          profile: kind == ContactOpKind.delete ? null : other.toJson(),
          expectedVersion: 4,
          expectedRaw: contactSource(raw));
      await (await box()).put(op);
      await repo.resolveConflict(op, expectedUid: 'actor');
      expect(contactSource(db.docs[path]!), profile.toJson());
      expect(db.docs[path]!['contactDeleted'], isFalse);
      expect(db.docs[path]!['creationId'], 'broken');
      expect(db.docs[path]!['contactVersion'], 5);
      expect(db.docs[path]!.containsKey('contactRecovery'), isFalse);
      expect((await box()).pending, isEmpty);
      await (await box()).put(op);
      await expectLater(repo.retryPending(op, expectedUid: 'actor'), conflict);
      expect(db.writes, hasLength(1));
    });

    test('missing $kind keep-server is not proof for cancellation', () async {
      final op = ContactOp(
          uid: 'actor',
          id: 'pending',
          contactId: 'broken',
          kind: kind,
          profile: kind == ContactOpKind.delete ? null : profile.toJson(),
          expectedVersion: 0,
          expectedRaw: contactSource(source()));
      await (await box()).put(op);
      await expectLater(
          repo.resolveConflict(op, expectedUid: 'actor'), conflict);
      expect((await box()).pending.single.id, op.id);
      expect(db.writes, isEmpty);
    });
  }

  for (final fields in [
    {'creationId': 'other'},
    {'creationId': 12},
    {'contactVersion': '1'},
    {'contactVersion': null},
    {'contactVersion': -1},
    {'contactDeleted': 'false'},
    {'contactDeleted': null},
  ]) {
    test('malformed lifecycle metadata $fields cannot be repaired', () async {
      final raw = {...source(), ...fields};
      db.docs[path] = raw;
      await expectLater(repair(raw), conflict);
      expect(db.writes, isEmpty);
      expect(db.docs[path], raw);
      final op = (await box()).pending.single;
      await expectLater(
          repo.resolveConflict(op, expectedUid: 'actor'), conflict);
      expect((await box()).pending.single.id, op.id);
      expect(db.writes, isEmpty);
    });
  }

  for (final deleted in [false, true]) {
    test(
        '${deleted ? 'deleted' : 'missing'} repair is acknowledged superseded, never recreated',
        () async {
      if (deleted) {
        db.docs[path] = {
          'contactVersion': 1,
          'creationId': null,
          'contactDeleted': true,
          'mutationId': 'deleted',
          'deletedAt': Timestamp(10, 0)
        };
      }
      expect((await repair(source())).status, ContactWriteStatus.superseded);
      expect(db.writes, isEmpty);
      expect((await box()).pending, isEmpty);
      expect(db.docs.containsKey(path), deleted);
    });
  }

  test(
      'raw delete handles bad profile and invalid recovery, erases everything but marker',
      () async {
    final raw = {
      ...source(),
      'name': 123,
      'profileRevision': false,
      'contactVersion': 3,
      'contactRecovery': {
        'broken': [profile.toJson()]
      },
      'unknown': const GeoPoint(1, 2)
    };
    db.docs[path] = raw;
    await remove(raw, version: 3);
    expect(db.docs[path]!.keys.toSet(), {
      'contactVersion',
      'mutationId',
      'creationId',
      'contactDeleted',
      'deletedAt'
    });
    expect(db.docs[path]!['contactVersion'], 4);
  });

  test(
      'raw legacy delete CAS rejects source changes, missing raw delete makes marker',
      () async {
    final raw = source();
    db.docs[path] = {...raw, 'name': 'changed'};
    await expectLater(remove(raw), conflict);
    expect(db.writes, isEmpty);
    db.docs.remove(path);
    final op = (await box()).pending.single;
    await repo.retryPending(op, expectedUid: 'actor');
    expect(db.docs[path]!['contactDeleted'], true);
    expect(db.docs[path]!['contactVersion'], 1);
  });

  for (final value in [Timestamp(1, 2), const GeoPoint(3, 4)]) {
    test(
        'non-JSON selected source $value fails closed before persistence or dispatch',
        () async {
      final raw = {...source(), 'birth': value};
      db.docs[path] = raw;
      await expectLater(repair(raw), throwsFormatException);
      expect(() => remove(raw), throwsFormatException);
      expect(db.transactionCount, 0);
      expect(disk.writes, isEmpty);
    });
  }

  for (final throws in [false, true]) {
    test(
        'repair local persist ${throws ? 'throw' : 'false'} sends no native request',
        () async {
      disk.beforeWrite = (_, __) {
        if (throws) throw StateError('disk');
        return false;
      };
      await expectLater(
          repair(source()), throwsA(isA<ContactLocalException>()));
      expect(db.transactionCount, 0);
    });
  }

  testWidgets(
      'late repair timeout shares one native future and one recovery snapshot',
      (tester) async {
    final raw = source();
    db.docs[path] = raw;
    final gate = Completer<void>();
    db.beforeCommit = () => gate.future;
    final first = expectLater(repair(raw), unconfirmed);
    for (var i = 0; i < 20; i++) {
      await tester.pump();
    }
    await tester.pump(const Duration(seconds: 12));
    await first;
    final op = (await box()).pending.single;
    await expectLater(
        repo.resolveConflict(op, expectedUid: 'actor'), unconfirmed);
    expect((await box()).pending.single.id, op.id);
    expect(db.writes, isEmpty);
    final retry = repo.retryPending(op, expectedUid: 'actor');
    for (var i = 0; i < 10; i++) {
      await tester.pump();
    }
    expect(db.transactionCount, 1);
    gate.complete();
    for (var i = 0; i < 20; i++) {
      await tester.pump();
    }
    expect((await retry).status, ContactWriteStatus.applied);
    expect(db.docs[path]!['contactRecovery'], hasLength(1));
    expect(db.writes, hasLength(1));
  });
}
