import '../../../core/seed.dart';
import '../../fortune.dart';

// 마스코트 한마디의 일본어판. 원문(`mascot_lines.dart`)과 열쇠·목록 길이·순서가
// 같아야 한다 — 시드로 n번째를 뽑으므로 n번째가 같은 뜻이어야 한다.

/// 홈 한마디에 넣는 분야 이름. 화면 문구 묶음이 비어 있어도 한글이 섞이지 않게
/// 용어집 이름을 여기에 둔다.
const mascotCategoryLabelJa = <CategoryKind, String>{
  CategoryKind.love: '恋愛運',
  CategoryKind.money: '金運',
  CategoryKind.work: '仕事・学業運',
  CategoryKind.health: '健康運',
};

const mascotOpenersJa = <FortuneTier, List<String>>{
  FortuneTier.great: [
    'わあ、今日は運気がとってもいいです！',
    '今日は大吉です！わたしまでうれしくなっちゃいます。',
    'キラキラの一日です！',
    'こんな日は、出し惜しみしないでくださいね！',
  ],
  FortuneTier.good: [
    '今日は、ひとつずつ進めるのによい日です。',
    'いい風が吹いています。',
    '小さな楽しみを、ひとつ見つけてみてください。',
    '足どりが軽くなる日です。',
  ],
  FortuneTier.fair: [
    '今日は静かな日です。',
    'ゆっくり進むのがちょうどいい日です。',
    'ふつうに見えても、小さなチャンスが隠れています。',
    '今日は欲張るより、コツコツがいちばんです。',
  ],
  FortuneTier.caution: [
    '今日はひと休みの日です。大丈夫ですよ！',
    'ちょっと曇り空の日ですが、わたしがそばにいますね。',
    '悪いことばかりの日なんて、ありません。',
    '急がなくても大丈夫です。ひとつずつ進めましょう。',
  ],
};

const mascotBestTipsJa = <CategoryKind, List<String>>{
  CategoryKind.love: [
    '後回しにしていた「元気？」のひと言、今日送ってみてください。',
    '今日会う人に、ほめ言葉をひとつ贈ってみてください。',
    '先に笑いかけると、会話がすらすら進みます。',
    '会いたかった人に、写真を一枚LINEしてみてください。',
  ],
  CategoryKind.money: [
    '後回しにしていた精算・返金を、今日済ませてみてください。',
    '家計簿を一度開くと、もれているお金が見えてきます。',
    '貯めたお金で何をしたいか、書いてみてください。',
    'クーポンやポイントを、一度チェックしてみてください。',
  ],
  CategoryKind.work: [
    'いちばん難しいことから手をつけると、するする進みます。',
    '打ち合わせで、先にひと言発言してみてください。',
    '午前中に集中すると、午後が楽になります。',
    '後回しにしていたメールを、今日一通送ってみてください。',
  ],
  CategoryKind.health: [
    'お昼ごはんのあと、10分だけ歩いてみてください。',
    'お水をもう一杯飲むだけで十分です。',
    '今日は早く寝ることが、いちばんの開運です。',
    '肩をぐっと開いて、のびをしてみてください。',
  ],
};

const mascotCautionTipsJa = <CategoryKind, List<String>>{
  CategoryKind.love: [
    'さみしかったことを伝えるのは、明日にしておきましょう。',
    '送る前に、一度だけ読み返してみましょう。',
    '相手の話を最後まで聞いて、自分の気持ちも伝えましょう。',
  ],
  CategoryKind.money: [
    '購入ボタンの前で、ひと呼吸！',
    '大きな出費は、明日もう一度考えましょう。',
    'カートの中身は、一日寝かせても遅くありません。',
  ],
  CategoryKind.work: [
    '締め切りは、もう一度確認しましょう。',
    '新しいことより、やりかけを仕上げるのがおすすめです。',
    '大事な決めごとは、午後に回してみましょう。',
  ],
  CategoryKind.health: [
    '無理な予定は、ひとつ減らしましょう。',
    'あたたかいお茶を一杯飲んで、ひと休みしましょう。',
    '階段ではゆっくり、足もとを見てくださいね。',
  ],
};

/// 홈 한마디 본문. [opener]·[tip]은 이미 뽑아 둔 일본어 문장이다.
String homeMascotLineJa(
  FortuneTier tier,
  CategoryFortune best,
  CategoryFortune worst,
  String opener,
  String tip,
) => switch (tier) {
  FortuneTier.great || FortuneTier.good =>
    best.score >= 65
        ? '$opener${mascotCategoryLabelJa[best.kind]}が${best.score}点でいちばん好調です。$tip'
        : '${opener}4つの中では、${mascotCategoryLabelJa[best.kind]}が${best.score}点で最も高めです。$tip',
  FortuneTier.fair =>
    '$openerまずは${mascotCategoryLabelJa[best.kind]}'
        '（${best.score}点）から整えてみてください。$tip',
  FortuneTier.caution =>
    worst.score >= 65
        ? '$openerそれでも、${mascotCategoryLabelJa[worst.kind]}は${worst.score}点と好調です。$tip'
        : '$opener${mascotCategoryLabelJa[worst.kind]}だけは、そっと扱いましょう。$tip',
};

const detailMomentsTipJa = '寝る前に、このうちどの瞬間が本当に来たか思い返してみてください。';
const detailMissionTipJa = '全部できなくても大丈夫です。ひとつチェックするだけで、今日の記録に残ります。';

/// 시간대 한마디. [when]은 '午前'처럼 시간대 이름만.
String detailTimelineTipJa(String when, {required bool good}) => good
    ? '後回しにしていたことがあれば、$whenに取り出してみてください。今日いちばん流れがいい時間です。'
    : '大事な用事があれば、$whenに移してみてください。今日の中では、その時間がいちばん穏やかです。';

const compatYeoniLinesJa = <FortuneTier, String>{
  FortuneTier.great: '相性がいい間柄ほど、「ありがとう」が埋もれがちです。今日一度は口に出してみてください。',
  FortuneTier.good: '話がよく弾むときは、次の約束まで決めておきましょう。いい流れが続きます。',
  FortuneTier.fair: '話がすれ違うときは、結論より「そうだったんだね」を先に伝えてみてください。',
  FortuneTier.caution: 'ぶつかったときは、返信をひと呼吸遅らせても大丈夫です。点数が関係を決めるわけではありません。',
};
