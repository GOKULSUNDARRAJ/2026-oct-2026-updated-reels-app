import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:share_plus/share_plus.dart';
import 'api_config.dart';
import 'direct_chat_screen.dart';
import 'home_screen.dart';
import 'new_media_screen.dart';
import 'notification_model.dart';
import 'screens/location_picker_screen.dart';
import 'widgets/home_feed_utils.dart';

class BrandProfileScreen extends StatefulWidget {
  final String brandName;
  final String brandLogo;
  final String bio;
  final String category;
  final String phone;
  final String website;
  final String email;
  final String coverImage;
  final int? targetUserId;
  final String? address;
  final String? location;
  final String? openingHours;
  final String? status;
  final bool? isVerified;
  final bool isOwner;
  final bool showBackButton;
  final VoidCallback? onLogout;
  final VoidCallback? onEditProfile;
  final VoidCallback? onCreateMedia;

  const BrandProfileScreen({
    Key? key,
    required this.brandName,
    this.brandLogo = '',
    this.bio = '',
    this.category = '',
    this.phone = '',
    this.website = '',
    this.email = '',
    this.coverImage = '',
    this.targetUserId,
    this.address,
    this.location,
    this.openingHours,
    this.status,
    this.isVerified,
    this.isOwner = false,
    this.showBackButton = true,
    this.onLogout,
    this.onEditProfile,
    this.onCreateMedia,
  }) : super(key: key);

  @override
  State<BrandProfileScreen> createState() => _BrandProfileScreenState();
}

