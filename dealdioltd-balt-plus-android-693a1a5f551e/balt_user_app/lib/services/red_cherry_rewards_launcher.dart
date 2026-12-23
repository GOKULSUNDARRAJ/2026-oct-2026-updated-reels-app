import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:hnf_shop_and_save/hnf_shop_and_save.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../theme/app_theme.dart';
import '../theme/app_theme_controller.dart';
import 'gift_card_stripe_service.dart';
import 'monetization_service.dart';
import 'red_cherry_subscription_cashback_bridge.dart';

/// Launches or embeds **HNF Shop & Save** Rewards for **RedCherry**
/// (`HnfAppKey.redCherry`) backed by the live HNF Gift Card Engine API.
class RedCherryRewardsLauncher {
  RedCherryRewardsLauncher._();

  static const String _defaultApiBaseUrl = String.fromEnvironment(
    'HNF_API_BASE_URL',
    defaultValue: 'https://giftcard.cabera.com/api/v1',
  );

  static String get apiBaseUrl {
    final configured =
        MonetizationService.instance.cachedConfig?.rewardsApiBaseUrl.trim() ??
            '';
    return configured.isNotEmpty ? configured : _defaultApiBaseUrl;
  }

  /// Maps RedCherry's Super Admin [AppThemeConfig] into [HnfRewardsColors]
  /// so the embedded HNF Shop & Save module reflects dynamic theme updates live.
  static HnfRewardsColors buildHostRewardsColors(BuildContext context) {
    final hnf = HnfAppColors.of(context);
    return HnfRewardsColors(
      primary: hnf.primary,
      primaryDark: hnf.primaryDark,
      primaryBright: hnf.primaryBright,
      primaryTint: hnf.primaryTint,
      primaryBorderTint: hnf.primaryBorderTint,
      surface: hnf.surface,
      surfaceMuted: hnf.surfaceMuted,
      surfaceSubtle: hnf.surfaceSubtle,
      border: hnf.border,
      borderStrong: hnf.borderStrong,
      ink: hnf.ink,
      inkSecondary: hnf.inkSecondary,
      inkMuted: hnf.inkMuted,
      cashbackGreen: hnf.accent,
      cashbackMint: hnf.accentTint,
      ctaGold: hnf.ctaGold,
      ctaGoldHighlight: hnf.ctaGoldHighlight,
    );
  }

  static HnfRewardsController? _cachedController;
  static String? _cachedExternalId;

