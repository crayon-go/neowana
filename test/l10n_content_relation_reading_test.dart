import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/lang.dart';
import 'package:neowana/data/content/relation_reading.dart';
import 'package:neowana/data/relation_role.dart';

/// `relation_reading.dart` 한국어·일본어 짝 검사.
final _hangul = RegExp(r'[가-힣]');

void main() {
  tearDown(() => applyLang(AppLang.ko));

  test('섹터마다 일본어 제목·조언이 있고 한글이 없다', () {
    L.current = AppLang.ko;
    final ko = {
      for (final s in RelationSector.values)
        s: (s.readingTitle, s.readingAdvice),
    };
    applyLang(AppLang.ja);
    for (final s in RelationSector.values) {
      for (final text in [s.readingTitle, s.readingAdvice]) {
        expect(text.trim(), isNotEmpty, reason: '$s');
        expect(_hangul.hasMatch(text), isFalse, reason: '$s: $text');
      }
      expect(s.readingTitle, isNot(ko[s]!.$1));
      expect(s.readingAdvice, isNot(ko[s]!.$2));
    }
  });

  test('한국어 값은 그대로다', () {
    applyLang(AppLang.ko);
    expect(RelationSector.peer.readingTitle, '서로의 기대를 맞춰보기');
    expect(
      RelationSector.nurture.readingAdvice,
      '바로 해결책을 건네기보다 어떤 도움이 필요한지 먼저 물어보세요.',
    );
  });
}
