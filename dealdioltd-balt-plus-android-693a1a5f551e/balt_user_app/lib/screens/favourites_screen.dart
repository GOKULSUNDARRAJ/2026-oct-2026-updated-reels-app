import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'profile_reels_player_screen.dart';
import '../widgets/home_feed_shimmer.dart';
import '../widgets/home_feed_utils.dart';
import '../widgets/home_feed_widgets.dart';
import '../theme/app_theme.dart';
import '../theme/responsive_layout.dart';
class FavouritesManager {
  static Future<void> toggleFavourite(Map<String, dynamic> item, bool isLiked) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final itemId = (item['id'] ?? item['serverId'] ?? item['feedItemId'])?.toString().trim();
      if (itemId != null && itemId.isNotEmpty) {
        await prefs.setBool('liked_reel_$itemId', isLiked);
      }

      final favJson = prefs.getString('favourite_items_json');
      List<Map<String, dynamic>> currentFavs = [];
      if (favJson != null && favJson.isNotEmpty) {
        try {
          final List<dynamic> decoded = jsonDecode(favJson);
          currentFavs = decoded.map((e) => Map<String, dynamic>.from(e as Map)).toList();
        } catch (_) {}
      }

      final existingIndex = currentFavs.indexWhere((r) =>
          (itemId != null && itemId.isNotEmpty && (r['id']?.toString() == itemId || r['serverId']?.toString() == itemId || r['feedItemId']?.toString() == itemId)) ||
          isSameFeedPost(r, item));

      if (isLiked) {
        final cleanItem = cleanFeedItemForJson(item);
        cleanItem['isLiked'] = true;
        if (existingIndex < 0) {
          currentFavs.insert(0, cleanItem);
        } else {
          currentFavs[existingIndex] = cleanItem;
        }
      } else {
        if (existingIndex >= 0) {
          currentFavs.removeAt(existingIndex);
        }
      }

      await prefs.setString('favourite_items_json', jsonEncode(currentFavs));
    } catch (e) {
      debugPrint('FavouritesManager error: $e');
    }
  }

  static Future<List<Map<String, dynamic>>> getFavourites({
    List<Map<String, dynamic>>? inMemoryFeed,
    List<Map<String, dynamic>>? inMemoryReels,
  }) async {
    final List<Map<String, dynamic>> result = [];
    try {
      final prefs = await SharedPreferences.getInstance();

      // 1. Read existing saved favourite items
      final favJson = prefs.getString('favourite_items_json');
      if (favJson != null && favJson.isNotEmpty) {
        try {
          final List<dynamic> decoded = jsonDecode(favJson);
          for (final item in decoded) {
            if (item is Map) {
              result.add(Map<String, dynamic>.from(item));
            }
          }
        } catch (_) {}
      }

      // 2. Aggregate candidates from in-memory feed & reels and caches
      final List<Map<String, dynamic>> candidates = [];
      if (inMemoryFeed != null) candidates.addAll(inMemoryFeed);
      if (inMemoryReels != null) candidates.addAll(inMemoryReels);

      void addDecoded(String key) {
        final s = prefs.getString(key);
        if (s != null && s.isNotEmpty) {
          try {
            final List<dynamic> dec = jsonDecode(s);
            for (final d in dec) {
              if (d is Map) candidates.add(Map<String, dynamic>.from(d));
            }
          } catch (_) {}
        }
      }

      addDecoded('cached_home_feed_json');
      addDecoded('cached_reels_json');
      addDecoded('saved_reels_json');

      for (final candidate in candidates) {
        final id = (candidate['id'] ?? candidate['serverId'] ?? candidate['feedItemId'])?.toString().trim();
        final bool isLocallyLiked = id != null && id.isNotEmpty && (prefs.getBool('liked_reel_$id') == true);
        final bool isExplicitLiked = candidate['isLiked'] == true;

        if (isLocallyLiked || isExplicitLiked) {
          final exists = result.any((r) =>
              (id != null && id.isNotEmpty && (r['id']?.toString() == id || r['serverId']?.toString() == id || r['feedItemId']?.toString() == id)) ||
              isSameFeedPost(r, candidate));
          if (!exists) {
            final clean = cleanFeedItemForJson(candidate);
            clean['isLiked'] = true;
            result.add(clean);
          }
        }
      }

      // 3. Remove any that have been explicitly unliked
      result.removeWhere((item) {
        final id = (item['id'] ?? item['serverId'] ?? item['feedItemId'])?.toString().trim();
        if (id != null && id.isNotEmpty) {
          final isLikedVal = prefs.getBool('liked_reel_$id');
          if (isLikedVal == false) return true;
        }
        return false;
      });

      // 4. Save consolidated back to prefs
      await prefs.setString('favourite_items_json', jsonEncode(result));
    } catch (e) {
      debugPrint('FavouritesManager getFavourites error: $e');
    }
    return result;
  }
}

