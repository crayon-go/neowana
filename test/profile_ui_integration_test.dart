import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_mobile_ads/src/ump/user_messaging_codec.dart';
import 'package:neowana/core/firebase_boot.dart';
import 'package:neowana/core/day_key.dart';
import 'package:neowana/core/prefs.dart';
import 'package:neowana/core/profile_session.dart';
import 'package:neowana/core/record_store.dart';
import 'package:neowana/core/today.dart';
import 'package:neowana/data/birth_date.dart';
import 'package:neowana/data/day_record.dart';
import 'package:neowana/data/profile.dart';
import 'package:neowana/data/remote/user_repo.dart';
import 'package:neowana/data/remote/contact_repo.dart';
import 'package:neowana/data/saju_card.dart';
import 'package:neowana/main.dart';
import 'package:neowana/screens/inyeon/map_screen.dart';
import 'package:neowana/screens/onboarding_screen.dart';
import 'package:neowana/screens/root_shell.dart';
import 'package:neowana/screens/settings_screen.dart';
import 'package:neowana/widgets/birth_input.dart';
import 'package:neowana/widgets/hit_chips.dart';
import 'package:neowana/widgets/mascot.dart';

import 'record_test_support.dart';

// Snapshot test double without creating a Firestore SDK instance.
// ignore: subtype_of_sealed_class
class ContactDoc implements DocumentSnapshot<Map<String, dynamic>> {
  ContactDoc(this.raw);
  final Map<String, dynamic> raw;
  @override
  String get id => 'contact';
  @override
  Map<String, dynamic> data() => raw;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Profile person(String name) => Profile.fromBirthDate(
    name: name, birth: const BirthDate(2000, 1, 1), gender: Gender.unspecified);

Map<String, dynamic> server(String name) => {
      ...person(name).toJson(),
      'profileRevision': 1,
      'card': SajuCard.of(person(name)).toJson(),
    };

String cache(String name, {bool dirty = false, int? revision = 1}) =>
    jsonEncode({
      'profile': person(name).toJson(),
      'revision': revision,
      'needsSync': dirty,
    });

class UiRepo extends UserRepo {
  final docs = <String, Map<String, dynamic>>{};
  final saves = <String>[];
  final creates = <bool>[];
  final fetches = <String>[];
  Future<RemoteProfile> Function(String)? fetch;

  @override
  Future<RemoteProfile> fetchProfile(String expectedUid) async {
    fetches.add(expectedUid);
    return fetch == null
        ? RemoteProfile.fromData(docs[expectedUid])
        : fetch!(expectedUid);
  }

