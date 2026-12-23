import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../api_config.dart';
import '../mydd_auth_service.dart';
import '../theme/app_theme_controller.dart';
import 'deal_subscription_service.dart';
import 'revenuecat_service.dart';

class PaymentGatewayConfig {
  final String planCode;
  final String planName;
  final String currency;
  final String currencySymbol;
  final double monthlyPrice;
  final String stripeEnvironment;
  final bool stripeEnabled;
  final String stripePublishableKey;
  final String revenueCatIosApiKey;
  final String revenueCatAndroidApiKey;
  final String revenueCatEntitlementId;
  final String revenueCatOfferingId;
  final String revenueCatMonthlyProductId;
  final String revenueCatYearlyProductId;
  final String appUrlScheme;
  final bool rewardsEnabled;
  final String rewardsApiBaseUrl;
  final String myddBaseUrl;
  final String dealPackageMode; // 'paid' | 'free'
  final bool freeSwipesTrialEnabled;
  final int freeSwipesTrialLimit;
  final bool inAppPaymentEnabled;
  final int latestAndroidBuild;
  final int latestIosBuild;
  final String playStoreUrl;
  final String appStoreUrl;
  final Map<String, dynamic>? theme;

  const PaymentGatewayConfig({
    this.planCode = 'unlimited_deals_1m_gbp2',
    this.planName = 'Unlimited Deal Swipes Pass',
    this.currency = 'GBP',
    this.currencySymbol = '£',
    this.monthlyPrice = 2.0,
    this.stripeEnvironment = 'test',
    this.stripeEnabled = false,
    this.stripePublishableKey = '',
    this.revenueCatIosApiKey = '',
    this.revenueCatAndroidApiKey = '',
    this.revenueCatEntitlementId = 'premium',
    this.revenueCatOfferingId = 'default',
    this.revenueCatMonthlyProductId = 'balt_unlimited_monthly',
    this.revenueCatYearlyProductId = '',
    this.appUrlScheme = 'baltreels',
    this.rewardsEnabled = true,
    this.rewardsApiBaseUrl = 'https://giftcard.cabera.com/api/v1',
    this.myddBaseUrl = MyDDAuthService.defaultBaseUrl,
    this.dealPackageMode = 'paid',
    this.freeSwipesTrialEnabled = true,
    this.freeSwipesTrialLimit = 100,
    this.inAppPaymentEnabled = false,
    this.latestAndroidBuild = MonetizationService.currentAppBuildNumber,
    this.latestIosBuild = MonetizationService.currentAppBuildNumber,
    this.playStoreUrl = '',
    this.appStoreUrl = '',
    this.theme,
  });

  int get platformLatestBuild =>
      (!kIsWeb && Platform.isIOS) ? latestIosBuild : latestAndroidBuild;

  String get activeStoreUrl =>
      (!kIsWeb && Platform.isIOS) ? appStoreUrl : playStoreUrl;

  bool get hasNewerAppBuild =>
      platformLatestBuild > MonetizationService.currentAppBuildNumber;

  /// True during 1st release (payment option disabled) OR whenever Admin sets
  /// a newer build number for Release 2+.
  bool get requiresAppUpdateForPayment =>
      !inAppPaymentEnabled || hasNewerAppBuild;

