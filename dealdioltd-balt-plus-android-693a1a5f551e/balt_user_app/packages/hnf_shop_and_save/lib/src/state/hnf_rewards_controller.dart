import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../data/hnf_rewards_repository.dart';
import '../data/http_hnf_rewards_repository.dart';
import '../data/mock_hnf_rewards_repository.dart';
import '../models/app_config.dart';
import '../models/brand_models.dart';
import '../models/checkout_models.dart';
import '../models/location_models.dart';
import '../models/voucher_models.dart';
import '../models/wallet_models.dart';

enum HnfConnectionStatus { idle, connecting, connected, error, offline }

/// Scoped state controller for one application instance of Shop & Save.
///
/// Switching host app cleanly isolates config, wallet buckets, cards, ledger,
/// and favourites (never mixes tenant balances).
class HnfRewardsController extends ChangeNotifier {
  HnfRewardsController({
    required this.appKey,
    required this.session,
    HnfRewardsRepository? repository,
    this.hostSubscriptionBridge,
    this.externalCheckoutGateway,
  }) : repository = repository ?? MockHnfRewardsRepository();

  final HnfAppKey appKey;
  final HnfHostSession session;
  final HnfRewardsRepository repository;
  HnfHostSubscriptionBridge? hostSubscriptionBridge;
  HnfExternalCheckoutGateway? externalCheckoutGateway;

  void attachExternalCheckoutGateway(HnfExternalCheckoutGateway? gateway) {
    externalCheckoutGateway = gateway;
    notifyListeners();
  }

  void attachHostSubscriptionBridge(HnfHostSubscriptionBridge? bridge) {
    hostSubscriptionBridge = bridge;
    if (bridge != null) {
      unawaited(bridge.onWalletSynced(this));
    }
    notifyListeners();
  }

  HnfConnectionStatus connectionStatus = HnfConnectionStatus.idle;
  String? connectionError;
  HnfAppConfig? config;

  List<HnfBrand> _allBrands = const [];
  Set<String> _favouriteIds = <String>{};
  HnfWalletSummary _wallet = const HnfWalletSummary(
    availableCashbackPence: 0,
    pendingCashbackPence: 0,
    customerFundedPence: 0,
    reservedPence: 0,
    restrictedGiftCardPence: 0,
  );
  List<HnfGiftCard> _giftCards = const [];
  List<HnfLedgerEntry> _ledger = const [];
  HnfWalletOverview _walletOverview = const HnfWalletOverview();
  List<HnfCharityItem> _activeCharities = const [];
  List<HnfNotificationItem> _notifications = const [];
  final Set<String> _knownNotificationIds = <String>{};
  bool _hasLoadedLiveNotifications = false;
  HnfNotificationItem? _pendingCashbackBanner;
  final List<HnfSupportTicket> _tickets = [];
  final List<HnfOrder> _orders = [];

  // Discovery filter state
  String locationName = 'Uxbridge, London';
  double? locationLat = 51.5465;
  double? locationLng = -0.4785;
  String locationSource = 'preset';
  double radiusKm = 5.0;
  double get radiusMiles => radiusKm / 1.60934;
  final Map<String, HnfBranchPin> _liveBranchPins = {};
  bool _branchPinsFromGoogle = false;
  bool _googleMapsConfigured = false;
  String selectedCategoryId = 'all';
  bool nearMeActive = true;
  bool favouritesOnly = false;
  bool openNowOnly = false;
  HnfBrandSort sortBy = HnfBrandSort.nearest;
  String searchQuery = '';

  // Active checkout / order state
  HnfOrder? activeOrder;
  String? lastOrderError;
  bool isOfflineSimulated = false;
  int _orderSeq = 10025;
  int _journalSeq = 8850;
  int _receiptSeq = 10025;
  int _ticketSeq = 4020;

  // Notification preferences
  bool pushCashback = true;
  bool pushOffers = true;
  bool emailReceipts = true;

  bool get isReady =>
      connectionStatus == HnfConnectionStatus.connected && config != null;
  HttpHnfRewardsRepository? get _liveRepo =>
      repository is HttpHnfRewardsRepository
          ? repository as HttpHnfRewardsRepository
          : null;
  bool get isLiveConnected => _liveRepo?.isConnectedLive ?? false;
  HnfWalletSummary get wallet => _wallet;
  HnfWalletOverview get walletOverview => _walletOverview;
  List<HnfCharityItem> get activeCharities => List.unmodifiable(_activeCharities);
  List<HnfGiftCard> get giftCards => List.unmodifiable(_giftCards);
  List<HnfLedgerEntry> get ledger => List.unmodifiable(_ledger);
  List<HnfNotificationItem> get notifications =>
      List.unmodifiable(_notifications);
  HnfNotificationItem? get pendingCashbackBanner => _pendingCashbackBanner;

  HnfNotificationItem? consumeCashbackBanner() {
    final item = _pendingCashbackBanner;
    _pendingCashbackBanner = null;
    return item;
  }
  List<HnfSupportTicket> get tickets => List.unmodifiable(_tickets);
  List<HnfOrder> get orders => List.unmodifiable(_orders);
  Set<String> get favouriteIds => Set.unmodifiable(_favouriteIds);

  int get favouriteCount => _favouriteIds.length;
  bool get hasAnyLocalBusinesses => _allBrands.any((b) => b.isLocal);
  int get unreadNotificationCount =>
      _notifications.where((n) => n.isUnread).length;
  int get activeCardCount => _giftCards
      .where(
        (c) =>
            c.status == HnfGiftCardStatus.active ||
            c.status == HnfGiftCardStatus.partiallyUsed,
      )
      .length;

  List<HnfPaymentMethod> get paymentMethods =>
      config == null ? const [] : repository.getPaymentMethods(config!);

  Future<void> initialize({bool simulateError = false}) async {
    if (isOfflineSimulated) {
      connectionStatus = HnfConnectionStatus.offline;
      notifyListeners();
      return;
    }
    connectionStatus = HnfConnectionStatus.connecting;
    connectionError = null;
    notifyListeners();

    try {
      if (simulateError) {
        throw StateError('Unable to verify host account token (simulated).');
      }
      final loadedConfig = await repository.connectAndLoadConfig(
        appKey: appKey,
        session: session,
      );
      final catalogue = await repository.fetchCatalogue(loadedConfig);
      config = loadedConfig;
      locationName = loadedConfig.defaultLocation;
      final defaultCoords = coordsForLocality(loadedConfig.defaultLocation);
      locationLat = defaultCoords?.lat ?? 51.5465;
      locationLng = defaultCoords?.lng ?? -0.4785;
      locationSource = 'preset';
      _liveBranchPins.clear();
      _branchPinsFromGoogle = false;
      _allBrands = catalogue;
      _favouriteIds = Set<String>.from(repository.initialFavouriteIds(appKey));
      _giftCards = List<HnfGiftCard>.from(repository.initialGiftCards(appKey));
      _wallet = repository.initialWallet(appKey);
      _ledger = List<HnfLedgerEntry>.from(repository.initialLedger(appKey));
      _notifications =
          List<HnfNotificationItem>.from(repository.initialNotifications(appKey));
      if (isLiveConnected) {
        await refreshFromBackend();
      }
      connectionStatus = HnfConnectionStatus.connected;
    } catch (e) {
      connectionStatus = HnfConnectionStatus.error;
      connectionError = e.toString();
    }
    notifyListeners();
  }

