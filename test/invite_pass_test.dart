import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/widgets/mascot.dart';
import 'package:neowana/core/analytics.dart';
import 'package:neowana/core/firebase_boot.dart';
import 'package:neowana/core/invite_pass.dart';
import 'package:neowana/core/prefs.dart';
import 'package:neowana/core/record_store.dart';
import 'package:neowana/core/theme.dart';
import 'package:neowana/core/today.dart';
import 'package:neowana/data/fortune_engine.dart';
import 'package:neowana/data/profile.dart';
import 'package:neowana/data/remote/connection_repo.dart';
import 'package:neowana/data/saju_card.dart';
import 'package:neowana/screens/detail_screen.dart';
import 'package:neowana/screens/inyeon/invite_screen.dart';
import 'package:neowana/screens/root_shell.dart';
import 'package:neowana/widgets/reward_gate.dart';
import 'package:shared_preferences/shared_preferences.dart';

Profile _p(String name, DateTime birth) =>
    Profile(name: name, birth: birth, gender: Gender.unspecified);

LinkPerson _link(String uid, String name, DateTime at) => LinkPerson(
  uid: uid,
  name: name,
  card: SajuCard.of(_p(name, DateTime(1995, 5, 17))),
  createdAt: Timestamp.fromDate(at),
);

