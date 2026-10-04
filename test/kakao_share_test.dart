import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/install_invite.dart';
import 'package:neowana/core/kakao_share.dart';
import 'package:neowana/core/prefs.dart';
import 'package:neowana/core/theme.dart';
import 'package:neowana/data/birth_date.dart';
import 'package:neowana/data/compat_challenge.dart';
import 'package:neowana/data/profile.dart';
import 'package:neowana/data/saju_card.dart';
import 'package:neowana/screens/inyeon/invite_screen.dart';
import 'package:neowana/widgets/share_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const sender = Profile.fromBirthDate(
      name: '하늘', birth: BirthDate(1990, 3, 22), gender: Gender.unspecified);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await Prefs.init();
    InstallInvite.instance.reset();
  });
  tearDown(() {
    KakaoShare.debugAvailable = null;
    KakaoShare.debugSend = null;
    InstallInvite.instance.reset();
  });

  group('공유 문구에서 카드 메시지', () {
    test('초대: 첫 줄이 제목, 링크와 직접 입력 안내는 빠지고 초대코드가 질의로 실린다', () {
      final m = KakaoMessage.fromShareText(inviteShareText('하늘', 'ABCDEF'))!;
      expect(m.title, '하늘님이 \'너와 나의 운세\'에 초대했어요.');
      expect(m.description, isNot(contains('https://')));
      expect(m.description, isNot(contains('이미 앱이 있다면')));
      expect(m.description, contains('궁합과 인연 지도'));
      expect(m.params['invite'], 'ABCDEF');
      expect(m.params['utm_source'], 'invite');
      expect(m.storeLink, startsWith('https://play.google.com/store/apps/details?id=com.mintchoco.neowana'));
      // 받은 앱이 같은 질의를 그대로 읽는다.
      expect(InstallInvite.parse(Uri(queryParameters: m.params).query), 'ABCDEF');
    });

    test('도전장: 보낸 사람 카드가 질의로 실려 받은 앱이 도전장을 다시 만든다', () {
      final c = CompatChallenge(card: SajuCard.of(sender), invite: 'GHJKLM');
      final m = KakaoMessage.fromShareText(challengeShareText(c))!;
      expect(m.title, contains('궁합 도전장'));
      final back =
          InstallInvite.parseChallenge(Uri(queryParameters: m.params).query)!;
      expect(back.invite, 'GHJKLM');
      expect(back.card.gan, c.card.gan);
    });

    test('스토어 링크가 없는 문구는 카드로 만들지 않는다', () {
      expect(KakaoMessage.fromShareText('그냥 글'), isNull);
    });

    test('카드는 앱에서 보기·설치하고 보기 두 버튼이고, 설치는 referrer 링크로 간다', () {
      final m = KakaoMessage.fromShareText(inviteShareText('하늘', 'ABCDEF'))!;
      final json = jsonDecode(jsonEncode(m.template('https://example.com/a.png')))
          as Map<String, dynamic>;
      final buttons = (json['buttons'] as List).cast<Map<String, dynamic>>();
      expect(buttons.map((b) => b['title']), ['앱에서 보기', '설치하고 보기']);
      final install = buttons.last['link'] as Map<String, dynamic>;
      expect(install['mobile_web_url'], m.storeLink);
      expect(install.containsKey('android_execution_params'), isFalse);
      expect((buttons.first['link'] as Map)['android_execution_params'],
          contains('invite=ABCDEF'));
    });
  });

  group('카카오톡 링크로 열림', () {
    test('초대코드는 인연 탭으로 한 번 안내하고 설치 기록은 건드리지 않는다', () {
      var arrivals = 0;
      InstallInvite.instance.linkInvites.addListener(() => arrivals++);
      InstallInvite.instance.receiveLink('utm_source=invite&invite=abcdef');
      expect(InstallInvite.instance.pending.value, 'ABCDEF');
      expect(arrivals, 1);
      expect(InstallInvite.instance.takeLinkLanding(), isTrue);
      expect(InstallInvite.instance.takeLinkLanding(), isFalse);
      expect(Prefs.instance.installInvite, isNull);
    });

    test('도전장은 이미 설치 도전장을 본 사람에게도 이번 한 번 뜬다', () async {
      await Prefs.instance.markInstallChallengeLanded();
      final c = CompatChallenge(card: SajuCard.of(sender));
      InstallInvite.instance.receiveLink(Uri(queryParameters: c.query).query);
      final landed = InstallInvite.instance.takeChallengeLanding();
      expect(landed, isNotNull);
      expect(landed!.card.gan, c.card.gan);
      expect(InstallInvite.instance.takeChallengeLanding(), isNull);
    });

    test('알 수 없는 질의는 무시한다', () {
      InstallInvite.instance.receiveLink('invite=I0O1&ch=bad');
      expect(InstallInvite.instance.pending.value, isNull);
      expect(InstallInvite.instance.challenge.value, isNull);
      expect(InstallInvite.instance.takeLinkLanding(), isFalse);
    });
  });

  group('공유 미리보기 시트', () {
    Future<void> open(WidgetTester tester) async {
      tester.view
        ..physicalSize = const Size(1080, 2400)
        ..devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.build(),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () => showSharePreview(
                  context,
                  card: Container(
                      width: 300, height: 520, color: AppTheme.inkSoft),
                  fileName: 'f',
                  text: dailyShareTextForTest,
                  type: 'daily',
                ),
                child: const Text('열기'),
              ),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();
    }

    testWidgets('카카오톡이 없으면 지금처럼 공유하기 하나만', (tester) async {
      KakaoShare.debugAvailable = () async => false;
      await open(tester);
      expect(find.text('공유하기'), findsOneWidget);
      expect(find.text('카카오톡으로 보내기'), findsNothing);
    });

    testWidgets('카카오톡이 있으면 카드 메시지를 먼저, 세로로 긴 카드는 3:4로 덧대 보낸다',
        (tester) async {
      KakaoShare.debugAvailable = () async => true;
      KakaoMessage? sent;
      Uint8List? image;
      KakaoShare.debugSend = (m, i) async {
        sent = m;
        image = i;
      };
      await open(tester);
      expect(find.text('카카오톡으로 보내기'), findsOneWidget);
      expect(find.text('다른 앱으로 공유'), findsOneWidget);
      await tester.tap(find.text('카카오톡으로 보내기'));
      for (var i = 0; i < 50 && sent == null; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump();
      }
      await tester.pumpAndSettle();
      expect(sent, isNotNull);
      expect(sent!.title, startsWith('지수님 오늘 총운'));
      expect(sent!.params['utm_source'], 'daily_share');
      expect(image, isNotNull);
      final size = sent!.imageSize!;
      expect(size.height / size.width, closeTo(4 / 3, 0.01));
      expect(find.text('카카오톡으로 보내기'), findsNothing, reason: '보내면 시트가 닫힌다');
    });
  });
}

/// 실제 오늘 운세 공유 문구와 같은 모양(이름·점수 줄 + 링크 줄).
final dailyShareTextForTest =
    '지수님 오늘 총운 80점 — "좋은 날"\n'
    '오늘 내 운세도 보러 가기 ${InstallInvite.storeLink(source: 'daily_share')}';
