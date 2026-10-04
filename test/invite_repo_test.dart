import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/prefs.dart';
import 'package:neowana/core/profile_session.dart';
import 'package:neowana/data/birth_date.dart';
import 'package:neowana/data/profile.dart';
import 'package:neowana/data/remote/invite_repo.dart';
import 'package:neowana/data/saju_card.dart';
import 'package:neowana/screens/inyeon/invite_screen.dart';
import 'package:neowana/screens/profile_gate.dart';
import 'package:neowana/widgets/mascot.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'invite_connection_test_support.dart';
import 'inyeon_directory_test_support.dart' show DirectoryIdentity;

// A previously verified session can outlive a failed/deleted server root.
class _InviteSession extends ProfileSession {
  _InviteSession(this.savedProfile);
  final Profile savedProfile;
  @override
  String get uid => 'actor';
  @override
  bool get canUseSocial => savedProfile.isValid;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final identity = DirectoryIdentity();
  final repo = InviteRepo.instance;
  const stale = Profile.fromBirthDate(
      name: 'Old props',
      birth: BirthDate(1990, 1, 1),
      gender: Gender.unspecified);
  const canonical = Profile.fromBirthDate(
      name: 'Canonical', birth: BirthDate(2001, 3, 4), gender: Gender.female);
  const existingCode = 'ABCDEF';
  const peerCode = 'GHJKLM';
  late RepoFirestoreMocks db;

  Map<String, dynamic> root({bool code = true}) => {
        ...canonical.toJson(),
        'card': SajuCard.of(canonical).toJson(),
        if (code) 'inviteCode': existingCode,
      };
  Map<String, dynamic> invite(String uid) => {
        'ownerUid': uid,
        'ownerName': stale.name,
        'ownerCard': SajuCard.of(stale).toJson(),
        'createdAt': Timestamp(42, 0),
      };
  Future<String> ensure() => repo.ensureMyCode();

  Future<void> mountInvite(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    await Prefs.init();
    await Prefs.instance.activateAccount('actor');
    final session = _InviteSession(canonical);
    addTearDown(session.dispose);
    await tester.pumpWidget(ProfileSessionScope(
      session: session,
      child: const MaterialApp(home: InviteScreen(profile: stale)),
    ));
    await tester.pumpAndSettle();
  }

  setUpAll(identity.install);
  tearDownAll(() => identity.auth.changes.close());
  setUp(() {
    db = RepoFirestoreMocks(identity)..install();
    db.docs['users/actor'] = root();
    db.docs['inviteCodes/$existingCode'] = invite('actor');
    db.docs['inviteCodes/$peerCode'] = invite('peer');
  });

  test(
      'transaction re-reads user and returns intervening winner, updates canonical snapshot only',
      () async {
    db.docs['users/actor'] = root(code: false);
    db.beforeRead = (path, tx) {
      if (tx && path == 'users/actor') db.docs[path] = root();
    };
    expect(await ensure(), existingCode);
    expect(db.reads, [
      'get:users/actor',
      'tx1:users/actor',
      'tx1:inviteCodes/$existingCode'
    ]);
    final write = db.transactions.single.single;
    expect(write.type, InternalTransactionType.update);
    expect(write.path, 'inviteCodes/$existingCode');
    expect(RepoFirestoreMocks.data(write), {
      'ownerName': canonical.name,
      'ownerCard': SajuCard.of(canonical).toJson(),
    });
    expect(db.docs[write.path]!['createdAt'], Timestamp(42, 0));
  });

  test('missing root requires explicit profile creation without any writes',
      () async {
    db.docs.remove('users/actor');
    final before = Map.of(db.docs);
    await expectLater(
        ensure(),
        throwsA(isA<InviteException>()
            .having((e) => e.message, 'message', startsWith('프로필을 먼저'))));
    expect(db.reads, ['get:users/actor']);
    expect(db.transactionCount, 0);
    expect(db.batches, isEmpty);
    expect(db.updates, isEmpty);
    expect(db.docs, before);
  });

  test('issuance uses intervening root without overwriting it', () async {
    db.docs['users/actor'] = root(code: false);
    db.beforeRead = (path, tx) {
      if (tx && path == 'users/actor') db.docs[path] = root();
    };
    expect(await ensure(), existingCode);
    expect(db.transactions.single.single.path, 'inviteCodes/$existingCode');
    expect(db.docs['users/actor'], root());
  });

  test('missing existing invite is recreated without changing user pointer',
      () async {
    db.docs.remove('inviteCodes/$existingCode');
    expect(await ensure(), existingCode);
    final write = db.transactions.single.single;
    expect(write.type, InternalTransactionType.set);
    expect(write.path, 'inviteCodes/$existingCode');
    expect(RepoFirestoreMocks.data(write).keys,
        unorderedEquals(['ownerUid', 'ownerName', 'ownerCard', 'createdAt']));
    expect(db.docs[write.path]!['ownerName'], canonical.name);
    expect(db.docs[write.path]!['ownerCard'], SajuCard.of(canonical).toJson());
    expect(db.docs[write.path]!['createdAt'], Timestamp(123, 0));
  });

