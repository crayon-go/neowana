import 'package:flutter/material.dart';

import '../core/lang.dart';
import '../core/theme.dart';
import '../data/content/legal_text.dart';

/// 개인정보처리방침 / 이용약관 표시 화면.
///
/// 외부 브라우저를 띄우지 않고 앱 안에서 보여준다. url_launcher 의존성이
/// 필요 없고, 네트워크가 없어도 열리며, URL이 죽어도 앱은 멀쩡하다.
class LegalScreen extends StatelessWidget {
  const LegalScreen({super.key, required this.title, required this.sections});

  final String title;
  final List<LegalSection> sections;

  static Route<void> privacy() => MaterialPageRoute(
        builder: (_) => LegalScreen(
          title: tr('개인정보처리방침'),
          sections: privacySections,
        ),
      );

  static Route<void> terms() => MaterialPageRoute(
        builder: (_) => LegalScreen(
          title: tr('이용약관'),
          sections: termsSections,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: ListView.separated(
        padding: Sp.pageInsets,
        itemCount: sections.length,
        separatorBuilder: (_, __) => const SizedBox(height: Sp.section),
        itemBuilder: (context, i) {
          final s = sections[i];
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(s.heading, style: t.titleSmall?.copyWith(color: AppTheme.gold)),
              const SizedBox(height: Sp.md),
              Text(s.body, style: t.bodyMedium),
            ],
          );
        },
      ),
    );
  }
}
