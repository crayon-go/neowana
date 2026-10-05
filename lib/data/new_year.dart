/// 신년운세.
///
/// 오늘 운세처럼 해싱한 난수로 점수를 뽑지 않는다. 그해 연주(年柱)와 내 사주의
/// **실제 관계**로 점수를 만들고, 오늘 운세 화면처럼 근거를 항목별로 보여준다.
///
/// - 올해 천간 → 내 일간과의 십신(十神). 한 해의 주제가 된다.
/// - 올해 지지 → 내 띠(연지)와의 합·충·원진, 그리고 삼재.
/// - 달마다 → 절기 기준 월주와 내 일간·일지의 관계.
///
/// 난수는 같은 근거 안에서 사람마다 조금씩 다르게 하는 데만 쓴다.
library;

import 'dart:math' as math;

import '../core/lang.dart';
import '../core/seed.dart';
import 'compatibility.dart';
import 'content/new_year_text.dart';
import 'fortune.dart';
import 'profile.dart';
import 'saju.dart';

/// 10월부터는 다음 해 운세를 보여준다. 신년운세를 찾는 시기가 그때부터다.
int newYearOf(DateTime today) =>
    today.month >= 10 ? today.year + 1 : today.year;

/// 그해의 연주. 입춘 뒤인 한여름으로 물어 해가 헷갈리지 않게 한다.
Pillar yearPillarOf(int year) =>
    SajuChart.compute(birth: DateTime(year, 7, 1)).year;

/// 달의 월주. 절기(대개 4~8일)가 지난 15일로 묻는다.
Pillar monthPillarOf(int year, int month) =>
    SajuChart.compute(birth: DateTime(year, month, 15)).month;

/// 천간 오행으로 부르는 그해의 색. 예: 정미년 → 붉은 양.
String yearColorOf(Ohaeng e) => switch (e) {
  Ohaeng.wood => tr('푸른'),
  Ohaeng.fire => tr('붉은'),
  Ohaeng.earth => tr('누런'),
  Ohaeng.metal => tr('하얀'),
  Ohaeng.water => tr('검은'),
};

/// 십신(十神). 내 일간에서 본 다른 천간의 자리.
enum TenGod {
  bigyeon('비견', '比肩', TenGodGroup.bigeop),
  geopjae('겁재', '劫財', TenGodGroup.bigeop),
  siksin('식신', '食神', TenGodGroup.siksang),
  sanggwan('상관', '傷官', TenGodGroup.siksang),
  pyeonjae('편재', '偏財', TenGodGroup.jaeseong),
  jeongjae('정재', '正財', TenGodGroup.jaeseong),
  pyeongwan('편관', '偏官', TenGodGroup.gwanseong),
  jeonggwan('정관', '正官', TenGodGroup.gwanseong),
  pyeonin('편인', '偏印', TenGodGroup.inseong),
  jeongin('정인', '正印', TenGodGroup.inseong);

  const TenGod(this.koLabel, this.hanja, this.group);

  /// 한국어 원문 이름.
  final String koLabel;
  final String hanja;
  final TenGodGroup group;

  /// 화면에 보이는 이름(지금 언어).
  String get label => switch (this) {
    TenGod.bigyeon => tr('비견'),
    TenGod.geopjae => tr('겁재'),
    TenGod.siksin => tr('식신'),
    TenGod.sanggwan => tr('상관'),
    TenGod.pyeonjae => tr('편재'),
    TenGod.jeongjae => tr('정재'),
    TenGod.pyeongwan => tr('편관'),
    TenGod.jeonggwan => tr('정관'),
    TenGod.pyeonin => tr('편인'),
    TenGod.jeongin => tr('정인'),
  };

  /// 음양이 같으면 앞의 것(비견·식신·편재·편관·편인), 다르면 뒤의 것.
  static TenGod of(Gan me, Gan other) {
    final same = me.yang == other.yang;
    final a = me.ohaeng;
    final b = other.ohaeng;
    if (a == b) return same ? bigyeon : geopjae;
    if (generates(a, b)) return same ? siksin : sanggwan;
    if (controls(a, b)) return same ? pyeonjae : jeongjae;
    if (controls(b, a)) return same ? pyeongwan : jeonggwan;
    return same ? pyeonin : jeongin;
  }

  /// 한 해 총운에 더하는 값. 안정된 정(正)이 편(偏)보다 조금 높다.
  int get delta => switch (this) {
    TenGod.bigyeon => 2,
    TenGod.geopjae => -3,
    TenGod.siksin => 9,
    TenGod.sanggwan => 0,
    TenGod.pyeonjae => 6,
    TenGod.jeongjae => 8,
    TenGod.pyeongwan => -2,
    TenGod.jeonggwan => 7,
    TenGod.pyeonin => 3,
    TenGod.jeongin => 8,
  };

