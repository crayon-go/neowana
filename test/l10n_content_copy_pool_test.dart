import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/lang.dart';
import 'package:neowana/core/seed.dart';
import 'package:neowana/data/content/copy_pool.dart';

final _hangul = RegExp('[가-힣]');

Map<String, CopyByTier> _pools() => {
  '총운': generalCopy,
  '애정운': loveCopy,
  '금전운': moneyCopy,
  '직장·학업운': workCopy,
  '건강운': healthCopy,
};

/// 등급별 문장 풀: 일본어판이 한국어판과 같은 모양인지(시드로 n번째를 뽑는다).
void main() {
  tearDown(() => applyLang(AppLang.ko));

  test('일본어 문장 풀은 한국어와 열쇠·목록 길이가 같고 한글·빈칸·중복이 없다', () {
    L.current = AppLang.ko;
    final ko = _pools();
    applyLang(AppLang.ja);
    final ja = _pools();

    final seen = <String>{};
    for (final name in ko.keys) {
      final k = ko[name]!;
      final j = ja[name]!;
      expect(identical(k, j), isFalse, reason: name);
      expect(j.keys.toSet(), k.keys.toSet(), reason: name);
      for (final tier in FortuneTier.values) {
        final kc = k[tier]!;
        final jc = j[tier]!;
        expect(jc.open.length, kc.open.length, reason: '$name $tier open');
        expect(jc.tip.length, kc.tip.length, reason: '$name $tier tip');
        for (final line in [...jc.open, ...jc.tip]) {
          expect(line.trim(), isNotEmpty, reason: '$name $tier');
          expect(line, isNot(contains(_hangul)), reason: line);
          // open+tip을 이어 붙이므로 항목 하나는 한 문장이다.
          expect(line, endsWith('。'), reason: line);
          expect(line.substring(0, line.length - 1), isNot(contains('。')),
              reason: line);
          expect(seen.add(line), isTrue, reason: '중복: $line');
        }
      }
    }
  });

  test('한국어일 때는 원문 그대로다', () {
    L.current = AppLang.ko;
    expect(generalCopy[FortuneTier.great]!.open.first, '막혀 있던 일이 풀리는 흐름입니다.');
    expect(healthCopy[FortuneTier.caution]!.tip.last, '한 가지 약속은 취소해도 됩니다.');
  });
}
