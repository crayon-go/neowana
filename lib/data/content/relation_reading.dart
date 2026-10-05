import '../../core/lang.dart';
import '../relation_role.dart';
import 'ja/relation_reading_ja.dart';

/// Conversation prompts based on the fixed element relationship, not predictions.
extension RelationReading on RelationSector {
  String get readingTitle => L.ja ? readingTitleJa[this]! : _readingTitleKo;

  String get readingAdvice => L.ja ? readingAdviceJa[this]! : _readingAdviceKo;

  String get _readingTitleKo => switch (this) {
    RelationSector.benefactor => '의견을 구하며 시작하기',
    RelationSector.nurture => '필요한 도움을 먼저 묻기',
    RelationSector.peer => '서로의 기대를 맞춰보기',
    RelationSector.drive => '의견부터 듣고 결정하기',
    RelationSector.challenge => '다른 관점을 천천히 듣기',
  };

  String get _readingAdviceKo => switch (this) {
    RelationSector.benefactor =>
      '혼자 결정하기 어려운 일이 있다면 의견을 물어보세요. 도움받은 부분에 고마움을 전해도 좋아요.',
    RelationSector.nurture => '바로 해결책을 건네기보다 어떤 도움이 필요한지 먼저 물어보세요.',
    RelationSector.peer =>
      '생각이 같아 보여도 원하는 방식은 다를 수 있어요. 서로 기대하는 것을 한 가지씩 이야기해 보세요.',
    RelationSector.drive =>
      '내 의견을 정하기 전에 상대의 생각을 먼저 들어보세요. 작은 결정부터 함께해 보아도 좋아요.',
    RelationSector.challenge =>
      '의견이 다를 때는 결론을 서두르지 않아도 괜찮아요. 상대가 중요하게 생각하는 이유를 물어보세요.',
  };
}
