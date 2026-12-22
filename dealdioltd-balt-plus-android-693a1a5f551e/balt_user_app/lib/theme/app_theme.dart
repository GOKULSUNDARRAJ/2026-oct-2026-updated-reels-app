import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

/// Bundled offline typeface for RedCherry & HNF styling (weights 400, 500, 600, 700).
const String kAppFontFamily = 'Inter';

/// Clamps any [FontWeight] to the locally bundled Inter weights (`400`, `500`, `600`, `700`).
FontWeight normalizeInterWeight(FontWeight weight) {
  if (weight.value <= 400) return FontWeight.w400;
  if (weight.value <= 500) return FontWeight.w500;
  if (weight.value <= 600) return FontWeight.w600;
  return FontWeight.w700;
}

/// Parses a `#RRGGBB` or `#AARRGGBB` hex string safely.
Color? parseHexColor(dynamic raw) {
  if (raw == null) return null;
  final clean = raw.toString().trim().replaceFirst('#', '');
  if (clean.length == 6) {
    final v = int.tryParse('FF$clean', radix: 16);
    return v != null ? Color(v) : null;
  }
  if (clean.length == 8) {
    final v = int.tryParse(clean, radix: 16);
    return v != null ? Color(v) : null;
  }
  return null;
}

String colorToHex(Color color) {
  final rgb = color.toARGB32() & 0x00FFFFFF;
  return '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
}

/// Super Admin configurable theme payload synced from `/api/monetization/config`.
@immutable
class AppThemeConfig {
  const AppThemeConfig({
    this.preset = 'redcherry_hnf',
    this.mode = ThemeMode.light,
    this.primaryColor = const Color(0xFFEF0028),
    this.secondaryColor = const Color(0xFFFFF1F3),
    this.accentColor = const Color(0xFF0A8A3E),
    this.surfaceColor = const Color(0xFFFFFFFF),
    this.textColor = const Color(0xFF111827),
    this.cardRadius = 16.0,
    this.fontFamily = kAppFontFamily,
    this.updatedAt,
  });

  final String preset;
  final ThemeMode mode;
  final Color primaryColor;
  final Color secondaryColor;
  final Color accentColor;
  final Color surfaceColor;
  final Color textColor;
  final double cardRadius;
  final String fontFamily;
  final String? updatedAt;

  static const AppThemeConfig defaults = AppThemeConfig();

  static ThemeMode _parseMode(dynamic raw) {
    final s = (raw ?? 'light').toString().trim().toLowerCase();
    if (s == 'dark') return ThemeMode.dark;
    if (s == 'system') return ThemeMode.system;
    return ThemeMode.light;
  }

  static String _modeToString(ThemeMode mode) {
    switch (mode) {
      case ThemeMode.dark:
        return 'dark';
      case ThemeMode.system:
        return 'system';
      case ThemeMode.light:
        return 'light';
    }
  }

  factory AppThemeConfig.fromJson(Map<String, dynamic> json) {
    final rawRadius = (json['cardRadius'] ?? json['theme_card_radius']);
    final parsedRadius = rawRadius is num
        ? rawRadius.toDouble()
        : double.tryParse(rawRadius?.toString() ?? '') ?? 16.0;

    return AppThemeConfig(
      preset: (json['preset'] ?? json['theme_preset'] ?? 'redcherry_hnf')
          .toString()
          .trim(),
      mode: _parseMode(json['mode'] ?? json['theme_mode']),
      primaryColor:
          parseHexColor(json['primaryColor'] ?? json['theme_primary_color']) ??
              defaults.primaryColor,
      secondaryColor: parseHexColor(
              json['secondaryColor'] ?? json['theme_secondary_color']) ??
          defaults.secondaryColor,
      accentColor:
          parseHexColor(json['accentColor'] ?? json['theme_accent_color']) ??
              defaults.accentColor,
      surfaceColor:
          parseHexColor(json['surfaceColor'] ?? json['theme_surface_color']) ??
              defaults.surfaceColor,
      textColor: parseHexColor(json['textColor'] ?? json['theme_text_color']) ??
          defaults.textColor,
      cardRadius: parsedRadius.clamp(8.0, 28.0),
      fontFamily: kAppFontFamily,
      updatedAt: (json['updatedAt'] ?? json['updated_at'])?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'preset': preset,
        'mode': _modeToString(mode),
        'primaryColor': colorToHex(primaryColor),
        'secondaryColor': colorToHex(secondaryColor),
        'accentColor': colorToHex(accentColor),
        'surfaceColor': colorToHex(surfaceColor),
        'textColor': colorToHex(textColor),
        'cardRadius': cardRadius.round(),
        'fontFamily': kAppFontFamily,
        if (updatedAt != null) 'updatedAt': updatedAt,
      };

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AppThemeConfig &&
        other.preset == preset &&
        other.mode == mode &&
        other.primaryColor == primaryColor &&
        other.secondaryColor == secondaryColor &&
        other.accentColor == accentColor &&
        other.surfaceColor == surfaceColor &&
        other.textColor == textColor &&
        other.cardRadius == cardRadius &&
        other.fontFamily == fontFamily;
  }

