/// 궁합 문구.
///
/// 점수 구간별 문장은 시드로 고르지만, **해설은 고르지 않는다.** 오행 관계와
/// 띠 관계 해설은 계산 결과에 1:1로 대응하는 고정 문장이다. 같은 관계에
/// 다른 설명이 나오면 근거를 보여주는 의미가 사라진다.
library;

import '../../core/lang.dart';
import '../../core/seed.dart';
import '../compatibility.dart';
import '../saju.dart';
import 'ja/compat_text_ja.dart';

/// 점수 구간별 한 줄 제목. 광고 없이 보인다.
const _compatHeadlinesKo = <FortuneTier, List<String>>{
  FortuneTier.great: [
    '오래 가는 인연입니다',
    '서로를 키워주는 사이입니다',
    '드물게 잘 맞는 조합입니다',
  ],
  FortuneTier.good: [
    '편안하게 이어지는 사이입니다',
    '무리 없이 어울리는 조합입니다',
    '함께 있을 때 힘이 덜 드는 사이입니다',
  ],
  FortuneTier.fair: [
    '노력한 만큼 가까워지는 사이입니다',
    '서로를 알아가는 시간이 필요합니다',
    '맞춰가면 충분히 좋아지는 조합입니다',
  ],
  FortuneTier.caution: [
    '부딪히기 쉬우니 말을 아껴야 합니다',
    '거리를 지킬 때 오래 갑니다',
    '급하게 가까워지면 어긋나기 쉽습니다',
  ],
};

/// 무료로 보여주는 한 줄. 리워드를 볼 이유를 남기되 빈손으로 돌려보내지 않는다.
const _compatFreeLinesKo = <FortuneTier, List<String>>{
  FortuneTier.great: [
    '두 사람의 기운이 서로 부족한 자리를 채웁니다. 오늘 먼저 연락하는 쪽이 이득입니다.',
    '한쪽이 지쳐 있어도 다른 쪽이 끌어올려 주는 관계입니다. 미루던 이야기를 꺼내기 좋습니다.',
    '같이 있는 시간이 길어질수록 서로 편해지는 조합입니다. 약속을 잡아도 좋습니다.',
  ],
  FortuneTier.good: [
    '큰 갈등 없이 흘러가는 사이입니다. 다만 표현하지 않으면 서로 짐작만 하게 됩니다.',
    '무난한 조합이라 방심하기 쉽습니다. 오늘은 사소한 것이라도 물어보세요.',
    '서로 다르지만 부딪히지는 않습니다. 상대의 속도를 존중하면 더 좋아집니다.',
  ],
  FortuneTier.fair: [
    '결이 달라 처음엔 어색할 수 있습니다. 한 번에 이해하려 들지 않는 편이 낫습니다.',
    '맞는 부분과 안 맞는 부분이 뚜렷합니다. 안 맞는 쪽을 고치려 하면 멀어집니다.',
    '시간이 필요한 조합입니다. 오늘은 결론을 내지 말고 듣기만 해도 충분합니다.',
  ],
  FortuneTier.caution: [
    '작은 말투에 서로 예민해지는 관계입니다. 오늘은 중요한 결정을 미루세요.',
    '기운이 부딪히니 붙어 있는 시간을 줄이는 편이 낫습니다. 나쁜 사람이라는 뜻은 아닙니다.',
    '같은 말을 다르게 받아들이기 쉽습니다. 문자보다 직접 말하는 편이 안전합니다.',
  ],
};

/// 마지막 조언. 리워드 이후에 보인다.
const _compatAdvicePoolKo = <String>[
  '궁합은 두 사람이 얼마나 맞는지가 아니라, 어긋날 때 무엇을 조심하면 되는지를 알려주는 지도입니다.',
  '점수가 높아도 표현하지 않으면 남고, 점수가 낮아도 서로 알고 조심하면 오래 갑니다.',
  '상대를 바꾸려는 마음이 들 때가 이 궁합에서 가장 위험한 순간입니다.',
  '오늘 하루만이라도 상대의 방식이 틀린 게 아니라 다른 것이라고 생각해 보세요.',
  '잘 맞는 사이일수록 고맙다는 말을 아끼게 됩니다. 오늘 한 번 해보세요.',
  '관계가 흔들릴 때는 상대의 말이 아니라 상대의 상황을 먼저 보는 편이 낫습니다.',
];

