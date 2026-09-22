import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/data/birth_date.dart';
import 'package:neowana/data/profile.dart';
import 'package:neowana/data/remote/contact_repo.dart';

import 'auth_deletion_test_support.dart';
import 'contact_import_test_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final identity = DeletionMocks();
  late ContactImportMocks db;
  const first = Profile.fromBirthDate(
      name: 'First', birth: BirthDate(1990, 1, 2), gender: Gender.unspecified);
  const second = Profile.fromBirthDate(
      name: 'Second', birth: BirthDate(1992, 3, 4), gender: Gender.female);
  final accountChanged = throwsA(isA<FirebaseAuthException>()
      .having((e) => e.code, 'code', 'account-changed'));

  Future<void> import(List<Profile> profiles) =>
      ContactRepo.instance.importPartners(profiles, expectedUid: 'actor');

  setUpAll(identity.install);
  setUp(() => db = ContactImportMocks(identity)..install());

  test(
      'partial commit then failure retries to two distinct docs without overwrite',
      () async {
    db.failCommitNumber = 2;
    await expectLater(
        import([first, second]),
        throwsA(isA<FirebaseException>()
            .having((e) => e.code, 'code', 'unavailable')));
    expect(db.docs, hasLength(1));
    expect(db.commits, hasLength(1));
    final firstPath = db.commits.single;
    final edited = {...second.toJson(), 'name': 'User edited', 'birthHour': 18};
    db.docs[firstPath] = edited;

    db.failCommitNumber = null;
    await import([first, second]);
    expect(db.docs, hasLength(2));
    expect(db.commits.toSet(), hasLength(2));
    expect(db.commits, hasLength(2));
    expect(db.docs[firstPath], edited);
    expect(db.docs[db.commits.last], second.toJson());

    await import([first, second]);
    expect(db.commits, hasLength(2));
    expect(db.docs[firstPath], edited);
  });

  test('same array duplicates and trimmed identity write only once', () async {
    const variant = Profile.fromBirthDate(
      name: ' First ',
      birth: BirthDate(1990, 1, 2),
      gender: Gender.male,
      birthHour: 12,
      birthTimeNeedsReview: true,
    );
    await import([first, first, variant]);
    expect(db.commits, hasLength(1));
    expect(db.docs.values.single, first.toJson());
    final digest = sha256
        .convert(utf8.encode(jsonEncode(['First', '19900102', false, false])));
    expect(db.commits.single, 'users/actor/contacts/import_$digest');
    expect(db.commits.single, isNot(contains(first.name)));
    expect(db.commits.single, isNot(contains(first.birth.dateKey)));
  });

  test('name, raw date, lunar and leap month are distinct identity fields',
      () async {
    final profiles = [
      for (final (name, birth, lunar, leap) in [
        ('Same', const BirthDate(2023, 2, 1), false, false),
        ('Other', const BirthDate(2023, 2, 1), false, false),
        ('Same', const BirthDate(2023, 2, 2), false, false),
        ('Same', const BirthDate(2023, 2, 1), true, false),
        ('Same', const BirthDate(2023, 2, 1), true, true),
      ])
        Profile.fromBirthDate(
            name: name,
            birth: birth,
            gender: Gender.unspecified,
            lunar: lunar,
            leapMonth: leap),
    ];
    await import(profiles);
    expect(db.docs, hasLength(5));
    expect(db.commits.toSet(), hasLength(5));
    await import(profiles.reversed.toList());
    expect(db.commits, hasLength(5));
  });

  test('blank legacy compatibility names remain valid and deduplicate',
      () async {
    const blank = Profile.fromBirthDate(
        name: '', birth: BirthDate(1990, 1, 2), gender: Gender.unspecified);
    const whitespace = Profile.fromBirthDate(
        name: '  ', birth: BirthDate(1990, 1, 2), gender: Gender.unspecified);
    expect(blank.isValid, isTrue);
    await import([blank, whitespace]);
    expect(db.commits, hasLength(1));
    expect(db.docs.values.single, blank.toJson());
  });

  for (final (label, invalid) in [
    (
      'calendar date',
      const Profile.fromBirthDate(
          name: '', birth: BirthDate(1990, 2, 30), gender: Gender.unspecified)
    ),
    (
      'hour',
      const Profile.fromBirthDate(
          name: '',
          birth: BirthDate(1990, 1, 2),
          gender: Gender.unspecified,
          birthHour: 24)
    ),
    (
      'name length',
      const Profile.fromBirthDate(
          name: '1234567890123',
          birth: BirthDate(1990, 1, 2),
          gender: Gender.unspecified)
    ),
    (
      'leap month',
      const Profile.fromBirthDate(
          name: '',
          birth: BirthDate(1990, 1, 2),
          gender: Gender.unspecified,
          leapMonth: true)
    ),
    (
      'future birth',
      const Profile.fromBirthDate(
          name: '', birth: BirthDate(9999, 1, 2), gender: Gender.unspecified)
    ),
  ]) {
    test('valid first then invalid $label causes no reads or writes', () async {
      await expectLater(import([first, invalid]), throwsFormatException);
      expect(db.transactionCount, 0);
      expect(db.reads, isEmpty);
      expect(db.commits, isEmpty);
      expect(db.docs, isEmpty);
    });
  }

  for (final signedOut in [false, true]) {
    test('initial ${signedOut ? 'signout' : 'uid mismatch'} does not dispatch',
        () async {
      identity.auth.currentUser =
          signedOut ? null : identity.user(uid: 'other');
      await expectLater(import([first, second]), accountChanged);
      expect(db.transactionCount, 0);
      expect(db.commits, isEmpty);
    });
  }

  test('uid change before transaction callback prevents reads and writes',
      () async {
    db.beforeAttempt =
        () => identity.auth.currentUser = identity.user(uid: 'other');
    await expectLater(import([first, second]), accountChanged);
    expect(db.transactionCount, 1);
    expect(db.reads, isEmpty);
    expect(db.commits, isEmpty);
  });

  for (final exists in [false, true]) {
    test(
        'uid change during ${exists ? 'existing' : 'missing'} read stops import',
        () async {
      db.beforeRead = (path) {
        if (exists) db.docs[path] = second.toJson();
        identity.auth.currentUser = identity.user(uid: 'other');
      };
      await expectLater(import([first, second]), accountChanged);
      expect(db.transactionCount, 1);
      expect(db.reads, hasLength(1));
      expect(db.commits, isEmpty);
      if (exists) expect(db.docs.values.single, second.toJson());
    });
  }

  for (final finalCommit in [false, true]) {
    test(
        'uid change after ${finalCommit ? 'final' : 'first'} commit rejects completion',
        () async {
      db.afterCommit =
          () => identity.auth.currentUser = identity.user(uid: 'other');
      await expectLater(
          import(finalCommit ? [first] : [first, second]), accountChanged);
      expect(db.transactionCount, 1);
      expect(db.commits, hasLength(1));
      expect(db.docs.values.single, first.toJson());
    });
  }

  test('input list is snapshotted before validation and awaits', () async {
    final profiles = [first, second];
    db.beforeRead = (_) => profiles.clear();
    await import(profiles);
    expect(db.docs, hasLength(2));
    expect(db.commits, hasLength(2));
  });

  test('legacy random documents are not migrated or modified', () async {
    db.docs['users/actor/contacts/legacy-random'] = first.toJson();
    await import([first]);
    expect(db.docs, hasLength(2));
    expect(db.docs['users/actor/contacts/legacy-random'], first.toJson());
    expect(db.commits, hasLength(1));
  });

  test('empty input makes no Firestore request', () async {
    await import([]);
    expect(db.transactionCount, 0);
    expect(db.commits, isEmpty);
  });
}