  void setOfflineSimulated(bool value) {
    isOfflineSimulated = value;
    if (value) {
      connectionStatus = HnfConnectionStatus.offline;
    } else if (config != null) {
      connectionStatus = HnfConnectionStatus.connected;
    }
    notifyListeners();
  }

  bool isFavourite(String brandId) => _favouriteIds.contains(brandId);

  Future<void> refreshCatalogue({bool alsoWallet = false}) async {
    final live = _liveRepo;
    final cfg = config;
    if (live == null || !live.isConnectedLive || cfg == null) return;
    try {
      final fresh = await live.fetchCatalogue(cfg);
      _allBrands = fresh;
      notifyListeners();
    } catch (_) {
      // Keep previously loaded catalogue on transient refresh failure.
    }
    if (alsoWallet) {
      await refreshFromBackend();
    }
  }

  Future<void> refreshFromBackend() async {
    final live = _liveRepo;
    if (live == null || !live.isConnectedLive) return;
    final wl = await live.fetchWalletAndLedger();
    if (wl != null) {
      _wallet = wl.wallet;
      _ledger = wl.entries;
    }
    final ov = await live.fetchWalletOverview();
    if (ov != null) {
      _wallet = ov.wallet;
      _walletOverview = ov.overview;
    }
    if (appKey == HnfAppKey.charityRewards) {
      _activeCharities = await live.fetchActiveCharities();
    }
    final cards = await live.fetchGiftCards();
    if (cards != null) {
      _giftCards = cards;
    }
    final favs = await live.fetchFavourites();
    if (favs != null) {
      _favouriteIds = favs;
    }
    final notifs = await live.fetchNotifications();
    if (notifs != null) {
      if (_hasLoadedLiveNotifications && pushCashback) {
        for (final n in notifs) {
          if (n.isUnread && !_knownNotificationIds.contains(n.id)) {
            _pendingCashbackBanner = n;
            break;
          }
        }
      }
      for (final n in notifs) {
        _knownNotificationIds.add(n.id);
      }
      _hasLoadedLiveNotifications = true;
      _notifications = notifs;
    }
    if (appKey == HnfAppKey.redCherry && hostSubscriptionBridge != null) {
      final autoSub =
          hostSubscriptionBridge!.statusListenable.value.autoSubscribeEnabled;
      if (autoSub && _walletOverview.destination == HnfCashbackDestination.normal) {
        _walletOverview = _walletOverview.copyWith(
          destination: HnfCashbackDestination.subscription,
          destinationLabel: 'Subscription',
        );
      }
      unawaited(hostSubscriptionBridge!.onWalletSynced(this));
    }
    notifyListeners();
  }

  Future<({String code, String pin})?> revealLiveCard(String cardId) async {
    final live = _liveRepo;
    if (live == null || !live.isConnectedLive) return null;
    return live.revealGiftCard(cardId);
  }

  Future<String?> requestLiveRedemptionQr(String cardId) async {
    final live = _liveRepo;
    if (live == null || !live.isConnectedLive) return null;
    return live.issueRedemptionQr(cardId);
  }

  Future<List<Map<String, dynamic>>> fetchPendingMerchantPayments() async {
    final live = _liveRepo;
    if (live == null || !live.isConnectedLive) return const [];
    return live.fetchPendingPayments();
  }

  Future<Map<String, dynamic>?> respondMerchantPayment(
    String transactionId, {
    required bool approve,
  }) async {
    final live = _liveRepo;
    if (live == null || !live.isConnectedLive) return null;
    final res = await live.authoriseMerchantPayment(
      transactionId,
      approve: approve,
    );
    if (res != null && approve) {
      await refreshFromBackend();
    }
    return res;
  }

  Future<HnfOrder> startOrderLiveOrDemo({
    required HnfBrand brand,
    required HnfCheckoutQuote quote,
  }) async {
    lastOrderError = null;
    final live = _liveRepo;
    if (live == null || !live.isConnectedLive) {
      return startOrder(brand: brand, quote: quote);
    }
    final idem = 'mob-${appKey.apiKey}-${DateTime.now().millisecondsSinceEpoch}';
    final res = await live.createLiveOrder(
      brand: brand,
      faceValuePence: quote.faceValuePence,
      requestedWalletPence: quote.totalWalletUsedPence,
      paymentMethodId: quote.selectedMethodId,
      idempotencyKey: idem,
    );
    if (res == null) {
      if (live.strictLive) {
        final msg = live.lastError ??
            'Unable to create live order. Check your connection and try again.';
        lastOrderError = msg;
        notifyListeners();
        throw StateError(msg);
      }
      return startOrder(brand: brand, quote: quote);
    }
    final pState = _mapPaymentState(res['payment_state'] as String?);
    final sState = _mapSupplierState(res['supplier_state'] as String?);
    final methodLabel = quote.isWalletOnly
        ? 'Wallet only'
        : paymentMethods
            .firstWhere(
              (m) => m.id == quote.selectedMethodId,
              orElse: () => paymentMethods.first,
            )
            .label;
    final order = HnfOrder(
      orderId: res['order_id'] as String? ?? 'ord-live',
      orderRef: res['order_ref'] as String? ?? 'HNF-LIVE',
      idempotencyKey: idem,
      brandId: brand.id,
      brandName: brand.name,
      isLocal: brand.isLocal,
      faceValuePence: quote.faceValuePence,
      walletFundedUsedPence: quote.walletFundedUsedPence,
      walletCashbackUsedPence: quote.walletCashbackUsedPence,
      externalPaidPence: quote.externalShortfallPence,
      cashbackPence: quote.estimatedCashbackPence,
      paymentMethodLabel: methodLabel,
      paymentState: pState,
      supplierState: sState,
      issuedCardId: res['issued_card_id'] as String?,
      createdAt: DateTime.now(),
    );
    activeOrder = order;
    _orders.insert(0, order);
    if (sState == HnfSupplierState.issued) {
      await refreshFromBackend();
    } else {
      notifyListeners();
    }
    return order;
  }