const _ohaengBondLabelKo = <OhaengBond, String>{
  OhaengBond.same: '같은 오행',
  OhaengBond.generating: '상생(相生)',
  OhaengBond.controlling: '상극(相剋)',
};

const _zhiBondLabelKo = <ZhiBond, String>{
  ZhiBond.samhap: '삼합(三合)',
  ZhiBond.yukhap: '육합(六合)',
  ZhiBond.chung: '육충(六沖)',
  ZhiBond.wonjin: '원진(怨嗔)',
  ZhiBond.none: '평범한 조합',
};

const _zhiBondTextKo = <ZhiBond, String>{
  ZhiBond.samhap: '두 사람의 띠는 삼합(三合)입니다. 셋이 모여 하나의 기운을 이루는 '
      '조합 중 둘이라, 명리에서 가장 강한 결속으로 봅니다. 목적이 같을 때 특히 '
      '힘이 나고, 함께 뭔가를 시작하기에 좋은 사이입니다.',
  ZhiBond.yukhap: '두 사람의 띠는 육합(六合)입니다. 둘이 짝을 이루는 조합이라 '
      '서로를 붙잡아 주는 힘이 있습니다. 크게 다투더라도 결국 다시 이어지는 '
      '경우가 많습니다.',
  ZhiBond.chung: '두 사람의 띠는 육충(六沖)입니다. 정면으로 부딪치는 자리라 '
      '변화가 많고 자극이 강합니다. 나쁜 인연이라는 뜻이 아니라, 서로를 흔들어 '
      '움직이게 만드는 관계입니다. 지치지 않으려면 각자의 시간을 지켜야 합니다.',
  ZhiBond.wonjin: '두 사람의 띠는 원진(怨嗔)입니다. 까닭 없이 서로 거슬리기 쉬운 '
      '자리로 봅니다. 큰 사건이 아니라 말투나 습관 같은 사소한 것에서 마음이 '
      '식기 쉬우니, 서운한 일은 쌓아두지 말고 그때 말하는 편이 낫습니다.',
  ZhiBond.none: '두 사람의 띠는 특별히 끌어당기거나 부딪치는 자리가 아닙니다. '
      '띠보다는 서로가 쌓은 시간이 관계를 결정하는 조합입니다.',
};

String sameOhaengText(Ohaeng e) => L.ja ? sameOhaengTextJa(e) : '두 사람의 일간이 모두 ${e.label}(${e.hanja})입니다. '
    '세상을 보는 방식이 닮아 설명하지 않아도 통하는 편입니다. 대신 약점도 같아서 '
    '둘 다 지치는 시기가 겹치기 쉽습니다. 서로 기대기만 하면 함께 주저앉으니, '
    '한 사람은 한 발 물러나 봐주는 역할을 맡는 게 좋습니다.';

/// 상대가 나를 생하는 관계 — 받는 쪽이 나다.
String theyFeedMeText(Ohaeng them, Ohaeng me) => L.ja
    ? theyFeedMeTextJa(them, me)
    : '상대의 ${them.label}(${them.hanja})${josa(them.label, '이', '가')} '
    '당신의 ${me.label}(${me.hanja})${josa(me.label, '을', '를')} '
    '살려주는 관계입니다. 당신은 이 사람과 있을 때 힘이 덜 들고 생각이 잘 풀립니다. '
    '받는 쪽이 당신이라는 뜻이니, 고마움을 표현하지 않으면 상대만 소진됩니다.';

/// 내가 상대를 생하는 관계 — 주는 쪽이 나다.
String iFeedThemText(Ohaeng me, Ohaeng them) => L.ja
    ? iFeedThemTextJa(me, them)
    : '당신의 ${me.label}(${me.hanja})${josa(me.label, '이', '가')} '
    '상대의 ${them.label}(${them.hanja})${josa(them.label, '을', '를')} '
    '북돋아 주는 관계입니다. 상대는 당신 앞에서 편안해지고 잘 자랍니다. 다만 '
    '기운을 내주는 쪽이 당신이라, 스스로를 돌보는 시간을 따로 챙겨야 합니다.';

