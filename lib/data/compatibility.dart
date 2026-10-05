/// 궁합 계산.
///
/// 경쟁 앱의 궁합은 대부분 두 생년월일을 해싱한 난수다. 여기는 실제 명리
/// 관계로 점수를 만들고, **점수를 만든 근거를 항목별로 그대로 보여준다.**
/// 근거를 보여주는 것 자체가 차별화이므로 [CompatResult.factors]를 숨기지 않는다.
///
/// ## 왜 점수가 대칭인가
///
/// 오행의 상생·상극은 본래 방향이 있다(내가 상대를 생하는 것과 상대가 나를
/// 생하는 것은 다르다). 그런데 "두 사람의 궁합"은 **관계 자체의 성질**이라
/// A가 본 B와 B가 본 A의 점수가 다르면 곧바로 신뢰를 잃는다. 그래서 점수는
/// 순서를 지운 쌍으로 계산하고, **방향은 문장에서만** 구분한다.
///
/// 오늘의 일진을 섞는 이유는 리텐션이다. 원국만으로 계산하면 궁합은 평생
/// 한 번 보면 끝나는 화면이 된다. 날마다 조금씩 달라지면 다시 열 이유가 생긴다.
library;

import 'dart:math' as math;

import '../core/day_key.dart';
import '../core/lang.dart';
import '../core/seed.dart';
import 'content/compat_text.dart';
import 'profile.dart';
import 'saju.dart';
import 'saju_card.dart';

/// 오행 상생: 목→화→토→금→수→목.
const _generates = <Ohaeng, Ohaeng>{
  Ohaeng.wood: Ohaeng.fire,
  Ohaeng.fire: Ohaeng.earth,
  Ohaeng.earth: Ohaeng.metal,
  Ohaeng.metal: Ohaeng.water,
  Ohaeng.water: Ohaeng.wood,
};

/// 오행 상극: 목극토, 토극수, 수극화, 화극금, 금극목.
const _controls = <Ohaeng, Ohaeng>{
  Ohaeng.wood: Ohaeng.earth,
  Ohaeng.earth: Ohaeng.water,
  Ohaeng.water: Ohaeng.fire,
  Ohaeng.fire: Ohaeng.metal,
  Ohaeng.metal: Ohaeng.wood,
};

/// [a]가 [b]를 생하는가(낳아 키우는가).
bool generates(Ohaeng a, Ohaeng b) => _generates[a] == b;

/// [a]가 [b]를 극하는가(누르는가).
bool controls(Ohaeng a, Ohaeng b) => _controls[a] == b;

/// 두 오행 사이의 관계. 순서를 지운 분류다.
enum OhaengBond {
  /// 같은 오행 — 비견. 편하지만 서로를 밀어주지는 않는다.
  same,

  /// 한쪽이 다른 쪽을 생한다 — 궁합에서 가장 좋은 관계.
  generating,

  /// 한쪽이 다른 쪽을 극한다.
  controlling;

  static OhaengBond of(Ohaeng a, Ohaeng b) {
    if (a == b) return OhaengBond.same;
    if (generates(a, b) || generates(b, a)) return OhaengBond.generating;
    return OhaengBond.controlling;
  }

  /// 점수 가감.
  int get delta => switch (this) {
        OhaengBond.same => 7,
        OhaengBond.generating => 14,
        OhaengBond.controlling => -7,
      };
}

/// 일간 오행 관계를 방향까지 살린 분류. 점수는 [OhaengBond]로 대칭이지만
/// 해설·장면은 누가 누구를 살리고 누르는지에 따라 갈린다.
enum OhaengFlow {
  same,

  /// 상대가 나를 생한다 — 받는 쪽이 나.
  theyFeedMe,

  /// 내가 상대를 생한다 — 주는 쪽이 나.
  iFeedThem,

  /// 내가 상대를 극한다.
  iPressThem,

