import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/inyeon_theme.dart';
import 'package:neowana/data/relation_role.dart';
import 'package:neowana/data/saju.dart';
import 'package:neowana/data/saju_card.dart';
import 'package:neowana/data/weekly_report.dart';
import 'package:neowana/widgets/constellation_map.dart';
import 'package:neowana/widgets/inyeon_sky.dart';
import 'package:neowana/widgets/relation_map.dart';
import 'package:neowana/widgets/sky_layers.dart';

const _me = SajuCard(
  name: '',
  gan: Gan.gap,
  yearZhi: Zhi.ja,
  elementCounts: [2, 2, 2, 1, 1],
);

final _gans = [Gan.im, Gan.byeong, Gan.eul, Gan.mu, Gan.gyeong];

List<MapNode> _nodes(int n, DateTime date) => [
  for (var i = 0; i < n; i++)
    () {
      final card = SajuCard(
        name: '',
        gan: _gans[i % 5],
        yearZhi: Zhi.ja,
        elementCounts: const [2, 2, 2, 1, 1],
      );
      return MapNode(
        id: 'person-$i',
        name: '사람$i',
        card: card,
        relation: dailyRelationOf(
          me: _me,
          other: card,
          pairKey: 'person-$i',
          date: date,
        ),
      );
    }(),
];

