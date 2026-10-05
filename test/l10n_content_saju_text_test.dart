import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/lang.dart';
import 'package:neowana/data/content/saju_text.dart';
import 'package:neowana/data/saju.dart';

final _hangul = RegExp('[가-힣]');

/// 한 언어로 읽은 saju_text 값 전체.
class _Snap {
  _Snap()
      : text = dayGanText,
        chapters = dayGanChapters,
        strong = strongOhaengText,
        missing = missingOhaengText,
        advice = sajuAdvicePool,
        balanced = balancedOhaengText,
        scenes = dayGanScenes,
        strongMoment = strongOhaengMoment,
        missingMoment = missingOhaengMoment,
        balancedMoment = balancedOhaengMoment;

  final Map<Gan, DayGanText> text;
  final Map<Gan, DayGanChapter> chapters;
  final Map<Ohaeng, String> strong;
  final Map<Ohaeng, String> missing;
  final List<String> advice;
  final String balanced;
  final Map<Gan, DayGanScene> scenes;
  final Map<Ohaeng, String> strongMoment;
  final Map<Ohaeng, String> missingMoment;
  final String balancedMoment;

  List<String> get all => [
        for (final t in text.values) ...[t.nature, t.body],
        for (final c in chapters.values) ...[
          c.archetype,
          c.tagline,
          c.scenery,
          c.sceneryTip,
          c.strength,
          c.strengthTip,
          c.shadow,
          c.shadowTip,
        ],
        ...strong.values,
        ...missing.values,
        ...advice,
        balanced,
        for (final s in scenes.values) ...[
          ...s.scenes,
          s.energized,
          s.drained,
          s.heard,
        ],
        ...strongMoment.values,
        ...missingMoment.values,
        balancedMoment,
      ];
}

void main() {
  late _Snap ko;
  late _Snap ja;

  setUp(() {
    L.current = AppLang.ko;
    ko = _Snap();
    applyLang(AppLang.ja);
    ja = _Snap();
  });
  tearDown(() => applyLang(AppLang.ko));

  test('일본어는 한국어와 다른 값이다', () {
    expect(identical(ko.chapters, ja.chapters), isFalse);
    expect(ja.balanced, isNot(ko.balanced));
  });

  test('열쇠 집합과 목록 길이가 같다', () {
    expect(ja.text.keys.toSet(), ko.text.keys.toSet());
    expect(ja.chapters.keys.toSet(), ko.chapters.keys.toSet());
    expect(ja.strong.keys.toSet(), ko.strong.keys.toSet());
    expect(ja.missing.keys.toSet(), ko.missing.keys.toSet());
    expect(ja.advice, hasLength(ko.advice.length));
    expect(ja.scenes.keys.toSet(), ko.scenes.keys.toSet());
    for (final gan in Gan.values) {
      expect(ja.scenes[gan]!.scenes, hasLength(ko.scenes[gan]!.scenes.length),
          reason: '$gan');
    }
    expect(ja.strongMoment.keys.toSet(), ko.strongMoment.keys.toSet());
    expect(ja.missingMoment.keys.toSet(), ko.missingMoment.keys.toSet());
    expect(ja.all, hasLength(ko.all.length));
  });

  test('일본어에 빈 문자열·한글이 없다', () {
    for (final line in ja.all) {
      expect(line.trim(), isNotEmpty);
      expect(line, isNot(contains('  ')), reason: line);
      expect(_hangul.hasMatch(line), isFalse, reason: line);
    }
  });

  test('일본어 원형 이름은 서로 다르고 칩에 들어갈 만큼 짧다', () {
    final names = [for (final c in ja.chapters.values) c.archetype];
    expect(names.toSet(), hasLength(names.length));
    for (final n in names) {
      expect(n.length, lessThanOrEqualTo(15), reason: n);
    }
  });

  test('일본어 다온의 한마디는 말풍선에 맞게 짧고 。로 끝난다', () {
    for (final c in ja.chapters.values) {
      for (final tip in [c.sceneryTip, c.strengthTip, c.shadowTip]) {
        expect(tip.length, lessThanOrEqualTo(48), reason: tip);
        expect(tip, endsWith('。'), reason: tip);
      }
    }
  });

  test('일본어 풍경 장도 자기 일간을 한자로 부른다', () {
    for (final gan in Gan.values) {
      expect(ja.chapters[gan]!.scenery,
          contains('${gan.label}${gan.ohaeng.label}は'),
          reason: '$gan');
    }
  });

  test('일본어 오행 순간 문장은 자기 오행 한자를 쓴다', () {
    for (final e in Ohaeng.values) {
      expect(ja.strongMoment[e], contains('${e.label}の気が多いしるし'));
      expect(ja.missingMoment[e], contains('${e.label}が欠けているしるし'));
      expect(ja.missing[e], startsWith('${e.label}の気がありません'));
    }
  });

  test('일본어 문장도 서로 겹치지 않는다', () {
    final lines = [
      for (final c in ja.chapters.values) ...[
        c.tagline,
        c.scenery,
        c.sceneryTip,
        c.strength,
        c.strengthTip,
        c.shadow,
        c.shadowTip,
      ],
      for (final s in ja.scenes.values) ...[...s.scenes, s.heard],
    ];
    expect(lines.toSet(), hasLength(lines.length));
  });
}
