import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/seed.dart';
import 'package:neowana/data/content/copy_pool.dart';
import 'package:neowana/data/content/lucky_pool.dart';
import 'package:neowana/data/content/relation_text.dart';
import 'package:neowana/data/relation_role.dart';

/// 문장 풀은 앞으로 계속 늘어난다. 손으로 문장을 추가하다 보면
/// 등급 하나를 빼먹거나 같은 문장을 두 번 쓰기 쉬워서, 그것만 막아둔다.
void main() {
  const pools = <String, CopyByTier>{
    '총운': generalCopy,
    '애정운': loveCopy,
    '금전운': moneyCopy,
    '직장·학업운': workCopy,
    '건강운': healthCopy,
  };

  group('문장 풀', () {
    test('모든 카테고리가 모든 등급을 갖는다', () {
      for (final entry in pools.entries) {
        for (final tier in FortuneTier.values) {
          expect(
            entry.value[tier],
            isNotNull,
            reason: '${entry.key}에 $tier 문장이 없다',
          );
        }
      }
    });

    test('등급마다 open·tip이 10개 이상이다', () {
      for (final entry in pools.entries) {
        entry.value.forEach((tier, copy) {
          expect(
            copy.open.length,
            greaterThanOrEqualTo(10),
            reason: '${entry.key} $tier open',
          );
          expect(
            copy.tip.length,
            greaterThanOrEqualTo(10),
            reason: '${entry.key} $tier tip',
          );
        });
      }
    });

    test('같은 문장이 두 번 나오지 않는다', () {
      final seen = <String, String>{};
      for (final entry in pools.entries) {
        entry.value.forEach((tier, copy) {
          for (final line in [...copy.open, ...copy.tip]) {
            expect(
              seen[line],
              isNull,
              reason: '"$line"이 ${seen[line]}와 ${entry.key} $tier에 중복',
            );
            seen[line] = '${entry.key} $tier';
          }
        });
      }
    });

    test('모든 문장이 한 문장으로 끝난다', () {
      for (final entry in pools.entries) {
        entry.value.forEach((tier, copy) {
          for (final line in [...copy.open, ...copy.tip]) {
            expect(line.trim(), line, reason: '"$line" 앞뒤 공백');
            expect(line, endsWith('.'), reason: '"$line" 마침표 없음');
            // 두 문장을 한 항목에 넣으면 open+tip 조합이 네 문장이 된다.
            expect(
              line.substring(0, line.length - 1),
              isNot(contains('.')),
              reason: '"$line" 안에 문장이 둘 이상',
            );
          }
        });
      }
    });
  });

  group('행운 풀', () {
    test('뽑기 대상마다 최소 개수를 넘는다', () {
      // 색·아이템·음식은 매일 하나씩 노출된다. 12개면 2주 안에 다시 만난다.
      expect(luckyColors.length, greaterThanOrEqualTo(20));
      expect(luckyItems.length, greaterThanOrEqualTo(20));
      expect(luckyFoods.length, greaterThanOrEqualTo(20));
      expect(dailyAdvice.length, greaterThanOrEqualTo(20));
      // 시간대 문구는 세 슬롯에 비복원 추출로 배분된다 → 최소 3개.
      expect(timeSlotCopy.length, greaterThanOrEqualTo(timeSlots.length));
      expect(timeSlotCopy.length, greaterThanOrEqualTo(12));
    });

    test('같은 항목이 두 번 들어 있지 않다', () {
      expect(luckyColors.map((c) => c.name).toSet(), hasLength(luckyColors.length));
      expect(luckyColors.map((c) => c.hex).toSet(), hasLength(luckyColors.length));
      expect(luckyItems.toSet(), hasLength(luckyItems.length));
      expect(luckyFoods.toSet(), hasLength(luckyFoods.length));
      expect(luckyDirections.toSet(), hasLength(luckyDirections.length));
      expect(timeSlotCopy.toSet(), hasLength(timeSlotCopy.length));
      expect(dailyAdvice.toSet(), hasLength(dailyAdvice.length));
    });
  });

  group('인연 문장 풀', () {
    test('섹터마다 한 줄 문장이 8개 이상이다', () {
      for (final sector in RelationSector.values) {
        expect(
          roleLinePool[sector],
          isNotNull,
          reason: '$sector 문장 풀이 없다',
        );
        expect(
          roleLinePool[sector]!.length,
          greaterThanOrEqualTo(8),
          reason: '$sector',
        );
      }
      expect(cautionLinePool.length, greaterThanOrEqualTo(8));
    });

    test('한 줄 문장이 섹터를 넘어 중복되지 않는다', () {
      final seen = <String, String>{};
      for (final entry in roleLinePool.entries) {
        for (final line in entry.value) {
          expect(seen[line], isNull, reason: '"$line" 중복 (${seen[line]})');
          seen[line] = '${entry.key}';
        }
      }
      for (final line in cautionLinePool) {
        expect(seen[line], isNull, reason: '"$line" 중복 (${seen[line]})');
        seen[line] = 'caution';
      }
    });

    test('섹터·라벨 테이블이 비어 있지 않다', () {
      for (final sector in RelationSector.values) {
        expect(sectorTitle[sector], isNotNull, reason: '$sector 제목');
        expect(cautionRoleLabel[sector], isNotNull, reason: '$sector 주의 라벨');
        for (final aspect in DayAspect.values) {
          expect(
            roleLabel[sector]?[aspect],
            isNotNull,
            reason: '$sector × $aspect 라벨이 없다',
          );
        }
      }
    });
  });
}
