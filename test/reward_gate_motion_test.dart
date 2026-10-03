import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/theme.dart';
import 'package:neowana/data/fortune_engine.dart';
import 'package:neowana/data/profile.dart';
import 'package:neowana/screens/detail_screen.dart';
import 'package:neowana/widgets/celebration.dart';
import 'package:neowana/widgets/inyeon_sky.dart' show InyeonMotion;
import 'package:neowana/widgets/mascot.dart';
import 'package:neowana/widgets/reward_gate.dart';

class _Counted extends StatefulWidget {
  const _Counted({required this.onInit});
  final VoidCallback onInit;

  @override
  State<_Counted> createState() => _CountedState();
}

class _CountedState extends State<_Counted> {
  @override
  void initState() {
    super.initState();
    widget.onInit();
  }

  @override
  Widget build(BuildContext context) => const Text('해설');
}

void main() {
  tearDown(() => InyeonMotion.debugStill = true);

  final unlocked = ValueNotifier<bool>(false);
  var builds = 0;

  Future<void> mount(WidgetTester tester, {required bool startUnlocked}) async {
    builds = 0;
    unlocked.value = startUnlocked;
    tester.view
      ..physicalSize = const Size(780, 1600)
      ..devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(),
        home: Scaffold(
          body: ValueListenableBuilder<bool>(
            valueListenable: unlocked,
            builder: (context, value, _) => RewardOverlay(
              unlocked: value,
              title: '해설이 준비됐어요',
              benefits: const ['하나', '둘'],
              loading: false,
              onUnlock: () {},
              child: _Counted(onInit: () => builds++),
            ),
          ),
        ),
      ),
    );
  }

  MascotPose? poseOf(WidgetTester tester) => tester
      .widget<MascotImage>(
        find.descendant(
          of: find.byType(RewardGate),
          matching: find.byType(MascotImage),
        ),
      )
      .pose;

  group('잠금 안내의 초롱', () {
    testWidgets('잠겨 있으면 쉿, 광고를 불러오는 동안은 기다리는 포즈다', (tester) async {
      Widget gate(bool loading) => MaterialApp(
        theme: AppTheme.build(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: RewardGate(
              title: '해설이 준비됐어요',
              benefits: const [],
              loading: loading,
              onUnlock: () {},
            ),
          ),
        ),
      );
      await tester.pumpWidget(gate(false));
      expect(poseOf(tester), MascotPose.chorongShh);
      await tester.pumpWidget(gate(true));
      expect(poseOf(tester), MascotPose.chorongWait);
    });

    testWidgets('움직임이 켜져 있으면 둥실거리고, 꺼져 있으면 가만히 있다', (tester) async {
      await mount(tester, startUnlocked: false);
      expect(tester.hasRunningAnimations, isFalse, reason: '테스트 기본은 정지');

      MascotArt.enabled = true;
      addTearDown(() => MascotArt.enabled = false);
      InyeonMotion.debugStill = false;
      await mount(tester, startUnlocked: false);
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.hasRunningAnimations, isTrue);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('미리보기: 섹션 제목은 읽히고 첫 줄은 흐리게, 읽어 주지도 않는다', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(),
          home: Scaffold(
            body: SingleChildScrollView(
              child: RewardGate(
                title: '해설이 준비됐어요',
                benefits: const ['더 있어요'],
                previews: const [
                  GatePreview('오늘 이런 순간이 오면', '회의가 길어질 때'),
                  GatePreview('시간대별 흐름', '오전 · 차분하게'),
                ],
                loading: false,
                onUnlock: () {},
              ),
            ),
          ),
        ),
      );
      expect(find.text('오늘 이런 순간이 오면'), findsOneWidget);
      expect(find.text('시간대별 흐름'), findsOneWidget);
      expect(find.text('더 있어요'), findsOneWidget);
      for (final line in ['회의가 길어질 때', '오전 · 차분하게']) {
        expect(
          find.ancestor(
            of: find.text(line),
            matching: find.byType(ImageFiltered),
          ),
          findsOneWidget,
        );
        expect(find.bySemanticsLabel(line), findsNothing);
      }
      expect(find.bySemanticsLabel('오늘 이런 순간이 오면'), findsOneWidget);
      expect(find.byIcon(Icons.lock_outline_rounded), findsNWidgets(2));
      handle.dispose();
    });

    test('줄바꿈 이음표가 이모지를 깨뜨리지 않는다', () {
      final kept = keepWords('💌 친구를 초대해요 🎟요');
      expect(kept.replaceAll('\u2060', ''), '💌 친구를 초대해요 🎟요');
      expect(kept, contains('💌 '));
      expect(kept, contains('🎟\u2060요'));
      expect(
        kept.runes.where((r) => r >= 0xD800 && r <= 0xDFFF),
        isEmpty,
        reason: '홀로 남은 서로게이트가 없다',
      );
    });

    test('상세 운세의 미리보기는 아래 섹션 제목 그대로다', () {
      final me = Profile(
        name: '하늘',
        birth: DateTime(1994, 8, 9),
        gender: Gender.unspecified,
      );
      final d = const FortuneEngine()
          .generate(me, DateTime(2026, 10, 7))
          .detail;
      final p = lockPreviews(d);
      expect(p.map((e) => e.title), ['오늘 이런 순간이 오면', '시간대별 흐름', '오늘의 작은 미션']);
      expect(p.first.line, d.moments.first.moment);
      expect(p.last.line, d.missions.first);
    });

    testWidgets('미리보기가 없으면 목록도 없다', (tester) async {
      await mount(tester, startUnlocked: false);
      expect(find.text('쉿, 제목만 살짝 보여 드릴게요'), findsNothing);
      expect(find.byType(ImageFiltered), findsNothing);
    });
  });

  group('열리는 순간', () {
    testWidgets('움직임이 꺼져 있으면 바로 열린다', (tester) async {
      await mount(tester, startUnlocked: false);
      expect(find.byType(RewardGate), findsOneWidget);
      unlocked.value = true;
      await tester.pump();
      expect(find.byType(RewardGate), findsNothing);
      expect(find.byType(MascotImage), findsNothing);
      expect(find.text('열렸어요'), findsNothing);
      expect(find.text('해설'), findsOneWidget);
      expect(builds, 1, reason: '안쪽 화면은 다시 만들어지지 않는다');
    });

    testWidgets('움직임이 켜져 있으면 초롱이 열쇠를 들어 보이고 막이 걷힌 뒤 내용만 남는다', (tester) async {
      InyeonMotion.debugStill = false;
      await mount(tester, startUnlocked: false);
      await tester.pump(const Duration(milliseconds: 300));
      unlocked.value = true;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.byType(RewardGate), findsNothing, reason: '안내 문구는 바로 걷힌다');
      expect(
        tester.widget<MascotImage>(find.byType(MascotImage)).pose,
        MascotPose.chorongKey,
      );
      expect(find.text('열렸어요'), findsOneWidget);
      expect(find.byType(CelebrationBurst), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 1500));
      await tester.pumpAndSettle();
      expect(find.byType(MascotImage), findsNothing);
      expect(find.byType(BackdropFilter), findsNothing);
      expect(find.text('해설'), findsOneWidget);
      expect(builds, 1, reason: '열리는 동안에도, 끝난 뒤에도 안쪽 화면은 그대로다');
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('잠긴 동안에는 안쪽을 누를 수 없고, 열리면 누를 수 있다', (tester) async {
      var taps = 0;
      unlocked.value = false;
      tester.view
        ..physicalSize = const Size(780, 1600)
        ..devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(),
          home: Scaffold(
            body: ValueListenableBuilder<bool>(
              valueListenable: unlocked,
              builder: (context, value, _) => RewardOverlay(
                unlocked: value,
                title: '해설',
                benefits: const [],
                loading: false,
                onUnlock: () {},
                child: Center(
                  child: GestureDetector(
                    onTap: () => taps++,
                    child: const SizedBox(
                      width: 200,
                      height: 200,
                      child: Text('내용'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tapAt(const Offset(195, 400));
      expect(taps, 0);
      unlocked.value = true;
      await tester.pump();
      await tester.tapAt(const Offset(195, 400));
      expect(taps, 1);
    });

    testWidgets('처음부터 열려 있으면 감싸지 않는다', (tester) async {
      await mount(tester, startUnlocked: true);
      expect(
        find.descendant(
          of: find.byType(RewardOverlay),
          matching: find.byType(Stack),
        ),
        findsNothing,
      );
      expect(find.text('해설'), findsOneWidget);
    });
  });
}
