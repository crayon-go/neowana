import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/daily_notice.dart';
import 'package:neowana/data/fortune_engine.dart';
import 'package:neowana/data/profile.dart';
import 'package:neowana/data/relation_role.dart';
import 'package:neowana/data/saju_card.dart';

void main() {
  final me =
      Profile(name: '지수', birth: DateTime(1990, 5, 3), gender: Gender.female);
  NoticePerson person(int i) => NoticePerson(
        name: '친구$i',
        card: SajuCard.of(Profile(
            name: '친구$i',
            birth: DateTime(1985 + i * 3, 1 + i * 2, 5 + i * 5),
            gender: Gender.male)),
        pairKey: 'p$i',
      );
  final days = [for (var d = 0; d < 60; d++) DateTime(2026, 10, 1 + d)];
  bool oddDay(DateTime d) =>
      (DateTime.utc(d.year, d.month, d.day).millisecondsSinceEpoch ~/
              Duration.millisecondsPerDay)
          .isOdd;

  test('without a valid profile the copy stays generic', () {
    expect(dailyNotice(me: null, people: [person(0)], date: days.first),
        genericNotice);
  });

  test('fortune copy follows the engine and changes day to day', () {
    final copies = [
      for (final d in days) dailyNotice(me: me, people: const [], date: d)
    ];
    for (var i = 0; i < days.length; i++) {
      final f = const FortuneEngine().generate(me, days[i]);
      expect(copies[i].title, '지수님, 오늘 총운 ${f.total}점');
      expect(copies[i].body, f.headline);
    }
    expect(copies.map((c) => c.body).toSet().length, greaterThan(10));
    final nameless = Profile(
        name: ' ', birth: DateTime(1990, 5, 3), gender: Gender.female);
    expect(dailyNotice(me: nameless, people: const [], date: days.first).title,
        startsWith('오늘 총운 '));
  });

  test('inyeon copy appears on alternate days and rotates eligible people', () {
    final people = [for (var i = 0; i < 5; i++) person(i)];
    final mine = SajuCard.of(me);
    final names = <String>{};
    for (final d in days) {
      final copy = dailyNotice(me: me, people: people, date: d);
      final eligible = {
        for (final p in people)
          if (dailyRelationOf(me: mine, other: p.card, pairKey: p.pairKey, date: d)
              case final r when !r.caution && r.score >= noticeMinScore)
            p.name: r,
      };
      if (d.weekday == DateTime.monday) {
        expect(copy.title, '지수님의 이번 주 인연 리포트');
        continue;
      }
      if (!oddDay(d) || eligible.isEmpty) {
        expect(copy.title, contains('총운'));
        continue;
      }
      final match = RegExp(r'^오늘 (.+)님과 궁합 (\d+)점$').firstMatch(copy.title);
      expect(match, isNotNull, reason: copy.title);
      final r = eligible[match!.group(1)];
      expect(r, isNotNull);
      expect(int.parse(match.group(2)!), r!.score);
      expect(copy.body, '${r.roleLabel} · ${r.line}');
      names.add(match.group(1)!);
    }
    expect(names.length, greaterThan(1));
    // Order of the input list must not change who is picked.
    for (final d in days) {
      expect(dailyNotice(me: me, people: people.reversed.toList(), date: d),
          dailyNotice(me: me, people: people, date: d));
    }
  });

  test('caution or low-score people never headline a notification', () {
    // 친구0's zodiac clashes with 지수's (충·원진), so it is caution every day.
    final mine = SajuCard.of(me);
    final p = person(0);
    for (final d in days) {
      expect(
          dailyRelationOf(me: mine, other: p.card, pairKey: p.pairKey, date: d)
              .caution,
          isTrue);
      if (d.weekday == DateTime.monday) continue;
      expect(dailyNotice(me: me, people: [p], date: d).title, contains('총운'));
    }
  });
}
