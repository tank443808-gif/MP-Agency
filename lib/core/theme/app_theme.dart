import 'package:flutter/material.dart';

/// 다먹음 브랜드 컬러 (기획서: 오렌지 + 연두 + 크림색)
class AppColors {
  static const orange = Color(0xFFFF8A3D);
  static const green = Color(0xFF8BC34A);
  static const cream = Color(0xFFFFF8EC);
  static const text = Color(0xFF3B2F2A);
  static const subText = Color(0xFF8A7B72);
  static const border = Color(0xFFEFE3D3);

  /// 홈 배너 등 연한 연두 배경
  static const lightGreen = Color(0xFFDDEFB8);

  /// 안내 박스 배경
  static const paleGreen = Color(0xFFEFF6E1);

  /// 마감 임박(1시간 이내) 강조
  static const urgent = Color(0xFFE8533A);

  /// 진한 연두 (배너 글씨, 성공 표시)
  static const deepGreen = Color(0xFF4E7A1E);

  /// 연한 오렌지 배경 (뱃지, 썸네일)
  static const peach = Color(0xFFFFE7D3);

  /// 그림자 색
  static const shadow = Color(0x14A0602A);
}

/// 다먹음 글꼴
///
/// - 로고·제목·가격: 「주아(Jua)」 — 동글동글하고 먹음직스러운 느낌
/// - 본문: 「고운돋움(Gowun Dodum)」 — 부드럽고 읽기 편한 느낌
///
/// 글꼴 파일은 앱에 들어 있음 (assets/fonts, 자주 쓰는 한글 2,350자·영문·기호만 남겨 줄임).
/// 실행 중에 인터넷에서 받지 않아 첫 화면부터 바로 이 글꼴로 보이고, 오프라인에서도 같음.
class AppFonts {
  static const jua = 'Jua';
  static const gowunDodum = 'GowunDodum';

  /// 고운돋움·주아에 없는 글자를 대신 그려줄 글꼴 (Noto Sans KR 중 그 글자들만)
  static const List<String> fallback = ['NotoSansKRFallback'];

  /// 제목·숫자용 (Jua)
  static TextStyle display({
    double size = 18,
    Color color = AppColors.text,
    double? height,
  }) => TextStyle(
    fontFamily: jua,
    fontFamilyFallback: fallback,
    fontSize: size,
    color: color,
    height: height,
  );
}

ThemeData buildAppTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.orange,
    primary: AppColors.orange,
    secondary: AppColors.green,
    surface: Colors.white,
  );
  final radius = BorderRadius.circular(14);

  return ThemeData(
    colorScheme: scheme,
    // 본문 기본 글꼴: 고운돋움
    fontFamily: AppFonts.gowunDodum,
    fontFamilyFallback: AppFonts.fallback,
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.text,
      contentTextStyle: const TextStyle(
        fontFamily: AppFonts.gowunDodum,
        fontFamilyFallback: AppFonts.fallback,
        fontSize: 14,
        color: Colors.white,
      ),
      shape: RoundedRectangleBorder(borderRadius: radius),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: radius,
        borderSide: const BorderSide(color: AppColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: const BorderSide(color: AppColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: const BorderSide(color: AppColors.orange, width: 1.6),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.orange,
        foregroundColor: Colors.white,
        minimumSize: const Size.fromHeight(52),
        shape: RoundedRectangleBorder(borderRadius: radius),
        textStyle: const TextStyle(
          fontFamily: AppFonts.jua,
          fontFamilyFallback: AppFonts.fallback,
          fontSize: 17,
        ),
      ),
    ),
  );
}
