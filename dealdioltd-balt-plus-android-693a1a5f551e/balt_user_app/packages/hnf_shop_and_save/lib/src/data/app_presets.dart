import 'package:flutter/material.dart';

import '../models/app_config.dart';
import '../models/checkout_models.dart';

/// Preset `GET /api/v1/app/config` payloads for all 7 HNF applications (V3.3).
///
/// In production these are fetched dynamically from the App Branding &
/// Configuration studio and cached by `configVersion`.
class HnfAppPresets {
  const HnfAppPresets._();

  static const String packageName = 'hnf_shop_and_save';

  static const List<HnfPaymentMethod> allPaymentMethods = [
    HnfPaymentMethod(
      id: 'apple_pay',
      label: 'Apple Pay',
      subtitle: 'Instant Face ID / Touch ID checkout',
      icon: Icons.apple,
      providerHint: 'Card adapter · Apple Pay capability',
    ),
    HnfPaymentMethod(
      id: 'google_pay',
      label: 'Google Pay',
      subtitle: 'Fast device-authenticated pay',
      icon: Icons.account_balance_wallet_outlined,
      providerHint: 'Card adapter · Google Pay capability',
    ),
    HnfPaymentMethod(
      id: 'card',
      label: 'Debit or credit card',
      subtitle: 'Visa / Mastercard · hosted tokenisation',
      icon: Icons.credit_card_rounded,
      providerHint: 'Teya / Checkout.com (3DS)',
    ),
    HnfPaymentMethod(
      id: 'pay_by_bank',
      label: 'Pay by Bank',
      subtitle: 'Instant Open Banking transfer',
      icon: Icons.account_balance_rounded,
      providerHint: 'NatWest Payit / TrueLayer',
    ),
  ];

