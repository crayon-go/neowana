import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/lang.dart';
import 'package:neowana/data/content/tarot_deck.dart';

final _hangul = RegExp('[가-힣]');

({List<TarotCard> deck, List<String> positions}) _read(AppLang lang) {
  applyLang(lang);
  return (deck: List.of(tarotDeck), positions: List.of(spreadPositions));
}

void main() {
  tearDown(() => applyLang(AppLang.ko));

  test('타로 덱: 한국어·일본어가 같은 순서·번호, 빈 칸·한글 없음', () {
    final ko = _read(AppLang.ko);
    final ja = _read(AppLang.ja);
    expect(ja.deck, hasLength(ko.deck.length));
    for (var i = 0; i < ko.deck.length; i++) {
      final k = ko.deck[i];
      final j = ja.deck[i];
      expect(j.number, k.number, reason: '$i번째');
      for (final text in [j.name, j.keyword, j.upright, j.reversed]) {
        expect(text.trim(), isNotEmpty, reason: k.name);
        expect(text, isNot(contains(_hangul)), reason: '${k.name}: $text');
      }
      expect(j.upright, endsWith('。'), reason: j.name);
      expect(j.reversed, endsWith('。'), reason: j.name);
    }
    expect([for (final c in ja.deck) c.name], [
      '愚者', '魔術師', '女教皇', '女帝', '皇帝', '教皇', '恋人', '戦車', '力', '隠者', //
      '運命の輪', '正義', '吊るされた男', '死神', '節制', '悪魔', '塔', '星', '月', //
      '太陽', '審判', '世界',
    ]);
    // 한국어 덱은 그대로.
    expect(ko.deck.first.name, '바보');
  });

  test('스프레드 위치: 길이 같고, 화면이 앞부분을 떼어 쓰는 " · " 구분자를 지킨다', () {
    final ko = _read(AppLang.ko);
    final ja = _read(AppLang.ja);
    expect(ja.positions, hasLength(ko.positions.length));
    for (final p in ja.positions) {
      expect(p.trim(), isNotEmpty);
      expect(p, isNot(contains(_hangul)), reason: p);
      expect(p.split(' · '), hasLength(2), reason: p);
    }
    expect(ko.positions.first, '과거 · 돌아볼 점');
  });
}
