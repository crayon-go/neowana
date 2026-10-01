// flutter test --no-pub test/inyeon_directory_test.dart
// Optional real-widget exports (390x844, no preview/fixture UI):
// flutter test --no-pub --dart-define=EXPORT_INYEON_STAGE5=true test/inyeon_directory_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/inyeon_theme.dart';
import 'package:neowana/core/prefs.dart';
import 'package:neowana/core/theme.dart';
import 'package:neowana/core/weekly_landing.dart';
import 'package:neowana/data/relation_role.dart';
import 'package:neowana/data/remote/connection_repo.dart';
import 'package:neowana/data/remote/people_snapshot.dart';
import 'package:neowana/data/saju_card.dart';
import 'package:neowana/screens/home_screen.dart';
import 'package:neowana/screens/inyeon/invite_screen.dart';
import 'package:neowana/screens/inyeon/map_screen.dart';
import 'package:neowana/screens/inyeon/relation_detail_screen.dart';
import 'package:neowana/screens/profile_gate.dart';
import 'package:neowana/screens/record_screen.dart';
import 'package:neowana/screens/root_shell.dart';
import 'package:neowana/screens/weekly_report_screen.dart';
import 'package:neowana/widgets/birth_input.dart';
import 'package:neowana/widgets/home_motion.dart';
import 'package:neowana/widgets/inyeon_map_view.dart';
import 'package:neowana/widgets/person_read_issue_tile.dart';

