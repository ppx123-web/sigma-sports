import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'sigma_colors.dart';
import 'sigma_typography.dart';

abstract final class SigmaSpacing {
  static const double cardPadding = 18;
  static const double cardPaddingCompact = 14;
  static const double sectionGap = 20;
  static const double gridGap = 12;
  static const double cardRadius = 16;
  static const double pillRadius = 10;
}

abstract final class SigmaTheme {
  static ThemeData build({TargetPlatform? platformOverride}) {
    final platform = platformOverride ?? defaultTargetPlatform;
    final canvas = SigmaColors.canvasFor(platform);

    const colorScheme = ColorScheme.dark(
      brightness: Brightness.dark,
      primary: SigmaColors.accentAcid,
      onPrimary: Color(0xFF0A0F0B),
      secondary: SigmaColors.accentForest,
      onSecondary: Color(0xFF08100C),
      surface: SigmaColors.surfacePrimary,
      onSurface: SigmaColors.textPrimary,
      surfaceContainerHighest: SigmaColors.surfaceSecondary,
      error: SigmaColors.statusFatigue,
      onError: Color(0xFF1A0909),
      outline: SigmaColors.hairlineBorder,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      platform: platform,
      fontFamily: SigmaTypography.fontFamilyOverride,
      fontFamilyFallback: SigmaTypography.fontFamilyFallback,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: canvas,
      canvasColor: canvas,
      dividerColor: SigmaColors.hairlineBorder,
      splashFactory: InkSparkle.splashFactory,
      cardTheme: CardThemeData(
        color: SigmaColors.surfacePrimary,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(SigmaSpacing.cardRadius),
          side: const BorderSide(color: SigmaColors.hairlineBorder, width: 1),
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: canvas,
        foregroundColor: SigmaColors.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: SigmaTypography.pageTitle,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: SigmaColors.surfacePrimary,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(SigmaSpacing.cardRadius),
          side: const BorderSide(
            color: SigmaColors.hairlineBorderStrong,
            width: 1,
          ),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: SigmaColors.surfacePrimary,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          side: BorderSide(color: SigmaColors.hairlineBorderStrong, width: 1),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: SigmaColors.surfaceSecondary,
        hintStyle: SigmaTypography.bodySecondary.copyWith(
          color: SigmaColors.textMuted,
        ),
        labelStyle: SigmaTypography.microLabel,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: SigmaColors.hairlineBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: SigmaColors.hairlineBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(
            color: SigmaColors.accentForest,
            width: 1.2,
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: SigmaColors.accentAcid,
          foregroundColor: const Color(0xFF0B100C),
          textStyle: TextStyle(
            fontFamily: SigmaTypography.fontFamilyOverride,
            fontFamilyFallback: SigmaTypography.fontFamilyFallback,
            fontSize: 13,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.1,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(11),
          ),
          elevation: 0,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: SigmaColors.textPrimary,
          side: const BorderSide(color: SigmaColors.hairlineBorderStrong),
          textStyle: TextStyle(
            fontFamily: SigmaTypography.fontFamilyOverride,
            fontFamilyFallback: SigmaTypography.fontFamilyFallback,
            fontSize: 12.5,
            fontWeight: FontWeight.w500,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(11),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: SigmaColors.accentForest,
          textStyle: TextStyle(
            fontFamily: SigmaTypography.fontFamilyOverride,
            fontFamilyFallback: SigmaTypography.fontFamilyFallback,
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: SigmaColors.surfaceSecondary,
        selectedColor: SigmaColors.accentAcidMuted,
        side: const BorderSide(color: SigmaColors.hairlineBorder),
        labelStyle: SigmaTypography.compactMetric.copyWith(fontSize: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      navigationRailTheme: const NavigationRailThemeData(
        backgroundColor: SigmaColors.canvasDesktop,
        indicatorColor: SigmaColors.accentAcidMuted,
        selectedIconTheme: IconThemeData(color: SigmaColors.accentAcid, size: 22),
        unselectedIconTheme: IconThemeData(
          color: SigmaColors.textSecondary,
          size: 21,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: SigmaColors.surfacePrimary,
        indicatorColor: SigmaColors.accentAcidMuted,
        elevation: 0,
        height: 64,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 11,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected
                ? SigmaColors.accentAcid
                : SigmaColors.textSecondary,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            size: 21,
            color: selected
                ? SigmaColors.accentAcid
                : SigmaColors.textSecondary,
          );
        }),
      ),
      scrollbarTheme: ScrollbarThemeData(
        thumbColor: WidgetStateProperty.all(const Color(0x33FFFFFF)),
        radius: const Radius.circular(8),
        thickness: WidgetStateProperty.all(5),
      ),
    );
  }
}
