/// 띠·별자리 12개의 오늘. 순위까지 한 화면에 낸다.
///
/// **점수는 해시가 아니다.** 오늘의 일진(日辰)을 실제 만세력으로 뽑아
/// (띠 지지 ↔ 일지의 삼합·육합·충·원진) + (띠 오행 ↔ 일간 오행의 생극)으로
/// 만든다. 궁합 화면과 같은 재료라서 "왜 오늘 이 점수인지"를 화면에
/// 그대로 적을 수 있다 — `SignFortune.basis`가 그 한 줄이다.
///
/// 마지막에 ±6점의 흔들림을 더한다. 없으면 같은 오행·같은 관계의 띠가
/// 완전히 동점이 되어 순위가 12개 아니라 5~6개로 뭉친다. 흔들림도
/// (띠, 날짜)에 고정된 결정값이라 같은 날 다시 열면 순위가 같다.
library;

import 'dart:math' as math;

import '../core/day_key.dart';
import '../core/lang.dart';
import '../core/seed.dart';
import 'compatibility.dart';
import 'content/compat_text.dart';
import 'content/zodiac_text.dart';
import 'profile.dart';
import 'saju.dart';
import 'zodiac.dart';

/// 화면의 두 탭.
enum SignKind {
  animal('띠'),
  star('별자리');

  const SignKind(this.koLabel);

  /// 한국어 원문 이름.
  final String koLabel;

  /// 화면에 보이는 이름(지금 언어).
  String get label => switch (this) {
    SignKind.animal => tr('띠'),
    SignKind.star => tr('별자리'),
  };
}

/// 기준점. 궁합(`compatBaseScore` 58)보다 높게 잡았다.
///
/// 궁합은 두 사람을 놓고 보는 계산이라 낮은 점수가 정보가 되지만, 띠 운세는
/// **매일 아침 자기 띠를 확인하는** 화면이다. 홈 총운이 평균 74인데 내 띠가
/// 40점으로 나오는 날이 잦으면 톤이 어긋나고, 그게 이 앱을 다시 열지 않는
/// 이유가 된다. 아래 가감치와 합쳐 실제 범위는 **47~91, 평균 약 70**이다.
const _base = 66;

/// 점수 범위. 상한을 97로 두는 것은 궁합과 같은 이유다(100은 팔지 않는다).
/// 실제로는 계산이 이 안에서 끝나므로 clamp는 조율 실수를 막는 안전장치다.
const signMinScore = 40;
const signMaxScore = 97;

/// 오늘 일지와 내 띠의 관계. 궁합의 `ZhiBond.delta`(삼합 +16 … 원진 −13)를
/// 그대로 쓰지 않는 이유는 [_base]와 같다 — 하루 운세는 아래쪽을 덜 깎는다.
int _bondDelta(ZhiBond bond) => switch (bond) {
      ZhiBond.samhap => 14,
      ZhiBond.yukhap => 11,
      ZhiBond.none => 2,
      ZhiBond.chung => -8,
      ZhiBond.wonjin => -10,
    };

/// 하루치 12개 + 순위.
class SignBoard {
  const SignBoard({
    required this.kind,
    required this.date,
    required this.dayPillar,
    required this.signs,
  });

  final SignKind kind;
  final DateTime date;

  /// 오늘의 일진. 화면 상단에 그대로 보여준다.
  final Pillar dayPillar;

  /// **점수 내림차순.** 동점이면 기본 순서(쥐~돼지 / 양자리~물고기자리)가 앞선다.
  final List<SignFortune> signs;

  /// 1등부터 센 순위. 없는 이름을 물으면 0.
  int rankOf(String label) =>
      signs.indexWhere((s) => s.label == label) + 1;

  SignFortune byLabel(String label) =>
      signs.firstWhere((s) => s.label == label);
}

/// 띠·별자리 운세 계산기. 하루에 두 번 이상 같은 계산을 하지 않도록
/// 마지막 결과만 들고 있는다(만세력 계산이 공짜는 아니다).
class ZodiacEngine {
  static final Map<String, SignBoard> _cache = {};

  static SignBoard boardOf(SignKind kind, DateTime date) {
    // 문장이 언어마다 달라 언어도 열쇠에 넣는다(점수·순위는 같다).
    final key = '${kind.name}|${dayKey(date)}|${L.current.code}';
    final hit = _cache[key];
    if (hit != null) return hit;
    // 날이 바뀌면 어제 것은 쓸 일이 없다.
    if (_cache.length >= 4) _cache.clear();
    final board = switch (kind) {
      SignKind.animal => _animalBoard(date),
      SignKind.star => _starBoard(date),
    };
    _cache[key] = board;
    return board;
  }

  /// 테스트에서 캐시가 결과를 가려주지 않도록.
  static void resetCache() => _cache.clear();
}

/// 오늘의 일진. 시간을 정오로 두는 것은 `SajuChart.compute`의 기본과 같다 —
/// 자정·23시 경계에서 멀어 일주가 흔들리지 않는다.
Pillar dayPillarOf(DateTime date) =>
    SajuChart.compute(birth: date, birthHour: 12).day;

