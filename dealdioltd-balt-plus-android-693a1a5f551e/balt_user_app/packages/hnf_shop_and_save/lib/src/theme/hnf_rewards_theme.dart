import 'package:flutter/material.dart';

import '../models/app_config.dart';

/// Bundled offline typeface for the HNF design system (weights 400–700).
const String kHnfFontFamily = 'Inter';
const String kHnfFontPackage = 'hnf_shop_and_save';

/// Package-qualified font family so bundled `Inter` resolves automatically
/// inside any host app embedding `hnf_shop_and_save` with no duplicate assets.
const String kHnfResolvedFontFamily = 'packages/hnf_shop_and_save/Inter';

/// Resolves a configured font family to the bundled offline `Inter` family.
String resolveHnfFontFamily(String? configured) {
  final clean = configured?.trim().toLowerCase() ?? '';
  if (clean.isEmpty || clean == 'inter') return kHnfResolvedFontFamily;
  // Only Inter (400, 500, 600, 700) is bundled offline; keep rendering consistent.
  return kHnfResolvedFontFamily;
}

/// Returns the active system text scale factor (at least `1.0`, capped at
/// [maxScale] for fixed-height shelf geometry while `Text` widgets still honor
/// the full native `MediaQuery.textScalerOf(context)`).
double hnfTextScale(BuildContext context, {double maxScale = 2.0}) {
  final scaled = MediaQuery.textScalerOf(context).scale(14.0) / 14.0;
  if (!scaled.isFinite || scaled < 1.0) return 1.0;
  return scaled > maxScale ? maxScale : scaled;
}

/// Semantic and tenant-configurable design tokens for the Shop & Save module.
///
/// Matches the clean white-canvas visual reference with dynamic tenant accent,
/// tinted location pill, gradient hero banner, gold CTA, and green cashback pills.
@immutable
class HnfRewardsColors extends ThemeExtension<HnfRewardsColors> {
  const HnfRewardsColors({
    required this.primary,
    required this.primaryDark,
    required this.primaryBright,
    required this.primaryTint,
    required this.primaryBorderTint,
    this.surface = const Color(0xFFFFFFFF),
    this.surfaceMuted = const Color(0xFFF4F5F7),
    this.surfaceSubtle = const Color(0xFFF9FAFB),
    this.border = const Color(0xFFECEEF2),
    this.borderStrong = const Color(0xFFDCE0E6),
    this.ink = const Color(0xFF111827),
    this.inkSecondary = const Color(0xFF374151),
    this.inkMuted = const Color(0xFF6B7280),
    this.cashbackGreen = const Color(0xFF0A8A3E),
    this.cashbackMint = const Color(0xFFE6F9EE),
    this.ctaGold = const Color(0xFFFFC642),
    this.ctaGoldHighlight = const Color(0xFFFFB800),
    this.ratingAmber = const Color(0xFFF59E0B),
    this.warningAmber = const Color(0xFFD97706),
    this.warningBg = const Color(0xFFFEF3C7),
    this.dangerRed = const Color(0xFFDC2626),
    this.dangerBg = const Color(0xFFFEE2E2),
  });

  factory HnfRewardsColors.fromPrimary(
    Color primary, {
    Color? primaryDark,
    Color? primaryBright,
    Color? secondary,
    Color? accent,
    Color? surface,
    Color? ink,
  }) {
    final hsl = HSLColor.fromColor(primary);
    final dark = primaryDark ??
        hsl.withLightness((hsl.lightness - 0.14).clamp(0.10, 0.36)).toColor();
    final bright = primaryBright ??
        hsl.withLightness((hsl.lightness + 0.08).clamp(0.32, 0.62)).toColor();
    final baseSurface = surface ?? const Color(0xFFFFFFFF);
    final baseInk = ink ?? const Color(0xFF111827);
    final baseAccent = accent ?? const Color(0xFF0A8A3E);
    return HnfRewardsColors(
      primary: primary,
      primaryDark: dark,
      primaryBright: bright,
      primaryTint: secondary ??
          Color.alphaBlend(primary.withValues(alpha: 0.06), baseSurface),
      primaryBorderTint:
          Color.alphaBlend(primary.withValues(alpha: 0.14), baseSurface),
      surface: baseSurface,
      surfaceMuted: surface == null
          ? const Color(0xFFF4F5F7)
          : Color.alphaBlend(baseInk.withValues(alpha: 0.045), baseSurface),
      surfaceSubtle: surface == null
          ? const Color(0xFFF9FAFB)
          : Color.alphaBlend(baseInk.withValues(alpha: 0.025), baseSurface),
      ink: baseInk,
      inkSecondary: ink == null
          ? const Color(0xFF374151)
          : Color.alphaBlend(baseSurface.withValues(alpha: 0.22), baseInk),
      inkMuted: ink == null
          ? const Color(0xFF6B7280)
          : Color.alphaBlend(baseSurface.withValues(alpha: 0.45), baseInk),
      cashbackGreen: baseAccent,
      cashbackMint: accent == null
          ? const Color(0xFFE6F9EE)
          : Color.alphaBlend(baseAccent.withValues(alpha: 0.11), baseSurface),
    );
  }

