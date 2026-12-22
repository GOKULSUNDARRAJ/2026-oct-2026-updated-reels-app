import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../mydd_auth_service.dart';
import '../screens/product_detail_screen.dart';
import '../services/saved_deals_service.dart';

/// Lightweight ChangeNotifier managing live SPAR Deals state so HomeScreen can
/// render deal cards & Reels cards inside lazy SliverList.builder slivers for
/// 60–120fps silky-smooth scrolling (zero nested Column / zero eager video mounts).
class InlineSparDealsController extends ChangeNotifier {
  static const String _prefsFavIdsKey = 'my_deals_favourite_ids_v1';

  bool isLoading = false;
  bool hasLoadedOnce = false;
  String selectedTab = 'all'; // 'all', 'latest', 'favourite', 'daily', 'signup', 'promotions'

  List<Map<String, dynamic>> allDeals = [];
  List<Map<String, dynamic>> latestDeals = [];
  List<Map<String, dynamic>> favDeals = [];
  List<Map<String, dynamic>> dailyDeals = [];
  List<Map<String, dynamic>> signupDeals = [];
  List<Map<String, dynamic>> promoDeals = [];
  Set<String> favouriteIds = {};

  final Set<String> expandedKeys = {};
  final Set<String> loadingDetailKeys = {};
  final Map<String, Map<String, dynamic>> liveDetailsByKey = {};

  Future<void> ensureLoaded() async {
    if (hasLoadedOnce || isLoading) return;
    await loadDeals();
  }

  void selectTab(String tab) {
    if (selectedTab == tab) return;
    selectedTab = tab;
    notifyListeners();
  }

  String dealKey(Map<String, dynamic> deal) {
    final id = (deal['productId'] ?? deal['dealId'] ?? deal['id'] ?? '')
        .toString()
        .replaceFirst(RegExp(r'^(dd_|reel_|makkal_deal_)'), '')
        .trim();
    if (id.isNotEmpty) return id;
    return (deal['productName'] ?? deal['dealName'] ?? '').toString().trim().toLowerCase();
  }

  List<Map<String, dynamic>> get visibleDeals {
    switch (selectedTab) {
      case 'favourite':
        final list = <Map<String, dynamic>>[];
        final seen = <String>{};
        for (final d in [...favDeals, ...allDeals]) {
          final k = dealKey(d);
          if (favouriteIds.contains(k) && seen.add(k)) {
            list.add(d);
          }
        }
        return list;
      case 'latest':
        return latestDeals;
      case 'daily':
        return dailyDeals;
      case 'signup':
        return signupDeals;
      case 'promotions':
        return promoDeals;
      case 'all':
      default:
        return allDeals;
    }
  }