  Future<HnfGiftCard?> confirmLiveSandboxOrDemo() async {
    lastOrderError = null;
    final live = _liveRepo;
    final order = activeOrder;
    if (live == null || !live.isConnectedLive || order == null) {
      return simulateIssueSuccess();
    }
    final res = await live.confirmSandboxOrder(order.orderId);
    if (res == null) {
      lastOrderError = live.lastError ??
          'Unable to confirm payment with live server. Please retry.';
      notifyListeners();
      return null;
    }
    final issuedId = res['issued_card_id'] as String?;
    final updated = order.copyWith(
      paymentState: _mapPaymentState(res['payment_state'] as String?),
      supplierState: _mapSupplierState(res['supplier_state'] as String?),
      issuedCardId: issuedId,
    );
    _replaceOrder(updated);
    activeOrder = updated;
    await refreshFromBackend();
    return issuedId != null ? findCardById(issuedId) : null;
  }

  static HnfPaymentState _mapPaymentState(String? s) {
    return switch (s) {
      'confirmed' => HnfPaymentState.confirmed,
      'failed' => HnfPaymentState.failed,
      'refunded' => HnfPaymentState.refunded,
      'cancelled' => HnfPaymentState.cancelled,
      'pending' => HnfPaymentState.pending,
      _ => HnfPaymentState.requiresAction,
    };
  }

  static HnfSupplierState _mapSupplierState(String? s) {
    return switch (s) {
      'issued' => HnfSupplierState.issued,
      'pending' => HnfSupplierState.pending,
      'unknown' => HnfSupplierState.unknown,
      'failed' => HnfSupplierState.failed,
      'cancelled' => HnfSupplierState.cancelled,
      _ => HnfSupplierState.notStarted,
    };
  }

  void toggleFavourite(String brandId) {
    final bool added;
    if (_favouriteIds.contains(brandId)) {
      _favouriteIds.remove(brandId);
      added = false;
    } else {
      _favouriteIds.add(brandId);
      added = true;
    }
    _liveRepo?.setFavourite(brandId, added);
    notifyListeners();
  }

  HnfBrand? findBrandById(String id) {
    for (final b in _allBrands) {
      if (b.id == id) return b;
    }
    return null;
  }

  void selectCategory(String categoryId) {
    selectedCategoryId = categoryId;
    notifyListeners();
  }

  void toggleNearMe() {
    nearMeActive = !nearMeActive;
    if (nearMeActive) sortBy = HnfBrandSort.nearest;
    notifyListeners();
  }

  void toggleFavouritesOnly() {
    favouritesOnly = !favouritesOnly;
    notifyListeners();
  }

  void toggleOpenNowOnly() {
    openNowOnly = !openNowOnly;
    notifyListeners();
  }

  void toggleSortCashback() {
    if (sortBy == HnfBrandSort.highestCashback) {
      sortBy = HnfBrandSort.nearest;
      nearMeActive = true;
    } else {
      sortBy = HnfBrandSort.highestCashback;
      nearMeActive = false;
    }
    notifyListeners();
  }

  void setSort(HnfBrandSort sort) {
    sortBy = sort;
    nearMeActive = sort == HnfBrandSort.nearest;
    notifyListeners();
  }

  /// Curated UK localities used when offline or when `GOOGLE_MAPS_API_KEY` is blank.
  static const List<HnfPlaceSuggestion> presetLocations = [
    HnfPlaceSuggestion(
      placeId: 'fallback:uxbridge',
      label: 'Uxbridge, London',
      mainText: 'Uxbridge',
      secondaryText: 'London, UK',
      lat: 51.5465,
      lng: -0.4785,
    ),
    HnfPlaceSuggestion(
      placeId: 'fallback:hillingdon',
      label: 'Hillingdon, UB10',
      mainText: 'Hillingdon',
      secondaryText: 'UB10, London, UK',
      lat: 51.5356,
      lng: -0.4494,
    ),
    HnfPlaceSuggestion(
      placeId: 'fallback:hayes',
      label: 'Hayes, UB3',
      mainText: 'Hayes',
      secondaryText: 'UB3, London, UK',
      lat: 51.5127,
      lng: -0.4211,
    ),
    HnfPlaceSuggestion(
      placeId: 'fallback:ruislip',
      label: 'Ruislip, HA4',
      mainText: 'Ruislip',
      secondaryText: 'HA4, London, UK',
      lat: 51.5762,
      lng: -0.4271,
    ),
    HnfPlaceSuggestion(
      placeId: 'fallback:harrow',
      label: 'Harrow, HA1',
      mainText: 'Harrow',
      secondaryText: 'HA1, London, UK',
      lat: 51.5806,
      lng: -0.3420,
    ),
    HnfPlaceSuggestion(
      placeId: 'fallback:central-london',
      label: 'Central London, W1',
      mainText: 'Central London',
      secondaryText: 'W1, UK',
      lat: 51.5072,
      lng: -0.1276,
    ),
    HnfPlaceSuggestion(
      placeId: 'fallback:birmingham',
      label: 'Birmingham, B2',
      mainText: 'Birmingham',
      secondaryText: 'B2, UK',
      lat: 52.4862,
      lng: -1.8904,
    ),
  ];

  static ({double lat, double lng})? coordsForLocality(String name) {
    final loc = name.toLowerCase();
    for (final p in presetLocations) {
      if (loc.contains(p.mainText.toLowerCase())) {
        return (lat: p.lat!, lng: p.lng!);
      }
    }
    if (loc.contains('london')) return (lat: 51.5072, lng: -0.1276);
    if (loc.contains('ealing') || loc.contains('w5')) return (lat: 51.5130, lng: -0.3089);
    if (loc.contains('hounslow') || loc.contains('tw3')) return (lat: 51.4673, lng: -0.3618);
    if (loc.contains('watford') || loc.contains('wd17')) return (lat: 51.6565, lng: -0.3903);
    if (loc.contains('slough') || loc.contains('sl1')) return (lat: 51.5105, lng: -0.5950);
    if (loc.contains('wembley') || loc.contains('ha9')) return (lat: 51.5523, lng: -0.2960);
    return null;
  }

  static double distanceKmBetween(
    double lat1,
    double lng1,
    double lat2,
    double lng2,
  ) {
    const r = 6371.0088;
    final dLat = (lat2 - lat1) * math.pi / 180;
    final dLng = (lng2 - lng1) * math.pi / 180;
    final a = math.pow(math.sin(dLat / 2), 2) +
        math.cos(lat1 * math.pi / 180) *
            math.cos(lat2 * math.pi / 180) *
            math.pow(math.sin(dLng / 2), 2);
    return 2 * r * math.asin(math.min(1.0, math.sqrt(a)));
  }

  static double _distanceMiles(double lat1, double lng1, double lat2, double lng2) {
    return distanceKmBetween(lat1, lng1, lat2, lng2) / 1.60934;
  }

  ({double lat, double lng})? get effectiveLocationCoords {
    if (locationLat != null && locationLng != null) {
      return (lat: locationLat!, lng: locationLng!);
    }
    return coordsForLocality(locationName);
  }

