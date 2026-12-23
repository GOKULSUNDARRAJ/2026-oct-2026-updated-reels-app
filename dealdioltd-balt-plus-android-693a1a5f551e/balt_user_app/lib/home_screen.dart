import 'dart:io';
import 'dart:async';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:visibility_detector/visibility_detector.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' as ll;
import 'new_media_screen.dart';
import 'edit_reel_screen.dart';
import 'brand_profile_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'login_screen.dart';
import 'api_config.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:share_plus/share_plus.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'direct_chat_screen.dart';
import 'notification_service.dart';
import 'notification_model.dart';
import 'notification_screen.dart';
import 'mydd_auth_service.dart';
import 'deal_claim_bottom_sheet.dart';
import 'package:path_provider/path_provider.dart';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'widgets/reel_upload_progress_banner.dart';
import 'widgets/reel_text_overlay.dart';
import 'widgets/shop_wallet_tab_view.dart';
import 'services/reel_upload_manager.dart';
import 'services/reels_recommendation_service.dart';
import 'services/deal_subscription_service.dart';
import 'services/red_cherry_rewards_launcher.dart';
import 'services/red_cherry_subscription_cashback_bridge.dart';
import 'services/monetization_service.dart';
import 'services/saved_deals_service.dart';
import 'services/saved_reels_service.dart';
import 'theme/app_theme.dart';
import 'theme/responsive_layout.dart';
import 'audio_cache_manager.dart';

// Modular Sub-Screens and Widgets
import 'screens/edit_profile_screen.dart';
import 'screens/customer_edit_profile_screen.dart';
import 'screens/saved_reels_screen.dart';
import 'screens/saved_deals_screen.dart';
import 'screens/favourites_screen.dart';
import 'screens/location_picker_screen.dart';
import 'screens/my_deals_screen.dart';
import 'screens/my_rewards_screen.dart';
import 'widgets/inline_spar_deals_feed.dart';
import 'widgets/home_feed_shimmer.dart';
import 'screens/profile_image_crop_screen.dart';
import 'screens/profile_reels_player_screen.dart';
import 'screens/my_dd_card_screen.dart';
import 'widgets/my_dd_qr_bottom_sheet.dart';
import 'widgets/my_wallet_bottom_sheet.dart';
import 'widgets/deal_subscription_bottom_sheet.dart';
import 'widgets/swiped_reels_deals_bottom_sheet.dart';
import 'widgets/wallet_reels_flip_circle.dart';
import 'tutorial/tutorial_manager.dart';
import 'tutorial/tutorial_overlay.dart';
import 'widgets/home_feed_utils.dart';
import 'widgets/home_feed_widgets.dart';
import 'widgets/curved_rewards_bottom_bar.dart';
import 'widgets/collapsing_profile_header_delegate.dart';
import 'widgets/likes_and_plays_bottom_sheet.dart';
import 'widgets/reel_comments_bottom_sheet.dart';
import 'widgets/post_options_bottom_sheet.dart';
import 'widgets/rotating_location_time_subtitle.dart';
import 'widgets/reel_player.dart';
import 'widgets/feed_video_player_card.dart';
import 'screens/tabs/reels_tab.dart';
import 'screens/tabs/restaurants_tab.dart';
import 'screens/tabs/chat_list_tab.dart';
import 'screens/tabs/search_tab.dart';

// Public re-exports for backwards compatibility across the project
export 'screens/tabs/reels_tab.dart';
export 'screens/tabs/restaurants_tab.dart';
export 'screens/tabs/chat_list_tab.dart';
export 'screens/tabs/search_tab.dart';
export 'widgets/home_feed_utils.dart';
export 'widgets/home_feed_widgets.dart';
export 'widgets/reel_player.dart';
export 'widgets/feed_video_player_card.dart';
export 'widgets/post_options_bottom_sheet.dart';
export 'widgets/likes_and_plays_bottom_sheet.dart';
export 'widgets/reel_comments_bottom_sheet.dart';
export 'widgets/rotating_location_time_subtitle.dart';
export 'screens/edit_profile_screen.dart';
export 'screens/saved_reels_screen.dart';
export 'screens/favourites_screen.dart';
export 'screens/location_picker_screen.dart';
export 'screens/profile_image_crop_screen.dart';
export 'screens/profile_reels_player_screen.dart';
export 'services/reels_recommendation_service.dart';

part 'home_screen_modals_part.dart';
part 'home_screen_feed_part.dart';
part 'home_screen_ui_part.dart';

class HomeScreen extends StatefulWidget {
  final int initialNavIndex;
  static final ValueNotifier<Map<String, dynamic>?> newPostNotifier = ValueNotifier(null);
  static final ValueNotifier<String?> globalDeletedPostNotifier = ValueNotifier(null);
  static final ValueNotifier<Map<String, dynamic>?> globalPostSettingsNotifier = ValueNotifier(null);

  const HomeScreen({super.key, this.initialNavIndex = 0});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  bool _isLoadingApi = true;
  StreamSubscription<User?>? _authSubscription;
  bool _isSessionInitializing = false;
  Timer? _sessionWatchdogTimer;
  bool _isAccountDeletedLoggingOut = false;
  int _focusedReelIndex = 0;
  int _activeNavIndex = 0;
  bool _isAddPageOpen = false;
  final List<int> _tabHistory = [0];
  final ScrollController _homeFeedScrollController = ScrollController();
  final GlobalKey<NavigatorState> _rewardsNavKey = GlobalKey<NavigatorState>();
  bool _hasOpenedRewardsTab = false;
  bool _isRewardsAtRoot = true;
  bool _rewardsEnabled = MonetizationService.instance.isRewardsEnabled;

