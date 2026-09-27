import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/inyeon_theme.dart';
import 'package:neowana/data/relation_role.dart';
import 'package:neowana/data/saju.dart';
import 'package:neowana/data/saju_card.dart';
import 'package:neowana/widgets/energy_flow.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:neowana/data/content/inyeon_story.dart';
import 'package:neowana/widgets/constellation_map.dart';
import 'package:neowana/widgets/give_take_map.dart';
import 'package:neowana/widgets/inyeon_map_view.dart';
import 'package:neowana/widgets/inyeon_sky.dart';
import 'package:neowana/widgets/relation_map.dart';

const _card = SajuCard(
  name: '김하늘',
  gan: Gan.gap,
  yearZhi: Zhi.ja,
  elementCounts: [2, 2, 2, 1, 1],
);

// Font rasterization differs by host OS; keep exact comparisons per platform.
final _goldens = 'goldens/${Platform.operatingSystem}';

List<MapNode> _nodes(int count) => [
  for (var i = 0; i < count; i++)
    MapNode(
      id: 'person-$i',
      name:
          ['김서연', '박도윤', '우리 가족의 아주 긴 이름을 가진 김수빈', '이하준', '정지우'][i % 5] +
          (i < 5 ? '' : ' $i'),
      card: SajuCard(
        name: '',
        gan: [Gan.im, Gan.byeong, Gan.eul, Gan.mu, Gan.gyeong][i % 5],
        yearZhi: Zhi.ja,
        elementCounts: const [2, 2, 2, 1, 1],
      ),
      relation: dailyRelationOf(
        me: _card,
        other: SajuCard(
          name: '',
          gan: [Gan.im, Gan.byeong, Gan.eul, Gan.mu, Gan.gyeong][i % 5],
          yearZhi: Zhi.ja,
          elementCounts: const [2, 2, 2, 1, 1],
        ),
        pairKey: 'person-$i',
        date: DateTime(2026, 9, 20),
      ),
    ),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    final font = FontLoader('Pretendard');
    for (final weight in ['Regular', 'SemiBold', 'Bold']) {
      font.addFont(rootBundle.load('assets/fonts/Pretendard-$weight.otf'));
    }
    await font.load();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });

  tearDown(() {
    InyeonMapView.mapStyle.value = InyeonMapStyle.giveTake;
    InyeonMotion.debugStill = true;
  });

  const graph = ValueKey('inyeon-map-graph');

  Future<void> open(
    WidgetTester tester,
    List<MapNode> nodes, {
    double width = 390,
    double height = 844,
    double scale = 1,
    bool disableAnimations = false,
    ValueChanged<MapNode>? onTap,
  }) async {
    tester.view
      ..physicalSize = Size(width, height)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: InyeonTheme.build(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(scale),
            disableAnimations: disableAnimations,
          ),
          child: child!,
        ),
        home: RepaintBoundary(
          key: const ValueKey('capture-map'),
          child: Scaffold(
            appBar: AppBar(title: const Text('인연 지도')),
            body: InyeonMapView(
              centerLabel: '김하늘',
              centerCard: _card,
              nodes: nodes,
              onTapNode: onTap ?? (_) {},
            ),
          ),
        ),
      ),
    );
  }

  for (final count in [0, 5, 14]) {
    testWidgets('first frame $count people is complete and static', (
      tester,
    ) async {
      final nodes = _nodes(count);
      await open(tester, nodes);
      expect(tester.takeException(), isNull);
      await expectLater(
        find.byKey(const ValueKey('capture-map')),
        matchesGoldenFile('$_goldens/inyeon_map_$count.png'),
      );
      expect(find.byType(EnergyFlow), findsNothing);
      expect(find.byType(Animate), findsNothing);
      expect(find.byType(TweenAnimationBuilder<double>), findsNothing);
      expect(find.byType(GiveTakeMap), findsOneWidget);
      expect(tester.binding.transientCallbackCount, 0);
      expect(find.text(ganPersona[_card.gan]!.title), findsOneWidget);
      expect(
        find.text(
          mapSummaryOf({
            for (final s in RelationSector.values)
              s: nodes.where((n) => n.relation.sector == s).length,
          }).headline,
        ),
        findsOneWidget,
      );
      for (final node in nodes) {
        expect(
          find.byKey(ValueKey('inyeon-person-${node.id}')),
          findsOneWidget,
        );
      }
      final map = find.byType(GiveTakeMap);
      for (final sector in RelationSector.values) {
        expect(
          find.descendant(of: map, matching: find.text(sector.title)),
          findsOneWidget,
        );
      }
      await tester.pump(const Duration(seconds: 2));
      await expectLater(
        find.byKey(const ValueKey('capture-map')),
        matchesGoldenFile('$_goldens/inyeon_map_$count.png'),
      );
    });
  }

  for (final spec in [(320.0, 1.0), (390.0, 1.1), (320.0, 2.0)]) {
    testWidgets(
      'fallback ${spec.$1} text ${spec.$2} retains full scaled names and actions',
      (tester) async {
        final nodes = _nodes(14);
        MapNode? tapped;
        await open(
          tester,
          nodes,
          width: spec.$1,
          scale: spec.$2,
          onTap: (node) => tapped = node,
        );
        expect(find.byType(GiveTakeMap), findsNothing);
        for (final node in nodes) {
          final target = find.byKey(ValueKey('inyeon-person-${node.id}'));
          await tester.ensureVisible(target);
          await tester.pumpAndSettle();
          final name = tester.widget<Text>(find.text(node.displayName));
          expect(name.maxLines, isNull);
          expect(name.overflow, isNull);
          final paragraph = tester.renderObject<RenderParagraph>(
            find.text(node.displayName),
          );
          expect(paragraph.textScaler.scale(16), 16 * spec.$2);
          expect(paragraph.didExceedMaxLines, isFalse);
          expect(tester.getSize(target).height, greaterThanOrEqualTo(48));
          expect(tester.getSize(target).width, greaterThanOrEqualTo(48));
          await tester.tap(find.text(node.displayName));
          expect(tapped, same(node));
          expect(tester.takeException(), isNull);
        }
      },
    );
  }

  for (final style in InyeonMapStyle.values) {
    for (final count in [5, 14]) {
      testWidgets('${style.name} graph with $count people', (tester) async {
        InyeonMapView.mapStyle.value = style;
        await open(tester, _nodes(count), height: 2600);
        expect(tester.takeException(), isNull);
        expect(
          find.byType(GiveTakeMap),
          style == InyeonMapStyle.giveTake ? findsOneWidget : findsNothing,
        );
        expect(
          find.byType(ConstellationMap),
          style == InyeonMapStyle.constellation ? findsOneWidget : findsNothing,
        );
        await expectLater(
          find.byKey(graph),
          matchesGoldenFile('$_goldens/inyeon_graph_${style.name}_$count.png'),
        );
      });
    }
  }

  testWidgets('style toggle swaps the map and keeps the choice', (
    tester,
  ) async {
    await open(tester, _nodes(5), height: 2600);
    expect(find.byType(GiveTakeMap), findsOneWidget);
    await tester.tap(find.text('별자리'));
    await tester.pumpAndSettle();
    expect(find.byType(ConstellationMap), findsOneWidget);
    expect(find.byType(GiveTakeMap), findsNothing);
    expect(InyeonMapView.mapStyle.value, InyeonMapStyle.constellation);
    for (final sector in RelationSector.values) {
      expect(
        find.text(
          '${sectorShort[sector]} ${_nodes(5).where((n) => n.relation.sector == sector).length}',
        ),
        findsOneWidget,
      );
    }
    await tester.tap(find.text('위아래'));
    await tester.pumpAndSettle();
    expect(find.byType(GiveTakeMap), findsOneWidget);
  });

  for (final style in InyeonMapStyle.values) {
    testWidgets('${style.name} faces open the sheet, then the detail', (
      tester,
    ) async {
      InyeonMapView.mapStyle.value = style;
      final nodes = _nodes(5);
      MapNode? tapped;
      await open(tester, nodes, height: 2600, onTap: (node) => tapped = node);
      final map = find.byKey(graph);
      expect(
        find.descendant(of: map, matching: find.byType(ExcludeSemantics)),
        findsWidgets,
      );
      for (final node in nodes) {
        final face = find.byKey(ValueKey('map-person-${node.id}'));
        expect(tester.getSize(face).width, greaterThanOrEqualTo(48));
        expect(tester.getSize(face).height, greaterThanOrEqualTo(48));
        await tester.tap(face);
        await tester.pumpAndSettle();
        final sheet = find.byKey(const ValueKey('inyeon-person-sheet'));
        expect(sheet, findsOneWidget);
        expect(tapped, isNull);
        expect(
          find.descendant(
            of: sheet,
            matching: find.text(bondTip[node.relation.sector]!),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: sheet,
            matching: find.text('${node.relation.score}'),
          ),
          findsOneWidget,
        );
        final detail = find.text('관계 해석 자세히 보기');
        await tester.ensureVisible(detail);
        await tester.pumpAndSettle();
        await tester.tap(detail);
        await tester.pumpAndSettle();
        expect(sheet, findsNothing);
        expect(tapped, same(node));
        tapped = null;
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('personSheet false sends faces straight to onTapNode', (
    tester,
  ) async {
    final nodes = _nodes(5);
    MapNode? tapped;
    tester.view
      ..physicalSize = const Size(390, 2600)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: InyeonTheme.build(),
        home: Scaffold(
          body: InyeonMapView(
            centerLabel: '김하늘',
            centerCard: _card,
            nodes: nodes,
            personSheet: false,
            onTapNode: (node) => tapped = node,
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(ValueKey('map-person-${nodes.first.id}')));
    await tester.pumpAndSettle();
    expect(tapped, same(nodes.first));
    expect(find.byKey(const ValueKey('inyeon-person-sheet')), findsNothing);
  });

  for (final style in InyeonMapStyle.values) {
    testWidgets('${style.name} sky tap opens the full map and closes', (
      tester,
    ) async {
      InyeonMapView.mapStyle.value = style;
      final nodes = _nodes(5);
      MapNode? tapped;
      await open(tester, nodes, height: 2600, onTap: (node) => tapped = node);
      await tester.tapAt(
        tester.getTopLeft(find.byKey(graph)) + const Offset(12, 60),
      );
      await tester.pumpAndSettle();
      final full = find.byKey(const ValueKey('inyeon-map-full'));
      expect(full, findsOneWidget);
      expect(find.byType(InteractiveViewer), findsOneWidget);
      final face = find.descendant(
        of: full,
        matching: find.byKey(ValueKey('map-person-${nodes.first.id}')),
      );
      await tester.tap(face);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('inyeon-person-sheet')), findsOneWidget);
      await tester.tapAt(const Offset(195, 20));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('닫기'));
      await tester.pumpAndSettle();
      expect(full, findsNothing);
      expect(tapped, isNull);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('light flows while motion is on and stops when disabled', (
    tester,
  ) async {
    InyeonMotion.debugStill = false;
    await open(tester, _nodes(5), height: 2600);
    expect(tester.binding.transientCallbackCount, greaterThan(0));
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox());
    await open(tester, _nodes(5), height: 2600, disableAnimations: true);
    await tester.pump();
    expect(tester.binding.transientCallbackCount, 0);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('ranked list shares ranks and exposes one button per person', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final nodes = _nodes(5);
    MapNode? tapped;
    await open(tester, nodes, onTap: (node) => tapped = node);
    final sorted = [...nodes]
      ..sort((a, b) {
        final byScore = b.relation.score.compareTo(a.relation.score);
        return byScore != 0 ? byScore : a.id.compareTo(b.id);
      });
    expect(find.text('전체 인연 5명 · 오늘 궁합순'), findsOneWidget);
    final first = sorted.first;
    final target = find.byKey(ValueKey('inyeon-person-${first.id}'));
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(target),
      matchesSemantics(
        label:
            '1위\n${first.displayName}\n'
            '${first.relation.sector.title} · ${ganPersona[first.card.gan]!.title}\n'
            '${first.relation.score}점',
        hasTapAction: true,
        hasFocusAction: true,
        isFocusable: true,
        isButton: true,
      ),
    );
    final rows = [
      for (final n in sorted)
        tester.getTopLeft(find.byKey(ValueKey('inyeon-person-${n.id}'))).dy,
    ];
    expect(rows, orderedEquals([...rows]..sort()));
    await tester.tap(target);
    expect(tapped, same(first));
    semantics.dispose();
  });

  for (final spec in [(320.0, 1.0), (390.0, 1.1), (390.0, 2.0)]) {
    testWidgets('readability alone hides a five-person graph at $spec', (
      tester,
    ) async {
      await open(tester, _nodes(5), width: spec.$1, scale: spec.$2);
      expect(find.byType(GiveTakeMap), findsNothing);
      expect(
        find.textContaining(spec.$2 > 1 ? '큰 글자에서는' : '좁은 화면에서는'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('narrow 2x first frame and full long-name list', (tester) async {
    final nodes = _nodes(14);
    await open(tester, nodes, width: 320, scale: 2);
    await expectLater(
      find.byKey(const ValueKey('capture-map')),
      matchesGoldenFile('$_goldens/inyeon_map_narrow_2x.png'),
    );
    await tester.ensureVisible(
      find.byKey(ValueKey('inyeon-person-${nodes[2].id}')),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byKey(const ValueKey('capture-map')),
      matchesGoldenFile('$_goldens/inyeon_map_narrow_2x_list.png'),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('crowded rows fold into +N and stay static', (tester) async {
    final givers = [
      for (var i = 0; i < 7; i++)
        MapNode(
          id: 'giver-$i',
          name: '도움 $i',
          card: const SajuCard(
            name: '',
            gan: Gan.im,
            yearZhi: Zhi.ja,
            elementCounts: [2, 2, 2, 1, 1],
          ),
          relation: dailyRelationOf(
            me: _card,
            other: const SajuCard(
              name: '',
              gan: Gan.im,
              yearZhi: Zhi.ja,
              elementCounts: [2, 2, 2, 1, 1],
            ),
            pairKey: 'giver-$i',
            date: DateTime(2026, 9, 20),
          ),
        ),
    ];
    expect(
      givers.every((n) => n.relation.sector == RelationSector.benefactor),
      isTrue,
    );
    tester.view
      ..physicalSize = const Size(390, 844)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: InyeonTheme.build(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: GiveTakeMap(
                centerLabel: '나',
                centerCard: _card,
                nodes: givers,
                onTapNode: (_) {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // 350 wide holds four slots: three faces and a +4 for the rest.
    expect(find.byKey(const ValueKey('map-person-giver-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('map-person-giver-3')), findsNothing);
    expect(find.text('+4'), findsOneWidget);
    expect(find.text('아직 없어요'), findsNWidgets(4));
    expect(find.byType(EnergyFlow), findsNothing);
    expect(tester.binding.transientCallbackCount, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('side slots show the first person with a count badge', (
    tester,
  ) async {
    await open(tester, _nodes(14));
    // Five-gan cycle over 14 people: three peers and three drives.
    expect(find.text('+2'), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });
}
