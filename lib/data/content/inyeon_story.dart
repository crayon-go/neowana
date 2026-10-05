/// 인연 지도의 칭호·한줄평·관계 비유 문구.
///
/// 전부 계산 결과에 붙는 고정 문장이다(난수 없음). 같은 두 사람은 언제 봐도
/// 같은 비유가 나와야 지도를 믿을 수 있다.
library;

import '../../core/lang.dart';
import '../relation_role.dart';
import '../saju.dart';
import 'ja/inyeon_story_ja.dart';

/// 일간으로 정하는 칭호. 친구 카드에는 생월이 없으므로 일간 하나로만 만든다.
const _ganPersonaKo = <Gan, ({String title, String tagline})>{
  Gan.gap: (title: '곧게 뻗는 큰 나무', tagline: '한번 정한 길은 끝까지 가는 사람'),
  Gan.eul: (title: '어디서든 피는 덩굴꽃', tagline: '부드럽게 감아 올라 끝내 꽃을 피우는 사람'),
  Gan.byeong: (title: '한낮의 햇살', tagline: '곁에 있으면 주변이 환해지는 사람'),
  Gan.jeong: (title: '밤을 지키는 등불', tagline: '가까운 사람을 오래 따뜻하게 비추는 사람'),
  Gan.mu: (title: '듬직한 큰 산', tagline: '말보다 무게로 믿음을 주는 사람'),
  Gan.gi: (title: '무엇이든 키우는 텃밭', tagline: '곁에 두면 사람도 일도 자라는 사람'),
  Gan.gyeong: (title: '단단한 무쇠', tagline: '옳다고 믿으면 끝까지 밀고 가는 사람'),
  Gan.sin: (title: '빛나는 보석', tagline: '다듬을수록 빛나는 섬세한 사람'),
  Gan.im: (title: '멀리 흐르는 큰 강', tagline: '사람과 이야기가 저절로 모여드는 사람'),
  Gan.gye: (title: '조용히 스미는 단비', tagline: '티 내지 않고 마음을 적셔주는 사람'),
};

/// 오행 캐릭터 종족 이름(`OhaengCharacter`와 같은 짝).
const _ohaengSpeciesKo = <Ohaeng, String>{
  Ohaeng.wood: '새싹',
  Ohaeng.fire: '불꽃',
  Ohaeng.earth: '바위',
  Ohaeng.metal: '별',
  Ohaeng.water: '물방울',
};

/// 지도 칩에 쓰는 짧은 이름.
const _sectorShortKo = <RelationSector, String>{
  RelationSector.benefactor: '나를 돕는',
  RelationSector.nurture: '내가 돕는',
  RelationSector.peer: '함께 가는',
  RelationSector.drive: '내가 이끄는',
  RelationSector.challenge: '나를 키우는',
};

/// 기운이 흐르는 방향. 상대 → 나, 나 → 상대, 서로.
enum FlowDirection { inward, outward, both }

FlowDirection flowOf(RelationSector sector) => switch (sector) {
      RelationSector.benefactor || RelationSector.challenge => FlowDirection.inward,
      RelationSector.nurture || RelationSector.drive => FlowDirection.outward,
      RelationSector.peer => FlowDirection.both,
    };

/// "관계 이름은 무슨 뜻인가요?" 풀이.
const _sectorMeaningIntroKo = '두 사람의 일간 오행이 서로 살려주는지(생), 다스리는지(극)로 방향을 나눠요. '
    '사람의 좋고 나쁨이나 서열을 뜻하지 않아요.';

const _sectorMeaningKo = <RelationSector, String>{
  RelationSector.benefactor: '상대의 기운이 나를 살려주는 사이(생)예요. 조언·위로처럼 힘을 받기 쉬워요.',
  RelationSector.nurture: '내 기운이 상대를 살려주는 사이(생)예요. 내가 마음을 쓰고 챙겨주기 쉬워요.',
  RelationSector.peer: '두 사람이 같은 기운인 사이예요. 성향이 비슷해 편하고 속도가 잘 맞아요.',
  RelationSector.drive: '내 기운이 상대를 다스리는 사이(극)예요. 극은 나쁜 뜻이 아니라 방향을 잡고 일을 굴리는 힘이에요.',
  RelationSector.challenge: '상대의 기운이 나를 다스리는 사이(극)예요. 기준과 긴장을 주지만 그만큼 나를 단단하게 해요.',
};