void main() {
  final pass = InvitePass.instance;

  setUp(() async {
    FirebaseBoot.ready = false;
    SharedPreferences.setMockInitialValues({'notify_enabled': false});
    await Prefs.init();
    pass.reset();
  });

  group('이용권 기간', () {
    DateTime? last(List<DateTime> at) => Prefs.passLastDayOf(at);

    test('연결한 날부터 3일, 없으면 없다', () {
      expect(last([]), isNull);
      expect(last([DateTime(2026, 9, 30, 23, 50)]), DateTime(2026, 10, 2));
    });

    test('남아 있을 때 또 연결되면 끝난 다음 날부터 이어 붙인다', () {
      expect(
        last([DateTime(2026, 9, 30, 9), DateTime(2026, 9, 30, 21)]),
        DateTime(2026, 10, 5),
      );
      expect(
        last([DateTime(2026, 10, 1), DateTime(2026, 9, 30)]),
        DateTime(2026, 10, 5),
        reason: '순서와 상관없이',
      );
      expect(
        last([DateTime(2026, 9, 1), DateTime(2026, 9, 30)]),
        DateTime(2026, 10, 2),
        reason: '끝난 뒤의 연결은 새로 3일',
      );
      expect(
        Prefs.passWindowsOf([DateTime(2026, 9, 1), DateTime(2026, 9, 30)]),
        [
          (DateTime(2026, 9, 1), DateTime(2026, 9, 3)),
          (DateTime(2026, 9, 30), DateTime(2026, 10, 2)),
        ],
        reason: '사이의 빈 날은 열리지 않는다',
      );
    });
  });

  group('기록', () {
    test('상대마다 처음 본 시각만 남기고, 이용권이 덮는 날은 잠금이 열린다', () async {
      await Prefs.instance.activateAccount('me');
      final first = DateTime(2026, 9, 30, 10);
      expect(await Prefs.instance.addPassGrants('me', {'a': first}), {'a'});
      expect(
        await Prefs.instance.addPassGrants('me', {'a': DateTime(2026, 10, 20)}),
        isEmpty,
        reason: '끊었다 다시 이어도 새로 주지 않는다',
      );
      expect(Prefs.instance.passLastDay, DateTime(2026, 10, 2));
      for (final f in [
        Prefs.featureDetail,
        Prefs.featureTarot,
        Prefs.featureCompat,
        Prefs.featureRelation,
      ]) {
        expect(Prefs.instance.isUnlocked(f, DateTime(2026, 10, 2)), isTrue);
        expect(Prefs.instance.isUnlocked(f, DateTime(2026, 10, 3)), isFalse);
        expect(Prefs.instance.isUnlocked(f, DateTime(2026, 9, 29)), isFalse);
      }

      await Prefs.instance.activateAccount('other');
      expect(Prefs.instance.passLastDay, isNull, reason: '계정마다 따로');
      expect(
        Prefs.instance.isUnlocked(Prefs.featureDetail, DateTime(2026, 10, 1)),
        isFalse,
      );
    });

    test('새 연결은 한 번 알리고, 오래된 연결은 조용히 기록만 한다', () async {
      await Prefs.instance.activateAccount('me');
      final now = DateTime.now();
      await pass.observe('me', [
        _link('old', '오래전', now.subtract(const Duration(days: 40))),
      ]);
      expect(pass.news.value, isNull);
      expect(Prefs.instance.passGrants.keys, ['old']);

      await pass.observe('me', [
        _link('old', '오래전', now.subtract(const Duration(days: 40))),
        _link('a', '지수', now),
        _link('b', '민지', now),
      ]);
      final news = pass.news.value!;
      expect(news.others, 1);
      expect(news.lastDay, Prefs.instance.passLastDay);
      expect(news.message, startsWith('${news.name}님 외 1명과 연결돼서 '));
      expect(pass.announcedFor('지수'), isTrue);
      expect(Prefs.instance.passCovers(Today.instance.date), isTrue);

      pass.news.value = null;
      await pass.observe('me', [_link('a', '지수', now)]);
      expect(pass.news.value, isNull, reason: '같은 사람은 다시 알리지 않는다');
    });

    test('다른 계정의 목록이나 시각이 아직 없는 연결은 건너뛴다', () async {
      await Prefs.instance.activateAccount('me');
      await pass.observe('someone', [_link('a', '지수', DateTime.now())]);
      await pass.observe('me', [
        LinkPerson(
          uid: 'b',
          name: '민지',
          card: SajuCard.of(_p('민지', DateTime(1996, 2, 3))),
        ),
      ]);
      expect(Prefs.instance.passGrants, isEmpty);
      expect(pass.news.value, isNull);
    });

    test('초대 문구에 둘 다 받는 이용권을 알린다', () {
      expect(
        inviteShareText('하늘', 'GHJKLM'),
        contains('연결되면 우리 둘 다 3일 동안 광고 없이 해설을 볼 수 있어요'),
      );
    });
  });

  group('화면', () {
    final logged = <String>[];
    setUp(() {
      logged.clear();
      Analytics.sink = (name, _) => logged.add(name);
    });
    tearDownAll(() => Analytics.sink = null);

    Future<void> pump(
      WidgetTester tester,
      Widget home, {
      double scale = 1,
    }) async {
      tester.view
        ..physicalSize = const Size(1080, 2400)
        ..devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: home,
        ),
      );
      await tester.pumpAndSettle();
    }

    for (final scale in [1.0, 1.3]) {
      testWidgets('큰 글씨($scale)에서도 잠금 화면과 초대 안내가 넘치지 않는다', (tester) async {
        final who = _p('지수', DateTime(1995, 5, 17));
        final fortune = const FortuneEngine().generate(
          who,
          Today.instance.date,
        );
        await pump(
          tester,
          DetailScreen(fortune: fortune, profile: who),
          scale: scale,
        );
        expect(find.textContaining(keepWords('친구를 초대해 연결하면')), findsOneWidget);
        expect(tester.takeException(), isNull);

        await pump(
          tester,
          const Scaffold(body: Center(child: InvitePassNote())),
          scale: scale,
        );
        expect(find.text('🎟 연결되면 둘 다 3일 동안 광고 없이 해설을 봐요'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('이용권이 남아 있으면 광고 없이 바로 열린다', (tester) async {
      await tester.runAsync(() async {
        await Prefs.instance.activateAccount('me');
        await Prefs.instance.addPassGrants('me', {'a': DateTime.now()});
      });
      final who = _p('지수', DateTime(1995, 5, 17));
      final fortune = const FortuneEngine().generate(who, Today.instance.date);
      await pump(tester, DetailScreen(fortune: fortune, profile: who));
      expect(find.byType(RewardGate), findsNothing);
      await pump(tester, const Scaffold(body: Center(child: InvitePassNote())));
      expect(find.textContaining('까지 광고 없이 열려요'), findsOneWidget);
    });

    testWidgets('잠금 화면에서 친구 초대를 누르면 화면을 닫고 인연 탭으로 간다', (tester) async {
      final me = _p('민지', DateTime(1996, 2, 3));
      await tester.runAsync(() async {
        await RecordStore.init();
        await Prefs.instance.saveProfile(me);
      });
      await pump(tester, RootShell(onProfileChanged: () {}));
      final shell = tester.element(find.byType(RootShell));
      Navigator.of(shell).push(
        MaterialPageRoute<void>(
          builder: (_) => DetailScreen(
            fortune: const FortuneEngine().generate(me, Today.instance.date),
            profile: me,
          ),
        ),
      );
      await tester.pumpAndSettle();
      // 작은 화면에서는 안내가 길어 아래로 밀어야 보인다(막 안은 스크롤된다).
      await tester.ensureVisible(find.textContaining(keepWords('친구를 초대해 연결하면')));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining(keepWords('친구를 초대해 연결하면')));
      await tester.pumpAndSettle();
      expect(find.byType(DetailScreen), findsNothing);
      final bar = tester.widget<NavigationBar>(find.byType(NavigationBar));
      expect(bar.selectedIndex, 1);
      expect(logged, contains('invite_pass_tap'));
    });

    testWidgets('새 이용권 소식은 앱 셸이 한 번 띄운다', (tester) async {
      final me = _p('민지', DateTime(1996, 2, 3));
      await tester.runAsync(() async {
        await RecordStore.init();
        await Prefs.instance.saveProfile(me);
      });
      await pump(tester, RootShell(onProfileChanged: () {}));
      pass.news.value = PassNews(
        name: '지수',
        others: 0,
        lastDay: DateTime(2026, 10, 2),
      );
      await tester.pump();
      expect(
        find.text('🎟 지수님과 연결돼서 10월 2일까지 광고 없이 해설을 볼 수 있어요'),
        findsOneWidget,
      );
      expect(pass.news.value, isNull);
      expect(logged, contains('invite_pass_grant'));
    });
  });
}
