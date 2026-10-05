import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/lang.dart';
import 'package:neowana/core/seed.dart';
import 'package:neowana/data/content/zodiac_text.dart';
import 'package:neowana/data/saju.dart';
import 'package:neowana/data/zodiac.dart';

/// `zodiac_text.dart` 한국어·일본어 짝 검사.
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
  'signHeadlines': signHeadlines,
  'signOpen': signOpen,
  'signTip': signTip,
  'signAdvice': signAdvice,
  'animalTraitPool': animalTraitPool,
  'starTraitPool': starTraitPool,
};

const _animalsJa = <Zhi, String>{
  Zhi.ja: 'ねずみ',
  Zhi.chuk: 'うし',
  Zhi.inn: 'とら',
  Zhi.myo: 'うさぎ',
  Zhi.jin: 'たつ',
  Zhi.sa: 'へび',
  Zhi.oh: 'うま',
  Zhi.mi: 'ひつじ',
  Zhi.sin: 'さる',
  Zhi.yu: 'とり',
  Zhi.sul: 'いぬ',
  Zhi.hae: 'いのしし',
};

const _signsJa = <StarSign, String>{
  StarSign.aries: 'おひつじ座',
  StarSign.taurus: 'おうし座',
  StarSign.gemini: 'ふたご座',
  StarSign.cancer: 'かに座',
  StarSign.leo: 'しし座',
  StarSign.virgo: 'おとめ座',
  StarSign.libra: 'てんびん座',
  StarSign.scorpio: 'さそり座',
  StarSign.sagittarius: 'いて座',
  StarSign.capricorn: 'やぎ座',
  StarSign.aquarius: 'みずがめ座',
  StarSign.pisces: 'うお座',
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

  test('제목은 「日」로 끝나고 句点이 없다, 나머지는 한 항목에 한 문장', () {
    for (final list in signHeadlines.values) {
      for (final line in list) {
        expect(line, endsWith('日'), reason: line);
        expect(line.contains('。'), isFalse, reason: line);
      }
    }
    final sentences = [
      for (final list in signOpen.values) ...list,
      for (final list in signTip.values) ...list,
      ...signAdvice,
      for (final list in animalTraitPool.values) ...list,
      for (final list in starTraitPool.values) ...list,
    ];
    for (final line in sentences) {
      expect(line, endsWith('。'), reason: line);
      expect('。'.allMatches(line).length, 1, reason: line);
    }
    final all = [
      ...sentences,
      for (final list in signHeadlines.values) ...list,
    ];
    expect(all.toSet().length, all.length, reason: '중복 문장');
  });

  test('성향 문장은 그 띠·별자리 이름으로 시작한다', () {
    for (final zhi in Zhi.values) {
      for (final line in animalTraitPool[zhi]!) {
        expect(line, startsWith('${_animalsJa[zhi]}年の人は'), reason: line);
      }
    }
    for (final sign in StarSign.values) {
      for (final line in starTraitPool[sign]!) {
        expect(line, startsWith('${_signsJa[sign]}の人は'), reason: line);
      }
    }
  });

  test('한국어 값은 그대로다', () {
    applyLang(AppLang.ko);
    expect(animalTraitPool[Zhi.ja]!.first, startsWith('쥐띠는'));
    expect(signHeadlines[FortuneTier.great]!.first, '기운이 앞서 나가는 날');
  });
}