  @override
  int get hashCode => Object.hash(
        preset,
        mode,
        primaryColor,
        secondaryColor,
        accentColor,
        surfaceColor,
        textColor,
        cardRadius,
        fontFamily,
      );
}

/// Custom HNF Material 3 semantic color & geometry tokens for RedCherry.
///
/// Mirrors `HnfRewardsColors` in `hnf_shop_and_save` so the host Reels app and
/// embedded HNF Rewards module share one cohesive visual design language.
@immutable
class HnfAppColors extends ThemeExtension<HnfAppColors> {
  const HnfAppColors({
    required this.primary,
    required this.primaryDark,
    required this.primaryBright,
    required this.primaryTint,
    required this.primaryBorderTint,
    required this.surface,
    required this.surfaceCard,
    required this.surfaceMuted,
    required this.surfaceSubtle,
    required this.border,
    required this.borderStrong,
    required this.ink,
    required this.inkSecondary,
    required this.inkMuted,
    required this.accent,
    required this.accentTint,
    this.ctaGold = const Color(0xFFFFC642),
    this.ctaGoldHighlight = const Color(0xFFFFB800),
    this.warningAmber = const Color(0xFFD97706),
    this.dangerRed = const Color(0xFFDC2626),
    this.cardRadius = 16.0,
  });

  factory HnfAppColors.fromConfig(
    AppThemeConfig cfg, {
    required Brightness brightness,
  }) {
    final hsl = HSLColor.fromColor(cfg.primaryColor);
    final primaryDark =
        hsl.withLightness((hsl.lightness - 0.14).clamp(0.10, 0.36)).toColor();
    final primaryBright =
        hsl.withLightness((hsl.lightness + 0.08).clamp(0.32, 0.62)).toColor();

    if (brightness == Brightness.dark) {
      final darkSurface =
          ThemeData.estimateBrightnessForColor(cfg.surfaceColor) ==
                  Brightness.dark
              ? cfg.surfaceColor
              : const Color(0xFF0F1117);
      const darkCard = Color(0xFF181B24);
      const darkMuted = Color(0xFF222634);
      const darkSubtle = Color(0xFF141720);
      const darkInk = Color(0xFFF8FAFC);
      return HnfAppColors(
        primary: cfg.primaryColor,
        primaryDark: primaryDark,
        primaryBright: primaryBright,
        primaryTint:
            Color.alphaBlend(cfg.primaryColor.withValues(alpha: 0.18), darkCard),
        primaryBorderTint:
            Color.alphaBlend(cfg.primaryColor.withValues(alpha: 0.34), darkCard),
        surface: darkSurface,
        surfaceCard: darkCard,
        surfaceMuted: darkMuted,
        surfaceSubtle: darkSubtle,
        border: const Color(0xFF2A2F3D),
        borderStrong: const Color(0xFF3B4254),
        ink: darkInk,
        inkSecondary: const Color(0xFFCBD5E1),
        inkMuted: const Color(0xFF94A3B8),
        accent: cfg.accentColor,
        accentTint:
            Color.alphaBlend(cfg.accentColor.withValues(alpha: 0.18), darkCard),
        cardRadius: cfg.cardRadius,
      );
    }

    final lightSurface =
        ThemeData.estimateBrightnessForColor(cfg.surfaceColor) ==
                Brightness.light
            ? cfg.surfaceColor
            : const Color(0xFFFFFFFF);
    final lightInk =
        ThemeData.estimateBrightnessForColor(cfg.textColor) == Brightness.dark
            ? cfg.textColor
            : const Color(0xFF111827);
    final isDefaultWhite = lightSurface.toARGB32() == 0xFFFFFFFF;
    final isDefaultInk = lightInk.toARGB32() == 0xFF111827;

    return HnfAppColors(
      primary: cfg.primaryColor,
      primaryDark: primaryDark,
      primaryBright: primaryBright,
      primaryTint: ThemeData.estimateBrightnessForColor(cfg.secondaryColor) ==
              Brightness.light
          ? cfg.secondaryColor
          : Color.alphaBlend(
              cfg.primaryColor.withValues(alpha: 0.08),
              lightSurface,
            ),
      primaryBorderTint: Color.alphaBlend(
        cfg.primaryColor.withValues(alpha: 0.18),
        lightSurface,
      ),
      surface: lightSurface,
      surfaceCard: const Color(0xFFFFFFFF),
      surfaceMuted: isDefaultWhite
          ? const Color(0xFFF4F5F7)
          : Color.alphaBlend(lightInk.withValues(alpha: 0.045), lightSurface),
      surfaceSubtle: isDefaultWhite
          ? const Color(0xFFF9FAFB)
          : Color.alphaBlend(lightInk.withValues(alpha: 0.025), lightSurface),
      border: const Color(0xFFECEEF2),
      borderStrong: const Color(0xFFDCE0E6),
      ink: lightInk,
      inkSecondary: isDefaultInk
          ? const Color(0xFF374151)
          : Color.alphaBlend(lightSurface.withValues(alpha: 0.22), lightInk),
      inkMuted: isDefaultInk
          ? const Color(0xFF6B7280)
          : Color.alphaBlend(lightSurface.withValues(alpha: 0.45), lightInk),
      accent: cfg.accentColor,
      accentTint: Color.alphaBlend(
        cfg.accentColor.withValues(alpha: 0.11),
        lightSurface,
      ),
      cardRadius: cfg.cardRadius,
    );
  }

