import 'package:flutter/material.dart';

class AppTheme {
  AppTheme._();

  // Apple Minimalist Pure-Dark OLED Monochrome Palette (Black / White / Grey)
  static const Color scaffoldBg = Color(0xFF000000);
  static const Color surfaceBg = Color(0xFF111113);
  static const Color surfaceElevated = Color(0xFF1C1C1E);
  static const Color surfaceFill = Color(0xFF262629);
  static const Color surfaceBorder = Color(0xFF2C2C2E);
  static const Color hairlineLight = Color(0x1FFFFFFF); // 12% white hairline
  static const Color chromeGlass = Color(0xCC0A0A0C);

  // Monochrome Ink & Accents
  static const Color inkWhite = Color(0xFFFFFFFF);
  static const Color inkBlack = Color(0xFF000000);

  // Semantic Attendance Indicators ONLY: Green, Orange, Red
  static const Color safeGreen = Color(0xFF30D158);
  static const Color warnOrange = Color(0xFFFF9F0A);
  static const Color dangerRed = Color(0xFFFF453A);
  static const Color neutralGrey = Color(0xFF8E8E93);

  // Typography Colors
  static const Color textPrimary = Color(0xFFF5F5F7);
  static const Color textSecondary = Color(0xFFA1A1A6);
  static const Color textMuted = Color(0xFF6E6E73);

  // Pure grayscale subject stripe tones
  static const List<String> subjectColorPalette = [
    '#FFFFFF',
    '#E5E5EA',
    '#D1D1D6',
    '#AEAEB2',
    '#8E8E93',
    '#636366',
    '#C7C7CC',
    '#98989D',
  ];

  /// PixelCode (80% primary UI voice): crisp technical readability, tabular
  /// figures, and size-specific optical letter spacing.
  static TextStyle pixel({
    double fontSize = 14,
    FontWeight fontWeight = FontWeight.w400,
    Color color = textPrimary,
    double? letterSpacing,
    double? height,
    TextDecoration? decoration,
  }) {
    final opticalTracking = letterSpacing ??
        (fontSize >= 24
            ? -0.6
            : fontSize >= 16
                ? -0.25
                : fontSize <= 11
                    ? 0.45
                    : 0.0);
    return TextStyle(
      fontFamily: 'PixelCode',
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      letterSpacing: opticalTracking,
      height: height,
      decoration: decoration,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
  }

  /// Poppins (20% editorial contrast voice): clean titles, course names,
  /// and readable instructional descriptions.
  static TextStyle poppins({
    double fontSize = 15,
    FontWeight fontWeight = FontWeight.w500,
    Color color = textPrimary,
    double? letterSpacing,
    double? height,
    TextDecoration? decoration,
  }) {
    final opticalTracking = letterSpacing ?? (fontSize >= 20 ? -0.4 : -0.1);
    return TextStyle(
      fontFamily: 'Poppins',
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      letterSpacing: opticalTracking,
      height: height,
      decoration: decoration,
    );
  }

  static Color parseHexColor(String hex) {
    final cleaned = hex.replaceAll('#', '').trim();
    if (cleaned.length == 6) {
      return Color(int.parse('FF$cleaned', radix: 16));
    }
    if (cleaned.length == 8) {
      return Color(int.parse(cleaned, radix: 16));
    }
    return inkWhite;
  }

  /// Converts any stored subject color (even legacy chromatic hexes) into a
  /// clean Apple-style white/silver/grey tone so chrome remains strictly B/W/G.
  static Color monochromeSubjectTone(String hex) {
    final c = parseHexColor(hex);
    final lum = c.computeLuminance();
    final shade = (145 + (lum * 100)).round().clamp(140, 245);
    return Color.fromARGB(255, shade, shade, shade);
  }

  /// Strictly Red / Green / Orange attendance health indicator.
  static Color statusColorForPercentage(double percentage, double target) {
    if (percentage + 1e-9 < target) return dangerRed;
    if (percentage < target + 5.0) return warnOrange;
    return safeGreen;
  }

  static BoxDecoration appleCardDecoration({
    Color? borderColor,
    Color? backgroundColor,
    double radius = 20,
    double borderWidth = 1,
  }) {
    return BoxDecoration(
      color: backgroundColor ?? surfaceBg,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(
        color: borderColor ?? surfaceBorder,
        width: borderWidth,
      ),
    );
  }

  static ThemeData get darkTheme {
    const colorScheme = ColorScheme.dark(
      brightness: Brightness.dark,
      primary: inkWhite,
      onPrimary: inkBlack,
      secondary: Color(0xFFD1D1D6),
      onSecondary: inkBlack,
      tertiary: neutralGrey,
      error: dangerRed,
      onError: inkWhite,
      surface: surfaceBg,
      onSurface: textPrimary,
      outline: surfaceBorder,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: scaffoldBg,
      fontFamily: 'PixelCode',
      canvasColor: surfaceBg,
      cardColor: surfaceBg,
      dividerColor: surfaceBorder,
      splashFactory: NoSplash.splashFactory,
      highlightColor: inkWhite.withValues(alpha: 0.06),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: 'Poppins',
          fontSize: 21,
          fontWeight: FontWeight.w600,
          color: textPrimary,
          letterSpacing: -0.45,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.transparent,
        indicatorColor: inkWhite.withValues(alpha: 0.14),
        surfaceTintColor: Colors.transparent,
        height: 68,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontFamily: 'PixelCode',
            fontSize: 10.5,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? inkWhite : textMuted,
            letterSpacing: 0.2,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected ? inkWhite : textMuted,
            size: 22,
          );
        }),
      ),
      cardTheme: CardThemeData(
        color: surfaceBg,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: surfaceBorder, width: 1),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surfaceElevated,
        labelStyle: const TextStyle(
          fontFamily: 'PixelCode',
          color: textSecondary,
          fontSize: 12.5,
        ),
        hintStyle: const TextStyle(
          fontFamily: 'PixelCode',
          color: textMuted,
          fontSize: 12.5,
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: surfaceBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: surfaceBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: inkWhite, width: 1.25),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: inkWhite,
          foregroundColor: inkBlack,
          disabledBackgroundColor: surfaceFill,
          disabledForegroundColor: textMuted,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(999),
          ),
          textStyle: const TextStyle(
            fontFamily: 'PixelCode',
            fontWeight: FontWeight.w700,
            fontSize: 13,
            letterSpacing: -0.1,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: inkWhite,
          backgroundColor: surfaceElevated,
          side: const BorderSide(color: surfaceBorder),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(999),
          ),
          textStyle: const TextStyle(
            fontFamily: 'PixelCode',
            fontWeight: FontWeight.w600,
            fontSize: 12.5,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: inkWhite,
          textStyle: const TextStyle(
            fontFamily: 'PixelCode',
            fontWeight: FontWeight.w600,
            fontSize: 12.5,
          ),
        ),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: inkWhite,
        inactiveTrackColor: surfaceFill,
        thumbColor: inkWhite,
        overlayColor: inkWhite.withValues(alpha: 0.14),
        trackHeight: 4,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surfaceElevated,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: const BorderSide(color: surfaceBorder),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: surfaceBg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: surfaceElevated,
        contentTextStyle: const TextStyle(
          fontFamily: 'PixelCode',
          color: textPrimary,
          fontSize: 12.5,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(999),
          side: const BorderSide(color: surfaceBorder),
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}
