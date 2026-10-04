import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/prefs.dart';
import 'package:neowana/core/profile_session.dart';
import 'package:neowana/core/theme.dart';
import 'package:neowana/data/profile.dart';
import 'package:neowana/data/remote/profile_remote.dart';
import 'package:neowana/screens/profile_gate.dart';
import 'package:neowana/widgets/mascot.dart';

import 'record_test_support.dart';

/// 프로필 게이트가 보는 값만 정해 두는 세션. 버튼이 부른 동작은 세어 둔다.
class _GateSession extends ProfileSession {
  _GateSession({
    this.failure,
    this.busy = false,
    this.conflict = false,
    this.local,
    this.remote,
  });

  final String? failure;
  final bool busy;
  final bool conflict;
  final Profile? local;
  final RemoteProfile? remote;
  bool failRefresh = false;
  int refreshes = 0;
  int serverChoices = 0;

  @override
  String get uid => 'actor';
  @override
  bool get initialized => true;
  @override
  bool get loading => busy;
  @override
  bool get offline => false;
  @override
  bool get hasConflict => conflict;
  @override
  String? get error => failure;
  @override
  bool get needsProfile => false;
  @override
  Profile? get profile => null;
  @override
  Profile? get cachedProfile => local;
  @override
  RemoteProfile? get remoteProfile => remote;
  @override
  Future<void> refresh() async {
    refreshes++;
    if (failRefresh) throw StateError('offline');
  }

  @override
  Future<void> useServerProfile() async => serverChoices++;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final me =
      Profile(name: '하늘', birth: DateTime(1995, 4, 12), gender: Gender.female);
  final server = Profile(
      name: '하늘(서버)', birth: DateTime(1995, 4, 13), gender: Gender.female);

  setUp(() async {
    RecordPreferencesFake({}).install();
    await Prefs.init();
  });

  Future<void> mount(WidgetTester tester, ProfileSession session,
      {double scale = 1}) async {
    tester.view
      ..physicalSize = const Size(320, 640)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.build(),
      builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!),
      home: ProfileGate(session: session, onProfileChanged: () {}),
    ));
    await tester.pump();
  }

  MascotState state(WidgetTester tester) =>
      tester.widget<MascotState>(find.byType(MascotState));

  Future<void> tapVisible(WidgetTester tester, String label) async {
    final target = find.text(label);
    await tester.ensureVisible(target);
    await tester.pump();
    await tester.tap(target);
    await tester.pump();
  }

  for (final scale in [1.0, 2.0]) {
    testWidgets('불러오기 실패는 초롱이 사과하고 다시 시도·로그아웃을 둔다 $scale',
        (tester) async {
      const message = '로그인 상태를 확인하지 못했어요. 다시 시도해 주세요.';
      final session = _GateSession(failure: message);
      await mount(tester, session, scale: scale);
      expect(state(tester).pose, MascotPose.chorongSorry);
      expect(find.text('프로필을 열지 못했어요'), findsOneWidget);
      expect(find.text(keepWords(message)), findsOneWidget);
      expect(find.text('로그아웃'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // 다시 시도가 실패하면 기존 실패 문구로 바뀌고 초롱은 그대로 미안해한다.
      session.failRefresh = true;
      await tapVisible(tester, '다시 시도');
      await tester.pump();
      expect(session.refreshes, 1);
      expect(find.text(keepWords('요청을 완료하지 못했어요. 다시 시도해 주세요.')),
          findsOneWidget);
      expect(state(tester).pose, MascotPose.chorongSorry);
      expect(tester.takeException(), isNull);
    });

    testWidgets('다시 확인하는 동안은 기다리는 초롱, 버튼은 잠긴다 $scale', (tester) async {
      await mount(tester, _GateSession(busy: true), scale: scale);
      expect(state(tester).pose, MascotPose.chorongWait);
      expect(find.text('프로필을 확인하고 있어요'), findsOneWidget);
      expect(find.text(keepWords('프로필을 확인하지 못했어요. 다시 시도해 주세요.')),
          findsOneWidget);
      final retry = find.ancestor(
          of: find.text('다시 시도'), matching: find.byType(TextButton));
      expect(tester.widget<TextButton>(retry).onPressed, isNull);
      expect(tester.takeException(), isNull);
    });

    testWidgets('서버와 기기가 다르면 초롱이 놀라고 고르는 버튼을 그대로 둔다 $scale',
        (tester) async {
      final session = _GateSession(
        conflict: true,
        local: me,
        remote: RemoteProfile.fromData(
            {...server.toJson(), 'profileRevision': 2}),
        failure: '서버와 기기의 프로필이 달라요. 사용할 프로필을 선택해 주세요.',
      );
      await mount(tester, session, scale: scale);
      expect(state(tester).pose, MascotPose.chorongSurprised);
      expect(state(tester).title, '사용할 프로필을 선택해 주세요');
      expect(find.textContaining('이 기기\n하늘'), findsOneWidget);
      expect(find.textContaining('서버\n하늘(서버)'), findsOneWidget);
      expect(find.text('이 기기 수정본 저장'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tapVisible(tester, '서버 정보 사용');
      expect(session.serverChoices, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('버전을 모르는 서버 정보는 초롱이 사과하고 안내만 한다 $scale',
        (tester) async {
      await mount(
          tester,
          _GateSession(
            local: me,
            remote: RemoteProfile.fromData(
                {...server.toJson(), 'profileRevision': 'broken'}),
          ),
          scale: scale);
      expect(state(tester).pose, MascotPose.chorongSorry);
      expect(state(tester).title, '프로필 복구 지원이 필요해요');
      expect(state(tester).body, contains('서버 정보의 버전을 확인할 수 없어'));
      expect(find.text('서버 정보 사용'), findsNothing);
      expect(find.text('이 기기 수정본 저장'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}
