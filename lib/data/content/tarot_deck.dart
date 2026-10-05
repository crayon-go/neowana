import '../../core/lang.dart';
import 'ja/tarot_deck_ja.dart';

/// 타로 메이저 아르카나 22장.
///
/// 78장 전체(마이너 포함)로 늘리면 콘텐츠 작업량이 4배가 되는데 사용자 체감은
/// 거의 같다. 메이저만으로 시작하고, 리텐션이 확인되면 확장한다.
class TarotCard {
  const TarotCard({
    required this.number,
    required this.name,
    required this.keyword,
    required this.upright,
    required this.reversed,
  });

  final int number;
  final String name;
  final String keyword;

  /// 정방향 해석
  final String upright;

  /// 역방향 해석
  final String reversed;
}

/// 지금 언어의 덱. 순서·번호는 언어와 상관없이 같다(시드가 순서로 뽑는다).
List<TarotCard> get tarotDeck => L.pick(ko: _tarotDeckKo, ja: tarotDeckJa);

const _tarotDeckKo = <TarotCard>[
  TarotCard(
    number: 0,
    name: '바보',
    keyword: '새로운 시작',
    upright: '계산보다 직감이 맞는 시기입니다. 무엇이 될지 몰라도 일단 첫걸음을 떼는 것이 정답입니다.',
    reversed: '준비 없이 뛰어들어 손해를 볼 수 있습니다. 설레는 마음과 충동을 구분하세요.',
  ),
  TarotCard(
    number: 1,
    name: '마법사',
    keyword: '의지와 실행',
    upright: '필요한 재료가 이미 손에 있습니다. 방법을 더 찾기보다 지금 가진 것으로 시작하세요.',
    reversed: '말이 행동을 앞서고 있습니다. 계획을 줄이고 하나만 끝내보세요.',
  ),
  TarotCard(
    number: 2,
    name: '여사제',
    keyword: '내면의 목소리',
    upright: '답은 이미 알고 있습니다. 남의 조언보다 자신의 감각을 신뢰하세요.',
    reversed: '불안이 판단을 흐리고 있습니다. 결정을 미루고 정보를 더 모으세요.',
  ),
  TarotCard(
    number: 3,
    name: '여황제',
    keyword: '풍요와 돌봄',
    upright: '주변을 돌보는 일이 결국 자신에게 돌아옵니다. 관계에서 좋은 결실을 얻습니다.',
    reversed: '지나친 헌신이 자신을 소모시킵니다. 거절해야 할 것을 거절하세요.',
  ),
  TarotCard(
    number: 4,
    name: '황제',
    keyword: '질서와 책임',
    upright: '체계를 세울 때입니다. 원칙을 정해두면 흔들리지 않습니다.',
    reversed: '고집이 기회를 막고 있습니다. 다른 방식도 한 번 들어보세요.',
  ),
  TarotCard(
    number: 5,
    name: '교황',
    keyword: '배움과 조언',
    upright: '경험 있는 사람의 말이 큰 도움이 됩니다. 먼저 물어보세요.',
    reversed: '형식에 매여 본질을 놓치고 있습니다. 규칙보다 목적을 보세요.',
  ),
  TarotCard(
    number: 6,
    name: '연인',
    keyword: '선택과 결합',
    upright: '마음이 향하는 쪽이 맞습니다. 관계에서 진전이 있습니다.',
    reversed: '결정을 회피하고 있습니다. 미루는 것도 선택이며 대가가 따릅니다.',
  ),
  TarotCard(
    number: 7,
    name: '전차',
    keyword: '전진과 승리',
    upright: '방향이 정해졌다면 속도를 내도 좋습니다. 밀어붙이면 통합니다.',
    reversed: '무리한 속도가 사고를 부릅니다. 잠시 멈춰 점검하세요.',
  ),
  TarotCard(
    number: 8,
    name: '힘',
    keyword: '부드러운 강함',
    upright: '강하게 맞서지 않고 견디는 쪽이 이깁니다. 인내가 곧 실력입니다.',
    reversed: '참고 있는 것이 한계에 다다랐습니다. 솔직하게 표현하세요.',
  ),
  TarotCard(
    number: 9,
    name: '은둔자',
    keyword: '성찰',
    upright: '혼자 정리하는 시간이 필요합니다. 답은 조용할 때 떠오릅니다.',
    reversed: '고립이 길어지고 있습니다. 한 사람에게라도 털어놓으세요.',
  ),
  TarotCard(
    number: 10,
    name: '운명의 수레바퀴',
    keyword: '전환점',
    upright: '흐름이 바뀌는 시점입니다. 변화를 붙잡으면 유리해집니다.',
    reversed: '같은 자리를 반복하고 있습니다. 패턴을 하나만 끊어보세요.',
  ),
  TarotCard(
    number: 11,
    name: '정의',
    keyword: '균형과 판단',
    upright: '공정하게 처리하면 결과도 공정합니다. 사실에 근거해 판단하세요.',
    reversed: '한쪽 이야기만 듣고 있습니다. 반대편의 사정을 확인하세요.',
  ),
  TarotCard(
    number: 12,
    name: '매달린 사람',
    keyword: '관점의 전환',
    upright: '멈춰 있는 것이 손실이 아닙니다. 시야를 바꾸면 길이 보입니다.',
    reversed: '의미 없는 기다림이 이어집니다. 결단할 때입니다.',
  ),
  TarotCard(
    number: 13,
    name: '죽음',
    keyword: '끝과 재생',
    upright: '무언가 끝나야 다음이 시작됩니다. 놓아주는 편이 낫습니다.',
    reversed: '끝난 일을 붙잡고 있습니다. 미련이 새 기회를 가립니다.',
  ),
  TarotCard(
    number: 14,
    name: '절제',
    keyword: '조화',
    upright: '극단을 피하고 중간을 택하면 순조롭습니다. 속도를 일정하게 유지하세요.',
    reversed: '한쪽에 치우쳐 균형이 무너졌습니다. 무엇을 줄일지 정하세요.',
  ),
  TarotCard(
    number: 15,
    name: '악마',
    keyword: '집착',
    upright: '끊어야 할 습관이 눈에 보입니다. 알고 있으면서 못 놓는 것을 점검하세요.',
    reversed: '벗어나기 시작했습니다. 지금의 결심을 기록해두세요.',
  ),
  TarotCard(
    number: 16,
    name: '탑',
    keyword: '갑작스러운 변화',
    upright: '예상 밖의 일이 생길 수 있습니다. 무너지는 것은 대개 약했던 것입니다.',
    reversed: '큰 위기는 지나갔습니다. 남은 것을 차분히 수습하세요.',
  ),
  TarotCard(
    number: 17,
    name: '별',
    keyword: '희망',
    upright: '오래 기다린 일에 빛이 듭니다. 조금 더 버틸 가치가 있습니다.',
    reversed: '기대를 놓아버린 상태입니다. 작은 목표부터 다시 세우세요.',
  ),
  TarotCard(
    number: 18,
    name: '달',
    keyword: '불확실',
    upright: '보이는 것이 전부가 아닙니다. 확실해질 때까지 결정을 미루세요.',
    reversed: '안개가 걷히기 시작합니다. 오해가 풀릴 기회가 옵니다.',
  ),
  TarotCard(
    number: 19,
    name: '태양',
    keyword: '성취와 활력',
    upright: '숨길 것 없이 드러내도 좋은 시기입니다. 결과가 눈에 보입니다.',
    reversed: '자신감이 과해 방심할 수 있습니다. 마지막 확인을 거르지 마세요.',
  ),
  TarotCard(
    number: 20,
    name: '심판',
    keyword: '정산과 부름',
    upright: '지난 노력이 평가받는 시점입니다. 정리하고 마무리하세요.',
    reversed: '과거의 실수에 발이 묶여 있습니다. 자책보다 수정에 힘을 쓰세요.',
  ),
  TarotCard(
    number: 21,
    name: '세계',
    keyword: '완성',
    upright: '한 단계가 마무리됩니다. 성취를 인정하고 다음을 준비하세요.',
    reversed: '마지막 한 걸음이 남았습니다. 여기서 놓으면 아깝습니다.',
  ),
];

/// 3장 스프레드의 위치별 의미
List<String> get spreadPositions =>
    L.pick(ko: _spreadPositionsKo, ja: spreadPositionsJa);

const _spreadPositionsKo = <String>['과거 · 돌아볼 점', '현재 · 참고할 점', '미래 · 생각해볼 방향'];
