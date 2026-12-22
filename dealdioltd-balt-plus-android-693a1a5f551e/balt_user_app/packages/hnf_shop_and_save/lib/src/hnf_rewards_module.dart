import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'data/app_presets.dart';
import 'data/hnf_rewards_repository.dart';
import 'models/app_config.dart';
import 'models/brand_models.dart';
import 'models/voucher_models.dart';
import 'screens/account_connection_screen.dart';
import 'screens/activity_support_screens.dart';
import 'screens/brand_detail_screen.dart';
import 'screens/brand_listing_screen.dart';
import 'screens/checkout_screens.dart';
import 'screens/explore_screen.dart';
import 'screens/location_screen.dart';
import 'screens/my_cards_screens.dart';
import 'screens/my_rewards_screens.dart';
import 'state/hnf_rewards_controller.dart';
import 'theme/hnf_rewards_theme.dart';

/// Public entry point for embedding **HNF Shop & Save** into any host app.
///
/// Supports two integration modes:
/// 1. [HnfRewardsModule.open] — opens the full 4-tab standalone module
///    (`Explore | My Cards | My Rewards | Activity`) from a single `Rewards`
///    button in the host app, with automatic account connection.
/// 2. [HnfRewardsTabView] — embeds the Shop & Save Explore screen directly
///    inside a host app's existing bottom navigation `Rewards` tab (matching the
///    Saalai TV `Saalai TV | Rewards | Live TV | Radio | Profile` layout).
class HnfRewardsModule {
  const HnfRewardsModule._();

  static Future<void> open(
    BuildContext context, {
    required HnfAppKey appKey,
    required HnfHostSession session,
    HnfRewardsRepository? repository,
    HnfRewardsController? existingController,
    bool showConnectionSplash = true,
    HnfRewardsColors? hostColorsOverride,
  }) {
    return Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => _HnfStandaloneModulePage(
          appKey: appKey,
          session: session,
          repository: repository,
          existingController: existingController,
          showConnectionSplash: showConnectionSplash,
          hostColorsOverride: hostColorsOverride,
        ),
      ),
    );
  }
}

/// Embedded Rewards tab widget for host apps that retain their own bottom bar.
class HnfRewardsTabView extends StatefulWidget {
  const HnfRewardsTabView({
    super.key,
    required this.appKey,
    required this.session,
    this.repository,
    this.controller,
    this.navigatorKey,
    this.onAtRootChanged,
    this.hostColorsOverride,
  });

  final HnfAppKey appKey;
  final HnfHostSession session;
  final HnfRewardsRepository? repository;
  final HnfRewardsController? controller;
  final GlobalKey<NavigatorState>? navigatorKey;

  /// Notifies the host app when the embedded Rewards tab enters (`false`) or
  /// returns to (`true`) its root Explore screen, so host floating bottom bars
  /// can hide on pushed sub-screens (e.g. My Wallet, My Cards, Checkout).
  final ValueChanged<bool>? onAtRootChanged;

  /// Optional dynamic color override pushed from the host app's Super Admin theme.
  final HnfRewardsColors? hostColorsOverride;

  @override
  State<HnfRewardsTabView> createState() => _HnfRewardsTabViewState();
}

class _HnfNestedRouteObserver extends NavigatorObserver {
  _HnfNestedRouteObserver(this._onAtRootChanged);

  final ValueChanged<bool> _onAtRootChanged;
  final List<Route<dynamic>> _routes = <Route<dynamic>>[];
  bool? _lastAtRoot;

  void _notify() {
    final atRoot = _routes.length <= 1;
    if (_lastAtRoot == atRoot) return;
    _lastAtRoot = atRoot;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _onAtRootChanged(atRoot);
    });
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _routes.add(route);
    _notify();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _routes.remove(route);
    _notify();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _routes.remove(route);
    _notify();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    final idx = oldRoute != null ? _routes.indexOf(oldRoute) : -1;
    if (idx >= 0 && newRoute != null) {
      _routes[idx] = newRoute;
    } else {
      if (oldRoute != null) _routes.remove(oldRoute);
      if (newRoute != null) _routes.add(newRoute);
    }
    _notify();
  }
}

