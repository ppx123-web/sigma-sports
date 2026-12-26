import 'package:material_ui/material_ui.dart';

import 'sigma_colors.dart';

/// Typography helpers enforcing Tabular Figures across all numeric sports metrics.
abstract final class SigmaTypography {
  static const List<FontFeature> tabular = <FontFeature>[
    FontFeature.tabularFigures(),
  ];

  /// Optional font override (left `null` in production to use native OS fonts:
  /// SF Pro + PingFang SC on macOS, Roboto + Noto Sans CJK on Android/Linux).
  static String? fontFamilyOverride;

  /// Optional CJK/symbol fallback chain.
  static List<String>? fontFamilyFallback;

  static TextStyle get heroMetric => TextStyle(
        fontFamily: fontFamilyOverride,
        fontFamilyFallback: fontFamilyFallback,
        fontSize: 30,
        height: 1.1,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.6,
        color: SigmaColors.textPrimary,
        fontFeatures: tabular,
      );

  static TextStyle get heroMetricLarge => TextStyle(
        fontFamily: fontFamilyOverride,
        fontFamilyFallback: fontFamilyFallback,
        fontSize: 34,
        height: 1.08,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.8,
        color: SigmaColors.textPrimary,
        fontFeatures: tabular,
      );

  static TextStyle get cardMetric => TextStyle(
        fontFamily: fontFamilyOverride,
        fontFamilyFallback: fontFamilyFallback,
        fontSize: 20,
        height: 1.15,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.3,
        color: SigmaColors.textPrimary,
        fontFeatures: tabular,
      );

  static TextStyle get compactMetric => TextStyle(
        fontFamily: fontFamilyOverride,
        fontFamilyFallback: fontFamilyFallback,
        fontSize: 13,
        height: 1.2,
        fontWeight: FontWeight.w600,
        color: SigmaColors.textPrimary,
        fontFeatures: tabular,
      );

  static TextStyle get tableNumber => TextStyle(
        fontFamily: fontFamilyOverride,
        fontFamilyFallback: fontFamilyFallback,
        fontSize: 12.5,
        height: 1.25,
        fontWeight: FontWeight.w500,
        color: SigmaColors.textPrimary,
        fontFeatures: tabular,
      );

  static TextStyle get microLabel => TextStyle(
        fontFamily: fontFamilyOverride,
        fontFamilyFallback: fontFamilyFallback,
        fontSize: 11,
        height: 1.2,
        fontWeight: FontWeight.w500,
        letterSpacing: 0.8,
        color: SigmaColors.textSecondary,
      );

  static TextStyle get pageTitle => TextStyle(
        fontFamily: fontFamilyOverride,
        fontFamilyFallback: fontFamilyFallback,
        fontSize: 18,
        height: 1.25,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.2,
        color: SigmaColors.textPrimary,
      );

  static TextStyle get sectionTitle => TextStyle(
        fontFamily: fontFamilyOverride,
        fontFamilyFallback: fontFamilyFallback,
        fontSize: 14,
        height: 1.3,
        fontWeight: FontWeight.w600,
        color: SigmaColors.textPrimary,
      );

  static TextStyle get body => TextStyle(
        fontFamily: fontFamilyOverride,
        fontFamilyFallback: fontFamilyFallback,
        fontSize: 13.5,
        height: 1.5,
        fontWeight: FontWeight.w400,
        color: SigmaColors.textPrimary,
      );

  static TextStyle get bodySecondary => TextStyle(
        fontFamily: fontFamilyOverride,
        fontFamilyFallback: fontFamilyFallback,
        fontSize: 12.5,
        height: 1.45,
        fontWeight: FontWeight.w400,
        color: SigmaColors.textSecondary,
      );

  static TextStyle get caption => TextStyle(
        fontFamily: fontFamilyOverride,
        fontFamilyFallback: fontFamilyFallback,
        fontSize: 11.5,
        height: 1.3,
        fontWeight: FontWeight.w400,
        color: SigmaColors.textMuted,
        fontFeatures: tabular,
      );
}

/// Preserve metric font features and weight when changing contrast.
extension SigmaTextStyles on SigmaPalette {
  TextStyle get heroMetric =>
      SigmaTypography.heroMetric.copyWith(color: textPrimary);
  TextStyle get heroMetricLarge =>
      SigmaTypography.heroMetricLarge.copyWith(color: textPrimary);
  TextStyle get cardMetric =>
      SigmaTypography.cardMetric.copyWith(color: textPrimary);
  TextStyle get compactMetric =>
      SigmaTypography.compactMetric.copyWith(color: textPrimary);
  TextStyle get tableNumber =>
      SigmaTypography.tableNumber.copyWith(color: textPrimary);
  TextStyle get microLabel =>
      SigmaTypography.microLabel.copyWith(color: textSecondary);
  TextStyle get pageTitle =>
      SigmaTypography.pageTitle.copyWith(color: textPrimary);
  TextStyle get sectionTitle =>
      SigmaTypography.sectionTitle.copyWith(color: textPrimary);
  TextStyle get body => SigmaTypography.body.copyWith(color: textPrimary);
  TextStyle get bodySecondary =>
      SigmaTypography.bodySecondary.copyWith(color: textSecondary);
  TextStyle get caption => SigmaTypography.caption.copyWith(color: textMuted);
}
