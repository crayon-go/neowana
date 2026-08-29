/// 사용자 프로필. 서버에 보내지 않고 기기에만 저장한다.
///
/// 개인정보를 서버로 보내지 않는 설계는 비용 절감이 아니라 심사 통과를 위한
/// 선택이다. 생년월일을 수집·전송하면 Play Console 데이터 세이프티 신고 항목이
/// 늘어나고 개인정보처리방침 요구사항도 무거워진다.
class Profile {
  const Profile({
    required this.name,
    required this.birth,
    required this.gender,
    this.birthHour,
    this.lunar = false,
  });

  final String name;
  final DateTime birth;
  final Gender gender;

  /// 태어난 시(0~23). 모르는 경우 null — 사주에서 '시 모름'은 흔한 케이스다.
  final int? birthHour;

  /// 태어난 시간이 속한 시진. 모르면 null.
  SajuHour? get sajuHour => birthHour == null ? null : SajuHour.of(birthHour!);

  /// 음력 생일 여부
  final bool lunar;

  /// 12간지
  String get zodiacAnimal {
    const animals = ['원숭이', '닭', '개', '돼지', '쥐', '소', '호랑이', '토끼', '용', '뱀', '말', '양'];
    return animals[birth.year % 12];
  }

  /// 별자리
  String get starSign {
    final md = birth.month * 100 + birth.day;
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
        'lunar': lunar,
      };

  static Profile fromJson(Map<String, dynamic> json) => Profile(
        name: json['name'] as String,
        birth: DateTime.parse(json['birth'] as String),
        gender: Gender.values.firstWhere(
          (g) => g.name == json['gender'],
          orElse: () => Gender.unspecified,
        ),
        birthHour: json['birthHour'] as int?,
        lunar: json['lunar'] as bool? ?? false,
      );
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
/// 사주는 하루를 두 시간씩 열둘로 나눠 본다. 그래서 태어난 시간을 분 단위까지
/// 받아도 정확도가 올라가지 않는다 — 같은 시진에 들어가면 같은 값이 된다.
/// 입력을 12칸으로 줄이면 이탈도 줄고, 사용자가 "왜 시간 단위인지"도 알게 된다.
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
  static SajuHour of(int hour) => values[((hour + 1) % 24) ~/ 2];
}