  /// Distance in kilometres from the user's selected location to [brand]'s
  /// live branch pin or saved store coordinates, falling back to static mock
  /// distances when offline. Returns `null` for online-only / national brands
  /// without physical store coordinates.
  double? distanceKmForBrand(HnfBrand brand) {
    final center = effectiveLocationCoords;
    final pin = _liveBranchPins[brand.id];
    if (pin != null && center != null) {
      return distanceKmBetween(center.lat, center.lng, pin.lat, pin.lng);
    }
    if (brand.latitude != null && brand.longitude != null && center != null) {
      return distanceKmBetween(
        center.lat,
        center.lng,
        brand.latitude!,
        brand.longitude!,
      );
    }
    if (brand.distanceMiles != null) {
      return brand.distanceMiles! * 1.60934;
    }
    return null;
  }

  static String formatDistanceKm(double km) {
    if (km < 0.1) return '< 0.1 km away';
    return '${km.toStringAsFixed(km >= 100 ? 0 : 1)} km away';
  }

  String distanceLabelForBrand(HnfBrand brand) {
    final dKm = distanceKmForBrand(brand);
    if (dKm != null) return formatDistanceKm(dKm);
    return brand.distanceLabel;
  }

  HnfBranchPin? branchPinFor(String brandId) => _liveBranchPins[brandId];
  bool get hasLiveBranchPins => _branchPinsFromGoogle && _liveBranchPins.isNotEmpty;
  int get liveBranchPinCount => _liveBranchPins.length;
  bool get googleMapsConfigured => _googleMapsConfigured;

  void setLocation(
    String name, {
    double? radiusKm,
    double? radius,
    double? lat,
    double? lng,
    String? source,
  }) {
    final trimmed = name.trim();
    final nameChanged = trimmed.isNotEmpty && trimmed != locationName;
    if (trimmed.isNotEmpty) locationName = trimmed;
    final nextRadiusKm = radiusKm ?? radius;
    final radiusExpanded = nextRadiusKm != null && nextRadiusKm > this.radiusKm;
    if (nextRadiusKm != null) {
      this.radiusKm = nextRadiusKm.clamp(1.0, 50.0);
      nearMeActive = true;
    }
    final coordsChanged = lat != null &&
        lng != null &&
        (lat != locationLat || lng != locationLng);
    if (lat != null && lng != null) {
      locationLat = lat;
      locationLng = lng;
    } else if (nameChanged) {
      final preset = coordsForLocality(trimmed);
      if (preset != null) {
        locationLat = preset.lat;
        locationLng = preset.lng;
      }
    }
    if (source != null) {
      locationSource = source;
    } else if (nameChanged) {
      locationSource = 'preset';
    }
    if (nameChanged || coordsChanged || (radiusExpanded && _branchPinsFromGoogle)) {
      _liveBranchPins.clear();
      _branchPinsFromGoogle = false;
    }
    notifyListeners();
  }

  Future<({bool configured, String source, List<HnfPlaceSuggestion> suggestions})>
      searchLocations(String query, {String? sessionToken}) async {
    final live = _liveRepo;
    if (live != null && live.isConnectedLive) {
      final res = await live.autocompleteLocations(
        query,
        sessionToken: sessionToken,
      );
      if (res != null) {
        _googleMapsConfigured = res.configured;
        return res;
      }
    }
    final q = query.trim().toLowerCase();
    final filtered = q.isEmpty
        ? presetLocations
        : presetLocations
            .where(
              (p) =>
                  p.label.toLowerCase().contains(q) ||
                  p.mainText.toLowerCase().contains(q) ||
                  p.secondaryText.toLowerCase().contains(q),
            )
            .toList();
    return (configured: false, source: 'fallback', suggestions: filtered);
  }

  Future<HnfResolvedLocation?> selectPlaceSuggestion(
    HnfPlaceSuggestion suggestion, {
    String? sessionToken,
  }) async {
    if (suggestion.lat != null && suggestion.lng != null) {
      return HnfResolvedLocation(
        label: suggestion.label,
        lat: suggestion.lat!,
        lng: suggestion.lng!,
        source: 'fallback',
      );
    }
    final live = _liveRepo;
    if (live != null && live.isConnectedLive) {
      return live.resolvePlace(suggestion.placeId, sessionToken: sessionToken);
    }
    final preset = coordsForLocality(suggestion.label);
    if (preset == null) return null;
    return HnfResolvedLocation(
      label: suggestion.label,
      lat: preset.lat,
      lng: preset.lng,
      source: 'fallback',
    );
  }

  Future<HnfResolvedLocation> reverseGeocode(double lat, double lng) async {
    final live = _liveRepo;
    if (live != null && live.isConnectedLive) {
      final res = await live.reverseGeocodeLocation(lat, lng);
      if (res != null) return res;
    }
    var best = presetLocations.first;
    var bestMiles = _distanceMiles(lat, lng, best.lat!, best.lng!);
    for (final p in presetLocations.skip(1)) {
      final d = _distanceMiles(lat, lng, p.lat!, p.lng!);
      if (d < bestMiles) {
        best = p;
        bestMiles = d;
      }
    }
    final label = bestMiles <= 15
        ? best.label
        : '${lat.toStringAsFixed(4)}, ${lng.toStringAsFixed(4)}';
    return HnfResolvedLocation(
      label: label,
      lat: lat,
      lng: lng,
      source: 'gps',
    );
  }

  Future<({bool configured, int resolvedCount})> loadNearbyBranchPins({
    required double lat,
    required double lng,
    required List<HnfBrand> brands,
  }) async {
    final live = _liveRepo;
    if (live == null || !live.isConnectedLive || brands.isEmpty) {
      return (configured: false, resolvedCount: 0);
    }
    final res = await live.fetchNearbyBranchPins(
      lat: lat,
      lng: lng,
      radiusMiles: radiusMiles,
      brands: brands,
    );
    if (res == null) return (configured: false, resolvedCount: 0);
    _googleMapsConfigured = res.configured;
    _liveBranchPins
      ..clear()
      ..addAll(res.pins);
    _branchPinsFromGoogle = res.source == 'google' && res.pins.isNotEmpty;
    notifyListeners();
    return (configured: res.configured, resolvedCount: res.pins.length);
  }

  void resetFilters() {
    selectedCategoryId = 'all';
    nearMeActive = true;
    favouritesOnly = false;
    openNowOnly = false;
    sortBy = HnfBrandSort.nearest;
    searchQuery = '';
    notifyListeners();
  }

