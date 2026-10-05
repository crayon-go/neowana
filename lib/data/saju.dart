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
/// 일주·시주는 **동경 127.5도의 평균태양시**로 옮겨서 쓴다. 한국 표준시는
/// 동경 135도 기준이라 한반도의 해보다 약 30분 빠르다. 국내 명리 관행대로
/// 시진 경계를 30분 늦춰 보는 것과 같다(자시 23:30~01:30, 축시 01:30~03:30 …).
/// 표준시가 UTC+8:30이던 시기(1908~1911, 1954~1961)는 보정이 없고, 서머타임
/// 기간(1948~1951, 1955~1960, 1987~1988)은 한 시간을 더 당긴다. 출생지 경도·
/// 균시차는 보정하지 않는다.
library;

import 'package:lunar/lunar.dart' as lc;

import '../core/lang.dart' show L, josaOf, tr;

import 'profile.dart';

/// 오행.
enum Ohaeng {
  wood('목', '木'),
  fire('화', '火'),
  earth('토', '土'),
  metal('금', '金'),
  water('수', '水');

  const Ohaeng(this.koLabel, this.hanja);

  /// 한국어 원문 이름. 시드·저장·비교에는 이것을 쓴다.
  final String koLabel;
  final String hanja;

  /// 화면에 보이는 이름(지금 언어).
  String get label => L.ja ? hanja : _koLabelShown;

  // 일본어는 한자로 쓴다(辛·申처럼 한국어 이름이 같은 글자도 갈린다).
  String get _koLabelShown => switch (this) {
    Ohaeng.wood => tr('목'),
    Ohaeng.fire => tr('화'),
    Ohaeng.earth => tr('토'),
    Ohaeng.metal => tr('금'),
    Ohaeng.water => tr('수'),
  };
}

