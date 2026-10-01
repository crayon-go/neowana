import 'dart:math' as math;
import 'dart:ui' show Offset, Rect;

import '../core/seed.dart';
import '../data/relation_role.dart';

/// 인연 지도의 노드 배치 계산. 위젯에서 분리해둔 이유는 하나다 —
/// **겹침은 눈으로만 보이고 테스트로는 안 보이는 종류의 결함**이라,
/// 순수 함수로 빼놓아야 "사람이 n명일 때 두 원이 겹치지 않는다"를
/// 테스트로 못 박을 수 있다.
///
/// 지키는 규칙:
/// - 섹터(방향)는 원국이 정한 것이라 **절대 바뀌지 않는다**(D6). 자리가 없어도
///   옆 섹터로 밀어내지 않고, 지도에서 빼서 아래 목록으로 넘긴다.
/// - 기본(`byScore`)은 중심에서 가까울수록 오늘 궁합이 좋다. 별자리 지도는
///   거리에 뜻을 싣지 않고 구역을 넓게 쓴다. 어느 쪽이든 겹침을 피할 때는
///   **원래 자리에서 가장 조금 움직이는 후보**를 먼저 고른다.
/// - 같은 사람은 앱을 다시 켜도 같은 자리에 있다(id 해시 기반, 난수 없음).

/// 배치에 필요한 최소 정보. `MapNode`를 그대로 받지 않는 건
/// 이 파일이 위젯·Firestore 타입에 묶이지 않게 하려는 것이다.
class MapPerson {
  const MapPerson({
    required this.id,
    required this.sector,
    required this.score,
  });

  final String id;
  final RelationSector sector;
  final int score;
}

/// 배치 결과 한 자리. 각도는 라디안(12시 방향 기준 시계방향), 반지름은 픽셀.
class MapSpot {
  const MapSpot({required this.id, required this.angle, required this.radius});

  final String id;
  final double angle;
  final double radius;

  /// 지도 중심을 원점으로 한 좌표.
  ({double dx, double dy}) get offset =>
      (dx: radius * math.cos(angle), dy: radius * math.sin(angle));
}

class MapLayout {
  const MapLayout({
    required this.spots,
    required this.hidden,
    required this.chipSize,
  });

  /// 지도에 올라간 사람들. 점수 높은 순(흩뿌리기면 id 해시 순).
  final List<MapSpot> spots;

  /// 자리가 없어 지도에서 빠진 사람들의 id. 화면에서는 "나머지 N명은
  /// 아래 목록에서"로 안내하고, 목록에는 전원이 그대로 남는다.
  final List<String> hidden;

  /// 아바타 원의 지름. 사람이 많으면 줄여서 더 많이 담는다.
  final double chipSize;

  /// 이름 라벨을 포함한 칩 전체 폭. 원이 안 겹쳐도 이름이 겹치면
  /// 지도가 지저분해 보이므로 라벨 폭까지 [minSeparation]에 넣는다.
  double get chipWidth => chipSize + 12;

  /// 두 아바타 중심 사이에 최소한 이만큼은 떨어져 있어야 한다.
  double get minSeparation => chipSize + 14;
}

/// 섹터 중심각(라디안). 12시 방향부터 시계방향, enum 선언 순서.
double sectorAngleOf(RelationSector sector) =>
    -math.pi / 2 + sector.index * 2 * math.pi / RelationSector.values.length;

/// 섹터 폭은 72°다. 기본은 가운데 56°만 쓴다 — 경계선에 걸치면 어느
/// 방향인지 모호해진다. 한 섹터에 다섯 명 넘게 몰리면 68°까지 벌리는데,
/// 경계선(±36°)은 넘지 않으니 방향을 잘못 읽을 일은 없다.
const _halfSpread = 28 * math.pi / 180;
const _halfSpreadWide = 34 * math.pi / 180;
const _crowdedSector = 5;

/// 지도에 올리는 최대 인원. 겹치지 않게 놓을 수는 있어도 이보다 많아지면
/// 폰 화면에서 읽을 수가 없다. 넘치는 사람은 아래 목록에서 본다.
const maxVisibleNodes = 12;

/// 아바타 원의 지름. 사람이 많으면 줄여서 더 많이 담는다.
/// [total]은 지도에 올릴 인원, [busiest]는 그중 한 섹터에 가장 많이 몰린 인원.
///
/// 전체가 여섯 명이어도 넷이 같은 방향이면 40px로는 그 섹터에 안 들어간다.
/// 섹터는 원국이 정한 것이라 못 바꾸니(D6) 원을 줄이는 게 유일한 수단이다.
double chipSizeFor(int total, int busiest) {
  final byTotal = total <= 6
      ? 40.0
      : total <= 10
      ? 34.0
      : 30.0;
  final byCrowd = busiest >= 5
      ? 30.0
      : busiest >= 4
      ? 34.0
      : 40.0;
  return math.min(byTotal, byCrowd);
}

