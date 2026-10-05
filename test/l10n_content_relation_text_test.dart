import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/lang.dart';
import 'package:neowana/data/content/relation_text.dart';
import 'package:neowana/data/relation_role.dart';

/// `relation_text.dart` 한국어·일본어 짝 검사.
final _hangul = RegExp(r'[가-힣]');

Object? _shape(Object? v) => switch (v) {
  String() => 'S',
  List() => [for (final e in v) _shape(e)],
  Map() => {for (final e in v.entries) e.key: _shape(e.value)},
  _ => throw ArgumentError('$v'),
};

Iterable<String> _texts(Object? v) sync* {
  switch (v) {
    case String():
      yield v;
    case List():
      for (final e in v) {
        yield* _texts(e);
      }
    case Map():
      for (final e in v.values) {
        yield* _texts(e);
      }
  }
}

Map<String, Object> _all() => {
  'sectorTitle': sectorTitle,
  'roleLabel': roleLabel,
  'cautionRoleLabel': cautionRoleLabel,
  'roleLinePool': roleLinePool,
  'cautionLinePool': cautionLinePool,
};

void main() {
  late Map<String, Object> ko;
  late Map<String, Object> ja;

  setUp(() {
    L.current = AppLang.ko;
    ko = _all();
    applyLang(AppLang.ja);
    ja = _all();
  });

  tearDown(() => applyLang(AppLang.ko));

  test('일본어가 한국어와 열쇠·목록 길이·순서가 같다', () {
    for (final name in ko.keys) {
      expect(_shape(ja[name]), _shape(ko[name]), reason: name);
    }
  });

  test('일본어 값은 비어 있지 않고 한글이 없다', () {
    for (final name in ko.keys) {
      expect(ja[name], isNot(same(ko[name])), reason: name);
      for (final text in _texts(ja[name])) {
        expect(text.trim(), isNotEmpty, reason: name);
        expect(_hangul.hasMatch(text), isFalse, reason: '$name: $text');
      }
    }
  });

  test('일본어 한 줄 풀에 같은 문장이 없다', () {
    final lines = [
      for (final list in roleLinePool.values) ...list,
      ...cautionLinePool,
    ];
    expect(lines.toSet().length, lines.length);
  });

  test('한국어 값은 그대로다', () {
    applyLang(AppLang.ko);
    expect(sectorTitle[RelationSector.peer], '함께 가는 인연');
    expect(cautionLinePool.first, '중요한 이야기는 내일로 미루는 편이 좋습니다.');
  });
}
