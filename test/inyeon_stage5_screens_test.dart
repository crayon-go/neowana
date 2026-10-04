// Offline actual-screen tests. All SDK/native traffic is explicitly mocked.
// ignore_for_file: depend_on_referenced_packages
import 'dart:async';

import 'package:cloud_firestore_platform_interface/cloud_firestore_platform_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:neowana/core/consent.dart';
import 'package:neowana/core/inyeon_theme.dart';
import 'package:neowana/core/prefs.dart';
import 'package:neowana/core/profile_session.dart';
import 'package:neowana/data/birth_date.dart';
import 'package:neowana/data/compatibility.dart';
import 'package:neowana/data/content/relation_reading.dart';
import 'package:neowana/data/profile.dart';
import 'package:neowana/data/relation_role.dart';
import 'package:neowana/data/remote/connection_repo.dart';
import 'package:neowana/data/remote/contact_repo.dart';
import 'package:neowana/data/saju_card.dart';
import 'package:neowana/screens/inyeon/invite_screen.dart';
import 'package:neowana/screens/inyeon/person_input_sheet.dart';
import 'package:neowana/screens/inyeon/relation_detail_screen.dart';
import 'package:neowana/screens/profile_gate.dart';
import 'package:neowana/widgets/birth_input.dart';
import 'package:neowana/widgets/relation_map.dart';
import 'package:neowana/widgets/mascot.dart';
import 'package:neowana/widgets/reward_gate.dart';

import 'ads_test_support.dart';
import 'invite_connection_test_support.dart';
import 'inyeon_directory_test_support.dart' show DirectoryIdentity;
import 'record_test_support.dart';

