import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

class RevenueCatPurchaseOutcome {
  final bool isActive;
  final bool cancelled;
  final String? productId;
  final String? transactionId;
  final String? originalAppUserId;
  final DateTime? expirationDate;
  final bool willRenew;
  final String? errorMessage;

  const RevenueCatPurchaseOutcome({
    this.isActive = false,
    this.cancelled = false,
    this.productId,
    this.transactionId,
    this.originalAppUserId,
    this.expirationDate,
    this.willRenew = true,
    this.errorMessage,
  });
}

/// Manages RevenueCat SDK configuration, 1-tap native Apple/Google IAP purchases,
/// and purchase restoration with strict release-build safety against `test_...` keys.
class RevenueCatService {
  RevenueCatService._();
  static final RevenueCatService instance = RevenueCatService._();

  bool _configured = false;
  String? _configuredApiKey;
  String? _configuredAppUserId;
  String? _lastDiagnosticError;

  bool get isConfigured => _configured;
  String? get lastDiagnosticError => _lastDiagnosticError;

  /// Configures RevenueCat only when a valid platform store key is available.
  /// CRITICAL GUARD: Never passes a `test_...` Test Store key in `--release` builds
  /// (RevenueCat native SDK force-closes release builds when given a `test_...` key).
  Future<bool> ensureConfigured({
    required String iosApiKey,
    required String androidApiKey,
    String? appUserId,
  }) async {
    _lastDiagnosticError = null;
    if (kIsWeb || (!Platform.isIOS && !Platform.isAndroid)) return false;

    final String apiKey = Platform.isIOS ? iosApiKey.trim() : androidApiKey.trim();
    if (apiKey.isEmpty) {
      _lastDiagnosticError = Platform.isIOS
          ? 'RevenueCat iOS Public API Key (appl_...) is empty in Admin Panel -> Payment Gateway.'
          : 'RevenueCat Android Public API Key (goog_...) is empty in Admin Panel -> Payment Gateway.';
      debugPrint('[RevenueCat] $_lastDiagnosticError');
      return false;
    }

    // Prevent RevenueCat Test Store keys (`test_...`) from force-closing release builds
    if (kReleaseMode && apiKey.startsWith('test_')) {
      _lastDiagnosticError =
          'RevenueCat Test Store key (test_...) only works in Debug builds. Enter your ${Platform.isIOS ? "appl_..." : "goog_..."} key in Admin Panel -> Payment Gateway for Release builds.';
      debugPrint('[RevenueCat] $_lastDiagnosticError');
      return false;
    }

    final cleanUserId = (appUserId ?? '').trim();

    try {
      if (_configured && _configuredApiKey == apiKey) {
        if (cleanUserId.isNotEmpty && _configuredAppUserId != cleanUserId) {
          await Purchases.logIn(cleanUserId);
          _configuredAppUserId = cleanUserId;
        }
        return true;
      }

      await Purchases.setLogLevel(kReleaseMode ? LogLevel.info : LogLevel.debug);

      final config = PurchasesConfiguration(apiKey);
      if (cleanUserId.isNotEmpty) {
        config.appUserID = cleanUserId;
      }
      await Purchases.configure(config);
      _configured = true;
      _configuredApiKey = apiKey;
      _configuredAppUserId = cleanUserId.isNotEmpty ? cleanUserId : null;
      debugPrint('[RevenueCat] Configured successfully (key=${apiKey.substring(0, apiKey.length >= 8 ? 8 : apiKey.length)}..., user=$cleanUserId)');
      return true;
    } catch (e) {
      _lastDiagnosticError = 'RevenueCat configuration failed: $e';
      debugPrint('[RevenueCat] ensureConfigured error: $e');
      return false;
    }
  }

