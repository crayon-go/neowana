import '../core/seed.dart';
import 'compatibility.dart';
import 'fortune.dart';
import 'saju.dart';

/// "이 점수인 이유" 한 줄.
///
/// 두 점수는 만들어지는 방식이 다르므로 이유도 다르게 쓴다.
/// 궁합은 실제 명리 항목을 더하고 빼서 만들므로 **가장 크게 움직인 항목**을 짚는다.
/// 오늘 운세는 생년월일·시·날짜를 섞은 시드로 정하므로, 사주가 이 점수를 만들었다고
/// 말하지 않는다 — 점수가 어느 구간인지와 분야별 높낮이만 있는 그대로 쓴다.

/// 궁합: 기본 점수에서 가장 크게 올린 항목과 가장 크게 깎은 항목.
String compatReasonLine(CompatResult r) {
  CompatFactor? up;
  CompatFactor? down;
  for (final f in r.factors) {
    if (f.delta > 0 && (up == null || f.delta > up.delta)) up = f;
    if (f.delta < 0 && (down == null || f.delta < down.delta)) down = f;
  }
  String who(CompatFactor f) => '${f.label}${josa(f.label, '이', '가')}';

  final main = switch ((up, down)) {
    (null, null) => '모든 항목이 0점이라 기본 $compatBaseScore점 그대로예요.',
    (final u?, null) => '기본 $compatBaseScore점에서 ${who(u)} '
        '+${u.delta}점으로 가장 크게 올렸고, 깎은 항목은 없어요.',
    (null, final d?) => '올려 준 항목 없이, 기본 $compatBaseScore점에서 '
        '${who(d)} ${-d.delta}점을 가장 크게 깎았어요.',
    (final u?, final d?) => '기본 $compatBaseScore점에서 ${who(u)} '
        '+${u.delta}점으로 가장 크게 올렸고, ${who(d)} ${-d.delta}점을 깎았어요.',
  };
  final raw =
      compatBaseScore + r.factors.fold<int>(0, (sum, f) => sum + f.delta);
  if (raw == r.score) return main;
  return '$main 합은 $raw점이지만 표시는 ${r.score}점${raw > r.score ? '까지' : '부터'}예요.';
}

/// 오늘 운세: 총운의 구간, 그리고 네 분야 중 가장 높은·낮은 분야.
String fortuneReasonLine(DailyFortune f) {
  final tier = FortuneTier.of(f.total);
  final head = '총운 ${f.total}점은 \'${tier.label}\' 구간(${tierRange(tier)})이에요.';
  if (f.categories.isEmpty) return head;
  final sorted = [...f.categories]..sort((a, b) => b.score.compareTo(a.score));
  final best = sorted.first;
  final worst = sorted.last;
  // 분야 이름이 전부 '운'으로 끝나 받침이 있으므로 조사는 '이'로 고정된다.
  if (best.score == worst.score) {
    return '$head 네 분야는 모두 ${best.score}점으로 같아요.';
  }
  return '$head 분야별로는 ${best.kind.label}이 ${best.score}점으로 가장 높고, '
      '${worst.kind.label}이 ${worst.score}점으로 가장 낮아요.';
}

/// 구간 범위. [FortuneTier.of]의 경계와 같다.
String tierRange(FortuneTier tier) => switch (tier) {
      FortuneTier.great => '80점 이상',
      FortuneTier.good => '65~79점',
      FortuneTier.fair => '52~64점',
      FortuneTier.caution => '51점 이하',
    };

/// "점수는 어떻게 정해지나요?"를 펼치면 보이는 설명. 엔진이 실제로 하는 일만 쓴다.
const fortuneScoreMethod = [
  '생년월일과 태어난 시간(입력했다면), 오늘 날짜를 섞어서 정해요. '
      '그래서 같은 날엔 몇 번을 다시 열어도 점수가 같고, 내일이 되면 새로 정해져요.',
  '총운과 네 분야 점수는 각각 따로 정해요. 총운이 네 분야의 평균은 아니에요.',
];