  final Color primary;
  final Color primaryDark;
  final Color primaryBright;
  final Color primaryTint;
  final Color primaryBorderTint;
  final Color surface;
  final Color surfaceCard;
  final Color surfaceMuted;
  final Color surfaceSubtle;
  final Color border;
  final Color borderStrong;
  final Color ink;
  final Color inkSecondary;
  final Color inkMuted;
  final Color accent;
  final Color accentTint;
  final Color ctaGold;
  final Color ctaGoldHighlight;
  final Color warningAmber;
  final Color dangerRed;
  final double cardRadius;

  LinearGradient get heroGradient => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [primaryBright, primary, primaryDark],
        stops: const [0.0, 0.52, 1.0],
      );

  static HnfAppColors of(BuildContext context) {
    final ext = Theme.of(context).extension<HnfAppColors>();
    if (ext != null) return ext;
    return HnfAppColors.fromConfig(
      AppThemeConfig.defaults,
      brightness: Theme.of(context).brightness,
    );
  }

  @override
  HnfAppColors copyWith({
    Color? primary,
    Color? primaryDark,
    Color? primaryBright,
    Color? primaryTint,
    Color? primaryBorderTint,
    Color? surface,
    Color? surfaceCard,
    Color? surfaceMuted,
    Color? surfaceSubtle,
    Color? border,
    Color? borderStrong,
    Color? ink,
    Color? inkSecondary,
    Color? inkMuted,
    Color? accent,
    Color? accentTint,
    double? cardRadius,
  }) {
    return HnfAppColors(
      primary: primary ?? this.primary,
      primaryDark: primaryDark ?? this.primaryDark,
      primaryBright: primaryBright ?? this.primaryBright,
      primaryTint: primaryTint ?? this.primaryTint,
      primaryBorderTint: primaryBorderTint ?? this.primaryBorderTint,
      surface: surface ?? this.surface,
      surfaceCard: surfaceCard ?? this.surfaceCard,
      surfaceMuted: surfaceMuted ?? this.surfaceMuted,
      surfaceSubtle: surfaceSubtle ?? this.surfaceSubtle,
      border: border ?? this.border,
      borderStrong: borderStrong ?? this.borderStrong,
      ink: ink ?? this.ink,
      inkSecondary: inkSecondary ?? this.inkSecondary,
      inkMuted: inkMuted ?? this.inkMuted,
      accent: accent ?? this.accent,
      accentTint: accentTint ?? this.accentTint,
      ctaGold: ctaGold,
      ctaGoldHighlight: ctaGoldHighlight,
      warningAmber: warningAmber,
      dangerRed: dangerRed,
      cardRadius: cardRadius ?? this.cardRadius,
    );
  }

  @override
  HnfAppColors lerp(ThemeExtension<HnfAppColors>? other, double t) {
    if (other is! HnfAppColors) return this;
    return HnfAppColors(
      primary: Color.lerp(primary, other.primary, t) ?? primary,
      primaryDark: Color.lerp(primaryDark, other.primaryDark, t) ?? primaryDark,
      primaryBright:
          Color.lerp(primaryBright, other.primaryBright, t) ?? primaryBright,
      primaryTint: Color.lerp(primaryTint, other.primaryTint, t) ?? primaryTint,
      primaryBorderTint:
          Color.lerp(primaryBorderTint, other.primaryBorderTint, t) ??
              primaryBorderTint,
      surface: Color.lerp(surface, other.surface, t) ?? surface,
      surfaceCard: Color.lerp(surfaceCard, other.surfaceCard, t) ?? surfaceCard,
      surfaceMuted:
          Color.lerp(surfaceMuted, other.surfaceMuted, t) ?? surfaceMuted,
      surfaceSubtle:
          Color.lerp(surfaceSubtle, other.surfaceSubtle, t) ?? surfaceSubtle,
      border: Color.lerp(border, other.border, t) ?? border,
      borderStrong:
          Color.lerp(borderStrong, other.borderStrong, t) ?? borderStrong,
      ink: Color.lerp(ink, other.ink, t) ?? ink,
      inkSecondary:
          Color.lerp(inkSecondary, other.inkSecondary, t) ?? inkSecondary,
      inkMuted: Color.lerp(inkMuted, other.inkMuted, t) ?? inkMuted,
      accent: Color.lerp(accent, other.accent, t) ?? accent,
      accentTint: Color.lerp(accentTint, other.accentTint, t) ?? accentTint,
      cardRadius: cardRadius + (other.cardRadius - cardRadius) * t,
    );
  }
}