  factory HnfRewardsColors.fromConfig(HnfAppConfig cfg) {
    return HnfRewardsColors.fromPrimary(
      cfg.primaryColor,
      primaryDark: cfg.primaryDarkColor,
      primaryBright: cfg.primaryBrightColor,
      secondary: cfg.secondaryColor,
      accent: cfg.accentColor,
      surface: cfg.surfaceColor,
      ink: cfg.textColor,
    );
  }

  final Color primary;
  final Color primaryDark;
  final Color primaryBright;
  final Color primaryTint;
  final Color primaryBorderTint;
  final Color surface;
  final Color surfaceMuted;
  final Color surfaceSubtle;
  final Color border;
  final Color borderStrong;
  final Color ink;
  final Color inkSecondary;
  final Color inkMuted;
  final Color cashbackGreen;
  final Color cashbackMint;
  final Color ctaGold;
  final Color ctaGoldHighlight;
  final Color ratingAmber;
  final Color warningAmber;
  final Color warningBg;
  final Color dangerRed;
  final Color dangerBg;

  LinearGradient get heroGradient => LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: [primaryDark, primary, primaryBright],
        stops: const [0.0, 0.55, 1.0],
      );

  static HnfRewardsColors of(BuildContext context) {
    return Theme.of(context).extension<HnfRewardsColors>() ??
        HnfRewardsColors.fromPrimary(const Color(0xFFC8001A));
  }

  @override
  HnfRewardsColors copyWith({
    Color? primary,
    Color? primaryDark,
    Color? primaryBright,
    Color? primaryTint,
    Color? primaryBorderTint,
    Color? surface,
    Color? ink,
    Color? cashbackGreen,
    Color? cashbackMint,
  }) {
    return HnfRewardsColors(
      primary: primary ?? this.primary,
      primaryDark: primaryDark ?? this.primaryDark,
      primaryBright: primaryBright ?? this.primaryBright,
      primaryTint: primaryTint ?? this.primaryTint,
      primaryBorderTint: primaryBorderTint ?? this.primaryBorderTint,
      surface: surface ?? this.surface,
      surfaceMuted: surfaceMuted,
      surfaceSubtle: surfaceSubtle,
      border: border,
      borderStrong: borderStrong,
      ink: ink ?? this.ink,
      inkSecondary: inkSecondary,
      inkMuted: inkMuted,
      cashbackGreen: cashbackGreen ?? this.cashbackGreen,
      cashbackMint: cashbackMint ?? this.cashbackMint,
    );
  }

  @override
  HnfRewardsColors lerp(ThemeExtension<HnfRewardsColors>? other, double t) {
    if (other is! HnfRewardsColors) return this;
    return HnfRewardsColors(
      primary: Color.lerp(primary, other.primary, t) ?? primary,
      primaryDark: Color.lerp(primaryDark, other.primaryDark, t) ?? primaryDark,
      primaryBright:
          Color.lerp(primaryBright, other.primaryBright, t) ?? primaryBright,
      primaryTint: Color.lerp(primaryTint, other.primaryTint, t) ?? primaryTint,
      primaryBorderTint:
          Color.lerp(primaryBorderTint, other.primaryBorderTint, t) ??
              primaryBorderTint,
      surface: Color.lerp(surface, other.surface, t) ?? surface,
      surfaceMuted:
          Color.lerp(surfaceMuted, other.surfaceMuted, t) ?? surfaceMuted,
      surfaceSubtle:
          Color.lerp(surfaceSubtle, other.surfaceSubtle, t) ?? surfaceSubtle,
      ink: Color.lerp(ink, other.ink, t) ?? ink,
      inkSecondary:
          Color.lerp(inkSecondary, other.inkSecondary, t) ?? inkSecondary,
      inkMuted: Color.lerp(inkMuted, other.inkMuted, t) ?? inkMuted,
      cashbackGreen:
          Color.lerp(cashbackGreen, other.cashbackGreen, t) ?? cashbackGreen,
      cashbackMint:
          Color.lerp(cashbackMint, other.cashbackMint, t) ?? cashbackMint,
    );
  }
}

