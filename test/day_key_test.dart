import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/day_key.dart';

/// `dayKey`가 도입되기 전 `Prefs._dayKey`와 `Seed._day`에 각각 복사돼 있던 구현.
/// 이 문자열이 바뀌면 저장된 잠금·타로 기록이 무효가 되고 모든 운세 결과가
/// 달라지므로, 원본과 한 글자도 다르지 않은지 계속 감시한다.
String _legacyDayKey(DateTime d) =>
    '${d.year}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}';

void main() {
  group('dayKey', () {
    test('기존 구현과 완전히 동일한 문자열을 만든다', () {
      final samples = [
        DateTime(1930, 1, 1),
        DateTime(1954, 3, 21),
        DateTime(1995, 12, 31),
        DateTime(2026, 8, 22),
        DateTime(2026, 8, 22, 23, 59, 59),
        DateTime(2000, 2, 29),
        DateTime(2100, 10, 10),
      ];
      for (final d in samples) {
        expect(dayKey(d), _legacyDayKey(d));
      }
    });

    test('한 자리 월·일을 0으로 채운다', () {
      expect(dayKey(DateTime(2026, 8, 2)), '20260802');
      expect(dayKey(DateTime(2026, 12, 25)), '20261225');
    });

    test('시각은 키에 영향을 주지 않는다', () {
      expect(
        dayKey(DateTime(2026, 8, 22, 0, 0)),
        dayKey(DateTime(2026, 8, 22, 23, 59)),
      );
    });
  });

  group('parseDayKey', () {
    test('dayKey를 되돌린다', () {
      for (final d in [
        DateTime(1930, 1, 1),
        DateTime(1995, 12, 31),
        DateTime(2026, 8, 22),
      ]) {
        expect(parseDayKey(dayKey(d)), d);
      }
    });

    test('망가진 값에는 null을 준다', () {
      expect(parseDayKey(''), isNull);
      expect(parseDayKey('2026'), isNull);
      expect(parseDayKey('2026082'), isNull);
      expect(parseDayKey('2026aabb'), isNull);
      expect(parseDayKey('20261301'), isNull); // 13월
      expect(parseDayKey('20260800'), isNull); // 0일
    });
  });

  test('dayStart는 시각을 잘라낸다', () {
    expect(
      dayStart(DateTime(2026, 8, 22, 17, 42, 9, 123)),
      DateTime(2026, 8, 22),
    );
  });
}