  Map<String, dynamic> _normalize(Map<String, dynamic> raw) {
    final title = (raw['productName'] ?? raw['dealName'] ?? raw['title'] ?? 'Special Deal')
        .toString()
        .replaceAll('&amp;', '&')
        .trim();
    final desc = (raw['dealDescription'] ?? raw['productDescription'] ?? raw['description'] ?? '')
        .toString()
        .replaceAll('&amp;', '&')
        .trim();
    String img = (raw['productImage'] ?? raw['dealImage'] ?? raw['image'] ?? '').toString().trim();
    if (img.startsWith('http://')) img = img.replaceFirst('http://', 'https://');
    if (img.contains('empty_deal')) img = '';

    String agentImg = (raw['productAgentImage'] ?? raw['agentImage'] ?? '').toString().trim();
    if (agentImg.startsWith('http://')) agentImg = agentImg.replaceFirst('http://', 'https://');
    if (agentImg.contains('empty_agent')) agentImg = '';

    String currency = (raw['productCurrency'] ?? raw['currency'] ?? 'Rs').toString().trim();
    if (currency.isEmpty) currency = 'Rs';

    final rawFinal = (raw['productFinalPrice'] ?? raw['dealFinalPrice'] ?? raw['productPrice'] ?? '')
        .toString()
        .trim()
        .replaceAll(RegExp(r'^(Rs\.?|£|₹|\$)\s*', caseSensitive: false), '');
    final rawOrig = (raw['productPrice'] ?? raw['dealPrice'] ?? '')
        .toString()
        .trim()
        .replaceAll(RegExp(r'^(Rs\.?|£|₹|\$)\s*', caseSensitive: false), '');

    String discount = (raw['productDiscountPercentage'] ?? raw['discount'] ?? '')
        .toString()
        .replaceAll('%', '')
        .replaceAll(RegExp(r'off', caseSensitive: false), '')
        .trim();
    if (discount.isEmpty || discount == '0') {
      final fNum = double.tryParse(rawFinal.replaceAll(',', ''));
      final oNum = double.tryParse(rawOrig.replaceAll(',', ''));
      if (fNum != null && oNum != null && oNum > fNum && oNum > 0) {
        final pct = (((oNum - fNum) / oNum) * 100).round();
        if (pct > 0) discount = pct.toString();
      }
    }

    final prodId = (raw['productId'] ?? raw['dealId'] ?? '').toString().trim();
    final agentId = (raw['productAgentId'] ?? raw['agentId'] ?? '').toString().trim();
    final agentName = (raw['productAgentName'] ?? raw['agentName'] ?? 'RedCherry').toString().trim();
    final dist = (raw['productDistance'] ?? raw['agentDistance'] ?? '').toString().trim();
    final expiry = (raw['dealExpiredDate'] ?? raw['expireDate'] ?? '').toString().trim();
    final isFav = raw['isFavourite'] == true ||
        raw['productFavourite']?.toString() == '1' ||
        raw['dealFavourite']?.toString() == '1';

    return {
      ...raw,
      'productId': prodId,
      'dealId': prodId,
      'dealName': title,
      'productName': title,
      'dealDescription': desc,
      'dealImage': img,
      'productImage': img,
      'productCurrency': currency,
      'productFinalPrice': rawFinal.isNotEmpty ? rawFinal : rawOrig,
      'productPrice': rawOrig.isNotEmpty ? rawOrig : rawFinal,
      'productDiscountPercentage': discount,
      'agentId': agentId,
      'productAgentId': agentId,
      'agentName': agentName,
      'productAgentName': agentName,
      'agentImage': agentImg,
      'productAgentImage': agentImg,
      'productDistance': dist,
      'dealExpiredDate': expiry,
      'isFavourite': isFav,
    };
  }

