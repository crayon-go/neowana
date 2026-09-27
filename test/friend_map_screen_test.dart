// ignore_for_file: depend_on_referenced_packages
import 'dart:async';

import 'package:firebase_auth_platform_interface/firebase_auth_platform_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/prefs.dart';
import 'package:neowana/core/profile_session.dart';
import 'package:neowana/data/birth_date.dart';
import 'package:neowana/data/content/relation_reading.dart';
import 'package:neowana/data/profile.dart';
import 'package:neowana/data/relation_role.dart';
import 'package:neowana/data/remote/connection_repo.dart';
import 'package:neowana/data/remote/people_snapshot.dart';
import 'package:neowana/data/saju.dart';
import 'package:neowana/data/saju_card.dart';
import 'package:neowana/screens/inyeon/friend_map_screen.dart';
import 'package:neowana/screens/profile_gate.dart';
import 'package:neowana/widgets/inyeon_map_view.dart';

import 'auth_deletion_test_support.dart';
import 'record_test_support.dart';

class _Identity extends DeletionMocks {
  late final _mapAuth = _Auth(this);
  @override
  _Auth get auth => _mapAuth;
}

class _Auth extends MockDeletionAuth {
  _Auth(super.mocks);
  final changes = StreamController<UserPlatform?>.broadcast(sync: true);
  @override
  Stream<UserPlatform?> authStateChanges() => changes.stream;
}

class _Anonymous extends MockDeletionUser {
  _Anonymous(DeletionMocks mocks) : super(mocks, 'actor', []);
  @override
  bool get isAnonymous => true;
}

class _Session extends ProfileSession {
  String? memberUid = 'actor';
  bool enabled = true;
  @override
  String? get uid => memberUid;
  @override
  bool get canUseSocial => enabled;
  void changed() => notifyListeners();
}

class _Routes extends NavigatorObserver {
  final pushes = <Route<dynamic>>[];
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      pushes.add(route);
}