/// Material 3 typography scale strictly using locally bundled `Inter` weights
/// (`400`, `500`, `600`, `700`) with full native system font scaling support.
TextTheme buildAppInterTextTheme(
  Color ink,
  Color inkMuted, {
  required Brightness brightness,
}) {
  TextStyle style(
    double size,
    FontWeight weight, {
    double? height,
    double? letterSpacing,
    Color? color,
  }) =>
      TextStyle(
        fontFamily: kAppFontFamily,
        fontSize: size,
        fontWeight: normalizeInterWeight(weight),
        height: height,
        letterSpacing: letterSpacing,
        color: color ?? ink,
      );

  final base = (brightness == Brightness.dark
          ? Typography.material2021().white
          : Typography.material2021().black)
      .apply(
    fontFamily: kAppFontFamily,
    bodyColor: ink,
    displayColor: ink,
  );

  return base.copyWith(
    displayLarge: style(36, FontWeight.w700, height: 1.15, letterSpacing: -0.7),
    displayMedium: style(32, FontWeight.w700, height: 1.18, letterSpacing: -0.6),
    displaySmall: style(28, FontWeight.w700, height: 1.2, letterSpacing: -0.5),
    headlineLarge: style(26, FontWeight.w700, height: 1.22, letterSpacing: -0.45),
    headlineMedium: style(24, FontWeight.w700, height: 1.22, letterSpacing: -0.4),
    headlineSmall: style(20, FontWeight.w700, height: 1.25, letterSpacing: -0.3),
    titleLarge: style(18, FontWeight.w700, height: 1.28, letterSpacing: -0.25),
    titleMedium: style(16, FontWeight.w600, height: 1.3, letterSpacing: -0.15),
    titleSmall: style(14, FontWeight.w600, height: 1.3, letterSpacing: -0.1),
    bodyLarge: style(16, FontWeight.w400, height: 1.45),
    bodyMedium: style(14, FontWeight.w400, height: 1.45),
    bodySmall: style(12, FontWeight.w400, height: 1.4, color: inkMuted),
    labelLarge: style(14, FontWeight.w600, height: 1.25),
    labelMedium: style(12, FontWeight.w500, height: 1.25),
    labelSmall: style(11, FontWeight.w500, height: 1.2),
  );
}

