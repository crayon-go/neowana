import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/seed.dart';
import 'package:neowana/data/content/copy_pool.dart';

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
}