  /// 상대가 나를 극한다.
  theyPressMe;

  static OhaengFlow of(Ohaeng me, Ohaeng them) {
    if (me == them) return OhaengFlow.same;
    if (generates(them, me)) return OhaengFlow.theyFeedMe;
    if (generates(me, them)) return OhaengFlow.iFeedThem;
    return controls(me, them) ? OhaengFlow.iPressThem : OhaengFlow.theyPressMe;
  }
}

/// 공감 장면 하나. "이럴 때 이렇다"는 장면과 "이렇게 해보세요" 한 줄.
class CompatScene {
  const CompatScene({
    required this.emoji,
    required this.scene,
    required this.tip,
  });

  final String emoji;
  final String scene;
  final String tip;
}

/// 관계별로 갈라 읽는 한 줄. 연인·친구·가족 누구에게나 자기 경우가 있게 한다.
typedef CompatRoleLine = ({String role, String text});

/// 지지(띠) 사이의 관계. 전부 순서 없는 쌍으로 정의된다.
enum ZhiBond {
  /// 삼합(三合) — 셋이 모여 하나의 국을 이루는 조합. 가장 강한 결속.
  samhap,

  /// 육합(六合) — 둘이 짝을 이루는 조합.
  yukhap,

  /// 육충(六沖) — 정면으로 부딪치는 조합.
  chung,

  /// 원진(怨嗔) — 까닭 없이 서로 거슬리는 조합. 궁합에서 특히 꺼린다.
  wonjin,

  /// 이도 저도 아닌 평범한 조합.
  none;

  static ZhiBond of(Zhi a, Zhi b) {
    if (_pairIn(_samhapGroups, a, b)) return ZhiBond.samhap;
    if (_pairIn(_yukhapPairs, a, b)) return ZhiBond.yukhap;
    if (_pairIn(_wonjinPairs, a, b)) return ZhiBond.wonjin;
    if (_pairIn(_chungPairs, a, b)) return ZhiBond.chung;
    return ZhiBond.none;
  }

  int get delta => switch (this) {
        ZhiBond.samhap => 16,
        ZhiBond.yukhap => 13,
        ZhiBond.none => 2,
        ZhiBond.chung => -11,
        ZhiBond.wonjin => -13,
      };
}

/// 삼합: 신자진(수국) · 사유축(금국) · 인오술(화국) · 해묘미(목국).
const _samhapGroups = <List<Zhi>>[
  [Zhi.sin, Zhi.ja, Zhi.jin],
  [Zhi.sa, Zhi.yu, Zhi.chuk],
  [Zhi.inn, Zhi.oh, Zhi.sul],
  [Zhi.hae, Zhi.myo, Zhi.mi],
];

/// 육합: 자축 · 인해 · 묘술 · 진유 · 사신 · 오미.
const _yukhapPairs = <List<Zhi>>[
  [Zhi.ja, Zhi.chuk],
  [Zhi.inn, Zhi.hae],
  [Zhi.myo, Zhi.sul],
  [Zhi.jin, Zhi.yu],
  [Zhi.sa, Zhi.sin],
  [Zhi.oh, Zhi.mi],
];

/// 육충: 자오 · 축미 · 인신 · 묘유 · 진술 · 사해.
const _chungPairs = <List<Zhi>>[
  [Zhi.ja, Zhi.oh],
  [Zhi.chuk, Zhi.mi],
  [Zhi.inn, Zhi.sin],
  [Zhi.myo, Zhi.yu],
  [Zhi.jin, Zhi.sul],
  [Zhi.sa, Zhi.hae],
];

/// 원진: 자미 · 축오 · 인유 · 묘신 · 진해 · 사술.
const _wonjinPairs = <List<Zhi>>[
  [Zhi.ja, Zhi.mi],
  [Zhi.chuk, Zhi.oh],
  [Zhi.inn, Zhi.yu],
  [Zhi.myo, Zhi.sin],
  [Zhi.jin, Zhi.hae],
  [Zhi.sa, Zhi.sul],
];