  factory PaymentGatewayConfig.fromJson(Map<String, dynamic> json) {
    final rawRewardsEnabled = json['rewardsEnabled'];
    final bool parsedRewardsEnabled = rawRewardsEnabled == null
        ? true
        : (rawRewardsEnabled is bool
            ? rawRewardsEnabled
            : rawRewardsEnabled.toString().toLowerCase() != 'false' &&
                rawRewardsEnabled.toString() != '0');
    final rawRewardsUrl = (json['rewardsApiBaseUrl'] ?? '').toString().trim();
    final rawMyddUrl = (json['myddBaseUrl'] ?? '').toString().trim();
    final rawMode = (json['dealPackageMode'] ?? 'paid').toString().trim().toLowerCase();
    final String parsedPackageMode = rawMode == 'free' ? 'free' : 'paid';
    final rawTrialEnabled = json['freeSwipesTrialEnabled'];
    final bool parsedTrialEnabled = rawTrialEnabled == null
        ? true
        : (rawTrialEnabled is bool
            ? rawTrialEnabled
            : rawTrialEnabled.toString().toLowerCase() != 'false' &&
                rawTrialEnabled.toString() != '0');
    final int parsedTrialLimit =
        ((json['freeSwipesTrialLimit'] as num?)?.toInt() ?? 100).clamp(1, 10000);
    final rawInAppPayment = json['inAppPaymentEnabled'];
    final bool parsedInAppPayment = rawInAppPayment is bool
        ? rawInAppPayment
        : (rawInAppPayment != null &&
            (rawInAppPayment.toString().toLowerCase() == 'true' ||
                rawInAppPayment.toString() == '1'));
    final int parsedAndroidBuild =
        int.tryParse((json['latestAndroidBuild'] ?? '').toString()) ??
            MonetizationService.currentAppBuildNumber;
    final int parsedIosBuild =
        int.tryParse((json['latestIosBuild'] ?? '').toString()) ??
            MonetizationService.currentAppBuildNumber;
    final String parsedPlayUrl = (json['playStoreUrl'] ?? '').toString().trim();
    final String parsedAppStoreUrl =
        (json['appStoreUrl'] ?? '').toString().trim();
    final rawTheme = json['theme'];
    return PaymentGatewayConfig(
      planCode: (json['planCode'] ?? 'unlimited_deals_1m_gbp2').toString(),
      planName: (json['planName'] ?? 'Unlimited Deal Swipes Pass').toString(),
      currency: (json['currency'] ?? 'GBP').toString(),
      currencySymbol: (json['currencySymbol'] ?? '£').toString(),
      monthlyPrice: (json['monthlyPrice'] as num?)?.toDouble() ?? 2.0,
      stripeEnvironment: (json['stripeEnvironment'] ?? 'test').toString(),
      stripeEnabled: json['stripeEnabled'] == true,
      stripePublishableKey: (json['stripePublishableKey'] ?? '').toString(),
      revenueCatIosApiKey: (json['revenueCatIosApiKey'] ?? '').toString(),
      revenueCatAndroidApiKey: (json['revenueCatAndroidApiKey'] ?? '').toString(),
      revenueCatEntitlementId:
          (json['revenueCatEntitlementId'] ?? 'premium').toString(),
      revenueCatOfferingId:
          (json['revenueCatOfferingId'] ?? 'default').toString(),
      revenueCatMonthlyProductId:
          (json['revenueCatMonthlyProductId'] ?? 'balt_unlimited_monthly')
              .toString(),
      revenueCatYearlyProductId:
          (json['revenueCatYearlyProductId'] ?? '').toString(),
      appUrlScheme: (json['appUrlScheme'] ?? 'baltreels').toString(),
      rewardsEnabled: parsedRewardsEnabled,
      rewardsApiBaseUrl: rawRewardsUrl.isNotEmpty
          ? rawRewardsUrl
          : 'https://giftcard.cabera.com/api/v1',
      myddBaseUrl: rawMyddUrl.isNotEmpty
          ? rawMyddUrl
          : MyDDAuthService.defaultBaseUrl,
      dealPackageMode: parsedPackageMode,
      freeSwipesTrialEnabled: parsedTrialEnabled,
      freeSwipesTrialLimit: parsedTrialLimit,
      inAppPaymentEnabled: parsedInAppPayment,
      latestAndroidBuild: parsedAndroidBuild,
      latestIosBuild: parsedIosBuild,
      playStoreUrl: parsedPlayUrl,
      appStoreUrl: parsedAppStoreUrl,
      theme: rawTheme is Map<String, dynamic> ? rawTheme : null,
    );
  }
}

enum OneTapOutcomeType {
  activated,
  launchedStripeBrowser,
  requiresAppUpdate,
  cancelled,
  error,
}

class OneTapCheckoutResult {
  final OneTapOutcomeType type;
  final String? sessionId;
  final String? provider;
  final String? message;
  final String? storeUrl;
  final bool hasNewerBuild;

  const OneTapCheckoutResult({
    required this.type,
    this.sessionId,
    this.provider,
    this.message,
    this.storeUrl,
    this.hasNewerBuild = false,
  });
}

class CancelSubscriptionResult {
  final bool success;
  final bool requiresStoreManagement;
  final String? manageUrl;
  final String message;