void main() {
  final date = DateTime(2026, 10, 1);

  Future<void> open(
    WidgetTester tester, {
    int people = 6,
    DateTime? on,
    ValueChanged<MapNode>? onTap,
  }) async {
    tester.view
      ..physicalSize = const Size(390, 1600)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: InyeonTheme.build(),
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: SingleChildScrollView(
              child: ConstellationMap(
                centerLabel: '김하늘',
                centerCard: _me,
                nodes: _nodes(people, on ?? date),
                onTapNode: onTap ?? (_) {},
                date: on ?? date,
              ),
            ),
          ),
        ),
      ),
    );
  }

  tearDown(() => InyeonMotion.debugStill = true);

  group('하늘 색', () {
    test('오행마다 색이 다르고, 모두 어두운 남색 계열이다', () {
      final tones = [for (final e in Ohaeng.values) SkyTone.of(e)];
      expect(tones.map((t) => t.top).toSet(), hasLength(5));
      expect(tones.map((t) => t.glow).toSet(), hasLength(5));
      for (final t in tones) {
        expect(t.top.computeLuminance(), lessThan(0.08));
        expect(t.bottom.computeLuminance(), lessThan(0.03));
        expect(t.aurora, inInclusiveRange(0, 1));
      }
    });

    testWidgets('그날 일진의 오행이 하늘 색을 정한다', (tester) async {
      final seen = <Ohaeng>{};
      for (var d = 1; d <= 20 && seen.length < 5; d++) {
        final day = DateTime(2026, 10, d);
        final element = dayPillarOf(day).gan.ohaeng;
        if (!seen.add(element)) continue;
        await open(tester, on: day);
        final backdrop = tester.widget<SkyBackdrop>(find.byType(SkyBackdrop));
        expect(backdrop.tone.top, SkyTone.of(element).top, reason: '$day');
      }
      expect(seen, hasLength(5));
    });

    testWidgets('날짜를 안 주면 오늘 기준이다', (tester) async {
      tester.view
        ..physicalSize = const Size(390, 1600)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: InyeonTheme.build(),
          home: Scaffold(
            body: ConstellationMap(
              centerLabel: '김하늘',
              centerCard: _me,
              nodes: _nodes(2, date),
              onTapNode: (_) {},
            ),
          ),
        ),
      );
      expect(find.byType(SkyBackdrop), findsOneWidget);
    });

    test('바탕 그림이 앱에 들어 있다', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      for (final name in ['nebula', 'aurora']) {
        final data = await rootBundle.load('assets/sky/$name.webp');
        expect(data.lengthInBytes, greaterThan(10000));
        expect(data.lengthInBytes, lessThan(300000), reason: '앱 용량');
      }
    });
  });

  group('등장 연출', () {
    test('revealStep은 구간 밖에서 0과 1이고, 시계가 없으면 1이다', () {
      final controller = AnimationController(
        vsync: const TestVSync(),
        duration: const Duration(seconds: 1),
      );
      addTearDown(controller.dispose);
      expect(revealStep(null, 0.2, 0.6), 1);
      controller.value = 0.1;
      expect(revealStep(controller, 0.2, 0.6), 0);
      controller.value = 0.4;
      expect(
        revealStep(controller, 0.2, 0.6, Curves.linear),
        closeTo(0.5, 1e-9),
      );
      controller.value = 0.9;
      expect(revealStep(controller, 0.2, 0.6), 1);
    });

    testWidgets('움직임이 꺼져 있으면 처음부터 모두 나타나 있다', (tester) async {
      await open(tester);
      expect(find.byType(PersonStar), findsNWidgets(6));
      expect(
        find.descendant(
          of: find.byType(StarBirth),
          matching: find.byType(Opacity),
        ),
        findsNothing,
      );
    });

    testWidgets('움직임이 켜져 있으면 사람이 하나씩 태어나 다 나타난다', (tester) async {
      InyeonMotion.debugStill = false;
      await open(tester);
      double opacityOf(int i) => tester
          .widget<Opacity>(
            find
                .descendant(
                  of: find.byType(StarBirth).at(i),
                  matching: find.byType(Opacity),
                )
                .first,
          )
          .opacity;
      // 0번은 가운데 '나', 그다음이 사람들.
      expect(opacityOf(1), 0, reason: '처음엔 아무도 없다');
      expect(opacityOf(6), 0);
      await tester.pump(const Duration(milliseconds: 1200));
      final midway = [for (var i = 0; i < 7; i++) opacityOf(i)];
      expect(midway.first, 1, reason: '나는 먼저 나타난다');
      expect(midway.last, lessThan(1), reason: '마지막 사람은 아직');
      expect(midway, isNot(everyElement(1)));
      await tester.pump(MapReveal.duration);
      for (var i = 0; i < 7; i++) {
        expect(opacityOf(i), 1, reason: '$i번');
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  });

  group('반응', () {
    testWidgets('누르는 동안 작아졌다가 돌아오고, 탭은 그대로 전해진다', (tester) async {
      MapNode? tapped;
      await open(tester, onTap: (n) => tapped = n);
      double scale() => tester
          .widget<AnimatedScale>(
            find.descendant(
              of: find.byType(PersonStar).first,
              matching: find.byType(AnimatedScale),
            ),
          )
          .scale;
      expect(scale(), 1);
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(PersonStar).first),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(scale(), lessThan(1));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(scale(), 1);
      expect(tapped, isNotNull);
    });
  });

  group('그리기', () {
    Canvas canvas() => Canvas(ui.PictureRecorder());

    test('방향별 분위기와 나의 궤도는 시계가 있든 없든 그려진다', () {
      final controller = AnimationController(
        vsync: const TestVSync(),
        duration: const Duration(seconds: 60),
      );
      addTearDown(controller.dispose);
      for (final value in [null, 0.0, 0.37, 0.99]) {
        final clock = value == null ? null : (controller..value = value);
        final mood = ZoneMoodPainter(
          center: const Offset(175, 215),
          inner: 44,
          radius: 190,
          angleOf: ConstellationMap.angleOf,
          half: 3.141592653589793 / 5,
          strength: {
            for (final s in RelationSector.values) s: s.index.isEven ? 1 : 0.4,
          },
          clock: clock,
        );
        mood.paint(canvas(), const Size(350, 420));
        CenterOrbitPainter(
          center: const Offset(175, 215),
          radius: 32,
          tint: Colors.orange,
          ripple: Colors.teal,
          clock: clock,
        ).paint(canvas(), const Size(350, 420));
      }
    });

    test('관계선은 그려지는 중간에도 꼬리를 끌며 그려진다', () {
      final reveal = AnimationController(
        vsync: const TestVSync(),
        duration: MapReveal.duration,
      );
      final clock = AnimationController(
        vsync: const TestVSync(),
        duration: const Duration(seconds: 60),
      )..value = 0.3;
      addTearDown(reveal.dispose);
      addTearDown(clock.dispose);
      final links = [
        for (var i = 0; i < 4; i++)
          FlowLink(
            from: Offset(100.0 + i * 30, 300),
            to: const Offset(175, 215),
            color: Colors.amber,
            seed: 'l$i',
            bend: 0.1,
            both: i == 3,
            pulses: 2,
          ),
      ];
      for (final v in [0.0, 0.2, 0.5, 0.8, 1.0]) {
        reveal.value = v;
        FlowPainter(
          links: links,
          clock: clock,
          reveal: reveal,
        ).paint(canvas(), const Size(350, 420));
      }
    });
  });
}
