import 'dart:ui' show PictureRecorder;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/prefs.dart';
import 'package:neowana/core/record_store.dart';
import 'package:neowana/core/theme.dart';
import 'package:neowana/core/today.dart';
import 'package:neowana/data/fortune_engine.dart';
import 'package:neowana/data/profile.dart';
import 'package:neowana/data/saju.dart';
import 'package:neowana/screens/home_screen.dart';
import 'package:neowana/screens/root_shell.dart';
import 'package:neowana/widgets/celebration.dart';
import 'package:neowana/widgets/character_hop.dart';
import 'package:neowana/widgets/home_motion.dart';
import 'package:neowana/widgets/inyeon_sky.dart';
import 'package:neowana/widgets/ohaeng_character.dart';
import 'package:neowana/widgets/sky_layers.dart' show SkyBackdrop;
import 'package:shared_preferences/shared_preferences.dart';

Profile _p(String name, DateTime birth) =>
    Profile(name: name, birth: birth, gender: Gender.unspecified);

Future<void> _pump(WidgetTester tester, Widget child) async {
  tester.view
    ..physicalSize = const Size(780, 1800)
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.build(),
      home: Scaffold(body: child),
    ),
  );
}

void main() {
  tearDown(() => InyeonMotion.debugStill = true);

  /// 안쪽 상태가 새로 만들어졌는지 세는 위젯.
  int builds = 0;
  Widget counted(String label) =>
      _Counted(label: label, onInit: () => builds++);

  double fadeOf(WidgetTester tester, Finder within) => tester
      .widget<FadeTransition>(
        find
            .descendant(of: within, matching: find.byType(FadeTransition))
            .first,
      )
      .opacity
      .value;

  setUp(() => builds = 0);

  group('순차 등장', () {
    testWidgets('움직임이 꺼져 있으면 그냥 보인다', (tester) async {
      await _pump(tester, const StaggerIn(index: 3, child: Text('카드')));
      expect(find.text('카드'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(StaggerIn),
          matching: find.byType(FadeTransition),
        ),
        findsNothing,
      );
    });

    testWidgets('늦은 번호일수록 늦게 나타나고, 끝나면 멈춘다', (tester) async {
      InyeonMotion.debugStill = false;
      await _pump(
        tester,
        const Column(
          children: [
            StaggerIn(index: 0, child: Text('첫째')),
            StaggerIn(index: 6, child: Text('일곱째')),
          ],
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      final first = fadeOf(tester, find.byType(StaggerIn).at(0));
      final later = fadeOf(tester, find.byType(StaggerIn).at(1));
      expect(first, greaterThan(0));
      expect(later, lessThan(first), reason: '늦은 번호는 아직 덜 나타났다');
      await tester.pumpAndSettle();
      expect(tester.hasRunningAnimations, isFalse);
      expect(fadeOf(tester, find.byType(StaggerIn).at(1)), 1);
      expect(find.text('일곱째'), findsOneWidget);
    });

    testWidgets('다 나타난 뒤에도 안쪽 화면의 상태는 새로 만들어지지 않는다', (tester) async {
      InyeonMotion.debugStill = false;
      await _pump(tester, StaggerIn(index: 2, child: counted('링')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(builds, 1, reason: '끝나는 순간 다시 만들어지면 링이 0부터 두 번 찬다');
    });
  });

  group('탭 전환', () {
    testWidgets('켜지는 순간 한 번 떠오르고, 꺼져 있으면 아무 일도 없다', (tester) async {
      Widget host(bool active) => MaterialApp(
        home: Scaffold(
          body: TabFade(active: active, child: counted('화면')),
        ),
      );
      InyeonMotion.debugStill = false;
      await tester.pumpWidget(host(false));
      await tester.pumpWidget(host(true));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(fadeOf(tester, find.byType(TabFade)), inExclusiveRange(0.3, 1.0));
      await tester.pumpAndSettle();
      expect(fadeOf(tester, find.byType(TabFade)), 1);
      expect(builds, 1, reason: '탭을 바꿔도 안쪽 화면의 상태가 유지된다');

      InyeonMotion.debugStill = true;
      await tester.pumpWidget(host(false));
      await tester.pumpWidget(host(true));
      await tester.pump(const Duration(milliseconds: 60));
      expect(fadeOf(tester, find.byType(TabFade)), 1);
      expect(builds, 1);
    });

    testWidgets('선택된 탭 아이콘은 통통 튀며 커진다', (tester) async {
      InyeonMotion.debugStill = false;
      await _pump(tester, const PopIn(child: Icon(Icons.people)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      double scale() => tester
          .widget<Transform>(
            find
                .descendant(
                  of: find.byType(PopIn),
                  matching: find.byType(Transform),
                )
                .first,
          )
          .transform
          .entry(0, 0);
      expect(scale(), lessThan(1));
      await tester.pumpAndSettle();
      expect(tester.hasRunningAnimations, isFalse);
    });
  });

  group('홈 하늘', () {
    testWidgets('스크롤하면 절반 속도로 올라가고, 터치는 통과한다', (tester) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      tester.view
        ..physicalSize = const Size(780, 1800)
        ..devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      var taps = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(),
          home: Scaffold(
            body: Stack(
              children: [
                HomeSky(dayElement: Ohaeng.wood, scroll: controller),
                ListView(
                  controller: controller,
                  children: [
                    GestureDetector(
                      onTap: () => taps++,
                      child: const SizedBox(height: 3000, child: Text('목록')),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
      double skyTop() => tester.getTopLeft(find.byType(SkyBackdrop)).dy;
      final start = skyTop();
      controller.jumpTo(200);
      await tester.pump();
      expect(skyTop(), closeTo(start - 100, 0.5));
      await tester.tapAt(const Offset(100, 300));
      expect(taps, 1, reason: '하늘이 터치를 가로채지 않는다');
    });

    test('유성 일정은 간격이 5~8초이고 시계가 한 바퀴 돌아도 이어진다', () {
      final starts = ShootingStarSchedule.starts;
      final gaps = ShootingStarSchedule.gaps;
      expect(starts, hasLength(ShootingStarSchedule.count));
      expect(gaps, hasLength(ShootingStarSchedule.count));
      for (final g in gaps) {
        expect(g, inInclusiveRange(5.0, 8.0));
      }
      expect(gaps.reduce((a, b) => a + b), closeTo(60, 1e-9));
      expect(gaps.toSet().length, greaterThan(5), reason: '들쭉날쭉하다');
      for (var i = 1; i < starts.length; i++) {
        expect(starts[i], greaterThan(starts[i - 1]));
      }
      expect(starts.last, lessThan(60));
      // 같은 시드면 늘 같은 일정.
      expect(ShootingStarSchedule.starts, same(starts));
    });

    test('유성은 일정에 맞춰 날고 사이에는 아무것도 그리지 않는다', () {
      final controller = AnimationController(
        vsync: const TestVSync(),
        duration: const Duration(seconds: 60),
      );
      addTearDown(controller.dispose);
      int drawn(double seconds) {
        controller.value = seconds / 60;
        final recorder = PictureRecorder();
        ShootingStarPainter(
          clock: controller,
        ).paint(Canvas(recorder), const Size(390, 520));
        return recorder.endRecording().approximateBytesUsed;
      }

      final empty = drawn(0.0 + 0.001);
      final first = ShootingStarSchedule.starts.first;
      // 날고 있는 순간(가운데)은 그림이 있고, 다음 유성 전 한가운데는 비어 있다.
      expect(
        drawn(first + ShootingStarPainter.duration / 2),
        greaterThan(empty),
      );
      final gap = ShootingStarSchedule.gaps.first;
      expect(drawn(first + gap / 2), empty);
    });

    test('유성은 어느 순간에도 예외가 없다', () {
      final controller = AnimationController(
        vsync: const TestVSync(),
        duration: const Duration(seconds: 60),
      );
      addTearDown(controller.dispose);
      for (var v = 0.0; v <= 1.0; v += 0.0125) {
        controller.value = v;
        ShootingStarPainter(
          clock: controller,
        ).paint(Canvas(PictureRecorder()), const Size(390, 520));
      }
      ShootingStarPainter().paint(
        Canvas(PictureRecorder()),
        const Size(390, 520),
      );
    });
  });

  group('홈 화면', () {
    Future<void> mountHome(WidgetTester tester, Profile me) async {
      SharedPreferences.setMockInitialValues({'notify_enabled': false});
      await tester.runAsync(() async {
        await Prefs.init();
        await RecordStore.init();
        await Prefs.instance.saveProfile(me);
      });
      tester.view
        ..physicalSize = const Size(780, 2400)
        ..devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(),
          home: HomeScreen(onProfileChanged: () {}),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
    }

    /// 오늘 총운이 [high]인지에 맞는 생일을 찾는다.
    Profile profileWith({required bool high}) {
      for (var i = 0; i < 400; i++) {
        final me = _p('하늘', DateTime(1980 + i % 30, 1 + i % 12, 1 + i % 28));
        final total = const FortuneEngine()
            .generate(me, Today.instance.date)
            .total;
        if ((total >= 85) == high) return me;
      }
      fail('조건에 맞는 생일을 못 찾았어요');
    }

    testWidgets('밤하늘·인사하는 캐릭터가 있고, 평범한 날은 가루가 안 터진다', (tester) async {
      await mountHome(tester, profileWith(high: false));
      expect(find.byType(HomeSky), findsOneWidget);
      expect(find.byType(OhaengCharacter), findsOneWidget);
      expect(find.byType(CharacterHop), findsOneWidget);
      expect(find.byType(CelebrationBurst), findsNothing);
      expect(find.byType(StaggerIn), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('총운이 아주 좋은 날은 링에서 가루가 한 번 터진다', (tester) async {
      await mountHome(tester, profileWith(high: true));
      expect(find.byType(CelebrationBurst), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('앱 셸', () {
    testWidgets('탭을 바꾸면 새 화면이 떠오르며 나타난다', (tester) async {
      SharedPreferences.setMockInitialValues({'notify_enabled': false});
      await tester.runAsync(() async {
        await Prefs.init();
        await RecordStore.init();
        await Prefs.instance.saveProfile(_p('민지', DateTime(1996, 2, 3)));
      });
      tester.view
        ..physicalSize = const Size(780, 1800)
        ..devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(),
          home: RootShell(onProfileChanged: () {}),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(TabFade, skipOffstage: false), findsNWidgets(3));
      InyeonMotion.debugStill = false;
      await tester.tap(find.text('기록'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(
        tester
            .widget<FadeTransition>(
              find
                  .descendant(
                    of: find.byType(TabFade, skipOffstage: false).at(2),
                    matching: find.byType(FadeTransition),
                  )
                  .first,
            )
            .opacity
            .value,
        lessThan(1),
        reason: '전환 중',
      );
      InyeonMotion.debugStill = true;
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}

class _Counted extends StatefulWidget {
  const _Counted({required this.label, required this.onInit});
  final String label;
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
  Widget build(BuildContext context) => Text(widget.label);
}
