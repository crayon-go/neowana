import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/lang.dart';
import 'package:neowana/data/content/detail_text.dart';
import 'package:neowana/data/content/mascot_lines.dart';
import 'package:neowana/data/fortune.dart';
import 'package:neowana/data/fortune_engine.dart';
import 'package:neowana/data/profile.dart';

void main() {
  final profile = Profile(
    name: '하늘',
    birth: DateTime(1994, 8, 9),
    gender: Gender.unspecified,
  );
  const engine = FortuneEngine();
  tearDown(() => applyLang(AppLang.ko));

  for (final lang in AppLang.values) {
    test(
      'deep reading agrees with category scores, including all-low/high in $lang',
      () {
        applyLang(lang);
        var allLow = 0;
        var allHigh = 0;
        for (var i = 0; i <= 600; i++) {
          // The distribution is biased upwards, so retain a known all-low case
          // as well as the broad date sample (64, 64, 61, 60).
          final fortune = i == 600
              ? engine.generate(
                  Profile(
                    name: '하늘',
                    birth: DateTime(1974, 1, 1),
                    gender: Gender.unspecified,
                  ),
                  DateTime(2026, 11, 4),
                )
              : engine.generate(profile, DateTime(2026, 1, 1 + i));
          final sorted = [...fortune.categories]
            ..sort((a, b) => b.score.compareTo(a.score));
          final best = sorted.first;
          final worst = sorted.last;
          if (best.score == worst.score) continue;
          if (best.score < 65) allLow++;
          if (worst.score >= 65) allHigh++;
          for (final category in [best, worst]) {
            final mood = category.score >= 65
                ? DetailMood.bright
                : DetailMood.watch;
            final opposite = mood == DetailMood.bright
                ? DetailMood.watch
                : DetailMood.bright;
            expect(
              categoryScenes[category.kind]![mood]!.any(
                fortune.detail.deepDive.contains,
              ),
              isTrue,
              reason: '${fortune.date}: ${category.kind} ${category.score}',
            );
            expect(
              categoryScenes[category.kind]![opposite]!.any(
                fortune.detail.deepDive.contains,
              ),
              isFalse,
            );
          }
          if (worst.score >= 65) {
            expect(
              fortune.detail.deepDive,
              isNot(contains(lang == AppLang.ko ? '세심하게 챙겨' : '気を配')),
            );
          }
        }
        expect(
          allLow,
          greaterThan(0),
          reason: 'Exercise low-scoring strongest category',
        );
        expect(
          allHigh,
          greaterThan(0),
          reason: 'Exercise high-scoring weakest category',
        );
      },
    );

    DailyFortune fixture({required int total, required List<int> scores}) {
      final base = engine.generate(profile, DateTime(2026, 10, 14));
      return DailyFortune(
        date: base.date,
        total: total,
        headline: base.headline,
        summary: base.summary,
        lucky: base.lucky,
        detail: base.detail,
        categories: [
          for (final (i, kind) in CategoryKind.values.indexed)
            CategoryFortune(kind: kind, score: scores[i], text: ''),
        ],
      );
    }

    test('mascot distinguishes relative best from a good score in $lang', () {
      applyLang(lang);
      final fortune = fixture(total: 90, scores: [45, 48, 46, 47]);
      final line = homeMascotLine(fortune, Random(4));
      expect(line, contains('48'));
      expect(line, isNot(contains(lang == AppLang.ko ? '제일 좋아요' : 'いちばん好調')));
      expect(line, matches(lang == AppLang.ko ? '결제|지출|장바구니' : '購入|出費|カート'));
    });

    test(
      'mascot does not treat a high-scoring weakest category as bad in $lang',
      () {
        applyLang(lang);
        final line = homeMascotLine(
          fixture(total: 40, scores: [90, 80, 88, 86]),
          Random(4),
        );
        expect(line, contains('80'));
        expect(line, contains(lang == AppLang.ko ? '괜찮은 편이에요' : '好調です'));
        expect(line, isNot(contains(lang == AppLang.ko ? '살살 다뤄요' : 'そっと扱い')));
      },
    );
  }
}
