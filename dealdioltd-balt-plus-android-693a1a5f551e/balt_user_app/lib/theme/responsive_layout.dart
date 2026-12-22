import 'package:flutter/material.dart';

/// Responsive & accessibility utilities tailored for iOS and Android phones,
/// foldables, and tablets while preserving native system font scaling.
class ResponsiveLayout {
  const ResponsiveLayout._();

  static const double compactPhoneBreakpoint = 360.0;
  static const double tabletBreakpoint = 600.0;
  static const double largeTabletBreakpoint = 900.0;

  static double screenWidth(BuildContext context) =>
      MediaQuery.sizeOf(context).width;

  static double screenHeight(BuildContext context) =>
      MediaQuery.sizeOf(context).height;

  static bool isCompactPhone(BuildContext context) =>
      screenWidth(context) < compactPhoneBreakpoint;

  static bool isTablet(BuildContext context) =>
      screenWidth(context) >= tabletBreakpoint;

  static bool isLargeTablet(BuildContext context) =>
      screenWidth(context) >= largeTabletBreakpoint;

  static bool isIOS(BuildContext context) =>
      Theme.of(context).platform == TargetPlatform.iOS;

  /// Active system text scale factor (reads native iOS Dynamic Type / Android
  /// Display & Font Size scaling without ever overriding [TextScaler]).
  ///
  /// Use for growing fixed-height strips/bars proportionally so text widgets
  /// never clip or overflow at 1.3x–2.0x accessibility sizes.
  static double textScaleFactor(
    BuildContext context, {
    double minScale = 1.0,
    double maxScale = 2.0,
  }) {
    final scaled = MediaQuery.textScalerOf(context).scale(14.0) / 14.0;
    if (!scaled.isFinite || scaled < minScale) return minScale;
    return scaled > maxScale ? maxScale : scaled;
  }

  /// Adds extra vertical breathing room proportional to the active system font
  /// scale (0 extra at 1.0x, smoothly expanding for larger system font sizes).
  static double scaledHeight(
    BuildContext context,
    double baseHeight, {
    double growthPerScaleStep = 24.0,
    double maxScale = 2.0,
  }) {
    final scale = textScaleFactor(context, maxScale: maxScale);
    return baseHeight + (scale - 1.0) * growthPerScaleStep;
  }

  /// Adaptive horizontal screen margin across compact iOS/Android phones and tablets.
  static double horizontalPadding(BuildContext context) {
    final w = screenWidth(context);
    if (w < compactPhoneBreakpoint) return 12.0;
    if (w >= largeTabletBreakpoint) return 28.0;
    if (w >= tabletBreakpoint) return 22.0;
    return 16.0;
  }

  /// Adaptive grid column count for reels/posts/saved grids across devices.
  static int gridColumns(
    BuildContext context, {
    int phone = 3,
    int tablet = 4,
    int largeTablet = 6,
  }) {
    final w = screenWidth(context);
    if (w >= largeTabletBreakpoint) return largeTablet;
    if (w >= tabletBreakpoint) return tablet;
    return phone;
  }

  /// Adaptive max width for feed cards, forms, and floating navigation pills on
  /// wide tablets while remaining edge-to-edge on iOS & Android phones.
  static double maxFeedWidth(BuildContext context) =>
      isTablet(context) ? 620.0 : double.infinity;

  /// Platform-native scroll physics (bouncing on iOS, clamping/adaptive on Android).
  static ScrollPhysics scrollPhysics(
    BuildContext context, {
    bool alwaysScrollable = false,
  }) {
    final base = isIOS(context)
        ? const BouncingScrollPhysics()
        : const ClampingScrollPhysics();
    return alwaysScrollable
        ? AlwaysScrollableScrollPhysics(parent: base)
        : base;
  }
}

/// Centers content on wide tablets while staying full-width on iOS/Android phones.
class ResponsiveConstrainedBody extends StatelessWidget {
  const ResponsiveConstrainedBody({
    super.key,
    required this.child,
    this.maxWidth = 620.0,
  });

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    if (!ResponsiveLayout.isTablet(context)) return child;
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}
