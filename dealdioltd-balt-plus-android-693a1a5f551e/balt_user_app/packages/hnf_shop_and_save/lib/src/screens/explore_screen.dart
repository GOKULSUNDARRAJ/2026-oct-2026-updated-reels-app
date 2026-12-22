import 'package:flutter/material.dart';

import '../data/mock_hnf_rewards_repository.dart';
import '../models/brand_models.dart';
import '../state/hnf_rewards_controller.dart';
import '../theme/hnf_rewards_theme.dart';
import '../widgets/app_brand_mark.dart';
import '../widgets/brand_cards.dart';
import '../widgets/common_widgets.dart';
import '../widgets/hero_banner_card.dart';

/// Screen 03 — Universal Rewards Homepage (Shop & Save).
///
/// Faithfully implements the uploaded Saalai TV Shop & Save visual layout while
/// remaining 100% dynamically themed and driven by `HnfAppConfig` for all 7 apps.
class HnfExploreScreen extends StatelessWidget {
  const HnfExploreScreen({
    super.key,
    required this.controller,
    required this.onOpenLocation,
    required this.onOpenSearch,
    required this.onOpenFavourites,
    required this.onOpenNotifications,
    required this.onOpenHeroCta,
    required this.onOpenBrand,
    required this.onOpenSeeAllNational,
    required this.onOpenSeeAllLocal,
    required this.onOpenFilters,
    required this.onOpenMyCards,
    required this.onOpenMyRewards,
    required this.onOpenActivity,
    required this.onOpenAccount,
    this.isEmbeddedInHostTab = false,
    this.showTopQuickTabs,
    this.onExitModule,
  });

  final HnfRewardsController controller;
  final VoidCallback onOpenLocation;
  final VoidCallback onOpenSearch;
  final VoidCallback onOpenFavourites;
  final VoidCallback onOpenNotifications;
  final VoidCallback onOpenHeroCta;
  final ValueChanged<HnfBrand> onOpenBrand;
  final VoidCallback onOpenSeeAllNational;
  final VoidCallback onOpenSeeAllLocal;
  final VoidCallback onOpenFilters;
  final VoidCallback onOpenMyCards;
  final VoidCallback onOpenMyRewards;
  final VoidCallback onOpenActivity;
  final VoidCallback onOpenAccount;
  final bool isEmbeddedInHostTab;
  final bool? showTopQuickTabs;
  final VoidCallback? onExitModule;

  bool get _renderTopQuickTabs => showTopQuickTabs ?? isEmbeddedInHostTab;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final config = controller.config!;
        final c = HnfRewardsColors.of(context);
        final scale = hnfTextScale(context);
        final popular = controller.explorePopularBrands;
        final locals = controller.exploreLocalBusinesses;