const _scoreMeaningKo = '오늘 궁합은 두 사람의 오행과 띠 관계에 오늘의 일진을 더해 계산한 참고값이에요. '
    '날마다 달라지고, 관계의 가치를 매기지 않아요.';

/// 생(生)과 극(剋) 한 쌍마다 하나씩, 자연에서 빌린 장면.
const _generateImage = <Ohaeng, String>{
  Ohaeng.wood: '장작이 불씨를 살리듯', // 목생화
  Ohaeng.fire: '타고 남은 재가 땅을 기름지게 하듯', // 화생토
  Ohaeng.earth: '흙 속에서 광석이 여물듯', // 토생금
  Ohaeng.metal: '바위 틈에서 샘물이 솟듯', // 금생수
  Ohaeng.water: '빗물이 뿌리를 적시듯', // 수생목
};

const _controlImage = <Ohaeng, String>{
  Ohaeng.wood: '뿌리가 흙을 붙잡듯', // 목극토
  Ohaeng.fire: '불길이 쇠를 벼리듯', // 화극금
  Ohaeng.earth: '둑이 물길을 잡아주듯', // 토극수
  Ohaeng.metal: '끌이 나무를 다듬듯', // 금극목
  Ohaeng.water: '물이 불길을 다스리듯', // 수극화
};

/// 두 사람 오행 관계의 한글 표기. 예: '수생목', '같은 화 기운'.
String bondCodeOf(RelationSector sector, Ohaeng mine, Ohaeng theirs) =>
    L.ja ? bondCodeOfJa(sector, mine, theirs) : switch (sector) {
      RelationSector.benefactor => '${theirs.label}생${mine.label}',
      RelationSector.nurture => '${mine.label}생${theirs.label}',
      RelationSector.drive => '${mine.label}극${theirs.label}',
      RelationSector.challenge => '${theirs.label}극${mine.label}',
      RelationSector.peer => '같은 ${mine.label} 기운',
    };

/// 관계 비유 한 줄. 기준 인물([mine]) 쪽에서 읽는다.
String bondImageOf(RelationSector sector, Ohaeng mine, Ohaeng theirs) =>
    L.ja ? bondImageOfJa(sector, mine, theirs) : switch (sector) {
      RelationSector.benefactor =>
        '${_generateImage[theirs]} — 이 사람 곁에서 기운이 다시 차올라요.',
      RelationSector.nurture =>
        '${_generateImage[mine]} — 내가 건네는 마음이 이 사람을 자라게 해요.',
      RelationSector.drive =>
        '${_controlImage[mine]} — 내가 방향을 잡으면 함께 결과를 만들어요.',
      RelationSector.challenge =>
        '${_controlImage[theirs]} — 부딪히는 만큼 내가 단단해져요.',
      RelationSector.peer => '같은 결의 기운이 나란히 흐르듯 — 말하지 않아도 속도가 맞아요.',
    };

/// 관계를 오래 가게 하는 한 마디.
const _bondTipKo = <RelationSector, String>{
  RelationSector.benefactor: '받기만 하면 한쪽으로 기울어요. 가끔은 내가 먼저 안부를 건네 보세요.',
  RelationSector.nurture: '주기만 하면 나도 지쳐요. 도움이 필요한지 먼저 물어보는 게 좋아요.',
  RelationSector.peer: '닮은 만큼 부딪히는 지점도 같아요. 역할을 나누면 더 편해져요.',
  RelationSector.drive: '내 속도를 앞세우면 멀어질 수 있어요. 상대의 방식도 들어보세요.',
  RelationSector.challenge: '날이 선 날엔 결론을 미뤄도 괜찮아요. 이유를 먼저 물어보세요.',
};

