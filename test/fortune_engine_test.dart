import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/data/fortune_engine.dart';
import 'package:neowana/data/profile.dart';

void main() {
  const engine = FortuneEngine();

  final alice = Profile(
    name: '앨리스',
    birth: DateTime(1995, 4, 12),
    gender: Gender.female,
  );
  final bob = Profile(
    name: '밥',
    birth: DateTime(1988, 11, 3),
    gender: Gender.male,
  );

  final today = DateTime(2026, 8, 15);

  group('결정론성 — 이 앱의 핵심 불변식', () {
    test('같은 사용자·같은 날짜면 항상 같은 결과가 나온다', () {
      final a = engine.generate(alice, today);
      final b = engine.generate(alice, today);

      expect(a.total, b.total);
      expect(a.headline, b.headline);
      expect(a.summary, b.summary);
      expect(a.lucky.number, b.lucky.number);
      expect(a.detail.advice, b.detail.advice);
      for (var i = 0; i < a.categories.length; i++) {
        expect(a.categories[i].score, b.categories[i].score);
        expect(a.categories[i].text, b.categories[i].text);
      }
    });

    test('시각이 달라도 같은 날이면 같은 결과다', () {
      // 사용자가 오전에 본 운세와 저녁에 본 운세가 달라지면 신뢰를 잃는다.
      final morning = engine.generate(alice, DateTime(2026, 8, 15, 7, 30));
      final evening = engine.generate(alice, DateTime(2026, 8, 15, 22, 10));

      expect(morning.total, evening.total);
      expect(morning.summary, evening.summary);
    });

    test('날짜가 바뀌면 결과도 바뀐다', () {
      // 매일 열 이유가 없어지면 이 앱의 수익 모델이 무너진다.
      // 단일 비교는 우연히 같을 수 있으므로 30일치를 모아 다양성을 확인한다.
      final totals = <int>{};
      for (var i = 0; i < 30; i++) {
        totals.add(engine.generate(alice, today.add(Duration(days: i))).total);
      }
      expect(totals.length, greaterThan(10),
          reason: '30일간 총운 점수가 10종류 미만이면 사용자가 패턴을 눈치챈다');
    });

    test('태어난 시간을 입력하면 결과가 달라진다', () {
      // 받아만 두고 계산에 쓰지 않으면 사용자를 속이는 셈이다.
      final unknown = engine.generate(alice, today);
      final hae = engine.generate(
        Profile.fromBirthDate(
          name: alice.name,
          birth: alice.birth,
          gender: alice.gender,
          birthHour: 22, // 30분 보정하면 21시 30분, 해시
        ),
        today,
      );

      expect(hae.total == unknown.total && hae.summary == unknown.summary, isFalse);
      expect(hae.detail.deepDive, contains('해시'));
      expect(unknown.detail.deepDive, isNot(contains('시 생')));
    });

    test('같은 시진 안에서는 결과가 같다', () {
      Profile at(int hour) => Profile.fromBirthDate(
            name: alice.name,
            birth: alice.birth,
            gender: alice.gender,
            birthHour: hour,
          );

      // 해시는 21~23시. 운세 시드는 기존 시진 단위를 유지한다.
      expect(engine.generate(at(21), today).total,
          engine.generate(at(22), today).total);
    });

    test('사용자가 다르면 결과가 다르다', () {
      final a = engine.generate(alice, today);
      final b = engine.generate(bob, today);

      // 점수는 우연히 같을 수 있으므로 문장까지 포함해 비교한다.
      expect(
        [a.total, a.summary, a.lucky.number].toString(),
        isNot([b.total, b.summary, b.lucky.number].toString()),
      );
    });
  });

  group('점수 분포 — 리텐션에 직결된다', () {
    test('점수는 항상 40~98 범위에 있다', () {
      for (var i = 0; i < 400; i++) {
        final f = engine.generate(alice, today.add(Duration(days: i)));
        expect(f.total, inInclusiveRange(40, 98));
        for (final c in f.categories) {
          expect(c.score, inInclusiveRange(40, 98));
        }
        for (final s in f.detail.timeline) {
          expect(s.score, inInclusiveRange(40, 98));
        }
      }
    });

    test('평균이 65점 이상으로 긍정 편향돼 있다', () {
      // 낮은 점수를 균등하게 뿌리면 "볼 때마다 기분 나쁜 앱"이 되어 삭제된다.
      var sum = 0;
      const days = 500;
      for (var i = 0; i < days; i++) {
        sum += engine.generate(alice, today.add(Duration(days: i))).total;
      }
      expect(sum / days, greaterThan(65));
    });

    test('낮은 점수도 일정 비율 나온다', () {
      // 항상 좋은 점수만 나오면 신뢰를 잃는다. 편향과 무의미는 다르다.
      var lowCount = 0;
      const days = 500;
      for (var i = 0; i < days; i++) {
        if (engine.generate(alice, today.add(Duration(days: i))).total < 60) {
          lowCount++;
        }
      }
      expect(lowCount, greaterThan(days * 0.05),
          reason: '점수가 늘 높으면 결과가 무의미해 보인다');
    });
  });

  group('콘텐츠 무결성', () {
    test('모든 필드가 비어 있지 않다', () {
      for (var i = 0; i < 100; i++) {
        final f = engine.generate(bob, today.add(Duration(days: i)));

        expect(f.headline, isNotEmpty);
        expect(f.summary, isNotEmpty);
        expect(f.categories, hasLength(4));
        expect(f.lucky.color.name, isNotEmpty);
        expect(f.lucky.number, inInclusiveRange(1, 45));
        expect(f.lucky.direction, isNotEmpty);
        expect(f.detail.deepDive, isNotEmpty);
        expect(f.detail.timeline, hasLength(5));
        expect(f.detail.advice, isNotEmpty);
        expect(f.detail.caution, isNotEmpty);

        for (final c in f.categories) {
          expect(c.text, isNotEmpty);
        }
      }
    });

    test('심층 해설에 실제 점수와 카테고리가 반영된다', () {
      final f = engine.generate(alice, today);
      final best =
          f.categories.reduce((a, b) => a.score >= b.score ? a : b);

      // 상세 콘텐츠가 무료 영역과 앞뒤가 맞아야 광고를 본 값을 한다.
      expect(f.detail.deepDive, contains(best.kind.label));
      expect(f.detail.deepDive, contains('${best.score}'));
      expect(f.detail.deepDive, contains(alice.zodiacAnimal));
    });

    test('시간대별 문구가 서로 겹치지 않는다', () {
      // 같은 문장이 두 시간대에 나오면 생성 로직이 조악해 보인다.
      for (var i = 0; i < 200; i++) {
        final f = engine.generate(alice, today.add(Duration(days: i)));
        final texts = f.detail.timeline.map((t) => t.text).toList();
        expect(texts.toSet().length, texts.length,
            reason: '$i일 뒤 시간대 문구 중복: $texts');
      }
    });
  });

  group('프로필 파생 값', () {
    test('띠 계산', () {
      expect(Profile(name: '', birth: DateTime(1996, 6, 1), gender: Gender.unspecified)
          .zodiacAnimal, '쥐');
      expect(Profile(name: '', birth: DateTime(1995, 6, 1), gender: Gender.unspecified)
          .zodiacAnimal, '돼지');
    });

    test('별자리 경계값', () {
      String sign(int m, int d) =>
          Profile(name: '', birth: DateTime(2000, m, d), gender: Gender.unspecified)
              .starSign;

      expect(sign(3, 21), '물고기자리');
      expect(sign(3, 22), '양자리');
      expect(sign(12, 22), '염소자리');
      expect(sign(1, 19), '염소자리');
      expect(sign(1, 20), '물병자리');
      expect(sign(2, 19), '물고기자리');
    });

    test('시진 경계값', () {
      expect(SajuHour.of(23), SajuHour.ja);
      expect(SajuHour.of(0), SajuHour.ja);
      expect(SajuHour.of(1), SajuHour.chuk);
      expect(SajuHour.of(12), SajuHour.oh);
      expect(SajuHour.of(21), SajuHour.hae);
      expect(SajuHour.of(22), SajuHour.hae);

      // 각 시진의 시작 시각은 자기 시진으로 되돌아와야 한다.
      for (final saju in SajuHour.values) {
        expect(SajuHour.of(saju.startHour), saju);
      }
    });

    test('프로필 직렬화 왕복', () {
      final original = Profile(
        name: '테스트',
        birth: DateTime(1990, 5, 20),
        gender: Gender.male,
        birthHour: 14,
        lunar: true,
      );
      final restored = Profile.fromJson(original.toJson());

      expect(restored.name, original.name);
      expect(restored.birth, original.birth);
      expect(restored.gender, original.gender);
      expect(restored.birthHour, original.birthHour);
      expect(restored.lunar, original.lunar);
    });
  });
}