class _HnfRewardsTabViewState extends State<HnfRewardsTabView> {
  late HnfRewardsController _controller;
  late final GlobalKey<NavigatorState> _navKey;
  late final _HnfNestedRouteObserver _routeObserver;
  final GlobalKey<ScaffoldMessengerState> _messengerKey =
      GlobalKey<ScaffoldMessengerState>();
  bool _ownsController = false;
  Timer? _pendingPollTimer;

  @override
  void initState() {
    super.initState();
    _navKey = widget.navigatorKey ?? GlobalKey<NavigatorState>();
    _routeObserver = _HnfNestedRouteObserver((atRoot) {
      if (mounted) widget.onAtRootChanged?.call(atRoot);
    });
    _bindController();
    _pendingPollTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (mounted &&
          _controller.isLiveConnected &&
          _controller.wallet.pendingCashbackPence > 0) {
        _controller.refreshFromBackend();
      }
    });
  }

  @override
  void didUpdateWidget(covariant HnfRewardsTabView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.appKey != widget.appKey ||
        oldWidget.controller != widget.controller) {
      _controller.removeListener(_onControllerChanged);
      if (_ownsController) _controller.dispose();
      _bindController();
    }
  }

  void _bindController() {
    if (widget.controller != null) {
      _controller = widget.controller!;
      _ownsController = false;
    } else {
      _controller = HnfRewardsController(
        appKey: widget.appKey,
        session: widget.session,
        repository: widget.repository,
      );
      _ownsController = true;
    }
    _controller.addListener(_onControllerChanged);
    if (_controller.connectionStatus == HnfConnectionStatus.idle) {
      _controller.initialize();
    }
  }

  void _onControllerChanged() {
    if (!mounted) return;
    final alert = _controller.consumeCashbackBanner();
    if (alert != null) {
      final messenger = _messengerKey.currentState;
      if (messenger != null) {
        _showCashbackBannerWithMessenger(
          messenger,
          alert,
          onView: () => _pushThemed(HnfNotificationsScreen(controller: _controller)),
        );
      }
    }
  }

  @override
  void dispose() {
    _pendingPollTimer?.cancel();
    _controller.removeListener(_onControllerChanged);
    if (_ownsController) _controller.dispose();
    super.dispose();
  }

  ThemeData _themeFor(HnfAppConfig cfg) {
    final override = widget.hostColorsOverride;
    if (override != null) {
      return buildHnfRewardsTheme(override, fontFamily: cfg.fontFamily);
    }
    return buildHnfRewardsThemeFromConfig(cfg);
  }

  void _pushThemed(Widget page) {
    _navKey.currentState?.push<void>(
      MaterialPageRoute<void>(builder: (_) => page),
    );
  }

  void _openBrand(HnfBrand brand) {
    _pushThemed(
      HnfBrandDetailScreen(
        controller: _controller,
        brand: brand,
        onBuyGiftCard: () => _openCheckout(brand),
      ),
    );
  }

  void _openCheckout(HnfBrand brand) {
    _pushThemed(
      HnfChooseAmountScreen(
        controller: _controller,
        brand: brand,
        onViewIssuedCard: (HnfGiftCard card) {
          _navKey.currentState?.popUntil((route) => route.isFirst);
          _pushThemed(
            HnfVoucherDetailScreen(controller: _controller, cardId: card.id),
          );
        },
        onContinueShopping: () {
          _navKey.currentState?.popUntil((route) => route.isFirst);
        },
      ),
    );
  }

  void _openListing(HnfListingMode mode, {bool focusSearch = false}) {
    _pushThemed(
      HnfBrandListingScreen(
        controller: _controller,
        mode: mode,
        initialFocusSearch: focusSearch,
        onOpenBrand: _openBrand,
      ),
    );
  }

  void _openMyCards() {
    _pushThemed(
      HnfMyCardsScreen(
        controller: _controller,
        showBackButton: true,
        onBrowseBrands: () {
          _navKey.currentState?.popUntil((route) => route.isFirst);
        },
      ),
    );
  }

  void _openMyRewards() {
    _pushThemed(
      HnfMyRewardsScreen(
        controller: _controller,
        showBackButton: true,
        onBrowseBrands: () => _openListing(HnfListingMode.allNational),
        onOpenActivity: _openActivity,
      ),
    );
  }

  void _openActivity() {
    _pushThemed(
      HnfActivityScreen(
        controller: _controller,
        showBackButton: true,
        onOpenAccount: _openAccount,
      ),
    );
  }

  void _openAccount() {
    _pushThemed(
      HnfAccountPrivacyScreen(
        controller: _controller,
        onOpenLocation: () =>
            _pushThemed(HnfLocationScreen(controller: _controller)),
      ),
    );
  }

  Widget _buildTabRoot(BuildContext routeCtx) {
    return ListenableBuilder(
      listenable: _controller,
      builder: (themedCtx, _) {
        final cfg = _controller.config ?? HnfAppPresets.forApp(widget.appKey);
        if (!_controller.isReady) {
          return HnfAccountConnectionScreen(
            controller: _controller,
            onContinue: () {},
          );
        }
        return HnfExploreScreen(
          controller: _controller,
          isEmbeddedInHostTab: true,
          showTopQuickTabs: true,
          onOpenLocation: () =>
              _pushThemed(HnfLocationScreen(controller: _controller)),
          onOpenSearch: () => _openListing(
            HnfListingMode.search,
            focusSearch: true,
          ),
          onOpenFavourites: () => _openListing(HnfListingMode.favourites),
          onOpenNotifications: () => _pushThemed(
            HnfNotificationsScreen(controller: _controller),
          ),
          onOpenHeroCta: () => openHnfDestination(
            themedCtx,
            _controller,
            cfg.heroBanner.ctaDestination,
          ),
          onOpenBrand: _openBrand,
          onOpenSeeAllNational: () => _openListing(HnfListingMode.allNational),
          onOpenSeeAllLocal: () => _openListing(HnfListingMode.localBusinesses),
          onOpenFilters: () => showHnfFilterSheet(themedCtx, _controller),
          onOpenMyCards: _openMyCards,
          onOpenMyRewards: _openMyRewards,
          onOpenActivity: _openActivity,
          onOpenAccount: _openAccount,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final cfg = _controller.config ?? HnfAppPresets.forApp(widget.appKey);
        final hnfTheme = _themeFor(cfg);
        final isDarkSurface = hnfTheme.brightness == Brightness.dark;
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: (isDarkSurface
                  ? SystemUiOverlayStyle.light
                  : SystemUiOverlayStyle.dark)
              .copyWith(
            statusBarColor: Colors.transparent,
            statusBarIconBrightness:
                isDarkSurface ? Brightness.light : Brightness.dark,
            statusBarBrightness:
                isDarkSurface ? Brightness.dark : Brightness.light,
          ),
          child: Theme(
            data: hnfTheme,
            child: ScaffoldMessenger(
              key: _messengerKey,
              child: Navigator(
                key: _navKey,
                observers: [_routeObserver],
                onGenerateRoute: (_) => MaterialPageRoute<void>(
                  builder: _buildTabRoot,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _HnfStandaloneModulePage extends StatefulWidget {
  const _HnfStandaloneModulePage({
    required this.appKey,
    required this.session,
    this.repository,
    this.existingController,
    required this.showConnectionSplash,
    this.hostColorsOverride,
  });

  final HnfAppKey appKey;
  final HnfHostSession session;
  final HnfRewardsRepository? repository;
  final HnfRewardsController? existingController;
  final bool showConnectionSplash;
  final HnfRewardsColors? hostColorsOverride;

  @override
  State<_HnfStandaloneModulePage> createState() =>
      _HnfStandaloneModulePageState();
}

class _HnfStandaloneModulePageState extends State<_HnfStandaloneModulePage> {
  late final HnfRewardsController _controller;
  final GlobalKey<NavigatorState> _moduleNavKey = GlobalKey<NavigatorState>();
  final GlobalKey<ScaffoldMessengerState> _messengerKey =
      GlobalKey<ScaffoldMessengerState>();
  late final ValueNotifier<bool> _passedSplashNotifier;
  final ValueNotifier<int> _tabIndexNotifier = ValueNotifier<int>(0);
  bool _ownsController = false;
  Timer? _pendingPollTimer;

  @override
  void initState() {
    super.initState();
    _passedSplashNotifier = ValueNotifier<bool>(!widget.showConnectionSplash);
    if (widget.existingController != null) {
      _controller = widget.existingController!;
    } else {
      _controller = HnfRewardsController(
        appKey: widget.appKey,
        session: widget.session,
        repository: widget.repository,
      );
      _ownsController = true;
    }
    _controller.addListener(_onControllerChanged);
    _pendingPollTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (mounted &&
          _controller.isLiveConnected &&
          _controller.wallet.pendingCashbackPence > 0) {
        _controller.refreshFromBackend();
      }
    });
    _boot();
  }

  void _onControllerChanged() {
    if (!mounted) return;
    final alert = _controller.consumeCashbackBanner();
    if (alert != null) {
      final messenger = _messengerKey.currentState;
      if (messenger != null) {
        _showCashbackBannerWithMessenger(
          messenger,
          alert,
          onView: () => _push(HnfNotificationsScreen(controller: _controller)),
        );
      }
    }
  }

  Future<void> _boot() async {
    if (_controller.connectionStatus == HnfConnectionStatus.idle) {
      await _controller.initialize();
    }
    if (widget.showConnectionSplash && mounted) {
      await Future<void>.delayed(const Duration(milliseconds: 650));
      if (mounted && _controller.isReady) {
        _passedSplashNotifier.value = true;
      }
    }
  }

  @override
  void dispose() {
    _pendingPollTimer?.cancel();
    _controller.removeListener(_onControllerChanged);
    _passedSplashNotifier.dispose();
    _tabIndexNotifier.dispose();
    if (_ownsController) _controller.dispose();
    super.dispose();
  }

  void _exitModule() {
    if (mounted) Navigator.of(context).pop();
  }

  void _push(Widget page) {
    _moduleNavKey.currentState?.push<void>(
      MaterialPageRoute<void>(builder: (_) => page),
    );
  }

  void _openBrand(HnfBrand brand) {
    _push(
      HnfBrandDetailScreen(
        controller: _controller,
        brand: brand,
        onBuyGiftCard: () => _push(
          HnfChooseAmountScreen(
            controller: _controller,
            brand: brand,
            onViewIssuedCard: (card) {
              _tabIndexNotifier.value = 1;
              _moduleNavKey.currentState?.popUntil((r) => r.isFirst);
              _push(
                HnfVoucherDetailScreen(
                  controller: _controller,
                  cardId: card.id,
                ),
              );
            },
            onContinueShopping: () {
              _tabIndexNotifier.value = 0;
              _moduleNavKey.currentState?.popUntil((r) => r.isFirst);
            },
          ),
        ),
      ),
    );
  }

  void _openListing(
    HnfListingMode mode, {
    bool focusSearch = false,
  }) {
    _push(
      HnfBrandListingScreen(
        controller: _controller,
        mode: mode,
        initialFocusSearch: focusSearch,
        onOpenBrand: _openBrand,
      ),
    );
  }

  void _openAccount() {
    _push(
      HnfAccountPrivacyScreen(
        controller: _controller,
        onOpenLocation: () => _push(HnfLocationScreen(controller: _controller)),
      ),
    );
  }

  Widget _buildModuleRoot(BuildContext themedCtx) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        _controller,
        _passedSplashNotifier,
        _tabIndexNotifier,
      ]),
      builder: (ctx, _) {
        final cfg = _controller.config ?? HnfAppPresets.forApp(widget.appKey);
        final colors = HnfRewardsColors.fromConfig(cfg);
        final tabIndex = _tabIndexNotifier.value;
        if (!_controller.isReady || !_passedSplashNotifier.value) {
          return HnfAccountConnectionScreen(
            controller: _controller,
            showContinueButton: true,
            onContinue: () => _passedSplashNotifier.value = true,
            onClose: _exitModule,
          );
        }
        return Scaffold(
          body: IndexedStack(
            index: tabIndex,
            children: [
              HnfExploreScreen(
                controller: _controller,
                onExitModule: _exitModule,
                onOpenLocation: () =>
                    _push(HnfLocationScreen(controller: _controller)),
                onOpenSearch: () => _openListing(
                  HnfListingMode.search,
                  focusSearch: true,
                ),
                onOpenFavourites: () => _openListing(HnfListingMode.favourites),
                onOpenNotifications: () =>
                    _push(HnfNotificationsScreen(controller: _controller)),
                onOpenHeroCta: () {
                  _tabIndexNotifier.value = 2;
                  openHnfDestination(
                    ctx,
                    _controller,
                    cfg.heroBanner.ctaDestination,
                  );
                },
                onOpenBrand: _openBrand,
                onOpenSeeAllNational: () =>
                    _openListing(HnfListingMode.allNational),
                onOpenSeeAllLocal: () =>
                    _openListing(HnfListingMode.localBusinesses),
                onOpenFilters: () => showHnfFilterSheet(ctx, _controller),
                onOpenMyCards: () => _tabIndexNotifier.value = 1,
                onOpenMyRewards: () => _tabIndexNotifier.value = 2,
                onOpenActivity: () => _tabIndexNotifier.value = 3,
                onOpenAccount: _openAccount,
              ),
              HnfMyCardsScreen(
                controller: _controller,
                onBrowseBrands: () => _tabIndexNotifier.value = 0,
              ),
              HnfMyRewardsScreen(
                controller: _controller,
                onBrowseBrands: () => _tabIndexNotifier.value = 0,
                onOpenActivity: () => _tabIndexNotifier.value = 3,
              ),
              HnfActivityScreen(
                controller: _controller,
                onOpenAccount: _openAccount,
              ),
            ],
          ),
          bottomNavigationBar: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: colors.border)),
            ),
            child: NavigationBar(
              height: 64 + (hnfTextScale(ctx) - 1.0) * 18,
              backgroundColor: colors.surface,
              indicatorColor: colors.primaryTint,
              selectedIndex: tabIndex,
              onDestinationSelected: (i) => _tabIndexNotifier.value = i,
              labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
              destinations: [
                NavigationDestination(
                  icon: const Icon(Icons.explore_outlined),
                  selectedIcon:
                      Icon(Icons.explore_rounded, color: colors.primary),
                  label: 'Explore',
                ),
                NavigationDestination(
                  icon: const Icon(Icons.credit_card_outlined),
                  selectedIcon: Icon(
                    Icons.credit_card_rounded,
                    color: colors.primary,
                  ),
                  label: 'My Cards',
                ),
                NavigationDestination(
                  icon: const Icon(Icons.account_balance_wallet_outlined),
                  selectedIcon: Icon(
                    Icons.account_balance_wallet_rounded,
                    color: colors.primary,
                  ),
                  label: 'My Wallet',
                ),
                NavigationDestination(
                  icon: const Icon(Icons.receipt_long_outlined),
                  selectedIcon: Icon(
                    Icons.receipt_long_rounded,
                    color: colors.primary,
                  ),
                  label: 'Activity',
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final cfg = _controller.config ?? HnfAppPresets.forApp(widget.appKey);
        final override = widget.hostColorsOverride;
        final hnfTheme = override != null
            ? buildHnfRewardsTheme(override, fontFamily: cfg.fontFamily)
            : buildHnfRewardsThemeFromConfig(cfg);
        final isDarkSurface = hnfTheme.brightness == Brightness.dark;
        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) return;
            final nav = _moduleNavKey.currentState;
            if (nav != null && nav.canPop()) {
              nav.pop();
            } else {
              _exitModule();
            }
          },
          child: AnnotatedRegion<SystemUiOverlayStyle>(
            value: (isDarkSurface
                    ? SystemUiOverlayStyle.light
                    : SystemUiOverlayStyle.dark)
                .copyWith(
              statusBarColor: Colors.transparent,
              statusBarIconBrightness:
                  isDarkSurface ? Brightness.light : Brightness.dark,
              statusBarBrightness:
                  isDarkSurface ? Brightness.dark : Brightness.light,
            ),
            child: Theme(
              data: hnfTheme,
              child: ScaffoldMessenger(
                key: _messengerKey,
                child: Navigator(
                  key: _moduleNavKey,
                  onGenerateRoute: (_) => MaterialPageRoute<void>(
                    builder: _buildModuleRoot,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

void _showCashbackBannerWithMessenger(
  ScaffoldMessengerState messenger,
  HnfNotificationItem alert, {
  required VoidCallback onView,
}) {
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: const Color(0xFF0A8A3E),
        duration: const Duration(seconds: 5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        content: Row(
          children: [
            const Icon(
              Icons.notifications_active_rounded,
              color: Colors.white,
              size: 22,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    alert.title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5,
                    ),
                  ),
                  Text(
                    alert.body,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        action: SnackBarAction(
          label: 'View',
          textColor: Colors.white,
          onPressed: onView,
        ),
      ),
    );
}
