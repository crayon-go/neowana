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
import 'package:neowana/widgets/inyeon_map_view.dart';
import 'package:neowana/widgets/ohaeng_character.dart';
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
          name: ['김서연', '박도윤', '우리 가족의 아주 긴 이름을 가진 김수빈', '이하준', '정지우'][i % 5] +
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
    await (FontLoader('MaterialIcons')
          ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
        .load();
  });

  Future<void> open(
    WidgetTester tester,
    List<MapNode> nodes, {
    double width = 390,
    double scale = 1,
    ValueChanged<MapNode>? onTap,
  }) async {
    tester.view
      ..physicalSize = Size(width, 844)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: InyeonTheme.build(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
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
              onTapNode: onTap ?? (_) {}),
        ),
      ),
    ));
  }

  for (final count in [0, 5, 14]) {
    testWidgets('first frame $count people is complete and static',
        (tester) async {
      final nodes = _nodes(count);
      await open(tester, nodes);
      expect(tester.takeException(), isNull);
      await expectLater(find.byKey(const ValueKey('capture-map')),
          matchesGoldenFile('$_goldens/inyeon_map_$count.png'));
      expect(find.byType(EnergyFlow), findsNothing);
      expect(find.byType(OhaengCharacter), findsNothing);
      expect(find.byType(TweenAnimationBuilder<double>), findsNothing);
      expect(
          find.byType(RelationMap), count > 12 ? findsNothing : findsOneWidget);
      for (final node in nodes) {
        expect(find.text(node.displayName), findsOneWidget);
      }
      for (final sector in RelationSector.values) {
        expect(find.text(sector.title), findsOneWidget);
      }
      await tester.pump(const Duration(seconds: 2));
      await expectLater(find.byKey(const ValueKey('capture-map')),
          matchesGoldenFile('$_goldens/inyeon_map_$count.png'));
    });
  }

  for (final spec in [(320.0, 1.0), (390.0, 1.1), (320.0, 2.0)]) {
    testWidgets(
        'fallback ${spec.$1} text ${spec.$2} retains full scaled names and actions',
        (tester) async {
      final nodes = _nodes(14);
      MapNode? tapped;
      await open(tester, nodes,
          width: spec.$1, scale: spec.$2, onTap: (node) => tapped = node);
      expect(find.byType(RelationMap), findsNothing);
      for (final node in nodes) {
        final target = find.byKey(ValueKey('inyeon-person-${node.id}'));
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        final name = tester.widget<Text>(find.text(node.displayName));
        expect(name.maxLines, isNull);
        expect(name.overflow, isNull);
        final paragraph =
            tester.renderObject<RenderParagraph>(find.text(node.displayName));
        expect(paragraph.textScaler.scale(16), 16 * spec.$2);
        expect(paragraph.didExceedMaxLines, isFalse);
        expect(tester.getSize(target).height, greaterThanOrEqualTo(48));
        expect(tester.getSize(target).width, greaterThanOrEqualTo(48));
        await tester.tap(find.text(node.displayName));
        expect(tapped, same(node));
        expect(tester.takeException(), isNull);
      }
    });
  }

  testWidgets('five-node graph is decorative; list alone exposes actions',
      (tester) async {
    final semantics = tester.ensureSemantics();
    final nodes = _nodes(5);
    MapNode? tapped;
    await open(tester, nodes, onTap: (node) => tapped = node);
    final graph = find.byType(RelationMap);
    expect(tester.widget<RelationMap>(graph).minimal, isTrue);
    expect(find.descendant(of: graph, matching: find.byType(GestureDetector)),
        findsNothing);
    expect(find.descendant(of: graph, matching: find.byType(ExcludeSemantics)),
        findsOneWidget);
    for (var i = 0; i < nodes.length; i++) {
      expect(find.byKey(ValueKey('map-marker-${nodes[i].id}')), findsOneWidget);
    }
    final target = find.byKey(ValueKey('inyeon-person-${nodes.first.id}'));
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    expect(
        tester.getSemantics(target),
        matchesSemantics(
          label: '1.\n${nodes.first.displayName}\n의견을 구하며 시작하기',
          hasTapAction: true,
          hasFocusAction: true,
          isFocusable: true,
          isButton: true,
        ));
    await tester.tap(target);
    expect(tapped, same(nodes.first));
    semantics.dispose();
  });

  for (final spec in [(320.0, 1.0), (390.0, 1.1), (390.0, 2.0)]) {
    testWidgets('readability alone hides a five-person graph at $spec',
        (tester) async {
      await open(tester, _nodes(5), width: spec.$1, scale: spec.$2);
      expect(find.byType(RelationMap), findsNothing);
      expect(find.textContaining(spec.$2 > 1 ? '큰 글자에서는' : '좁은 화면에서는'),
          findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('narrow 2x first frame and full long-name list', (tester) async {
    final nodes = _nodes(14);
    await open(tester, nodes, width: 320, scale: 2);
    await expectLater(find.byKey(const ValueKey('capture-map')),
        matchesGoldenFile('$_goldens/inyeon_map_narrow_2x.png'));
    await tester
        .ensureVisible(find.byKey(ValueKey('inyeon-person-${nodes[2].id}')));
    await tester.pumpAndSettle();
    await expectLater(find.byKey(const ValueKey('capture-map')),
        matchesGoldenFile('$_goldens/inyeon_map_narrow_2x_list.png'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('minimal standalone rendering has no glow or animation',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: InyeonTheme.build(),
      home: Scaffold(
          body: RelationMap(
              centerLabel: '나',
              centerCard: _card,
              nodes: _nodes(5),
              onTapNode: (_) {},
              minimal: true)),
    ));
    await tester.pumpAndSettle();
    final graph = find.byType(RelationMap);
    for (final box in tester.widgetList<Container>(
        find.descendant(of: graph, matching: find.byType(Container)))) {
      if (box.decoration case final BoxDecoration decoration) {
        expect(decoration.boxShadow, isNull);
      }
    }
    expect(find.byType(EnergyFlow), findsNothing);
    expect(find.byType(OhaengCharacter), findsNothing);
    expect(tester.binding.transientCallbackCount, 0);
    expect(tester.takeException(), isNull);
  });
}