  const CancelSubscriptionResult({
    required this.success,
    this.requiresStoreManagement = false,
    this.manageUrl,
    required this.message,
  });
}

/// Coordinates One-Tap Subscriptions (RevenueCat native Apple/Google IAP
/// with automatic Stripe Express Subscription Checkout fallback via Chrome Custom Tabs / Safari Sheet).
class MonetizationService {
  MonetizationService._();
  static final MonetizationService instance = MonetizationService._();

  /// Matches `pubspec.yaml` build number (`1.0.0+5004`). Can be overridden via
  /// `--dart-define=APP_BUILD_NUMBER=5005` for future releases.
  static const int currentAppBuildNumber =
      int.fromEnvironment('APP_BUILD_NUMBER', defaultValue: 5004);

  static const String _pendingSessionPrefsKey = 'pending_stripe_checkout_session_id';
  static const String _rewardsEnabledPrefsKey = 'admin_rewards_enabled_flag_v1';

  PaymentGatewayConfig? _cachedConfig;
  String? _pendingStripeSessionId;

  /// Reactive master flag controlled from Reels Admin Panel -> Rewards.
  /// When `true`, center bottom slot shows Rewards & top-right header shows Search.
  /// When `false`, Rewards is hidden and center bottom slot restores Search.
  final ValueNotifier<bool> rewardsEnabledNotifier = ValueNotifier<bool>(true);

  PaymentGatewayConfig? get cachedConfig => _cachedConfig;
  String? get pendingStripeSessionId => _pendingStripeSessionId;
  bool get isRewardsEnabled => rewardsEnabledNotifier.value;

