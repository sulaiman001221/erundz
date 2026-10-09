import 'package:flutter/material.dart';

class AppColors {
  AppColors._();

  static const purple = Color(0xFFB623FB);
  static const purpleDark = Color(0xFF8A12C4);
  static const purpleLight = Color(0xFFD27BFF);
  static const purpleTint = Color(0xFFF6E6FF);
  static const gray = Color(0xFFA0A0A0);
  static const ink = Color(0xFF1B1B25);
  static const background = Color(0xFFF8F8FA);
  static const border = Color(0xFFE6E6EC);
  static const indigo = Color(0xFF3B1FA8);
  static const teal = Color(0xFF3CC8C0);
  static const green = Color(0xFF1FA663);
  static const amber = Color(0xFFE29A12);
  static const red = Color(0xFFD64545);
}

class AppTheme {
  AppTheme._();

  static ThemeData light() {
    final scheme = ColorScheme.fromSeed(
      seedColor: AppColors.purple,
      brightness: Brightness.light,
    ).copyWith(primary: AppColors.purple, surface: Colors.white);

    OutlineInputBorder border(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: color, width: width),
        );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: AppColors.background,
      textTheme: ThemeData.light().textTheme.apply(
        bodyColor: AppColors.ink,
        displayColor: AppColors.ink,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.background,
        foregroundColor: AppColors.ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        titleTextStyle: TextStyle(
          color: AppColors.ink,
          fontSize: 20,
          fontWeight: FontWeight.w800,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
        hintStyle: const TextStyle(color: AppColors.gray),
        border: border(AppColors.border),
        enabledBorder: border(AppColors.border),
        focusedBorder: border(AppColors.purple, 1.6),
        errorBorder: border(AppColors.red),
        focusedErrorBorder: border(AppColors.red, 1.6),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.purple,
          foregroundColor: Colors.white,
          minimumSize: const Size.fromHeight(56),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: AppColors.purple,
        inactiveTrackColor: AppColors.purpleTint,
        thumbColor: AppColors.purple,
        overlayColor: AppColors.purple.withValues(alpha: 0.12),
        trackHeight: 6,
      ),
    );
  }
}
