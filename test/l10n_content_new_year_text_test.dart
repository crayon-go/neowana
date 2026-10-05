import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/lang.dart';
import 'package:neowana/data/content/new_year_text.dart';

/// 신년운세 해설 묶음 하나를 비교하기 쉬운 모양(열쇠 → 문장 목록)으로 펼친다.
/// 열쇠에 목록 위치까지 넣어, 길이·순서·필드가 같은지 한 번에 본다.
Map<String, String> _flatten() {
  final out = <String, String>{};
  for (final MapEntry(:key, :value) in tenGodText.entries) {
    out['tenGod|$key|title'] = value.title;
    out['tenGod|$key|short'] = value.short;
    out['tenGod|$key|body'] = value.body;
  }
  out['sameAnimal'] = yearSameAnimalText;
  for (final MapEntry(:key, :value) in yearBondText.entries) {
    out['bond|$key'] = value;
  }
  for (final MapEntry(:key, :value) in samjaeText.entries) {
    out['samjae|$key'] = value;
  }
  for (final MapEntry(:key, :value) in yearClosings.entries) {
    for (final (i, s) in value.indexed) {
      out['closing|$key|$i'] = s;
    }
  }
  for (final MapEntry(key: kind, value: tiers) in yearCategoryCopy.entries) {
    for (final MapEntry(key: tier, value: lines) in tiers.entries) {
      for (final (i, s) in lines.indexed) {
        out['copy|$kind|$tier|$i'] = s;
      }
    }
  }
  for (final MapEntry(:key, :value) in monthThemes.entries) {
    out['theme|$key'] = value;
  }
  void scenes(String name, Map<Object, List<String>> map) {
    for (final MapEntry(:key, :value) in map.entries) {
      for (final (i, s) in value.indexed) {
        out['$name|$key|$i'] = s;
      }
    }
  }

  scenes('tenGodScene', tenGodScenes);
  scenes('monthScene', monthScenes);
  scenes('cautionScene', cautionMonthScenes);
  for (final MapEntry(:key, :value) in yearSceneCases.entries) {
    out['case|$key|a'] = value.$1;
    out['case|$key|b'] = value.$2;
  }
  for (final MapEntry(key: kind, value: tiers) in yearCategoryScenes.entries) {
    for (final MapEntry(key: tier, value: pool) in tiers.entries) {
      for (final (i, x) in pool.indexed) {
        out['yearScene|$kind|$tier|$i|scene'] = x.scene;
        out['yearScene|$kind|$tier|$i|a'] = x.a;
        out['yearScene|$kind|$tier|$i|b'] = x.b;
      }
    }
  }
  return out;
}

/// 장면 문장들(기존 한국어 테스트처럼 서로 겹치면 안 되는 것들).
List<String> _sceneLines() => [
  for (final lines in tenGodScenes.values) ...lines,
  for (final lines in monthScenes.values) ...lines,
  for (final lines in cautionMonthScenes.values) ...lines,
  for (final tiers in yearCategoryScenes.values)
    for (final pool in tiers.values)
      for (final x in pool) ...[x.scene, x.a, x.b],
];

void main() {
  tearDown(() => applyLang(AppLang.ko));

  final hangul = RegExp('[가-힣]');

  test('신년운세 해설: 한국어와 일본어의 열쇠·길이·순서·필드가 같다', () {
    L.current = AppLang.ko;
    final ko = _flatten();
    applyLang(AppLang.ja);
    final ja = _flatten();

    expect(ko, isNotEmpty);
    expect(ja.keys.toSet(), ko.keys.toSet());
    expect(ja.length, ko.length);
  });

  test('신년운세 해설: 일본어는 비지 않고 한글이 없으며 한국어와 다르다', () {
    L.current = AppLang.ko;
    final ko = _flatten();
    applyLang(AppLang.ja);
    final ja = _flatten();

    for (final MapEntry(:key, :value) in ja.entries) {
      expect(value.trim(), isNotEmpty, reason: key);
      expect(hangul.hasMatch(value), isFalse, reason: '$key: $value');
      expect(value, isNot(ko[key]), reason: key);
    }
  });

  test('신년운세 해설: 일본어 장면 문장도 서로 겹치지 않는다', () {
    applyLang(AppLang.ja);
    final lines = _sceneLines();
    expect(lines.toSet(), hasLength(lines.length));
    for (final (a, b) in yearSceneCases.values) {
      expect(a, isNot(b));
    }
  });

  test('신년운세 해설: 한국어로 돌아오면 한국어 원문이 나온다', () {
    applyLang(AppLang.ja);
    applyLang(AppLang.ko);
    expect(tenGodText.values.first.title, '내 편이 늘어나는 해');
    expect(samjaeText.values.every((s) => s.contains('삼재')), isTrue);
  });
}
