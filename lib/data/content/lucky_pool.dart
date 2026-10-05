/// 행운 아이템 풀.
///
/// "오늘의 행운의 색"류는 정보량이 거의 없지만 스크린샷에서 가장 눈에 띄고
/// 공유하고 싶게 만드는 요소다. 스토어 스크린샷과 SNS 공유를 노린 장치.
library;

import '../../core/lang.dart';
import 'ja/lucky_pool_ja.dart';

class LuckyColor {
  const LuckyColor(this.name, this.hex);
  final String name;
  final int hex;
}

List<LuckyColor> get luckyColors => L.pick(ko: _luckyColorsKo, ja: luckyColorsJa);
const _luckyColorsKo = <LuckyColor>[
  LuckyColor('연분홍', 0xFFF4B8C8),
  LuckyColor('청록', 0xFF2FA79B),
  LuckyColor('머스터드', 0xFFE0A61B),
  LuckyColor('라벤더', 0xFFA88BD0),
  LuckyColor('아이보리', 0xFFF0E6D2),
  LuckyColor('딥네이비', 0xFF2B3A67),
  LuckyColor('테라코타', 0xFFC4633F),
  LuckyColor('올리브', 0xFF7A8B4F),
  LuckyColor('스카이블루', 0xFF7FB6E0),
  LuckyColor('버건디', 0xFF7B2B3A),
  LuckyColor('민트', 0xFF9BD4C0),
  LuckyColor('차콜', 0xFF3F4448),
  LuckyColor('코랄', 0xFFF08A76),
  LuckyColor('세이지', 0xFF9CAF88),
  LuckyColor('플럼', 0xFF6B3A5B),
  LuckyColor('카멜', 0xFFC19A6B),
  LuckyColor('인디고', 0xFF3D4C8A),
  LuckyColor('살구', 0xFFF6C49B),
  LuckyColor('에메랄드', 0xFF0F8A5F),
  LuckyColor('슬레이트그레이', 0xFF6B7A85),
];

List<String> get luckyDirections => L.pick(ko: _luckyDirectionsKo, ja: luckyDirectionsJa);
const _luckyDirectionsKo = <String>['동쪽', '서쪽', '남쪽', '북쪽', '남동쪽', '남서쪽', '북동쪽', '북서쪽'];

List<String> get luckyItems => L.pick(ko: _luckyItemsKo, ja: luckyItemsJa);
const _luckyItemsKo = <String>[
  '손목시계',
  '텀블러',
  '이어폰',
  '노트와 펜',
  '향수',
  '반지',
  '스카프',
  '캔버스백',
  '립밤',
  '작은 화분',
  '열쇠고리',
  '선글라스',
  '머플러',
  '손수건',
  '만년필',
  '팔찌',
  '챙 있는 모자',
  '작은 거울',
  '책 한 권',
  '나무 빗',
];

List<String> get luckyFoods => L.pick(ko: _luckyFoodsKo, ja: luckyFoodsJa);
const _luckyFoodsKo = <String>[
  '따뜻한 국물 요리',
  '제철 과일',
  '견과류 한 줌',
  '두부 요리',
  '샐러드',
  '떡',
  '해산물',
  '달걀 요리',
  '요거트',
  '뿌리채소 반찬',
  '따뜻한 차',
  '닭고기 요리',
  '버섯 요리',
  '나물 반찬',
  '흰살 생선',
  '고구마',
  '단호박',
  '콩 요리',
  '배추 요리',
  '잡곡밥',
];

/// 시간대별 흐름 — 리워드 광고 뒤에 보여주는 상세 콘텐츠용
List<String> get timeSlots => L.pick(ko: _timeSlotsKo, ja: timeSlotsJa);
const _timeSlotsKo = <String>[
  '아침 (6시~9시)',
  '오전 (9시~12시)',
  '오후 (12시~18시)',
  '저녁 (18시~21시)',
  '밤 (21시~24시)',
];

/// 다섯 시간대에 **비복원 추출**로 배분된다(`FortuneEngine._detail`).
/// 그래서 특정 시간대를 전제하는 문장("아침에는…")은 넣을 수 없다. 시간대에 맞는
/// 할 일은 `timeSlotActions`(detail_text.dart)에 따로 둔다.
List<String> get timeSlotCopy => L.pick(ko: _timeSlotCopyKo, ja: timeSlotCopyJa);
const _timeSlotCopyKo = <String>[
  '중요한 일에 집중할 시간을 마련해보세요.',
  '차분하게 정리하기 좋은 구간입니다.',
  '집중력이 다소 떨어집니다. 단순한 일을 처리하세요.',
  '사람을 만나기에 유리한 시간입니다.',
  '판단이 흐려질 수 있어 결정은 피하세요.',
  '예상 밖의 연락이나 소식이 올 수 있습니다.',
  '몸을 쓰기보다 머리를 쓰는 일이 맞습니다.',
  '한숨 돌리고 재정비하기에 알맞습니다.',
  '마무리와 정산에 적합한 구간입니다.',
  '새로 시작하기보다 하던 일을 이어가기 좋습니다.',
  '짧게라도 몸을 움직이면 흐름이 살아납니다.',
  '말보다 글로 남기는 편이 유리한 구간입니다.',
  '기다렸던 답이 이 시간에 올 수 있습니다.',
  '무리하지 않으면 잔잔하게 지나갑니다.',
  '혼자 있는 시간이 도움이 되는 구간입니다.',
];

/// 오늘의 조언 (상세 콘텐츠 마지막에 배치 — 가장 기억에 남는 자리)
List<String> get dailyAdvice => L.pick(ko: _dailyAdviceKo, ja: dailyAdviceJa);
const _dailyAdviceKo = <String>[
  '오늘 하루를 바꾸는 건 큰 결심이 아니라 미뤄둔 일 하나를 끝내는 것입니다.',
  '설명하지 않아도 되는 일에 에너지를 쓰지 마세요.',
  '남의 속도에 맞추다 보면 내 방향을 잃습니다.',
  '지금 불편한 감정은 오래 남지 않습니다. 판단만 미루세요.',
  '작게 시작한 것이 결국 남습니다.',
  '거절도 성실한 대답입니다.',
  '가장 급한 일보다 가장 미룬 일을 먼저 하세요.',
  '한 사람에게라도 다정하면 그 하루는 성공입니다.',
  '완벽하게 하려다 시작조차 못하는 게 가장 큰 손실입니다.',
  '오늘의 피로는 오늘 안에 풀어야 내일로 넘어가지 않습니다.',
  '비교는 정보가 아니라 소음입니다.',
  '결과가 안 보여도 방향이 맞으면 계속 가도 됩니다.',
  '하기 싫은 일 하나를 10분만 해보세요. 대개 10분으로 끝납니다.',
  '결정을 못 하겠으면 되돌릴 수 있는 쪽을 고르세요.',
  '기분이 나쁠 때 내린 결론은 대체로 틀립니다.',
  '할 일을 머리에 담아두면 그 자체가 피로입니다. 적어두세요.',
  '고맙다는 말은 늦게 하면 힘을 잃습니다.',
  '남의 기대를 다 맞추면 정작 내 일이 남지 않습니다.',
  '오늘 안 되는 일은 내일도 안 됩니다. 방법을 바꿔보세요.',
  '잘 쉬는 것도 하루의 성과입니다.',
  '조언은 구할 사람을 정해두고 구하세요.',
  '한 번에 하나. 두 개를 같이 하면 둘 다 늦어집니다.',
  '오늘의 나를 어제의 나와만 비교하세요.',
  '말을 아껴서 후회한 적은 생각보다 적습니다.',
];
