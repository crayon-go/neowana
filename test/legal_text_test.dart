import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/data/content/legal_text.dart';

void main() {
  String text(String html) => html
      .replaceAll(RegExp(r'<a\s[^>]*>|</a>'), '')
      .replaceAll('&quot;', '"')
      .replaceAll('&#x27;', "'")
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&amp;', '&');

  for (final entry in {
    'privacy': privacySections,
    'terms': termsSections,
  }.entries) {
    test('${entry.key} generated HTML matches every app section', () {
      final html = File('docs/${entry.key}.html').readAsStringSync();
      final sections = RegExp(r'<h2>(.*?)</h2>\s*<p>(.*?)</p>', dotAll: true)
          .allMatches(html)
          .toList();
      expect(sections, hasLength(entry.value.length));
      for (var i = 0; i < sections.length; i++) {
        expect(text(sections[i][1]!), entry.value[i].heading);
        expect(text(sections[i][2]!), entry.value[i].body.trim());
      }
      expect(html, contains('최종 개정일: $legalRevisedAt'));
    });
  }
}
