import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/theme.dart';
import 'package:neowana/widgets/celebration.dart';
import 'package:neowana/widgets/inyeon_sky.dart' show InyeonMotion;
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

  group('자물쇠', () {
    testWidgets('움직임이 켜져 있으면 가끔 흔들리고, 꺼져 있으면 가만히 있다', (tester) async {
      await mount(tester, startUnlocked: false);
      expect(find.byType(LockBadge), findsOneWidget);
      expect(find.byIcon(Icons.lock_outline_rounded), findsOneWidget);
      expect(tester.hasRunningAnimations, isFalse, reason: '테스트 기본은 정지');

      InyeonMotion.debugStill = false;
      await mount(tester, startUnlocked: false);
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.hasRunningAnimations, isTrue);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('열린 자물쇠는 열린 아이콘이다', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: Center(child: LockBadge(open: true))),
        ),
      );
      expect(find.byIcon(Icons.lock_open_rounded), findsOneWidget);
      expect(find.byIcon(Icons.lock_outline_rounded), findsNothing);
    });
  });

  group('열리는 순간', () {
    testWidgets('움직임이 꺼져 있으면 바로 열린다', (tester) async {
      await mount(tester, startUnlocked: false);
      expect(find.byType(RewardGate), findsOneWidget);
      unlocked.value = true;
      await tester.pump();
      expect(find.byType(RewardGate), findsNothing);
      expect(find.byType(LockBadge), findsNothing);
      expect(find.text('해설'), findsOneWidget);
      expect(builds, 1, reason: '안쪽 화면은 다시 만들어지지 않는다');
    });

    testWidgets('움직임이 켜져 있으면 자물쇠가 열리고 막이 걷힌 뒤 내용만 남는다', (tester) async {
      InyeonMotion.debugStill = false;
      await mount(tester, startUnlocked: false);
      await tester.pump(const Duration(milliseconds: 300));
      unlocked.value = true;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.byType(RewardGate), findsNothing, reason: '안내 문구는 바로 걷힌다');
      final badge = tester.widget<LockBadge>(find.byType(LockBadge));
      expect(badge.open, isTrue);
      expect(find.byType(CelebrationBurst), findsOneWidget);
      expect(find.byIcon(Icons.lock_open_rounded), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 1500));
      await tester.pumpAndSettle();
      expect(find.byType(LockBadge), findsNothing);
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