  Future<void> loadDeals() async {
    isLoading = true;
    notifyListeners();

    final prefs = await SharedPreferences.getInstance();
    final savedLat = prefs.getDouble('smart_reels_user_lat');
    final savedLng = prefs.getDouble('smart_reels_user_lng');
    final latStr = (savedLat != null && savedLat != 0) ? savedLat.toString() : '13.0827';
    final lngStr = (savedLng != null && savedLng != 0) ? savedLng.toString() : '80.2707';

    final results = await Future.wait([
      MyDDAuthService.fetchAllDealsV1(latitude: latStr, longitude: lngStr, dealType: '2', count: 100)
          .catchError((_) => <Map<String, dynamic>>[]),
      MyDDAuthService.fetchAllTenDeals(latitude: latStr, longitude: lngStr)
          .catchError((_) => <String, List<Map<String, dynamic>>>{}),
      MyDDAuthService.fetchMyFavouriteDeals(latitude: latStr, longitude: lngStr)
          .catchError((_) => <Map<String, dynamic>>[]),
    ]);

    final allDealsV1 = results[0] as List<Map<String, dynamic>>;
    final tenDeals = results[1] as Map<String, List<Map<String, dynamic>>>;
    final serverFavs = results[2] as List<Map<String, dynamic>>;

    final allCombined = <Map<String, dynamic>>[];
    final latest = <Map<String, dynamic>>[];
    final favs = <Map<String, dynamic>>[];
    final daily = <Map<String, dynamic>>[];
    final signup = <Map<String, dynamic>>[];
    final promo = <Map<String, dynamic>>[];

    final seenAll = <String>{};
    final seenLatest = <String>{};
    final seenFavs = <String>{};
    final favIds = <String>{};

    void addToAll(Map<String, dynamic> norm) {
      final k = dealKey(norm);
      if (k.isNotEmpty && seenAll.add(k)) {
        allCombined.add(norm);
      }
    }

    for (final raw in [...allDealsV1, ...(tenDeals['latest'] ?? [])]) {
      final norm = _normalize(raw);
      final k = dealKey(norm);
      if (k.isNotEmpty && seenLatest.add(k)) {
        if (norm['isFavourite'] == true) favIds.add(k);
        latest.add(norm);
        addToAll(norm);
      }
    }

    for (final raw in (tenDeals['daily'] ?? [])) {
      final norm = _normalize(raw);
      daily.add(norm);
      addToAll(norm);
    }

    for (final raw in (tenDeals['signup'] ?? [])) {
      final norm = _normalize(raw);
      signup.add(norm);
      addToAll(norm);
    }

    for (final raw in (tenDeals['promotions'] ?? [])) {
      final norm = _normalize(raw);
      promo.add(norm);
      addToAll(norm);
    }

    for (final raw in [...serverFavs, ...(tenDeals['favourite'] ?? [])]) {
      final norm = _normalize({...raw, 'isFavourite': true});
      final k = dealKey(norm);
      if (k.isNotEmpty) {
        favIds.add(k);
        if (seenFavs.add(k)) {
          favs.add(norm);
        }
        addToAll(norm);
      }
    }

    if (allCombined.isEmpty) {
      final fallback = await MyDDAuthService.fetchLiveMerchantDeals(
        latitude: latStr,
        longitude: lngStr,
      ).catchError((_) => <Map<String, dynamic>>[]);
      for (final raw in fallback) {
        final norm = _normalize(raw);
        final k = dealKey(norm);
        if (k.isNotEmpty && seenLatest.add(k)) {
          latest.add(norm);
          addToAll(norm);
        }
      }
    }

    for (final list in [allCombined, latest, daily, signup, promo]) {
      for (final d in list) {
        final isFav = favIds.contains(dealKey(d));
        d['isFavourite'] = isFav;
        d['productFavourite'] = isFav ? 1 : 0;
        d['dealFavourite'] = isFav ? 1 : 0;
      }
    }

    try {
      await prefs.setStringList(_prefsFavIdsKey, favIds.toList());
    } catch (_) {}

    allDeals = allCombined;
    latestDeals = latest;
    favDeals = favs;
    dailyDeals = daily;
    signupDeals = signup;
    promoDeals = promo;
    favouriteIds = favIds;
    hasLoadedOnce = true;
    isLoading = false;
    notifyListeners();
  }

  void _applyFavState(Map<String, dynamic> deal, String key, bool fav) {
    if (fav) {
      favouriteIds.add(key);
      if (!favDeals.any((d) => dealKey(d) == key)) {
        favDeals.insert(0, deal);
      }
    } else {
      favouriteIds.remove(key);
      favDeals.removeWhere((d) => dealKey(d) == key);
    }
    for (final list in [allDeals, latestDeals, favDeals, dailyDeals, signupDeals, promoDeals]) {
      for (final item in list) {
        if (dealKey(item) == key) {
          item['isFavourite'] = fav;
          item['productFavourite'] = fav ? 1 : 0;
          item['dealFavourite'] = fav ? 1 : 0;
        }
      }
    }
    if (liveDetailsByKey.containsKey(key)) {
      liveDetailsByKey[key]!['dealFavourite'] = fav ? 1 : 0;
    }
  }

