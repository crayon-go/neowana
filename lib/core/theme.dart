import 'package:animations/animations.dart';
import 'package:flutter/material.dart';

/// 기존 운세 앱들은 대부분 촌스러운 형광색과 조악한 클립아트를 쓴다.
/// 이 앱의 유일한 차별화 포인트는 "믿을 만해 보이는 디자인"이므로
/// 깊은 남색 배경 + 금빛 포인트로 밤하늘/점성술의 진중한 느낌을 만든다.
///
/// **숫자를 화면에서 직접 쓰지 않는다.** 간격은 [Sp], 모서리는 [Rad],
/// 글자는 `Theme.of(context).textTheme`에서 꺼내 쓴다. 화면마다 13.5·14.5처럼
/// 제멋대로 정한 값이 쌓이면 어느 한 화면도 틀리지 않았는데 앱 전체가
/// 아마추어처럼 보인다 — 실제로 그랬다(2026-09-10 정리 전 글자 크기 11종·간격 14종).
class AppTheme {
  AppTheme._();

  static const ink = Color(0xFF12132B); // 배경
  static const inkSoft = Color(0xFF1C1E3D); // 카드
  static const inkLift = Color(0xFF262955); // 카드 안의 요소
  static const gold = Color(0xFFE3B778); // 포인트
  static const goldSoft = Color(0xFFF0D9B5);
  static const text = Color(0xFFF2F1F7);
  static const textDim = Color(0xFFA8A8C2);

  // 점수 등급별 색 — 나쁜 등급도 붉은 경고색을 쓰지 않는다.
  // 사용자를 불안하게 만들면 앱을 지운다.
  static const tierGreat = Color(0xFFE3B778);
  static const tierGood = Color(0xFF8FC7A8);
  static const tierFair = Color(0xFF8AA6C9);
  static const tierCaution = Color(0xFFB49AC4);

