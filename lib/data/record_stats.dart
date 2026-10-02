import 'day_record.dart';

/// 기록 목록에서 뽑아낸 요약값. 순수 계산만 한다(I/O 없음).
class RecordStats {
  const RecordStats({
    required this.recordedDays,
    required this.ratedDays,
    required this.diaryDays,
    required this.hitRate,
    required this.averageTotal,
  });

  /// 적중률을 보여주기 시작하는 최소 표본.
  ///
  /// 한 번 답하고 "적중률 100%"가 뜨면 앱이 우스워진다.
  static const minRatedDays = 3;

  /// 무언가라도 기록한 날 수 (적중 답, 일기, 작은 미션)
  final int recordedDays;

  /// 적중 여부를 답한 날 수
  final int ratedDays;

  /// 일기를 쓴 날 수
  final int diaryDays;

  /// 0.0~1.0. 표본이 [minRatedDays] 미만이면 null.
  final double? hitRate;

  /// 기록된 총운 점수의 평균. 점수 스냅샷이 하나도 없으면 null.
  final double? averageTotal;

  int? get hitPercent => hitRate == null ? null : (hitRate! * 100).round();

  factory RecordStats.of(Iterable<DayRecord> records) {
    var recorded = 0;
    var rated = 0;
    var diaries = 0;
    var hitSum = 0.0;
    var totalSum = 0;
    var totalCount = 0;

    for (final r in records) {
      if (r.isEmpty) continue;
      recorded++;
      if (r.hit != null) {
        rated++;
        hitSum += r.hit!.weight;
      }
      if (r.diary != null && r.diary!.isNotEmpty) diaries++;
      if (r.total != null) {
        totalSum += r.total!;
        totalCount++;
      }
    }

    return RecordStats(
      recordedDays: recorded,
      ratedDays: rated,
      diaryDays: diaries,
      hitRate: rated < minRatedDays ? null : hitSum / rated,
      averageTotal: totalCount == 0 ? null : totalSum / totalCount,
    );
  }
}
