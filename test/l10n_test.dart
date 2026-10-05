import 'dart:io';
import 'dart:ui' show Locale;

import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/lang.dart';
import 'package:neowana/l10n/ja.dart';

void main() {
  tearDown(() => applyLang(AppLang.ko));

  group('문구 자리 채우기', () {
    test('이름 자리와 한국어 조사 자리', () {
      expect(fillTemplate('{name}님의 운세', {'name': '하늘'}), '하늘님의 운세');
      expect(fillTemplate('{gan|이/가} 나예요', {'gan': '병화(丙火)'}), '병화(丙火)가 나예요');
      expect(fillTemplate('{gan|이/가} 나예요', {'gan': '갑목'}), '갑목이 나예요');
      expect(fillTemplate('{n|을/를}', {'n': '9시 3분'}), '9시 3분을');
      expect(fillTemplate('{n|을/를}', {'n': 'ABC'}), 'ABC를');
      // 일본어 문구는 조사를 붙이지 않는다.
      expect(fillTemplate('{gan|이/가}', {'gan': '갑목'}, korean: false), '갑목');
      // 값을 안 주면 자리를 그대로 둔다(빠진 값이 눈에 띄게).
      expect(fillTemplate('{x}님', {}), '{x}님');
    });

    test('번역이 없으면 한국어 원문, 있으면 그 언어', () {
      applyLang(AppLang.ja);
      expect(tr('번역 없는 {name|이/가} 문장', {'name': '하늘'}), '번역 없는 하늘이 문장');
      final entry = jaCatalog.entries.firstOrNull;
      if (entry != null) expect(tr(entry.key), isNot(entry.key));
      applyLang(AppLang.ko);
      expect(tr('오늘'), '오늘');
    });

    test('기기 언어: 일본어만 일본어, 나머지는 한국어. 고른 언어가 먼저', () {
      expect(L.resolve(null, device: const Locale('ja', 'JP')), AppLang.ja);
      expect(L.resolve(null, device: const Locale('en', 'US')), AppLang.ko);
      expect(L.resolve('ko', device: const Locale('ja', 'JP')), AppLang.ko);
      expect(L.resolve('ja', device: const Locale('ko', 'KR')), AppLang.ja);
    });
  });

  group('일본어 문구 묶음', () {
    test('번역문의 자리 이름이 원문과 같다', () {
      for (final MapEntry(:key, :value) in jaCatalog.entries) {
        expect(slotsOf(value), slotsOf(key), reason: key);
        expect(value.contains(RegExp(r'\{[^}]*\|')), isFalse,
            reason: '일본어에는 조사 자리를 쓰지 않는다: $value');
      }
    });
  });

  test('tr()에는 원문을 그대로 넘긴다(\$ 끼워 넣기 금지 — 열쇠가 매번 달라져 번역을 못 찾는다)', () {
    final bad = <String>[];
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      final source = file.readAsStringSync();
      for (final m in RegExp(r"\btr\(\s*'((?:[^'\\]|\\.)*)'").allMatches(source)) {
        if (m.group(1)!.contains(r'$')) bad.add('${file.path}: ${m.group(1)}');
      }
    }
    expect(bad, isEmpty);
  });
}
