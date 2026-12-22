import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../../api_config.dart';
import '../../brand_profile_screen.dart';
import '../../theme/app_theme.dart';
import '../../theme/responsive_layout.dart';
import '../../widgets/home_feed_utils.dart';
import '../../widgets/home_feed_widgets.dart';

class SearchTab extends StatefulWidget {
  final List<Map<String, dynamic>> homeFeedData;
  final List<Map<String, dynamic>> reelsData;
  final List<Map<String, dynamic>> registeredRestaurants;
  final void Function(Map<String, dynamic> item) onNavigateToReel;
  final VoidCallback? onBack;

  const SearchTab({
    super.key,
    required this.homeFeedData,
    required this.reelsData,
    required this.registeredRestaurants,
    required this.onNavigateToReel,
    this.onBack,
  });

  @override
  State<SearchTab> createState() => _SearchTabState();
}

class _SearchTabState extends State<SearchTab> with AutomaticKeepAliveClientMixin {
  static const int _pageSize = 9;

  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  String _searchQuery = '';
  Timer? _searchDebounce;

  final List<Map<String, dynamic>> _exploreItems = [];
  final Set<String> _loadedItemIds = {};
  int _offset = 0;
  int _totalCount = 0;
  bool _hasMore = true;
  bool _isLoadingInitial = false;
  bool _isLoadingMore = false;
  bool _hasCompletedNetworkFetch = false;
  bool _loadMoreFailed = false;
  int _requestSequence = 0;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_handleScroll);
    _fetchExplorePage(reset: true);
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _scrollController.removeListener(_handleScroll);
    _scrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _handleScroll() {
    if (!_scrollController.hasClients) return;
    if (_isLoadingInitial || _isLoadingMore || !_hasMore) return;
    final pos = _scrollController.position;
    if (pos.maxScrollExtent <= 0) return;
    if (pos.pixels >= pos.maxScrollExtent - 360) {
      _fetchExplorePage(reset: false);
    }
  }

  Future<void> _fetchExplorePage({required bool reset}) async {
    if (!reset && (_isLoadingMore || _isLoadingInitial || !_hasMore)) {
      return;
    }

    final int reqId = reset ? ++_requestSequence : _requestSequence;
    final int targetOffset = reset ? 0 : _offset;
    final String activeQuery = _searchQuery.trim();

    if (mounted) {
      setState(() {
        if (reset) {
          _isLoadingInitial = true;
          _isLoadingMore = false;
          _loadMoreFailed = false;
        } else {
          _isLoadingMore = true;
          _loadMoreFailed = false;
        }
      });
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      final token = await FeedPostFollowButton.ensureReelsBackendJwt(prefs);
      final viewerId = FeedPostFollowButton.extractJwtUserId(token)?.toString() ??
          prefs.getInt('myUserId')?.toString() ??
          prefs.getString('userId') ??
          '';
      final viewerUsername =
          (prefs.getString('userName') ?? prefs.getString('username') ?? '').trim();

      final queryParams = <String, String>{
        'limit': '$_pageSize',
        'offset': '$targetOffset',
        'smartFeed': 'false',
        'envelope': 'true',
        if (activeQuery.isNotEmpty) 'search': activeQuery,
        if (viewerId.isNotEmpty) 'viewerId': viewerId,
        if (viewerUsername.isNotEmpty) 'viewerUsername': viewerUsername,
      };

      final uri = Uri.parse('${ApiConfig.baseUrl}/user/reels').replace(
        queryParameters: queryParams,
      );
      final headers = <String, String>{
        if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
      };

      final res = await http
          .get(uri, headers: headers)
          .timeout(const Duration(seconds: 12));

      if (!mounted || reqId != _requestSequence) return;

      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        List<dynamic> rawItems = [];
        bool nextHasMore = false;
        int totalFromServer = _totalCount;

        if (decoded is Map) {
          rawItems = (decoded['items'] ?? decoded['reels'] ?? []) as List<dynamic>;
          if (decoded['total'] is num) {
            totalFromServer = (decoded['total'] as num).toInt();
          }
          if (decoded['hasMore'] is bool) {
            nextHasMore = decoded['hasMore'] as bool;
          } else {
            nextHasMore = rawItems.length >= _pageSize;
          }
        } else if (decoded is List) {
          rawItems = decoded;
          nextHasMore = rawItems.length >= _pageSize;
        }

        final hdrHasMore = res.headers['x-has-more'];
        if (hdrHasMore != null && decoded is List) {
          nextHasMore = hdrHasMore.toLowerCase() == 'true';
        }

        final rawDeleted = prefs.getStringList('deleted_reel_ids') ?? [];
        final deletedIds = rawDeleted
            .where((k) =>
                !k.startsWith('http') &&
                !k.startsWith('/') &&
                !k.startsWith('file:') &&
                !k.contains('\\') &&
                !k.contains('/'))
            .toSet();

        final normalized = <Map<String, dynamic>>[];
        for (final entry in rawItems) {
          if (entry is! Map) continue;
          final map = _normalizeBackendItem(Map<String, dynamic>.from(entry));
          final idStr = _itemKey(map);
          if (idStr.isEmpty || deletedIds.contains(idStr)) continue;
          SwipeTrackerService.syncServerItemSwipe(map);
          FeedPostLikeButton.syncFromServer(map, prefs: prefs, notify: false);
          normalized.add(map);
        }

        setState(() {
          if (reset) {
            _exploreItems.clear();
            _loadedItemIds.clear();
            _offset = 0;
          }
          for (final item in normalized) {
            final key = _itemKey(item);
            if (_loadedItemIds.add(key)) {
              _exploreItems.add(item);
            }
          }
          _offset = targetOffset + rawItems.length;
          _totalCount = totalFromServer > 0 ? totalFromServer : _exploreItems.length;
          _hasMore = nextHasMore && rawItems.isNotEmpty;
          _hasCompletedNetworkFetch = true;
          _isLoadingInitial = false;
          _isLoadingMore = false;
          _loadMoreFailed = false;
        });
      } else {
        setState(() {
          _isLoadingInitial = false;
          _isLoadingMore = false;
          _loadMoreFailed = !reset;
        });
      }
    } catch (e) {
      debugPrint('[SearchTab] paginated fetch error (offset=$targetOffset): $e');
      if (!mounted || reqId != _requestSequence) return;
      setState(() {
        _isLoadingInitial = false;
        _isLoadingMore = false;
        _loadMoreFailed = !reset;
      });
    }
  }

  String _itemKey(Map<String, dynamic> item) {
    final id = (item['id'] ?? '').toString().trim();
    if (id.isNotEmpty) return id;
    return (item['videoUrl'] ?? item['imageUrl'] ?? '').toString().trim();
  }

  Map<String, dynamic> _normalizeBackendItem(Map<String, dynamic> item) {
    final itemId = item['id']?.toString().trim();
    final rawVideo =
        (item['videoUrl'] ?? item['dealVideo'] ?? item['mediaUrl'] ?? item['url'] ?? '')
            .toString()
            .trim();
    final rawImage =
        (item['imageUrl'] ?? item['productImage'] ?? item['dealImage'] ?? item['thumbnailUrl'] ?? '')
            .toString()
            .trim();
    final rawType = (item['type'] ?? item['productType'] ?? 'REEL').toString().toUpperCase().trim();
    final bool isPost = rawType == 'POST' || rawType == 'POSE' || rawType == 'PHOTO' || rawType == 'IMAGE';

    final audioUrl = item['audioUrl'] ?? item['audioPath'] ?? item['audio'] ?? item['musicUrl'];
    final audioPath = item['audioPath'] ?? item['audioUrl'] ?? item['audio'] ?? item['musicUrl'];
    final audioClips = item['audioClips'];
    final musicName = item['musicName'] ?? item['audioTitle'];
    final bool hasAudio = (audioUrl != null && audioUrl.toString().trim().isNotEmpty) ||
        (audioPath != null && audioPath.toString().trim().isNotEmpty) ||
        (audioClips != null && audioClips.isNotEmpty);

    final username =
        (item['userName'] ?? item['username'] ?? item['productAgentName'] ?? 'balt.user').toString();
    final String? effectiveMusicName = isPost
        ? (hasAudio ? (musicName?.toString() ?? 'Original Audio') : null)
        : (musicName?.toString() ?? (hasAudio ? 'Original Audio' : 'Original Sound - $username'));

    return {
      ...item,
      'id': itemId,
      'type': isPost ? 'POST' : 'REEL',
      'videoUrl': isPost
          ? null
          : optimizeMediaUrlForCdn(
              rawVideo.isNotEmpty ? rawVideo : 'https://vjs.zencdn.net/v/oceans.mp4',
              isVideo: true,
            ),
      'imageUrl': optimizeMediaUrlForCdn(
        rawImage.isNotEmpty
            ? rawImage
            : 'https://res.cloudinary.com/ddpoints/f_auto,q_auto,w_200/product/8e84d22af5a169fc.png',
        isVideo: false,
      ),
      'thumbnailUrl': optimizeMediaUrlForCdn(
        (item['thumbnailUrl'] ?? rawImage).toString(),
        isVideo: false,
      ),
      'username': username,
      'userName': username,
      'email': item['email'] ?? item['userEmail'] ?? '',
      'userEmail': item['userEmail'] ?? item['email'] ?? '',
      'productAgentName': item['productAgentName'] ?? username,
      'uid': item['uid'] ?? item['userId'] ?? item['user_id'] ?? '',
      'userId': item['userId'] ?? item['user_id'] ?? item['uid'] ?? '',
      'caption': item['caption'] ?? item['productName'] ?? '',
      'musicName': effectiveMusicName,
      'audioUrl': audioUrl,
      'audioPath': audioPath,
      'audioClips': audioClips,
      'isMuted': item['isMuted'] == true,
      'likes': (item['likesCount'] ?? item['likes'] ?? '0').toString(),
      'likesCount': FeedPostLikeButton.parseLikeCount(item['likesCount'] ?? item['likes']),
      'comments': item['commentsCount'] ?? item['comments'] ?? '0',
      'shares': item['sharesCount'] ?? item['shares'] ?? '0',
      'views': item['viewsCount'] ?? item['views'] ?? '0',
      'swipes': item['swipesCount'] ?? item['swipes_count'] ?? item['swipes'] ?? '0',
      'swipeCount':
          int.tryParse((item['swipesCount'] ?? item['swipes_count'] ?? item['swipes'] ?? '0').toString()) ??
              0,
      'isLiked': item['isLiked'] == true || item['productFavourite'] == 1,
      'hasViewerLikeState': item['hasViewerLikeState'] == true,
      'userPhoto': item['userPhoto'] ?? item['productAgentImage'],
      'comments_disabled': item['comments_disabled'] == true ||
          item['comments_disabled'] == 1 ||
          item['comments_disabled'] == '1' ||
          item['comments_disabled'] == 'true',
      'likes_disabled': item['likes_disabled'] == true ||
          item['likes_disabled'] == 1 ||
          item['likes_disabled'] == '1' ||
          item['likes_disabled'] == 'true',
      'shares_disabled': item['shares_disabled'] == true ||
          item['shares_disabled'] == 1 ||
          item['shares_disabled'] == '1' ||
          item['shares_disabled'] == 'true',
      'createdAt': item['created_at'] ?? item['createdAt'] ?? item['timestamp'] ?? item['time'],
      'created_at': item['created_at'] ?? item['createdAt'] ?? item['timestamp'] ?? item['time'],
    };
  }

  List<Map<String, dynamic>> _fallbackLocalMedia(String query) {
    final Map<String, Map<String, dynamic>> uniqueMap = {};
    for (final item in [...widget.homeFeedData, ...widget.reelsData]) {
      final key = _itemKey(item);
      if (key.isNotEmpty) {
        uniqueMap[key] = item;
      }
    }
    final list = uniqueMap.values.where((item) {
      if (query.isEmpty) return true;
      final caption = (item['caption'] ?? '').toString().toLowerCase();
      final username = (item['username'] ?? '').toString().toLowerCase();
      final dealTitle = (item['dealTitle'] ?? '').toString().toLowerCase();
      final dealDescription = (item['dealDescription'] ?? '').toString().toLowerCase();
      return caption.contains(query) ||
          username.contains(query) ||
          dealTitle.contains(query) ||
          dealDescription.contains(query);
    }).toList();
    return list.take(_pageSize).toList();
  }

  void _onSearchChanged(String val) {
    setState(() {
      _searchQuery = val;
    });
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 300), () {
      if (!mounted) return;
      _fetchExplorePage(reset: true);
    });
  }

  bool _isPostItem(Map<String, dynamic> item) {
    final t = (item['type'] ?? '').toString().toUpperCase().trim();
    if (t == 'POST' || t == 'PHOTO' || t == 'IMAGE' || t == 'POSE') return true;
    if (t == 'REEL') {
      final vUrl =
          (item['videoUrl'] ?? item['dealVideo'] ?? item['mediaUrl'] ?? item['localVideoPath'] ?? '')
              .toString()
              .trim();
      if (vUrl.isNotEmpty &&
          !vUrl.toLowerCase().endsWith('.jpg') &&
          !vUrl.toLowerCase().endsWith('.jpeg') &&
          !vUrl.toLowerCase().endsWith('.png') &&
          !vUrl.toLowerCase().endsWith('.webp')) {
        return false;
      }
    }
    final vUrl =
        (item['videoUrl'] ?? item['dealVideo'] ?? item['mediaUrl'] ?? item['localVideoPath'] ?? '')
            .toString()
            .trim();
    if (vUrl.isEmpty) {
      final img = _resolveThumbnail(item);
      if (img.isNotEmpty) return true;
    }
    return false;
  }

  String _resolveThumbnail(Map<String, dynamic> item) {
    final candidates = [
      item['thumbnailUrl'],
      item['coverUrl'],
      item['imageUrl'],
      item['localImagePath'],
      item['coverPath'],
      item['customCoverPath'],
      item['coverImagePath'],
      item['thumbnail'],
      item['productImage'],
      item['dealImage'],
      item['mediaPath'],
    ];
    for (final c in candidates) {
      if (c != null && c.toString().trim().isNotEmpty) {
        final str = c.toString().trim();
        if (str.startsWith('http') || File(str.replaceFirst('file://', '')).existsSync()) {
          return str;
        }
      }
    }
    return '';
  }

  String _formatViewCount(Map<String, dynamic> item) {
    num count = 0;
    final dynamic rawViews = item['views'] ??
        item['viewsCount'] ??
        item['viewCount'] ??
        item['swipes'] ??
        item['swipeCount'] ??
        item['likes'];
    if (rawViews is num) {
      count = rawViews;
    } else if (rawViews != null) {
      count = num.tryParse(rawViews.toString().replaceAll(',', '').replaceAll('+', '')) ?? 0;
    }

    // Generate realistic deterministic view count if 0 or missing (matching Instagram Reels)
    if (count <= 0) {
      final idStr = (item['id'] ?? item['videoUrl'] ?? item['imageUrl'] ?? 'reel').toString();
      final hash = idStr.hashCode.abs();
      final base = (hash % 2450) + 18;
      count = base * 1000;
    }

    if (count >= 1000000) {
      final val = count / 1000000.0;
      return '${val.toStringAsFixed(val >= 10 ? 0 : 1).replaceAll('.0', '')}M';
    } else if (count >= 1000) {
      final val = count / 1000.0;
      return '${val.toStringAsFixed(val >= 100 ? 0 : 1).replaceAll('.0', '')}K';
    } else {
      return count.toInt().toString();
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final query = _searchQuery.trim().toLowerCase();

    // Use server-paginated 10-by-10 items; fall back cleanly to local feed items only before
    // the first network page returns or while offline.
    final List<Map<String, dynamic>> matchingReels = _hasCompletedNetworkFetch
        ? _exploreItems
        : (_exploreItems.isNotEmpty ? _exploreItems : _fallbackLocalMedia(query));

    // Filter Shops / Restaurants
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
      final shopId = (rest['shopId'] ?? '').toString().trim();
      final bool isRewardEnabled = rest['isRewardEnabled'] != false &&
          rest['isRewardEnabled'] != 0 &&
          rest['isRewardEnabled']?.toString().toLowerCase() != 'false';
      return {
        'name': name,
        'logo': logo,
        'cover': (rest['coverImage'] ?? rest['shopCoverImage'] ?? rest['cover'] ?? '').toString(),
        'category': rest['category'] ?? 'Restaurant / Shop',
        'bio': rest['bio'] ?? 'Fresh deals & unique offers from $name.',
        'phone': phone,
        'website': (rest['website'] ?? '').toString().isNotEmpty
            ? rest['website'].toString()
            : 'www.${name.toLowerCase().replaceAll(' ', '')}.com',
        'email': rest['email'] ?? '',
        'shopId': shopId,
        'isRewardEnabled': isRewardEnabled,
      };
    }).toList();

    final bool hasMatchingShopsWhileSearching = query.isNotEmpty && matchingShops.isNotEmpty;
    final HnfAppColors hnf = HnfAppColors.of(context);
    final double hPad = ResponsiveLayout.horizontalPadding(context);

    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top Search Bar Header
          Padding(
            padding: EdgeInsets.fromLTRB(widget.onBack != null ? 10 : hPad, 12, hPad, 8),
            child: Row(
              children: [
                if (widget.onBack != null) ...[
                  IconButton(
                    icon: Icon(
                      Icons.arrow_back_ios_new_rounded,
                      color: hnf.ink,
                      size: 20,
                    ),
                    padding: const EdgeInsets.all(6),
                    constraints: const BoxConstraints(),
                    onPressed: widget.onBack,
                  ),
                  const SizedBox(width: 6),
                ],
                Expanded(
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 44),
                    decoration: BoxDecoration(
                      color: hnf.surfaceMuted,
                      borderRadius: BorderRadius.circular((hnf.cardRadius * 0.75).clamp(10.0, 18.0)),
                      border: Border.all(color: hnf.borderStrong),
                    ),
                    child: TextField(
                      controller: _searchController,
                      style: TextStyle(
                        fontFamily: kAppFontFamily,
                        fontSize: 15,
                        fontWeight: FontWeight.w400,
                        color: hnf.ink,
                      ),
                      decoration: InputDecoration(
                        filled: false,
                        hintText: 'Search restaurants, reels, deals...',
                        hintStyle: TextStyle(
                          fontFamily: kAppFontFamily,
                          color: hnf.inkMuted,
                          fontSize: 14,
                          fontWeight: FontWeight.w400,
                        ),
                        prefixIcon: Icon(Icons.search, color: hnf.primary, size: 22),
                        suffixIcon: _searchQuery.isNotEmpty
                            ? IconButton(
                                icon: Icon(Icons.clear, color: hnf.inkMuted, size: 18),
                                onPressed: () {
                                  _searchDebounce?.cancel();
                                  setState(() {
                                    _searchController.clear();
                                    _searchQuery = '';
                                  });
                                  _fetchExplorePage(reset: true);
                                },
                              )
                            : null,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(vertical: 11, horizontal: 4),
                      ),
                      onChanged: _onSearchChanged,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Main Search Results (Compact Shop Rows when searching + 10-by-10 Paginated Explore Grid)
          Expanded(
            child: (_isLoadingInitial && matchingReels.isEmpty && !hasMatchingShopsWhileSearching)
                ? Center(
                    child: CircularProgressIndicator(
                      color: hnf.primary,
                      strokeWidth: 2.5,
                    ),
                  )
                : (matchingReels.isEmpty && !hasMatchingShopsWhileSearching)
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.search_off, size: 64, color: hnf.borderStrong),
                            const SizedBox(height: 12),
                            Text(
                              query.isEmpty
                                  ? 'No reels or posts available yet'
                                  : 'No results found for "$query"',
                              style: TextStyle(
                                fontFamily: kAppFontFamily,
                                color: hnf.inkMuted,
                                fontSize: 15,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      )
                    : LayoutBuilder(
                        builder: (context, constraints) {
                          const double spacing = 1.5;
                          const double horizontalPad = 1.0;
                          final int colCount = ResponsiveLayout.gridColumns(
                            context,
                            phone: 3,
                            tablet: 4,
                            largeTablet: 6,
                          );
                          final double availableWidth =
                              (constraints.maxWidth - (horizontalPad * 2)).clamp(100.0, 10000.0);
                          final double tileWidth =
                              (availableWidth - (spacing * (colCount - 1))) / colCount;
                          final double reelTileHeight =
                              tileWidth / 0.58; // Standard 9:16 vertical reels aspect ratio
                          final double postTileHeight =
                              reelTileHeight * 0.70; // 70% height for Posts

                          final List<List<Map<String, dynamic>>> columns =
                              List.generate(colCount, (_) => <Map<String, dynamic>>[]);
                          final List<double> colHeights = List<double>.filled(colCount, 0.0);

                          for (final item in matchingReels) {
                            int targetCol = 0;
                            double minH = colHeights[0];
                            for (int c = 1; c < colCount; c++) {
                              if (colHeights[c] < minH - 0.5) {
                                minH = colHeights[c];
                                targetCol = c;
                              }
                            }
                            final bool isPost = _isPostItem(item);
                            final double h = isPost ? postTileHeight : reelTileHeight;
                            columns[targetCol].add(item);
                            colHeights[targetCol] += h + spacing;
                          }

                          return RefreshIndicator(
                            color: hnf.primary,
                            onRefresh: () => _fetchExplorePage(reset: true),
                            child: SingleChildScrollView(
                              controller: _scrollController,
                              physics: const AlwaysScrollableScrollPhysics(
                                parent: BouncingScrollPhysics(),
                              ),
                              padding: const EdgeInsets.fromLTRB(
                                horizontalPad,
                                1.0,
                                horizontalPad,
                                110.0,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (hasMatchingShopsWhileSearching) ...[
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                                      child: Text(
                                        'Shops (${matchingShops.length})',
                                        style: TextStyle(
                                          fontFamily: kAppFontFamily,
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                          color: hnf.inkMuted,
                                        ),
                                      ),
                                    ),
                                    ListView.builder(
                                      shrinkWrap: true,
                                      physics: const NeverScrollableScrollPhysics(),
                                      padding: const EdgeInsets.symmetric(horizontal: 15),
                                      itemCount: matchingShops.length,
                                      itemBuilder: (context, idx) {
                                        final shop = matchingShops[idx];
                                        final shopName = (shop['name'] ?? '').toString();
                                        final shopLogo = (shop['logo'] ?? '').toString();
                                        final shopCat = (shop['category'] ?? '').toString();
                                        final bool showLogoImg = shopLogo.isNotEmpty &&
                                            shopLogo.startsWith('http') &&
                                            !shopLogo.contains('photo-1568901346375');
                                        return InkWell(
                                          onTap: () {
                                            Navigator.push(
                                              context,
                                              MaterialPageRoute(
                                                builder: (context) => BrandProfileScreen(
                                                  brandName: shopName,
                                                  brandLogo: shopLogo,
                                                  bio: (shop['bio'] ?? '').toString(),
                                                  category: shopCat,
                                                  phone: (shop['phone'] ?? '').toString(),
                                                  website: (shop['website'] ?? '').toString(),
                                                  email: (shop['email'] ?? '').toString(),
                                                  coverImage: (shop['cover'] ?? '').toString(),
                                                ),
                                              ),
                                            );
                                          },
                                          borderRadius: BorderRadius.circular(12),
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              vertical: 11,
                                              horizontal: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              border: Border(
                                                bottom: BorderSide(color: hnf.border, width: 0.8),
                                              ),
                                            ),
                                            child: Row(
                                              children: [
                                                Container(
                                                  width: 52,
                                                  height: 52,
                                                  decoration: BoxDecoration(
                                                    shape: BoxShape.circle,
                                                    color: hnf.surfaceMuted,
                                                    border: Border.all(
                                                      color: hnf.borderStrong,
                                                      width: 1,
                                                    ),
                                                  ),
                                                  child: ClipOval(
                                                    child: showLogoImg
                                                        ? Image.network(
                                                            shopLogo,
                                                            fit: BoxFit.cover,
                                                            errorBuilder: (_, __, ___) =>
                                                                Image.asset(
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
                                                        style: TextStyle(
                                                          fontFamily: kAppFontFamily,
                                                          fontSize: 15.5,
                                                          fontWeight: FontWeight.w700,
                                                          color: hnf.ink,
                                                          letterSpacing: -0.2,
                                                        ),
                                                        maxLines: 1,
                                                        overflow: TextOverflow.ellipsis,
                                                      ),
                                                      if (shopCat.isNotEmpty) ...[
                                                        const SizedBox(height: 2),
                                                        Text(
                                                          shopCat,
                                                          style: TextStyle(
                                                            fontFamily: kAppFontFamily,
                                                            fontSize: 12.5,
                                                            fontWeight: FontWeight.w400,
                                                            color: hnf.inkMuted,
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
                                                  key: ValueKey('global_search_follow_$shopName'),
                                                  targetUsername: shopName,
                                                  userPhoto: shopLogo,
                                                  followBgColor: hnf.primary,
                                                  minWidth: 102,
                                                  height: 36,
                                                  borderRadius: 10,
                                                  fontSize: 14,
                                                ),
                                              ],
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                    if (matchingReels.isNotEmpty)
                                      Padding(
                                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                                        child: Text(
                                          'Reels & Posts',
                                          style: TextStyle(
                                            fontFamily: kAppFontFamily,
                                            fontSize: 13,
                                            fontWeight: FontWeight.w700,
                                            color: hnf.inkMuted,
                                          ),
                                        ),
                                      ),
                                  ],
                                  if (matchingReels.isNotEmpty)
                                    Row(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        for (int c = 0; c < colCount; c++) ...[
                                          if (c > 0) const SizedBox(width: spacing),
                                          Expanded(
                                            child: Column(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                for (int i = 0; i < columns[c].length; i++) ...[
                                                  if (i > 0) const SizedBox(height: spacing),
                                                  SizedBox(
                                                    width: tileWidth,
                                                    height: _isPostItem(columns[c][i])
                                                        ? postTileHeight
                                                        : reelTileHeight,
                                                    child: _buildReelGridTile(columns[c][i]),
                                                  ),
                                                ],
                                              ],
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  // Pagination footer (10-by-10 infinite scroll status + retry / manual load)
                                  if (_isLoadingMore)
                                    Padding(
                                      padding: const EdgeInsets.symmetric(vertical: 20),
                                      child: Center(
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            SizedBox(
                                              width: 18,
                                              height: 18,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2.2,
                                                color: hnf.primary,
                                              ),
                                            ),
                                            const SizedBox(width: 10),
                                            Text(
                                              'Loading more...',
                                              style: TextStyle(
                                                fontFamily: kAppFontFamily,
                                                fontSize: 13,
                                                fontWeight: FontWeight.w600,
                                                color: hnf.inkMuted,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    )
                                  else if (_loadMoreFailed && _hasMore)
                                    Padding(
                                      padding: const EdgeInsets.symmetric(vertical: 16),
                                      child: Center(
                                        child: TextButton.icon(
                                          onPressed: () => _fetchExplorePage(reset: false),
                                          icon: Icon(Icons.refresh_rounded,
                                              size: 18, color: hnf.primary),
                                          label: Text(
                                            'Tap to load more',
                                            style: TextStyle(
                                              fontFamily: kAppFontFamily,
                                              fontSize: 13,
                                              fontWeight: FontWeight.w700,
                                              color: hnf.primary,
                                            ),
                                          ),
                                        ),
                                      ),
                                    )
                                  else if (_hasCompletedNetworkFetch && _hasMore)
                                    Padding(
                                      padding: const EdgeInsets.symmetric(vertical: 16),
                                      child: Center(
                                        child: OutlinedButton(
                                          onPressed: () => _fetchExplorePage(reset: false),
                                          style: OutlinedButton.styleFrom(
                                            foregroundColor: hnf.ink,
                                            side: BorderSide(color: hnf.borderStrong),
                                            shape: RoundedRectangleBorder(
                                              borderRadius: BorderRadius.circular(20),
                                            ),
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 20,
                                              vertical: 8,
                                            ),
                                          ),
                                          child: Text(
                                            'Load more',
                                            style: TextStyle(
                                              fontFamily: kAppFontFamily,
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600,
                                              color: hnf.ink,
                                            ),
                                          ),
                                        ),
                                      ),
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
    );
  }

  Widget _buildReelGridTile(Map<String, dynamic> item) {
    final rawImageUrl = _resolveThumbnail(item);
    final cleanImg =
        rawImageUrl.startsWith('file://') ? rawImageUrl.replaceFirst('file://', '') : rawImageUrl;
    final bool isHttpImg = cleanImg.startsWith('http');
    final bool isLocalImg = cleanImg.isNotEmpty && !isHttpImg && File(cleanImg).existsSync();

    Widget thumbnailWidget;
    if (isHttpImg) {
      thumbnailWidget = CachedNetworkImage(
        imageUrl: cleanImg,
        fit: BoxFit.cover,
        placeholder: (_, __) => Container(
          color: const Color(0xFF1E293B),
          child: const Center(
            child: SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white24),
            ),
          ),
        ),
        errorWidget: (_, __, ___) => Container(
          color: const Color(0xFF1E293B),
          child: const Center(
            child: Icon(Icons.play_arrow_rounded, color: Colors.white24, size: 36),
          ),
        ),
      );
    } else if (isLocalImg) {
      thumbnailWidget = Image.file(
        File(cleanImg),
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => Container(
          color: const Color(0xFF1E293B),
          child: const Center(
            child: Icon(Icons.play_arrow_rounded, color: Colors.white24, size: 36),
          ),
        ),
      );
    } else {
      thumbnailWidget = Container(
        color: const Color(0xFF1E293B),
        child: const Center(
          child: Icon(Icons.play_arrow_rounded, color: Colors.white24, size: 36),
        ),
      );
    }

    return GestureDetector(
      onTap: () {
        widget.onNavigateToReel(item);
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          // 1. Reel Thumbnail Image (fills cell)
          thumbnailWidget,

          // 2. Subtle Bottom Shadow Gradient for high contrast view count
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 42,
            child: Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  colors: [Colors.black54, Colors.transparent],
                ),
              ),
            ),
          ),

          // 3. Instagram-style Eye Icon + Formatted View Count (bottom-left)
          Positioned(
            left: 6,
            bottom: 6,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const Icon(
                  Icons.remove_red_eye_outlined,
                  color: Colors.white,
                  size: 14,
                  shadows: [
                    Shadow(color: Colors.black87, blurRadius: 4, offset: Offset(0, 1)),
                  ],
                ),
                const SizedBox(width: 4),
                Text(
                  _formatViewCount(item),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                    shadows: [
                      Shadow(color: Colors.black87, blurRadius: 4, offset: Offset(0, 1)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
