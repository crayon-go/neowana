/// 관계 해석 제목·조언 일본어판. `relation_reading.dart`의 섹터마다 하나씩.
library;

import '../../relation_role.dart';

const readingTitleJa = <RelationSector, String>{
  RelationSector.benefactor: '意見を聞くことから始める',
  RelationSector.nurture: '必要な手助けを先に聞く',
  RelationSector.peer: 'お互いの期待をすり合わせる',
  RelationSector.drive: 'まず意見を聞いてから決める',
  RelationSector.challenge: '違う視点をゆっくり聞く',
};

const readingAdviceJa = <RelationSector, String>{
  RelationSector.benefactor:
      'ひとりで決めにくいことがあれば、意見を聞いてみてください。助けてもらったことに感謝を伝えるのもいいですよ。',
  RelationSector.nurture: 'すぐに解決策を渡すより、どんな手助けが必要かを先に聞いてみてください。',
  RelationSector.peer: '考えが同じに見えても、望むやり方は違うかもしれません。お互いに期待していることを一つずつ話してみてください。',
  RelationSector.drive: '自分の意見を決める前に、相手の考えを先に聞いてみてください。小さな決定から一緒にしてみるのもいいですよ。',
  RelationSector.challenge: '意見が違うときは、結論を急がなくても大丈夫です。相手が大切にしている理由を聞いてみてください。',
};
