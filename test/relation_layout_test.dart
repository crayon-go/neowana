import 'dart:math' as math;

import 'dart:ui' show Offset, Rect;

import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/data/relation_role.dart';
import 'package:neowana/widgets/relation_layout.dart';

/// 지도에서 노드가 겹치는 것은 눈으로만 보이는 결함이라 실제로 오래 남아 있었다.
/// (14명일 때 10쌍이 40px 안에 겹쳐서 아래 노드는 탭도 안 됐다.)
/// 배치가 순수 함수로 나왔으니 여기서 못 박아둔다.
void main() {
  const rim = 164.0; // ListView 좌우 여백 16 + 폰 너비 360 기준

  List<MapPerson> people(int n, {RelationSector? forceSector}) {
    const sectors = RelationSector.values;
    return [
      for (var i = 0; i < n; i++)
        MapPerson(
          id: 'user$i',
          sector: forceSector ?? sectors[i % sectors.length],
          // 34~97 사이를 골고루 — 점수가 반지름을 정한다.
          score: 34 + (i * 7) % 64,
        ),
    ];
  }

  double gap(MapSpot a, MapSpot b) => math.sqrt(
    a.radius * a.radius +
        b.radius * b.radius -
        2 * a.radius * b.radius * math.cos(a.angle - b.angle),
  );

  group('노드 배치', () {
    test('몇 명이든 두 노드가 최소 간격보다 가깝지 않다', () {
      for (var n = 1; n <= 24; n++) {
        final layout = layoutRelationMap(people: people(n), rim: rim);
        for (var i = 0; i < layout.spots.length; i++) {
          for (var j = i + 1; j < layout.spots.length; j++) {
            final d = gap(layout.spots[i], layout.spots[j]);
            expect(
              d,
              greaterThanOrEqualTo(layout.minSeparation - 0.001),
              reason:
                  '$n명: ${layout.spots[i].id} × ${layout.spots[j].id} '
                  '거리 ${d.toStringAsFixed(1)} < ${layout.minSeparation}',
            );
          }
        }
      }
    });

    test('한 섹터에 몰려도 겹치지 않는다', () {
      // 오행이 치우친 사람은 한 방향에 지인이 다 모인다.
      for (final sector in RelationSector.values) {
        final layout = layoutRelationMap(
          people: people(12, forceSector: sector),
          rim: rim,
        );
        for (var i = 0; i < layout.spots.length; i++) {
          for (var j = i + 1; j < layout.spots.length; j++) {
            expect(
              gap(layout.spots[i], layout.spots[j]),
              greaterThanOrEqualTo(layout.minSeparation - 0.001),
              reason: '$sector 12명',
            );
          }
        }
        // 한 방향 72° 안에 열두 명이 다 들어갈 수는 없다. 다만 절반은 보여야
        // 지도라고 할 수 있고, 나머지는 아래 목록에서 본다.
        expect(layout.spots.length, greaterThanOrEqualTo(5), reason: '$sector');
        expect(
          layout.spots.length + layout.hidden.length,
          12,
          reason: '$sector — 아무도 사라지면 안 된다',
        );
      }
    });

    test('작은 화면에서도 겹치지 않는다', () {
      for (final r in [110.0, 130.0, 150.0, 190.0]) {
        final layout = layoutRelationMap(people: people(10), rim: r);
        for (var i = 0; i < layout.spots.length; i++) {
          for (var j = i + 1; j < layout.spots.length; j++) {
            expect(
              gap(layout.spots[i], layout.spots[j]),
              greaterThanOrEqualTo(layout.minSeparation - 0.001),
              reason: 'rim $r',
            );
          }
        }
      }
    });

    test('아무도 지도 밖으로 나가지 않고 중앙의 나와도 안 겹친다', () {
      final layout = layoutRelationMap(people: people(12), rim: rim);
      for (final spot in layout.spots) {
        expect(
          spot.radius + layout.chipWidth / 2,
          lessThanOrEqualTo(rim),
          reason: '${spot.id} 이름 라벨이 지도 밖으로',
        );
        // 중앙 '나' 아바타는 반지름 27.
        expect(
          spot.radius - layout.chipSize / 2,
          greaterThanOrEqualTo(27),
          reason: '${spot.id} 중앙과 겹침',
        );
      }
    });

    test('섹터(방향)는 절대 바뀌지 않는다', () {
      // 섹터는 원국이 정한 것이라 불변이다(D6). 자리가 없어도 옆으로 못 넘어간다.
      final input = people(20);
      final layout = layoutRelationMap(people: input, rim: rim);
      final sectorOf = {for (final p in input) p.id: p.sector};

      for (final spot in layout.spots) {
        final want = sectorAngleOf(sectorOf[spot.id]!);
        var diff = spot.angle - want;
        while (diff > math.pi) {
          diff -= 2 * math.pi;
        }
        while (diff < -math.pi) {
          diff += 2 * math.pi;
        }
        // 섹터 경계는 중심에서 36°.
        expect(
          diff.abs(),
          lessThan(36 * math.pi / 180),
          reason: '${spot.id}가 섹터 경계를 넘었다',
        );
      }
    });

    test('같은 입력이면 항상 같은 자리다', () {
      final a = layoutRelationMap(people: people(11), rim: rim);
      final b = layoutRelationMap(people: people(11), rim: rim);
      expect(a.spots.map((s) => s.id), b.spots.map((s) => s.id));
      for (var i = 0; i < a.spots.length; i++) {
        expect(a.spots[i].angle, b.spots[i].angle);
        expect(a.spots[i].radius, b.spots[i].radius);
      }
    });

    test('입력 순서가 달라도 같은 자리다', () {
      // Firestore 스트림이 오는 순서로 지도가 흔들리면 안 된다.
      final forward = layoutRelationMap(people: people(11), rim: rim);
      final backward = layoutRelationMap(
        people: people(11).reversed.toList(),
        rim: rim,
      );
      final byId = {for (final s in backward.spots) s.id: s};
      for (final s in forward.spots) {
        expect(byId[s.id]?.angle, s.angle, reason: s.id);
        expect(byId[s.id]?.radius, s.radius, reason: s.id);
      }
    });

    test('점수가 높으면 중심에 더 가깝다', () {
      // 섹터가 서로 달라 밀려날 일이 없는 경우 — 순서가 정확히 유지된다.
      final input = [
        for (var i = 0; i < RelationSector.values.length; i++)
          MapPerson(
            id: 'p$i',
            sector: RelationSector.values[i],
            score: 40 + i * 12,
          ),
      ];
      final layout = layoutRelationMap(people: input, rim: rim);
      final radiusOf = {for (final s in layout.spots) s.id: s.radius};
      for (var i = 0; i < input.length - 1; i++) {
        // 점수가 높은 쪽(뒤쪽)이 더 가까워야 한다.
        expect(
          radiusOf['p${i + 1}'],
          lessThan(radiusOf['p$i']!),
          reason: 'p${i + 1}(${input[i + 1].score}) vs p$i(${input[i].score})',
        );
      }
    });

    test('지도가 넘치면 점수가 낮은 사람부터 목록으로 밀린다', () {
      final input = people(20);
      final layout = layoutRelationMap(people: input, rim: rim);

      expect(layout.spots.length, lessThanOrEqualTo(maxVisibleNodes));
      expect(layout.spots.length + layout.hidden.length, input.length);

      final scoreOf = {for (final p in input) p.id: p.score};
      final shownLow = layout.spots.map((s) => scoreOf[s.id]!).reduce(math.min);
      final hiddenHigh = layout.hidden
          .map((id) => scoreOf[id]!)
          .reduce(math.max);
      // 자리가 없어 밀린 경우가 아니라면 숨은 사람의 점수가 더 낮다.
      expect(hiddenHigh, lessThanOrEqualTo(shownLow));
    });

    test('같은 사람이 두 번 들어와도 한 번만 그린다', () {
      final dup = [...people(4), ...people(4)];
      final layout = layoutRelationMap(people: dup, rim: rim);
      expect(layout.spots.map((s) => s.id).toSet(), hasLength(4));
      expect(layout.spots, hasLength(4));
      expect(layout.hidden, isEmpty);
    });

    test('사람이 많거나 한쪽에 몰리면 아바타가 작아진다', () {
      expect(chipSizeFor(1, 1), 40);
      expect(chipSizeFor(6, 2), 40);
      expect(chipSizeFor(7, 2), 34);
      expect(chipSizeFor(12, 3), 30);
      // 전체는 적어도 한 섹터에 몰렸으면 줄인다.
      expect(chipSizeFor(6, 4), 34);
      expect(chipSizeFor(6, 5), 30);
    });

    test('한 방향에 몰릴수록 더 많이 담긴다', () {
      // 원을 줄이는 보정이 실제로 효과가 있는지 — 40px로는 여섯 명 중 셋만 들어갔다.
      final layout = layoutRelationMap(
        people: people(6, forceSector: RelationSector.peer),
        rim: rim,
      );
      expect(layout.chipSize, 30);
      expect(layout.spots.length, greaterThanOrEqualTo(4));
    });
    test('중심각과 안쪽 고리를 바꿔도 섹터와 최소 반지름을 지킨다', () {
      const order = [
        RelationSector.benefactor,
        RelationSector.peer,
        RelationSector.nurture,
        RelationSector.drive,
        RelationSector.challenge,
      ];
      double angleOf(RelationSector s) =>
          -math.pi / 2 + order.indexOf(s) * 2 * math.pi / 5;
      final input = people(12);
      final layout = layoutRelationMap(
        people: input,
        rim: rim,
        angleOf: angleOf,
        minRadius: 90,
      );
      final sectorOf = {for (final p in input) p.id: p.sector};
      expect(layout.spots, isNotEmpty);
      for (final spot in layout.spots) {
        expect(spot.radius, greaterThanOrEqualTo(90 - 0.001));
        var diff = spot.angle - angleOf(sectorOf[spot.id]!);
        while (diff > math.pi) {
          diff -= 2 * math.pi;
        }
        while (diff < -math.pi) {
          diff += 2 * math.pi;
        }
        expect(diff.abs(), lessThan(36 * math.pi / 180));
      }
    });

    test('막힌 자리에는 노드 상자가 걸치지 않는다', () {
      // 위쪽 한가운데를 넓게 막으면 benefactor 사람들은 옆이나 안쪽으로 비켜야 한다.
      const wall = Rect.fromLTRB(-40, -rim, 40, -rim * 0.55);
      Rect box(double chip) =>
          Rect.fromLTRB(-chip / 2 - 6, -chip / 2, chip / 2 + 6, chip / 2 + 26);
      final input = people(6, forceSector: RelationSector.benefactor);
      final free = layoutRelationMap(people: input, rim: rim);
      expect(
        free.spots.any(
          (s) => wall.overlaps(
            box(free.chipSize).shift(Offset(s.offset.dx, s.offset.dy)),
          ),
        ),
        isTrue,
        reason: '막지 않으면 누군가는 그 자리에 앉아야 테스트가 의미 있다',
      );
      final layout = layoutRelationMap(
        people: input,
        rim: rim,
        blocked: const [wall],
        nodeBox: box,
      );
      expect(layout.spots.length + layout.hidden.length, input.length);
      for (final s in layout.spots) {
        expect(
          wall.overlaps(
            box(layout.chipSize).shift(Offset(s.offset.dx, s.offset.dy)),
          ),
          isFalse,
          reason: s.id,
        );
      }
    });
  });

  group('이웃과의 간격', () {
    test('얼굴과 이름표 칸이 이웃과 (여백 6px만 빼고) 겹치지 않는다', () {
      const half = 56.0 / 2;
      Rect boxOf(double chip) =>
          Rect.fromLTRB(-half, -chip / 2, half, chip / 2 + 26);
      const bounds = Rect.fromLTWH(-175, -215, 350, 420);
      // 한 방향에 셋 이상 몰리면 자리가 모자라 조금 겹치더라도 보이게 둔다(아래 테스트).
      // 여유가 있을 때는 겹치지 않아야 한다.
      for (final (n, sector) in <(int, RelationSector?)>[
        for (var n = 2; n <= 7; n++) (n, null),
        for (final s in RelationSector.values) (2, s),
      ]) {
        {
          final layout = layoutRelationMap(
            people: people(n, forceSector: sector),
            rim: 184,
            minRadius: 112,
            byScore: false,
            nodeBox: boxOf,
            bounds: bounds,
          );
          final cores = [
            for (final s in layout.spots)
              boxOf(layout.chipSize)
                  .deflate(6)
                  .shift(
                    Offset(
                      s.radius * math.cos(s.angle),
                      s.radius * math.sin(s.angle),
                    ),
                  ),
          ];
          for (var i = 0; i < cores.length; i++) {
            for (var j = i + 1; j < cores.length; j++) {
              expect(
                cores[i].overlaps(cores[j]),
                isFalse,
                reason: 'n=$n sector=$sector $i,$j',
              );
            }
          }
        }
      }
    });

    test('칸 겹침을 따져도 여러 방향에 나뉜 12명은 다 보인다', () {
      const half = 56.0 / 2;
      final layout = layoutRelationMap(
        people: people(12),
        rim: 184,
        minRadius: 112,
        byScore: false,
        nodeBox: (chip) => Rect.fromLTRB(-half, -chip / 2, half, chip / 2 + 26),
        bounds: const Rect.fromLTWH(-175, -215, 350, 420),
      );
      expect(layout.hidden, isEmpty);
    });
  });

  group('흩뿌리기(byScore: false)', () {
    const bounds = Rect.fromLTRB(-175, -210, 175, 200);
    Rect box(double chip) {
      final half = math.max(chip + 12, 56.0) / 2;
      return Rect.fromLTRB(-half, -chip / 2, half, chip / 2 + 26);
    }

    MapLayout scatter(List<MapPerson> input) => layoutRelationMap(
      people: input,
      rim: rim,
      minRadius: 112,
      byScore: false,
      bounds: bounds,
      nodeBox: box,
    );

    test('점수가 바뀌어도 자리는 그대로다', () {
      final today = people(10);
      final tomorrow = [
        for (final p in today)
          MapPerson(id: p.id, sector: p.sector, score: 131 - p.score),
      ];
      final a = {for (final s in scatter(today).spots) s.id: s};
      final b = {for (final s in scatter(tomorrow).spots) s.id: s};
      expect(b.keys.toSet(), a.keys.toSet());
      for (final id in a.keys) {
        expect(b[id]!.radius, closeTo(a[id]!.radius, 1e-9), reason: id);
        expect(b[id]!.angle, closeTo(a[id]!.angle, 1e-9), reason: id);
      }
    });

    test('몇 명이든 카드 안에, 서로 안 겹치게 놓인다', () {
      for (var n = 1; n <= 24; n++) {
        final layout = scatter(people(n));
        for (final s in layout.spots) {
          final b = box(
            layout.chipSize,
          ).shift(Offset(s.offset.dx, s.offset.dy));
          expect(
            b.left >= bounds.left &&
                b.top >= bounds.top &&
                b.right <= bounds.right &&
                b.bottom <= bounds.bottom,
            isTrue,
            reason: '$n명: ${s.id} $b',
          );
          expect(s.radius, greaterThanOrEqualTo(112 - 0.001));
        }
        for (var i = 0; i < layout.spots.length; i++) {
          for (var j = i + 1; j < layout.spots.length; j++) {
            expect(
              gap(layout.spots[i], layout.spots[j]),
              greaterThanOrEqualTo(layout.minSeparation - 0.001),
            );
          }
        }
      }
    });

    test('구역 바깥쪽까지 넓게 쓴다', () {
      // 점수 방식의 바깥 한계(rim의 80%)보다 멀리 가는 사람이 방향마다 있어야 한다.
      final layout = scatter(people(10));
      final sectorOf = {for (final p in people(10)) p.id: p.sector};
      for (final sector in RelationSector.values) {
        final radii = [
          for (final s in layout.spots)
            if (sectorOf[s.id] == sector) s.radius,
        ];
        expect(radii, hasLength(2), reason: sector.name);
        expect(
          radii.reduce(math.max),
          greaterThan(rim * 0.8),
          reason: sector.name,
        );
        expect(
          radii.reduce(math.max) - radii.reduce(math.min),
          greaterThan(20),
          reason: '${sector.name} 한 고리에 몰리지 않는다',
        );
      }
    });
  });
}
