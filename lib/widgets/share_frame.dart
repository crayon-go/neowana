import 'package:flutter/material.dart';

import '../core/theme.dart';

/// 공유 카드마다 다른 배경 그림. 힉스필드로 만든 7장이고, 파일 이름은 [file]이다.
enum ShareTheme {
  daily('daily'),
  tarot('tarot'),
  zodiac('zodiac'),
  group('group'),
  newYear('new_year'),
  weekly('weekly'),
  streak('streak');

  const ShareTheme(this.file);
  final String file;

  String get asset => 'assets/share/$file.webp';
}

/// 배경 그림을 깔지 말지. 테스트에서는 그림 디코딩이 가짜 시계를 못 넘으므로
/// `test/flutter_test_config.dart`에서 끈다. 꺼져 있으면 예전 보라 그라데이션이다.
class ShareArt {
  ShareArt._();
  static bool enabled = true;
}

/// 공유 카드의 바탕. 배경 그림 위에 어두운 막을 한 겹 깔아 글자가 읽히게 한다.
///
/// 안쪽 글자 색은 그림이 없던 때와 같다(밝은 글자). 그림이 밝은 곳에서도 읽히도록
/// 막은 위에서 아래로 짙어진다.
class ShareCardFrame extends StatelessWidget {
  const ShareCardFrame({
    super.key,
    required this.theme,
    required this.child,
    this.padding = const EdgeInsets.all(Sp.xl),
  });

  final ShareTheme theme;
  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(Rad.card);
    return SizedBox(
      width: double.infinity,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          border: Border.all(color: AppTheme.gold.withValues(alpha: 0.22)),
        ),
        child: ClipRRect(
          borderRadius: radius,
          // passthrough: 안쪽 내용이 카드 폭을 그대로 받는다. 기본값(loose)이면 폭을
          // 채우는 줄이 없는 카드는 내용만큼 줄어 왼쪽에 붙는다.
          child: Stack(
            fit: StackFit.passthrough,
            children: [
              const Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(gradient: AppTheme.accentGradient),
                ),
              ),
              if (ShareArt.enabled)
                Positioned.fill(
                  child: Image.asset(
                    theme.asset,
                    fit: BoxFit.cover,
                    gaplessPlayback: true,
                    excludeFromSemantics: true,
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                ),
              if (ShareArt.enabled)
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          AppTheme.ink.withValues(alpha: 0.28),
                          AppTheme.ink.withValues(alpha: 0.42),
                          AppTheme.ink.withValues(alpha: 0.62),
                        ],
                      ),
                    ),
                  ),
                ),
              Padding(padding: padding, child: child),
            ],
          ),
        ),
      ),
    );
  }
}