  static Future<HnfHostSession> _resolveHostSession({
    int? userId,
    String? displayName,
    String? email,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final fbUser = FirebaseAuth.instance.currentUser;

    final resolvedUserId = userId?.toString() ??
        prefs.getInt('myUserId')?.toString() ??
        prefs.getString('userId')?.trim() ??
        fbUser?.uid ??
        '';
    final resolvedEmail = (email != null && email.trim().isNotEmpty)
        ? email.trim()
        : (prefs.getString('userEmail')?.trim().isNotEmpty == true
            ? prefs.getString('userEmail')!.trim()
            : (fbUser?.email?.trim() ?? ''));
    final resolvedName = (displayName != null && displayName.trim().isNotEmpty)
        ? displayName.trim()
        : (prefs.getString('userName')?.trim().isNotEmpty == true
            ? prefs.getString('userName')!.trim()
            : (fbUser?.displayName?.trim().isNotEmpty == true
                ? fbUser!.displayName!.trim()
                : 'RedCherry Member'));

    final externalId = resolvedUserId.isNotEmpty
        ? 'RC-$resolvedUserId'
        : (resolvedEmail.isNotEmpty
            ? 'RC-${resolvedEmail.toLowerCase()}'
            : 'RC-GUEST-001');

    final hostToken = (prefs.getString('jwtToken') ??
            prefs.getString('authToken') ??
            prefs.getString('token') ??
            '')
        .trim();

    return HnfHostSession(
      externalCustomerId: externalId,
      displayName: resolvedName,
      maskedEmail:
          resolvedEmail.isNotEmpty ? resolvedEmail : 'member@redcherry.app',
      hostAccessToken:
          hostToken.isNotEmpty ? hostToken : 'redcherry-session-$externalId',
    );
  }

  static Future<({HnfRewardsController controller, HnfHostSession session})>
      prepareController({
    int? userId,
    String? displayName,
    String? email,
    String? currentCity,
  }) async {
    final session = await _resolveHostSession(
      userId: userId,
      displayName: displayName,
      email: email,
    );
    final prefs = await SharedPreferences.getInstance();
    final savedLat = prefs.getDouble('smart_reels_user_lat');
    final savedLng = prefs.getDouble('smart_reels_user_lng');
    final cityLabel = (currentCity != null && currentCity.trim().isNotEmpty)
        ? currentCity.trim()
        : (prefs.getString('user_selected_city')?.trim() ?? '');

    if (_cachedController == null ||
        _cachedExternalId != session.externalCustomerId) {
      _cachedController?.dispose();
      _cachedController = HnfRewardsController(
        appKey: HnfAppKey.redCherry,
        session: session,
        repository: HttpHnfRewardsRepository(
          baseUrl: apiBaseUrl,
          strictLive: true,
        ),
        hostSubscriptionBridge: RedCherrySubscriptionCashbackBridge.instance,
        externalCheckoutGateway: GiftCardStripeService.instance,
      );
      _cachedExternalId = session.externalCustomerId;
    }

    final controller = _cachedController!;
    if (controller.hostSubscriptionBridge == null) {
      controller.attachHostSubscriptionBridge(
        RedCherrySubscriptionCashbackBridge.instance,
      );
    }
    if (controller.externalCheckoutGateway == null) {
      controller.attachExternalCheckoutGateway(
        GiftCardStripeService.instance,
      );
    }
    if (cityLabel.isNotEmpty || (savedLat != null && savedLng != null)) {
      controller.setLocation(
        cityLabel.isNotEmpty ? cityLabel : controller.locationName,
        lat: savedLat,
        lng: savedLng,
        source: savedLat != null && savedLng != null ? 'gps' : 'preset',
      );
    }

    return (controller: controller, session: session);
  }

  /// Silently warms up the HNF Rewards wallet in the background so finishing
  /// 100 free swipes or receiving £2.00 cashback immediately triggers
  /// automatic Deal Swipes Pass subscription/extension even outside the Rewards tab.
  static Future<void> prewarmWalletForAutoSubscribe({
    int? userId,
    String? displayName,
    String? email,
    String? currentCity,
  }) async {
    try {
      final prepared = await prepareController(
        userId: userId,
        displayName: displayName,
        email: email,
        currentCity: currentCity,
      );
      final ctrl = prepared.controller;
      if (ctrl.connectionStatus == HnfConnectionStatus.idle) {
        await ctrl.initialize();
      } else if (ctrl.isLiveConnected) {
        await ctrl.refreshWalletOverview();
      }
    } catch (_) {}
  }

  /// Opens the standalone RedCherry Shop & Save experience in a pushed route.
  static Future<void> open(
    BuildContext context, {
    int? userId,
    String? displayName,
    String? email,
    String? currentCity,
  }) async {
    final prepared = await prepareController(
      userId: userId,
      displayName: displayName,
      email: email,
      currentCity: currentCity,
    );
    if (!context.mounted) return;
    await HnfRewardsModule.open(
      context,
      appKey: HnfAppKey.redCherry,
      session: prepared.session,
      existingController: prepared.controller,
      showConnectionSplash: !prepared.controller.isReady,
      hostColorsOverride: buildHostRewardsColors(context),
    );
  }

  static void clearSession() {
    RedCherrySubscriptionCashbackBridge.instance.clearSession();
    _cachedController?.dispose();
    _cachedController = null;
    _cachedExternalId = null;
  }
}

/// Embedded RedCherry Shop & Save tab rendered inside RedCherry's bottom bar,
/// showing `My Cards | My Wallet | Activity` directly under the Location pill.
class RedCherryRewardsEmbeddedTab extends StatefulWidget {
  const RedCherryRewardsEmbeddedTab({
    super.key,
    required this.navigatorKey,
    this.onAtRootChanged,
    this.userId,
    this.displayName,
    this.email,
    this.currentCity,
  });

  final GlobalKey<NavigatorState> navigatorKey;
  final ValueChanged<bool>? onAtRootChanged;
  final int? userId;
  final String? displayName;
  final String? email;
  final String? currentCity;

  @override
  State<RedCherryRewardsEmbeddedTab> createState() =>
      _RedCherryRewardsEmbeddedTabState();
}

class _RedCherryRewardsEmbeddedTabState
    extends State<RedCherryRewardsEmbeddedTab> {
  HnfRewardsController? _controller;
  HnfHostSession? _session;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant RedCherryRewardsEmbeddedTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.userId != widget.userId ||
        oldWidget.email != widget.email ||
        oldWidget.currentCity != widget.currentCity) {
      _load();
    }
  }

  Future<void> _load() async {
    final prepared = await RedCherryRewardsLauncher.prepareController(
      userId: widget.userId,
      displayName: widget.displayName,
      email: widget.email,
      currentCity: widget.currentCity,
    );
    if (!mounted) return;
    setState(() {
      _controller = prepared.controller;
      _session = prepared.session;
    });
  }

  @override
  Widget build(BuildContext context) {
    final HnfAppColors hnf = HnfAppColors.of(context);
    final ctrl = _controller;
    final sess = _session;
    if (ctrl == null || sess == null) {
      return ColoredBox(
        color: hnf.surface,
        child: Center(
          child: CircularProgressIndicator(color: hnf.primary),
        ),
      );
    }
    return ValueListenableBuilder<AppThemeConfig>(
      valueListenable: AppThemeController.instance.configNotifier,
      builder: (context, _, __) {
        return HnfRewardsTabView(
          appKey: HnfAppKey.redCherry,
          session: sess,
          controller: ctrl,
          navigatorKey: widget.navigatorKey,
          onAtRootChanged: widget.onAtRootChanged,
          hostColorsOverride:
              RedCherryRewardsLauncher.buildHostRewardsColors(context),
        );
      },
    );
  }
}
