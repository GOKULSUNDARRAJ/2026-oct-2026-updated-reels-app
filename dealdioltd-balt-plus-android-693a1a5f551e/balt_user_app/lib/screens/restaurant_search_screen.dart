import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../brand_profile_screen.dart';
import '../widgets/home_feed_widgets.dart';

/// Dedicated full-page Restaurant & Shop search screen launched when tapping
/// the search bar on the Restaurants tab.
class RestaurantSearchScreen extends StatefulWidget {
  final List<Map<String, dynamic>> restaurants;
  final String currentCity;

  const RestaurantSearchScreen({
    super.key,
    required this.restaurants,
    required this.currentCity,
  });

  @override
  State<RestaurantSearchScreen> createState() => _RestaurantSearchScreenState();
}

class _RestaurantSearchScreenState extends State<RestaurantSearchScreen> {
  static const String _recentKey = 'recent_restaurant_searches_v1';

  final TextEditingController _searchController = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  String _query = '';
  List<String> _recentSearches = [];

  @override
  void initState() {
    super.initState();
    _loadRecentSearches();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _loadRecentSearches() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getStringList(_recentKey) ?? [];
      if (mounted) {
        setState(() => _recentSearches = saved);
      }
    } catch (_) {}
  }

  Future<void> _saveRecentSearch(String term) async {
    final clean = term.trim();
    if (clean.isEmpty) return;
    final updated = [
      clean,
      ..._recentSearches.where((e) => e.toLowerCase() != clean.toLowerCase()),
    ].take(8).toList();
    setState(() => _recentSearches = updated);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_recentKey, updated);
    } catch (_) {}
  }

  Future<void> _clearRecentSearches() async {
    setState(() => _recentSearches = []);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_recentKey);
    } catch (_) {}
  }

  List<Map<String, dynamic>> get _filteredRestaurants {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return widget.restaurants;
    return widget.restaurants.where((rest) {
      final name = (rest['name'] ?? '').toString().toLowerCase();
      final cat = (rest['category'] ?? '').toString().toLowerCase();
      final deal = (rest['deal'] ?? '').toString().toLowerCase();
      final bio = (rest['bio'] ?? '').toString().toLowerCase();
      final addr = (rest['address'] ?? '').toString().toLowerCase();
      final phone = (rest['phone'] ?? '').toString().toLowerCase();
      return name.contains(q) ||
          cat.contains(q) ||
          deal.contains(q) ||
          bio.contains(q) ||
          addr.contains(q) ||
          phone.contains(q);
    }).toList();
  }

  void _openShopProfile(Map<String, dynamic> rest) {
    final shopName = (rest['name'] ?? '').toString();
    _saveRecentSearch(_query.trim().isNotEmpty ? _query.trim() : shopName);
    FocusScope.of(context).unfocus();

    final dynamic rawTargetId = rest['targetUserId'] ?? rest['id'];
    final int? targetUserId = rawTargetId is int
        ? rawTargetId
        : int.tryParse(rawTargetId?.toString() ?? '');
    final String? shopId = (rest['shopId']?.toString().trim().isNotEmpty == true)
        ? rest['shopId'].toString().trim()
        : null;
    final bool isRewardEnabled = rest['isRewardEnabled'] != false &&
        rest['isRewardEnabled'] != 0 &&
        rest['isRewardEnabled']?.toString().toLowerCase() != 'false';

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => BrandProfileScreen(
          brandName: shopName,
          brandLogo: (rest['resolvedLogo'] ?? rest['logo'] ?? '').toString(),
          bio: (rest['bio'] ?? '').toString(),
          category: (rest['category'] ?? '').toString(),
          phone: (rest['phone'] ?? '').toString(),
          website: (rest['website'] ?? '').toString(),
          email: (rest['email'] ?? '').toString(),
          coverImage: (rest['resolvedCover'] ?? rest['cover'] ?? '').toString(),
          targetUserId: targetUserId,
          shopId: shopId,
          isRewardEnabled: isRewardEnabled,
          openingHours: (rest['openingHours'] ?? '').toString(),
          status: (rest['status'] ?? 'active').toString(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final results = _filteredRestaurants;
    final isSearching = _query.trim().isNotEmpty;

    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top Search Header with Back Arrow + Auto-focused Input
            Padding(
              padding: const EdgeInsets.fromLTRB(8.0, 10.0, 16.0, 8.0),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.arrow_back_rounded, color: Colors.black, size: 24),
                    tooltip: 'Back',
                  ),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 2.0),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(14.0),
                        border: Border.all(color: const Color(0xFFE2E8F0), width: 1.2),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.search_rounded, color: Color(0xFF64748B), size: 20),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: _searchController,
                              focusNode: _focusNode,
                              autofocus: true,
                              textInputAction: TextInputAction.search,
                              onChanged: (val) => setState(() => _query = val),
                              onSubmitted: (val) => _saveRecentSearch(val),
                              style: const TextStyle(
                                color: Colors.black87,
                                fontSize: 14.5,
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
                                contentPadding: EdgeInsets.symmetric(vertical: 10),
                                border: InputBorder.none,
                              ),
                            ),
                          ),
                          if (_query.isNotEmpty)
                            GestureDetector(
                              onTap: () {
                                _searchController.clear();
                                setState(() => _query = '');
                                _focusNode.requestFocus();
                              },
                              child: const Padding(
                                padding: EdgeInsets.all(4.0),
                                child: Icon(Icons.close_rounded, color: Color(0xFF64748B), size: 18),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const Divider(height: 1, color: Color(0xFFF1F5F9)),

            // Recent Searches section (when search bar is empty)
            if (!isSearching && _recentSearches.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Recent Searches',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF64748B),
                      ),
                    ),
                    GestureDetector(
                      onTap: _clearRecentSearches,
                      child: const Text(
                        'Clear',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFFEF0028),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _recentSearches.map((term) {
                    return GestureDetector(
                      onTap: () {
                        _searchController.text = term;
                        _searchController.selection = TextSelection.fromPosition(
                          TextPosition(offset: term.length),
                        );
                        setState(() => _query = term);
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.history_rounded, size: 14, color: Color(0xFF64748B)),
                            const SizedBox(width: 6),
                            Text(
                              term,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF1E293B),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 8),
            ],

            // Section header
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
              child: Text(
                isSearching
                    ? 'Shops (${results.length})'
                    : 'All Shops (${results.length})',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF64748B),
                ),
              ),
            ),

            // Results list
            Expanded(
              child: results.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32.0),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.search_off_rounded, size: 60, color: Colors.grey.shade400),
                            const SizedBox(height: 14),
                            const Text(
                              'No Matching Results',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                                color: Colors.black87,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              isSearching
                                  ? 'No restaurants or shops found for "${_query.trim()}".'
                                  : 'Available shops in ${widget.currentCity} will appear here.',
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 13.5, color: Colors.black54),
                            ),
                          ],
                        ),
                      ),
                    )
                  : ListView.builder(
                      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 4.0),
                      physics: const BouncingScrollPhysics(),
                      itemCount: results.length,
                      itemBuilder: (context, index) {
                        final rest = results[index];
                        final shopName = (rest['name'] ?? '').toString();
                        final category = (rest['category'] ?? '').toString();
                        final address = (rest['address'] ?? '').toString();
                        final resolvedLogo = (rest['resolvedLogo'] ?? rest['logo'] ?? '').toString();
                        final bool showLogoImg = resolvedLogo.isNotEmpty &&
                            resolvedLogo.startsWith('http') &&
                            !resolvedLogo.contains('photo-1568901346375');

                        final String subtitle = (address.isNotEmpty && address != 'Location not specified')
                            ? '$category • $address'
                            : category;

                        return InkWell(
                          onTap: () => _openShopProfile(rest),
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
                                Stack(
                                  clipBehavior: Clip.none,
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
                                            ? CachedNetworkImage(
                                                imageUrl: resolvedLogo,
                                                width: 52,
                                                height: 52,
                                                fit: BoxFit.cover,
                                                errorWidget: (_, __, ___) => Image.asset(
                                                  'assets/icons/avatar_placeholder.png',
                                                  width: 52,
                                                  height: 52,
                                                  fit: BoxFit.cover,
                                                ),
                                              )
                                            : Image.asset(
                                                'assets/icons/avatar_placeholder.png',
                                                width: 52,
                                                height: 52,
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
                                            border: Border.all(color: const Color(0xFFFFB3C0), width: 1.2),
                                            boxShadow: [
                                              BoxShadow(
                                                color: Colors.black.withOpacity(0.14),
                                                blurRadius: 4,
                                                offset: const Offset(0, 1),
                                              ),
                                            ],
                                          ),
                                          alignment: Alignment.center,
                                          child: const Icon(
                                            Icons.local_offer_rounded,
                                            color: Color(0xFFEF0028),
                                            size: 12.5,
                                          ),
                                        ),
                                      ),
                                  ],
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
                                      if (subtitle.isNotEmpty) ...[
                                        const SizedBox(height: 2),
                                        Text(
                                          subtitle,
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
                                  key: ValueKey('rest_page_search_follow_$shopName'),
                                  targetUsername: shopName,
                                  targetUserId: rest['targetUserId'] is int
                                      ? rest['targetUserId'] as int
                                      : int.tryParse((rest['targetUserId'] ?? rest['id'] ?? '').toString()),
                                  shopId: (rest['shopId'] ?? '').toString().trim().isNotEmpty
                                      ? (rest['shopId'] ?? '').toString().trim()
                                      : null,
                                  userPhoto: resolvedLogo,
                                  followBgColor: const Color(0xFF4A5DF9),
                                  minWidth: 96,
                                  height: 36,
                                  borderRadius: 10,
                                  fontSize: 13.5,
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
