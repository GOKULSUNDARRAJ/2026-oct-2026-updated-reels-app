import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import '../api_config.dart';

class AppUpdateConfig {
  final bool updateEnabled;
  final bool hardUpdate;
  final int latestAndroidBuild;
  final int latestIosBuild;
  final String latestVersionName;
  final String playStoreUrl;
  final String appStoreUrl;
  final String title;
  final String message;
  final String hardUpdateTitle;
  final String hardUpdateMessage;
  final String updateButtonText;
  final String laterButtonText;

  const AppUpdateConfig({
    this.updateEnabled = false,
    this.hardUpdate = false,
    this.latestAndroidBuild = AppUpdateService.fallbackBuildNumber,
    this.latestIosBuild = AppUpdateService.fallbackBuildNumber,
    this.latestVersionName = '1.0.0',
    this.playStoreUrl = '',
    this.appStoreUrl = '',
    this.title = 'Update Available',
    this.message =
        'A new version of RedCherry Shop is available with improved merchant tools and fixes.',
    this.hardUpdateTitle = 'Update Required',
    this.hardUpdateMessage =
        'A critical update is required to continue using RedCherry Shop. Please update now.',
    this.updateButtonText = 'Update Now',
    this.laterButtonText = 'Later',
  });

  int get targetPlatformBuild =>
      (!kIsWeb && Platform.isIOS) ? latestIosBuild : latestAndroidBuild;

  String get targetStoreUrl =>
      (!kIsWeb && Platform.isIOS) ? appStoreUrl : playStoreUrl;

  String get activeTitle => hardUpdate ? hardUpdateTitle : title;

  String get activeMessage => hardUpdate ? hardUpdateMessage : message;

  factory AppUpdateConfig.fromJson(Map<String, dynamic> json) {
    int parseBuild(dynamic raw, int fallback) {
      final parsed = int.tryParse((raw ?? '').toString().trim());
      return (parsed != null && parsed >= 1) ? parsed : fallback;
    }

    String parseText(dynamic raw, String fallback) {
      final s = (raw ?? '').toString().trim();
      return s.isNotEmpty ? s : fallback;
    }

    final bool isIos = !kIsWeb && Platform.isIOS;
    final int fallbackBuild = AppUpdateService.fallbackBuildNumber;
    final int parsedBuild = parseBuild(
      json['latestBuild'] ?? (isIos ? json['latestIosBuild'] : json['latestAndroidBuild']),
      fallbackBuild,
    );
    final String parsedStoreUrl = (json['storeUrl'] ??
            (isIos ? json['appStoreUrl'] : json['playStoreUrl']) ??
            '')
        .toString()
        .trim();

    return AppUpdateConfig(
      updateEnabled: json['updateEnabled'] == true,
      hardUpdate: json['hardUpdate'] == true,
      latestAndroidBuild: isIos ? parseBuild(json['latestAndroidBuild'], parsedBuild) : parsedBuild,
      latestIosBuild: isIos ? parsedBuild : parseBuild(json['latestIosBuild'], parsedBuild),
      latestVersionName: parseText(json['latestVersionName'], '1.0.0'),
      playStoreUrl: isIos ? (json['playStoreUrl'] ?? '').toString().trim() : parsedStoreUrl,
      appStoreUrl: isIos ? parsedStoreUrl : (json['appStoreUrl'] ?? '').toString().trim(),
      title: parseText(json['title'], 'Update Available'),
      message: parseText(
        json['message'],
        'A new version of RedCherry Shop is available with improved merchant tools and fixes.',
      ),
      hardUpdateTitle: parseText(json['hardUpdateTitle'], 'Update Required'),
      hardUpdateMessage: parseText(
        json['hardUpdateMessage'],
        'A critical update is required to continue using RedCherry Shop. Please update now.',
      ),
      updateButtonText: parseText(json['updateButtonText'], 'Update Now'),
      laterButtonText: parseText(json['laterButtonText'], 'Later'),
    );
  }
}

class AppUpdateService {
  static const String appKey = 'shop';
  static const String appDisplayName = 'RedCherry Shop';
  static const String androidPackageId = 'com.cherryshop.app';
  static const Color brandAccent = Color(0xFF0A5C36);

  /// Matches `pubspec.yaml` build number (`1.0.0+5004`).
  static const int fallbackBuildNumber =
      int.fromEnvironment('APP_BUILD_NUMBER', defaultValue: 5004);

  static const MethodChannel _appInfoChannel = MethodChannel('balt_app_info');

  static Future<int> getInstalledBuildNumber() async {
    if (kIsWeb) return fallbackBuildNumber;
    try {
      final dynamic res = await _appInfoChannel.invokeMethod('getBuildNumber');
      if (res is int && res >= 1) return res;
      if (res is num && res >= 1) return res.toInt();
      final parsed = int.tryParse((res ?? '').toString().trim());
      if (parsed != null && parsed >= 1) return parsed;
    } catch (_) {
      // Fall back cleanly on platforms without native channel registration (e.g., iOS)
    }
    return fallbackBuildNumber;
  }