/// 지도 구성 한줄평.
({String headline, String body}) mapSummaryOf(Map<RelationSector, int> counts) {
  if (L.ja) return mapSummaryOfJa(counts);
  final total = counts.values.fold(0, (a, b) => a + b);
  if (total == 0) {
    return (
      headline: '아직 비어 있는 지도예요',
      body: '인연을 더하면 내 주변 기운이 어느 쪽으로 흐르는지 보여요.',
    );
  }
  final top = counts.values.reduce((a, b) => a > b ? a : b);
  final leaders = [
    for (final s in RelationSector.values)
      if ((counts[s] ?? 0) == top) s
  ];
  if (leaders.length > 1 && total >= 3) {
    return (
      headline: '여러 방향의 인연이 고르게 있어요',
      body: '받고, 주고, 나란히 가는 관계가 골고루 섞인 균형 잡힌 지도예요.',
    );
  }
  return switch (leaders.first) {
    RelationSector.benefactor => (
        headline: '나를 돕는 인연이 많아요',
        body: '힘이 들어오는 모양의 지도예요. 기댈 곳이 넉넉한 만큼 받은 마음을 가끔 돌려주면 더 오래가요.',
      ),
    RelationSector.nurture => (
        headline: '내가 챙기는 인연이 많아요',
        body: '힘이 밖으로 흘러가는 모양의 지도예요. 주변이 나를 찾는 만큼, 나를 채워줄 사람도 곁에 두세요.',
      ),
    RelationSector.peer => (
        headline: '결이 비슷한 인연이 많아요',
        body: '나란히 걷는 모양의 지도예요. 편하고 든든한 대신 새로운 자극은 적을 수 있어요.',
      ),
    RelationSector.drive => (
        headline: '내가 이끄는 인연이 많아요',
        body: '내가 방향을 잡는 모양의 지도예요. 함께 결과를 만들기 좋지만, 가끔은 상대의 속도에 맞춰 보세요.',
      ),
    RelationSector.challenge => (
        headline: '나를 단련시키는 인연이 많아요',
        body: '긴장이 들어오는 모양의 지도예요. 부딪히는 만큼 단단해지니, 지칠 땐 나를 돕는 인연에게 기대세요.',
      ),
  };
}

/// 사주에 빈 오행이 있으면 어떤 캐릭터 친구가 반가운지 알려준다.
String elementNoteOf(String name, OhaengBalance balance) {
  if (L.ja) return elementNoteOfJa(name, balance);
  final missing = balance.missing;
  if (missing.isEmpty) {
    return '$name님 사주에는 다섯 기운이 모두 있어요. 어떤 인연이 와도 맞춰갈 자리가 있어요.';
  }
  final labels = missing.map((e) => e.label).join('·');
  final friends = missing.map((e) => ohaengSpecies[e]).join('·');
  return '$name님 사주에는 $labels 기운이 비어 있어요. $friends 친구가 들어오면 빈자리를 채워줘요.';
}

// 언어별로 고르는 게터. 한국어 원문은 위의 `_…Ko`, 일본어는 `ja/inyeon_story_ja.dart`.

typedef GanPersona = ({String title, String tagline});

Map<Gan, GanPersona> get ganPersona =>
    L.pick(ko: _ganPersonaKo, ja: ganPersonaJa);
Map<Ohaeng, String> get ohaengSpecies =>
    L.pick(ko: _ohaengSpeciesKo, ja: ohaengSpeciesJa);
Map<RelationSector, String> get sectorShort =>
    L.pick(ko: _sectorShortKo, ja: sectorShortJa);
String get sectorMeaningIntro =>
    L.pick(ko: _sectorMeaningIntroKo, ja: sectorMeaningIntroJa);
Map<RelationSector, String> get sectorMeaning =>
    L.pick(ko: _sectorMeaningKo, ja: sectorMeaningJa);
String get scoreMeaning => L.pick(ko: _scoreMeaningKo, ja: scoreMeaningJa);
Map<RelationSector, String> get bondTip =>
    L.pick(ko: _bondTipKo, ja: bondTipJa);
