import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/data/compatibility.dart';
import 'package:neowana/data/profile.dart';
import 'package:neowana/data/saju.dart';

/// 궁합 엔진 검증.
///
/// 가장 중요한 단정은 **대칭성**이다. A가 본 점수와 B가 본 점수가 다르면
/// 두 사람이 같은 앱을 켜는 순간 신뢰가 무너진다. 오행 상생·상극은 본래
/// 방향이 있어서 구현이 조금만 어긋나도 비대칭이 되므로 무작위 조합을
/// 대량으로 돌려 확인한다.
void main() {
  Profile p(int y, int m, int d, {int? hour, String name = '테스트'}) => Profile(
        name: name,
        birth: DateTime(y, m, d),
        gender: Gender.unspecified,
        birthHour: hour,
      );

  final date = DateTime(2026, 8, 22);

  group('오행 상생·상극 관계표', () {
    test('상생은 목화토금수 한 방향 순환이다', () {
      expect(generates(Ohaeng.wood, Ohaeng.fire), isTrue);
      expect(generates(Ohaeng.fire, Ohaeng.earth), isTrue);
      expect(generates(Ohaeng.earth, Ohaeng.metal), isTrue);
      expect(generates(Ohaeng.metal, Ohaeng.water), isTrue);
      expect(generates(Ohaeng.water, Ohaeng.wood), isTrue);
    });

    test('상생의 역방향은 상생이 아니다', () {
      for (final a in Ohaeng.values) {
        for (final b in Ohaeng.values) {
          if (generates(a, b)) expect(generates(b, a), isFalse);
        }
      }
    });

    test('상극은 목극토·토극수·수극화·화극금·금극목이다', () {
      expect(controls(Ohaeng.wood, Ohaeng.earth), isTrue);
      expect(controls(Ohaeng.earth, Ohaeng.water), isTrue);
      expect(controls(Ohaeng.water, Ohaeng.fire), isTrue);
      expect(controls(Ohaeng.fire, Ohaeng.metal), isTrue);
      expect(controls(Ohaeng.metal, Ohaeng.wood), isTrue);
    });

    test('생과 극은 같은 쌍에서 동시에 성립하지 않는다', () {
      for (final a in Ohaeng.values) {
        for (final b in Ohaeng.values) {
          expect(generates(a, b) && controls(a, b), isFalse);
        }
      }
    });

    test('각 오행은 생하는 것 하나, 극하는 것 하나만 갖는다', () {
      for (final a in Ohaeng.values) {
        expect(Ohaeng.values.where((b) => generates(a, b)).length, 1);
        expect(Ohaeng.values.where((b) => controls(a, b)).length, 1);
      }
    });

    test('OhaengBond는 순서를 지운 분류다', () {
      for (final a in Ohaeng.values) {
        for (final b in Ohaeng.values) {
          expect(OhaengBond.of(a, b), OhaengBond.of(b, a));
        }
      }
    });

    test('같은 오행은 same, 나머지는 생 아니면 극으로 갈린다', () {
      for (final a in Ohaeng.values) {
        expect(OhaengBond.of(a, a), OhaengBond.same);
      }
      // 오행 다섯 개에서 서로 다른 두 개를 뽑으면 반드시 생이나 극 한쪽이다.
      for (final a in Ohaeng.values) {
        for (final b in Ohaeng.values) {
          if (a == b) continue;
          expect(OhaengBond.of(a, b), isNot(OhaengBond.same));
        }
      }
    });

    test('상생이 상극보다 높고 상극만 음수다', () {
      expect(OhaengBond.generating.delta,
          greaterThan(OhaengBond.same.delta));
      expect(OhaengBond.same.delta, greaterThan(0));
      expect(OhaengBond.controlling.delta, lessThan(0));
    });
  });

  group('지지 관계표', () {
    test('ZhiBond는 순서를 지운 분류다', () {
      for (final a in Zhi.values) {
        for (final b in Zhi.values) {
          expect(ZhiBond.of(a, b), ZhiBond.of(b, a), reason: '$a-$b');
        }
      }
    });

    test('같은 띠끼리는 어떤 합·충에도 들지 않는다', () {
      for (final z in Zhi.values) {
        expect(ZhiBond.of(z, z), ZhiBond.none, reason: '$z');
      }
    });

    test('삼합 네 조: 신자진·사유축·인오술·해묘미', () {
      const groups = [
        [Zhi.sin, Zhi.ja, Zhi.jin],
        [Zhi.sa, Zhi.yu, Zhi.chuk],
        [Zhi.inn, Zhi.oh, Zhi.sul],
        [Zhi.hae, Zhi.myo, Zhi.mi],
      ];
      for (final g in groups) {
        for (var i = 0; i < g.length; i++) {
          for (var j = i + 1; j < g.length; j++) {
            expect(ZhiBond.of(g[i], g[j]), ZhiBond.samhap,
                reason: '${g[i]}-${g[j]}');
          }
        }
      }
      // 삼합 네 조가 12지지를 빠짐없이 한 번씩 덮는다.
      expect(groups.expand((g) => g).toSet().length, 12);
    });

    test('육합 여섯 쌍: 자축·인해·묘술·진유·사신·오미', () {
      const pairs = [
        [Zhi.ja, Zhi.chuk],
        [Zhi.inn, Zhi.hae],
        [Zhi.myo, Zhi.sul],
        [Zhi.jin, Zhi.yu],
        [Zhi.sa, Zhi.sin],
        [Zhi.oh, Zhi.mi],
      ];
      for (final pr in pairs) {
        expect(ZhiBond.of(pr[0], pr[1]), ZhiBond.yukhap,
            reason: '${pr[0]}-${pr[1]}');
      }
      expect(pairs.expand((p) => p).toSet().length, 12);
    });

    test('육충 여섯 쌍: 자오·축미·인신·묘유·진술·사해', () {
      const pairs = [
        [Zhi.ja, Zhi.oh],
        [Zhi.chuk, Zhi.mi],
        [Zhi.inn, Zhi.sin],
        [Zhi.myo, Zhi.yu],
        [Zhi.jin, Zhi.sul],
        [Zhi.sa, Zhi.hae],
      ];
      for (final pr in pairs) {
        expect(ZhiBond.of(pr[0], pr[1]), ZhiBond.chung,
            reason: '${pr[0]}-${pr[1]}');
      }
      expect(pairs.expand((p) => p).toSet().length, 12);
    });

    test('원진 여섯 쌍: 자미·축오·인유·묘신·진해·사술', () {
      const pairs = [
        [Zhi.ja, Zhi.mi],
        [Zhi.chuk, Zhi.oh],
        [Zhi.inn, Zhi.yu],
        [Zhi.myo, Zhi.sin],
        [Zhi.jin, Zhi.hae],
        [Zhi.sa, Zhi.sul],
      ];
      for (final pr in pairs) {
        expect(ZhiBond.of(pr[0], pr[1]), ZhiBond.wonjin,
            reason: '${pr[0]}-${pr[1]}');
      }
      expect(pairs.expand((p) => p).toSet().length, 12);
    });

    test('각 띠는 육합·육충·원진 상대를 정확히 하나씩 갖는다', () {
      for (final z in Zhi.values) {
        for (final bond in [ZhiBond.yukhap, ZhiBond.chung, ZhiBond.wonjin]) {
          final n = Zhi.values.where((o) => ZhiBond.of(z, o) == bond).length;
          expect(n, 1, reason: '$z 의 $bond 상대가 $n개');
        }
        // 삼합은 나머지 둘.
        final samhap =
            Zhi.values.where((o) => ZhiBond.of(z, o) == ZhiBond.samhap).length;
        expect(samhap, 2, reason: '$z');
      }
    });

    test('삼합이 가장 높고 원진이 가장 낮다', () {
      final deltas = {for (final b in ZhiBond.values) b: b.delta};
      expect(deltas[ZhiBond.samhap], greaterThan(deltas[ZhiBond.yukhap]!));
      expect(deltas[ZhiBond.yukhap], greaterThan(deltas[ZhiBond.none]!));
      expect(deltas[ZhiBond.none], greaterThan(0));
      expect(deltas[ZhiBond.chung], lessThan(0));
      expect(deltas[ZhiBond.wonjin], lessThan(deltas[ZhiBond.chung]!));
    });
  });

  group('대칭성', () {
    test('A가 본 B와 B가 본 A의 점수가 같다', () {
      final people = <Profile>[
        p(1986, 7, 21, hour: 21),
        p(1990, 1, 15),
        p(1975, 12, 31, hour: 3),
        p(2001, 2, 4, hour: 23),
        p(1958, 6, 6, hour: 11),
        p(1966, 3, 5),
        p(1999, 9, 9, hour: 0),
        p(2010, 11, 11, hour: 13),
      ];

      for (final a in people) {
        for (final b in people) {
          final ab = compatibilityOf(me: a, partner: b, date: date);
          final ba = compatibilityOf(me: b, partner: a, date: date);
          expect(ab.score, ba.score,
              reason: '${a.birth} vs ${b.birth}');
        }
      }
    });

    test('생일을 대량으로 돌려도 대칭이 깨지지 않는다', () {
      // 서로 다른 오행·띠 조합이 골고루 나오도록 연·월을 훑는다.
      final people = <Profile>[
        for (var y = 1960; y <= 2010; y += 7)
          for (var m = 1; m <= 12; m += 5) p(y, m, 10),
      ];
      expect(people.length, greaterThan(20));

      for (var i = 0; i < people.length; i++) {
        for (var j = i + 1; j < people.length; j++) {
          final ab =
              compatibilityOf(me: people[i], partner: people[j], date: date);
          final ba =
              compatibilityOf(me: people[j], partner: people[i], date: date);
          expect(ab.score, ba.score);
          expect(ab.ohaengBond, ba.ohaengBond);
          expect(ab.zhiBond, ba.zhiBond);
          expect(ab.complementCount, ba.complementCount);
        }
      }
    });

    test('제목과 한 줄 요약도 순서와 무관하다', () {
      // 점수만 같고 문장이 다르면 두 사람이 같은 공유 이미지를 쓸 수 없다.
      final a = p(1986, 7, 21, hour: 21);
      final b = p(1994, 4, 4, hour: 9);
      final ab = compatibilityOf(me: a, partner: b, date: date);
      final ba = compatibilityOf(me: b, partner: a, date: date);
      expect(ab.headline, ba.headline);
      expect(ab.freeLine, ba.freeLine);
      expect(ab.advice, ba.advice);
    });

    test('해설의 방향은 반대로 서술된다', () {
      // 점수는 대칭이어도 "누가 누구를 돕는가"는 뒤집혀야 한다.
      // 갑목(1984-02-05경 생) 과 병화 조합처럼 상생 관계를 찾아 확인한다.
      Profile? woodPerson;
      Profile? firePerson;
      for (var y = 1980; y <= 2000 && (woodPerson == null || firePerson == null); y++) {
        final person = p(y, 6, 15);
        final ohaeng = SajuChart.of(person).self.ohaeng;
        if (ohaeng == Ohaeng.wood) woodPerson ??= person;
        if (ohaeng == Ohaeng.fire) firePerson ??= person;
      }
      expect(woodPerson, isNotNull);
      expect(firePerson, isNotNull);

      final fromWood =
          compatibilityOf(me: woodPerson!, partner: firePerson!, date: date);
      final fromFire =
          compatibilityOf(me: firePerson, partner: woodPerson, date: date);

      expect(fromWood.ohaengBond, OhaengBond.generating);
      expect(fromWood.deepLines.first, isNot(fromFire.deepLines.first));
      // 목이 화를 생하므로 목 쪽은 "북돋아", 화 쪽은 "살려주는"을 본다.
      expect(fromWood.deepLines.first, contains('북돋아'));
      expect(fromFire.deepLines.first, contains('살려주는'));
    });
  });

  group('조사', () {
    test('받침에 따라 조사가 갈린다', () {
      expect(josa('목', '이', '가'), '이');
      expect(josa('금', '을', '를'), '을');
      expect(josa('화', '이', '가'), '가');
      expect(josa('토', '은', '는'), '는');
      expect(josa('수', '을', '를'), '를');
    });

    test('오행 이름 뒤에 어긋난 조사가 붙지 않는다', () {
      // '화(火)이', '수(水)은' 같은 문장은 한 번만 보여도 신뢰가 깎인다.
      const wrong = [
        '화(火)이', '화(火)을', '화(火)은',
        '토(土)이', '토(土)을', '토(土)은',
        '수(水)이', '수(水)을', '수(水)은',
        '목(木)가', '목(木)를', '목(木)는',
        '금(金)가', '금(金)를', '금(金)는',
      ];

      // 모든 오행 쌍이 실제로 나오도록 여러 해를 훑는다.
      final seen = <OhaengBond>{};
      for (var y = 1950; y <= 2015; y++) {
        for (var m = 1; m <= 12; m += 4) {
          final r = compatibilityOf(
            me: p(y, m, 9, hour: 10),
            partner: p(2016 - (y - 1950), 13 - m, 22, hour: 20),
            date: date,
          );
          seen.add(r.ohaengBond);
          final text = r.deepLines.join(' ');
          for (final w in wrong) {
            expect(text, isNot(contains(w)), reason: '$y-$m: $text');
          }
        }
      }
      // 세 관계가 전부 등장했는지 확인해야 검사가 비어 있지 않다.
      expect(seen.length, 3);
    });
  });

  group('점수 범위와 근거', () {
    test('모든 조합이 하한과 상한 사이에 있다', () {
      for (var y = 1950; y <= 2015; y += 5) {
        for (var m = 1; m <= 12; m += 3) {
          final a = p(y, m, 8, hour: 14);
          final b = p(2026 - (y - 1950), 13 - m, 20);
          final r = compatibilityOf(me: a, partner: b, date: date);
          expect(r.score, greaterThanOrEqualTo(compatMinScore));
          expect(r.score, lessThanOrEqualTo(compatMaxScore));
        }
      }
    });

    test('점수는 기준선 + 항목 가감의 합이다', () {
      // 화면에 보여주는 근거의 합이 점수와 어긋나면 사용자가 바로 알아챈다.
      final pairs = [
        [p(1986, 7, 21, hour: 21), p(1990, 1, 15)],
        [p(1975, 12, 31, hour: 3), p(2001, 2, 4, hour: 23)],
        [p(1958, 6, 6, hour: 11), p(1966, 3, 5)],
        [p(1999, 9, 9), p(2010, 11, 11, hour: 13)],
      ];
      for (final pr in pairs) {
        final r = compatibilityOf(me: pr[0], partner: pr[1], date: date);
        final sum = r.factors.fold<int>(0, (acc, f) => acc + f.delta);
        expect(
          r.score,
          (compatBaseScore + sum).clamp(compatMinScore, compatMaxScore),
        );
      }
    });

    test('근거 항목은 네 개이고 빈 문장이 없다', () {
      final r = compatibilityOf(
        me: p(1986, 7, 21, hour: 21),
        partner: p(1990, 1, 15),
        date: date,
      );
      expect(r.factors.length, 4);
      for (final f in r.factors) {
        expect(f.label, isNotEmpty);
        expect(f.text, isNotEmpty);
      }
    });

    test('오행 보완 가점에는 상한이 있다', () {
      // 한쪽이 오행 세 개를 비워두면 보완 점수만으로 점수가 폭주한다.
      for (var y = 1950; y <= 2015; y += 3) {
        final a = p(y, 4, 4);
        final b = p(2016 - (y - 1950), 10, 10);
        final r = compatibilityOf(me: a, partner: b, date: date);
        final complementDelta =
            r.factors.firstWhere((f) => f.label == '오행 보완').delta;
        expect(complementDelta, lessThanOrEqualTo(9));
        expect(complementDelta, greaterThanOrEqualTo(0));
      }
    });

    test('일진 가감은 좁은 범위에 머문다', () {
      // 하루 변동이 관계 자체보다 커지면 궁합이 아니라 일일 운세가 된다.
      final a = p(1986, 7, 21, hour: 21);
      final b = p(1990, 1, 15);
      for (var i = 0; i < 60; i++) {
        final r = compatibilityOf(
          me: a,
          partner: b,
          date: DateTime(2026, 8, 22).add(Duration(days: i)),
        );
        final dayDelta =
            r.factors.firstWhere((f) => f.label == '오늘의 일진').delta;
        expect(dayDelta, inInclusiveRange(-4, 6));
      }
    });

    test('관계 자체가 하루 변동보다 크게 작동한다', () {
      // 두 달을 훑어도 등급이 뒤집히지 않아야 "우리 궁합"이라는 말이 성립한다.
      final a = p(1986, 7, 21, hour: 21);
      final b = p(1990, 1, 15);
      final scores = [
        for (var i = 0; i < 60; i++)
          compatibilityOf(
            me: a,
            partner: b,
            date: DateTime(2026, 8, 22).add(Duration(days: i)),
          ).score,
      ];
      expect(scores.reduce((x, y) => x > y ? x : y) -
          scores.reduce((x, y) => x < y ? x : y),
          lessThanOrEqualTo(10));
    });
  });

  group('결정론성', () {
    test('같은 입력은 항상 같은 결과를 낸다', () {
      final a = p(1986, 7, 21, hour: 21, name: '나');
      final b = p(1990, 1, 15, name: '상대');
      final first = compatibilityOf(me: a, partner: b, date: date);
      for (var i = 0; i < 5; i++) {
        final again = compatibilityOf(me: a, partner: b, date: date);
        expect(again.score, first.score);
        expect(again.headline, first.headline);
        expect(again.freeLine, first.freeLine);
        expect(again.advice, first.advice);
        expect(again.deepLines, first.deepLines);
      }
    });

    test('상대가 다르면 문장도 달라진다', () {
      final me = p(1986, 7, 21, hour: 21);
      final results = {
        for (var y = 1985; y <= 2000; y++)
          compatibilityOf(me: me, partner: p(y, 5, 5), date: date).freeLine,
      };
      // 같은 등급이라도 상대마다 변주가 생겨야 한다.
      expect(results.length, greaterThan(1));
    });

    test('날짜만 바꿔도 결과가 갱신된다', () {
      // 원국만으로 계산하면 궁합은 평생 한 번 보고 끝나는 화면이 된다.
      final me = p(1986, 7, 21, hour: 21);
      final you = p(1990, 1, 15);
      final variants = {
        for (var i = 0; i < 30; i++)
          compatibilityOf(
            me: me,
            partner: you,
            date: DateTime(2026, 8, 22).add(Duration(days: i)),
          ).score,
      };
      expect(variants.length, greaterThan(1));
    });

    test('시 모름 프로필도 계산된다', () {
      final r = compatibilityOf(
        me: p(1986, 7, 21),
        partner: p(1990, 1, 15),
        date: date,
      );
      expect(r.score, inInclusiveRange(compatMinScore, compatMaxScore));
      expect(r.mine.hourKnown, isFalse);
      expect(r.deepLines.length, 3);
      for (final line in r.deepLines) {
        expect(line, isNotEmpty);
      }
    });

    test('음력으로 입력한 상대도 양력으로 변환해 계산한다', () {
      final me = p(1986, 7, 21, hour: 21);
      final lunarPartner = Profile(
        name: '음력',
        birth: DateTime(1990, 1, 15),
        gender: Gender.unspecified,
        lunar: true,
      );
      final r = compatibilityOf(me: me, partner: lunarPartner, date: date);
      // 같은 숫자를 양력으로 입력한 사람과는 사주가 달라야 한다.
      final solarSame = compatibilityOf(
        me: me,
        partner: p(1990, 1, 15),
        date: date,
      );
      expect(r.theirs.day, isNot(solarSame.theirs.day));
      expect(r.score, inInclusiveRange(compatMinScore, compatMaxScore));
    });

    test('상대 이름이 결과에 실린다', () {
      final r = compatibilityOf(
        me: p(1986, 7, 21, hour: 21),
        partner: p(1990, 1, 15, name: '민지'),
        date: date,
      );
      expect(r.partnerName, '민지');
      expect(r.date, DateTime(2026, 8, 22));
    });
  });
}
