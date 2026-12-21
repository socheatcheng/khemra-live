import 'package:flutter/material.dart';

class KhemraColors {
  const KhemraColors._();

  static const Color navyPrimary = Color(0xFF18254A);
  static const Color navyDark = Color(0xFF111C3A);
  static const Color navySurface = Color(0xFF253560);
  static const Color goldAccent = Color(0xFFE4B43C);
  static const Color goldBadgeBg = Color(0xFF3E3B3E);

  static const Color surface = Color(0xFFFFFFFF);
  static const Color canvas = Color(0xFFF7F9FC);
  static const Color assistantBubble = Color(0xFFEEF3FC);
  static const Color userBubble = Color(0xFFF2F4F8);
  static const Color drawerHighlight = Color(0xFFE7ECF7);
  static const Color chartBarMuted = Color(0xFFDCE4F0);

  static const Color liveRed = Color(0xFFE53935);
  static const Color liveRedSoft = Color(0xFFFEECEC);
  static const Color positiveGreen = Color(0xFF16A34A);
  static const Color positiveGreenSoft = Color(0xFFDCFCE7);
  static const Color warningAmber = Color(0xFFD97706);
  static const Color warningAmberSoft = Color(0xFFFEF3C7);

  static const Color textPrimary = Color(0xFF141E38);
  static const Color textSecondary = Color(0xFF64748B);
  static const Color textMuted = Color(0xFF94A3B8);
  static const Color border = Color(0xFFE5EAF2);
}

class KhemraSpacing {
  const KhemraSpacing._();

  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 24;
}

class KhemraTheme {
  const KhemraTheme._();

  static const List<String> fontFallbacks = [
    'Noto Sans Khmer',
    'Khmer OS Siemreap',
    'Battambang',
    'Roboto',
  ];

  static ThemeData build() {
    const colorScheme = ColorScheme(
      brightness: Brightness.light,
      primary: KhemraColors.navyPrimary,
      onPrimary: Colors.white,
      secondary: KhemraColors.goldAccent,
      onSecondary: KhemraColors.navyDark,
      error: KhemraColors.liveRed,
      onError: Colors.white,
      surface: KhemraColors.surface,
      onSurface: KhemraColors.textPrimary,
      outline: KhemraColors.border,
      surfaceContainerHighest: KhemraColors.assistantBubble,
    );

    final baseText = Typography.material2021().black.apply(
      bodyColor: KhemraColors.textPrimary,
      displayColor: KhemraColors.textPrimary,
      fontFamilyFallback: fontFallbacks,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: KhemraColors.surface,
      textTheme: baseText,
      appBarTheme: const AppBarTheme(
        backgroundColor: KhemraColors.surface,
        foregroundColor: KhemraColors.navyPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        titleTextStyle: TextStyle(
          color: KhemraColors.navyPrimary,
          fontSize: 18,
          fontWeight: FontWeight.w700,
          fontFamilyFallback: fontFallbacks,
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: KhemraColors.border,
        thickness: 1,
        space: 1,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: KhemraColors.canvas,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: KhemraColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: KhemraColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(
            color: KhemraColors.navyPrimary,
            width: 1.5,
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: KhemraColors.navyPrimary,
          foregroundColor: Colors.white,
          minimumSize: const Size(0, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            fontFamilyFallback: fontFallbacks,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: KhemraColors.navyPrimary,
          side: const BorderSide(color: KhemraColors.border),
          minimumSize: const Size(0, 44),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    );
  }
}
