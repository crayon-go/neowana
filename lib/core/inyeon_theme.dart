import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'theme.dart';

/// 인연 탭의 목록형 글자 위계. 색은 오늘·기록과 같은 남색·금색을 쓴다.
class InyeonTheme {
  InyeonTheme._();

  static const background = AppTheme.ink;
  static const surface = AppTheme.inkSoft;
  static const ink = AppTheme.text;
  static const muted = AppTheme.textDim;
  static const accent = AppTheme.gold;
  static const line = AppTheme.inkLift;
  static final overlay = SystemUiOverlayStyle.light.copyWith(
    systemNavigationBarColor: AppTheme.ink,
  );

  /// 스토어 캡처 테스트가 글꼴 대체 목록을 끼워 넣는다(앱에서는 쓰지 않는다).
  @visibleForTesting
  static ThemeData Function(ThemeData theme)? debugTransform;

  static ThemeData build() {
    final built = _build();
    return debugTransform?.call(built) ?? built;
  }

  static ThemeData _build() {
    final theme = AppTheme.build();
    final scheme = theme.colorScheme.copyWith(
      primary: accent,
      onPrimary: background,
      surface: background,
      surfaceContainer: surface,
      onSurface: ink,
      onSurfaceVariant: muted,
      outline: const Color(0xFF4A4E82),
      outlineVariant: line,
      error: const Color(0xFFF2B8B5),
    );
    // 채움형 칸은 Underline 계열이어야 떠오른 라벨이 칸 안에 머문다.
    const border = UnderlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(10)),
      borderSide: BorderSide.none,
    );
    return theme.copyWith(
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      textTheme: theme.textTheme.copyWith(
        headlineLarge: const TextStyle(
          fontFamily: 'Pretendard',
          fontSize: 30,
          height: 1.2,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.8,
          color: ink,
        ),
        headlineSmall: const TextStyle(
          fontFamily: 'Pretendard',
          fontSize: 24,
          height: 1.35,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.5,
          color: ink,
        ),
        titleLarge: const TextStyle(
          fontFamily: 'Pretendard',
          fontSize: 22,
          height: 1.4,
          fontWeight: FontWeight.w700,
          color: ink,
        ),
        titleMedium: const TextStyle(
          fontFamily: 'Pretendard',
          fontSize: 18,
          height: 1.4,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.3,
          color: ink,
        ),
        titleSmall: const TextStyle(
          fontFamily: 'Pretendard',
          fontSize: 16,
          height: 1.4,
          fontWeight: FontWeight.w600,
          color: ink,
        ),
        bodyLarge: const TextStyle(
          fontFamily: 'Pretendard',
          fontSize: 16,
          height: 1.65,
          color: ink,
        ),
        bodyMedium: const TextStyle(
          fontFamily: 'Pretendard',
          fontSize: 15,
          height: 1.5,
          color: muted,
        ),
        bodySmall: const TextStyle(
          fontFamily: 'Pretendard',
          fontSize: 14,
          height: 1.5,
          color: muted,
        ),
        labelLarge: const TextStyle(
          fontFamily: 'Pretendard',
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: ink,
        ),
        labelMedium: const TextStyle(
          fontFamily: 'Pretendard',
          fontSize: 13,
          height: 1.5,
          color: muted,
        ),
        labelSmall: const TextStyle(
          fontFamily: 'Pretendard',
          fontSize: 13,
          height: 1.5,
          color: muted,
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: background,
        foregroundColor: ink,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        systemOverlayStyle: overlay,
        iconTheme: const IconThemeData(color: ink),
        titleTextStyle: const TextStyle(
          fontFamily: 'Pretendard',
          fontSize: 17,
          fontWeight: FontWeight.w600,
          color: ink,
        ),
      ),
      dividerTheme: const DividerThemeData(color: line, thickness: 1, space: 1),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          textStyle: const TextStyle(
            fontFamily: 'Pretendard',
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          textStyle: const TextStyle(
            fontFamily: 'Pretendard',
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 48),
          textStyle: const TextStyle(
            fontFamily: 'Pretendard',
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      inputDecorationTheme: const InputDecorationTheme(
        filled: true,
        fillColor: surface,
        labelStyle: TextStyle(color: muted, fontSize: 15),
        hintStyle: TextStyle(
          color: muted,
          fontSize: 15,
          fontWeight: FontWeight.w400,
        ),
        border: border,
        enabledBorder: border,
        disabledBorder: border,
        focusedBorder: UnderlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(10)),
          borderSide: BorderSide(color: accent, width: 2),
        ),
      ),
      listTileTheme: const ListTileThemeData(
        iconColor: muted,
        titleTextStyle: TextStyle(
          fontFamily: 'Pretendard',
          fontSize: 16,
          height: 1.4,
          fontWeight: FontWeight.w600,
          color: ink,
        ),
        subtitleTextStyle: TextStyle(
          fontFamily: 'Pretendard',
          fontSize: 15,
          height: 1.5,
          color: muted,
        ),
        minVerticalPadding: 12,
      ),
      // 입력칸(surface)이 시트 위에서 묻히지 않도록 시트는 바탕색을 쓴다.
      bottomSheetTheme: theme.bottomSheetTheme.copyWith(
        backgroundColor: background,
      ),
    );
  }

  static Widget wrap(Widget child) => Theme(
    data: build(),
    child: AnnotatedRegion<SystemUiOverlayStyle>(value: overlay, child: child),
  );

  static Future<T?> push<T>(BuildContext context, Widget page) => Navigator.of(
    context,
  ).push<T>(MaterialPageRoute(builder: (_) => wrap(page)));
}
