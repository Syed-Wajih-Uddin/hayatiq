import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Every colour in the app. Red, amber and green always carry a medical or status
/// meaning; petrol is the only brand colour. Text colours meet WCAG AA on white.
abstract final class AppColors {
  static const ink = Color(0xFF12262E);
  static const muted = Color(0xFF4F646D);
  static const line = Color(0xFFDAE4E7);
  static const canvas = Color(0xFFF4F7F8);
  static const surface = Color(0xFFFFFFFF);

  static const primary = Color(0xFF0B5563);
  static const primarySoft = Color(0xFFE0EEF0);

  static const critical = Color(0xFFB3261E);
  static const criticalSoft = Color(0xFFFBEAE8);
  static const caution = Color(0xFF8A4B00);
  static const cautionSoft = Color(0xFFFFF1DC);
  static const positive = Color(0xFF1B6B45);
  static const positiveSoft = Color(0xFFE3F2E9);
  static const info = Color(0xFF1D5B9B);
  static const infoSoft = Color(0xFFE5EEF8);
  static const neutralSoft = Color(0xFFEAF0F2);
  static const star = Color(0xFFB7791F);
}

const appFont = 'HankenGrotesk';

/// Side padding that keeps content readable on tablets and wide windows.
EdgeInsets pagePadding(
  BuildContext context, {
  double top = 8,
  double bottom = 24,
  double maxWidth = 680,
}) {
  final w = MediaQuery.sizeOf(context).width;
  final side = w > maxWidth + 32 ? (w - maxWidth) / 2 : 16.0;
  return EdgeInsets.fromLTRB(side, top, side, bottom);
}

