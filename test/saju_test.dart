import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/data/profile.dart';
import 'package:neowana/data/saju.dart';

/// 사주 계산 검증.
///
/// **이 파일이 통과하지 못하면 연주·월주를 화면에 내지 않는다.**
/// 틀린 월주는 없는 월주보다 나쁘다. 사주를 아는 사용자는 즉시 알아채고
/// 별 하나를 준다.
///
/// ## 기준값의 출처 (기억에 의존하지 않는다)
///
/// 계획 단계에서 기억하고 있던 60갑자 기준일 두 개(1984-02-02 갑자일,
/// 2000-01-01 무오일)를 교차 검증했더니 서로 2일 모순이었다. 그래서 아래
/// 기준값은 전부 외부에서 확인한 것만 쓴다.
///
/// - **일주**: 위키백과 Sexagenary cycle 문서가 제시한 세 기준일
///   (1949-10-01 甲子 / 1592-12-31 甲申 / 1338-08-04 辛亥).
///   611년에 걸쳐 있어 off-by-one이나 달력 버그가 있으면 셋을 동시에 맞힐 수 없다.
/// - **연주**: 1984년 갑자년을 기준으로 한 산술 + 역사적 사실
///   (1592년 임진왜란 = 임진년, 2024년 갑진년).
/// - **월주**: 오호둔(년간 → 인월 간) 산술로 독립 검증.
/// - **시주**: 오서둔(일간 → 자시 간) 산술로 독립 검증.
/// - **절기 시각**: 2024년 입춘 17시 27분 KST, 2025년 2월 3일 23시 10분 KST 등
///   국내에 널리 공표된 값과 일치하는지로 UTC+8 → KST 보정을 확인한다.
void main() {
  SajuChart chart(int y, int m, int d, [int? hour, int? minute]) =>
      SajuChart.compute(
          birth: DateTime(y, m, d), birthHour: hour, birthMinute: minute);

  group('일주 — 외부 기준일', () {
    // 시간을 모르면 정오 기준이라 야자시가 끼어들지 않는다.
    test('1949-10-01은 갑자일', () {
      expect(chart(1949, 10, 1).day.hanja, '甲子');
    });

    test('1592-12-31은 갑신일', () {
      expect(chart(1592, 12, 31).day.hanja, '甲申');
    });

    test('1338-08-04는 신해일', () {
      expect(chart(1338, 8, 4).day.hanja, '辛亥');
    });
  });

  group('일주 — 60일 순환 구조', () {
    /// 갑자 순환에서의 위치(0~59).
    int cycleIndex(Pillar p) {
      // 간(10) · 지(12)의 조합은 60개뿐이고, 간지 index 쌍으로 유일하게 정해진다.
      for (var i = 0; i < 60; i++) {
        if (i % 10 == p.gan.index && i % 12 == p.zhi.index) return i;
      }
      throw StateError('불가능한 간지 조합: ${p.hanja}');
    }

    test('하루가 지나면 정확히 한 칸 나아간다 (윤년·세기 경계 포함)', () {
      // 1899-12-01부터 2031-01-01까지 하루도 빠짐없이 확인한다.
      var date = DateTime(1899, 12, 1);
      final end = DateTime(2031, 1, 1);
      var previous = cycleIndex(chart(date.year, date.month, date.day).day);
      var checked = 0;

      while (date.isBefore(end)) {
        date = DateTime(date.year, date.month, date.day + 1);
        final current = cycleIndex(chart(date.year, date.month, date.day).day);
        expect(
          current,
          (previous + 1) % 60,
          reason: '$date에서 일주가 한 칸을 건너뛰었다',
        );
        previous = current;
        checked++;
      }

      // 실제로 4만 일 이상을 돌았는지 — 루프가 조용히 안 돌면 의미가 없다.
      expect(checked, greaterThan(47000));
    });

    test('2월 29일이 있는 해와 없는 해를 모두 지난다', () {
      // 1900년은 윤년이 아니고 2000년은 윤년이다. 위 순환 검증 구간에 둘 다 든다.
      expect(chart(1900, 2, 28).day, isNot(chart(1900, 3, 1).day));
      expect(chart(2000, 2, 29).day.hanja, isNotEmpty);
    });
  });

  group('연주 — 입춘 기준', () {
    /// 1984년 갑자년을 기준으로 계산한 그 해의 간지.
    String yearGanZhiOf(int year) {
      const gan = ['甲', '乙', '丙', '丁', '戊', '己', '庚', '辛', '壬', '癸'];
      const zhi = ['子', '丑', '寅', '卯', '辰', '巳', '午', '未', '申', '酉', '戌', '亥'];
      final i = ((year - 1984) % 60 + 60) % 60;
      return '${gan[i % 10]}${zhi[i % 12]}';
    }

    test('기준 산술이 역사적 사실과 맞는다', () {
      expect(yearGanZhiOf(1592), '壬辰'); // 임진왜란
      expect(yearGanZhiOf(2024), '甲辰'); // 갑진년
      expect(yearGanZhiOf(1949), '己丑');
      expect(yearGanZhiOf(1987), '丁卯');
      expect(yearGanZhiOf(1988), '戊辰');
    });

    test('한여름 출생은 달력 해의 간지를 그대로 쓴다', () {
      for (final y in [1930, 1954, 1961, 1988, 2005, 2019, 2024, 2025]) {
        expect(chart(y, 7, 15).year.hanja, yearGanZhiOf(y), reason: '$y년');
      }
    });

    test('입춘 전 출생은 앞 해의 간지를 쓴다', () {
      // 1988-02-02는 입춘(2/4) 전이므로 1987년 = 정묘
      expect(chart(1988, 2, 2).year.hanja, '丁卯');
      expect(chart(1988, 2, 2).month.hanja, '癸丑');
      // 1988-02-15는 입춘 후이므로 무진
      expect(chart(1988, 2, 15).year.hanja, '戊辰');
    });

    test('띠도 입춘을 따른다', () {
      expect(chart(1988, 2, 2).animal, '토끼'); // 정묘
      expect(chart(1988, 2, 15).animal, '용'); // 무진
    });
  });

  group('절기 경계 — UTC+8 → KST 보정', () {
    // 2025년 입춘은 KST 2월 3일 23시 10분(= 베이징 2월 3일 22시 10분).
    test('2025년 입춘 직전 23시 출생은 갑진년', () {
      expect(chart(2025, 2, 3, 23).year.hanja, '甲辰');
    });

    test('2025년 입춘 직후 자정 출생은 을사년', () {
      expect(chart(2025, 2, 4, 0).year.hanja, '乙巳');
    });

    // 2026년 입춘은 KST 2월 4일 5시 2분(= 베이징 2월 4일 4시 2분).
    test('2026년 입춘 당일 새벽 4시 출생은 아직 을사년', () {
      expect(chart(2026, 2, 4, 4).year.hanja, '乙巳');
      expect(chart(2026, 2, 4, 4).month.hanja, '己丑');
    });

    test('2026년 입춘 당일 아침 6시 출생은 병오년', () {
      expect(chart(2026, 2, 4, 6).year.hanja, '丙午');
      expect(chart(2026, 2, 4, 6).month.hanja, '庚寅');
    });

    test('보정을 하지 않으면 틀리는 구간이라는 것을 고정한다', () {
      // KST 4시 = 베이징 3시 → 입춘(베이징 4시 2분) 전.
      // 보정 없이 KST 값을 그대로 넣으면 4시 > 4시 2분 판정이 뒤집혀 병오년이 된다.
      expect(chart(2026, 2, 4, 4).year.hanja, isNot('丙午'));
    });
  });

  group('월주 — 절 경계와 오호둔', () {
    test('입춘부터 한 해가 인월로 시작하고 열두 달이 순서대로 지난다', () {
      const expected = ['寅', '卯', '辰', '巳', '午', '未', '申', '酉', '戌', '亥', '子', '丑'];

      // 2000년 입춘 이후로 확실히 들어간 날부터 400일을 훑는다.
      var date = DateTime(2000, 2, 10);
      final seen = <String>[];
      for (var i = 0; i < 400; i++) {
        final zhi = SajuChart.compute(
          birth: DateTime(date.year, date.month, date.day),
        ).month.zhi.hanja;
        if (seen.isEmpty || seen.last != zhi) seen.add(zhi);
        date = DateTime(date.year, date.month, date.day + 1);
      }

      // 열두 달이 순서대로 지나고, 다시 인월로 돌아온다.
      expect(seen.take(13).toList(), [...expected, '寅']);
    });

    test('월간이 오호둔과 맞는다', () {
      // 오호둔: 년간 甲己→丙寅, 乙庚→戊寅, 丙辛→庚寅, 丁壬→壬寅, 戊癸→甲寅
      const inMonthGan = {
        '甲': '丙', '己': '丙',
        '乙': '戊', '庚': '戊',
        '丙': '庚', '辛': '庚',
        '丁': '壬', '壬': '壬',
        '戊': '甲', '癸': '甲',
      };

      for (final y in [1954, 1961, 1988, 2005, 2019, 2024, 2025, 2026]) {
        // 3월 초는 어느 해든 확실히 인월(입춘~경칩) 안이다.
        final c = chart(y, 2, 20);
        expect(c.month.zhi.hanja, '寅', reason: '$y년 2월 20일이 인월이 아니다');
        expect(
          c.month.gan.hanja,
          inMonthGan[c.year.gan.hanja],
          reason: '$y년 인월의 월간이 오호둔과 다르다',
        );
      }
    });
  });

  group('시주 — 오서둔과 야자시', () {
    test('시간이 오서둔과 맞는다', () {
      // 시간 index = (일간 index % 5 * 2 + 시지 index) % 10
      for (var h = 0; h < 24; h++) {
        final c = chart(2024, 6, 15, h);
        final expected =
            (c.day.gan.index % 5 * 2 + c.hour!.zhi.index) % 10;
        expect(c.hour!.gan.index, expected, reason: '$h시');
      }
    });

    test('시지는 30분 늦춘 두 시간 단위로 끊기고 자시는 23시 30분에 시작한다', () {
      // 한국 표준시(동경 135도)를 동경 127.5도 시각으로 옮기면 30분이 빠진다.
      expect(chart(2024, 6, 15, 23, 30).hour!.zhi.hanja, '子');
      expect(chart(2024, 6, 15, 23, 29).hour!.zhi.hanja, '亥');
      expect(chart(2024, 6, 15, 23).hour!.zhi.hanja, '亥');
      expect(chart(2024, 6, 15, 0).hour!.zhi.hanja, '子');
      expect(chart(2024, 6, 15, 1, 29).hour!.zhi.hanja, '子');
      expect(chart(2024, 6, 15, 1, 30).hour!.zhi.hanja, '丑');
      expect(chart(2024, 6, 15, 3, 30).hour!.zhi.hanja, '寅');
      expect(chart(2024, 6, 15, 12).hour!.zhi.hanja, '午');
      expect(chart(2024, 6, 15, 22).hour!.zhi.hanja, '亥');
      expect(chart(2024, 6, 15, 9).solarShift, 30);
      expect(chart(2024, 6, 15, 9, 3).solarTime, DateTime.utc(2024, 6, 15, 8, 33));
    });

    test('9시 3분 출생은 진시다 (국내 만세력과 같은 기준)', () {
      // 벤치마크한 국내 서비스가 1986-07-21 09:03을 壬辰시로 낸다.
      final c = chart(1986, 7, 21, 9, 3);
      expect(c.hour!.hanja, '壬辰');
      expect(c.sajuHour, SajuHour.jin);
      expect(sajuHourAt(DateTime(1986, 7, 21), 9, 3), SajuHour.jin);
      expect(sajuHourAt(DateTime(1986, 7, 21), 9, 30), SajuHour.sa);
    });

    test('밤 11시 30분 이후 출생은 다음 날 일주를 쓴다', () {
      final at23 = chart(2024, 6, 15, 23);
      final at2330 = chart(2024, 6, 15, 23, 30);
      final nextDay = chart(2024, 6, 16, 12);

      expect(at23.day, chart(2024, 6, 15, 12).day);
      expect(at2330.day, nextDay.day);
      expect(at2330.lateNightHour, isTrue);
      expect(at2330.lateNightNote, contains('30분 당기면'));
      expect(at23.lateNightHour, isFalse);
      expect(at23.lateNightNote, isNull);
      // 0시 15분은 보정하면 전날 23시 45분이지만 일주는 그날 그대로다.
      final at0015 = chart(2024, 6, 16, 0, 15);
      expect(at0015.day, nextDay.day);
      expect(at0015.lateNightHour, isFalse);
    });

    test('lunar 자체 기준값과 맞는다 (1988-02-15 23시 = 보정 전 23시 30분)', () {
      // lunar 패키지의 八字2 테스트가 유파1로 辛丑 / 戊子를 낸다(보정 없는 23시).
      final c = chart(1988, 2, 15, 23, 30);
      expect(c.day.hanja, '辛丑');
      expect(c.hour!.hanja, '戊子');
      expect(c.year.hanja, '戊辰');
      expect(c.month.hanja, '甲寅');
    });

    test('시간을 모르면 시주가 없고 일주는 정오 기준이다', () {
      final unknown = chart(2024, 6, 15);
      expect(unknown.hour, isNull);
      expect(unknown.hourKnown, isFalse);
      expect(unknown.lateNightHour, isFalse);
      expect(unknown.day, chart(2024, 6, 15, 12).day);
      expect(unknown.pillars.length, 3);
    });
  });

  group('서머타임', () {
    test('서머타임 기간은 오프셋이 한 시간 크다', () {
      // 서울 시간대 기기에서 DateTime()은 서머타임 틈의 시각을 옮겨 버린다.
      expect(koreaOffsetMinutes(DateTime.utc(1987, 5, 10, 2)), 540);
      expect(koreaOffsetMinutes(DateTime.utc(1987, 5, 10, 3)), 600);
      expect(koreaOffsetMinutes(DateTime.utc(1987, 10, 11, 1)), 600);
      expect(koreaOffsetMinutes(DateTime.utc(1987, 10, 11, 2)), 540);
      expect(koreaOffsetMinutes(DateTime.utc(1988, 7, 1)), 600);
      expect(koreaOffsetMinutes(DateTime.utc(1989, 7, 1)), 540);
      expect(koreaOffsetMinutes(DateTime.utc(1958, 7, 1)), 570);
      expect(koreaOffsetMinutes(DateTime.utc(1950, 7, 1)), 600);
    });

    test('서머타임 출생은 한 시간 더 당겨 시주를 정한다', () {
      // 1987-07-01 10:00(UTC+10) → 동경 127.5도 8시 30분 → 진시.
      final dst = chart(1987, 7, 1, 10);
      expect(dst.solarShift, 90);
      expect(dst.shiftLabel, '1시간 30분');
      expect(dst.sajuHour, SajuHour.jin);
      // UTC+8:30 시기(서머타임 아님)는 보정이 없다.
      final half = chart(1958, 1, 10, 9, 10);
      expect(half.solarShift, 0);
      expect(half.sajuHour, SajuHour.sa);
      // UTC+8:30 시기의 서머타임은 한 시간.
      expect(chart(1958, 7, 10, 9, 10).sajuHour, SajuHour.jin);
    });
  });

  group('일본에서 태어난 사람', () {
    SajuChart jp(int y, int m, int d, int h, [int? min]) => SajuChart.compute(
          birth: DateTime(y, m, d),
          birthHour: h,
          birthMinute: min,
          country: BirthCountry.jp,
        );

    test('일본 표준시 그대로 나눈다: 9시 3분은 사시, 23시는 자시', () {
      expect(jp(1986, 7, 21, 9, 3).sajuHour, SajuHour.sa);
      expect(jp(1986, 7, 21, 9, 3).solarShift, 0);
      expect(jp(2024, 6, 15, 23).hour!.zhi.hanja, '子');
      expect(jp(2024, 6, 15, 23).lateNightHour, isTrue);
      expect(sajuHourAt(DateTime(1986, 7, 21), 9, 3, BirthCountry.jp), SajuHour.sa);
    });

    test('1948~1951 서머타임은 한 시간 되돌린다', () {
      expect(japanOffsetMinutes(DateTime.utc(1950, 7, 1)), 600);
      expect(japanOffsetMinutes(DateTime.utc(1952, 7, 1)), 540);
      // 서머타임 9시 30분 = 표준시 8시 30분 → 진시(7~9시).
      final dst = jp(1950, 7, 1, 9, 30);
      expect(dst.solarShift, 60);
      expect(dst.sajuHour, SajuHour.jin);
    });

    test('같은 시각도 한국 출생과 시주가 다를 수 있다', () {
      final kr = chart(1986, 7, 21, 9, 3);
      expect(kr.sajuHour, SajuHour.jin);
      expect(jp(1986, 7, 21, 9, 3).sajuHour, isNot(kr.sajuHour));
    });
  });

  group('한국 표준시 UTC+8:30 시기', () {
    test('1954-03-21 ~ 1961-08-09만 510분이다', () {
      expect(koreaOffsetMinutes(DateTime(1954, 3, 20)), 540);
      expect(koreaOffsetMinutes(DateTime(1954, 3, 21)), 510);
      expect(koreaOffsetMinutes(DateTime(1958, 1, 1)), 510);
      expect(koreaOffsetMinutes(DateTime(1961, 8, 9)), 510);
      expect(koreaOffsetMinutes(DateTime(1961, 8, 10)), 540);
      expect(koreaOffsetMinutes(DateTime(2026, 1, 1)), 540);
    });

    test('그 시기 출생도 연주·월주가 흔들리지 않는다', () {
      // 절기에서 멀리 떨어진 날은 어떤 오프셋을 쓰든 같은 답이어야 한다.
      expect(chart(1954, 7, 15).year.hanja, '甲午');
      expect(chart(1961, 7, 15).year.hanja, '辛丑');
      expect(chart(1958, 6, 10).month.zhi.hanja, '午');
    });
  });

  group('오행 분포', () {
    test('여덟 글자를 모두 센다', () {
      final c = chart(2024, 6, 15, 10);
      expect(c.elements.total, 8);
    });

    test('시간을 모르면 여섯 글자만 센다', () {
      final c = chart(2024, 6, 15);
      expect(c.elements.total, 6);
    });

    test('없는 오행과 가장 강한 오행을 찾는다', () {
      final c = chart(2024, 6, 15, 10);
      final balance = c.elements;
      for (final e in balance.missing) {
        expect(balance[e], 0);
      }
      for (final e in Ohaeng.values) {
        expect(balance[balance.strongest], greaterThanOrEqualTo(balance[e]));
      }
    });
  });

  group('음력 입력', () {
    test('음력 생일이 양력으로 바뀐다', () {
      // 1988년 음력 1월 1일은 양력 1988-02-17이다.
      final p = Profile(
        name: '테스트',
        birth: DateTime(1988, 1, 1),
        gender: Gender.unspecified,
        lunar: true,
      );
      expect(solarBirthOf(p), DateTime(1988, 2, 17));
    });

    test('양력 입력은 그대로 쓴다', () {
      final p = Profile(
        name: '테스트',
        birth: DateTime(1988, 1, 1),
        gender: Gender.unspecified,
      );
      expect(solarBirthOf(p), DateTime(1988, 1, 1));
    });

    test('음력·양력 프로필의 사주가 서로 다르다', () {
      SajuChart forLunar(bool lunar) => SajuChart.of(Profile(
            name: '테스트',
            birth: DateTime(1988, 1, 1),
            gender: Gender.unspecified,
            birthHour: 10,
            lunar: lunar,
          ));

      expect(forLunar(true).day, isNot(forLunar(false).day));
      // 양력 1/1은 입춘 전이라 정묘년, 음력 1/1(양력 2/17)은 입춘 후라 무진년.
      expect(forLunar(false).year.hanja, '丁卯');
      expect(forLunar(true).year.hanja, '戊辰');
    });
  });

  group('기본 성질', () {
    test('같은 입력은 항상 같은 결과를 낸다', () {
      final a = chart(1993, 11, 7, 15);
      final b = chart(1993, 11, 7, 15);
      expect(a.year, b.year);
      expect(a.month, b.month);
      expect(a.day, b.day);
      expect(a.hour, b.hour);
    });

    test('일간이 나 자신이다', () {
      final c = chart(1993, 11, 7, 15);
      expect(c.self, c.day.gan);
    });

    test('한글 표기가 붙는다', () {
      expect(Pillar.ofGanZhi('甲子').label, '갑자');
      expect(Pillar.ofGanZhi('癸亥').label, '계해');
      expect(Pillar.ofGanZhi('甲子').gan.ohaeng, Ohaeng.wood);
      expect(Pillar.ofGanZhi('癸亥').zhi.ohaeng, Ohaeng.water);
      expect(Pillar.ofGanZhi('甲子').zhi.animal, '쥐');
    });
  });
}
