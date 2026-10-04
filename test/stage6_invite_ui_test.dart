import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/analytics.dart';
import 'package:neowana/core/install_invite.dart';
import 'package:neowana/core/kakao_share.dart';
import 'package:neowana/core/prefs.dart';
import 'package:neowana/data/relation_role.dart';
import 'package:neowana/data/remote/connection_repo.dart';
import 'package:neowana/data/remote/people_snapshot.dart';
import 'package:neowana/data/saju_card.dart';
import 'package:neowana/screens/inyeon/invite_screen.dart';
import 'package:neowana/screens/inyeon/map_screen.dart';
import 'package:neowana/screens/inyeon/relation_detail_screen.dart';
import 'package:neowana/widgets/mascot.dart';
import 'package:neowana/widgets/relation_map.dart';
import 'package:neowana/widgets/person_read_issue_tile.dart';

import 'invite_connection_test_support.dart';
import 'inyeon_directory_test_support.dart';
import 'record_test_support.dart';
import 'stage6_ui_test_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final identity = DirectoryIdentity();
  late RepoFirestoreMocks db;
  late Stage6Session session;
  final peer = directoryPerson('연결친구');
  final oldStamp = Timestamp(42, 0);
  const root = 'connections/actor_peer';
  const own = 'users/actor/links/peer';
  const other = 'users/peer/links/actor';
  const code = 'GHJKLM';
  String? returned;
  late List<List<Object>> events;

  setUpAll(identity.install);
  tearDownAll(() => identity.auth.changes.close());
  setUp(() async {
    db = RepoFirestoreMocks(identity)..install();
    RecordPreferencesFake({}).install();
    await Prefs.init();
    await Prefs.instance.activateAccount('actor');
    await Prefs.instance.saveProfile(directoryMe, needsSync: false);
    session = Stage6Session();
    addTearDown(session.dispose);
    returned = null;
    addTearDown(InstallInvite.instance.reset);
    events = [];
    final previous = Analytics.sink;
    Analytics.sink = (name, params) => events.add([name, params]);
    addTearDown(() => Analytics.sink = previous);
    db.docs['users/actor'] = {
      ...directoryMe.toJson(),
      'card': SajuCard.of(directoryMe).toJson(),
      'inviteCode': 'ABCDEF',
    };
    db.docs['inviteCodes/ABCDEF'] = {
      'ownerUid': 'actor',
      'ownerName': directoryMe.name,
      'ownerCard': SajuCard.of(directoryMe).toJson(),
      'createdAt': oldStamp,
    };
    db.docs['inviteCodes/$code'] = {
      'ownerUid': 'peer',
      'ownerName': peer.name,
      'ownerCard': SajuCard.of(peer).toJson(),
      'createdAt': oldStamp,
    };
  });

  void connected({bool broken = false, Timestamp? stamp}) {
    final created = stamp ?? oldStamp;
    db.docs[root] = {
      'uids': ['actor', 'peer'],
      'inviteCode': code,
      'createdAt': created
    };
    db.docs[own] = {
      'name': peer.name,
      'card': broken ? 'unreadable' : SajuCard.of(peer).toJson(),
      'createdAt': created
    };
    db.docs[other] = {
      'name': directoryMe.name,
      'card': SajuCard.of(directoryMe).toJson(),
      'createdAt': created
    };
  }

  Future<void> open(WidgetTester tester, [Widget? screen]) async {
    await mountStage6(
        tester,
        session,
        Builder(
            builder: (context) => TextButton(
                onPressed: () async {
                  returned = await Navigator.push<String>(
                      context,
                      MaterialPageRoute(
                          builder: (_) =>
                              screen ??
                              const InviteScreen(profile: directoryMe)));
                },
                child: const Text('화면 열기'))));
    await tester.tap(find.text('화면 열기'));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String text) async {
    if (find.text(text).evaluate().isEmpty) {
      await tester.scrollUntilVisible(find.text(text), 300,
          scrollable: find.byType(Scrollable).last);
    }
    final target = find.text(text).last;
    await tester.ensureVisible(target);
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  testWidgets(
      'mismatched timestamps prepare before confirmation and reconnect only explicitly',
      (tester) async {
    connected(broken: true);
    db.docs[root]!['createdAt'] = Timestamp(99, 0);
    await open(tester);
    await tester.enterText(find.byType(TextField), code);
    await tap(tester, '초대코드로 연결');
    expect(find.text('연결 정보 정리'), findsOneWidget);
    expect(db.docs.containsKey(root), isTrue);
    final queries = db.queryCount;
    final transactions = db.transactionCount;
    await tap(tester, '연결 정보 정리');
    expect(db.queryCount, queries + 1);
    expect(db.reads.last, 'get:$own');
    expect(db.transactionCount, transactions, reason: 'Prepare is read-only');
    expect(find.textContaining('현재 서버에서 다시 확인한'), findsOneWidget);
    expect(find.textContaining('연결 원본과 양쪽 목록'), findsOneWidget);
    expect(db.docs.containsKey(root), isTrue);
    await tap(tester, '연결 정보 정리');
    expect(db.docs.containsKey(root), isFalse);
    expect(db.docs.containsKey(own), isFalse);
    expect(db.docs.containsKey(other), isFalse);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
        code);
    expect(find.textContaining(keepWords('연결 버튼을 다시 눌러')), findsOneWidget);
    expect(tester.widget<MascotSays>(find.byType(MascotSays)).pose,
        MascotPose.chorongOk);
    final count = db.transactionCount;
    await tester.pump(const Duration(seconds: 30));
    expect(db.transactionCount, count, reason: 'No automatic reconnect');
    await tap(tester, '초대코드로 연결');
    expect(returned, peer.name);
    expect(db.docs.containsKey(root), isTrue);
    expect(find.text('화면 열기'), findsOneWidget);
  });

  testWidgets('install referrer code is prefilled and consumed once connected',
      (tester) async {
    await tester.runAsync(() => InstallInvite.instance
        .capture(read: () async => 'utm_source=invite&invite=$code'));
    await open(tester);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
        code);
    expect(find.textContaining('초대 링크로 설치해서'), findsOneWidget);
    await tap(tester, '초대코드로 연결');
    expect(returned, peer.name);
    expect(InstallInvite.instance.pending.value, isNull);
    expect(events, [['invite_redeem', {'from_install': 1}]]);
    for (var i = 0; i < 3; i++) {
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump();
    }
    expect(Prefs.instance.installInvite, '');
  });

  testWidgets('own install code is never prefilled', (tester) async {
    await tester.runAsync(() => InstallInvite.instance
        .capture(read: () async => 'utm_source=invite&invite=ABCDEF'));
    await open(tester);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty);
    expect(find.textContaining('초대 링크로 설치해서'), findsNothing);
    expect(InstallInvite.instance.pending.value, isNull);
  });

  testWidgets(
      'peer-only orphan rejection exposes explicit cleanup without peer reads',
      (tester) async {
    connected();
    db.docs.remove(root);
    db.docs.remove(own);
    final orphan = Map<String, dynamic>.from(db.docs[other]!);
    // Model the rule rejecting creation over a pre-existing peer mirror.
    db.beforeTransactionCommit = (writes) {
      if (writes.any((write) =>
              write.path == root &&
              write.type == InternalTransactionType.set) &&
          db.docs.containsKey(other)) {
        throw PlatformException(code: 'permission-denied');
      }
    };
    await open(tester);
    await tester.enterText(find.byType(TextField), code);
    await tap(tester, '초대코드로 연결');
    expect(find.text('연결 정보 정리'), findsOneWidget);
    expect(db.docs[other], orphan);
    expect(db.docs.containsKey(root), isFalse);
    expect(db.docs.containsKey(own), isFalse);
    final queries = db.queryCount;
    final transactions = db.transactionCount;
    await tap(tester, '연결 정보 정리');
    expect(db.queryCount, queries + 1);
    expect(db.transactionCount, transactions);
    expect(db.docs[other], orphan);
    expect(find.textContaining('현재 서버에서 다시 확인한'), findsOneWidget);
    await tap(tester, '연결 정보 정리');
    expect(db.docs.containsKey(other), isFalse);
    expect(db.docs.containsKey(root), isFalse);
    expect(db.docs.containsKey(own), isFalse);
    expect(db.reads.any((path) => path.endsWith(':$other')), isFalse);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
        code);
    final afterCleanup = db.transactionCount;
    await tester.pump(const Duration(seconds: 30));
    expect(db.transactionCount, afterCleanup);
    await tap(tester, '초대코드로 연결');
    expect(returned, peer.name);
  });

  testWidgets(
      'unknown invitation response stays open with checking notice and entered code',
      (tester) async {
    await open(tester);
    db.beforeTransactionCommit = (writes) {
      if (writes.any((write) => write.path == root)) {
        throw PlatformException(
            code: 'unavailable', message: 'private-diagnostic');
      }
    };
    await tester.enterText(find.byType(TextField), code);
    await tap(tester, '초대코드로 연결');
    expect(returned, isNull);
    expect(find.textContaining(keepWords('요청 결과 확인 중')), findsOneWidget);
    expect(tester.widget<MascotSays>(find.byType(MascotSays)).pose,
        MascotPose.chorongWait);
    expect(find.textContaining('private-diagnostic'), findsNothing);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
        code);
    expect(find.text('연결 정보 정리'), findsNothing);
  });

  for (final legacy in [false, true]) {
    testWidgets(
        'detail ${legacy ? 'legacy raw' : 'timestamp'} rejects new generation before confirmation',
        (tester) async {
      connected(stamp: Timestamp(99, 0));
      final card = SajuCard.of(peer);
      final node = MapNode(
          id: 'peer',
          name: peer.name,
          card: card,
          link: LinkPerson(
              uid: 'peer',
              name: peer.name,
              card: card,
              createdAt: legacy ? null : oldStamp,
              raw: {
                'name': peer.name,
                'card': card.toJson(),
                if (!legacy) 'createdAt': oldStamp
              }),
          relation: dailyRelationOf(
              me: SajuCard.of(directoryMe),
              other: card,
              pairKey: 'actor_peer',
              date: directoryDate));
      await open(
          tester,
          RelationDetailScreen(
              me: directoryMe, node: node, date: directoryDate));
      await tap(tester, '연결 끊기');
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.textContaining('연결 정보가 변경됐어요.'), findsOneWidget);
      expect(db.docs[root]!['createdAt'], Timestamp(99, 0));
      expect(db.transactions.expand((writes) => writes), isEmpty);
      expect(db.queryCount, 1);
      expect(db.reads, ['get:$own']);
      expect(find.byType(RelationDetailScreen), findsOneWidget);
    });
  }

  for (final changedPath in <String?>[null, root, own]) {
    testWidgets(
        'unreadable link confirms independent baseline; changed side $changedPath',
        (tester) async {
      connected(broken: true);
      db.docs[root]!['createdAt'] = Timestamp(99, 0);
      final snapshots = Stage6Snapshots()..install();
      await mountStage6(tester, session, const InyeonMapScreen());
      snapshots.emit('users/actor/links', {'peer': db.docs[own]!});
      snapshots.emit('users/actor/contacts', {});
      await tester.pumpAndSettle();
      expect(db.queryCount, 0);
      await tap(tester, '연결 끊기');
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.textContaining('현재 서버에서 다시 확인한'), findsOneWidget);
      expect(db.queryCount, 1);
      expect(db.reads, ['get:$own']);
      expect(db.transactionCount, 0);
      if (changedPath != null) {
        db.docs[changedPath]!['createdAt'] = Timestamp(200, 0);
      }
      await tap(tester, '연결 끊기');
      if (changedPath == null) {
        expect(db.docs.containsKey(root), isFalse);
        expect(db.docs.containsKey(own), isFalse);
        expect(db.docs.containsKey(other), isFalse);
        expect(db.transactions.single.map((write) => write.path),
            [root, own, other]);
        expect(
            db.transactions.single.every(
                (write) => write.type == InternalTransactionType.deleteType),
            isTrue);
      } else {
        expect(db.docs.containsKey(root), isTrue);
        expect(db.docs.containsKey(own), isTrue);
        expect(db.docs.containsKey(other), isTrue);
        expect(db.transactions.expand((writes) => writes), isEmpty);
        expect(find.textContaining('연결 정보가 변경됐어요.'), findsOneWidget);
      }
      expect(db.reads.any((path) => path.endsWith(':$other')), isFalse);
    });
  }

  testWidgets(
      'session disabled during prepare prevents confirmation and mutation',
      (tester) async {
    connected(broken: true);
    await open(tester);
    await tester.enterText(find.byType(TextField), code);
    await tap(tester, '초대코드로 연결');
    final transactions = db.transactionCount;
    db.beforeRead = (path, transaction) {
      if (!transaction && path == own) {
        session.enabled = false;
        session.changed();
      }
    };
    await tap(tester, '연결 정보 정리');
    expect(find.byType(AlertDialog), findsNothing);
    expect(db.transactionCount, transactions);
    expect(db.docs.containsKey(root), isTrue);
  });

  testWidgets('delete-only contact issue exposes no repair action',
      (tester) async {
    await mountStage6(
        tester,
        session,
        SingleChildScrollView(
            child: PersonReadIssueTile(
                uid: 'actor',
                onRetry: () {},
                issue: PersonReadIssue(
                    id: 'contact',
                    safeName: '확인지인',
                    label: '복구 지원 필요',
                    kind: PersonReadKind.contact,
                    raw: const {},
                    version: 0,
                    canRepair: false,
                    canDelete: true))));
    await tester.pumpAndSettle();
    expect(find.text('정보 확인 및 복구'), findsNothing);
    expect(find.text('지인 삭제'), findsOneWidget);
    expect(find.textContaining('고객지원'), findsOneWidget);
    expect(db.transactionCount, 0);
  });

  testWidgets('카카오톡이 있으면 초대장을 카드 메시지로 먼저 권하고, 내 초대코드를 싣는다',
      (tester) async {
    KakaoShare.debugAvailable = () async => true;
    KakaoMessage? sent;
    KakaoShare.debugSend = (m, _) async => sent = m;
    addTearDown(() {
      KakaoShare.debugAvailable = null;
      KakaoShare.debugSend = null;
    });
    await open(tester);
    expect(find.text('카카오톡으로 초대하기'), findsOneWidget);
    expect(find.text('다른 앱으로 보내기'), findsOneWidget);
    expect(find.text('초대코드 보내기'), findsNothing);
    await tap(tester, '카카오톡으로 초대하기');
    expect(sent, isNotNull);
    expect(sent!.params['invite'], 'ABCDEF');
    expect(sent!.imageUrl, KakaoShare.inviteImage);
    expect(sent!.title, contains('초대했어요'));
    expect(events.where((e) => e.first == 'share'), hasLength(1));
  });
}
