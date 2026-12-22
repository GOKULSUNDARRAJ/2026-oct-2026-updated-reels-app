import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:latlong2/latlong.dart' as ll;
import 'package:shared_preferences/shared_preferences.dart';
import '../brand_profile_screen.dart';
import '../mydd_auth_service.dart';
import '../services/saved_deals_service.dart';
import 'location_picker_screen.dart';
import 'product_detail_screen.dart';

/// SPAR Rewards-inspired "My Deals" screen (reference: NewMyDealsActivity)
class MyDealsScreen extends StatefulWidget {
  final String initialCity;
  final List<Map<String, dynamic>>? feedItems;
  final List<Map<String, dynamic>>? registeredShops;
  final List<Map<String, dynamic>>? initialDeals;
  final int unreadNotificationCount;
  final VoidCallback? onNotificationTap;

  const MyDealsScreen({
    super.key,
    this.initialCity = 'Chennai',
    this.feedItems,
    this.registeredShops,
    this.initialDeals,
    this.unreadNotificationCount = 0,
    this.onNotificationTap,
  });

  @override
  State<MyDealsScreen> createState() => _MyDealsScreenState();
}

class _DealTab {
  final String id;
  final String label;
  final IconData icon;

  const _DealTab({
    required this.id,
    required this.label,
    required this.icon,
  });
}

class _MyDealsScreenState extends State<MyDealsScreen> {
  static const Color _headerPurple = Color(0xFF6A4CB6);
  static const Color _bgColor = Color(0xFFF5F7FA);
  static const Color _discountGreen = Color(0xFF00A859);
  static const Color _priceGreen = Color(0xFF0A5C36);
  static const Color _daysOrange = Color(0xFFEF0028);
  static const Color _activeChipRed = Color(0xFFE11D2A);
  static const Color _activeChipBg = Color(0xFFFFF1F2);
  static const String _prefsFavIdsKey = 'my_deals_favourite_ids_v1';

  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  String _currentCity = 'Chennai';
  double? _userLat;
  double? _userLng;

  String _selectedTabId = 'latest';
  bool _isLoading = true;

  List<Map<String, dynamic>> _latestDeals = [];
  List<Map<String, dynamic>> _favDealsFromApi = [];
  List<Map<String, dynamic>> _dailyDeals = [];
  List<Map<String, dynamic>> _signupDeals = [];
  List<Map<String, dynamic>> _promoDeals = [];
  List<Map<String, dynamic>> _shopsCache = [];
  Set<String> _favouriteIds = {};

