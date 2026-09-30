import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/analytics.dart';
import 'package:neowana/core/daily_notice.dart';
import 'package:neowana/core/prefs.dart';
import 'package:neowana/core/theme.dart';
import 'package:neowana/core/today.dart';
import 'package:neowana/data/compatibility.dart';
import 'package:neowana/data/fortune_engine.dart';
import 'package:neowana/data/group_compat.dart';
import 'package:neowana/data/profile.dart';
import 'package:neowana/data/saju_card.dart';
import 'package:neowana/data/zodiac_engine.dart';
import 'package:neowana/screens/group_compat_screen.dart';
import 'package:neowana/screens/tarot_screen.dart';
import 'package:neowana/screens/zodiac_screen.dart';
import 'package:neowana/widgets/daily_share_card.dart';
import 'package:neowana/widgets/share_card.dart';
import 'package:share_plus/share_plus.dart';
// ignore: depend_on_referenced_packages
import 'package:share_plus_platform_interface/share_plus_platform_interface.dart'
    show SharePlatform;
import 'package:shared_preferences/shared_preferences.dart';

class _SharePlatform extends SharePlatform {
  final calls = <ShareParams>[];

  @override
  Future<ShareResult> share(ShareParams params) async {
    calls.add(params);
    return const ShareResult('mock', ShareResultStatus.success);
  }
}

Profile _p(String name, DateTime birth) =>
    Profile(name: name, birth: birth, gender: Gender.unspecified);

GroupMember _m(
  String id,
  String name,
  DateTime birth, [
  GroupSource source = GroupSource.recent,
]) => GroupMember(
  id: id,
  name: name,
  card: SajuCard.of(_p(name, birth)),
  source: source,
);

