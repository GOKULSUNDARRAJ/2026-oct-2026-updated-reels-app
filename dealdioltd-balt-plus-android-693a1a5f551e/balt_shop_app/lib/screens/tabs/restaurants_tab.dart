import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../brand_profile_screen.dart';
import '../../direct_chat_screen.dart';
import '../../widgets/home_feed_utils.dart';
import '../../widgets/home_feed_widgets.dart';
import '../../api_config.dart';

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
  int get _unreadChatCount => widget.unreadChatCount;
  final TextEditingController _restaurantSearchController = TextEditingController();
  final Map<String, String> _restaurantCovers = {};
  String _profileName = '';
  String _shopCoverUrl = '';

  @override
  void initState() {
    super.initState();
    _loadProfileData();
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
  String _restaurantSearchQuery = '';
  String _selectedCategory = 'All';
  final List<String> _restaurantFilterCategories = ['All', 'American - Chicken Burger', 'Café & Bakery', 'Asian Cuisine', 'Pizza & Italian', 'Desserts & Ice Cream'];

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

  @override
  void dispose() {
    _restaurantSearchController.dispose();
    super.dispose();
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

      final catMarkers = ['[CAT]', 'Â§CATÂ§', '||CAT||', ' CAT '];
      final webMarkers = ['[WEB]', 'Â§WEBÂ§', '||WEB||', ' WEB '];
      final emaMarkers = ['[EMA]', 'Â§EMAÂ§', '||EMA||', ' EMA '];
      final covMarkers = ['[COV]', 'Â§COVÂ§', '||COV||', ' COV '];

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

      for (final post in _homeFeedData) {
        if ((post['username'] ?? '').toString().toLowerCase() == name.toLowerCase()) {
          if (isDealExpiredNow(post)) {
            stripExpiredDealFields(post);
            continue;
          }
          final dTitle = (post['dealTitle'] ?? post['deal_title'] ?? '').toString();
          if (dealText.isEmpty && dTitle.isNotEmpty) {
            dealText = dTitle;
            hasPrimaryDeal = true;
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

      combinedList.add({
        'name': name,
        'logo': userPhoto,
        'cover': cover,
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

    final filteredList = _restaurantSearchQuery.isEmpty
        ? combinedList
        : combinedList.where((rest) {
            final q = _restaurantSearchQuery.toLowerCase();
            final name = (rest['name'] ?? '').toString().toLowerCase();
            final cat = (rest['category'] ?? '').toString().toLowerCase();
            final deal = (rest['deal'] ?? '').toString().toLowerCase();
            final bio = (rest['bio'] ?? '').toString().toLowerCase();
            final addr = (rest['address'] ?? '').toString().toLowerCase();
            return name.contains(q) || cat.contains(q) || deal.contains(q) || bio.contains(q) || addr.contains(q);
          }).toList();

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
                      const Icon(Icons.location_on, color: Color(0xFFEF0028), size: 28),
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

          // 2. Modern Food Delivery Search Bar (Matching Reference Design)
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 4.0),
            padding: const EdgeInsets.symmetric(horizontal: 14.0, vertical: 4.0),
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
            child: Row(
              children: [
                const Icon(Icons.search, color: Color(0xFF64748B), size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _restaurantSearchController,
                    onChanged: (val) {
                      setState(() {
                        _restaurantSearchQuery = val.trim();
                      });
                    },
                    style: const TextStyle(
                      color: Colors.black87,
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                    decoration: const InputDecoration(
                      hintText: "Search for 'Biryani', 'Burgers' or 'KFC'...",
                      hintStyle: TextStyle(
                        color: Color(0xFF94A3B8),
                        fontSize: 13.5,
                        fontWeight: FontWeight.normal,
                      ),
                      isDense: true,
                      contentPadding: EdgeInsets.symmetric(vertical: 8),
                      border: InputBorder.none,
                    ),
                  ),
                ),
                if (_restaurantSearchQuery.isNotEmpty)
                  GestureDetector(
                    onTap: () {
                      setState(() {
                        _restaurantSearchController.clear();
                        _restaurantSearchQuery = '';
                      });
                    },
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 4.0),
                      child: Icon(Icons.close, color: Colors.black45, size: 18),
                    ),
                  ),

              ],
            ),
          ),
          const SizedBox(height: 6),

          // 3. Section Title: "Restaurants" when browsing, compact "Shops" label when searching
          if (_restaurantSearchQuery.isEmpty) ...[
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
          ] else ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16.0, 4.0, 16.0, 2.0),
              child: Text(
                'Shops (${filteredList.length})',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF64748B),
                ),
              ),
            ),
          ],

          // 4. Vertical Restaurants Cards List
          Expanded(
            child: filteredList.isEmpty
                ? RefreshIndicator(
                    color: const Color(0xFFEF0028),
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
                                Icon(_restaurantSearchQuery.isNotEmpty ? Icons.search_off : Icons.storefront_outlined, size: 64, color: Colors.grey.shade400),
                                const SizedBox(height: 16),
                                Text(
                                  _restaurantSearchQuery.isNotEmpty ? 'No Matching Results' : 'No Restaurants Available',
                                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.black87),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  _restaurantSearchQuery.isNotEmpty
                                      ? 'No restaurants or dishes found for "$_restaurantSearchQuery".'
                                      : 'Available shops and restaurants in $_currentCity will appear here once registered.',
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
                    color: const Color(0xFFEF0028),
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
                      ),
                    ),
                  );
                }

                // While searching: show compact Instagram-style shop row with circular avatar, name & Follow pill button
                if (_restaurantSearchQuery.isNotEmpty) {
                  final shopName = (rest['name'] ?? '').toString();
                  final bool showLogoImg = hasValidLogo &&
                      resolvedLogo.isNotEmpty &&
                      resolvedLogo.startsWith('http') &&
                      !resolvedLogo.contains('photo-1568901346375');
                  return InkWell(
                    onTap: openShopProfile,
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 11.0, horizontal: 2.0),
                      decoration: const BoxDecoration(
                        border: Border(
                          bottom: BorderSide(color: Color(0xFFF1F5F9), width: 0.8),
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 52,
                            height: 52,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: const Color(0xFFF1F5F9),
                              border: Border.all(color: const Color(0xFFE2E8F0), width: 1),
                            ),
                            child: ClipOval(
                              child: showLogoImg
                                  ? Image.network(
                                      resolvedLogo,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, __, ___) => Image.asset(
                                        'assets/icons/avatar_placeholder.png',
                                        fit: BoxFit.cover,
                                      ),
                                    )
                                  : Image.asset(
                                      'assets/icons/avatar_placeholder.png',
                                      fit: BoxFit.cover,
                                    ),
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  shopName,
                                  style: const TextStyle(
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.black,
                                    letterSpacing: -0.2,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                if (category.isNotEmpty) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    category,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w400,
                                      color: Color(0xFF64748B),
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          FeedPostFollowButton(
                            key: ValueKey('rest_search_follow_$shopName'),
                            targetUsername: shopName,
                            userPhoto: resolvedLogo,
                            followBgColor: const Color(0xFF4A5DF9),
                            minWidth: 102,
                            height: 36,
                            borderRadius: 10,
                            fontSize: 14,
                          ),
                        ],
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
                            // Floating Brand Logo Badge
                            Positioned(
                              top: 14,
                              right: 14,
                              child: Container(
                                width: 50,
                                height: 50,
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
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, __, ___) => Image.asset(
                                            'assets/icons/avatar_placeholder.png',
                                            fit: BoxFit.cover,
                                          ),
                                        )
                                      : Image.asset(
                                          'assets/icons/avatar_placeholder.png',
                                          fit: BoxFit.cover,
                                        ),
                                ),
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
                                        color: const Color(0xFFFFE6EA),
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(color: const Color(0xFFFFB3C0)),
                                      ),
                                      child: Text(
                                        category,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: Color(0xFFEF0028),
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
                                          Text(
                                            rest['phone'].toString(),
                                            style: const TextStyle(fontSize: 12, color: Color(0xFF343A40), fontWeight: FontWeight.w500),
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
                                          Text(
                                            rest['website'].toString(),
                                            style: const TextStyle(fontSize: 12, color: Color(0xFF0066CC), fontWeight: FontWeight.w600),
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
