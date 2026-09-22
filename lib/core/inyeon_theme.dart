import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// The approved light directory palette, scoped to Inyeon and its routes.
class InyeonTheme {
  InyeonTheme._();

  static const background = Color(0xFFF7F9FA);
  static const surface = Color(0xFFEEF3F4);
  static const ink = Color(0xFF192C36);
  static const muted = Color(0xFF526974);
  static const accent = Color(0xFF245E56);
  static const line = Color(0xFFD8E1E5);
  static const overlay = SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.dark,
    statusBarBrightness: Brightness.light,
    systemNavigationBarColor: background,
    systemNavigationBarIconBrightness: Brightness.dark,
  );

  static ThemeData build() {
    final scheme = ColorScheme.fromSeed(seedColor: accent).copyWith(
      primary: accent,
      onPrimary: background,
      surface: background,
      surfaceContainer: surface,
      onSurface: ink,
      onSurfaceVariant: muted,
      outline: const Color(0xFF768C98),
      outlineVariant: line,
      error: const Color(0xFFA62D38),
    );
    final theme = ThemeData(
        useMaterial3: true, colorScheme: scheme, fontFamily: 'Pretendard');
    const border = OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(10)),
      borderSide: BorderSide.none,
    );
    return theme.copyWith(
      scaffoldBackgroundColor: background,
      textTheme: theme.textTheme.copyWith(
        headlineLarge: const TextStyle(
            fontFamily: 'Pretendard',
            fontSize: 30,
            height: 1.2,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.8,
            color: ink),
        headlineSmall: const TextStyle(
            fontFamily: 'Pretendard',
            fontSize: 24,
            height: 1.35,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.5,
            color: ink),
        titleLarge: const TextStyle(
            fontFamily: 'Pretendard',
            fontSize: 22,
            height: 1.4,
            fontWeight: FontWeight.w700,
            color: ink),
        titleMedium: const TextStyle(
            fontFamily: 'Pretendard',
            fontSize: 18,
            height: 1.4,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.3,
            color: ink),
        titleSmall: const TextStyle(
            fontFamily: 'Pretendard',
            fontSize: 16,
            height: 1.4,
            fontWeight: FontWeight.w600,
            color: ink),
        bodyLarge: const TextStyle(
            fontFamily: 'Pretendard', fontSize: 16, height: 1.65, color: ink),
        bodyMedium: const TextStyle(
            fontFamily: 'Pretendard', fontSize: 15, height: 1.5, color: muted),
        bodySmall: const TextStyle(
            fontFamily: 'Pretendard', fontSize: 14, height: 1.5, color: muted),
        labelLarge: const TextStyle(
            fontFamily: 'Pretendard',
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: ink),
        labelMedium: const TextStyle(
            fontFamily: 'Pretendard', fontSize: 13, height: 1.5, color: muted),
        labelSmall: const TextStyle(
            fontFamily: 'Pretendard', fontSize: 13, height: 1.5, color: muted),
      ),
      appBarTheme: const AppBarTheme(
          backgroundColor: background,
          foregroundColor: ink,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          systemOverlayStyle: overlay,
          titleTextStyle: TextStyle(
              fontFamily: 'Pretendard',
              fontSize: 17,
              fontWeight: FontWeight.w600,
              color: ink)),
      dividerTheme: const DividerThemeData(color: line, thickness: 1, space: 1),
      filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
              minimumSize: const Size(48, 48),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
              textStyle: const TextStyle(
                  fontFamily: 'Pretendard',
                  fontSize: 15,
                  fontWeight: FontWeight.w600))),
      outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
              minimumSize: const Size(48, 48),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
              textStyle: const TextStyle(
                  fontFamily: 'Pretendard',
                  fontSize: 15,
                  fontWeight: FontWeight.w600))),
      textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(
              minimumSize: const Size(48, 48),
              textStyle: const TextStyle(
                  fontFamily: 'Pretendard',
                  fontSize: 14,
                  fontWeight: FontWeight.w600))),
      inputDecorationTheme: const InputDecorationTheme(
          filled: true,
          fillColor: surface,
          labelStyle: TextStyle(color: muted, fontSize: 15),
          hintStyle: TextStyle(color: muted, fontSize: 15),
          border: border,
          enabledBorder: border,
          focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.all(Radius.circular(10)),
              borderSide: BorderSide(color: accent, width: 2))),
      listTileTheme: const ListTileThemeData(
          iconColor: muted, textColor: ink, minVerticalPadding: 12),
      bottomSheetTheme: const BottomSheetThemeData(
          backgroundColor: background,
          surfaceTintColor: Colors.transparent,
          showDragHandle: true),
      dialogTheme: const DialogThemeData(
          backgroundColor: background, surfaceTintColor: Colors.transparent),
      navigationBarTheme: NavigationBarThemeData(
          backgroundColor: background,
          surfaceTintColor: Colors.transparent,
          indicatorColor: surface,
          height: 68,
          labelTextStyle: WidgetStateProperty.resolveWith((states) => TextStyle(
              fontFamily: 'Pretendard',
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: states.contains(WidgetState.selected) ? accent : muted))),
      snackBarTheme: const SnackBarThemeData(
          backgroundColor: ink,
          contentTextStyle: TextStyle(
              fontFamily: 'Pretendard', color: background, fontSize: 15),
          behavior: SnackBarBehavior.floating),
    );
  }

  static Widget wrap(Widget child) => Theme(
        data: build(),
        child:
            AnnotatedRegion<SystemUiOverlayStyle>(value: overlay, child: child),
      );

  static Future<T?> push<T>(BuildContext context, Widget page) =>
      Navigator.of(context)
          .push<T>(MaterialPageRoute(builder: (_) => wrap(page)));
}
