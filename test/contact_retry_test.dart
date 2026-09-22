import 'dart:async';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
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
  final p = Profile(
      name: 'First', birth: DateTime(1990, 1, 1), gender: Gender.unspecified);
  final changed = Profile(
      name: 'Changed', birth: DateTime(1990, 1, 1), gender: Gender.female);
  late ContactMutationMocks db;
  late RecordPreferencesFake disk;
  const path = 'users/actor/contacts/stable';
  Future<ContactWriteResult> add([Profile? value]) =>
      repo.add(value ?? p, creationId: 'stable', expectedUid: 'actor');
  Future<ContactOutbox> box() => repo.pendingFor('actor');
  Map<String, dynamic> active(int version, [Profile? value]) => {
        ...(value ?? p).toJson(),
        'contactVersion': version,
        'mutationId': 'other-$version',
        'creationId': 'stable',
        'contactDeleted': false,
      };
  ManualContact base(int version, {Map<String, dynamic>? raw}) =>
      ManualContact(id: 'stable', profile: p, version: version, raw: raw);
  final unconfirmed = throwsA(isA<ContactUnconfirmedException>());
  final conflict = throwsA(isA<ContactConflictException>());
  final switched = throwsA(isA<FirebaseAuthException>()
      .having((e) => e.code, 'code', 'account-changed'));
  setUpAll(identity.install);
  setUp(() {
    db = ContactMutationMocks(identity)..install();
    disk = RecordPreferencesFake({})..install();
  });

  test('allocation has no dispatch; create journals before native write',
      () async {
    final id = repo.allocateCreateId('actor');
    expect(id, matches(r'^[A-Za-z0-9]{20}$'));
    expect(db.transactionCount, 0);
    expect(disk.writes, isEmpty);
    db.beforeDispatch = () async {
      final persisted = jsonDecode((await disk
          .persisted(ContactOutbox.storageKey('actor'))) as String) as List;
      expect(persisted.single['contactId'], 'stable');
      expect(persisted.single['profile'], p.toJson());
    };
    expect((await add()).status, ContactWriteStatus.applied);
    expect(db.docs[path]!['contactVersion'], 1);
    expect(db.docs[path]!['creationId'], 'stable');
    expect((await box()).pending, isEmpty);
  });

  for (final throws in [false, true]) {
    test(
        'local ${throws ? 'throw' : 'false'} dispatches zero Firestore requests',
        () async {
      disk.beforeWrite = (_, __) {
        if (throws) throw StateError('disk');
        return false;
      };
      await expectLater(add(), throwsA(isA<ContactLocalException>()));
      expect(db.transactionCount, 0);
      expect(db.writes, isEmpty);
      expect((await box()).pending, isEmpty);
    });
  }

  test('unknown error restart retries exact operation ID at same target',
      () async {
    db.failCommit = true;
    await expectLater(add(), unconfirmed);
    final original = (await box()).pending.single;
    disk.install();
    final restored = (await box()).pending.single;
    expect(restored.toJson(), original.toJson());
    db.failCommit = false;
    await repo.retryPending(restored, expectedUid: 'actor');
    expect(db.docs, hasLength(1));
    expect(db.docs[path]!['mutationId'], original.id);
    expect(db.writes, hasLength(1));
  });

  test(
      'changed pending text/kind keeps original; unchanged retry reuses receipt ID',
      () async {
    db.failCommit = true;
    await expectLater(add(), unconfirmed);
    final original = (await box()).pending.single;
    await expectLater(add(changed), throwsA(isA<ContactPendingException>()));
    await expectLater(
        repo.remove('stable',
            expectedBase: base(0, raw: p.toJson()), expectedUid: 'actor'),
        throwsA(isA<ContactPendingException>()));
    expect((await box()).pending.single.toJson(), original.toJson());
    expect(db.transactionCount, 1);
    db.failCommit = false;
    await add();
    expect(db.docs[path]!['mutationId'], original.id);
  });

  test(
      'same creation ID and payload resolves without overwrite after local ack loss',
      () async {
    var writes = 0;
    disk.beforeWrite = (_, __) => ++writes != 2;
    await expectLater(add(), unconfirmed);
    final op = (await box()).pending.single;
    expect(db.docs[path]!['mutationId'], op.id);
    disk.beforeWrite = null;
    expect((await repo.retryPending(op, expectedUid: 'actor')).status,
        ContactWriteStatus.alreadyApplied);
    expect(db.writes, hasLength(1));
    expect((await add()).status, ContactWriteStatus.alreadyApplied);
    expect(db.writes, hasLength(1));
  });

  test(
      'creationId match does not overwrite later edit, even equal profile at newer version',
      () async {
    db.docs[path] = active(2);
    await expectLater(add(), conflict);
    final op = (await box()).pending.single;
    expect(db.writes, isEmpty);
    expect((await repo.resolveConflict(op, expectedUid: 'actor')).status,
        ContactWriteStatus.conflict);
    expect((await box()).pending, isEmpty);
  });

  test(
      'legacy update compares exact absent fields, uses update and preserves unknown data',
      () async {
    final raw = p.toJson()..remove('leapMonth');
    db.docs[path] = {
      ...raw,
      'backup': {'secret': 'preserved'}
    };
    final result = await repo.update('stable', changed,
        expectedBase: base(0, raw: raw), expectedUid: 'actor');
    expect(result.status, ContactWriteStatus.applied);
    expect(db.docs[path]!['backup'], {'secret': 'preserved'});
    expect(db.docs[path]!['contactVersion'], 1);
    expect(db.docs[path]!['creationId'], isNull);
    expect(db.docs[path]!['name'], changed.name);
  });

  test(
      'legacy normalized profile cannot substitute for original source fingerprint',
      () async {
    final raw = p.toJson()..remove('leapMonth');
    db.docs[path] = raw;
    await expectLater(
        repo.update('stable', changed,
            expectedBase: base(0, raw: p.toJson()), expectedUid: 'actor'),
        conflict);
    final op = (await box()).pending.single;
    expect(db.writes, isEmpty);
    await repo.resolveConflict(op, expectedUid: 'actor');
    expect((await box()).pending, isEmpty);
    expect(db.docs[path]!['contactVersion'], 1);
    expect(contactSource(db.docs[path]!), raw);
    expect(db.docs[path]!['mutationId'], isNot(op.id));
  });

  test(
      'version conflict and changed base remain durable until proven keep-server',
      () async {
    db.docs[path] = active(3, changed);
    await expectLater(
        repo.update('stable', changed,
            expectedBase: base(1), expectedUid: 'actor'),
        conflict);
    final op = (await box()).pending.single;
    await expectLater(
        repo.update('stable', p, expectedBase: base(3), expectedUid: 'actor'),
        throwsA(isA<ContactPendingException>()));
    await repo.resolveConflict(op, expectedUid: 'actor');
    expect((await box()).pending, isEmpty);
    expect(db.docs[path], active(3, changed));
    expect(db.writes, isEmpty);
  });

  test(
      'applied update then other device edit is conflict, not receipt overwrite',
      () async {
    db.docs[path] = active(1);
    var writes = 0;
    disk.beforeWrite = (_, __) => ++writes != 2;
    await expectLater(
        repo.update('stable', changed,
            expectedBase: base(1), expectedUid: 'actor'),
        unconfirmed);
    final op = (await box()).pending.single;
    disk.beforeWrite = null;
    db.docs[path] = active(3);
    await expectLater(repo.retryPending(op, expectedUid: 'actor'), conflict);
    expect(db.writes, hasLength(1));
    expect(db.docs[path]!['name'], p.name);
  });

  test('update receipt after acknowledgement failure avoids duplicate mutation',
      () async {
    db.docs[path] = active(1);
    var commits = 0;
    disk.beforeWrite = (_, __) => ++commits != 2;
    await expectLater(
        repo.update('stable', changed,
            expectedBase: base(1), expectedUid: 'actor'),
        unconfirmed);
    final op = (await box()).pending.single;
    disk.beforeWrite = null;
    expect((await repo.retryPending(op, expectedUid: 'actor')).status,
        ContactWriteStatus.alreadyApplied);
    expect(db.writes, hasLength(1));
    expect(db.docs[path]!['contactVersion'], 2);
  });

  test(
      'legacy resolution failure retains original; successful fence blocks old raw CAS',
      () async {
    db.docs[path] = changed.toJson();
    await expectLater(
        repo.update('stable', changed,
            expectedBase: base(0, raw: p.toJson()), expectedUid: 'actor'),
        conflict);
    final op = (await box()).pending.single;
    db.failCommit = true;
    await expectLater(
        repo.resolveConflict(op, expectedUid: 'actor'), unconfirmed);
    expect((await box()).pending.single.toJson(), op.toJson());
    db.failCommit = false;
    await repo.resolveConflict(op, expectedUid: 'actor');
    db.docs[path]!
        .addAll(p.toJson()); // Content reversion cannot undo the version fence.
    await (await box()).put(op);
    await expectLater(repo.retryPending(op, expectedUid: 'actor'), conflict);
    expect(db.writes, hasLength(1));
  });

  test(
      'resolution cannot discard an unknown operation whose CAS could still apply',
      () async {
    db.failCommit = true;
    await expectLater(add(), unconfirmed);
    final op = (await box()).pending.single;
    db.failCommit = false;
    await expectLater(repo.resolveConflict(op, expectedUid: 'actor'), conflict);
    expect((await box()).pending.single.id, op.id);
    expect(db.writes, isEmpty);
  });

  test('foreign retry cannot dispatch or alter either account journal',
      () async {
    db.failCommit = true;
    await expectLater(add(), unconfirmed);
    final op = (await box()).pending.single;
    identity.auth.currentUser = identity.user(uid: 'B');
    await expectLater(
        repo.retryPending(op, expectedUid: 'B'), throwsArgumentError);
    expect(db.transactionCount, 1);
    expect((await box()).pending.single.id, op.id);
    expect((await repo.pendingFor('B')).pending, isEmpty);
  });

  test(
      'delete erases all profile and unknown backup fields; create retry cannot resurrect',
      () async {
    db.docs[path] = {
      ...active(2),
      'unknownBackup': {'name': 'private'}
    };
    await repo.remove('stable', expectedBase: base(2), expectedUid: 'actor');
    expect(db.docs[path]!.keys.toSet(), {
      'contactVersion',
      'mutationId',
      'creationId',
      'contactDeleted',
      'deletedAt'
    });
    expect(db.docs[path]!['contactVersion'], 3);
    expect(db.docs[path]!['deletedAt'], 'SERVER_TIMESTAMP');
    expect((await add()).status, ContactWriteStatus.superseded);
    expect(db.writes, hasLength(1));
    expect((await box()).pending, isEmpty);
  });

  test(
      'remove missing creates privacy marker; missing update never creates document',
      () async {
    expect(
        (await repo.update('stable', changed,
                expectedBase: base(1), expectedUid: 'actor'))
            .status,
        ContactWriteStatus.superseded);
    expect(db.docs, isEmpty);
    await repo.remove('stable', expectedBase: base(1), expectedUid: 'actor');
    expect(db.docs[path]!['contactVersion'], 1);
    expect(db.docs[path]!['creationId'], isNull);
    expect((await add()).status, ContactWriteStatus.superseded);
    expect(db.writes, hasLength(1));
  });

  test('delete conflict never erases concurrent edits', () async {
    db.docs[path] = active(2, changed);
    await expectLater(
        repo.remove('stable', expectedBase: base(1), expectedUid: 'actor'),
        conflict);
    expect(db.docs[path], active(2, changed));
    expect(db.writes, isEmpty);
  });

  test('malformed journal does not dispatch or overwrite raw', () async {
    final raw = jsonEncode([
      {'bad': 'profile'}
    ]);
    disk = RecordPreferencesFake({ContactOutbox.storageKey('actor'): raw})
      ..install();
    await expectLater(add(), throwsA(isA<ContactLocalException>()));
    expect(db.transactionCount, 0);
    expect(disk.writes, isEmpty);
    expect(await disk.persisted(ContactOutbox.storageKey('actor')), raw);
  });

  test('UID switch before dispatch retains A journal and sends nothing',
      () async {
    disk.beforeWrite = (_, __) {
      identity.auth.currentUser = identity.user(uid: 'B');
      return true;
    };
    await expectLater(add(), switched);
    expect((await box()).pending, hasLength(1));
    expect((await repo.pendingFor('B')).pending, isEmpty);
    expect(db.transactionCount, 0);
  });

  test('UID switch during read prevents commit and retains A journal',
      () async {
    db.beforeRead = (_) {
      identity.auth.currentUser = identity.user(uid: 'B');
    };
    await expectLater(add(), switched);
    expect(db.writes, isEmpty);
    expect((await box()).pending, hasLength(1));
  });

  test('UID switch after commit only acknowledges A, notifies no B observer',
      () async {
    final b = await repo.pendingFor('B');
    var notifications = 0;
    b.changes.addListener(() {
      notifications++;
    });
    db.afterCommit = () {
      identity.auth.currentUser = identity.user(uid: 'B');
    };
    await expectLater(add(), switched);
    expect(db.writes, hasLength(1));
    expect((await box()).pending, isEmpty);
    expect(notifications, 0);
  });

  test(
      'initial wrong account, bad target and absent legacy source dispatch nothing',
      () async {
    identity.auth.currentUser = identity.user(uid: 'B');
    await expectLater(add(), switched);
    identity.auth.currentUser = identity.user();
    await expectLater(repo.add(p, creationId: 'bad/id', expectedUid: 'actor'),
        throwsFormatException);
    expect(
        () =>
            repo.remove('stable', expectedBase: base(0), expectedUid: 'actor'),
        throwsArgumentError);
    expect(db.transactionCount, 0);
  });

  testWidgets(
      '12s timeout is unconfirmed; repeated wait shares late native commit',
      (tester) async {
    final gate = Completer<void>();
    db.beforeCommit = () => gate.future;
    final first = expectLater(add(), unconfirmed);
    for (var i = 0; i < 20; i++) {
      await tester.pump();
    }
    expect(db.transactionCount, 1);
    await tester.pump(const Duration(seconds: 12));
    await first;
    final journal = await box();
    final op = journal.pending.single;
    await expectLater(
        repo.resolveConflict(op, expectedUid: 'actor'), unconfirmed);
    final retry = repo.retryPending(op, expectedUid: 'actor');
    for (var i = 0; i < 10; i++) {
      await tester.pump();
    }
    expect(db.transactionCount, 1);
    expect(journal.pending.single.id, op.id);
    gate.complete();
    for (var i = 0; i < 20; i++) {
      await tester.pump();
    }
    expect((await retry).status, ContactWriteStatus.applied);
    expect(db.writes, hasLength(1));
    expect(journal.pending, isEmpty);
  });

  testWidgets('late timeout commit after account switch cleans A only',
      (tester) async {
    final gate = Completer<void>();
    db.afterCommit = () => gate.future;
    final first = expectLater(add(), unconfirmed);
    for (var i = 0; i < 20; i++) {
      await tester.pump();
    }
    await tester.pump(const Duration(seconds: 12));
    await first;
    identity.auth.currentUser = identity.user(uid: 'B');
    final b = await repo.pendingFor('B');
    var notifications = 0;
    b.changes.addListener(() {
      notifications++;
    });
    gate.complete();
    for (var i = 0; i < 20; i++) {
      await tester.pump();
    }
    expect((await box()).pending, isEmpty);
    expect(b.pending, isEmpty);
    expect(notifications, 0);
  });

  test('import uses deterministic ID and bounded 20s transaction', () async {
    await repo.importPartners([p, p], expectedUid: 'actor');
    expect(db.writes, hasLength(1));
    expect(db.writes.single.path, matches(r'/contacts/import_[0-9a-f]{64}$'));
  });
}
