import 'dart:async';

// Installed Pigeon protocol, with all unmocked native/network calls forbidden.
// ignore: depend_on_referenced_packages
import 'package:cloud_firestore_platform_interface/cloud_firestore_platform_interface.dart'
    as firestore;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/data/birth_date.dart';
import 'package:neowana/data/profile.dart';
import 'package:neowana/data/remote/user_repo.dart';
import 'package:neowana/data/saju_card.dart';

import 'auth_deletion_test_support.dart';
import 'invite_connection_test_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final identity = DeletionMocks();
  final repo = UserRepo();
  late RepoFirestoreMocks db;
  const path = 'users/actor';
  const local = Profile.fromBirthDate(
      name: 'Local', birth: BirthDate(2000, 1, 1), gender: Gender.unspecified);
  final original = {...local.toJson(), 'name': 'Server'};

  setUpAll(identity.install);
  setUp(() => db = RepoFirestoreMocks(identity)..install());

  test('server-only read restores valid, missing and malformed roots',
      () async {
    expect((await repo.fetchProfile('actor')).exists, isFalse);
    db.docs[path] = {
      ...original,
      'profileRevision': 3,
      'inviteCode': 'private'
    };
    final valid = await repo.fetchProfile('actor');
    expect(valid.profile!.name, 'Server');
    expect(valid.revision, 3);
    expect(valid.raw.containsKey('inviteCode'), isFalse);
    db.docs[path] = {...original, 'birth': '2000-02-30T00:00:00.000'};
    final calendar = await repo.fetchProfile('actor');
    expect(calendar.profile!.birth.day, 30);
    expect(calendar.isValid, isFalse);
    expect(calendar.error, isNotNull);
    db.docs[path] = {
      ...original,
      'gender': ['unexpected']
    };
    final malformed = await repo.fetchProfile('actor');
    expect(malformed.raw['gender'], ['unexpected']);
    expect(malformed.profile, isNull);
    expect(malformed.error, isNotNull);
    expect(db.transactions, isEmpty);
  });

  test('transaction writes canonical card, timestamp and merged next revision',
      () async {
    db.docs[path] = {...original, 'profileRevision': 3, 'inviteCode': 'keep'};
    final result = await repo.saveProfile(local,
        expectedUid: 'actor', expectedRevision: 3);
    expect(result.revision, 4);
    final command = db.transactions.single.single;
    expect(command.path, path);
    expect(command.type, InternalTransactionType.set);
    expect(command.option!.merge, isTrue);
    final written = RepoFirestoreMocks.data(command);
    expect(written['card'], SajuCard.of(local).toJson());
    expect(written['profileRevision'], 4);
    expect(written.containsKey('profileUpdatedAt'), isTrue);
    expect(written.containsKey('inviteCode'), isFalse);
    expect(
        written.keys,
        unorderedEquals([
          ...local.toJson().keys,
          'card',
          'profileRevision',
          'profileUpdatedAt'
        ]));
    // The shared Pigeon harness does not simulate set(merge); assert the wire
    // merge flag and absence of unrelated fields rather than its fake store.
  });

  test('new root requires explicit creation; restore never creates', () async {
    await expectLater(
        repo.saveProfile(local, expectedUid: 'actor', expectedRevision: 0),
        throwsA(isA<ProfileConflictException>()));
    expect(db.transactions.expand((writes) => writes), isEmpty);
    final result = await repo.saveProfile(local,
        expectedUid: 'actor', expectedRevision: 0, allowCreate: true);
    expect(result.revision, 1);
  });

  test('same versioned profile/card is a no-op regardless of card key order',
      () async {
    final card = SajuCard.of(local).toJson();
    db.docs[path] = {
      ...local.toJson(),
      'card': {
        'elements': List<int>.of(card['elements'] as List<int>),
        'yearZhi': card['yearZhi'],
        'gan': card['gan'],
        'name': card['name'],
      },
      'profileRevision': 4,
      'inviteCode': 'keep',
    };
    final result = await repo.saveProfile(local,
        expectedUid: 'actor', expectedRevision: 4);
    expect(result.revision, 4);
    expect(result.cardNeedsRepair, isFalse);
    expect(db.transactions.expand((writes) => writes), isEmpty);
    expect(db.docs[path]!['inviteCode'], 'keep');
  });

  for (final brokenCard in [
    null,
    <String, dynamic>{'name': 'stale'}
  ]) {
    test(
        'same profile repairs ${brokenCard == null ? 'missing' : 'stale'} card',
        () async {
      db.docs[path] = {
        ...local.toJson(),
        'profileRevision': 4,
        'card': brokenCard,
      };
      final result = await repo.saveProfile(local,
          expectedUid: 'actor', expectedRevision: 4);
      expect(result.revision, 5);
      expect(result.cardNeedsRepair, isFalse);
      expect(RepoFirestoreMocks.data(db.transactions.single.single)['card'],
          SajuCard.of(local).toJson());
    });
  }

  test('equal legacy profile/card still upgrades revision 0 to 1', () async {
    db.docs[path] = {...local.toJson(), 'card': SajuCard.of(local).toJson()};
    final baseline = await repo.fetchProfile('actor');
    final result = await repo.saveProfile(local,
        expectedUid: 'actor', expectedRevision: 0, expectedRaw: baseline.raw);
    expect(result.revision, 1);
    expect(db.transactions.single, hasLength(1));
  });

  test('card repair removes unknown nested keys without changing root metadata',
      () async {
    final canonical = SajuCard.of(local).toJson();
    db.docs[path] = {
      ...local.toJson(),
      'card': {
        ...canonical,
        'legacyExtra': {'old': true}
      },
      'profileRevision': 4,
      'inviteCode': 'keep',
    };
    final result = await repo.saveProfile(local,
        expectedUid: 'actor', expectedRevision: 4);
    expect(result.revision, 5);
    expect(db.transactions.single.single.type, InternalTransactionType.update);
    expect(db.docs[path]!['card'], canonical);
    expect(db.docs[path]!['inviteCode'], 'keep');
    final unchanged = await repo.saveProfile(local,
        expectedUid: 'actor', expectedRevision: 5);
    expect(unchanged.revision, 5);
    expect(db.transactions.last, isEmpty);
  });

  test('a bounded server read ignores a late result after its deadline',
      () async {
    final release = Completer<void>();
    const channel = BasicMessageChannel<Object?>(
        'dev.flutter.pigeon.cloud_firestore_platform_interface.'
        'FirebaseFirestoreHostApi.documentReferenceGet',
        firestore.PigeonCodec());
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockDecodedMessageHandler(channel, (message) async {
      final request = (message! as List)[1] as firestore.DocumentReferenceRequest;
      expect(request.source, firestore.Source.server);
      expect(request.path, path);
      await release.future;
      return [
        firestore.InternalDocumentSnapshot(
          path: path,
          data: local.toJson(),
          metadata: firestore.InternalSnapshotMetadata(
              hasPendingWrites: false, isFromCache: false),
        ),
      ];
    });
    final bounded = UserRepo(fetchTimeout: Duration.zero);
    await expectLater(
        bounded.fetchProfile('actor'),
        throwsA(isA<FirebaseException>()
            .having((e) => e.code, 'code', 'deadline-exceeded')));
    identity.auth.currentUser = identity.user(uid: 'other');
    release.complete();
    await Future<void>.delayed(Duration.zero);
    expect(db.transactions, isEmpty);
  });

  test('higher revision is a conflict without writes', () async {
    db.docs[path] = {...original, 'profileRevision': 5};
    await expectLater(
        repo.saveProfile(local, expectedUid: 'actor', expectedRevision: 4),
        throwsA(isA<ProfileConflictException>()
            .having((e) => e.remote.revision, 'revision', 5)));
    expect(db.transactions.expand((writes) => writes), isEmpty);
  });

  test('first-profile creation cannot overwrite a concurrently created root',
      () async {
    db.docs[path] = {...original, 'profileRevision': 0};
    await expectLater(
        repo.saveProfile(local,
            expectedUid: 'actor',
            expectedRevision: 0,
            expectedRaw: {},
            allowCreate: true),
        throwsA(isA<ProfileConflictException>()));
    expect(db.transactions.expand((writes) => writes), isEmpty);
  });

  test('legacy upgrade compares full known-field baseline, not only revision 0',
      () async {
    db.docs[path] = original;
    final baseline = await repo.fetchProfile('actor');
    db.docs[path] = {...original, 'birthHour': 11};
    await expectLater(
        repo.saveProfile(local,
            expectedUid: 'actor',
            expectedRevision: 0,
            expectedRaw: baseline.raw),
        throwsA(isA<ProfileConflictException>()));
    expect(db.transactions.expand((writes) => writes), isEmpty);
    final changed = await repo.fetchProfile('actor');
    final result = await repo.saveProfile(local,
        expectedUid: 'actor', expectedRevision: 0, expectedRaw: changed.raw);
    expect(result.revision, 1);
  });

  test('legacy upgrade without raw baseline fails closed', () async {
    db.docs[path] = original;
    await expectLater(
        repo.saveProfile(local, expectedUid: 'actor', expectedRevision: 0),
        throwsA(isA<ProfileConflictException>()));
    expect(db.transactions.expand((writes) => writes), isEmpty);
  });

  test('invalid revision and non-JSON data are not coerced', () async {
    db.docs[path] = {...original, 'profileRevision': '3'};
    final invalid = await repo.fetchProfile('actor');
    expect(invalid.revision, isNull);
    expect(invalid.isValid, isFalse);
    expect(() => RemoteProfile.fingerprint({'name': Object()}),
        throwsFormatException);
    expect(
        RemoteProfile.fingerprint({
          'name': {'b': 2, 'a': 1}
        }),
        RemoteProfile.fingerprint({
          'name': {'a': 1, 'b': 2}
        }));
  });

  test('invalid local profile is rejected before card calculation or I/O',
      () async {
    const invalid = Profile.fromBirthDate(
        name: 'Invalid',
        birth: BirthDate(2000, 2, 30),
        gender: Gender.unspecified);
    await expectLater(
        repo.saveProfile(invalid,
            expectedUid: 'actor', expectedRevision: 0, allowCreate: true),
        throwsFormatException);
    expect(db.reads, isEmpty);
    expect(db.transactionCount, 0);
  });

  for (final transaction in [false, true]) {
    test('UID change during ${transaction ? 'transaction' : 'fetch'} aborts',
        () async {
      db.docs[path] = {...original, 'profileRevision': 2};
      db.beforeRead =
          (_, __) => identity.auth.currentUser = identity.user(uid: 'other');
      await expectLater(
          transaction
              ? repo.saveProfile(local,
                  expectedUid: 'actor', expectedRevision: 2)
              : repo.fetchProfile('actor'),
          throwsA(isA<FirebaseAuthException>()
              .having((e) => e.code, 'code', 'account-changed')));
      expect(db.transactions.expand((writes) => writes), isEmpty);
    });
  }

  test('permission denial is not converted to missing or offline cache',
      () async {
    db.beforeRead =
        (_, __) => throw PlatformException(code: 'permission-denied');
    await expectLater(
        repo.fetchProfile('actor'),
        throwsA(isA<FirebaseException>()
            .having((e) => e.code, 'code', 'permission-denied')));
    expect(db.transactions, isEmpty);
  });
}