        return Scaffold(
          backgroundColor: c.surface,
          body: SafeArea(
            bottom: false,
            child: RefreshIndicator(
              onRefresh: () => controller.refreshCatalogue(alsoWallet: true),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.only(bottom: isEmbeddedInHostTab ? 112 : 24),
              children: [
                // 1. Header bar: logo mark + <APP NAME> / Shop & Save + circular icon buttons
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
                  child: Row(
                    children: [
                      if (onExitModule != null) ...[
                        InkWell(
                          onTap: onExitModule,
                          borderRadius: BorderRadius.circular(20),
                          child: Padding(
                            padding: const EdgeInsets.all(4),
                            child: Icon(
                              Icons.arrow_back_ios_new_rounded,
                              size: 19,
                              color: c.ink,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                      ],
                      if (config.networkLogoUrl != null)
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.network(
                            config.networkLogoUrl!,
                            width: 38,
                            height: 38,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => HnfRewardBagMark(
                              size: 38,
                              color: c.primary,
                              glyph: config.markGlyph,
                            ),
                          ),
                        )
                      else
                        HnfRewardBagMark(
                          size: 38,
                          color: c.primary,
                          glyph: config.markGlyph,
                        ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: isEmbeddedInHostTab
                            ? Text(
                                config.moduleSubtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: c.ink,
                                  fontSize: 18.5,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.25,
                                  height: 1.1,
                                ),
                              )
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    config.effectiveHeaderTitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: c.primary,
                                      fontSize: 17.5,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: -0.2,
                                      height: 1.05,
                                    ),
                                  ),
                                  Text(
                                    config.moduleSubtitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: c.ink,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      height: 1.15,
                                    ),
                                  ),
                                ],
                              ),
                      ),
                      HnfHeaderIconButton(
                        icon: Icons.search_rounded,
                        tooltip: 'Search brands',
                        size: 36,
                        onTap: onOpenSearch,
                      ),
                      if (config.features.enableFavourites) ...[
                        const SizedBox(width: 6),
                        HnfHeaderIconButton(
                          icon: Icons.favorite_border_rounded,
                          tooltip: 'Favourites',
                          size: 36,
                          badgeCount: controller.favouriteCount,
                          onTap: onOpenFavourites,
                        ),
                      ],
                      const SizedBox(width: 6),
                      HnfHeaderIconButton(
                        icon: Icons.notifications_none_rounded,
                        tooltip: 'Notifications',
                        size: 36,
                        badgeCount: controller.unreadNotificationCount,
                        onTap: onOpenNotifications,
                      ),
                    ],
                  ),
                ),

                // 2. Soft tinted Location selector pill
                if (config.features.enableLocation)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
                    child: Material(
                      color: c.primaryTint,
                      borderRadius: BorderRadius.circular(14),
                      child: InkWell(
                        onTap: onOpenLocation,
                        borderRadius: BorderRadius.circular(14),
                        child: Container(
                          padding: const EdgeInsets.fromLTRB(12, 9, 10, 9),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: c.primaryBorderTint),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.location_on_rounded,
                                color: c.primary,
                                size: 22,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      'Your location · Within ${controller.radiusKm.round()} km',
                                      style: TextStyle(
                                        color: c.inkMuted,
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                    const SizedBox(height: 1),
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Flexible(
                                          child: Text(
                                            controller.locationName,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: c.ink,
                                              fontSize: 13.8,
                                              fontWeight: FontWeight.w700,
                                              letterSpacing: -0.2,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 2),
                                        Icon(
                                          Icons.keyboard_arrow_down_rounded,
                                          size: 18,
                                          color: c.ink,
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 6.5,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(20),
                                  boxShadow: [
                                    BoxShadow(
                                      color:
                                          Colors.black.withValues(alpha: 0.06),
                                      blurRadius: 6,
                                      offset: const Offset(0, 2),
                                    ),
                                  ],
                                ),
                                child: Text(
                                  'Change',
                                  style: TextStyle(
                                    color: c.primary,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),

                // 2b. Top quick navigation buttons (My Cards | My Wallet | Activity)
                if (_renderTopQuickTabs)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
                    child: Row(
                      children: [
                        Expanded(
                          child: _TopQuickNavPill(
                            icon: Icons.credit_card_rounded,
                            label: 'My Cards',
                            badge: controller.activeCardCount > 0
                                ? '${controller.activeCardCount}'
                                : null,
                            onTap: onOpenMyCards,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _TopQuickNavPill(
                            icon: Icons.account_balance_wallet_outlined,
                            label: 'My Wallet',
                            onTap: onOpenMyRewards,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _TopQuickNavPill(
                            icon: Icons.receipt_long_outlined,
                            label: 'Activity',
                            onTap: onOpenActivity,
                          ),
                        ),
                      ],
                    ),
                  ),

                // 3. Dynamic promotional hero banner
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
                  child: HnfHeroBannerCard(
                    config: config,
                    onCtaTap: onOpenHeroCta,
                  ),
                ),

                // 4. Square category icon tiles (All, Groceries, Dining, Fashion, Travel, ...)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: SizedBox(
                    height: 64 + (scale - 1.0) * 26,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      itemCount: MockHnfRewardsRepository.categories.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 7),
                      itemBuilder: (context, index) {
                        final cat = MockHnfRewardsRepository.categories[index];
                        final selected = controller.selectedCategoryId == cat.id;
                        return GestureDetector(
                          onTap: () => controller.selectCategory(cat.id),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 160),
                            width: (65 + (scale - 1.0) * 32).clamp(65, 108),
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            decoration: BoxDecoration(
                              color: selected ? c.primary : c.surfaceMuted,
                              borderRadius: BorderRadius.circular(14),
                              boxShadow: selected
                                  ? [
                                      BoxShadow(
                                        color: c.primary.withValues(alpha: 0.28),
                                        blurRadius: 8,
                                        offset: const Offset(0, 3),
                                      ),
                                    ]
                                  : null,
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  cat.icon,
                                  size: 22,
                                  color: selected ? Colors.white : c.inkSecondary,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  cat.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color:
                                        selected ? Colors.white : c.inkSecondary,
                                    fontSize: 10.6,
                                    fontWeight: selected
                                        ? FontWeight.w700
                                        : FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),

                // 5. Filter dropdown pills (Near Me, Favourites, Cashback, Open Now, Filters)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: SizedBox(
                    height: 31 + (scale - 1.0) * 16,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      children: [
                        _FilterPill(
                          label: 'Near Me',
                          icon: Icons.location_on_rounded,
                          active: controller.nearMeActive &&
                              !controller.favouritesOnly,
                          onTap: controller.toggleNearMe,
                        ),
                        const SizedBox(width: 5.5),
                        _FilterPill(
                          label: 'Favourites',
                          icon: Icons.star_rounded,
                          active: controller.favouritesOnly,
                          onTap: controller.toggleFavouritesOnly,
                        ),
                        const SizedBox(width: 5.5),
                        _FilterPill(
                          label: 'Cashback',
                          active:
                              controller.sortBy == HnfBrandSort.highestCashback,
                          onTap: controller.toggleSortCashback,
                        ),
                        const SizedBox(width: 5.5),
                        _FilterPill(
                          label: 'Open Now',
                          active: controller.openNowOnly,
                          onTap: controller.toggleOpenNowOnly,
                        ),
                        const SizedBox(width: 5.5),
                        _FilterPill(
                          label: 'Filters',
                          icon: Icons.tune_rounded,
                          active: false,
                          showChevron: false,
                          onTap: onOpenFilters,
                        ),
                      ],
                    ),
                  ),
                ),

                // 6. Popular Brands Near You
                _SectionHeader(
                  title: 'Popular Brands Near You',
                  onSeeAll: onOpenSeeAllNational,
                ),
                const SizedBox(height: 8),
                if (popular.isEmpty)
                  _InlineEmptyShelf(
                    label: 'No national brands match your current filters.',
                    onReset: controller.resetFilters,
                  )
                else
                  SizedBox(
                    height: 146 + (scale - 1.0) * 76,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      itemCount: popular.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (context, index) {
                        final brand = popular[index];
                        return HnfNationalBrandCard(
                          brand: brand,
                          width: (112 * (1 + (scale - 1.0) * 0.45)).clamp(112, 168),
                          isFavourite: controller.isFavourite(brand.id),
                          distanceLabelOverride:
                              controller.distanceLabelForBrand(brand),
                          onTap: () => onOpenBrand(brand),
                          onToggleFavourite: () =>
                              controller.toggleFavourite(brand.id),
                        );
                      },
                    ),
                  ),

                // 7. Local Businesses Near You (shown once at least one live local merchant is onboarded)
                if (config.features.showLocalBusinesses &&
                    controller.hasAnyLocalBusinesses) ...[
                  _SectionHeader(
                    title: 'Local Businesses Near You',
                    onSeeAll: onOpenSeeAllLocal,
                  ),
                  const SizedBox(height: 8),
                  if (locals.isEmpty)
                    _InlineEmptyShelf(
                      label: controller.nearMeActive &&
                              controller.selectedCategoryId == 'all' &&
                              !controller.favouritesOnly &&
                              !controller.openNowOnly
                          ? 'No local businesses within ${controller.radiusKm.round()} km of ${controller.locationName}.'
                          : 'No local businesses match your current filters.',
                      actionLabel: controller.nearMeActive &&
                              controller.selectedCategoryId == 'all' &&
                              !controller.favouritesOnly &&
                              !controller.openNowOnly
                          ? 'Radius'
                          : 'Reset',
                      onReset: controller.nearMeActive &&
                              controller.selectedCategoryId == 'all' &&
                              !controller.favouritesOnly &&
                              !controller.openNowOnly
                          ? onOpenLocation
                          : controller.resetFilters,
                    )
                  else
                    SizedBox(
                      height: 204 + (scale - 1.0) * 96,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        itemCount: locals.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 8),
                        itemBuilder: (context, index) {
                          final brand = locals[index];
                          return HnfLocalBusinessCard(
                            brand: brand,
                            width: (116 * (1 + (scale - 1.0) * 0.45)).clamp(116, 174),
                            isFavourite: controller.isFavourite(brand.id),
                            distanceLabelOverride:
                                controller.distanceLabelForBrand(brand),
                            onTap: () => onOpenBrand(brand),
                            onToggleFavourite: () =>
                                controller.toggleFavourite(brand.id),
                          );
                        },
                      ),
                    ),
                ],

                // 8. Below-the-fold Rewards Snapshot & Quick Shortcuts
                // (gives embedded host-tab users effortless access to My Cards, My Rewards & Activity
                // while keeping the first viewport identical to the uploaded sample UI).
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 18, 14, 0),
                  child: HnfSurfaceCard(
                    padding: const EdgeInsets.all(14),
                    backgroundColor: c.surfaceSubtle,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Available cashback',
                                    style: TextStyle(
                                      color: c.inkMuted,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Wrap(
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    spacing: 8,
                                    children: [
                                      Text(
                                        HnfMoney.format(
                                          controller
                                              .wallet.availableCashbackPence,
                                        ),
                                        style: TextStyle(
                                          color: c.cashbackGreen,
                                          fontSize: 22,
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: -0.4,
                                        ),
                                      ),
                                      Text(
                                        'Pending ${HnfMoney.format(controller.wallet.pendingCashbackPence)}',
                                        style: TextStyle(
                                          color: c.inkMuted,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            TextButton(
                              onPressed: onOpenMyRewards,
                              style: TextButton.styleFrom(
                                foregroundColor: c.primary,
                              ),
                              child: const Text(
                                'Manage >',
                                style: TextStyle(fontWeight: FontWeight.w700),
                              ),
                            ),
                          ],
                        ),
                        if (!_renderTopQuickTabs) ...[
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: _QuickShortcutTile(
                                  icon: Icons.credit_card_rounded,
                                  label: 'My Cards',
                                  badge: '${controller.activeCardCount}',
                                  onTap: onOpenMyCards,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _QuickShortcutTile(
                                  icon: Icons.account_balance_wallet_outlined,
                                  label: 'My Wallet',
                                  onTap: onOpenMyRewards,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _QuickShortcutTile(
                                  icon: Icons.receipt_long_outlined,
                                  label: 'Activity',
                                  onTap: onOpenActivity,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),

                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          '${controller.totalCatalogueCount} live GBP brands',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: c.inkMuted, fontSize: 11.5),
                        ),
                      ),
                      const SizedBox(width: 8),
                      GestureDetector(
                        onTap: onOpenAccount,
                        child: Text(
                          'Account & help',
                          style: TextStyle(
                            color: c.primary,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, required this.onSeeAll});

  final String title;
  final VoidCallback onSeeAll;

  @override
  Widget build(BuildContext context) {
    final c = HnfRewardsColors.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 13, 10, 0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: c.ink,
                fontSize: 16.5,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.3,
              ),
            ),
          ),
          const SizedBox(width: 8),
          InkWell(
            onTap: onSeeAll,
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'See All',
                    style: TextStyle(
                      color: c.primary,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 16,
                    color: c.primary,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({
    required this.label,
    required this.active,
    required this.onTap,
    this.icon,
    this.showChevron = true,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;
  final IconData? icon;
  final bool showChevron;

  @override
  Widget build(BuildContext context) {
    final c = HnfRewardsColors.of(context);
    final fg = active ? Colors.white : c.inkSecondary;
    return Material(
      color: active ? c.primary : Colors.white,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8.5),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: active ? c.primary : c.borderStrong),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 12.5, color: fg),
                const SizedBox(width: 3),
              ],
              Text(
                label,
                style: TextStyle(
                  color: fg,
                  fontSize: 10.7,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.15,
                ),
              ),
              if (showChevron) ...[
                const SizedBox(width: 1),
                Icon(Icons.keyboard_arrow_down_rounded, size: 14, color: fg),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _TopQuickNavPill extends StatelessWidget {
  const _TopQuickNavPill({
    required this.icon,
    required this.label,
    required this.onTap,
    this.badge,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final String? badge;

  @override
  Widget build(BuildContext context) {
    final c = HnfRewardsColors.of(context);
    return Material(
      color: c.surface,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: c.borderStrong),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.03),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          alignment: Alignment.center,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 17, color: c.primary),
                const SizedBox(width: 5),
                Text(
                  label,
                  maxLines: 1,
                  style: TextStyle(
                    color: c.ink,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.1,
                  ),
                ),
                if (badge != null) ...[
                  const SizedBox(width: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 1.5,
                    ),
                    decoration: BoxDecoration(
                      color: c.primaryTint,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      badge!,
                      style: TextStyle(
                        color: c.primary,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _QuickShortcutTile extends StatelessWidget {
  const _QuickShortcutTile({
    required this.icon,
    required this.label,
    required this.onTap,
    this.badge,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final String? badge;

  @override
  Widget build(BuildContext context) {
    final c = HnfRewardsColors.of(context);
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: c.border),
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 18, color: c.primary),
                  if (badge != null) ...[
                    const SizedBox(width: 4),
                    Text(
                      badge!,
                      style: TextStyle(
                        color: c.primary,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 4),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: c.ink,
                  fontSize: 11.2,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InlineEmptyShelf extends StatelessWidget {
  const _InlineEmptyShelf({
    required this.label,
    required this.onReset,
    this.actionLabel = 'Reset',
  });

  final String label;
  final VoidCallback onReset;
  final String actionLabel;

  @override
  Widget build(BuildContext context) {
    final c = HnfRewardsColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
        decoration: BoxDecoration(
          color: c.surfaceMuted,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(color: c.inkMuted, fontSize: 12.5),
              ),
            ),
            TextButton(
              onPressed: onReset,
              style: TextButton.styleFrom(foregroundColor: c.primary),
              child: Text(
                actionLabel,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
