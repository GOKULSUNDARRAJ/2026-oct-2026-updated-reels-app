import 'package:flutter/material.dart';

import '../data/mock_hnf_rewards_repository.dart';
import '../models/brand_models.dart';
import '../state/hnf_rewards_controller.dart';
import '../theme/hnf_rewards_theme.dart';
import '../widgets/brand_cards.dart';
import '../widgets/common_widgets.dart';
import 'location_screen.dart';
import 'nearby_map_screen.dart';

enum HnfListingMode {
  allNational,
  nearby,
  localBusinesses,
  favourites,
  search,
  onlineOnly,
}

/// Screens 04, 05, 07, 29, 30, 31, 32, 34, 35.
class HnfBrandListingScreen extends StatefulWidget {
  const HnfBrandListingScreen({
    super.key,
    required this.controller,
    required this.mode,
    required this.onOpenBrand,
    this.initialFocusSearch = false,
  });

  final HnfRewardsController controller;
  final HnfListingMode mode;
  final ValueChanged<HnfBrand> onOpenBrand;
  final bool initialFocusSearch;

  @override
  State<HnfBrandListingScreen> createState() => _HnfBrandListingScreenState();
}

class _HnfBrandListingScreenState extends State<HnfBrandListingScreen> {
  late final TextEditingController _searchCtrl;
  bool _isGrid = true;
  late bool _onlineOnly;
  String _localQuery = '';

