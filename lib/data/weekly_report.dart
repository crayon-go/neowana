/// 주간 인연 리포트.
///
/// 새 점수를 만들지 않는다. 인연 화면과 같은 [dailyRelationOf]를 월~일 7일에
/// 돌려 모은다.
///
/// 궁합 점수는 사람 사이 차이(평균 30점)가 일진에 따른 하루 변동보다 훨씬
/// 커서, '가장 잘 맞는 사람'으로 고르면 매주·매일 같은 사람이 나온다. 그래서
/// 앞에 세우는 사람은 **그 주 일진이 상대 일간을 생(生)해 주는 날**로 고른다.
/// 일진 오행은 이틀마다 바뀌고 10일에 한 바퀴라 주마다 달라진다
/// (인연 2~8명 40세트 x 12주 측정: 앞에 서는 사람이 71%의 주에서 바뀐다).
library;

import '../core/daily_notice.dart';
import '../core/day_key.dart';
import '../core/lang.dart';
import 'fortune_engine.dart';
import 'profile.dart';
import 'relation_role.dart';
import 'saju.dart';
import 'saju_card.dart';

List<String> get weekdayNames => [
  tr('월'),
  tr('화'),
  tr('수'),
  tr('목'),
  tr('금'),
  tr('토'),
  tr('일'),
];

/// [date]가 든 주의 월요일.
DateTime weekStartOf(DateTime date) =>
    DateTime(date.year, date.month, date.day - (date.weekday - 1));

/// 그날의 일진(日辰).
Pillar dayPillarOf(DateTime date) =>
    SajuChart.compute(birth: dayStart(date), birthHour: 12).day;

/// 예: '10월 5일 ~ 11일', 달이 바뀌면 '9월 28일 ~ 10월 4일'
String weekRangeLabel(DateTime start) {
  final end = DateTime(start.year, start.month, start.day + 6);
  final from = {'month': start.month, 'day': start.day};
  return end.month == start.month
      ? tr('{month}월 {day}일 ~ {endDay}일', {...from, 'endDay': end.day})
      : tr('{month}월 {day}일 ~ {endMonth}월 {endDay}일', {
          ...from,
          'endMonth': end.month,
          'endDay': end.day,
        });
}

class WeeklyPerson {
  const WeeklyPerson({
    required this.person,
    required this.days,
    required this.average,
    required this.lastAverage,
  });

  final NoticePerson person;

  /// 월~일 하루치 관계.
  final List<DailyRelation> days;

  /// 이번 주 궁합 평균(반올림).
  final int average;

  /// 지난주 궁합 평균.
  final int lastAverage;

  /// 이름을 안 정한 회원이 실제로 있다 — 인연 화면과 같은 말로 채운다.
  String get name =>
      person.name.trim().isEmpty ? tr('이름 미설정') : person.name.trim();

  /// 문장에 넣는 호칭. 예: '지수님', 이름이 없으면 '이름 미설정 인연'.
  String get called =>
      person.name.trim().isEmpty
          ? tr('이름 미설정 인연')
          : tr('{name}님', {'name': person.name.trim()});

  /// 지난주보다 오른 점수.
  int get delta => average - lastAverage;

  /// 그날 일진이 상대 일간을 생해 주는 요일(0=월).
  List<int> get boostDays => [
    for (final (i, d) in days.indexed)
      if (d.aspect == DayAspect.boosts) i,
  ];

  /// 점수가 가장 높은 요일(0=월). 동점이면 이른 요일.
  int get bestDay {
    var best = 0;
    for (var i = 1; i < days.length; i++) {
      if (days[i].score > days[best].score) best = i;
    }
    return best;
  }
}

/// 그날 [WeeklyDay.pick]을 고른 까닭.
enum DayPickReason {
  /// 그날 일진이 상대 일간을 생해 준다.
  boosts,

  /// 그날 일진이 상대 일간과 같은 오행이다.
  matches,

  /// 둘 다 없어 궁합 점수로 골랐다.
  score,
}

class WeeklyDay {
  const WeeklyDay({
    required this.date,
    required this.pillar,
    required this.myScore,
    required this.pick,
    required this.reason,
  });

  final DateTime date;
  final Pillar pillar;

  /// 그날 내 오늘의 운세 총운. 홈 화면과 같은 값.
  final int myScore;

  /// 그날 챙기면 좋은 인연. 인연이 없으면 null.
  final WeeklyPerson? pick;
  final DayPickReason reason;

  int get index => date.weekday - 1;
  String get weekday => weekdayNames[index];