/// 내가 상대를 극하는 관계.
String iPressThemText(Ohaeng me, Ohaeng them) => L.ja
    ? iPressThemTextJa(me, them)
    : '당신의 ${me.label}(${me.hanja})${josa(me.label, '이', '가')} '
    '상대의 ${them.label}(${them.hanja})${josa(them.label, '을', '를')} '
    '누르는 관계입니다. 당신이 무심코 한 말이 상대에게는 판정처럼 들리기 쉽습니다. '
    '조언보다 질문을 택하면 이 관계의 어려움은 대부분 사라집니다.';

/// 상대가 나를 극하는 관계.
String theyPressMeText(Ohaeng them, Ohaeng me) => L.ja
    ? theyPressMeTextJa(them, me)
    : '상대의 ${them.label}(${them.hanja})${josa(them.label, '이', '가')} '
    '당신의 ${me.label}(${me.hanja})${josa(me.label, '을', '를')} '
    '누르는 관계입니다. 당신은 이 사람 앞에서 조금 작아지거나 방어적이 되기 '
    '쉽습니다. 상대가 당신을 낮추려는 것이 아니라 기운의 방향이 그런 것이니, '
    '할 말을 삼키지 않는 연습이 이 관계를 살립니다.';

const _complementTailTextKo = '한쪽에 없는 기운을 다른 쪽이 채워주는 자리는 '
    '명리에서 좋은 궁합의 근거로 봅니다. 서로 잘 못하는 일을 나누면 편해집니다.';

const _noComplementTextKo = '두 사람의 오행 분포는 서로의 빈 자리를 채워주는 쪽은 '
    '아닙니다. 비슷한 것을 잘하고 비슷한 것을 어려워한다는 뜻이라, 부족한 부분은 '
    '둘이서만 해결하려 하지 말고 밖에서 도움을 구하는 편이 낫습니다.';

// ── 공감 장면 ─────────────────────────────────────────────────────────────
//
// 해설이 "왜 그런지"라면 장면은 "그래서 우리한테 어떤 일이 생기는지"다.
// 읽는 사람이 "우리 얘기다" 하도록 구체적인 순간을 쓰되, 연인·친구·가족
// 누구에게나 읽히게 쓴다. 관계를 가르는 말은 [ohaengRoleLines]에만 둔다.
// 해설과 같은 원칙으로 고르지 않는다 — 관계 값마다 고정이다.

/// 이 조합이 부딪히는 장면 둘. 일간 오행의 방향마다.
const _ohaengClashScenesKo = <OhaengFlow, List<CompatScene>>{
  OhaengFlow.same: [
    CompatScene(
      emoji: '😮‍💨',
      scene: '둘 다 지친 금요일 저녁, 서로 "뭐 먹을래?"만 묻다가 한 시간이 지나요.',
      tip: '지친 날 정할 사람을 미리 정해 두세요. 이번 주는 나, 다음 주는 상대처럼요.',
    ),
    CompatScene(
      emoji: '🔁',
      scene: '같은 일로 서운한데, 둘 다 상대가 먼저 말 꺼내기를 기다리다 하루가 가요.',
      tip: '닮은 사이일수록 먼저 말한 쪽이 지는 게 아니에요. "나도 그랬어"로 시작해 보세요.',
    ),
  ],
  OhaengFlow.theyFeedMe: [
    CompatScene(
      emoji: '🎁',
      scene: '상대가 챙겨 주는 게 익숙해져서, 기념일이나 생일을 나만 깜빡하는 일이 생겨요.',
      tip: '받은 걸 하나씩 메모해 두세요. 돌려줄 때가 저절로 보여요.',
    ),
    CompatScene(
      emoji: '🔋',
      scene: '상대가 "요즘 좀 지쳐"라고 했는데, 늘 괜찮던 사람이라 가볍게 넘기게 돼요.',
      tip: '그 말이 나오면 해결책보다 "오늘은 내가 할게"를 먼저 건네세요.',
    ),
  ],
  OhaengFlow.iFeedThem: [
    CompatScene(
      emoji: '📱',
      scene: '상대 고민을 들어 주다 새벽 두 시가 됐는데, 정작 내 이야기는 꺼내지도 못했어요.',
      tip: '"오늘은 나도 할 얘기 있어"라고 먼저 말해 두세요. 상대도 기꺼이 들어 줘요.',
    ),
    CompatScene(
      emoji: '🧾',
      scene: '장소 고르기, 예약, 정산까지 늘 내가 하다 보니 어느 날 서운함이 한꺼번에 몰려와요.',
      tip: '쌓이기 전에 하나만 맡겨 보세요. 상대는 몰라서 안 했을 뿐인 경우가 많아요.',
    ),
  ],
  OhaengFlow.iPressThem: [
    CompatScene(
      emoji: '🗣️',
      scene: '도와주려고 "그건 이렇게 하는 게 맞아"라고 했는데, 상대는 혼난 기분이 들어요.',
      tip: '조언하기 전에 "내 생각 말해도 돼?"라고 한 번만 물어보세요.',
    ),
    CompatScene(
      emoji: '⏱️',
      scene: '약속에 10분 늦은 상대에게 한마디 했을 뿐인데, 상대는 그날 내내 가라앉아 있어요.',
      tip: '지적은 짧게 하고 바로 다른 이야기로 넘어가세요. 길게 끌수록 무겁게 남아요.',
    ),
  ],
  OhaengFlow.theyPressMe: [
    CompatScene(
      emoji: '🤐',
      scene: '상대 의견이 워낙 분명해서, 하고 싶던 말을 "응, 그러자"로 삼키게 돼요.',
      tip: '그 자리가 어렵다면 나중에 메시지로라도 "사실 나는 이랬어"를 남기세요.',
    ),
    CompatScene(
      emoji: '😶',
      scene: '상대는 별 뜻 없이 한 말인데, 집에 와서도 그 말을 몇 번이고 곱씹게 돼요.',
      tip: '곱씹히는 말은 다음 날 웃으며 물어보세요. 대개 그런 뜻이 아니었다는 답이 와요.',
    ),
  ],
};

