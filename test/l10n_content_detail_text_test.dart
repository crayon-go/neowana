import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/lang.dart';
import 'package:neowana/data/content/detail_text.dart';
import 'package:neowana/data/content/lucky_pool.dart';
import 'package:neowana/data/fortune.dart';

final _hangul = RegExp('[가-힣]');

/// 한 언어의 상세 운세 풀을 한 번에 읽어 둔다.
typedef _Pools = ({
  Map<CategoryKind, Map<DetailMood, List<String>>> scenes,
  Map<CategoryKind, (String, String)> labels,
  Map<CategoryKind, Map<DetailMood, (List<String>, List<String>)>> cases,
  List<Moment> moments,
  List<PersonHint> helper,
  List<PersonHint> distant,
  List<WordTip> say,
  List<WordTip> hold,
  List<Map<DetailMood, List<String>>> slots,
  List<String> missions,
  List<String> lucky,
});

const _luckySample = LuckySet(
  color: LuckyColor('色', 0xFF000000),
  number: 7,
  direction: '東',
  item: '腕時計',
  food: '豆腐料理',
);

_Pools _read() => (
  scenes: categoryScenes,
  labels: caseBranchLabels,
  cases: categoryCases,
  moments: moments,
  helper: helperPeople,
  distant: distantPeople,
  say: sayWords,
  hold: holdWords,
  slots: timeSlotActions,
  missions: smallMissions,
  lucky: luckyMissions(_luckySample),
);

/// 화면에 나가는 모든 문장을 한 줄로 모은다.
List<String> _texts(_Pools p) => [
  for (final byMood in p.scenes.values)
    for (final list in byMood.values) ...list,
  for (final (a, b) in p.labels.values) ...[a, b],
  for (final byMood in p.cases.values)
    for (final (a, b) in byMood.values) ...[...a, ...b],
  for (final m in p.moments) ...[m.moment, m.bright, m.watch],
  for (final h in [...p.helper, ...p.distant]) ...[h.who, h.why],
  for (final w in [...p.say, ...p.hold]) ...[w.phrase, w.why],
  for (final slot in p.slots)
    for (final list in slot.values) ...list,
  ...p.missions,
  ...p.lucky,
];

void _noDuplicates(Iterable<String> lines, String what) {
  final list = lines.toList();
  expect(list.toSet(), hasLength(list.length), reason: '$what 중복');
}

void main() {
  late _Pools ko;
  late _Pools ja;

  setUp(() {
    L.current = AppLang.ko;
    ko = _read();
    applyLang(AppLang.ja);
    ja = _read();
  });

  tearDown(() => applyLang(AppLang.ko));

  test('한국어 게터는 한국어, 일본어 게터는 일본어를 준다', () {
    expect(ko.moments.first.moment, contains(_hangul));
    expect(ja.moments.first.moment, isNot(contains(_hangul)));
  });

  test('열쇠와 목록 길이가 언어마다 같다', () {
    expect(ja.scenes.keys.toSet(), ko.scenes.keys.toSet());
    expect(ja.labels.keys.toSet(), ko.labels.keys.toSet());
    expect(ja.cases.keys.toSet(), ko.cases.keys.toSet());
    for (final kind in ko.scenes.keys) {
      expect(ja.scenes[kind]!.keys.toSet(), ko.scenes[kind]!.keys.toSet());
      expect(ja.cases[kind]!.keys.toSet(), ko.cases[kind]!.keys.toSet());
      for (final mood in DetailMood.values) {
        expect(
          ja.scenes[kind]![mood]!,
          hasLength(ko.scenes[kind]![mood]!.length),
          reason: '$kind $mood 장면',
        );
        final (ka, kb) = ko.cases[kind]![mood]!;
        final (ja1, jb) = ja.cases[kind]![mood]!;
        expect(ja1, hasLength(ka.length), reason: '$kind $mood 갈래1');
        expect(jb, hasLength(kb.length), reason: '$kind $mood 갈래2');
      }
    }
    expect(ja.moments, hasLength(ko.moments.length));
    for (var i = 0; i < ko.moments.length; i++) {
      expect(ja.moments[i].emoji, ko.moments[i].emoji, reason: '순간 $i');
    }
    expect(ja.helper, hasLength(ko.helper.length));
    expect(ja.distant, hasLength(ko.distant.length));
    expect(ja.say, hasLength(ko.say.length));
    expect(ja.hold, hasLength(ko.hold.length));
    expect(ja.slots, hasLength(ko.slots.length));
    for (var i = 0; i < ko.slots.length; i++) {
      expect(ja.slots[i].keys.toSet(), ko.slots[i].keys.toSet());
      for (final mood in DetailMood.values) {
        expect(
          ja.slots[i][mood]!,
          hasLength(ko.slots[i][mood]!.length),
          reason: '시간대 $i $mood',
        );
      }
    }
    expect(ja.missions, hasLength(ko.missions.length));
    expect(ja.lucky, hasLength(ko.lucky.length));
  });

  test('일본어 문장은 비어 있지 않고 한글이 없다', () {
    final texts = _texts(ja);
    expect(texts, hasLength(_texts(ko).length));
    for (final t in texts) {
      expect(t.trim(), isNotEmpty);
      expect(t, isNot(contains(_hangul)), reason: t);
    }
  });

  test('일본어 풀도 겹치지 않고, 말에는 따옴표가 없다', () {
    for (final byMood in ja.scenes.values) {
      for (final list in byMood.values) {
        _noDuplicates(list, '장면');
      }
    }
    for (final byMood in ja.cases.values) {
      for (final (a, b) in byMood.values) {
        _noDuplicates([...a, ...b], '경우의 수');
      }
    }
    _noDuplicates(ja.moments.map((m) => m.moment), '순간');
    _noDuplicates([for (final m in ja.moments) ...[m.bright, m.watch]], '대처');
    _noDuplicates([...ja.helper, ...ja.distant].map((p) => p.who), '사람');
    _noDuplicates([...ja.say, ...ja.hold].map((w) => w.phrase), '말');
    for (final w in [...ja.say, ...ja.hold]) {
      expect(w.phrase, isNot(contains(RegExp('["「」]'))), reason: w.phrase);
    }
    _noDuplicates(ja.missions, '미션');
  });

  test('행운 미션은 행운 값을 그대로 넣는다', () {
    expect(ja.lucky[0], contains('色'));
    expect(ja.lucky[1], contains('豆腐料理'));
    expect(ja.lucky[2], contains('腕時計'));
    expect(ja.lucky[3], contains('東'));
  });
}
