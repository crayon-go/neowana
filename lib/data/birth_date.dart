import 'package:lunar/lunar.dart' as lc;

import '../core/lang.dart';

/// Calendar components, not an instant. Invalid persisted dates remain editable.
class BirthDate {
  const BirthDate(this.year, this.month, this.day);

  factory BirthDate.fromDateTime(DateTime date) =>
      BirthDate(date.year, date.month, date.day);

  /// Accept the old ISO timestamp without timezone conversion or normalization.
  factory BirthDate.parse(String value) {
    final match = RegExp(
      r'^(\d{4})-(\d{2})-(\d{2})(?:T([01]\d|2[0-3]):([0-5]\d):([0-5]\d)(?:\.\d{1,6})?(?:Z|[+-](?:[01]\d|2[0-3]):?[0-5]\d)?)?$',
    ).firstMatch(value);
    if (match == null || match.end != value.length) {
      throw FormatException(tr('생년월일 형식이 올바르지 않아요.'));
    }
    return BirthDate(
        int.parse(match[1]!), int.parse(match[2]!), int.parse(match[3]!));
  }

  final int year;
  final int month;
  final int day;

  // Same compact format as core/day_key.dart, without constructing a DateTime.
  String get dateKey =>
      '$year${month.toString().padLeft(2, '0')}${day.toString().padLeft(2, '0')}';
  String toIso8601String() =>
      '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';

  String? validationError({bool lunar = false, bool leapMonth = false}) {
    if (year < 1 || year > 9999) return tr('생년은 1년부터 9999년까지 입력해 주세요.');
    if (month < 1 || month > 12) return tr('생월은 1월부터 12월까지 입력해 주세요.');
    if (!lunar && leapMonth) return tr('윤달은 음력 생일에서만 선택할 수 있어요.');
    if (lunar) {
      final calendar = lc.LunarYear.fromYear(year);
      if (leapMonth && calendar.getLeapMonth() != month) {
        return tr('{year}년 음력 {month}월에는 윤달이 없어요.', {'year': year, 'month': month});
      }
      final days = calendar.getMonth(leapMonth ? -month : month)?.getDayCount();
      if (days == null || day < 1 || day > days) {
        return tr(
          '음력 {month}월은 {days}일까지 있어요. 생일을 다시 선택해 주세요.',
          {'month': month, 'days': days ?? 0},
        );
      }
    } else {
      final days = DateTime(year, month + 1, 0).day;
      if (day < 1 || day > days) {
        return tr(
          '양력 {month}월은 {days}일까지 있어요. 생일을 다시 선택해 주세요.',
          {'month': month, 'days': days},
        );
      }
    }
    return null;
  }

  DateTime toSolar({bool lunar = false, bool leapMonth = false}) {
    final error = validationError(lunar: lunar, leapMonth: leapMonth);
    if (error != null) throw FormatException(error);
    if (!lunar) return DateTime(year, month, day);
    final solar =
        lc.Lunar.fromYmd(year, leapMonth ? -month : month, day).getSolar();
    return DateTime(solar.getYear(), solar.getMonth(), solar.getDay());
  }

  @override
  bool operator ==(Object other) =>
      other is BirthDate &&
      year == other.year &&
      month == other.month &&
      day == other.day;
  @override
  int get hashCode => Object.hash(year, month, day);
  @override
  String toString() => toIso8601String();
}