  @override
  void initState() {
    super.initState();
    _onlineOnly = widget.mode == HnfListingMode.onlineOnly;
    _localQuery = widget.controller.searchQuery;
    _searchCtrl = TextEditingController(text: _localQuery);
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  String get _title {
    switch (widget.mode) {
      case HnfListingMode.allNational:
        return 'Popular Brands';
      case HnfListingMode.nearby:
        return 'Nearby Stores';
      case HnfListingMode.localBusinesses:
        return 'Local Businesses';
      case HnfListingMode.favourites:
        return 'My Favourites';
      case HnfListingMode.search:
        return 'Search Brands';
      case HnfListingMode.onlineOnly:
        return 'Online-Only Brands';
    }
  }

  HnfBrandKind? get _kindFilter {
    if (widget.mode == HnfListingMode.allNational) return HnfBrandKind.national;
    if (widget.mode == HnfListingMode.localBusinesses) {
      return HnfBrandKind.local;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final c = HnfRewardsColors.of(context);
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final ctrl = widget.controller;
        final isFavMode = widget.mode == HnfListingMode.favourites;
        final isRadiusScoped = (widget.mode == HnfListingMode.nearby ||
                widget.mode == HnfListingMode.localBusinesses) &&
            !_onlineOnly &&
            _localQuery.isEmpty;
        final items = ctrl.queryBrands(
          kind: _kindFilter,
          featuredFirst: _localQuery.isEmpty,
          overrideFavouritesOnly: isFavMode ? true : null,
          overrideOnlineOnly: _onlineOnly,
          overrideCategoryId: isFavMode ? 'all' : null,
          query: _localQuery,
          ignoreRadius: !isRadiusScoped,
          forceRadius: widget.mode == HnfListingMode.nearby,
        );

        return Scaffold(
          appBar: AppBar(
            title: Text(_title),
            actions: [
              if (!_onlineOnly)
                IconButton(
                  tooltip: 'Map view',
                  icon: const Icon(Icons.map_outlined),
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => HnfNearbyMapScreen(
                          controller: ctrl,
                          onOpenBrand: widget.onOpenBrand,
                        ),
                      ),
                    );
                  },
                ),
              IconButton(
                tooltip: _isGrid ? 'List view' : 'Grid view',
                icon: Icon(
                  _isGrid ? Icons.view_list_rounded : Icons.grid_view_rounded,
                ),
                onPressed: () => setState(() => _isGrid = !_isGrid),
              ),
              IconButton(
                tooltip: 'Filter & sort',
                icon: const Icon(Icons.tune_rounded),
                onPressed: () => showHnfFilterSheet(context, ctrl),
              ),
            ],
          ),
          body: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
                child: TextField(
                  controller: _searchCtrl,
                  autofocus: widget.initialFocusSearch,
                  onChanged: (v) => setState(() => _localQuery = v),
                  decoration: InputDecoration(
                    hintText: 'Search brands, shops and restaurants',
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    suffixIcon: _localQuery.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.close_rounded, size: 18),
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() => _localQuery = '');
                            },
                          )
                        : null,
                  ),
                ),
              ),
              if (!isFavMode)
                SizedBox(
                  height: 36,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    children: [
                      for (final cat in MockHnfRewardsRepository.categories)
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            label: Text(cat.label),
                            selected: ctrl.selectedCategoryId == cat.id,
                            onSelected: (_) => ctrl.selectCategory(cat.id),
                            selectedColor: c.primary,
                            labelStyle: TextStyle(
                              color: ctrl.selectedCategoryId == cat.id
                                  ? Colors.white
                                  : c.inkSecondary,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                            side: BorderSide(color: c.borderStrong),
                            backgroundColor: Colors.white,
                            showCheckmark: false,
                          ),
                        ),
                      FilterChip(
                        label: const Text('Online only'),
                        selected: _onlineOnly,
                        onSelected: (v) => setState(() => _onlineOnly = v),
                        selectedColor: c.primaryTint,
                        checkmarkColor: c.primary,
                        labelStyle: TextStyle(
                          color: _onlineOnly ? c.primary : c.inkSecondary,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        isRadiusScoped
                            ? '${items.length} ${items.length == 1 ? 'result' : 'results'} · Within ${ctrl.radiusKm.round()} km · ${ctrl.locationName}'
                            : '${items.length} ${items.length == 1 ? 'result' : 'results'} · ${ctrl.locationName}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: c.inkMuted, fontSize: 12),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      switch (ctrl.sortBy) {
                        HnfBrandSort.nearest => 'Nearest first',
                        HnfBrandSort.highestCashback => 'Highest cashback',
                        HnfBrandSort.nameAZ => 'A–Z',
                      },
                      style: TextStyle(
                        color: c.primary,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: items.isEmpty
                    ? HnfEmptyState(
                        icon: isFavMode
                            ? Icons.favorite_border_rounded
                            : Icons.search_off_rounded,
                        title: isFavMode
                            ? 'No favourite brands yet'
                            : isRadiusScoped
                                ? 'No stores within ${ctrl.radiusKm.round()} km'
                                : 'No matching brands found',
                        subtitle: isFavMode
                            ? 'Tap the heart on any brand or local business to save it here. Saved brands stay available when your location changes.'
                            : isRadiusScoped
                                ? 'No stores were found within ${ctrl.radiusKm.round()} km of ${ctrl.locationName}. Increase your search radius or change location to see more.'
                                : 'Try another search term or clear your category and filter settings.',
                        actionLabel: isFavMode
                            ? null
                            : isRadiusScoped
                                ? 'Change search radius'
                                : 'Clear filters',
                        onAction: isFavMode
                            ? null
                            : isRadiusScoped
                                ? () {
                                    Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                        builder: (_) => HnfLocationScreen(
                                          controller: ctrl,
                                        ),
                                      ),
                                    );
                                  }
                                : () {
                                    _searchCtrl.clear();
                                    setState(() {
                                      _localQuery = '';
                                      _onlineOnly = false;
                                    });
                                    ctrl.resetFilters();
                                  },
                      )
                    : _isGrid
                        ? LayoutBuilder(
                            builder: (context, constraints) {
                              final scale = hnfTextScale(context);
                              final cols = constraints.maxWidth >= 840
                                  ? 4
                                  : constraints.maxWidth >= 560
                                      ? 3
                                      : 2;
                              final baseRatio =
                                  widget.mode == HnfListingMode.localBusinesses
                                      ? 0.72
                                      : 0.96;
                              return GridView.builder(
                                padding:
                                    const EdgeInsets.fromLTRB(14, 6, 14, 24),
                                gridDelegate:
                                    SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: cols,
                                  crossAxisSpacing: 10,
                                  mainAxisSpacing: 10,
                                  childAspectRatio:
                                      baseRatio / (1 + (scale - 1.0) * 0.45),
                                ),
                            itemCount: items.length,
                            itemBuilder: (context, index) {
                              final b = items[index];
                              if (b.isLocal) {
                                return HnfLocalBusinessCard(
                                  brand: b,
                                  width: null,
                                  isFavourite: ctrl.isFavourite(b.id),
                                  distanceLabelOverride:
                                      ctrl.distanceLabelForBrand(b),
                                  onTap: () => widget.onOpenBrand(b),
                                  onToggleFavourite: () =>
                                      ctrl.toggleFavourite(b.id),
                                );
                              }
                              return HnfNationalBrandCard(
                                brand: b,
                                width: null,
                                isFavourite: ctrl.isFavourite(b.id),
                                distanceLabelOverride:
                                    ctrl.distanceLabelForBrand(b),
                                onTap: () => widget.onOpenBrand(b),
                                onToggleFavourite: () =>
                                    ctrl.toggleFavourite(b.id),
                              );
                            },
                              );
                            },
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(14, 6, 14, 24),
                            itemCount: items.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 8),
                            itemBuilder: (context, index) {
                              final b = items[index];
                              return HnfSurfaceCard(
                                padding: const EdgeInsets.all(12),
                                onTap: () => widget.onOpenBrand(b),
                                child: Row(
                                  children: [
                                    if (b.isLocal)
                                      HnfMerchantCircleBadge(brand: b, size: 44)
                                    else
                                      Container(
                                        width: 44,
                                        height: 44,
                                        decoration: BoxDecoration(
                                          color: c.surfaceMuted,
                                          borderRadius:
                                              BorderRadius.circular(10),
                                        ),
                                        alignment: Alignment.center,
                                        child: Text(
                                          b.name.characters.first.toUpperCase(),
                                          style: TextStyle(
                                            color: c.primary,
                                            fontWeight: FontWeight.w700,
                                            fontSize: 18,
                                          ),
                                        ),
                                      ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            b.name,
                                            style: TextStyle(
                                              color: c.ink,
                                              fontWeight: FontWeight.w700,
                                              fontSize: 14.5,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            '${b.categorySubtitle} · ${ctrl.distanceLabelForBrand(b)}',
                                            style: TextStyle(
                                              color: c.inkMuted,
                                              fontSize: 12,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    HnfMintPill(
                                      label: b.shortCashbackPct,
                                      fontSize: 12,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 9,
                                        vertical: 5,
                                      ),
                                      borderRadius: 8,
                                    ),
                                    IconButton(
                                      icon: Icon(
                                        ctrl.isFavourite(b.id)
                                            ? Icons.favorite_rounded
                                            : Icons.favorite_border_rounded,
                                        color: ctrl.isFavourite(b.id)
                                            ? c.primary
                                            : c.inkMuted,
                                        size: 20,
                                      ),
                                      onPressed: () =>
                                          ctrl.toggleFavourite(b.id),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Screen 31 — Filter & sort bottom sheet.
Future<void> showHnfFilterSheet(
  BuildContext context,
  HnfRewardsController controller,
) {
  final inheritedTheme = Theme.of(context);
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (ctx) {
      return Theme(
        data: inheritedTheme,
        child: ListenableBuilder(
        listenable: controller,
        builder: (ctx, _) {
          final c = HnfRewardsColors.of(ctx);
          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Filter & Sort',
                      style: TextStyle(
                        color: c.ink,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    TextButton(
                      onPressed: controller.resetFilters,
                      child: const Text('Reset all'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  'Sort by',
                  style: TextStyle(
                    color: c.inkSecondary,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final entry in const [
                      (HnfBrandSort.nearest, 'Nearest first'),
                      (HnfBrandSort.highestCashback, 'Highest cashback'),
                      (HnfBrandSort.nameAZ, 'Name A–Z'),
                    ])
                      ChoiceChip(
                        label: Text(entry.$2),
                        selected: controller.sortBy == entry.$1,
                        onSelected: (_) => controller.setSort(entry.$1),
                        selectedColor: c.primary,
                        labelStyle: TextStyle(
                          color: controller.sortBy == entry.$1
                              ? Colors.white
                              : c.ink,
                          fontWeight: FontWeight.w600,
                        ),
                        showCheckmark: false,
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Favourites only'),
                  value: controller.favouritesOnly,
                  activeThumbColor: c.primary,
                  onChanged: (_) => controller.toggleFavouritesOnly(),
                ),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Open now'),
                  value: controller.openNowOnly,
                  activeThumbColor: c.primary,
                  onChanged: (_) => controller.toggleOpenNowOnly(),
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Apply filters'),
                ),
              ],
            ),
          );
        },
      ),
      );
    },
  );
}
