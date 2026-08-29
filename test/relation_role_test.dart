import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/data/content/relation_text.dart' as text;
import 'package:neowana/data/relation_role.dart';
import 'package:neowana/data/saju.dart';
import 'package:neowana/data/saju_card.dart';

void main() {
  SajuCard card(Gan gan, Zhi yearZhi, {String name = '사람'}) => SajuCard(
        name: name,
        gan: gan,
        yearZhi: yearZhi,
        elementCounts: const [2, 2, 2, 1, 1],
      );

  group('RelationSector', () {
    test('오행 방향 관계가 섹터를 정한다', () {
      // 나=목. 수생목 → 귀인, 목생화 → 내가 돕는, 목극토 → 주도,
      // 금극목 → 단련, 목·목 → 동료.
      expect(RelationSector.of(Ohaeng.wood, Ohaeng.water),
          RelationSector.benefactor);
      expect(
          RelationSector.of(Ohaeng.wood, Ohaeng.fire), RelationSector.nurture);
      expect(RelationSector.of(Ohaeng.wood, Ohaeng.earth),
          RelationSector.drive);
      expect(RelationSector.of(Ohaeng.wood, Ohaeng.metal),
          RelationSector.challenge);
      expect(RelationSector.of(Ohaeng.wood, Ohaeng.wood), RelationSector.peer);
    });

    test('반대편에서 보면 방향이 뒤집힌다(의도적 비대칭)', () {
      for (final a in Ohaeng.values) {
        for (final b in Ohaeng.values) {
          final ab = RelationSector.of(a, b);
          final ba = RelationSector.of(b, a);
          switch (ab) {
            case RelationSector.benefactor:
              expect(ba, RelationSector.nurture);
            case RelationSector.nurture:
              expect(ba, RelationSector.benefactor);
            case RelationSector.drive:
              expect(ba, RelationSector.challenge);
            case RelationSector.challenge:
              expect(ba, RelationSector.drive);
            case RelationSector.peer:
              expect(ba, RelationSector.peer);
          }
        }
      }
    });
  });

  group('DayAspect', () {
    test('모든 오행 조합이 빠짐없이 분류된다', () {
      for (final day in Ohaeng.values) {
        for (final them in Ohaeng.values) {
          expect(() => DayAspect.of(day, them), returnsNormally);
        }
      }
    });

    test('분류가 상생·상극 방향을 따른다', () {
      // 일진=화. 화생토 → boosts, 화·화 → matches, 화극금 → presses,
      // 목생화 → drains, 수극화 → defies.
      expect(DayAspect.of(Ohaeng.fire, Ohaeng.earth), DayAspect.boosts);
      expect(DayAspect.of(Ohaeng.fire, Ohaeng.fire), DayAspect.matches);
      expect(DayAspect.of(Ohaeng.fire, Ohaeng.metal), DayAspect.presses);
      expect(DayAspect.of(Ohaeng.fire, Ohaeng.wood), DayAspect.drains);
      expect(DayAspect.of(Ohaeng.fire, Ohaeng.water), DayAspect.defies);
    });
  });

  group('문안 테이블', () {
    test('모든 섹터×일진 관계에 라벨이 있다', () {
      for (final sector in RelationSector.values) {
        expect(text.sectorTitle[sector], isNotNull);
        expect(text.cautionRoleLabel[sector], isNotNull);
        expect(text.roleLinePool[sector], isNotEmpty);
        for (final aspect in DayAspect.values) {
          expect(text.roleLabel[sector]![aspect], isNotNull,
              reason: '$sector/$aspect');
        }
      }
      expect(text.cautionLinePool, isNotEmpty);
    });
  });

  group('dailyRelationOf', () {
    final me = card(Gan.gap, Zhi.ja, name: '나'); // 갑목 · 자(쥐)
    final date = DateTime(2026, 8, 29);

    test('같은 입력이면 항상 같은 결과가 나온다', () {
      final other = card(Gan.im, Zhi.jin, name: '상대'); // 임수 → 나를 생
      final a = dailyRelationOf(
          me: me, other: other, pairKey: 'u1_u2', date: date);
      final b = dailyRelationOf(
          me: me, other: other, pairKey: 'u1_u2', date: date);
      expect(a.sector, b.sector);
      expect(a.roleLabel, b.roleLabel);
      expect(a.line, b.line);
      expect(a.score, b.score);
    });

    test('섹터는 날짜가 바뀌어도 그대로, 역할 라벨은 결국 바뀐다', () {
      final other = card(Gan.im, Zhi.jin, name: '상대');
      final first = dailyRelationOf(
          me: me, other: other, pairKey: 'u1_u2', date: date);
      var labelChanged = false;
      for (var i = 1; i <= 10; i++) {
        final later = dailyRelationOf(
          me: me,
          other: other,
          pairKey: 'u1_u2',
          date: date.add(Duration(days: i)),
        );
        expect(later.sector, first.sector); // 방향은 원국 — 불변
        if (later.roleLabel != first.roleLabel) labelChanged = true;
      }
      // 일진 오행은 10일 안에 다섯 오행을 모두 지나므로 반드시 바뀐다.
      expect(labelChanged, isTrue);
    });

    test('충이면 주의 라벨로 덮어쓴다', () {
      // 자(쥐) vs 오(말) = 육충.
      final other = card(Gan.im, Zhi.oh, name: '상대');
      final r = dailyRelationOf(
          me: me, other: other, pairKey: 'u1_u2', date: date);
      expect(r.caution, isTrue);
      expect(r.roleLabel, text.cautionRoleLabel[r.sector]);
      expect(text.cautionLinePool, contains(r.line));
    });

    test('pairKey가 다르면 다른 문장이 나올 수 있다(시드 분리)', () {
      final other = card(Gan.im, Zhi.jin, name: '상대');
      final lines = <String>{};
      for (var i = 0; i < 20; i++) {
        lines.add(dailyRelationOf(
                me: me, other: other, pairKey: 'pair$i', date: date)
            .line);
      }
      expect(lines.length, greaterThan(1));
    });
  });

  group('relationDeepLinesOf', () {
    test('세 단락(오행·띠·보완)이 항상 나온다', () {
      final me = card(Gan.gap, Zhi.ja);
      final other = card(Gan.gyeong, Zhi.oh);
      final lines = relationDeepLinesOf(me, other);
      expect(lines.length, 3);
      for (final line in lines) {
        expect(line, isNotEmpty);
      }
    });
  });
}
