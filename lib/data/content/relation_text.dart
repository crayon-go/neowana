/// 인연 지도의 역할 라벨과 한 줄 문장 풀.
///
/// 라벨은 (섹터 × 오늘의 일진 관계) 테이블에서 결정론적으로 나오고,
/// 한 줄 문장만 시드로 고른다. 라벨까지 난수로 고르면 같은 관계인데
/// A 기기와 B 기기에서 다른 말이 나와 신뢰를 잃는다.
library;

import '../../core/lang.dart';
import '../relation_role.dart';
import 'ja/relation_text_ja.dart';

/// 지도 림에 적는 섹터 제목.
const _sectorTitleKo = <RelationSector, String>{
  RelationSector.benefactor: '나를 돕는 인연',
  RelationSector.nurture: '내가 돕는 인연',
  RelationSector.peer: '함께 가는 인연',
  RelationSector.drive: '내가 이끄는 인연',
  RelationSector.challenge: '나를 키우는 인연',
};

/// 오늘의 역할 라벨. 섹터는 원국이라 불변, 라벨은 일진 따라 매일 바뀐다.
const _roleLabelKo = <RelationSector, Map<DayAspect, String>>{
  RelationSector.benefactor: {
    DayAspect.boosts: '나를 돕는 귀인',
    DayAspect.matches: '조언을 주는 사람',
    DayAspect.presses: '위로가 되어주는 사람',
    DayAspect.drains: '묵묵히 지켜주는 사람',
    DayAspect.defies: '복을 물어다 주는 사람',
  },
  RelationSector.nurture: {
    DayAspect.boosts: '내가 힘이 되어줄 사람',
    DayAspect.matches: '오늘 챙겨볼 사람',
    DayAspect.presses: '내 위로가 필요한 사람',
    DayAspect.drains: '내가 밀어주면 크는 사람',
    DayAspect.defies: '내 조언이 통하는 사람',
  },
  RelationSector.peer: {
    DayAspect.boosts: '활력을 주는 사람',
    DayAspect.matches: '함께 달릴 동료',
    DayAspect.presses: '수다가 약이 되는 친구',
    DayAspect.drains: '편하게 기댈 친구',
    DayAspect.defies: '서로 응원이 필요한 사이',
  },
  RelationSector.drive: {
    DayAspect.boosts: '기회를 함께 만들 인연',
    DayAspect.matches: '내가 이끄는 관계',
    DayAspect.presses: '오늘은 내가 리드',
    DayAspect.drains: '결실을 나눌 사람',
    DayAspect.defies: '밀당이 필요한 사이',
  },
  RelationSector.challenge: {
    DayAspect.boosts: '나를 단련시키는 사람',
    DayAspect.matches: '자극이 되는 사람',
    DayAspect.presses: '오늘은 한 발 물러서기',
    DayAspect.drains: '의외의 배움을 주는 사람',
    DayAspect.defies: '긴장 주의',
  },
};

/// 띠가 충·원진일 때 라벨을 덮어쓰는 주의 변형.
/// 좋은 방향 섹터라도 이 날의 문장 톤이 마냥 밝으면 근거(감점)와 어긋난다.
const _cautionRoleLabelKo = <RelationSector, String>{
  RelationSector.benefactor: '고마운 사람, 오늘은 한 걸음 뒤에서',
  RelationSector.nurture: '돕더라도 오늘은 천천히',
  RelationSector.peer: '가까울수록 말을 고르기',
  RelationSector.drive: '이끌되 오늘은 부드럽게',
  RelationSector.challenge: '부딪히기 쉬운 날',
};

