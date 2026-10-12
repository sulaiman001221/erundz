import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Black & white palette. The page is a soft off-white (not pure #FFF) so the
/// white heads of the rider illustrations, which poke above the cards, stay
/// visible. Service cards are a deep charcoal, not pure black.
class AppColors {
  AppColors._();

  static const background = Color(0xFFEAEAED);
  static const surface = Color(0xFFFBFBFC);
  static const surfaceHigh = Color(0xFFDCDCE1);
  static const border = Color(0xFFD2D2D8);

  /// Service / promo / form-header cards. Swap these two to try other tints.
  static const cardTop = Color(0xFF34343B);
  static const cardBottom = Color(0xFF1B1B20);

  static const text = Color(0xFF17171B);
  static const gray = Color(0xFF8A8A92);
  static const grayText = Color(0xFF7A7A84);

  /// Dark foreground for use on the white-on-card promo button.
  static const onLight = Color(0xFF17171B);

  static const green = Color(0xFF1F9D5C);
  static const amber = Color(0xFFD9951A);
  static const red = Color(0xFFD64545);
}

class AppTheme {
  AppTheme._();

  /// One system-bar style for every screen. Without it Android shows its
  /// default (grey) status bar until a screen with an AppBar sets one.
  static const overlayStyle = SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.dark,
    statusBarBrightness: Brightness.light,
    systemStatusBarContrastEnforced: false,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarIconBrightness: Brightness.dark,
    systemNavigationBarContrastEnforced: false,
  );

  static ThemeData light() {
    const scheme = ColorScheme.light(
      primary: AppColors.text,
      onPrimary: Colors.white,
      secondary: AppColors.gray,
      surface: AppColors.surface,
      onSurface: AppColors.text,
      error: AppColors.red,
    );

    OutlineInputBorder border(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: color, width: width),
        );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: scheme,
      scaffoldBackgroundColor: AppColors.background,
      canvasColor: AppColors.background,
      textTheme: ThemeData.light().textTheme.apply(
        bodyColor: AppColors.text,
        displayColor: AppColors.text,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.background,
        foregroundColor: AppColors.text,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        systemOverlayStyle: overlayStyle,
        titleTextStyle: TextStyle(
          color: AppColors.text,
          fontSize: 20,
          fontWeight: FontWeight.w800,
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
        hintStyle: const TextStyle(color: AppColors.gray),
        labelStyle: const TextStyle(color: AppColors.gray),
        floatingLabelStyle: const TextStyle(color: AppColors.text),
        border: border(AppColors.border),
        enabledBorder: border(AppColors.border),
        focusedBorder: border(AppColors.text, 1.6),
        errorBorder: border(AppColors.red),
        focusedErrorBorder: border(AppColors.red, 1.6),
      ),
      textSelectionTheme: const TextSelectionThemeData(
        cursorColor: AppColors.text,
        selectionColor: Color(0x33000000),
        selectionHandleColor: AppColors.text,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.text,
          foregroundColor: Colors.white,
          minimumSize: const Size.fromHeight(56),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: AppColors.text,
        inactiveTrackColor: AppColors.surfaceHigh,
        thumbColor: AppColors.text,
        overlayColor: AppColors.text.withValues(alpha: 0.10),
        valueIndicatorColor: AppColors.text,
        valueIndicatorTextStyle: const TextStyle(color: Colors.white),
        trackHeight: 6,
      ),
    );
  }
}
