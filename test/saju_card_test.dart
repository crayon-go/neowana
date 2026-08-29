import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/data/compatibility.dart';
import 'package:neowana/data/profile.dart';
import 'package:neowana/data/saju.dart';
import 'package:neowana/data/saju_card.dart';

void main() {
  Profile p(String name, DateTime birth, {int? hour, bool lunar = false}) =>
      Profile(
        name: name,
        birth: birth,
        gender: Gender.unspecified,
        birthHour: hour,
        lunar: lunar,
      );

  final people = [
    p('가', DateTime(1990, 3, 15), hour: 8),
    p('나', DateTime(1988, 11, 2)),
    p('다', DateTime(1996, 7, 24), hour: 23),
    p('라', DateTime(2001, 1, 30), lunar: true),
    p('마', DateTime(1954, 6, 10), hour: 0),
  ];

  group('SajuCard', () {
    test('JSON 왕복이 값을 보존한다', () {
      for (final person in people) {
        final card = SajuCard.of(person);
        final restored = SajuCard.fromJson(card.toJson());
        expect(restored.name, card.name);
        expect(restored.gan, card.gan);
        expect(restored.yearZhi, card.yearZhi);
        expect(restored.elementCounts, card.elementCounts);
      }
    });

    test('오행 분포 합은 시주를 알면 8, 모르면 6이다', () {
      final known = SajuCard.of(people[0]); // hour: 8
      final unknown = SajuCard.of(people[1]); // hour 없음
      expect(known.elements.total, 8);
      expect(unknown.elements.total, 6);
    });

    test('차트에서 만든 카드가 일간·년지를 그대로 옮긴다', () {
      for (final person in people) {
        final chart = SajuChart.of(person);
        final card = SajuCard.of(person);
        expect(card.gan, chart.self);
        expect(card.yearZhi, chart.year.zhi);
        expect(card.animal, chart.animal);
      }
    });
  });

  group('compatScoreOf 동일성', () {
    // 카드 기반 점수 코어가 프로필 기반 compatibilityOf와 한 치도 다르면
    // 안 된다. 지도(카드)와 궁합 화면(프로필)이 다른 점수를 보여주는 순간
    // 앱 전체의 신뢰가 무너진다.
    test('모든 쌍·여러 날짜에서 점수와 근거가 일치한다', () {
      final dates = [
        DateTime(2026, 8, 29),
        DateTime(2026, 12, 31),
        DateTime(2027, 2, 4),
      ];
      for (final date in dates) {
        for (final a in people) {
          for (final b in people) {
            if (identical(a, b)) continue;
            final full = compatibilityOf(me: a, partner: b, date: date);
            final core = compatScoreOf(
              mine: SajuCard.of(a),
              theirs: SajuCard.of(b),
              date: date,
            );
            expect(core.score, full.score, reason: '${a.name}·${b.name} $date');
            expect(core.ohaengBond, full.ohaengBond);
            expect(core.zhiBond, full.zhiBond);
            expect(core.complementCount, full.complementCount);
            expect(core.factors.length, full.factors.length);
            for (var i = 0; i < core.factors.length; i++) {
              expect(core.factors[i].label, full.factors[i].label);
              expect(core.factors[i].delta, full.factors[i].delta);
              expect(core.factors[i].text, full.factors[i].text);
            }
          }
        }
      }
    });

    test('점수는 카드 순서를 바꿔도 같다(대칭)', () {
      final date = DateTime(2026, 8, 29);
      for (final a in people) {
        for (final b in people) {
          final ab = compatScoreOf(
              mine: SajuCard.of(a), theirs: SajuCard.of(b), date: date);
          final ba = compatScoreOf(
              mine: SajuCard.of(b), theirs: SajuCard.of(a), date: date);
          expect(ab.score, ba.score);
        }
      }
    });
  });
}