  List<HnfBrand> queryBrands({
    HnfBrandKind? kind,
    bool featuredFirst = false,
    bool? overrideFavouritesOnly,
    bool? overrideOnlineOnly,
    String? overrideCategoryId,
    String? query,
    bool ignoreRadius = false,
    bool forceRadius = false,
  }) {
    final cat = overrideCategoryId ?? selectedCategoryId;
    final fav = overrideFavouritesOnly ?? favouritesOnly;
    final onlineOnly = overrideOnlineOnly ?? false;
    final q = (query ?? searchQuery).trim().toLowerCase();

    final list = _allBrands.where((b) {
      if (kind != null && b.kind != kind) return false;
      if (cat != 'all' && b.categoryId != cat) return false;
      if (fav && !_favouriteIds.contains(b.id)) return false;
      if (onlineOnly && !b.isOnlineOnly) return false;
      if (openNowOnly && !b.isOpenNow) return false;
      if (!ignoreRadius &&
          (forceRadius || nearMeActive) &&
          !fav &&
          !onlineOnly &&
          q.isEmpty) {
        final dKm = distanceKmForBrand(b);
        if (dKm != null && dKm > radiusKm) {
          return false;
        }
      }
      if (q.isNotEmpty) {
        final hay =
            '${b.name} ${b.categorySubtitle} ${b.hnfCategory} ${b.tagline}'
                .toLowerCase();
        if (!hay.contains(q)) return false;
      }
      return true;
    }).toList();

    final preserveFeaturedOrder =
        featuredFirst && sortBy == HnfBrandSort.nearest && q.isEmpty;
    final originalIndex = preserveFeaturedOrder
        ? {for (var i = 0; i < _allBrands.length; i++) _allBrands[i].id: i}
        : const <String, int>{};

    list.sort((a, b) {
      if (featuredFirst && a.isFeatured != b.isFeatured) {
        return a.isFeatured ? -1 : 1;
      }
      if (preserveFeaturedOrder && a.isFeatured && b.isFeatured) {
        return (originalIndex[a.id] ?? 0).compareTo(originalIndex[b.id] ?? 0);
      }
      switch (sortBy) {
        case HnfBrandSort.highestCashback:
          final cmp = b.cashbackPct.compareTo(a.cashbackPct);
          if (cmp != 0) return cmp;
          return a.name.compareTo(b.name);
        case HnfBrandSort.nameAZ:
          return a.name.compareTo(b.name);
        case HnfBrandSort.nearest:
          final da = distanceKmForBrand(a) ?? 999999.0;
          final db = distanceKmForBrand(b) ?? 999999.0;
          final cmp = da.compareTo(db);
          if (cmp != 0) return cmp;
          return a.name.compareTo(b.name);
      }
    });
    return list;
  }

  /// Featured horizontal shelf for "Popular Brands Near You".
  List<HnfBrand> get explorePopularBrands {
    final filtered = queryBrands(
      kind: HnfBrandKind.national,
      featuredFirst: true,
    );
    return filtered.take(12).toList();
  }

  /// Featured horizontal shelf for "Local Businesses Near You".
  List<HnfBrand> get exploreLocalBusinesses {
    return queryBrands(
      kind: HnfBrandKind.local,
      featuredFirst: true,
    );
  }

  int get totalCatalogueCount => _allBrands.length;

  HnfCheckoutQuote buildQuote({
    required HnfBrand brand,
    required int faceValuePence,
    required int requestedWalletPence,
    required String paymentMethodId,
  }) {
    return repository.createQuote(
      config: config!,
      brand: brand,
      faceValuePence: faceValuePence,
      wallet: _wallet,
      requestedWalletPence: requestedWalletPence,
      paymentMethodId: paymentMethodId,
    );
  }

  /// Atomically reserves eligible wallet funds and creates an order awaiting
  /// authoritative payment & supplier confirmation (V3.3 §06).
  HnfOrder startOrder({
    required HnfBrand brand,
    required HnfCheckoutQuote quote,
  }) {
    final methodLabel = quote.isWalletOnly
        ? 'Wallet only'
        : paymentMethods
            .firstWhere(
              (m) => m.id == quote.selectedMethodId,
              orElse: () => paymentMethods.first,
            )
            .label;

    final totalReserve = quote.totalWalletUsedPence;
    if (totalReserve > 0) {
      _wallet = _wallet.copyWith(
        customerFundedPence:
            _wallet.customerFundedPence - quote.walletFundedUsedPence,
        availableCashbackPence:
            _wallet.availableCashbackPence - quote.walletCashbackUsedPence,
        reservedPence: _wallet.reservedPence + totalReserve,
      );
    }

    final seq = _orderSeq++;
    final order = HnfOrder(
      orderId: 'ord-$seq',
      orderRef: 'HNF-$seq',
      idempotencyKey: 'idem-${appKey.apiKey}-$seq',
      brandId: brand.id,
      brandName: brand.name,
      isLocal: brand.isLocal,
      faceValuePence: quote.faceValuePence,
      walletFundedUsedPence: quote.walletFundedUsedPence,
      walletCashbackUsedPence: quote.walletCashbackUsedPence,
      externalPaidPence: quote.externalShortfallPence,
      cashbackPence: quote.estimatedCashbackPence,
      paymentMethodLabel: methodLabel,
      paymentState: quote.isWalletOnly
          ? HnfPaymentState.confirmed
          : HnfPaymentState.requiresAction,
      supplierState: quote.isWalletOnly
          ? HnfSupplierState.pending
          : HnfSupplierState.notStarted,
      createdAt: DateTime.now(),
    );
    activeOrder = order;
    _orders.insert(0, order);
    notifyListeners();
    return order;
  }

  /// Marks payment confirmed while supplier issuance is still pending/unknown.
  void simulatePaymentConfirmedVoucherPending({bool unknownStatus = false}) {
    final order = activeOrder;
    if (order == null || order.supplierState == HnfSupplierState.issued) return;
    final updated = order.copyWith(
      paymentState: HnfPaymentState.confirmed,
      supplierState:
          unknownStatus ? HnfSupplierState.unknown : HnfSupplierState.pending,
    );
    _replaceOrder(updated);
    activeOrder = updated;
    notifyListeners();
  }

