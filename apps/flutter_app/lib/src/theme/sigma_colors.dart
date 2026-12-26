import 'package:material_ui/material_ui.dart';

/// Light appearance for both the training features and their mobile host.
/// Vivid tints are for symbols and plots. Text and solid button fills use the
/// darker companion tones for contrast against grouped backgrounds.
abstract final class SigmaLight {
  static const canvas = Color(0xfff2f2f7);
  static const group = Color(0xffffffff);
  static const fill = Color(0xffededf2);
  static const separator = Color(0xffdcdce1);
  static const label = Color(0xff101014);
  static const secondaryLabel = Color(0xff606069);
  static const action = Color(0xff005cc8);
  static const blue = Color(0xff0088ff);
  static const indigo = Color(0xff6155f5);
  static const violet = Color(0xff5941c6);
  static const red = Color(0xffbd1835);
  static const heart = Color(0xffff2d55);
  static const orange = Color(0xffff8d28);
  static const green = Color(0xff34c759);
  static const run = Color(0xff087143);
  static const ride = Color(0xffa24500);
}

/// Sigma Dark-First design system color tokens.
///
/// Follows the minimalist, restrained dark aesthetic inspired by Sigma (sigma.run)
/// paired with Intervals.icu zone and fitness semantics.
abstract final class SigmaColors {
  // Canvas backgrounds
  static const Color canvasDesktop = Color(0xFF0B0E0D);
  static const Color canvasMobile = Color(0xFF080A09);

  // Layered charcoal surfaces
  static const Color surfacePrimary = Color(0xFF131816);
  static const Color surfaceSecondary = Color(0xFF1A211E);
  static const Color surfaceElevated = Color(0xFF202925);

  // Hairline border: 1px solid rgba(255, 255, 255, 0.06)
  static const Color hairlineBorder = Color(0x0FFFFFFF);
  static const Color hairlineBorderStrong = Color(0x1EFFFFFF);

  // Restrained Sigma accents
  static const Color accentAcid = Color(0xFFB8F25A);
  static const Color accentForest = Color(0xFF34D399);
  static const Color accentAcidMuted = Color(0x26B8F25A);
  static const Color accentForestMuted = Color(0x2434D399);

  // Text hierarchy
  static const Color textPrimary = Color(0xFFF4F7F5);
  static const Color textSecondary = Color(0xFF8E9B94);
  static const Color textMuted = Color(0xFF55615B);

  // Intervals.icu Z1~Z7 low-saturation instrument palette
  static const Color zone1 = Color(0xFF64748B); // Recovery
  static const Color zone2 = Color(0xFF38BDF8); // Aerobic Endurance
  static const Color zone3 = Color(0xFF4ADE80); // Tempo
  static const Color zone4 = Color(0xFFFACC15); // Threshold
  static const Color zone5 = Color(0xFFFB923C); // VO2 Max
  static const Color zone6 = Color(0xFFF87171); // Anaerobic
  static const Color zone7 = Color(0xFFF87171); // Neuromuscular (Z6/Z7 paired)

  // Form (TSB) & status semantic colors
  static const Color statusFatigue = Color(0xFFF87171);
  static const Color statusOptimal = Color(0xFF4ADE80);
  static const Color statusRecovery = Color(0xFF38BDF8);
  static const Color statusWarning = Color(0xFFFACC15);

  // Chart curve accents
  static const Color chartPower = Color(0xFFFACC15);
  static const Color chartHeartRate = Color(0xFFF87171);
  static const Color chartPace = Color(0xFF38BDF8);
  static const Color chartCadence = Color(0xFF34D399);
  static const Color chartAltitude = Color(0xFF64748B);

  static Color canvasFor(TargetPlatform platform) {
    switch (platform) {
      case TargetPlatform.android:
      case TargetPlatform.iOS:
        return canvasMobile;
      case TargetPlatform.macOS:
      case TargetPlatform.linux:
      case TargetPlatform.windows:
      case TargetPlatform.fuchsia:
        return canvasDesktop;
    }
  }

  static Color tsbColor(double tsb) {
    if (tsb < -20) return statusFatigue;
    if (tsb >= -10 && tsb <= 15) return statusOptimal;
    if (tsb > 15) return statusRecovery;
    return statusWarning;
  }
}

/// Resolve sports-specific roles at the widget boundary. Painters receive
/// the resolved palette so they can repaint without retaining a BuildContext.
extension SigmaAppearance on BuildContext {
  SigmaPalette get sigma => Theme.of(this).brightness == Brightness.light
      ? SigmaPalette.light
      : SigmaPalette.dark;
}

enum SigmaPalette {
  light,
  dark;

  bool get isLight => this == light;

  Color get canvasDesktop =>
      isLight ? SigmaLight.canvas : SigmaColors.canvasDesktop;
  Color get surfacePrimary =>
      isLight ? SigmaLight.group : SigmaColors.surfacePrimary;
  Color get surfaceSecondary =>
      isLight ? SigmaLight.canvas : SigmaColors.surfaceSecondary;
  Color get surfaceElevated =>
      isLight ? SigmaLight.fill : SigmaColors.surfaceElevated;
  Color get hairlineBorder =>
      isLight ? const Color(0x243c3c43) : SigmaColors.hairlineBorder;
  Color get hairlineBorderStrong =>
      isLight ? const Color(0x493c3c43) : SigmaColors.hairlineBorderStrong;
  Color get accentAcid => isLight ? SigmaLight.action : SigmaColors.accentAcid;
  Color get onAccent => isLight ? Colors.white : const Color(0xff0a100b);
  Color get accentForest =>
      isLight ? SigmaLight.violet : SigmaColors.accentForest;
  Color get accentAcidMuted =>
      isLight ? const Color(0x170088ff) : SigmaColors.accentAcidMuted;
  Color get accentForestMuted =>
      isLight ? const Color(0x166155f5) : SigmaColors.accentForestMuted;
  Color get textPrimary => isLight ? SigmaLight.label : SigmaColors.textPrimary;
  Color get textSecondary =>
      isLight ? const Color(0xff52525b) : SigmaColors.textSecondary;
  Color get textMuted =>
      isLight ? SigmaLight.secondaryLabel : const Color(0xff93a29a);

  // Model enums store the legacy dark swatch. Match by role here to keep
  // activity data and selection state independent of presentation.
  Color tone(Color swatch) {
    if (!isLight) return swatch;
    return switch (swatch) {
      SigmaColors.zone1 => const Color(0xff516279),
      SigmaColors.zone2 => SigmaLight.action,
      SigmaColors.zone3 => SigmaLight.run,
      SigmaColors.zone4 => const Color(0xff825900),
      SigmaColors.zone5 => SigmaLight.ride,
      SigmaColors.zone6 => SigmaLight.red,
      SigmaColors.accentForest => accentForest,
      _ => swatch,
    };
  }

  Color get statusFatigue => tone(SigmaColors.statusFatigue);
  Color get zone2 => tone(SigmaColors.zone2);
  Color get zone5 => tone(SigmaColors.zone5);
  Color get chartPower => tone(SigmaColors.chartPower);
  Color get chartHeartRate => tone(SigmaColors.chartHeartRate);
  Color get chartPace => tone(SigmaColors.chartPace);
  Color get chartCadence => tone(SigmaColors.chartCadence);
  Color get chartAltitude => tone(SigmaColors.chartAltitude);
  Color tsbColor(double tsb) => tone(SigmaColors.tsbColor(tsb));
}
