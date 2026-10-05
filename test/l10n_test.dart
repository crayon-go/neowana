import 'dart:ui' show Locale;

import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/lang.dart';
import 'package:neowana/data/birth_date.dart';
import 'package:neowana/data/profile.dart';
import 'package:neowana/data/saju.dart';
import 'package:neowana/data/zodiac_engine.dart';
import 'package:neowana/l10n/ja.dart';

import '../tool/l10n_keys.dart' show collect;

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
        // 번역문은 원문의 자리만 쓴다(일본어가 한자 이름만 남기듯 일부를 빼는 건 괜찮다).
        expect(slotsOf(key).containsAll(slotsOf(value)), isTrue, reason: key);
        expect(value.contains(RegExp(r'\{[^}]*\|')), isFalse,
            reason: '일본어에는 조사 자리를 쓰지 않는다: $value');
      }
    });
  });

  test('tr()에는 원문을 그대로 넘긴다(\$ 끼워 넣기 금지 — 열쇠가 매번 달라져 번역을 못 찾는다)', () {
    expect(collect().problems, isEmpty);
  });

  test('태어난 나라: 한국은 저장하지 않고, 일본은 저장·복원된다', () {
    const kr = Profile.fromBirthDate(
        name: '하늘', birth: BirthDate(1990, 3, 22), gender: Gender.unspecified);
    expect(kr.toJson().containsKey('birthCountry'), isFalse);
    const jp = Profile.fromBirthDate(
        name: 'ひかり',
        birth: BirthDate(1990, 3, 22),
        gender: Gender.unspecified,
        birthCountry: BirthCountry.jp);
    expect(jp.toJson()['birthCountry'], 'JP');
    expect(Profile.fromJson(jp.toJson()).birthCountry, BirthCountry.jp);
    expect(Profile.fromJson(kr.toJson()).birthCountry, BirthCountry.kr);
    expect(() => Profile.fromJson({...kr.toJson(), 'birthCountry': 'XX'}),
        throwsFormatException);
    expect(() => Profile.fromJson({...kr.toJson(), 'birthCountry': 1}),
        throwsFormatException);
  });

  test('일본어에서도 내 띠·별자리를 순위표에서 찾는다', () {
    const me = Profile.fromBirthDate(
        name: 'ひかり', birth: BirthDate(1986, 7, 21), gender: Gender.unspecified);
    for (final lang in AppLang.values) {
      applyLang(lang);
      final animals = ZodiacEngine.boardOf(SignKind.animal, DateTime(2026, 10, 5));
      expect(animals.rankOf(tr('{animal}띠', {'animal': me.animalZhi.animal})),
          greaterThan(0), reason: '$lang');
      final stars = ZodiacEngine.boardOf(SignKind.star, DateTime(2026, 10, 5));
      expect(stars.rankOf(me.star.label), greaterThan(0), reason: '$lang');
    }
  });
}