/// Builds a complete Material 3 [ThemeData] with custom HNF styling and bundled
/// offline Inter (`400`, `500`, `600`, `700`) typography.
ThemeData buildAppThemeData(
  AppThemeConfig config, {
  required Brightness brightness,
}) {
  final colors = HnfAppColors.fromConfig(config, brightness: brightness);
  final scheme = ColorScheme.fromSeed(
    seedColor: colors.primary,
    primary: colors.primary,
    onPrimary: Colors.white,
    secondary: colors.accent,
    onSecondary: Colors.white,
    surface: colors.surface,
    onSurface: colors.ink,
    error: colors.dangerRed,
    brightness: brightness,
  );
  final textTheme = buildAppInterTextTheme(
    colors.ink,
    colors.inkMuted,
    brightness: brightness,
  );
  final radius = config.cardRadius;

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    visualDensity: VisualDensity.adaptivePlatformDensity,
    fontFamily: kAppFontFamily,
    textTheme: textTheme,
    primaryTextTheme: textTheme,
    cupertinoOverrideTheme: const CupertinoThemeData(
      textTheme: CupertinoTextThemeData(
        textStyle: TextStyle(fontFamily: kAppFontFamily),
      ),
    ),
    scaffoldBackgroundColor: colors.surface,
    canvasColor: colors.surface,
    cardColor: colors.surfaceCard,
    extensions: [colors],
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: colors.primary,
      selectionColor: colors.primary.withValues(alpha: 0.32),
      selectionHandleColor: colors.primary,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: colors.primary,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: colors.surface,
      foregroundColor: colors.ink,
      elevation: 0,
      scrolledUnderElevation: 0.5,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
      iconTheme: IconThemeData(color: colors.ink),
      titleTextStyle: TextStyle(
        fontFamily: kAppFontFamily,
        color: colors.ink,
        fontSize: 18,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.25,
      ),
    ),
    cardTheme: CardThemeData(
      color: colors.surfaceCard,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radius),
        side: BorderSide(color: colors.border),
      ),
    ),
    dividerTheme: DividerThemeData(
      color: colors.border,
      thickness: 1,
      space: 1,
    ),
    inputDecorationTheme: InputDecorationTheme(
      hintStyle: TextStyle(
        fontFamily: kAppFontFamily,
        color: colors.inkMuted,
        fontSize: 14,
        fontWeight: FontWeight.w400,
      ),
      labelStyle: TextStyle(
        fontFamily: kAppFontFamily,
        color: colors.inkMuted,
        fontSize: 13,
        fontWeight: FontWeight.w500,
      ),
      floatingLabelStyle: TextStyle(
        fontFamily: kAppFontFamily,
        color: colors.primary,
        fontSize: 13,
        fontWeight: FontWeight.w600,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: colors.primary,
        foregroundColor: Colors.white,
        minimumSize: const Size(48, 48),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius * 0.85),
        ),
        textStyle: const TextStyle(
          fontFamily: kAppFontFamily,
          fontSize: 15,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: colors.primary,
        foregroundColor: Colors.white,
        elevation: 0,
        minimumSize: const Size(48, 48),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius * 0.85),
        ),
        textStyle: const TextStyle(
          fontFamily: kAppFontFamily,
          fontSize: 15,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: colors.ink,
        side: BorderSide(color: colors.borderStrong),
        minimumSize: const Size(48, 48),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius * 0.85),
        ),
        textStyle: const TextStyle(
          fontFamily: kAppFontFamily,
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: colors.primary,
        textStyle: const TextStyle(
          fontFamily: kAppFontFamily,
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: colors.surfaceMuted,
      selectedColor: colors.primaryTint,
      side: BorderSide(color: colors.border),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(999),
      ),
      labelStyle: TextStyle(
        fontFamily: kAppFontFamily,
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
          fontFamily: kAppFontFamily,
          fontSize: 12,
          fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
          color: selected ? colors.primary : colors.inkSecondary,
        );
      }),
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: colors.primary,
      unselectedLabelColor: colors.inkMuted,
      indicatorColor: colors.primary,
      labelStyle: const TextStyle(
        fontFamily: kAppFontFamily,
        fontSize: 14,
        fontWeight: FontWeight.w600,
      ),
      unselectedLabelStyle: const TextStyle(
        fontFamily: kAppFontFamily,
        fontSize: 14,
        fontWeight: FontWeight.w500,
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radius * 0.75),
      ),
      contentTextStyle: const TextStyle(
        fontFamily: kAppFontFamily,
        fontSize: 13.5,
        fontWeight: FontWeight.w500,
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: colors.surfaceCard,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radius + 4),
      ),
      titleTextStyle: TextStyle(
        fontFamily: kAppFontFamily,
        fontSize: 18,
        fontWeight: FontWeight.w700,
        color: colors.ink,
      ),
      contentTextStyle: TextStyle(
        fontFamily: kAppFontFamily,
        fontSize: 14,
        fontWeight: FontWeight.w400,
        color: colors.inkSecondary,
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: colors.surfaceCard,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular((radius + 6).clamp(16.0, 32.0)),
        ),
      ),
    ),
  );
}

extension HnfThemeContextX on BuildContext {
  HnfAppColors get hnfColors => HnfAppColors.of(this);
  bool get isDarkMode => Theme.of(this).brightness == Brightness.dark;
}