const _friend = LinkPerson(
  uid: 'friend',
  name: '친구의 아주 긴 이름 김하늘',
  card: SajuCard(
      name: '김하늘',
      gan: Gan.gap,
      yearZhi: Zhi.ja,
      elementCounts: [2, 2, 2, 1, 1]),
);
const _third = LinkPerson(
  uid: 'third',
  name: '친구의 친구 이름이 매우 길어도 끝까지 읽을 수 있는 박서연',
  card: SajuCard(
      name: '박서연',
      gan: Gan.im,
      yearZhi: Zhi.mi,
      elementCounts: [2, 2, 2, 1, 1]),
);
const _profile = Profile.fromBirthDate(
    name: '이전 계정의 프로필',
    birth: BirthDate(2000, 1, 1),
    gender: Gender.unspecified);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final identity = _Identity();
  late _Session session;
  late _Routes routes;
  late StreamController<List<LinkPerson>> links;
  late List<String> requests;
  late int cancellations;

  setUpAll(identity.install);
  tearDownAll(() => identity.auth.changes.close());
  setUp(() async {
    identity.reset();
    identity.blockNetwork();
    RecordPreferencesFake({}).install();
    await Prefs.init();
    await Prefs.instance.activateAccount('actor');
    expect(identity.auth.currentUser!.isAnonymous, isFalse);
    session = _Session();
    routes = _Routes();
    requests = [];
    cancellations = 0;
    links = StreamController<List<LinkPerson>>.broadcast(
        sync: true, onCancel: () => cancellations++);
    addTearDown(() async {
      session.dispose();
      await links.close();
    });
  });

  Stream<List<LinkPerson>> watch(String uid) {
    requests.add(uid);
    return links.stream;
  }

  Future<void> open(
    WidgetTester tester, {
    LinkPerson friend = _friend,
    double scale = 1,
    double width = 390,
    Stream<List<LinkPerson>> Function(String)? stream,
    bool scoped = true,
  }) async {
    tester.view
      ..physicalSize = Size(width, 844)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProfileSessionScope(
      session: scoped ? session : null,
      child: MaterialApp(
        navigatorObservers: [routes],
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: FriendMapScreen(
            friend: friend,
            myProfile: _profile,
            viewStream: (uid) => (stream ?? watch)(uid).map((items) =>
                PeopleSnapshot(
                    items: items,
                    issues: [],
                    fromCache: false,
                    hasPendingWrites: false))),
      ),
    ));
    await tester.pump();
  }

  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    expect(tester.takeException(), isNull);
  }

  testWidgets('stable friend UID keeps stream on session and parent rebuilds',
      (tester) async {
    await open(tester);
    expect(requests, ['friend']);
    links.add([_third]);
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('inyeon-person-${_third.uid}')), findsOneWidget);
    session.changed();
    await tester.pump();
    await open(tester,
        friend: LinkPerson(uid: 'friend', name: '이름만 수정', card: _friend.card));
    expect(requests, ['friend']);
    expect(find.byKey(ValueKey('inyeon-person-${_third.uid}')), findsOneWidget);
    expect(cancellations, 0);
    await finish(tester);
    expect(cancellations, 1);
  });

  testWidgets('friend UID change drops old data and subscribes once',
      (tester) async {
    final otherLinks = StreamController<List<LinkPerson>>();
    addTearDown(otherLinks.close);
    Stream<List<LinkPerson>> perFriend(String uid) {
      requests.add(uid);
      return uid == 'friend' ? links.stream : otherLinks.stream;
    }

    await open(tester, stream: perFriend);
    links.add([_third]);
    await tester.pumpAndSettle();
    await open(tester,
        stream: perFriend,
        friend:
            LinkPerson(uid: 'other-friend', name: '다른 친구', card: _friend.card));
    expect(requests, ['friend', 'other-friend']);
    expect(find.text(_third.name), findsNothing);
    expect(cancellations, 1);
    await finish(tester);
  });

  testWidgets('stream error hides stale data and retry is scrollable at 2x',
      (tester) async {
    await open(tester, width: 320, scale: 2);
    links.add([_third]);
    await tester.pumpAndSettle();
    links.addError(StateError('offline'));
    await tester.pumpAndSettle();
    expect(find.text(_third.name), findsNothing);
    final retry = find.text('다시 시도');
    await tester.ensureVisible(retry);
    await tester.tap(retry);
    await tester.pump();
    expect(requests, ['friend', 'friend']);
    links.add([]);
    await tester.pumpAndSettle();
    expect(find.text('아직 연결된 인연이 없어요.'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('synchronous stream setup failure is recoverable',
      (tester) async {
    await open(tester, stream: (uid) {
      requests.add(uid);
      if (requests.length == 1) throw StateError('setup failed');
      return links.stream;
    });
    await tester.pumpAndSettle();
    expect(find.text('인연을 불러오지 못했어요.'), findsOneWidget);
    await tester.tap(find.text('다시 시도'));
    await tester.pump();
    links.add([]);
    await tester.pumpAndSettle();
    expect(requests, ['friend', 'friend']);
    await finish(tester);
  });

  for (final blocked in [
    'signed-out',
    'anonymous',
    'wrong-prefs',
    'invalid-profile',
    'wrong-session',
    'no-scope'
  ]) {
    testWidgets(
        '$blocked never requests links despite supplied profile and stream',
        (tester) async {
      if (blocked == 'signed-out') identity.auth.currentUser = null;
      if (blocked == 'anonymous') {
        identity.auth.currentUser = _Anonymous(identity);
      }
      if (blocked == 'wrong-prefs') {
        await Prefs.instance.activateAccount('other');
      }
      if (blocked == 'invalid-profile') session.enabled = false;
      if (blocked == 'wrong-session') session.memberUid = 'different';
      await open(tester, scoped: blocked != 'no-scope');
      expect(requests, isEmpty);
      expect(find.byType(InyeonMapView), findsNothing);
      expect(find.textContaining('계정과 프로필을 확인한 뒤'), findsOneWidget);
      await finish(tester);
    });
  }

  testWidgets(
      'auth identity changes remove data and cancel without session notification',
      (tester) async {
    await open(tester);
    links.add([_third]);
    await tester.pumpAndSettle();
    identity.auth.currentUser = identity.user(uid: 'new-member');
    identity.auth.changes.add(identity.auth.currentUser);
    await tester.pumpAndSettle();
    expect(find.text(_third.name), findsNothing);
    expect(find.byType(InyeonMapView), findsNothing);
    expect(requests, ['friend']);
    expect(cancellations, 1);
    session.memberUid = 'new-member';
    session.changed();
    await tester.pump();
    expect(requests, ['friend'],
        reason: 'A route belongs to its original viewer');
    await finish(tester);
  });

  testWidgets('late stream event also checks currentUser before showing data',
      (tester) async {
    await open(tester);
    identity.auth.currentUser = null;
    links.add([_third]);
    await tester.pumpAndSettle();
    expect(find.text(_third.name), findsNothing);
    expect(find.textContaining('계정과 프로필을 확인한 뒤'), findsOneWidget);
    await finish(tester);
  });

  testWidgets(
      'all 14 full names stay accessible at 2x; third-party sheet cannot navigate',
      (tester) async {
    await open(tester, width: 320, scale: 2);
    final people = [
      _third,
      for (var i = 1; i < 14; i++)
        LinkPerson(
            uid: i == 1 ? 'actor' : 'person-$i',
            name: '가족과 연결된 긴 이름 $i',
            card: _third.card),
    ];
    links.add(people);
    await tester.pumpAndSettle();
    for (final person in people) {
      final row = find.byKey(ValueKey('inyeon-person-${person.uid}'));
      await tester.ensureVisible(row);
      await tester.pumpAndSettle();
      expect(row.hitTestable(), findsOneWidget);
      expect(find.text('${person.name}${person.uid == 'actor' ? ' (나)' : ''}'),
          findsOneWidget);
      expect(tester.takeException(), isNull);
    }
    // Even a direct connection or the viewer only gets this same basic sheet.
    for (final person in [people[1], _third]) {
      final row = find.byKey(ValueKey('inyeon-person-${person.uid}'));
      await tester.ensureVisible(row);
      await tester.pumpAndSettle();
      await tester
          .tap(find.descendant(of: row, matching: find.byType(Text)).first);
      await tester.pumpAndSettle();
      final sheet = find.byType(BottomSheet);
      expect(sheet, findsOneWidget);
      final title = find.descendant(
          of: sheet,
          matching: find.text(RelationSector.benefactor.readingTitle));
      await tester.ensureVisible(title);
      await tester.pumpAndSettle();
      expect(title, findsOneWidget);
      expect(find.descendant(of: sheet, matching: find.byType(InkWell)),
          findsNothing);
      expect(find.byType(FriendMapScreen), findsOneWidget);
      expect(requests, ['friend']);
      expect(tester.takeException(), isNull);
      Navigator.of(tester.element(sheet)).pop();
      await tester.pumpAndSettle();
    }
    expect(routes.pushes.length, 3,
        reason: 'Initial route plus two sheets only');
    await finish(tester);
  });

  testWidgets('an open basic sheet hides personal data when session closes',
      (tester) async {
    await open(tester);
    links.add([_third]);
    await tester.pumpAndSettle();
    final row = find.byKey(const ValueKey('inyeon-person-third'));
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    await tester.tap(row);
    await tester.pumpAndSettle();
    session.enabled = false;
    session.changed();
    await tester.pumpAndSettle();
    expect(find.text(_third.name), findsNothing);
    expect(find.byType(InyeonMapView), findsNothing);
    expect(cancellations, 1);
    await finish(tester);
  });
}
