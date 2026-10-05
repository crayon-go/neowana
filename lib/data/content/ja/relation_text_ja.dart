/// 인연 지도 라벨·한 줄 일본어판. `relation_text.dart`와 열쇠·목록 길이·순서가 같다.
library;

import '../../relation_role.dart';

const sectorTitleJa = <RelationSector, String>{
  RelationSector.benefactor: 'わたしを助けるご縁',
  RelationSector.nurture: 'わたしが助けるご縁',
  RelationSector.peer: 'ともに歩むご縁',
  RelationSector.drive: 'わたしが導くご縁',
  RelationSector.challenge: 'わたしを育てるご縁',
};

const roleLabelJa = <RelationSector, Map<DayAspect, String>>{
  RelationSector.benefactor: {
    DayAspect.boosts: '力になってくれる貴人',
    DayAspect.matches: 'アドバイスをくれる人',
    DayAspect.presses: 'なぐさめてくれる人',
    DayAspect.drains: '黙って見守ってくれる人',
    DayAspect.defies: '福を運んでくれる人',
  },
  RelationSector.nurture: {
    DayAspect.boosts: 'わたしが力になれる人',
    DayAspect.matches: '今日気にかけたい人',
    DayAspect.presses: 'わたしのなぐさめが必要な人',
    DayAspect.drains: '背中を押すと伸びる人',
    DayAspect.defies: 'わたしの助言が届く人',
  },
  RelationSector.peer: {
    DayAspect.boosts: '元気をくれる人',
    DayAspect.matches: '一緒に走る仲間',
    DayAspect.presses: 'おしゃべりが薬になる友だち',
    DayAspect.drains: '気楽に頼れる友だち',
    DayAspect.defies: 'お互いに応援が必要な仲',
  },
  RelationSector.drive: {
    DayAspect.boosts: 'チャンスを一緒につくるご縁',
    DayAspect.matches: 'わたしが引っぱる関係',
    DayAspect.presses: '今日はわたしがリード',
    DayAspect.drains: '実りを分け合う人',
    DayAspect.defies: 'かけひきが必要な仲',
  },
  RelationSector.challenge: {
    DayAspect.boosts: 'わたしを鍛えてくれる人',
    DayAspect.matches: '刺激をくれる人',
    DayAspect.presses: '今日は一歩引いて',
    DayAspect.drains: '意外な学びをくれる人',
    DayAspect.defies: '緊張に注意',
  },
};

const cautionRoleLabelJa = <RelationSector, String>{
  RelationSector.benefactor: 'ありがたい人、今日は一歩うしろから',
  RelationSector.nurture: '助けるにしても今日はゆっくり',
  RelationSector.peer: '近い仲ほど言葉を選んで',
  RelationSector.drive: '引っぱるにしても今日はやわらかく',
  RelationSector.challenge: 'ぶつかりやすい日',
};

const roleLinePoolJa = <RelationSector, List<String>>{
  RelationSector.benefactor: [
    '行き詰まっていることがあれば、まずこの人に聞いてみてください。',
    '今日のこの人の言葉には、ヒントが隠れています。',
    '頼っていい日です。「ありがとう」を忘れずに。',
    'この人がくれるささやかな好意が、今日の福になります。',
    '連絡をためらっているなら、それが今日まずやることです。',
    'この人の前では「わからない」と言っても大丈夫です。',
    'してもらったことを覚えておくと、この関係は長続きします。',
    '言い出しにくいお願いも、切り出してみていい日です。',
  ],
  RelationSector.nurture: [
    '先に連絡してみてください。あなたのひとことが大きな力になります。',
    '今日はあなたがこの人の貴人です。',
    '小さな手助けが長く心に残る日です。',
    'あなたが差し出した手が、この関係を少し大きく育てます。',
    '教えようとせず、聞くだけでも十分です。',
    'この人には、あなたのほめ言葉がいちばん大きく響きます。',
    '「忙しい」と言う代わりに、少しだけでも時間をつくってみてください。',
    '今日かけたひとことが、この人の一日を変えます。',
  ],
  RelationSector.peer: [
    '一緒にごはんを食べるのにいい日です。',
    '並んで歩くだけで元気が出る関係です。',
    '冗談ひとつでお互いの疲れがほぐれます。',
    '今日の悩みは分け合えば半分になります。',
    '近況をひとこと送るだけで十分な関係です。',
    '今日はお互いに自慢し合ってもいい日です。',
    '競わなくていい相手なので、気楽にいられます。',
    '一緒にやろうと話していたことを、今日切り出してみてください。',
  ],
  RelationSector.drive: [
    '今日はあなたが方向を決めてもいいですよ。',
    '一緒に進めていることがあれば、今日一歩前に進めてみてください。',
    'あなたの行動力が、この関係の実りを早めます。',
    '提案はあなたから。返事は思ったより早く来るはずです。',
    '役割を分けると、スピードが倍になります。',
    'あなたが決断を先延ばしにすると、この人も一緒に止まってしまいます。',
    'まず全体像を見せると、よくついてきてくれます。',
    '今日決めたことは記録に残しておきましょう。',
  ],
  RelationSector.challenge: [
    '今日の緊張は、あなたを一段成長させる授業料です。',
    '正面からぶつかるより、ひと呼吸おいていきましょう。',
    'この人の気難しさから、学べることを探してみてください。',
    '引っかかる言葉も、今日は聞き流したほうが勝ちです。',
    'この人の言葉からは、事実だけを拾って聞いてください。',
    '説得しようとせず、そのままにしておくのもひとつの方法です。',
    '居心地の悪さが、そのまま損になるわけではありません。',
    '距離をおくことも、関係を守るひとつの方法です。',
  ],
};

const cautionLinePoolJa = <String>[
  '大事な話は明日に回すほうがいいですよ。',
  '今日は短く、そのぶんやさしく。',
  '誤解が生まれやすい日です。メッセージより声で伝えてください。',
  '負けまいとすると、今日は二人とも損をします。',
  'いま浮かんだその言葉は、言わないほうがいいでしょう。',
  '新しい約束を入れるより、今ある約束を守ってください。',
  '一歩引いたほうが、結局は有利になります。',
  '今日のさびしさは、数日たってから見直してみてください。',
];
