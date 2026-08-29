/// 날짜를 문자열 키로 바꾸는 단일 규칙.
///
/// 이 포맷은 `Prefs`의 저장 키와 `Seed`의 해시 입력에 동시에 쓰인다.
/// **한 글자라도 바뀌면 저장된 잠금·타로 기록이 전부 무효가 되고,
/// 모든 사용자의 운세 결과가 달라진다.** 절대 바꾸지 말 것.
///
/// (연도는 의도적으로 패딩하지 않는다 — 기존 저장 데이터와 호환을 유지한다.)
String dayKey(DateTime d) =>
    '${d.year}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}';

/// `dayKey`가 만든 문자열을 되돌린다. 형식이 어긋나면 null.
DateTime? parseDayKey(String key) {
  if (key.length < 8) return null;
  final day = int.tryParse(key.substring(key.length - 2));
  final month = int.tryParse(key.substring(key.length - 4, key.length - 2));
  final year = int.tryParse(key.substring(0, key.length - 4));
  if (year == null || month == null || day == null) return null;
  if (month < 1 || month > 12 || day < 1 || day > 31) return null;
  return DateTime(year, month, day);
}

/// 시각을 잘라낸 그 날의 00:00.
DateTime dayStart(DateTime d) => DateTime(d.year, d.month, d.day);