/// 이 조합이 잘 맞는 장면. 일간 오행의 방향마다.
const _ohaengGoodSceneKo = <OhaengFlow, CompatScene>{
  OhaengFlow.same: CompatScene(
    emoji: '🎧',
    scene: '말하지 않아도 지금 쉬고 싶은지, 수다 떨고 싶은지 서로 알아채요.',
    tip: '그 감각을 믿되, 가끔은 "고마워"로 확인해 주세요.',
  ),
  OhaengFlow.theyFeedMe: CompatScene(
    emoji: '💡',
    scene: '막힌 고민을 상대에게 털어놓다 보면 말하는 도중에 답이 보여요.',
    tip: '고민이 풀렸다면 "덕분에 정리됐어"라고 꼭 말해 주세요.',
  ),
  OhaengFlow.iFeedThem: CompatScene(
    emoji: '🌱',
    scene: '무심코 건넨 칭찬 한마디에 상대가 며칠 동안 힘을 내요.',
    tip: '좋은 말은 아끼지 마세요. 이 사이에서는 효과가 두 배예요.',
  ),
  OhaengFlow.iPressThem: CompatScene(
    emoji: '🧭',
    scene: '상대가 갈팡질팡할 때 내가 방향을 잡아 주면 일이 금방 정리돼요.',
    tip: '결정은 상대에게 두고, 나는 선택지만 좁혀 주세요.',
  ),
  OhaengFlow.theyPressMe: CompatScene(
    emoji: '🏃',
    scene: '혼자서는 미루던 일도 상대가 "같이 하자"고 하면 이상하게 끝까지 하게 돼요.',
    tip: '운동이나 공부처럼 꾸준함이 필요한 일을 함께 해 보세요.',
  ),
};