bool _pairIn(List<List<Zhi>> groups, Zhi a, Zhi b) {
  if (a == b) return false; // 같은 띠는 어느 조합에도 들지 않는다
  return groups.any((g) => g.contains(a) && g.contains(b));
}

/// 점수에 기여한 근거 한 줄.
class CompatFactor {
  const CompatFactor({
    required this.label,
    required this.delta,
    required this.text,
  });

  final String label;

  /// 이 항목이 점수에 더한 값. 음수일 수 있다.
  final int delta;

  final String text;
}

class CompatResult {
  const CompatResult({
    required this.score,
    required this.mine,
    required this.theirs,
    required this.partnerName,
    required this.date,
    required this.ohaengBond,
    required this.zhiBond,
    required this.complementCount,
    required this.factors,
    required this.headline,
    required this.freeLine,
    required this.deepLines,
    required this.advice,
    required this.clashScenes,
    required this.goodScenes,
    required this.roleLines,
  });

  final int score;
  final SajuChart mine;
  final SajuChart theirs;
  final String partnerName;
  final DateTime date;

  final OhaengBond ohaengBond;
  final ZhiBond zhiBond;

  /// 서로의 빈 오행을 채워주는 개수(양방향 합).
  final int complementCount;

  final List<CompatFactor> factors;
  final String headline;

  /// 광고 없이 보여주는 한 줄.
  final String freeLine;

  /// 리워드 이후 열리는 해설.
  final List<String> deepLines;

  final String advice;

  /// 리워드 이후 열리는 공감 장면. 부딪히는 장면(오행 둘 + 띠 하나)과
  /// 잘 맞는 장면(오행 하나 + 띠 하나). 관계에 1:1로 대응하는 고정 문장이다.
  final List<CompatScene> clashScenes;
  final List<CompatScene> goodScenes;

  /// 연인·친구·가족/동료로 갈라 읽는 한 줄씩.
  final List<CompatRoleLine> roleLines;

  FortuneTier get tier => FortuneTier.of(score);
}

/// 궁합 점수의 기준선. 아무 관계도 없는 두 사람이 60점대 초반에 오도록 맞췄다.
const compatBaseScore = 58;

/// 점수 하한·상한. 0점이나 100점은 오락물로서도 무례해서 두지 않는다.
const compatMinScore = 34;
const compatMaxScore = 97;

/// 점수 계산의 결과. 문장(시드 필요)과 분리된 순수 수치 + 근거.
///
/// 서버에 저장된 [SajuCard]만으로 계산할 수 있어야 인연 지도에서
/// 생년월일 없이도 친구·친구의 친구 관계를 그릴 수 있다.
class CompatScore {
  const CompatScore({
    required this.score,
    required this.ohaengBond,
    required this.zhiBond,
    required this.complementCount,
    required this.complementDelta,
    required this.dayOhaeng,
    required this.dayDelta,
    required this.factors,
  });

  final int score;
  final OhaengBond ohaengBond;
  final ZhiBond zhiBond;
  final int complementCount;
  final int complementDelta;

  /// 오늘 일진의 오행.
  final Ohaeng dayOhaeng;
  final int dayDelta;
  final List<CompatFactor> factors;

  FortuneTier get tier => FortuneTier.of(score);
}

