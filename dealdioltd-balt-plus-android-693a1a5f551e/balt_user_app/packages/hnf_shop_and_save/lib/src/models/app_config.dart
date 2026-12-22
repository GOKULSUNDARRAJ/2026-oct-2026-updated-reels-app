import 'package:flutter/material.dart';

/// Identifiers for the 7 initial HNF platform applications (V3.3 baseline).
enum HnfAppKey {
  saalaiTv('saalai-tv', 'SAALAI TV', 'Saalai TV'),
  thirai('thirai', 'THIRAI', 'Thirai'),
  hillingdonRewards('hillingdon-rewards', 'HILLINGDON', 'Hillingdon Rewards'),
  redCherry('red-cherry', 'RED CHERRY', 'Red Cherry'),
  ddPoints('dd-points', 'DD POINTS', 'DD Points'),
  honeyAndGhee('honey-and-ghee', 'HONEY & GHEE', 'Honey & Ghee'),
  charityRewards('charity-rewards', 'CHARITY REWARDS', 'Charity Rewards');

  const HnfAppKey(this.apiKey, this.headerTitle, this.displayName);

  final String apiKey;
  final String headerTitle;
  final String displayName;
}

/// Reward utilisation options controlled per application by backend config.
enum HnfRewardDestinationType {
  subscriptionSavings,
  councilTax,
  bankWithdrawal,
  loyaltyConversion,
  buyGiftCards,
  charityDonation,
  mobileTopUp,
}

/// Dynamic promotional hero banner managed in App Branding & Configuration.
@immutable
class HnfHeroBannerConfig {
  const HnfHeroBannerConfig({
    required this.headlinePrefix,
    required this.headlineHighlight,
    required this.subtitle,
    required this.ctaLabel,
    required this.ctaDestination,
    this.assetImage,
    this.networkImageUrl,
    this.badgeIcon = Icons.play_arrow_rounded,
  });

  final String headlinePrefix;
  final String headlineHighlight;
  final String subtitle;
  final String ctaLabel;
  final HnfRewardDestinationType ctaDestination;
  final String? assetImage;
  final String? networkImageUrl;
  final IconData badgeIcon;
}

/// Host application's feature flags & regulatory gates (V3.3 §03, §07).
@immutable
class HnfFeatureFlags {
  const HnfFeatureFlags({
    this.showLocalBusinesses = true,
    this.showOnlineOnly = true,
    this.enableFavourites = true,
    this.enableLocation = true,
    this.enableWalletTopUp = true,
    this.enableBankWithdrawal = false,
    this.enableCouncilTax = false,
    this.enableSubscriptionSavings = false,
    this.enableLoyaltyConversion = false,
    this.enableCharityDonation = false,
    this.enableMobileTopUp = false,
    this.walletTopUpRequiresApprovalNotice = true,
    this.cashbackOnFullFaceValue = true,
  });

  final bool showLocalBusinesses;
  final bool showOnlineOnly;
  final bool enableFavourites;
  final bool enableLocation;
  final bool enableWalletTopUp;
  final bool enableBankWithdrawal;
  final bool enableCouncilTax;
  final bool enableSubscriptionSavings;
  final bool enableLoyaltyConversion;
  final bool enableCharityDonation;
  final bool enableMobileTopUp;
  final bool walletTopUpRequiresApprovalNotice;
  final bool cashbackOnFullFaceValue;
}

/// Configuration payload returned by `GET /api/v1/app/config`.
@immutable
class HnfAppConfig {
  const HnfAppConfig({
    required this.appKey,
    required this.configVersion,
    required this.primaryColor,
    required this.primaryDarkColor,
    required this.primaryBrightColor,
    required this.moduleSubtitle,
    required this.rewardSummaryLabel,
    required this.heroBanner,
    required this.enabledDestinations,
    required this.features,
    required this.cashbackBonusDeltaPct,
    required this.enabledPaymentMethodIds,
    required this.hostTabs,
    this.markGlyph = Icons.play_arrow_rounded,
    this.displayNameOverride,
    this.networkLogoUrl,
    this.defaultLocation = 'Uxbridge, London',
    this.currencyCode = 'GBP',
    this.currencySymbol = '£',
    this.fontFamily = 'Inter',
    this.secondaryColor,
    this.accentColor,
    this.surfaceColor,
    this.textColor,
  });

  final HnfAppKey appKey;
  final String configVersion;
  final Color primaryColor;
  final Color primaryDarkColor;
  final Color primaryBrightColor;
  final String moduleSubtitle;
  final String rewardSummaryLabel;
  final HnfHeroBannerConfig heroBanner;
  final List<HnfRewardDestinationType> enabledDestinations;
  final HnfFeatureFlags features;

  /// Illustrative per-app buyer-cashback offset simulating distinct HNF tariffs.
  final double cashbackBonusDeltaPct;
  final List<String> enabledPaymentMethodIds;
  final List<String> hostTabs;
  final IconData markGlyph;
  final String? displayNameOverride;
  final String? networkLogoUrl;
  final String defaultLocation;
  final String currencyCode;
  final String currencySymbol;
  final String fontFamily;
  final Color? secondaryColor;
  final Color? accentColor;
  final Color? surfaceColor;
  final Color? textColor;

  String get effectiveHeaderTitle {
    final custom = displayNameOverride?.trim();
    return (custom != null && custom.isNotEmpty)
        ? custom.toUpperCase()
        : appKey.headerTitle;
  }

  bool isDestinationEnabled(HnfRewardDestinationType type) =>
      enabledDestinations.contains(type);
}

/// Host session context passed into the embedded module (never contains passwords
/// or third-party supplier/payment secrets).
@immutable
class HnfHostSession {
  const HnfHostSession({
    required this.externalCustomerId,
    required this.displayName,
    required this.maskedEmail,
    required this.hostAccessToken,
    this.subscriptionReference,
    this.subscriptionAnnualPence = 10000,
    this.subscriptionRenewalDate = '15 February 2027',
    this.councilAccountReference,
  });

  final String externalCustomerId;
  final String displayName;
  final String maskedEmail;
  final String hostAccessToken;
  final String? subscriptionReference;
  final int subscriptionAnnualPence;
  final String subscriptionRenewalDate;
  final String? councilAccountReference;
}