/// 띠 관계가 부딪히는 장면.
const _zhiClashSceneKo = <ZhiBond, CompatScene>{
  ZhiBond.samhap: CompatScene(
    emoji: '🏁',
    scene: '목표가 같을 땐 최고의 팀인데, 목표가 갈리는 순간 둘 다 물러서지 않아요.',
    tip: '의견이 갈리면 "우리가 원래 하려던 게 뭐였지?"부터 다시 꺼내 보세요.',
  ),
  ZhiBond.yukhap: CompatScene(
    emoji: '🌧️',
    scene: '크게 다투고 "이번엔 진짜 끝"이라 생각했는데, 며칠 뒤 아무렇지 않게 연락하고 있어요.',
    tip: '어차피 다시 이어질 사이예요. 다툴 때도 돌아올 다리는 태우지 마세요.',
  ),
  ZhiBond.chung: CompatScene(
    emoji: '✈️',
    scene: '여행 계획을 짤 때 한 사람은 시간표까지 엑셀로 짜고, 한 사람은 "가서 정하자"고 해요.',
    tip: '일정은 한 사람이, 맛집은 다른 사람이 정하는 식으로 몫을 나누세요.',
  ),
  ZhiBond.wonjin: CompatScene(
    emoji: '🧦',
    scene: '답장이 늦는 버릇, 물건을 제자리에 안 두는 습관 같은 사소한 게 유난히 거슬려요.',
    tip: '사소한 건 그날 가볍게 말하세요. 쌓였다 터지면 사소하지 않게 돼요.',
  ),
  ZhiBond.none: CompatScene(
    emoji: '📵',
    scene: '서로 바쁠 때 연락이 뜸해져도, 둘 다 "바쁘겠지" 하며 먼저 연락하지 않아요.',
    tip: '생각났을 때 사진 한 장이라도 가볍게 보내 보세요.',
  ),
};

/// 띠 관계가 잘 맞는 장면.
const _zhiGoodSceneKo = <ZhiBond, CompatScene>{
  ZhiBond.samhap: CompatScene(
    emoji: '🚀',
    scene: '같이 여행이나 일을 계획하면, 말하지 않아도 각자 맡을 몫이 정해져요.',
    tip: '미뤄 둔 계획이 있다면 이 사람과 함께 시작해 보세요.',
  ),
  ZhiBond.yukhap: CompatScene(
    emoji: '🤝',
    scene: '한쪽이 흔들릴 때 다른 쪽이 말없이 옆에 있어 주는 것만으로 충분해요.',
    tip: '힘든 날엔 이유를 설명하지 않아도 돼요. "옆에 있어 줘"면 충분해요.',
  ),
  ZhiBond.chung: CompatScene(
    emoji: '⚡',
    scene: '똑같은 일상에 지쳤을 때, 이 사람이 던진 엉뚱한 제안이 숨통을 틔워 줘요.',
    tip: '새로운 걸 해 보고 싶을 때 이 사람에게 먼저 물어보세요.',
  ),
  ZhiBond.wonjin: CompatScene(
    emoji: '🔍',
    scene: '머리를 자른 것도, 기분이 안 좋은 것도 서로 누구보다 빨리 알아채요.',
    tip: '알아챈 건 지적 말고 관심으로 꺼내 보세요.',
  ),
  ZhiBond.none: CompatScene(
    emoji: '🍵',
    scene: '특별한 일이 없어도 만나면 편하고, 헤어질 때도 부담이 없어요.',
    tip: '편한 사이일수록 함께 쌓은 일을 가끔 꺼내 이야기해 보세요.',
  ),
};

