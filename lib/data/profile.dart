import '../core/lang.dart';
import '../core/today.dart';
import 'birth_date.dart';
import 'saju.dart' show BirthCountry, sajuHourAt;

/// 입력한 달력과 원시 생일을 보존하는 프로필.
class Profile {
  Profile({
    required this.name,
    required DateTime birth,
    required this.gender,
    this.birthHour,
    this.birthMinute,
    this.lunar = false,
    this.leapMonth = false,
    this.birthTimeNeedsReview = false,
    this.birthCountry = BirthCountry.kr,
  }) : birth = BirthDate.fromDateTime(birth);

  const Profile.fromBirthDate({
    required this.name,
    required this.birth,
    required this.gender,
    this.birthHour,
    this.birthMinute,
    this.lunar = false,
    this.leapMonth = false,
    this.birthTimeNeedsReview = false,
    this.birthCountry = BirthCountry.kr,
  });

  final String name;
  final BirthDate birth;
  final Gender gender;

  /// 태어난 나라. 시주 보정 기준이 나라마다 다르다(BirthCountry). 기존 프로필은 한국.
  final BirthCountry birthCountry;

  /// 태어난 시(0~23). 모르는 경우 null — 사주에서 '시 모름'은 흔한 케이스다.
  final int? birthHour;

  /// 태어난 시간이 속한 시진(동경 127.5도 보정 후, 시주와 같다). 모르면 null.
  SajuHour? get sajuHour {
    if (birthHour == null) return null;
    DateTime date;
    try {
      date = solarBirth;
    } on FormatException {
      // 잘못된 음력 날짜도 화면에는 보여야 한다. 보정 폭은 입력한 해로 본다.
      date = DateTime(birth.year, birth.month, birth.day);
    }
    return sajuHourAt(date, birthHour!, birthMinute ?? 0, birthCountry);
  }

  /// 운세 시드 전용: 보정 전 벽시계 시각의 두 시간 칸. 시주 보정을 바꿔도
  /// 사용자의 오늘 운세·타로·신년운세가 바뀌지 않게 따로 둔다.
  int? get hourSeedBlock =>
      birthHour == null ? null : SajuHour.of(birthHour!).index;

  /// 태어난 분(0~59). 시만 알고 분을 모르면 null이고 정시로 계산한다.
  final int? birthMinute;

  /// 예: '15시 25분', 분을 모르면 '15시'. 시를 모르면 null.
  String? get birthTimeLabel => birthHour == null
      ? null
      : birthMinute == null
      ? tr('{h}시', {'h': birthHour})
      : tr('{h}시 {m}분', {'h': birthHour, 'm': birthMinute});

  /// 음력 생일 여부
  final bool lunar;
  final bool leapMonth;
  final bool birthTimeNeedsReview;

  DateTime get solarBirth => birth.toSolar(lunar: lunar, leapMonth: leapMonth);

  String? get validationError {
    final error = birth.validationError(lunar: lunar, leapMonth: leapMonth);
    if (error != null) return error;
    if (birthHour != null && (birthHour! < 0 || birthHour! > 23)) {
      return tr('태어난 시간은 0시부터 23시까지 선택해 주세요.');
    }
    if (birthMinute != null &&
        (birthHour == null || birthMinute! < 0 || birthMinute! > 59)) {
      return tr('태어난 분은 시와 함께 0분부터 59분까지 선택해 주세요.');
    }
    if (name.runes.length > 12) return tr('이름은 12자 이내로 입력해 주세요.');
    if (solarBirth.isAfter(Today.instance.date)) return tr('미래의 생일은 입력할 수 없어요.');
    return null;
  }

  bool get isValid => validationError == null;

  /// 12간지
  String get zodiacAnimal {
    final animals = [
      tr('원숭이'),
      tr('닭'),
      tr('개'),
      tr('돼지'),
      tr('쥐'),
      tr('소'),
      tr('호랑이'),
      tr('토끼'),
      tr('용'),
      tr('뱀'),
      tr('말'),
      tr('양'),
    ];
    return animals[solarBirth.year % 12];
  }

  /// 별자리
  String get starSign {
    final solar = solarBirth;
    final md = solar.month * 100 + solar.day;
    if (md >= 322 && md <= 419) return tr('양자리');
    if (md >= 420 && md <= 520) return tr('황소자리');
    if (md >= 521 && md <= 621) return tr('쌍둥이자리');
    if (md >= 622 && md <= 722) return tr('게자리');
    if (md >= 723 && md <= 822) return tr('사자자리');
    if (md >= 823 && md <= 922) return tr('처녀자리');
    if (md >= 923 && md <= 1022) return tr('천칭자리');
    if (md >= 1023 && md <= 1121) return tr('전갈자리');
    if (md >= 1122 && md <= 1221) return tr('사수자리');
    if (md >= 1222 || md <= 119) return tr('염소자리');
    if (md >= 120 && md <= 218) return tr('물병자리');
    return tr('물고기자리');
  }

  Map<String, dynamic> toJson() => {
    'name': name,
    'birth': birth.toIso8601String(),
    'gender': gender.name,
    'birthHour': birthHour,
    'birthMinute': birthMinute,
    'lunar': lunar,
    'leapMonth': leapMonth,
    'birthTimeNeedsReview': birthTimeNeedsReview,
    // 한국은 적지 않는다 — 기존 프로필·서버 문서·지문이 그대로 남는다.
    if (birthCountry != BirthCountry.kr) 'birthCountry': birthCountry.code,
  };