  /// Loads persisted Rewards ON/OFF flag immediately for zero flicker, then
  /// refreshes live from `/monetization/config`.
  Future<bool> initRewardsFlag() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getBool(_rewardsEnabledPrefsKey);
      if (saved != null && rewardsEnabledNotifier.value != saved) {
        rewardsEnabledNotifier.value = saved;
      }
    } catch (_) {}
    final cfg = await fetchConfig(forceRefresh: true);
    return cfg.rewardsEnabled;
  }

  Future<Map<String, String>> _resolveIdentity() async {
    final prefs = await SharedPreferences.getInstance();
    final email = (prefs.getString('userEmail') ?? '').trim().toLowerCase();
    final phone = (prefs.getString('userPhone') ??
            prefs.getString('mydd_mobile') ??
            prefs.getString('mobile') ??
            '')
        .trim();
    final username =
        (prefs.getString('userName') ?? prefs.getString('username') ?? '').trim();
    final userId =
        (prefs.getInt('user_id')?.toString() ?? prefs.getString('userId') ?? '')
            .trim();

    String userKey = '';
    if (email.isNotEmpty) {
      userKey = 'email:$email';
    } else if (phone.isNotEmpty) {
      userKey = 'phone:${phone.replaceAll(RegExp(r'[^0-9+]'), '')}';
    } else if (userId.isNotEmpty) {
      userKey = 'uid:$userId';
    } else if (username.isNotEmpty) {
      userKey = 'user:${username.toLowerCase()}';
    } else {
      userKey = 'guest';
    }

    return {
      'userKey': userKey,
      'userId': userId,
      'email': email,
      'phone': phone,
      'username': username,
    };
  }

  Future<String?> loadPendingStripeSessionId() async {
    if (_pendingStripeSessionId != null && _pendingStripeSessionId!.isNotEmpty) {
      return _pendingStripeSessionId;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_pendingSessionPrefsKey)?.trim();
      if (saved != null && saved.isNotEmpty) {
        _pendingStripeSessionId = saved;
        return saved;
      }
    } catch (_) {}
    return null;
  }

  Future<void> _savePendingStripeSessionId(String? sessionId) async {
    _pendingStripeSessionId = sessionId;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (sessionId == null || sessionId.isEmpty) {
        await prefs.remove(_pendingSessionPrefsKey);
      } else {
        await prefs.setString(_pendingSessionPrefsKey, sessionId);
      }
    } catch (_) {}
  }

  Future<PaymentGatewayConfig> fetchConfig({bool forceRefresh = false}) async {
    if (!forceRefresh && _cachedConfig != null) {
      return _cachedConfig!;
    }
    try {
      final res = await http
          .get(Uri.parse('${ApiConfig.baseUrl}/monetization/config'))
          .timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        final cfg = PaymentGatewayConfig.fromJson(data);
        _cachedConfig = cfg;
        if (rewardsEnabledNotifier.value != cfg.rewardsEnabled) {
          rewardsEnabledNotifier.value = cfg.rewardsEnabled;
        }
        if (cfg.theme != null) {
          unawaited(AppThemeController.instance.applyFromJson(cfg.theme));
        }
        unawaited(MyDDAuthService.applyConfiguredBaseUrl(cfg.myddBaseUrl));
        DealSubscriptionService.instance.applyPolicyFromConfig(
          packageMode: cfg.dealPackageMode,
          freeSwipesTrialEnabled: cfg.freeSwipesTrialEnabled,
          freeSwipesTrialLimit: cfg.freeSwipesTrialLimit,
        );
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setBool(_rewardsEnabledPrefsKey, cfg.rewardsEnabled);
        } catch (_) {}
        return cfg;
      }
    } catch (e) {
      debugPrint('[MonetizationService] fetchConfig error: $e');
    }
    return _cachedConfig ?? const PaymentGatewayConfig();
  }

  /// One-Tap Subscribe Entry Point (ZERO payment-method chooser popups):
  /// 1. If native store keys (`appl_...` / `goog_...`) are configured in Admin Panel and
  ///    an offering package is available -> opens 1-tap Apple Face ID / Google Play sheet via RevenueCat.
  /// 2. Otherwise -> creates a recurring Stripe Checkout Session (`mode: 'subscription'`)
  ///    and launches it in `LaunchMode.inAppBrowserView` (Chrome Custom Tabs / SFSafariViewController)
  ///    so native Google Pay / Apple Pay / Link appear automatically at the top.
  Future<OneTapCheckoutResult> startOneTapSubscription({
    String billingCycle = 'monthly',
  }) async {
    final config = await fetchConfig(forceRefresh: true);
    if (config.dealPackageMode == 'free') {
      return const OneTapCheckoutResult(
        type: OneTapOutcomeType.error,
        message: 'Free Mode is currently active — all deal swipes are already free.',
      );
    }
    if (config.requiresAppUpdateForPayment) {
      return OneTapCheckoutResult(
        type: OneTapOutcomeType.requiresAppUpdate,
        storeUrl: config.activeStoreUrl,
        hasNewerBuild: config.hasNewerAppBuild,
        message: config.hasNewerAppBuild
            ? 'Please update the app to the latest version to subscribe.'
            : 'Please update RedCherry to the latest version to complete your subscription. In-app payments are coming in the next release.',
      );
    }

    final identity = await _resolveIdentity();
    if (identity['userKey'] == 'guest') {
      return const OneTapCheckoutResult(
        type: OneTapOutcomeType.error,
        message: 'Please sign in to subscribe to the Unlimited Deal Swipes Pass.',
      );
    }
    final appUserId = identity['userId']!.isNotEmpty
        ? identity['userId']!
        : identity['userKey']!;

    // Route 1: Native Store Billing via RevenueCat when store SDK key is configured
    final rcReady = await RevenueCatService.instance.ensureConfigured(
      iosApiKey: config.revenueCatIosApiKey,
      androidApiKey: config.revenueCatAndroidApiKey,
      appUserId: appUserId,
    );

    if (rcReady) {
      final pkg = await RevenueCatService.instance.resolveMonthlyPackage(
        offeringId: config.revenueCatOfferingId,
        monthlyProductId: config.revenueCatMonthlyProductId,
      );
      if (pkg != null) {
        final purchase = await RevenueCatService.instance.purchaseMonthly(
          package: pkg,
          entitlementId: config.revenueCatEntitlementId,
        );
        if (purchase.cancelled) {
          return const OneTapCheckoutResult(
            type: OneTapOutcomeType.cancelled,
            provider: 'revenuecat',
          );
        }
        if (purchase.isActive) {
          await _verifyRevenueCatOnBackend(
            identity: identity,
            appUserId: appUserId,
            entitlementId: config.revenueCatEntitlementId,
            outcome: purchase,
          );
          await DealSubscriptionService.instance.refreshFromServer();
          return const OneTapCheckoutResult(
            type: OneTapOutcomeType.activated,
            provider: 'revenuecat',
            message: 'Unlimited Deal Swipes Pass activated!',
          );
        }
        // If native store errored out and Stripe is NOT configured, surface the error
        if (!config.stripeEnabled) {
          return OneTapCheckoutResult(
            type: OneTapOutcomeType.error,
            provider: 'revenuecat',
            message: purchase.errorMessage ?? 'Purchase could not be completed.',
          );
        }
      }
    }

    // Route 2: Stripe Express Subscription Checkout (Chrome Custom Tabs / SFSafariViewController)
    if (!config.stripeEnabled) {
      return OneTapCheckoutResult(
        type: OneTapOutcomeType.error,
        message: RevenueCatService.instance.lastDiagnosticError ??
            'Payment gateway is not configured yet. Please add Stripe or RevenueCat keys in Admin Panel -> Payment Gateway.',
      );
    }
    if (!rcReady && RevenueCatService.instance.lastDiagnosticError != null) {
      debugPrint('[MonetizationService] RevenueCat skipped -> using Stripe: ${RevenueCatService.instance.lastDiagnosticError}');
    }

    try {
      final res = await http
          .post(
            Uri.parse(
              '${ApiConfig.baseUrl}/monetization/stripe/create-checkout-session',
            ),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              ...identity,
              'billingCycle': billingCycle,
            }),
          )
          .timeout(const Duration(seconds: 15));

      final body = jsonDecode(res.body) as Map<String, dynamic>;
      if (res.statusCode != 200 || body['checkoutUrl'] == null) {
        return OneTapCheckoutResult(
          type: OneTapOutcomeType.error,
          provider: 'stripe',
          message:
              (body['error'] ?? 'Could not create Stripe Checkout session.')
                  .toString(),
        );
      }

      final String checkoutUrl = body['checkoutUrl'].toString();
      final String sessionId = (body['sessionId'] ?? '').toString();
      await _savePendingStripeSessionId(sessionId);

      // CRITICAL: LaunchMode.inAppBrowserView opens SFSafariViewController (iOS)
      // and Chrome Custom Tabs (Android), unlocking native Apple Pay & Google Pay.
      final launched = await launchUrl(
        Uri.parse(checkoutUrl),
        mode: LaunchMode.inAppBrowserView,
      );

      if (!launched) {
        // Fallback to external browser if in-app browser sheet is unavailable
        final fallback = await launchUrl(
          Uri.parse(checkoutUrl),
          mode: LaunchMode.externalApplication,
        );
        if (!fallback) {
          await _savePendingStripeSessionId(null);
          return const OneTapCheckoutResult(
            type: OneTapOutcomeType.error,
            provider: 'stripe',
            message: 'Unable to open secure checkout page.',
          );
        }
      }

      return OneTapCheckoutResult(
        type: OneTapOutcomeType.launchedStripeBrowser,
        sessionId: sessionId,
        provider: 'stripe',
      );
    } catch (e) {
      return OneTapCheckoutResult(
        type: OneTapOutcomeType.error,
        provider: 'stripe',
        message: 'Checkout error: $e',
      );
    }
  }

  /// Verifies a completed Stripe Checkout session on the server and unlocks all deals.
  Future<bool> verifyStripeSession(String sessionId) async {
    final cleanId = sessionId.trim();
    if (cleanId.isEmpty) return false;

    final identity = await _resolveIdentity();
    try {
      final res = await http
          .post(
            Uri.parse('${ApiConfig.baseUrl}/monetization/stripe/verify-session'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              ...identity,
              'sessionId': cleanId,
            }),
          )
          .timeout(const Duration(seconds: 12));

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        if (data['verified'] == true) {
          await _savePendingStripeSessionId(null);
          await DealSubscriptionService.instance.refreshFromServer();
          return true;
        }
      }
    } catch (e) {
      debugPrint('[MonetizationService] verifyStripeSession error: $e');
    }
    return false;
  }

  Future<void> clearPendingStripeSession() async {
    await _savePendingStripeSessionId(null);
  }

  Future<void> _verifyRevenueCatOnBackend({
    required Map<String, String> identity,
    required String appUserId,
    required String entitlementId,
    required RevenueCatPurchaseOutcome outcome,
  }) async {
    try {
      await http
          .post(
            Uri.parse('${ApiConfig.baseUrl}/monetization/revenuecat/verify'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              ...identity,
              'appUserId': appUserId,
              'entitlementId': entitlementId,
              'platform': Platform.isIOS ? 'ios' : 'android',
              'productId': outcome.productId,
              'transactionId': outcome.transactionId,
              'originalTransactionId': outcome.originalAppUserId,
              'expirationDate': outcome.expirationDate?.toIso8601String(),
              'willRenew': outcome.willRenew,
              'clientEntitlementActive': outcome.isActive,
            }),
          )
          .timeout(const Duration(seconds: 12));
    } catch (e) {
      debugPrint('[MonetizationService] _verifyRevenueCatOnBackend error: $e');
    }
  }

  /// Restores purchases from Apple App Store / Google Play (RevenueCat) or syncs from server.
  Future<OneTapCheckoutResult> restorePurchases() async {
    final identity = await _resolveIdentity();
    final config = await fetchConfig(forceRefresh: true);

    // Always re-check server-side subscription status first (supports admin-granted passes)
    final serverStatus = await DealSubscriptionService.instance.refreshFromServer();
    if (serverStatus.hasValidActiveSubscription) {
      return const OneTapCheckoutResult(
        type: OneTapOutcomeType.activated,
        provider: 'stripe',
        message: 'Active subscription synced!',
      );
    }

    if (config.requiresAppUpdateForPayment) {
      return OneTapCheckoutResult(
        type: OneTapOutcomeType.requiresAppUpdate,
        storeUrl: config.activeStoreUrl,
        hasNewerBuild: config.hasNewerAppBuild,
        message: 'Please update the app to the latest version to manage or restore in-app subscriptions.',
      );
    }

    final appUserId = identity['userId']!.isNotEmpty
        ? identity['userId']!
        : identity['userKey']!;

    final rcReady = await RevenueCatService.instance.ensureConfigured(
      iosApiKey: config.revenueCatIosApiKey,
      androidApiKey: config.revenueCatAndroidApiKey,
      appUserId: appUserId,
    );

    if (rcReady) {
      final restored = await RevenueCatService.instance.restorePurchases(
        entitlementId: config.revenueCatEntitlementId,
      );
      if (restored.isActive) {
        await _verifyRevenueCatOnBackend(
          identity: identity,
          appUserId: appUserId,
          entitlementId: config.revenueCatEntitlementId,
          outcome: restored,
        );
        await DealSubscriptionService.instance.refreshFromServer();
        return const OneTapCheckoutResult(
          type: OneTapOutcomeType.activated,
          provider: 'revenuecat',
          message: 'Your subscription has been restored!',
        );
      }
    }

    return const OneTapCheckoutResult(
      type: OneTapOutcomeType.error,
      message: 'No active subscription found to restore.',
    );
  }

  /// One-Tap Cancel Anytime: cancels Stripe auto-renewal at period end (`cancel_at_period_end=true`)
  /// or provides the Play Store / App Store subscription management URL for RevenueCat store plans.
  Future<CancelSubscriptionResult> cancelSubscription() async {
    final identity = await _resolveIdentity();
    try {
      final res = await http
          .post(
            Uri.parse('${ApiConfig.baseUrl}/monetization/cancel-subscription'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(identity),
          )
          .timeout(const Duration(seconds: 12));

      final data = jsonDecode(res.body) as Map<String, dynamic>;
      if (res.statusCode == 200 && data['success'] == true) {
        await DealSubscriptionService.instance.refreshFromServer();
        return CancelSubscriptionResult(
          success: true,
          requiresStoreManagement: data['requiresStoreManagement'] == true,
          manageUrl: data['manageUrl']?.toString(),
          message: (data['message'] ?? 'Auto-renewal cancelled.').toString(),
        );
      }
      return CancelSubscriptionResult(
        success: false,
        message: (data['error'] ?? 'Could not cancel subscription.').toString(),
      );
    } catch (e) {
      return CancelSubscriptionResult(
        success: false,
        message: 'Cancel request failed: $e',
      );
    }
  }
}