  /// Completes payment + supplier issuance exactly once (idempotent).
  HnfGiftCard? simulateIssueSuccess() {
    final order = activeOrder;
    if (order == null) return null;
    if (order.supplierState == HnfSupplierState.issued &&
        order.issuedCardId != null) {
      return _giftCards.firstWhere((c) => c.id == order.issuedCardId);
    }

    final brand = findBrandById(order.brandId);
    final cardId = 'card-${DateTime.now().millisecondsSinceEpoch}';
    final suffix = (_journalSeq % 9000 + 1000).toString();
    final card = HnfGiftCard(
      id: cardId,
      brandId: order.brandId,
      brandName: order.brandName,
      logoKey: brand?.logoKey,
      isLocal: order.isLocal,
      originalValuePence: order.faceValuePence,
      remainingBalancePence: order.faceValuePence,
      maskedCode: order.isLocal ? 'LOC-••••-$suffix' : '•••• •••• •••• $suffix',
      demoCode: order.isLocal
          ? 'LOC-DEMO-$suffix'
          : '6394-DEMO-5521-$suffix',
      demoPin: order.isLocal ? 'N/A (Signed QR)' : '3749',
      purchasedAt: DateTime.now(),
      expiryLabel: 'Expires per ${order.brandName} terms',
      redemptionInstructions: order.isLocal
          ? 'Tap "Redeem at merchant" to present a short-lived signed QR code.'
          : 'Show barcode at participating checkout or follow online instructions. Demo code — not redeemable.',
      orderRef: order.orderRef,
    );

    _giftCards.insert(0, card);
    _wallet = _wallet.copyWith(
      reservedPence:
          (_wallet.reservedPence - order.totalWalletUsedPence).clamp(0, 99999999),
      availableCashbackPence:
          _wallet.availableCashbackPence + order.cashbackPence,
      restrictedGiftCardPence:
          _wallet.restrictedGiftCardPence + order.faceValuePence,
    );

    if (order.walletFundedUsedPence > 0) {
      _appendLedger(
        title: 'Gift card · ${order.brandName}',
        subtitle: '${order.orderRef} · Funded balance applied',
        amountPence: -order.walletFundedUsedPence,
        bucket: HnfLedgerBucket.customerFunded,
        status: 'Posted',
        orderRef: order.orderRef,
      );
    }
    if (order.walletCashbackUsedPence > 0) {
      _appendLedger(
        title: 'Cashback reused · ${order.brandName}',
        subtitle: '${order.orderRef} · Cashback applied',
        amountPence: -order.walletCashbackUsedPence,
        bucket: HnfLedgerBucket.availableCashback,
        status: 'Posted',
        orderRef: order.orderRef,
      );
    }
    if (order.cashbackPence > 0) {
      _appendLedger(
        title: 'Cashback · ${order.brandName}',
        subtitle: '${order.orderRef} · Confirmed',
        amountPence: order.cashbackPence,
        bucket: HnfLedgerBucket.availableCashback,
        status: 'Posted',
        orderRef: order.orderRef,
      );
    }

    final updated = order.copyWith(
      paymentState: HnfPaymentState.confirmed,
      supplierState: HnfSupplierState.issued,
      issuedCardId: card.id,
    );
    _replaceOrder(updated);
    activeOrder = updated;

    _notifications.insert(
      0,
      HnfNotificationItem(
        id: 'not-${DateTime.now().millisecondsSinceEpoch}',
        title: '${order.brandName} voucher ready',
        body:
            'Order ${order.orderRef} issued. Cashback has been added to your wallet.',
        timeAgo: 'Just now',
      ),
    );
    notifyListeners();
    return card;
  }

  /// Releases reserved wallet funds back to their exact source buckets on failure.
  void simulatePaymentFailed() {
    final order = activeOrder;
    if (order == null ||
        order.paymentState == HnfPaymentState.failed ||
        order.supplierState == HnfSupplierState.issued) {
      return;
    }
    _wallet = _wallet.copyWith(
      reservedPence:
          (_wallet.reservedPence - order.totalWalletUsedPence).clamp(0, 99999999),
      customerFundedPence:
          _wallet.customerFundedPence + order.walletFundedUsedPence,
      availableCashbackPence:
          _wallet.availableCashbackPence + order.walletCashbackUsedPence,
    );
    final updated = order.copyWith(
      paymentState: HnfPaymentState.failed,
      supplierState: HnfSupplierState.notStarted,
    );
    _replaceOrder(updated);
    activeOrder = updated;
    notifyListeners();
  }

  /// Atomic partial/full redemption of a local merchant gift card (no second cashback).
  HnfRedemptionReceipt? redeemLocalCard({
    required String cardId,
    required int redeemPence,
  }) {
    final idx = _giftCards.indexWhere((c) => c.id == cardId);
    if (idx < 0) return null;
    final card = _giftCards[idx];
    if (!card.isLocal ||
        redeemPence <= 0 ||
        redeemPence > card.remainingBalancePence) {
      return null;
    }
    final remaining = card.remainingBalancePence - redeemPence;
    _giftCards[idx] = card.copyWith(remainingBalancePence: remaining);
    _wallet = _wallet.copyWith(
      restrictedGiftCardPence:
          (_wallet.restrictedGiftCardPence - redeemPence).clamp(0, 99999999),
    );
    final receiptRef = 'R${_receiptSeq++}';
    _appendLedger(
      title: 'Redeemed · ${card.brandName}',
      subtitle: 'Receipt $receiptRef · Restricted remainder retained',
      amountPence: -redeemPence,
      bucket: HnfLedgerBucket.restrictedGiftCard,
      status: 'Completed',
      orderRef: card.orderRef,
    );
    notifyListeners();
    return HnfRedemptionReceipt(
      receiptRef: receiptRef,
      merchantName: card.brandName,
      branchName: 'Uxbridge Main Branch',
      originalValuePence: card.remainingBalancePence,
      redeemedPence: redeemPence,
      remainingPence: remaining,
      completedAt: DateTime.now(),
      tokenNonce: 'QR-${DateTime.now().millisecondsSinceEpoch % 999999}',
    );
  }

  /// Demo wallet top-up into strictly separated `customerFundedPence` bucket.
  void simulateWalletTopUp(int amountPence, {required String methodLabel}) {
    if (amountPence <= 0) return;
    _wallet = _wallet.copyWith(
      customerFundedPence: _wallet.customerFundedPence + amountPence,
    );
    _appendLedger(
      title: 'Wallet top-up (demo)',
      subtitle: '$methodLabel · Customer-funded principal',
      amountPence: amountPence,
      bucket: HnfLedgerBucket.customerFunded,
      status: 'Posted (demo)',
    );
    notifyListeners();
  }

  /// Demo reward utilisation request (subscription / council / withdrawal / charity / loyalty).
  bool submitRewardUtilisation({
    required String title,
    required String reference,
    required int amountPence,
  }) {
    if (amountPence <= 0 || amountPence > _wallet.availableCashbackPence) {
      return false;
    }
    _wallet = _wallet.copyWith(
      availableCashbackPence: _wallet.availableCashbackPence - amountPence,
    );
    _appendLedger(
      title: title,
      subtitle: 'Ref: $reference · Demo request recorded',
      amountPence: -amountPence,
      bucket: HnfLedgerBucket.availableCashback,
      status: 'Pending review (demo)',
    );
    notifyListeners();
    return true;
  }

  HnfGiftCard? findCardById(String id) {
    for (final c in _giftCards) {
      if (c.id == id) return c;
    }
    return null;
  }

  void markAllNotificationsRead() {
    _notifications =
        _notifications.map((n) => n.copyWith(isUnread: false)).toList();
    _liveRepo?.markAllNotificationsRead();
    notifyListeners();
  }

  void updateNotificationPrefs({bool? cashback, bool? offers, bool? email}) {
    if (cashback != null) pushCashback = cashback;
    if (offers != null) pushOffers = offers;
    if (email != null) emailReceipts = email;
    notifyListeners();
  }

  HnfSupportTicket createSupportTicket({
    required String type,
    required String subject,
    String? orderRef,
  }) {
    final ticket = HnfSupportTicket(
      ticketRef: 'SUP-${_ticketSeq++}',
      type: type,
      subject: subject,
      status: 'Pending review (demo)',
      createdAt: DateTime.now(),
      orderRef: orderRef,
    );
    _tickets.insert(0, ticket);
    notifyListeners();
    return ticket;
  }

