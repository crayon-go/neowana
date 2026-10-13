import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/analytics.dart';
import 'package:neowana/core/firebase_boot.dart';
import 'package:neowana/core/install_invite.dart';
import 'package:neowana/core/prefs.dart';
import 'package:neowana/core/record_store.dart';
import 'package:neowana/core/theme.dart';
import 'package:neowana/data/compat_challenge.dart';
import 'package:neowana/data/compatibility.dart';
import 'package:neowana/data/profile.dart';
import 'package:neowana/data/saju_card.dart';
import 'package:neowana/screens/challenge_screen.dart';
import 'package:neowana/screens/root_shell.dart';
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

String _referrerOf(String link) => Uri.parse(link).queryParameters['referrer']!;

void main() {
  final date = DateTime(2026, 9, 30);
  final sender = _p('지수', DateTime(1995, 5, 17));
  final me = _p('민지', DateTime(1996, 2, 3));
  final invite = InstallInvite.instance;

  setUp(() async {
    FirebaseBoot.ready = false;
    SharedPreferences.setMockInitialValues({'notify_enabled': false});
    await Prefs.init();
    invite.reset();
  });

  group('도전장 링크', () {
    test('사주 요약과 초대코드가 설치 링크를 거쳐 그대로 돌아온다', () {
      final card = SajuCard.of(sender);
      final link = challengeLink(CompatChallenge(card: card, invite: 'GHJKLM'));
      final back = InstallInvite.parseChallenge(_referrerOf(link))!;
      expect(back.card.name, '지수');
      expect(back.card.gan, card.gan);
      expect(back.card.yearZhi, card.yearZhi);
      expect(back.card.elementCounts, card.elementCounts);
      expect(back.invite, 'GHJKLM');
      expect(InstallInvite.parse(_referrerOf(link)), 'GHJKLM');
      expect(_referrerOf(link), startsWith('utm_source=challenge&'));
    });

    test('링크에 생년월일을 싣지 않는다', () {
      final link = challengeLink(CompatChallenge(card: SajuCard.of(sender)));
      final referrer = _referrerOf(link);
      expect(referrer, isNot(contains('1995')));
      expect(referrer, isNot(contains('0517')));
      expect(Uri.splitQueryString(referrer).keys, {'utm_source', 'ch', 'cn'});
    });

    test('버전·범위·합·이름 길이가 어긋나면 버린다', () {
      CompatChallenge? of(String ch, [String cn = '지수']) =>
          CompatChallenge.fromQuery({'ch': ch, 'cn': cn});
      expect(of('1.0.0.11211'), isNotNull, reason: '시주 모름 — 합 6');
      expect(of('1.0.0.22211'), isNotNull, reason: '시주 앎 — 합 8');
      expect(of('1.0.0.22111'), isNull, reason: '합 6·8만 허용');
      expect(of('1.0.0.22221'), isNull, reason: '합 6·8만 허용');
      expect(of('1.0.0.90000'), isNull, reason: '한 오행은 8개까지');
      expect(of('1.9.11.22121')!.card.gan.index, 9);
      expect(of('2.0.0.22211'), isNull, reason: '모르는 버전');
      expect(of('1.10.0.22211'), isNull, reason: '일간은 0~9');
      expect(of('1.0.12.22211'), isNull, reason: '년지는 0~11');
      expect(of('1.0.0.2221'), isNull);
      expect(of('1.0.0.2221x'), isNull);
      expect(of('1.0.0.22211', '가나다라마바사아자차카타파'), isNull, reason: '13자');
      expect(of('1.0.0.22211', ' 지\n수 ')!.card.name, '지수');
      expect(CompatChallenge.fromQuery({'cn': '지수'}), isNull);
      expect(InstallInvite.parseChallenge('invite=GHJKLM'), isNull);
      expect(InstallInvite.parseChallenge('ch=%E0%A4%A'), isNull);
    });

    test('초대코드가 있을 때만 앱이 있는 사람용 안내를 붙이고, 점수는 싣지 않는다', () {
      final card = SajuCard.of(sender);
      final without = challengeShareText(CompatChallenge(card: card));
      final withCode = challengeShareText(
        CompatChallenge(card: card, invite: 'GHJKLM'),
      );
      expect(without, startsWith('지수님이 궁합 도전장을 보냈어요'));
      expect(without, isNot(contains('초대코드')));
      expect(withCode, contains('초대코드 [GHJKLM]'));
      final noName = CompatChallenge(
        card: SajuCard.of(_p(' ', DateTime(1995, 5, 17))),
      );
      expect(challengeShareText(noName), startsWith('친구분이 궁합 도전장을'));
      expect(noName.senderCall, '친구분');
      expect(CompatChallenge(card: card).senderCall, '지수님');
      expect(without, isNot(contains('점\n')));
    });

    test('결과는 두 사람 궁합과 같은 점수이고, 다시 열어도 같다', () {
      final c = CompatChallenge(card: SajuCard.of(sender));
      final a = challengeResultOf(me: me, challenge: c, date: date);
      final b = challengeResultOf(me: me, challenge: c, date: date);
      expect(
        a.score,
        compatibilityOf(me: me, partner: sender, date: date).score,
      );
      expect(a.headline, b.headline);
    });
  });

  group('설치 후 도전장', () {
    final referrer = _referrerOf(
      challengeLink(
        CompatChallenge(card: SajuCard.of(sender), invite: 'GHJKLM'),
      ),
    );

    test('한 번 읽어 저장하고, 첫 화면에는 한 번만 띄운다', () async {
      var reads = 0;
      Future<String?> read() async {
        reads++;
        return referrer;
      }

      await invite.capture(read: read);
      expect(invite.challenge.value!.senderName, '지수');
      expect(invite.pending.value, 'GHJKLM');
      expect(invite.takeLanding(), isFalse, reason: '도전장 결과가 먼저');

      invite.reset();
      await invite.capture(read: read);
      expect(reads, 1);
      expect(invite.challenge.value!.card.name, '지수', reason: '저장본에서 복원');

      expect(invite.takeChallengeLanding(), isNotNull);
      expect(invite.takeChallengeLanding(), isNull, reason: '저장 전 두 번째 호출');
      await Future<void>.delayed(Duration.zero);
      invite.reset();
      await invite.capture(read: read);
      expect(invite.takeChallengeLanding(), isNull, reason: '다시 켠 뒤');

      await invite.consume();
      expect(invite.challenge.value, isNotNull, reason: '연결해도 다시 볼 수 있다');
    });

    test('일반 설치에는 도전장이 없다', () async {
      await invite.capture(read: () async => 'utm_source=google-play');
      expect(invite.challenge.value, isNull);
      expect(invite.takeChallengeLanding(), isNull);
    });
  });

  group('화면', () {
    final platform = _SharePlatform();
    final original = SharePlatform.instance;
    final logged = <String>[];

    setUpAll(() => SharePlatform.instance = platform);
    tearDownAll(() {
      SharePlatform.instance = original;
      Analytics.sink = null;
    });
    setUp(() {
      platform.calls.clear();
      logged.clear();
      Analytics.sink = (name, params) => logged.add(
        name == 'share' ? 'share:${params['content_type']}' : name,
      );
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

    testWidgets('도전장 이미지는 점수를 비우고, 로그인 없이도 링크를 보낸다', (tester) async {
      await pump(
        tester,
        Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () => sendChallenge(context, sender),
                child: const Text('열기'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();
      expect(find.byType(ChallengeTeaserCard), findsOneWidget);
      expect(find.text('?'), findsOneWidget);
      expect(find.textContaining('생년월일은 담기지 않아요'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await shareAndWait(tester);
      final text = platform.calls.single.text!;
      expect(text, startsWith('지수님이 궁합 도전장을 보냈어요'));
      final back = InstallInvite.parseChallenge(
        _referrerOf(text.split('\n')[2]),
      )!;
      expect(back.card.name, '지수');
      expect(back.invite, isNull);
      expect(logged, contains('share:challenge'));
    });

    for (final scale in [1.0, 1.3]) {
      testWidgets('큰 글씨($scale)에서도 도전장·결과 카드가 넘치지 않는다', (tester) async {
        final long = _p('가나다라마바사아자차카타', DateTime(1995, 5, 17));
        await pump(
          tester,
          Scaffold(
            body: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: ChallengeTeaserCard(card: SajuCard.of(long)),
              ),
            ),
          ),
          scale: scale,
        );
        expect(tester.takeException(), isNull);
        await pump(
          tester,
          ChallengeScreen(
            profile: long,
            challenge: CompatChallenge(
              card: SajuCard.of(long),
              invite: 'GHJKLM',
            ),
            date: date,
          ),
          scale: scale,
        );
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('결과 화면은 점수와 근거를 보이고, 공유하면 내 도전장 링크가 붙는다', (tester) async {
      final challenge = CompatChallenge(
        card: SajuCard.of(sender),
        invite: 'GHJKLM',
      );
      final r = challengeResultOf(me: me, challenge: challenge, date: date);
      await pump(
        tester,
        ChallengeScreen(profile: me, challenge: challenge, date: date),
      );
      expect(find.text('💌 지수님이 보낸 도전장'), findsOneWidget);
      expect(find.text(r.headline), findsOneWidget);
      expect(find.text('지수님과 인연 맺기'), findsOneWidget);
      expect(logged, contains('challenge_open'));

      await tester.tap(find.text('결과 공유하기'));
      await tester.pumpAndSettle();
      expect(find.text('${r.score}'), findsWidgets);
      await shareAndWait(tester);
      final text = platform.calls.single.text!;
      expect(text, startsWith('지수 · 민지 오늘 궁합 ${r.score}점'));
      final mine = InstallInvite.parseChallenge(
        _referrerOf(text.split('\n')[2]),
      )!;
      expect(mine.card.name, '민지', reason: '받은 사람이 다음 도전장을 보낸다');
      expect(logged, contains('share:challenge_reply'));
    });

    testWidgets('궁합 보기에서 다시 열면 연결 버튼 대신 인연 탭을 안내한다', (tester) async {
      await pump(
        tester,
        ChallengeScreen(
          profile: me,
          challenge: CompatChallenge(
            card: SajuCard.of(sender),
            invite: 'GHJKLM',
          ),
          date: date,
          canConnect: false,
        ),
      );
      expect(find.text('지수님과 인연 맺기'), findsNothing);
      expect(find.textContaining('인연 탭의'), findsOneWidget);
    });

    testWidgets('카카오 도전장에서 인연 맺기를 누르면 그 사람의 코드로 이어진다', (tester) async {
      await tester.runAsync(() async {
        await RecordStore.init();
        await Prefs.instance.saveProfile(me);
      });
      // 이전에 받은 초대와 새 도전장의 초대가 달라도 선택한 상대를 따라간다.
      invite.receiveLink('invite=ABCDEF');
      invite.takeLinkLanding();
      invite.receiveLink(
        Uri(
          queryParameters: {
            ...CompatChallenge(card: SajuCard.of(sender)).query,
            'invite': 'GHJKLM',
          },
        ).query,
      );
      await pump(tester, RootShell(onProfileChanged: () {}));
      expect(find.byType(ChallengeScreen), findsOneWidget);
      await tester.tap(find.text('지수님과 인연 맺기'));
      await tester.pumpAndSettle();
      expect(find.byType(ChallengeScreen), findsNothing);
      expect(invite.pending.value, 'GHJKLM');
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        1,
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('초대코드가 없는 도전장에는 연결 버튼이 없다', (tester) async {
      await pump(
        tester,
        ChallengeScreen(
          profile: me,
          challenge: CompatChallenge(card: SajuCard.of(sender)),
          date: date,
        ),
      );
      expect(find.text('지수님과 인연 맺기'), findsNothing);
      expect(find.textContaining('인연 탭의'), findsNothing);
    });

    testWidgets('도전장으로 설치한 첫 화면에 결과가 뜨고, 인연 맺기를 누르면 인연 탭으로 간다', (tester) async {
      await tester.runAsync(() async {
        await RecordStore.init();
        await Prefs.instance.saveProfile(me);
        await invite.capture(
          read: () async => _referrerOf(
            challengeLink(
              CompatChallenge(card: SajuCard.of(sender), invite: 'GHJKLM'),
            ),
          ),
        );
      });
      await pump(tester, RootShell(onProfileChanged: () {}));
      expect(find.byType(ChallengeScreen), findsOneWidget);
      await tester.tap(find.text('지수님과 인연 맺기'));
      await tester.pumpAndSettle();
      expect(find.byType(ChallengeScreen), findsNothing);
      final bar = tester.widget<NavigationBar>(find.byType(NavigationBar));
      expect(bar.selectedIndex, 1);
      expect(logged, contains('challenge_connect'));

      // 같은 실행에서 다시 불려도 또 뜨지 않는다. 저장은 위 단위 테스트가 본다.
      expect(invite.takeChallengeLanding(), isNull);
      expect(find.byType(SharePreviewSheet), findsNothing);
    });
  });
}
