import 'dart:math' as math;

import '../core/lang.dart';
import '../core/seed.dart';
import 'content/copy_pool.dart';
import 'content/detail_text.dart';
import 'content/lucky_pool.dart';
import 'fortune.dart';
import 'profile.dart';

/// 운세 생성기.
///
/// 순수 함수다. 같은 (profile, date)를 넣으면 언제 어디서 실행해도 같은 결과가
/// 나오므로 캐시도, 서버도, 동기화도 필요 없다. 테스트하기도 쉽다.
class FortuneEngine {
  const FortuneEngine();

  /// 프로필에 담긴 모든 요소(생년월일 + 태어난 시진)를 시드에 반영한다.
  /// 태어난 시간을 입력했으면 결과가 실제로 달라져야 한다. 받아만 두고
  /// 쓰지 않으면 사용자를 속이는 셈이다.
  static math.Random _rng(Profile profile, DateTime date, String category) =>
      Seed.rng(
        birth: profile.solarBirth,
        date: date,
        category: category,
        hourBlock: profile.hourSeedBlock,
      );

  DailyFortune generate(Profile profile, DateTime date) {
    // 카테고리마다 독립 시드를 쓴다. 한 시드에서 순차적으로 뽑으면
    // 총운이 높은 날은 모든 카테고리가 높아지는 상관관계가 생겨 티가 난다.
    final totalRng = _rng(profile, date, 'total');
    final total = totalRng.rollScore();
    final totalTier = FortuneTier.of(total);

    final categories = [
      _category(CategoryKind.love, loveCopy, profile, date),
      _category(CategoryKind.money, moneyCopy, profile, date),
      _category(CategoryKind.work, workCopy, profile, date),
      _category(CategoryKind.health, healthCopy, profile, date),
    ];

    final general = generalCopy[totalTier]!;
    final open = totalRng.pick(general.open);
    final summary = joinSentences([open, totalRng.pick(general.tip)]);

    return DailyFortune(
      date: date,
      total: total,
      headline: _headline(totalTier, totalRng),
      summary: summary,
      categories: categories,
      lucky: _lucky(profile, date),
      detail: _detail(profile, date, totalTier, categories),
    );
  }

  CategoryFortune _category(
    CategoryKind kind,
    CopyByTier pool,
    Profile profile,
    DateTime date,
  ) {
    final rng = _rng(profile, date, kind.name);
    final score = rng.rollScore();
    final copy = pool[FortuneTier.of(score)]!;
    return CategoryFortune(
      kind: kind,
      score: score,
      text: joinSentences([rng.pick(copy.open), rng.pick(copy.tip)]),
    );
  }

  /// 홈 화면 맨 위에 한 줄로 뜨는 제목. 사용자가 가장 먼저·가장 자주 보는
  /// 문장이라 반복이 제일 빨리 눈에 띈다. 등급마다 8개씩 둔다.
  static Map<FortuneTier, List<String>> get _headlines => {
    FortuneTier.great: [
      tr('흐름을 타는 날'),
      tr('기다린 만큼 열리는 날'),
      tr('무엇을 해도 순조로운 날'),
      tr('먼저 움직이면 얻는 날'),
      tr('문이 열리는 날'),
      tr('망설임을 버려도 되는 날'),
      tr('판단이 선명한 날'),
      tr('주변이 도와주는 날'),
    ],
    FortuneTier.good: [
      tr('차곡차곡 쌓이는 날'),
      tr('무리 없이 흘러가는 날'),
      tr('노력이 정직하게 돌아오는 날'),
      tr('한 걸음 나아가는 날'),
      tr('조용히 좋은 날'),
      tr('기본만 해도 되는 날'),
      tr('마음이 가벼운 날'),
      tr('작은 성취가 있는 날'),
    ],
    FortuneTier.fair: [
      tr('한 박자 쉬어가는 날'),
      tr('방향을 점검하는 날'),
      tr('조용히 정리되는 날'),
      tr('속도를 줄여야 하는 날'),
      tr('욕심을 덜어내는 날'),
      tr('무리하지 않아야 하는 날'),
      tr('기대치를 낮추는 날'),
      tr('흐름을 기다리는 날'),
    ],
    FortuneTier.caution: [
      tr('지키는 것이 이기는 날'),
      tr('한 번 더 확인해야 하는 날'),
      tr('서두르면 손해 보는 날'),
      tr('일찍 마무리하면 좋은 날'),
      tr('말을 아껴야 하는 날'),
      tr('결정을 미루는 날'),
      tr('몸을 먼저 챙기는 날'),
      tr('벌이지 않는 것이 이기는 날'),
    ],
  };

  String _headline(FortuneTier tier, math.Random rng) =>
      rng.pick(_headlines[tier]!);