  Future<void> toggleFavourite(BuildContext context, Map<String, dynamic> deal) async {
    final key = dealKey(deal);
    if (key.isEmpty) return;
    final wasFav = favouriteIds.contains(key);
    final nextFav = !wasFav;

    _applyFavState(deal, key, nextFav);
    notifyListeners();

    bool ok = true;
    if (RegExp(r'^\d+$').hasMatch(key)) {
      ok = await MyDDAuthService.toggleFavouriteDeal(dealId: key);
    }

    if (!ok) {
      _applyFavState(deal, key, wasFav);
      notifyListeners();
      if (context.mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not update favourite. Please try again.'),
            backgroundColor: Color(0xFFDC2626),
            behavior: SnackBarBehavior.floating,
            duration: Duration(seconds: 2),
          ),
        );
      }
      return;
    }

    try {
      if (nextFav) {
        await SavedDealsService.saveDeal(deal);
      } else if (key.isNotEmpty) {
        await SavedDealsService.removeDeal(key);
      }
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_prefsFavIdsKey, favouriteIds.toList());
    } catch (_) {}

    if (context.mounted) {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(nextFav ? 'Added to Saved Deals' : 'Removed from Saved Deals'),
          backgroundColor: const Color(0xFF3B1178),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 1),
        ),
      );
    }
  }

  void syncFavouriteFromDetail(Map<String, dynamic> deal, bool updatedFav) {
    final key = dealKey(deal);
    if (key.isEmpty) return;
    _applyFavState(deal, key, updatedFav);
    notifyListeners();
  }

  Future<void> toggleInlineDetails(Map<String, dynamic> deal) async {
    final key = dealKey(deal);
    if (key.isEmpty) return;

    if (expandedKeys.contains(key)) {
      expandedKeys.remove(key);
      notifyListeners();
      return;
    }

    expandedKeys.add(key);
    notifyListeners();

    if (!liveDetailsByKey.containsKey(key) && RegExp(r'^\d+$').hasMatch(key)) {
      loadingDetailKeys.add(key);
      notifyListeners();
      final agentId = (deal['agentId'] ?? deal['productAgentId'] ?? '').toString().trim();
      final res = await MyDDAuthService.fetchProductDetails(
        productId: key,
        agentId: agentId,
      );
      loadingDetailKeys.remove(key);
      if (res != null && res['productDetails'] is Map) {
        final live = Map<String, dynamic>.from(res['productDetails'] as Map);
        liveDetailsByKey[key] = live;
        if (live.containsKey('dealFavourite')) {
          final isFav = live['dealFavourite']?.toString() == '1';
          if (isFav) {
            favouriteIds.add(key);
          } else {
            favouriteIds.remove(key);
          }
        }
      }
      notifyListeners();
    }
  }
}

/// Compact horizontally scrollable Deals filter bar (All | Latest Deals | Favourite | ... | Reels)
class InlineSparDealsTabBar extends StatelessWidget {
  final InlineSparDealsController controller;
  final int reelsCount;
  final VoidCallback onClose;

