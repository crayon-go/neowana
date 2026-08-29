import 'package:flutter/material.dart';

/// 기존 운세 앱들은 대부분 촌스러운 형광색과 조악한 클립아트를 쓴다.
/// 이 앱의 유일한 차별화 포인트는 "믿을 만해 보이는 디자인"이므로
/// 깊은 남색 배경 + 금빛 포인트로 밤하늘/점성술의 진중한 느낌을 만든다.
class AppTheme {
  AppTheme._();

  static const ink = Color(0xFF12132B); // 배경
  static const inkSoft = Color(0xFF1C1E3D); // 카드
  static const inkLift = Color(0xFF262955); // 카드 강조
  static const gold = Color(0xFFE3B778); // 포인트
  static const goldSoft = Color(0xFFF0D9B5);
  static const text = Color(0xFFF2F1F7);
  static const textDim = Color(0xFF9B9BB8);

  // 점수 등급별 색 — 나쁜 등급도 붉은 경고색을 쓰지 않는다.
  // 사용자를 불안하게 만들면 앱을 지운다.
  static const tierGreat = Color(0xFFE3B778);
  static const tierGood = Color(0xFF8FC7A8);
  static const tierFair = Color(0xFF8AA6C9);
  static const tierCaution = Color(0xFFB49AC4);

  static ThemeData build() {
    const scheme = ColorScheme.dark(
      primary: gold,
      onPrimary: ink,
      secondary: goldSoft,
      surface: inkSoft,
      onSurface: text,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      // 기기 기본 한글 폰트는 안드로이드/iOS가 서로 달라 화면이 다르게 보인다.
      // 폰트를 번들해서 어느 기기에서나 같은 레이아웃이 나오게 고정한다.
      fontFamily: 'Pretendard',
      scaffoldBackgroundColor: ink,
      splashFactory: InkSparkle.splashFactory,
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        titleTextStyle: TextStyle(
          color: text,
          fontSize: 17,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.2,
        ),
      ),
      textTheme: const TextTheme(
        displaySmall: TextStyle(
          color: text,
          fontSize: 30,
          fontWeight: FontWeight.w700,
          height: 1.25,
          letterSpacing: -0.6,
        ),
        titleLarge: TextStyle(
          color: text,
          fontSize: 20,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.4,
        ),
        titleMedium: TextStyle(
          color: text,
          fontSize: 16,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.2,
        ),
        bodyLarge: TextStyle(color: text, fontSize: 15.5, height: 1.62),
        bodyMedium: TextStyle(color: textDim, fontSize: 14, height: 1.6),
        labelSmall: TextStyle(color: textDim, fontSize: 12, letterSpacing: 0.2),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: gold,
          foregroundColor: ink,
          minimumSize: const Size.fromHeight(54),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
      ),
      cardTheme: CardThemeData(
        color: inkSoft,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        margin: EdgeInsets.zero,
      ),
    );
  }

  static Color tierColor(int score) {
    if (score >= 80) return tierGreat;
    if (score >= 65) return tierGood;
    if (score >= 52) return tierFair;
    return tierCaution;
  }
}