  void _appendLedger({
    required String title,
    required String subtitle,
    required int amountPence,
    required HnfLedgerBucket bucket,
    required String status,
    String? orderRef,
  }) {
    _ledger.insert(
      0,
      HnfLedgerEntry(
        id: 'led-${DateTime.now().millisecondsSinceEpoch}-$_journalSeq',
        journalRef: 'JRN-2026-${_journalSeq++}',
        title: title,
        subtitle: subtitle,
        amountPence: amountPence,
        bucket: bucket,
        status: status,
        createdAt: DateTime.now(),
        orderRef: orderRef,
      ),
    );
  }

  void _replaceOrder(HnfOrder updated) {
    final idx = _orders.indexWhere((o) => o.orderId == updated.orderId);
    if (idx >= 0) {
      _orders[idx] = updated;
    }
  }

  // ---- Wallet Handover Package UC01–UC05 Actions ----

  Future<void> refreshWalletOverview() async {
    final live = _liveRepo;
    if (live == null || !live.isConnectedLive) return;
    final ov = await live.fetchWalletOverview();
    if (ov != null) {
      _wallet = ov.wallet;
      _walletOverview = ov.overview;
    }
    if (appKey == HnfAppKey.redCherry && hostSubscriptionBridge != null) {
      final autoSub =
          hostSubscriptionBridge!.statusListenable.value.autoSubscribeEnabled;
      if (autoSub && _walletOverview.destination == HnfCashbackDestination.normal) {
        _walletOverview = _walletOverview.copyWith(
          destination: HnfCashbackDestination.subscription,
          destinationLabel: 'Subscription',
        );
      }
      unawaited(hostSubscriptionBridge!.onWalletSynced(this));
    }
    if (appKey == HnfAppKey.charityRewards) {
      _activeCharities = await live.fetchActiveCharities();
    }
    notifyListeners();
  }

  Future<List<HnfCharityItem>> searchCharities(String query) async {
    final live = _liveRepo;
    if (live != null && live.isConnectedLive) {
      _activeCharities = await live.fetchActiveCharities(query: query);
      notifyListeners();
      return _activeCharities;
    }
    return _activeCharities
        .where((c) => c.name.toLowerCase().contains(query.toLowerCase()))
        .toList();
  }

  Future<({bool ok, String? error})> updateCashbackPreference({
    required HnfCashbackDestination destination,
    String? destinationId,
    required bool consentAccepted,
  }) async {
    if (appKey == HnfAppKey.redCherry && hostSubscriptionBridge != null) {
      await hostSubscriptionBridge!.setAutoSubscribeEnabled(
        destination == HnfCashbackDestination.subscription,
      );
    }
    final live = _liveRepo;
    if (live != null && live.isConnectedLive) {
      final res = await live.updateCashbackPreference(
        destination: destination,
        destinationId: destinationId,
        consentAccepted:
            destination == HnfCashbackDestination.normal ? false : consentAccepted,
      );
      if (res.ok) {
        await refreshWalletOverview();
        return (ok: true, error: null);
      }
      if (appKey == HnfAppKey.redCherry) {
        final isSub = destination == HnfCashbackDestination.subscription;
        _walletOverview = _walletOverview.copyWith(
          destination: destination,
          destinationId: isSub ? 'red-cherry-deal-swipes-pass' : null,
          destinationLabel: isSub ? 'Subscription' : 'Normal Wallet',
          consentVersion: _walletOverview.consentVersion + 1,
        );
        notifyListeners();
        unawaited(hostSubscriptionBridge?.onWalletSynced(this));
        return (ok: true, error: null);
      }
      return (ok: false, error: res.error);
    }
    if (destination != HnfCashbackDestination.normal && !consentAccepted) {
      return (ok: false, error: 'Explicit consent is required.');
    }
    final label = (appKey == HnfAppKey.redCherry &&
            destination == HnfCashbackDestination.subscription)
        ? 'Subscription'
        : destination.label;
    _walletOverview = _walletOverview.copyWith(
      destination: destination,
      destinationId: destinationId,
      destinationLabel: label,
      consentVersion: _walletOverview.consentVersion + 1,
    );
    notifyListeners();
    unawaited(hostSubscriptionBridge?.onWalletSynced(this));
    return (ok: true, error: null);
  }

  /// Debits whole monthly subscription units (e.g. £2.00 / month) from cashback
  /// via `/subscriptions/app-auto-renew` (or local mock ledger in offline tests).
  Future<({bool ok, bool notSupported, String? error, Map<String, dynamic>? data})>
      applyAppSubscriptionAutoRenew({
    int months = 1,
    int unitPricePence = 200,
    String planName = 'Deal Swipes Pass',
    String? idempotencyKey,
  }) async {
    final live = _liveRepo;
    if (live != null && live.isConnectedLive) {
      final res = await live.applyAppSubscriptionAutoRenew(
        months: months,
        unitPricePence: unitPricePence,
        planName: planName,
        idempotencyKey: idempotencyKey,
      );
      if (res.ok) await refreshFromBackend();
      return res;
    }
    final totalCost = months * unitPricePence;
    // Strict bucket isolation: debit ONLY from Subscription wallet (never Normal Wallet).
    if (_wallet.subscriptionSavingsPence < totalCost) {
      return (
        ok: false,
        notSupported: false,
        error: 'Insufficient Subscription wallet cashback for $months month(s).',
        data: null,
      );
    }
    _wallet = _wallet.copyWith(
      subscriptionSavingsPence: _wallet.subscriptionSavingsPence - totalCost,
    );
    _appendLedger(
      title: '$planName (+$months mo)',
      subtitle: 'Auto-subscribed via Subscription wallet',
      amountPence: -totalCost,
      bucket: HnfLedgerBucket.subscriptionSavings,
      status: 'Confirmed',
    );
    notifyListeners();
    return (
      ok: true,
      notSupported: false,
      error: null,
      data: <String, dynamic>{
        'months_funded': months,
        'amount_pence': totalCost,
        'reference': 'SUB-LOCAL-${DateTime.now().millisecondsSinceEpoch}',
      },
    );
  }

  Future<({bool ok, String? error})> transferWalletBucket({
    required String fromBucket,
    required String toBucket,
    required int amountPence,
    String? note,
  }) async {
    final live = _liveRepo;
    if (live != null && live.isConnectedLive) {
      final res = await live.transferWalletBucket(
        fromBucket: fromBucket,
        toBucket: toBucket,
        amountPence: amountPence,
        note: note,
      );
      if (res.ok) await refreshFromBackend();
      return (ok: res.ok, error: res.error);
    }
    return (ok: false, error: 'Live backend connection required for ledger transfer.');
  }