  /// Resolves the target monthly (or first available) package from RevenueCat offerings.
  Future<Package?> resolveMonthlyPackage({
    String offeringId = 'default',
    String? monthlyProductId,
  }) async {
    if (!_configured) return null;
    try {
      final Offerings offerings = await Purchases.getOfferings();
      Offering? offering;
      if (offeringId.isNotEmpty && offerings.all.containsKey(offeringId)) {
        offering = offerings.all[offeringId];
      }
      offering ??= offerings.current;
      if (offering == null && offerings.all.isNotEmpty) {
        offering = offerings.all.values.first;
      }
      if (offering == null || offering.availablePackages.isEmpty) {
        _lastDiagnosticError =
            'No RevenueCat Offering/Packages found (offeringId="$offeringId", totalOfferings=${offerings.all.length}). Verify Offerings & Products in RevenueCat Dashboard.';
        debugPrint('[RevenueCat] $_lastDiagnosticError');
        return null;
      }

      // 1. Prefer exact monthly product ID match if provided
      if (monthlyProductId != null && monthlyProductId.trim().isNotEmpty) {
        final target = monthlyProductId.trim().toLowerCase();
        for (final pkg in offering.availablePackages) {
          if (pkg.storeProduct.identifier.toLowerCase() == target ||
              pkg.storeProduct.identifier.toLowerCase().startsWith('$target:')) {
            return pkg;
          }
        }
      }

      // 2. Otherwise prefer `$rc_monthly` / PackageType.monthly
      if (offering.monthly != null) return offering.monthly;

      // 3. Fallback to first available package in the offering
      return offering.availablePackages.first;
    } catch (e) {
      _lastDiagnosticError = 'Could not load RevenueCat offerings: $e';
      debugPrint('[RevenueCat] resolveMonthlyPackage error: $e');
      return null;
    }
  }

  /// Opens the native 1-tap Apple Face ID / Google Play Billing sheet.
  Future<RevenueCatPurchaseOutcome> purchaseMonthly({
    required Package package,
    String entitlementId = 'premium',
  }) async {
    try {
      final PurchaseResult result = await Purchases.purchase(
        PurchaseParams.package(package),
      );
      return _outcomeFromCustomerInfo(
        result.customerInfo,
        entitlementId: entitlementId,
        transactionId: result.storeTransaction.transactionIdentifier,
        fallbackProductId: package.storeProduct.identifier,
      );
    } on PlatformException catch (e) {
      final code = PurchasesErrorHelper.getErrorCode(e);
      if (code == PurchasesErrorCode.purchaseCancelledError) {
        return const RevenueCatPurchaseOutcome(cancelled: true);
      }
      return RevenueCatPurchaseOutcome(
        isActive: false,
        errorMessage: e.message ?? 'Store purchase could not be completed',
      );
    } catch (e) {
      return RevenueCatPurchaseOutcome(
        isActive: false,
        errorMessage: e.toString(),
      );
    }
  }

  /// Restores prior Apple App Store / Google Play purchases.
  Future<RevenueCatPurchaseOutcome> restorePurchases({
    String entitlementId = 'premium',
  }) async {
    if (!_configured) {
      return const RevenueCatPurchaseOutcome(
        isActive: false,
        errorMessage: 'Store billing is not configured on this device.',
      );
    }
    try {
      final CustomerInfo info = await Purchases.restorePurchases();
      return _outcomeFromCustomerInfo(info, entitlementId: entitlementId);
    } catch (e) {
      return RevenueCatPurchaseOutcome(
        isActive: false,
        errorMessage: e.toString(),
      );
    }
  }

  RevenueCatPurchaseOutcome _outcomeFromCustomerInfo(
    CustomerInfo info, {
    required String entitlementId,
    String? transactionId,
    String? fallbackProductId,
  }) {
    final EntitlementInfo? ent = info.entitlements.active[entitlementId] ??
        (info.entitlements.active.isNotEmpty
            ? info.entitlements.active.values.first
            : null);

    if (ent == null || !ent.isActive) {
      return RevenueCatPurchaseOutcome(
        isActive: false,
        originalAppUserId: info.originalAppUserId,
        errorMessage: 'No active subscription entitlement found.',
      );
    }

    DateTime? expDate;
    if (ent.expirationDate != null && ent.expirationDate!.isNotEmpty) {
      expDate = DateTime.tryParse(ent.expirationDate!);
    }

    return RevenueCatPurchaseOutcome(
      isActive: true,
      productId: ent.productIdentifier.isNotEmpty
          ? ent.productIdentifier
          : fallbackProductId,
      transactionId: transactionId,
      originalAppUserId: info.originalAppUserId,
      expirationDate: expDate,
      willRenew: ent.willRenew,
    );
  }
}