  int get pickScore => pick!.days[index].score;
}

class WeeklyReport {
  const WeeklyReport({
    required this.start,
    required this.days,
    required this.people,
  });

  /// 그 주 월요일.
  final DateTime start;
  final List<WeeklyDay> days;

  /// 이번 주 평균이 높은 순. 동점이면 pairKey 순.
  final List<WeeklyPerson> people;

  WeeklyPerson? get top => people.isEmpty ? null : people.first;

  /// 이번 주 기운이 오르는 인연 — 북돋는 날이 가장 많은 사람. 아무에게도 그런
  /// 날이 없으면 null.
  ///
  /// 일진 오행이 이틀씩 머물러 대개 여러 명이 이틀로 같다. 평균으로 가르면
  /// 1위가 거의 매주 서므로, 그 주에 먼저 기운이 오르는 사람을 세운다. 주마다
  /// 일진이 7칸씩 밀려 월요일에 오르는 오행이 바뀌니 앞에 서는 사람도 돈다.
  /// 그래도 같으면(같은 오행) 평균이 높은 사람.
  WeeklyPerson? get star {
    WeeklyPerson? pick;
    for (final p in people) {
      final days = p.boostDays;
      if (days.isEmpty) continue;
      if (pick == null ||
          days.length > pick.boostDays.length ||
          (days.length == pick.boostDays.length &&
              days.first < pick.boostDays.first)) {
        pick = p;
      }
    }
    return pick;
  }

  /// 지난주보다 가장 많이 오른 인연(1위 제외). 2점 넘게 올라야 짚는다.
  WeeklyPerson? get rising {
    WeeklyPerson? pick;
    for (final p in people.skip(1)) {
      if (p.delta >= risingMinDelta && (pick == null || p.delta > pick.delta)) {
        pick = p;
      }
    }
    return pick;
  }

  /// 내 총운이 가장 높은 날. 동점이면 이른 날.
  WeeklyDay get myBestDay =>
      days.reduce((a, b) => b.myScore > a.myScore ? b : a);

  String get rangeLabel => weekRangeLabel(start);
}

const risingMinDelta = 2;

int _averageOf(List<DailyRelation> days) =>
    (days.fold<int>(0, (s, d) => s + d.score) / days.length).round();

List<DailyRelation> _weekOf(SajuCard me, NoticePerson p, DateTime start) => [
  for (var i = 0; i < 7; i++)
    dailyRelationOf(
      me: me,
      other: p.card,
      pairKey: p.pairKey,
      date: DateTime(start.year, start.month, start.day + i),
    ),
];

/// [date]가 든 주(월~일)의 리포트. 같은 입력이면 항상 같다.
WeeklyReport weeklyReportOf({
  required Profile me,
  required List<NoticePerson> people,
  required DateTime date,
}) {
  final start = weekStartOf(date);
  final lastStart = DateTime(start.year, start.month, start.day - 7);
  final mine = SajuCard.of(me);
  final ranked =
      [
        for (final p in people)
          () {
            final days = _weekOf(mine, p, start);
            return WeeklyPerson(
              person: p,
              days: days,
              average: _averageOf(days),
              lastAverage: _averageOf(_weekOf(mine, p, lastStart)),
            );
          }(),
      ]..sort((a, b) {
        final byScore = b.average.compareTo(a.average);
        return byScore != 0
            ? byScore
            : a.person.pairKey.compareTo(b.person.pairKey);
      });

  const engine = FortuneEngine();
  final days = [
    for (var i = 0; i < 7; i++)
      () {
        final day = DateTime(start.year, start.month, start.day + i);
        // ranked가 평균 순이라 같은 조건이면 평균이 높은 사람이 먼저 잡힌다.
        WeeklyPerson? best(DayAspect? aspect) {
          WeeklyPerson? pick;
          for (final p in ranked) {
            if (aspect != null && p.days[i].aspect != aspect) continue;
            if (pick == null || p.days[i].score > pick.days[i].score) pick = p;
          }
          return pick;
        }

        final boosted = best(DayAspect.boosts);
        final matched = boosted == null ? best(DayAspect.matches) : null;
        return WeeklyDay(
          date: day,
          pillar: dayPillarOf(day),
          myScore: engine.generate(me, day).total,
          pick: boosted ?? matched ?? best(null),
          reason: boosted != null
              ? DayPickReason.boosts
              : matched != null
              ? DayPickReason.matches
              : DayPickReason.score,
        );
      }(),
  ];
  return WeeklyReport(start: start, days: days, people: ranked);
}