  @override
  void initState() {
    super.initState();
    _currentCity = widget.initialCity.trim().isNotEmpty ? widget.initialCity.trim() : 'Chennai';
    if (widget.registeredShops != null) {
      _shopsCache = List<Map<String, dynamic>>.from(widget.registeredShops!);
    }
    _searchController.addListener(() {
      final q = _searchController.text.trim();
      if (q != _searchQuery && mounted) {
        setState(() => _searchQuery = q);
      }
    });
    _initAndLoadDeals();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _initAndLoadDeals() async {
    final prefs = await SharedPreferences.getInstance();
    final savedFavs = prefs.getStringList(_prefsFavIdsKey) ?? [];
    final savedLat = prefs.getDouble('smart_reels_user_lat');
    final savedLng = prefs.getDouble('smart_reels_user_lng');
    final savedCity = prefs.getString('user_selected_city');

    if (mounted) {
      setState(() {
        _favouriteIds = savedFavs.toSet();
        _userLat = savedLat;
        _userLng = savedLng;
        if (_currentCity.isEmpty && savedCity != null && savedCity.isNotEmpty) {
          _currentCity = savedCity;
        }
      });
    }

    await _loadAllDeals();
  }

  String _dealKey(Map<String, dynamic> deal) {
    final id = (deal['dealId'] ?? deal['productId'] ?? deal['id'] ?? '').toString().trim();
    if (id.isNotEmpty) return id;
    final title = (deal['dealName'] ?? deal['productName'] ?? deal['title'] ?? '').toString().trim().toLowerCase();
    final shop = (deal['agentName'] ?? deal['productAgentName'] ?? deal['shopName'] ?? '').toString().trim().toLowerCase();
    return '${title}_$shop';
  }

  String _cleanText(String raw) {
    return raw
        .replaceAll('&amp;', '&')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .trim();
  }

  String _computeDistanceString(double? shopLat, double? shopLng, String fallback) {
    final clean = fallback.trim();
    if (clean.isNotEmpty && clean.toLowerCase() != 'null') {
      if (RegExp(r'^\d+(\.\d+)?$').hasMatch(clean)) {
        return '${clean}km';
      }
      return clean;
    }
    if (_userLat != null && _userLng != null && shopLat != null && shopLng != null && !(shopLat == 0 && shopLng == 0)) {
      const calc = ll.Distance();
      final km = calc.as(
        ll.LengthUnit.Kilometer,
        ll.LatLng(_userLat!, _userLng!),
        ll.LatLng(shopLat, shopLng),
      );
      if (km < 1) {
        return '${(km * 1000).round()}m';
      }
      return '${km.toStringAsFixed(2)}km';
    }
    return '';
  }

  Map<String, dynamic> _normalizeDeal(
    Map<String, dynamic> raw, {
    String? fallbackShopName,
    String? fallbackShopLogo,
    String? fallbackShopAddress,
    String? fallbackShopId,
    double? shopLat,
    double? shopLng,
  }) {
    final rawName = (raw['productName'] ?? raw['dealName'] ?? raw['dealTitle'] ?? raw['title'] ?? 'Special Deal').toString();
    final title = _cleanText(rawName);

    final rawDesc = (raw['dealDescription'] ?? raw['productDescription'] ?? raw['description'] ?? '').toString();
    final desc = _cleanText(rawDesc);

    String img = (raw['productImage'] ?? raw['dealImage'] ?? raw['image'] ?? raw['imageUrl'] ?? '').toString().trim();
    if (img.startsWith('http://')) {
      img = img.replaceFirst('http://', 'https://');
    }
    if (img.contains('empty_deal')) {
      img = '';
    }

    String currency = (raw['productCurrency'] ?? raw['currency'] ?? '').toString().trim();
    String rawFinal = (raw['productFinalPrice'] ?? raw['dealFinalPrice'] ?? raw['finalPrice'] ?? raw['offerPrice'] ?? raw['dealPrice'] ?? raw['price'] ?? '').toString().trim();
    String rawOrig = (raw['productPrice'] ?? raw['dealPrice'] ?? raw['originalPrice'] ?? raw['price'] ?? '').toString().trim();

    if (currency.isEmpty) {
      if (rawFinal.contains('£') || rawOrig.contains('£')) {
        currency = '£';
      } else if (rawFinal.contains('₹') || rawOrig.contains('₹')) {
        currency = '₹';
      } else if (rawFinal.toLowerCase().startsWith('rs') || rawOrig.toLowerCase().startsWith('rs')) {
        currency = 'Rs';
      } else if (rawFinal.contains('\$') || rawOrig.contains('\$')) {
        currency = '\$';
      } else {
        currency = 'Rs';
      }
    }

    final cleanFinal = rawFinal.replaceAll(RegExp(r'^(Rs\.?|£|₹|\$)\s*', caseSensitive: false), '').trim();
    final cleanOrig = rawOrig.replaceAll(RegExp(r'^(Rs\.?|£|₹|\$)\s*', caseSensitive: false), '').trim();

    String discount = (raw['productDiscountPercentage'] ?? raw['discountPercentage'] ?? raw['dealDiscount'] ?? raw['discount'] ?? '').toString().trim();
    discount = discount.replaceAll('%', '').replaceAll(RegExp(r'off', caseSensitive: false), '').trim();
    if (discount.endsWith('.00')) discount = discount.substring(0, discount.length - 3);
    if (discount.endsWith('.0')) discount = discount.substring(0, discount.length - 2);

    // Derive discount if missing and both prices are numeric (handle comma-formatted prices like "1,610")
    if (discount.isEmpty || discount == '0') {
      final fNum = double.tryParse(cleanFinal.replaceAll(',', ''));
      final oNum = double.tryParse(cleanOrig.replaceAll(',', ''));
      if (fNum != null && oNum != null && oNum > fNum && oNum > 0) {
        final pct = (((oNum - fNum) / oNum) * 100).round();
        if (pct > 0) discount = pct.toString();
      }
    }

    final agentName = (raw['productAgentName'] ?? raw['agentName'] ?? raw['shopName'] ?? raw['username'] ?? fallbackShopName ?? '').toString().trim();
    String agentImg = (raw['productAgentImage'] ?? raw['agentImage'] ?? raw['shopLogo'] ?? raw['userPhoto'] ?? fallbackShopLogo ?? '').toString().trim();
    if (agentImg.startsWith('http://')) {
      agentImg = agentImg.replaceFirst('http://', 'https://');
    }
    if (agentImg.contains('empty_deal')) agentImg = '';

    final rawDistance = (raw['productDistance'] ?? raw['agentDistance'] ?? raw['distance'] ?? '').toString().trim();
    final distance = _computeDistanceString(shopLat, shopLng, rawDistance);

    final expiry = (raw['dealExpiredDate'] ?? raw['expireDate'] ?? raw['dealExpireFormatted'] ?? raw['dealExpiryDateTime'] ?? raw['dealExpiry'] ?? '').toString().trim();
    final dealId = (raw['dealId'] ?? raw['productId'] ?? raw['id'] ?? '').toString().trim();
    final productId = (raw['productId'] ?? raw['dealId'] ?? raw['id'] ?? '').toString().trim();
    final agentId = (raw['productAgentId'] ?? raw['agentId'] ?? fallbackShopId ?? '').toString().trim();
    final agentAddress = (raw['agentAddress'] ?? raw['productLocation'] ?? raw['location'] ?? fallbackShopAddress ?? '').toString().trim();

    final isFav = raw['isFavourite'] == true ||
        raw['productFavourite']?.toString() == '1' ||
        raw['dealFavourite']?.toString() == '1';

    return {
      ...raw,
      'dealId': dealId.isNotEmpty ? dealId : 'deal_${title.hashCode}',
      'productId': productId.isNotEmpty ? productId : dealId,
      'dealName': title,
      'productName': title,
      'title': title,
      'dealDescription': desc,
      'productDescription': desc,
      'dealImage': img,
      'productImage': img,
      'image': img,
      'productCurrency': currency,
      'currency': currency,
      'productFinalPrice': cleanFinal.isNotEmpty ? cleanFinal : cleanOrig,
      'dealFinalPrice': cleanFinal.isNotEmpty ? cleanFinal : cleanOrig,
      'productPrice': cleanOrig.isNotEmpty ? cleanOrig : cleanFinal,
      'dealPrice': cleanOrig.isNotEmpty ? cleanOrig : cleanFinal,
      'productDiscountPercentage': discount,
      'discount': discount,
      'dealExpiredDate': expiry,
      'agentId': agentId,
      'productAgentId': agentId,
      'agentName': agentName,
      'productAgentName': agentName,
      'shopName': agentName,
      'agentImage': agentImg,
      'productAgentImage': agentImg,
      'shopLogo': agentImg,
      'agentAddress': agentAddress,
      'agentDistance': distance,
      'productDistance': distance,
      'isFavourite': isFav,
    };
  }

  Future<void> _loadAllDeals() async {
    if (mounted) setState(() => _isLoading = true);

    final List<Map<String, dynamic>> aggregatedLatest = [];
    final List<Map<String, dynamic>> aggregatedFav = [];
    final List<Map<String, dynamic>> aggregatedDaily = [];
    final List<Map<String, dynamic>> aggregatedSignup = [];
    final List<Map<String, dynamic>> aggregatedPromo = [];
    final Set<String> seenKeys = {};
    final Set<String> apiFavKeys = {};

    void addUnique(List<Map<String, dynamic>> target, Map<String, dynamic> deal, {bool checkGlobal = false}) {
      final key = _dealKey(deal);
      final titleNorm = (deal['dealName'] ?? '').toString().trim().toLowerCase();
      if (titleNorm.isEmpty) return;
      if (checkGlobal) {
        if (seenKeys.contains(key)) return;
        seenKeys.add(key);
      } else {
        if (target.any((e) => _dealKey(e) == key)) {
          return;
        }
      }
      if (deal['isFavourite'] == true) {
        apiFavKeys.add(key);
      }
      target.add(deal);
    }

    final latStr = _userLat?.toString() ?? '13.0827';
    final lngStr = _userLng?.toString() ?? '80.2707';

    // 1. Primary: Fetch ONLY live SPAR API deals from secure/getAllTenDealsV1 + secure/getMyFavouriteDeals
    final results = await Future.wait([
      MyDDAuthService.fetchAllTenDeals(
        latitude: latStr,
        longitude: lngStr,
      ).catchError((_) => <String, List<Map<String, dynamic>>>{}),
      MyDDAuthService.fetchMyFavouriteDeals(
        latitude: latStr,
        longitude: lngStr,
      ).catchError((_) => <Map<String, dynamic>>[]),
    ]);
    final tenDeals = results[0] as Map<String, List<Map<String, dynamic>>>;
    final myFavDeals = results[1] as List<Map<String, dynamic>>;

    for (final raw in (tenDeals['latest'] ?? [])) {
      addUnique(aggregatedLatest, _normalizeDeal(raw), checkGlobal: true);
    }
    for (final raw in [...myFavDeals, ...(tenDeals['favourite'] ?? [])]) {
      final norm = _normalizeDeal({...raw, 'isFavourite': true});
      final k = _dealKey(norm);
      apiFavKeys.add(k);
      addUnique(aggregatedFav, norm);
    }
    for (final raw in (tenDeals['daily'] ?? [])) {
      addUnique(aggregatedDaily, _normalizeDeal(raw));
    }
    for (final raw in (tenDeals['signup'] ?? [])) {
      addUnique(aggregatedSignup, _normalizeDeal(raw));
    }
    for (final raw in (tenDeals['promotions'] ?? [])) {
      addUnique(aggregatedPromo, _normalizeDeal(raw));
    }

    // 2. If secure/getAllTenDealsV1 returned empty (e.g., user not logged into SPAR),
    //    fallback strictly to live SPAR public branch deals (getAllMerchantsList + getAgentDetailsV3)
    if (aggregatedLatest.isEmpty &&
        aggregatedFav.isEmpty &&
        aggregatedDaily.isEmpty &&
        aggregatedSignup.isEmpty &&
        aggregatedPromo.isEmpty) {
      final liveSparDeals = await MyDDAuthService.fetchLiveMerchantDeals(
        latitude: latStr,
        longitude: lngStr,
      ).catchError((_) => <Map<String, dynamic>>[]);
      for (final raw in liveSparDeals) {
        addUnique(aggregatedLatest, _normalizeDeal(raw), checkGlobal: true);
      }
    }

    // Sync favourites strictly with SPAR API server state
    if (tenDeals.isNotEmpty || myFavDeals.isNotEmpty) {
      _favouriteIds = Set<String>.from(apiFavKeys);
    } else {
      _favouriteIds.addAll(apiFavKeys);
    }
    for (final d in aggregatedLatest) {
      final k = _dealKey(d);
      final isFavNow = _favouriteIds.contains(k);
      d['isFavourite'] = isFavNow;
      d['productFavourite'] = isFavNow ? 1 : 0;
      d['dealFavourite'] = isFavNow ? 1 : 0;
    }
    for (final f in aggregatedFav) {
      final k = _dealKey(f);
      if (!aggregatedLatest.any((d) => _dealKey(d) == k)) {
        // Keep SPAR favourite deals accessible in the Favourite tab even if not in latestDealsList
        f['_favOnly'] = true;
      }
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_prefsFavIdsKey, _favouriteIds.toList());
    } catch (_) {}

    if (mounted) {
      setState(() {
        _latestDeals = aggregatedLatest;
        _favDealsFromApi = aggregatedFav;
        _dailyDeals = aggregatedDaily;
        _signupDeals = aggregatedSignup;
        _promoDeals = aggregatedPromo;
        _isLoading = false;
      });
    }
  }