ThemeData buildTheme() {
  final scheme =
      ColorScheme.fromSeed(
        seedColor: AppColors.primary,
      ).copyWith(
        primary: AppColors.primary,
        onPrimary: Colors.white,
        primaryContainer: AppColors.primarySoft,
        onPrimaryContainer: AppColors.primary,
        secondaryContainer: AppColors.primarySoft,
        onSecondaryContainer: AppColors.primary,
        surface: AppColors.surface,
        onSurface: AppColors.ink,
        onSurfaceVariant: AppColors.muted,
        surfaceContainerHighest: AppColors.neutralSoft,
        outline: const Color(0xFF8AA0A9),
        outlineVariant: AppColors.line,
        error: AppColors.critical,
        surfaceTint: Colors.transparent,
      );

  TextStyle t(
    double size,
    FontWeight weight, {
    double height = 1.4,
    double spacing = 0,
    Color? color,
  }) => TextStyle(
    fontFamily: appFont,
    fontSize: size,
    fontWeight: weight,
    height: height,
    letterSpacing: spacing,
    color: color,
  );

  final button = t(15, FontWeight.w600, height: 1.2);
  final controlShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(10),
  );
  OutlineInputBorder field(Color c, [double w = 1]) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(10),
    borderSide: BorderSide(color: c, width: w),
  );

  return ThemeData(
    useMaterial3: true,
    fontFamily: appFont,
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.canvas,
    textTheme: TextTheme(
      headlineLarge: t(30, FontWeight.w700, height: 1.15, spacing: -0.6),
      headlineMedium: t(26, FontWeight.w700, height: 1.2, spacing: -0.4),
      headlineSmall: t(22, FontWeight.w700, height: 1.25, spacing: -0.3),
      titleLarge: t(19, FontWeight.w700, height: 1.3, spacing: -0.2),
      titleMedium: t(16, FontWeight.w600, height: 1.35),
      titleSmall: t(14, FontWeight.w600, height: 1.35),
      bodyLarge: t(16, FontWeight.w400, height: 1.5),
      bodyMedium: t(15, FontWeight.w400, height: 1.45),
      bodySmall: t(13, FontWeight.w400, height: 1.45, color: AppColors.muted),
      labelLarge: button,
      labelMedium: t(13, FontWeight.w600),
      labelSmall: t(12, FontWeight.w600),
    ),
    appBarTheme: AppBarTheme(
      centerTitle: false,
      elevation: 0,
      scrolledUnderElevation: 0,
      backgroundColor: AppColors.canvas,
      foregroundColor: AppColors.ink,
      systemOverlayStyle: SystemUiOverlayStyle.dark,
      titleTextStyle: t(
        19,
        FontWeight.w700,
        height: 1.2,
        spacing: -0.2,
        color: AppColors.ink,
      ),
    ),
    cardTheme: CardThemeData(
      color: AppColors.surface,
      elevation: 0,
      margin: const EdgeInsets.symmetric(vertical: 5),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: AppColors.line),
      ),
    ),
    dividerTheme: const DividerThemeData(color: AppColors.line, space: 1),
    listTileTheme: ListTileThemeData(
      iconColor: AppColors.primary,
      titleTextStyle: t(
        16,
        FontWeight.w600,
        height: 1.35,
        color: AppColors.ink,
      ),
      subtitleTextStyle: t(14, FontWeight.w400, color: AppColors.muted),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
      border: field(AppColors.line),
      enabledBorder: field(const Color(0xFFB9C8CE)),
      disabledBorder: field(AppColors.line),
      focusedBorder: field(AppColors.primary, 2),
      errorBorder: field(AppColors.critical),
      focusedErrorBorder: field(AppColors.critical, 2),
      labelStyle: t(15, FontWeight.w400, color: AppColors.muted),
      hintStyle: t(15, FontWeight.w400, color: AppColors.muted),
      helperStyle: t(13, FontWeight.w400, color: AppColors.muted),
      errorStyle: t(13, FontWeight.w500, color: AppColors.critical),
      prefixIconColor: AppColors.muted,
      suffixIconColor: AppColors.muted,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 48),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        shape: controlShape,
        textStyle: button,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 48),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        foregroundColor: AppColors.primary,
        backgroundColor: AppColors.surface,
        side: const BorderSide(color: Color(0xFFB9C8CE)),
        shape: controlShape,
        textStyle: button,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 48),
        foregroundColor: AppColors.primary,
        shape: controlShape,
        textStyle: button,
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: AppColors.primary,
      foregroundColor: Colors.white,
      elevation: 2,
      extendedTextStyle: button,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        minimumSize: const Size(48, 44),
        backgroundColor: AppColors.surface,
        foregroundColor: AppColors.muted,
        selectedBackgroundColor: AppColors.primary,
        selectedForegroundColor: Colors.white,
        side: const BorderSide(color: Color(0xFFB9C8CE)),
        shape: controlShape,
        textStyle: t(14, FontWeight.w600, height: 1.2),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: AppColors.surface,
      selectedColor: AppColors.primarySoft,
      checkmarkColor: AppColors.primary,
      side: const BorderSide(color: AppColors.line),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      labelStyle: t(
        14,
        FontWeight.w500,
        height: 1.25,
        color: AppColors.ink,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      indicatorColor: AppColors.primarySoft,
      elevation: 0,
      height: 68,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => t(
          12,
          s.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
          height: 1.2,
          color: s.contains(WidgetState.selected)
              ? AppColors.primary
              : AppColors.muted,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(
          size: 24,
          color: s.contains(WidgetState.selected)
              ? AppColors.primary
              : AppColors.muted,
        ),
      ),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: AppColors.surface,
      indicatorColor: AppColors.primarySoft,
      selectedIconTheme: const IconThemeData(color: AppColors.primary),
      unselectedIconTheme: const IconThemeData(color: AppColors.muted),
      selectedLabelTextStyle: t(
        14,
        FontWeight.w700,
        color: AppColors.primary,
      ),
      unselectedLabelTextStyle: t(14, FontWeight.w500, color: AppColors.muted),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      titleTextStyle: t(19, FontWeight.w700, color: AppColors.ink),
      contentTextStyle: t(
        15,
        FontWeight.w400,
        height: 1.45,
        color: AppColors.ink,
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: AppColors.surface,
      showDragHandle: true,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: AppColors.ink,
      contentTextStyle: t(14, FontWeight.w500, color: Colors.white),
      behavior: SnackBarBehavior.floating,
      shape: controlShape,
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: AppColors.primary,
      linearTrackColor: AppColors.neutralSoft,
    ),
  );
}