/// 내 오행이 오늘 일간과 어떤 자리인지. 나를 살려주면 크게 더하고,
/// 나를 누르면 크게 뺀다. 내가 내주거나 누르는 자리는 소모라 조금만 움직인다.
int _ohaengDelta(Ohaeng mine, Ohaeng day) {
  if (mine == day) return 4;
  if (generates(day, mine)) return 6;
  if (generates(mine, day)) return 3;
  if (controls(mine, day)) return -1;
  return -4; // 일간이 나를 극한다
}

String _ohaengPhrase(Ohaeng mine, Ohaeng day) {
  // 조사는 괄호 속 한자를 빼고 앞 이름(예: '목')의 받침을 본다.
  final d = {'day': withHanja(day.label, day.hanja)};
  if (mine == day) return tr('일간 {day|과/와} 같은 기운', d);
  if (generates(day, mine)) return tr('일간 {day|이/가} 나를 살려주는 자리', d);
  if (generates(mine, day)) return tr('내 기운을 일간 {day}에 내주는 자리', d);
  if (controls(mine, day)) return tr('내가 일간 {day|을/를} 누르는 자리', d);
  return tr('일간 {day|이/가} 나를 누르는 자리', d);
}

/// ±5. 이 폭은 위 가감치와 묶여 있다 — 넓히면 **삼합인 띠가 원진인 띠보다
/// 낮게 나오는 날**이 생겨서 근거 한 줄과 점수가 서로 어긋난다
/// (`test/zodiac_test.dart`가 이 성질을 60일치로 고정한다).
int _jitter(String kind, String sign, DateTime date) =>
    Seed.keyedRng('zodiac|$kind|$sign|${dayKey(date)}|score').nextInt(11) - 5;

int _animalScoreOf(Zhi zhi, Pillar day, DateTime date) {
  final raw = _base +
      _bondDelta(ZhiBond.of(zhi, day.zhi)) +
      _ohaengDelta(zhi.ohaeng, day.gan.ohaeng) +
      _jitter('animal', zhi.name, date);
  return raw.clamp(signMinScore, signMaxScore);
}

int _starScoreOf(StarSign sign, Pillar day, DateTime date) {
  // 원소가 4개뿐이라 일간 하나만 보면 12개가 4덩어리로 뭉친다.
  // 일지까지 절반 무게로 함께 본다.
  final raw = _base +
      _ohaengDelta(sign.element.ohaeng, day.gan.ohaeng) * 2 +
      _ohaengDelta(sign.element.ohaeng, day.zhi.ohaeng) +
      _jitter('star', sign.name, date);
  return raw.clamp(signMinScore, signMaxScore);
}

/// 한 화면 안에서 같은 문장이 두 번 나오지 않게 하는 뽑기.
///
/// 12개를 **한 목록에 나란히** 보여주는 화면이라 이게 없으면 안 된다. 점수
/// 분포상 같은 등급에 7~8개가 몰리는 날이 흔하고, 그러면 등급별 6~8개짜리
/// 문장 풀에서 같은 제목이 두 줄에 나온다 — 사용자는 그걸 버그로 읽는다.
///
/// 뽑는 순서(enum 선언 순서)와 각 띠의 시드가 고정이라 결과는 여전히
/// 결정적이다. 풀이 바닥나면 비우고 다시 채운다(그때는 최대 두 번까지 겹친다).
class _Picker {
  final Map<String, Set<String>> _used = {};

  String pick(math.Random rng, String poolId, List<String> pool) {
    final used = _used.putIfAbsent(poolId, () => <String>{});
    if (used.length >= pool.length) used.clear();
    // 시작점만 난수로 정하고, 거기서부터 안 쓴 문장을 찾아 돈다.
    final start = rng.nextInt(pool.length);
    for (var i = 0; i < pool.length; i++) {
      final line = pool[(start + i) % pool.length];
      if (used.add(line)) return line;
    }
    return pool[start];
  }
}

