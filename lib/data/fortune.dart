import 'content/lucky_pool.dart';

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

  const CategoryKind(this.label, this.emoji);
  final String label;
  final String emoji;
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
  });

  /// 총운 심층 해설 (3~4문장)
  final String deepDive;

  /// 시간대별 흐름
  final List<TimeSlotFortune> timeline;

  /// 오늘의 조언 한 문장
  final String advice;

  /// 오늘 피해야 할 것
  final String caution;
}

class TimeSlotFortune {
  const TimeSlotFortune({required this.slot, required this.text, required this.score});
  final String slot;
  final String text;
  final int score;
}