  Future<void> _scrollHomeFeedToTop() async {
    if (!_homeFeedScrollController.hasClients) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _homeFeedScrollController.hasClients && _homeFeedScrollController.offset > 2) {
          unawaited(_scrollHomeFeedToTop());
        }
      });
      return;
    }
    final currentOffset = _homeFeedScrollController.offset;
    if (currentOffset <= 2) return;

    FeedVideoManager.stopAll();
    FeedVideoManager.setHomeScrolling(true);
    try {
      if (currentOffset > 2400) {
        _homeFeedScrollController.jumpTo(1200);
      }
      if (!mounted || !_homeFeedScrollController.hasClients) return;
      await _homeFeedScrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
      );
    } catch (_) {
    } finally {
      FeedVideoManager.setHomeScrolling(false);
    }
  }

  void _switchTab(int index) {
    if (_activeNavIndex == index) {
      if (index == 3) {
        _fetchRestaurants(force: true);
        _pollChatAndNotificationsOnce();
      }
      if (index == 0) {
        if (_showInlineWallet) {
          setState(() => _showInlineWallet = false);
          _scheduleTutorialResumeIfPending();
          unawaited(_scrollHomeFeedToTop());
        } else if (_homeFeedScrollController.hasClients && _homeFeedScrollController.offset > 2) {
          unawaited(_scrollHomeFeedToTop());
        } else {
          _fetchFeedFromApi(loadMore: false, isRefresh: true);
        }
      }
      return;
    }
    if (index != 0) {
      _tutorialManager.pauseOverlay();
    }
    ReelAudioManager.stopAll();
    FeedVideoManager.stopAll();
    setState(() {
      _activeNavIndex = index;
      if (index == 0) {
        _tabHistory.clear();
        _tabHistory.add(0);
      } else {
        if (_tabHistory.isEmpty) _tabHistory.add(0);
        if (_tabHistory.last != index) {
          _tabHistory.add(index);
        }
      }
    });
    if (index == 0) {
      _fetchRestaurants();
      unawaited(_checkForNewFollowedShopPosts());
      if (!_showInlineWallet) {
        _scheduleTutorialResumeIfPending();
      }
    }
    if (index == 3) {
      _fetchRestaurants();
      _pollChatAndNotificationsOnce();
    }
    if (index == 4) {
      _fetchProfileStats();
      _fetchUserReelsAndPosts();
      _loadDraftsData();
      unawaited(DealSubscriptionService.instance.refreshFromServer());
      unawaited(MonetizationService.instance.fetchConfig(forceRefresh: true));
    }
  }

  void _handleBackPress() {
    if (_tutorialManager.isVisible) {
      _tutorialManager.skipTutorial();
      return;
    }
    if (_activeNavIndex == 0) {
      if (_showInlineWallet) {
        setState(() => _showInlineWallet = false);
        _scheduleTutorialResumeIfPending();
        return;
      }
      if (_showInlineDeals) {
        setState(() => _showInlineDeals = false);
        return;
      }
      return;
    }
    if (_activeNavIndex == 5) {
      final rewardsNav = _rewardsNavKey.currentState;
      if (rewardsNav != null && rewardsNav.canPop()) {
        rewardsNav.pop();
        return;
      }
    }
    ReelAudioManager.stopAll();
    FeedVideoManager.stopAll();
    setState(() {
      while (_tabHistory.isNotEmpty && _tabHistory.last == _activeNavIndex) {
        _tabHistory.removeLast();
      }
      if (_tabHistory.isNotEmpty) {
        _activeNavIndex = _tabHistory.last;
      } else {
        _activeNavIndex = 0;
        _tabHistory.clear();
        _tabHistory.add(0);
      }
    });
  }
  late PageController _feedPageController;
  String _userRole = 'user';
  List<dynamic> _registeredRestaurants = [];
  int _followersCount = 0;
  int _followingCount = 0;
  String _shopownerBio = 'Welcome to our restaurant profile!';
  String _shopownerPhone = '';
  String _shopownerCategory = 'American - Chicken Burger';
  String _shopownerWebsite = 'www.mcdonalds.com';
  String _shopownerLocation = '';
  String _shopownerAddress = '';
  String _shopownerOpeningHours = '';
  String _profilePhotoUrl = '';
  String _shopCoverUrl = '';
  final Map<String, String> _restaurantCovers = {};
  final TextEditingController _restaurantSearchController = TextEditingController();
  String _restaurantSearchQuery = '';
  String _profileName = '';
  String _profileEmail = '';
  String _profilePassword = '';
  String _profileRole = 'user';
  int? _myUserId;
  List<dynamic> _followingRestaurants = [];
  bool _isLoadingFollowingRestaurants = true;
  DateTime? _lastRestaurantsFetchAt;
  DateTime? _lastFollowedFreshCheckAt;

  void _precacheBrandLogos(Iterable<dynamic> items) {
    if (!mounted) return;
    for (final item in items) {
      if (item is! Map) continue;
      final url = (item['userPhoto'] ?? item['logo'] ?? '').toString().trim();
      if (url.startsWith('http') && !url.contains('photo-1568901346375')) {
        unawaited(
          precacheImage(
            ResizeImage.resizeIfNeeded(
              252,
              null,
              CachedNetworkImageProvider(url, cacheKey: url),
            ),
            context,
          ).catchError((_) {}),
        );
      }
    }
  }
  final List<Map<String, dynamic>> _homeFeedData = [];

  final List<Map<String, dynamic>> _reelsData = [];

  int _reelsOffset = 0;
  String? _nextFeedCursor;
  int _feedFetchRequestToken = 0;
  bool _hasMoreReels = true;
  bool _isFetchingMore = false;
  DateTime? _lastLoadMoreFailAt;
  bool _loadMoreFailed = false;
  List<Map<String, dynamic>> _profileReels = [];
  List<Map<String, dynamic>> _profilePosts = [];
  List<Map<String, dynamic>> _savedReelsData = [];
  List<Map<String, dynamic>> _draftsData = [];
  bool _isLoadingProfileMedia = false;
  int _selectedProfileTab = 0; // 0 = Reels (Default first tab), 1 = Posts, 2 = Saved / Drafts
  Timer? _chatNotificationTimer;
  int _unreadChatCount = 0;
  String? _lastNotifiedMessageTime;
  final Set<String> _shownNotificationIds = {};
  List<dynamic> _cachedConversationsList = [];
  bool _isConversationsLoaded = false;
  String _searchQuery = '';
  int _searchCategoryIndex = 0;
  final TextEditingController _searchController = TextEditingController();
  int _unreadNotificationCount = 0;
  bool _showInlineDeals = false;
  bool _showInlineWallet = false;
  final GlobalKey<MyWalletBottomSheetState> _inlineWalletKey = GlobalKey<MyWalletBottomSheetState>();
  final InlineSparDealsController _inlineDealsController = InlineSparDealsController();
  final TutorialManager _tutorialManager = TutorialManager();
  final GlobalKey _tutorialWalletTargetKey = GlobalKey();
  final GlobalKey _tutorialFollowingTargetKey = GlobalKey();
  final GlobalKey _tutorialStoriesBarKey = GlobalKey();

  void _scheduleTutorialResumeIfPending() {
    if (_tutorialManager.isTutorialCompleted || _isAdminUser || _userRole == 'shopowner') {
      return;
    }
    Future.delayed(const Duration(milliseconds: 520), () {
      if (!mounted) return;
      if (_activeNavIndex == 0 && !_showInlineWallet && !_isAdminUser && _userRole != 'shopowner') {
        _tutorialManager.resumeNextPendingStep();
      }
    });
  }
  bool _hidePostArrowFor5Sec = false;
  Timer? _postArrowHideTimer;

  void _trigger5SecPostArrowHide() {
    setState(() {
      _hidePostArrowFor5Sec = true;
    });
    _postArrowHideTimer?.cancel();
    _postArrowHideTimer = Timer(const Duration(seconds: 5), () {
      if (mounted) {
        setState(() {
          _hidePostArrowFor5Sec = false;
        });
      }
    });
  }

  Future<void> _loadSavedReels() async {
    try {
      final synced = await SavedReelsService.fetchSavedReels(forceRefresh: true);
      if (mounted) {
        setState(() {
          _savedReelsData = List<Map<String, dynamic>>.from(synced);
        });
      }
    } catch (e) {
      debugPrint('Load saved reels error: $e');
    }
  }

  Widget _buildSavedReelsGrid() {
    if (_savedReelsData.isEmpty) {
      return Container(
        height: 240,
        alignment: Alignment.center,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: const [
            Icon(Icons.bookmark_border, color: Colors.white38, size: 48),
            SizedBox(height: 12),
            Text(
              'No saved reels yet',
              style: TextStyle(color: Colors.white70, fontSize: 16, fontWeight: FontWeight.bold),
            ),
            SizedBox(height: 6),
            Text(
              'Save reels by tapping the bookmark icon while watching!',
              style: TextStyle(color: Colors.white38, fontSize: 12),
            ),
          ],
        ),
      );
    }

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.all(2.0),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 2.0,
        mainAxisSpacing: 2.0,
        childAspectRatio: 1.0,
      ),
      itemCount: _savedReelsData.length,
      itemBuilder: (context, index) {
        final item = _savedReelsData[index];
        final rawImageUrl = resolveImagePath(item);
        final rawVideoUrl = (item['videoUrl'] ?? item['dealVideo'] ?? item['mediaUrl'] ?? item['localVideoPath'] ?? '').toString().trim();
        final cleanImg = rawImageUrl.startsWith('file://') ? rawImageUrl.replaceFirst('file://', '') : rawImageUrl;
        final bool isHttpImg = cleanImg.startsWith('http') && (!isGenericMediaUrl(cleanImg) || rawVideoUrl.isEmpty);
        final bool isLocalImg = cleanImg.isNotEmpty && !cleanImg.startsWith('http') && File(cleanImg).existsSync();
        final bool hasVideo = (item['type'] == 'REEL' || rawVideoUrl.isNotEmpty) && !rawVideoUrl.endsWith('.jpg') && !rawVideoUrl.endsWith('.jpeg') && !rawVideoUrl.endsWith('.png');

        Widget thumbnailWidget;
        if (isHttpImg) {
          thumbnailWidget = CachedNetworkImage(
            imageUrl: cleanImg,
            fit: BoxFit.cover,
            fadeInDuration: const Duration(milliseconds: 180),
            placeholder: (_, __) => const DarkShimmerBox(),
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
          onTap: () {
            _navigateToReelInTab(item);
          },
          child: Stack(
            fit: StackFit.expand,
            children: [
              thumbnailWidget,
              if (hasVideo)
                const Positioned(
                  top: 8,
                  right: 8,
                  child: Icon(Icons.play_arrow, color: Colors.white, size: 20),
                ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _loadDraftsData() async {
    try {
      final directory = await getApplicationDocumentsDirectory();
      final file = File('${directory.path}/drafts.json');
      if (file.existsSync()) {
        final content = file.readAsStringSync();
        if (content.isNotEmpty) {
          final List<dynamic> decoded = json.decode(content);
          if (mounted) {
            setState(() {
              _draftsData = decoded.map((e) => Map<String, dynamic>.from(e as Map)).toList();
            });
          }
          return;
        }
      }
    } catch (e) {
      debugPrint('Load drafts error: $e');
    }
    if (mounted) {
      setState(() {
        _draftsData = [];
      });
    }
  }

  Widget _buildShopDraftsGrid() {
    if (_draftsData.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 48.0, horizontal: 24.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFF1E1E1E),
                  border: Border.all(color: Colors.white24, width: 1.5),
                ),
                child: const Icon(
                  Icons.movie_outlined,
                  color: Color(0xFFEF0028),
                  size: 38,
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'No saved drafts yet',
                style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              const Text(
                'When you save a reel or post as a draft, it will appear here.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white60, fontSize: 13),
              ),
              const SizedBox(height: 18),
              ElevatedButton.icon(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const NewMediaScreen(initialMode: 'REEL'),
                    ),
                  ).then((_) => _loadDraftsData());
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFEF0028),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                  padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 10),
                ),
                icon: const Icon(Icons.video_call_rounded, size: 18),
                label: const Text(
                  'Create Reel',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.all(2.0),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 2.0,
        mainAxisSpacing: 2.0,
        childAspectRatio: 9 / 16,
      ),
      itemCount: _draftsData.length,
      itemBuilder: (context, index) {
        final draft = _draftsData[index];
        return GestureDetector(
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => EditReelScreen(
                  isVideo: draft['isVideo'] ?? true,
                  mediaPath: draft['mediaPath'],
                  mockUrl: draft['mockUrl'],
                  initialDraft: draft,
                ),
              ),
            ).then((_) => _loadDraftsData());
          },
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: Stack(
              fit: StackFit.expand,
              children: [
                // Thumbnail preview using DraftGridThumbnail
                DraftGridThumbnail(draft: draft),

                // Reel Icon Badge (Top Right)
                Positioned(
                  top: 6,
                  right: 6,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.55),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.movie_outlined,
                      color: Colors.white,
                      size: 13,
                    ),
                  ),
                ),

                // Delete Button (Top Left)
                Positioned(
                  top: 5,
                  left: 5,
                  child: GestureDetector(
                    onTap: () async {
                      final confirm = await showDialog<bool>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          backgroundColor: const Color(0xFF212124),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                          title: const Text('Discard Draft?', style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold)),
                          content: const Text('Are you sure you want to delete this draft?', style: TextStyle(color: Colors.white70, fontSize: 14)),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(ctx, false),
                              child: const Text('Cancel', style: TextStyle(color: Colors.white60)),
                            ),
                            TextButton(
                              onPressed: () => Navigator.pop(ctx, true),
                              child: const Text('Delete', style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold)),
                            ),
                          ],
                        ),
                      );
                      if (confirm == true) {
                        try {
                          final directory = await getApplicationDocumentsDirectory();
                          final file = File('${directory.path}/drafts.json');
                          setState(() {
                            _draftsData.removeAt(index);
                          });
                          await file.writeAsString(json.encode(_draftsData));
                        } catch (e) {
                          debugPrint('Delete draft error: $e');
                        }
                      }
                    },
                    child: Container(
                      padding: const EdgeInsets.all(3.5),
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.6),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.close_rounded,
                        color: Colors.white70,
                        size: 13,
                      ),
                    ),
                  ),
                ),

                // Bottom Gradient with Draft Tag & Date
                Positioned(
                  bottom: 0,
                  left: 0,
                  right: 0,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(6, 16, 6, 6),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.bottomCenter,
                        end: Alignment.topCenter,
                        colors: [
                          Colors.black.withOpacity(0.85),
                          Colors.transparent,
                        ],
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEF0028),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: const Text(
                            'Draft',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        if (draft['dateCreated'] != null)
                          Text(
                            DateTime.tryParse(draft['dateCreated'])?.toLocal().toString().substring(11, 16) ?? '',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 10,
                              fontWeight: FontWeight.w500,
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
      },
    );
  }

  @override
  void initState() {
    super.initState();
    ReelsRecommendationService.instance.metrics.markColdStartBegin();
    WidgetsBinding.instance.addObserver(this);
    // Default mute all reels on the Home page when the app opens
    FeedVideoManager.setMuted(true);
    _activeNavIndex = widget.initialNavIndex;
    _tabHistory.clear();
    _tabHistory.add(widget.initialNavIndex);
    _feedPageController = PageController();
    HomeScreen.newPostNotifier.addListener(_handleNewPost);
    HomeScreen.globalDeletedPostNotifier.addListener(_handleGlobalDeletedPost);
    HomeScreen.globalPostSettingsNotifier.addListener(_handleGlobalPostSettingsChange);
    FeedPostFollowButton.globalFollowNotifier.addListener(_handleGlobalFollowStateChange);
    FeedPostLikeButton.globalLikeNotifier.addListener(_handleGlobalLikeStateChange);
    ReelsRecommendationService.instance.signalsChangedNotifier.addListener(_handleRecommendationSignalsChanged);
    _loadCachedConversations();
    _startChatNotificationPolling();
    _startSessionWatchdog();
    _setupDeviceLocationChannel();
    NotificationService().init();
    NotificationService.notificationTapNotifier.addListener(_handleNotificationTap);
    RedCherrySubscriptionCashbackBridge.instance.bannerNotifier
        .addListener(_handleSubscriptionCashbackBanner);
    MonetizationService.instance.rewardsEnabledNotifier
        .addListener(_handleRewardsEnabledChanged);
    unawaited(MonetizationService.instance.initRewardsFlag());
    RedCherrySubscriptionCashbackBridge.instance.setOpenPassSheetHandler(() {
      if (mounted) {
        showDealSubscriptionBottomSheet(context);
      }
    });
    _refreshNotificationCount();

    // Canonical session & feed initialization for App Startup, Auth Restoration, and Fresh Login
    _initializeAuthenticatedSession();
    ShopWalletTabView.warmGlobalWalletsCache();
    MyWalletBottomSheet.warmCache();
    _tutorialManager.initialize().then((_) {
      if (!mounted || _tutorialManager.isTutorialCompleted) return;
      Future.delayed(const Duration(milliseconds: 750), () {
        if (!mounted) return;
        if (_activeNavIndex == 0 &&
            !_showInlineWallet &&
            !_isAdminUser &&
            _userRole != 'shopowner') {
          _tutorialManager.startIfNeeded();
        }
      });
    });

    _authSubscription = FirebaseAuth.instance.authStateChanges().listen((user) {
      if (user != null && mounted) {
        _initializeAuthenticatedSession(user: user);
      }
    });
  }



  Future<void> _initializeAuthenticatedSession({User? user}) async {
    if (_isSessionInitializing) return;
    _isSessionInitializing = true;

    try {
      final prefs = await SharedPreferences.getInstance();
      // Purge any stale signature or generic URL filters
      await prefs.remove('deleted_reel_signatures');
      await prefs.remove('deleted_reel_urls');

      // Restore persisted numeric user ID immediately so /user/following can start in parallel
      _myUserId ??= prefs.getInt('myUserId') ?? int.tryParse(prefs.getString('userId') ?? '');

      final currentUser = user ?? FirebaseAuth.instance.currentUser;

      // 1. Load cached state for instant visual feedback & restore active upload banner
      await ReelsRecommendationService.instance.init();
      await DealSubscriptionService.instance.init();
      await DealClaimStateTracker.init(force: true);
      await ReelUploadManager.instance.restorePersistedUploads();
      await _loadUserRole();
      await _loadCachedFeedAndReels();

      if (_homeFeedData.isEmpty && _reelsData.isEmpty) {
        if (mounted) {
          setState(() {
            _isLoadingApi = true;
          });
        }
      }

      // 2. Resolve complete identity from Firebase + Backend
      String effectiveEmail = _profileEmail.isNotEmpty
          ? _profileEmail
          : (prefs.getString('userEmail') ?? currentUser?.email ?? '').trim();
      String effectiveRole = _userRole.isNotEmpty
          ? _userRole
          : (prefs.getString('userRole') ?? 'user').trim();
      String effectiveName = _profileName.isNotEmpty
          ? _profileName
          : (prefs.getString('userName') ?? prefs.getString('username') ?? '').trim();

      final bool isDetectedAdmin = effectiveEmail.toLowerCase() == 'admin123@gmail.com' ||
          effectiveEmail.toLowerCase() == 'admin123' ||
          effectiveName.toLowerCase() == 'admin123' ||
          effectiveRole.toLowerCase() == 'admin';

      if (isDetectedAdmin) {
        effectiveRole = 'admin';
        effectiveName = 'admin123';
        effectiveEmail = 'admin123@gmail.com';
      } else {
        effectiveRole = 'user';
      }

      if (effectiveName.isEmpty && effectiveEmail.isNotEmpty) {
        effectiveName = effectiveEmail.split('@').first;
      }

      if (mounted) {
        setState(() {
          _userRole = effectiveRole;
          _profileRole = effectiveRole;
          _profileEmail = effectiveEmail;
          _profileName = effectiveName;
        });
      }

      await prefs.setString('userRole', effectiveRole);
      await prefs.setString('userEmail', effectiveEmail);
      await prefs.setString('userName', effectiveName);
      unawaited(DealSubscriptionService.instance.init());
      unawaited(DealClaimStateTracker.init(force: true));
      unawaited(SwipedReelsDealsService.fetchSwipedDeals());
      unawaited(SavedReelsService.syncFromServer(force: true));
      unawaited(
        RedCherryRewardsLauncher.prewarmWalletForAutoSubscribe(
          userId: _myUserId,
          displayName: effectiveName,
          email: effectiveEmail,
          currentCity: _currentCity,
        ),
      );

      final previousUserKey = ReelsRecommendationService.instance.activeUserKey;
      await ReelsRecommendationService.instance.setActiveUser(
        userId: _myUserId?.toString() ?? prefs.getString('userId'),
        username: effectiveName,
        email: effectiveEmail,
      );
      if (previousUserKey != ReelsRecommendationService.instance.activeUserKey) {
        // Account switched: safely dispose pooled controllers and reload user-scoped cache
        FeedVideoManager.disposeAllPooledControllers();
        await FeedPostFollowButton.clearSessionCache(prefs: prefs);
        _nextFeedCursor = null;
        _reelsOffset = 0;
        _hasMoreReels = true;
        await _loadCachedFeedAndReels();
      }

      // Immediately unblock Home UI if cached feed is present; fetch fresh recommendations in background
      if (_homeFeedData.isNotEmpty || _reelsData.isNotEmpty) {
        if (mounted) {
          setState(() {
            _isLoadingApi = false;
          });
        }
      }

      // 3-8. Run network sync and fresh personalized recommendation fetch in background
      // so the Home UI is never blocked waiting for the network.
      unawaited(_runBackgroundSessionAndFeedSync(
        prefs: prefs,
        currentUser: currentUser,
        effectiveRole: effectiveRole,
        effectiveName: effectiveName,
        effectiveEmail: effectiveEmail,
      ));
    } catch (e) {
      debugPrint("LOGCAT_DEBUG: [InitSession] Error in _initializeAuthenticatedSession: $e");
      if (mounted) {
        setState(() {
          _isLoadingApi = false;
        });
      }
    } finally {
      _isSessionInitializing = false;
    }
  }

  Future<void> _runBackgroundSessionAndFeedSync({
    required SharedPreferences prefs,
    required User? currentUser,
    required String effectiveRole,
    required String effectiveName,
    required String effectiveEmail,
  }) async {
    try {
      // 3. Ensure customer user has a valid Reels backend JWT BEFORE calling authenticated endpoints
      // (returns immediately with zero network wait if a valid Reels JWT is already stored).
      if (effectiveRole != 'shopowner') {
        await _syncUserWithBackend();
        _myUserId ??= prefs.getInt('myUserId') ??
            int.tryParse(prefs.getString('userId') ?? '') ??
            FeedPostFollowButton.extractJwtUserId(prefs.getString('jwtToken'));
      }

      // 4. Fire restaurant list & followed restaurants IMMEDIATELY in parallel
      // (never wait behind feed fetch or profile-stats round-trip when userId is known)
      unawaited(_fetchRestaurants());
      if (_myUserId != null) {
        unawaited(_fetchFollowingRestaurants());
      }

      // 5. Fetch profile stats concurrently in background
      unawaited(_fetchProfileStats().then((_) async {
        await ReelsRecommendationService.instance.setActiveUser(
          userId: _myUserId?.toString() ?? prefs.getString('userId'),
          username: _profileName.isNotEmpty ? _profileName : effectiveName,
          email: _profileEmail.isNotEmpty ? _profileEmail : effectiveEmail,
        );
      }).catchError((_) {}));

      // 6. Fetch fresh personalized recommendations in background
      await _fetchFeedFromApi(loadMore: false);

      // 7. Fetch user-specific reels & posts for profile tab
      unawaited(_fetchUserReelsAndPosts());

      // 7.5. Warm-cache MyDD Points notifications once in background so Notifications opens instantly
      unawaited(MyDDAuthService.fetchNotifications(offset: 0, count: 20).then((items) async {
        if (items.isNotEmpty) {
          await prefs.setString('cached_mydd_notifications_v1', jsonEncode(items));
        }
      }).catchError((_) {}));

      // 8. Register push notification token
      if (effectiveName.isNotEmpty) {
        NotificationService().registerTokenForUser(effectiveName);
      }
    } catch (e) {
      debugPrint("LOGCAT_DEBUG: [BgSessionSync] Error: $e");
    } finally {
      if (mounted && _isLoadingApi) {
        setState(() {
          _isLoadingApi = false;
        });
      }
    }
  }

  Future<void> _saveFollowingRestaurantsCache(
    SharedPreferences prefs,
    List<dynamic> list,
  ) async {
    try {
      final encoded = jsonEncode(list);
      final userScope = ReelsRecommendationService.instance.activeUserKey;
      await prefs.setString('cached_following_restaurants_$userScope', encoded);
      await prefs.setString('cached_following_restaurants', encoded);
      await prefs.setString('cached_following_restaurants_owner', userScope);
    } catch (e) {
      debugPrint("Error caching following restaurants: $e");
    }
  }

  void _handleGlobalDeletedPost() {
    final delId = HomeScreen.globalDeletedPostNotifier.value;
    if (delId != null && mounted) {
      removePostFromFeed(delId);
      _fetchUserReelsAndPosts();
    }
  }

  void _handleGlobalPostSettingsChange() {
    final event = HomeScreen.globalPostSettingsNotifier.value;
    if (event != null && mounted) {
      final String? targetId = event['id']?.toString().trim();
      final String? setting = event['setting']?.toString();
      final bool? value = event['value'] == true;
      if (targetId != null && targetId.isNotEmpty && setting != null && value != null) {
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
          updateInList(_homeFeedData);
          updateInList(_reelsData);
          updateInList(_profileReels);
          updateInList(_profilePosts);
        });
      }
    }
  }

  void _handleGlobalLikeStateChange() {
    final event = FeedPostLikeButton.globalLikeNotifier.value;
    if (event == null || !mounted) return;
    if (event['clearAll'] == true) {
      void clearInList(List<Map<String, dynamic>> list) {
        for (final item in list) {
          item['isLiked'] = false;
          item['hasViewerLikeState'] = false;
        }
      }
      clearInList(_homeFeedData);
      clearInList(_reelsData);
      clearInList(_profileReels);
      clearInList(_profilePosts);
      clearInList(_savedReelsData);
      return;
    }
    final String? targetId = event['id']?.toString().trim();
    if (targetId == null || targetId.isEmpty) return;
    final bool isLiked = event['isLiked'] == true;
    final int likesCount = FeedPostLikeButton.parseLikeCount(event['likesCount']);
    final bool likesDisabled = event['likesDisabled'] == true;
    void updateInList(List<Map<String, dynamic>> list) {
      for (final item in list) {
        final itemId = FeedPostLikeButton.resolvePostId(item);
        if (itemId == targetId) {
          item['isLiked'] = isLiked;
          item['likes'] = likesCount.toString();
          item['likesCount'] = likesCount;
          item['hasViewerLikeState'] = true;
          if (likesDisabled) item['likes_disabled'] = true;
        }
      }
    }
    updateInList(_homeFeedData);
    updateInList(_reelsData);
    updateInList(_profileReels);
    updateInList(_profilePosts);
    updateInList(_savedReelsData);
  }

  void _handleGlobalFollowStateChange() {
    final event = FeedPostFollowButton.globalFollowNotifier.value;
    if (event != null && mounted) {
      if (event['batchSync'] == true) {
        return;
      }
      final targetUser = event['username']?.toString().trim();
      final isF = event['isFollowing'] == true;

      if (targetUser != null && targetUser.isNotEmpty) {
        final targetLower = targetUser.toLowerCase();
        Map<String, dynamic>? matchedRegistered;
        for (final r in _registeredRestaurants) {
          if (r is Map) {
            final rn = (r['username'] ?? r['name'] ?? r['restaurantName'] ?? '').toString().trim().toLowerCase();
            if (rn == targetLower) {
              matchedRegistered = Map<String, dynamic>.from(r);
              break;
            }
          }
        }

        setState(() {
          if (_profileName.isNotEmpty && targetLower == _profileName.trim().toLowerCase()) {
            if (isF) {
              _followersCount = (_followersCount == 0) ? 1 : _followersCount + 1;
            } else if (_followersCount > 0) {
              _followersCount--;
            }
          }

          if (isF) {
            final existingIndex = _followingRestaurants.indexWhere((r) {
              final uname = (r['username'] ?? r['name'] ?? r['restaurantName'] ?? '').toString().trim().toLowerCase();
              return uname == targetLower;
            });
            final rawPhoto = (event['userPhoto'] ?? matchedRegistered?['userPhoto'] ?? matchedRegistered?['logo'] ?? '').toString().trim();
            final validPhoto = (rawPhoto.isNotEmpty && !rawPhoto.contains('photo-1568901346375')) ? rawPhoto : '';
            final resolvedId = event['targetUserId'] ?? matchedRegistered?['id'];
            final resolvedShopId = (event['shopId'] ?? matchedRegistered?['shopId'] ?? '').toString().trim();
            if (existingIndex == -1) {
              _followingRestaurants.insert(0, {
                if (matchedRegistered != null) ...matchedRegistered,
                if (resolvedId != null) 'id': resolvedId,
                'username': matchedRegistered?['username']?.toString().trim().isNotEmpty == true
                    ? matchedRegistered!['username'].toString().trim()
                    : targetUser,
                'name': matchedRegistered?['username']?.toString().trim().isNotEmpty == true
                    ? matchedRegistered!['username'].toString().trim()
                    : targetUser,
                'restaurantName': targetUser,
                'userPhoto': validPhoto,
                'logo': validPhoto,
                if (resolvedShopId.isNotEmpty) 'shopId': resolvedShopId,
                'followedAt': DateTime.now().toUtc().toIso8601String(),
              });
            } else {
              final existing = _followingRestaurants[existingIndex];
              if (existing is Map) {
                if (resolvedId != null && existing['id'] == null) existing['id'] = resolvedId;
                if (resolvedShopId.isNotEmpty && (existing['shopId'] ?? '').toString().isEmpty) {
                  existing['shopId'] = resolvedShopId;
                }
                if (validPhoto.isNotEmpty && (existing['userPhoto'] ?? '').toString().isEmpty) {
                  existing['userPhoto'] = validPhoto;
                  existing['logo'] = validPhoto;
                }
                if (event['skipRefetch'] != true) {
                  existing['followedAt'] = DateTime.now().toUtc().toIso8601String();
                  if (existingIndex > 0) {
                    _followingRestaurants.removeAt(existingIndex);
                    _followingRestaurants.insert(0, existing);
                  }
                }
              }
            }
          } else {
            _followingRestaurants.removeWhere((r) {
              final uname = (r['username'] ?? r['name'] ?? r['restaurantName'] ?? '').toString().trim().toLowerCase();
              return uname == targetLower;
            });
          }
          _followingCount = _followingRestaurants.length;
        });

        ReelsRecommendationService.instance.recordFollowChange(targetUser, isF);
        SharedPreferences.getInstance().then((prefs) {
          _saveFollowingRestaurantsCache(prefs, _followingRestaurants);
        }).catchError((_) {});
      }
      if (event['skipRefetch'] != true) {
        _fetchFollowingRestaurants();
        _fetchProfileStats();
      }
    }
  }

  Set<String> _getFollowedShopNamesSet() {
    final names = <String>{};
    for (final r in _followingRestaurants) {
      if (r is Map) {
        final uname = (r['username'] ?? r['name'] ?? r['restaurantName'] ?? '').toString().trim();
        if (uname.isNotEmpty) names.add(uname);
      }
    }
    return names;
  }

  Set<String> _getSuspendedShopNamesSet() {
    final names = <String>{};
    for (final r in _registeredRestaurants) {
      if (r is Map) {
        final status = (r['status'] ?? r['accountStatus'] ?? '').toString().trim().toLowerCase();
        final isSuspended = r['isSuspended'] == true ||
            r['shopSuspended'] == true ||
            status == 'suspended' ||
            status == 'deactivated' ||
            status == 'banned' ||
            status == 'deleted';
        if (isSuspended) {
          final uname = (r['username'] ?? r['name'] ?? r['restaurantName'] ?? '').toString().trim();
          if (uname.isNotEmpty) {
            names.add(ReelsRecommendationService.normalizeKey(uname));
            names.add(ReelsRecommendationService.normalizeCompact(uname));
          }
        }
      }
    }
    return names;
  }

  void _handleRecommendationSignalsChanged() {
    if (!mounted || _isShopUser()) return;
    final followedSet = _getFollowedShopNamesSet();
    bool changed = false;
    if (_reelsData.length > 1) {
      final rerankedReels = ReelsRecommendationService.instance.rerankUpcomingReels(
        _reelsData,
        focusedIndex: _focusedReelIndex,
        extraFollowedShops: followedSet,
      );
      _reelsData
        ..clear()
        ..addAll(rerankedReels);
      changed = true;
    }
    if (changed && mounted) {
      setState(() {});
    }
  }

  Future<void> _loadCachedConversations() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final myUsername = _profileName.isNotEmpty
          ? _profileName
          : (prefs.getString('userName') ?? prefs.getString('username') ?? prefs.getString('userEmail')?.split('@').first ?? 'balt.user');
      final cachedJson = prefs.getString('cached_conversations_$myUsername');
      if (cachedJson != null && cachedJson.isNotEmpty) {
        final List<dynamic> list = jsonDecode(cachedJson);
        if (mounted) {
          setState(() {
            _cachedConversationsList = list;
            _isConversationsLoaded = true;
          });
        }
      }
    } catch (e) {
      debugPrint('Load cached conversations error: $e');
    }
  }

  bool _isSamePost(Map<String, dynamic> a, Map<String, dynamic> b) => isSameFeedPost(a, b);

  List<Map<String, dynamic>> _deduplicateMediaList(List<Map<String, dynamic>> list) {
    final List<Map<String, dynamic>> result = [];
    for (final item in list) {
      final existingIndex = result.indexWhere((r) => _isSamePost(r, item));
      if (existingIndex == -1) {
        result.add(item);
      } else {
        final existing = result[existingIndex];
        if (item['localVideoPath'] != null && existing['localVideoPath'] == null) existing['localVideoPath'] = item['localVideoPath'];
        if (item['localImagePath'] != null && existing['localImagePath'] == null) existing['localImagePath'] = item['localImagePath'];
        if (item['videoClips'] != null && existing['videoClips'] == null) existing['videoClips'] = item['videoClips'];
        if (item['audioClips'] != null && existing['audioClips'] == null) existing['audioClips'] = item['audioClips'];
      }
    }
    return result;
  }

  Map<String, dynamic> _cleanItemForJson(Map<String, dynamic> item) => cleanFeedItemForJson(item);

  Future<void> _fetchUserReelsAndPosts() async {
    final prefs = await SharedPreferences.getInstance();
    final name = _profileName.isNotEmpty ? _profileName : (prefs.getString('userName') ?? '');

    final rawDeletedIds = prefs.getStringList('deleted_reel_ids') ?? [];
    final deletedIds = rawDeletedIds.where((k) => !isGenericMediaUrl(k) && !k.contains('_')).toSet();

    bool isDeletedItem(Map<String, dynamic> item) {
      final id = item['id']?.toString().trim();
      if (id != null && id.isNotEmpty && deletedIds.contains(id)) return true;
      final serverId = item['serverId']?.toString().trim();
      if (serverId != null && serverId.isNotEmpty && deletedIds.contains(serverId)) return true;
      final feedItemId = item['feedItemId']?.toString().trim();
      if (feedItemId != null && feedItemId.isNotEmpty && deletedIds.contains(feedItemId)) return true;
      return false;
    }

    // Load cached profile reels & posts instantly
    try {
      final cachedProfileReels = prefs.getString('cached_profile_reels_$name');
      final cachedProfilePosts = prefs.getString('cached_profile_posts_$name');
      if (cachedProfileReels != null) {
        final List<dynamic> dec = jsonDecode(cachedProfileReels);
        _profileReels = _deduplicateMediaList(dec
            .map((e) => Map<String, dynamic>.from(e as Map))
            .where((item) => !isDeletedItem(item))
            .toList());
      }
      if (cachedProfilePosts != null) {
        final List<dynamic> dec = jsonDecode(cachedProfilePosts);
        _profilePosts = _deduplicateMediaList(dec
            .map((e) => Map<String, dynamic>.from(e as Map))
            .where((item) => !isDeletedItem(item))
            .toList());
      }
      if (_profileReels.isEmpty && _profilePosts.isEmpty) {
        final List<String> localSaved = prefs.getStringList('local_shared_reels') ?? [];
        if (localSaved.isNotEmpty) {
          final List<Map<String, dynamic>> localItems = localSaved
              .map((s) => jsonDecode(s) as Map<String, dynamic>)
              .where((item) => !isDeletedItem(item))
              .toList();
          _profileReels = _deduplicateMediaList(localItems.where((i) => i['type'] == 'REEL').toList());
          _profilePosts = _deduplicateMediaList(localItems.where((i) => i['type'] == 'POST').toList());
        }
      }
    } catch (e) {
      debugPrint("LOGCAT_DEBUG: [Profile] Error loading cached media: $e");
    }

    if (name.isEmpty) return;

    try {
      final token = await FeedPostFollowButton.ensureReelsBackendJwt(prefs);
      final viewerId = FeedPostFollowButton.extractJwtUserId(token) ?? _myUserId;
      final viewerUsername = (_profileName.isNotEmpty
              ? _profileName
              : (prefs.getString('userName') ?? prefs.getString('username') ?? ''))
          .trim();
      final queryParams = <String, String>{
        'limit': '50',
        'username': name,
        if (_myUserId != null) 'userId': '$_myUserId',
        if (viewerId != null && viewerId > 0) 'viewerId': '$viewerId',
        if (viewerUsername.isNotEmpty) 'viewerUsername': viewerUsername,
      };
      final uri = Uri.parse('${ApiConfig.baseUrl}/user/reels').replace(queryParameters: queryParams);
      debugPrint("LOGCAT_DEBUG: [Profile] Fetching profile media for user: $name");
      final response = await http.get(
        uri,
        headers: {if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token'},
      );
      if (response.statusCode == 200) {
        final List<dynamic> rawMedia = jsonDecode(response.body);
        final List<Map<String, dynamic>> parsedReels = [];
        final List<Map<String, dynamic>> parsedPosts = [];

        final localSaved = prefs.getStringList('local_shared_reels') ?? [];
        final List<Map<String, dynamic>> localSavedItems = [];
        for (final s in localSaved) {
          try {
            final m = jsonDecode(s) as Map<String, dynamic>;
            final mid = m['id']?.toString().trim();
            if (!isDeletedItem(m) && (mid == null || !deletedIds.contains(mid))) {
              localSavedItems.add(m);
            }
          } catch (_) {}
        }

        for (final item in rawMedia) {
          final itemId = item['id']?.toString().trim();
          final rawMediaUrl = (item['mediaUrl'] ?? item['url'] ?? item['fileUrl'] ?? item['mediaPath'] ?? item['image'] ?? item['coverImage'] ?? item['thumbnailUrl'] ?? item['thumbnail'] ?? item['customCoverPath'] ?? item['coverUrl'] ?? '').toString().trim();
          final videoUrl = (item['videoUrl'] ?? item['dealVideo'] ?? (rawMediaUrl.endsWith('.mp4') ? rawMediaUrl : '')).toString().trim();
          final imageUrl = (item['imageUrl'] ?? item['productImage'] ?? item['dealImage'] ?? item['image'] ?? (!rawMediaUrl.endsWith('.mp4') ? rawMediaUrl : '')).toString().trim();

          if (itemId != null && itemId.isNotEmpty && deletedIds.contains(itemId)) continue;
          if (item is Map && isDeletedItem(Map<String, dynamic>.from(item))) continue;

          final rawType = (item['type'] ?? 'REEL').toString().toUpperCase();
          final bool hasValidVideo = videoUrl.isNotEmpty && (videoUrl.startsWith('http') || videoUrl.endsWith('.mp4'));
          final isPost = rawType == 'POST' || rawType == 'POSE' || rawType == 'PHOTO';
          final id = item['id'];
          
          final Map<String, dynamic> mediaItem = Map<String, dynamic>.from(item is Map ? item : {});
          mediaItem['id'] = id;
          mediaItem['type'] = isPost ? 'POST' : 'REEL';
          mediaItem['videoUrl'] = isPost ? (videoUrl.endsWith('.mp4') ? videoUrl : null) : videoUrl;
          mediaItem['imageUrl'] = imageUrl.isNotEmpty ? imageUrl : (isPost && videoUrl.isNotEmpty ? videoUrl : (rawMediaUrl.isNotEmpty ? rawMediaUrl : ''));
          mediaItem['caption'] = item['caption'] ?? '';
          mediaItem['username'] = item['userName'] ?? item['username'] ?? _profileName;
          mediaItem['userPhoto'] = item['userPhoto'] ?? _profilePhotoUrl;
          mediaItem['musicName'] = item['musicName'] ?? 'Original Sound - ${_profileName.isNotEmpty ? _profileName : "Balt"}';
          mediaItem['likes'] = (item['likesCount'] ?? item['likes'] ?? '0').toString();
          mediaItem['likesCount'] = FeedPostLikeButton.parseLikeCount(item['likesCount'] ?? item['likes']);
          mediaItem['comments'] = item['commentsCount'] ?? item['comments'] ?? '0';
          mediaItem['shares'] = item['sharesCount'] ?? item['shares'] ?? '0';
          mediaItem['views'] = item['viewsCount'] ?? item['views'] ?? '0';
          mediaItem['isLiked'] = item['isLiked'] == true;
          mediaItem['hasViewerLikeState'] = item['hasViewerLikeState'] == true;
          FeedPostLikeButton.syncFromServer(mediaItem, prefs: prefs);
          mediaItem['comments_disabled'] = item['comments_disabled'] == true || item['comments_disabled'] == 1 || item['comments_disabled'] == '1' || item['comments_disabled'] == 'true';
          mediaItem['likes_disabled'] = item['likes_disabled'] == true || item['likes_disabled'] == 1 || item['likes_disabled'] == '1' || item['likes_disabled'] == 'true';
          mediaItem['shares_disabled'] = item['shares_disabled'] == true || item['shares_disabled'] == 1 || item['shares_disabled'] == '1' || item['shares_disabled'] == 'true';

          for (final l in localSavedItems) {
            if (_isSamePost(l, mediaItem)) {
              if (l['localVideoPath'] != null) mediaItem['localVideoPath'] = l['localVideoPath'];
              if (l['localImagePath'] != null) mediaItem['localImagePath'] = l['localImagePath'];
              if (l['videoClips'] != null) mediaItem['videoClips'] = l['videoClips'];
              if (l['audioClips'] != null) mediaItem['audioClips'] = l['audioClips'];
              if (l['textClips'] != null) mediaItem['textClips'] = l['textClips'];
              if (l['stickers'] != null) mediaItem['stickers'] = l['stickers'];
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

        // Also add any local unpublished/pending reels for this user
        final nameLower = name.trim().toLowerCase();
        final emailLower = (_profileEmail.isNotEmpty ? _profileEmail : (prefs.getString('userEmail') ?? '')).trim().toLowerCase();
        for (final l in localSavedItems) {
          if (isDeletedItem(l)) continue;
          final u = (l['username'] ?? l['userName'] ?? '').toString().trim().toLowerCase();
          final bool isMyItem = nameLower.isEmpty || u == nameLower || u.replaceAll(' ', '') == nameLower.replaceAll(' ', '') || (emailLower.isNotEmpty && (u == emailLower || u == emailLower.split('@').first));
          if (isMyItem) {
            final rawType = (l['type'] ?? 'REEL').toString().toUpperCase();
            final lVid = (l['videoUrl'] ?? l['localVideoPath'] ?? '').toString().trim();
            final bool hasValidVideo = lVid.isNotEmpty && (lVid.startsWith('http') || lVid.endsWith('.mp4') || File(lVid).existsSync());
            final isPost = rawType == 'POST' || rawType == 'PHOTO' || rawType == 'IMAGE';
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

        if (mounted) {
          setState(() {
            _profileReels = uniqueReels;
            _profilePosts = uniquePosts;
          });
        }
        try {
          prefs.setString('cached_profile_reels_$name', jsonEncode(uniqueReels));
          prefs.setString('cached_profile_posts_$name', jsonEncode(uniquePosts));
        } catch (_) {}
      }
    } catch (e) {
      debugPrint("LOGCAT_DEBUG: [Profile] Error fetching media: $e");
    } finally {
      if (mounted) {
        setState(() {
          _isLoadingProfileMedia = false;
        });
      }
    }
  }


  static const String _googleMapsApiKey = 'AIzaSyASiTb1ARp9DmK4Z7sU65ICD6ukJztcsmo';
  String _currentCity = 'London';
  bool _isDetectingLocation = false;
  DateTime? _manualCitySelectedAt;

  void _setupDeviceLocationChannel() {
    baltDeviceLocationChannel.setMethodCallHandler((call) async {
      if (call.method == 'onLocationChanged' && call.arguments is Map) {
        if (_manualCitySelectedAt != null &&
            DateTime.now().difference(_manualCitySelectedAt!) < const Duration(minutes: 10)) {
          return;
        }
        final raw = Map<dynamic, dynamic>.from(call.arguments as Map);
        final lat = (raw['lat'] as num?)?.toDouble();
        final lng = (raw['lng'] as num?)?.toDouble();
        if (lat == null || lng == null || (lat == 0 && lng == 0)) return;
        String area = (raw['area'] ?? '').toString().trim();
        String city = (raw['city'] ?? '').toString().trim();
        if (area.isEmpty || (city.isNotEmpty && area.toLowerCase() == city.toLowerCase())) {
          final rev = await reverseGeocodeCoordinates(lat, lng);
          if ((rev['area'] ?? '').trim().isNotEmpty) {
            area = rev['area']!.trim();
          }
          if (city.isEmpty) {
            city = (rev['city'] ?? rev['region'] ?? '').trim();
          }
        }
        final resolvedLabel = area.isNotEmpty ? area : city;
        if (resolvedLabel.isNotEmpty) {
          await _applyDetectedCity(
            resolvedLabel,
            lat: lat,
            lng: lng,
            permissionGranted: true,
            source: 'gps_live',
          );
        }
      }
    });
  }

  Future<void> _applyDetectedCity(
    String rawCity, {
    double? lat,
    double? lng,
    required bool permissionGranted,
    required String source,
  }) async {
    final city = rawCity.trim();
    if (city.isEmpty) return;

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('user_selected_city', city);
    if (lat != null && lng != null && !(lat == 0 && lng == 0)) {
      await prefs.setDouble('smart_reels_user_lat', lat);
      await prefs.setDouble('smart_reels_user_lng', lng);
    }

    final bool changed = _currentCity.trim().toLowerCase() != city.toLowerCase();
    if (changed && mounted) {
      debugPrint("LOGCAT_DEBUG: [Location] Auto-updated city ($source): '$_currentCity' -> '$city' ($lat, $lng)");
      setState(() {
        _currentCity = city;
      });
    }

    ReelsRecommendationService.instance.updateUserLocation(
      lat: lat,
      lng: lng,
      city: city,
      permissionGranted: permissionGranted,
    );
  }

  Future<void> _detectCurrentLocation({
    bool requestPermissionIfNeeded = true,
    bool isAutoRefresh = false,
  }) async {
    if (_isDetectingLocation) return;
    if (isAutoRefresh &&
        _manualCitySelectedAt != null &&
        DateTime.now().difference(_manualCitySelectedAt!) < const Duration(minutes: 10)) {
      return;
    }
    if (mounted) setState(() => _isDetectingLocation = true);

    try {
      bool granted = false;
      if (requestPermissionIfNeeded) {
        granted = await ReelsRecommendationService.instance.requestLocationPermission();
      } else {
        try {
          final status = await Permission.locationWhenInUse.status;
          granted = status.isGranted || status.isLimited;
          ReelsRecommendationService.instance.setLocationPermissionGranted(granted);
        } catch (_) {
          granted = false;
        }
      }

      if (granted) {
        unawaited(
          baltDeviceLocationChannel.invokeMethod('startLocationUpdates').catchError((_) {}),
        );
      } else {
        debugPrint("LOGCAT_DEBUG: [Location] GPS permission not granted; falling back to IP geolocation.");
        ReelsRecommendationService.instance.setLocationPermissionGranted(false);
      }

      // 1. Fresh device GPS + native Android Geocoder -> Nominatim zoom=18 -> BigDataCloud -> IP fallback
      final detected = await detectRealUserLocation(preferFreshGps: true);
      if (detected != null) {
        final resolvedLocation = detected.bestExactLabel;
        if (resolvedLocation.isNotEmpty && resolvedLocation != 'Current Location') {
          await _applyDetectedCity(
            resolvedLocation,
            lat: detected.lat,
            lng: detected.lng,
            permissionGranted: granted,
            source: detected.source,
          );
          return;
        }
      }
    } catch (e) {
      debugPrint("LOGCAT_DEBUG: [Location] Auto-detection error: $e");
    } finally {
      if (mounted) setState(() => _isDetectingLocation = false);
    }
  }

  void _showLocationSelectorBottomSheet() async {
    debugPrint("LOGCAT_DEBUG: [HomeScreen] Opening Balt Map Location Picker Screen...");
    final selectedCity = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (context) => BaltMapLocationPickerScreen(initialCity: _currentCity),
      ),
    );

    if (selectedCity != null && selectedCity.isNotEmpty && mounted) {
      debugPrint("LOGCAT_DEBUG: [HomeScreen] Location updated from Map: '$selectedCity'");
      _manualCitySelectedAt = DateTime.now();
      setState(() {
        _currentCity = selectedCity;
      });
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('user_selected_city', selectedCity);
      ReelsRecommendationService.instance.updateUserLocation(
        city: selectedCity,
        permissionGranted: true,
      );
      _fetchFeedFromApi(loadMore: false);
    }
  }

  Future<void> _loadUserRole() async {
    final prefs = await SharedPreferences.getInstance();
    final savedEmail = (prefs.getString('userEmail') ?? '').trim();
    final savedName = (prefs.getString('userName') ?? prefs.getString('username') ?? '').trim();
    final bool isDetAdmin = savedEmail.toLowerCase() == 'admin123@gmail.com' ||
        savedEmail.toLowerCase() == 'admin123' ||
        savedName.toLowerCase() == 'admin123';
    final String roleToSet = isDetAdmin ? 'admin' : 'user';
    await prefs.setString('userRole', roleToSet);
    final savedCity = prefs.getString('user_selected_city');
    setState(() {
      _userRole = roleToSet;
      _profileName = savedName;
      _profileEmail = savedEmail;
      _profilePassword = prefs.getString('userPassword') ?? '';
      _profileRole = roleToSet;
      _shopCoverUrl = prefs.getString('shopCoverImage') ?? prefs.getString('profile_cover_$_profileName') ?? '';
      _shopownerLocation = prefs.getString('userLocation') ?? prefs.getString('shopLocation') ?? prefs.getString('location') ?? '';
      _shopownerAddress = prefs.getString('userAddress') ?? prefs.getString('shopAddress') ?? prefs.getString('address') ?? '';
      _shopownerOpeningHours = prefs.getString('userOpeningHours') ?? prefs.getString('shopOpeningHours') ?? prefs.getString('openingHours') ?? '';
      
      final allKeys = prefs.getKeys();
      for (final key in allKeys) {
        if (key.startsWith('profile_cover_')) {
          final target = key.replaceFirst('profile_cover_', '').toLowerCase().trim();
          final val = prefs.getString(key);
          if (val != null && val.isNotEmpty) {
            _restaurantCovers[target] = val;
          }
        }
      }
      if (_shopCoverUrl.isNotEmpty && _profileName.isNotEmpty) {
        _restaurantCovers[_profileName.toLowerCase().trim()] = _shopCoverUrl;
      }
      if (savedCity != null && savedCity.isNotEmpty) {
        _currentCity = savedCity;
      }
    });

    final nameToRegister = _profileName.isNotEmpty
        ? _profileName
        : (prefs.getString('userName') ?? prefs.getString('username') ?? prefs.getString('userEmail')?.split('@').first ?? '');
    if (nameToRegister.isNotEmpty) {
      NotificationService().registerTokenForUser(nameToRegister);
      if (_profilePassword.isEmpty || _profileEmail.isEmpty) {
        http.get(Uri.parse('${ApiConfig.baseUrl}/auth/user-by-name/${Uri.encodeComponent(nameToRegister)}')).then((res) {
          if (res.statusCode == 200) {
            final uData = jsonDecode(res.body);
            final fetchedEmail = (uData['email'] ?? '').toString().trim();
            final fetchedPass = (uData['password'] ?? '').toString().trim();
            if (fetchedEmail.isNotEmpty) {
              _profileEmail = fetchedEmail;
              prefs.setString('userEmail', fetchedEmail);
            }
            if (fetchedPass.isNotEmpty) {
              _profilePassword = fetchedPass;
              prefs.setString('userPassword', fetchedPass);
            }
            if (mounted) setState(() {});
          }
        }).catchError((_) {});
      }
    }
    _detectCurrentLocation();
  }

  Future<void> _syncUserWithBackend() async {
    try {
      if (_userRole == 'shopowner') {
        debugPrint("MYSQL_LOG: [HomeScreen] User is shopowner, skipping customer sync");
        return;
      }
      final prefs = await SharedPreferences.getInstance();
      final fbUser = FirebaseAuth.instance.currentUser;
      final hadValidJwt = FeedPostFollowButton.isReelsBackendJwt(prefs.getString('jwtToken'));
      final token = await FeedPostFollowButton.ensureReelsBackendJwt(
        prefs,
        fallbackEmail: _profileEmail.isNotEmpty ? _profileEmail : fbUser?.email,
        fallbackMobile: fbUser?.phoneNumber,
        fallbackName: _profileName.isNotEmpty ? _profileName : fbUser?.displayName,
      );
      if (token != null) {
        final uid = FeedPostFollowButton.extractJwtUserId(token);
        if (uid != null && _myUserId != uid) {
          _myUserId = uid;
          if (!hadValidJwt) {
            debugPrint("MYSQL_LOG: [HomeScreen] Upgraded session to valid Reels backend JWT (userId=$uid)");
          }
        }
      } else {
        debugPrint("MYSQL_LOG: [HomeScreen] Sync skipped: no email/phone available yet");
      }
    } catch (e, stack) {
      debugPrint("MYSQL_LOG: [HomeScreen] Error syncing to MySQL: $e");
      debugPrint("MYSQL_LOG: [HomeScreen] Stacktrace: $stack");
    }
  }

  void _handleRewardsEnabledChanged() {
    final next = MonetizationService.instance.rewardsEnabledNotifier.value;
    if (!mounted || next == _rewardsEnabled) return;
    setState(() {
      _rewardsEnabled = next;
      if (!next && _activeNavIndex == 5) {
        _activeNavIndex = 0;
        _isRewardsAtRoot = true;
      }
    });
  }

  void _handleSubscriptionCashbackBanner() {
    final msg =
        RedCherrySubscriptionCashbackBridge.instance.bannerNotifier.value;
    if (msg == null || msg.isEmpty || !mounted) return;
    RedCherrySubscriptionCashbackBridge.instance.bannerNotifier.value = null;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: const Color(0xFF059669),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 5),
        content: Row(
          children: [
            const Icon(Icons.workspace_premium_rounded, color: Colors.white),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                msg,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    FeedVideoManager.setHomeScrolling(false);
    WidgetsBinding.instance.removeObserver(this);
    _authSubscription?.cancel();
    _chatNotificationTimer?.cancel();
    _sessionWatchdogTimer?.cancel();
    NotificationService.notificationTapNotifier.removeListener(_handleNotificationTap);
    RedCherrySubscriptionCashbackBridge.instance.bannerNotifier
        .removeListener(_handleSubscriptionCashbackBanner);
    MonetizationService.instance.rewardsEnabledNotifier
        .removeListener(_handleRewardsEnabledChanged);
    RedCherrySubscriptionCashbackBridge.instance.setOpenPassSheetHandler(null);
    HomeScreen.newPostNotifier.removeListener(_handleNewPost);
    HomeScreen.globalDeletedPostNotifier.removeListener(_handleGlobalDeletedPost);
    HomeScreen.globalPostSettingsNotifier.removeListener(_handleGlobalPostSettingsChange);
    FeedPostFollowButton.globalFollowNotifier.removeListener(_handleGlobalFollowStateChange);
    FeedPostLikeButton.globalLikeNotifier.removeListener(_handleGlobalLikeStateChange);
    ReelsRecommendationService.instance.signalsChangedNotifier.removeListener(_handleRecommendationSignalsChanged);
    _homeFeedScrollController.dispose();
    _feedPageController.dispose();
    _restaurantSearchController.dispose();
    _inlineDealsController.dispose();
    _tutorialManager.dispose();
    FeedVideoManager.disposeAllPooledControllers();
    baltDeviceLocationChannel.setMethodCallHandler(null);
    unawaited(baltDeviceLocationChannel.invokeMethod('stopLocationUpdates').catchError((_) {}));
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _verifyUserAccountStatus();
      _syncLiveReelSettings();
      unawaited(MonetizationService.instance.fetchConfig(forceRefresh: true));
      unawaited(DealSubscriptionService.instance.refreshFromServer());
      unawaited(_detectCurrentLocation(requestPermissionIfNeeded: false, isAutoRefresh: true));
      if (_activeNavIndex == 0) {
        unawaited(_checkForNewFollowedShopPosts());
      }
    }
  }


  OnboardingTutorialStep? _buildActiveTutorialStep() {
    if (!_tutorialManager.isVisible ||
        _activeNavIndex != 0 ||
        _showInlineWallet ||
        _isAdminUser ||
        _userRole == 'shopowner') {
      return null;
    }

    if (_tutorialManager.activeStepId == TutorialManager.stepWallet) {
      return OnboardingTutorialStep(
        id: TutorialManager.stepWallet,
        targetKey: _tutorialWalletTargetKey,
        shape: OnboardingSpotlightShape.circle,
        padding: 6.0,
        messagePrefix: 'Tap here to open\nyour ',
        messageHighlight: 'Wallet!',
        primaryActionLabel: 'Next',
        stepNumber: 1,
        totalSteps: 2,
      );
    }

    if (_tutorialManager.activeStepId == TutorialManager.stepFollowing) {
      final bool hasFollowButton =
          _tutorialFollowingTargetKey.currentContext != null;
      return OnboardingTutorialStep(
        id: TutorialManager.stepFollowing,
        targetKey: hasFollowButton
            ? _tutorialFollowingTargetKey
            : _tutorialStoriesBarKey,
        shape: OnboardingSpotlightShape.roundedRect,
        padding: 6.0,
        borderRadius: 12.0,
        messagePrefix: 'Follow your ',
        messageHighlight: 'favourite shops',
        messageSuffix: '\nand discover more!',
        primaryActionLabel: 'Got It',
        stepNumber: 2,
        totalSteps: 2,
      );
    }

    return null;
  }

  @override
  Widget build(BuildContext context) {
    final HnfAppColors hnf = HnfAppColors.of(context);
    final bool isAppDark = Theme.of(context).brightness == Brightness.dark;
    final bool isReelsOrAdminDark = _isAdminUser || _activeNavIndex == 1;
    final bool isLightCanvas = !isReelsOrAdminDark && !isAppDark;
    final Color scaffoldBg = isReelsOrAdminDark ? Colors.black : hnf.surface;

    return ListenableBuilder(
      listenable: _tutorialManager,
      builder: (context, _) {
        final activeTutorialStep = _buildActiveTutorialStep();
        return PopScope(
          canPop: (_activeNavIndex == 0 &&
                  !_showInlineWallet &&
                  !_showInlineDeals &&
                  activeTutorialStep == null) ||
              _isAdminUser,
          onPopInvokedWithResult: (didPop, result) {
            if (didPop) return;
            _handleBackPress();
          },
          child: AnnotatedRegion<SystemUiOverlayStyle>(
            value: isLightCanvas
                ? SystemUiOverlayStyle.dark.copyWith(
                    statusBarColor: Colors.transparent,
                    statusBarIconBrightness: Brightness.dark,
                    statusBarBrightness: Brightness.light,
                    systemNavigationBarColor: Colors.transparent,
                    systemNavigationBarIconBrightness: Brightness.dark,
                    systemNavigationBarContrastEnforced: false,
                  )
                : SystemUiOverlayStyle.light.copyWith(
                    statusBarColor: Colors.transparent,
                    statusBarIconBrightness: Brightness.light,
                    statusBarBrightness: Brightness.dark,
                    systemNavigationBarColor: isReelsOrAdminDark
                        ? const Color(0xFF0B0C0E)
                        : Colors.transparent,
                    systemNavigationBarIconBrightness: Brightness.light,
                    systemNavigationBarContrastEnforced: false,
                  ),
            child: Stack(
              children: [
                Scaffold(
                  backgroundColor: scaffoldBg,
                  extendBody: !_isAdminUser &&
                      _activeNavIndex != 1 &&
                      !(_activeNavIndex == 5 && !_isRewardsAtRoot),
                  body: _buildBody(),
                  bottomNavigationBar:
                      (!_isAdminUser && _activeNavIndex == 5 && !_isRewardsAtRoot)
                          ? null
                          : _buildBottomNavigationBar(),
                ),
                if (activeTutorialStep != null)
                  Positioned.fill(
                    child: Material(
                      type: MaterialType.transparency,
                      child: OnboardingTutorialOverlay(
                        step: activeTutorialStep,
                        onSkip: () => _tutorialManager.skipTutorial(),
                        onPrimaryAction: () {
                          if (activeTutorialStep.id == TutorialManager.stepWallet) {
                            _tutorialManager.completeWalletStep(
                              advanceImmediately: true,
                            );
                          } else {
                            _tutorialManager.completeFollowingStep();
                          }
                        },
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _openRedCherryRewards() {
    if (_activeNavIndex == 5) {
      _rewardsNavKey.currentState?.popUntil((route) => route.isFirst);
      return;
    }
    FeedVideoManager.stopAll();
    ReelAudioManager.stopAll();
    if (!_hasOpenedRewardsTab) {
      _hasOpenedRewardsTab = true;
    }
    _switchTab(5);
  }

  Widget _buildCenterRewardsNavButton(
    bool isWhiteTheme,
    Color activeColor,
    Color inactiveColor,
    Color activePillColor,
  ) {
    final bool isActive = _activeNavIndex == 5;
    final Color iconColor = isActive ? activeColor : inactiveColor;
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _openRedCherryRewards,
        child: Center(
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            width: 64,
            height: 46,
            padding: const EdgeInsets.symmetric(horizontal: 4),
            decoration: BoxDecoration(
              color: isActive ? activePillColor : Colors.transparent,
              borderRadius: BorderRadius.circular(24),
            ),
            alignment: Alignment.center,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  isActive
                      ? Icons.card_giftcard_rounded
                      : Icons.card_giftcard_outlined,
                  color: iconColor,
                  size: 20,
                ),
                const SizedBox(height: 1.5),
                Text(
                  'Rewards',
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.visible,
                  style: TextStyle(
                    color: iconColor,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    height: 1.0,
                    letterSpacing: -0.1,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_isAdminUser) {
      return const NewMediaScreen(isStandaloneAdmin: true);
    }
    return IndexedStack(
      index: _activeNavIndex.clamp(0, 5),
      children: [
        _buildHomeFeedTab(),
        _buildReelsTab(),
        _buildSearchTab(),
        _userRole == 'shopowner' ? _buildChatListTab() : _buildRestaurantsTab(),
        _buildProfileTab(),
        _hasOpenedRewardsTab
            ? RedCherryRewardsEmbeddedTab(
                navigatorKey: _rewardsNavKey,
                onAtRootChanged: (atRoot) {
                  if (_isRewardsAtRoot != atRoot && mounted) {
                    setState(() => _isRewardsAtRoot = atRoot);
                  }
                },
                userId: _myUserId,
                displayName: _profileName,
                email: _profileEmail,
                currentCity: _currentCity,
              )
            : const SizedBox.shrink(),
      ],
    );
  }

  Widget _buildChatListScreenWrapper() {
    return ChatListTab(
      isConversationsLoaded: _isConversationsLoaded,
      cachedConversationsList: List<Map<String, dynamic>>.from(_cachedConversationsList.whereType<Map<String, dynamic>>()),
      showBackButton: true,
      onBackPress: () => Navigator.pop(context),
      onRefresh: () async {
        await _pollChatAndNotificationsOnce();
        if (mounted) setState(() {});
      },
    );
  }


  Widget _buildChatListTab() {
    return ChatListTab(
      isConversationsLoaded: _isConversationsLoaded,
      cachedConversationsList: List<Map<String, dynamic>>.from(_cachedConversationsList.whereType<Map<String, dynamic>>()),
      onRefresh: () async {
        await _pollChatAndNotificationsOnce();
        if (mounted) setState(() {});
      },
    );
  }


  Widget _buildSearchTab() {
    return SearchTab(
      homeFeedData: _homeFeedData,
      reelsData: _reelsData,
      registeredRestaurants: List<Map<String, dynamic>>.from(_registeredRestaurants.whereType<Map<String, dynamic>>()),
      onNavigateToReel: _navigateToReelInTab,
      onBack: _rewardsEnabled ? _handleBackPress : null,
    );
  }

  Widget _buildBottomNavigationBar() {
    if (_isAdminUser) {
      return Container(
        color: Colors.black,
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: SafeArea(
          top: false,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _buildCreateButton(),
            ],
          ),
        ),
      );
    }
    // Dynamic navigation bar controlled by Admin Panel -> Rewards toggle:
    // - Rewards ON: center shows crimson Rewards badge (+ top-right Search)
    // - Rewards OFF: center restores Search (top-right Search hidden)
    // - Reels tab always uses the clean docked full-width dark bar
    return CurvedRewardsBottomBar(
      activeIndex: _activeNavIndex,
      isShopOwner: _userRole == 'shopowner',
      profilePhotoUrl: _profilePhotoUrl,
      onSelectTab: _switchTab,
      onTapRewards: _openRedCherryRewards,
      onTapSearch: () => _switchTab(2),
      onTapCreate: _openCreateMediaScreen,
      rewardsEnabled: _rewardsEnabled,
      isDockedDark: _activeNavIndex == 1,
    );
  }

  Future<void> _openCreateMediaScreen() async {
    ReelAudioManager.stopAll();
    setState(() {
      _isAddPageOpen = true;
    });
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const NewMediaScreen()),
    );
    if (mounted) {
      setState(() {
        _isAddPageOpen = false;
      });
    }
  }

  Widget _buildProfileNavItem(
    Color activeCol,
    Color inactiveCol,
    Color activePillColor,
  ) {
    final bool isActive = _activeNavIndex == 4;
    final String photo = _profilePhotoUrl.trim();
    final bool hasAvatar = photo.startsWith('http');
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _switchTab(4),
        child: Center(
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            width: 58,
            height: 44,
            decoration: BoxDecoration(
              color: isActive ? activePillColor : Colors.transparent,
              borderRadius: BorderRadius.circular(24),
            ),
            alignment: Alignment.center,
            child: hasAvatar
                ? Container(
                    width: 28,
                    height: 28,
                    padding: const EdgeInsets.all(1.5),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: isActive ? activeCol : Colors.transparent,
                        width: 1.6,
                      ),
                    ),
                    child: ClipOval(
                      child: CachedNetworkImage(
                        imageUrl: photo,
                        width: 24,
                        height: 24,
                        fit: BoxFit.cover,
                        errorWidget: (_, __, ___) => Icon(
                          isActive
                              ? Icons.person_rounded
                              : Icons.person_outline_rounded,
                          color: isActive ? activeCol : inactiveCol,
                          size: 24,
                        ),
                      ),
                    ),
                  )
                : Icon(
                    isActive
                        ? Icons.person_rounded
                        : Icons.person_outline_rounded,
                    color: isActive ? activeCol : inactiveCol,
                    size: 25,
                  ),
          ),
        ),
      ),
    );
  }

  Widget _buildNavItem(
    int index,
    IconData selectedIcon,
    IconData outlineIcon,
    Color activeCol,
    Color inactiveCol, {
    Color activePillColor = Colors.transparent,
    String? svgAsset,
    Widget Function(Color color)? customIconBuilder,
  }) {
    final bool isActive = _activeNavIndex == index;
    final Color color = isActive ? activeCol : inactiveCol;
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _switchTab(index),
        child: Center(
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            width: 58,
            height: 44,
            decoration: BoxDecoration(
              color: isActive ? activePillColor : Colors.transparent,
              borderRadius: BorderRadius.circular(24),
            ),
            alignment: Alignment.center,
            child: customIconBuilder != null
                ? customIconBuilder(color)
                : svgAsset != null
                    ? SvgPicture.asset(
                        svgAsset,
                        width: 24,
                        height: 24,
                        colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
                      )
                    : Icon(
                        isActive ? selectedIcon : outlineIcon,
                        color: color,
                        size: 25,
                      ),
          ),
        ),
      ),
    );
  }

  Widget _buildCreateButton() {
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () async {
          ReelAudioManager.stopAll();
          setState(() {
            _isAddPageOpen = true;
          });
          await Navigator.push(
            context,
            MaterialPageRoute(builder: (context) => const NewMediaScreen()),
          );
          if (mounted) {
            setState(() {
              _isAddPageOpen = false;
            });
          }
        },
        child: Container(
          height: 48,
          alignment: Alignment.center,
          child: Container(
            width: 48,
            height: 32,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Center(
              child: Icon(
                Icons.add,
                color: Colors.black,
                size: 22,
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _showUploadPickerSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        padding: const EdgeInsets.all(24),
        decoration: const BoxDecoration(
          color: Color(0xFF1C1C1E),
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 24),
            const Text(
              'Create Reel',
              style: TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            ListTile(
              leading: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.05),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.videocam_outlined, color: Colors.white),
              ),
              title: const Text('Record Video', style: TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Camera recorder placeholder opened')),
                );
              },
            ),
            const Divider(color: Colors.white12),
            ListTile(
              leading: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.05),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.video_library_outlined, color: Colors.white),
              ),
              title: const Text('Upload from Gallery', style: TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Gallery selector placeholder opened')),
                );
              },
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  Widget _buildFeedPostMoreButton(Map<String, dynamic> post) {
    final currentUsername = _profileName.trim().toLowerCase();
    final postOwner = (post['username'] ?? post['userName'] ?? '').toString().trim().toLowerCase();
    final isOwner = postOwner.isNotEmpty && postOwner == currentUsername;
    final isAdmin = _userRole.toLowerCase() == 'admin';
    final isShopOwner = _userRole.toLowerCase() == 'shopowner' && (postOwner.isEmpty || postOwner == currentUsername);

    if (!isOwner && !isAdmin && !isShopOwner) {
      return const SizedBox.shrink();
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _showPostOptions(context, post),
      child: const Padding(
        padding: EdgeInsets.only(left: 8.0),
        child: Icon(Icons.more_vert, color: Colors.black54, size: 22),
      ),
    );
  }

  void _showPostOptions(BuildContext context, Map<String, dynamic> post) {
    showGlobalPostOptionsSheet(
      context,
      post,
      () {
        setState(() {
          _homeFeedData.removeWhere((item) => item['id']?.toString() == post['id']?.toString());
          _reelsData.removeWhere((item) => item['id']?.toString() == post['id']?.toString());
        });
      },
      () {
        setState(() {});
      },
    );
  }
}