  Future<({bool ok, String? error, Map<String, dynamic>? data})> lookupSubscription(
    String mobileNumber,
  ) async {
    final live = _liveRepo;
    if (live != null && live.isConnectedLive) {
      return live.lookupSubscription(mobileNumber);
    }
    return (
      ok: true,
      error: null,
      data: <String, dynamic>{
        'challenge_id': 'otp-offline-1',
        'masked_mobile': mobileNumber,
        'sandbox_otp_hint': '123456',
      },
    );
  }

  Future<({bool ok, String? error, Map<String, dynamic>? data})> verifySubscriptionOtp(
    String challengeId,
    String otpCode,
  ) async {
    final live = _liveRepo;
    if (live != null && live.isConnectedLive) {
      return live.verifySubscriptionOtp(challengeId, otpCode);
    }
    return (
      ok: true,
      error: null,
      data: <String, dynamic>{
        'verified': true,
        'preview': {
          'subscriber_id': 'STV-88412',
          'box_id': 'BOX-UK-4410',
          'plan_name': 'Annual Plan (12 months)',
          'annual_price_pence': 10000,
          'extra_month_price_pence': 1000,
          'current_expiry_date': '2027-04-15',
        },
      },
    );
  }

  Future<({bool ok, String? error})> linkSubscription({
    required String challengeId,
    required String otpCode,
    required bool optInCashback,
  }) async {
    final live = _liveRepo;
    if (live != null && live.isConnectedLive) {
      final res = await live.linkSubscription(
        challengeId: challengeId,
        otpCode: otpCode,
        optInCashback: optInCashback,
      );
      if (res.ok) await refreshWalletOverview();
      return (ok: res.ok, error: res.error);
    }
    _walletOverview = _walletOverview.copyWith(
      destination: optInCashback
          ? HnfCashbackDestination.subscription
          : _walletOverview.destination,
      destinationLabel: optInCashback
          ? 'Annual Plan (STV-88412)'
          : _walletOverview.destinationLabel,
      subscription: const HnfSubscriptionOverview(
        linked: true,
        subscriberId: 'STV-88412',
        boxId: 'BOX-UK-4410',
        currentExpiryDate: '2027-04-15',
      ),
    );
    notifyListeners();
    return (ok: true, error: null);
  }

  Future<({bool ok, String? error})> applySubscriptionRenewal() async {
    final live = _liveRepo;
    if (live == null || !live.isConnectedLive) {
      return (ok: false, error: 'Live backend required for renewal.');
    }
    final res = await live.applySubscriptionRenewal();
    if (res.ok) await refreshFromBackend();
    return (ok: res.ok, error: res.error);
  }

  Future<({bool ok, String? error})> applySubscriptionExtraMonths(int months) async {
    final live = _liveRepo;
    if (live == null || !live.isConnectedLive) {
      return (ok: false, error: 'Live backend required for extension.');
    }
    final res = await live.applySubscriptionExtraMonths(months);
    if (res.ok) await refreshFromBackend();
    return (ok: res.ok, error: res.error);
  }

  Future<({bool ok, String? error})> setupCouncilAccount({
    required String councilName,
    String? accountReference,
    required int monthlyTargetPence,
    required int dueDayOfMonth,
    required bool optInCashback,
  }) async {
    final live = _liveRepo;
    if (live != null && live.isConnectedLive) {
      final res = await live.setupCouncilAccount(
        councilName: councilName,
        accountReference: accountReference,
        monthlyTargetPence: monthlyTargetPence,
        dueDayOfMonth: dueDayOfMonth,
        optInCashback: optInCashback,
      );
      if (res.ok) await refreshWalletOverview();
      return (ok: res.ok, error: res.error);
    }
    _walletOverview = _walletOverview.copyWith(
      destination:
          optInCashback ? HnfCashbackDestination.council : _walletOverview.destination,
      destinationLabel:
          optInCashback ? councilName : _walletOverview.destinationLabel,
      council: HnfCouncilOverview(
        configured: true,
        councilName: councilName,
        accountReference: accountReference,
        monthlyTargetPence: monthlyTargetPence,
        dueDayOfMonth: dueDayOfMonth,
        fundingGapPence: monthlyTargetPence,
      ),
    );
    notifyListeners();
    return (ok: true, error: null);
  }

  Future<({bool ok, String? error})> recordCouncilManualPayment({
    required int amountPence,
    required String paymentDate,
    String? reference,
  }) async {
    final live = _liveRepo;
    if (live != null && live.isConnectedLive) {
      final res = await live.recordCouncilManualPayment(
        amountPence: amountPence,
        paymentDate: paymentDate,
        reference: reference,
      );
      if (res.ok) await refreshWalletOverview();
      return (ok: res.ok, error: res.error);
    }
    final prev = _walletOverview.council;
    _walletOverview = _walletOverview.copyWith(
      council: HnfCouncilOverview(
        configured: prev.configured,
        councilName: prev.councilName,
        mode: prev.mode,
        accountReference: prev.accountReference,
        monthlyTargetPence: prev.monthlyTargetPence,
        dueDayOfMonth: prev.dueDayOfMonth,
        savingsPence: prev.savingsPence,
        fundingGapPence: prev.fundingGapPence,
        selfReportedForCyclePence: prev.selfReportedForCyclePence + amountPence,
        records: [
          HnfCouncilRecordItem(
            id: 'cmr-local-${DateTime.now().millisecondsSinceEpoch}',
            recordKind: 'manual_self_report',
            amountPence: amountPence,
            paymentDate: paymentDate,
            status: 'recorded',
            reference: reference,
          ),
          ...prev.records,
        ],
      ),
    );
    notifyListeners();
    return (ok: true, error: null);
  }

  Future<({bool ok, String? error, Map<String, dynamic>? data})> issueMemberQrToken({
    String? merchantId,
    int ttlSeconds = 90,
  }) async {
    final live = _liveRepo;
    if (live != null && live.isConnectedLive) {
      return live.issueMemberQrToken(merchantId: merchantId, ttlSeconds: ttlSeconds);
    }
    return (
      ok: true,
      error: null,
      data: <String, dynamic>{
        'member_token': 'MBR.OFFLINE.PREVIEW',
        'merchant_name': _walletOverview.retailer.merchantName,
        'ttl_seconds': ttlSeconds,
        'retailer_rewards_pence': _wallet.retailerRewardsPence,
      },
    );
  }

  Future<({bool ok, String? error})> authoriseRetailerRedemption({
    required String redemptionId,
    required bool approve,
    int? redeemAmountPence,
  }) async {
    final live = _liveRepo;
    if (live == null || !live.isConnectedLive) {
      return (ok: false, error: 'Live backend required for till authorisation.');
    }
    final res = await live.authoriseRetailerRedemption(
      redemptionId: redemptionId,
      approve: approve,
      redeemAmountPence: redeemAmountPence,
    );
    if (res.ok) await refreshFromBackend();
    return (ok: res.ok, error: res.error);
  }
}
