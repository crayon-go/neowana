/// 인연 지도 문구 — 일본어. 구조·열쇠는 `inyeon_story.dart`와 같다.
library;

import '../../relation_role.dart';
import '../../saju.dart';
import '../inyeon_story.dart';

const ganPersonaJa = <Gan, GanPersona>{
  Gan.gap: (title: 'まっすぐ伸びる大樹', tagline: '一度決めた道を最後まで歩く人'),
  Gan.eul: (title: 'どこでも咲くつるの花', tagline: 'しなやかに巻きついて、いつか花を咲かせる人'),
  Gan.byeong: (title: '真昼の日ざし', tagline: 'そばにいるとまわりが明るくなる人'),
  Gan.jeong: (title: '夜を守る灯り', tagline: '身近な人を長くあたたかく照らす人'),
  Gan.mu: (title: 'どっしりした大きな山', tagline: '言葉より重みで信頼を集める人'),
  Gan.gi: (title: 'なんでも育つ菜園', tagline: 'そばにいると人も仕事も育つ人'),
  Gan.gyeong: (title: 'かたい鉄', tagline: '正しいと思えば最後まで押し通す人'),
  Gan.sin: (title: '輝く宝石', tagline: '磨くほどに輝く繊細な人'),
  Gan.im: (title: '遠くへ流れる大河', tagline: '人も話も自然と集まってくる人'),
  Gan.gye: (title: '静かにしみこむ恵みの雨', tagline: 'さりげなく心をうるおしてくれる人'),
};

const ohaengSpeciesJa = <Ohaeng, String>{
  Ohaeng.wood: 'ふたば',
  Ohaeng.fire: 'ほのお',
  Ohaeng.earth: 'いわ',
  Ohaeng.metal: 'ほし',
  Ohaeng.water: 'しずく',
};

/// 지도 칩에 쓰는 짧은 이름. 일본어는 띄어쓰기가 없어 칩에서 줄이 갈리지 않는다.
const sectorShortJa = <RelationSector, String>{
  RelationSector.benefactor: '支えてくれる',
  RelationSector.nurture: '支えてあげる',
  RelationSector.peer: '並んで歩く',
  RelationSector.drive: '引っぱっていく',
  RelationSector.challenge: '鍛えてくれる',
};

const sectorMeaningIntroJa = 'ふたりの日干の五行が、おたがいを生かすのか（相生）、抑えるのか（相剋）で向きを分けます。'
    '人の良し悪しや上下を意味するものではありません。';

const sectorMeaningJa = <RelationSector, String>{
  RelationSector.benefactor: '相手の気が自分を生かす関係（相生）です。アドバイスやなぐさめのように、力をもらいやすい間柄です。',
  RelationSector.nurture: '自分の気が相手を生かす関係（相生）です。こちらが心を配り、世話を焼きやすい間柄です。',
  RelationSector.peer: 'ふたりが同じ気をもつ関係です。性格が似ていて気楽で、ペースがよく合います。',
  RelationSector.drive: '自分の気が相手を抑える関係（相剋）です。剋は悪い意味ではなく、方向を定めて物事を動かす力です。',
  RelationSector.challenge: '相手の気が自分を抑える関係（相剋）です。基準や緊張をもたらしますが、そのぶん自分をたくましくしてくれます。',
};

const scoreMeaningJa = '今日の相性は、ふたりの五行と生まれ年の干支の関係に、その日の干支を加えて計算した参考値です。'
    '日ごとに変わり、関係の価値を決めるものではありません。';

const _generateImageJa = <Ohaeng, String>{
  Ohaeng.wood: '薪が火種を生かすように', // 木生火
  Ohaeng.fire: '燃え残った灰が土を肥やすように', // 火生土
  Ohaeng.earth: '土の中で鉱石が育つように', // 土生金
  Ohaeng.metal: '岩のすき間から湧き水があふれるように', // 金生水
  Ohaeng.water: '雨水が根をうるおすように', // 水生木
};

const _controlImageJa = <Ohaeng, String>{
  Ohaeng.wood: '根が土をつかむように', // 木剋土
  Ohaeng.fire: '炎が鉄を鍛えるように', // 火剋金
  Ohaeng.earth: '堤が水の流れを導くように', // 土剋水
  Ohaeng.metal: 'のみが木を削って整えるように', // 金剋木
  Ohaeng.water: '水が炎をしずめるように', // 水剋火
};