  for (final exhausted in [false, true]) {
    test(
        'collision ${exhausted ? 'stops after ten' : 'retries then succeeds'} without partial writes',
        () async {
      db.docs['users/actor'] = root(code: false);
      var candidates = 0;
      db.beforeRead = (path, tx) {
        if (!tx || !path.startsWith('inviteCodes/')) return;
        candidates++;
        if (exhausted || candidates <= 2) {
          db.docs[path] = invite('unrelated');
        } else {
          // Do not rely on secure random producing distinct candidates.
          db.docs.remove(path);
        }
      };
      if (exhausted) {
        await expectLater(ensure(), throwsA(isA<InviteException>()));
        expect(db.transactionCount, 10);
        expect(db.docs['users/actor']!.containsKey('inviteCode'), isFalse);
      } else {
        final code = await ensure();
        expect(db.transactionCount, 3);
        expect(db.docs['users/actor']!['inviteCode'], code);
      }
      expect(db.transactions.take(exhausted ? 10 : 2), everyElement(isEmpty));
      expect(db.results, [
        for (var i = 0; i < (exhausted ? 10 : 2); i++)
          InternalTransactionResult.failure,
        if (!exhausted) InternalTransactionResult.success,
      ]);
    });
  }

  test('existing code owned by someone else fails without retry or overwrite',
      () async {
    db.docs['inviteCodes/$existingCode'] = invite('unrelated');
    await expectLater(ensure(), throwsA(isA<InviteException>()));
    expect(db.transactionCount, 1);
    expect(db.transactions.single, isEmpty);
    expect(db.docs['inviteCodes/$existingCode']!['ownerUid'], 'unrelated');
  });

  for (final code in ['permission-denied', 'unavailable']) {
    test('ensure sanitizes $code without collision retry', () async {
      db.beforeRead = (path, tx) {
        if (tx && path.startsWith('inviteCodes/')) {
          throw PlatformException(code: code);
        }
      };
      await expectLater(
          ensure(),
          throwsA(isA<InviteException>().having(
              (e) => e.reason,
              'reason',
              code == 'permission-denied'
                  ? InviteFailure.profileChanged
                  : InviteFailure.responseUnknown)));
      expect(db.transactionCount, 1);
      expect(db.transactions.single, isEmpty);
    });
  }

  test('actor change during user transaction read prevents invite writes',
      () async {
    db.beforeRead = (path, tx) {
      if (tx && path == 'users/actor') {
        identity.auth.currentUser = identity.user(uid: 'other');
      }
    };
    await expectLater(ensure(), throwsA(isA<InviteException>()));
    expect(db.reads, ['get:users/actor', 'tx1:users/actor']);
    expect(db.transactions.single, isEmpty);
  });

  for (final initialRead in [true, false]) {
    test(
        'actor change during ${initialRead ? 'initial get' : 'invite transaction read'} aborts without mutation',
        () async {
      final before = {
        for (final entry in db.docs.entries)
          entry.key: Map<String, dynamic>.from(entry.value),
      };
      final changedAt =
          initialRead ? 'users/actor' : 'inviteCodes/$existingCode';
      db.beforeRead = (path, tx) {
        if (tx != initialRead && path == changedAt) {
          identity.auth.currentUser = identity.user(uid: 'other');
        }
      };

      await expectLater(ensure(), throwsA(isA<InviteException>()));

      expect(identity.auth.currentUser!.uid, 'other');
      expect(db.reads, [
        'get:users/actor',
        if (!initialRead) 'tx1:users/actor',
        if (!initialRead) 'tx1:inviteCodes/$existingCode',
      ]);
      expect(db.transactionCount, initialRead ? 0 : 1);
      expect(db.results, [if (!initialRead) InternalTransactionResult.failure]);
      expect(db.transactions, everyElement(isEmpty));
      expect(db.batches, isEmpty);
      expect(db.updates, isEmpty);
      expect(db.docs, before);
    });
  }

