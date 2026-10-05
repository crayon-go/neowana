import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/lang.dart';
import 'package:neowana/data/content/ja/legal_text_ja.dart';
import 'package:neowana/data/content/legal_text.dart';

/// `legal_text.dart` 한국어·일본어 짝 검사. 법적 안내라 조항 수·번호가 같아야 한다.
final _hangul = RegExp(r'[가-힣]');

Map<String, List<LegalSection>> _all() => {
  'privacy': privacySections,
  'accountDeletion': accountDeletionSections,
  'terms': termsSections,
};

/// 조항 번호('1. ', '제1조' → '第1条')만 뽑는다. 번호 없는 제목은 빈 문자열.
String _number(String heading) =>
    RegExp(r'^(?:제|第)?(\d+)').firstMatch(heading)?.group(1) ?? '';

void main() {
  late Map<String, List<LegalSection>> ko;
  late Map<String, List<LegalSection>> ja;

  setUp(() {
    L.current = AppLang.ko;
    ko = _all();
    applyLang(AppLang.ja);
    ja = _all();
  });

  tearDown(() => applyLang(AppLang.ko));

  test('같은 목록, 같은 조항 수와 번호', () {
    expect(ja.keys, ko.keys);
    for (final key in ko.keys) {
      expect(ja[key], hasLength(ko[key]!.length), reason: key);
      for (var i = 0; i < ko[key]!.length; i++) {
        expect(
          _number(ja[key]![i].heading),
          _number(ko[key]![i].heading),
          reason: '$key[$i]',
        );
      }
    }
  });

  test('일본어판은 일본어 목록을 고르고 한국어판은 그대로', () {
    expect(identical(ja['privacy'], privacySectionsJa), isTrue);
    expect(identical(ja['terms'], termsSectionsJa), isTrue);
    expect(identical(ja['accountDeletion'], accountDeletionSectionsJa), isTrue);
    expect(ko['privacy']!.first.heading, '1. 총칙');
    expect(ko['terms']!.first.heading, '제1조 (목적)');
  });

  test('제목·본문이 비지 않고 일본어에 한글이 없다', () {
    for (final key in ja.keys) {
      for (final s in [...ko[key]!, ...ja[key]!]) {
        expect(s.heading.trim(), isNotEmpty, reason: key);
        expect(s.body.trim(), isNotEmpty, reason: key);
      }
      for (final s in ja[key]!) {
        expect(_hangul.hasMatch(s.heading), isFalse, reason: s.heading);
        expect(_hangul.hasMatch(s.body), isFalse, reason: s.heading);
        expect(s.body, isNot(contains(r'$')), reason: s.heading);
      }
    }
  });

  test('두 방침 모두 문의 이메일과 개정일이 있다', () {
    String privacy(Map<String, List<LegalSection>> m) =>
        m['privacy']!.map((s) => s.body).join('\n');
    expect(privacy(ko), contains(contactEmail));
    expect(privacy(ja), contains(contactEmail));
    expect(privacy(ko), contains(legalRevisedAt));
    expect(privacy(ja), contains(legalRevisedAtJa));
    expect(
      ja['accountDeletion']!.map((s) => s.body).join(),
      contains(contactEmail),
    );
  });

  // 일본어 웹 페이지(docs/ja)가 앱 본문과 같은지. 다르면 tool/make_legal_html.py 재실행.
  String text(String html) => html
      .replaceAll(RegExp(r'<a\s[^>]*>|</a>'), '')
      .replaceAll('&quot;', '"')
      .replaceAll('&#x27;', "'")
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&amp;', '&');

  for (final page in ['privacy', 'terms', 'account-deletion']) {
    test('docs/ja/$page.html이 일본어 본문과 같다', () {
      final expected = switch (page) {
        'privacy' => privacySectionsJa,
        'terms' => termsSectionsJa,
        _ => [
          ...accountDeletionSectionsJa,
          privacySectionsJa.singleWhere((s) => s.heading.startsWith('11. ')),
          privacySectionsJa.singleWhere((s) => s.heading.startsWith('6. ')),
        ],
      };
      final html = File('docs/ja/$page.html').readAsStringSync();
      expect(html, contains('<html lang="ja">'));
      final sections = RegExp(r'<h2>(.*?)</h2>\s*<p>(.*?)</p>', dotAll: true)
          .allMatches(html)
          .toList();
      expect(sections, hasLength(expected.length));
      for (var i = 0; i < sections.length; i++) {
        expect(text(sections[i][1]!), expected[i].heading);
        expect(text(sections[i][2]!), expected[i].body.trim());
      }
      expect(html, contains('最終改定日：$legalRevisedAtJa'));
      expect(html, contains('href="mailto:$contactEmail"'));
      expect(_hangul.hasMatch(html), isFalse);
    });
  }
}