class FavouritesScreen extends StatefulWidget {
  final List<Map<String, dynamic>>? homeFeedData;
  final List<Map<String, dynamic>>? reelsData;

  const FavouritesScreen({
    super.key,
    this.homeFeedData,
    this.reelsData,
  });

  @override
  State<FavouritesScreen> createState() => _FavouritesScreenState();
}

class _FavouritesScreenState extends State<FavouritesScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  List<Map<String, dynamic>> _allFavourites = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _loadFavourites();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadFavourites() async {
    setState(() => _isLoading = true);
    final favs = await FavouritesManager.getFavourites(
      inMemoryFeed: widget.homeFeedData,
      inMemoryReels: widget.reelsData,
    );
    if (mounted) {
      setState(() {
        _allFavourites = favs;
        _isLoading = false;
      });
    }
  }

  List<Map<String, dynamic>> get _reels =>
      _allFavourites.where((item) => !checkIsImageMedia(item)).toList();

  List<Map<String, dynamic>> get _posts =>
      _allFavourites.where((item) => checkIsImageMedia(item)).toList();

  @override
  Widget build(BuildContext context) {
    final HnfAppColors hnf = HnfAppColors.of(context);
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: hnf.surface,
      appBar: AppBar(
        backgroundColor: hnf.surface,
        surfaceTintColor: Colors.transparent,
        systemOverlayStyle:
            isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
        elevation: 0,
        title: Text(
          'Favourites',
          style: TextStyle(
            fontFamily: kAppFontFamily,
            color: hnf.ink,
            fontWeight: FontWeight.w700,
            fontSize: 20,
          ),
        ),
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: hnf.ink),
          onPressed: () => Navigator.pop(context),
        ),
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: hnf.primary,
          indicatorWeight: 2.5,
          dividerColor: hnf.border,
          labelColor: hnf.ink,
          unselectedLabelColor: hnf.inkMuted,
          labelStyle: const TextStyle(
            fontFamily: kAppFontFamily,
            fontWeight: FontWeight.w700,
            fontSize: 14,
          ),
          tabs: [
            Tab(text: 'All (${_allFavourites.length})'),
            Tab(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.movie_creation_outlined, size: 16),
                  const SizedBox(width: 6),
                  Flexible(child: Text('Reels (${_reels.length})', overflow: TextOverflow.ellipsis)),
                ],
              ),
            ),
            Tab(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.grid_on_rounded, size: 16),
                  const SizedBox(width: 6),
                  Flexible(child: Text('Posts (${_posts.length})', overflow: TextOverflow.ellipsis)),
                ],
              ),
            ),
          ],
        ),
      ),
      body: _isLoading
          ? SavedReelsGridShimmer(isLight: !isDark)
          : TabBarView(
              controller: _tabController,
              children: [
                _buildGrid(_allFavourites, 'No favourites yet', 'Reels and posts you like will appear here.'),
                _buildGrid(_reels, 'No liked reels', 'Reels you like will appear here.'),
                _buildGrid(_posts, 'No liked posts', 'Photo posts you like will appear here.'),
              ],
            ),
    );
  }

  Widget _buildGrid(List<Map<String, dynamic>> items, String emptyTitle, String emptySubtitle) {
    final HnfAppColors hnf = HnfAppColors.of(context);
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    if (items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: hnf.surfaceMuted,
                ),
                child: Icon(Icons.favorite_border, color: hnf.inkMuted, size: 56),
              ),
              const SizedBox(height: 18),
              Text(
                emptyTitle,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: kAppFontFamily,
                  color: hnf.ink,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                emptySubtitle,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: kAppFontFamily,
                  color: hnf.inkMuted,
                  fontSize: 13,
                  fontWeight: FontWeight.w400,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadFavourites,
      color: hnf.primary,
      backgroundColor: hnf.surfaceCard,
      child: GridView.builder(
        padding: const EdgeInsets.all(4.0),
        physics: ResponsiveLayout.scrollPhysics(context, alwaysScrollable: true),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: ResponsiveLayout.gridColumns(
            context,
            phone: 3,
            tablet: 4,
            largeTablet: 6,
          ),
          crossAxisSpacing: 3.0,
          mainAxisSpacing: 3.0,
          childAspectRatio: 1.0,
        ),
        itemCount: items.length,
        itemBuilder: (context, index) {
          final item = items[index];
          final rawImageUrl = resolveImagePath(item);
          final rawVideoUrl = (item['videoUrl'] ?? item['dealVideo'] ?? item['mediaUrl'] ?? item['localVideoPath'] ?? '').toString().trim();
          final cleanImg = rawImageUrl.startsWith('file://') ? rawImageUrl.replaceFirst('file://', '') : rawImageUrl;
          final bool isHttpImg = cleanImg.startsWith('http') && (!isGenericMediaUrl(cleanImg) || rawVideoUrl.isEmpty);
          final bool isLocalImg = cleanImg.isNotEmpty && !cleanImg.startsWith('http') && File(cleanImg).existsSync();
          final bool isImage = checkIsImageMedia(item);

          Widget thumbnailWidget;
          if (isHttpImg) {
            thumbnailWidget = CachedNetworkImage(
              imageUrl: cleanImg,
              fit: BoxFit.cover,
              fadeInDuration: const Duration(milliseconds: 180),
              placeholder: (_, __) => DarkShimmerBox(isLight: !isDark),
              errorWidget: (_, __, ___) {
                if (rawVideoUrl.isNotEmpty) {
                  return VideoThumbnailTile(
                    videoUrl: rawVideoUrl,
                    fallbackImageUrl: null,
                    isLight: !isDark,
                  );
                }
                return ProfileThumbnailPlaceholder(isLight: !isDark);
              },
            );
          } else if (isLocalImg) {
            thumbnailWidget = Image.file(
              File(cleanImg),
              fit: BoxFit.cover,
              frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
                if (wasSynchronouslyLoaded || frame != null) return child;
                return DarkShimmerBox(isLight: !isDark);
              },
              errorBuilder: (_, __, ___) => ProfileThumbnailPlaceholder(isLight: !isDark),
            );
          } else if (rawVideoUrl.isNotEmpty) {
            thumbnailWidget = VideoThumbnailTile(
              videoUrl: rawVideoUrl,
              fallbackImageUrl: cleanImg.startsWith('http') && !isGenericMediaUrl(cleanImg) ? cleanImg : null,
              isLight: !isDark,
            );
          } else {
            thumbnailWidget = ProfileThumbnailPlaceholder(isLight: !isDark);
          }

          final String rawLikes = item['likes']?.toString() ?? '1';

          return GestureDetector(
            onTap: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => ProfileReelsPlayerScreen(
                    reels: items,
                    initialIndex: index,
                  ),
                ),
              );
              if (mounted) {
                _loadFavourites();
              }
            },
            child: Stack(
              fit: StackFit.expand,
              children: [
                thumbnailWidget,
                // Top-right media type badge
                Positioned(
                  top: 6,
                  right: 6,
                  child: Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: Colors.black45,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Icon(
                      isImage ? Icons.image_outlined : Icons.play_arrow_rounded,
                      color: Colors.white,
                      size: 16,
                    ),
                  ),
                ),
                // Bottom-left like count badge
                Positioned(
                  bottom: 6,
                  left: 6,
                  child: Row(
                    children: [
                      const Icon(Icons.favorite, color: Colors.redAccent, size: 14),
                      const SizedBox(width: 3),
                      Text(
                        rawLikes,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          shadows: [Shadow(color: Colors.black87, blurRadius: 4)],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