/// 점수 → 반지름. 점수가 높을수록 중심(나)에 가깝다.
double _preferredRadius(int score, double rMin, double rMax) {
  final t = ((97 - score) / 63.0).clamp(0.0, 1.0);
  return rMin + t * (rMax - rMin);
}

/// 극좌표 두 점 사이 거리.
double _distance(double r1, double a1, double r2, double a2) {
  final d = r1 * r1 + r2 * r2 - 2 * r1 * r2 * math.cos(a1 - a2);
  return d <= 0 ? 0 : math.sqrt(d);
}

/// 노드 자리를 정한다. 같은 입력이면 항상 같은 결과다.
///
/// [rim]은 지도 반지름(픽셀). 점수 높은 사람부터 원하는 자리에 놓고,
/// 이미 놓인 노드와 겹치면 **섹터 안에서** 각도 → 반지름 순으로 조금씩
/// 옮겨 빈자리를 찾는다. 그래도 못 찾으면 [MapLayout.hidden]으로 넘긴다.
///
/// [angleOf]로 섹터 중심각을 바꿀 수 있다(서로 72° 간격을 유지할 것).
/// [minRadius]는 중앙 그림이 커서 기본 안쪽 고리로는 겹칠 때 쓴다.
/// [blocked]는 노드가 덮으면 안 되는 자리(중심 원점 좌표), [nodeBox]는
/// 원 지름을 받아 노드 중심 기준으로 이름표까지 포함한 사각형을 돌려준다.
/// [bounds]가 있으면 노드 사각형이 그 안(중심 원점 좌표)에 있어야 한다.
///
/// [byScore]가 false면 거리는 점수와 무관하다. 방향 구역마다 사람을 고르게
/// 나눠, 안쪽 고리부터 [bounds]·[blocked]가 허락하는 가장 바깥까지 넓게 쓴다.
MapLayout layoutRelationMap({
  required List<MapPerson> people,
  required double rim,
  double Function(RelationSector sector) angleOf = sectorAngleOf,
  double? minRadius,
  List<Rect> blocked = const [],
  Rect Function(double chipSize)? nodeBox,
  Rect? bounds,
  bool byScore = true,
}) {
  // id가 겹치면 뒤엣것은 버린다 — 같은 사람을 두 번 그리는 쪽이 더 나쁘다.
  final unique = <MapPerson>[];
  final seen = <String>{};
  for (final p in people) {
    if (seen.add(p.id)) unique.add(p);
  }

  // 점수 높은 순. 같은 점수면 id 순 — 순서가 흔들리면 자리도 흔들린다.
  final sorted = [...unique]
    ..sort((a, b) {
      final byScore = b.score.compareTo(a.score);
      return byScore != 0 ? byScore : a.id.compareTo(b.id);
    });

  final visible = sorted.take(maxVisibleNodes).toList();
  final spots = <MapSpot>[];
  final hidden = [for (final p in sorted.skip(maxVisibleNodes)) p.id];

  // 섹터별 인원 — 몰린 섹터는 원을 줄이고 각도를 조금 더 벌려준다.
  final perSector = <RelationSector, int>{};
  for (final p in visible) {
    perSector[p.sector] = (perSector[p.sector] ?? 0) + 1;
  }
  final busiest = perSector.values.isEmpty
      ? 0
      : perSector.values.reduce(math.max);

  final chip = chipSizeFor(visible.length, busiest);
  final minSep = MapLayout(
    spots: const [],
    hidden: const [],
    chipSize: chip,
  ).minSeparation;
  final box = nodeBox?.call(chip);

  // 가장 안쪽 고리는 중앙의 '나'(반지름 27)와 겹치지 않아야 한다.
  final rMin = math.max(rim * 0.34, minRadius ?? chip / 2 + 31);
  // 가장 바깥은 이름 라벨까지 지도 안에 들어오는 선.
  final rMax = math.max(rMin, rim * 0.80);

  bool fits(double radius, double angle) {
    if (box == null) return true;
    final b = box.shift(
      Offset(radius * math.cos(angle), radius * math.sin(angle)),
    );
    if (bounds != null &&
        (b.left < bounds.left ||
            b.top < bounds.top ||
            b.right > bounds.right ||
            b.bottom > bounds.bottom)) {
      return false;
    }
    return blocked.every((r) => !r.overlaps(b));
  }

  // 칸 가장자리는 여백이라 조금(6px) 겹치는 건 봐준다. 그래야 한 방향에 몰려도 다 보인다.
  const neighbourSlack = 6.0;
  // 얼굴과 이름표를 합친 칸이 이미 앉은 이웃의 칸과 겹치지 않는지. 중심 사이 거리만
  // 보면 위아래로 가까운 둘의 이름표가 서로의 얼굴을 덮는다.
  bool clearOfNeighbours(double radius, double angle) {
    if (box == null) return true;
    final core = box.deflate(neighbourSlack);
    final mine = core.shift(
      Offset(radius * math.cos(angle), radius * math.sin(angle)),
    );
    return spots.every(
      (s) => !core
          .shift(
            Offset(s.radius * math.cos(s.angle), s.radius * math.sin(s.angle)),
          )
          .overlaps(mine),
    );
  }

  // 흩뿌릴 때: 구역 가운데 선을 따라 막히기 직전까지가 그 방향의 바깥 끝이다.
  final reach = <RelationSector, double>{};
  // 구역 안 순서. 점수가 아니라 id로 정해야 매일 자리가 흔들리지 않는다.
  final order = <String, ({int k, int n})>{};
  if (!byScore) {
    final canGrow = box != null && bounds != null;
    for (final sector in RelationSector.values) {
      final a = angleOf(sector);
      var r = rMin;
      while (canGrow && r + 2 <= rim * 2 && fits(r + 2, a)) {
        r += 2;
      }
      reach[sector] = canGrow ? r : rMax;
      final group =
          [
            for (final p in visible)
              if (p.sector == sector) p,
          ]..sort((x, y) {
            final byHash = Seed.hashOf(x.id).compareTo(Seed.hashOf(y.id));
            return byHash != 0 ? byHash : x.id.compareTo(y.id);
          });
      for (var k = 0; k < group.length; k++) {
        order[group[k].id] = (k: k, n: group.length);
      }
    }
  }

  // 흩뿌릴 때는 먼저 앉는 순서도 점수와 무관해야 매일 자리가 그대로다.
  final seating = byScore
      ? visible
      : ([...visible]..sort((x, y) {
          final byHash = Seed.hashOf(x.id).compareTo(Seed.hashOf(y.id));
          return byHash != 0 ? byHash : x.id.compareTo(y.id);
        }));
  for (final person in seating) {
    final hash = Seed.hashOf(person.id);
    final center = angleOf(person.sector);
    final spread = (perSector[person.sector] ?? 0) > _crowdedSector
        ? _halfSpreadWide
        : _halfSpread;
    final outer = reach[person.sector] ?? rMax;
    final double wantAngle;
    final double wantRadius;
    if (byScore) {
      final frac = (hash % 1000) / 999.0;
      wantAngle = center + (frac * 2 - 1) * spread;
      wantRadius = _preferredRadius(person.score, rMin, rMax);
    } else {
      // 넓이가 고르게 나뉘도록 반지름은 제곱으로, 각도는 황금비로 엇갈린다.
      final (:k, :n) = order[person.id]!;
      final u = (k + 0.5) / n;
      final v = (0.5 + k * 0.618034) % 1;
      wantAngle = center + (v * 2 - 1) * spread * 0.9;
      wantRadius = math.sqrt(rMin * rMin + u * (outer * outer - rMin * rMin));
    }
    // 어느 쪽으로 먼저 비켜볼지도 id로 정한다. 한 방향만 쓰면
    // 밀려난 노드가 죄다 섹터 한쪽 끝에 쌓인다.
    final firstSign = hash.isEven ? 1 : -1;

    // 이웃 칸과 안 겹치는 자리를 먼저 찾고, 없으면 예전처럼 중심 간격만 지킨다 —
    // 겹침을 피하려고 사람을 목록으로 보내는 것보다 조금 겹쳐도 보이는 게 낫다.
    MapSpot? search(bool strict) {
      MapSpot? placed;
      // 반지름은 점수를 뜻하니 되도록 안 건드린다 — 각도를 다 시도한 뒤에 옮긴다.
      for (var ri = 0; placed == null && ri * 6 <= outer - rMin; ri++) {
        for (final rs in ri == 0 ? const [0] : [firstSign, -firstSign]) {
          final radius = wantRadius + rs * ri * 6;
          if (radius < rMin - 0.001 || radius > outer + 0.001) continue;

          for (var ai = 0; ai <= 17; ai++) {
            for (final asign in ai == 0 ? const [0] : [firstSign, -firstSign]) {
              final angle = wantAngle + asign * ai * (2 * math.pi / 180);
              if ((angle - center).abs() > spread + 1e-9) continue;

              final free =
                  spots.every(
                    (s) => _distance(radius, angle, s.radius, s.angle) >= minSep,
                  ) &&
                  fits(radius, angle) &&
                  (!strict || clearOfNeighbours(radius, angle));
              if (free) {
                placed = MapSpot(id: person.id, angle: angle, radius: radius);
                break;
              }
            }
            if (placed != null) break;
          }
          if (placed != null) break;
        }
      }
      return placed;
    }

    final placed = search(true) ?? search(false);

    if (placed != null) {
      spots.add(placed);
    } else {
      hidden.add(person.id);
    }
  }

  return MapLayout(spots: spots, hidden: hidden, chipSize: chip);
}
