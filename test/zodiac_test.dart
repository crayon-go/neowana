import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/seed.dart';
import 'package:neowana/data/compatibility.dart';
import 'package:neowana/data/content/zodiac_text.dart';
import 'package:neowana/data/profile.dart';
import 'package:neowana/data/saju.dart';
import 'package:neowana/data/zodiac.dart';
import 'package:neowana/data/zodiac_engine.dart';

/// 띠·별자리 운세.
///
/// 이 화면은 12개를 **순위로** 보여주기 때문에 두 가지가 깨지면 바로 들킨다 —
/// 같은 날 순위가 흔들리는 것, 그리고 기존에 보여주던 내 띠·별자리가 바뀌는 것.
/// 둘 다 여기서 고정한다.
void main() {
  Profile p(int y, int m, int d) => Profile(
        name: '테스트',
        birth: DateTime(y, m, d),
        gender: Gender.female,
      );

  group('기존 표시와 같은 기준', () {
    test('별자리는 Profile.starSign과 한 글자도 다르지 않다', () {
      // 윤년 하루까지 전부 — 경계 하나가 어긋나면 사용자의 별자리가 바뀐다.
      for (var i = 0; i < 366; i++) {
        final b = DateTime(2024, 1, 1).add(Duration(days: i));
        expect(StarSign.of(b).label, p(b.year, b.month, b.day).starSign,
            reason: '${b.month}월 ${b.day}일');
      }
    });

    test('띠는 Profile.zodiacAnimal과 같다', () {
      for (var y = 1900; y <= 2035; y++) {
        expect(animalOfYear(y).animal, p(y, 6, 15).zodiacAnimal, reason: '$y년');
      }
    });

    test('확장(animalZhi·star)도 같은 값을 낸다', () {
      final me = p(1990, 3, 22);
      expect(me.animalZhi.animal, me.zodiacAnimal);
      expect(me.star.label, me.starSign);
      expect(me.star, StarSign.aries); // 경계 첫날
    });

    test('별자리 12개가 달력의 모든 날을 덮는다', () {
      for (var m = 1; m <= 12; m++) {
        for (var d = 1; d <= 31; d++) {
          final b = DateTime(2023, m, d);
          if (b.month != m) continue; // 2월 30일 같은 날짜는 넘어간다
          final sign = StarSign.of(b);
          final md = m * 100 + d;
          final inRange = sign.from <= sign.to
              ? md >= sign.from && md <= sign.to
              : md >= sign.from || md <= sign.to;
          expect(inRange, isTrue, reason: '$m월 $d일 → ${sign.label}');
        }
      }
    });

    test('띠에 해당하는 해는 12년 간격으로 내려간다', () {
      final years = animalYears(Zhi.oh, now: 2026);
      expect(years.first, 2026); // 2026년은 말띠
      expect(years, [2026, 2014, 2002]);
      for (final y in animalYears(Zhi.hae, now: 2026)) {
        expect(animalOfYear(y), Zhi.hae);
      }
      expect(animalYears(Zhi.ja, now: 2026).first, lessThan(2026));
    });
  });

  group('보드', () {
    setUp(ZodiacEngine.resetCache);

    final date = DateTime(2026, 9, 9);

    test('두 종류 모두 12개가 점수 내림차순으로 나온다', () {
      for (final kind in SignKind.values) {
        final board = ZodiacEngine.boardOf(kind, date);
        expect(board.signs, hasLength(12));
        expect(board.signs.map((s) => s.label).toSet(), hasLength(12));
        for (var i = 1; i < board.signs.length; i++) {
          expect(board.signs[i - 1].score,
              greaterThanOrEqualTo(board.signs[i].score));
        }
      }
    });

    test('점수는 40~97 안에 있다', () {
      // 60일치를 훑어 경계를 넘는 날이 없는지 본다.
      for (var i = 0; i < 60; i++) {
        final d = date.add(Duration(days: i));
        for (final kind in SignKind.values) {
          for (final s in ZodiacEngine.boardOf(kind, d).signs) {
            expect(s.score, inInclusiveRange(signMinScore, signMaxScore));
          }
        }
      }
    });

    test('점수는 홈 총운과 비슷한 톤을 유지한다 (clamp가 걸리지 않는다)', () {
      // 40점까지 내려가면 "매일 아침 내 띠 확인"이라는 습관이 안 생긴다.
      var min = 100, max = 0;
      for (var i = 0; i < 90; i++) {
        final d = date.add(Duration(days: i));
        for (final kind in SignKind.values) {
          for (final s in ZodiacEngine.boardOf(kind, d).signs) {
            if (s.score < min) min = s.score;
            if (s.score > max) max = s.score;
          }
        }
        ZodiacEngine.resetCache();
      }
      expect(min, greaterThanOrEqualTo(45));
      expect(max, lessThanOrEqualTo(93));
    });

    test('같은 날 같은 문장이 두 줄에 나오지 않는다', () {
      // 목록에 12개가 나란히 있어서 제목이 겹치면 바로 눈에 띈다.
      for (var i = 0; i < 30; i++) {
        final d = date.add(Duration(days: i));
        for (final kind in SignKind.values) {
          final board = ZodiacEngine.boardOf(kind, d);
          final where = '${kind.name} ${d.month}/${d.day}';

          // 조언은 풀(16)이 12보다 커서 언제나 전부 달라야 한다.
          expect(board.signs.map((s) => s.advice).toSet(), hasLength(12),
              reason: where);

          // 제목은 등급 안에서 겹치지 않는다. 한 등급에 7개 이상 몰리면
          // 풀(6)이 바닥나므로 그때만 최대 두 번까지 허용된다.
          final byTier = <FortuneTier, List<String>>{};
          for (final s in board.signs) {
            byTier
                .putIfAbsent(FortuneTier.of(s.score), () => [])
                .add(s.headline);
          }
          byTier.forEach((tier, titles) {
            final pool = signHeadlines[tier]!.length;
            final allowed = (titles.length / pool).ceil();
            for (final title in titles.toSet()) {
              expect(titles.where((t) => t == title).length,
                  lessThanOrEqualTo(allowed),
                  reason: '$where ${tier.name}: $title');
            }
          });
        }
      }
    });

    test('순위와 이름 조회', () {
      final board = ZodiacEngine.boardOf(SignKind.animal, date);
      expect(board.rankOf(board.signs.first.label), 1);
      expect(board.rankOf(board.signs.last.label), 12);
      expect(board.rankOf('없는띠'), 0);
      expect(board.byLabel('말띠').label, '말띠');
      for (final zhi in Zhi.values) {
        expect(board.byLabel('${zhi.animal}띠').symbol, zodiacAnimalEmoji[zhi]);
      }
      final stars = ZodiacEngine.boardOf(SignKind.star, date);
      for (final sign in StarSign.values) {
        expect(stars.byLabel(sign.label).symbol, sign.symbol);
      }
    });

    test('같은 날은 같은 결과 (캐시를 지워도)', () {
      final first = ZodiacEngine.boardOf(SignKind.animal, date);
      final cached = ZodiacEngine.boardOf(SignKind.animal, date);
      expect(identical(first, cached), isTrue);

      ZodiacEngine.resetCache();
      final again = ZodiacEngine.boardOf(SignKind.animal, date);
      expect(identical(first, again), isFalse);
      for (var i = 0; i < 12; i++) {
        final a = first.signs[i];
        final b = again.signs[i];
        expect(b.label, a.label);
        expect(b.score, a.score);
        expect(b.headline, a.headline);
        expect(b.body, a.body);
        expect(b.advice, a.advice);
        expect(b.basis, a.basis);
        expect(b.matchLabel, a.matchLabel);
      }
    });

    test('시각이 달라도 같은 날이면 같다', () {
      final morning = ZodiacEngine.boardOf(
          SignKind.star, DateTime(2026, 9, 9, 6, 30));
      final night =
          ZodiacEngine.boardOf(SignKind.star, DateTime(2026, 9, 9, 23, 10));
      expect(identical(morning, night), isTrue);
    });

    test('날이 바뀌면 순위가 바뀐다', () {
      final tops = {
        for (var i = 0; i < 14; i++)
          ZodiacEngine.boardOf(SignKind.animal, date.add(Duration(days: i)))
              .signs
              .first
              .label,
      };
      expect(tops.length, greaterThan(3));
    });

    test('점수는 오늘 일진과의 관계를 따른다 — 삼합이 원진을 이긴다', () {
      // 이 앱의 띠 운세는 해시가 아니라는 주장의 근거. 60일 전부 성립해야 한다.
      for (var i = 0; i < 60; i++) {
        final d = date.add(Duration(days: i));
        final board = ZodiacEngine.boardOf(SignKind.animal, d);
        final dayZhi = board.dayPillar.zhi;
        for (final a in Zhi.values) {
          if (ZhiBond.of(a, dayZhi) != ZhiBond.samhap) continue;
          for (final b in Zhi.values) {
            if (ZhiBond.of(b, dayZhi) != ZhiBond.wonjin) continue;
            expect(
              board.byLabel('${a.animal}띠').score,
              greaterThan(board.byLabel('${b.animal}띠').score),
              reason: '${d.month}/${d.day} 일지 ${dayZhi.label}: '
                  '${a.animal}(삼합) vs ${b.animal}(원진)',
            );
          }
        }
      }
    });

    test('근거에 오늘 일진이 적혀 있다', () {
      for (final kind in SignKind.values) {
        final board = ZodiacEngine.boardOf(kind, date);
        for (final s in board.signs) {
          expect(s.basis, contains(board.dayPillar.label));
          expect(s.basis, contains(board.dayPillar.hanja));
        }
      }
    });

    test('본문은 세 문장이고 나머지 칸도 비지 않는다', () {
      for (final kind in SignKind.values) {
        final board = ZodiacEngine.boardOf(kind, date);
        for (final s in board.signs) {
          expect(RegExp(r'\.').allMatches(s.body).length, 3,
              reason: '${s.label}: ${s.body}');
          expect(s.headline, isNotEmpty);
          expect(s.headline.contains('.'), isFalse);
          expect(s.advice, isNotEmpty);
          expect(s.subtitle, isNotEmpty);
          expect(s.matchLabel, isNotEmpty);
          // 오늘 잘 맞는 상대가 자기 자신이면 안 된다.
          expect(s.matchLabel, isNot(s.label));
        }
      }
    });

    test('띠 부제목은 해, 별자리 부제목은 날짜 범위', () {
      final animals = ZodiacEngine.boardOf(SignKind.animal, date);
      expect(animals.byLabel('말띠').subtitle, '2026 · 2014 · 2002');
      final stars = ZodiacEngine.boardOf(SignKind.star, date);
      expect(stars.byLabel('양자리').subtitle, '3월 22일 ~ 4월 19일');
    });

    test('오늘 잘 맞는 띠는 관계가 좋은 쪽이 뽑힌다', () {
      final board = ZodiacEngine.boardOf(SignKind.animal, date);
      for (final zhi in Zhi.values) {
        final match = board.byLabel('${zhi.animal}띠').matchLabel;
        final other =
            Zhi.values.firstWhere((z) => '${z.animal}띠' == match);
        // 삼합이 있는 띠는 반드시 삼합·육합 중에서 뽑힌다.
        expect(
          ZhiBond.of(zhi, other).delta,
          greaterThanOrEqualTo(ZhiBond.yukhap.delta),
          reason: '${zhi.animal}띠 → $match',
        );
      }
    });
  });

  group('문장 풀', () {
    test('등급 4개가 다 있고 개수가 유지된다', () {
      for (final tier in FortuneTier.values) {
        expect(signHeadlines[tier], hasLength(6), reason: tier.name);
        expect(signOpen[tier], hasLength(8), reason: tier.name);
        expect(signTip[tier], hasLength(8), reason: tier.name);
      }
      expect(signAdvice, hasLength(16));
    });

    test('띠 12개·별자리 12개에 성향 문장이 4개씩 있다', () {
      for (final zhi in Zhi.values) {
        expect(animalTraitPool[zhi], hasLength(4), reason: zhi.animal);
        for (final line in animalTraitPool[zhi]!) {
          // 어느 띠 이야기인지 문장 안에 있어야 목록에서 섞이지 않는다.
          expect(line, startsWith('${zhi.animal}띠는'));
        }
      }
      for (final sign in StarSign.values) {
        expect(starTraitPool[sign], hasLength(4), reason: sign.label);
        for (final line in starTraitPool[sign]!) {
          expect(line, startsWith('${sign.label}는'));
        }
      }
    });

    test('한 항목에 두 문장을 넣지 않았다', () {
      for (final line in _sentences()) {
        expect(line, endsWith('.'), reason: line);
        expect(RegExp(r'\.').allMatches(line).length, 1, reason: line);
      }
      for (final list in signHeadlines.values) {
        for (final line in list) {
          expect(line.contains('.'), isFalse, reason: line);
          expect(line, endsWith('날'), reason: line);
        }
      }
    });

    test('중복된 문장이 없다', () {
      final all = [
        ..._sentences(),
        for (final list in signHeadlines.values) ...list,
      ];
      final dupes = <String>[];
      final seen = <String>{};
      for (final line in all) {
        if (!seen.add(line)) dupes.add(line);
      }
      expect(dupes, isEmpty);
    });
  });
}

/// 마침표로 끝나는 문장 풀 전체(제목 제외).
List<String> _sentences() => [
      for (final list in signOpen.values) ...list,
      for (final list in signTip.values) ...list,
      ...signAdvice,
      for (final list in animalTraitPool.values) ...list,
      for (final list in starTraitPool.values) ...list,
    ];