  List<_DealTab> get _tabs {
    final list = <_DealTab>[
      const _DealTab(id: 'latest', label: 'Latest Deals', icon: Icons.percent_rounded),
      const _DealTab(id: 'favourite', label: 'Favourite', icon: Icons.favorite_border_rounded),
    ];
    if (_dailyDeals.isNotEmpty) {
      list.add(const _DealTab(id: 'daily', label: 'Daily Deals', icon: Icons.local_offer_outlined));
    }
    if (_signupDeals.isNotEmpty) {
      list.add(const _DealTab(id: 'signup', label: 'Sign up Deals', icon: Icons.card_giftcard_rounded));
    }
    if (_promoDeals.isNotEmpty) {
      list.add(const _DealTab(id: 'promotions', label: 'My Promotions', icon: Icons.campaign_outlined));
    }
    return list;
  }

  List<Map<String, dynamic>> get _visibleDeals {
    List<Map<String, dynamic>> base;
    switch (_selectedTabId) {
      case 'favourite':
        final combined = <Map<String, dynamic>>[];
        final seen = <String>{};
        for (final d in [..._favDealsFromApi, ..._latestDeals]) {
          final k = _dealKey(d);
          if (_favouriteIds.contains(k) && !seen.contains(k)) {
            seen.add(k);
            combined.add(d);
          }
        }
        base = combined;
        break;
      case 'daily':
        base = _dailyDeals;
        break;
      case 'signup':
        base = _signupDeals;
        break;
      case 'promotions':
        base = _promoDeals;
        break;
      case 'latest':
      default:
        base = _latestDeals;
        break;
    }

    if (_searchQuery.isEmpty) return base;
    final q = _searchQuery.toLowerCase();
    return base.where((d) {
      final name = (d['dealName'] ?? '').toString().toLowerCase();
      final shop = (d['agentName'] ?? '').toString().toLowerCase();
      final desc = (d['dealDescription'] ?? '').toString().toLowerCase();
      return name.contains(q) || shop.contains(q) || desc.contains(q);
    }).toList();
  }

