import 'package:flutter/foundation.dart';

/// Platform capability flags separating Desktop (macOS / Linux) from Mobile (Android).
class PlatformCapabilities {
  const PlatformCapabilities({
    required this.isDesktop,
    required this.supportsSidecar,
    required this.supportsAiCoach,
    required this.usesMobileMirror,
  });

  final bool isDesktop;
  final bool supportsSidecar;
  final bool supportsAiCoach;
  final bool usesMobileMirror;

  factory PlatformCapabilities.detect({TargetPlatform? platformOverride}) {
    final platform = platformOverride ?? defaultTargetPlatform;
    final desktop =
        platform == TargetPlatform.macOS ||
        platform == TargetPlatform.linux ||
        platform == TargetPlatform.windows;
    return PlatformCapabilities(
      isDesktop: desktop,
      supportsSidecar: desktop,
      supportsAiCoach: desktop || platform == TargetPlatform.android,
      usesMobileMirror: !desktop,
    );
  }
}
