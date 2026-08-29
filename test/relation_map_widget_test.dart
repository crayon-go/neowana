import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/theme.dart';
import 'package:neowana/data/relation_role.dart';
import 'package:neowana/data/saju.dart';
import 'package:neowana/data/saju_card.dart';
import 'package:neowana/widgets/relation_map.dart';

void main() {
  SajuCard card(String name, Gan gan, Zhi zhi) => SajuCard(
        name: name,
        gan: gan,
        yearZhi: zhi,
        elementCounts: const [2, 2, 2, 1, 1],
      );

  final me = card('나', Gan.gap, Zhi.ja);
  final date = DateTime(2026, 8, 29);

  MapNode node(String id, String name, Gan gan, Zhi zhi,
      {bool isContact = false}) {
    final other = card(name, gan, zhi);
    return MapNode(
      id: id,
      name: name,
      card: other,
      relation:
          dailyRelationOf(me: me, other: other, pairKey: id, date: date),
      isContact: isContact,
    );
  }

  // 다섯 섹터를 전부 채우는 다섯 명 — 배치·라벨·탭이 한 번에 검증된다.
  final nodes = [
    node('u1', '엄마', Gan.im, Zhi.jin), // 수생목 → 귀인
    node('u2', '동생', Gan.byeong, Zhi.oh), // 목생화 → 내가 돕는
    node('u3', '친구', Gan.eul, Zhi.mi), // 비견 → 동료
    node('u4', '동료', Gan.mu, Zhi.sul), // 목극토 → 주도
    node('c1', '지인', Gan.gyeong, Zhi.yu, isContact: true), // 금극목 → 단련
  ];

  Widget app(Widget child) => MaterialApp(
        theme: AppTheme.build(),
        home: Scaffold(body: Center(child: child)),
      );

  testWidgets('다섯 섹터의 노드가 전부 그려지고 이름이 보인다', (tester) async {
    await tester.pumpWidget(app(
      RelationMap(centerLabel: '나', nodes: nodes, onTapNode: (_) {}),
    ));
    await tester.pumpAndSettle(); // 진입 애니메이션 종료

    for (final n in nodes) {
      expect(find.text(n.name), findsOneWidget);
    }
    // 섹터 제목도 림에 그려진다.
    for (final sector in RelationSector.values) {
      expect(find.text(sector.title), findsOneWidget);
    }
  });

  testWidgets('노드를 탭하면 해당 노드가 콜백으로 온다', (tester) async {
    MapNode? tapped;
    await tester.pumpWidget(app(
      RelationMap(
          centerLabel: '나', nodes: nodes, onTapNode: (n) => tapped = n),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text('엄마'));
    expect(tapped?.id, 'u1');
  });

  testWidgets('빈 지도도 예외 없이 그려진다', (tester) async {
    await tester.pumpWidget(app(
      RelationMap(centerLabel: '', nodes: const [], onTapNode: (_) {}),
    ));
    await tester.pumpAndSettle();
    expect(find.text('나'), findsOneWidget); // 중앙 아바타 기본 라벨
  });
}