  static Profile fromJson(Map<String, dynamic> json) {
    if (json['name'] is! String ||
        json['birth'] is! String ||
        json['gender'] is! String ||
        !Gender.values.any((g) => g.name == json['gender']) ||
        (json['birthHour'] != null && json['birthHour'] is! int) ||
        (json['birthMinute'] != null && json['birthMinute'] is! int) ||
        [
          'lunar',
          'leapMonth',
          'birthTimeNeedsReview',
        ].any((key) => json.containsKey(key) && json[key] is! bool) ||
        (json['birthCountry'] != null &&
            (json['birthCountry'] is! String ||
                BirthCountry.byCode(json['birthCountry'] as String) == null))) {
      throw FormatException(tr('프로필 정보 형식이 올바르지 않아요.'));
    }
    return Profile.fromBirthDate(
      name: json['name'] as String,
      birth: BirthDate.parse(json['birth'] as String),
      gender: Gender.values.firstWhere((g) => g.name == json['gender']),
      birthHour: json['birthHour'] as int?,
      birthMinute: json['birthMinute'] as int?,
      lunar: json['lunar'] as bool? ?? false,
      leapMonth: json['leapMonth'] as bool? ?? false,
      birthTimeNeedsReview:
          json['birthTimeNeedsReview'] as bool? ?? (json['birthHour'] != null),
      birthCountry:
          BirthCountry.byCode(json['birthCountry'] as String?) ?? BirthCountry.kr,
    );
  }
}

enum Gender {
  female('여성'),
  male('남성'),
  unspecified('선택 안 함');

  const Gender(this.koLabel);

  /// 한국어 원문 이름.
  final String koLabel;

  /// 화면에 보이는 이름(지금 언어).
  String get label => switch (this) {
    Gender.female => tr('여성'),
    Gender.male => tr('남성'),
    Gender.unspecified => tr('선택 안 함'),
  };
}

/// 12지시(시진).
///
/// 시주는 시진으로 정해진다. 분은 절기 경계의 연주·월주에만 영향을 준다.
enum SajuHour {
  ja('자시', '밤 11시 30분 ~ 새벽 1시 30분', 23),
  chuk('축시', '새벽 1시 30분 ~ 3시 30분', 1),
  inn('인시', '새벽 3시 30분 ~ 5시 30분', 3),
  myo('묘시', '아침 5시 30분 ~ 7시 30분', 5),
  jin('진시', '아침 7시 30분 ~ 9시 30분', 7),
  sa('사시', '오전 9시 30분 ~ 11시 30분', 9),
  oh('오시', '낮 11시 30분 ~ 오후 1시 30분', 11),
  mi('미시', '오후 1시 30분 ~ 3시 30분', 13),
  sin('신시', '오후 3시 30분 ~ 5시 30분', 15),
  yu('유시', '저녁 5시 30분 ~ 7시 30분', 17),
  sul('술시', '저녁 7시 30분 ~ 9시 30분', 19),
  hae('해시', '밤 9시 30분 ~ 11시 30분', 21);

  const SajuHour(this.koLabel, this.koRange, this.startHour);

  /// 한국어 원문 이름.
  final String koLabel;

  /// 범위의 한국어 원문.
  final String koRange;

  /// 화면에 보이는 이름(지금 언어).
  String get label => switch (this) {
    SajuHour.ja => tr('자시'),
    SajuHour.chuk => tr('축시'),
    SajuHour.inn => tr('인시'),
    SajuHour.myo => tr('묘시'),
    SajuHour.jin => tr('진시'),
    SajuHour.sa => tr('사시'),
    SajuHour.oh => tr('오시'),
    SajuHour.mi => tr('미시'),
    SajuHour.sin => tr('신시'),
    SajuHour.yu => tr('유시'),
    SajuHour.sul => tr('술시'),
    SajuHour.hae => tr('해시'),
  };

  /// 지금 한국 표준시로 본 범위(30분 보정). 1954~1961년·서머타임 출생은 다르다.
  String get range => switch (this) {
    SajuHour.ja => tr('밤 11시 30분 ~ 새벽 1시 30분'),
    SajuHour.chuk => tr('새벽 1시 30분 ~ 3시 30분'),
    SajuHour.inn => tr('새벽 3시 30분 ~ 5시 30분'),
    SajuHour.myo => tr('아침 5시 30분 ~ 7시 30분'),
    SajuHour.jin => tr('아침 7시 30분 ~ 9시 30분'),
    SajuHour.sa => tr('오전 9시 30분 ~ 11시 30분'),
    SajuHour.oh => tr('낮 11시 30분 ~ 오후 1시 30분'),
    SajuHour.mi => tr('오후 1시 30분 ~ 3시 30분'),
    SajuHour.sin => tr('오후 3시 30분 ~ 5시 30분'),
    SajuHour.yu => tr('저녁 5시 30분 ~ 7시 30분'),
    SajuHour.sul => tr('저녁 7시 30분 ~ 9시 30분'),
    SajuHour.hae => tr('밤 9시 30분 ~ 11시 30분'),
  };

  /// 이 시진이 시작되는 시(0~23), 보정한 시각 기준.
  final int startHour;

  /// 보정한 시각의 시(0~23)를 시진으로. 자시가 23시에 시작하므로 한 시간 밀어서 나눈다.
  static SajuHour of(int hour) {
    RangeError.checkValueInInterval(hour, 0, 23, 'hour');
    return values[((hour + 1) % 24) ~/ 2];
  }
}
