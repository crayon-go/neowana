import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/lang.dart';
import 'package:neowana/data/content/lucky_pool.dart';

final _hangul = RegExp('[가-힣]');

Map<String, List<String>> _lists() => {
  'luckyColors': [for (final c in luckyColors) c.name],
  'luckyDirections': luckyDirections,
  'luckyItems': luckyItems,
  'luckyFoods': luckyFoods,
  'timeSlots': timeSlots,
  'timeSlotCopy': timeSlotCopy,
  'dailyAdvice': dailyAdvice,
};

/// 행운 풀: 일본어판이 한국어판과 같은 모양인지(시드로 n번째를 뽑는다).
void main() {
  tearDown(() => applyLang(AppLang.ko));

  test('일본어 행운 풀은 한국어와 목록 길이가 같고 한글·빈칸·중복이 없다', () {
    L.current = AppLang.ko;
    final ko = _lists();
    final koHex = [for (final c in luckyColors) c.hex];
    applyLang(AppLang.ja);
    final ja = _lists();

    expect(ja.keys.toSet(), ko.keys.toSet());
    for (final name in ko.keys) {
      final k = ko[name]!;
      final j = ja[name]!;
      expect(j, isNot(k), reason: name);
      expect(j.length, k.length, reason: name);
      expect(j.toSet(), hasLength(j.length), reason: '$name 중복');
      for (final s in j) {
        expect(s.trim(), isNotEmpty, reason: name);
        expect(s, isNot(contains(_hangul)), reason: s);
      }
    }
    // 같은 자리의 색은 같은 색이다.
    expect([for (final c in luckyColors) c.hex], koHex);
  });

  test('일본어 시간대 이름도 공백 앞이 이름이다', () {
    applyLang(AppLang.ja);
    expect([for (final s in timeSlots) s.split(' ').first],
        ['朝', '午前', '午後', '夕方', '夜']);
  });

  test('한국어일 때는 원문 그대로다', () {
    L.current = AppLang.ko;
    expect(luckyColors.first.name, '연분홍');
    expect(timeSlots.first, '아침 (6시~9시)');
    expect(dailyAdvice.last, '말을 아껴서 후회한 적은 생각보다 적습니다.');
  });
}
