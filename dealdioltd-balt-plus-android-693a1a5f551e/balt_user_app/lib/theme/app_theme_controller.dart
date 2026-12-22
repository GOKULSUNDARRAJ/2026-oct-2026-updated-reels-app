import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'app_theme.dart';

/// Holds and caches the live Super Admin theme configuration so Material 3 +
/// custom HNF styling updates immediately on launch (from offline cache) and
/// refreshes dynamically whenever `/api/monetization/config` responds.
class AppThemeController {
  AppThemeController._();
  static final AppThemeController instance = AppThemeController._();

  static const String _prefsKey = 'admin_app_theme_config_v1';

  final ValueNotifier<AppThemeConfig> configNotifier =
      ValueNotifier<AppThemeConfig>(AppThemeConfig.defaults);

  AppThemeConfig get config => configNotifier.value;

  /// Loads cached Super Admin theme before [runApp] so frame 1 renders with
  /// zero flicker even completely offline.
  Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      if (raw != null && raw.trim().isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          final parsed = AppThemeConfig.fromJson(decoded);
          if (configNotifier.value != parsed) {
            configNotifier.value = parsed;
          }
        }
      }
    } catch (e) {
      debugPrint('[AppThemeController] cache load warning: $e');
    }
  }

  /// Applies and persists a fresh `theme` payload returned by Super Admin API.
  Future<void> applyFromJson(Map<String, dynamic>? themeJson) async {
    if (themeJson == null || themeJson.isEmpty) return;
    try {
      final parsed = AppThemeConfig.fromJson(themeJson);
      if (configNotifier.value != parsed) {
        configNotifier.value = parsed;
      }
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKey, jsonEncode(parsed.toJson()));
    } catch (e) {
      debugPrint('[AppThemeController] applyFromJson warning: $e');
    }
  }

  bool isEffectiveDark(BuildContext context) {
    final mode = configNotifier.value.mode;
    if (mode == ThemeMode.dark) return true;
    if (mode == ThemeMode.light) return false;
    return MediaQuery.platformBrightnessOf(context) == Brightness.dark;
  }
}