  static HnfAppConfig forApp(HnfAppKey key) {
    switch (key) {
      case HnfAppKey.saalaiTv:
        return const HnfAppConfig(
          appKey: HnfAppKey.saalaiTv,
          configVersion: 'cfg-saalai-3.3.0',
          primaryColor: Color(0xFFC8001A),
          primaryDarkColor: Color(0xFF830010),
          primaryBrightColor: Color(0xFFDF0F2A),
          moduleSubtitle: 'Shop & Save',
          rewardSummaryLabel: 'TV subscription savings',
          cashbackBonusDeltaPct: 0.0,
          markGlyph: Icons.play_arrow_rounded,
          enabledPaymentMethodIds: [
            'apple_pay',
            'google_pay',
            'card',
            'pay_by_bank',
          ],
          hostTabs: ['Saalai TV', 'Rewards', 'Live TV', 'Radio', 'Profile'],
          enabledDestinations: [
            HnfRewardDestinationType.subscriptionSavings,
            HnfRewardDestinationType.bankWithdrawal,
            HnfRewardDestinationType.buyGiftCards,
          ],
          features: HnfFeatureFlags(
            enableSubscriptionSavings: true,
            enableWalletTopUp: true,
          ),
          heroBanner: HnfHeroBannerConfig(
            headlinePrefix: 'Make your next TV\nsubscription ',
            headlineHighlight: 'FREE!',
            subtitle: 'Shop your favourite brands,\nearn cashback and save.',
            ctaLabel: 'View My Savings',
            ctaDestination: HnfRewardDestinationType.subscriptionSavings,
            assetImage: 'assets/images/hero_saalai_tv.jpg',
            badgeIcon: Icons.tv_rounded,
          ),
        );

      case HnfAppKey.thirai:
        return const HnfAppConfig(
          appKey: HnfAppKey.thirai,
          configVersion: 'cfg-thirai-3.3.0',
          primaryColor: Color(0xFFB40025),
          primaryDarkColor: Color(0xFF6B0015),
          primaryBrightColor: Color(0xFFD6143C),
          moduleSubtitle: 'Shop & Save',
          rewardSummaryLabel: 'Thirai subscription savings',
          cashbackBonusDeltaPct: 0.0,
          markGlyph: Icons.movie_creation_rounded,
          enabledPaymentMethodIds: [
            'apple_pay',
            'google_pay',
            'card',
            'pay_by_bank',
          ],
          hostTabs: ['Thirai', 'Rewards', 'Movies', 'Watchlist', 'Profile'],
          enabledDestinations: [
            HnfRewardDestinationType.subscriptionSavings,
            HnfRewardDestinationType.bankWithdrawal,
            HnfRewardDestinationType.buyGiftCards,
          ],
          features: HnfFeatureFlags(
            enableSubscriptionSavings: true,
            enableWalletTopUp: true,
          ),
          heroBanner: HnfHeroBannerConfig(
            headlinePrefix: 'Save on your next\nThirai plan ',
            headlineHighlight: 'TODAY!',
            subtitle: 'Everyday gift cards reduce\nyour next streaming renewal.',
            ctaLabel: 'View My Savings',
            ctaDestination: HnfRewardDestinationType.subscriptionSavings,
            badgeIcon: Icons.live_tv_rounded,
          ),
        );

      case HnfAppKey.hillingdonRewards:
        return const HnfAppConfig(
          appKey: HnfAppKey.hillingdonRewards,
          configVersion: 'cfg-hillingdon-3.3.0',
          primaryColor: Color(0xFF16529A),
          primaryDarkColor: Color(0xFF0C3160),
          primaryBrightColor: Color(0xFF236DC4),
          moduleSubtitle: 'Shop & Save',
          rewardSummaryLabel: 'Council tax rewards',
          cashbackBonusDeltaPct: -0.5,
          markGlyph: Icons.account_balance_rounded,
          enabledPaymentMethodIds: [
            'apple_pay',
            'google_pay',
            'card',
            'pay_by_bank',
          ],
          hostTabs: ['Home', 'Rewards', 'Council Tax', 'Local', 'Profile'],
          enabledDestinations: [
            HnfRewardDestinationType.councilTax,
            HnfRewardDestinationType.bankWithdrawal,
            HnfRewardDestinationType.buyGiftCards,
          ],
          features: HnfFeatureFlags(
            enableCouncilTax: true,
            enableWalletTopUp: true,
          ),
          heroBanner: HnfHeroBannerConfig(
            headlinePrefix: 'Shop locally. Save on\ncouncil tax ',
            headlineHighlight: 'EVERY DAY!',
            subtitle: 'Put cashback toward resident\ncouncil tax or business rates.',
            ctaLabel: 'Council Tax Wallet',
            ctaDestination: HnfRewardDestinationType.councilTax,
            badgeIcon: Icons.account_balance_rounded,
          ),
        );

      case HnfAppKey.redCherry:
        return const HnfAppConfig(
          appKey: HnfAppKey.redCherry,
          configVersion: 'cfg-redcherry-3.3.0',
          primaryColor: Color(0xFFD60035),
          primaryDarkColor: Color(0xFF8C0022),
          primaryBrightColor: Color(0xFFEF1D52),
          moduleSubtitle: 'Shop & Save',
          rewardSummaryLabel: 'Cashback wallet',
          cashbackBonusDeltaPct: 0.5,
          markGlyph: Icons.local_offer_rounded,
          enabledPaymentMethodIds: [
            'apple_pay',
            'google_pay',
            'card',
            'pay_by_bank',
          ],
          hostTabs: ['Discover', 'Rewards', 'Deals', 'Offers', 'Profile'],
          enabledDestinations: [
            HnfRewardDestinationType.bankWithdrawal,
            HnfRewardDestinationType.subscriptionSavings,
            HnfRewardDestinationType.buyGiftCards,
          ],
          features: HnfFeatureFlags(
            enableBankWithdrawal: true,
            enableSubscriptionSavings: true,
            enableWalletTopUp: true,
          ),
          heroBanner: HnfHeroBannerConfig(
            headlinePrefix: 'Your shopping.\nInstant cashback ',
            headlineHighlight: 'UP TO 10%!',
            subtitle: 'Buy national & local gift cards\nand spend rewards your way.',
            ctaLabel: 'Open Wallet',
            ctaDestination: HnfRewardDestinationType.bankWithdrawal,
            badgeIcon: Icons.savings_rounded,
          ),
        );

      case HnfAppKey.ddPoints:
        return const HnfAppConfig(
          appKey: HnfAppKey.ddPoints,
          configVersion: 'cfg-ddpoints-3.3.0',
          primaryColor: Color(0xFF087E70),
          primaryDarkColor: Color(0xFF044F46),
          primaryBrightColor: Color(0xFF0EA18F),
          moduleSubtitle: 'Shop & Save',
          rewardSummaryLabel: 'DD Points loyalty',
          cashbackBonusDeltaPct: 0.0,
          markGlyph: Icons.stars_rounded,
          enabledPaymentMethodIds: [
            'apple_pay',
            'google_pay',
            'card',
            'pay_by_bank',
          ],
          hostTabs: ['DD Home', 'Rewards', 'Scan', 'Points', 'Profile'],
          enabledDestinations: [
            HnfRewardDestinationType.loyaltyConversion,
            HnfRewardDestinationType.buyGiftCards,
          ],
          features: HnfFeatureFlags(
            enableLoyaltyConversion: true,
            enableWalletTopUp: true,
          ),
          heroBanner: HnfHeroBannerConfig(
            headlinePrefix: 'Everyday shopping.\nEarn more ',
            headlineHighlight: 'POINTS!',
            subtitle: 'Collect cashback and convert\ninto DD Points anytime.',
            ctaLabel: 'View My Points',
            ctaDestination: HnfRewardDestinationType.loyaltyConversion,
            badgeIcon: Icons.stars_rounded,
          ),
        );

      case HnfAppKey.honeyAndGhee:
        return const HnfAppConfig(
          appKey: HnfAppKey.honeyAndGhee,
          configVersion: 'cfg-honeyghee-3.3.0',
          primaryColor: Color(0xFFA36B15),
          primaryDarkColor: Color(0xFF6B440A),
          primaryBrightColor: Color(0xFFC78620),
          moduleSubtitle: 'Shop & Save',
          rewardSummaryLabel: 'Gift card cashback',
          cashbackBonusDeltaPct: 0.5,
          markGlyph: Icons.card_giftcard_rounded,
          enabledPaymentMethodIds: ['apple_pay', 'google_pay', 'card'],
          hostTabs: ['Shop', 'Rewards', 'Basket', 'Orders', 'Profile'],
          enabledDestinations: [
            HnfRewardDestinationType.buyGiftCards,
            HnfRewardDestinationType.bankWithdrawal,
          ],
          features: HnfFeatureFlags(
            showLocalBusinesses: true,
            enableWalletTopUp: false,
          ),
          heroBanner: HnfHeroBannerConfig(
            headlinePrefix: 'Enjoy everyday\nsavings ',
            headlineHighlight: 'ON BRANDS!',
            subtitle: 'Earn cashback on major UK\ngift cards & reuse at checkout.',
            ctaLabel: 'View Rewards',
            ctaDestination: HnfRewardDestinationType.buyGiftCards,
            badgeIcon: Icons.card_giftcard_rounded,
          ),
        );

      case HnfAppKey.charityRewards:
        return const HnfAppConfig(
          appKey: HnfAppKey.charityRewards,
          configVersion: 'cfg-charity-3.3.0',
          primaryColor: Color(0xFF6E3EA1),
          primaryDarkColor: Color(0xFF452369),
          primaryBrightColor: Color(0xFF8B54C4),
          moduleSubtitle: 'Shop & Save',
          rewardSummaryLabel: 'Charity & cashback',
          cashbackBonusDeltaPct: 0.0,
          markGlyph: Icons.volunteer_activism_rounded,
          enabledPaymentMethodIds: [
            'apple_pay',
            'google_pay',
            'card',
            'pay_by_bank',
          ],
          hostTabs: ['Causes', 'Rewards', 'Impact', 'Share', 'Profile'],
          enabledDestinations: [
            HnfRewardDestinationType.charityDonation,
            HnfRewardDestinationType.bankWithdrawal,
            HnfRewardDestinationType.buyGiftCards,
          ],
          features: HnfFeatureFlags(
            enableCharityDonation: true,
            enableWalletTopUp: true,
          ),
          heroBanner: HnfHeroBannerConfig(
            headlinePrefix: 'Shop & support\ngood causes ',
            headlineHighlight: 'TOGETHER!',
            subtitle: 'Every qualifying gift card helps\nfund your chosen charity.',
            ctaLabel: 'View Impact',
            ctaDestination: HnfRewardDestinationType.charityDonation,
            badgeIcon: Icons.volunteer_activism_rounded,
          ),
        );
    }
  }
}