  @override
  Future<RemoteProfile> saveProfile(
    Profile p, {
    required String expectedUid,
    required int expectedRevision,
    Map<String, dynamic>? expectedRaw,
    bool allowCreate = false,
  }) async {
    final current = RemoteProfile.fromData(docs[expectedUid]);
    if (current.revision != expectedRevision ||
        (current.exists && allowCreate) ||
        (!current.exists && !allowCreate)) {
      throw ProfileConflictException(current);
    }
    saves.add(expectedUid);
    creates.add(allowCreate);
    docs[expectedUid] = {
      ...p.toJson(),
      'profileRevision': expectedRevision + 1,
      'card': SajuCard.of(p).toJson(),
    };
    return RemoteProfile.fromData(docs[expectedUid]);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late UiRepo repo;
  late StreamController<String?> auth;
  late ProfileSession session;
  late RecordPreferencesFake disk;
  String? uid;
  final forbidden = <String>[];

  setUp(() async {
    FirebaseBoot.ready = false;
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    forbidden.clear();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final ump = MethodChannel('plugins.flutter.io/google_mobile_ads/ump',
        StandardMethodCodec(UserMessagingCodec()));
    const notifications =
        MethodChannel('dexterous.com/flutter/local_notifications');
    messenger.setMockMethodCallHandler(ump, (call) async {
      if (call.method !=
          'ConsentInformation#getPrivacyOptionsRequirementStatus') {
        forbidden.add(call.method);
        throw StateError(call.method);
      }
      return 0;
    });
    messenger.setMockMethodCallHandler(notifications, (call) async {
      if (!['initialize', 'requestNotificationsPermission', 'cancelAll']
          .contains(call.method)) {
        forbidden.add(call.method);
        throw StateError(call.method);
      }
      return true;
    });
    final oldHandler = messenger.allMessagesHandler;
    messenger.allMessagesHandler = (channel, handler, message) {
      if (channel.startsWith('flutter/') ||
          channel == ump.name ||
          channel == notifications.name) {
        return handler != null
            ? handler(message)
            : messenger.delegate.send(channel, message);
      }
      forbidden.add(channel);
      throw StateError('Unexpected native SDK: $channel');
    };
    addTearDown(() {
      messenger.allMessagesHandler = oldHandler;
      messenger.setMockMethodCallHandler(ump, null);
      messenger.setMockMethodCallHandler(notifications, null);
      expect(forbidden, isEmpty);
    });
    repo = UiRepo();
    auth = StreamController<String?>.broadcast(sync: true);
    uid = 'A';
  });

  Future<void> init([Map<String, Object> data = const {}]) async {
    disk = RecordPreferencesFake({'notify_enabled': false, ...data})..install();
    await Prefs.init();
    await RecordStore.init();
    session = ProfileSession(
      repo: repo,
      currentUid: () => uid,
      authChanges: auth.stream,
      syncCard: (_) async {},
    );
    addTearDown(() async {
      session.dispose();
      await auth.close();
    });
  }

  Future<void> mount(WidgetTester tester, {bool guest = false}) async {
    tester.view
      ..physicalSize = const Size(800, 1600)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(NeowanaApp(profileSession: guest ? null : session));
    await tester.pump();
  }

  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3));
    expect(tester.takeException(), isNull);
  }

  test(
      'manual contacts retain calendar-invalid drafts and safely reject malformed schema',
      () async {
    final invalid = ManualContact.fromDoc(ContactDoc({
      ...person('수정 필요').toJson(),
      'birth': '2001-02-29',
    }));
    expect(invalid, isNotNull);
    expect(invalid!.profile.isValid, isFalse);
    expect(invalid.profile.birth.day, 29);
    expect(ManualContact.fromDoc(ContactDoc({'birth': []})), isNull);
    await expectLater(
        ContactRepo.instance.add(invalid.profile,
            creationId: 'invalid-contact', expectedUid: 'A'),
        throwsFormatException);
    await expectLater(
        ContactRepo.instance.update('contact', invalid.profile,
            expectedBase: invalid, expectedUid: 'A'),
        throwsFormatException);
    expect(forbidden, isEmpty,
        reason: 'Invalid profiles fail before any SDK call or mutation');
  });

  for (final raw in [
    '{bad-json',
    jsonEncode({
      ...person('기존 이름').toJson(),
      'birth': '2001-02-29',
    })
  ]) {
    testWidgets('SDK-free guest repairs invalid stored raw: $raw',
        (tester) async {
      await init({'profile': raw});
      await mount(tester, guest: true);
      expect(find.byType(RootShell), findsNothing);
      expect(find.byType(OnboardingScreen), findsOneWidget);
      expect(find.textContaining('기존 데이터를 지우지 않고'), findsOneWidget);
      final form =
          tester.widget<OnboardingScreen>(find.byType(OnboardingScreen));
      await form.onSave!(person('수정'));
      form.onDone();
      await tester.pump();
      expect(Prefs.instance.profileNeedsSync, isFalse);
      expect(find.byType(RootShell), findsOneWidget);
      await finish(tester);
    });
  }

  testWidgets('selection hides guest until server-first restore completes',
      (tester) async {
    final pending = Completer<RemoteProfile>();
    repo.fetch = (_) => pending.future;
    await init({'profile': cache('게스트')});
    await mount(tester);
    expect(find.byType(RootShell), findsNothing);
    expect(find.byType(OnboardingScreen), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    pending.complete(RemoteProfile.fromData(server('서버 A')));
    await tester.pumpAndSettle();
    expect(find.text('서버 A님의 운세'), findsOneWidget);
    expect(repo.saves, isEmpty);
    await finish(tester);
  });

  testWidgets('missing server explicitly asks for empty new profile',
      (tester) async {
    await init({'profile': cache('게스트'), 'profile::A': cache('이전 캐시')});
    await mount(tester);
    await tester.pumpAndSettle();
    expect(find.byType(RootShell), findsNothing);
    expect(
        tester.widget<OnboardingScreen>(find.byType(OnboardingScreen)).initial,
        isNull);
    expect(find.textContaining('새 프로필을 직접 입력'), findsOneWidget);
    expect(
        tester
            .widget<BirthInputFields>(find.byType(BirthInputFields))
            .controller
            .birth,
        isNull);
    expect(repo.saves, isEmpty);
    await finish(tester);
  });

  for (final hasCache in [true, false]) {
    testWidgets('offline uses only same-account valid cache: $hasCache',
        (tester) async {
      repo.fetch = (_) async => throw TimeoutException('offline');
      await init(
          {'profile': cache('게스트'), if (hasCache) 'profile::A': cache('계정 A')});
      await mount(tester);
      await tester.pumpAndSettle();
      expect(find.byType(RootShell), hasCache ? findsOneWidget : findsNothing);
      expect(find.byType(OnboardingScreen), findsNothing);
      expect(find.text('다시 시도'), findsWidgets);
      expect(session.canUseSocial, isFalse);
      if (hasCache) {
        await tester.tap(find.text('인연'));
        await tester.pumpAndSettle();
        expect(find.byTooltip('지인 등록'), findsNothing);
        expect(find.byTooltip('초대'), findsNothing);
      } else {
        expect(find.text('로그아웃'), findsOneWidget);
      }
      await finish(tester);
    });
  }

  testWidgets('restore error does not fall back to valid cache or guest',
      (tester) async {
    repo.fetch = (_) async => throw StateError('restore failed');
    await init({'profile': cache('게스트'), 'profile::A': cache('계정 A')});
    await mount(tester);
    await tester.pumpAndSettle();
    expect(find.byType(RootShell), findsNothing);
    expect(find.byType(OnboardingScreen), findsNothing);
    expect(find.text('다시 시도'), findsOneWidget);
    expect(find.text('로그아웃'), findsOneWidget);
    await finish(tester);
  });

  for (final malformedRevision in [false, true]) {
    testWidgets(
        'invalid remote repair versus unsupported revision: $malformedRevision',
        (tester) async {
      repo.docs['A'] = {
        ...server('원본'),
        'birth': '2001-02-29',
        if (malformedRevision) 'profileRevision': 'bad'
      };
      await init();
      await mount(tester);
      await tester.pumpAndSettle();
      expect(find.byType(RootShell), findsNothing);
      if (malformedRevision) {
        expect(find.byType(OnboardingScreen), findsNothing);
        // 안내는 초롱의 MascotState 본문으로 옮겨 낱말이 안 끊기게 감싼다.
        expect(find.textContaining(keepWords('고객 지원')), findsOneWidget);
      } else {
        expect(find.byType(OnboardingScreen), findsOneWidget);
        expect(
            tester
                .widget<OnboardingScreen>(find.byType(OnboardingScreen))
                .initial!
                .birth
                .day,
            29);
      }
      expect(repo.saves, isEmpty);
      await finish(tester);
    });
  }

  testWidgets('refresh and failed save preserve editing route and draft',
      (tester) async {
    repo.docs['A'] = server('계정 A');
    await init();
    await mount(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('설정'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('생년월일 · 이름'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '작성 중 초안');
    final formState = tester.state(find.byType(OnboardingScreen));
    final pending = Completer<RemoteProfile>();
    repo.fetch = (_) => pending.future;
    final refreshing = session.refresh();
    await tester.pump();
    expect(session.profile, isNull);
    expect(session.initialized, isTrue);
    expect(tester.state(find.byType(OnboardingScreen)), same(formState));
    pending.complete(RemoteProfile.fromData(server('계정 A')));
    await tester.pumpAndSettle();
    await refreshing;
    repo.fetch = (_) async => throw TimeoutException('offline save');
    await tester.tap(find.text('저장하기'));
    await tester.pumpAndSettle();
    expect(tester.state(find.byType(OnboardingScreen)), same(formState));
    expect(find.text('작성 중 초안'), findsOneWidget);
    expect(find.textContaining('저장에 실패'), findsOneWidget);
    expect(find.byType(SettingsScreen, skipOffstage: false), findsOneWidget);
    await finish(tester);
  });

  testWidgets(
      'profile change preserves selected root tab, replaces data children',
      (tester) async {
    repo.docs['A'] = server('계정 A');
    await init();
    await mount(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.text('인연'));
    await tester.pumpAndSettle();
    final root = tester.state(find.byType(RootShell));
    final map = tester.element(find.byType(InyeonMapScreen));
    final saving = session.save(person('수정한 A'));
    await tester.pumpAndSettle();
    await saving;
    expect(tester.state(find.byType(RootShell)), same(root));
    expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        1);
    expect(tester.element(find.byType(InyeonMapScreen)), isNot(same(map)));
    expect(map.mounted, isFalse);
    await finish(tester);
  });

  testWidgets(
      'UID change hides and pops old routes before exposing new account',
      (tester) async {
    repo.docs['A'] = server('계정 A');
    await init();
    await mount(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('설정'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('생년월일 · 이름'));
    await tester.pumpAndSettle();
    final pending = Completer<RemoteProfile>();
    repo.fetch = (_) => pending.future;
    uid = 'B';
    auth.add('B');
    await tester.pump();
    expect(find.byType(OnboardingScreen), findsNothing);
    expect(find.byType(SettingsScreen), findsNothing);
    expect(find.byType(RootShell), findsNothing);
    pending.complete(RemoteProfile.fromData(server('계정 B')));
    await tester.pumpAndSettle();
    expect(find.text('계정 B님의 운세'), findsOneWidget);
    expect(find.byType(OnboardingScreen, skipOffstage: false), findsNothing);
    expect(find.byType(SettingsScreen, skipOffstage: false), findsNothing);
    expect(Prefs.instance.activeUid, 'B');
    await finish(tester);
  });

  testWidgets(
      'instant account restore cannot expose old route reverse animation',
      (tester) async {
    repo.docs['A'] = server('계정 A');
    repo.docs['B'] = server('계정 B');
    await init();
    await mount(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('설정'));
    await tester.pumpAndSettle();
    uid = 'B';
    auth.add('B');
    await tester.pump();
    expect(find.byType(SettingsScreen), findsNothing);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(SettingsScreen), findsNothing);
    await tester.pumpAndSettle();
    expect(find.text('계정 B님의 운세'), findsOneWidget);
    await finish(tester);
  });

  testWidgets(
      'yesterday answer reports write failure and retries without false success',
      (tester) async {
    final yesterday =
        dayKey(Today.instance.date.subtract(const Duration(days: 1)));
    await init({'profile': cache('게스트'), 'last_open': yesterday});
    await mount(tester, guest: true);
    await tester.pumpAndSettle();
    disk.beforeWrite = (key, _) => key != 'records_v1';
    tester.widget<HitChips>(find.byType(HitChips)).onSelect(Hit.yes);
    await tester.pumpAndSettle();
    expect(find.textContaining('기록을 저장하지 못했어요'), findsOneWidget);
    expect(find.byType(HitChips), findsOneWidget);
    expect(RecordStore.instance.get(yesterday), isNull);
    disk.beforeWrite = null;
    tester.widget<HitChips>(find.byType(HitChips)).onSelect(Hit.yes);
    await tester.pumpAndSettle();
    expect(find.byType(HitChips), findsNothing);
    expect(RecordStore.instance.get(yesterday)!.hit, Hit.yes);
    await finish(tester);
  });

  testWidgets(
      'late yesterday write does not mark a replaced RecordStore answered',
      (tester) async {
    final yesterday =
        dayKey(Today.instance.date.subtract(const Duration(days: 1)));
    await init({'profile': cache('게스트'), 'last_open': yesterday});
    await mount(tester, guest: true);
    await tester.pumpAndSettle();
    final pending = Completer<bool>();
    disk.beforeWrite = (key, _) => key == 'records_v1' ? pending.future : true;
    tester.widget<HitChips>(find.byType(HitChips)).onSelect(Hit.yes);
    await tester.pump();
    // Isolate the store-identity guard while the original Home stays mounted.
    await RecordStore.init(accountUid: 'B');
    pending.complete(true);
    await tester.pumpAndSettle();
    expect(find.byType(HitChips), findsOneWidget);
    expect(RecordStore.instance.get(yesterday), isNull);
    expect(await disk.persisted('records_v1::B'), isNull);
    await finish(tester);
  });

  testWidgets(
      'conflict shows raw summaries, catches failure, retries server choice',
      (tester) async {
    repo.docs['A'] = {...server('서버'), 'birth': '2001-02-29'};
    await init({'profile::A': cache('로컬', dirty: true)});
    await mount(tester);
    await tester.pumpAndSettle();
    expect(find.textContaining('2001-02-29'), findsOneWidget);
    expect(find.text('서버 정보 사용'), findsOneWidget);
    expect(find.text('이 기기 수정본 저장'), findsOneWidget);
    final pending = Completer<RemoteProfile>();
    repo.fetch = (_) => pending.future;
    await tester.tap(find.text('서버 정보 사용'));
    await tester.pump();
    expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, '서버 정보 사용'))
            .onPressed,
        isNull);
    pending.completeError(TimeoutException('offline'));
    await tester.pumpAndSettle();
    expect(find.text('서버 정보 사용'), findsOneWidget);
    repo.fetch = null;
    await tester.tap(find.text('서버 정보 사용'));
    await tester.pumpAndSettle();
    expect(find.byType(OnboardingScreen), findsOneWidget);
    expect(Prefs.instance.profile!.birth.day, 29);
    expect(repo.saves, isEmpty);
    await finish(tester);
  });

  testWidgets(
      'explicit keep-local choice saves the local profile to the same UID',
      (tester) async {
    repo.docs['A'] = {...server('서버'), 'profileRevision': 2};
    await init({'profile::A': cache('로컬 수정본', dirty: true)});
    await mount(tester);
    await tester.pumpAndSettle();
    expect(session.hasConflict, isTrue);
    expect(repo.saves, isEmpty);
    await tester.tap(find.text('이 기기 수정본 저장'));
    await tester.pumpAndSettle();
    expect(repo.saves, ['A']);
    expect(repo.docs['A']!['name'], '로컬 수정본');
    expect(session.hasConflict, isFalse);
    expect(find.byType(RootShell), findsOneWidget);
    await finish(tester);
  });

  testWidgets('repair form pins revision 3 across refresh to revision 4',
      (tester) async {
    repo.docs['A'] = {
      ...server('이전 프로필'),
      'birth': '2001-02-29',
      'profileRevision': 3,
    };
    await init();
    await mount(tester);
    await tester.pumpAndSettle();
    final form = find.byType(OnboardingScreen);
    final originalState = tester.state(form);
    final originalSave = tester.widget<OnboardingScreen>(form).onSave;
    final birth = tester
        .widget<BirthInputFields>(find.byType(BirthInputFields))
        .controller;
    birth.birth = const BirthDate(2001, 2, 28);
    birth.changed();
    await tester.enterText(find.byType(TextField), '작성 중 수정본');

    repo.docs['A'] = {...server('다른 기기 수정본'), 'profileRevision': 4};
    final refreshing = session.refresh();
    await tester.pumpAndSettle();
    await refreshing;
    expect(session.remoteProfile!.revision, 4);
    expect(tester.state(form), same(originalState));
    expect(tester.widget<OnboardingScreen>(form).onSave, same(originalSave));
    expect(find.text('작성 중 수정본'), findsOneWidget);
    await tester.ensureVisible(find.text('저장하기'));
    await tester.tap(find.text('저장하기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('맞아요, 저장할게요'));
    await tester.pumpAndSettle();

    expect(session.hasConflict, isTrue);
    expect(find.text('서버 정보 사용'), findsOneWidget);
    expect(find.text('이 기기 수정본 저장'), findsOneWidget);
    expect(repo.docs['A']!['name'], '다른 기기 수정본');
    expect(repo.docs['A']!['profileRevision'], 4);
    expect(repo.saves, isEmpty);
    expect(Prefs.instance.profileRevision, 3);
    expect(Prefs.instance.profile!.name, '작성 중 수정본');
    await finish(tester);
  });

  for (final restart in [false, true]) {
    testWidgets(
        'unfinished first save requires explicit registration after ${restart ? 'restart' : 'retry'}',
        (tester) async {
      final guest = cache('게스트 원본');
      await init({'profile': guest});
      await mount(tester);
      await tester.pumpAndSettle();
      expect(
          tester
              .widget<OnboardingScreen>(find.byType(OnboardingScreen))
              .initial,
          isNull);
      final birth = tester
          .widget<BirthInputFields>(find.byType(BirthInputFields))
          .controller;
      birth.birth = const BirthDate(2000, 1, 1);
      birth.changed();
      await tester.enterText(find.byType(TextField), 'A 등록 초안');
      await tester.pump();
      repo.fetch = (_) async => throw TimeoutException('first save offline');
      await tester.ensureVisible(find.text('내 운세 보기'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('내 운세 보기'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('맞아요, 이대로 볼게요'));
      await tester.pumpAndSettle();
      expect(find.textContaining('저장에 실패'), findsOneWidget);
      expect(Prefs.instance.profileNeedsSync, isTrue);
      expect(Prefs.instance.profileRevision, 0);
      expect(repo.saves, isEmpty);

      repo.fetch = null;
      if (restart) {
        await finish(tester);
        session.dispose();
        await Prefs.init();
        session = ProfileSession(
          repo: repo,
          currentUid: () => uid,
          authChanges: auth.stream,
          syncCard: (_) async {},
        );
        await mount(tester);
      } else {
        await tester.tap(find.text('다시 시도'));
      }
      await tester.pumpAndSettle();
      expect(session.hasConflict, isTrue);
      expect(session.remoteProfile!.exists, isFalse);
      expect(find.byType(OnboardingScreen), findsNothing);
      expect(find.text('프로필 확인하고 등록'), findsOneWidget);
      expect(repo.saves, isEmpty);

      await tester.tap(find.text('프로필 확인하고 등록'));
      await tester.pumpAndSettle();
      expect(find.byType(OnboardingScreen), findsOneWidget);
      expect(
          tester
              .widget<OnboardingScreen>(find.byType(OnboardingScreen))
              .initial!
              .name,
          'A 등록 초안');
      expect(find.text('A 등록 초안'), findsOneWidget);
      expect(repo.docs['A'], isNull);
      expect(repo.saves, isEmpty);
      await tester.ensureVisible(find.text('저장하기'));
      await tester.tap(find.text('저장하기'));
      await tester.pumpAndSettle();
      expect(repo.saves, ['A']);
      expect(repo.creates, [true]);
      expect(repo.docs['A']!['name'], 'A 등록 초안');
      expect(find.byType(RootShell), findsOneWidget);
      expect(Prefs.instance.profileNeedsSync, isFalse);
      expect(await disk.persisted('profile'), guest);
      await finish(tester);
    });
  }

  for (final refreshBeforeSave in [false, true]) {
    testWidgets(
        'missing registration returns to conflict when server appears ${refreshBeforeSave ? 'on refresh' : 'on save'}',
        (tester) async {
      await init({'profile::A': cache('미완료 초안', dirty: true, revision: 0)});
      await mount(tester);
      await tester.pumpAndSettle();
      await tester.tap(find.text('프로필 확인하고 등록'));
      await tester.pumpAndSettle();
      expect(find.text('미완료 초안'), findsOneWidget);
      repo.docs['A'] = server('다른 기기에서 등록');
      if (refreshBeforeSave) {
        final refreshing = session.refresh();
        await tester.pumpAndSettle();
        await refreshing;
      } else {
        await tester.ensureVisible(find.text('저장하기'));
        await tester.tap(find.text('저장하기'));
        await tester.pumpAndSettle();
      }
      expect(session.hasConflict, isTrue);
      expect(find.byType(OnboardingScreen), findsNothing);
      expect(find.text('프로필 확인하고 등록'), findsNothing);
      expect(find.text('서버 정보 사용'), findsOneWidget);
      expect(find.text('이 기기 수정본 저장'), findsOneWidget);
      expect(repo.saves, isEmpty);
      expect(repo.docs['A']!['name'], '다른 기기에서 등록');
      await finish(tester);
    });
  }

  testWidgets(
      'fresh blank form retains its missing baseline after server refresh',
      (tester) async {
    await init({'profile': cache('게스트')});
    await mount(tester);
    await tester.pumpAndSettle();
    final form = find.byType(OnboardingScreen);
    final originalSave = tester.widget<OnboardingScreen>(form).onSave;
    final birth = tester
        .widget<BirthInputFields>(find.byType(BirthInputFields))
        .controller;
    birth.birth = const BirthDate(2000, 1, 1);
    birth.changed();
    await tester.enterText(find.byType(TextField), '새 입력');
    repo.docs['A'] = server('다른 기기 등록');
    final refreshing = session.refresh();
    await tester.pumpAndSettle();
    await refreshing;
    expect(tester.widget<OnboardingScreen>(form).onSave, same(originalSave));
    await tester.ensureVisible(find.text('내 운세 보기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('내 운세 보기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('맞아요, 이대로 볼게요'));
    await tester.pumpAndSettle();
    expect(session.hasConflict, isTrue);
    expect(find.text('서버 정보 사용'), findsOneWidget);
    expect(repo.docs['A']!['name'], '다른 기기 등록');
    expect(repo.saves, isEmpty);
    expect(Prefs.instance.profileRevision, 0);
    await finish(tester);
  });

  for (final revision in <int?>[3, null]) {
    testWidgets(
        'offline editing pins cached revision $revision before server refresh',
        (tester) async {
      repo.fetch = (_) async => throw TimeoutException('offline restore');
      await init({'profile::A': cache('캐시 원본', revision: revision)});
      await mount(tester);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('설정'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('생년월일 · 이름'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '오프라인 수정본');
      final formState = tester.state(find.byType(OnboardingScreen));
      repo.fetch = null;
      repo.docs['A'] = {...server('최신 서버'), 'profileRevision': 4};
      final refreshing = session.refresh();
      await tester.pumpAndSettle();
      await refreshing;
      expect(tester.state(find.byType(OnboardingScreen)), same(formState));
      await tester.ensureVisible(find.text('저장하기'));
      await tester.tap(find.text('저장하기'));
      await tester.pumpAndSettle();
      expect(session.hasConflict, isTrue);
      expect(find.textContaining('저장에 실패'), findsOneWidget);
      expect(Prefs.instance.profileRevision, revision);
      expect(repo.docs['A']!['name'], '최신 서버');
      expect(repo.saves, isEmpty);
      await finish(tester);
    });
  }

  testWidgets(
      'resume refreshes offline session without replacing root while loading',
      (tester) async {
    repo.fetch = (_) async => throw TimeoutException('offline restore');
    await init({'profile::A': cache('계정 A')});
    await mount(tester);
    await tester.pumpAndSettle();
    final root = tester.state(find.byType(RootShell));
    expect(repo.fetches, ['A']);
    final pending = Completer<RemoteProfile>();
    repo.fetch = (_) => pending.future;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(repo.fetches, ['A', 'A']);
    expect(session.loading, isTrue);
    expect(session.initialized, isTrue);
    expect(tester.state(find.byType(RootShell)), same(root));
    pending.complete(RemoteProfile.fromData(server('갱신된 계정 A')));
    await tester.pumpAndSettle();
    expect(find.text('갱신된 계정 A님의 운세'), findsOneWidget);
    expect(session.offline, isFalse);
    expect(tester.state(find.byType(RootShell)), same(root));
    await finish(tester);
  });
}