  static Future<AppUpdateConfig?> fetchConfig() async {
    try {
      final String platformKey = (!kIsWeb && Platform.isIOS) ? 'ios' : 'android';
      final uri = Uri.parse(
        '${ApiConfig.baseUrl}/monetization/app-update-config?app=$appKey&platform=$platformKey',
      );
      final res = await http.get(uri).timeout(const Duration(seconds: 5));
      if (res.statusCode != 200) return null;
      final decoded = jsonDecode(res.body);
      if (decoded is! Map<String, dynamic>) return null;
      final dynamic rawAppCfg =
          decoded['appConfig'] ?? (decoded['config'] is Map ? decoded['config']['shopApp'] : null);
      final dynamic rawPlatformCfg = decoded['platformConfig'] ??
          (rawAppCfg is Map ? rawAppCfg[platformKey] : null) ??
          rawAppCfg;
      if (rawPlatformCfg is! Map) return null;
      return AppUpdateConfig.fromJson(Map<String, dynamic>.from(rawPlatformCfg));
    } catch (e) {
      debugPrint('LOGCAT_DEBUG: [AppUpdateService] check skipped/offline: $e');
      return null;
    }
  }

  /// Runs on SplashScreen before navigating to Home/Login.
  /// Returns `true` if the app may continue normally, `false` if blocked by a Hard Update.
  static Future<bool> checkAndPromptOnSplash(BuildContext context) async {
    final config = await fetchConfig();
    if (config == null || !config.updateEnabled) {
      return true;
    }

    final int installedBuild = await getInstalledBuildNumber();
    final int targetBuild = config.targetPlatformBuild;
    debugPrint(
      'LOGCAT_DEBUG: [AppUpdateService] app=$appKey installed=$installedBuild target=$targetBuild hard=${config.hardUpdate}',
    );

    if (installedBuild >= targetBuild) {
      return true;
    }

    if (!context.mounted) return false;

    final bool? result = await showDialog<bool>(
      context: context,
      barrierDismissible: !config.hardUpdate,
      barrierColor: Colors.black.withValues(alpha: 0.62),
      builder: (dialogCtx) => _SplashUpdateDialog(
        config: config,
        installedBuild: installedBuild,
        targetBuild: targetBuild,
      ),
    );

    // If hard update is active, never allow continuing past splash screen.
    if (config.hardUpdate) {
      return false;
    }
    return result ?? true;
  }

  static Future<bool> launchStoreUrl(AppUpdateConfig config) async {
    String url = config.targetStoreUrl.trim();
    if (url.isEmpty && !kIsWeb && Platform.isAndroid) {
      url = 'https://play.google.com/store/apps/details?id=$androidPackageId';
    }
    if (url.isEmpty) return false;
    final uri = Uri.tryParse(url);
    if (uri == null) return false;
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }
}

class _SplashUpdateDialog extends StatefulWidget {
  final AppUpdateConfig config;
  final int installedBuild;
  final int targetBuild;

  const _SplashUpdateDialog({
    required this.config,
    required this.installedBuild,
    required this.targetBuild,
  });

  @override
  State<_SplashUpdateDialog> createState() => _SplashUpdateDialogState();
}

class _SplashUpdateDialogState extends State<_SplashUpdateDialog> {
  String? _statusHint;

  Future<void> _onTapUpdate() async {
    final launched = await AppUpdateService.launchStoreUrl(widget.config);
    if (!launched && mounted) {
      setState(() {
        _statusHint = Platform.isIOS
            ? 'Please open the App Store to install the latest ${AppUpdateService.appDisplayName} update.'
            : 'Please open Google Play Store to install the latest ${AppUpdateService.appDisplayName} update.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cfg = widget.config;
    final bool isHard = cfg.hardUpdate;
    final Color primaryColor = isHard ? const Color(0xFFDC2626) : AppUpdateService.brandAccent;

    return PopScope(
      canPop: !isHard,
      child: Dialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 26),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 26, 22, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: primaryColor.withValues(alpha: 0.11),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Icon(
                  isHard ? Icons.lock_outline_rounded : Icons.system_update_rounded,
                  color: primaryColor,
                  size: 30,
                ),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '${AppUpdateService.appDisplayName} · v${cfg.latestVersionName} (Build ${widget.targetBuild})',
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF334155),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                cfg.activeTitle,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF0F172A),
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                cfg.activeMessage,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 13.5,
                  fontWeight: FontWeight.w400,
                  color: Color(0xFF475569),
                  height: 1.5,
                ),
              ),
              if (_statusHint != null) ...[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF2F2),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFFECACA)),
                  ),
                  child: Text(
                    _statusHint!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFFB91C1C),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 22),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton.icon(
                  onPressed: _onTapUpdate,
                  icon: const Icon(Icons.download_rounded, size: 19),
                  label: Text(
                    cfg.updateButtonText,
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: primaryColor,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
              if (!isHard) ...[
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  height: 44,
                  child: TextButton(
                    onPressed: () => Navigator.of(context).pop(true),
                    style: TextButton.styleFrom(
                      backgroundColor: const Color(0xFFF1F5F9),
                      foregroundColor: const Color(0xFF334155),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: Text(
                      cfg.laterButtonText,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