/// 게으른 ListView는 화면 밖 줄을 아직 안 만들었을 수 있어 먼저 굴리고,
/// 실제로 눌릴 자리까지 끌어온 뒤 누른다.
Future<void> tapVisible(WidgetTester tester, Finder target) async {
  if (target.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      target,
      240,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await tester.ensureVisible(target.first);
  await tester.pumpAndSettle();
  expect(target.hitTestable(), findsWidgets);
  await tester.tap(target.hitTestable().first);
  await tester.pumpAndSettle();
}

void main() {
  final date = DateTime(2026, 9, 29);
  final me = _p('지수', DateTime(1995, 5, 17));

  group('공유 문구', () {
    test('모든 문구에 경로별 설치 링크가 붙는다', () {
      final fortune = const FortuneEngine().generate(me, date);
      final board = ZodiacEngine.boardOf(SignKind.animal, date);
      final g = groupCompatOf([
        _m('me', '지수', DateTime(1995, 5, 17), GroupSource.me),
        _m('a', '민지', DateTime(1996, 2, 3)),
        _m('b', '현우', DateTime(1994, 11, 30)),
      ], date: date);
      for (final (text, source) in [
        (dailyShareText('지수', fortune), 'daily_share'),
        (tarotShareText(const ['별', '달', '태양']), 'tarot_share'),
        (zodiacShareText(board, '돼지띠'), 'zodiac_share'),
        (groupShareText(g), 'group_share'),
      ]) {
        expect(text, contains('utm_source%3D$source'));
        expect(text, contains('com.mintchoco.neowana'));
      }
    });

    test('오늘 운세 문구는 이름이 없으면 호칭을 빼고, 생일은 넣지 않는다', () {
      final fortune = const FortuneEngine().generate(me, date);
      expect(
        dailyShareText('지수', fortune),
        startsWith('지수님 오늘 총운 ${fortune.total}점 — "${fortune.headline}"'),
      );
      expect(dailyShareText('  ', fortune), startsWith('오늘 총운 '));
      expect(dailyShareText('지수', fortune), isNot(contains('1995')));
    });

    test('띠·별자리 문구는 1위와 내 순위를 담는다', () {
      for (final kind in SignKind.values) {
        final board = ZodiacEngine.boardOf(kind, date);
        final label = board.signs[4].label;
        final text = zodiacShareText(board, label);
        expect(text, contains('1위는 ${board.signs.first.label}!'));
        expect(text, contains('내 $label는 5위'));
        expect(
          text,
          startsWith(kind == SignKind.animal ? '오늘 띠별 운세' : '오늘 별자리 운세'),
        );
      }
    });

    test('타로 문구는 세 장을 순서대로 잇는다', () {
      expect(
        tarotShareText(const ['별', '달', '태양']),
        startsWith('오늘의 타로 세 장: 별 · 달 · 태양\n'),
      );
    });
  });

  group('모임 궁합 계산', () {
    final members = [
      _m('me', '지수', DateTime(1995, 5, 17), GroupSource.me),
      _m('a', '민지', DateTime(1996, 2, 3)),
      _m('b', '현우', DateTime(1994, 11, 30)),
      _m('c', '서연', DateTime(1997, 8, 8)),
      _m('d', '도윤', DateTime(1993, 1, 21)),
    ];

    test('모든 쌍을 두 사람 궁합과 같은 점수로 계산하고 높은 순으로 줄 세운다', () {
      final g = groupCompatOf(members, date: date);
      expect(g.pairs, hasLength(10));
      for (final p in g.pairs) {
        expect(
          p.score,
          compatScoreOf(mine: p.a.card, theirs: p.b.card, date: date).score,
        );
      }
      for (var i = 1; i < g.pairs.length; i++) {
        expect(g.pairs[i - 1].score, greaterThanOrEqualTo(g.pairs[i].score));
      }
      expect(g.best, same(g.pairs.first));
      expect(g.rival, same(g.pairs.last));
      final names = {for (final p in g.pairs) p.names};
      expect(names, hasLength(10));
    });

    test('분위기 메이커는 평균이 가장 높은 사람이다', () {
      final g = groupCompatOf(members, date: date);
      double avg(GroupMember m) {
        final mine = g.pairs.where((p) => p.a.id == m.id || p.b.id == m.id);
        return mine.fold<int>(0, (s, p) => s + p.score) / mine.length;
      }

      final best = members.map(avg).reduce((a, b) => a > b ? a : b);
      expect(avg(g.maker), best);
      expect(g.makerAverage, avg(g.maker).round());
    });

    test('같은 입력이면 같은 순서가 나온다', () {
      final a = groupCompatOf(members, date: date);
      final b = groupCompatOf(members, date: date);
      expect(
        [for (final p in a.pairs) p.names],
        [for (final p in b.pairs) p.names],
      );
    });

    test('모든 점수가 같으면 티격태격 콤비를 뽑지 않는다', () {
      final birth = DateTime(1995, 5, 17);
      final g = groupCompatOf([
        _m('1', '가', birth),
        _m('2', '나', birth),
        _m('3', '다', birth),
      ], date: date);
      expect(g.rival, isNull);
    });

    test('3명보다 적으면 계산하지 않는다', () {
      expect(
        () => groupCompatOf(members.take(2).toList(), date: date),
        throwsArgumentError,
      );
    });

    test('같은 사람은 한 번만 남기고, 이름 없는 사람에게 번호를 붙인다', () {
      final merged = mergeGroupCandidates([
        _m('r1', '민지', DateTime(1996, 2, 3)),
        _m('r2', '', DateTime(1990, 1, 1)),
        _m('i1', '민지', DateTime(1996, 2, 3), GroupSource.inyeon),
        _m('i2', ' ', DateTime(1991, 1, 1), GroupSource.inyeon),
        _m('i3', '민지', DateTime(1999, 9, 9), GroupSource.inyeon),
      ]);
      expect([for (final m in merged) m.id], ['r1', 'r2', 'i2', 'i3']);
      expect([for (final m in merged) m.name], ['민지', '친구 1', '친구 2', '민지']);
    });
  });

  group('공유 카드 화면', () {
    final platform = _SharePlatform();
    final original = SharePlatform.instance;
    final logged = <(String, Map<String, Object>)>[];

    List<Object?> shares() => [
      for (final (name, params) in logged)
        if (name == 'share') params['content_type'],
    ];

    setUpAll(() => SharePlatform.instance = platform);
    tearDownAll(() {
      SharePlatform.instance = original;
      Analytics.sink = null;
    });
    setUp(() async {
      platform.calls.clear();
      logged.clear();
      Analytics.sink = (name, params) => logged.add((name, params));
      SharedPreferences.setMockInitialValues({});
      await Prefs.init();
      ZodiacEngine.resetCache();
    });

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

    Future<void> openPreview(WidgetTester tester, Widget card) async {
      await pump(
        tester,
        Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () => showSharePreview(
                  context,
                  card: card,
                  fileName: 'f',
                  text: 't',
                  type: 'daily',
                ),
                child: const Text('열기'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();
    }

    /// 실제 캡처는 엔진 비동기라 runAsync 안에서 기다린다.
    Future<void> shareAndWait(WidgetTester tester) async {
      await tester.tap(find.text('공유하기'));
      for (var i = 0; i < 50 && platform.calls.isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      await tester.pumpAndSettle();
    }

    testWidgets('오늘 운세 카드는 폰 크기에서 넘치지 않고, 공유하면 시트가 닫힌다', (tester) async {
      final fortune = const FortuneEngine().generate(me, date);
      await openPreview(tester, DailyShareCard(name: '지수', fortune: fortune));
      expect(find.text('지수님의 오늘'), findsOneWidget);
      expect(find.text('${fortune.total}'), findsOneWidget);
      expect(find.text('직장·학업'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await shareAndWait(tester);
      expect(platform.calls, hasLength(1));
      expect(platform.calls.single.files, hasLength(1));
      expect(shares(), contains('daily'));
      expect(find.text('공유하기'), findsNothing);
    });

    testWidgets('큰 글씨에서도 오늘 운세·띠·별자리 카드가 넘치지 않는다', (tester) async {
      final fortune = const FortuneEngine().generate(me, date);
      for (final scale in [1.0, 1.3]) {
        for (final card in <Widget>[
          DailyShareCard(name: '가나다라마바사아자차카타', fortune: fortune),
          for (final kind in SignKind.values)
            ZodiacShareCard(
              board: ZodiacEngine.boardOf(kind, date),
              myLabel: ZodiacEngine.boardOf(kind, date).signs[7].label,
            ),
        ]) {
          await pump(
            tester,
            Scaffold(
              body: SingleChildScrollView(
                child: Padding(padding: const EdgeInsets.all(24), child: card),
              ),
            ),
            scale: scale,
          );
          expect(
            tester.takeException(),
            isNull,
            reason: '${card.runtimeType} x$scale',
          );
        }
      }
    });

    testWidgets('띠 화면에서 12개 순위 카드를 공유한다', (tester) async {
      await pump(tester, ZodiacScreen(profile: me, date: date));
      await tapVisible(tester, find.text('오늘 띠 순위 공유하기'));
      final board = ZodiacEngine.boardOf(SignKind.animal, date);
      final sheet = find.byType(SharePreviewSheet);
      for (final s in board.signs) {
        expect(
          find.descendant(of: sheet, matching: find.text(s.label)),
          findsOneWidget,
        );
      }
      expect(tester.takeException(), isNull);
      await shareAndWait(tester);
      expect(platform.calls.single.text, contains('zodiac_share'));
      expect(shares(), contains('zodiac'));
    });

    testWidgets('타로는 세 장을 다 뒤집어야 공유 버튼이 생기고, 해석은 싣지 않는다', (tester) async {
      withClock(Clock.fixed(date), Today.instance.refresh);
      addTearDown(Today.instance.refresh);
      await pump(tester, TarotScreen(profile: me));
      expect(find.text('오늘의 카드 공유하기'), findsNothing);
      for (var i = 0; i < 3; i++) {
        await tester.tap(find.text('✦').first);
        await tester.pumpAndSettle();
      }
      await tapVisible(tester, find.text('오늘의 카드 공유하기'));
      expect(find.text('오늘의 타로 세 장'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await shareAndWait(tester);
      final text = platform.calls.single.text!;
      expect(text, startsWith('오늘의 타로 세 장: '));
      expect(text, contains('tarot_share'));
    });
  });

  group('모임 궁합 화면', () {
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await Prefs.init();
    });

    // 저장은 가짜 시간 밖에서 끝나야 해서 runAsync로 넣는다.
    Future<void> seed(WidgetTester tester, List<Profile> partners) =>
        tester.runAsync(() async {
          for (final p in partners) {
            await Prefs.instance.rememberPartner(p);
          }
        });

    Future<void> pump(
      WidgetTester tester, {
      Future<List<NoticePerson>> Function()? inyeon,
    }) async {
      tester.view
        ..physicalSize = const Size(1080, 2400)
        ..devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(),
          home: GroupCompatScreen(profile: me, date: date, loadInyeon: inyeon),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('최근 상대와 인연을 합쳐 고르고, 궁합표와 수상을 보여준다', (tester) async {
      await seed(tester, [
        _p('민지', DateTime(1996, 2, 3)),
        _p('', DateTime(1994, 11, 30)),
      ]);
      await pump(
        tester,
        inyeon: () async => [
          NoticePerson(
            name: '민지',
            card: SajuCard.of(_p('민지', DateTime(1996, 2, 3))),
            pairKey: 'dup',
          ),
          NoticePerson(
            name: '서연',
            card: SajuCard.of(_p('서연', DateTime(1997, 8, 8))),
            pairKey: 'x',
          ),
        ],
      );

      expect(find.text('민지'), findsOneWidget);
      expect(find.text('친구 1'), findsOneWidget);
      expect(find.text('서연'), findsOneWidget);
      expect(find.text('2명 이상 골라 주세요'), findsWidgets);
      expect(tester.takeException(), isNull);

      await tapVisible(tester, find.text('민지'));
      await tapVisible(tester, find.text('서연'));
      await tapVisible(tester, find.text('3명 궁합표 보기'));

      expect(find.text('우리 모임 궁합표'), findsOneWidget);
      expect(find.text('최고의 짝꿍'), findsOneWidget);
      expect(find.text('분위기 메이커'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tapVisible(tester, find.text('궁합표 이미지로 공유'));
      expect(find.byType(GroupShareCard), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('인연을 못 불러와도 최근 상대로 쓸 수 있고, 6명을 넘기지 않는다', (tester) async {
      await seed(tester, [
        for (var i = 0; i < 5; i++)
          _p('친구$i', DateTime(1990 + i, 1 + i, 1 + i)),
      ]);
      await pump(tester, inyeon: () async => throw StateError('offline'));
      expect(find.text('인연 목록을 불러오는 중이에요…'), findsNothing);
      for (var i = 0; i < 5; i++) {
        await tapVisible(tester, find.text('친구$i'));
      }
      await tester.drag(find.byType(Scrollable).first, const Offset(0, 2000));
      await tester.pumpAndSettle();
      expect(find.text('5/$groupMaxOthers'), findsOneWidget);
      await tapVisible(tester, find.text('6명 궁합표 보기'));
      expect(find.text('모든 조합'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
