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
import 'deal_claim_bottom_sheet.dart';
import 'screens/product_detail_screen.dart';
import 'new_media_screen.dart';
import 'notification_model.dart';
import 'screens/location_picker_screen.dart';
import 'widgets/my_dd_qr_bottom_sheet.dart';
import 'widgets/my_wallet_bottom_sheet.dart';
import 'widgets/home_feed_utils.dart';
import 'mydd_auth_service.dart';

part 'brand_profile_helpers_part.dart';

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
  final String? shopId;
  final bool isRewardEnabled;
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
    this.shopId,
    this.isRewardEnabled = true,
    this.onLogout,
    this.onEditProfile,
    this.onCreateMedia,
  }) : super(key: key);

  @override
  State<BrandProfileScreen> createState() => _BrandProfileScreenState();
}

class _BrandProfileScreenState extends State<BrandProfileScreen> with TickerProviderStateMixin {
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

  // Shop ID & Loyalty Rewards integration
  String? _shopId;
  bool _isRewardEnabled = true;
  bool _isLoadingRewards = false;
  Map<String, dynamic>? _shopRewardsData;
  List<Map<String, dynamic>> _shopDeals = [];
  int _ddFollowersCount = 0;
  int _ddVisitCount = 0;

  bool get _hasRewardsTab =>
      _shopId != null && _shopId!.toString().trim().isNotEmpty && _isRewardEnabled;