/// 사주 요약 카드 두 장으로 궁합 점수를 계산한다. [compatibilityOf]의 코어.
CompatScore compatScoreOf({
  required SajuCard mine,
  required SajuCard theirs,
  required DateTime date,
}) {
  final ohaengBond = OhaengBond.of(mine.gan.ohaeng, theirs.gan.ohaeng);
  final zhiBond = ZhiBond.of(mine.yearZhi, theirs.yearZhi);

  final complement = complementCountOf(mine.elements, theirs.elements);
  // 한쪽이 오행 세 개를 비워두면 점수가 폭주하므로 상한을 둔다.
  final complementDelta = math.min(complement * 3, 9);

  final today = SajuChart.compute(birth: dayStart(date), birthHour: 12);
  final dayOhaeng = today.day.gan.ohaeng;
  final dayDelta = _dayDelta(dayOhaeng, mine.gan, theirs.gan);

  final raw = compatBaseScore +
      ohaengBond.delta +
      zhiBond.delta +
      complementDelta +
      dayDelta;

  return CompatScore(
    score: raw.clamp(compatMinScore, compatMaxScore),
    ohaengBond: ohaengBond,
    zhiBond: zhiBond,
    complementCount: complement,
    complementDelta: complementDelta,
    dayOhaeng: dayOhaeng,
    dayDelta: dayDelta,
    factors: _factorsOf(
      mine: mine,
      theirs: theirs,
      ohaengBond: ohaengBond,
      zhiBond: zhiBond,
      complement: complement,
      complementDelta: complementDelta,
      dayOhaeng: dayOhaeng,
      dayDelta: dayDelta,
    ),
  );
}

/// 궁합을 계산한다. [date]는 오늘의 일진을 섞기 위한 것이다.
CompatResult compatibilityOf({
  required Profile me,
  required Profile partner,
  required DateTime date,
}) {
  final mine = SajuChart.of(me);
  final theirs = SajuChart.of(partner);

  final core = compatScoreOf(
    mine: SajuCard.ofChart(mine, name: me.name),
    theirs: SajuCard.ofChart(theirs, name: partner.name),
    date: date,
  );
  final score = core.score;
  final flow = OhaengFlow.of(mine.self.ohaeng, theirs.self.ohaeng);

  // 상대의 생년월일을 시드에 넣어야 상대마다 다른 문장이 나온다.
  // 두 생일을 정렬해서 넣는 이유: 정렬하지 않으면 A가 본 화면과 B가 본 화면의
  // 제목이 달라진다. 점수만 같고 문장이 다르면 같은 이미지를 공유할 수 없다.
  final pair = [dayKey(mine.solarBirth), dayKey(theirs.solarBirth)]..sort();
  final rng = Seed.rng(
    birth: parseDayKey(pair.first)!,
    date: date,
    category: 'compat|${pair.last}',
  );

  return CompatResult(
    score: score,
    mine: mine,
    theirs: theirs,
    partnerName: partner.name,
    date: dayStart(date),
    ohaengBond: core.ohaengBond,
    zhiBond: core.zhiBond,
    complementCount: core.complementCount,
    factors: core.factors,
    headline: rng.pick(compatHeadlines[FortuneTier.of(score)]!),
    freeLine: rng.pick(compatFreeLines[FortuneTier.of(score)]!),
    deepLines: [
      ohaengNarrativeOf(mine.self, theirs.self, core.ohaengBond),
      zhiBondText[core.zhiBond]!,
      if (core.complementCount > 0)
        complementNarrativeOf(mine.elements, theirs.elements)
      else
        noComplementText,
    ],
    advice: rng.pick(compatAdvicePool),
    clashScenes: [...ohaengClashScenes[flow]!, zhiClashScene[core.zhiBond]!],
    goodScenes: [ohaengGoodScene[flow]!, zhiGoodScene[core.zhiBond]!],
    roleLines: ohaengRoleLines[flow]!,
  );
}

/// 서로의 빈 오행을 몇 개 채워주는지. 양방향 합이므로 순서를 바꿔도 같다.
int complementCountOf(OhaengBalance aHas, OhaengBalance bHas) {
  var n = 0;
  for (final e in aHas.missing) {
    if (bHas[e] > 0) n++;
  }
  for (final e in bHas.missing) {
    if (aHas[e] > 0) n++;
  }
  return n;
}

