import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/today.dart';
import 'package:neowana/data/birth_date.dart';
import 'package:neowana/data/profile.dart';

void main() {
  Profile profile(BirthDate birth,
          {bool lunar = false, bool leap = false, int? hour}) =>
      Profile.fromBirthDate(
          name: '테스트',
          birth: birth,
          gender: Gender.unspecified,
          lunar: lunar,
          leapMonth: leap,
          birthHour: hour);

  test('raw lunar February 30 round trips without DateTime normalization', () {
    final p = profile(const BirthDate(2023, 2, 30), lunar: true);
    expect(p.isValid, isTrue);
    expect(p.solarBirth, DateTime(2023, 3, 21));
    expect(p.birth.dateKey, '20230230');
    expect(p.birth.toIso8601String(), '2023-02-30');
    expect(Profile.fromJson(p.toJson()).birth, p.birth);
    expect(Profile.fromJson(p.toJson()).solarBirth, p.solarBirth);
  });

  test('Korean 2023 leap second month begins March 22', () {
    final p = profile(const BirthDate(2023, 2, 1), lunar: true, leap: true);
    expect(p.isValid, isTrue);
    expect(p.solarBirth, DateTime(2023, 3, 22));
    expect(Profile.fromJson(p.toJson()).leapMonth, isTrue);
    expect(
        profile(const BirthDate(2023, 2, 30), lunar: true, leap: true).isValid,
        isFalse);
    expect(
        profile(const BirthDate(2024, 2, 1), lunar: true, leap: true)
            .validationError,
        contains('윤달이 없어요'));
    expect(profile(const BirthDate(2023, 3, 1), leap: true).isValid, isFalse);
  });

  test('invalid raw calendars survive JSON but cannot convert', () {
    for (final p in [
      profile(const BirthDate(2000, 1, 31), lunar: true),
      profile(const BirthDate(2000, 2, 30)),
      profile(const BirthDate(2000, 0, 0)),
      profile(const BirthDate(0, 1, 1)),
    ]) {
      final restored = Profile.fromJson(p.toJson());
      expect(restored.birth, p.birth);
      expect(restored.isValid, isFalse);
      expect(() => restored.solarBirth, throwsFormatException);
    }
    expect(profile(const BirthDate(1900, 2, 29)).isValid, isFalse);
    expect(profile(const BirthDate(2000, 2, 29)).isValid, isTrue);
  });

  test('strict old ISO preserves written YMD even across timezone midnight',
      () {
    for (final iso in [
      '2000-02-30',
      '2000-02-30T00:00:00.000',
      '2000-02-30T00:00:00.123456Z',
      '2000-02-30T00:30:00+09:00',
      '2000-02-30T23:30:00-1200',
    ]) {
      expect(BirthDate.parse(iso), const BirthDate(2000, 2, 30));
    }
    for (final iso in [
      '20000101',
      '2000-1-01',
      '2000-01-01x',
      '2000-01-01\n',
      ' 2000-01-01',
      '2000-01-01T24:00:00',
      '2000-01-01T00:60:00',
      '2000-01-01T00:00:60',
      '2000-01-01T00:00:00+24:00'
    ]) {
      expect(() => BirthDate.parse(iso), throwsFormatException, reason: iso);
    }
    expect(BirthDate.fromDateTime(DateTime.utc(2000, 1, 1, 23)),
        const BirthDate(2000, 1, 1));
  });

  test('JSON field types are strict, optional legacy keys may be absent', () {
    final json = profile(const BirthDate(2000, 1, 1)).toJson();
    for (final entry in <String, Object?>{
      'name': 3,
      'birth': 20000101,
      'gender': 'unknown',
      'birthHour': 1.5,
      'lunar': 'false',
      'leapMonth': null,
      'birthTimeNeedsReview': 1,
    }.entries) {
      expect(() => Profile.fromJson({...json, entry.key: entry.value}),
          throwsFormatException,
          reason: entry.key);
    }
    final legacy = Map<String, dynamic>.of(json)
      ..remove('leapMonth')
      ..remove('birthTimeNeedsReview')
      ..remove('lunar');
    expect(Profile.fromJson(legacy).isValid, isTrue);
  });

  test('0 and 23 remain exact, legacy known hours require review', () {
    for (final hour in [0, 8, 23]) {
      final fresh = profile(const BirthDate(2000, 1, 1), hour: hour);
      expect(fresh.birthTimeNeedsReview, isFalse);
      expect(Profile.fromJson(fresh.toJson()).birthTimeNeedsReview, isFalse);
      final legacy = fresh.toJson()..remove('birthTimeNeedsReview');
      final restored = Profile.fromJson(legacy);
      expect(restored.birthHour, hour);
      expect(restored.birthTimeNeedsReview, isTrue);
      expect(Profile.fromJson(restored.toJson()).birthTimeNeedsReview, isTrue);
    }
    expect(profile(const BirthDate(2000, 1, 1), hour: 24).validationError,
        contains('23시'));
    expect(profile(const BirthDate(2000, 1, 1), hour: -1).isValid, isFalse);
    expect(() => SajuHour.of(24), throwsRangeError);
    final unknown = profile(const BirthDate(2000, 1, 1)).toJson()
      ..remove('birthTimeNeedsReview');
    expect(Profile.fromJson(unknown).birthTimeNeedsReview, isFalse);
  });

  test(
      'validation uses Today while solar conversion accepts years 1 through 9999',
      () {
    final today = Today.instance.date;
    expect(profile(BirthDate.fromDateTime(today)).isValid, isTrue);
    expect(
        profile(BirthDate.fromDateTime(
                DateTime(today.year, today.month, today.day + 1)))
            .validationError,
        contains('미래'));
    for (final year in [1, 1338, 1592, 1899, 9999]) {
      expect(profile(BirthDate(year, 6, 1)).solarBirth, DateTime(year, 6, 1));
    }
    expect(profile(const BirthDate(10000, 1, 1)).isValid, isFalse);
    expect(
        Profile.fromBirthDate(
                name: '가' * 13,
                birth: const BirthDate(2000, 1, 1),
                gender: Gender.unspecified)
            .validationError,
        contains('12자'));
  });
}