  /// 분야별로 기우는 방향(애정·금전·직장·건강). 재성은 돈, 관성은 일,
  /// 인성은 공부와 몸, 식상은 표현, 비겁은 사람과 경쟁.
  List<int> get bias => switch (this) {
    TenGod.bigyeon => const [0, -4, 3, 3],
    TenGod.geopjae => const [2, -7, 2, 0],
    TenGod.siksin => const [4, 3, 2, 5],
    TenGod.sanggwan => const [5, -2, -4, -1],
    TenGod.pyeonjae => const [3, 7, 0, -1],
    TenGod.jeongjae => const [2, 8, 2, 0],
    TenGod.pyeongwan => const [-2, -2, 5, -5],
    TenGod.jeonggwan => const [4, 1, 7, 0],
    TenGod.pyeonin => const [-3, -2, 3, 1],
    TenGod.jeongin => const [1, 0, 6, 4],
  };
}

enum TenGodGroup {
  bigeop('비겁'),
  siksang('식상'),
  jaeseong('재성'),
  gwanseong('관성'),
  inseong('인성');

  const TenGodGroup(this.koLabel);

  /// 한국어 원문 이름.
  final String koLabel;

  /// 화면에 보이는 이름(지금 언어).
  String get label => switch (this) {
    TenGodGroup.bigeop => tr('비겁'),
    TenGodGroup.siksang => tr('식상'),
    TenGodGroup.jaeseong => tr('재성'),
    TenGodGroup.gwanseong => tr('관성'),
    TenGodGroup.inseong => tr('인성'),
  };
}

/// 삼재 — 띠마다 12년에 한 번 3년 동안 드는 민속의 액년.
enum Samjae {
  enter('들삼재', -4),
  stay('눌삼재', -5),
  leave('날삼재', -2);

  const Samjae(this.koLabel, this.delta);

  /// 한국어 원문 이름.
  final String koLabel;
  final int delta;

  /// 화면에 보이는 이름(지금 언어).
  String get label => switch (this) {
    Samjae.enter => tr('들삼재'),
    Samjae.stay => tr('눌삼재'),
    Samjae.leave => tr('날삼재'),
  };

  /// 신자진생은 인묘진년, 해묘미생은 사오미년, 인오술생은 신유술년,
  /// 사유축생은 해자축년에 삼재가 든다.
  static Samjae? of(Zhi myYear, Zhi year) {
    const starts = {
      Zhi.sin: Zhi.inn,
      Zhi.ja: Zhi.inn,
      Zhi.jin: Zhi.inn,
      Zhi.hae: Zhi.sa,
      Zhi.myo: Zhi.sa,
      Zhi.mi: Zhi.sa,
      Zhi.inn: Zhi.sin,
      Zhi.oh: Zhi.sin,
      Zhi.sul: Zhi.sin,
      Zhi.sa: Zhi.hae,
      Zhi.yu: Zhi.hae,
      Zhi.chuk: Zhi.hae,
    };
    final offset = (year.index - starts[myYear]!.index) % 12;
    return offset < 3 ? values[offset] : null;
  }
}

class MonthFortune {
  const MonthFortune({
    required this.month,
    required this.pillar,
    required this.tenGod,
    required this.score,
    required this.scene,
  });

  final int month;
  final Pillar pillar;
  final TenGod tenGod;
  final int score;

  /// 그달에 있을 법한 장면 한 줄.
  final String scene;

  /// 예: '사람·경쟁'
  String get theme => monthThemes[tenGod.group]!;
}

class NewYearFortune {
  const NewYearFortune({
    required this.year,
    required this.pillar,
    required this.myAnimal,
    required this.tenGod,
    required this.zhiBond,
    required this.samjae,
    required this.total,
    required this.headline,
    required this.summary,
    required this.factors,
    required this.categories,
    required this.scenes,
    required this.months,
    required this.luckyOhaeng,
  });

  final int year;
  final Pillar pillar;
  final String myAnimal;
  final TenGod tenGod;

  /// 올해 지지와 내 띠의 관계. 같은 띠(본명년)면 null.
  final ZhiBond? zhiBond;
  final Samjae? samjae;
  final int total;
  final String headline;
  final String summary;
  final List<CompatFactor> factors;
  final List<CategoryFortune> categories;

  /// 분야마다 올해 자주 올 장면. [categories]와 같은 분야를 갖는다.
  final Map<CategoryKind, YearScene> scenes;
  final List<MonthFortune> months;