  LuckySet _lucky(Profile profile, DateTime date) {
    final rng = _rng(profile, date, 'lucky');
    return LuckySet(
      color: rng.pick(luckyColors),
      number: rng.nextInt(45) + 1, // 1~45 — 로또 번호 범위와 맞춰 공유 욕구를 노린다
      direction: rng.pick(luckyDirections),
      item: rng.pick(luckyItems),
      food: rng.pick(luckyFoods),
    );
  }

  DetailFortune _detail(
    Profile profile,
    DateTime date,
    FortuneTier totalTier,
    List<CategoryFortune> categories,
  ) {
    final rng = _rng(profile, date, 'detail');

    // 심층 해설은 무료 영역의 문장을 반복하지 않고,
    // 가장 높은/낮은 카테고리를 짚어주는 방식으로 "개인화된 느낌"을 만든다.
    final sorted = [...categories]..sort((a, b) => b.score.compareTo(a.score));
    final best = sorted.first;
    final worst = sorted.last;

    // 태어난 시진을 입력한 사용자에게는 해설에 드러내준다.
    // 입력한 값이 결과에 보이지 않으면 다음부터 아무도 입력하지 않는다.
    final saju = profile.sajuHour;

    // 점수만 읽어 주면 뻔하다. 가장 높은·낮은 분야에 "이를테면" 장면을 붙여
    // 오늘 실제로 어떤 순간이 올지 그려지게 한다.
    final sceneRng = _rng(profile, date, 'scene');
    final who = {
      'animal': profile.zodiacAnimal,
      'star': profile.starSign,
      'tier': totalTier.label,
    };
    final deepDive = joinSentences([
      saju == null
          ? tr('{animal}띠 {star}에게 오늘은 {tier}의 기운이 흐릅니다.', who)
          : tr('{animal}띠 {star} {hour} 생에게 오늘은 {tier}의 기운이 흐릅니다.', {
              ...who,
              'hour': saju.label,
            }),
      if (best.score == worst.score)
        tr('{kinds}의 점수가 모두 {score}점으로 같아요.', {
          'kinds': categories.map((c) => c.kind.label).join(' · '),
          'score': best.score,
        })
      else ...[
        // 분야 이름이 전부 '운'으로 끝나 받침이 있으므로 조사는 고정이다.
        tr('네 분야 중 {kind}이 {score}점으로 가장 높아요.', {
          'kind': best.kind.label,
          'score': best.score,
        }),
        tr('이를테면 {scene}', {
          'scene': sceneRng.pick(
            categoryScenes[best.kind]![_mood(best.score)]!,
          ),
        }),
        worst.score >= 65
            ? tr('{kind}도 {score}점으로 좋은 편이에요.', {
                'kind': worst.kind.label,
                'score': worst.score,
              })
            : tr('{kind}은 {score}점으로 상대적으로 낮아요.', {
                'kind': worst.kind.label,
                'score': worst.score,
              }),
        if (worst.score >= 65)
          tr('{scene} 지금의 페이스를 이어가 보세요.', {
            'scene': sceneRng.pick(
              categoryScenes[worst.kind]![DetailMood.bright]!,
            ),
          })
        else
          tr('{scene} 이 분야를 조금 더 세심하게 챙겨보세요.', {
            'scene': sceneRng.pick(
              categoryScenes[worst.kind]![DetailMood.watch]!,
            ),
          }),
      ],
      _closing(totalTier, rng),
    ]);

    // 시간대 문구는 비복원 추출로 뽑는다.
    // 슬롯마다 독립적으로 뽑으면 9개 풀에서 3번 뽑는 셈이라 약 28% 확률로
    // 같은 문장이 두 시간대에 나타난다. 그러면 "대충 만든 앱"으로 보인다.
    final copyOrder = List.generate(timeSlotCopy.length, (i) => i)
      ..shuffle(_rng(profile, date, 'slotcopy'));

    final timeline = <TimeSlotFortune>[];
    for (var i = 0; i < timeSlots.length; i++) {
      final slotRng = _rng(profile, date, 'slot$i');
      final score = slotRng.rollScore();
      timeline.add(
        TimeSlotFortune(
          slot: timeSlots[i],
          score: score,
          text: timeSlotCopy[copyOrder[i]],
          action: _rng(
            profile,
            date,
            'slotaction$i',
          ).pick(timeSlotActions[i][_mood(score)]!),
        ),
      );
    }

    final mood = _moodOf(totalTier);
    final momentOrder = List.generate(moments.length, (i) => i)
      ..shuffle(_rng(profile, date, 'moments'));

    final caseRng = _rng(profile, date, 'cases');
    final cases = [
      for (final c in categories)
        () {
          final (a, b) = categoryCases[c.kind]![_mood(c.score)]!;
          final (la, lb) = caseBranchLabels[c.kind]!;
          return CategoryCases(
            kind: c.kind,
            score: c.score,
            branches: [
              (label: la, text: caseRng.pick(a)),
              (label: lb, text: caseRng.pick(b)),
            ],
          );
        }(),
    ];

    final peopleRng = _rng(profile, date, 'people');
    final wordRng = _rng(profile, date, 'words');

    final missionRng = _rng(profile, date, 'missions');
    final missionOrder = List.generate(smallMissions.length, (i) => i)
      ..shuffle(missionRng);

    return DetailFortune(
      deepDive: deepDive,
      timeline: timeline,
      advice: rng.pick(dailyAdvice),
      caution: rng.pick(_cautions),
      moments: [
        for (final i in momentOrder.take(3))
          MomentGuide(
            emoji: moments[i].emoji,
            moment: moments[i].moment,
            guide: mood == DetailMood.bright
                ? moments[i].bright
                : moments[i].watch,
          ),
      ],
      cases: cases,
      helper: peopleRng.pick(helperPeople),
      distant: peopleRng.pick(distantPeople),
      say: wordRng.pick(sayWords),
      hold: wordRng.pick(holdWords),
      missions: [
        missionRng.pick(luckyMissions(_lucky(profile, date))),
        for (final i in missionOrder.take(2)) smallMissions[i],
      ],
    );
  }