  /// 강조 카드(총운·사주 일간·잠금 해제)의 배경. 한 곳에 두고 다 같이 쓴다.
  static const accentGradient = LinearGradient(
    colors: [Color(0xFF2E2A5C), Color(0xFF3E3468)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  /// 카드 테두리(금색 28%). 이 값 하나로 "강조 카드"라는 뜻이 통일된다.
  static Color get accentBorder => gold.withValues(alpha: 0.28);

  static ThemeData build() {
    const scheme = ColorScheme.dark(
      primary: gold,
      onPrimary: ink,
      secondary: goldSoft,
      surface: inkSoft,
      onSurface: text,
    );

    // 글자 6단계. 가장 작은 글자가 13이다 — 어두운 배경에서 12 아래는
    // 안 읽히고, 안 읽히는 글자는 없는 글자보다 나쁘다(공간만 차지한다).
    const textTheme = TextTheme(
      // 온보딩·로그인처럼 한 화면에 한 번 나오는 큰 제목
      displaySmall: TextStyle(
        color: text,
        fontSize: 32,
        fontWeight: FontWeight.w700,
        height: 1.2,
        letterSpacing: -0.8,
      ),
      // 역할 이름처럼 화면의 주인공 한 줄
      headlineSmall: TextStyle(
        color: text,
        fontSize: 24,
        fontWeight: FontWeight.w700,
        height: 1.25,
        letterSpacing: -0.5,
      ),
      // 화면 상단 인사말
      titleLarge: TextStyle(
        color: text,
        fontSize: 20,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.4,
      ),
      // 섹션 제목
      titleMedium: TextStyle(
        color: text,
        fontSize: 18,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.3,
      ),
      // 카드·목록 줄의 제목
      titleSmall: TextStyle(
        color: text,
        fontSize: 16,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.2,
      ),
      // 본문 — 읽는 글
      bodyLarge: TextStyle(color: text, fontSize: 16, height: 1.65),
      // 설명 — 본문보다 한 톤 낮은 글
      bodyMedium: TextStyle(color: textDim, fontSize: 15, height: 1.6),
      // 목록 줄의 부제
      bodySmall: TextStyle(color: textDim, fontSize: 14, height: 1.5),
      // 버튼·칩
      labelLarge: TextStyle(
        color: text,
        fontSize: 15,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.1,
      ),
      // 카드 안의 작은 제목("오늘의 조언"), 날짜 같은 메타
      labelMedium: TextStyle(
        color: textDim,
        fontSize: 13,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.3,
      ),
      // 각주
      labelSmall: TextStyle(
        color: textDim,
        fontSize: 13,
        height: 1.55,
        letterSpacing: 0,
      ),
    );

    final cardShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(Rad.card),
    );
    final fieldBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(Rad.inner),
      borderSide: BorderSide.none,
    );

    return ThemeData(
      // 화면이 바뀔 때 옆으로 밀리며 겹쳐 나타난다(공식 animations 패키지).
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: SharedAxisPageTransitionsBuilder(
            transitionType: SharedAxisTransitionType.horizontal,
            fillColor: ink,
          ),
        },
      ),
      useMaterial3: true,
      colorScheme: scheme,
      // 기기 기본 한글 폰트는 안드로이드/iOS가 서로 달라 화면이 다르게 보인다.
      // 폰트를 번들해서 어느 기기에서나 같은 레이아웃이 나오게 고정한다.
      fontFamily: 'Pretendard',
      scaffoldBackgroundColor: ink,
      splashFactory: InkSparkle.splashFactory,
      textTheme: textTheme,
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        iconTheme: IconThemeData(color: textDim),
        titleTextStyle: TextStyle(
          color: text,
          fontSize: 17,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.2,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: gold,
          foregroundColor: ink,
          disabledBackgroundColor: gold.withValues(alpha: 0.35),
          disabledForegroundColor: ink.withValues(alpha: 0.6),
          minimumSize: const Size.fromHeight(56),
          textStyle: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.2,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Rad.button),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: text,
          minimumSize: const Size.fromHeight(56),
          side: const BorderSide(color: inkLift, width: 1.2),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Rad.button),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: textDim,
          minimumSize: const Size(48, 44),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: inkSoft,
        hintStyle: const TextStyle(color: textDim, fontSize: 16),
        counterStyle: const TextStyle(color: textDim, fontSize: 13),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: Sp.lg,
          vertical: Sp.lg,
        ),
        border: fieldBorder,
        enabledBorder: fieldBorder,
        focusedBorder: fieldBorder.copyWith(
          borderSide:
              BorderSide(color: gold.withValues(alpha: 0.6), width: 1.2),
        ),
      ),
      cardTheme: CardThemeData(
        color: inkSoft,
        elevation: 0,
        shape: cardShape,
        margin: EdgeInsets.zero,
      ),
      listTileTheme: const ListTileThemeData(
        contentPadding:
            EdgeInsets.symmetric(horizontal: Sp.page, vertical: Sp.xs),
        minVerticalPadding: Sp.md,
        iconColor: textDim,
        titleTextStyle:
            TextStyle(color: text, fontSize: 16, fontWeight: FontWeight.w500),
        subtitleTextStyle:
            TextStyle(color: textDim, fontSize: 14, height: 1.45),
      ),
      dividerTheme:
          const DividerThemeData(color: inkLift, thickness: 1, space: 1),
      dialogTheme: DialogThemeData(
        backgroundColor: inkSoft,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Rad.sheet),
        ),
        titleTextStyle: textTheme.titleMedium,
        contentTextStyle: textTheme.bodyMedium,
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: inkSoft,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: inkLift,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(Rad.sheet)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: inkLift,
        contentTextStyle:
            const TextStyle(color: text, fontSize: 15, height: 1.4),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Rad.inner),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: inkSoft,
        surfaceTintColor: Colors.transparent,
        indicatorColor: gold.withValues(alpha: 0.22),
        height: 68,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: states.contains(WidgetState.selected) ? goldSoft : textDim,
          ),
        ),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(color: gold),
    );
  }

  static Color tierColor(int score) {
    if (score >= 80) return tierGreat;
    if (score >= 65) return tierGood;
    if (score >= 52) return tierFair;
    return tierCaution;
  }
}

/// 간격 — 4pt 그리드 7단계. 이 밖의 숫자는 쓰지 않는다.
///
/// 어디에 어느 단계를 쓰는지도 정해져 있다:
/// - `xs` 4 : 제목과 바로 아래 부제
/// - `sm` 8 : 한 묶음 안의 줄 사이(칩 사이, 목록 줄 사이)
/// - `md` 12: 카드 사이, 섹션 제목과 내용 사이
/// - `lg` 16: 카드 안의 덩어리 사이
/// - `xl` 20: 카드 안쪽 여백, 화면 좌우 여백
/// - `xxl` 24: 큰 덩어리 사이
/// - `section` 32: 섹션 사이
class Sp {
  Sp._();

  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 20.0;
  static const xxl = 24.0;
  static const section = 32.0;

  /// 화면 좌우 여백. 모든 화면이 같은 값을 쓴다 — 화면을 넘어갈 때
  /// 내용의 왼쪽 선이 흔들리면 그것만으로 앱이 싸 보인다.
  static const page = 20.0;

  /// 스크롤 화면의 기본 패딩. 아래 40은 마지막 카드가 배너·탭바에 붙지 않게.
  static const pageInsets = EdgeInsets.fromLTRB(page, sm, page, 40);
}

/// 모서리 — 카드 20 / 카드 안의 요소·입력칸 14 / 버튼 16 / 시트 24 / 알약 999.
class Rad {
  Rad._();

  static const card = 20.0;
  static const inner = 14.0;
  static const button = 16.0;
  static const sheet = 24.0;
  static const pill = 999.0;
}
