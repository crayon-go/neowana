import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/lang.dart';
import 'package:neowana/core/seed.dart';
import 'package:neowana/data/content/ja/mascot_lines_ja.dart';
import 'package:neowana/data/content/mascot_lines.dart';
import 'package:neowana/data/fortune.dart';
import 'package:neowana/data/fortune_engine.dart';
import 'package:neowana/data/profile.dart';

final _hangul = RegExp('[가-힣]');

/// 마스코트 한마디: 일본어판이 한국어판과 같은 모양인지, 만든 문장에 한글이 없는지.
void main() {
  tearDown(() => applyLang(AppLang.ko));

  void expectJa(String s) {
    expect(s.trim(), isNotEmpty);
    expect(s, isNot(contains(_hangul)), reason: s);
  }

  test('일본어 목록은 열쇠·길이가 같고 한글이 없다', () {
    expect(mascotOpenersJa.keys.toSet(), FortuneTier.values.toSet());
    for (final lines in mascotOpenersJa.values) {
      expect(lines, hasLength(4));
      lines.forEach(expectJa);
    }
    for (final tips in [mascotBestTipsJa, mascotCautionTipsJa]) {
      expect(tips.keys.toSet(), CategoryKind.values.toSet());
      tips.values.expand((l) => l).forEach(expectJa);
    }
    for (final kind in CategoryKind.values) {
      expect(mascotBestTipsJa[kind], hasLength(4));
      expect(mascotCautionTipsJa[kind], hasLength(3));
      expectJa(mascotCategoryLabelJa[kind]!);
    }

    L.current = AppLang.ko;
    final koYeoni = compatYeoniLines;
    final koMoments = detailMomentsTip;
    applyLang(AppLang.ja);
    expect(compatYeoniLines.keys.toSet(), koYeoni.keys.toSet());
    for (final line in compatYeoniLines.values) {
      expectJa(line);
      expect(line.length, lessThanOrEqualTo(48), reason: line);
      expect(line, matches(RegExp(r'[。！？]$')));
    }
    expect(detailMomentsTip, isNot(koMoments));
    for (final tip in [detailMomentsTip, detailMissionTip]) {
      expectJa(tip);
      expect(tip.length, lessThanOrEqualTo(48), reason: tip);
    }
  });

  test('일본어로 만든 홈·시간대 한마디에 한글이 없고 점수·시간대를 짚는다', () {
    final profile = Profile(
      name: '하늘',
      birth: DateTime(1995, 4, 12),
      gender: Gender.female,
    );
    const engine = FortuneEngine();
    applyLang(AppLang.ja);
    final seen = <FortuneTier>{};
    for (var d = 0; d < 200; d++) {
      final date = DateTime(2026, 1, 1).add(Duration(days: d));
      final f = engine.generate(profile, date);
      final tier = FortuneTier.of(f.total);
      seen.add(tier);
      final line = homeMascotLine(
          f,
          Seed.rng(
              birth: profile.solarBirth, date: date, category: 'mascot_home'));
      expectJa(line);
      final scores = [for (final c in f.categories) c.score]..sort();
      if (tier == FortuneTier.caution) {
        final worst = f.categories.firstWhere((c) => c.score == scores.first);
        expect(line, contains(mascotCategoryLabelJa[worst.kind]!));
      } else {
        expect(line, contains('${scores.last}点'));
      }

      final tl = f.detail.timeline;
      final tip = detailTimelineTip(tl);
      expectJa(tip);
      final best = tl.reduce((a, b) => b.score > a.score ? b : a);
      expect(tip, contains(best.slot.split(' ').first), reason: tip);
      expect(tip.length, lessThanOrEqualTo(48), reason: tip);
    }
    expect(seen, containsAll(FortuneTier.values));
  });

  test('한국어일 때는 원문 그대로다', () {
    L.current = AppLang.ko;
    expect(detailMissionTip, '다 못 해도 괜찮아요. 하나만 체크해도 오늘 기록에 남아요.');
    expect(compatYeoniLines[FortuneTier.fair],
        '말이 엇갈릴 땐 결론보다 "그랬구나"를 먼저 건네 보세요.');
  });
}