  Future<void> _toggleFavourite(Map<String, dynamic> deal) async {
    final key = _dealKey(deal);
    final wasFav = _favouriteIds.contains(key);
    final nextFav = !wasFav;

    void applyFavState(bool fav) {
      if (fav) {
        _favouriteIds.add(key);
        if (!_favDealsFromApi.any((d) => _dealKey(d) == key)) {
          _favDealsFromApi.insert(0, deal);
        }
      } else {
        _favouriteIds.remove(key);
        _favDealsFromApi.removeWhere((d) => _dealKey(d) == key);
      }
      for (final list in [_latestDeals, _favDealsFromApi, _dailyDeals, _signupDeals, _promoDeals]) {
        for (final item in list) {
          if (_dealKey(item) == key) {
            item['isFavourite'] = fav;
            item['productFavourite'] = fav ? 1 : 0;
            item['dealFavourite'] = fav ? 1 : 0;
          }
        }
      }
      deal['isFavourite'] = fav;
      deal['productFavourite'] = fav ? 1 : 0;
      deal['dealFavourite'] = fav ? 1 : 0;
    }

    setState(() => applyFavState(nextFav));

    final prodId = (deal['productId'] ?? deal['dealId'] ?? '')
        .toString()
        .replaceFirst(RegExp(r'^(dd_|reel_|makkal_deal_)'), '')
        .trim();

    bool ok = true;
    if (prodId.isNotEmpty && RegExp(r'^\d+$').hasMatch(prodId)) {
      ok = await MyDDAuthService.toggleFavouriteDeal(dealId: prodId);
    }

    if (!mounted) return;
    if (!ok) {
      setState(() => applyFavState(wasFav));
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not update favourite on SPAR. Please try again.'),
          backgroundColor: Color(0xFFDC2626),
          behavior: SnackBarBehavior.floating,
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }

    try {
      if (nextFav) {
        await SavedDealsService.saveDeal(deal);
      } else if (prodId.isNotEmpty) {
        await SavedDealsService.removeDeal(prodId);
      }
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_prefsFavIdsKey, _favouriteIds.toList());
    } catch (_) {}
  }

  String _formatDaysLeft(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty || trimmed.toLowerCase() == 'null') return '';
    if (trimmed.toLowerCase().contains('day')) return trimmed;

    DateTime? parsed = DateTime.tryParse(trimmed);
    if (parsed == null) {
      // Handle "Nov 30, 2026" or "dd-MM-yyyy" / "dd/MM/yyyy"
      final months = {
        'jan': 1, 'feb': 2, 'mar': 3, 'apr': 4, 'may': 5, 'jun': 6,
        'jul': 7, 'aug': 8, 'sep': 9, 'oct': 10, 'nov': 11, 'dec': 12,
      };
      final mNamed = RegExp(r'^([A-Za-z]{3,9})\s+(\d{1,2}),?\s+(\d{4})').firstMatch(trimmed);
      if (mNamed != null) {
        final m = months[mNamed.group(1)!.substring(0, 3).toLowerCase()];
        final d = int.tryParse(mNamed.group(2)!);
        final y = int.tryParse(mNamed.group(3)!);
        if (m != null && d != null && y != null) {
          parsed = DateTime(y, m, d);
        }
      } else {
        final mDmy = RegExp(r'^(\d{1,2})[-/](\d{1,2})[-/](\d{4})').firstMatch(trimmed);
        if (mDmy != null) {
          final d = int.tryParse(mDmy.group(1)!);
          final m = int.tryParse(mDmy.group(2)!);
          final y = int.tryParse(mDmy.group(3)!);
          if (m != null && d != null && y != null) {
            parsed = DateTime(y, m, d);
          }
        }
      }
    }

    if (parsed != null) {
      final diff = parsed.difference(DateTime.now()).inDays;
      if (diff <= 0) return 'Ends today';
      if (diff == 1) return '1 day left';
      return '$diff days left';
    }
    return trimmed;
  }

  Future<void> _openLocationPicker() async {
    final result = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (_) => BaltMapLocationPickerScreen(initialCity: _currentCity),
      ),
    );
    if (result != null && result.trim().isNotEmpty && mounted) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('user_selected_city', result.trim());
      setState(() {
        _currentCity = result.trim();
        _userLat = prefs.getDouble('smart_reels_user_lat') ?? _userLat;
        _userLng = prefs.getDouble('smart_reels_user_lng') ?? _userLng;
      });
      _loadAllDeals();
    }
  }

  Future<void> _openDealDetail(Map<String, dynamic> deal) async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ProductDetailScreen(
          deal: deal,
          allDeals: _latestDeals,
          shopName: (deal['agentName'] ?? deal['shopName'] ?? '').toString(),
          shopLogo: (deal['agentImage'] ?? deal['shopLogo'] ?? '').toString(),
          shopAddress: (deal['agentAddress'] ?? '').toString(),
          shopId: (deal['agentId'] ?? '').toString(),
        ),
      ),
    );
    if (!mounted) return;
    if (result is Map && result['isFavourite'] is bool) {
      final fav = result['isFavourite'] as bool;
      final key = _dealKey(deal);
      setState(() {
        if (fav) {
          _favouriteIds.add(key);
          if (!_favDealsFromApi.any((d) => _dealKey(d) == key)) {
            _favDealsFromApi.insert(0, deal);
          }
        } else {
          _favouriteIds.remove(key);
          _favDealsFromApi.removeWhere((d) => _dealKey(d) == key);
        }
        for (final list in [_latestDeals, _favDealsFromApi, _dailyDeals, _signupDeals, _promoDeals]) {
          for (final item in list) {
            if (_dealKey(item) == key) {
              item['isFavourite'] = fav;
              item['productFavourite'] = fav ? 1 : 0;
              item['dealFavourite'] = fav ? 1 : 0;
            }
          }
        }
      });
    }
  }

  void _openShopIfMatched(Map<String, dynamic> deal) {
    final targetName = (deal['agentName'] ?? '').toString().trim().toLowerCase();
    if (targetName.isNotEmpty) {
      for (final shop in _shopsCache) {
        final sName = (shop['username'] ?? shop['name'] ?? '').toString().trim().toLowerCase();
        if (sName.isNotEmpty && (sName == targetName || sName.contains(targetName) || targetName.contains(sName))) {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => BrandProfileScreen(
                brandName: (shop['username'] ?? shop['name'] ?? '').toString(),
                brandLogo: (shop['userPhoto'] ?? shop['logo'] ?? '').toString(),
                coverImage: (shop['coverImage'] ?? shop['cover'] ?? '').toString(),
                bio: (shop['bio'] ?? '').toString(),
                category: (shop['category'] ?? '').toString(),
                phone: (shop['phoneNumber'] ?? shop['phone'] ?? '').toString(),
                website: (shop['website'] ?? '').toString(),
                email: (shop['email'] ?? '').toString(),
                targetUserId: shop['id'] is int ? shop['id'] as int : int.tryParse((shop['id'] ?? '').toString()),
                shopId: shop['shopId']?.toString(),
                isRewardEnabled: shop['isRewardEnabled'] != false && shop['isRewardEnabled'] != 0,
              ),
            ),
          );
          return;
        }
      }
    }
    _openDealDetail(deal);
  }

  @override
  Widget build(BuildContext context) {
    final visibleDeals = _visibleDeals;
    final tabs = _tabs;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: _headerPurple,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: _bgColor,
        body: Column(
          children: [
            // 1. Rounded Purple Header matching SPAR NewMyDealsActivity
            _buildPurpleHeader(),

            // 2. Main Scrollable Deals Content
            Expanded(
              child: RefreshIndicator(
                color: _headerPurple,
                onRefresh: _loadAllDeals,
                child: _isLoading
                    ? _buildShimmerList()
                    : ListView(
                        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                        padding: const EdgeInsets.only(bottom: 28),
                        children: [
                          // Location Picker Row ("Chennai v")
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
                            child: GestureDetector(
                              onTap: _openLocationPicker,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    _currentCity,
                                    style: const TextStyle(
                                      color: Colors.black,
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  const Icon(
                                    Icons.keyboard_arrow_down_rounded,
                                    color: _headerPurple,
                                    size: 20,
                                  ),
                                ],
                              ),
                            ),
                          ),

                          // Horizontal Deal Category Chips (Latest Deals, Favourite, ...)
                          SizedBox(
                            height: 44,
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              physics: const BouncingScrollPhysics(),
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                              itemCount: tabs.length,
                              separatorBuilder: (_, __) => const SizedBox(width: 8),
                              itemBuilder: (_, idx) => _buildCategoryChip(tabs[idx]),
                            ),
                          ),

                          const SizedBox(height: 8),

                          // Deals Vertical Card List or Empty State
                          if (visibleDeals.isEmpty)
                            _buildEmptyState()
                          else
                            ...visibleDeals.map(_buildDealCard),
                        ],
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPurpleHeader() {
    final topPad = MediaQuery.of(context).padding.top;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(14, topPad + 6, 14, 14),
      decoration: const BoxDecoration(
        color: _headerPurple,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(24)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Top Row: Circular Back Button, Centered Title, Notification Bell
          SizedBox(
            height: 48,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: const Icon(
                        Icons.arrow_back_rounded,
                        color: _headerPurple,
                        size: 20,
                      ),
                    ),
                  ),
                ),
                const Text(
                  'My Deals',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                  ),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: GestureDetector(
                    onTap: widget.onNotificationTap,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        const Padding(
                          padding: EdgeInsets.all(6),
                          child: Icon(
                            Icons.notifications_none_outlined,
                            color: Colors.white,
                            size: 26,
                          ),
                        ),
                        if (widget.unreadNotificationCount > 0)
                          Positioned(
                            right: 2,
                            top: 2,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                              decoration: BoxDecoration(
                                color: const Color(0xFFE11D2A),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: Colors.white, width: 1.2),
                              ),
                              child: Text(
                                widget.unreadNotificationCount > 99
                                    ? '99+'
                                    : widget.unreadNotificationCount.toString(),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 9,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 10),

          // Rounded White Search Bar ("Search here")
          Container(
            height: 46,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
            ),
            child: TextField(
              controller: _searchController,
              textInputAction: TextInputAction.search,
              style: const TextStyle(
                color: Color(0xFF111827),
                fontSize: 15,
                fontWeight: FontWeight.w500,
              ),
              decoration: InputDecoration(
                hintText: 'Search here',
                hintStyle: const TextStyle(
                  color: Color(0xFF6B7280),
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                ),
                prefixIcon: const Icon(Icons.search_rounded, color: Colors.black87, size: 22),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.close_rounded, color: Color(0xFF6B7280), size: 18),
                        onPressed: () => _searchController.clear(),
                      )
                    : null,
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryChip(_DealTab tab) {
    final isSelected = tab.id == _selectedTabId;
    final isFavTab = tab.id == 'favourite';

    return GestureDetector(
      onTap: () => setState(() => _selectedTabId = tab.id),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? _activeChipBg : Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isSelected ? _activeChipRed : const Color(0xFFE5E7EB),
            width: isSelected ? 1.2 : 1.0,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isFavTab)
              Icon(
                isSelected ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                size: 17,
                color: isSelected ? _activeChipRed : const Color(0xFF6B7280),
              )
            else
              Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isSelected ? _activeChipRed : const Color(0xFF6B7280),
                    width: 1.4,
                  ),
                ),
                alignment: Alignment.center,
                child: Icon(
                  tab.icon,
                  size: 11,
                  color: isSelected ? _activeChipRed : const Color(0xFF6B7280),
                ),
              ),
            const SizedBox(width: 6),
            Text(
              tab.label,
              style: TextStyle(
                color: isSelected ? _activeChipRed : const Color(0xFF4B5563),
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDealCard(Map<String, dynamic> deal) {
    final title = (deal['dealName'] ?? deal['productName'] ?? 'Special Deal').toString();
    final imageUrl = (deal['productImage'] ?? deal['dealImage'] ?? '').toString().trim();
    final discount = (deal['productDiscountPercentage'] ?? '').toString().trim();
    final hasDiscount = discount.isNotEmpty && discount != '0';
    final currency = (deal['productCurrency'] ?? 'Rs').toString().trim();
    final finalPrice = (deal['productFinalPrice'] ?? '').toString().trim();
    final origPrice = (deal['productPrice'] ?? '').toString().trim();
    final showOrig = origPrice.isNotEmpty && origPrice != finalPrice;
    final daysLeft = _formatDaysLeft((deal['dealExpiredDate'] ?? '').toString());
    final storeName = (deal['agentName'] ?? '').toString().trim();
    final storeLogo = (deal['agentImage'] ?? '').toString().trim();
    final distance = (deal['agentDistance'] ?? '').toString().trim();
    final isFav = _favouriteIds.contains(_dealKey(deal));

    final curPrefix = currency.isNotEmpty ? currency : '';
    final formattedFinal = finalPrice.isNotEmpty ? '$curPrefix$finalPrice' : '';
    final formattedOrig = showOrig ? '$curPrefix$origPrice' : '';

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE5E7EB), width: 1.0),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => _openDealDetail(deal),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Row: Product Thumbnail + Details
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    // Product Image (88x88)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        width: 88,
                        height: 88,
                        color: const Color(0xFFF9FAFB),
                        child: imageUrl.isNotEmpty && imageUrl.startsWith('http')
                            ? CachedNetworkImage(
                                imageUrl: imageUrl,
                                fit: BoxFit.contain,
                                placeholder: (_, __) => const Center(
                                  child: Icon(Icons.local_offer_outlined, color: Color(0xFFD1D5DB), size: 28),
                                ),
                                errorWidget: (_, __, ___) => const Center(
                                  child: Icon(Icons.local_offer_outlined, color: Color(0xFFD1D5DB), size: 28),
                                ),
                              )
                            : const Center(
                                child: Icon(Icons.local_offer_rounded, color: Color(0xFFD1D5DB), size: 30),
                              ),
                      ),
                    ),

                    const SizedBox(width: 12),

                    // Product Info Column
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Tags Row: Green Discount Badge + Orange Days Left + Heart
                          Row(
                            children: [
                              if (hasDiscount) ...[
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: _discountGreen,
                                    borderRadius: BorderRadius.circular(5),
                                  ),
                                  child: Text(
                                    '$discount% off',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                              ],
                              if (daysLeft.isNotEmpty)
                                Expanded(
                                  child: Text(
                                    daysLeft,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: _daysOrange,
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                )
                              else
                                const Spacer(),
                              GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () => _toggleFavourite(deal),
                                child: Padding(
                                  padding: const EdgeInsets.only(left: 6, top: 2, bottom: 2),
                                  child: Icon(
                                    isFav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                                    size: 19,
                                    color: isFav ? _activeChipRed : const Color(0xFF9CA3AF),
                                  ),
                                ),
                              ),
                            ],
                          ),

                          const SizedBox(height: 6),

                          // Product Name (2 lines max, bold dark)
                          Text(
                            title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Color(0xFF0A1123),
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              height: 1.25,
                            ),
                          ),

                          // Price Row: Final Price (Green) + Strikethrough Original Price (Gray)
                          if (formattedFinal.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.baseline,
                              textBaseline: TextBaseline.alphabetic,
                              children: [
                                Text(
                                  formattedFinal,
                                  style: const TextStyle(
                                    color: _priceGreen,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                if (formattedOrig.isNotEmpty) ...[
                                  const SizedBox(width: 8),
                                  Text(
                                    formattedOrig,
                                    style: const TextStyle(
                                      color: Color(0xFF9CA3AF),
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w500,
                                      decoration: TextDecoration.lineThrough,
                                      decorationColor: Color(0xFF9CA3AF),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),

                // Bottom Store Info Strip (Divider + Logo + Store Name + Walking Distance)
                if (storeName.isNotEmpty || distance.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  const Divider(height: 1, thickness: 0.8, color: Color(0xFFECEEF1)),
                  const SizedBox(height: 9),
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _openShopIfMatched(deal),
                    child: Row(
                      children: [
                        if (storeName.isNotEmpty) ...[
                          ClipOval(
                            child: Container(
                              width: 18,
                              height: 18,
                              color: const Color(0xFFFFF0F2),
                              child: storeLogo.isNotEmpty && storeLogo.startsWith('http')
                                  ? CachedNetworkImage(
                                      imageUrl: storeLogo,
                                      fit: BoxFit.cover,
                                      errorWidget: (_, __, ___) => const Icon(
                                        Icons.storefront_rounded,
                                        size: 12,
                                        color: Color(0xFFEF0028),
                                      ),
                                    )
                                  : const Icon(
                                      Icons.storefront_rounded,
                                      size: 12,
                                      color: Color(0xFFEF0028),
                                    ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              storeName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Color(0xFF4B5563),
                                fontSize: 12.5,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ] else
                          const Spacer(),
                        if (distance.isNotEmpty) ...[
                          const SizedBox(width: 8),
                          const Icon(
                            Icons.directions_walk_rounded,
                            size: 14,
                            color: Color(0xFF6B7280),
                          ),
                          const SizedBox(width: 3),
                          Text(
                            distance,
                            style: const TextStyle(
                              color: Color(0xFF6B7280),
                              fontSize: 11.5,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ],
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

  Widget _buildEmptyState() {
    final isFav = _selectedTabId == 'favourite';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 64),
      child: Column(
        children: [
          Container(
            width: 68,
            height: 68,
            decoration: const BoxDecoration(
              color: Color(0xFFEDE9FE),
              shape: BoxShape.circle,
            ),
            child: Icon(
              isFav ? Icons.favorite_border_rounded : Icons.local_offer_outlined,
              color: _headerPurple,
              size: 32,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            _searchQuery.isNotEmpty
                ? 'No deals match "$_searchQuery"'
                : (isFav ? 'No favourite deals yet' : 'No deals available'),
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Color(0xFF1F2937),
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            isFav
                ? 'Tap the heart icon on any deal to save it here for quick access.'
                : 'Pull down to refresh or try another location.',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Color(0xFF6B7280),
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildShimmerList() {
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      itemCount: 5,
      itemBuilder: (_, __) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE5E7EB)),
        ),
        child: Row(
          children: [
            Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(width: 110, height: 16, decoration: BoxDecoration(color: const Color(0xFFF1F5F9), borderRadius: BorderRadius.circular(4))),
                  const SizedBox(height: 10),
                  Container(width: double.infinity, height: 14, decoration: BoxDecoration(color: const Color(0xFFF1F5F9), borderRadius: BorderRadius.circular(4))),
                  const SizedBox(height: 6),
                  Container(width: 140, height: 14, decoration: BoxDecoration(color: const Color(0xFFF1F5F9), borderRadius: BorderRadius.circular(4))),
                  const SizedBox(height: 10),
                  Container(width: 90, height: 16, decoration: BoxDecoration(color: const Color(0xFFF1F5F9), borderRadius: BorderRadius.circular(4))),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