class _BrandProfileScreenState extends State<BrandProfileScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final ScrollController _nestedScrollController = ScrollController();
  final ScrollController _postsNonScrollController = ScrollController();
  final ScrollController _reelsNonScrollController = ScrollController();
  ScrollController? _innerScrollController;
  int _lastTabIndex = 0;
  Timer? _swipePollTimer;
  bool _isFollowing = false;
  bool _isOwner = false;
  int? _targetUserId;
  String? _targetUserRole;
  bool _isLoading = true;
  int _followersCount = 0;
  // ignore: unused_field
  int _followingCount = 0;
  int _postsCount = 0;
  int _reelsCount = 0;
  int _reelSwipes = 0;
  int _postSwipes = 0;
  int _totalSwipes = 0;

  List<Map<String, dynamic>> _userReels = [];
  List<Map<String, dynamic>> _userPosts = [];
  bool _isLoadingMedia = true;
  bool _hasMediaError = false;
  String _mediaErrorMessage = '';
  int _fetchRequestId = 0;

  String _bio = '';
  String _category = '';
  String _phone = '';
  String _website = '';
  String _email = '';
  String _logoUrl = '';
  String _coverUrl = '';
  String _address = '';
  String _location = '';
  double? _latitude;
  double? _longitude;
  String _openingHours = 'Mon - Sun: 10:00 AM - 11:00 PM';
  String _shopStatus = 'active';
  bool _isVerified = false;
  String _createdAt = '';

  // Static list of food deal images to populate the grid
  final List<Map<String, dynamic>> _deals = [
    {
      'imageUrl': 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=500',
      'isReel': true,
    },
    {
      'imageUrl': 'https://images.unsplash.com/photo-1550547660-d9450f859349?w=500',
      'isReel': false,
    },
    {
      'imageUrl': 'https://images.unsplash.com/photo-1571066811602-71683a3f680d?w=500',
      'isReel': false,
    },
  ];

  /// Parse bio field that may contain encoded category, website, email, and cover.
  /// Format: actualBio\n§CAT§category\n§WEB§website\n§EMA§email\n§COV§coverUrl
  Map<String, String> _parseEncodedBio(String rawBio) {
    String bio = rawBio;
    String category = '';
    String website = '';
    String email = '';
    String cover = '';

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

    final catMarkers = ['[CAT]', '§CAT§', '||CAT||', ' CAT '];
    final webMarkers = ['[WEB]', '§WEB§', '||WEB||', ' WEB '];
    final emaMarkers = ['[EMA]', '§EMA§', '||EMA||', ' EMA '];
    final covMarkers = ['[COV]', '§COV§', '||COV||', ' COV '];

    int firstDelimIdx = rawBio.length;
    for (final markers in [catMarkers, webMarkers, emaMarkers, covMarkers]) {
      for (final m in markers) {
        final idx = rawBio.indexOf(m);
        if (idx >= 0 && idx < firstDelimIdx) {
          firstDelimIdx = idx;
        }
      }
    }

    bio = rawBio.substring(0, firstDelimIdx).trimRight();
    category = extractMarkerVal(rawBio, catMarkers);
    website = extractMarkerVal(rawBio, webMarkers);
    email = extractMarkerVal(rawBio, emaMarkers);
    cover = extractMarkerVal(rawBio, covMarkers);
    if (cover.isNotEmpty && !cover.startsWith('http')) {
      cover = 'https://firebasestorage.googleapis.com/v0/b/${ApiConfig.storageBucket}/o/profile_covers%2F$cover';
    }

    return {'bio': bio, 'category': category, 'website': website, 'email': email, 'cover': cover};
  }

  @override
  void initState() {
    super.initState();
    _isOwner = widget.isOwner;
    _tabController = TabController(length: 3, vsync: this);
    _tabController.addListener(_handleTabChange);

    // Parse encoded bio to extract category, website, email, and cover
    final parsed = _parseEncodedBio(widget.bio);
    _bio = parsed['bio'] ?? widget.bio;
    _category = (widget.category.isNotEmpty) ? widget.category : (parsed['category'] ?? '');
    _phone = widget.phone;
    _website = (widget.website.isNotEmpty) ? widget.website : (parsed['website'] ?? '');
    _email = (widget.email.isNotEmpty) ? widget.email : (parsed['email'] ?? '');
    _logoUrl = widget.brandLogo;
    _coverUrl = widget.coverImage.isNotEmpty ? widget.coverImage : (parsed['cover'] ?? '');
    if (widget.address != null && widget.address!.isNotEmpty) _address = widget.address!;
    if (widget.location != null && widget.location!.isNotEmpty) _location = widget.location!;
    if (widget.openingHours != null && widget.openingHours!.isNotEmpty) _openingHours = widget.openingHours!;
    if (widget.status != null && widget.status!.isNotEmpty) _shopStatus = widget.status!;
    if (widget.isVerified != null) _isVerified = widget.isVerified!;

    _targetUserId = widget.targetUserId;

    _loadCachedBrandMedia();
    _initializeFollowStatus();
    _fetchBrandMedia();
    _refreshSwipeStats();
    _swipePollTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      _pollShopSwipeStats();
    });
    FeedPostFollowButton.globalFollowNotifier.addListener(_onGlobalFollowChanged);
    HomeScreen.globalDeletedPostNotifier.addListener(_onGlobalDeletedPost);
    SwipeTrackerService.swipeUpdateNotifier.addListener(_refreshSwipeStats);
  }

  List<Map<String, dynamic>> _shopSwipedUsers = [];

  Future<void> _pollShopSwipeStats() async {
    if (!mounted) return;
    try {
      final shopIdentifier = (_targetUserId != null)
          ? _targetUserId.toString()
          : Uri.encodeComponent(widget.brandName);
      final shopRes = await http
          .get(Uri.parse('${ApiConfig.baseUrl}/auth/shop/$shopIdentifier'))
          .timeout(const Duration(seconds: 4));
      if (shopRes.statusCode == 200 && mounted) {
        final shopData = jsonDecode(shopRes.body);
        final int newReelSwipes = (shopData['reelSwipes'] as num?)?.toInt() ?? _reelSwipes;
        final int newPostSwipes = (shopData['postSwipes'] as num?)?.toInt() ?? _postSwipes;
        final int newTotalSwipes = (shopData['totalSwipes'] as num?)?.toInt() ?? (newReelSwipes + newPostSwipes);
        final int newPostsCount = (shopData['postsCount'] as num?)?.toInt() ?? _postsCount;
        final int newReelsCount = (shopData['reelsCount'] as num?)?.toInt() ?? _reelsCount;
        final int newFollowersCount = (shopData['followersCount'] as num?)?.toInt() ?? _followersCount;
        final rawSwipedUsers = shopData['swipedUsers'];
        final List<Map<String, dynamic>> parsedUsers = rawSwipedUsers is List
            ? rawSwipedUsers.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
            : _shopSwipedUsers;

        if (newReelSwipes != _reelSwipes ||
            newPostSwipes != _postSwipes ||
            newTotalSwipes != _totalSwipes ||
            newPostsCount != _postsCount ||
            newReelsCount != _reelsCount ||
            newFollowersCount != _followersCount ||
            parsedUsers.length != _shopSwipedUsers.length) {
          setState(() {
            _reelSwipes = newReelSwipes;
            _postSwipes = newPostSwipes;
            _totalSwipes = newTotalSwipes;
            _postsCount = newPostsCount;
            _reelsCount = newReelsCount;
            _followersCount = newFollowersCount;
            _shopSwipedUsers = parsedUsers;
          });
          _fetchBrandMedia(isUserRefresh: true);
        }
      }
    } catch (_) {}
  }

  Future<void> _refreshSwipeStats() async {
    try {
      if (_userReels.isNotEmpty || _userPosts.isNotEmpty || !_isLoadingMedia) {
        int computedReelSwipes = 0;
        int computedPostSwipes = 0;
        final Map<String, Map<String, dynamic>> aggUsers = {};
        for (final r in _userReels) {
          computedReelSwipes += SwipeTrackerService.getItemSwipeCountSync(r);
          for (final u in SwipeTrackerService.getItemSwipedUsersSync(r)) {
            final uname = (u['username'] ?? 'User').toString().trim();
            final key = uname.toLowerCase();
            final sw = int.tryParse((u['swipeCount'] ?? '1').toString()) ?? 1;
            if (!aggUsers.containsKey(key)) {
              aggUsers[key] = {
                'username': uname,
                'userPhoto': (u['userPhoto'] ?? '').toString(),
                'reelSwipes': sw,
                'postSwipes': 0,
                'swipeCount': sw,
              };
            } else {
              aggUsers[key]!['reelSwipes'] = (aggUsers[key]!['reelSwipes'] as int) + sw;
              aggUsers[key]!['swipeCount'] = (aggUsers[key]!['swipeCount'] as int) + sw;
            }
          }
        }
        for (final p in _userPosts) {
          computedPostSwipes += SwipeTrackerService.getItemSwipeCountSync(p);
          for (final u in SwipeTrackerService.getItemSwipedUsersSync(p)) {
            final uname = (u['username'] ?? 'User').toString().trim();
            final key = uname.toLowerCase();
            final sw = int.tryParse((u['swipeCount'] ?? '1').toString()) ?? 1;
            if (!aggUsers.containsKey(key)) {
              aggUsers[key] = {
                'username': uname,
                'userPhoto': (u['userPhoto'] ?? '').toString(),
                'reelSwipes': 0,
                'postSwipes': sw,
                'swipeCount': sw,
              };
            } else {
              aggUsers[key]!['postSwipes'] = (aggUsers[key]!['postSwipes'] as int) + sw;
              aggUsers[key]!['swipeCount'] = (aggUsers[key]!['swipeCount'] as int) + sw;
            }
          }
        }
        if (mounted) {
          setState(() {
            _reelSwipes = computedReelSwipes;
            _postSwipes = computedPostSwipes;
            _totalSwipes = computedReelSwipes + computedPostSwipes;
            if (aggUsers.isNotEmpty) {
              _shopSwipedUsers = aggUsers.values.toList();
            }
          });
        }
      }
    } catch (_) {}
  }

  void _showShopSwipedUsersSheet() {
    _pollShopSwipeStats();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(ctx).size.height * 0.78,
        ),
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
        decoration: const BoxDecoration(
          color: Color(0xFF16181B),
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: ValueListenableBuilder<int>(
          valueListenable: SwipeTrackerService.swipeUpdateNotifier,
          builder: (context, _, __) {
            final users = _shopSwipedUsers;
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: const Color(0xFFF05123).withOpacity(0.16),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.swipe_rounded, color: Color(0xFFF05123), size: 28),
                ),
                const SizedBox(height: 10),
                const Text(
                  'Shop Swipe Analytics',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Users who swiped ${widget.brandName}\'s Reels & Posts',
                  style: TextStyle(
                    color: Colors.white.withOpacity(0.55),
                    fontSize: 12.5,
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.06),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.white.withOpacity(0.1)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      Column(
                        children: [
                          Text(
                            '$_totalSwipes',
                            style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w900),
                          ),
                          const SizedBox(height: 2),
                          Text('Total Swipes', style: TextStyle(color: Colors.white.withOpacity(0.6), fontSize: 11.5)),
                        ],
                      ),
                      Container(width: 1, height: 28, color: Colors.white12),
                      Column(
                        children: [
                          Text(
                            '$_reelSwipes',
                            style: const TextStyle(color: Color(0xFF10B981), fontSize: 19, fontWeight: FontWeight.w900),
                          ),
                          const SizedBox(height: 2),
                          Text('Reel Swipes', style: TextStyle(color: Colors.white.withOpacity(0.6), fontSize: 11.5)),
                        ],
                      ),
                      Container(width: 1, height: 28, color: Colors.white12),
                      Column(
                        children: [
                          Text(
                            '$_postSwipes',
                            style: const TextStyle(color: Color(0xFF3B82F6), fontSize: 19, fontWeight: FontWeight.w900),
                          ),
                          const SizedBox(height: 2),
                          Text('Post Swipes', style: TextStyle(color: Colors.white.withOpacity(0.6), fontSize: 11.5)),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'SWIPED BY USERS (${users.length})',
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.6),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.6,
                      ),
                    ),
                    Text(
                      'SWIPE COUNT',
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.6),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (users.isEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 16),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.04),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: Colors.white.withOpacity(0.07)),
                    ),
                    child: Column(
                      children: [
                        Icon(Icons.people_outline_rounded, color: Colors.white.withOpacity(0.35), size: 30),
                        const SizedBox(height: 8),
                        Text(
                          'No user swipes recorded yet',
                          style: TextStyle(
                            color: Colors.white.withOpacity(0.55),
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      padding: EdgeInsets.zero,
                      itemCount: users.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (context, idx) {
                        final u = users[idx];
                        final uname = (u['username'] ?? 'User').toString().trim();
                        final uphoto = (u['userPhoto'] ?? '').toString().trim();
                        final int uSwipes = int.tryParse((u['swipeCount'] ?? '1').toString()) ?? 1;
                        final int rSwipes = int.tryParse((u['reelSwipes'] ?? '0').toString()) ?? 0;
                        final int pSwipes = int.tryParse((u['postSwipes'] ?? '0').toString()) ?? 0;
                        final String initial = uname.isNotEmpty ? uname[0].toUpperCase() : 'U';

                        return Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.05),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: Colors.white.withOpacity(0.08)),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: const LinearGradient(
                                    colors: [Color(0xFFF05123), Color(0xFFFF8C00)],
                                  ),
                                  border: Border.all(color: Colors.white24, width: 1.2),
                                ),
                                child: ClipOval(
                                  child: (uphoto.isNotEmpty && uphoto.startsWith('http'))
                                      ? Image.network(
                                          uphoto,
                                          width: 40,
                                          height: 40,
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, __, ___) => Center(
                                            child: Text(
                                              initial,
                                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                                            ),
                                          ),
                                        )
                                      : Center(
                                          child: Text(
                                            initial,
                                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                                          ),
                                        ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '@$uname',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 14,
                                        fontWeight: FontWeight.w700,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'Reels: $rSwipes • Posts: $pSwipes',
                                      style: TextStyle(
                                        color: Colors.white.withOpacity(0.55),
                                        fontSize: 11.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF05123).withOpacity(0.18),
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(color: const Color(0xFFF05123).withOpacity(0.45)),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.swipe_rounded, color: Color(0xFFFFB800), size: 14),
                                    const SizedBox(width: 5),
                                    Text(
                                      '$uSwipes ${uSwipes == 1 ? "Time" : "Times"}',
                                      style: const TextStyle(
                                        color: Color(0xFFFFB800),
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w800,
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
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  @override
  void didUpdateWidget(covariant BrandProfileScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.brandName != widget.brandName ||
        oldWidget.brandLogo != widget.brandLogo ||
        oldWidget.coverImage != widget.coverImage ||
        oldWidget.bio != widget.bio ||
        oldWidget.category != widget.category ||
        oldWidget.phone != widget.phone ||
        oldWidget.website != widget.website ||
        oldWidget.email != widget.email ||
        oldWidget.isOwner != widget.isOwner) {
      final parsed = _parseEncodedBio(widget.bio);
      setState(() {
        _isOwner = widget.isOwner;
        _bio = parsed['bio'] ?? widget.bio;
        _category = (widget.category.isNotEmpty) ? widget.category : (parsed['category'] ?? '');
        _phone = widget.phone;
        _website = (widget.website.isNotEmpty) ? widget.website : (parsed['website'] ?? '');
        _email = (widget.email.isNotEmpty) ? widget.email : (parsed['email'] ?? '');
        _logoUrl = widget.brandLogo;
        _coverUrl = widget.coverImage.isNotEmpty ? widget.coverImage : (parsed['cover'] ?? '');
      });
      _fetchBrandMedia(isUserRefresh: true);
    }
  }

  void _onGlobalDeletedPost() {
    final deletedId = HomeScreen.globalDeletedPostNotifier.value;
    if (deletedId != null && deletedId.isNotEmpty && mounted) {
      setState(() {
        _userReels.removeWhere((r) => r['id']?.toString().trim() == deletedId.trim() ||
            r['localVideoPath']?.toString().trim() == deletedId.trim() ||
            r['localImagePath']?.toString().trim() == deletedId.trim());
        _userPosts.removeWhere((p) => p['id']?.toString().trim() == deletedId.trim() ||
            p['localVideoPath']?.toString().trim() == deletedId.trim() ||
            p['localImagePath']?.toString().trim() == deletedId.trim());
      });
      SharedPreferences.getInstance().then((prefs) {
        final brandKey = widget.brandName.trim().toLowerCase();
        prefs.setString('cached_brand_reels_$brandKey', jsonEncode(_userReels));
        prefs.setString('cached_brand_posts_$brandKey', jsonEncode(_userPosts));
      });
    }
  }

  bool _isSamePost(Map<String, dynamic> a, Map<String, dynamic> b) {
    final idA = a['id']?.toString().trim();
    final idB = b['id']?.toString().trim();
    if (idA != null && idB != null && idA.isNotEmpty && idB.isNotEmpty && idA == idB) return true;

    final sIdA = a['serverId']?.toString().trim();
    final sIdB = b['serverId']?.toString().trim();
    if (sIdA != null && sIdA.isNotEmpty && (sIdA == idB || sIdA == sIdB)) return true;
    if (sIdB != null && sIdB.isNotEmpty && (sIdB == idA || sIdB == sIdA)) return true;

    final fIdA = a['feedItemId']?.toString().trim();
    final fIdB = b['feedItemId']?.toString().trim();
    if (fIdA != null && fIdA.isNotEmpty && (fIdA == idB || fIdA == fIdB || fIdA == sIdB)) return true;
    if (fIdB != null && fIdB.isNotEmpty && (fIdB == idA || fIdB == fIdA || fIdB == sIdA)) return true;

    // Match optimistic local post with confirmed server post by unique uploaded HTTP media URL
    final vidA = (a['videoUrl'] ?? a['dealVideo'] ?? a['mediaUrl'])?.toString().trim();
    final vidB = (b['videoUrl'] ?? b['dealVideo'] ?? b['mediaUrl'])?.toString().trim();
    if (vidA != null && vidB != null && vidA.isNotEmpty && vidB.isNotEmpty && vidA.startsWith('http') && !isGenericMediaUrl(vidA) && vidA == vidB) {
      return true;
    }

    final imgA = (a['imageUrl'] ?? a['productImage'] ?? a['dealImage'] ?? a['thumbnailUrl'] ?? a['coverUrl'])?.toString().trim();
    final imgB = (b['imageUrl'] ?? b['productImage'] ?? b['dealImage'] ?? b['thumbnailUrl'] ?? b['coverUrl'])?.toString().trim();
    if (imgA != null && imgB != null && imgA.isNotEmpty && imgB.isNotEmpty && imgA.startsWith('http') && !isGenericMediaUrl(imgA) && imgA == imgB) {
      return true;
    }

    return false;
  }

  List<Map<String, dynamic>> _deduplicateMediaList(List<Map<String, dynamic>> list) {
    final List<Map<String, dynamic>> result = [];
    for (final item in list) {
      final existingIndex = result.indexWhere((r) => _isSamePost(r, item));
      if (existingIndex == -1) {
        result.add(item);
      } else {
        // Merge richer local fields if available
        final existing = result[existingIndex];
        if (item['localVideoPath'] != null && existing['localVideoPath'] == null) existing['localVideoPath'] = item['localVideoPath'];
        if (item['localImagePath'] != null && existing['localImagePath'] == null) existing['localImagePath'] = item['localImagePath'];
        if (item['videoClips'] != null && existing['videoClips'] == null) existing['videoClips'] = item['videoClips'];
        if (item['audioClips'] != null && existing['audioClips'] == null) existing['audioClips'] = item['audioClips'];
      }
    }
    return result;
  }

  Future<void> _loadCachedBrandMedia() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final brandKey = widget.brandName.trim().toLowerCase();
      final cachedReelsJson = prefs.getString('cached_brand_reels_$brandKey');
      final cachedPostsJson = prefs.getString('cached_brand_posts_$brandKey');
      final cachedLogo = prefs.getString('cached_brand_logo_$brandKey');
      final rawDeleted = prefs.getStringList('deleted_reel_ids') ?? [];
      final deletedIds = rawDeleted.where((k) => !isGenericMediaUrl(k) && !k.contains('_')).toSet();

      bool isDeleted(Map<String, dynamic> m) {
        final id = m['id']?.toString().trim();
        if (id != null && id.isNotEmpty && deletedIds.contains(id)) return true;
        final serverId = m['serverId']?.toString().trim();
        if (serverId != null && serverId.isNotEmpty && deletedIds.contains(serverId)) return true;
        final feedItemId = m['feedItemId']?.toString().trim();
        if (feedItemId != null && feedItemId.isNotEmpty && deletedIds.contains(feedItemId)) return true;
        return false;
      }

      List<Map<String, dynamic>> cachedReels = [];
      List<Map<String, dynamic>> cachedPosts = [];

      if (cachedReelsJson != null && cachedReelsJson.isNotEmpty) {
        final List<dynamic> dec = jsonDecode(cachedReelsJson);
        cachedReels = dec.map((e) => Map<String, dynamic>.from(e as Map)).where((m) => !isDeleted(m)).toList();
      }
      if (cachedPostsJson != null && cachedPostsJson.isNotEmpty) {
        final List<dynamic> dec = jsonDecode(cachedPostsJson);
        cachedPosts = dec.map((e) => Map<String, dynamic>.from(e as Map)).where((m) => !isDeleted(m)).toList();
      }

      final localSaved = prefs.getStringList('local_shared_reels') ?? [];
      for (final s in localSaved) {
        try {
          final m = jsonDecode(s) as Map<String, dynamic>;
          if (isDeleted(m)) continue;
          final u = (m['username'] ?? m['userName'] ?? '').toString().trim().toLowerCase();
          if (u == brandKey) {
            final isPost = m['type'] == 'POST' || m['type'] == 'PHOTO' || m['type'] == 'IMAGE';
            if (isPost) {
              if (!cachedPosts.any((p) => _isSamePost(p, m))) {
                cachedPosts.insert(0, m);
              }
            } else {
              if (!cachedReels.any((r) => _isSamePost(r, m))) {
                cachedReels.insert(0, m);
              }
            }
          }
        } catch (_) {}
      }

      cachedReels = _deduplicateMediaList(cachedReels);
      cachedPosts = _deduplicateMediaList(cachedPosts);

      if (mounted && (cachedReels.isNotEmpty || cachedPosts.isNotEmpty) && (_userPosts.isEmpty && _userReels.isEmpty)) {
        debugPrint("LOGCAT_DEBUG: [BrandProfile] Loaded ${cachedReels.length} reels instantly from local cache for ${widget.brandName}");
        setState(() {
          _userReels = cachedReels;
          _userPosts = cachedPosts;
          if (cachedLogo != null && cachedLogo.isNotEmpty) {
            _logoUrl = cachedLogo;
          }
          _isLoadingMedia = false;
        });
      }
    } catch (e) {
      debugPrint("Error loading cached brand media: $e");
    }
  }

  Future<void> _fetchBrandMedia({bool isUserRefresh = false}) async {
    final int requestId = ++_fetchRequestId;
    final String cleanBrand = widget.brandName.trim();
    final String brandKey = cleanBrand.toLowerCase();

    debugPrint("LOGCAT_DEBUG: [BrandProfile] Starting fetch reels for '$cleanBrand', reqId=$requestId, shopId=$_targetUserId, isRefresh=$isUserRefresh");

    if (_userReels.isEmpty && _userPosts.isEmpty) {
      if (mounted) {
        setState(() {
          _isLoadingMedia = true;
          _hasMediaError = false;
          _mediaErrorMessage = '';
        });
      }
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      final rawDeleted = prefs.getStringList('deleted_reel_ids') ?? [];
      final deletedIds = rawDeleted.where((k) => !isGenericMediaUrl(k) && !k.contains('_')).toSet();

      bool isDeleted(Map<String, dynamic> m) {
        final id = m['id']?.toString().trim();
        if (id != null && id.isNotEmpty && deletedIds.contains(id)) return true;
        final serverId = m['serverId']?.toString().trim();
        if (serverId != null && serverId.isNotEmpty && deletedIds.contains(serverId)) return true;
        final feedItemId = m['feedItemId']?.toString().trim();
        if (feedItemId != null && feedItemId.isNotEmpty && deletedIds.contains(feedItemId)) return true;
        return false;
      }

      final queryParams = <String, String>{
        'limit': '50',
        'username': cleanBrand,
      };
      if (_targetUserId != null) {
        queryParams['userId'] = _targetUserId.toString();
        queryParams['shopId'] = _targetUserId.toString();
      }

      final uri = Uri.parse('${ApiConfig.baseUrl}/user/reels').replace(queryParameters: queryParams);
      final response = await http.get(uri).timeout(const Duration(seconds: 10));

      if (requestId != _fetchRequestId || !mounted) {
        debugPrint("LOGCAT_DEBUG: [BrandProfile] Discarding stale response (reqId=$requestId, current=$_fetchRequestId)");
        return;
      }

      debugPrint("LOGCAT_DEBUG: [BrandProfile] Response status=${response.statusCode} for '$cleanBrand'");

      if (response.statusCode == 200) {
        List<dynamic> rawMedia = [];
        try {
          final decoded = jsonDecode(response.body);
          if (decoded is List) {
            rawMedia = decoded;
          } else if (decoded is Map) {
            if (decoded['data'] is List) {
              rawMedia = decoded['data'];
            } else if (decoded['reels'] is List) {
              rawMedia = decoded['reels'];
            } else if (decoded['items'] is List) {
              rawMedia = decoded['items'];
            } else if (decoded['result'] is List) {
              rawMedia = decoded['result'];
            }
          }
        } catch (e) {
          debugPrint("LOGCAT_DEBUG: [BrandProfile] JSON decode error: $e");
          throw FormatException("Invalid JSON format from server");
        }

        final List<Map<String, dynamic>> parsedReels = [];
        final List<Map<String, dynamic>> parsedPosts = [];
        String? foundUserPhoto;

        final localSaved = prefs.getStringList('local_shared_reels') ?? [];
        final List<Map<String, dynamic>> localSavedItems = [];
        for (final s in localSaved) {
          try {
            final m = jsonDecode(s) as Map<String, dynamic>;
            final mid = m['id']?.toString().trim();
            if (!isDeleted(m) && (mid == null || !deletedIds.contains(mid))) {
              localSavedItems.add(m);
            }
          } catch (_) {}
        }

        for (final item in rawMedia) {
          if (item is! Map) continue;
          final itemId = item['id']?.toString().trim();
          if (itemId != null && itemId.isNotEmpty && deletedIds.contains(itemId)) continue;
          if (isDeleted(Map<String, dynamic>.from(item))) continue;

          final rawType = (item['type'] ?? 'REEL').toString().toUpperCase();
          final videoUrl = (item['videoUrl'] ?? item['video_url'] ?? item['dealVideo'] ?? item['deal_video'] ?? item['mediaUrl'] ?? item['media_url'] ?? item['video'] ?? '').toString().trim();
          final imageUrl = (item['imageUrl'] ?? item['image_url'] ?? item['productImage'] ?? item['product_image'] ?? item['dealImage'] ?? item['deal_image'] ?? item['thumbnailUrl'] ?? item['thumbnail_url'] ?? item['thumbnail'] ?? item['coverUrl'] ?? item['cover_url'] ?? '').toString().trim();
          final bool hasValidVideo = videoUrl.isNotEmpty && (videoUrl.startsWith('http') || videoUrl.endsWith('.mp4') || videoUrl.endsWith('.mov') || videoUrl.contains('/uploads/'));
          final isPost = rawType == 'POST' || rawType == 'POSE' || rawType == 'PHOTO' || (rawType != 'REEL' && !hasValidVideo);
          final uPhoto = (item['userPhoto'] ?? item['user_photo'] ?? item['authorPhoto'] ?? item['author_photo'] ?? '').toString().trim();

          if (uPhoto.isNotEmpty && uPhoto.startsWith('http') && !uPhoto.contains('photo-1568901346375') && foundUserPhoto == null) {
            foundUserPhoto = uPhoto;
          }

          final Map<String, dynamic> mediaItem = Map<String, dynamic>.from(item);
          mediaItem['id'] = item['id'];
          mediaItem['type'] = isPost ? 'POST' : 'REEL';
          mediaItem['videoUrl'] = isPost ? null : videoUrl;
          mediaItem['imageUrl'] = imageUrl;
          mediaItem['caption'] = item['caption'] ?? item['description'] ?? '';
          mediaItem['username'] = item['userName'] ?? item['user_name'] ?? item['username'] ?? widget.brandName;
          mediaItem['userPhoto'] = uPhoto.isNotEmpty ? uPhoto : widget.brandLogo;
          mediaItem['musicName'] = item['musicName'] ?? item['music_name'] ?? 'Original Sound';
          mediaItem['likes'] = (item['likesCount'] ?? item['likes_count'] ?? item['likes'] ?? '0').toString();
          mediaItem['comments'] = (item['commentsCount'] ?? item['comments_count'] ?? item['comments'] ?? '0').toString();
          mediaItem['shares'] = (item['sharesCount'] ?? item['shares_count'] ?? item['shares'] ?? '0').toString();
          mediaItem['views'] = (item['viewsCount'] ?? item['views_count'] ?? item['views'] ?? '0').toString();
          mediaItem['swipes'] = (item['swipesCount'] ?? item['swipes_count'] ?? item['swipes'] ?? '0').toString();
          SwipeTrackerService.syncServerItemSwipe(mediaItem);
          mediaItem['comments_disabled'] = item['comments_disabled'] == true || item['comments_disabled'] == 1 || item['comments_disabled'] == '1' || item['comments_disabled'] == 'true';
          mediaItem['likes_disabled'] = item['likes_disabled'] == true || item['likes_disabled'] == 1 || item['likes_disabled'] == '1' || item['likes_disabled'] == 'true';
          mediaItem['shares_disabled'] = item['shares_disabled'] == true || item['shares_disabled'] == 1 || item['shares_disabled'] == '1' || item['shares_disabled'] == 'true';
          stripExpiredDealFields(mediaItem);

          // Enrich with local metadata if available
          for (final l in localSavedItems) {
            if (_isSamePost(l, mediaItem)) {
              if (l['localVideoPath'] != null) mediaItem['localVideoPath'] = l['localVideoPath'];
              if (l['localImagePath'] != null) mediaItem['localImagePath'] = l['localImagePath'];
              if (l['videoClips'] != null) mediaItem['videoClips'] = l['videoClips'];
              if (l['audioClips'] != null) mediaItem['audioClips'] = l['audioClips'];
              if (l['isFinalComposited'] != null) mediaItem['isFinalComposited'] = l['isFinalComposited'];
              if (l['comments_disabled'] != null) mediaItem['comments_disabled'] = l['comments_disabled'];
              if (l['likes_disabled'] != null) mediaItem['likes_disabled'] = l['likes_disabled'];
              if (l['shares_disabled'] != null) mediaItem['shares_disabled'] = l['shares_disabled'];
              break;
            }
          }

          if (isPost) {
            if (!parsedPosts.any((p) => _isSamePost(p, mediaItem))) {
              parsedPosts.add(mediaItem);
            }
          } else {
            if (!parsedReels.any((r) => _isSamePost(r, mediaItem))) {
              parsedReels.add(mediaItem);
            }
          }
        }

        // Also add any local unpublished/pending reels for this brand (avoid duplicates)
        for (final l in localSavedItems) {
          if (isDeleted(l)) continue;
          final u = (l['username'] ?? l['userName'] ?? '').toString().trim().toLowerCase();
          if (u == brandKey) {
            stripExpiredDealFields(l);
            final rawType = (l['type'] ?? 'REEL').toString().toUpperCase();
            final lVid = (l['videoUrl'] ?? l['localVideoPath'] ?? '').toString().trim();
            final bool hasValidVideo = lVid.isNotEmpty && (lVid.startsWith('http') || lVid.endsWith('.mp4') || File(lVid).existsSync());
            final isPost = rawType == 'POST' || rawType == 'PHOTO' || rawType == 'IMAGE' || !hasValidVideo;
            if (isPost) {
              if (!parsedPosts.any((p) => _isSamePost(p, l))) {
                parsedPosts.insert(0, l);
              }
            } else {
              if (!parsedReels.any((r) => _isSamePost(r, l))) {
                parsedReels.insert(0, l);
              }
            }
          }
        }

        final uniqueReels = _deduplicateMediaList(parsedReels);
        final uniquePosts = _deduplicateMediaList(parsedPosts);

        debugPrint("LOGCAT_DEBUG: [BrandProfile] Parsed ${uniqueReels.length} reels, ${uniquePosts.length} posts for '$cleanBrand'");

        if (mounted && requestId == _fetchRequestId) {
          setState(() {
            _userReels = uniqueReels;
            _userPosts = uniquePosts;
            _isLoadingMedia = false;
            _hasMediaError = false;
            _mediaErrorMessage = '';
            if (foundUserPhoto != null && foundUserPhoto.isNotEmpty) {
              _logoUrl = foundUserPhoto;
            }
          });
          _refreshSwipeStats();

          // Save deduplicated lists to local disk cache (SharedPreferences)
          try {
            await prefs.setString('cached_brand_reels_$brandKey', jsonEncode(uniqueReels));
            await prefs.setString('cached_brand_posts_$brandKey', jsonEncode(uniquePosts));
            if (foundUserPhoto != null && foundUserPhoto.isNotEmpty) {
              await prefs.setString('cached_brand_logo_$brandKey', foundUserPhoto);
            }
          } catch (e) {
            debugPrint("Error saving brand media cache: $e");
          }
        }
      } else {
        _handleMediaFetchError("Server error (${response.statusCode})", requestId);
      }
    } catch (e) {
      debugPrint("LOGCAT_DEBUG: [BrandProfile] Error fetching brand media: $e");
      _handleMediaFetchError("Could not load reels. Please check your connection.", requestId);
    } finally {
      if (mounted && requestId == _fetchRequestId) {
        setState(() => _isLoadingMedia = false);
      }
    }
  }

  void _handleMediaFetchError(String message, int requestId) {
    if (requestId != _fetchRequestId || !mounted) return;
    setState(() {
      _isLoadingMedia = false;
      if (_userReels.isEmpty && _userPosts.isEmpty) {
        _hasMediaError = true;
        _mediaErrorMessage = message;
      }
    });
  }

  @override
  void dispose() {
    _swipePollTimer?.cancel();
    FeedPostFollowButton.globalFollowNotifier.removeListener(_onGlobalFollowChanged);
    HomeScreen.globalDeletedPostNotifier.removeListener(_onGlobalDeletedPost);
    SwipeTrackerService.swipeUpdateNotifier.removeListener(_refreshSwipeStats);
    _tabController.removeListener(_handleTabChange);
    _tabController.dispose();
    _nestedScrollController.dispose();
    _postsNonScrollController.dispose();
    _reelsNonScrollController.dispose();
    super.dispose();
  }

  void _handleTabChange() {
    if (!mounted) return;
    if (_tabController.index != _lastTabIndex) {
      _lastTabIndex = _tabController.index;
      _resetInnerScrollPositions();
      setState(() {});
    }
  }

  void _resetInnerScrollPositions() {
    if (_postsNonScrollController.hasClients && _postsNonScrollController.offset != 0.0) {
      _postsNonScrollController.jumpTo(0.0);
    }
    if (_reelsNonScrollController.hasClients && _reelsNonScrollController.offset != 0.0) {
      _reelsNonScrollController.jumpTo(0.0);
    }
    if (_innerScrollController != null && _innerScrollController!.hasClients) {
      for (final pos in _innerScrollController!.positions) {
        if (pos.pixels != 0.0) {
          pos.jumpTo(0.0);
        }
      }
    }
  }

  void _onGlobalFollowChanged() {
    final event = FeedPostFollowButton.globalFollowNotifier.value;
    if (event != null && mounted) {
      final uname = event['username']?.toString();
      final isF = event['isFollowing'] == true;
      if (uname != null && uname.trim().toLowerCase() == widget.brandName.trim().toLowerCase()) {
        setState(() {
          _isFollowing = isF;
        });
      }
    }
  }

  Future<void> _initializeFollowStatus() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final userRole = prefs.getString('userRole') ?? 'user';
      final userName = prefs.getString('userName') ?? prefs.getString('username') ?? '';
      final myUserPhoto = prefs.getString('userPhoto') ?? prefs.getString('profilePhoto') ?? '';

      if (widget.isOwner) {
        final savedBio = prefs.getString('userBio') ?? prefs.getString('bio') ?? '';
        final savedCat = prefs.getString('userCategory') ?? prefs.getString('category') ?? '';
        final savedPhone = prefs.getString('userPhone') ?? prefs.getString('phoneNumber') ?? '';
        final savedWeb = prefs.getString('userWebsite') ?? prefs.getString('website') ?? '';
        final savedEmail = prefs.getString('userEmail') ?? '';
        final savedCover = prefs.getString('shopCoverImage') ?? '';
        if (mounted) {
          setState(() {
            _isOwner = true;
            if (myUserPhoto.isNotEmpty && myUserPhoto.startsWith('http') && !myUserPhoto.contains('photo-1568901346375')) _logoUrl = myUserPhoto;
            if (savedBio.isNotEmpty) _bio = savedBio;
            if (savedCat.isNotEmpty) _category = savedCat;
            if (savedPhone.isNotEmpty) _phone = savedPhone;
            if (savedWeb.isNotEmpty) _website = savedWeb;
            if (savedEmail.isNotEmpty) _email = savedEmail;
            if (savedCover.isNotEmpty) _coverUrl = savedCover;
          });
        }
      }

      // 0. Check local SharedPreferences immediately!
      final isFollowedLocally = prefs.getBool('following_${widget.brandName}') == true;
      final token = prefs.getString('jwtToken') ?? prefs.getString('auth_token');
      if (mounted) {
        setState(() {
          _isFollowing = isFollowedLocally;
        });
      }

      // 1. Fetch complete real-time Shop Details from our dedicated API endpoint!
      final shopIdentifier = (_targetUserId != null) ? _targetUserId.toString() : Uri.encodeComponent(widget.brandName);
      try {
        final shopRes = await http.get(
          Uri.parse('${ApiConfig.baseUrl}/auth/shop/$shopIdentifier'),
          headers: {if (token != null) 'Authorization': 'Bearer $token'},
        );

        if (shopRes.statusCode == 200) {
          final shopData = jsonDecode(shopRes.body);
          if (mounted) {
            setState(() {
              _targetUserId = shopData['id'] ?? _targetUserId;
              _targetUserRole = shopData['role'] ?? _targetUserRole;
              if ((shopData['bio'] ?? '').toString().isNotEmpty) _bio = shopData['bio'].toString();
              if ((shopData['category'] ?? '').toString().isNotEmpty) _category = shopData['category'].toString();
              if ((shopData['phoneNumber'] ?? shopData['phone'] ?? '').toString().isNotEmpty) {
                _phone = (shopData['phoneNumber'] ?? shopData['phone']).toString();
              }
              if ((shopData['website'] ?? '').toString().isNotEmpty) _website = shopData['website'].toString();
              if ((shopData['email'] ?? '').toString().isNotEmpty) _email = shopData['email'].toString();
              if ((shopData['userPhoto'] ?? '').toString().isNotEmpty) _logoUrl = shopData['userPhoto'].toString();
              if ((shopData['coverImage'] ?? '').toString().isNotEmpty) _coverUrl = shopData['coverImage'].toString();
              if ((shopData['address'] ?? '').toString().isNotEmpty) _address = shopData['address'].toString();
              if ((shopData['location'] ?? '').toString().isNotEmpty) _location = shopData['location'].toString();
              if (shopData['latitude'] != null) _latitude = double.tryParse(shopData['latitude'].toString());
              if (shopData['longitude'] != null) _longitude = double.tryParse(shopData['longitude'].toString());
              if ((shopData['openingHours'] ?? '').toString().isNotEmpty) _openingHours = shopData['openingHours'].toString();
              if ((shopData['status'] ?? '').toString().isNotEmpty) _shopStatus = shopData['status'].toString();
              _isVerified = shopData['isVerified'] == true || shopData['isVerified'] == 1;
              if (shopData['followersCount'] != null) _followersCount = (shopData['followersCount'] as num).toInt();
              if (shopData['followingCount'] != null) _followingCount = (shopData['followingCount'] as num).toInt();
              if (shopData['postsCount'] != null) _postsCount = (shopData['postsCount'] as num).toInt();
              if (shopData['reelsCount'] != null) _reelsCount = (shopData['reelsCount'] as num).toInt();
              if (shopData['reelSwipes'] != null) _reelSwipes = (shopData['reelSwipes'] as num).toInt();
              if (shopData['postSwipes'] != null) _postSwipes = (shopData['postSwipes'] as num).toInt();
              if (shopData['totalSwipes'] != null) {
                _totalSwipes = (shopData['totalSwipes'] as num).toInt();
              } else {
                _totalSwipes = _reelSwipes + _postSwipes;
              }
              _isFollowing = (shopData['isFollowing'] == true) || isFollowedLocally;
              _createdAt = (shopData['createdAt'] ?? '').toString();
              _isLoading = false;
            });
            _refreshSwipeStats();
            _fetchBrandMedia();
            return;
          }
        }
      } catch (e) {
        debugPrint("Error calling /auth/shop/$shopIdentifier: $e");
      }

      // Fallback 1: Resolve brandName to user profile in backend (legacy)
      try {
        final userResponse = await http.get(
          Uri.parse('${ApiConfig.baseUrl}/auth/user-by-name/${Uri.encodeComponent(widget.brandName)}'),
        );

        if (userResponse.statusCode == 200) {
          final userData = jsonDecode(userResponse.body);
          _targetUserId = userData['id'];
          _targetUserRole = userData['role'];

          // The backend only stores bio and phoneNumber.
          // Category and website are encoded inside the bio field.
          final rawBio = (userData['bio'] ?? userData['description'] ?? '').toString();
          final parsed = _parseEncodedBio(rawBio);
          final b = parsed['bio'] ?? '';
          final c = (userData['category'] ?? parsed['category'] ?? '').toString();
          final p = (userData['phone'] ?? userData['phoneNumber'] ?? '').toString();
          final w = (userData['website'] ?? parsed['website'] ?? '').toString();
          final em = (userData['email'] ?? parsed['email'] ?? '').toString();
          final l = (userData['userPhoto'] ?? userData['logo'] ?? '').toString();

          final cov = (userData['coverImage'] ?? userData['shopCoverImage'] ?? userData['cover'] ?? parsed['cover'] ?? '').toString();

          debugPrint("BrandProfile API for ${widget.brandName}: bio=$b, cat=$c, phone=$p, web=$w, email=$em, cov=$cov");

          if (mounted) {
            setState(() {
              if (b.isNotEmpty) _bio = b;
              if (c.isNotEmpty) _category = c;
              if (p.isNotEmpty) _phone = p;
              if (w.isNotEmpty) _website = w;
              if (em.isNotEmpty) _email = em;
              if (l.isNotEmpty) _logoUrl = l;
              if (cov.isNotEmpty) _coverUrl = cov;
            });
          }
        }
      } catch (e) {
        debugPrint("Error fetching brand user info: $e");
      }

      // 1b. Also try /auth/restaurants to get all profile data from encoded bio
      try {
        final restResponse = await http.get(Uri.parse('${ApiConfig.baseUrl}/auth/restaurants'));
        if (restResponse.statusCode == 200) {
          final List<dynamic> restaurants = jsonDecode(restResponse.body);
          for (final r in restaurants) {
            final rName = (r['username'] ?? r['name'] ?? r['restaurantName'] ?? '').toString();
            if (rName.trim().toLowerCase() == widget.brandName.trim().toLowerCase()) {
              final rawRestBio = (r['bio'] ?? r['description'] ?? '').toString();
              final restParsed = _parseEncodedBio(rawRestBio);
              final rc = (r['category'] ?? restParsed['category'] ?? '').toString();
              final rw = (r['website'] ?? restParsed['website'] ?? '').toString();
              final rb = restParsed['bio'] ?? '';
              final rp = (r['phone'] ?? r['phoneNumber'] ?? '').toString();
              final rem = (r['email'] ?? restParsed['email'] ?? '').toString();
              final rl = (r['userPhoto'] ?? r['logo'] ?? '').toString();
              final rcov = (r['coverImage'] ?? r['shopCoverImage'] ?? r['cover'] ?? restParsed['cover'] ?? '').toString();
              if (mounted) {
                setState(() {
                  // Always apply parsed values — they're the source of truth from server
                  if (rb.isNotEmpty) _bio = rb;
                  if (rc.isNotEmpty) _category = rc;
                  if (rw.isNotEmpty) _website = rw;
                  if (rp.isNotEmpty) _phone = rp;
                  if (rem.isNotEmpty) _email = rem;
                  if (rl.isNotEmpty) _logoUrl = rl;
                  if (rcov.isNotEmpty) _coverUrl = rcov;
                });
              }
              break;
            }
          }
        }
      } catch (e) {
        debugPrint("Error fetching restaurants fallback: $e");
      }

      // 2. Load brand-specific saved profile values from SharedPreferences (takes precedence)
      // Only use brand-specific keys — generic keys belong to the logged-in user, not this brand
      final savedBio = prefs.getString('profile_bio_${widget.brandName}');
      final savedCat = prefs.getString('profile_category_${widget.brandName}');
      final savedCover = prefs.getString('profile_cover_${widget.brandName}');
      if (savedCover != null && savedCover.isNotEmpty && mounted) {
        setState(() {
          _coverUrl = savedCover;
        });
      }
      final savedPhone = prefs.getString('profile_phone_${widget.brandName}');
      final savedWeb = prefs.getString('profile_website_${widget.brandName}');
      final savedEmail = prefs.getString('profile_email_${widget.brandName}');
      final savedPhoto = prefs.getString('profile_photo_${widget.brandName}');

      if (mounted) {
        setState(() {
          if (savedBio != null && savedBio.isNotEmpty) _bio = savedBio;
          if (savedCat != null && savedCat.isNotEmpty) _category = savedCat;
          if (savedPhone != null && savedPhone.isNotEmpty) _phone = savedPhone;
          if (savedWeb != null && savedWeb.isNotEmpty) _website = savedWeb;
          if (savedEmail != null && savedEmail.isNotEmpty) _email = savedEmail;
          if (savedPhoto != null && savedPhoto.isNotEmpty) _logoUrl = savedPhoto;
        });
      }

      // 2. Fetch followers count and follow status
      if (_targetUserId != null) {
        // Fetch actual followers count from API
        try {
          final followersRes = await http.get(
            Uri.parse('${ApiConfig.baseUrl}/user/followers/$_targetUserId'),
            headers: {if (token != null) 'Authorization': 'Bearer $token'},
          );
          if (followersRes.statusCode == 200) {
            final List<dynamic> fList = jsonDecode(followersRes.body);
            if (mounted) {
              setState(() {
                _followersCount = fList.length;
              });
            }
          }
        } catch (e) {
          debugPrint("Error fetching followers list: $e");
        }

        // Apply local follow fallback if count is 0 and locally followed
        final savedFollowerCount = prefs.getInt('follower_count_${widget.brandName}') ?? 0;
        if (_followersCount < savedFollowerCount) {
          _followersCount = savedFollowerCount;
        }
        if (_followersCount == 0 && isFollowedLocally) {
          _followersCount = 1;
        }

        // Fetch follow status if logged-in user is different from this brand
        if (token != null && userName.trim().toLowerCase() != widget.brandName.trim().toLowerCase()) {
          try {
            final statusResponse = await http.get(
              Uri.parse('${ApiConfig.baseUrl}/auth/follow-status/$_targetUserId'),
              headers: {'Authorization': 'Bearer $token'},
            );

            if (statusResponse.statusCode == 200) {
              final statusData = jsonDecode(statusResponse.body);
              final isF = (statusData['following'] == true) || isFollowedLocally;
              await prefs.setBool('following_${widget.brandName}', isF);
              FeedPostFollowButton.globalFollowNotifier.value = {
                'username': widget.brandName,
                'isFollowing': isF,
              };
              int countVal = _followersCount;
              if (statusData['followersCount'] != null) {
                countVal = int.tryParse(statusData['followersCount'].toString()) ?? countVal;
              } else if (statusData['followers'] != null) {
                countVal = int.tryParse(statusData['followers'].toString()) ?? countVal;
              } else if (isF && countVal == 0) {
                countVal = 1;
              }

              if (mounted) {
                setState(() {
                  _isFollowing = isF;
                  _followersCount = countVal;
                });
              }
            }
          } catch (e) {
            debugPrint("Error fetching follow status: $e");
          }
        }
      }
    } catch (e) {
      debugPrint("Error initializing follow status: $e");
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _toggleFollow() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final userRole = prefs.getString('userRole') ?? 'user';
      final userName = prefs.getString('userName') ?? '';

      if (userRole == 'shopowner' && userName == widget.brandName) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Owners cannot follow their own restaurant."),
            backgroundColor: Colors.orangeAccent,
          ),
        );
        return;
      }
      final newFollow = !_isFollowing;
      await prefs.setBool('following_${widget.brandName}', newFollow);

      final countKey = 'follower_count_${widget.brandName}';
      final currentCount = prefs.getInt(countKey) ?? 0;
      if (newFollow) {
        await prefs.setInt(countKey, currentCount + 1 > 0 ? currentCount + 1 : 1);
      } else {
        await prefs.setInt(countKey, currentCount > 0 ? currentCount - 1 : 0);
      }

      FeedPostFollowButton.globalFollowNotifier.value = {
        'username': widget.brandName,
        'isFollowing': newFollow,
      };

      if (newFollow && widget.brandName.isNotEmpty) {
        final myUsername = prefs.getString('userName') ?? prefs.getString('username') ?? 'balt.user';
        final myPhoto = prefs.getString('userPhoto') ?? prefs.getString('profilePhoto') ?? '';
        NotificationStorage.createNotification(
          type: 'follow',
          fromUsername: myUsername,
          fromUserPhoto: myPhoto,
          toUsername: widget.brandName,
          message: 'started following your shop.',
        );
      }

      setState(() {
        _isFollowing = newFollow;
        if (_isFollowing) {
          _followersCount++;
        } else {
          _followersCount = (_followersCount > 0) ? _followersCount - 1 : 0;
        }
      });

      if (_targetUserId != null) {
        final token = prefs.getString('jwtToken') ?? prefs.getString('auth_token');
        if (token != null) {
          final url = newFollow
              ? '${ApiConfig.baseUrl}/auth/follow'
              : '${ApiConfig.baseUrl}/auth/unfollow';

          await http.post(
            Uri.parse(url),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode({'followingId': _targetUserId}),
          );
        }
      }
    } catch (e) {
      debugPrint("Error toggling follow: $e");
    }
  }

  Future<void> _handleMessageTap() async {
    final prefs = await SharedPreferences.getInstance();
    final myRole = prefs.getString('userRole') ?? 'user';

    // Rule 1: Customers CANNOT message other customers (Only Shops)
    if (myRole == 'user' && _targetUserRole == 'user') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Customers can only message registered Shops.'),
          behavior: SnackBarBehavior.floating,
          duration: Duration(seconds: 3),
        ),
      );
      return;
    }

    // Rule 2: Customer can ONLY message Shop IF they follow the shop!
    if (myRole == 'user' && !_isFollowing) {
      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          backgroundColor: const Color(0xFF22252B),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Row(
            children: [
              Icon(Icons.lock, color: Color(0xFFFFB800), size: 24),
              SizedBox(width: 8),
              Text('Follow Required', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
            ],
          ),
          content: Text(
            'You must follow ${widget.brandName} before you can send them a direct message.',
            style: const TextStyle(color: Colors.white70, fontSize: 14),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel', style: TextStyle(color: Colors.white38)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFE9610B),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              onPressed: () async {
                Navigator.pop(context);
                await _toggleFollow();
                if (_isFollowing && mounted) {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => DirectChatScreen(
                        targetUsername: widget.brandName,
                        targetUserPhoto: widget.brandLogo,
                        targetRole: _targetUserRole ?? 'shopowner',
                      ),
                    ),
                  );
                }
              },
              child: const Text('Follow & Message', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      );
      return;
    }

    // Allowed -> Open DirectChatScreen
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => DirectChatScreen(
          targetUsername: widget.brandName,
          targetUserPhoto: widget.brandLogo,
          targetRole: _targetUserRole ?? 'shopowner',
        ),
      ),
    );
  }



  void _showFollowListBottomSheet(String type, int targetId) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (BuildContext context) {
        return Container(
          height: MediaQuery.of(context).size.height * 0.7,
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(
            children: [
              Container(
                margin: const EdgeInsets.symmetric(vertical: 12),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.black12,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Text(
                  type == 'followers' ? 'Followers' : 'Following',
                  style: const TextStyle(
                    color: Colors.black,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const Divider(color: Colors.black12),
              Expanded(
                child: FutureBuilder<List<dynamic>>(
                  future: () async {
                    List<dynamic> list = [];
                    try {
                      final prefs = await SharedPreferences.getInstance();
                      final token = prefs.getString('jwtToken') ?? prefs.getString('auth_token');
                      if (token != null) {
                        final response = await http.get(
                          Uri.parse('${ApiConfig.baseUrl}/user/$type/$targetId'),
                          headers: {'Authorization': 'Bearer $token'},
                        );

                        if (response.statusCode == 200) {
                          list = jsonDecode(response.body) as List<dynamic>;
                        }
                      }
                      if (type == 'followers' && list.isEmpty && _isFollowing) {
                        final myName = prefs.getString('userName') ?? 'You';
                        final myPhoto = prefs.getString('userPhoto') ?? '';
                        list = [
                          {
                            'username': myName,
                            'bio': 'Following ${widget.brandName}',
                            'userPhoto': myPhoto,
                          }
                        ];
                      }
                    } catch (e) {
                      debugPrint("Error fetching follow list: $e");
                    }
                    return list;
                  }(),
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator(color: Color(0xFFE9610B)));
                    }
                    if (snapshot.hasError || !snapshot.hasData || snapshot.data!.isEmpty) {
                      return Center(
                        child: Text(
                          type == 'followers' ? 'No followers yet' : 'Not following anyone yet',
                          style: const TextStyle(color: Colors.black54, fontSize: 16),
                        ),
                      );
                    }
                    final list = snapshot.data!;
                    return ListView.builder(
                      physics: const BouncingScrollPhysics(),
                      itemCount: list.length,
                      itemBuilder: (context, index) {
                        final item = list[index];
                        final username = (item['username'] ?? 'User').toString();
                        final bio = (item['bio'] ?? 'Welcome to my profile!').toString();
                        final rawPhoto = (item['userPhoto'] ?? item['photoUrl'] ?? item['avatar'] ?? item['profilePhoto'] ?? '').toString().trim();
                        String resolvedPhoto = rawPhoto;
                        if (resolvedPhoto.isNotEmpty && !resolvedPhoto.startsWith('http') && !File(resolvedPhoto).existsSync()) {
                          resolvedPhoto = 'https://firebasestorage.googleapis.com/v0/b/${ApiConfig.storageBucket}/o/profile_photos%2F$resolvedPhoto';
                        }
                        final bool hasNetworkPhoto = resolvedPhoto.startsWith('http') && !resolvedPhoto.contains('photo-1568901346375');
                        final bool hasLocalPhoto = resolvedPhoto.isNotEmpty && !resolvedPhoto.startsWith('http') && File(resolvedPhoto).existsSync();

                        return ListTile(
                          leading: ClipRRect(
                            borderRadius: BorderRadius.circular(22),
                            child: Container(
                              width: 44,
                              height: 44,
                              color: const Color(0xFFF1F5F9),
                              child: () {
                                if (hasNetworkPhoto) {
                                  return CachedNetworkImage(
                                    imageUrl: resolvedPhoto,
                                    fit: BoxFit.cover,
                                    placeholder: (_, __) => Image.asset(
                                      'assets/icons/avatar_placeholder.png',
                                      fit: BoxFit.cover,
                                    ),
                                    errorWidget: (_, __, ___) => Image.asset(
                                      'assets/icons/avatar_placeholder.png',
                                      fit: BoxFit.cover,
                                    ),
                                  );
                                }
                                if (hasLocalPhoto) {
                                  return Image.file(
                                    File(resolvedPhoto),
                                    fit: BoxFit.cover,
                                  );
                                }
                                return Image.asset(
                                  'assets/icons/avatar_placeholder.png',
                                  fit: BoxFit.cover,
                                );
                              }(),
                            ),
                          ),
                          title: Text(
                            username,
                            style: const TextStyle(color: Colors.black, fontWeight: FontWeight.bold),
                          ),
                          subtitle: Text(
                            bio,
                            style: const TextStyle(color: Colors.black54),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: GestureDetector(
                            onTap: () {
                              Navigator.pop(context);
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => DirectChatScreen(
                                    targetUsername: username,
                                    targetUserPhoto: resolvedPhoto,
                                    targetRole: (item['role'] ?? 'user').toString(),
                                  ),
                                ),
                              );
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF5F5F5),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: Colors.black12),
                              ),
                              child: const Text(
                                'Message',
                                style: TextStyle(color: Colors.black87, fontSize: 12, fontWeight: FontWeight.bold),
                              ),
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _launchUrl(String urlString) async {
    if (urlString.trim().isEmpty) return;
    String target = urlString.trim();
    if (!target.startsWith('http://') && !target.startsWith('https://')) {
      target = 'https://$target';
    }
    try {
      if (mounted) {
        await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => InAppWebViewScreen(
              url: target,
              title: widget.brandName.isNotEmpty ? widget.brandName : target,
            ),
          ),
        );
        return;
      }
      final uri = Uri.parse(target);
      await launchUrl(
        uri,
        mode: LaunchMode.inAppWebView,
        webViewConfiguration: const WebViewConfiguration(
          enableJavaScript: true,
          enableDomStorage: true,
        ),
      );
    } catch (e) {
      debugPrint("Error launching url $urlString: $e");
    }
  }

  Future<void> _launchPhone(String phone) async {
    if (phone.trim().isEmpty) return;
    try {
      final clean = phone.replaceAll(RegExp(r'[^0-9+]'), '');
      final uri = Uri.parse('tel:$clean');
      bool launched = false;
      try {
        launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
      } catch (_) {}
      if (!launched) {
        await launchUrl(uri);
      }
    } catch (e) {
      debugPrint("Error launching phone $phone: $e");
    }
  }

  Future<void> _launchEmail(String email) async {
    if (email.trim().isEmpty) return;
    try {
      final uri = Uri.parse('mailto:${email.trim()}');
      bool launched = false;
      try {
        launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
      } catch (_) {}
      if (!launched) {
        await launchUrl(uri);
      }
    } catch (e) {
      debugPrint("Error launching email $email: $e");
    }
  }

  Future<void> _openInMaps() async {
    String rawDest = '';
    if (_address.trim().isNotEmpty) {
      final cleanAddr = _address.trim();
      final cleanLoc = _location.trim();
      if (cleanLoc.isNotEmpty && !cleanAddr.toLowerCase().contains(cleanLoc.toLowerCase())) {
        rawDest = '$cleanAddr, $cleanLoc';
      } else {
        rawDest = cleanAddr;
      }
    } else if (_location.trim().isNotEmpty) {
      rawDest = _location.trim();
    } else {
      rawDest = widget.brandName.trim();
    }

    if (!mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ShopDirectionsMapScreen(
          shopName: widget.brandName,
          address: rawDest,
          shopLat: _latitude,
          shopLng: _longitude,
        ),
      ),
    );
  }

  Future<void> _shareShop() async {
    try {
      final shareText = 'Check out ${widget.brandName}!\n'
          '${_category.isNotEmpty ? "$_category\n" : ""}'
          '${_address.isNotEmpty ? "$_address\n" : ""}'
          '${_website.isNotEmpty ? "$_website\n" : ""}'
          'https://reels.cabera.com/shop/${_targetUserId ?? widget.brandName}';
      await Share.share(shareText);
    } catch (e) {
      debugPrint("Error sharing shop: $e");
    }
  }

  Widget _buildInfoCard({
    required String title,
    required IconData icon,
    required Widget child,
    Widget? action,
  }) {
    return Container(
      padding: const EdgeInsets.all(16.0),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.black12.withOpacity(0.08)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.02),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: const Color(0xFFE9610B)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: Colors.black,
                  ),
                ),
              ),
              if (action != null) action,
            ],
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }

  Widget _buildContactRow({
    required IconData icon,
    required String label,
    required String actionTitle,
    required VoidCallback onTap,
  }) {
    return Row(
      children: [
        Icon(icon, size: 18, color: Colors.black54),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            label,
            style: const TextStyle(fontSize: 14, color: Colors.black87),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        GestureDetector(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xFFE9610B).withOpacity(0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              actionTitle,
              style: const TextStyle(
                color: Color(0xFFE9610B),
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildQuickAction(IconData icon, String label, VoidCallback onTap) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: const Color(0xFFF9FAFB),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Colors.black12.withOpacity(0.08)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 18, color: const Color(0xFFE9610B)),
              const SizedBox(height: 3),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: Colors.black87,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Map<String, dynamic>> _parseWeeklySchedule(String raw) {
    const days = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
    final defaultMap = {
      'Monday': '10:00 AM – 12:00 AM',
      'Tuesday': '11:00 AM – 9:00 PM',
      'Wednesday': '10:00 AM – 10:00 PM',
      'Thursday': '10:00 AM – 10:00 PM',
      'Friday': '10:00 AM – 11:00 PM',
      'Saturday': '9:00 AM – 11:00 PM',
      'Sunday': 'Closed',
    };

    if (raw.trim().isEmpty) {
      return days.map((d) => {
        'day': d,
        'hours': defaultMap[d] ?? '10:00 AM – 11:00 PM',
        'isClosed': (defaultMap[d] ?? '').toLowerCase() == 'closed',
      }).toList();
    }

    // Check if JSON
    if (raw.trim().startsWith('{') && raw.trim().endsWith('}')) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          return days.map((d) {
            final val = (decoded[d] ?? decoded[d.toLowerCase()] ?? decoded[d.substring(0, 3)])?.toString() ?? 'Closed';
            return {
              'day': d,
              'hours': val,
              'isClosed': val.toLowerCase().contains('closed'),
            };
          }).toList();
        }
      } catch (_) {}
    }

    // Check if multi-line formatted (e.g. Monday: 10:00 AM – 12:00 AM)
    final lines = raw.split(RegExp(r'[\r\n]+')).map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
    final scheduleMap = <String, String>{};

    for (final line in lines) {
      for (final day in days) {
        final prefix = RegExp('^${day}[:\\-\\s]+', caseSensitive: false);
        if (prefix.hasMatch(line)) {
          final hours = line.replaceFirst(prefix, '').trim();
          scheduleMap[day] = hours.isNotEmpty ? hours : 'Closed';
          break;
        }
      }
    }

    if (scheduleMap.isNotEmpty) {
      return days.map((d) {
        final val = scheduleMap[d] ?? 'Closed';
        return {
          'day': d,
          'hours': val,
          'isClosed': val.toLowerCase().contains('closed'),
        };
      }).toList();
    }

    // Legacy single line (e.g., "Mon - Sun: 10:00 AM - 11:00 PM" or "10:00 AM - 11:00 PM")
    String singleHours = raw.trim();
    final colonIdx = singleHours.indexOf(':');
    if (colonIdx > 0 && colonIdx < 15 && singleHours.toLowerCase().contains('mon')) {
      singleHours = singleHours.substring(colonIdx + 1).trim();
    }

    return days.map((d) => {
      'day': d,
      'hours': singleHours.isNotEmpty ? singleHours : '10:00 AM – 11:00 PM',
      'isClosed': singleHours.toLowerCase().contains('closed'),
    }).toList();
  }

  bool _computeIsShopOpen() {
    if (_shopStatus.toLowerCase() == 'suspended' ||
        _shopStatus.toLowerCase() == 'closed' ||
        _shopStatus.toLowerCase() == 'deactivated') {
      return false;
    }
    final weekly = _parseWeeklySchedule(_openingHours);
    final weekday = DateTime.now().weekday; // 1 = Monday, 7 = Sunday
    const days = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
    final todayName = days[(weekday - 1).clamp(0, 6)];
    Map<String, dynamic>? todayEntry;
    for (final e in weekly) {
      if ((e['day'] ?? '').toString().toLowerCase() == todayName.toLowerCase()) {
        todayEntry = e;
        break;
      }
    }
    if (todayEntry != null && todayEntry['isClosed'] == true) {
      return false;
    }
    return true;
  }

  Widget _buildAboutTab() {
    final bool isOpen = _computeIsShopOpen();
    return ListView(
      physics: const ClampingScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 16.0),
      children: [
        // 1. Business Bio Card
        _buildInfoCard(
          title: 'About the Business',
          icon: Icons.info_outline_rounded,
          child: Text(
            _bio.isNotEmpty ? _bio : 'Welcome to ${widget.brandName}! Explore our posts and reels to see our latest deals, products, and updates.',
            style: const TextStyle(fontSize: 14, color: Colors.black87, height: 1.4),
          ),
        ),
        const SizedBox(height: 14),

        // 2. Location & Address Card
        _buildInfoCard(
          title: 'Location & Address',
          icon: Icons.location_on_outlined,
          action: (_address.isNotEmpty || _location.isNotEmpty)
              ? GestureDetector(
                  onTap: _openInMaps,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE9610B).withOpacity(0.1),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.directions, size: 14, color: Color(0xFFE9610B)),
                        SizedBox(width: 4),
                        Text(
                          'Directions',
                          style: TextStyle(
                            color: Color(0xFFE9610B),
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _address.isNotEmpty ? _address : (_location.isNotEmpty ? _location : 'Address available upon request'),
                style: const TextStyle(fontSize: 14, color: Colors.black87, fontWeight: FontWeight.w500),
              ),
              if (_location.isNotEmpty &&
                  _address.isNotEmpty &&
                  _location.trim().toLowerCase() != _address.trim().toLowerCase()) ...[
                const SizedBox(height: 4),
                Text(_location, style: const TextStyle(fontSize: 13, color: Colors.black54)),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 3. Opening Hours Card (Weekly Day-by-Day Schedule)
        _buildInfoCard(
          title: 'Business Hours',
          icon: Icons.access_time_rounded,
          child: Builder(
            builder: (context) {
              final weeklySchedule = _parseWeeklySchedule(_openingHours);
              final weekday = DateTime.now().weekday; // 1 = Monday, 7 = Sunday
              const days = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
              final todayName = days[(weekday - 1).clamp(0, 6)];

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: isOpen ? const Color(0xFF10B981) : const Color(0xFFEF4444),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        isOpen ? 'Currently Open' : 'Currently Closed',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: isOpen ? const Color(0xFF10B981) : const Color(0xFFEF4444),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  // Day-by-Day Schedule Container
                  Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    child: Column(
                      children: weeklySchedule.map((item) {
                        final String day = item['day'] ?? '';
                        final String hours = item['hours'] ?? '';
                        final bool isClosed = item['isClosed'] == true;
                        final bool isToday = day.toLowerCase() == todayName.toLowerCase();

                        return Container(
                          margin: const EdgeInsets.symmetric(vertical: 2.5),
                          padding: isToday
                              ? const EdgeInsets.symmetric(horizontal: 8, vertical: 6)
                              : const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                          decoration: isToday
                              ? BoxDecoration(
                                  color: const Color(0xFFE9610B).withOpacity(0.09),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: const Color(0xFFE9610B).withOpacity(0.2)),
                                )
                              : null,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    day,
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: isToday ? FontWeight.bold : FontWeight.w600,
                                      color: isToday ? const Color(0xFFE9610B) : const Color(0xFF334155),
                                    ),
                                  ),
                                  if (isToday) ...[
                                    const SizedBox(width: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFE9610B),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: const Text(
                                        'Today',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 9,
                                          fontWeight: FontWeight.bold,
                                          letterSpacing: 0.2,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              Text(
                                hours,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: isToday ? FontWeight.bold : FontWeight.normal,
                                  color: isClosed
                                      ? const Color(0xFFEF4444)
                                      : (isToday ? const Color(0xFF0F172A) : const Color(0xFF64748B)),
                                ),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        const SizedBox(height: 14),

        // 4. Contact Information Card
        _buildInfoCard(
          title: 'Contact Information',
          icon: Icons.contact_phone_outlined,
          child: Column(
            children: [
              if (_phone.isNotEmpty) ...[
                _buildContactRow(
                  icon: Icons.phone_outlined,
                  label: _phone,
                  actionTitle: 'Call',
                  onTap: () => _launchPhone(_phone),
                ),
                if (_email.isNotEmpty || _website.isNotEmpty) const Divider(height: 18),
              ],
              if (_email.isNotEmpty) ...[
                _buildContactRow(
                  icon: Icons.email_outlined,
                  label: _email,
                  actionTitle: 'Email',
                  onTap: () => _launchEmail(_email),
                ),
                if (_website.isNotEmpty) const Divider(height: 18),
              ],
              if (_website.isNotEmpty) ...[
                _buildContactRow(
                  icon: Icons.language_rounded,
                  label: _website,
                  actionTitle: 'Visit',
                  onTap: () => _launchUrl(_website),
                ),
              ],
              if (_phone.isEmpty && _email.isEmpty && _website.isEmpty)
                const Text('Contact details not provided yet.', style: TextStyle(fontSize: 13, color: Colors.black54)),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 5. Verification & Details Card
        _buildInfoCard(
          title: 'Shop Verification',
          icon: Icons.verified_user_outlined,
          child: Row(
            children: [
              Icon(
                _isVerified ? Icons.verified : Icons.storefront_rounded,
                color: _isVerified ? const Color(0xFF1D9BF0) : Colors.black45,
                size: 28,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _isVerified ? 'Verified Business Partner' : 'Registered Merchant',
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.black87),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Account status: ${_shopStatus.toUpperCase()}',
                      style: const TextStyle(fontSize: 12, color: Colors.black54),
                    ),
                    if (_createdAt.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        'Member since: ${_createdAt.split("T").first}',
                        style: const TextStyle(fontSize: 12, color: Colors.black45),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 36),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    // Safety: always parse bio to strip any encoded markers
    final String rawDisplayBio = _bio.isNotEmpty ? _bio : widget.bio;
    final displayParsed = _parseEncodedBio(rawDisplayBio);
    final displayBio = displayParsed['bio'] ?? rawDisplayBio;
    final displayCat = _category.isNotEmpty ? _category : (displayParsed['category'] ?? widget.category);
    final displayLogo = _logoUrl.isNotEmpty ? _logoUrl : widget.brandLogo;
    final displayCover = _coverUrl.isNotEmpty ? _coverUrl : (displayParsed['cover'] ?? widget.coverImage);
    final bool isOpen = _computeIsShopOpen();

    return Scaffold(
      backgroundColor: Colors.white,
      body: RefreshIndicator(
        color: const Color(0xFFE9610B),
        onRefresh: () async {
          await Future.wait([
            _fetchBrandMedia(isUserRefresh: true),
            _initializeFollowStatus(),
          ]);
        },
        child: NestedScrollView(
          controller: _nestedScrollController,
          physics: const ClampingScrollPhysics(),
        headerSliverBuilder: (context, innerBoxIsScrolled) {
          return [
            // 1. Pinned Top Header Bar over Cover Banner (Stops and pins on scroll)
            SliverPersistentHeader(
              pinned: true,
              delegate: _BrandHeaderDelegate(
                topPadding: MediaQuery.of(context).padding.top,
                brandName: widget.brandName,
                isVerified: _isVerified,
                displayCover: displayCover,
                displayLogo: displayLogo,
                postsCount: _userPosts.isNotEmpty ? _userPosts.length : _postsCount,
                reelsCount: _userReels.isNotEmpty ? _userReels.length : _reelsCount,
                totalSwipes: _totalSwipes,
                followersCount: _followersCount,
                showBackButton: widget.showBackButton,
                onLogout: widget.onLogout,
                onBack: () => Navigator.pop(context),
                onShare: _shareShop,
                onTapFollowers: () {
                  if (_targetUserId != null) {
                    _showFollowListBottomSheet('followers', _targetUserId!);
                  }
                },
              ),
            ),

            // 2. Profile Details & Stats Container
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 8),

                    // Shop Name + Verified Badge
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            widget.brandName,
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: Colors.black,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (_isVerified) ...[
                          const SizedBox(width: 6),
                          const Icon(Icons.verified, color: Color(0xFF1D9BF0), size: 19),
                        ],
                      ],
                    ),
                        const SizedBox(height: 2),

                        // Username Handle
                        Text(
                          '@${widget.brandName.toLowerCase().replaceAll(' ', '')}',
                          style: const TextStyle(
                            fontSize: 13,
                            color: Colors.black45,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 8),

                        // Category Chip & Business Status Row
                        Row(
                          children: [
                            if (displayCat.isNotEmpty) ...[
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF3F4F6),
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.restaurant_menu, size: 13, color: Colors.black54),
                                    const SizedBox(width: 4),
                                    Text(
                                      displayCat,
                                      style: const TextStyle(fontSize: 12, color: Colors.black87, fontWeight: FontWeight.w600),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                            ],
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: isOpen ? const Color(0xFF10B981).withOpacity(0.12) : const Color(0xFFEF4444).withOpacity(0.1),
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 7,
                                    height: 7,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: isOpen ? const Color(0xFF10B981) : const Color(0xFFEF4444),
                                    ),
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    isOpen ? 'Open Now' : 'Closed',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                      color: isOpen ? const Color(0xFF10B981) : const Color(0xFFEF4444),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),

                        // Bio / Description
                        if (displayBio.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Text(
                            displayBio,
                            style: const TextStyle(
                              fontSize: 14,
                              color: Colors.black87,
                              height: 1.35,
                            ),
                          ),
                        ],

                        // Location / Address Row
                        if (_address.isNotEmpty || _location.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          GestureDetector(
                            onTap: _openInMaps,
                            child: Row(
                              children: [
                                const Icon(Icons.location_on_outlined, size: 16, color: Color(0xFFE9610B)),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    _address.isNotEmpty ? _address : _location,
                                    style: const TextStyle(fontSize: 13, color: Colors.black54),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const Icon(Icons.arrow_forward_ios, size: 11, color: Colors.black38),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 12),

                        // Shop Swipe Dashboard Card (Total Swipes, Reel Swipes, Post Swipes)
                        GestureDetector(
                          onTap: _showShopSwipedUsersSheet,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: const Color(0xFFE2E8F0)),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    children: [
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          const Icon(Icons.swipe_vertical_rounded, size: 16, color: Color(0xFFE9610B)),
                                          const SizedBox(width: 5),
                                          Text(
                                            '$_totalSwipes',
                                            style: const TextStyle(
                                              fontSize: 16,
                                              fontWeight: FontWeight.w800,
                                              color: Color(0xFF0F172A),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 2),
                                      const Text(
                                        'Total Swipes',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: Color(0xFF64748B),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Container(width: 1, height: 28, color: const Color(0xFFE2E8F0)),
                                Expanded(
                                  child: Column(
                                    children: [
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          const Icon(Icons.videocam_rounded, size: 16, color: Color(0xFF10B981)),
                                          const SizedBox(width: 5),
                                          Text(
                                            '$_reelSwipes',
                                            style: const TextStyle(
                                              fontSize: 16,
                                              fontWeight: FontWeight.w800,
                                              color: Color(0xFF0F172A),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 2),
                                      const Text(
                                        'Reel Swipes',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: Color(0xFF64748B),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Container(width: 1, height: 28, color: const Color(0xFFE2E8F0)),
                                Expanded(
                                  child: Column(
                                    children: [
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          const Icon(Icons.grid_on_rounded, size: 15, color: Color(0xFF3B82F6)),
                                          const SizedBox(width: 5),
                                          Text(
                                            '$_postSwipes',
                                            style: const TextStyle(
                                              fontSize: 16,
                                              fontWeight: FontWeight.w800,
                                              color: Color(0xFF0F172A),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 2),
                                      const Text(
                                        'Post Swipes',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: Color(0xFF64748B),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),

                        // Follow and Message Buttons OR Edit Profile for Owner
                        if (_isOwner && !widget.showBackButton)
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton.icon(
                              onPressed: widget.onEditProfile,
                              icon: const Icon(Icons.edit, size: 16, color: Colors.white),
                              label: const Text(
                                'Edit Profile',
                                style: TextStyle(
                                  fontSize: 14,
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFFE9610B),
                                padding: const EdgeInsets.symmetric(vertical: 12),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                elevation: 0,
                              ),
                            ),
                          )
                        else
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: _isLoading ? null : _toggleFollow,
                                  style: OutlinedButton.styleFrom(
                                    side: BorderSide(
                                      color: _isFollowing ? Colors.black12 : const Color(0xFFE9610B),
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    padding: const EdgeInsets.symmetric(vertical: 11),
                                    backgroundColor: _isFollowing ? Colors.white : const Color(0xFFE9610B),
                                  ),
                                  child: _isLoading
                                      ? const SizedBox(
                                          height: 18,
                                          width: 18,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            valueColor: AlwaysStoppedAnimation<Color>(Colors.grey),
                                          ),
                                        )
                                      : Row(
                                          mainAxisAlignment: MainAxisAlignment.center,
                                          children: [
                                            Icon(
                                              _isFollowing ? Icons.check_rounded : Icons.person_add_rounded,
                                              size: 16,
                                              color: _isFollowing ? Colors.black87 : Colors.white,
                                            ),
                                            const SizedBox(width: 6),
                                            Text(
                                              _isFollowing ? 'Following' : 'Follow',
                                              style: TextStyle(
                                                color: _isFollowing ? Colors.black87 : Colors.white,
                                                fontWeight: FontWeight.bold,
                                                fontSize: 14,
                                              ),
                                            ),
                                          ],
                                        ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: _handleMessageTap,
                                  style: OutlinedButton.styleFrom(
                                    side: const BorderSide(color: Colors.black12),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    padding: const EdgeInsets.symmetric(vertical: 11),
                                    backgroundColor: const Color(0xFFF9FAFB),
                                  ),
                                  child: const Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(Icons.chat_bubble_outline_rounded, size: 16, color: Colors.black87),
                                      SizedBox(width: 6),
                                      Text(
                                        'Message',
                                        style: TextStyle(
                                          color: Colors.black87,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 14,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        const SizedBox(height: 10),

                        // Quick Action Bar (Call, Website, Directions, Share)
                        Row(
                          children: [
                            if (_phone.isNotEmpty) ...[
                              _buildQuickAction(Icons.phone_outlined, 'Call', () => _launchPhone(_phone)),
                              const SizedBox(width: 8),
                            ],
                            if (_website.isNotEmpty) ...[
                              _buildQuickAction(Icons.public, 'Website', () => _launchUrl(_website)),
                              const SizedBox(width: 8),
                            ],
                            if (_address.isNotEmpty || _location.isNotEmpty) ...[
                              _buildQuickAction(Icons.directions_outlined, 'Directions', _openInMaps),
                              const SizedBox(width: 8),
                            ],
                            _buildQuickAction(Icons.share_outlined, 'Share Shop', _shareShop),
                          ],
                        ),
                        const SizedBox(height: 14),
                      ],
                    ),
                  ),
                ),

            // 3. Instagram-style 3 Tabs: Posts, Reels, About (Pins below header on scroll)
            SliverPersistentHeader(
              pinned: true,
              delegate: _SliverTabBarDelegate(
                TabBar(
                  controller: _tabController,
                  isScrollable: false,
                  indicatorColor: const Color(0xFFE9610B),
                  indicatorWeight: 2.5,
                  labelColor: const Color(0xFFE9610B),
                  unselectedLabelColor: Colors.black54,
                  labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.normal, fontSize: 13),
                  tabs: [
                    Tab(
                      icon: const Icon(Icons.grid_on_rounded, size: 20),
                      text: 'Posts (${_userPosts.length})',
                    ),
                    Tab(
                      icon: const ReelTabIcon(color: Colors.black87, size: 20),
                      text: 'Reels (${_userReels.length})',
                    ),
                    const Tab(
                      icon: Icon(Icons.storefront_outlined, size: 20),
                      text: 'About',
                    ),
                  ],
                ),
              ),
            ),
          ];
        },
        body: Builder(
          builder: (nestedContext) {
            _innerScrollController = PrimaryScrollController.maybeOf(nestedContext);
            final displayReels = _userReels;
            final displayPosts = _userPosts;

            return TabBarView(
              controller: _tabController,
              children: [
                // Tab 0: Photo Posts Only
                _buildMediaGrid(
                  displayPosts,
                  isReelTab: false,
                ),
                // Tab 1: Reels Only (Videos)
                _buildMediaGrid(
                  displayReels,
                  isReelTab: true,
                ),
                // Tab 2: Complete Business Information (About)
                _buildAboutTab(),
              ],
            );
          },
        ),
      ),
      ),
    );
  }

  String _resolveMediaThumbnail(Map<String, dynamic> item) {
    final candidates = [
      item['localImagePath'],
      item['coverPath'],
      item['customCoverPath'],
      item['coverImagePath'],
      item['coverUrl'],
      item['imageUrl'],
      item['thumbnailUrl'],
      item['thumbnail'],
      item['productImage'],
      item['dealImage'],
      item['mediaPath'],
    ];
    for (final c in candidates) {
      if (c != null && c.toString().trim().isNotEmpty) {
        final str = c.toString().trim();
        final clean = str.startsWith('file://') ? str.replaceFirst('file://', '') : str;
        if (clean.startsWith('http') || File(clean).existsSync()) {
          final lower = clean.toLowerCase().split('?').first;
          if (lower.endsWith('.jpg') || lower.endsWith('.jpeg') || lower.endsWith('.png') || lower.endsWith('.webp') || lower.contains('cloudinary') || lower.contains('unsplash') || lower.contains('firebasestorage') || (!lower.endsWith('.mp4') && !lower.endsWith('.mov'))) {
            return clean;
          }
        }
      }
    }
    if (item['videoClips'] is List && (item['videoClips'] as List).isNotEmpty) {
      for (final clip in (item['videoClips'] as List)) {
        if (clip is Map) {
          final cp = (clip['localImagePath'] ?? clip['coverPath'] ?? clip['customCoverPath'] ?? clip['mediaPath'] ?? clip['path'] ?? clip['imagePath'] ?? clip['mockUrl'])?.toString().trim() ?? '';
          final clean = cp.startsWith('file://') ? cp.replaceFirst('file://', '') : cp;
          if (clean.isNotEmpty && (clean.startsWith('http') || File(clean).existsSync())) {
            final lower = clean.toLowerCase().split('?').first;
            if (lower.endsWith('.jpg') || lower.endsWith('.jpeg') || lower.endsWith('.png') || lower.endsWith('.webp')) {
              return clean;
            }
          }
        }
      }
    }
    return '';
  }

  bool _computeContentOverflows({
    required int itemCount,
    required double viewportHeight,
    required double viewportWidth,
  }) {
    if (itemCount <= 0) return false;
    if (viewportHeight <= 0 || !viewportHeight.isFinite) return false;

    // Grid layout parameters matching _buildMediaGrid:
    // padding: EdgeInsets.all(2.0)
    // crossAxisCount: 3
    // crossAxisSpacing: 2.0
    // mainAxisSpacing: 2.0
    // childAspectRatio: 1.0
    const double paddingHorizontal = 4.0; // 2.0 left + 2.0 right
    const double paddingVertical = 4.0; // 2.0 top + 2.0 bottom
    const double crossAxisSpacing = 2.0;
    const double mainAxisSpacing = 2.0;
    const int crossAxisCount = 3;
    const double childAspectRatio = 1.0;

    final double availableWidth = viewportWidth > 0 ? viewportWidth : 360.0;
    final double totalSpacingH = (crossAxisCount - 1) * crossAxisSpacing;
    final double totalItemWidth = (availableWidth - paddingHorizontal - totalSpacingH);
    final double itemWidth = totalItemWidth > 0 ? (totalItemWidth / crossAxisCount) : 0.0;
    final double itemHeight = itemWidth / childAspectRatio;

    final int rowCount = (itemCount / crossAxisCount).ceil();
    if (rowCount <= 0) return false;

    final double totalContentHeight = paddingVertical + (rowCount * itemHeight) + ((rowCount - 1) * mainAxisSpacing);
    return totalContentHeight > (viewportHeight + 1.0);
  }

  Widget _buildMediaGrid(List<Map<String, dynamic>> mediaList, {required bool isReelTab}) {
    if (_isLoadingMedia && mediaList.isEmpty) {
      return const Center(child: CircularProgressIndicator(color: Color(0xFFE9610B)));
    }

    if (_hasMediaError && mediaList.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 48.0, horizontal: 24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.red.withOpacity(0.06),
                  border: Border.all(color: Colors.red.withOpacity(0.2), width: 1.5),
                ),
                child: const Icon(
                  Icons.wifi_off_rounded,
                  color: Color(0xFFE9610B),
                  size: 34,
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Couldn\'t load reels',
                style: TextStyle(color: Colors.black87, fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              Text(
                _mediaErrorMessage.isNotEmpty ? _mediaErrorMessage : 'Please check your connection and try again.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.black54, fontSize: 13),
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: () {
                  setState(() {
                    _hasMediaError = false;
                    _isLoadingMedia = true;
                  });
                  _fetchBrandMedia();
                },
                icon: const Icon(Icons.refresh, size: 18, color: Colors.white),
                label: const Text('Retry', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFE9610B),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (mediaList.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 8.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.black.withOpacity(0.04),
                  border: Border.all(color: Colors.black12, width: 1.5),
                ),
                child: Icon(
                  isReelTab ? Icons.videocam_outlined : Icons.grid_on_rounded,
                  color: const Color(0xFFE9610B),
                  size: 26,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                isReelTab ? 'No Reels shared yet' : 'No Posts shared yet',
                style: const TextStyle(color: Colors.black87, fontSize: 15, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              Text(
                isReelTab
                    ? (_isOwner ? 'When you share video reels, they will appear here.' : 'When ${widget.brandName} shares reels, they will appear here.')
                    : (_isOwner ? 'When you share posts, they will appear here.' : 'When ${widget.brandName} shares posts, they will appear here.'),
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.black54, fontSize: 12),
              ),
              if (_isOwner) ...[
                const SizedBox(height: 10),
                ElevatedButton.icon(
                  onPressed: () {
                    if (isReelTab && widget.onCreateMedia != null) {
                      widget.onCreateMedia!();
                    } else {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => NewMediaScreen(initialMode: isReelTab ? 'REEL' : 'POST'),
                        ),
                      );
                    }
                  },
                  icon: Icon(isReelTab ? Icons.videocam : Icons.add_photo_alternate, size: 16, color: Colors.white),
                  label: Text(
                    isReelTab ? 'Create Reel' : 'Create Post',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFE9610B),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                    elevation: 0,
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final mediaQuery = MediaQuery.of(context);
        final double screenHeight = mediaQuery.size.height;
        final double topPadding = mediaQuery.padding.top;
        final double bottomPadding = mediaQuery.padding.bottom;
        // Pinned top header has minExtent = kToolbarHeight + topPadding
        // Pinned TabBar with text and icon has height = 72.0
        final double pinnedAreaHeight = kToolbarHeight + topPadding + 72.0;
        final double availableViewportHeight = screenHeight - pinnedAreaHeight - bottomPadding;
        final double availableViewportWidth = constraints.maxWidth > 0 ? constraints.maxWidth : mediaQuery.size.width;

        final bool overflows = _computeContentOverflows(
          itemCount: mediaList.length,
          viewportHeight: availableViewportHeight,
          viewportWidth: availableViewportWidth,
        );

        final ScrollPhysics gridPhysics = overflows
            ? const ClampingScrollPhysics()
            : const NeverScrollableScrollPhysics();

        final ScrollController? gridController = overflows
            ? null
            : (isReelTab ? _reelsNonScrollController : _postsNonScrollController);

        return GridView.builder(
          key: ValueKey<String>('grid_${isReelTab ? "reels" : "posts"}_${overflows ? "scroll" : "locked"}'),
          controller: gridController,
          primary: overflows ? null : false,
          physics: gridPhysics,
          padding: const EdgeInsets.all(2.0),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            crossAxisSpacing: 2.0,
            mainAxisSpacing: 2.0,
            childAspectRatio: 1.0,
          ),
          itemCount: mediaList.length,
          itemBuilder: (context, index) {
            final item = mediaList[index];
            final String rawImageUrl = _resolveMediaThumbnail(item);
            final String rawVideoUrl = (item['videoUrl'] ?? item['dealVideo'] ?? item['mediaUrl'] ?? item['localVideoPath'] ?? '').toString().trim();
            final bool isVideo = isReelTab && item['type'] == 'REEL' && rawVideoUrl.isNotEmpty && !rawVideoUrl.endsWith('.jpg') && !rawVideoUrl.endsWith('.jpeg') && !rawVideoUrl.endsWith('.png');

            final cleanImg = rawImageUrl.startsWith('file://') ? rawImageUrl.replaceFirst('file://', '') : rawImageUrl;
            final bool isHttpImg = cleanImg.startsWith('http');
            final bool isLocalImg = cleanImg.isNotEmpty && !isHttpImg && File(cleanImg).existsSync();

            Widget thumbnailWidget;
            if (isHttpImg) {
              thumbnailWidget = CachedNetworkImage(
                imageUrl: cleanImg,
                fit: BoxFit.cover,
                placeholder: (_, __) => const ProfileThumbnailPlaceholder(),
                errorWidget: (_, __, ___) {
                  if (rawVideoUrl.isNotEmpty) {
                    return VideoThumbnailTile(
                      videoUrl: rawVideoUrl,
                      fallbackImageUrl: cleanImg,
                    );
                  }
                  return const ProfileThumbnailPlaceholder();
                },
              );
            } else if (isLocalImg) {
              thumbnailWidget = Image.file(
                File(cleanImg),
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => const ProfileThumbnailPlaceholder(),
              );
            } else if (rawVideoUrl.isNotEmpty) {
              thumbnailWidget = VideoThumbnailTile(
                videoUrl: rawVideoUrl,
                fallbackImageUrl: cleanImg,
              );
            } else {
              thumbnailWidget = const ProfileThumbnailPlaceholder();
            }

            return GestureDetector(
              onTap: () async {
                final dynamic navResult = await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ProfileReelsPlayerScreen(
                      reels: mediaList,
                      initialIndex: index,
                      onReelDeleted: () {
                        _fetchBrandMedia();
                      },
                    ),
                  ),
                );
                if (navResult is int && mounted) {
                  Navigator.pop(context, navResult);
                } else if (mounted) {
                  _refreshSwipeStats();
                  _pollShopSwipeStats();
                  _fetchBrandMedia(isUserRefresh: true);
                  setState(() {});
                }
              },
              child: Stack(
                fit: StackFit.expand,
                children: [
                  thumbnailWidget,
                  if (isVideo)
                    const Positioned(
                      top: 8,
                      right: 8,
                      child: Icon(
                        Icons.play_arrow_rounded,
                        color: Colors.white,
                        size: 22,
                        shadows: [Shadow(color: Colors.black87, blurRadius: 4)],
                      ),
                    ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class _SliverTabBarDelegate extends SliverPersistentHeaderDelegate {
  _SliverTabBarDelegate(this._tabBar);

  final TabBar _tabBar;

  @override
  double get minExtent => _tabBar.preferredSize.height;
  @override
  double get maxExtent => _tabBar.preferredSize.height;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(
          top: BorderSide(color: Color(0xFFEEEEEE), width: 1.0),
          bottom: BorderSide(color: Color(0xFFEEEEEE), width: 1.0),
        ),
      ),
      child: _tabBar,
    );
  }

  @override
  bool shouldRebuild(_SliverTabBarDelegate oldDelegate) {
    return oldDelegate._tabBar != _tabBar;
  }
}

class _BrandHeaderDelegate extends SliverPersistentHeaderDelegate {
  _BrandHeaderDelegate({
    required this.topPadding,
    required this.brandName,
    required this.isVerified,
    required this.displayCover,
    required this.displayLogo,
    required this.postsCount,
    required this.reelsCount,
    required this.totalSwipes,
    required this.followersCount,
    required this.showBackButton,
    required this.onLogout,
    required this.onBack,
    required this.onShare,
    this.onTapFollowers,
  });

  final double topPadding;
  final String brandName;
  final bool isVerified;
  final String displayCover;
  final String displayLogo;
  final int postsCount;
  final int reelsCount;
  final int totalSwipes;
  final int followersCount;
  final bool showBackButton;
  final VoidCallback? onLogout;
  final VoidCallback onBack;
  final VoidCallback onShare;
  final VoidCallback? onTapFollowers;

  @override
  double get minExtent => kToolbarHeight + topPadding;

  @override
  double get maxExtent => 170.0 + topPadding + 48.0;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    final double collapseRange = maxExtent - minExtent;
    final double progress = collapseRange > 0 ? (shrinkOffset / collapseRange).clamp(0.0, 1.0) : 0.0;
    final bool isCollapsed = progress > 0.8;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: progress > 0.5 ? SystemUiOverlayStyle.dark : SystemUiOverlayStyle.light,
      child: ClipRect(
        child: Stack(
          fit: StackFit.expand,
          children: [
            // 1. Cover Image (moves up on scroll & fades out)
            Positioned(
              top: -shrinkOffset,
              left: 0,
              right: 0,
              height: 170.0 + topPadding,
              child: Opacity(
                opacity: (1.0 - progress * 1.5).clamp(0.0, 1.0),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Container(
                      color: const Color(0xFF1E222B),
                      child: (displayCover.isNotEmpty && displayCover.startsWith('http'))
                          ? CachedNetworkImage(
                              imageUrl: displayCover,
                              width: double.infinity,
                              height: double.infinity,
                              fit: BoxFit.cover,
                              placeholder: (_, __) => Container(
                                color: const Color(0xFF1E222B),
                                child: const Center(
                                  child: SizedBox(
                                    width: 24,
                                    height: 24,
                                    child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFFE9610B)),
                                  ),
                                ),
                              ),
                              errorWidget: (_, __, ___) => Container(
                                decoration: const BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: [Color(0xFF23272F), Color(0xFF16181B)],
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                  ),
                                ),
                                child: const Center(
                                  child: Icon(Icons.storefront_rounded, color: Colors.white12, size: 54),
                                ),
                              ),
                            )
                          : Container(
                              decoration: const BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [Color(0xFF23272F), Color(0xFF16181B)],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                              ),
                              child: const Center(
                                child: Icon(Icons.storefront_rounded, color: Colors.white12, size: 54),
                              ),
                            ),
                    ),
                    // Dark top gradient for status bar and button contrast
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      height: topPadding + 60,
                      child: Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [Colors.black.withOpacity(0.55), Colors.transparent],
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // 2. White strip below cover image for Stats Row and bottom of Avatar
            Positioned(
              top: (170.0 + topPadding) - shrinkOffset,
              left: 0,
              right: 0,
              height: 48.0,
              child: Container(color: Colors.white),
            ),

            // 3. Stats Row (Posts, Reels, Swipes, Followers)
            Positioned(
              top: (170.0 + topPadding) - shrinkOffset,
              left: 108,
              right: 12,
              height: 48.0,
              child: Opacity(
                opacity: (1.0 - progress * 2.0).clamp(0.0, 1.0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          '$postsCount',
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.black),
                        ),
                        const SizedBox(height: 2),
                        const Text('Posts', style: TextStyle(fontSize: 11.5, color: Colors.black54)),
                      ],
                    ),
                    Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          '$reelsCount',
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.black),
                        ),
                        const SizedBox(height: 2),
                        const Text('Reels', style: TextStyle(fontSize: 11.5, color: Colors.black54)),
                      ],
                    ),
                    Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          '$totalSwipes',
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFFE9610B)),
                        ),
                        const SizedBox(height: 2),
                        const Text('Swipes', style: TextStyle(fontSize: 11.5, color: Colors.black54)),
                      ],
                    ),
                    GestureDetector(
                      onTap: onTapFollowers,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            '$followersCount',
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.black),
                          ),
                          const SizedBox(height: 2),
                          const Text('Followers', style: TextStyle(fontSize: 11.5, color: Colors.black54)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // 4. Overlapping Circular Avatar (Drawn ON TOP of cover and white strip: 0% clipping)
            Positioned(
              top: (170.0 + topPadding - 42.0) - shrinkOffset,
              left: 16,
              width: 84,
              height: 84,
              child: Opacity(
                opacity: (1.0 - progress * 2.0).clamp(0.0, 1.0),
                child: Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white,
                    border: Border.all(color: Colors.white, width: 3.5),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.12),
                        blurRadius: 8,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: ClipOval(
                    child: (displayLogo.isNotEmpty &&
                            displayLogo.startsWith('http') &&
                            !displayLogo.contains('photo-1568901346375'))
                        ? CachedNetworkImage(
                            imageUrl: displayLogo,
                            width: 84,
                            height: 84,
                            fit: BoxFit.cover,
                            placeholder: (_, __) => const Center(
                              child: SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Color(0xFFE9610B),
                                ),
                              ),
                            ),
                            errorWidget: (_, __, ___) => Image.asset(
                              'assets/icons/avatar_placeholder.png',
                              width: 84,
                              height: 84,
                              fit: BoxFit.cover,
                            ),
                          )
                        : Image.asset(
                            'assets/icons/avatar_placeholder.png',
                            width: 84,
                            height: 84,
                            fit: BoxFit.cover,
                          ),
                  ),
                ),
              ),
            ),

            // 5. White App Bar Background (fades in as header collapses)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: kToolbarHeight + topPadding,
              child: Opacity(
                opacity: progress,
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    border: Border(
                      bottom: BorderSide(
                        color: isCollapsed ? const Color(0xFFEEEEEE) : Colors.transparent,
                        width: 1.0,
                      ),
                    ),
                    boxShadow: isCollapsed
                        ? [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.04),
                              blurRadius: 4,
                              offset: const Offset(0, 2),
                            ),
                          ]
                        : null,
                  ),
                ),
              ),
            ),

            // 6. Top Action Bar: Back/Logout button, Title (when collapsed), Share button
            Positioned(
              top: topPadding,
              left: 0,
              right: 0,
              height: kToolbarHeight,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12.0),
                child: Row(
                  children: [
                    // Back or Logout Button
                    if (showBackButton)
                      GestureDetector(
                        onTap: onBack,
                        child: Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Color.lerp(
                              Colors.black.withOpacity(0.45),
                              const Color(0xFFF1F5F9),
                              progress,
                            ),
                          ),
                          child: Icon(
                            Icons.arrow_back,
                            color: Color.lerp(Colors.white, Colors.black87, progress),
                            size: 20,
                          ),
                        ),
                      )
                    else if (onLogout != null)
                      GestureDetector(
                        onTap: onLogout,
                        child: Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Color.lerp(
                              Colors.black.withOpacity(0.45),
                              const Color(0xFFFEE2E2),
                              progress,
                            ),
                          ),
                          child: const Icon(
                            Icons.logout,
                            color: Colors.redAccent,
                            size: 18,
                          ),
                        ),
                      )
                    else
                      const SizedBox(width: 38),

                    // Centered Title (fades in during collapse)
                    Expanded(
                      child: Opacity(
                        opacity: (progress * 2.5 - 1.5).clamp(0.0, 1.0),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                brandName,
                                style: const TextStyle(
                                  color: Colors.black,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (isVerified) ...[
                              const SizedBox(width: 4),
                              const Icon(Icons.verified, color: Color(0xFF1D9BF0), size: 16),
                            ],
                          ],
                        ),
                      ),
                    ),

                    // Share Shop Button
                    GestureDetector(
                      onTap: onShare,
                      child: Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Color.lerp(
                            Colors.black.withOpacity(0.45),
                            const Color(0xFFF1F5F9),
                            progress,
                          ),
                        ),
                        child: Icon(
                          Icons.share_rounded,
                          color: Color.lerp(Colors.white, Colors.black87, progress),
                          size: 18,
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
    );
  }

  @override
  bool shouldRebuild(_BrandHeaderDelegate oldDelegate) {
    return oldDelegate.brandName != brandName ||
        oldDelegate.isVerified != isVerified ||
        oldDelegate.displayCover != displayCover ||
        oldDelegate.displayLogo != displayLogo ||
        oldDelegate.postsCount != postsCount ||
        oldDelegate.reelsCount != reelsCount ||
        oldDelegate.totalSwipes != totalSwipes ||
        oldDelegate.followersCount != followersCount ||
        oldDelegate.showBackButton != showBackButton ||
        oldDelegate.topPadding != topPadding;
  }
}

class InAppWebViewScreen extends StatefulWidget {
  final String url;
  final String title;

  const InAppWebViewScreen({
    Key? key,
    required this.url,
    required this.title,
  }) : super(key: key);

  @override
  State<InAppWebViewScreen> createState() => _InAppWebViewScreenState();
}

class _InAppWebViewScreenState extends State<InAppWebViewScreen> {
  late final WebViewController _controller;
  int _progress = 0;
  String _pageTitle = '';
  bool _canGoBack = false;

  @override
  void initState() {
    super.initState();
    _pageTitle = widget.title;
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.white)
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (int progress) {
            if (mounted) {
              setState(() => _progress = progress);
            }
          },
          onPageStarted: (String url) async {
            final canBack = await _controller.canGoBack();
            if (mounted) {
              setState(() => _canGoBack = canBack);
            }
          },
          onPageFinished: (String url) async {
            final title = await _controller.getTitle();
            final canBack = await _controller.canGoBack();
            if (mounted) {
              setState(() {
                if (title != null && title.trim().isNotEmpty) {
                  _pageTitle = title.trim();
                }
                _canGoBack = canBack;
                _progress = 100;
              });
            }
          },
        ),
      )
      ..loadRequest(Uri.parse(widget.url));
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_canGoBack,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _controller.canGoBack()) {
          await _controller.goBack();
        } else if (context.mounted) {
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(
          backgroundColor: Colors.white,
          foregroundColor: const Color(0xFF0F172A),
          elevation: 0.5,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
            onPressed: () => Navigator.of(context).pop(),
          ),
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _pageTitle,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF0F172A),
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                widget.url,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w400,
                  color: Color(0xFF64748B),
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
          actions: [
            if (_canGoBack)
              IconButton(
                icon: const Icon(Icons.undo_rounded, size: 20),
                tooltip: 'Back',
                onPressed: () async {
                  if (await _controller.canGoBack()) {
                    await _controller.goBack();
                  }
                },
              ),
            IconButton(
              icon: const Icon(Icons.refresh_rounded, size: 20),
              tooltip: 'Reload',
              onPressed: () => _controller.reload(),
            ),
          ],
          bottom: _progress < 100
              ? PreferredSize(
                  preferredSize: const Size.fromHeight(2.5),
                  child: LinearProgressIndicator(
                    value: _progress / 100.0,
                    backgroundColor: const Color(0xFFF1F5F9),
                    valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFFFF6D00)),
                    minHeight: 2.5,
                  ),
                )
              : null,
        ),
        body: WebViewWidget(controller: _controller),
      ),
    );
  }
}


