import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/lang.dart';
import 'package:neowana/data/content/inyeon_story.dart';
import 'package:neowana/data/relation_role.dart';
import 'package:neowana/data/saju.dart';

final _hangul = RegExp('[가-힣]');

/// 한 언어로 읽은 고정 문구 전체.
List<String> _fixed() => [
      for (final p in ganPersona.values) ...[p.title, p.tagline],
      ...ohaengSpecies.values,
      ...sectorShort.values,
      sectorMeaningIntro,
      ...sectorMeaning.values,
      scoreMeaning,
      ...bondTip.values,
    ];

/// 한 언어로 만든 문장 함수 결과 전체(모든 조합).
List<String> _built() {
  final out = <String>[];
  for (final mine in Ohaeng.values) {
    for (final theirs in Ohaeng.values) {
      final sector = RelationSector.of(mine, theirs);
      out
        ..add(bondCodeOf(sector, mine, theirs))
        ..add(bondImageOf(sector, mine, theirs));
    }
  }
  final summaries = [
    mapSummaryOf({}),
    mapSummaryOf({RelationSector.benefactor: 2, RelationSector.peer: 2}),
    for (final s in RelationSector.values) mapSummaryOf({s: 1}),
  ];
  for (final s in summaries) {
    out
      ..add(s.headline)
      ..add(s.body);
  }
  out
    ..add(elementNoteOf('A', OhaengBalance({for (final e in Ohaeng.values) e: 1})))
    ..add(elementNoteOf('A', const OhaengBalance({Ohaeng.wood: 4, Ohaeng.fire: 4})));
  return out;
}

void main() {
  tearDown(() => applyLang(AppLang.ko));

  test('열쇠 집합이 같고 일본어에 빈 문자열·한글이 없다', () {
    L.current = AppLang.ko;
    final koPersona = ganPersona, koSpecies = ohaengSpecies;
    final koShort = sectorShort, koMeaning = sectorMeaning, koTip = bondTip;
    final koFixed = _fixed();
    final koBuilt = _built();

    applyLang(AppLang.ja);
    expect(ganPersona.keys.toSet(), koPersona.keys.toSet());
    expect(ohaengSpecies.keys.toSet(), koSpecies.keys.toSet());
    expect(sectorShort.keys.toSet(), koShort.keys.toSet());
    expect(sectorMeaning.keys.toSet(), koMeaning.keys.toSet());
    expect(bondTip.keys.toSet(), koTip.keys.toSet());

    final jaFixed = _fixed();
    final jaBuilt = _built();
    expect(jaFixed, hasLength(koFixed.length));
    expect(jaBuilt, hasLength(koBuilt.length));
    for (final line in [...jaFixed, ...jaBuilt]) {
      expect(line.trim(), isNotEmpty);
      expect(line, isNot(contains('null')), reason: line);
      expect(_hangul.hasMatch(line), isFalse, reason: line);
    }
    // 한 칸씩 다른 언어 값이다.
    for (var i = 0; i < koFixed.length; i++) {
      expect(jaFixed[i], isNot(koFixed[i]));
    }
  });

  test('일본어 관계 표기는 오행 한자로 쓴다', () {
    applyLang(AppLang.ja);
    expect(
      bondCodeOf(RelationSector.benefactor, Ohaeng.wood, Ohaeng.water),
      '水生木',
    );
    expect(
      bondCodeOf(RelationSector.drive, Ohaeng.metal, Ohaeng.wood),
      '金剋木',
    );
    expect(bondCodeOf(RelationSector.peer, Ohaeng.fire, Ohaeng.fire), '同じ火の気');
    expect(
      elementNoteOf('ハル', const OhaengBalance({Ohaeng.wood: 4, Ohaeng.fire: 4})),
      contains('土・金・水の気'),
    );
  });

  test('한국어 결과는 그대로다', () {
    L.current = AppLang.ko;
    expect(
      bondCodeOf(RelationSector.benefactor, Ohaeng.wood, Ohaeng.water),
      contains('생'),
    );
    expect(sectorShort[RelationSector.benefactor], '나를 돕는');
  });
}
