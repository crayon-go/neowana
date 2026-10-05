import '../data/fortune_engine.dart';
import '../data/profile.dart';
import '../data/relation_role.dart';
import '../data/saju_card.dart';
import '../data/weekly_report.dart';
import 'lang.dart';

/// 알림 문구에 쓸 인연 한 명. [pairKey]는 인연 화면과 같은 값을 써야 문구가 일치한다.
class NoticePerson {
  const NoticePerson({
    required this.name,
    required this.card,
    required this.pairKey,
  });

  final String name;
  final SajuCard card;
  final String pairKey;
}

typedef NoticeCopy = ({String title, String body});

NoticeCopy get genericNotice =>
    (title: tr('오늘의 운세를 확인해보세요'), body: tr('총운·애정운·금전운을 확인해보세요'));

/// 인연 문구에 올릴 최소 궁합 점수. 낮은 점수를 알림으로 보내면 열어볼 이유가 없다.
const noticeMinScore = 70;

int _epochDay(DateTime d) =>
    DateTime.utc(d.year, d.month, d.day).millisecondsSinceEpoch ~/
    Duration.millisecondsPerDay;

/// [date] 하루치 알림 문구. 같은 입력이면 항상 같은 문구가 나온다.
///
/// 한 쌍의 궁합 점수는 날마다 거의 안 변해서 최고점만 고르면 매일 같은 사람이 뜬다.
/// 그래서 인연 문구는 격일로, 기준을 넘는 사람을 돌아가며 올린다.
/// 인연이 있으면 월요일은 주간 인연 리포트로 바꾼다.
NoticeCopy dailyNotice({
  required Profile? me,
  required List<NoticePerson> people,
  required DateTime date,
}) {
  if (me == null || !me.isValid) return genericNotice;
  if (isWeeklyNoticeDay(me: me, people: people, date: date)) {
    return weeklyNotice(me, weeklyReportOf(me: me, people: people, date: date));
  }
  final day = _epochDay(date);
  if (day.isOdd && people.isNotEmpty) {
    final mine = SajuCard.of(me);
    final candidates = [
      for (final p in [
        ...people,
      ]..sort((a, b) => a.pairKey.compareTo(b.pairKey)))
        (
          person: p,
          relation: dailyRelationOf(
            me: mine,
            other: p.card,
            pairKey: p.pairKey,
            date: date,
          ),
        ),
    ].where((c) => !c.relation.caution && c.relation.score >= noticeMinScore);
    if (candidates.isNotEmpty) {
      final list = candidates.toList();
      final pick = list[(day ~/ 2) % list.length];
      return (
        title: tr('오늘 {name}님과 궁합 {score}점', {
          'name': pick.person.name,
          'score': pick.relation.score,
        }),
        body: '${pick.relation.roleLabel} · ${pick.relation.line}',
      );
    }
  }
  final fortune = const FortuneEngine().generate(me, date);
  final name = me.name.trim();
  return (
    title: name.isEmpty
        ? tr('오늘 총운 {score}점', {'score': fortune.total})
        : tr('{name}님, 오늘 총운 {score}점',
            {'name': name, 'score': fortune.total}),
    body: fortune.headline,
  );
}

/// 오늘 가장 잘 맞는 인연. 주간 리포트가 하루의 인연을 고르는 규칙과 같다 —
/// 오늘 기운을 받는 사람(boosts), 없으면 같은 기운(matches), 그것도 없으면 점수 순.
/// 같은 조건이면 pairKey 순이라 같은 날엔 늘 같은 사람이 나온다.
({NoticePerson person, DailyRelation relation})? bestInyeonOf({
  required Profile me,
  required List<NoticePerson> people,
  required DateTime date,
}) {
  if (!me.isValid || people.isEmpty) return null;
  final mine = SajuCard.of(me);
  final all = [
    for (final p in [...people]..sort((a, b) => a.pairKey.compareTo(b.pairKey)))
      (
        person: p,
        relation: dailyRelationOf(
          me: mine,
          other: p.card,
          pairKey: p.pairKey,
          date: date,
        ),
      ),
  ];
  ({NoticePerson person, DailyRelation relation})? best(DayAspect? aspect) {
    ({NoticePerson person, DailyRelation relation})? pick;
    for (final c in all) {
      if (aspect != null && c.relation.aspect != aspect) continue;
      if (pick == null || c.relation.score > pick.relation.score) pick = c;
    }
    return pick;
  }

  return best(DayAspect.boosts) ?? best(DayAspect.matches) ?? best(null);
}

/// 주간 인연 리포트를 알리는 날. 알림을 누르면 리포트가 열린다.
bool isWeeklyNoticeDay({
  required Profile? me,
  required List<NoticePerson> people,
  required DateTime date,
}) =>
    date.weekday == DateTime.monday &&
    people.isNotEmpty &&
    me != null &&
    me.isValid;

NoticeCopy weeklyNotice(Profile me, WeeklyReport report) {
  final name = me.name.trim();
  final star = report.star;
  final top = report.top!;
  return (
    title: name.isEmpty
        ? tr('이번 주 인연 리포트가 왔어요')
        : tr('{name}님의 이번 주 인연 리포트', {'name': name}),
    body: star != null
        ? tr('이번 주는 {called} 기운이 오르는 주예요 · {days}요일', {
            'called': star.called,
            'days': star.boostDays.map((i) => weekdayNames[i]).join('·'),
          })
        : tr('이번 주 가장 잘 맞는 인연은 {called} · 평균 {score}점',
            {'called': top.called, 'score': top.average}),
  );
}
