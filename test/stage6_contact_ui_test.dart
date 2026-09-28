import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/prefs.dart';
import 'package:neowana/data/birth_date.dart';
import 'package:neowana/data/profile.dart';
import 'package:neowana/data/remote/connection_repo.dart';
import 'package:neowana/data/remote/contact_repo.dart';
import 'package:neowana/data/saju_card.dart';
import 'package:neowana/screens/inyeon/friend_map_screen.dart';
import 'package:neowana/screens/inyeon/map_screen.dart';
import 'package:neowana/screens/inyeon/person_input_sheet.dart';
import 'package:neowana/widgets/birth_input.dart';
import 'package:neowana/widgets/contact_pending_panel.dart';
import 'package:neowana/widgets/contact_ui.dart';
import 'package:neowana/widgets/inyeon_map_view.dart';
import 'package:neowana/widgets/person_read_issue_tile.dart';

import 'contact_mutation_test_support.dart';
import 'inyeon_directory_test_support.dart';
import 'record_test_support.dart';
import 'stage6_ui_test_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final identity = DirectoryIdentity();
  final repo = ContactRepo.instance;
  final person = directoryPerson('비공개지인');
  late ContactMutationMocks db;
  late RecordPreferencesFake disk;
  late Stage6Session session;

  setUpAll(identity.install);
  tearDownAll(() => identity.auth.changes.close());
  setUp(() async {
    db = ContactMutationMocks(identity)..install();
    disk = RecordPreferencesFake({})..install();
    await Prefs.init();
    await Prefs.instance.activateAccount('actor');
    await Prefs.instance.saveProfile(directoryMe, needsSync: false);
    session = Stage6Session();
    addTearDown(session.dispose);
  });

  Future<void> openSheet(WidgetTester tester,
      {required Future<ContactWriteResult> Function(Profile) save,
      ValueChanged<Profile?>? closed,
      Profile? initial}) async {
    await mountStage6(
        tester,
        session,
        Builder(
            builder: (context) => TextButton(
                onPressed: () async {
                  final result = await showPersonInputSheet(context,
                      initial: initial ?? person,
                      expectedUid: 'actor',
                      onContactSave: save);
                  closed?.call(result);
                },
                child: const Text('입력 열기'))));
    await tester.tap(find.text('입력 열기'));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String text) async {
    final target = find.text(text).last;
    await tester.ensureVisible(target);
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  testWidgets(
      'reopened journal is read-only offline and hidden for changed auth',
      (tester) async {
    final box = await repo.pendingFor('actor');
    final op = ContactOp(
        uid: 'actor',
        id: 'request',
        contactId: 'stable',
        kind: ContactOpKind.create,
        profile: person.toJson());
    await box.put(op);
    disk.install();
    expect(identical(await repo.pendingFor('actor'), box), isFalse);
    session.enabled = false;
    await mountStage6(tester, session,
        const SingleChildScrollView(child: ContactPendingPanel(uid: 'actor')));
    await tester.pumpAndSettle();
    expect(find.text('저장 결과 확인이 필요한 요청 1건'), findsOneWidget);
    expect(find.text(person.name), findsOneWidget);
    expect(tester.widget<OutlinedButton>(find.byType(OutlinedButton)).onPressed,
        isNull);
    expect(db.transactionCount, 0);
    identity.auth.currentUser = identity.user(uid: 'other');
    identity.auth.changes.add(identity.auth.currentUser);
    await tester.pumpAndSettle();
    expect(find.text(person.name), findsNothing);
    expect(find.text('저장 결과 확인이 필요한 요청 1건'), findsNothing);
    expect((await repo.pendingFor('actor')).pending.single.id, op.id);
  });

  testWidgets(
      'pending panel checks existing receipt after reopen without duplicate',
      (tester) async {
    var count = 0;
    disk.beforeWrite =
        (key, _) => key != ContactOutbox.storageKey('actor') || ++count != 2;
    await tester.runAsync(() async {
      await expectLater(
          repo.add(person, creationId: 'stable', expectedUid: 'actor'),
          throwsA(isA<ContactUnconfirmedException>()));
    });
    final original = (await repo.pendingFor('actor')).pending.single;
    disk.beforeWrite = null;
    disk.install();
    await mountStage6(tester, session,
        const SingleChildScrollView(child: ContactPendingPanel(uid: 'actor')));
    await tester.pumpAndSettle();
    expect(db.writes, hasLength(1));
    await tap(tester, '저장 결과 다시 확인');
    expect(db.writes, hasLength(1));
    expect(db.docs['users/actor/contacts/stable']!['mutationId'], original.id);
    expect((await repo.pendingFor('actor')).pending, isEmpty);
    expect(find.byKey(ValueKey('pending-${original.id}')), findsNothing);
    expect(find.text('저장 결과를 확인했어요.'), findsOneWidget);
  });

  testWidgets(
      'unknown save freezes draft and exact retry closes only on confirmation',
      (tester) async {
    db.failCommit = true;
    var closed = false;
    Profile? saved;
    var callbacks = 0;
    final id = repo.allocateCreateId('actor');
    expect(db.transactionCount, 0);
    await openSheet(tester, save: (profile) {
      callbacks++;
      return repo.add(profile, creationId: id, expectedUid: 'actor');
    }, closed: (profile) {
      closed = true;
      saved = profile;
    });
    await tap(tester, '저장');
    expect(closed, isFalse);
    expect(find.textContaining('저장 결과가 아직 확인되지'), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
        person.name);
    final op = (await repo.pendingFor('actor')).pending.single;
    db.failCommit = false;
    await tap(tester, '저장 결과 다시 확인');
    expect(closed, isTrue);
    expect(saved!.toJson(), person.toJson());
    expect(callbacks, 1);
    expect(db.writes, hasLength(1));
    expect(db.docs['users/actor/contacts/$id']!['mutationId'], op.id);
  });

  testWidgets('different pending payload never reports current draft as saved',
      (tester) async {
    final box = await repo.pendingFor('actor');
    await box.put(ContactOp(
        uid: 'actor',
        id: 'earlier',
        contactId: 'stable',
        kind: ContactOpKind.create,
        profile: directoryPerson('이전요청').toJson()));
    var closed = false;
    await openSheet(tester,
        save: (profile) =>
            repo.add(profile, creationId: 'stable', expectedUid: 'actor'),
        closed: (_) => closed = true);
    await tap(tester, '저장');
    expect(db.transactionCount, 0);
    expect(find.textContaining('지금 입력한 내용은 아직 저장하지'), findsOneWidget);
    await tap(tester, '저장 결과 다시 확인');
    expect(closed, isFalse);
    expect(find.textContaining('지금 입력한 내용은 저장하지 않았어요'), findsOneWidget);
    expect(db.docs['users/actor/contacts/stable']!['name'], '이전요청');
  });

  testWidgets(
      'late native acknowledgement after timeout is not replayed by stale sheet',
      (tester) async {
    final gate = Completer<void>();
    db.afterCommit = () => gate.future;
    var closed = false;
    await openSheet(tester,
        save: (profile) =>
            repo.add(profile, creationId: 'late', expectedUid: 'actor'),
        closed: (_) => closed = true);
    await tap(tester, '저장');
    expect(db.writes, hasLength(1));
    await tester.pump(const Duration(seconds: 13));
    await tester.pumpAndSettle();
    expect(find.textContaining('저장 결과가 아직 확인되지'), findsOneWidget);
    gate.complete();
    await tester.pumpAndSettle();
    expect((await repo.pendingFor('actor')).pending, isEmpty);
    await tap(tester, '저장 결과 다시 확인');
    expect(find.textContaining('이전 요청의 확인이 끝났어요'), findsOneWidget);
    expect(closed, isFalse);
    expect(db.transactionCount, 1);
  });

  testWidgets(
      'conflict requires explicit keep-server and never changes remote content',
      (tester) async {
    final remote = {...directoryPerson('서버이름').toJson(), 'contactVersion': 3};
    db.docs['users/actor/contacts/stable'] = remote;
    await (await repo.pendingFor('actor')).put(ContactOp(
        uid: 'actor',
        id: 'conflict',
        contactId: 'stable',
        kind: ContactOpKind.update,
        profile: person.toJson(),
        expectedVersion: 1,
        expectedRaw: person.toJson()));
    await mountStage6(tester, session,
        const SingleChildScrollView(child: ContactPendingPanel(uid: 'actor')));
    await tester.pumpAndSettle();
    expect(find.text('서버 정보 유지'), findsNothing);
    await tap(tester, '저장 결과 다시 확인');
    expect(find.text('서버 정보 유지'), findsOneWidget);
    expect((await repo.pendingFor('actor')).pending, hasLength(1));
    await tap(tester, '서버 정보 유지');
    expect((await repo.pendingFor('actor')).pending, isEmpty);
    expect(db.docs['users/actor/contacts/stable'], remote);
    expect(db.writes, isEmpty);
  });

  testWidgets(
      'primary profile-offline block exposes only same-UID read-only pending',
      (tester) async {
    await (await repo.pendingFor('actor')).put(ContactOp(
        uid: 'actor',
        id: 'offline',
        contactId: 'stable',
        kind: ContactOpKind.create,
        profile: person.toJson()));
    session.enabled = false;
    await mountStage6(tester, session, const InyeonMapScreen());
    await tester.pumpAndSettle();
    expect(find.text(person.name), findsOneWidget);
    final retry = find.widgetWithText(OutlinedButton, '저장 결과 다시 확인');
    expect(tester.widget<OutlinedButton>(retry).onPressed, isNull);
    expect(db.transactionCount, 0);
    await Prefs.instance.activateAccount('other');
    await tester.pumpAndSettle();
    expect(find.text(person.name), findsNothing);
  });

  testWidgets(
      'local journal write failure keeps fields editable and dispatches nothing',
      (tester) async {
    disk.beforeWrite = (key, _) => key != ContactOutbox.storageKey('actor');
    await openSheet(tester,
        save: (profile) =>
            repo.add(profile, creationId: 'stable', expectedUid: 'actor'));
    await tap(tester, '저장');
    expect(db.transactionCount, 0);
    expect(tester.widget<TextField>(find.byType(TextField)).enabled, isTrue);
    expect(find.textContaining('기기의 저장 대기 기록'), findsOneWidget);
  });

  testWidgets('superseded save stays inline and does not pop parent',
      (tester) async {
    var closed = false;
    await openSheet(tester,
        save: (_) async =>
            const ContactWriteResult(ContactWriteStatus.superseded),
        closed: (_) => closed = true);
    await tap(tester, '저장');
    expect(closed, isFalse);
    expect(find.text(contactSupersededNotice), findsOneWidget);
    expect(find.byType(BirthInputFields), findsOneWidget);
    await tap(tester, '목록에서 저장 상태 확인');
    expect(closed, isTrue);
    expect(find.text('입력 열기'), findsOneWidget);
  });

  testWidgets(
      'corrupt journal preserves raw and offers support instead of retry',
      (tester) async {
    disk = RecordPreferencesFake(
        {ContactOutbox.storageKey('actor'): 'broken-private-raw'})
      ..install();
    await mountStage6(tester, session, const ContactPendingPanel(uid: 'actor'));
    await tester.pumpAndSettle();
    expect(find.textContaining('원본을 보존했어요'), findsOneWidget);
    expect(find.text('broken-private-raw'), findsNothing);
    expect(find.text('저장 결과 다시 확인'), findsNothing);
    expect((await repo.pendingFor('actor')).preservedRaw, 'broken-private-raw');
    expect(db.transactionCount, 0);
  });

  testWidgets(
      'directory keeps malformed rows and blank date until explicit repair',
      (tester) async {
    final snapshots = Stage6Snapshots()..install();
    final raw = {...person.toJson(), 'birth': 'bad-date-private-raw'};
    db.docs['users/actor/contacts/broken'] = raw;
    await mountStage6(tester, session, const InyeonMapScreen());
    snapshots.emit('users/actor/links', {
      'broken-link': {'name': '연결확인', 'card': 'bad-card'}
    });
    snapshots.emit(
        'users/actor/contacts',
        {
          'valid': directoryPerson('정상지인').toJson(),
          'broken': raw,
        },
        cache: true,
        pending: true);
    await tester.pumpAndSettle();
    expect(find.text('전체 3'), findsOneWidget);
    expect(find.text('정보 확인이 필요한 인연 2명'), findsOneWidget);
    expect(find.text('첫 인연을 추가해 보세요'), findsNothing);
    expect(find.textContaining('기기에 저장된 목록'), findsOneWidget);
    expect(find.textContaining('저장 완료를 뜻하지'), findsOneWidget);
    await DirectoryHarness.showList(tester);
    expect(find.text('정상지인'), findsOneWidget);
    expect(find.textContaining('bad-date-private-raw'), findsNothing);
    final issues = find.byType(PersonReadIssueTile);
    await tester.ensureVisible(issues.last);
    await tester.pumpAndSettle();
    expect(find.text(person.name), findsOneWidget);
    expect(db.writes, isEmpty);
    await tap(tester, '정보 확인 및 복구');
    final birth = tester
        .widget<BirthInputFields>(find.byType(BirthInputFields))
        .controller;
    expect(birth.birth, isNull);
    expect(find.text('생년월일 선택'), findsOneWidget);
    expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, '저장'))
            .onPressed,
        isNull);
    // An explicit user selection, not a parser-normalized fallback date.
    birth.birth = const BirthDate(1993, 7, 15);
    birth.changed();
    await tester.pumpAndSettle();
    await tap(tester, '저장');
    expect(db.writes, hasLength(1));
    final saved = db.docs['users/actor/contacts/broken']!;
    expect(saved['contactVersion'], 1);
    expect(saved['contactRecovery'], [raw]);
    expect(saved['birth'], person.toJson()['birth']);
  });

  testWidgets(
      'unrepairable contact has safe support row without destructive buttons',
      (tester) async {
    final snapshots = Stage6Snapshots()..install();
    await mountStage6(tester, session, const InyeonMapScreen());
    snapshots.emit('users/actor/links', {});
    snapshots.emit('users/actor/contacts', {
      'broken': {'name': 42, 'contactVersion': 'poison'}
    });
    await tester.pumpAndSettle();
    expect(find.text('전체 1'), findsOneWidget);
    expect(find.text('이름 확인 필요'), findsOneWidget);
    expect(find.textContaining('고객지원에 문의'), findsOneWidget);
    expect(find.text('지인 삭제'), findsNothing);
    expect(find.text('정보 확인 및 복구'), findsNothing);
    expect(find.text('첫 인연을 추가해 보세요'), findsNothing);
  });

  testWidgets('friend map reports issues and only opens one-depth basic info',
      (tester) async {
    final snapshots = Stage6Snapshots()..install();
    final peer = directoryPerson('친구');
    await mountStage6(
        tester,
        session,
        FriendMapScreen(
            friend: LinkPerson(
                uid: 'peer', name: peer.name, card: SajuCard.of(peer)),
            myProfile: directoryMe));
    snapshots.emit('users/peer/links', {
      'third': directoryLink(person),
      'broken': {'name': '카드확인', 'card': 'bad'}
    });
    await tester.pumpAndSettle();
    expect(find.text('정보 확인이 필요한 인연 1명'), findsOneWidget);
    expect(find.textContaining('카드확인'), findsOneWidget);
    expect(find.text('연결 끊기'), findsNothing);
    final map = tester.widget<InyeonMapView>(find.byType(InyeonMapView));
    map.onTapNode(map.nodes.single);
    await tester.pumpAndSettle();
    expect(find.textContaining('기본 정보만 볼 수 있어요. 이 화면에서는'), findsOneWidget);
    expect(snapshots.requests, ['users/peer/links']);
    expect(db.transactionCount, 0);
  });

  test(
      'safe user errors distinguish unknown from rejection without raw diagnostics',
      () {
    final op = ContactOp(
        uid: 'actor',
        id: 'op',
        contactId: 'id',
        kind: ContactOpKind.create,
        profile: person.toJson());
    expect(
        contactUserError(
            ContactUnconfirmedException(op, StateError('private'))),
        contains('아직 확인되지'));
    expect(
        contactUserError(const InviteException('private',
            reason: InviteFailure.responseUnknown)),
        contains('확인 중'));
    expect(
        contactUserError(const InviteException('private',
            reason: InviteFailure.generationChanged)),
        contains('변경됐어요'));
    expect(contactUserError(const FormatException('private')),
        isNot(contains('private')));
  });
}
