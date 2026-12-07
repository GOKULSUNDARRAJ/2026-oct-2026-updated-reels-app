import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../brand_profile_screen.dart';
import '../../direct_chat_screen.dart';
import '../../widgets/home_feed_utils.dart';
import '../../widgets/home_feed_widgets.dart';
import '../../api_config.dart';
import '../restaurant_search_screen.dart';

class RestaurantsTab extends StatefulWidget {
  final List<Map<String, dynamic>> registeredRestaurants;
  final List<Map<String, dynamic>> homeFeedData;
  final List<Map<String, dynamic>> reelsData;
  final String currentCity;
  final int unreadNotificationCount;
  final int unreadChatCount;
  final String profilePhotoUrl;
  final VoidCallback onLocationTap;
  final VoidCallback onNotificationTap;
  final VoidCallback onChatIconTap;
  final VoidCallback onLogoutTap;
  final Future<void> Function() onRefresh;

  const RestaurantsTab({
    super.key,
    required this.registeredRestaurants,
    required this.homeFeedData,
    required this.reelsData,
    required this.currentCity,
    required this.unreadNotificationCount,
    this.unreadChatCount = 0,
    required this.profilePhotoUrl,
    required this.onLocationTap,
    required this.onNotificationTap,
    required this.onChatIconTap,
    required this.onLogoutTap,
    required this.onRefresh,
  });

  @override
  State<RestaurantsTab> createState() => _RestaurantsTabState();
}

class _RestaurantsTabState extends State<RestaurantsTab> {
  static final Map<String, int> _shopDealCountCache = {};
  static final Set<String> _fetchingDealCounts = {};

  int get _unreadChatCount => widget.unreadChatCount;
  final Map<String, String> _restaurantCovers = {};
  String _profileName = '';
  String _shopCoverUrl = '';

  @override
  void initState() {
    super.initState();
    _loadProfileData();
    _prefetchShopDealCounts();
  }

