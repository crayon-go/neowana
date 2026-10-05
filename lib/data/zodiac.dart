/// 띠·별자리 — 사주를 모르는 사람도 아는 두 가지.
///
/// 이 앱의 나머지 기능은 생년월일을 넣어야 시작되지만, 띠와 별자리는
/// **자기 것을 이미 알고 있고 남의 것도 궁금해한다.** 그래서 12개를 한 번에
/// 보여주고 순위를 매긴다 — 내 것만 보는 화면보다 훨씬 오래 머문다.
///
/// 띠 운세는 해시가 아니다. **오늘 일진의 지지와 띠의 관계(삼합·육합·충·원진)**,
/// 그리고 일간 오행과의 생극으로 점수를 만든다. 궁합 화면과 같은 계산이라
/// "왜 오늘 이 점수인지"를 화면에 그대로 적을 수 있다.
library;

import '../core/lang.dart';
import 'saju.dart';

/// 서양 별자리 12개.
///
/// 경계 날짜는 기존 `Profile.starSign`이 쓰던 것과 **한 글자도 다르지 않다.**
/// 이미 자기 별자리를 본 사용자의 별자리가 업데이트로 바뀌면 그건 버그다.
enum StarSign {
  aries('양자리', '♈', StarElement.fire, 322, 419),
  taurus('황소자리', '♉', StarElement.earth, 420, 520),
  gemini('쌍둥이자리', '♊', StarElement.air, 521, 621),
  cancer('게자리', '♋', StarElement.water, 622, 722),
  leo('사자자리', '♌', StarElement.fire, 723, 822),
  virgo('처녀자리', '♍', StarElement.earth, 823, 922),
  libra('천칭자리', '♎', StarElement.air, 923, 1022),
  scorpio('전갈자리', '♏', StarElement.water, 1023, 1121),
  sagittarius('사수자리', '♐', StarElement.fire, 1122, 1221),
  capricorn('염소자리', '♑', StarElement.earth, 1222, 119),
  aquarius('물병자리', '♒', StarElement.air, 120, 218),
  pisces('물고기자리', '♓', StarElement.water, 219, 321);

  const StarSign(this.koLabel, this.symbol, this.element, this.from, this.to);

  /// 한국어 원문 이름. 정렬·비교에는 이것을 쓴다.
  final String koLabel;

  /// 화면에 보이는 이름(지금 언어).
  String get label => switch (this) {
    StarSign.aries => tr('양자리'),
    StarSign.taurus => tr('황소자리'),
    StarSign.gemini => tr('쌍둥이자리'),
    StarSign.cancer => tr('게자리'),
    StarSign.leo => tr('사자자리'),
    StarSign.virgo => tr('처녀자리'),
    StarSign.libra => tr('천칭자리'),
    StarSign.scorpio => tr('전갈자리'),
    StarSign.sagittarius => tr('사수자리'),
    StarSign.capricorn => tr('염소자리'),
    StarSign.aquarius => tr('물병자리'),
    StarSign.pisces => tr('물고기자리'),
  };

  /// 천문 기호. 이모지보다 이 기호가 별자리답고 다크 테마에서 깔끔하다.
  final String symbol;
  final StarElement element;

  /// 시작·끝을 `월*100 + 일`로 적은 것. 염소자리만 해를 넘는다.
  final int from;
  final int to;

  /// 예: '3월 22일 ~ 4월 19일'
  String get range => tr('{fromMonth}월 {fromDay}일 ~ {toMonth}월 {toDay}일', {
    'fromMonth': from ~/ 100,
    'fromDay': from % 100,
    'toMonth': to ~/ 100,
    'toDay': to % 100,
  });

  static StarSign of(DateTime birth) {
    final md = birth.month * 100 + birth.day;
    for (final sign in values) {
      if (sign == capricorn) continue; // 해를 넘는 유일한 별자리 — 마지막에 본다.
      if (md >= sign.from && md <= sign.to) return sign;
    }
    return capricorn;
  }
}

/// 별자리의 4원소. 오행과 일대일로 맞지는 않지만, 이 앱은 사주 앱이라
/// 오늘의 일간 오행과 견주려면 대응이 하나 필요하다. 금(金)만 짝이 없다.
enum StarElement {
  fire('불', Ohaeng.fire),
  earth('흙', Ohaeng.earth),
  air('공기', Ohaeng.wood),
  water('물', Ohaeng.water);

  const StarElement(this.koLabel, this.ohaeng);

  /// 한국어 원문 이름.
  final String koLabel;

  /// 화면에 보이는 이름(지금 언어).
  String get label => switch (this) {
    StarElement.fire => tr('불'),
    StarElement.earth => tr('흙'),
    StarElement.air => tr('공기'),
    StarElement.water => tr('물'),
  };

  /// 견줄 때 쓰는 오행. 공기는 퍼져 나가는 성질이라 목(木)에 붙였다.
  final Ohaeng ohaeng;
}

/// 띠 하나 또는 별자리 하나의 오늘. `ZodiacEngine`이 만든다.
class SignFortune {
  const SignFortune({
    required this.label,
    required this.symbol,
    required this.score,
    required this.headline,
    required this.body,
    required this.advice,
    required this.basis,
    required this.matchLabel,
    required this.subtitle,
  });

  final String label;

  /// 이모지(띠) 또는 천문 기호(별자리).
  final String symbol;
  final int score;

  /// 한 줄 제목.
  final String headline;

  /// 세 문장. 오늘의 흐름 + 이 띠·별자리의 성향 + 오늘 할 것.
  final String body;
  final String advice;

  /// 점수의 근거. 예: '오늘 일진 병오(丙午) · 인오술 삼합'
  final String basis;

  /// 오늘 잘 맞는 상대. 예: '토끼띠'
  final String matchLabel;

  /// 목록에서 이름 아래 붙는 짧은 설명(띠는 해, 별자리는 날짜 범위).
  final String subtitle;
}

/// 띠 목록. 12지지의 선언 순서(쥐~돼지) 그대로다.
const zodiacAnimalEmoji = <Zhi, String>{
  Zhi.ja: '🐭',
  Zhi.chuk: '🐮',
  Zhi.inn: '🐯',
  Zhi.myo: '🐰',
  Zhi.jin: '🐲',
  Zhi.sa: '🐍',
  Zhi.oh: '🐴',
  Zhi.mi: '🐑',
  Zhi.sin: '🐵',
  Zhi.yu: '🐔',
  Zhi.sul: '🐶',
  Zhi.hae: '🐷',
};

/// 달력 해 기준 띠. 사주(입춘 기준)와 1~2월생이 다를 수 있다는 것은
/// 화면에서 따로 알려준다 — 조용히 다르면 사용자는 버그로 읽는다.
Zhi animalOfYear(int year) => Zhi.values[((year - 2020) % 12 + 12) % 12];

/// 이 띠에 해당하는 최근 출생 연도들. 목록에서 '2010 · 1998 · 1986'처럼 쓴다.
List<int> animalYears(Zhi zhi, {required int now, int count = 3}) {
  final base = animalOfYear(now).index;
  // 올해 기준으로 이 띠가 몇 해 전이었는지.
  final back = ((base - zhi.index) % 12 + 12) % 12;
  return [for (var i = 0; i < count; i++) now - back - i * 12];
}
