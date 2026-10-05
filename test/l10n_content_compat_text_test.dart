import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/lang.dart';
import 'package:neowana/data/compatibility.dart';
import 'package:neowana/data/content/compat_text.dart';
import 'package:neowana/data/saju.dart';

/// `compat_text.dart` 한국어·일본어 짝 검사.
final _hangul = RegExp(r'[가-힣]');
final _letters = RegExp(r'[぀-ヿ一-鿿가-힣]');

/// 문자열·목록·맵·장면·역할 줄을 모양만 남긴다.
Object? _shape(Object? v) => switch (v) {
  String() => 'S',
  List() => [for (final e in v) _shape(e)],
  Map() => {for (final e in v.entries) e.key: _shape(e.value)},
  CompatScene() => 'scene',
  final CompatRoleLine _ => 'role',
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
    case CompatScene():
      yield v.emoji;
      yield v.scene;
      yield v.tip;
    case final CompatRoleLine line:
      yield line.role;
      yield line.text;
  }
}

String _narrative(Ohaeng a, Ohaeng b) => switch (OhaengFlow.of(a, b)) {
  OhaengFlow.same => sameOhaengText(a),
  OhaengFlow.theyFeedMe => theyFeedMeText(b, a),
  OhaengFlow.iFeedThem => iFeedThemText(a, b),
  OhaengFlow.iPressThem => iPressThemText(a, b),
  OhaengFlow.theyPressMe => theyPressMeText(b, a),
};

Map<String, Object> _all() => {
  'compatHeadlines': compatHeadlines,
  'compatFreeLines': compatFreeLines,
  'compatAdvicePool': compatAdvicePool,
  'ohaengBondLabel': ohaengBondLabel,
  'zhiBondLabel': zhiBondLabel,
  'zhiBondText': zhiBondText,
  'complementTailText': complementTailText,
  'noComplementText': noComplementText,
  'ohaengClashScenes': ohaengClashScenes,
  'ohaengGoodScene': ohaengGoodScene,
  'zhiClashScene': zhiClashScene,
  'zhiGoodScene': zhiGoodScene,
  'ohaengRoleLines': ohaengRoleLines,
  'narratives': [
    for (final a in Ohaeng.values)
      for (final b in Ohaeng.values) _narrative(a, b),
  ],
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

  test('장면의 이모지는 언어와 상관없이 같다', () {
    List<String> emojis(Map<String, Object> m) => [
      for (final name in [
        'ohaengClashScenes',
        'ohaengGoodScene',
        'zhiClashScene',
        'zhiGoodScene',
      ])
        for (final t in _texts(m[name]))
          if (!_letters.hasMatch(t)) t,
    ];
    expect(emojis(ja), emojis(ko));
  });

  test('일본어 오행 해설은 한자로 쓴다', () {
    expect(sameOhaengText(Ohaeng.wood), contains('木'));
    expect(theyFeedMeText(Ohaeng.water, Ohaeng.wood), contains('相手の水'));
    expect(theyFeedMeText(Ohaeng.water, Ohaeng.wood), contains('あなたの木'));
    expect(zhiBondLabel[ZhiBond.chung], '冲');
    expect(zhiBondLabel[ZhiBond.wonjin], contains('元辰'));
  });

  test('한국어 값은 그대로다', () {
    applyLang(AppLang.ko);
    expect(zhiBondLabel[ZhiBond.chung], '육충(六沖)');
    expect(
      theyFeedMeText(Ohaeng.water, Ohaeng.wood),
      startsWith('상대의 수(水)가 당신의 목(木)을 '),
    );
  });
}
