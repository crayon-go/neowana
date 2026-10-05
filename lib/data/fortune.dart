import '../core/lang.dart';
import 'content/detail_text.dart';
import 'content/lucky_pool.dart';

export 'content/detail_text.dart' show PersonHint, WordTip;

/// 하루치 운세 결과. 저장하지 않고 매번 시드에서 재생성한다.
class DailyFortune {
  const DailyFortune({
    required this.date,
    required this.total,
    required this.headline,
    required this.summary,
    required this.categories,
    required this.lucky,
    required this.detail,
  });

  final DateTime date;

  /// 총운 점수 0~100
  final int total;

  /// 한 줄 헤드라인 (홈 상단 대문)
  final String headline;

  /// 총운 본문
  final String summary;

  final List<CategoryFortune> categories;
  final LuckySet lucky;

  /// 리워드 광고 시청 후 열리는 상세 콘텐츠
  final DetailFortune detail;
}

class CategoryFortune {
  const CategoryFortune({
    required this.kind,
    required this.score,
    required this.text,
  });

  final CategoryKind kind;
  final int score;
  final String text;
}

enum CategoryKind {
  love('애정운', '💗'),
  money('금전운', '💰'),
  work('직장·학업운', '📈'),
  health('건강운', '🌿');

  const CategoryKind(this.koLabel, this.emoji);

  /// 한국어 원문 이름.
  final String koLabel;
  final String emoji;

  /// 화면에 보이는 이름(지금 언어).
  String get label => switch (this) {
    CategoryKind.love => tr('애정운'),
    CategoryKind.money => tr('금전운'),
    CategoryKind.work => tr('직장·학업운'),
    CategoryKind.health => tr('건강운'),
  };
}

class LuckySet {
  const LuckySet({
    required this.color,
    required this.number,
    required this.direction,
    required this.item,
    required this.food,
  });

  final LuckyColor color;
  final int number;
  final String direction;
  final String item;
  final String food;
}

/// 리워드 광고로 잠금 해제되는 부분.
///
/// 무료 영역과 잠금 영역의 경계 설정이 이 앱 수익의 전부다.
/// 무료 영역이 너무 빈약하면 첫 실행에서 이탈하고,
/// 너무 풍부하면 아무도 광고를 보지 않는다.
class DetailFortune {
  const DetailFortune({
    required this.deepDive,
    required this.timeline,
    required this.advice,
    required this.caution,
    required this.moments,
    required this.cases,
    required this.helper,
    required this.distant,
    required this.say,
    required this.hold,
    required this.missions,
  });

  /// 총운 심층 해설. 가장 높은·낮은 분야의 점수와 "이를테면" 장면.
  final String deepDive;

  /// 시간대별 흐름
  final List<TimeSlotFortune> timeline;

  /// 오늘의 조언 한 문장
  final String advice;

  /// 오늘 피해야 할 것
  final String caution;

  /// 오늘 이런 순간이 오면 — 장면과 오늘의 대처.
  final List<MomentGuide> moments;

  /// 분야별 경우의 수. [DailyFortune.categories]와 같은 순서.
  final List<CategoryCases> cases;

  /// 오늘 도움이 되는 사람 / 거리를 둘 사람
  final PersonHint helper;
  final PersonHint distant;

  /// 오늘 하면 좋은 말 / 아낄 말
  final WordTip say;
  final WordTip hold;

  /// 오늘의 작은 미션 3개. 순서가 기록의 번호가 된다.
  final List<String> missions;
}

class TimeSlotFortune {
  const TimeSlotFortune({
    required this.slot,
    required this.text,
    required this.score,
    required this.action,
  });
  final String slot;
  final String text;
  final int score;

  /// 이 시간에 해 볼 일
  final String action;
}

class MomentGuide {
  const MomentGuide({
    required this.emoji,
    required this.moment,
    required this.guide,
  });
  final String emoji;
  final String moment;
  final String guide;
}

/// 한 분야를 처지에 따라 두 갈래로 나눈 풀이.
class CategoryCases {
  const CategoryCases({
    required this.kind,
    required this.score,
    required this.branches,
  });
  final CategoryKind kind;
  final int score;
  final List<({String label, String text})> branches;
}
