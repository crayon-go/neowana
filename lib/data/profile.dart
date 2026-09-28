import '../core/today.dart';
import 'birth_date.dart';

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
  });

  final String name;
  final BirthDate birth;
  final Gender gender;

  /// 태어난 시(0~23). 모르는 경우 null — 사주에서 '시 모름'은 흔한 케이스다.
  final int? birthHour;

  /// 태어난 시간이 속한 시진. 모르면 null.
  SajuHour? get sajuHour => birthHour == null ? null : SajuHour.of(birthHour!);

  /// 태어난 분(0~59). 시만 알고 분을 모르면 null이고 정시로 계산한다.
  final int? birthMinute;

  /// 예: '15시 25분', 분을 모르면 '15시'. 시를 모르면 null.
  String? get birthTimeLabel => birthHour == null
      ? null
      : birthMinute == null
      ? '$birthHour시'
      : '$birthHour시 $birthMinute분';

  /// 음력 생일 여부
  final bool lunar;
  final bool leapMonth;
  final bool birthTimeNeedsReview;

  DateTime get solarBirth => birth.toSolar(lunar: lunar, leapMonth: leapMonth);

  String? get validationError {
    final error = birth.validationError(lunar: lunar, leapMonth: leapMonth);
    if (error != null) return error;
    if (birthHour != null && (birthHour! < 0 || birthHour! > 23)) {
      return '태어난 시간은 0시부터 23시까지 선택해 주세요.';
    }
    if (birthMinute != null &&
        (birthHour == null || birthMinute! < 0 || birthMinute! > 59)) {
      return '태어난 분은 시와 함께 0분부터 59분까지 선택해 주세요.';
    }
    if (name.runes.length > 12) return '이름은 12자 이내로 입력해 주세요.';
    if (solarBirth.isAfter(Today.instance.date)) return '미래의 생일은 입력할 수 없어요.';
    return null;
  }

  bool get isValid => validationError == null;

  /// 12간지
  String get zodiacAnimal {
    const animals = [
      '원숭이',
      '닭',
      '개',
      '돼지',
      '쥐',
      '소',
      '호랑이',
      '토끼',
      '용',
      '뱀',
      '말',
      '양',
    ];
    return animals[solarBirth.year % 12];
  }

  /// 별자리
  String get starSign {
    final solar = solarBirth;
    final md = solar.month * 100 + solar.day;
    if (md >= 322 && md <= 419) return '양자리';
    if (md >= 420 && md <= 520) return '황소자리';
    if (md >= 521 && md <= 621) return '쌍둥이자리';
    if (md >= 622 && md <= 722) return '게자리';
    if (md >= 723 && md <= 822) return '사자자리';
    if (md >= 823 && md <= 922) return '처녀자리';
    if (md >= 923 && md <= 1022) return '천칭자리';
    if (md >= 1023 && md <= 1121) return '전갈자리';
    if (md >= 1122 && md <= 1221) return '사수자리';
    if (md >= 1222 || md <= 119) return '염소자리';
    if (md >= 120 && md <= 218) return '물병자리';
    return '물고기자리';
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
        ].any((key) => json.containsKey(key) && json[key] is! bool)) {
      throw const FormatException('프로필 정보 형식이 올바르지 않아요.');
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
    );
  }
}

enum Gender {
  female('여성'),
  male('남성'),
  unspecified('선택 안 함');

  const Gender(this.label);
  final String label;
}

/// 12지시(시진).
///
/// 시주는 시진으로 정해진다. 분은 절기 경계의 연주·월주에만 영향을 준다.
enum SajuHour {
  ja('자시', '밤 11시 ~ 새벽 1시', 23),
  chuk('축시', '새벽 1시 ~ 3시', 1),
  inn('인시', '새벽 3시 ~ 5시', 3),
  myo('묘시', '아침 5시 ~ 7시', 5),
  jin('진시', '아침 7시 ~ 9시', 7),
  sa('사시', '오전 9시 ~ 11시', 9),
  oh('오시', '낮 11시 ~ 오후 1시', 11),
  mi('미시', '오후 1시 ~ 3시', 13),
  sin('신시', '오후 3시 ~ 5시', 15),
  yu('유시', '저녁 5시 ~ 7시', 17),
  sul('술시', '저녁 7시 ~ 9시', 19),
  hae('해시', '밤 9시 ~ 11시', 21);

  const SajuHour(this.label, this.range, this.startHour);

  final String label;
  final String range;

  /// 이 시진이 시작되는 시(0~23)
  final int startHour;

  /// 자시가 23시에 시작하므로 한 시간 밀어서 나눈다.
  static SajuHour of(int hour) {
    RangeError.checkValueInInterval(hour, 0, 23, 'hour');
    return values[((hour + 1) % 24) ~/ 2];
  }
}