/// 두 사람 오행 관계의 한자 표기. 예: '水生木', '同じ火の気'.
String bondCodeOfJa(RelationSector sector, Ohaeng mine, Ohaeng theirs) =>
    switch (sector) {
      RelationSector.benefactor => '${theirs.label}生${mine.label}',
      RelationSector.nurture => '${mine.label}生${theirs.label}',
      RelationSector.drive => '${mine.label}剋${theirs.label}',
      RelationSector.challenge => '${theirs.label}剋${mine.label}',
      RelationSector.peer => '同じ${mine.label}の気',
    };

String bondImageOfJa(RelationSector sector, Ohaeng mine, Ohaeng theirs) =>
    switch (sector) {
      RelationSector.benefactor =>
        '${_generateImageJa[theirs]} — この人のそばで、気がまた満ちてきます。',
      RelationSector.nurture =>
        '${_generateImageJa[mine]} — 自分が差し出す気持ちが、この人を育てます。',
      RelationSector.drive =>
        '${_controlImageJa[mine]} — 自分が方向を決めると、いっしょに結果を出せます。',
      RelationSector.challenge =>
        '${_controlImageJa[theirs]} — ぶつかるぶんだけ、自分がたくましくなります。',
      RelationSector.peer => '同じ質の気が並んで流れるように — 言わなくてもペースが合います。',
    };

const bondTipJa = <RelationSector, String>{
  RelationSector.benefactor: '受け取るばかりだと片方に傾きます。ときにはこちらから先に近況をたずねてみてください。',
  RelationSector.nurture: '与えるばかりだと自分も疲れてしまいます。助けが必要か、先に聞いてみるといいですよ。',
  RelationSector.peer: '似ているぶん、ぶつかるところも同じです。役割を分けると、もっと楽になります。',
  RelationSector.drive: '自分のペースを押しつけると、離れてしまうことがあります。相手のやり方にも耳を傾けてみてください。',
  RelationSector.challenge: 'ぴりぴりした日は、結論を先にのばしてもかまいません。まず理由を聞いてみてください。',
};

/// 지도 구성 한줄평. 고르는 규칙은 한국어 `mapSummaryOf`와 같다.
({String headline, String body}) mapSummaryOfJa(Map<RelationSector, int> counts) {
  final total = counts.values.fold(0, (a, b) => a + b);
  if (total == 0) {
    return (
      headline: 'まだ空っぽの地図です',
      body: 'ご縁を加えると、まわりの気がどちらへ流れているかが見えてきます。',
    );
  }
  final top = counts.values.reduce((a, b) => a > b ? a : b);
  final leaders = [
    for (final s in RelationSector.values)
      if ((counts[s] ?? 0) == top) s
  ];
  if (leaders.length > 1 && total >= 3) {
    return (
      headline: 'いろいろな向きのご縁がバランスよくあります',
      body: '受け取り、与え、並んで歩く関係がほどよくまざった、バランスのいい地図です。',
    );
  }
  return switch (leaders.first) {
    RelationSector.benefactor => (
        headline: '支えてくれるご縁が多いです',
        body: '力が流れこんでくる形の地図です。頼れる場所がたっぷりあるぶん、受け取った気持ちをときどき返すと長続きします。',
      ),
    RelationSector.nurture => (
        headline: '自分が支えるご縁が多いです',
        body: '力が外へ流れていく形の地図です。まわりから頼られるぶん、自分を満たしてくれる人もそばに置いてください。',
      ),
    RelationSector.peer => (
        headline: '似た者同士のご縁が多いです',
        body: '並んで歩く形の地図です。気楽で心強いかわりに、新しい刺激は少ないかもしれません。',
      ),
    RelationSector.drive => (
        headline: '自分が引っぱるご縁が多いです',
        body: '自分が方向を決める形の地図です。いっしょに結果を出しやすいですが、ときには相手のペースに合わせてみてください。',
      ),
    RelationSector.challenge => (
        headline: '自分を鍛えてくれるご縁が多いです',
        body: '緊張が入ってくる形の地図です。ぶつかるぶんたくましくなるので、疲れたときは支えてくれるご縁に寄りかかってください。',
      ),
  };
}

String elementNoteOfJa(String name, OhaengBalance balance) {
  final missing = balance.missing;
  if (missing.isEmpty) {
    return '$nameさんの命式には五つの気がすべてそろっています。どんなご縁が来ても、合わせていける場所があります。';
  }
  final labels = missing.map((e) => e.label).join('・');
  final friends = missing.map((e) => ohaengSpeciesJa[e]).join('・');
  return '$nameさんの命式には$labelsの気が欠けています。$friendsの友だちが来てくれると、空いたところを埋めてくれます。';
}
