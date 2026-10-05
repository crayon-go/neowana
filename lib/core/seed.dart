import 'dart:math' as math;

import 'day_key.dart';
import 'lang.dart';

/// 결정론적 시드 엔진.
///
/// 운세 앱에서 가장 중요한 성질은 "같은 날에는 같은 결과가 나온다"는 것이다.
/// 새로고침할 때마다 운세가 바뀌면 사용자는 즉시 신뢰를 잃고 이탈한다.
/// 반대로 날짜가 바뀌면 반드시 새 결과가 나와야 매일 열 이유가 생긴다.
///
/// 그래서 난수를 저장하지 않고 (생년월일 + 날짜 + 카테고리)를 해싱해
/// 매번 같은 시드를 재생성한다. 서버도 DB도 필요 없다.
class Seed {
  /// FNV-1a 32bit. 짧은 문자열에 대해 분포가 고르고 구현이 단순하다.
  static int _fnv1a(String s) {
    var hash = 0x811c9dc5;
    for (final unit in s.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0xffffffff;
    }
    // Random(seed)는 음수를 허용하지 않으므로 양수 범위로 자른다.
    return hash & 0x7fffffff;
  }

  /// 특정 사용자·날짜·카테고리에 고정된 난수 생성기.
  ///
  /// [hourBlock]은 태어난 시진(0~11). 모르면 null을 넘긴다. null일 때는 시드
  /// 문자열에 아무것도 붙이지 않으므로, 시간을 입력하지 않은 사용자의 결과는
  /// 이 값이 도입되기 전과 동일하게 유지된다.
  static math.Random rng({
    required DateTime birth,
    required DateTime date,
    required String category,
    int? hourBlock,
  }) {
    final h = hourBlock == null ? '' : '|h$hourBlock';
    return math.Random(_fnv1a('${dayKey(birth)}|${dayKey(date)}|$category$h'));
  }

  /// 사용자 고유(날짜 무관) 시드 — 띠, 별자리처럼 변하지 않는 값에 쓴다.
  static math.Random identityRng(DateTime birth, String category) {
    return math.Random(_fnv1a('${dayKey(birth)}|identity|$category'));
  }

  /// 임의 문자열 키에 고정된 난수 생성기.
  ///
  /// 인연 지도의 회원 연결은 생년월일 대신 uid 쌍이 관계의 정체성이라
  /// 생일 기반 [rng]를 쓸 수 없다. 키에 날짜를 직접 섞어 넘긴다.
  static math.Random keyedRng(String key) => math.Random(_fnv1a(key));

  /// 문자열의 결정론적 해시(양수). 지도에서 노드 각도 오프셋처럼
  /// "항상 같아야 하는 임의 값"이 필요할 때 쓴다.
  static int hashOf(String s) => _fnv1a(s);
}

extension SeededPick<T> on math.Random {
  /// 리스트에서 하나를 고른다.
  T pick(List<T> items) => items[nextInt(items.length)];
}

extension SeededScore on math.Random {
  /// 40~98 범위의 점수. 평균 약 74로 상방 편향을 준다.
  ///
  /// 편향은 의도적이다. 낮은 점수를 정직하게 균등 분포로 뿌리면
  /// "이 앱은 볼 때마다 기분이 나쁘다"가 되어 리텐션이 무너진다.
  /// 하한을 40으로 두는 것도 같은 이유다 — 최악의 날도 절망적이지는 않게.
  int rollScore() {
    // 세 번 평균으로 중앙에 모으고, 지수를 1 미만으로 눌러 위로 밀어준다.
    final centered = (nextDouble() + nextDouble() + nextDouble()) / 3;
    final skewed = math.pow(centered, 0.72).toDouble();
    return (40 + skewed * 58).round().clamp(40, 98);
  }
}

/// 점수를 문장 톤을 고르는 등급으로 환산한다.
enum FortuneTier {
  great, // 80+
  good, // 65-79
  fair, // 52-64
  caution; // ~51

  static FortuneTier of(int score) {
    if (score >= 80) return FortuneTier.great;
    if (score >= 65) return FortuneTier.good;
    if (score >= 52) return FortuneTier.fair;
    return FortuneTier.caution;
  }

  String get label => switch (this) {
        FortuneTier.great => tr('대길'),
        FortuneTier.good => tr('길'),
        FortuneTier.fair => tr('평'),
        FortuneTier.caution => tr('주의'),
      };
}