  test(
      'redeem writes current transactional cards then returns committed mirror',
      () async {
    const latest = Profile.fromBirthDate(
        name: 'Latest', birth: BirthDate(2002, 5, 6), gender: Gender.female);
    db.beforeRead = (path, tx) {
      if (tx && path == 'users/actor') {
        db.docs[path] = {
          ...root(),
          ...latest.toJson(),
          'card': SajuCard.of(latest).toJson(),
        };
      }
    };
    final owner = await repo.redeem(' gh-jklm ');
    expect(owner.uid, 'peer');
    expect(db.reads, [
      'get:users/actor',
      'get:inviteCodes/$peerCode',
      'tx1:users/actor/links/peer',
      'tx1:inviteCodes/$peerCode',
      'tx1:users/actor',
      'tx2:users/actor/links/peer',
      'tx2:connections/actor_peer',
      'tx2:users/peer/links/actor',
    ]);
    final writes = db.transactions.first;
    expect(writes.map((w) => w.path), [
      'connections/actor_peer',
      'users/actor/links/peer',
      'users/peer/links/actor'
    ]);
    expect(
        writes.map((w) => w.type), everyElement(InternalTransactionType.set));
    final mine = RepoFirestoreMocks.data(writes.last);
    expect(mine['name'], latest.name);
    expect(mine['card'], SajuCard.of(latest).toJson());
    expect(mine.keys, unorderedEquals(['name', 'card', 'createdAt']));
    expect(db.docs['connections/actor_peer']!['uids'], ['actor', 'peer']);
    expect(db.docs['connections/actor_peer']!['inviteCode'], peerCode);
  });

  for (final scenario in [
    'invalid',
    'missing',
    'self',
    'already-linked',
    'actor-changed'
  ]) {
    test('redeem $scenario never submits connection batch', () async {
      var code = peerCode;
      if (scenario == 'invalid') code = 'ABC123';
      if (scenario == 'missing') db.docs.remove('inviteCodes/$peerCode');
      if (scenario == 'self') code = existingCode;
      if (scenario == 'already-linked') db.docs['users/actor/links/peer'] = {};
      if (scenario == 'actor-changed') {
        db.beforeRead = (path, tx) {
          if (path == 'users/actor/links/peer') {
            identity.auth.currentUser = identity.user(uid: 'other');
          }
        };
      }
      await expectLater(repo.redeem(code), throwsA(isA<InviteException>()));
      expect(db.batches, isEmpty);
      if (scenario == 'invalid') expect(db.reads, isEmpty);
    });
  }

  test('redeem permission denied reconciles without resubmitting creation',
      () async {
    db.beforeTransactionCommit =
        (_) => throw PlatformException(code: 'permission-denied');
    await expectLater(repo.redeem(peerCode), throwsA(isA<InviteException>()));
    expect(db.transactions.where((writes) => writes.isNotEmpty), hasLength(1));
    expect(db.docs.containsKey('connections/actor_peer'), isFalse);
  });

  test('redeem unavailable commit is explicitly unconfirmed', () async {
    db.beforeTransactionCommit =
        (_) => throw PlatformException(code: 'unavailable');
    await expectLater(
        repo.redeem(peerCode),
        throwsA(isA<InviteException>()
            .having((e) => e.reason, 'reason', InviteFailure.responseUnknown)));
    expect(db.transactions, hasLength(1));
  });

  test('root disappears before issuance transaction: no retry or invite write',
      () async {
    db.beforeRead = (path, tx) {
      if (tx && path == 'users/actor') db.docs.remove(path);
    };
    await expectLater(ensure(), throwsA(isA<InviteException>()));
    expect(db.transactionCount, 1);
    expect(db.transactions.single, isEmpty);
  });

  testWidgets('invite screen failed load offers retry and then shows code',
      (tester) async {
    db.beforeRead = (path, tx) => throw PlatformException(code: 'unavailable');
    await mountInvite(tester);
    final retry = find.widgetWithText(OutlinedButton, '다시 시도');
    expect(retry, findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    db.beforeRead = null;
    await tester.tap(retry);
    await tester.pumpAndSettle();
    expect(retry, findsNothing);
    expect(
        find.byWidgetPredicate((widget) =>
            widget is Semantics && widget.properties.label == '내 초대코드 ABCDEF'),
        findsOneWidget);
    for (final character in existingCode.split('')) {
      expect(find.text(character), findsOneWidget);
    }
    expect(db.transactions.single.single.path, 'inviteCodes/$existingCode');
    expect(tester.takeException(), isNull);
  });

  testWidgets('missing server profile never uploads invite screen props',
      (tester) async {
    db.docs.remove('users/actor');
    final before = Map.of(db.docs);
    await mountInvite(tester);
    expect(find.text(keepWords('프로필을 먼저 입력하고 저장해 주세요.')), findsOneWidget);
    expect(db.transactionCount, 0);
    expect(db.batches, isEmpty);
    expect(db.updates, isEmpty);
    expect(db.docs, before);
  });

  test('redeem missing root stops after server read without any write',
      () async {
    db.docs.remove('users/actor');
    await expectLater(
        repo.redeem(peerCode),
        throwsA(isA<InviteException>()
            .having((e) => e.message, 'message', startsWith('프로필을 먼저'))));
    expect(db.reads, ['get:users/actor']);
    expect(db.transactionCount, 0);
    expect(db.batches, isEmpty);
    expect(db.updates, isEmpty);
  });
}