  @override
  void didUpdateWidget(covariant RestaurantsTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.registeredRestaurants.length != widget.registeredRestaurants.length) {
      _prefetchShopDealCounts();
    }
  }

  void _prefetchShopDealCounts() {
    for (final rest in widget.registeredRestaurants) {
      final shopId = (rest['shopId'] ?? rest['shop_id'] ?? '').toString().trim();
      final isRewardEnabled = rest['isRewardEnabled'] != false &&
          rest['isRewardEnabled'] != 0 &&
          rest['isRewardEnabled']?.toString().toLowerCase() != 'false';
      if (shopId.isEmpty || !isRewardEnabled) continue;
      if (_shopDealCountCache.containsKey(shopId) || _fetchingDealCounts.contains(shopId)) continue;

      final identifier = (rest['id'] != null)
          ? rest['id'].toString()
          : Uri.encodeComponent((rest['username'] ?? rest['name'] ?? '').toString().trim());
      if (identifier.isEmpty) continue;

      _fetchingDealCounts.add(shopId);
      http
          .get(Uri.parse('${ApiConfig.baseUrl}/auth/shop/$identifier/rewards'))
          .timeout(const Duration(seconds: 6))
          .then((res) {
        if (res.statusCode == 200) {
          final data = jsonDecode(res.body);
          if (data is Map && data['deals'] is List) {
            final count = (data['deals'] as List).length;
            _shopDealCountCache[shopId] = count;
            if (mounted) setState(() {});
          }
        }
      }).catchError((_) {}).whenComplete(() {
        _fetchingDealCounts.remove(shopId);
      });
    }
  }

  Future<void> _loadProfileData() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (mounted) {
        setState(() {
          _profileName = prefs.getString('profile_name') ?? prefs.getString('username') ?? '';
          _shopCoverUrl = prefs.getString('shop_cover_image') ?? '';
        });
      }
    } catch (_) {}
  }

  List<Map<String, dynamic>> get _registeredRestaurants => widget.registeredRestaurants;
  List<Map<String, dynamic>> get _homeFeedData => widget.homeFeedData;
  List<Map<String, dynamic>> get _reelsData => widget.reelsData;
  String get _currentCity => widget.currentCity;
  int get _unreadNotificationCount => widget.unreadNotificationCount;
  String get _profilePhotoUrl => widget.profilePhotoUrl;
  bool get _isRestaurantsLoading => false;

  void _showLocationSelectorBottomSheet() => widget.onLocationTap();
  void _showNotificationsModal() => widget.onNotificationTap();
  void _showLogoutConfirmationDialog() => widget.onLogoutTap();

  Future<void> _fetchRestaurants() => widget.onRefresh();

  int? _parseTimeToMinutes(String raw) {
    final m = RegExp(r'(\d{1,2})(?::(\d{2}))?\s*(AM|PM)?', caseSensitive: false).firstMatch(raw.trim());
    if (m == null) return null;
    int hour = int.tryParse(m.group(1) ?? '') ?? 0;
    final int minute = int.tryParse(m.group(2) ?? '0') ?? 0;
    final String meridiem = (m.group(3) ?? '').toUpperCase();
    if (meridiem == 'PM' && hour < 12) hour += 12;
    if (meridiem == 'AM' && hour == 12) hour = 0;
    return hour * 60 + minute;
  }

  bool _computeIsShopOpen(String rawOpeningHours, String rawStatus) {
    final status = rawStatus.trim().toLowerCase();
    if (status == 'suspended' || status == 'closed' || status == 'deactivated') {
      return false;
    }

    const days = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
    final now = DateTime.now();
    final todayName = days[(now.weekday - 1).clamp(0, 6)];
    String todayHours = '';

    final trimmed = rawOpeningHours.trim();
    if (trimmed.isNotEmpty) {
      if (trimmed.startsWith('{') && trimmed.endsWith('}')) {
        try {
          final decoded = jsonDecode(trimmed);
          if (decoded is Map) {
            todayHours = (decoded[todayName] ??
                    decoded[todayName.toLowerCase()] ??
                    decoded[todayName.substring(0, 3)] ??
                    '')
                .toString()
                .trim();
          }
        } catch (_) {}
      } else {
        final lines = trimmed.split(RegExp(r'[\r\n]+')).map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
        bool matchedAnyDayLine = false;
        for (final line in lines) {
          for (final day in days) {
            final prefix = RegExp('^${day}[:\\-\\s]+', caseSensitive: false);
            if (prefix.hasMatch(line)) {
              matchedAnyDayLine = true;
              if (day == todayName) {
                todayHours = line.replaceFirst(prefix, '').trim();
              }
              break;
            }
          }
        }
        if (!matchedAnyDayLine) {
          String single = trimmed;
          final colonIdx = single.indexOf(':');
          if (colonIdx > 0 && colonIdx < 15 && single.toLowerCase().contains('mon')) {
            single = single.substring(colonIdx + 1).trim();
          }
          todayHours = single;
        }
      }
    }

    if (todayHours.isEmpty) return true;
    final lower = todayHours.toLowerCase();
    if (lower.contains('closed')) return false;
    if (lower.contains('24 hour') || lower.contains('24/7')) return true;

    final parts = todayHours.split(RegExp(r'\s*[-–—to]+\s*', caseSensitive: false));
    if (parts.length >= 2) {
      final openMin = _parseTimeToMinutes(parts[0]);
      final closeMin = _parseTimeToMinutes(parts[1]);
      if (openMin != null && closeMin != null) {
        final nowMin = now.hour * 60 + now.minute;
        if (closeMin <= openMin) {
          // Overnight / midnight close (e.g. 10:00 AM - 12:00 AM)
          return nowMin >= openMin || nowMin < closeMin;
        }
        return nowMin >= openMin && nowMin < closeMin;
      }
    }

    return true;
  }

  @override
  Widget build(BuildContext context) {
    return _buildContent();
  }

  Widget _buildContent() {
    final List<Map<String, dynamic>> combinedList = [];
    final Set<String> seenNames = {};

    // 1. Add all API registered restaurants
    for (final rest in _registeredRestaurants) {
      final name = (rest['username'] ?? rest['name'] ?? rest['restaurantName'] ?? '').toString().trim();
      if (name.isEmpty || seenNames.contains(name.toLowerCase())) continue;
      seenNames.add(name.toLowerCase());

      final phone = (rest['phoneNumber'] ?? rest['phone'] ?? '').toString();
      final rawBio = (rest['bio'] ?? rest['description'] ?? 'Fresh deals & unique offers from $name.').toString();
      final userPhoto = (rest['userPhoto'] ?? rest['logo'] ?? '').toString();

      // Parse encoded bio for category, website, email, and cover
      String parsedBioText = rawBio;
      String parsedCategory = (rest['category'] ?? rest['type'] ?? '').toString();
      String parsedWebsite = (rest['website'] ?? '').toString();
      String parsedCover = (rest['coverImage'] ?? rest['shopCoverImage'] ?? rest['cover'] ?? '').toString();

      String extractMarkerVal(String text, List<String> markers) {
        for (final m in markers) {
          final idx = text.indexOf(m);
          if (idx >= 0) {
            final start = idx + m.length;
            int end = text.indexOf('\n', start);
            if (end < 0) end = text.length;
            final val = text.substring(start, end).trim();
            if (val.isNotEmpty) return val;
          }
        }
        return '';
      }

      final catMarkers = ['[CAT]', '§CAT§', 'Â§CATÂ§', '||CAT||', ' CAT '];
      final webMarkers = ['[WEB]', '§WEB§', 'Â§WEBÂ§', '||WEB||', ' WEB '];
      final emaMarkers = ['[EMA]', '§EMA§', 'Â§EMAÂ§', '||EMA||', ' EMA '];
      final covMarkers = ['[COV]', '§COV§', 'Â§COVÂ§', '||COV||', ' COV '];

      int firstDelimIdx = rawBio.length;
      for (final markers in [catMarkers, webMarkers, emaMarkers, covMarkers]) {
        for (final m in markers) {
          final idx = rawBio.indexOf(m);
          if (idx >= 0 && idx < firstDelimIdx) {
            firstDelimIdx = idx;
          }
        }
      }

      parsedBioText = rawBio.substring(0, firstDelimIdx).trimRight();
      final extCat = extractMarkerVal(rawBio, catMarkers);
      if (extCat.isNotEmpty && parsedCategory.isEmpty) parsedCategory = extCat;
      final extWeb = extractMarkerVal(rawBio, webMarkers);
      if (extWeb.isNotEmpty && parsedWebsite.isEmpty) parsedWebsite = extWeb;
      String extCov = extractMarkerVal(rawBio, covMarkers);
      if (extCov.isNotEmpty && !extCov.startsWith('http')) {
        extCov = 'https://firebasestorage.googleapis.com/v0/b/${ApiConfig.storageBucket}/o/profile_covers%2F$extCov';
      }
      if (extCov.isNotEmpty && parsedCover.isEmpty) parsedCover = extCov;

      final category = parsedCategory.isNotEmpty ? parsedCategory : 'Restaurant & Cafe';
      final address = (rest['address'] ?? rest['location'] ?? 'Location not specified').toString();
      final website = parsedWebsite.isNotEmpty ? parsedWebsite : 'www.${name.toLowerCase().replaceAll(' ', '')}.com';

      // Look for genuine uploaded cover image
      String cover = parsedCover;
      if (cover.isEmpty) {
        cover = _restaurantCovers[name.toLowerCase().trim()] ?? '';
      }
      if (cover.isEmpty && _shopCoverUrl.isNotEmpty && _profileName.isNotEmpty && name.toLowerCase().trim() == _profileName.toLowerCase().trim()) {
        cover = _shopCoverUrl;
      }
      if (cover.isEmpty) {
        for (final post in _homeFeedData) {
          if ((post['username'] ?? '').toString().toLowerCase().trim() == name.toLowerCase().trim()) {
            final pCover = (post['coverImage'] ?? post['shopCoverImage'] ?? post['imageUrl'] ?? post['cover'] ?? '').toString();
            if (pCover.isNotEmpty && pCover.startsWith('http') && !pCover.contains('photo-1517248135467') && !pCover.contains('photo-1568901346375')) {
              cover = pCover;
              _restaurantCovers[name.toLowerCase().trim()] = pCover;
              break;
            }
          }
        }
      }

      // Extract and clean genuine deal text (parse || DEAL_DATA:)
      String dealText = (rest['deal'] ?? rest['offer'] ?? '').toString();
      bool hasPrimaryDeal = false;

      for (final post in [..._homeFeedData, ..._reelsData]) {
        if ((post['username'] ?? '').toString().trim().toLowerCase() == name.toLowerCase()) {
          if (isDealExpiredNow(post)) {
            stripExpiredDealFields(post);
            continue;
          }
          final dTitle = (post['dealTitle'] ?? post['deal_title'] ?? '').toString().trim();
          final dCaption = (post['caption'] ?? '').toString();
          final bool captionHasDeal = dCaption.contains('||DEAL_DATA:') || dCaption.contains('|| DEAL_DATA:');
          if (dTitle.isNotEmpty || captionHasDeal) {
            hasPrimaryDeal = true;
            if (dealText.isEmpty && dTitle.isNotEmpty) {
              dealText = dTitle;
            }
          }
        }
      }

      String cleanDeal = dealText;
      if (cleanDeal.contains('||DEAL_DATA:') || cleanDeal.contains('|| DEAL_DATA:')) {
        try {
          final parsed = extractDealDataFromCaption(cleanDeal);
          if (isDealExpiredNow(parsed)) {
            cleanDeal = '';
          } else {
            final t = (parsed['title'] ?? parsed['dealTitle'] ?? '').toString();
            final p = (parsed['offerPrice'] ?? parsed['price'] ?? parsed['dealPrice'] ?? '').toString();
            if (t.isNotEmpty) {
              cleanDeal = p.isNotEmpty ? "$t • $p" : t;
            } else {
              cleanDeal = cleanCaptionWithoutDealData(cleanDeal);
            }
          }
        } catch (_) {
          cleanDeal = cleanCaptionWithoutDealData(cleanDeal);
        }
      }
      if (cleanDeal.contains('#')) {
        cleanDeal = cleanDeal.split('#').first.trim();
      }
      if (cleanDeal.length > 55) {
        cleanDeal = cleanDeal.substring(0, 55) + '...';
      }
      if (cleanDeal.isEmpty) {
        cleanDeal = 'FLAT 50% OFF up to â¹100';
      }

      String resolvedLogoForList = userPhoto;
      if (resolvedLogoForList.isEmpty ||
          !resolvedLogoForList.startsWith('http') ||
          resolvedLogoForList.contains('photo-1568901346375')) {
        for (final post in _homeFeedData) {
          final u = (post['username'] ?? '').toString();
          final p = (post['userPhoto'] ?? '').toString();
          if (u.trim().toLowerCase() == name.toLowerCase() &&
              p.isNotEmpty &&
              p.startsWith('http') &&
              !p.contains('photo-1568901346375')) {
            resolvedLogoForList = p;
            break;
          }
        }
      }

      final String restShopId = (rest['shopId'] ?? rest['shop_id'] ?? '').toString().trim();
      final bool restRewardEnabled = rest['isRewardEnabled'] != false &&
          rest['isRewardEnabled'] != 0 &&
          rest['isRewardEnabled']?.toString().toLowerCase() != 'false';
      final int? cachedDealCount = restShopId.isNotEmpty ? _shopDealCountCache[restShopId] : null;
      final bool hasMyDdDeals = restShopId.isNotEmpty &&
          restRewardEnabled &&
          (cachedDealCount == null || cachedDealCount > 0);
      final bool hasShopDeals = hasMyDdDeals || hasPrimaryDeal || (rest['isPrimaryDeal'] == true);

      final String restOpeningHours = (rest['openingHours'] ?? rest['opening_hours'] ?? '').toString().trim();
      final String restStatus = (rest['status'] ?? 'active').toString().trim();
      final bool isShopOpen = _computeIsShopOpen(restOpeningHours, restStatus);

      combinedList.add({
        'id': rest['id'],
        'targetUserId': rest['id'],
        'shopId': restShopId,
        'isRewardEnabled': restRewardEnabled,
        'hasDeals': hasShopDeals,
        'dealCount': cachedDealCount,
        'openingHours': restOpeningHours,
        'status': restStatus,
        'isOpen': isShopOpen,
        'name': name,
        'logo': userPhoto,
        'resolvedLogo': resolvedLogoForList,
        'cover': cover,
        'resolvedCover': cover,
        'category': category,
        'address': address,
        'bio': parsedBioText,
        'phone': phone,
        'website': website,
        'email': rest['email'] ?? '',
        'rating': (rest['rating'] ?? '4.2').toString(),
        'ratingCount': (rest['ratingCount'] ?? '(100+)').toString(),
        'deliveryTime': (rest['deliveryTime'] ?? '20â30 mins').toString(),
        'distance': (rest['distance'] ?? '1.2 km').toString(),
        'priceInfo': (rest['priceInfo'] ?? 'â¹200 for one / Free Delivery').toString(),
        'deal': cleanDeal,
        'isPrimaryDeal': hasPrimaryDeal || (rest['isPrimaryDeal'] == true),
      });
    }

    // 2. Only active registered restaurants from _registeredRestaurants are displayed
    for (final post in const <Map<String, dynamic>>[]) {
      final name = (post['username'] ?? '').toString().trim();
      if (name.isEmpty || seenNames.contains(name.toLowerCase()) || name == 'balt.user') continue;
      
      final bool isShop = (post['dealTitle'] != null && post['dealTitle'].toString().isNotEmpty) ||
                          (post['dealPrice'] != null) ||
                          (post['type'] == 'REEL' && post['productName'] != null);
      if (!isShop) continue;

      seenNames.add(name.toLowerCase());
      final userPhoto = (post['userPhoto'] ?? '').toString();
      final dealTitle = (post['dealTitle'] ?? post['caption'] ?? 'Special Offer Available').toString();

      String cleanDeal = dealTitle;
      if (cleanDeal.contains('|| DEAL_DATA:')) {
        try {
          final jsonStr = cleanDeal.split('|| DEAL_DATA:').last.trim();
          final parsed = jsonDecode(jsonStr);
          final t = (parsed['title'] ?? parsed['dealTitle'] ?? '').toString();
          final p = (parsed['price'] ?? parsed['dealPrice'] ?? '').toString();
          if (t.isNotEmpty) {
            cleanDeal = p.isNotEmpty ? "$t â¢ $p" : t;
          } else {
            cleanDeal = cleanDeal.split('|| DEAL_DATA:').first.trim();
          }
        } catch (_) {
          cleanDeal = cleanDeal.split('|| DEAL_DATA:').first.trim();
        }
      }
      if (cleanDeal.contains('#')) {
        cleanDeal = cleanDeal.split('#').first.trim();
      }
      if (cleanDeal.length > 55) {
        cleanDeal = cleanDeal.substring(0, 55) + '...';
      }

      String cover = _restaurantCovers[name.toLowerCase().trim()] ?? '';
      if (cover.isEmpty && _shopCoverUrl.isNotEmpty && _profileName.isNotEmpty && name.toLowerCase().trim() == _profileName.toLowerCase().trim()) {
        cover = _shopCoverUrl;
      }
      if (cover.isEmpty) {
        for (final post in _homeFeedData) {
          if ((post['username'] ?? '').toString().toLowerCase().trim() == name.toLowerCase().trim()) {
            final pCover = (post['coverImage'] ?? post['shopCoverImage'] ?? post['cover'] ?? '').toString();
            if (pCover.isNotEmpty && pCover.startsWith('http') && !pCover.contains('photo-1517248135467') && !pCover.contains('photo-1568901346375')) {
              cover = pCover;
              _restaurantCovers[name.toLowerCase().trim()] = pCover;
              break;
            }
          }
        }
      }

      combinedList.add({
        'name': name,
        'logo': userPhoto,
        'cover': cover,
        'category': (post['category'] ?? 'Restaurant & Cafe').toString(),
        'address': (post['location'] ?? 'Nearby').toString(),
        'bio': 'Welcome to $name profile on Balt.',
        'phone': '',
        'website': 'www.${name.toLowerCase().replaceAll(' ', '')}.com',
        'email': '',
        'rating': '4.2',
        'ratingCount': '(50+)',
        'deliveryTime': '20â30 mins',
        'distance': '1.0 km',
        'priceInfo': post['dealPrice'] != null ? 'â¹${post['dealPrice']} for one' : 'â¹200 for one',
        'deal': cleanDeal,
        'isPrimaryDeal': true,
      });
    }

    final filteredList = combinedList;

    void openDedicatedSearchPage() {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => RestaurantSearchScreen(
            restaurants: combinedList,
            currentCity: _currentCity,
          ),
        ),
      );
    }

    return SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Header (Location & Chat/Notifications)
          Padding(
            padding: const EdgeInsets.fromLTRB(16.0, 4.0, 16.0, 6.0),
            child: Row(
              children: [
                GestureDetector(
                  onTap: _showLocationSelectorBottomSheet,
                  child: Row(
                    children: [
                      const Icon(Icons.location_on, color: Color(0xFFE9610B), size: 28),
                      const SizedBox(width: 6),
                      Text(
                        _currentCity,
                        style: const TextStyle(
                          color: Colors.black,
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(width: 4),
                      const Icon(Icons.keyboard_arrow_down, color: Colors.black, size: 24),
                    ],
                  ),
                ),
                const Spacer(),
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    IconButton(
                      onPressed: widget.onChatIconTap,
                      icon: SvgPicture.asset(
                        'assets/icons/chat.svg',
                        width: 26,
                        height: 26,
                        colorFilter: const ColorFilter.mode(Colors.black, BlendMode.srcIn),
                      ),
                    ),
                    if (_unreadChatCount > 0)
                      Positioned(
                        right: 4,
                        top: 4,
                        child: Container(
                          padding: const EdgeInsets.all(4),
                          decoration: const BoxDecoration(
                            color: Color(0xFFFF3B30),
                            shape: BoxShape.circle,
                          ),
                          constraints: const BoxConstraints(
                            minWidth: 16,
                            minHeight: 16,
                          ),
                          child: Text(
                            '$_unreadChatCount',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),

          // 2. Modern Food Delivery Search Bar — taps open the dedicated RestaurantSearchScreen
          GestureDetector(
            onTap: openDedicatedSearchPage,
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 4.0),
              padding: const EdgeInsets.symmetric(horizontal: 14.0, vertical: 12.0),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14.0),
                border: Border.all(color: const Color(0xFFE2E8F0), width: 1.2),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.04),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: const Row(
                children: [
                  Icon(Icons.search, color: Color(0xFF64748B), size: 22),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      "Search for 'Biryani', 'Burgers' or 'KFC'...",
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Color(0xFF94A3B8),
                        fontSize: 13.5,
                        fontWeight: FontWeight.normal,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),

          // 3. Section Title: "Restaurants"
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 6.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Restaurants',
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    color: Colors.black,
                    letterSpacing: -0.5,
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  width: 65,
                  height: 3.5,
                  decoration: BoxDecoration(
                    color: Colors.black,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),

          // 4. Vertical Restaurants Cards List
          Expanded(
            child: filteredList.isEmpty
                ? RefreshIndicator(
                    color: const Color(0xFFE9610B),
                    onRefresh: () async {
                      await _fetchRestaurants();
                    },
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                      children: [
                        const SizedBox(height: 80),
                        Center(
                          child: Padding(
                            padding: const EdgeInsets.all(32.0),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.storefront_outlined, size: 64, color: Colors.grey.shade400),
                                const SizedBox(height: 16),
                                const Text(
                                  'No Restaurants Available',
                                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.black87),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'Available shops and restaurants in $_currentCity will appear here once registered.',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(fontSize: 14, color: Colors.black54),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                : RefreshIndicator(
                    color: const Color(0xFFE9610B),
                    onRefresh: () async {
                      await _fetchRestaurants();
                    },
                    child: ListView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                      physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                      itemCount: filteredList.length,
                      itemBuilder: (context, index) {
                final rest = filteredList[index];
                final rName = (rest['name'] ?? '').toString().trim().toLowerCase();
                final logoUrl = (rest['logo'] ?? '').toString();

                String resolvedCover = (rest['cover'] ?? rest['coverImage'] ?? rest['shopCoverImage'] ?? '').toString();
                if (resolvedCover.isEmpty || resolvedCover.contains('photo-1517248135467') || resolvedCover.contains('photo-1504674900247')) {
                  final stored = _restaurantCovers[rName];
                  if (stored != null && stored.isNotEmpty && !stored.contains('photo-1517248135467') && !stored.contains('photo-1504674900247')) {
                    resolvedCover = stored;
                  }
                }
                final myName = _profileName.trim().toLowerCase();
                if ((resolvedCover.isEmpty || resolvedCover.contains('photo-1517248135467') || resolvedCover.contains('photo-1504674900247')) &&
                    myName.isNotEmpty && rName == myName && _shopCoverUrl.isNotEmpty) {
                  resolvedCover = _shopCoverUrl;
                }
                if (resolvedCover.isEmpty || resolvedCover.contains('photo-1517248135467') || resolvedCover.contains('photo-1504674900247')) {
                  for (final post in _homeFeedData) {
                    final u = (post['username'] ?? '').toString().trim().toLowerCase();
                    if (u == rName) {
                      final pCover = (post['coverImage'] ?? post['shopCoverImage'] ?? post['imageUrl'] ?? '').toString();
                      if (pCover.isNotEmpty && pCover.startsWith('http') && !pCover.contains('photo-1517248135467') && !pCover.contains('photo-1568901346375') && !pCover.contains('photo-1504674900247')) {
                        resolvedCover = pCover;
                        break;
                      }
                    }
                  }
                }
                if (resolvedCover.contains('photo-1517248135467') || resolvedCover.contains('photo-1504674900247')) {
                  resolvedCover = '';
                }

                final coverUrl = resolvedCover;

                bool hasValidLogo = logoUrl.isNotEmpty && logoUrl.startsWith('http') && !logoUrl.contains('photo-1568901346375');
                String resolvedLogo = logoUrl;

                if (!hasValidLogo) {
                  for (final post in _homeFeedData) {
                    final u = (post['username'] ?? '').toString();
                    final p = (post['userPhoto'] ?? '').toString();
                    if (u.trim().toLowerCase() == rest['name'].toString().trim().toLowerCase() &&
                        p.isNotEmpty &&
                        p.startsWith('http') &&
                        !p.contains('photo-1568901346375')) {
                      resolvedLogo = p;
                      hasValidLogo = true;
                      break;
                    }
                  }
                }

                final rating = (rest['rating'] ?? '4.2').toString();
                final ratingCount = (rest['ratingCount'] ?? '(1k+)').toString();
                final category = (rest['category'] ?? 'Fast Food').toString();
                final deliveryTime = (rest['deliveryTime'] ?? '25â30 mins').toString();
                final distance = (rest['distance'] ?? '1.2 km').toString();
                final priceInfo = (rest['priceInfo'] ?? 'â¹200 for one / Free Delivery').toString();
                final dealText = (rest['deal'] ?? 'FLAT 50% OFF up to â¹100').toString();
                final bool isPrimaryDeal = rest['isPrimaryDeal'] == true;

                void openShopProfile() {
                  final dynamic rawTargetId = rest['targetUserId'] ?? rest['id'];
                  final int? targetUserId = rawTargetId is int
                      ? rawTargetId
                      : int.tryParse(rawTargetId?.toString() ?? '');
                  final String? resolvedShopId =
                      (rest['shopId']?.toString().trim().isNotEmpty == true)
                          ? rest['shopId'].toString().trim()
                          : null;
                  final bool isRewardEnabled = rest['isRewardEnabled'] != false &&
                      rest['isRewardEnabled'] != 0 &&
                      rest['isRewardEnabled']?.toString().toLowerCase() != 'false';
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => BrandProfileScreen(
                        brandName: rest['name'],
                        brandLogo: resolvedLogo,
                        bio: rest['bio'],
                        category: rest['category'],
                        phone: rest['phone'],
                        website: rest['website'],
                        email: rest['email'] ?? '',
                        coverImage: coverUrl,
                        targetUserId: targetUserId,
                        shopId: resolvedShopId,
                        isRewardEnabled: isRewardEnabled,
                        openingHours: (rest['openingHours'] ?? '').toString(),
                        status: (rest['status'] ?? 'active').toString(),
                      ),
                    ),
                  );
                }

                return GestureDetector(
                  onTap: openShopProfile,
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 20.0),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20.0),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.06),
                          blurRadius: 16,
                          offset: const Offset(0, 4),
                        ),
                      ],
                      border: Border.all(color: const Color(0xFFEEEEEE), width: 1),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // 1. Food Banner with Floating Brand Logo Badge on Top-Right
                        Stack(
                          clipBehavior: Clip.none,
                          children: [
                            SizedBox(
                              height: 180,
                              width: double.infinity,
                              child: (coverUrl.isNotEmpty && coverUrl.startsWith('http') && !coverUrl.contains('photo-1504674900247') && !coverUrl.contains('photo-1517248135467'))
                                  ? Image.network(
                                      coverUrl,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, __, ___) => Image.asset(
                                        'assets/icons/cover_placeholder.png',
                                        fit: BoxFit.cover,
                                      ),
                                    )
                                  : Image.asset(
                                      'assets/icons/cover_placeholder.png',
                                      fit: BoxFit.cover,
                                    ),
                            ),
                            // Open / Closed Status Pill Badge (top-left of banner)
                            Positioned(
                              top: 14,
                              left: 14,
                              child: Builder(
                                builder: (_) {
                                  final bool isOpen = rest['isOpen'] != false;
                                  final Color dotAndTextColor = isOpen
                                      ? const Color(0xFF059669)
                                      : const Color(0xFFDC2626);
                                  return Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5.5),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withOpacity(0.95),
                                      borderRadius: BorderRadius.circular(999),
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black.withOpacity(0.18),
                                          blurRadius: 6,
                                          offset: const Offset(0, 2),
                                        ),
                                      ],
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Container(
                                          width: 7.5,
                                          height: 7.5,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: dotAndTextColor,
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          isOpen ? 'Open' : 'Closed',
                                          style: TextStyle(
                                            color: dotAndTextColor,
                                            fontSize: 12,
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: 0.15,
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                            ),
                            // Floating Brand Logo Badge with bottom-right Deals tag icon when shop has deals
                            Positioned(
                              top: 14,
                              right: 14,
                              child: Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  Container(
                                    width: 54,
                                    height: 54,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: Colors.white,
                                      border: Border.all(color: Colors.white, width: 2.5),
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black.withOpacity(0.22),
                                          blurRadius: 6,
                                          offset: const Offset(0, 2),
                                        ),
                                      ],
                                    ),
                                    child: ClipOval(
                                      child: (hasValidLogo && resolvedLogo.isNotEmpty && resolvedLogo.startsWith('http') && !resolvedLogo.contains('photo-1568901346375'))
                                          ? Image.network(
                                              resolvedLogo,
                                              width: 54,
                                              height: 54,
                                              fit: BoxFit.cover,
                                              errorBuilder: (_, __, ___) => Image.asset(
                                                'assets/icons/avatar_placeholder.png',
                                                width: 54,
                                                height: 54,
                                                fit: BoxFit.cover,
                                              ),
                                            )
                                          : Image.asset(
                                              'assets/icons/avatar_placeholder.png',
                                              width: 54,
                                              height: 54,
                                              fit: BoxFit.cover,
                                            ),
                                    ),
                                  ),
                                  if (rest['hasDeals'] == true)
                                    Positioned(
                                      bottom: -2,
                                      right: -2,
                                      child: Container(
                                        width: 22,
                                        height: 22,
                                        decoration: BoxDecoration(
                                          color: Colors.white,
                                          shape: BoxShape.circle,
                                          border: Border.all(color: const Color(0xFFE2E8F0), width: 1.0),
                                          boxShadow: [
                                            BoxShadow(
                                              color: Colors.black.withOpacity(0.18),
                                              blurRadius: 4,
                                              offset: const Offset(0, 1),
                                            ),
                                          ],
                                        ),
                                        alignment: Alignment.center,
                                        child: const Icon(
                                          Icons.local_offer_rounded,
                                          color: Color(0xFFE9610B),
                                          size: 13,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),

                        // 2. Real Content Info Body from Profile
                        Padding(
                          padding: const EdgeInsets.all(16.0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Row 1: Restaurant Name & Category Badge
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  Expanded(
                                    child: Text(
                                      rest['name'],
                                      style: const TextStyle(
                                        fontSize: 20,
                                        fontWeight: FontWeight.w800,
                                        color: Colors.black,
                                        letterSpacing: -0.3,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  if (category.isNotEmpty) ...[
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFFFF3E0),
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(color: const Color(0xFFFFE0B2)),
                                      ),
                                      child: Text(
                                        category,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: Color(0xFFE9610B),
                                          fontWeight: FontWeight.w700,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 8),

                              // Row 2: Bio / Description from Edit Profile
                              if ((rest['bio'] ?? '').toString().isNotEmpty) ...[
                                Text(
                                  rest['bio'].toString(),
                                  style: const TextStyle(
                                    fontSize: 14,
                                    color: Color(0xFF555555),
                                    fontWeight: FontWeight.w400,
                                    height: 1.35,
                                  ),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 12),
                              ],

                              // Row 3: Styled Contact Chips (Phone, Website, Email)
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  if ((rest['phone'] ?? '').toString().isNotEmpty)
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFF8F9FA),
                                        borderRadius: BorderRadius.circular(6),
                                        border: Border.all(color: const Color(0xFFE9ECEF)),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(Icons.phone_outlined, size: 13, color: Color(0xFF6C757D)),
                                          const SizedBox(width: 5),
                                          Flexible(
                                            child: Text(
                                              rest['phone'].toString(),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(fontSize: 12, color: Color(0xFF343A40), fontWeight: FontWeight.w500),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  if ((rest['website'] ?? '').toString().isNotEmpty)
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFF0F7FF),
                                        borderRadius: BorderRadius.circular(6),
                                        border: Border.all(color: const Color(0xFFD0E3FF)),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(Icons.language, size: 13, color: Color(0xFF0066CC)),
                                          const SizedBox(width: 5),
                                          Flexible(
                                            child: Text(
                                              rest['website'].toString(),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(fontSize: 12, color: Color(0xFF0066CC), fontWeight: FontWeight.w600),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                ],
                              ),
                            ],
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
      ],
    ),
  );
  }


}
