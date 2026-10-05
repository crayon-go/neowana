import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/lang.dart';
import 'package:neowana/data/content/tarot_deck.dart';
import 'package:neowana/data/content/tarot_reading.dart';

final _hangul = RegExp('[가-힣]');

List<String> _sideTexts(TarotSide s) =>
    [s.single, s.couple, s.work, s.money, s.moment];

/// 지금 언어로 읽은 덱·질문 이름·상황별 해석.
({
  List<TarotCard> deck,
  List<String> topics,
  Map<int, TarotSides> readings,
}) _read(AppLang lang) {
  applyLang(lang);
  return (
    deck: List.of(tarotDeck),
    topics: [for (final t in TarotTopic.values) t.label],
    readings: Map.of(tarotReadings),
  );
}

void main() {
  tearDown(() => applyLang(AppLang.ko));

  test('질문 이름: 같은 개수, 빈 칸·한글 없음. 한국어는 그대로', () {
    final ko = _read(AppLang.ko);
    final ja = _read(AppLang.ja);
    expect(ja.topics, hasLength(ko.topics.length));
    for (final text in ja.topics) {
      expect(text.trim(), isNotEmpty);
      expect(text, isNot(contains(_hangul)), reason: text);
    }
    expect(ko.topics, ['연애', '일·공부', '돈']);
  });

  test('상황별 해석: 같은 열쇠, 다섯 갈래가 다 차 있고 한글 없음, 겹치는 문장 없음', () {
    final ko = _read(AppLang.ko);
    final ja = _read(AppLang.ja);
    expect(ja.readings.keys.toSet(), ko.readings.keys.toSet());
    final all = <String>[];
    for (final number in ko.readings.keys) {
      for (final reversed in [false, true]) {
        final side = reversed
            ? ja.readings[number]!.reversed
            : ja.readings[number]!.upright;
        final where = '$number ${reversed ? '역' : '정'}';
        final texts = _sideTexts(side);
        all.addAll(texts);
        for (final text in texts) {
          expect(text.trim(), isNotEmpty, reason: where);
          expect(text, isNot(contains(_hangul)), reason: '$where: $text');
          expect(text, isNot(contains('  ')), reason: where);
        }
        for (final text in texts.take(4)) {
          expect(text, endsWith('。'), reason: '$where: $text');
        }
        expect(side.moment, endsWith('とき'), reason: '$where: ${side.moment}');
      }
    }
    expect(all.toSet(), hasLength(all.length));
    final common = {for (final c in ja.deck) ...[c.upright, c.reversed]};
    expect(all.where(common.contains), isEmpty);
  });

  test('일본어에서 tarotSideOf가 일본어 해석을 돌려준다', () {
    applyLang(AppLang.ja);
    final side = tarotSideOf(tarotDeck.first, reversed: false);
    expect(side.single, isNot(contains(_hangul)));
    applyLang(AppLang.ko);
    expect(tarotSideOf(tarotDeck.first, reversed: false).single,
        contains(_hangul));
  });
}