/// 받침 유무에 따라 조사를 고른다. 오행 이름(목·금 / 화·토·수)처럼 받침이 섞인
/// 말 뒤에 조사를 고정하면 '화(火)이'처럼 어긋난다. [josaOf]와 같다.
String josa(String reading, String afterConsonant, String afterVowel) =>
    josaOf(reading, afterConsonant, afterVowel);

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

  const Gan(this.koLabel, this.hanja, this.ohaeng, this.yang);

  /// 한국어 원문 이름. 시드·저장·비교에는 이것을 쓴다.
  final String koLabel;
  final String hanja;
  final Ohaeng ohaeng;
  final bool yang;

  /// 화면에 보이는 이름(지금 언어).
  /// 일본어 읽기(干支 읽는 법). 기둥 이름을 일본어로 읽어 줄 때 쓴다.
  String get jaReading => switch (this) {
    Gan.gap => 'きのえ',
    Gan.eul => 'きのと',
    Gan.byeong => 'ひのえ',
    Gan.jeong => 'ひのと',
    Gan.mu => 'つちのえ',
    Gan.gi => 'つちのと',
    Gan.gyeong => 'かのえ',
    Gan.sin => 'かのと',
    Gan.im => 'みずのえ',
    Gan.gye => 'みずのと',
  };

  String get label => L.ja ? hanja : _koLabelShown;

  // 일본어는 한자로 쓴다(辛·申처럼 한국어 이름이 같은 글자도 갈린다).
  String get _koLabelShown => switch (this) {
    Gan.gap => tr('갑'),
    Gan.eul => tr('을'),
    Gan.byeong => tr('병'),
    Gan.jeong => tr('정'),
    Gan.mu => tr('무'),
    Gan.gi => tr('기'),
    Gan.gyeong => tr('경'),
    Gan.sin => tr('신'),
    Gan.im => tr('임'),
    Gan.gye => tr('계'),
  };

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

  const Zhi(this.koLabel, this.hanja, this.ohaeng, this.koAnimal);

  /// 한국어 원문 이름. 시드·저장·비교에는 이것을 쓴다.
  final String koLabel;
  final String hanja;
  final Ohaeng ohaeng;

  /// 띠의 한국어 원문. 연지에서만 의미가 있다.
  final String koAnimal;

  /// 화면에 보이는 이름(지금 언어).
  /// 일본어 읽기(干支 읽는 법). 기둥 이름을 일본어로 읽어 줄 때 쓴다.
  String get jaReading => switch (this) {
    Zhi.ja => 'ね',
    Zhi.chuk => 'うし',
    Zhi.inn => 'とら',
    Zhi.myo => 'う',
    Zhi.jin => 'たつ',
    Zhi.sa => 'み',
    Zhi.oh => 'うま',
    Zhi.mi => 'ひつじ',
    Zhi.sin => 'さる',
    Zhi.yu => 'とり',
    Zhi.sul => 'いぬ',
    Zhi.hae => 'い',
  };

  String get label => L.ja ? hanja : _koLabelShown;

  // 일본어는 한자로 쓴다(辛·申처럼 한국어 이름이 같은 글자도 갈린다).
  String get _koLabelShown => switch (this) {
    Zhi.ja => tr('자'),
    Zhi.chuk => tr('축'),
    Zhi.inn => tr('인'),
    Zhi.myo => tr('묘'),
    Zhi.jin => tr('진'),
    Zhi.sa => tr('사'),
    Zhi.oh => tr('오'),
    Zhi.mi => tr('미'),
    Zhi.sin => tr('신'),
    Zhi.yu => tr('유'),
    Zhi.sul => tr('술'),
    Zhi.hae => tr('해'),
  };

  /// 띠(지금 언어). 연지에서만 의미가 있다.
  String get animal => switch (this) {
    Zhi.ja => tr('쥐'),
    Zhi.chuk => tr('소'),
    Zhi.inn => tr('호랑이'),
    Zhi.myo => tr('토끼'),
    Zhi.jin => tr('용'),
    Zhi.sa => tr('뱀'),
    Zhi.oh => tr('말'),
    Zhi.mi => tr('양'),
    Zhi.sin => tr('원숭이'),
    Zhi.yu => tr('닭'),
    Zhi.sul => tr('개'),
    Zhi.hae => tr('돼지'),
  };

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
  /// 한국어는 '병인', 일본어는 한자가 이미 보이므로 읽는 법 'ひのえとら'.
  String get label =>
      L.ja ? '${gan.jaReading}${zhi.jaReading}' : '${gan.label}${zhi.label}';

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
    this.solarTime,
    this.solarShift = 0,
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

  /// 시주를 정한 시각(동경 127.5도 기준). 시간을 모르면 null.
  final DateTime? solarTime;

  /// 벽시계에서 당긴 분(지금 표준시면 30). 시간을 모르면 0.
  final int solarShift;

  /// 화면에 밝히는 보정 문구의 앞부분. 예: '30분 당긴', '1시간 30분 당긴'.
  String get shiftLabel {
    final h = solarShift ~/ 60;
    final m = solarShift % 60;
    if (h > 0 && m > 0) return tr('{h}시간 {m}분', {'h': h, 'm': m});
    if (h > 0) return tr('{h}시간', {'h': h});
    if (m > 0) return tr('{m}분', {'m': m});
    return '';
  }

  /// 일주가 다음 날로 넘어가는 출생을 한 줄로 밝힌다. 해당하지 않으면 null.
  String? get lateNightNote {
    if (!lateNightHour) return null;
    return solarShift == 0
        ? tr('밤 11시대(자시) 출생은 다음 날 일주로 계산해요.')
        : tr(
            '태어난 시각을 {shift} 당기면 밤 11시대(자시)라 다음 날 일주로 계산해요.',
            {'shift': shiftLabel},
          );
  }

  final bool hourKnown;

  /// 시주의 시진. 시간을 모르면 null.
  SajuHour? get sajuHour => hour == null ? null : SajuHour.values[hour!.zhi.index];

  /// 보정한 시각으로 23시대 출생. 유파에 따라 일주가 갈리는 구간이라 화면에서 밝혀야 한다.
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
    country: profile.birthCountry,
  );

  /// 순수 계산 진입점. 테스트가 Profile 없이 부를 수 있게 분리해 둔다.
  ///
  /// [birth]는 **양력** 생년월일이어야 한다.
  static SajuChart compute({
    required DateTime birth,
    int? birthHour,
    int? birthMinute,
    BirthCountry country = BirthCountry.kr,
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
    // 벽시계 값을 UTC 그릇에 담는다. 기기 시간대가 서울이면 DateTime()이
    // 서머타임 틈의 시각을 한 시간 옮기고, 빼기도 전환을 건너며 어긋난다.
    final local = DateTime.utc(
      birth.year,
      birth.month,
      birth.day,
      hour,
      birthMinute ?? 0,
    );

    // 일주·시주 — 동경 127.5도의 해 시각. 시간을 모르면 정오 그대로 둔다.
    final solar = birthHour == null ? local : solarTimeOf(local, country);
    final localLunar = _lunarOf(solar);

    // 연주·월주 — 절기 비교를 위해 베이징 시간으로 옮긴다.
    final beijing = local.subtract(
      Duration(minutes: country.offsetMinutes(local) - 480),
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
      solarTime: birthHour == null ? null : solar,
      solarShift: local.difference(solar).inMinutes,
      hourKnown: birthHour != null,
      // 보정해서 전날 밤이 된 0시대 출생은 일주가 적어 낸 날 그대로라 넣지 않는다.
      lateNightHour:
          birthHour != null && solar.hour == 23 && solar.day == local.day,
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

/// 한국 벽시계의 UTC 오프셋(분). 서머타임을 포함한다.
///
/// IANA tz 데이터베이스(Asia/Seoul)의 전환 기록을 옮겨 적었다. 각 항목은 그
/// 오프셋이 시작되는 벽시계 시각이다. 서머타임이 끝나며 한 시간이 겹치는
/// 구간은 표준시로 본다(어느 쪽이든 시진·절기가 갈리는 일은 드물다).
int koreaOffsetMinutes(DateTime local) {
  final t = DateTime.utc(
    local.year,
    local.month,
    local.day,
    local.hour,
    local.minute,
  );
  var offset = 507; // 1908년 이전: 서울 평균태양시
  for (final (start, minutes) in _koreaOffsets) {
    if (t.isBefore(start)) break;
    offset = minutes;
  }
  return offset;
}

final _koreaOffsets = <(DateTime, int)>[
  (DateTime.utc(1908, 4, 1), 510),
  (DateTime.utc(1912, 1, 1), 540),
  (DateTime.utc(1948, 6, 1, 1), 600),
  (DateTime.utc(1948, 9, 12, 23), 540),
  (DateTime.utc(1949, 4, 3, 1), 600),
  (DateTime.utc(1949, 9, 10, 23), 540),
  (DateTime.utc(1950, 4, 1, 1), 600),
  (DateTime.utc(1950, 9, 9, 23), 540),
  (DateTime.utc(1951, 5, 6, 1), 600),
  (DateTime.utc(1951, 9, 8, 23), 540),
  (DateTime.utc(1954, 3, 21), 510),
  (DateTime.utc(1955, 5, 5, 1), 570),
  (DateTime.utc(1955, 9, 8, 23), 510),
  (DateTime.utc(1956, 5, 20, 1), 570),
  (DateTime.utc(1956, 9, 29, 23), 510),
  (DateTime.utc(1957, 5, 5, 1), 570),
  (DateTime.utc(1957, 9, 21, 23), 510),
  (DateTime.utc(1958, 5, 4, 1), 570),
  (DateTime.utc(1958, 9, 20, 23), 510),
  (DateTime.utc(1959, 5, 3, 1), 570),
  (DateTime.utc(1959, 9, 19, 23), 510),
  (DateTime.utc(1960, 5, 1, 1), 570),
  (DateTime.utc(1960, 9, 17, 23), 510),
  (DateTime.utc(1961, 8, 10), 540),
  (DateTime.utc(1987, 5, 10, 3), 600),
  (DateTime.utc(1987, 10, 11, 2), 540),
  (DateTime.utc(1988, 5, 8, 3), 600),
  (DateTime.utc(1988, 10, 9, 2), 540),
];

/// 일본 벽시계의 UTC 오프셋(분). IANA tz(Asia/Tokyo) 전환표, 1948~1951 서머타임 포함.
int japanOffsetMinutes(DateTime local) {
  final t = DateTime.utc(
    local.year,
    local.month,
    local.day,
    local.hour,
    local.minute,
  );
  var offset = 558; // 1888년 이전: 도쿄 평균태양시
  for (final (start, minutes) in _japanOffsets) {
    if (t.isBefore(start)) break;
    offset = minutes;
  }
  return offset;
}

final _japanOffsets = <(DateTime, int)>[
  (DateTime.utc(1888, 1, 1), 540),
  (DateTime.utc(1948, 5, 2, 1), 600),
  (DateTime.utc(1948, 9, 12), 540),
  (DateTime.utc(1949, 4, 3, 1), 600),
  (DateTime.utc(1949, 9, 11), 540),
  (DateTime.utc(1950, 5, 7, 1), 600),
  (DateTime.utc(1950, 9, 10), 540),
  (DateTime.utc(1951, 5, 6, 1), 600),
  (DateTime.utc(1951, 9, 9), 540),
];

/// 태어난 나라. 시주를 정하는 기준 경선과 그 나라의 표준시 역사가 다르다.
///
/// - 한국: 동경 127.5도 기준(지금 한국 표준시에서 30분 뺀다, 국내 만세력 관행).
/// - 일본: 일본 표준시의 기준 경선(동경 135도, 아카시)이 곧 기준이라 서머타임만 되돌린다.
enum BirthCountry {
  kr('KR', 510),
  jp('JP', 540);

  const BirthCountry(this.code, this.meridianMinutes);

  /// 저장 값(ISO 국가 코드).
  final String code;

  /// 시주 기준 경선의 UTC 오프셋(분). 동경 127.5도 = 510, 135도 = 540.
  final int meridianMinutes;

  int offsetMinutes(DateTime local) => switch (this) {
    BirthCountry.kr => koreaOffsetMinutes(local),
    BirthCountry.jp => japanOffsetMinutes(local),
  };

  /// 지금 언어로 된 나라 이름.
  String get label => switch (this) {
    BirthCountry.kr => tr('한국'),
    BirthCountry.jp => tr('일본'),
  };

  static BirthCountry? byCode(String? code) {
    for (final c in values) {
      if (c.code == code) return c;
    }
    return null;
  }

  /// 새 프로필의 기본값. 일본어로 쓰는 사람은 일본에서 태어났을 가능성이 크다.
  static BirthCountry get forCurrentLang => L.ja ? jp : kr;
}

/// 시주를 정하는 시각. 한국은 동경 127.5도(UTC+8:30) 평균태양시라 지금의 한국 표준시면
/// 30분을 빼고, 일본은 표준시 그대로(서머타임만 되돌린다).
/// 벽시계 값을 UTC 그릇에 담아 돌려준다(시간대 계산이 끼어들지 않게).
DateTime solarTimeOf(DateTime local, [BirthCountry country = BirthCountry.kr]) =>
    DateTime.utc(
      local.year,
      local.month,
      local.day,
      local.hour,
      local.minute,
    ).subtract(Duration(
        minutes: country.offsetMinutes(local) - country.meridianMinutes));

/// 벽시계 시각이 속한 시진(보정 후). [date]는 양력 생일 — 시대마다 보정 폭이 다르다.
SajuHour sajuHourAt(
  DateTime date,
  int hour, [
  int minute = 0,
  BirthCountry country = BirthCountry.kr,
]) =>
    SajuHour.of(solarTimeOf(
      DateTime.utc(date.year, date.month, date.day, hour, minute),
      country,
    ).hour);
