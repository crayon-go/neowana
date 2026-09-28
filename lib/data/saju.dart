/// 사주(四柱) 계산.
///
/// 지금까지 이 앱의 모든 콘텐츠는 생년월일을 해싱한 결정론적 난수였다.
/// 여기는 다르다. **실제 명리 계산**이고, 사주를 아는 사용자는 일주가 틀리면
/// 즉시 알아챈다. 그래서 계산은 직접 구현하지 않고 검증된 `lunar` 패키지에
/// 맡기고, `test/saju_test.dart`가 공개 기준일로 그 결과를 직접 검증한다.
///
/// ## 이 파일이 책임지는 두 가지 보정
///
/// `lunar`는 중국 라이브러리이고 **절기(節氣) 시각을 UTC+8(베이징 시간)으로**
/// 낸다(`ShouXingUtil.qiAccurate`가 `ONE_THIRD`=8시간을 더한다). 한국 만세력은
/// 절기를 KST(UTC+9)로 싣는다. 그래서 연주·월주를 물을 때는 태어난 시각을
/// 베이징 시간으로 옮겨서 넘긴다. 이 보정을 빼면 절기 경계 1시간 안에 태어난
/// 사람의 연주·월주가 통째로 틀린다.
///
/// 반대로 일주·시주는 **적어 낸 벽시계 시각 그대로** 쓴다(경도 보정 미적용).
/// 네이버 만세력을 포함한 국내 다수 관행과 같은 기준이다.
library;

import 'package:lunar/lunar.dart' as lc;

import 'profile.dart';

/// 오행.
enum Ohaeng {
  wood('목', '木'),
  fire('화', '火'),
  earth('토', '土'),
  metal('금', '金'),
  water('수', '水');

  const Ohaeng(this.label, this.hanja);
  final String label;
  final String hanja;
}

/// 받침 유무에 따라 조사를 고른다.
///
/// 오행 이름은 받침이 있는 것(목·금)과 없는 것(화·토·수)이 섞여 있어 조사를
/// 고정하면 '화(火)이'처럼 어긋난다. 괄호 안 한자는 앞 음절과 같이 읽으므로
/// [reading]의 마지막 글자만 본다.
String josa(String reading, String afterConsonant, String afterVowel) {
  if (reading.isEmpty) return afterVowel;
  final code = reading.codeUnitAt(reading.length - 1) - 0xAC00;
  final hasFinal = code >= 0 && code < 11172 && code % 28 != 0;
  return hasFinal ? afterConsonant : afterVowel;
}

/// 천간 10개. 순서가 곧 갑자 순환의 순서라 바꾸면 안 된다.
enum Gan {
  gap('갑', '甲', Ohaeng.wood, true),
  eul('을', '乙', Ohaeng.wood, false),
  byeong('병', '丙', Ohaeng.fire, true),
  jeong('정', '丁', Ohaeng.fire, false),
  mu('무', '戊', Ohaeng.earth, true),
  gi('기', '己', Ohaeng.earth, false),
  gyeong('경', '庚', Ohaeng.metal, true),
  sin('신', '辛', Ohaeng.metal, false),
  im('임', '壬', Ohaeng.water, true),
  gye('계', '癸', Ohaeng.water, false);

  const Gan(this.label, this.hanja, this.ohaeng, this.yang);
  final String label;
  final String hanja;
  final Ohaeng ohaeng;
  final bool yang;

  static Gan ofHanja(String h) => values.firstWhere((g) => g.hanja == h);
}

/// 지지 12개.
enum Zhi {
  ja('자', '子', Ohaeng.water, '쥐'),
  chuk('축', '丑', Ohaeng.earth, '소'),
  inn('인', '寅', Ohaeng.wood, '호랑이'),
  myo('묘', '卯', Ohaeng.wood, '토끼'),
  jin('진', '辰', Ohaeng.earth, '용'),
  sa('사', '巳', Ohaeng.fire, '뱀'),
  oh('오', '午', Ohaeng.fire, '말'),
  mi('미', '未', Ohaeng.earth, '양'),
  sin('신', '申', Ohaeng.metal, '원숭이'),
  yu('유', '酉', Ohaeng.metal, '닭'),
  sul('술', '戌', Ohaeng.earth, '개'),
  hae('해', '亥', Ohaeng.water, '돼지');

  const Zhi(this.label, this.hanja, this.ohaeng, this.animal);
  final String label;
  final String hanja;
  final Ohaeng ohaeng;

  /// 띠. 연지에서만 의미가 있다.
  final String animal;

  static Zhi ofHanja(String h) => values.firstWhere((z) => z.hanja == h);
}

/// 기둥 하나(간 + 지).
class Pillar {
  const Pillar(this.gan, this.zhi);

  /// `lunar`가 주는 '甲子' 두 글자를 뜯어 만든다.
  factory Pillar.ofGanZhi(String ganZhi) =>
      Pillar(Gan.ofHanja(ganZhi[0]), Zhi.ofHanja(ganZhi[1]));

  final Gan gan;
  final Zhi zhi;

  /// 예: '갑자'
  String get label => '${gan.label}${zhi.label}';

  /// 예: '甲子'
  String get hanja => '${gan.hanja}${zhi.hanja}';

  @override
  String toString() => hanja;

  @override
  bool operator ==(Object other) =>
      other is Pillar && other.gan == gan && other.zhi == zhi;

  @override
  int get hashCode => Object.hash(gan, zhi);
}