/// 같은 궁합도 관계에 따라 다르게 드러난다. 일간 오행의 방향마다 세 갈래.
const _ohaengRoleLinesKo = <OhaengFlow, List<CompatRoleLine>>{
  OhaengFlow.same: [
    (
      role: '연인이라면',
      text: '취향이 비슷해 데이트 고민은 적어요. 대신 같이 늘어지기 쉬우니 한 달에 한 번은 새로운 곳을 골라 보세요.',
    ),
    (
      role: '친구라면',
      text: '몇 달 만에 만나도 어제 본 것처럼 편해요. 고민이 같을 땐 둘이서만 맴돌지 말고 다른 친구 의견도 들어 보세요.',
    ),
    (
      role: '가족·동료라면',
      text: '일하는 방식이 닮아 손발이 잘 맞아요. 둘 다 놓치는 부분도 같으니 마무리 전에 다른 사람에게 한 번 보여 주세요.',
    ),
  ],
  OhaengFlow.theyFeedMe: [
    (
      role: '연인이라면',
      text: '상대 곁에서 내가 더 밝아지는 사이예요. 받는 만큼 표현해야 상대도 지치지 않아요.',
    ),
    (
      role: '친구라면',
      text: '힘들 때 가장 먼저 떠오르는 친구예요. 좋은 소식도 먼저 알려 주면 관계가 한쪽으로 기울지 않아요.',
    ),
    (
      role: '가족·동료라면',
      text: '상대가 길을 터 주면 내가 성과를 내는 구조예요. 공을 나눌 때 상대 이름을 먼저 꺼내세요.',
    ),
  ],
  OhaengFlow.iFeedThem: [
    (
      role: '연인이라면',
      text: '내가 이끌고 상대가 따라오며 자라는 사이예요. 가끔은 데이트 계획을 통째로 상대에게 맡겨 보세요.',
    ),
    (
      role: '친구라면',
      text: '상대에게 나는 든든한 선배 같은 친구예요. 내가 힘들 때도 기대도 된다는 걸 알려 주세요.',
    ),
    (
      role: '가족·동료라면',
      text: '내가 가르치면 상대가 빨리 배우는 조합이에요. 혼자 다 떠안지 말고 일을 나눠 맡기세요.',
    ),
  ],
  OhaengFlow.iPressThem: [
    (
      role: '연인이라면',
      text: '내 확신이 상대에게 든든함도, 부담도 돼요. 메뉴 고르기 같은 작은 결정은 상대에게 넘겨 주세요.',
    ),
    (
      role: '친구라면',
      text: '솔직한 내 말을 상대는 오래 기억해요. 칭찬도 같은 무게로 해 주면 균형이 맞아요.',
    ),
    (
      role: '가족·동료라면',
      text: '내가 기준을 세우면 상대가 따라오는 구조예요. 피드백은 고칠 점 하나에 좋은 점 하나를 꼭 붙이세요.',
    ),
  ],
  OhaengFlow.theyPressMe: [
    (
      role: '연인이라면',
      text: '상대가 끌어 주고 내가 단단해지는 사이예요. 싫은 건 싫다고 말하는 게 오히려 관계를 지켜요.',
    ),
    (
      role: '친구라면',
      text: '쓴소리를 해 주는 귀한 친구예요. 그 말에 상처받았다면 그것도 솔직하게 말해 주세요.',
    ),
    (
      role: '가족·동료라면',
      text: '상대의 기준 덕에 실력이 느는 조합이에요. 내 방식이 있다면 근거를 들어 한 번은 주장해 보세요.',
    ),
  ],
};

// ── 지금 언어의 값 ─────────────────────────────────────────────────────────

Map<FortuneTier, List<String>> get compatHeadlines => L.pick(ko: _compatHeadlinesKo, ja: compatHeadlinesJa);
Map<FortuneTier, List<String>> get compatFreeLines => L.pick(ko: _compatFreeLinesKo, ja: compatFreeLinesJa);
List<String> get compatAdvicePool => L.pick(ko: _compatAdvicePoolKo, ja: compatAdvicePoolJa);
Map<OhaengBond, String> get ohaengBondLabel => L.pick(ko: _ohaengBondLabelKo, ja: ohaengBondLabelJa);
Map<ZhiBond, String> get zhiBondLabel => L.pick(ko: _zhiBondLabelKo, ja: zhiBondLabelJa);
Map<ZhiBond, String> get zhiBondText => L.pick(ko: _zhiBondTextKo, ja: zhiBondTextJa);
String get complementTailText => L.pick(ko: _complementTailTextKo, ja: complementTailTextJa);
String get noComplementText => L.pick(ko: _noComplementTextKo, ja: noComplementTextJa);
Map<OhaengFlow, List<CompatScene>> get ohaengClashScenes => L.pick(ko: _ohaengClashScenesKo, ja: ohaengClashScenesJa);
Map<OhaengFlow, CompatScene> get ohaengGoodScene => L.pick(ko: _ohaengGoodSceneKo, ja: ohaengGoodSceneJa);
Map<ZhiBond, CompatScene> get zhiClashScene => L.pick(ko: _zhiClashSceneKo, ja: zhiClashSceneJa);
Map<ZhiBond, CompatScene> get zhiGoodScene => L.pick(ko: _zhiGoodSceneKo, ja: zhiGoodSceneJa);
Map<OhaengFlow, List<CompatRoleLine>> get ohaengRoleLines => L.pick(ko: _ohaengRoleLinesKo, ja: ohaengRoleLinesJa);