  void _syncTabController() {
    final targetLength = _hasRewardsTab ? 4 : 3;
    if (_tabController.length != targetLength) {
      final oldIndex = _tabController.index.clamp(0, targetLength - 1);
      _tabController.removeListener(_handleTabChange);
      _tabController.dispose();
      _tabController = TabController(length: targetLength, vsync: this, initialIndex: oldIndex);
      _tabController.addListener(_handleTabChange);
    }
  }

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
    final cleanLines = bio.split('\n').where((l) {
      final t = l.trim();
      return !t.startsWith('§') && !t.startsWith('[') && !t.contains('§CAT§') && !t.contains('§WEB§') && !t.contains('§EMA§') && !t.contains('§COV§');
    }).toList();
    bio = cleanLines.join('\n').trim();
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
    _shopId = widget.shopId;
    _isRewardEnabled = widget.isRewardEnabled;
    final initialLength = _hasRewardsTab ? 4 : 3;
    _tabController = TabController(length: initialLength, vsync: this);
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
    if (_hasRewardsTab) {
      _shopDeals = _getDefaultShopDeals();
      _fetchShopRewards();
    }
    _swipePollTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      _pollShopSwipeStats();
    });
    FeedPostFollowButton.globalFollowNotifier.addListener(_onGlobalFollowChanged);
    HomeScreen.globalDeletedPostNotifier.addListener(_onGlobalDeletedPost);
    HomeScreen.globalPostSettingsNotifier.addListener(_onGlobalPostSettingsChanged);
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
        final int newDdFollowersCount = (shopData['ddFollowersCount'] as num?)?.toInt() ?? _ddFollowersCount;
        final int newDdVisitCount = (shopData['ddVisitCount'] as num?)?.toInt() ?? _ddVisitCount;
        final rawSwipedUsers = shopData['swipedUsers'];
        final List<Map<String, dynamic>> parsedUsers = rawSwipedUsers is List
            ? rawSwipedUsers.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
            : _shopSwipedUsers;

        final String? pollShopId = (shopData['shopId'] ?? '').toString().trim();
        final bool? pollRewardEnabled = shopData['isRewardEnabled'] != null
            ? (shopData['isRewardEnabled'] != false && shopData['isRewardEnabled'] != 0)
            : null;

        if (newReelSwipes != _reelSwipes ||
            newPostSwipes != _postSwipes ||
            newTotalSwipes != _totalSwipes ||
            newPostsCount != _postsCount ||
            newReelsCount != _reelsCount ||
            newFollowersCount != _followersCount ||
            newDdFollowersCount != _ddFollowersCount ||
            newDdVisitCount != _ddVisitCount ||
            parsedUsers.length != _shopSwipedUsers.length ||
            (pollShopId != null && pollShopId.isNotEmpty && pollShopId != _shopId) ||
            (pollRewardEnabled != null && pollRewardEnabled != _isRewardEnabled)) {
          setState(() {
            _reelSwipes = newReelSwipes;
            _postSwipes = newPostSwipes;
            _totalSwipes = newTotalSwipes;
            _postsCount = newPostsCount;
            _reelsCount = newReelsCount;
            _followersCount = newFollowersCount;
            _ddFollowersCount = newDdFollowersCount;
            _ddVisitCount = newDdVisitCount;
            _shopSwipedUsers = parsedUsers;
            if (pollShopId != null && pollShopId.isNotEmpty) _shopId = pollShopId;
            if (pollRewardEnabled != null) _isRewardEnabled = pollRewardEnabled;
            _syncTabController();
          });
          if (_hasRewardsTab && _shopDeals.isEmpty && !_isLoadingRewards) {
            _shopDeals = _getDefaultShopDeals();
            _fetchShopRewards();
          }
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

  void _onGlobalPostSettingsChanged() {
    final event = HomeScreen.globalPostSettingsNotifier.value;
    if (event != null && mounted) {
      final targetId = event['id']?.toString().trim();
      final setting = event['setting']?.toString();
      final value = event['value'] == true;
      if (targetId != null && targetId.isNotEmpty && setting != null) {
        void updateInList(List<Map<String, dynamic>> list) {
          for (final item in list) {
            final itemId = item['id']?.toString().trim();
            final itemServerId = item['serverId']?.toString().trim();
            final itemFeedId = item['feedItemId']?.toString().trim();
            if (itemId == targetId || itemServerId == targetId || itemFeedId == targetId || _isSamePost(item, event)) {
              if (setting == 'comments') item['comments_disabled'] = value;
              if (setting == 'likes') item['likes_disabled'] = value;
              if (setting == 'shares') item['shares_disabled'] = value;
            }
          }
        }
        setState(() {
          updateInList(_userReels);
          updateInList(_userPosts);
        });
      }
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

      final token = prefs.getString('jwtToken') ?? prefs.getString('auth_token');
      final uri = Uri.parse('${ApiConfig.baseUrl}/user/reels').replace(queryParameters: queryParams);
      final response = await http.get(
        uri,
        headers: {if (token != null) 'Authorization': 'Bearer $token'},
      ).timeout(const Duration(seconds: 10));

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
              if (l['isLocal'] == true) {
                if (l['comments_disabled'] != null) mediaItem['comments_disabled'] = l['comments_disabled'];
                if (l['likes_disabled'] != null) mediaItem['likes_disabled'] = l['likes_disabled'];
                if (l['shares_disabled'] != null) mediaItem['shares_disabled'] = l['shares_disabled'];
              }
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
            _postsCount = uniquePosts.length;
            _reelsCount = uniqueReels.length;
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
    HomeScreen.globalPostSettingsNotifier.removeListener(_onGlobalPostSettingsChanged);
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
                ddFollowersCount: _ddFollowersCount,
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

                        // Follow and Message Buttons OR Edit Profile & Wallet for Owner
                        if (_isOwner && !widget.showBackButton)
                          Row(
                            children: [
                              Expanded(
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
                                    padding: const EdgeInsets.symmetric(vertical: 11),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    elevation: 0,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              _buildQuickAction(
                                Icons.account_balance_wallet_outlined,
                                'My Wallet',
                                () => showMyWalletBottomSheet(context),
                              ),
                              const SizedBox(width: 8),
                              _buildQuickAction(
                                Icons.qr_code_2_rounded,
                                'QR code',
                                () => showMyDdQrBottomSheet(context),
                              ),
                            ],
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

                        // Quick Action Bar for Shop (Call, Website, Directions, Share) - NO Wallet / QR code on shop page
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

            // 3. Instagram-style Tabs: Posts, Reels, About (+ Rewards if shopId exists)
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
                    if (_hasRewardsTab)
                      Tab(
                        icon: const Icon(Icons.local_offer_outlined, size: 20),
                        text: _shopDeals.isNotEmpty ? 'Deals (${_shopDeals.length})' : 'Deals',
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
                // Tab 3: Rewards, Deals & DD Points
                if (_hasRewardsTab)
                  _buildRewardsTab(),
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
                await Navigator.push(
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
                if (mounted) {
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
                  if (isReelTab) ...[
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      height: 32,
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
                    Positioned(
                      left: 6,
                      bottom: 5,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.remove_red_eye_outlined,
                            color: Colors.white,
                            size: 13,
                            shadows: [Shadow(color: Colors.black87, blurRadius: 4)],
                          ),
                          const SizedBox(width: 3.5),
                          Text(
                            _formatViewCount(item),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.2,
                              shadows: [Shadow(color: Colors.black87, blurRadius: 4)],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            );
          },
        );
      },
    );
  }

  String _formatViewCount(Map<String, dynamic> item) {
    num count = 0;
    final dynamic rawViews = item['views'] ?? item['viewsCount'] ?? item['viewCount'] ?? item['swipes'] ?? item['swipeCount'] ?? item['likes'];
    if (rawViews is num) {
      count = rawViews;
    } else if (rawViews != null) {
      count = num.tryParse(rawViews.toString().replaceAll(',', '').replaceAll('+', '')) ?? 0;
    }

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
    this.ddFollowersCount = 0,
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
  final int ddFollowersCount;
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
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Text(
                                ddFollowersCount > 0
                                    ? '${followersCount + ddFollowersCount}'
                                    : '$followersCount',
                                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.black),
                              ),
                              if (ddFollowersCount > 0) ...[
                                const SizedBox(width: 3),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFE9610B).withOpacity(0.12),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: const Text(
                                    'DD',
                                    style: TextStyle(
                                      fontSize: 9,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFFE9610B),
                                    ),
                                  ),
                                ),
                              ],
                            ],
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