class _Session extends ProfileSession {
  String account = 'actor';
  bool valid = true;
  @override
  String get uid => account;
  @override
  bool get canUseSocial => valid;
  @override
  bool get loading => false;
  @override
  String? get error => valid ? null : '서버 프로필을 확인해 주세요.';
  void change({String? uid, bool? usable}) {
    account = uid ?? account;
    valid = usable ?? valid;
    notifyListeners();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final identity = DirectoryIdentity();
  const me = Profile.fromBirthDate(
      name: '나', birth: BirthDate(1990, 3, 22), gender: Gender.unspecified);
  const partner = Profile.fromBirthDate(
      name: '김서연',
      birth: BirthDate(1993, 7, 15),
      gender: Gender.unspecified,
      birthHour: 0);
  final date = DateTime(2026, 9, 20);
  final card = SajuCard.of(partner);
  final relation = dailyRelationOf(
      me: SajuCard.of(me), other: card, pairKey: 'peer', date: date);
  late _Session session;
  late RepoFirestoreMocks db;
  late RecordPreferencesFake store;
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const shareChannel = MethodChannel('dev.fluttercommunity.plus/share');
  final contactWrites = <InternalTransactionCommand>[];
  final contactDeletes = <InternalTransactionCommand>[];
  final createdAt = Timestamp(123, 0);
  final shares = <MethodCall>[];
  final copies = <String>[];
  FutureOr<Object?> Function()? shareReply;
  FutureOr<void> Function()? copyReply;
  Future<void> Function()? contactReply;

  setUpAll(identity.install);
  tearDownAll(() => identity.auth.changes.close());
  setUp(() async {
    store = RecordPreferencesFake({})..install();
    await Prefs.init();
    await Prefs.instance.activateAccount('actor');
    session = _Session();
    addTearDown(session.dispose);
    db = RepoFirestoreMocks(identity)..install();
    db.docs['users/actor'] = {
      ...me.toJson(),
      'profileRevision': 1,
      'card': SajuCard.of(me).toJson(),
      'inviteCode': 'ABCDEF'
    };
    db.docs['inviteCodes/ABCDEF'] = {
      'ownerUid': 'actor',
      'ownerName': me.name,
      'ownerCard': SajuCard.of(me).toJson()
    };
    db.docs['inviteCodes/GHJKLM'] = {
      'ownerUid': 'peer',
      'ownerName': partner.name,
      'ownerCard': card.toJson()
    };
    db.docs['users/actor/contacts/private'] = {
      ...partner.toJson(),
      'contactVersion': 1,
      'creationId': 'private',
      'mutationId': 'original-private',
      'contactDeleted': false,
      'contactRecovery': [partner.toJson()],
      'legacyPrivateNote': 'private data must also be erased',
    };
    contactWrites.clear();
    contactDeletes.clear();
    shares.clear();
    copies.clear();
    shareReply = null;
    copyReply = null;
    contactReply = null;
    messenger.setMockMethodCallHandler(shareChannel, (call) async {
      expect(call.method, 'share');
      shares.add(call);
      return shareReply == null ? 'test-target' : await shareReply!();
    });
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'LiveText.isLiveTextInputAvailable') return false;
      if (call.method == 'Clipboard.setData') {
        copies.add(call.arguments['text'] as String);
        await copyReply?.call();
      } else {
        expect(
            call.method,
            isIn([
              'SystemChrome.setApplicationSwitcherDescription',
              'SystemChrome.setSystemUIOverlayStyle',
              'SystemSound.play',
              'HapticFeedback.vibrate',
              'Clipboard.hasStrings'
            ]));
      }
      return null;
    });
    db.beforeTransactionCommit = (writes) async {
      for (final write in writes
          .where((write) => write.path.startsWith('users/actor/contacts/'))) {
        expect(write.type, isNot(InternalTransactionType.deleteType));
        final data = RepoFirestoreMocks.data(write);
        (data['contactDeleted'] == true ? contactDeletes : contactWrites)
            .add(write);
        await contactReply?.call();
      }
    };
    final guard = messenger.allMessagesHandler!;
    messenger.allMessagesHandler = (channel, handler, message) {
      if (channel == shareChannel.name ||
          channel.startsWith('plugins.flutter.io/google_mobile_ads')) {
        if (handler == null) return identity.reject('unmocked $channel');
        return handler(message);
      }
      return guard(channel, handler, message);
    };
    addTearDown(() {
      messenger.allMessagesHandler = guard;
      messenger.setMockMethodCallHandler(shareChannel, null);
      messenger.setMockMethodCallHandler(SystemChannels.platform, null);
    });
  });

  Widget detail({bool manual = false, bool linked = false}) {
    final linkRaw = {
      'name': partner.name,
      'card': card.toJson(),
      'createdAt': createdAt,
    };
    if (linked) {
      db.docs['connections/actor_peer'] = {
        'uids': ['actor', 'peer'],
        'createdAt': createdAt,
      };
      db.docs['users/actor/links/peer'] = linkRaw;
      db.docs['users/peer/links/actor'] = {
        'name': me.name,
        'card': SajuCard.of(me).toJson(),
        'createdAt': createdAt,
      };
    }
    return RelationDetailScreen(
      me: me,
      date: date,
      node: MapNode(
          id: 'peer',
          name: partner.name,
          card: card,
          relation: relation,
          isContact: manual,
          link: linked
              ? LinkPerson(
                  uid: 'peer',
                  name: partner.name,
                  card: card,
                  createdAt: createdAt,
                  raw: linkRaw)
              : null,
          contact: manual
              ? ManualContact(
                  id: 'private',
                  profile: partner,
                  version: 1,
                  raw: Map.of(db.docs['users/actor/contacts/private']!))
              : null),
    );
  }

  Future<void> mount(WidgetTester tester, Widget screen,
      {double width = 390, double height = 844, double scale = 1}) async {
    tester.view
      ..physicalSize = Size(width, height)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProfileSessionScope(
        session: session,
        child: MaterialApp(
          theme: ThemeData.dark(),
          builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: child!),
          home: screen,
        )));
    await tester.pumpAndSettle();
  }

  Future<void> reveal(WidgetTester tester, Finder target) async {
    await tester.scrollUntilVisible(target, 220,
        scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
  }

  Future<void> openDetail(WidgetTester tester, {required bool manual}) async {
    await mount(
        tester,
        Scaffold(
            body: Builder(
                builder: (context) => TextButton(
                      onPressed: () => InyeonTheme.push(
                          context, detail(manual: manual, linked: !manual)),
                      child: const Text('parent route'),
                    ))));
    await tester.tap(find.text('parent route'));
    await tester.pumpAndSettle();
  }

  for (final width in [320.0, 390.0]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('detail light, hierarchy, collapsed basis $width/$scale',
          (tester) async {
        await mount(tester, detail(), width: width, scale: scale);
        expect(
            Theme.of(tester.element(find.byType(Scaffold)))
                .scaffoldBackgroundColor,
            InyeonTheme.background);
        expect(find.text(partner.name), findsOneWidget);
        expect(find.text('친구 연결 · 2026년 9월 20일'), findsOneWidget);
        expect(find.text(relation.sector.readingTitle), findsOneWidget);
        expect(find.text(relation.sector.readingAdvice), findsOneWidget);
        expect(find.text(relation.compat.factors.first.text), findsNothing);
        await reveal(tester, find.text('점수 계산 기준'));
        await tester.tap(find.text('점수 계산 기준'));
        await tester.pumpAndSettle();
        expect(find.text(relation.compat.factors.first.text), findsOneWidget);
        // 잠금은 초롱의 RewardGate: 실제 섹션 제목과 흐린 첫 줄을 보여 준다.
        await reveal(tester, find.text('광고 보고 열기'));
        final gate = tester.widget<RewardGate>(find.byType(RewardGate));
        final lines = relationDeepLinesOf(SajuCard.of(me), card);
        expect(gate.previews.map((p) => p.title),
            ['일간 오행으로 보면', '띠로 보면', '서로 채워 주는 기운']);
        expect(gate.previews.map((p) => p.line), lines);
        for (final p in gate.previews) {
          expect(find.text(p.title), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
      });

      testWidgets('invite six characters and full controls $width/$scale',
          (tester) async {
        final semantics = tester.ensureSemantics();
        await mount(tester, const InviteScreen(profile: me),
            width: width, scale: scale);
        expect(Theme.of(tester.element(find.byType(Scaffold))).colorScheme.surface,
            InyeonTheme.background);
        expect(find.bySemanticsLabel('내 초대코드 ABCDEF'), findsOneWidget);
        semantics.dispose();
        for (final char in 'ABCDEF'.split('')) {
          expect(find.text(char), findsOneWidget);
        }
        await reveal(tester, find.text('초대코드 복사'));
        await tester.tap(find.text('초대코드 복사'));
        await tester.pumpAndSettle();
        expect(copies, ['ABCDEF']);
        await reveal(tester, find.text('QR 코드 보기'));
        await tester.tap(find.text('QR 코드 보기'));
        await tester.pumpAndSettle();
        expect(find.text('초대코드를 표시하는 QR이에요. 앱 내 스캔 기능은 없어요.'), findsOneWidget);
        await reveal(tester, find.text('초대코드로 연결'));
        final field = tester.widget<TextField>(find.byType(TextField));
        expect(field.decoration!.labelText, '초대코드');
        expect(field.decoration!.hintText, 'ABCDEF');
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final scale in [1.0, 2.0]) {
    testWidgets('narrow 320x640 relation lock is Chorong gate $scale',
        (tester) async {
      await mount(tester, detail(manual: true),
          width: 320, height: 640, scale: scale);
      await reveal(tester, find.text('광고 보고 열기'));
      final gate = tester.widget<RewardGate>(find.byType(RewardGate));
      // 직접 등록은 마지막 조언까지 네 섹션, 미리보기는 앞의 셋만.
      expect(gate.previews.map((p) => p.title),
          ['일간 오행으로 보면', '띠로 보면', '서로 채워 주는 기운']);
      expect(gate.previews.first.line,
          compatibilityOf(me: me, partner: partner, date: date).deepLines.first);
      expect(tester.takeException(), isNull);
    });

    testWidgets('narrow 320x640 invite error is Chorong bubble $scale',
        (tester) async {
      await mount(tester, const InviteScreen(profile: me),
          width: 320, height: 640, scale: scale);
      await reveal(tester, find.text('초대코드로 연결'));
      await tester.enterText(find.byType(TextField), 'AB01CD');
      await tester.tap(find.text('초대코드로 연결'));
      await tester.pumpAndSettle();
      final bubble = find.byType(MascotSays);
      expect(tester.widget<MascotSays>(bubble).pose, MascotPose.chorongSorry);
      expect(find.text(keepWords('초대코드는 6자입니다.')), findsOneWidget);
      // 알림이 버튼 아래 화면 밖에 생기지 않게 보이는 데까지 굴러온다.
      expect(bubble.hitTestable(), findsOneWidget);
      // 그림은 80으로 작게 — 두 줄 말풍선이어도 화면이 크게 밀리지 않는다.
      expect(tester.widget<MascotSays>(bubble).height, 80);
      if (scale == 1) {
        expect(tester.getSize(bubble).height, lessThanOrEqualTo(120));
      }
      expect(tester.takeException(), isNull);
    });
  }

  for (final manual in [false, true]) {
    testWidgets('unlocked uses original ${manual ? 'manual' : 'linked'} engine',
        (tester) async {
      await tester
          .runAsync(() => Prefs.instance.unlock(Prefs.featureRelation, date));
      await mount(tester, detail(manual: manual), width: 320, scale: 2);
      final lines = manual
          ? compatibilityOf(me: me, partner: partner, date: date).deepLines
          : relationDeepLinesOf(SajuCard.of(me), card);
      await reveal(tester, find.text(lines.first));
      expect(find.text(lines.first), findsOneWidget);
      expect(find.text('일간 오행으로 보면'), findsOneWidget);
      if (manual) {
        await reveal(tester, find.text('두 사람에게'));
        expect(find.text('두 사람에게'), findsOneWidget);
      }
      expect(find.byType(RewardGate), findsNothing);
      expect(find.text('광고 보고 열기'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  for (final outcome in [
    'earned',
    'canceled',
    'failed',
    'unavailable',
    'authChanged',
    'prefsChanged',
    'sessionChanged',
    'disposed',
    'saveFailed',
    'revoked'
  ]) {
    testWidgets('actual relation reward button: $outcome', (tester) async {
      final ads = AdsMock()..install();
      addTearDown(ads.dispose);
      await ads.block(tester);
      await ads.grant(tester);
      final id = ads.ids('loadRewardedAd').single;
      if (outcome != 'unavailable') {
        await ads.event(id, 'onAdLoaded', {'responseInfo': null});
      }
      await mount(tester, detail());
      await reveal(tester, find.text('광고 보고 열기'));
      final callback = tester
          .widget<FilledButton>(
              find.widgetWithText(FilledButton, '광고 보고 열기'))
          .onPressed!;
      callback();
      callback();
      await tester.pump();
      if (outcome != 'unavailable') {
        expect(
            ads.methods.where((m) => m == 'showAdWithoutView'), hasLength(1));
        if (outcome == 'authChanged') {
          identity.auth.currentUser = identity.user(uid: 'other');
        }
        if (outcome == 'prefsChanged') {
          await Prefs.instance.activateAccount('other');
        }
        if (outcome == 'sessionChanged') session.change(uid: 'other');
        if (outcome == 'disposed') await tester.pumpWidget(const SizedBox());
        if (outcome == 'saveFailed') store.beforeWrite = (_, __) => false;
        if (!['canceled', 'failed'].contains(outcome)) {
          await ads.event(id, 'onRewardedAdUserEarnedReward',
              {'rewardItem': RewardItem(1, 'test')});
        }
        if (outcome == 'revoked') {
          ads.allowed = false;
          final revoke = ConsentManager.showPrivacyOptions();
          await tester.pump();
          await revoke;
        }
        if (outcome == 'failed') {
          await ads.event(id, 'onFailedToShowFullScreenContent',
              {'error': AdError(1, 'test', 'failed')});
        } else if (outcome != 'revoked') {
          await ads.event(id, 'onAdDismissedFullScreenContent');
        }
        // 저장이 가짜 시계 밖에서 끝나기 전까지는 초롱 게이트의 스피너가 돈다.
        await tester.pump();
      }
      // SharedPreferences' store was installed outside the widget fake clock.
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();
      final unlocked = ['earned', 'unavailable'].contains(outcome);
      expect(Prefs.instance.isUnlocked(Prefs.featureRelation, date), unlocked);
      if (outcome == 'earned' || outcome == 'unavailable') {
        // 열리면 초롱 게이트가 걷히고 섹션 제목과 해석이 보인다.
        expect(find.byType(RewardGate), findsNothing);
        await reveal(tester, find.text('일간 오행으로 보면'));
        expect(find.text(relationDeepLinesOf(SajuCard.of(me), card).first),
            findsOneWidget);
      }
      if (outcome == 'prefsChanged') {
        await Prefs.instance.activateAccount('actor');
        expect(Prefs.instance.isUnlocked(Prefs.featureRelation, date), isFalse);
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets(
      'manual delete requires themed confirmation and honors changed auth',
      (tester) async {
    await mount(tester, detail(manual: true));
    await reveal(tester, find.text('지도에서 삭제'));
    await tester.tap(find.text('지도에서 삭제'));
    await tester.pumpAndSettle();
    expect(contactDeletes, isEmpty);
    expect(Theme.of(tester.element(find.byType(AlertDialog))).colorScheme.surface,
        InyeonTheme.background);
    await tester.tap(find.text('취소'));
    await tester.pumpAndSettle();
    expect(contactDeletes, isEmpty);
    await tester.tap(find.text('지도에서 삭제'));
    await tester.pumpAndSettle();
    identity.auth.currentUser = identity.user(uid: 'other');
    await tester.tap(find.text('삭제'));
    await tester.pumpAndSettle();
    expect(contactDeletes, isEmpty);
  });

  testWidgets('account switch during preference write cannot unlock new scope',
      (tester) async {
    final ads = AdsMock()..install();
    addTearDown(ads.dispose);
    await ads.block(tester);
    final pending = Completer<bool>();
    store.beforeWrite = (_, __) => pending.future;
    await mount(tester, detail());
    await reveal(tester, find.text('광고 보고 열기'));
    await tester.tap(find.text('광고 보고 열기'));
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    expect(store.writes, isNotEmpty);
    await Prefs.instance.activateAccount('other');
    identity.auth.currentUser = identity.user(uid: 'other');
    session.change(uid: 'other');
    pending.complete(true);
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(Prefs.instance.isUnlocked(Prefs.featureRelation, date), isFalse);
    expect(find.text(relationDeepLinesOf(SajuCard.of(me), card).first),
        findsNothing);
    expect(find.text(RewardGate.loadFailMessage), findsNothing);
  });

  testWidgets('manual delete confirmation calls actual private path',
      (tester) async {
    await mount(tester, detail(manual: true));
    await reveal(tester, find.text('지도에서 삭제'));
    await tester.tap(find.text('지도에서 삭제'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('삭제'));
    await tester.pumpAndSettle();
    expect(contactDeletes.single.path, 'users/actor/contacts/private');
    final marker = db.docs['users/actor/contacts/private']!;
    expect(
        marker,
        {
          'contactVersion': 2,
          'mutationId': isA<String>(),
          'creationId': 'private',
          'contactDeleted': true,
          'deletedAt': createdAt,
        },
        reason: 'Delete replaces all personal fields with a retry-safe marker');
  });

  for (final manual in [true, false]) {
    final action = manual ? '지도에서 삭제' : '연결 끊기';
    final confirmation = manual ? '삭제' : '연결 끊기';
    testWidgets('$action rapid taps open one dialog and mutate once',
        (tester) async {
      final pending = Completer<void>();
      if (manual) {
        contactReply = () => pending.future;
      } else {
        db.beforeTransactionCommit = (_) => pending.future;
      }
      await openDetail(tester, manual: manual);
      await reveal(tester, find.text('광고 보고 열기'));
      final unlock = tester
          .widget<FilledButton>(
              find.widgetWithText(FilledButton, '광고 보고 열기'))
          .onPressed!;
      await reveal(tester, find.widgetWithText(OutlinedButton, action));
      final button = find.widgetWithText(OutlinedButton, action);
      final callback = tester.widget<OutlinedButton>(button).onPressed!;
      final edit = manual
          ? tester
              .widget<OutlinedButton>(
                  find.widgetWithText(OutlinedButton, '정보 수정'))
              .onPressed!
          : null;
      final position = tester.getCenter(button);
      await tester.tapAt(position);
      await tester.tapAt(position);
      // A modal absorbs physical taps immediately; also exercise the stale
      // callback before the disabled-button rebuild.
      callback();
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, confirmation));
      await tester.pumpAndSettle();
      // The durable pending panel above this lazily built row changes its offset.
      await reveal(tester, button);
      expect(tester.widget<OutlinedButton>(button).onPressed, isNull);
      callback();
      edit?.call();
      unlock();
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(BottomSheet), findsNothing);
      expect(Prefs.instance.isUnlocked(Prefs.featureRelation, date), isFalse);
      expect(manual ? contactDeletes.length : db.transactions.length, 1);
      pending.complete();
      await tester.pumpAndSettle();
      expect(manual ? contactDeletes.length : db.transactions.length, 1);
      expect(db.batches, isEmpty);
      if (!manual) {
        expect(
            db.transactions.single.map((write) => write.path),
            unorderedEquals([
              'connections/actor_peer',
              'users/actor/links/peer',
              'users/peer/links/actor'
            ]));
        expect(
            db.transactions.single.every(
                (write) => write.type == InternalTransactionType.deleteType),
            isTrue);
      }
      expect(find.byType(RelationDetailScreen), findsNothing);
      expect(find.text('parent route'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('$action cancel releases guard for retry', (tester) async {
      await openDetail(tester, manual: manual);
      final button = find.widgetWithText(OutlinedButton, action);
      await reveal(tester, button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      await tester.tap(find.text('취소'));
      await tester.pumpAndSettle();
      expect(contactDeletes, isEmpty);
      expect(db.batches, isEmpty);
      expect(db.transactions.expand((writes) => writes), isEmpty);
      expect(tester.widget<OutlinedButton>(button).onPressed, isNotNull);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, confirmation));
      await tester.pumpAndSettle();
      expect(manual ? contactDeletes.length : db.transactions.length, 1);
      expect(find.text('parent route'), findsOneWidget);
    });

    testWidgets('$action failure preserves route and enables retry',
        (tester) async {
      if (manual) {
        contactReply = () async => throw PlatformException(code: 'unavailable');
      } else {
        db.beforeTransactionCommit =
            (_) => throw PlatformException(code: 'unavailable');
      }
      await openDetail(tester, manual: manual);
      final button = find.widgetWithText(OutlinedButton, action);
      await reveal(tester, button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, confirmation));
      await tester.pumpAndSettle();
      expect(find.byType(RelationDetailScreen), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
      expect(
          find.text(manual
              ? '저장 결과가 아직 확인되지 않았어요. 취소된 것은 아니에요. 같은 요청으로 다시 확인해 주세요.'
              : '요청 결과 확인 중이에요. 취소된 것은 아니니 연결 상태를 다시 확인해 주세요.'),
          findsOneWidget);
      if (manual) {
        expect(
            db.docs['users/actor/contacts/private']!['contactDeleted'], false);
        expect(db.docs['users/actor/contacts/private']!['contactVersion'], 1);
      } else {
        expect(db.docs.containsKey('connections/actor_peer'), isTrue);
        expect(db.docs.containsKey('users/actor/links/peer'), isTrue);
        expect(db.docs.containsKey('users/peer/links/actor'), isTrue);
      }
      await reveal(tester, button);
      expect(tester.widget<OutlinedButton>(button).onPressed, isNotNull);
      contactReply = null;
      if (!manual) db.beforeTransactionCommit = null;
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, confirmation));
      await tester.pumpAndSettle();
      expect(find.text('parent route'), findsOneWidget);
      expect(db.transactions, hasLength(2));
      if (manual) {
        expect(contactDeletes, hasLength(2));
        expect(RepoFirestoreMocks.data(contactDeletes.first),
            RepoFirestoreMocks.data(contactDeletes.last),
            reason: 'Retry must use the original mutation, not a new delete');
        expect(
            db.docs['users/actor/contacts/private']!['contactDeleted'], true);
      } else {
        expect(db.docs.containsKey('connections/actor_peer'), isFalse);
        expect(db.docs.containsKey('users/actor/links/peer'), isFalse);
        expect(db.docs.containsKey('users/peer/links/actor'), isFalse);
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('edit double tap opens one sheet and excludes delete and ad',
      (tester) async {
    await openDetail(tester, manual: true);
    await reveal(tester, find.text('광고 보고 열기'));
    final unlock = tester
        .widget<FilledButton>(
            find.widgetWithText(FilledButton, '광고 보고 열기'))
        .onPressed!;
    final button = find.widgetWithText(OutlinedButton, '정보 수정');
    await reveal(tester, find.text('지도에서 삭제'));
    final remove = tester
        .widget<OutlinedButton>(find.widgetWithText(OutlinedButton, '지도에서 삭제'))
        .onPressed!;
    final edit = tester.widget<OutlinedButton>(button).onPressed!;
    final position = tester.getCenter(button);
    await tester.tapAt(position);
    await tester.tapAt(position);
    edit();
    await tester.pumpAndSettle();
    remove();
    unlock();
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
    expect(Prefs.instance.isUnlocked(Prefs.featureRelation, date), isFalse);
    Navigator.of(tester.element(find.byType(BirthInputFields))).pop();
    await tester.pumpAndSettle();
    expect(tester.widget<OutlinedButton>(button).onPressed, isNotNull);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    final pending = Completer<void>();
    contactReply = () => pending.future;
    await tester.ensureVisible(find.text('저장'));
    await tester.tap(find.text('저장'));
    await tester.pump();
    expect(contactWrites, hasLength(1));
    pending.complete();
    await tester.pumpAndSettle();
    expect(find.text('parent route'), findsOneWidget);
  });

  testWidgets(
      'dismissing a saving edit sheet keeps management locked until completion',
      (tester) async {
    final pending = Completer<void>();
    contactReply = () => pending.future;
    await openDetail(tester, manual: true);
    final button = find.widgetWithText(OutlinedButton, '정보 수정');
    await reveal(tester, button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('저장'));
    await tester.tap(find.text('저장'));
    await tester.pump();
    expect(contactWrites, hasLength(1));
    Navigator.of(tester.element(find.byType(BirthInputFields))).pop();
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    await reveal(tester, button);
    expect(tester.widget<OutlinedButton>(button).onPressed, isNull);
    pending.complete();
    await tester.pumpAndSettle();
    expect(find.byType(RelationDetailScreen), findsOneWidget);
    await reveal(tester, button);
    expect(tester.widget<OutlinedButton>(button).onPressed, isNotNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'active reward disables management and rejects cached edit/delete callbacks',
      (tester) async {
    final ads = AdsMock()..install();
    addTearDown(ads.dispose);
    await ads.block(tester);
    await ads.grant(tester);
    final id = ads.ids('loadRewardedAd').single;
    await ads.event(id, 'onAdLoaded', {'responseInfo': null});
    await openDetail(tester, manual: true);
    await reveal(tester, find.text('지도에서 삭제'));
    final editButton = find.widgetWithText(OutlinedButton, '정보 수정');
    final removeButton = find.widgetWithText(OutlinedButton, '지도에서 삭제');
    final edit = tester.widget<OutlinedButton>(editButton).onPressed!;
    final remove = tester.widget<OutlinedButton>(removeButton).onPressed!;
    await reveal(tester, find.text('광고 보고 열기'));
    await tester.tap(find.text('광고 보고 열기'));
    await tester.pump();
    edit();
    remove();
    await tester.pump();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byType(BottomSheet), findsNothing);
    expect(tester.widget<OutlinedButton>(editButton).onPressed, isNull);
    expect(tester.widget<OutlinedButton>(removeButton).onPressed, isNull);
    await ads.event(id, 'onAdDismissedFullScreenContent');
    await tester.pumpAndSettle();
    expect(tester.widget<OutlinedButton>(editButton).onPressed, isNotNull);
    expect(Prefs.instance.isUnlocked(Prefs.featureRelation, date), isFalse);
  });

  for (final changed in ['auth', 'prefs', 'session']) {
    testWidgets('pending management hides all detail data on $changed mismatch',
        (tester) async {
      final pending = Completer<void>();
      contactReply = () => pending.future;
      await openDetail(tester, manual: true);
      await reveal(tester, find.text('지도에서 삭제'));
      await tester.tap(find.text('지도에서 삭제'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('삭제'));
      await tester.pumpAndSettle();
      if (changed == 'auth') {
        identity.auth.currentUser = identity.user(uid: 'other');
      }
      if (changed == 'prefs') await Prefs.instance.activateAccount('other');
      if (changed == 'session') session.change(uid: 'other');
      pending.complete();
      await tester.pumpAndSettle();
      expect(find.byType(RelationDetailScreen), findsOneWidget);
      expect(find.text('계정이 변경됐어요. 인연 목록에서 다시 열어 주세요.'), findsOneWidget);
      expect(find.text(partner.name), findsNothing);
      expect(find.text(relation.sector.readingTitle), findsNothing);
      expect(find.text('오늘 궁합'), findsNothing);
      expect(find.textContaining('/ 100', findRichText: true), findsNothing);
      expect(find.text('광고 보고 열기'), findsNothing);
      expect(find.byType(OutlinedButton), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
      'invite load error retries real repository; invalid redeem stays open',
      (tester) async {
    db.beforeRead = (_, __) => throw PlatformException(code: 'unavailable');
    await mount(tester, const InviteScreen(profile: me));
    expect(
        find.text(keepWords(
            '요청 결과 확인 중이에요. 취소된 것은 아니니 연결 상태를 다시 확인해 주세요.')),
        findsOneWidget);
    expect(find.byType(MascotSays), findsOneWidget);
    expect(db.transactions, isEmpty);
    db.beforeRead = null;
    await tester.tap(find.text('다시 시도'));
    await tester.pumpAndSettle();
    expect(find.text('A'), findsOneWidget);
    await reveal(tester, find.text('초대코드로 연결'));
    await tester.enterText(find.byType(TextField), 'AB01CD');
    await tester.tap(find.text('초대코드로 연결'));
    await tester.pumpAndSettle();
    expect(find.text(keepWords('초대코드는 6자입니다.')), findsOneWidget);
    expect(
        tester.widget<MascotSays>(find.byType(MascotSays)).pose,
        MascotPose.chorongSorry);
    expect(db.batches, isEmpty);
    expect(
        db.transactions.map((writes) => writes.map((write) => write.path)),
        [
          ['inviteCodes/ABCDEF']
        ],
        reason:
            'Only restoring our own invite may write; invalid redeem may not');
  });

  testWidgets('valid redeem invokes actual repository once', (tester) async {
    await mount(tester, const InviteScreen(profile: me));
    await reveal(tester, find.text('초대코드로 연결'));
    await tester.enterText(find.byType(TextField), 'GHJKLM');
    final callback = tester
        .widget<FilledButton>(find.widgetWithText(FilledButton, '초대코드로 연결'))
        .onPressed!;
    callback();
    callback();
    await tester.pumpAndSettle();
    expect(db.batches, isEmpty);
    expect(db.transactions.map((writes) => writes.length), [1, 3, 0],
        reason:
            'Restore own code, create one pair, then read back server data');
    final connectionWrites = db.transactions
        .expand((writes) => writes)
        .where((write) => write.path == 'connections/actor_peer');
    expect(connectionWrites, hasLength(1));
    expect(connectionWrites.single.type, InternalTransactionType.set);
    expect(db.docs['users/actor/links/peer']!['createdAt'], createdAt);
    expect(db.docs['users/peer/links/actor']!['createdAt'], createdAt);
    expect(db.docs.containsKey('connections/actor_peer'), isTrue);
  });

  testWidgets('invalid session blocks every invite repository call',
      (tester) async {
    session.valid = false;
    await mount(tester, const InviteScreen(profile: me));
    expect(db.reads, isEmpty);
    expect(db.queryCount, 0);
    expect(db.transactions, isEmpty);
    expect(db.batches, isEmpty);
    expect(find.byType(TextField), findsNothing);
    expect(find.text('서버 프로필을 확인해 주세요.'), findsOneWidget);
  });

  testWidgets('missing server root keeps draft props out of repository',
      (tester) async {
    db.docs.remove('users/actor');
    await mount(tester, const InviteScreen(profile: me));
    expect(find.text(keepWords('프로필을 먼저 입력하고 저장해 주세요.')), findsOneWidget);
    expect(db.transactions, isEmpty);
    expect(db.batches, isEmpty);
    expect(db.docs.containsKey('users/actor'), isFalse);
  });

  testWidgets('load completion cannot publish or reload another account code',
      (tester) async {
    final pending = Completer<void>();
    db.beforeRead = (_, __) => pending.future;
    tester.view
      ..physicalSize = const Size(390, 844)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProfileSessionScope(
        session: session,
        child: const MaterialApp(home: InviteScreen(profile: me))));
    await tester.pump();
    identity.auth.currentUser = identity.user(uid: 'other');
    session.change(uid: 'other');
    await Prefs.instance.activateAccount('other');
    pending.complete();
    await tester.pumpAndSettle();
    expect(find.text('A'), findsNothing);
    expect(find.text('초대코드 복사'), findsNothing);
    expect(db.transactionCount, 0);
  });

  for (final result in [
    'success',
    'cancel',
    'unavailable',
    'failure',
    'changed'
  ]) {
    testWidgets('share actual native result $result', (tester) async {
      shareReply = () {
        if (result == 'failure') throw PlatformException(code: 'test');
        if (result == 'changed') {
          identity.auth.currentUser = identity.user(uid: 'other');
        }
        return result == 'cancel'
            ? ''
            : result == 'unavailable'
                ? 'dev.fluttercommunity.plus/share/unavailable'
                : 'test-target';
      };
      await mount(tester, const InviteScreen(profile: me));
      await reveal(tester, find.text('초대코드 보내기'));
      await tester.tap(find.text('초대코드 보내기'));
      await tester.pumpAndSettle();
      expect(shares, hasLength(1));
      expect(shares.single.arguments['text'], contains('[ABCDEF]'));
      expect(shares.single.arguments['originWidth'], greaterThan(0));
      expect(shares.single.arguments['originHeight'], greaterThan(0));
      expect(find.text('초대코드를 공유했어요'),
          result == 'success' ? findsOneWidget : findsNothing);
      expect(find.text('초대코드를 보내지 못했어요. 다시 시도해 주세요.'),
          result == 'failure' ? findsOneWidget : findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
      'copy error caught; stale screen callbacks cannot copy/share/redeem',
      (tester) async {
    copyReply = () => throw PlatformException(code: 'test');
    await mount(tester, const InviteScreen(profile: me));
    await reveal(tester, find.text('초대코드 복사'));
    await tester.tap(find.text('초대코드 복사'));
    await tester.pumpAndSettle();
    expect(find.text('복사하지 못했어요. 다시 시도해 주세요.'), findsOneWidget);
    final copy = tester
        .widget<OutlinedButton>(find.widgetWithText(OutlinedButton, '초대코드 복사'))
        .onPressed!;
    final share = tester
        .widget<FilledButton>(find.widgetWithText(FilledButton, '초대코드 보내기'))
        .onPressed!;
    await reveal(tester, find.text('초대코드로 연결'));
    final redeem = tester
        .widget<FilledButton>(find.widgetWithText(FilledButton, '초대코드로 연결'))
        .onPressed!;
    final reads = db.reads.length;
    identity.auth.currentUser = identity.user(uid: 'other');
    copy();
    share();
    redeem();
    await tester.pumpAndSettle();
    expect(copies, hasLength(1));
    expect(shares, isEmpty);
    expect(db.reads.length, reads);
  });

  Future<void> openPerson(WidgetTester tester,
      {Profile? initial,
      Future<void> Function(Profile)? onSave,
      Future<ContactWriteResult> Function(Profile)? onContactSave,
      double width = 320,
      double scale = 2}) async {
    await mount(
        tester,
        Scaffold(
            body: Builder(
                builder: (context) => TextButton(
                      onPressed: () => showPersonInputSheet(context,
                          initial: initial,
                          onSave: onSave,
                          expectedUid: onContactSave == null ? null : 'actor',
                          onContactSave: onContactSave),
                      child: const Text('open'),
                    ))),
        width: width,
        scale: scale);
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  for (final width in [320.0, 390.0]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets(
          'person scroll and nested hour sheet retain Inyeon theme $width/$scale',
          (tester) async {
        await openPerson(tester, initial: partner, width: width, scale: scale);
        expect(find.textContaining('상대방의 동의를 받아'), findsOneWidget);
        await reveal(tester, find.textContaining('0시'));
        await tester.tap(find.textContaining('0시'));
        await tester.pumpAndSettle();
        final wheel = find.byKey(const ValueKey('birth-time-wheel'));
        expect(Theme.of(tester.element(wheel)).colorScheme.surface,
            InyeonTheme.background);
        expect(tester.takeException(), isNull);
        final confirm = find.byKey(const ValueKey('birth-time-confirm'));
        await tester.ensureVisible(confirm);
        await tester.pumpAndSettle();
        await tester.tap(confirm.hitTestable());
        await tester.pumpAndSettle();
        await reveal(tester, find.text('저장'));
        expect(
            tester
                .widget<FilledButton>(find.widgetWithText(FilledButton, '저장'))
                .onPressed,
            isNotNull);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets(
      'person narrow keyboard draft survives failure and saves midnight privately',
      (tester) async {
    contactReply = () async => throw PlatformException(code: 'unavailable');
    await openPerson(tester,
        initial: partner,
        onContactSave: (p) => ContactRepo.instance
            .add(p, creationId: 'midnight-contact', expectedUid: 'actor'));
    expect(Theme.of(tester.element(find.byType(TextField))).colorScheme.surface,
        InyeonTheme.background);
    expect(tester.widget<BottomSheet>(find.byType(BottomSheet)).backgroundColor,
        InyeonTheme.background);
    await tester.enterText(find.byType(TextField), '수정 초안');
    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    await tester.pumpAndSettle();
    await reveal(tester, find.text('저장'));
    await tester.tap(find.text('저장'));
    await tester.pumpAndSettle();
    expect(find.text('저장 결과가 아직 확인되지 않았어요. 취소된 것은 아니에요. 같은 요청으로 다시 확인해 주세요.'),
        findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
        '수정 초안');
    expect(
        tester
            .widget<BirthInputFields>(find.byType(BirthInputFields))
            .controller
            .hour,
        0);
    expect(db.docs['users/actor/contacts/midnight-contact'], isNull);
    contactReply = null;
    await reveal(tester, find.text('저장 결과 다시 확인'));
    await tester.tap(find.text('저장 결과 다시 확인'));
    await tester.pumpAndSettle();
    expect(contactWrites, hasLength(2));
    expect(contactWrites.map((write) => write.path),
        everyElement('users/actor/contacts/midnight-contact'));
    expect(RepoFirestoreMocks.data(contactWrites.first),
        RepoFirestoreMocks.data(contactWrites.last));
    expect(db.docs['users/actor/contacts/midnight-contact']!['birthHour'], 0);
    expect(db.docs['users/actor/contacts/midnight-contact']!['name'], '수정 초안');
    expect(tester.takeException(), isNull);
  });

  for (final initial in <Profile?>[
    null,
    Profile.fromJson(
        {'name': '원본', 'birth': '2000-02-30', 'gender': 'unspecified'})
  ]) {
    testWidgets('person blocks missing/malformed birth: ${initial?.name}',
        (tester) async {
      await openPerson(tester,
          initial: initial, onSave: (_) async => fail('invalid save'));
      await tester.enterText(find.byType(TextField), '초안');
      await tester.pump();
      await reveal(tester, find.text('저장'));
      expect(
          tester
              .widget<FilledButton>(find.widgetWithText(FilledButton, '저장'))
              .onPressed,
          isNull);
      expect(contactWrites, isEmpty);
      expect(tester.takeException(), isNull);
    });
  }
}