/// 지도·상세 상단에 붙는 한 줄. 시드로 골라 하루 동안 고정된다.
const _roleLinePoolKo = <RelationSector, List<String>>{
  RelationSector.benefactor: [
    '막히는 일이 있다면 이 사람에게 먼저 물어보세요.',
    '오늘 이 사람의 말에는 힌트가 들어 있습니다.',
    '기대어도 좋은 날입니다. 고맙다는 말을 잊지 마세요.',
    '이 사람이 건네는 사소한 호의가 오늘의 복이 됩니다.',
    '연락이 망설여지면 그게 오늘 먼저 할 일입니다.',
    '이 사람 앞에서는 모른다고 말해도 괜찮습니다.',
    '받은 것을 기억해두면 이 관계가 오래갑니다.',
    '어려운 부탁을 꺼내볼 수 있는 날입니다.',
  ],
  RelationSector.nurture: [
    '먼저 연락해 보세요. 당신의 한마디가 큰 힘이 됩니다.',
    '오늘은 당신이 이 사람의 귀인입니다.',
    '작은 도움이 오래 기억될 날입니다.',
    '당신이 내민 손이 이 관계를 한 뼘 자라게 합니다.',
    '가르치려 들지 말고 들어주기만 해도 충분합니다.',
    '이 사람에게는 당신의 칭찬이 가장 크게 들립니다.',
    '바쁘다는 말 대신 잠깐이라도 시간을 내보세요.',
    '오늘 건넨 한마디가 이 사람의 하루를 바꿉니다.',
  ],
  RelationSector.peer: [
    '같이 밥 한 끼 하기 좋은 날입니다.',
    '나란히 걷기만 해도 기운이 나는 사이입니다.',
    '농담 한마디가 서로의 피로를 풀어줍니다.',
    '오늘의 고민을 나누면 절반이 됩니다.',
    '안부 한 줄이면 충분한 사이입니다.',
    '오늘은 서로 자랑을 해도 좋은 날입니다.',
    '경쟁하지 않아도 되는 사람이라 편안합니다.',
    '같이 하기로 했던 일을 오늘 꺼내보세요.',
  ],
  RelationSector.drive: [
    '오늘은 당신이 방향을 정해도 좋습니다.',
    '함께 도모하는 일이 있다면 오늘 한 발 진전시켜 보세요.',
    '당신의 추진력이 이 관계의 결실을 앞당깁니다.',
    '제안은 당신이 먼저. 응답은 생각보다 빠를 겁니다.',
    '역할을 나누면 속도가 배로 붙습니다.',
    '당신이 결정을 미루면 이 사람도 함께 멈춥니다.',
    '큰 그림을 먼저 보여주면 잘 따라옵니다.',
    '오늘 정한 것은 기록으로 남겨두세요.',
  ],
  RelationSector.challenge: [
    '오늘의 긴장은 당신을 한 단계 키우는 수업료입니다.',
    '정면으로 맞서기보다 한 박자 쉬어 가세요.',
    '이 사람의 까다로움에서 배울 점을 찾아보세요.',
    '거슬리는 말도 오늘은 흘려보내는 편이 이깁니다.',
    '이 사람의 말에서 사실만 골라 들으세요.',
    '설득하려 하지 않고 그냥 두는 것도 방법입니다.',
    '불편함이 곧 손해는 아닙니다.',
    '거리를 두는 것도 관계를 지키는 방법입니다.',
  ],
};

/// 충·원진 날의 한 줄.
const _cautionLinePoolKo = <String>[
  '중요한 이야기는 내일로 미루는 편이 좋습니다.',
  '오늘은 짧게, 대신 다정하게.',
  '오해가 생기기 쉬운 날입니다. 문자보다 목소리로 전하세요.',
  '지지 않으려 하면 오늘은 둘 다 손해입니다.',
  '지금 떠오른 그 말은 하지 않는 편이 낫습니다.',
  '약속을 새로 잡기보다 있는 약속만 지키세요.',
  '한 발 물러서는 쪽이 결국 유리해집니다.',
  '오늘의 서운함은 며칠 뒤에 다시 보세요.',
];

// ── 지금 언어의 값 ─────────────────────────────────────────────────────────

Map<RelationSector, String> get sectorTitle => L.pick(ko: _sectorTitleKo, ja: sectorTitleJa);
Map<RelationSector, Map<DayAspect, String>> get roleLabel => L.pick(ko: _roleLabelKo, ja: roleLabelJa);
Map<RelationSector, String> get cautionRoleLabel => L.pick(ko: _cautionRoleLabelKo, ja: cautionRoleLabelJa);
Map<RelationSector, List<String>> get roleLinePool => L.pick(ko: _roleLinePoolKo, ja: roleLinePoolJa);
List<String> get cautionLinePool => L.pick(ko: _cautionLinePoolKo, ja: cautionLinePoolJa);