/// 오늘 일간의 오행이 두 사람에게 어떻게 작용하는지. 두 사람 몫의 합이라 대칭이다.
int _dayDelta(Ohaeng dayOhaeng, Gan a, Gan b) {
  int one(Gan g) {
    if (generates(dayOhaeng, g.ohaeng)) return 3;
    if (g.ohaeng == dayOhaeng) return 2;
    if (controls(dayOhaeng, g.ohaeng)) return -2;
    return 0;
  }

  return one(a) + one(b);
}

List<CompatFactor> _factorsOf({
  required SajuCard mine,
  required SajuCard theirs,
  required OhaengBond ohaengBond,
  required ZhiBond zhiBond,
  required int complement,
  required int complementDelta,
  required Ohaeng dayOhaeng,
  required int dayDelta,
}) {
  return [
    CompatFactor(
      label: tr('일간 오행'),
      delta: ohaengBond.delta,
      text: '${mine.gan.label}${mine.gan.ohaeng.label}'
          ' · ${theirs.gan.label}${theirs.gan.ohaeng.label}'
          ' — ${ohaengBondLabel[ohaengBond]!}',
    ),
    CompatFactor(
      label: tr('띠 관계'),
      delta: zhiBond.delta,
      text: tr('{mine}띠 · {theirs}띠 — {bond}', {
        'mine': mine.animal,
        'theirs': theirs.animal,
        'bond': zhiBondLabel[zhiBond]!,
      }),
    ),
    CompatFactor(
      label: tr('오행 보완'),
      delta: complementDelta,
      text: complement == 0
          ? tr('서로 비어 있는 오행을 채워주지는 않습니다')
          : tr('서로의 빈 오행을 {n}개 채워줍니다', {'n': complement}),
    ),
    CompatFactor(
      label: tr('오늘의 일진'),
      delta: dayDelta,
      text: tr('오늘은 {ohaeng}({hanja})의 날입니다', {
        'ohaeng': dayOhaeng.label,
        'hanja': dayOhaeng.hanja,
      }),
    ),
  ];
}

/// 방향이 있는 서술. 점수는 대칭이지만 설명은 누가 누구를 돕는지 밝혀야 한다.
/// 방향은 [OhaengFlow]로 다시 가르므로 [bond]는 [OhaengBond.of]와 같아야 한다.
String ohaengNarrativeOf(Gan me, Gan them, OhaengBond bond) {
  final a = me.ohaeng;
  final b = them.ohaeng;
  assert(bond == OhaengBond.of(a, b));

  return switch (OhaengFlow.of(a, b)) {
    OhaengFlow.same => sameOhaengText(a),
    OhaengFlow.theyFeedMe => theyFeedMeText(b, a),
    OhaengFlow.iFeedThem => iFeedThemText(a, b),
    OhaengFlow.iPressThem => iPressThemText(a, b),
    OhaengFlow.theyPressMe => theyPressMeText(b, a),
  };
}

String complementNarrativeOf(OhaengBalance mineHas, OhaengBalance theirsHas) {
  final filledForMe =
      mineHas.missing.where((e) => theirsHas[e] > 0).toList();
  final filledForThem =
      theirsHas.missing.where((e) => mineHas[e] > 0).toList();

  final parts = <String>[
    // 조사는 마지막 오행 이름의 받침을 본다(괄호 속 한자는 빼고 읽는다).
    if (filledForMe.isNotEmpty)
      tr('상대가 당신에게 없는 {names|을/를} 가지고 있습니다.', {
        'names': _names(filledForMe),
      }),
    if (filledForThem.isNotEmpty)
      tr('반대로 상대에게 없는 {names|은/는} 당신에게 있습니다.', {
        'names': _names(filledForThem),
      }),
  ];

  return joinSentences([...parts, complementTailText]);
}

String _names(List<Ohaeng> es) =>
    es.map((e) => withHanja(e.label, e.hanja)).join('·');