SignBoard _animalBoard(DateTime date) {
  final day = dayPillarOf(date);
  final scores = {
    for (final zhi in Zhi.values) zhi: _animalScoreOf(zhi, day, date),
  };

  final pick = _Picker();
  final signs = <(String, SignFortune)>[];
  for (final zhi in Zhi.values) {
    final score = scores[zhi]!;
    final rng = Seed.keyedRng('zodiac|animal|${zhi.name}|${dayKey(date)}|text');
    final tier = FortuneTier.of(score);
    final bond = ZhiBond.of(zhi, day.zhi);

    // 오늘 잘 맞는 띠 — 관계가 좋은 쪽 먼저, 같으면 오늘 점수가 높은 쪽.
    final match = Zhi.values.where((o) => o != zhi).toList()
      ..sort((a, b) {
        final byBond = ZhiBond.of(zhi, b).delta.compareTo(ZhiBond.of(zhi, a).delta);
        if (byBond != 0) return byBond;
        final byScore = scores[b]!.compareTo(scores[a]!);
        return byScore != 0 ? byScore : a.index.compareTo(b.index);
      });

    // 동점 정렬은 언어와 상관없이 한국어 원문 이름으로 한다.
    signs.add(('${zhi.koAnimal}띠', SignFortune(
      label: tr('{animal}띠', {'animal': zhi.animal}),
      symbol: zodiacAnimalEmoji[zhi]!,
      score: score,
      headline: pick.pick(rng, 'headline|${tier.name}', signHeadlines[tier]!),
      body: joinSentences([
        pick.pick(rng, 'open|${tier.name}', signOpen[tier]!),
        rng.pick(animalTraitPool[zhi]!), // 띠마다 따로라 겹칠 일이 없다
        pick.pick(rng, 'tip|${tier.name}', signTip[tier]!),
      ]),
      advice: pick.pick(rng, 'advice', signAdvice),
      basis: tr('오늘 일진 {pillar}({hanja}) · {bond} · {ohaeng}', {
        'pillar': day.label,
        'hanja': day.hanja,
        'bond': _bondPhrase(bond, day.zhi),
        'ohaeng': _ohaengPhrase(zhi.ohaeng, day.gan.ohaeng),
      }),
      matchLabel: tr('{animal}띠', {'animal': match.first.animal}),
      subtitle: animalYears(zhi, now: date.year).join(' · '),
    )));
  }

  return SignBoard(
    kind: SignKind.animal,
    date: date,
    dayPillar: day,
    signs: _ranked(signs),
  );
}

SignBoard _starBoard(DateTime date) {
  final day = dayPillarOf(date);
  final scores = {
    for (final sign in StarSign.values) sign: _starScoreOf(sign, day, date),
  };

  final pick = _Picker();
  final signs = <(String, SignFortune)>[];
  for (final sign in StarSign.values) {
    final score = scores[sign]!;
    final rng = Seed.keyedRng('zodiac|star|${sign.name}|${dayKey(date)}|text');
    final tier = FortuneTier.of(score);

    final match = StarSign.values.where((o) => o != sign).toList()
      ..sort((a, b) {
        int bondOf(StarSign o) =>
            OhaengBond.of(sign.element.ohaeng, o.element.ohaeng).delta;
        final byBond = bondOf(b).compareTo(bondOf(a));
        if (byBond != 0) return byBond;
        final byScore = scores[b]!.compareTo(scores[a]!);
        return byScore != 0 ? byScore : a.index.compareTo(b.index);
      });

    signs.add((sign.koLabel, SignFortune(
      label: sign.label,
      symbol: sign.symbol,
      score: score,
      headline: pick.pick(rng, 'headline|${tier.name}', signHeadlines[tier]!),
      body: joinSentences([
        pick.pick(rng, 'open|${tier.name}', signOpen[tier]!),
        rng.pick(starTraitPool[sign]!), // 별자리마다 따로라 겹칠 일이 없다
        pick.pick(rng, 'tip|${tier.name}', signTip[tier]!),
      ]),
      advice: pick.pick(rng, 'advice', signAdvice),
      basis: tr('오늘 일진 {pillar}({hanja}) · {element} 기운 · {ohaeng}', {
        'pillar': day.label,
        'hanja': day.hanja,
        'element': sign.element.label,
        'ohaeng': _ohaengPhrase(sign.element.ohaeng, day.gan.ohaeng),
      }),
      matchLabel: match.first.label,
      subtitle: sign.range,
    )));
  }

  return SignBoard(
    kind: SignKind.star,
    date: date,
    dayPillar: day,
    signs: _ranked(signs),
  );
}

/// 점수 내림차순. 동점이면 원래 순서를 지킨다(`sort`는 안정 정렬이 아니므로
/// 이름으로 한 번 더 갈라 준다 — 그래야 같은 날 순위가 항상 같다).
/// 이름은 한국어 원문으로 비교한다. 화면 언어에 따라 순위가 바뀌면 안 된다.
List<SignFortune> _ranked(List<(String, SignFortune)> signs) {
  signs.sort((a, b) {
    final byScore = b.$2.score.compareTo(a.$2.score);
    return byScore != 0 ? byScore : a.$1.compareTo(b.$1);
  });
  return [for (final (_, sign) in signs) sign];
}

/// 일지와의 관계 한 마디. 같은 띠는 어느 조합에도 들지 않아 `none`이 된다.
String _bondPhrase(ZhiBond bond, Zhi dayZhi) => switch (bond) {
      ZhiBond.none => tr('{animal}띠와 무난한 자리', {'animal': dayZhi.animal}),
      _ => tr('{animal}띠와 {bond}', {
        'animal': dayZhi.animal,
        'bond': zhiBondLabel[bond],
      }),
    };

/// 내 띠·별자리. `Profile.zodiacAnimal`/`starSign`이 내는 문자열과 **같은
/// 기준**이다(`test/zodiac_test.dart`가 둘의 일치를 고정한다).
extension ProfileSigns on Profile {
  /// 달력 해 기준 띠. 사주 원국의 연지(입춘 기준)와 다를 수 있다.
  Zhi get animalZhi => animalOfYear(solarBirth.year);

  StarSign get star => StarSign.of(solarBirth);
}