  const InlineSparDealsTabBar({
    super.key,
    required this.controller,
    required this.reelsCount,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
        children: [
          _buildChip(
            id: 'all',
            label: 'All (${controller.allDeals.length + reelsCount})',
            icon: Icons.grid_view_rounded,
          ),
          const SizedBox(width: 8),
          _buildChip(
            id: 'latest',
            label: 'Latest Deals (${controller.latestDeals.length})',
            icon: Icons.local_offer_rounded,
          ),
          const SizedBox(width: 8),
          _buildChip(
            id: 'favourite',
            label: 'Favourite (${controller.favouriteIds.length})',
            icon: Icons.favorite_rounded,
          ),
          if (controller.dailyDeals.isNotEmpty) ...[
            const SizedBox(width: 8),
            _buildChip(
              id: 'daily',
              label: 'Daily (${controller.dailyDeals.length})',
              icon: Icons.flash_on_rounded,
            ),
          ],
          if (controller.signupDeals.isNotEmpty) ...[
            const SizedBox(width: 8),
            _buildChip(
              id: 'signup',
              label: 'Sign up (${controller.signupDeals.length})',
              icon: Icons.card_giftcard_rounded,
            ),
          ],
          if (controller.promoDeals.isNotEmpty) ...[
            const SizedBox(width: 8),
            _buildChip(
              id: 'promotions',
              label: 'Promotions (${controller.promoDeals.length})',
              icon: Icons.campaign_rounded,
            ),
          ],
          const SizedBox(width: 8),
          GestureDetector(
            onTap: onClose,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
              decoration: BoxDecoration(
                color: const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.play_circle_outline_rounded, size: 15, color: Color(0xFF374151)),
                  SizedBox(width: 4),
                  Text(
                    'Reels',
                    style: TextStyle(
                      color: Color(0xFF374151),
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildChip({
    required String id,
    required String label,
    required IconData icon,
  }) {
    final active = controller.selectedTab == id;
    return GestureDetector(
      onTap: () => controller.selectTab(id),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
        decoration: BoxDecoration(
          color: active ? const Color(0xFFEF0028) : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: active ? const Color(0xFFEF0028) : const Color(0xFFE5E7EB),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: active ? Colors.white : const Color(0xFF4B5563)),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                color: active ? Colors.white : const Color(0xFF1F2937),
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Lightweight Reels-card-style SPAR Deal item optimized for SliverList.builder virtualization
class SparDealReelCard extends StatelessWidget {
  final Map<String, dynamic> deal;
  final InlineSparDealsController controller;

  const SparDealReelCard({
    super.key,
    required this.deal,
    required this.controller,
  });

  String _computeSavings(String origStr, String finalStr, String currency) {
    final o = double.tryParse(origStr.replaceAll(',', ''));
    final f = double.tryParse(finalStr.replaceAll(',', ''));
    if (o != null && f != null && o > f) {
      final diff = o - f;
      final formatted = (diff % 1 == 0) ? diff.toStringAsFixed(0) : diff.toStringAsFixed(2);
      return 'Save $currency$formatted';
    }
    return '';
  }

  Future<void> _openDirections(String storeName, String address) async {
    final q = Uri.encodeComponent(address.isNotEmpty ? '$storeName, $address' : storeName);
    final uri = Uri.parse('https://www.google.com/maps/search/?api=1&query=$q');
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
  }

  void _shareDeal(Map<String, dynamic>? liveDetail) {
    final title = (liveDetail?['dealName'] ?? deal['dealName'] ?? 'Special Deal').toString().trim();
    final store = (deal['agentName'] ?? 'RedCherry').toString().trim();
    final curr = (deal['productCurrency'] ?? '£').toString().trim();
    final price = (deal['productFinalPrice'] ?? '').toString().trim();
    final agentUrl = (liveDetail?['agentURL'] ?? '').toString().trim();
    final text = agentUrl.isNotEmpty
        ? '$title ($curr$price at $store)\n$agentUrl'
        : 'Check out $title for $curr$price at $store on RedCherry!';
    Share.share(text);
  }

  @override
  Widget build(BuildContext context) {
    final key = controller.dealKey(deal);
    final isFav = controller.favouriteIds.contains(key);
    final isExpanded = controller.expandedKeys.contains(key);
    final isLoadingDetail = controller.loadingDetailKeys.contains(key);
    final liveDetail = controller.liveDetailsByKey[key];

    final storeName = (deal['agentName'] ?? 'RedCherry').toString().trim();
    final agentImg = (deal['agentImage'] ?? '').toString().trim();
    final distance = (deal['productDistance'] ?? '').toString().trim();
    final title = (deal['dealName'] ?? '').toString().trim();
    final img = (liveDetail?['dealImage']?.toString().trim().isNotEmpty == true)
        ? liveDetail!['dealImage'].toString().trim()
        : (deal['dealImage'] ?? '').toString().trim();
    final curr = (deal['productCurrency'] ?? '£').toString().trim();
    final finalPrice = (deal['productFinalPrice'] ?? '').toString().trim();
    final origPrice = (deal['productPrice'] ?? '').toString().trim();
    final discount = (deal['productDiscountPercentage'] ?? '').toString().trim();
    final expiry = (deal['dealExpiredDate'] ?? '').toString().trim();
    final savingsText = _computeSavings(origPrice, finalPrice, curr);

    final liveDesc = (liveDetail?['dealDescription'] ?? deal['dealDescription'] ?? '').toString().trim();
    final liveAvail = (liveDetail?['dealAvailability'] ?? '').toString().trim();
    final liveBranches = (liveDetail?['agentName'] ?? storeName).toString().trim();
    final liveAddress = (liveDetail?['agentAddress'] ?? deal['agentAddress'] ?? '').toString().trim();
    final liveViews = (liveDetail?['dealViews'] ?? '').toString().trim();
    final liveOfferType = (liveDetail?['offerType'] ?? deal['offerType'] ?? 'Offer').toString().trim();

    return RepaintBoundary(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. Store Header
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xFFF3F4F6),
                    border: Border.all(color: const Color(0xFFE5E7EB)),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: agentImg.isNotEmpty
                      ? CachedNetworkImage(
                          imageUrl: agentImg,
                          fit: BoxFit.cover,
                          memCacheWidth: 96,
                          memCacheHeight: 96,
                          fadeInDuration: Duration.zero,
                          errorWidget: (_, __, ___) => const Icon(
                            Icons.storefront_rounded,
                            color: Color(0xFFEF0028),
                            size: 20,
                          ),
                        )
                      : const Icon(
                          Icons.storefront_rounded,
                          color: Color(0xFFEF0028),
                          size: 20,
                        ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        storeName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.black,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        [
                          if (distance.isNotEmpty) distance,
                          if (expiry.isNotEmpty) 'Valid until $expiry',
                        ].join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.black54,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                if (discount.isNotEmpty && discount != '0') ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: const Color(0xFF16A34A),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Text(
                      '$discount% OFF',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),

          // 2. Full-Width Deal Visual Card
          GestureDetector(
            onTap: () => controller.toggleInlineDetails(deal),
            child: Container(
              height: 295,
              decoration: const BoxDecoration(
                color: Color(0xFFF6F4FC),
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 16, 24, 72),
                    child: img.isNotEmpty
                        ? CachedNetworkImage(
                            imageUrl: img,
                            fit: BoxFit.contain,
                            memCacheWidth: 480,
                            memCacheHeight: 480,
                            fadeInDuration: const Duration(milliseconds: 120),
                            placeholder: (_, __) => const Center(
                              child: SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Color(0xFFEF0028),
                                ),
                              ),
                            ),
                            errorWidget: (_, __, ___) => const Center(
                              child: Icon(Icons.local_offer_rounded, size: 52, color: Color(0xFF9CA3AF)),
                            ),
                          )
                        : const Center(
                            child: Icon(Icons.local_offer_rounded, size: 52, color: Color(0xFF9CA3AF)),
                          ),
                  ),

                  // Top-left offer badge
                  Positioned(
                    top: 12,
                    left: 14,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: const Color(0xFF231340).withValues(alpha: 0.85),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.bolt_rounded, color: Color(0xFFFBBF24), size: 14),
                          const SizedBox(width: 3),
                          Text(
                            liveOfferType,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Top-right SPAR Like / Favourite button
                  Positioned(
                    top: 12,
                    right: 14,
                    child: GestureDetector(
                      onTap: () => controller.toggleFavourite(context, deal),
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.12),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Icon(
                          isFav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                          color: isFav ? const Color(0xFFE11D48) : const Color(0xFF1F2937),
                          size: 21,
                        ),
                      ),
                    ),
                  ),

                  // Bottom dark gradient price & title strip
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(16, 18, 16, 12),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.transparent,
                            const Color(0xFF1A0F2E).withValues(alpha: 0.85),
                            const Color(0xFF1A0F2E).withValues(alpha: 0.96),
                          ],
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w800,
                                    height: 1.2,
                                  ),
                                ),
                                const SizedBox(height: 5),
                                Row(
                                  children: [
                                    if (finalPrice.isNotEmpty)
                                      Text(
                                        '$curr$finalPrice',
                                        style: const TextStyle(
                                          color: Color(0xFF6EE7B7),
                                          fontSize: 18,
                                          fontWeight: FontWeight.w900,
                                        ),
                                      ),
                                    if (origPrice.isNotEmpty && origPrice != finalPrice) ...[
                                      const SizedBox(width: 8),
                                      Text(
                                        '$curr$origPrice',
                                        style: const TextStyle(
                                          color: Colors.white70,
                                          fontSize: 13.5,
                                          decoration: TextDecoration.lineThrough,
                                          decorationColor: Colors.white70,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ],
                            ),
                          ),
                          if (savingsText.isNotEmpty) ...[
                            const SizedBox(width: 10),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: const Color(0xFFDCFCE7),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                savingsText,
                                style: const TextStyle(
                                  color: Color(0xFF166534),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // 3. Action Row (Like via SPAR API, Share, Inline Details Toggle)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
            child: Row(
              children: [
                InkWell(
                  onTap: () => controller.toggleFavourite(context, deal),
                  borderRadius: BorderRadius.circular(18),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                    child: Row(
                      children: [
                        Icon(
                          isFav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                          color: isFav ? const Color(0xFFE11D48) : Colors.black87,
                          size: 22,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          isFav ? 'Liked' : 'Like',
                          style: TextStyle(
                            color: isFav ? const Color(0xFFE11D48) : Colors.black87,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                InkWell(
                  onTap: () => _shareDeal(liveDetail),
                  borderRadius: BorderRadius.circular(18),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                    child: Row(
                      children: [
                        Icon(Icons.share_outlined, color: Colors.black87, size: 20),
                        SizedBox(width: 5),
                        Text(
                          'Share',
                          style: TextStyle(
                            color: Colors.black87,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const Spacer(),
                GestureDetector(
                  onTap: () => controller.toggleInlineDetails(deal),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: isExpanded ? const Color(0xFF3B1178) : const Color(0xFFF3EEFD),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          isExpanded ? 'Hide details' : 'View details',
                          style: TextStyle(
                            color: isExpanded ? Colors.white : const Color(0xFF3B1178),
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(width: 3),
                        Icon(
                          isExpanded
                              ? Icons.keyboard_arrow_up_rounded
                              : Icons.keyboard_arrow_down_rounded,
                          size: 16,
                          color: isExpanded ? Colors.white : const Color(0xFF3B1178),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),

          // 4. Inline Live Details Panel (only mounted when expanded -> zero offscreen build overhead!)
          if (isExpanded)
            Container(
              margin: const EdgeInsets.fromLTRB(14, 4, 14, 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFF9F7FE),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFE7E0F6)),
              ),
              child: isLoadingDetail
                  ? const Padding(
                      padding: EdgeInsets.symmetric(vertical: 14),
                      child: Center(
                        child: SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2.2, color: Color(0xFF4C1D95)),
                        ),
                      ),
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (liveDesc.isNotEmpty) ...[
                          const Text(
                            'About this deal',
                            style: TextStyle(
                              color: Color(0xFF231340),
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            liveDesc,
                            style: const TextStyle(
                              color: Color(0xFF4B5563),
                              fontSize: 12.5,
                              height: 1.4,
                            ),
                          ),
                          const SizedBox(height: 10),
                        ],
                        if (liveAvail.isNotEmpty || expiry.isNotEmpty) ...[
                          Row(
                            children: [
                              const Icon(Icons.calendar_today_rounded, size: 14, color: Color(0xFF6D28D9)),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  liveAvail.isNotEmpty ? 'Valid: $liveAvail' : 'Valid until $expiry',
                                  style: const TextStyle(
                                    color: Color(0xFF374151),
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              if (liveViews.isNotEmpty && liveViews != '0')
                                Text(
                                  '$liveViews views',
                                  style: const TextStyle(
                                    color: Color(0xFF6B7280),
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                        ],
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(Icons.storefront_rounded, size: 15, color: Color(0xFF059669)),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                liveBranches,
                                style: const TextStyle(
                                  color: Color(0xFF1F2937),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  height: 1.35,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () => _openDirections(storeName, liveAddress),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: const Color(0xFF231340),
                                  side: const BorderSide(color: Color(0xFFD6CEE9)),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                  padding: const EdgeInsets.symmetric(vertical: 9),
                                ),
                                icon: const Icon(Icons.directions_rounded, size: 16),
                                label: const Text('Directions', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: ElevatedButton.icon(
                                onPressed: () async {
                                  final mergedDeal = <String, dynamic>{
                                    ...deal,
                                    if (liveDetail != null) ...liveDetail,
                                    'productCurrency': curr,
                                    'isFavourite': isFav,
                                  };
                                  final res = await Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => ProductDetailScreen(
                                        deal: mergedDeal,
                                        allDeals: controller.latestDeals,
                                        shopName: storeName,
                                        shopLogo: agentImg,
                                        shopAddress: liveAddress,
                                        shopId: (deal['agentId'] ?? '').toString(),
                                      ),
                                    ),
                                  );
                                  if (res is Map && res['isFavourite'] is bool) {
                                    controller.syncFavouriteFromDetail(deal, res['isFavourite'] as bool);
                                  }
                                },
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF3B1178),
                                  foregroundColor: Colors.white,
                                  elevation: 0,
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                  padding: const EdgeInsets.symmetric(vertical: 9),
                                ),
                                icon: const Icon(Icons.open_in_new_rounded, size: 15),
                                label: const Text('Full page', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
            ),

          const Divider(height: 14, thickness: 6, color: Color(0xFFF3F4F6)),
        ],
      ),
    );
  }
}