  /// 내 사주에서 가장 적은 오행. 행운 요소를 여기서 고른다.
  final Ohaeng luckyOhaeng;

  /// 예: '정미년'
  String get yearName => tr('{pillar}년', {'pillar': pillar.label});

  /// 예: '붉은 양의 해'
  String get yearNick => tr('{color} {animal}의 해', {
    'color': yearColorOf(pillar.gan.ohaeng),
    'animal': pillar.zhi.animal,
  });

  FortuneTier get tier => FortuneTier.of(total);

  /// 점수가 높은 두 달(달 순서). 동점이면 이른 달.
  List<MonthFortune> get bestMonths {
    final sorted = [...months]..sort((a, b) => b.score.compareTo(a.score));
    return sorted.take(2).toList()..sort((a, b) => a.month - b.month);
  }

  /// 점수가 가장 낮은 달. 동점이면 이른 달.
  MonthFortune get cautionMonth =>
      months.reduce((a, b) => b.score < a.score ? b : a);

  /// 올해의 흐름을 장면으로 풀어 쓴 예시.
  List<String> get examples => tenGodScenes[tenGod]!;

  /// 조심할 달에 짚는 장면.
  List<String> get cautionScenes => cautionMonthScenes[cautionMonth.tenGod]!;
}

const newYearBaseScore = 64;

NewYearFortune newYearFortuneOf(Profile profile, int year) {
  final chart = SajuChart.of(profile);
  final pillar = yearPillarOf(year);
  final me = chart.self;
  final myZhi = chart.year.zhi;

  math.Random rng(String category) => Seed.rng(
    birth: profile.solarBirth,
    date: DateTime(year),
    category: 'newyear|$category',
    hourBlock: profile.hourSeedBlock,
  );

  final god = TenGod.of(me, pillar.gan);
  final bond = myZhi == pillar.zhi ? null : ZhiBond.of(myZhi, pillar.zhi);
  final samjae = Samjae.of(myZhi, pillar.zhi);
  final elements = chart.elements;
  final yearOhaeng = pillar.gan.ohaeng;
  final fills = elements[yearOhaeng] == 0;
  final floods = !fills && elements[yearOhaeng] >= 3;

  final yearReading = '${pillar.gan.label}${yearOhaeng.label}';
  final year0 =
      withHanja(yearReading, '${pillar.gan.hanja}${yearOhaeng.hanja}');
  final animal = pillar.zhi.animal;
  // 조사 자리는 괄호 속 한자를 빼고 앞 이름의 받침을 본다.
  final factors = [
    CompatFactor(
      label: tr('올해 천간 · {god}', {'god': god.label}),
      delta: god.delta,
      text: tr('{year|은/는} 내 일간 {me}에게 {god|이에요/예요}. {short}', {
        'year': year0,
        'me': '${me.label}${me.ohaeng.label}',
        'god': withHanja(god.label, god.hanja),
        'short': tenGodText[god]!.short,
      }),
    ),
    CompatFactor(
      label: bond == null
          ? tr('올해 지지 · 본명년')
          : tr('올해 지지 · {bond}', {'bond': _bondLabel(bond)}),
      delta: bond == null ? 0 : _bondDelta(bond),
      text: bond == null
          ? tr('올해는 내 띠인 {animal}띠의 해예요. {text}', {
              'animal': animal,
              'text': yearSameAnimalText,
            })
          : tr('{animal}띠 해와 내 {mine}띠는 {bond|이에요/예요}. {text}', {
              'animal': animal,
              'mine': chart.animal,
              'bond': _bondLabel(bond),
              'text': yearBondText[bond]!,
            }),
    ),
    if (fills)
      CompatFactor(
        label: tr('부족한 오행'),
        delta: 4,
        text: tr(
          '내 사주에 없는 {ohaeng}({hanja}) 기운이 올해 들어와 빈자리를 채워요.',
          {'ohaeng': yearOhaeng.label, 'hanja': yearOhaeng.hanja},
        ),
      )
    else if (floods)
      CompatFactor(
        label: tr('넘치는 오행'),
        delta: -2,
        text: tr(
          '이미 많은 {ohaeng}({hanja}) 기운이 더해져요. '
          '과하면 지치기 쉬우니 속도를 조절하세요.',
          {'ohaeng': yearOhaeng.label, 'hanja': yearOhaeng.hanja},
        ),
      ),
    if (samjae != null)
      CompatFactor(
        label: tr('삼재 · {samjae}', {'samjae': samjae.label}),
        delta: samjae.delta,
        text: samjaeText[samjae]!,
      ),
  ];

  final jitter = rng('total').nextInt(9) - 3; // -3 ~ +5
  final total =
      (newYearBaseScore + factors.fold<int>(0, (s, f) => s + f.delta) + jitter)
          .clamp(42, 96);
  final tier = FortuneTier.of(total);

  final categories = [
    for (final (i, kind) in CategoryKind.values.indexed)
      _category(kind, total + god.bias[i], rng(kind.name)),
  ];

  // 장면은 따로 시드를 둬서 점수·문장 고르기에 영향을 주지 않는다.
  final scenes = <CategoryKind, YearScene>{
    for (final c in categories)
      c.kind: rng(
        'scene|${c.kind.name}',
      ).pick(yearCategoryScenes[c.kind]![FortuneTier.of(c.score)]!),
  };

  final seen = <TenGod, int>{};
  final months = [
    for (var m = 1; m <= 12; m++)
      _month(year, m, chart, total, rng('m$m'), seen),
  ];

  final closing = rng('closing').pick(yearClosings[tier]!);

  return NewYearFortune(
    year: year,
    pillar: pillar,
    myAnimal: chart.animal,
    tenGod: god,
    zhiBond: bond,
    samjae: samjae,
    total: total,
    headline: tenGodText[god]!.title,
    summary: joinSentences([tenGodText[god]!.body, closing]),
    factors: factors,
    categories: categories,
    scenes: scenes,
    months: months,
    luckyOhaeng: Ohaeng.values.reduce(
      (a, b) => elements[b] < elements[a] ? b : a,
    ),
  );
}