/// Material 3 typography scale strictly using bundled `Inter` weights
/// (`400`, `500`, `600`, `700`).
TextTheme buildHnfTextTheme(
  Color ink,
  Color inkMuted, {
  String fontFamily = kHnfResolvedFontFamily,
}) {
  const fallback = [kHnfFontFamily];
  TextStyle s(
    double size,
    FontWeight weight, {
    double? height,
    double? letterSpacing,
    Color? color,
  }) =>
      TextStyle(
        fontFamily: fontFamily,
        fontFamilyFallback: fallback,
        fontSize: size,
        fontWeight: weight,
        height: height,
        letterSpacing: letterSpacing,
        color: color ?? ink,
      );

  final base = Typography.material2021().black.apply(
        fontFamily: fontFamily,
        fontFamilyFallback: fallback,
        bodyColor: ink,
        displayColor: ink,
      );
  return base.copyWith(
    displaySmall: s(28, FontWeight.w700, height: 1.2, letterSpacing: -0.5),
    headlineMedium: s(24, FontWeight.w700, height: 1.22, letterSpacing: -0.4),
    headlineSmall: s(20, FontWeight.w700, height: 1.25, letterSpacing: -0.3),
    titleLarge: s(18, FontWeight.w700, height: 1.28, letterSpacing: -0.25),
    titleMedium: s(16, FontWeight.w600, height: 1.3, letterSpacing: -0.15),
    titleSmall: s(14, FontWeight.w600, height: 1.3, letterSpacing: -0.1),
    bodyLarge: s(16, FontWeight.w400, height: 1.45),
    bodyMedium: s(14, FontWeight.w400, height: 1.45),
    bodySmall: s(12, FontWeight.w400, height: 1.4, color: inkMuted),
    labelLarge: s(14, FontWeight.w600, height: 1.25),
    labelMedium: s(12, FontWeight.w500, height: 1.25),
    labelSmall: s(11, FontWeight.w500, height: 1.2),
  );
}

ThemeData buildHnfRewardsThemeFromConfig(HnfAppConfig cfg) {
  return buildHnfRewardsTheme(
    HnfRewardsColors.fromConfig(cfg),
    fontFamily: cfg.fontFamily,
  );
}

ThemeData buildHnfRewardsTheme(
  HnfRewardsColors colors, {
  String? fontFamily,
}) {
  final resolvedFont = resolveHnfFontFamily(fontFamily);
  const fallback = [kHnfFontFamily];
  final brightness = ThemeData.estimateBrightnessForColor(colors.surface);
  final scheme = ColorScheme.fromSeed(
    seedColor: colors.primary,
    primary: colors.primary,
    secondary: colors.cashbackGreen,
    surface: colors.surface,
    brightness: brightness,
  );
  final textTheme = buildHnfTextTheme(
    colors.ink,
    colors.inkMuted,
    fontFamily: resolvedFont,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    visualDensity: VisualDensity.adaptivePlatformDensity,
    fontFamily: resolvedFont,
    fontFamilyFallback: fallback,
    textTheme: textTheme,
    primaryTextTheme: textTheme,
    scaffoldBackgroundColor: colors.surface,
    extensions: [colors],
    appBarTheme: AppBarTheme(
      backgroundColor: colors.surface,
      foregroundColor: colors.ink,
      elevation: 0,
      scrolledUnderElevation: 0.5,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontFamily: resolvedFont,
        fontFamilyFallback: fallback,
        color: colors.ink,
        fontSize: 17,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.2,
      ),
    ),
    dividerTheme: DividerThemeData(
      color: colors.border,
      thickness: 1,
      space: 1,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: colors.surfaceMuted,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: colors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: colors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: colors.primary, width: 1.5),
      ),
      hintStyle: TextStyle(
        fontFamily: resolvedFont,
        fontFamilyFallback: fallback,
        color: colors.inkMuted,
        fontSize: 14,
        fontWeight: FontWeight.w400,
      ),
      labelStyle: TextStyle(
        fontFamily: resolvedFont,
        fontFamilyFallback: fallback,
        color: colors.inkMuted,
        fontSize: 13,
        fontWeight: FontWeight.w500,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: colors.primary,
        foregroundColor: Colors.white,
        minimumSize: const Size(double.infinity, 50),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: TextStyle(
          fontFamily: resolvedFont,
          fontFamilyFallback: fallback,
          fontSize: 15,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: colors.ink,
        side: BorderSide(color: colors.borderStrong),
        minimumSize: const Size(double.infinity, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: TextStyle(
          fontFamily: resolvedFont,
          fontFamilyFallback: fallback,
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: colors.primary,
        textStyle: TextStyle(
          fontFamily: resolvedFont,
          fontFamilyFallback: fallback,
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    chipTheme: ChipThemeData(
      labelStyle: TextStyle(
        fontFamily: resolvedFont,
        fontFamilyFallback: fallback,
        fontSize: 12,
        fontWeight: FontWeight.w500,
        color: colors.inkSecondary,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: colors.surface,
      indicatorColor: colors.primaryTint,
      surfaceTintColor: Colors.transparent,
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return TextStyle(
          fontFamily: resolvedFont,
          fontFamilyFallback: fallback,
          fontSize: 12,
          fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
          color: selected ? colors.primary : colors.inkSecondary,
        );
      }),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      contentTextStyle: TextStyle(
        fontFamily: resolvedFont,
        fontFamilyFallback: fallback,
        fontSize: 13.5,
        fontWeight: FontWeight.w500,
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: colors.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      titleTextStyle: TextStyle(
        fontFamily: resolvedFont,
        fontFamilyFallback: fallback,
        fontSize: 18,
        fontWeight: FontWeight.w700,
        color: colors.ink,
      ),
      contentTextStyle: TextStyle(
        fontFamily: resolvedFont,
        fontFamilyFallback: fallback,
        fontSize: 14,
        fontWeight: FontWeight.w400,
        color: colors.inkSecondary,
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: colors.surface,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
    ),
  );
}