import 'inyeon_directory_test_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final identity = DirectoryIdentity();
  late DirectoryHarness h;
  final friend = directoryPerson('김서연');
  final contact = directoryPerson('박민준', year: 1988, month: 2);
  final search = find.byKey(const ValueKey('inyeon-search'));
  Finder row(String id) => find.byKey(ValueKey('person-$id'));
  final emptyData = find.text('첫 인연을 추가해 보세요');
  final emptyResult = find.text('검색 결과가 없어요');

  setUpAll(() async {
    identity.install();
    if (exportInyeonStage5) await DirectoryHarness.loadFonts();
  });
  tearDownAll(() => identity.auth.changes.close());
  setUp(() async {
    h = DirectoryHarness(identity);
    await h.install();
  });

  for (final first in [DirectorySnapshots.links, DirectorySnapshots.contacts]) {
    testWidgets('$first alone never exposes an empty directory',
        (tester) async {
      await h.mount(tester);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      h.snapshots.emit(first, {});
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(emptyData, findsNothing);
      expect(emptyResult, findsNothing);
      final second = first == DirectorySnapshots.links
          ? DirectorySnapshots.contacts
          : DirectorySnapshots.links;
      h.snapshots.emit(second, {});
      await tester.pumpAndSettle();
      expect(emptyData, findsOneWidget);
      expect(emptyResult, findsNothing);
      expect(search, findsNothing);
      expect(h.snapshots.requests,
          [DirectorySnapshots.links, DirectorySnapshots.contacts]);
      await h.finish(tester);
    });
  }

  testWidgets('both actual parsers feed rows and real detail payloads',
      (tester) async {
    await h.mount(tester);
    await h.ready(tester,
        links: {'peer': directoryLink(friend)},
        contacts: {'private': contact.toJson()});
    expect(find.text('전체 2'), findsOneWidget);
    expect(row('peer'), findsOneWidget);
    expect(row('contact:private'), findsOneWidget);
    h.verifyColors(tester, search);
    for (final manual in [false, true]) {
      final id = manual ? 'contact:private' : 'peer';
      final person = manual ? contact : friend;
      final expected = dailyRelationOf(
          me: SajuCard.of(directoryMe),
          other: SajuCard.of(person),
          pairKey: manual ? 'c|private' : connIdOf('actor', 'peer'),
          date: directoryDate);
      expect(
          find.descendant(
              of: row(id),
              matching: find.textContaining('오늘 궁합 ${expected.score}점')),
          findsOneWidget);
      await tester.tap(row(id));
      await tester.pumpAndSettle();
      final detail = tester
          .widget<RelationDetailScreen>(find.byType(RelationDetailScreen));
      expect(detail.me.toJson(), directoryMe.toJson());
      expect(detail.date, directoryDate);
      expect(detail.node.name, person.name);
      expect(detail.node.card.toJson(), SajuCard.of(person).toJson());
      expect(detail.node.relation.score, expected.score);
      expect(detail.node.relation.sector, expected.sector);
      expect(detail.node.isContact, manual);
      if (manual) {
        expect(detail.node.contact!.id, 'private');
        expect(detail.node.contact!.profile.toJson(), contact.toJson());
        expect(detail.node.link, isNull);
      } else {
        expect(detail.node.link!.uid, 'peer');
        expect(detail.node.link!.card.toJson(), SajuCard.of(friend).toJson());
        expect(detail.node.contact, isNull);
      }
      expect(find.textContaining(person.name), findsWidgets);
      h.verifyColors(tester, find.byType(AppBar));
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
    }
    expect(h.snapshots.requests, hasLength(2));
    await h.finish(tester);
  });

  testWidgets('tab opens on the map; faces open the sheet, list is one tap',
      (tester) async {
    await h.mount(tester);
    await h.ready(tester,
        links: {'peer': directoryLink(friend)},
        contacts: {'private': contact.toJson()},
        asList: false);
    expect(find.byType(InyeonMapGraph), findsOneWidget);
    expect(row('peer'), findsNothing);
    final face = find.byKey(const ValueKey('map-person-peer'));
    await tester.ensureVisible(face);
    await tester.pumpAndSettle();
    await tester.tap(face);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('inyeon-person-sheet')), findsOneWidget);
    expect(find.byType(RelationDetailScreen), findsNothing);
    await tester.tapAt(const Offset(195, 20));
    await tester.pumpAndSettle();
    await DirectoryHarness.showList(tester);
    expect(find.byType(InyeonMapGraph), findsNothing);
    expect(row('peer'), findsOneWidget);
    expect(row('contact:private'), findsOneWidget);
    await h.finish(tester);
  });

  testWidgets('large text skips the map toggle and shows the list', (tester) async {
    await h.mount(tester, scale: 2);
    await h.ready(tester,
        links: {'peer': directoryLink(friend)}, asList: false);
    expect(find.byKey(const ValueKey('inyeon-view-list')), findsNothing);
    expect(find.byType(InyeonMapGraph), findsNothing);
    await tester.scrollUntilVisible(row('peer'), 200,
        scrollable: find.byType(Scrollable).first);
    expect(row('peer'), findsOneWidget);
    await h.finish(tester);
  });

  testWidgets('name order ignores scores; unnamed last and equal names use IDs',
      (tester) async {
    await h.mount(tester, width: 600);
    final a = directoryPerson('Alice', year: 1981);
    final z = directoryPerson('Zoe');
    final unnamed = directoryPerson('');
    await h.ready(tester, links: {
      'z': directoryLink(z),
      'unnamed-b': directoryLink(unnamed),
      'a2': directoryLink(a),
      'a1': directoryLink(a),
      'unnamed-a': directoryLink(unnamed),
    }, contacts: {
      'bob': directoryPerson('Bob').toJson(),
    });
    final ids = ['a1', 'a2', 'contact:bob', 'z', 'unnamed-a', 'unnamed-b'];
    // ListView(children:) builds keyed rows lazily; reveal each before measuring.
    final offsets = <double>[];
    for (final id in ids) {
      await tester.ensureVisible(row(id));
      await tester.pumpAndSettle();
      final scrollable = tester.state<ScrollableState>(
          find.ancestor(of: row(id), matching: find.byType(Scrollable)).first);
      offsets.add(tester.getTopLeft(row(id)).dy + scrollable.position.pixels);
    }
    expect(offsets, orderedEquals([...offsets]..sort()));
    final scores = [
      for (final entry in {'a1': a, 'a2': a, 'z': z}.entries)
        dailyRelationOf(
                me: SajuCard.of(directoryMe),
                other: SajuCard.of(entry.value),
                pairKey: connIdOf('actor', entry.key),
                date: directoryDate)
            .score,
    ];
    expect(scores, isNot(orderedEquals([...scores]..sort((a, b) => b - a))),
        reason: 'Dataset must distinguish alphabetical from score sorting');
    expect(find.text('이름 미설정'), findsWidgets);
    await h.finish(tester);
  });

  testWidgets('search normalizes case/space and filters/reset preserve streams',
      (tester) async {
    await h.mount(tester);
    await h.ready(tester, links: {
      'peer': directoryLink(directoryPerson('Alice Kim')),
    }, contacts: {
      'private': directoryPerson('ALICE Park').toJson(),
    });
    for (final query in ['  aLiCe  ', 'AL ICE', 'alice']) {
      await tester.enterText(search, query);
      await tester.pumpAndSettle();
      expect(row('peer'), findsOneWidget);
      expect(row('contact:private'), findsOneWidget);
    }
    await tester.tap(find.widgetWithText(ChoiceChip, '친구 연결'));
    await tester.pumpAndSettle();
    expect(row('peer'), findsOneWidget);
    expect(row('contact:private'), findsNothing);
    await tester.tap(find.widgetWithText(ChoiceChip, '직접 등록'));
    await tester.pumpAndSettle();
    expect(row('peer'), findsNothing);
    expect(row('contact:private'), findsOneWidget);
    await tester.enterText(search, 'alicekim');
    await tester.pumpAndSettle();
    expect(emptyResult, findsOneWidget);
    expect(emptyData, findsNothing);
    await tester.tap(find.widgetWithText(ChoiceChip, '전체 2'));
    await tester.pumpAndSettle();
    expect(row('peer'), findsOneWidget);
    expect(row('contact:private'), findsNothing);
    await tester.enterText(search, 'unknown');
    await tester.pumpAndSettle();
    expect(emptyResult, findsOneWidget);
    expect(emptyData, findsNothing);
    await tester.tap(find.byTooltip('검색어 지우기'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(search).controller!.text, isEmpty);
    expect(row('peer'), findsOneWidget);
    expect(row('contact:private'), findsOneWidget);
    expect(h.snapshots.requests, hasLength(2));
    expect(h.snapshots.cancellations, isEmpty);
    await h.finish(tester);
  });

  for (final source in [
    DirectorySnapshots.links,
    DirectorySnapshots.contacts
  ]) {
    testWidgets('$source error after data hides stale list and retries both',
        (tester) async {
      await h.mount(tester);
      await h.ready(tester,
          links: {'peer': directoryLink(friend)},
          contacts: {'private': contact.toJson()});
      h.snapshots.error(source);
      await tester.pumpAndSettle();
      expect(find.text('인연을 불러오지 못했어요'), findsOneWidget);
      expect(row('peer'), findsNothing);
      expect(row('contact:private'), findsNothing);
      expect(emptyData, findsNothing);
      expect(emptyResult, findsNothing);
      await tester.tap(find.text('다시 시도'));
      await tester.pump();
      expect(h.snapshots.requests, [
        DirectorySnapshots.links,
        DirectorySnapshots.contacts,
        DirectorySnapshots.links,
        DirectorySnapshots.contacts,
      ]);
      expect(
          h.snapshots.cancellations,
          unorderedEquals(
              [DirectorySnapshots.links, DirectorySnapshots.contacts]));
      h.snapshots.emit(DirectorySnapshots.links, {});
      await tester.pump();
      expect(emptyData, findsNothing);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      h.snapshots
          .emit(DirectorySnapshots.contacts, {'private': contact.toJson()});
      await tester.pumpAndSettle();
      await DirectoryHarness.showList(tester);
      expect(row('contact:private'), findsOneWidget);
      expect(find.text('인연을 불러오지 못했어요'), findsNothing);
      await h.finish(tester);
    });
  }

  testWidgets('invalid lunar contact remains repairable without chart creation',
      (tester) async {
    await h.mount(tester);
    await h.ready(tester, links: {
      'malformed': {'name': 'bad', 'card': 'not a card'},
    }, contacts: {
      'repair': {
        ...contact.toJson(),
        'birth': '2000-01-31',
        'lunar': true,
      },
      'malformed': {'birth': []},
    });
    expect(find.text('전체 3'), findsOneWidget);
    expect(find.text('정보 확인이 필요한 인연 3명'), findsOneWidget);
    expect(find.text(contact.name), findsOneWidget);
    expect(find.text('bad'), findsOneWidget);
    expect(find.byType(InyeonMapView), findsNothing);
    expect(tester.takeException(), isNull);
    expect(
        tester
            .widget<TextButton>(find.widgetWithText(TextButton, '해설 보기'))
            .onPressed,
        isNull);
    for (final key in [
      (PersonReadKind.link, 'malformed'),
      (PersonReadKind.contact, 'repair'),
      (PersonReadKind.contact, 'malformed'),
    ]) {
      final issue = find.byKey(ValueKey(key));
      await tester.scrollUntilVisible(issue, 200,
          scrollable: find.byType(Scrollable).first);
      expect(issue, findsOneWidget);
      expect(tester.widget<PersonReadIssueTile>(issue).issue.id, key.$2);
    }
    final repair = find.widgetWithText(PersonReadIssueTile, contact.name);
    final repairButton =
        find.descendant(of: repair, matching: find.text('정보 확인 및 복구'));
    await tester.scrollUntilVisible(repairButton, -200,
        scrollable: find.byType(Scrollable).first);
    await tester.tap(repairButton);
    await tester.pumpAndSettle();
    expect(find.text('지인 정보 확인 및 복구'), findsOneWidget);
    final input =
        tester.widget<BirthInputFields>(find.byType(BirthInputFields));
    expect(input.controller.birth!.day, 31);
    expect(input.controller.lunar, isTrue);
    expect(find.byType(RelationDetailScreen), findsNothing);
    await h.finish(tester);
  });

  for (final blocked in ['auth-mismatch', 'prefs-mismatch', 'offline']) {
    testWidgets('$blocked cannot show sensitive data or subscribe/write',
        (tester) async {
      if (blocked == 'auth-mismatch') {
        identity.auth.currentUser = identity.user(uid: 'other');
      } else if (blocked == 'prefs-mismatch') {
        await Prefs.instance.activateAccount('other');
      } else {
        h.profiles.offline = true;
        await tester.runAsync(h.session.refresh);
        expect(h.session.offline, isTrue);
      }
      expect(h.session.canUseSocial, isFalse);
      await h.mount(tester);
      await tester.pumpAndSettle();
      expect(find.text('프로필을 확인해 주세요'), findsOneWidget);
      expect(search, findsNothing);
      expect(find.text('추가'), findsNothing);
      expect(find.byType(InyeonMapView), findsNothing);
      expect(h.snapshots.requests, isEmpty);
      await h.finish(tester);
    });
  }

  testWidgets('account change removes loaded data and cancels both sources',
      (tester) async {
    await h.mount(tester);
    await h.ready(tester,
        links: {'peer': directoryLink(friend)},
        contacts: {'private': contact.toJson()});
    identity.auth.currentUser = identity.user(uid: 'other');
    identity.auth.changes.add(identity.auth.currentUser);
    await tester.pumpAndSettle();
    expect(find.text(friend.name), findsNothing);
    expect(find.text(contact.name), findsNothing);
    expect(search, findsNothing);
    expect(h.snapshots.requests, hasLength(2));
    expect(
        h.snapshots.cancellations,
        unorderedEquals(
            [DirectorySnapshots.links, DirectorySnapshots.contacts]));
    await h.finish(tester);
  });

  testWidgets('map action opens actual InyeonMapView with both parsed nodes',
      (tester) async {
    await h.mount(tester);
    await h.ready(tester,
        links: {'peer': directoryLink(friend)},
        contacts: {'private': contact.toJson()});
    await tester.tap(find.text('해설 보기'));
    await tester.pumpAndSettle();
    final map = tester.widget<InyeonMapView>(find.byType(InyeonMapView));
    expect(map.centerLabel, directoryMe.name);
    expect(map.centerCard.toJson(), SajuCard.of(directoryMe).toJson());
    expect(map.nodes.map((node) => node.id), ['peer', 'contact:private']);
    expect(map.nodes.first.card.toJson(), SajuCard.of(friend).toJson());
    expect(map.nodes.last.contact!.profile.toJson(), contact.toJson());
    expect(find.text('인연 지도'), findsOneWidget);
    h.verifyColors(tester, find.byType(InyeonMapView));
    await h.finish(tester);
  });

  testWidgets('offline refresh removes an already loaded sensitive directory',
      (tester) async {
    await h.mount(tester);
    await h.ready(tester,
        links: {'peer': directoryLink(friend)},
        contacts: {'private': contact.toJson()});
    h.profiles.offline = true;
    await tester.runAsync(h.session.refresh);
    await tester.pumpAndSettle();
    expect(h.session.offline, isTrue);
    expect(h.session.canUseSocial, isFalse);
    expect(find.text(friend.name), findsNothing);
    expect(find.text(contact.name), findsNothing);
    expect(find.text('추가'), findsNothing);
    expect(h.snapshots.requests, hasLength(2));
    expect(
        h.snapshots.cancellations,
        unorderedEquals(
            [DirectorySnapshots.links, DirectorySnapshots.contacts]));
    await h.finish(tester);
  });

  testWidgets(
      'map outlives directory key replacement but never adopts a new UID',
      (tester) async {
    await h.mount(tester);
    await h.ready(tester, links: {'peer': directoryLink(friend)});
    final oldDirectory = tester.element(find.byType(InyeonMapScreen));
    final oldState = tester.state(find
        .descendant(
            of: find.byType(InyeonMapScreen),
            matching:
                find.byWidgetPredicate((widget) => widget is StatefulWidget))
        .first);
    await tester.tap(find.text('해설 보기'));
    await tester.pumpAndSettle();
    final map = tester.widget<InyeonMapView>(find.byType(InyeonMapView));

    h.directoryGeneration.value++;
    await tester.pump();
    expect(oldDirectory.mounted, isFalse);
    expect(oldState.mounted, isFalse);
    await h.ready(tester, links: {'peer': directoryLink(friend)});
    expect(h.snapshots.requests, hasLength(4));
    expect(tester.widget<InyeonMapView>(find.byType(InyeonMapView)), same(map));
    final mapRow = find.byKey(const ValueKey('inyeon-person-peer'));
    await tester.ensureVisible(mapRow);
    await tester.pumpAndSettle();
    await tester.tap(mapRow);
    await tester.pumpAndSettle();
    final detail =
        tester.widget<RelationDetailScreen>(find.byType(RelationDetailScreen));
    expect(detail.node.id, 'peer');
    expect(detail.node.card.toJson(), SajuCard.of(friend).toJson());
    expect(detail.node.relation.score, map.nodes.single.relation.score);
    expect(detail.date, directoryDate);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    identity.auth.currentUser = identity.user(uid: 'other');
    identity.auth.changes.add(identity.auth.currentUser);
    await tester.pumpAndSettle();
    expect(find.byType(InyeonMapView), findsNothing);
    expect(find.text(friend.name), findsNothing);
    expect(find.byType(ProfileNotice), findsOneWidget);
    // A pointer callback already captured before the account switch is blocked too.
    map.onTapNode(map.nodes.single);
    await tester.pumpAndSettle();
    expect(find.byType(RelationDetailScreen), findsNothing);
    expect(h.snapshots.requests, hasLength(4));
    await h.finish(tester);
  });

  testWidgets(
      'three-element peer card remains a safe issue row but never enters chart',
      (tester) async {
    final valid = directoryLink(friend);
    final invalid = {
      'name': '잘못된 카드',
      'card': {
        ...SajuCard.of(contact).toJson(),
        'elements': [2, 2, 2]
      },
    };
    final before = [...h.disk.writes];
    await h.mount(tester);
    await h.ready(tester, links: {'invalid': invalid, 'peer': valid});
    expect(find.text('전체 2'), findsOneWidget);
    expect(find.text('정보 확인이 필요한 인연 1명'), findsOneWidget);
    expect(row('peer'), findsOneWidget);
    expect(row('invalid'), findsNothing);
    expect(find.text('잘못된 카드'), findsOneWidget);
    expect(find.byType(PersonReadIssueTile), findsOneWidget);
    expect(emptyData, findsNothing);
    expect(tester.takeException(), isNull);
    expect(valid, directoryLink(friend));
    expect((invalid['card'] as Map)['elements'], [2, 2, 2]);
    expect(h.disk.writes, before);
    await tester.tap(find.text('해설 보기'));
    await tester.pumpAndSettle();
    final map = tester.widget<InyeonMapView>(find.byType(InyeonMapView));
    expect(map.nodes.map((node) => node.id), ['peer']);
    expect(map.nodes.single.card.elementCounts, hasLength(5));
    expect(h.db.reads, isEmpty);
    await h.finish(tester);
  });

  for (final importing in [false, true]) {
    testWidgets(
        'rapid ${importing ? 'import' : 'add'} callbacks open only one modal',
        (tester) async {
      if (importing) {
        await tester.runAsync(() => Prefs.instance.rememberPartner(contact));
      }
      await h.mount(tester);
      await h.ready(tester);
      final VoidCallback action;
      if (importing) {
        final button = find.widgetWithText(TextButton, '궁합 상대 가져오기');
        await tester.ensureVisible(button);
        action = tester.widget<TextButton>(button).onPressed!;
      } else {
        action = tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, '추가'))
            .onPressed!;
      }
      action();
      action();
      await tester.pumpAndSettle();
      expect(
          find.byType(importing ? AlertDialog : BottomSheet,
              skipOffstage: false),
          findsOneWidget);
      if (importing) {
        await tester.tap(find.text('나중에'));
      } else {
        Navigator.of(tester.element(find.byType(BottomSheet))).pop();
      }
      await tester.pumpAndSettle();
      expect(
          find.byType(importing ? AlertDialog : BottomSheet,
              skipOffstage: false),
          findsNothing);
      expect(h.db.reads, isEmpty);
      expect(Prefs.instance.partnersImported, isFalse);
      await h.finish(tester);
    });
  }

  testWidgets('actual RootShell keeps one dark palette and scopes Inyeon type',
      (tester) async {
    await h.mount(tester, root: true);
    await h.ready(tester, links: {
      'seoyeon': directoryLink(friend),
      'jieun': directoryLink(directoryPerson('이지은', year: 1995)),
    }, contacts: {
      'minjun': contact.toJson()
    });
    expect(find.byType(RootShell), findsOneWidget);
    final nav = find.byType(NavigationBar);
    void verifyTheme(int index) {
      final inyeon = index == 1;
      final theme = Theme.of(tester.element(nav));
      final expected = inyeon ? InyeonTheme.build() : AppTheme.build();
      expect(tester.widget<NavigationBar>(nav).selectedIndex, index);
      expect(theme.brightness, Brightness.dark);
      expect(theme.colorScheme.surface,
          inyeon ? InyeonTheme.background : AppTheme.inkSoft);
      expect(theme.colorScheme.primary, expected.colorScheme.primary);
      expect(theme.colorScheme.onSurface, expected.colorScheme.onSurface);
      expect(theme.scaffoldBackgroundColor, expected.scaffoldBackgroundColor);
      expect(theme.navigationBarTheme.backgroundColor, AppTheme.inkSoft);
      expect(theme.navigationBarTheme.indicatorColor,
          expected.navigationBarTheme.indicatorColor);
      final material = tester.widget<Material>(
          find.descendant(of: nav, matching: find.byType(Material)).first);
      expect(material.color, expected.navigationBarTheme.backgroundColor);
      final destinations = tester.widget<NavigationBar>(nav).destinations;
      final destination = destinations[index] as NavigationDestination;
      // 선택 아이콘은 통통 튀는 PopIn으로 감싸여 있다.
      final selected = destination.selectedIcon!;
      final icon = (selected is PopIn ? selected.child : selected) as Icon;
      expect(icon.color, AppTheme.goldSoft);
      for (final screen in [HomeScreen, RecordScreen]) {
        final retained = find.byType(screen, skipOffstage: false);
        final retainedTheme = Theme.of(tester.element(retained));
        expect(retainedTheme.brightness, Brightness.dark);
        expect(retainedTheme.colorScheme.primary, AppTheme.gold);
        expect(retainedTheme.scaffoldBackgroundColor, AppTheme.ink);
      }
    }

    verifyTheme(0);
    expect(find.byType(HomeScreen), findsOneWidget);
    await tester.tap(find.descendant(of: nav, matching: find.text('인연')));
    await tester.pumpAndSettle();
    verifyTheme(1);
    h.verifyColors(tester, search);
    expect(find.text('전체 3'), findsOneWidget);
    await h.capture(tester, 'directory-with-tabs-390x844');
    await tester.tap(find.descendant(of: nav, matching: find.text('기록')));
    await tester.pumpAndSettle();
    verifyTheme(2);
    expect(find.byType(RecordScreen), findsOneWidget);
    await tester.tap(find.descendant(of: nav, matching: find.text('오늘')));
    await tester.pumpAndSettle();
    verifyTheme(0);
    // The fixture disables notifications; visiting Home must not ask permission.
    expect(h.notificationCalls, isNot(contains('requestNotificationsPermission')));
    expect(h.notificationCalls, contains('cancelAll'));
    expect(h.snapshots.requests, hasLength(2));
    expect(h.snapshots.cancellations, isEmpty);
    await h.finish(tester);
  });

  testWidgets('add choice rechecks account after its modal was opened',
      (tester) async {
    await h.mount(tester);
    await h.ready(tester);
    await tester.tap(find.text('추가'));
    await tester.pumpAndSettle();
    identity.auth.currentUser = identity.user(uid: 'other');
    await tester.tap(find.text('초대코드로 연결'));
    await tester.pumpAndSettle();
    expect(find.byType(InviteScreen), findsNothing);
    expect(find.byType(BirthInputFields), findsNothing);
    expect(h.db.reads, isEmpty);
    await h.finish(tester);
  });

  for (final invite in [false, true]) {
    testWidgets(
        'header add opens choices then actual ${invite ? 'invite' : 'input'}',
        (tester) async {
      await h.mount(tester);
      await h.ready(tester);
      await tester.tap(find.text('추가'));
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsOneWidget);
      expect(find.text('지인 직접 등록'), findsOneWidget);
      expect(find.text('초대코드로 연결'), findsOneWidget);
      h.verifyColors(tester, find.text('지인 직접 등록'));
      h.allowInviteWrites = invite;
      await tester.tap(find.text(invite ? '초대코드로 연결' : '지인 직접 등록'));
      await tester.pumpAndSettle();
      if (invite) {
        expect(find.byType(InviteScreen), findsOneWidget);
        expect(find.text('ABCDEF'), findsOneWidget);
        expect(
            tester
                .widget<InviteScreen>(find.byType(InviteScreen))
                .profile
                .toJson(),
            directoryMe.toJson());
      } else {
        expect(find.text('지인 등록'), findsOneWidget);
        expect(find.byType(BirthInputFields), findsOneWidget);
        expect(find.byType(InviteScreen), findsNothing);
      }
      await h.finish(tester);
    });
  }

  for (final width in [320.0, 390.0]) {
    testWidgets('actual directory, detail, and input at ${width.toInt()}px 2x',
        (tester) async {
      await h.mount(tester, width: width, scale: 2);
      await h.ready(tester,
          links: {'peer': directoryLink(friend)},
          contacts: {'private': contact.toJson()});
      for (final id in ['peer', 'contact:private']) {
        await tester.scrollUntilVisible(row(id), 200,
            scrollable: find.byType(Scrollable).first);
        await tester.ensureVisible(row(id));
        await tester.pumpAndSettle();
        expect(row(id).hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
      await tester.ensureVisible(row('peer'));
      await tester.tap(row('peer'));
      await tester.pumpAndSettle();
      expect(find.byType(RelationDetailScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('추가'), -300,
          scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      expect(find.text('추가').hitTestable(), findsOneWidget);
      await tester.tap(find.text('추가'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('지인 직접 등록'));
      await tester.pumpAndSettle();
      expect(find.byType(BirthInputFields), findsOneWidget);
      expect(tester.takeException(), isNull);
      await h.finish(tester);
    });
  }

  testWidgets('390x844 actual-widget export is opt-in', (tester) async {
    await h.mount(tester);
    await h.ready(tester, links: {
      'seoyeon': directoryLink(friend),
      'jieun': directoryLink(directoryPerson('이지은', year: 1995)),
    }, contacts: {
      'minjun': contact.toJson(),
    });
    expect(find.text('9월 20일 일요일'), findsOneWidget);
    await h.capture(tester, 'directory-390x844');
    await tester.tap(row('seoyeon'));
    await tester.pumpAndSettle();
    await h.capture(tester, 'detail-390x844');
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('추가'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('지인 직접 등록'));
    await tester.pumpAndSettle();
    await h.capture(tester, 'input-390x844');
    await h.finish(tester);
  });

  testWidgets('weekly report opens from the directory button', (tester) async {
    await h.mount(tester);
    await h.ready(tester,
        links: {'peer': directoryLink(friend)},
        contacts: {'private': contact.toJson()},
        asList: false);
    final button = find.byKey(const ValueKey('weekly-report-tile'));
    expect(button.hitTestable(), findsOneWidget);
    expect(find.byKey(const ValueKey('map-person-peer')).hitTestable(),
        findsOneWidget,
        reason: '입구가 지도를 첫 화면 밖으로 밀지 않는다');
    await tester.tap(button);
    await tester.pumpAndSettle();
    final screen =
        tester.widget<WeeklyReportScreen>(find.byType(WeeklyReportScreen));
    expect(screen.from, 'tab');
    expect(screen.people.map((p) => (p.name, p.pairKey)), {
      (friend.name, connIdOf('actor', 'peer')),
      (contact.name, 'c|private'),
    });
    expect(tester.takeException(), isNull);
    await h.finish(tester);
  });

  testWidgets('weekly notice tap closes open screens and opens the report',
      (tester) async {
    addTearDown(() => WeeklyLanding.instance.pending.value = false);
    await h.mount(tester, root: true);
    await h.ready(tester,
        links: {'peer': directoryLink(friend)}, asList: false);
    final nav = find.byType(NavigationBar);
    await tester.tap(find.descendant(of: nav, matching: find.text('오늘')));
    await tester.pumpAndSettle();
    Navigator.of(tester.element(nav)).push(MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('열려 있던 화면'))));
    await tester.pumpAndSettle();

    WeeklyLanding.instance.request();
    await tester.pumpAndSettle();
    expect(find.text('열려 있던 화면', skipOffstage: false), findsNothing);
    expect(
        tester
            .widget<NavigationBar>(find.byType(NavigationBar, skipOffstage: false))
            .selectedIndex,
        1);
    expect(
        tester
            .widget<WeeklyReportScreen>(find.byType(WeeklyReportScreen))
            .from,
        'notice');
    expect(WeeklyLanding.instance.pending.value, isFalse, reason: '한 번만');
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.byType(WeeklyReportScreen), findsNothing);
    expect(find.byType(InyeonMapScreen), findsOneWidget);
    await h.finish(tester);
  });

  testWidgets('weekly notice that started the app waits for the people list',
      (tester) async {
    addTearDown(() => WeeklyLanding.instance.pending.value = false);
    WeeklyLanding.instance.request();
    await h.mount(tester, root: true);
    final nav = find.byType(NavigationBar);
    expect(tester.widget<NavigationBar>(nav).selectedIndex, 1);
    expect(find.byType(WeeklyReportScreen), findsNothing);
    await h.ready(tester,
        links: {'peer': directoryLink(friend)}, asList: false);
    expect(find.byType(WeeklyReportScreen), findsOneWidget);
    await h.finish(tester);
  });
}
