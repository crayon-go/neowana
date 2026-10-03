import 'dart:math' as math;

import '../../core/seed.dart';
import '../fortune.dart';

/// 홈에서 다온이 건네는 한마디.
///
/// 헤드라인·총운 본문을 되풀이하지 않고, 오늘 네 분야 중 하나를 골라
/// "이럴 때 이렇게" 할 일 하나로 끝낸다. 좋은 날은 가장 높은 분야,
/// 주의인 날은 가장 낮은 분야 하나만 짚는다 — 나쁜 소식을 늘어놓지 않는다.
String homeMascotLine(DailyFortune fortune, math.Random rng) {
  final tier = FortuneTier.of(fortune.total);
  final sorted = [...fortune.categories]
    ..sort((a, b) => b.score.compareTo(a.score));
  final best = sorted.first;
  final worst = sorted.last;
  final opener = rng.pick(_openers[tier]!);
  // 분야 이름이 전부 '운'으로 끝나 받침이 있으므로 조사는 '이'로 고정된다.
  return switch (tier) {
    FortuneTier.great || FortuneTier.good =>
      '$opener ${best.kind.label}이 ${best.score}점으로 제일 좋아요. '
          '${rng.pick(_bestTips[best.kind]!)}',
    FortuneTier.fair =>
      '$opener ${best.kind.label}(${best.score}점)부터 챙겨 보세요. '
          '${rng.pick(_bestTips[best.kind]!)}',
    FortuneTier.caution =>
      '$opener ${worst.kind.label}만 살살 다뤄요. '
          '${rng.pick(_cautionTips[worst.kind]!)}',
  };
}

const _openers = <FortuneTier, List<String>>{
  FortuneTier.great: [
    '와, 오늘 기운이 정말 좋아요!',
    '오늘은 대길이에요! 제가 다 신나요.',
    '반짝반짝한 날이에요!',
    '오늘 같은 날은 아껴 두지 마세요!',
  ],
  FortuneTier.good: [
    '오늘 흐름이 순해요.',
    '좋은 바람이 불어요.',
    '웃을 일이 하나쯤은 꼭 있는 날이에요.',
    '발걸음이 가벼운 날이에요.',
  ],
  FortuneTier.fair: [
    '오늘은 잔잔한 날이에요.',
    '천천히 가면 딱 좋은 날이에요.',
    '평범해 보여도 작은 기회가 숨어 있어요.',
    '오늘은 욕심보다 꾸준함이에요.',
  ],
  FortuneTier.caution: [
    '오늘은 쉬어 가는 날이에요. 괜찮아요!',
    '살짝 흐린 날이지만 제가 같이 있을게요.',
    '나쁘기만 한 날은 없어요.',
    '오늘은 조심조심, 대신 내일이 가벼워져요.',
  ],
};

const _bestTips = <CategoryKind, List<String>>{
  CategoryKind.love: [
    '미뤄 둔 안부 한 줄, 오늘 보내 보세요.',
    '오늘 만나는 사람에게 칭찬 하나 건네 보세요.',
    '먼저 웃어 주면 대화가 술술 풀려요.',
    '보고 싶던 사람에게 사진 한 장 보내 보세요.',
  ],
  CategoryKind.money: [
    '미뤄 둔 정산·환불을 오늘 챙겨 보세요.',
    '가계부를 한 번 열어 보면 새는 돈이 보여요.',
    '작게 모아 둔 돈이 기분 좋게 불어나는 날이에요.',
    '할인 쿠폰함을 한 번 열어 보세요.',
  ],
  CategoryKind.work: [
    '제일 어려운 일부터 손대면 술술 풀려요.',
    '회의에서 한마디 먼저 꺼내 보세요.',
    '오전에 집중하면 오후가 가벼워요.',
    '미뤄 둔 메일 하나를 오늘 보내 보세요.',
  ],
  CategoryKind.health: [
    '점심 먹고 10분만 걸어 보세요.',
    '물 한 잔 더 마시는 걸로 충분해요.',
    '오늘은 일찍 자는 게 최고의 행운이에요.',
    '어깨 한 번 쭉 펴고 기지개를 켜 보세요.',
  ],
};

const _cautionTips = <CategoryKind, List<String>>{
  CategoryKind.love: [
    '서운한 말은 내일로 미뤄 두세요.',
    '보내기 전에 한 번만 다시 읽어 봐요.',
    '오늘은 듣는 쪽이 이기는 날이에요.',
  ],
  CategoryKind.money: [
    '결제 버튼 앞에서 한 번만 숨 고르기!',
    '큰 지출은 내일 다시 봐요.',
    '장바구니는 하루 묵혀도 늦지 않아요.',
  ],
  CategoryKind.work: [
    '마감은 한 번 더 확인해요.',
    '새 일보다 하던 일 마무리가 좋아요.',
    '중요한 결정은 오후로 미뤄 봐요.',
  ],
  CategoryKind.health: [
    '무리한 약속은 하나 줄여요.',
    '따뜻한 차 한 잔으로 쉬어 가요.',
    '계단에서는 천천히, 발밑을 봐요.',
  ],
};