/// 여덟 글자의 오행 분포.
class OhaengBalance {
  const OhaengBalance(this.counts);

  final Map<Ohaeng, int> counts;

  int operator [](Ohaeng e) => counts[e] ?? 0;

  int get total => counts.values.fold(0, (a, b) => a + b);

  /// 가장 많은 오행. 동수면 오행 선언 순서(목화토금수)가 앞선 쪽.
  Ohaeng get strongest =>
      Ohaeng.values.reduce((a, b) => this[a] >= this[b] ? a : b);

  /// 하나도 없는 오행. 명리에서 "없는 오행"은 해설의 핵심 소재다.
  List<Ohaeng> get missing => Ohaeng.values.where((e) => this[e] == 0).toList();

  static OhaengBalance of(Iterable<Pillar> pillars) {
    final counts = {for (final e in Ohaeng.values) e: 0};
    for (final p in pillars) {
      counts[p.gan.ohaeng] = counts[p.gan.ohaeng]! + 1;
      counts[p.zhi.ohaeng] = counts[p.zhi.ohaeng]! + 1;
    }
    return OhaengBalance(counts);
  }
}

/// 사주 원국. 평생 바뀌지 않으므로 날짜를 받지 않는다.
class SajuChart {
  const SajuChart({
    required this.year,
    required this.month,
    required this.day,
    required this.hour,
    required this.solarBirth,
    required this.hourKnown,
    required this.lateNightHour,
  });

  final Pillar year;
  final Pillar month;
  final Pillar day;

  /// 시주. 태어난 시간을 모르면 null — 사주에서 '시 모름'은 흔한 경우다.
  final Pillar? hour;

  /// 음력으로 입력했다면 변환된 양력 생일. 양력 입력이면 입력값 그대로.
  final DateTime solarBirth;

  final bool hourKnown;

  /// 23시대 출생. 유파에 따라 일주가 갈리는 구간이라 화면에서 밝혀야 한다.
  final bool lateNightHour;

  /// 일간이 곧 '나 자신'이다. 해설의 중심축.
  Gan get self => day.gan;

  List<Pillar> get pillars => [year, month, day, if (hour != null) hour!];

  OhaengBalance get elements => OhaengBalance.of(pillars);

  /// 입춘 기준 띠. 1월~2월 초 출생은 달력 해의 띠와 다를 수 있다.
  String get animal => year.zhi.animal;

  static SajuChart of(Profile profile) => compute(
    birth: solarBirthOf(profile),
    birthHour: profile.birthHour,
    birthMinute: profile.birthMinute,
  );

  /// 순수 계산 진입점. 테스트가 Profile 없이 부를 수 있게 분리해 둔다.
  ///
  /// [birth]는 **양력** 생년월일이어야 한다.
  static SajuChart compute({
    required DateTime birth,
    int? birthHour,
    int? birthMinute,
  }) {
    if (birthHour != null) {
      RangeError.checkValueInInterval(birthHour, 0, 23, 'birthHour');
    }
    if (birthMinute != null) {
      if (birthHour == null) {
        throw ArgumentError.value(birthMinute, 'birthMinute', '시 없이 분만 줄 수 없다');
      }
      RangeError.checkValueInInterval(birthMinute, 0, 59, 'birthMinute');
    }
    // 시간을 모르면 정오로 본다. 자정·23시 경계에서 멀어 일주가 흔들리지 않고
    // 절기 경계에 걸릴 확률도 가장 낮다.
    final hour = birthHour ?? 12;
    final local = DateTime(
      birth.year,
      birth.month,
      birth.day,
      hour,
      birthMinute ?? 0,
    );

    // 일주·시주 — 적어 낸 벽시계 시각 그대로.
    final localLunar = _lunarOf(local);

    // 연주·월주 — 절기 비교를 위해 베이징 시간으로 옮긴다.
    final beijing = local.subtract(
      Duration(minutes: koreaOffsetMinutes(local) - 480),
    );
    final beijingLunar = _lunarOf(beijing);

    return SajuChart(
      year: Pillar.ofGanZhi(beijingLunar.getYearInGanZhiExact()),
      month: Pillar.ofGanZhi(beijingLunar.getMonthInGanZhiExact()),
      day: Pillar.ofGanZhi(localLunar.getDayInGanZhiExact()),
      hour: birthHour == null
          ? null
          : Pillar.ofGanZhi(localLunar.getTimeInGanZhi()),
      solarBirth: birth,
      hourKnown: birthHour != null,
      lateNightHour: birthHour == 23,
    );
  }

  static lc.Lunar _lunarOf(DateTime t) => lc.Solar.fromYmdHms(
    t.year,
    t.month,
    t.day,
    t.hour,
    t.minute,
    0,
  ).getLunar();
}

/// 음력으로 입력한 생일을 양력으로 바꾼다. 양력이면 그대로 돌려준다.
DateTime solarBirthOf(Profile profile) => profile.solarBirth;

/// 한국 표준시의 UTC 오프셋(분).
///
/// 1954-03-21 ~ 1961-08-09 사이 한국은 UTC+8:30을 썼다. 이 구간에 태어난
/// 사람의 절기 비교를 30분 틀리게 하지 않으려면 필요하다.
int koreaOffsetMinutes(DateTime local) {
  final halfHourEra =
      !local.isBefore(DateTime(1954, 3, 21)) &&
      local.isBefore(DateTime(1961, 8, 10));
  return halfHourEra ? 510 : 540;
}
