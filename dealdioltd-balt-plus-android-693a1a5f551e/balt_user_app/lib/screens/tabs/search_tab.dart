import 'dart:io';
import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../brand_profile_screen.dart';

class SearchTab extends StatefulWidget {
  final List<Map<String, dynamic>> homeFeedData;
  final List<Map<String, dynamic>> reelsData;
  final List<Map<String, dynamic>> registeredRestaurants;
  final void Function(Map<String, dynamic> item) onNavigateToReel;

  const SearchTab({
    super.key,
    required this.homeFeedData,
    required this.reelsData,
    required this.registeredRestaurants,
    required this.onNavigateToReel,
  });

  @override
  State<SearchTab> createState() => _SearchTabState();
}

class _SearchTabState extends State<SearchTab> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  int _searchCategoryIndex = 0; // 0: All, 1: Reels, 2: Shops

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _searchQuery.trim().toLowerCase();

    // 1. Filter Reels & Feed Posts
    final List<Map<String, dynamic>> allMedia = [];
    allMedia.addAll(widget.homeFeedData);
    allMedia.addAll(widget.reelsData);

    final Map<String, Map<String, dynamic>> uniqueMediaMap = {};
    for (final item in allMedia) {
      final id = (item['id'] ?? item['videoUrl'] ?? item['imageUrl'] ?? '').toString();
      if (id.isNotEmpty) {
        uniqueMediaMap[id] = item;
      }
    }
    final List<Map<String, dynamic>> deduplicatedMedia = uniqueMediaMap.values.toList();

    final List<Map<String, dynamic>> matchingReels = deduplicatedMedia.where((item) {
      if (query.isEmpty) return true;
      final caption = (item['caption'] ?? '').toString().toLowerCase();
      final username = (item['username'] ?? '').toString().toLowerCase();
      final dealTitle = (item['dealTitle'] ?? '').toString().toLowerCase();
      final dealDescription = (item['dealDescription'] ?? '').toString().toLowerCase();
      return caption.contains(query) || username.contains(query) || dealTitle.contains(query) || dealDescription.contains(query);
    }).toList();

    // 2. Filter Shops / Restaurants
    final List<Map<String, dynamic>> matchingShops = widget.registeredRestaurants.where((rest) {
      final name = (rest['username'] ?? rest['name'] ?? '').toString().toLowerCase();
      final category = (rest['category'] ?? '').toString().toLowerCase();
      final phone = (rest['phoneNumber'] ?? '').toString().toLowerCase();
      if (query.isEmpty) return true;
      return name.contains(query) || category.contains(query) || phone.contains(query);
    }).map<Map<String, dynamic>>((rest) {
      final name = (rest['username'] ?? rest['name'] ?? 'Restaurant').toString();
      final phone = (rest['phoneNumber'] ?? '').toString();
      String logo = (rest['userPhoto'] ?? rest['logo'] ?? '').toString();
      if (logo.isEmpty || !logo.startsWith('http') || logo.contains('photo-1568901346375')) {
        for (final post in widget.homeFeedData) {
          final u = (post['username'] ?? '').toString();
          final p = (post['userPhoto'] ?? '').toString();
          if (u.trim().toLowerCase() == name.trim().toLowerCase() &&
              p.isNotEmpty &&
              p.startsWith('http') &&
              !p.contains('photo-1568901346375')) {
            logo = p;
            break;
          }
        }
      }
      return {
        'name': name,
        'logo': logo,
        'category': rest['category'] ?? 'Restaurant / Shop',
        'bio': rest['bio'] ?? 'Fresh deals & unique offers from $name.',
        'phone': phone,
        'website': 'www.${name.toLowerCase().replaceAll(' ', '')}.com',
        'email': rest['email'] ?? '',
      };
    }).toList();

    final showReels = _searchCategoryIndex == 0 || _searchCategoryIndex == 1;
    final showShops = _searchCategoryIndex == 0 || _searchCategoryIndex == 2;

    return SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top Search Bar Header
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Container(
              height: 44,
              decoration: BoxDecoration(
                color: Colors.grey[100],
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.grey[300]!),
              ),
              child: TextField(
                controller: _searchController,
                style: const TextStyle(fontSize: 15, color: Colors.black),
                decoration: InputDecoration(
                  hintText: 'Search restaurants, reels, deals...',
                  hintStyle: TextStyle(color: Colors.grey[400], fontSize: 14),
                  prefixIcon: const Icon(Icons.search, color: Color(0xFFE9610B), size: 22),
                  suffixIcon: _searchQuery.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear, color: Colors.grey, size: 18),
                          onPressed: () {
                            setState(() {
                              _searchController.clear();
                              _searchQuery = '';
                            });
                          },
                        )
                      : null,
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 10),
                ),
                onChanged: (val) {
                  setState(() {
                    _searchQuery = val;
                  });
                },
              ),
            ),
          ),

          // Category Chips (All, Reels, Shops)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 4.0),
            child: Row(
              children: [
                _buildSearchCategoryChip(0, 'All', matchingReels.length + matchingShops.length),
                const SizedBox(width: 8),
                _buildSearchCategoryChip(1, 'Reels', matchingReels.length),
                const SizedBox(width: 8),
                _buildSearchCategoryChip(2, 'Shops', matchingShops.length),
              ],
            ),
          ),
          const SizedBox(height: 8),

          // Main Search Results List / Grid
          Expanded(
            child: (matchingReels.isEmpty && matchingShops.isEmpty)
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.search_off, size: 64, color: Colors.grey[300]),
                        const SizedBox(height: 12),
                        Text(
                          query.isEmpty ? 'Type to search anything' : 'No results found for "$query"',
                          style: TextStyle(color: Colors.grey[600], fontSize: 15, fontWeight: FontWeight.w500),
                        ),
                      ],
                    ),
                  )
                : SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // --- Matching Shops Section ---
                        if (showShops && matchingShops.isNotEmpty) ...[
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Shops & Restaurants (${matchingShops.length})',
                                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.black87),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          ListView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: matchingShops.length,
                            itemBuilder: (context, index) {
                              final shop = matchingShops[index];
                              return Card(
                                margin: const EdgeInsets.only(bottom: 8),
                                elevation: 0,
                                color: Colors.grey[50],
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  side: BorderSide(color: Colors.grey[200]!),
                                ),
                                child: ListTile(
                                  leading: Container(
                                    width: 44,
                                    height: 44,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: const Color(0xFFF1F5F9),
                                      border: Border.all(color: const Color(0xFFE2E8F0)),
                                    ),
                                    clipBehavior: Clip.antiAlias,
                                    child: (shop['logo'].toString().isNotEmpty &&
                                            shop['logo'].toString().startsWith('http') &&
                                            !shop['logo'].toString().contains('photo-1568901346375'))
                                        ? CachedNetworkImage(
                                            imageUrl: shop['logo'].toString(),
                                            fit: BoxFit.cover,
                                            placeholder: (_, __) => Image.asset(
                                              'assets/icons/avatar_placeholder.png',
                                              fit: BoxFit.cover,
                                            ),
                                            errorWidget: (_, __, ___) => Image.asset(
                                              'assets/icons/avatar_placeholder.png',
                                              fit: BoxFit.cover,
                                            ),
                                          )
                                        : (shop['logo'].toString().isNotEmpty && File(shop['logo'].toString()).existsSync())
                                            ? Image.file(
                                                File(shop['logo'].toString()),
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
                                  title: Text(
                                    shop['name'] ?? 'Shop',
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Colors.black87),
                                  ),
                                  subtitle: Text(
                                    shop['category'] ?? 'Restaurant',
                                    style: TextStyle(color: Colors.grey[600], fontSize: 12),
                                  ),
                                  trailing: const Icon(Icons.arrow_forward_ios, size: 14, color: Colors.grey),
                                  onTap: () {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => BrandProfileScreen(
                                          brandName: shop['name'] ?? '',
                                          brandLogo: shop['logo'] ?? '',
                                          bio: shop['bio'] ?? '',
                                          category: shop['category'] ?? '',
                                          phone: shop['phone'] ?? '',
                                          website: shop['website'] ?? '',
                                          email: shop['email'] ?? '',
                                          coverImage: shop['cover_image'] ?? '',
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              );
                            },
                          ),
                          const SizedBox(height: 16),
                        ],

                        // --- Matching Reels / Videos Section ---
                        if (showReels && matchingReels.isNotEmpty) ...[
                          Text(
                            'Reels & Videos (${matchingReels.length})',
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.black87),
                          ),
                          const SizedBox(height: 8),
                          GridView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: matchingReels.length,
                            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 3,
                              crossAxisSpacing: 6,
                              mainAxisSpacing: 6,
                              childAspectRatio: 0.65,
                            ),
                            itemBuilder: (context, index) {
                              final item = matchingReels[index];
                              final imageUrl = item['thumbnailUrl'] ?? item['imageUrl'] ?? item['coverUrl'] ?? '';
                              final caption = item['caption'] ?? '';
                              final username = item['username'] ?? 'user';

                              return GestureDetector(
                                onTap: () {
                                  widget.onNavigateToReel(item);
                                },
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(10),
                                  child: Stack(
                                    children: [
                                      Positioned.fill(
                                        child: imageUrl.toString().isNotEmpty && imageUrl.toString().startsWith('http')
                                            ? Image.network(imageUrl, fit: BoxFit.cover)
                                            : Container(color: Colors.grey[800], child: const Icon(Icons.play_circle_outline, color: Colors.white54, size: 36)),
                                      ),
                                      Positioned.fill(
                                        child: Container(
                                          decoration: const BoxDecoration(
                                            gradient: LinearGradient(
                                              begin: Alignment.topCenter,
                                              end: Alignment.bottomCenter,
                                              colors: [Colors.transparent, Colors.black87],
                                              stops: [0.6, 1.0],
                                            ),
                                          ),
                                        ),
                                      ),
                                      Positioned(
                                        bottom: 6,
                                        left: 6,
                                        right: 6,
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              '@$username',
                                              style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                            if (caption.isNotEmpty)
                                              Text(
                                                caption,
                                                style: const TextStyle(color: Colors.white70, fontSize: 9),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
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
                          const SizedBox(height: 20),
                        ],
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchCategoryChip(int index, String label, int count) {
    final isSelected = _searchCategoryIndex == index;
    return GestureDetector(
      onTap: () {
        setState(() {
          _searchCategoryIndex = index;
        });
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFFE9610B) : Colors.grey[200],
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          '$label ($count)',
          style: TextStyle(
            color: isSelected ? Colors.white : Colors.black87,
            fontWeight: FontWeight.bold,
            fontSize: 13,
          ),
        ),
      ),
    );
  }
}