  /// 대길·길이면 밝은 쪽, 평·주의면 조심하는 쪽.
  static DetailMood _moodOf(FortuneTier tier) => switch (tier) {
    FortuneTier.great || FortuneTier.good => DetailMood.bright,
    FortuneTier.fair || FortuneTier.caution => DetailMood.watch,
  };

  static DetailMood _mood(int score) => _moodOf(FortuneTier.of(score));

  static List<String> get _cautions => [
    tr('급하게 답장한 메시지'),
    tr('확인 없이 누른 결제'),
    tr('피곤할 때 꺼낸 진심'),
    tr('남과 비교하는 마음'),
    tr('오늘 안에 끝내겠다는 무리한 약속'),
    tr('술자리에서의 약속'),
    tr('읽지 않고 서명한 서류'),
    tr('괜찮다는 말로 삼킨 감정'),
    tr('검토 없이 보낸 메일'),
    tr('기분으로 정한 우선순위'),
    tr('거절하지 못해 늘린 일정'),
    tr('확인하지 않은 약속 시간'),
    tr('한 번 더 볼 걸 그랬던 숫자'),
    tr('잠을 줄여 만든 시간'),
  ];

  String _closing(FortuneTier tier, math.Random rng) {
    final closings = {
      FortuneTier.great: [
        tr('전체적으로 밀어붙여도 좋은 하루입니다.'),
        tr('오늘 시작한 일은 오래 이어질 가능성이 큽니다.'),
        tr('망설였던 것을 오늘 꺼내면 대개 잘 됩니다.'),
        tr('흐름이 좋을 때 남긴 기록은 다음에 도움이 됩니다.'),
        tr('먼저 움직이는 쪽이 오늘의 몫을 가져갑니다.'),
      ],
      FortuneTier.good: [
        tr('무리하지 않는 선에서 꾸준히 가면 충분합니다.'),
        tr('큰 욕심 없이 하나만 챙기면 만족스러운 하루가 됩니다.'),
        tr('기본을 지키는 것만으로 충분한 하루입니다.'),
        tr('어제보다 한 걸음이면 오늘은 성공입니다.'),
        tr('주변의 도움을 받기 어렵지 않은 날입니다.'),
      ],
      FortuneTier.fair: [
        tr('오늘은 확장보다 정리에 힘을 쓰는 편이 낫습니다.'),
        tr('결정을 미루는 것도 하나의 전략입니다.'),
        tr('기대를 조금 낮추면 하루가 훨씬 가벼워집니다.'),
        tr('속도를 줄이는 것이 뒤처지는 것은 아닙니다.'),
        tr('한 가지만 끝내도 충분한 날로 두세요.'),
      ],
      FortuneTier.caution: [
        tr('오늘의 목표는 성취가 아니라 무사히 마치는 것입니다.'),
        tr('기운이 약할 때는 새로 벌이지 않는 것이 최선입니다.'),
        tr('지키는 데 힘을 쓰면 손해가 남지 않습니다.'),
        tr('오늘 참은 말이 내일의 여유가 됩니다.'),
        tr('일찍 마무리하고 쉬는 것이 가장 이득입니다.'),
      ],
    };
    return rng.pick(closings[tier]!);
  }
}
