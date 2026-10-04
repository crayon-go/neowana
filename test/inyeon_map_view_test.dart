import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/inyeon_theme.dart';
import 'package:neowana/data/compatibility.dart';
import 'package:neowana/data/relation_role.dart';
import 'package:neowana/data/saju.dart';
import 'package:neowana/data/saju_card.dart';
import 'package:neowana/widgets/energy_flow.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:neowana/data/content/inyeon_story.dart';
import 'package:neowana/widgets/constellation_map.dart';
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
              // 하늘빛은 그날 일간의 오행을 따른다. 골든을 만든 날(10/1)로 고정한다.
              date: DateTime(2026, 10, 1),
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
      expect(find.byType(ConstellationMap), findsOneWidget);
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
      for (final sector in RelationSector.values) {
        expect(
          find.byKey(ValueKey('sector-tag-${sector.name}')),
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
        expect(find.byType(ConstellationMap), findsNothing);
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

  for (final count in [5, 14]) {
    testWidgets('graph with $count people', (tester) async {
      final nodes = _nodes(count);
      await open(tester, nodes, height: 2600);
      expect(tester.takeException(), isNull);
      expect(find.byType(ConstellationMap), findsOneWidget);
      for (final sector in RelationSector.values) {
        final n = nodes.where((n) => n.relation.sector == sector).length;
        expect(find.text('${sectorShort[sector]} $n명'), findsOneWidget);
      }
      await expectLater(
        find.byKey(graph),
        matchesGoldenFile('$_goldens/inyeon_graph_$count.png'),
      );
    });
  }

  testWidgets('faces open the sheet, then the detail', (tester) async {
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

  testWidgets('sky tap opens the full map and closes', (tester) async {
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
      expect(find.byType(ConstellationMap), findsNothing);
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

  /// [count] people of one gan. [score] pins today's score — low scores sit
  /// on the outer ring, right beside the side tags.
  List<MapNode> crowd(Gan gan, int count, {int? score}) {
    final card = SajuCard(
      name: '',
      gan: gan,
      yearZhi: Zhi.ja,
      elementCounts: const [2, 2, 2, 1, 1],
    );
    return [
      for (var i = 0; i < count; i++)
        () {
          final id = '${gan.name}-$i';
          final r = dailyRelationOf(
            me: _card,
            other: card,
            pairKey: id,
            date: DateTime(2026, 9, 20),
          );
          final c = r.compat;
          return MapNode(
            id: id,
            name: '벗 $i',
            card: card,
            relation: score == null
                ? r
                : DailyRelation(
                    sector: r.sector,
                    aspect: r.aspect,
                    caution: r.caution,
                    roleLabel: r.roleLabel,
                    line: r.line,
                    compat: CompatScore(
                      score: score,
                      ohaengBond: c.ohaengBond,
                      zhiBond: c.zhiBond,
                      complementCount: c.complementCount,
                      complementDelta: c.complementDelta,
                      dayOhaeng: c.dayOhaeng,
                      dayDelta: c.dayDelta,
                      factors: c.factors,
                    ),
                  ),
          );
        }(),
    ];
  }

  for (final spec in [
    (name: '5 people', width: 390.0, nodes: () => _nodes(5)),
    (name: '14 people', width: 390.0, nodes: () => _nodes(14)),
    (name: '14 people wide', width: 430.0, nodes: () => _nodes(14)),
    (name: 'crowded top', width: 390.0, nodes: () => crowd(Gan.im, 7)),
    for (final gan in [Gan.eul, Gan.byeong, Gan.mu, Gan.gyeong])
      (
        name: 'outer ring packed with ${gan.name}',
        width: 390.0,
        nodes: () => crowd(gan, 12, score: 36),
      ),
  ]) {
    testWidgets('direction tags stay in their wedge and clear of faces: '
        '${spec.name}', (tester) async {
      final nodes = spec.nodes();
      await open(tester, nodes, width: spec.width, height: 2600);
      expect(tester.takeException(), isNull);
      final map = find.byType(ConstellationMap);
      final card = tester.getRect(
        find.descendant(of: map, matching: find.byType(ClipRRect)).first,
      );
      // CenterMoon sits in a 120-wide slot whose top is the moon's top edge.
      final center =
          tester.getTopLeft(find.byType(CenterMoon)) + const Offset(60, 32);
      final faces = <String, Rect>{
        for (final n in nodes)
          if (find.byKey(ValueKey('map-person-${n.id}')).evaluate().isNotEmpty)
            n.id: tester.getRect(find.byKey(ValueKey('map-person-${n.id}'))),
      };
      expect(faces, isNotEmpty);
      for (final face in faces.entries) {
        expect(
          card.intersect(face.value),
          face.value,
          reason: '${face.key} stays inside the card',
        );
      }
      for (final sector in RelationSector.values) {
        final tag = find.byKey(ValueKey('sector-tag-${sector.name}'));
        final rect = tester.getRect(tag);
        expect(card.intersect(rect), rect, reason: '${sector.name} in card');
        for (final corner in [
          rect.topLeft,
          rect.topRight,
          rect.bottomLeft,
          rect.bottomRight,
        ]) {
          final d = corner - center;
          expect(
            ConstellationMap.inSector(
              sector,
              math.atan2(d.dy, d.dx),
              margin: math.pi / 180,
            ),
            isTrue,
            reason: '${sector.name} corner $corner, center $center',
          );
        }
        final paragraph = tester.renderObject<RenderParagraph>(
          find.descendant(of: tag, matching: find.byType(RichText)),
        );
        expect(paragraph.text.toPlainText().split('\n'), hasLength(2));
        expect(
          paragraph.getMaxIntrinsicWidth(double.infinity),
          lessThanOrEqualTo(paragraph.size.width + 0.01),
          reason: '${sector.name} clipped sideways',
        );
        expect(
          paragraph.getMaxIntrinsicHeight(paragraph.size.width),
          lessThanOrEqualTo(paragraph.size.height + 0.01),
          reason: '${sector.name} clipped vertically',
        );
        for (final face in faces.entries) {
          expect(
            face.value.overlaps(rect),
            isFalse,
            reason: '${face.key} covers the ${sector.name} tag',
          );
        }
      }
    });
  }
}
