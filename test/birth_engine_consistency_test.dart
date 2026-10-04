import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/seed.dart';
import 'package:neowana/data/birth_date.dart';
import 'package:neowana/data/fortune_engine.dart';
import 'package:neowana/data/profile.dart';
import 'package:neowana/data/saju.dart';
import 'package:neowana/data/zodiac_engine.dart';

void main() {
  test('same actual birthday has identical solar/lunar derived results', () {
    for (final birth in [
      const BirthDate(2023, 2, 30),
      const BirthDate(2023, 12, 25)
    ]) {
      final lunar = Profile.fromBirthDate(
          name: '',
          birth: birth,
          gender: Gender.unspecified,
          lunar: true,
          birthHour: 23);
      final solar = Profile(
          name: '',
          birth: lunar.solarBirth,
          gender: Gender.unspecified,
          birthHour: 23);
      expect(solarBirthOf(lunar), solar.solarBirth);
      expect(SajuChart.of(lunar).pillars, SajuChart.of(solar).pillars);
      expect(lunar.starSign, solar.starSign);
      expect(lunar.zodiacAnimal, solar.zodiacAnimal);
      expect(lunar.star, solar.star);
      expect(lunar.animalZhi, solar.animalZhi);
      final day = DateTime(2026, 6, 1);
      final a = const FortuneEngine().generate(lunar, day);
      final b = const FortuneEngine().generate(solar, day);
      expect(a.total, b.total);
      expect(a.summary, b.summary);
      expect(a.categories.map((c) => c.text), b.categories.map((c) => c.text));
      expect(a.lucky.number, b.lucky.number);
    }
  });

  test('existing Gregorian seed format and hour block stay unchanged', () {
    final birth = DateTime(1995, 4, 12);
    final day = DateTime(2026, 8, 15);
    for (final hour in [null, 0, 8, 23]) {
      final p = Profile(
          name: '', birth: birth, gender: Gender.unspecified, birthHour: hour);
      final expected = Seed.rng(
          birth: birth,
          date: day,
          category: 'total',
          hourBlock: hour == null ? null : SajuHour.of(hour).index);
      expect(
          const FortuneEngine().generate(p, day).total, expected.rollScore());
    }
  });

  test('Saju preserves midnight vs late night and rejects invalid hour', () {
    Profile at(int hour, [int? minute]) => Profile(
        name: '',
        birth: DateTime(2024, 6, 1),
        gender: Gender.unspecified,
        birthHour: hour,
        birthMinute: minute);
    expect(SajuChart.of(at(0)).lateNightHour, isFalse);
    // 30분 보정: 23시는 해시(그날 일주), 23시 30분부터 자시(다음 날 일주).
    expect(SajuChart.of(at(23)).lateNightHour, isFalse);
    expect(SajuChart.of(at(23, 30)).lateNightHour, isTrue);
    expect(SajuChart.of(at(0)).day, isNot(SajuChart.of(at(23, 30)).day));
    expect(SajuChart.of(at(0)).day, SajuChart.of(at(23)).day);
    expect(() => SajuChart.of(at(24)), throwsRangeError);
    for (final year in [1, 1338, 1592, 9999]) {
      final p = Profile(
          name: '', birth: DateTime(year, 6, 1), gender: Gender.unspecified);
      expect(SajuChart.of(p).solarBirth, DateTime(year, 6, 1));
      expect(() => const FortuneEngine().generate(p, DateTime(2026, 1, 1)),
          returnsNormally);
    }
  });
}