CategoryFortune _category(CategoryKind kind, int base, math.Random rng) {
  final score = (base + rng.nextInt(13) - 6).clamp(40, 98);
  final copy = yearCategoryCopy[kind]![FortuneTier.of(score)]!;
  return CategoryFortune(kind: kind, score: score, text: rng.pick(copy));
}

MonthFortune _month(
  int year,
  int month,
  SajuChart chart,
  int total,
  math.Random rng,
  Map<TenGod, int> seen,
) {
  final pillar = monthPillarOf(year, month);
  final god = TenGod.of(chart.self, pillar.gan);
  final nth = seen[god] = (seen[god] ?? -1) + 1;
  final lines = monthScenes[god]!;
  final bond = chart.day.zhi == pillar.zhi
      ? 0
      : _bondDelta(ZhiBond.of(chart.day.zhi, pillar.zhi));
  final score =
      (60 +
              (total - newYearBaseScore) ~/ 3 +
              god.delta +
              bond * 2 ~/ 3 +
              rng.nextInt(11) -
              4)
          .clamp(40, 97);
  return MonthFortune(
    month: month,
    pillar: pillar,
    tenGod: god,
    score: score,
    scene: lines[nth % lines.length],
  );
}

String _bondLabel(ZhiBond b) => switch (b) {
  ZhiBond.samhap => tr('삼합'),
  ZhiBond.yukhap => tr('육합'),
  ZhiBond.chung => tr('충'),
  ZhiBond.wonjin => tr('원진'),
  ZhiBond.none => tr('평범한 관계'),
};

/// 궁합보다 폭을 줄인다. 한 해는 두 사람 관계보다 많은 것이 섞인다.
int _bondDelta(ZhiBond b) => switch (b) {
  ZhiBond.samhap => 10,
  ZhiBond.yukhap => 9,
  ZhiBond.none => 2,
  ZhiBond.chung => -8,
  ZhiBond.wonjin => -7,
};

/// 오행마다 전통적으로 짝지어 온 색·방위·숫자(하도).
({String color, int swatch, String direction, String numbers}) luckyOf(
  Ohaeng e,
) => switch (e) {
  Ohaeng.wood => (
    color: tr('초록'),
    swatch: 0xFF6FAE7B,
    direction: tr('동쪽'),
    numbers: '3 · 8',
  ),
  Ohaeng.fire => (
    color: tr('빨강'),
    swatch: 0xFFD9695F,
    direction: tr('남쪽'),
    numbers: '2 · 7',
  ),
  Ohaeng.earth => (
    color: tr('노랑'),
    swatch: 0xFFE3C26B,
    direction: tr('중앙'),
    numbers: '5 · 10',
  ),
  Ohaeng.metal => (
    color: tr('흰색'),
    swatch: 0xFFEDEDF2,
    direction: tr('서쪽'),
    numbers: '4 · 9',
  ),
  Ohaeng.water => (
    color: tr('남색'),
    swatch: 0xFF4F6FB8,
    direction: tr('북쪽'),
    numbers: '1 · 6',
  ),
};
