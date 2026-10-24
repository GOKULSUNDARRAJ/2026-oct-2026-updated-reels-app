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
import 'package:flutter_svg/flutter_svg.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'direct_chat_screen.dart';
import 'notification_service.dart';
import 'notification_model.dart';
import 'notification_screen.dart';
import 'deal_claim_bottom_sheet.dart';
import 'package:path_provider/path_provider.dart';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:google_fonts/google_fonts.dart' hide Config;
import 'widgets/reel_upload_progress_banner.dart';
import 'widgets/reel_text_overlay.dart';
import 'services/reel_upload_manager.dart';
import 'audio_cache_manager.dart';

// Modular Sub-Screens and Widgets
import 'screens/edit_profile_screen.dart';
import 'screens/customer_edit_profile_screen.dart';
import 'screens/saved_reels_screen.dart';
import 'screens/favourites_screen.dart';
import 'screens/location_picker_screen.dart';
import 'screens/profile_image_crop_screen.dart';
import 'screens/profile_reels_player_screen.dart';
import 'widgets/home_feed_utils.dart';
import 'widgets/home_feed_widgets.dart';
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

  void _switchTab(int index) {
    if (_activeNavIndex == index) {
      if (index == 3) {
        _fetchRestaurants();
        _pollChatAndNotificationsOnce();
      }
      if (index == 0) _fetchFeedFromApi(loadMore: false);
      return;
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
    }
    if (index == 3) {
      _fetchRestaurants();
      _pollChatAndNotificationsOnce();
    }
    if (index == 4) {
      _fetchProfileStats();
      _fetchUserReelsAndPosts();
      _loadDraftsData();
    }
  }

  void _handleBackPress() {
    if (_activeNavIndex == 0) {
      return;
    }
    ReelAudioManager.stopAll();
    FeedVideoManager.stopAll();
    setState(() {
      if (_tabHistory.length > 1) {
        _tabHistory.removeLast();
        _activeNavIndex = _tabHistory.last;
      } else {
        _activeNavIndex = 0;
        _tabHistory.clear();
        _tabHistory.add(0);
      }
    });
  }
  late PageController _feedPageController;
  String _userRole = 'shopowner';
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
  String _profileRole = 'shopowner';
  int? _myUserId;
  List<dynamic> _followingRestaurants = [];
  final List<Map<String, dynamic>> _homeFeedData = [];

  final List<Map<String, dynamic>> _reelsData = [];

  int _reelsOffset = 0;
  bool _hasMoreReels = true;
  bool _isFetchingMore = false;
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
      final prefs = await SharedPreferences.getInstance();
      final savedJson = prefs.getString('saved_reels_json');
      if (savedJson != null && savedJson.isNotEmpty) {
        final List<dynamic> decoded = jsonDecode(savedJson);
        if (mounted) {
          setState(() {
            _savedReelsData = List<Map<String, dynamic>>.from(decoded);
          });
        }
      } else {
        if (mounted) {
          setState(() {
            _savedReelsData = [];
          });
        }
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
        final bool isHttpImg = cleanImg.startsWith('http');
        final bool isLocalImg = cleanImg.isNotEmpty && !isHttpImg && File(cleanImg).existsSync();
        final bool hasVideo = (item['type'] == 'REEL' || rawVideoUrl.isNotEmpty) && !rawVideoUrl.endsWith('.jpg') && !rawVideoUrl.endsWith('.jpeg') && !rawVideoUrl.endsWith('.png');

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
                  color: Color(0xFFE9610B),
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
                  backgroundColor: const Color(0xFFE9610B),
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
                            color: const Color(0xFFE9610B),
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
    WidgetsBinding.instance.addObserver(this);
    _activeNavIndex = widget.initialNavIndex;
    _tabHistory.clear();
    _tabHistory.add(widget.initialNavIndex);
    _feedPageController = PageController();
    HomeScreen.newPostNotifier.addListener(_handleNewPost);
    HomeScreen.globalDeletedPostNotifier.addListener(_handleGlobalDeletedPost);
    HomeScreen.globalPostSettingsNotifier.addListener(_handleGlobalPostSettingsChange);
    FeedPostFollowButton.globalFollowNotifier.addListener(_handleGlobalFollowStateChange);
    _loadCachedConversations();
    _startChatNotificationPolling();
    _startSessionWatchdog();
    NotificationService().init();
    NotificationService.notificationTapNotifier.addListener(_handleNotificationTap);
    _refreshNotificationCount();

    // Canonical session & feed initialization for App Startup, Auth Restoration, and Fresh Login
    _initializeAuthenticatedSession();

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

      final currentUser = user ?? FirebaseAuth.instance.currentUser;

      // 1. Load cached state for instant visual feedback & restore active upload banner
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
        effectiveRole = 'shopowner';
        if (effectiveEmail.isNotEmpty) {
          // Check /auth/restaurants directory to resolve shopowner username
          try {
            final restResponse = await http.get(Uri.parse('${ApiConfig.baseUrl}/auth/restaurants')).timeout(const Duration(seconds: 10));
            if (restResponse.statusCode == 200) {
              final Map<String, dynamic> data = json.decode(restResponse.body);
              final List<dynamic> list = data['value'] ?? [];
              final cleanEmail = effectiveEmail.toLowerCase();
              final cleanPrefix = cleanEmail.split('@').first;

              for (final r in list) {
                final rEmail = (r['email'] ?? '').toString().trim().toLowerCase();
                final rUser = (r['username'] ?? '').toString().trim().toLowerCase();
                if ((rEmail.isNotEmpty && rEmail == cleanEmail) ||
                    (rUser.isNotEmpty && (rUser == cleanPrefix || (effectiveName.isNotEmpty && rUser == effectiveName.toLowerCase())))) {
                  if (r['username'] != null && r['username'].toString().isNotEmpty) {
                    effectiveName = r['username'].toString().trim();
                  }
                  break;
                }
              }
            }
          } catch (e) {
            debugPrint("LOGCAT_DEBUG: [InitSession] Restaurant lookup error: $e");
          }
        }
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

      // 3. Auto-sync customer user with backend if regular user
      if (effectiveRole != 'shopowner' && currentUser != null) {
        _syncUserWithBackend();
      }

      // 4. Fetch profile stats to get latest server values
      await _fetchProfileStats();

      // 5. Fetch persistent feed from backend with resolved identity
      await _fetchFeedFromApi(loadMore: false);

      // 6. Fetch user-specific reels & posts for profile tab
      await _fetchUserReelsAndPosts();

      // 7. Fetch restaurant list for customer tab
      _fetchRestaurants();

      // 8. Register push notification token
      if (effectiveName.isNotEmpty) {
        NotificationService().registerTokenForUser(effectiveName);
      }
    } catch (e) {
      debugPrint("LOGCAT_DEBUG: [InitSession] Error in _initializeAuthenticatedSession: $e");
    } finally {
      if (mounted) {
        setState(() {
          _isLoadingApi = false;
        });
      }
      _isSessionInitializing = false;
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
            final itemId = (item['id'] ?? item['serverId'] ?? item['feedItemId'])?.toString().trim();
            if (itemId == targetId) {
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

  void _handleGlobalFollowStateChange() {
    final event = FeedPostFollowButton.globalFollowNotifier.value;
    if (event != null && mounted) {
      final targetUser = event['username']?.toString();
      final isF = event['isFollowing'] == true;

      if (targetUser != null && targetUser.isNotEmpty) {
        setState(() {
          if (_profileName.isNotEmpty && targetUser.trim().toLowerCase() == _profileName.trim().toLowerCase()) {
            if (isF) {
              _followersCount = (_followersCount == 0) ? 1 : _followersCount + 1;
            } else if (_followersCount > 0) {
              _followersCount--;
            }
          }

          if (isF) {
            final existingIndex = _followingRestaurants.indexWhere((r) {
              final uname = (r['username'] ?? r['name'] ?? r['restaurantName'] ?? '').toString();
              return uname.toLowerCase() == targetUser.toLowerCase();
            });
            if (existingIndex == -1) {
              final uPhoto = (event['userPhoto'] ?? '').toString();
              _followingRestaurants.insert(0, {
                'username': targetUser,
                'name': targetUser,
                'restaurantName': targetUser,
                'userPhoto': (uPhoto.isNotEmpty && !uPhoto.contains('photo-1568901346375')) ? uPhoto : '',
              });
            }
          } else {
            _followingRestaurants.removeWhere((r) {
              final uname = (r['username'] ?? r['name'] ?? r['restaurantName'] ?? '').toString();
              return uname.toLowerCase() == targetUser.toLowerCase();
            });
          }
        });
      }
      _fetchFollowingRestaurants();
      _fetchProfileStats();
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
      final url = '${ApiConfig.baseUrl}/user/reels?limit=50&username=${Uri.encodeComponent(name)}';
      debugPrint("LOGCAT_DEBUG: [Profile] Fetching profile media for user: $name");
      final response = await http.get(Uri.parse(url));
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
          final isLocallyLiked = id != null && prefs.getBool('liked_reel_$id') == true;
          
          final Map<String, dynamic> mediaItem = Map<String, dynamic>.from(item is Map ? item : {});
          mediaItem['id'] = id;
          mediaItem['type'] = isPost ? 'POST' : 'REEL';
          mediaItem['videoUrl'] = isPost ? (videoUrl.endsWith('.mp4') ? videoUrl : null) : videoUrl;
          mediaItem['imageUrl'] = imageUrl.isNotEmpty ? imageUrl : (isPost && videoUrl.isNotEmpty ? videoUrl : (rawMediaUrl.isNotEmpty ? rawMediaUrl : ''));
          mediaItem['caption'] = item['caption'] ?? '';
          mediaItem['username'] = item['userName'] ?? item['username'] ?? _profileName;
          mediaItem['userPhoto'] = item['userPhoto'] ?? _profilePhotoUrl;
          mediaItem['musicName'] = item['musicName'] ?? 'Original Sound - ${_profileName.isNotEmpty ? _profileName : "Balt"}';
          mediaItem['likes'] = item['likesCount'] ?? item['likes'] ?? '0';
          mediaItem['comments'] = item['commentsCount'] ?? item['comments'] ?? '0';
          mediaItem['shares'] = item['sharesCount'] ?? item['shares'] ?? '0';
          mediaItem['views'] = item['viewsCount'] ?? item['views'] ?? '0';
          mediaItem['isLiked'] = item['isLiked'] == true || isLocallyLiked;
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

  Future<void> _fetchRestaurants() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _restaurantCovers.clear();
      final myNameLower = _profileName.toLowerCase().trim();
      final savedCover = prefs.getString('shopCoverImage') ?? '';
      if (savedCover.isNotEmpty && myNameLower.isNotEmpty) {
        _shopCoverUrl = savedCover;
        _restaurantCovers[myNameLower] = savedCover;
      }
      if (myNameLower.isNotEmpty) {
        final myProfileCover = prefs.getString('profile_cover_$myNameLower');
        if (myProfileCover != null && myProfileCover.isNotEmpty) {
          _shopCoverUrl = myProfileCover;
          _restaurantCovers[myNameLower] = myProfileCover;
        }
      }

      debugPrint("LOGCAT_DEBUG: [_fetchRestaurants] Fetching from ${ApiConfig.baseUrl}/auth/restaurants...");
      final response = await http.get(Uri.parse('${ApiConfig.baseUrl}/auth/restaurants'));
      debugPrint("LOGCAT_DEBUG: [_fetchRestaurants] /auth/restaurants status: ${response.statusCode}, response: ${response.body}");
      if (response.statusCode == 200) {
        final List<dynamic> list = jsonDecode(response.body);

        String extractMarker(String text, List<String> markers) {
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

        final covMarkers = ['[COV]', '§COV§', '||COV||', ' COV ', 'COV:'];
        final catMarkers = ['[CAT]', '§CAT§', '||CAT||', ' CAT ', 'CAT:'];
        final webMarkers = ['[WEB]', '§WEB§', '||WEB||', ' WEB ', 'WEB:'];
        final emaMarkers = ['[EMA]', '§EMA§', '||EMA||', ' EMA ', 'EMA:'];

        for (final rest in list) {
          final name = (rest['username'] ?? rest['name'] ?? rest['restaurantName'] ?? '').toString().trim();
          final rawBio = (rest['bio'] ?? rest['description'] ?? '').toString();
          String extractedCover = extractMarker(rawBio, covMarkers);
          if (extractedCover.isNotEmpty && !extractedCover.startsWith('http')) {
            extractedCover = 'https://firebasestorage.googleapis.com/v0/b/${ApiConfig.storageBucket}/o/profile_covers%2F$extractedCover';
          }
          final extractedCat = extractMarker(rawBio, catMarkers);
          final extractedWeb = extractMarker(rawBio, webMarkers);
          final extractedEma = extractMarker(rawBio, emaMarkers);

          debugPrint("LOGCAT_DEBUG: [_fetchRestaurants] Shop '$name' parsed rawBio='$rawBio' -> cover='$extractedCover', cat='$extractedCat'");

          if (extractedCover.isNotEmpty) {
            _restaurantCovers[name.toLowerCase().trim()] = extractedCover;
            rest['coverImage'] = extractedCover;
            rest['shopCoverImage'] = extractedCover;
            rest['cover'] = extractedCover;
          }
          if (extractedCat.isNotEmpty && (rest['category'] == null || rest['category'].toString().isEmpty)) {
            rest['category'] = extractedCat;
          }
          if (extractedWeb.isNotEmpty && (rest['website'] == null || rest['website'].toString().isEmpty)) {
            rest['website'] = extractedWeb;
          }
          if (extractedEma.isNotEmpty && (rest['email'] == null || rest['email'].toString().isEmpty)) {
            rest['email'] = extractedEma;
          }
        }

        setState(() {
          _registeredRestaurants = list;
          // Synchronize restaurant logos into _followingRestaurants
          for (final f in _followingRestaurants) {
            final fName = (f['username'] ?? f['name'] ?? f['restaurantName'] ?? '').toString().trim().toLowerCase();
            for (final r in list) {
              final rName = (r['username'] ?? r['name'] ?? r['restaurantName'] ?? '').toString().trim().toLowerCase();
              if (rName.isNotEmpty && (rName == fName || rName.contains(fName) || fName.contains(rName))) {
                final photo = (r['userPhoto'] ?? r['logo'] ?? '').toString().trim();
                if (photo.isNotEmpty && photo.startsWith('http') && !photo.contains('photo-1568901346375')) {
                  f['userPhoto'] = photo;
                  f['logo'] = photo;
                }
                break;
              }
            }
          }
        });
        prefs.setString('cached_following_restaurants', jsonEncode(_followingRestaurants));

        // Resolve real-time server profile from API for all restaurants
        for (final rest in list) {
          final name = (rest['username'] ?? rest['name'] ?? rest['restaurantName'] ?? '').toString().trim();
          if (name.isNotEmpty) {
            http.get(Uri.parse('${ApiConfig.baseUrl}/auth/user-by-name/${Uri.encodeComponent(name)}')).then((res) {
              if (res.statusCode == 200) {
                final uData = jsonDecode(res.body);
                final uBio = (uData['bio'] ?? uData['description'] ?? '').toString();
                final uPhoto = (uData['userPhoto'] ?? uData['logo'] ?? '').toString();
                final uPhone = (uData['phoneNumber'] ?? uData['phone'] ?? '').toString();
                String uCover = (uData['coverImage'] ?? uData['shopCoverImage'] ?? uData['cover'] ?? '').toString();
                if (uCover.isEmpty) {
                  uCover = extractMarker(uBio, covMarkers);
                  if (uCover.isNotEmpty && !uCover.startsWith('http')) {
                    uCover = 'https://firebasestorage.googleapis.com/v0/b/${ApiConfig.storageBucket}/o/profile_covers%2F$uCover';
                  }
                }
                if (mounted) {
                  setState(() {
                    if (uCover.isNotEmpty) {
                      _restaurantCovers[name.toLowerCase().trim()] = uCover;
                      rest['coverImage'] = uCover;
                      rest['shopCoverImage'] = uCover;
                      rest['cover'] = uCover;
                    }
                    if (uPhoto.isNotEmpty && !uPhoto.contains('photo-1568901346375')) {
                      rest['userPhoto'] = uPhoto;
                      rest['logo'] = uPhoto;
                      for (final f in _followingRestaurants) {
                        final fName = (f['username'] ?? f['name'] ?? f['restaurantName'] ?? '').toString().trim().toLowerCase();
                        if (fName == name.toLowerCase().trim()) {
                          f['userPhoto'] = uPhoto;
                          f['logo'] = uPhoto;
                        }
                      }
                    }
                    if (uBio.isNotEmpty) {
                      rest['bio'] = uBio;
                    }
                    if (uPhone.isNotEmpty) {
                      rest['phoneNumber'] = uPhone;
                      rest['phone'] = uPhone;
                    }
                  });
                }
              }
            }).catchError((_) {});
          }
        }
      }
    } catch (e) {
      debugPrint("Error fetching restaurants: $e");
    }
  }

  Future<void> _fetchProfileStats() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('jwtToken') ?? prefs.getString('auth_token');
      if (token == null) return;

      final response = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/user/profile-stats'),
        headers: {'Authorization': 'Bearer $token'},
      );

      if (response.statusCode == 401 || response.statusCode == 403 || response.statusCode == 404) {
        final bodyStr = response.body.toLowerCase();
        Map<String, dynamic> errData = {};
        try {
          errData = jsonDecode(response.body) as Map<String, dynamic>;
        } catch (_) {}
        final bool isSuspended = errData['suspended'] == true ||
            errData['status'] == 'suspended' ||
            errData['accountStatus'] == 'suspended' ||
            bodyStr.contains('account_suspended') ||
            bodyStr.contains('"suspended":true');
        final bool isDeactivated = errData['deactivated'] == true ||
            errData['status'] == 'deactivated' ||
            errData['accountStatus'] == 'deactivated' ||
            bodyStr.contains('account_deactivated') ||
            bodyStr.contains('"deactivated":true');
        final bool isDeleted = errData['deleted'] == true ||
            bodyStr.contains('account_deleted') ||
            bodyStr.contains('"deleted":true') ||
            bodyStr.contains('deleted');
        if (isSuspended || isDeactivated || isDeleted) {
          final String msg = (errData['message'] ?? '').toString().trim();
          final String title = isSuspended
              ? 'Account Suspended'
              : (isDeactivated ? 'Account Deactivated' : 'Account Deleted');
          final String defaultMsg = isSuspended
              ? 'Your shop account has been suspended by the administrator. You have been logged out.'
              : (isDeactivated
                  ? 'Your shop account has been deactivated by the administrator. You have been logged out.'
                  : 'Your account has been deleted by an administrator.');
          _triggerImmediateAccountDeletedLogout(msg.isNotEmpty ? msg : defaultMsg, title);
          return;
        }
      }

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        int followersVal = 0;
        if (data['followersCount'] != null) {
          followersVal = int.tryParse(data['followersCount'].toString()) ?? 0;
        } else if (data['followers'] != null) {
          followersVal = int.tryParse(data['followers'].toString()) ?? 0;
        }

        int followingVal = 0;
        if (data['followingCount'] != null) {
          followingVal = int.tryParse(data['followingCount'].toString()) ?? 0;
        } else if (data['following'] != null) {
          followingVal = int.tryParse(data['following'].toString()) ?? 0;
        }

        final targetName = data['username'] ?? _profileName;
        final isFollowedLocally = prefs.getBool('following_$targetName') == true;
        final savedFollowerCount = prefs.getInt('follower_count_$targetName') ?? 0;
        if (followersVal < savedFollowerCount) {
          followersVal = savedFollowerCount;
        }
        if (followersVal == 0 && isFollowedLocally) {
          followersVal = 1;
        }

        // Parse encoded bio field that may contain category, website, email, and cover
        final rawBio = (data['bio'] ?? data['description'] ?? '').toString();
        String parsedBio = rawBio;
        String parsedCategory = (data['category'] ?? data['type'] ?? '').toString();
        String parsedWebsite = (data['website'] ?? '').toString();
        String parsedCover = (data['coverImage'] ?? data['shopCoverImage'] ?? data['cover'] ?? '').toString();

        final catIdx = rawBio.indexOf('§CAT§');
        final webIdx = rawBio.indexOf('§WEB§');
        final emaIdx = rawBio.indexOf('§EMA§');
        final covIdx = rawBio.indexOf('§COV§');
        if (catIdx >= 0 || webIdx >= 0 || emaIdx >= 0 || covIdx >= 0) {
          int firstDelimIdx = rawBio.length;
          if (catIdx >= 0 && catIdx < firstDelimIdx) firstDelimIdx = catIdx;
          if (webIdx >= 0 && webIdx < firstDelimIdx) firstDelimIdx = webIdx;
          if (emaIdx >= 0 && emaIdx < firstDelimIdx) firstDelimIdx = emaIdx;
          if (covIdx >= 0 && covIdx < firstDelimIdx) firstDelimIdx = covIdx;
          parsedBio = rawBio.substring(0, firstDelimIdx).trimRight();

          if (catIdx >= 0) {
            final catStart = catIdx + 5;
            int catEnd = rawBio.indexOf('\n', catStart);
            if (catEnd < 0) catEnd = rawBio.length;
            final extractedCat = rawBio.substring(catStart, catEnd).trim();
            if (extractedCat.isNotEmpty && parsedCategory.isEmpty) parsedCategory = extractedCat;
          }
          if (webIdx >= 0) {
            final webStart = webIdx + 5;
            int webEnd = rawBio.indexOf('\n', webStart);
            if (webEnd < 0) webEnd = rawBio.length;
            final extractedWeb = rawBio.substring(webStart, webEnd).trim();
            if (extractedWeb.isNotEmpty && parsedWebsite.isEmpty) parsedWebsite = extractedWeb;
          }
          if (covIdx >= 0) {
            final covStart = covIdx + 5;
            int covEnd = rawBio.indexOf('\n', covStart);
            if (covEnd < 0) covEnd = rawBio.length;
            final extractedCov = rawBio.substring(covStart, covEnd).trim();
            if (extractedCov.isNotEmpty && parsedCover.isEmpty) parsedCover = extractedCov;
          }
        }

        if (parsedCover.isNotEmpty) {
          prefs.setString('shopCoverImage', parsedCover);
          prefs.setString('profile_cover_$targetName', parsedCover);
        }

        setState(() {
          _myUserId = data['id'];
          _followersCount = followersVal;
          _followingCount = followingVal;
          _shopownerBio = parsedBio;
          _shopownerPhone = data['phoneNumber'] ?? data['phone'] ?? '';
          _shopownerCategory = parsedCategory;
          _shopownerWebsite = parsedWebsite;
          _shopownerLocation = (data['location'] ?? prefs.getString('userLocation') ?? '').toString();
          _shopownerAddress = (data['address'] ?? prefs.getString('userAddress') ?? '').toString();
          _shopownerOpeningHours = (data['openingHours'] ?? prefs.getString('userOpeningHours') ?? '').toString();
          if (parsedCover.isNotEmpty) _shopCoverUrl = parsedCover;
          _profilePhotoUrl = data['userPhoto'] ?? '';
          _profileName = data['username'] ?? _profileName;
          _profileEmail = data['email'] ?? _profileEmail;
          if (data['password'] != null && data['password'].toString().isNotEmpty) {
            _profilePassword = data['password'].toString();
            prefs.setString('userPassword', _profilePassword);
          }
          if (_profileEmail.isNotEmpty) {
            prefs.setString('userEmail', _profileEmail);
          }
          _profileRole = 'shopowner';
          _userRole = 'shopowner';
          
          prefs.setString('userRole', _userRole);
          if (data['userPhoto'] != null) {
            prefs.setString('userPhoto', data['userPhoto']);
          }
          if (data['username'] != null) {
            prefs.setString('userName', data['username']);
          }
          if (data['location'] != null && data['location'].toString().isNotEmpty) {
            prefs.setString('userLocation', data['location'].toString());
          }
          if (data['address'] != null && data['address'].toString().isNotEmpty) {
            prefs.setString('userAddress', data['address'].toString());
          }
          if (data['openingHours'] != null && data['openingHours'].toString().isNotEmpty) {
            prefs.setString('userOpeningHours', data['openingHours'].toString());
          }
        });
        _fetchFollowingRestaurants();
        _fetchFollowersCount();
        _fetchUserReelsAndPosts();
        if (_homeFeedData.isEmpty || _reelsData.isEmpty) {
          _fetchFeedFromApi(loadMore: false);
        }
      }
    } catch (e) {
      debugPrint("Error fetching profile stats: $e");
    }
  }

  Future<void> _fetchFollowersCount() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      int count = 0;
      final token = prefs.getString('jwtToken') ?? prefs.getString('auth_token');
      if (token != null && _myUserId != null) {
        final response = await http.get(
          Uri.parse('${ApiConfig.baseUrl}/user/followers/$_myUserId'),
          headers: {'Authorization': 'Bearer $token'},
        );
        if (response.statusCode == 200) {
          final List<dynamic> list = jsonDecode(response.body);
          count = list.length;
        }
      }

      final isFollowedLocally = prefs.getBool('following_$_profileName') == true;
      final savedFollowerCount = prefs.getInt('follower_count_$_profileName') ?? 0;
      if (count < savedFollowerCount) {
        count = savedFollowerCount;
      }
      if (count == 0 && isFollowedLocally) {
        count = 1;
      }

      if (mounted) {
        setState(() {
          _followersCount = count;
        });
      }
    } catch (e) {
      debugPrint("Error fetching followers count: $e");
    }
  }

  Future<void> _fetchFollowingRestaurants() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      List<dynamic> list = [];

      final token = prefs.getString('jwtToken') ?? prefs.getString('auth_token');
      if (token != null && _myUserId != null) {
        try {
          final response = await http.get(
            Uri.parse('${ApiConfig.baseUrl}/user/following/$_myUserId'),
            headers: {'Authorization': 'Bearer $token'},
          );

          if (response.statusCode == 200) {
            final List<dynamic> serverList = jsonDecode(response.body);
            list = List<dynamic>.from(serverList);
            for (final item in list) {
              final uname = (item['username'] ?? item['name'] ?? item['restaurantName'] ?? '').toString();
              if (uname.isNotEmpty) {
                await prefs.setBool('following_$uname', true);
              }
            }
          }
        } catch (e) {
          debugPrint("Server fetch following error: $e");
        }
      }

      // 1. Check all authors in home feed to see if any are followed in SharedPreferences!
      for (final post in _homeFeedData) {
        final uname = (post['username'] ?? '').toString();
        if (uname.isNotEmpty && prefs.getBool('following_$uname') == true) {
          final exists = list.any((r) {
            final u = (r['username'] ?? r['name'] ?? r['restaurantName'] ?? '').toString();
            return u.toLowerCase() == uname.toLowerCase();
          });
          if (!exists) {
            final pPhoto = (post['userPhoto'] ?? '').toString();
            list.insert(0, {
              'username': uname,
              'name': uname,
              'restaurantName': uname,
              'userPhoto': (pPhoto.isNotEmpty && !pPhoto.contains('photo-1568901346375')) ? pPhoto : '',
            });
          }
        }
      }

      // 1.5. Check all registered restaurants in _registeredRestaurants
      for (final rest in _registeredRestaurants) {
        final rName = (rest['username'] ?? rest['name'] ?? rest['restaurantName'] ?? '').toString().trim();
        if (rName.isNotEmpty && prefs.getBool('following_$rName') == true) {
          final pPhoto = (rest['userPhoto'] ?? rest['logo'] ?? '').toString();
          final validPhoto = (pPhoto.isNotEmpty && pPhoto.startsWith('http') && !pPhoto.contains('photo-1568901346375')) ? pPhoto : '';
          final existsIndex = list.indexWhere((r) {
            final u = (r['username'] ?? r['name'] ?? r['restaurantName'] ?? '').toString().trim();
            return u.toLowerCase() == rName.toLowerCase();
          });
          if (existsIndex != -1) {
            if ((list[existsIndex]['userPhoto'] == null || list[existsIndex]['userPhoto'].toString().isEmpty) && validPhoto.isNotEmpty) {
              list[existsIndex]['userPhoto'] = validPhoto;
              list[existsIndex]['logo'] = validPhoto;
            }
          } else {
            list.insert(0, {
              'username': rName,
              'name': rName,
              'restaurantName': rName,
              'userPhoto': validPhoto,
              'logo': validPhoto,
              'category': rest['category'] ?? '',
              'bio': rest['bio'] ?? '',
              'phone': rest['phoneNumber'] ?? rest['phone'] ?? '',
              'website': rest['website'] ?? '',
              'email': rest['email'] ?? '',
            });
          }
        }
      }

      // 2. Also preserve any existing items in _followingRestaurants that are still followed!
      for (final existing in _followingRestaurants) {
        final uname = (existing['username'] ?? existing['name'] ?? existing['restaurantName'] ?? '').toString();
        if (uname.isNotEmpty && prefs.getBool('following_$uname') != false) {
          final exists = list.any((r) {
            final u = (r['username'] ?? r['name'] ?? r['restaurantName'] ?? '').toString();
            return u.toLowerCase() == uname.toLowerCase();
          });
          if (!exists) {
            list.insert(0, existing);
          }
        }
      }

      // Enrich any item in list that might be missing photo by looking into _registeredRestaurants
      for (final item in list) {
        final uname = (item['username'] ?? item['name'] ?? item['restaurantName'] ?? '').toString().trim().toLowerCase();
        final currentP = (item['userPhoto'] ?? item['logo'] ?? '').toString();
        if (currentP.isEmpty || !currentP.startsWith('http') || currentP.contains('photo-1568901346375')) {
          for (final rest in _registeredRestaurants) {
            final rName = (rest['username'] ?? rest['name'] ?? rest['restaurantName'] ?? '').toString().trim().toLowerCase();
            if (rName == uname) {
              final photo = (rest['userPhoto'] ?? rest['logo'] ?? '').toString();
              if (photo.isNotEmpty && photo.startsWith('http') && !photo.contains('photo-1568901346375')) {
                item['userPhoto'] = photo;
                item['logo'] = photo;
                break;
              }
            }
          }
        }
      }

      try {
        await prefs.setString('cached_following_restaurants', jsonEncode(list));
      } catch (e) {
        debugPrint("Error caching following restaurants: $e");
      }

      if (mounted) {
        setState(() {
          _followingRestaurants = list;
        });
      }
    } catch (e) {
      debugPrint("Error fetching following restaurants: $e");
    }
  }

  Future<bool> _updateProfile(
    String username,
    String bio,
    String phone,
    String category,
    String website,
    String email,
    String userPhoto,
    String coverUrl, {
    String location = '',
    String address = '',
    String openingHours = '',
  }) async {
    debugPrint("LOGCAT_DEBUG: [_updateProfile] Starting profile update for '$username'. Phone='$phone', Photo='$userPhoto', Cover='$coverUrl', Location='$location', Address='$address'");
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('jwtToken') ?? prefs.getString('auth_token');

      // Immediately save to local persistent storage
      await prefs.setString('userName', username);
      await prefs.setString('bio', bio);
      await prefs.setString('userBio', bio);
      await prefs.setString('phoneNumber', phone);
      await prefs.setString('userPhone', phone);
      await prefs.setString('category', category);
      await prefs.setString('userCategory', category);
      await prefs.setString('website', website);
      await prefs.setString('userWebsite', website);
      await prefs.setString('userEmail', email);
      if (location.isNotEmpty) {
        await prefs.setString('userLocation', location);
        await prefs.setString('shopLocation', location);
        await prefs.setString('location', location);
      }
      if (address.isNotEmpty) {
        await prefs.setString('userAddress', address);
        await prefs.setString('shopAddress', address);
        await prefs.setString('address', address);
      }
      if (openingHours.isNotEmpty) {
        await prefs.setString('userOpeningHours', openingHours);
        await prefs.setString('shopOpeningHours', openingHours);
        await prefs.setString('openingHours', openingHours);
      }
      if (userPhoto.isNotEmpty) {
        await prefs.setString('userPhoto', userPhoto);
        await prefs.setString('profilePhoto', userPhoto);
        await prefs.setString('profile_photo_$username', userPhoto);
      }
      final cleanUsername = username.trim();
      final usernameLower = cleanUsername.toLowerCase();

      if (coverUrl.isNotEmpty) {
        await prefs.setString('shopCoverImage', coverUrl);
        await prefs.setString('profile_cover_$cleanUsername', coverUrl);
        await prefs.setString('profile_cover_$usernameLower', coverUrl);
        _shopCoverUrl = coverUrl;
        _restaurantCovers[usernameLower] = coverUrl;
      }

      await prefs.setString('profile_bio_$cleanUsername', bio);
      await prefs.setString('profile_category_$cleanUsername', category);
      await prefs.setString('profile_phone_$cleanUsername', phone);
      await prefs.setString('profile_website_$cleanUsername', website);
      await prefs.setString('profile_email_$cleanUsername', email);
      if (userPhoto.isNotEmpty) {
        await prefs.setString('profile_photo_$cleanUsername', userPhoto);
        await prefs.setString('profile_photo_$usernameLower', userPhoto);
      }
      if (coverUrl.isNotEmpty) {
        await prefs.setString('profile_cover_$cleanUsername', coverUrl);
        await prefs.setString('profile_cover_$usernameLower', coverUrl);
      }

      if (mounted) {
        setState(() {
          _profileName = cleanUsername;
          _shopownerBio = bio;
          _shopownerPhone = phone;
          _shopownerCategory = category;
          _shopownerWebsite = website;
          _profileEmail = email;
          if (location.isNotEmpty) _shopownerLocation = location;
          if (address.isNotEmpty) _shopownerAddress = address;
          if (openingHours.isNotEmpty) _shopownerOpeningHours = openingHours;
          if (userPhoto.isNotEmpty) _profilePhotoUrl = userPhoto;
          if (coverUrl.isNotEmpty) _shopCoverUrl = coverUrl;
        });
      }

      // Compact cover URL encoding to fit within MySQL VARCHAR(255) 'bio' column
      String compactCover = coverUrl;
      if (compactCover.contains('/o/profile_covers%2F')) {
        compactCover = compactCover.split('/o/profile_covers%2F').last;
      } else if (compactCover.contains('/profile_covers/')) {
        compactCover = compactCover.split('/profile_covers/').last;
      }

      String encodedBio = bio;
      if (category.isNotEmpty) encodedBio += '\n§CAT§$category';
      if (website.isNotEmpty) encodedBio += '\n§WEB§$website';
      if (email.isNotEmpty) encodedBio += '\n§EMA§$email';
      if (compactCover.isNotEmpty) encodedBio += '\n§COV§$compactCover';

      // Strictly ensure encodedBio NEVER exceeds 245 chars so MySQL never throws ER_DATA_TOO_LONG 500 error
      if (encodedBio.length > 245) {
        final overhead = encodedBio.length - 245;
        final trimmedBio = bio.length > overhead + 2 ? bio.substring(0, bio.length - overhead - 2).trim() : 'Welcome!';
        encodedBio = trimmedBio;
        if (category.isNotEmpty) encodedBio += '\n§CAT§$category';
        if (website.isNotEmpty) encodedBio += '\n§WEB§$website';
        if (email.isNotEmpty) encodedBio += '\n§EMA§$email';
        if (compactCover.isNotEmpty) encodedBio += '\n§COV§$compactCover';
      }

      bool foundInRest = false;
      for (int i = 0; i < _registeredRestaurants.length; i++) {
        final rName = (_registeredRestaurants[i]['username'] ?? _registeredRestaurants[i]['name'] ?? '').toString().toLowerCase().trim();
        if (rName == usernameLower) {
          _registeredRestaurants[i]['username'] = cleanUsername;
          _registeredRestaurants[i]['name'] = cleanUsername;
          _registeredRestaurants[i]['bio'] = encodedBio;
          _registeredRestaurants[i]['description'] = encodedBio;
          _registeredRestaurants[i]['phoneNumber'] = phone;
          _registeredRestaurants[i]['phone'] = phone;
          _registeredRestaurants[i]['category'] = category;
          _registeredRestaurants[i]['type'] = category;
          _registeredRestaurants[i]['website'] = website;
          _registeredRestaurants[i]['email'] = email;
          if (location.isNotEmpty) _registeredRestaurants[i]['location'] = location;
          if (address.isNotEmpty) _registeredRestaurants[i]['address'] = address;
          if (openingHours.isNotEmpty) _registeredRestaurants[i]['openingHours'] = openingHours;
          if (userPhoto.isNotEmpty) {
            _registeredRestaurants[i]['userPhoto'] = userPhoto;
            _registeredRestaurants[i]['logo'] = userPhoto;
          }
          if (coverUrl.isNotEmpty) {
            _registeredRestaurants[i]['coverImage'] = coverUrl;
            _registeredRestaurants[i]['shopCoverImage'] = coverUrl;
            _registeredRestaurants[i]['cover'] = coverUrl;
          }
          foundInRest = true;
          break;
        }
      }
      if (!foundInRest) {
        _registeredRestaurants.insert(0, {
          'username': cleanUsername,
          'name': cleanUsername,
          'bio': encodedBio,
          'description': encodedBio,
          'phoneNumber': phone,
          'phone': phone,
          'category': category,
          'type': category,
          'website': website,
          'email': email,
          'location': location,
          'address': address,
          'openingHours': openingHours,
          'userPhoto': userPhoto,
          'logo': userPhoto,
          'coverImage': coverUrl,
          'shopCoverImage': coverUrl,
          'cover': coverUrl,
        });
      }

      // Update feed posts and profile reels/posts across all views
      for (final post in _homeFeedData) {
        final pName = (post['username'] ?? '').toString().toLowerCase().trim();
        if (pName == usernameLower) {
          post['username'] = cleanUsername;
          if (userPhoto.isNotEmpty) {
            post['userPhoto'] = userPhoto;
          }
          if (coverUrl.isNotEmpty) {
            post['coverImage'] = coverUrl;
            post['shopCoverImage'] = coverUrl;
            post['cover'] = coverUrl;
          }
        }
      }
      for (final reel in _profileReels) {
        reel['username'] = username;
        if (userPhoto.isNotEmpty) reel['userPhoto'] = userPhoto;
        if (coverUrl.isNotEmpty) {
          reel['coverImage'] = coverUrl;
          reel['shopCoverImage'] = coverUrl;
          reel['cover'] = coverUrl;
        }
      }
      for (final post in _profilePosts) {
        post['username'] = username;
        if (userPhoto.isNotEmpty) post['userPhoto'] = userPhoto;
        if (coverUrl.isNotEmpty) {
          post['coverImage'] = coverUrl;
          post['shopCoverImage'] = coverUrl;
          post['cover'] = coverUrl;
        }
      }

      try {
        final headers = <String, String>{
          'Content-Type': 'application/json',
        };
        if (token != null && token.isNotEmpty) {
          headers['Authorization'] = 'Bearer $token';
        }
        final bodyPayload = jsonEncode({
          'username': username,
          'bio': encodedBio,
          'description': encodedBio,
          'phoneNumber': phone,
          'phone': phone,
          'category': category,
          'type': category,
          'website': website,
          'email': email,
          'userPhoto': userPhoto,
          'logo': userPhoto,
          'coverImage': coverUrl,
          'shopCoverImage': coverUrl,
          'cover': coverUrl,
          'location': location,
          'address': address,
          'openingHours': openingHours,
        });

        debugPrint("LOGCAT_DEBUG: [_updateProfile] Sending POST to ${ApiConfig.baseUrl}/user/update-profile (hasToken: ${token != null && token.isNotEmpty})");
        final response = await http.post(
          Uri.parse('${ApiConfig.baseUrl}/user/update-profile'),
          headers: headers,
          body: bodyPayload,
        );
        debugPrint("LOGCAT_DEBUG: [_updateProfile] /user/update-profile status: ${response.statusCode}, body: ${response.body}");

        if (response.statusCode != 200) {
          final fallbackRes = await http.post(
            Uri.parse('${ApiConfig.baseUrl}/auth/update-profile'),
            headers: headers,
            body: bodyPayload,
          ).catchError((_) => http.Response('', 500));
          debugPrint("LOGCAT_DEBUG: [_updateProfile] /auth/update-profile fallback status: ${fallbackRes.statusCode}, body: ${fallbackRes.body}");
        }
      } catch (netErr) {
        debugPrint("LOGCAT_DEBUG: [_updateProfile] Network error updating profile on backend: $netErr");
      }

      _fetchProfileStats(); // Refresh stats/details
      _fetchRestaurants();  // Refresh global list
      return true;
    } catch (e) {
      debugPrint("LOGCAT_DEBUG: [_updateProfile] Error updating profile: $e");
      return true;
    }
  }

  void _showEditProfileDialog(
    String currentName,
    String currentBio,
    String currentPhone,
    String currentCategory,
    String currentWebsite,
    String currentEmail,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    String coverToUse = _shopCoverUrl;
    if (coverToUse.isEmpty) {
      coverToUse = prefs.getString('shopCoverImage') ??
                   prefs.getString('profile_cover_$currentName') ??
                   prefs.getString('profile_cover_$_profileName') ??
                   (_restaurantCovers[currentName.toLowerCase().trim()] ?? '');
    }
    if (coverToUse.isNotEmpty && !coverToUse.startsWith('http')) {
      coverToUse = 'https://firebasestorage.googleapis.com/v0/b/${ApiConfig.storageBucket}/o/profile_covers%2F$coverToUse';
    }
    String photoToUse = _profilePhotoUrl;
    if (photoToUse.isEmpty) {
      photoToUse = prefs.getString('userPhoto') ??
                   prefs.getString('profile_photo_$currentName') ??
                   prefs.getString('profile_photo_$_profileName') ?? '';
    }

    final String locationToUse = _shopownerLocation.isNotEmpty
        ? _shopownerLocation
        : (prefs.getString('userLocation') ?? prefs.getString('shopLocation') ?? prefs.getString('location') ?? '');
    final String addressToUse = _shopownerAddress.isNotEmpty
        ? _shopownerAddress
        : (prefs.getString('userAddress') ?? prefs.getString('shopAddress') ?? prefs.getString('address') ?? '');
    final String openingHoursToUse = _shopownerOpeningHours.isNotEmpty
        ? _shopownerOpeningHours
        : (prefs.getString('userOpeningHours') ?? prefs.getString('shopOpeningHours') ?? prefs.getString('openingHours') ?? '');

    if (!mounted) return;
    final updatedCover = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (context) => EditProfileScreen(
          currentName: currentName,
          currentBio: currentBio,
          currentPhone: currentPhone,
          currentCategory: currentCategory,
          currentWebsite: currentWebsite,
          currentEmail: currentEmail,
          currentPhotoUrl: photoToUse,
          currentCoverUrl: coverToUse,
          currentLocation: locationToUse,
          currentAddress: addressToUse,
          currentOpeningHours: openingHoursToUse,
          onSave: (name, bio, phone, category, website, email, userPhoto, coverUrl, location, address, openingHours) async {
            final success = await _updateProfile(
              name,
              bio,
              phone,
              category,
              website,
              email,
              userPhoto,
              coverUrl,
              location: location,
              address: address,
              openingHours: openingHours,
            );
            return success;
          },
        ),
      ),
    );

    final latestCover = updatedCover ?? prefs.getString('shopCoverImage') ?? '';
    if (latestCover.isNotEmpty && mounted) {
      setState(() {
        _shopCoverUrl = latestCover;
        if (_profileName.isNotEmpty) {
          _restaurantCovers[_profileName.toLowerCase().trim()] = latestCover;
        }
      });
    }
  }

  void _showCustomerEditProfile(
    String currentName,
    String currentPhone,
    String currentEmail,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final currentBio = prefs.getString('userBio') ?? prefs.getString('bio') ?? '';
    String photoToUse = _profilePhotoUrl;
    if (photoToUse.isEmpty) {
      photoToUse = prefs.getString('userPhoto') ??
                   prefs.getString('profilePhoto') ??
                   prefs.getString('profile_photo_$currentName') ??
                   prefs.getString('profile_photo_$_profileName') ?? '';
    }

    if (!mounted) return;
    final updated = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (context) => CustomerEditProfileScreen(
          currentName: currentName,
          currentBio: currentBio,
          currentPhone: currentPhone,
          currentEmail: currentEmail,
          currentPhotoUrl: photoToUse,
          onSave: (name, bio, phone, email, userPhoto) async {
            final success = await _updateProfile(
              name,
              bio,
              phone,
              '',
              '',
              email,
              userPhoto,
              '',
            );
            return success;
          },
        ),
      ),
    );

    if (updated == true && mounted) {
      final latestName = prefs.getString('userName') ?? currentName;
      final latestPhoto = prefs.getString('userPhoto') ?? '';
      final latestBio = prefs.getString('userBio') ?? prefs.getString('bio') ?? '';
      setState(() {
        _profileName = latestName;
        _profilePhotoUrl = latestPhoto;
        _shopownerBio = latestBio;
      });
      _fetchProfileStats();
    }
  }

  void _showCreateShopAdminModal() {
    String shopName = '';
    String category = 'Superstore';
    String phone = '';
    String email = '';
    String shopLocationName = _currentCity.isNotEmpty ? _currentCity : 'Chennai';
    String shopAddress = "Director's Colony, Kodambakkam, Chennai, Tamil Nadu";

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Container(
              height: MediaQuery.of(context).size.height * 0.85,
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              padding: const EdgeInsets.all(20),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(color: Colors.grey[300], borderRadius: BorderRadius.circular(2)),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: const BoxDecoration(color: Color(0xFFFFF7ED), shape: BoxShape.circle),
                          child: const Icon(Icons.storefront, color: Color(0xFFFF8000), size: 24),
                        ),
                        const SizedBox(width: 12),
                        const Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Admin Panel - Create Shop', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.black)),
                            Text('Select shop location using interactive map', style: TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                          ],
                        ),
                      ],
                    ),
                    const Divider(height: 24),

                    const Text('Shop Name', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.black)),
                    const SizedBox(height: 6),
                    TextField(
                      onChanged: (v) => shopName = v,
                      decoration: InputDecoration(
                        hintText: 'e.g. Balt Superstore Crouch End',
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      ),
                    ),
                    const SizedBox(height: 14),

                    const Text('Category', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.black)),
                    const SizedBox(height: 6),
                    TextField(
                      onChanged: (v) => category = v,
                      decoration: InputDecoration(
                        hintText: 'e.g. Superstore, Restaurant, Express',
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Interactive Shop Location Selector Button
                    const Text('Choose Shop Location (Map)', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.black)),
                    const SizedBox(height: 6),
                    GestureDetector(
                      onTap: () async {
                        debugPrint("LOGCAT_DEBUG: [AdminPanel] Opening map location picker for Shop Creation...");
                        final selectedLocation = await Navigator.push<String>(
                          context,
                          MaterialPageRoute(builder: (_) => BaltMapLocationPickerScreen(initialCity: shopLocationName)),
                        );
                        if (selectedLocation != null && selectedLocation.isNotEmpty) {
                          setModalState(() {
                            shopLocationName = selectedLocation;
                            shopAddress = "Location verified via Interactive Map";
                          });
                          debugPrint("LOGCAT_DEBUG: [AdminPanel] Shop location selected from Map: $selectedLocation");
                        }
                      },
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFF9F5),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0xFFFF6600), width: 1.8),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: const BoxDecoration(
                                color: Color(0xFFFF6600),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.location_on, color: Colors.white, size: 24),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          shopLocationName,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.black),
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFFFF0E6),
                                          borderRadius: BorderRadius.circular(10),
                                        ),
                                        child: const Text(
                                          'Near You',
                                          style: TextStyle(color: Color(0xFFFF6600), fontSize: 11, fontWeight: FontWeight.bold),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    shopAddress,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            const Icon(Icons.edit_location_alt, color: Color(0xFFFF6600), size: 22),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),

                    // Submit Button
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: ElevatedButton(
                        onPressed: () async {
                          final finalShopName = shopName.isNotEmpty ? shopName : 'Balt Express';
                          final prefs = await SharedPreferences.getInstance();
                          await prefs.setString('shop_created_name', finalShopName);
                          await prefs.setString('shop_created_location', shopLocationName);
                          await prefs.setString('shop_created_role', 'shopowner');

                          debugPrint("LOGCAT_DEBUG: [AdminPanel] Shop '$finalShopName' successfully registered with location '$shopLocationName'");
                          if (!mounted) return;
                          Navigator.pop(context);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text("Shop '$finalShopName' created successfully at '$shopLocationName'!")),
                          );
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF111111),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
                        ),
                        child: const Text('Create & Register Shop', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _showAccountLoginDetailsModal() async {
    final prefs = await SharedPreferences.getInstance();
    final userEmail = prefs.getString('userEmail') ?? 'user@dealdioltd.com';
    final userName = prefs.getString('userName') ?? 'Customer User';
    final userRole = prefs.getString('userRole') ?? 'Customer';
    final userCity = prefs.getString('user_selected_city') ?? _currentCity;

    final shopName = prefs.getString('shop_created_name') ?? 'Balt Superstore';
    final shopLocation = prefs.getString('shop_created_location') ?? _currentCity;
    final shopRole = prefs.getString('shop_created_role') ?? 'Shop Owner / Merchant';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return Container(
          height: MediaQuery.of(context).size.height * 0.78,
          decoration: const BoxDecoration(
            color: Color(0xFFF8FAFC),
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          padding: const EdgeInsets.all(20),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(color: Colors.grey[300], borderRadius: BorderRadius.circular(2)),
                  ),
                ),
                const SizedBox(height: 16),
                const Text('Login & Account Details', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.black)),
                const Text('Separated view of Customer Login and Shop Owner Merchant credentials', style: TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                const SizedBox(height: 20),

                // 1. CUSTOMER USER LOGIN DETAILS CARD (Blue Theme)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFF3B82F6), width: 1.5),
                    boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 6, offset: Offset(0, 2))],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: const BoxDecoration(color: Color(0xFFEFF6FF), shape: BoxShape.circle),
                            child: const Icon(Icons.person, color: Color(0xFF3B82F6), size: 22),
                          ),
                          const SizedBox(width: 10),
                          const Text('User Login Details', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: Color(0xFF1E3A8A))),
                          const Spacer(),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(color: const Color(0xFFDBEAFE), borderRadius: BorderRadius.circular(8)),
                            child: const Text('Customer', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF1E40AF))),
                          ),
                        ],
                      ),
                      const Divider(height: 20),
                      _buildDetailRow('User Name', userName),
                      _buildDetailRow('User Email', userEmail),
                      _buildDetailRow('Auth Method', 'Firebase / API Token'),
                      _buildDetailRow('Current City', userCity),
                      _buildDetailRow('Account Status', 'Active & Verified'),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                // 2. SHOP OWNER LOGIN DETAILS CARD (Orange Theme)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFFF8000), width: 1.5),
                    boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 6, offset: Offset(0, 2))],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: const BoxDecoration(color: Color(0xFFFFF7ED), shape: BoxShape.circle),
                            child: const Icon(Icons.store, color: Color(0xFFFF8000), size: 22),
                          ),
                          const SizedBox(width: 10),
                          const Text('Shop Login Details', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: Color(0xFF9A3412))),
                          const Spacer(),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(color: const Color(0xFFFFEDD5), borderRadius: BorderRadius.circular(8)),
                            child: const Text('Shop Owner', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFFC2410C))),
                          ),
                        ],
                      ),
                      const Divider(height: 20),
                      _buildDetailRow('Shop Name', shopName),
                      _buildDetailRow('Shop Location', shopLocation),
                      _buildDetailRow('Role Type', shopRole),
                      _buildDetailRow('Admin Access Token', 'Active (JWT Encrypted)'),
                      _buildDetailRow('Reels & Deals Permissions', 'Full Management'),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 13, color: Color(0xFF64748B), fontWeight: FontWeight.w500)),
          Text(value, style: const TextStyle(fontSize: 13, color: Colors.black, fontWeight: FontWeight.bold)),
        ],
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
            color: Color(0xFF1E1E1E),
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(
            children: [
              Container(
                margin: const EdgeInsets.symmetric(vertical: 12),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Text(
                  type == 'followers' ? 'Followers' : 'Following',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const Divider(color: Colors.white10),
              Expanded(
                child: FutureBuilder<List<dynamic>>(
                  future: () async {
                    try {
                      final prefs = await SharedPreferences.getInstance();
                      final token = prefs.getString('jwtToken') ?? prefs.getString('auth_token');
                      if (token == null) return [];

                      final response = await http.get(
                        Uri.parse('${ApiConfig.baseUrl}/user/$type/$targetId'),
                        headers: {'Authorization': 'Bearer $token'},
                      );

                      if (response.statusCode == 200) {
                        return jsonDecode(response.body) as List<dynamic>;
                      }
                    } catch (e) {
                      debugPrint("Error fetching follow list: $e");
                    }
                    return [];
                  }(),
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator(color: Color(0xFFE9610B)));
                    }
                    if (snapshot.hasError || !snapshot.hasData || snapshot.data!.isEmpty) {
                      return Center(
                        child: Text(
                          type == 'followers' ? 'No followers yet' : 'Not following anyone yet',
                          style: const TextStyle(color: Colors.white54, fontSize: 16),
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
                              color: const Color(0xFF2C2C2C),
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
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                          ),
                          subtitle: Text(
                            bio,
                            style: const TextStyle(color: Colors.white54),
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
                                color: const Color(0xFF2C2C2C),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Text(
                                'Message',
                                style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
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

  static const String _googleMapsApiKey = 'AIzaSyASiTb1ARp9DmK4Z7sU65ICD6ukJztcsmo';
  String _currentCity = 'London';
  bool _isDetectingLocation = false;

  Future<void> _detectCurrentLocation() async {
    if (_isDetectingLocation) return;
    if (mounted) setState(() => _isDetectingLocation = true);

    try {
      final prefs = await SharedPreferences.getInstance();
      final response = await http.get(Uri.parse('https://ipapi.co/json/')).timeout(const Duration(seconds: 4));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final city = data['city']?.toString();
        if (city != null && city.isNotEmpty) {
          if (mounted) {
            setState(() {
              _currentCity = city;
            });
            await prefs.setString('user_selected_city', city);
          }
          return;
        }
      }
    } catch (_) {}

    try {
      final response = await http.get(Uri.parse('http://ip-api.com/json/')).timeout(const Duration(seconds: 4));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final city = (data['city'] ?? data['regionName'] ?? '').toString();
        if (city.isNotEmpty && mounted) {
          setState(() {
            _currentCity = city;
          });
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('user_selected_city', city);
        }
      }
    } catch (_) {} finally {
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
      setState(() {
        _currentCity = selectedCity;
      });
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('user_selected_city', selectedCity);
    }
  }

  Future<void> _loadUserRole() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('userRole', 'shopowner');
    final savedCity = prefs.getString('user_selected_city');
    setState(() {
      _userRole = 'shopowner';
      _profileName = prefs.getString('userName') ?? prefs.getString('username') ?? '';
      _profileEmail = prefs.getString('userEmail') ?? '';
      _profilePassword = prefs.getString('userPassword') ?? '';
      _profileRole = 'shopowner';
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
        _fetchProfileStats();
        return;
      }
      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        debugPrint("MYSQL_LOG: [HomeScreen] Auto-syncing user to MySQL backend...");
        debugPrint("MYSQL_LOG: [HomeScreen] URL: ${ApiConfig.baseUrl}/user/checkRegister");
        final response = await http.post(
          Uri.parse('${ApiConfig.baseUrl}/user/checkRegister'),
          headers: {
            'Content-Type': 'application/x-www-form-urlencoded',
          },
          body: {
            "grant_type": "password",
            "client_id": "saalai_app",
            "email": user.email ?? '',
            "password": "AutoSyncPassword123", // Dummy pass since it is an auto-sync bypass/lookup
            "userMobile": user.email ?? '',
            "deviceID": "balt_device_id_123",
            "mobileType": "A",
            "deviceToken": "balt_device_token",
            "name": user.email != null ? user.email!.split('@')[0] : 'balt.user',
            "referalCode": "",
          },
        ).timeout(const Duration(seconds: 10));
        debugPrint("MYSQL_LOG: [HomeScreen] Success Status Code: ${response.statusCode}");
        debugPrint("MYSQL_LOG: [HomeScreen] Success Response Body: ${response.body}");
        if (response.statusCode == 200) {
          final resData = jsonDecode(response.body);
          if (resData['status'] == true && resData['response'] != null && resData['response']['access_token'] != null) {
            final token = resData['response']['access_token'];
            final prefs = await SharedPreferences.getInstance();
            await prefs.setString('jwtToken', token);
            debugPrint("MYSQL_LOG: [HomeScreen] Token saved successfully in auto-sync");
            _fetchProfileStats();
          }
        }
      } else {
        debugPrint("MYSQL_LOG: [HomeScreen] Sync skipped: No current Firebase user found");
      }
    } catch (e, stack) {
      debugPrint("MYSQL_LOG: [HomeScreen] Error syncing to MySQL: $e");
      debugPrint("MYSQL_LOG: [HomeScreen] Stacktrace: $stack");
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _authSubscription?.cancel();
    _chatNotificationTimer?.cancel();
    _sessionWatchdogTimer?.cancel();
    NotificationService.notificationTapNotifier.removeListener(_handleNotificationTap);
    HomeScreen.newPostNotifier.removeListener(_handleNewPost);
    HomeScreen.globalDeletedPostNotifier.removeListener(_handleGlobalDeletedPost);
    HomeScreen.globalPostSettingsNotifier.removeListener(_handleGlobalPostSettingsChange);
    FeedPostFollowButton.globalFollowNotifier.removeListener(_handleGlobalFollowStateChange);
    _feedPageController.dispose();
    _restaurantSearchController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _verifyUserAccountStatus();
    }
  }

  void _startSessionWatchdog() {
    _sessionWatchdogTimer?.cancel();
    _verifyUserAccountStatus();
    // Periodically verify session validity every 2 seconds for instant live logout popup
    _sessionWatchdogTimer = Timer.periodic(const Duration(milliseconds: 2000), (_) {
      _verifyUserAccountStatus();
    });
  }

  Future<void> _verifyUserAccountStatus() async {
    if (_isAccountDeletedLoggingOut || !mounted) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('jwtToken') ?? prefs.getString('auth_token');
      final fbEmail = FirebaseAuth.instance.currentUser?.email ?? '';
      final email = (prefs.getString('userEmail') ?? (_profileEmail.isNotEmpty ? _profileEmail : fbEmail)).trim();
      final username = (prefs.getString('userName') ?? _profileName).trim();
      final role = (prefs.getString('userRole') ?? _userRole).trim();

      // Local super-admin bypass
      if (username.toLowerCase() == 'admin123' || email.toLowerCase() == 'admin123@gmail.com' || role.toLowerCase() == 'admin') {
        return;
      }

      // If user has completely logged out locally, stop watchdog
      if ((token == null || token.isEmpty) && email.isEmpty && username.isEmpty) {
        _sessionWatchdogTimer?.cancel();
        return;
      }

      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/auth/verify-session'),
        headers: {
          'Content-Type': 'application/json',
          if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
        },
        body: jsonEncode({
          'userId': _myUserId,
          'username': username,
          'email': email,
        }),
      ).timeout(const Duration(seconds: 3));

      if (response.statusCode == 401 || response.statusCode == 403 || response.statusCode == 404 || response.statusCode == 200) {
        final bodyStr = response.body.toLowerCase();
        Map<String, dynamic> data = {};
        try {
          data = jsonDecode(response.body) as Map<String, dynamic>;
        } catch (_) {}

        final bool isSuspended = data['suspended'] == true ||
            data['status'] == 'suspended' ||
            data['accountStatus'] == 'suspended' ||
            bodyStr.contains('account_suspended') ||
            bodyStr.contains('"suspended":true');
        final bool isDeactivated = data['deactivated'] == true ||
            data['status'] == 'deactivated' ||
            data['accountStatus'] == 'deactivated' ||
            bodyStr.contains('account_deactivated') ||
            bodyStr.contains('"deactivated":true');
        final bool isDeleted = data['deleted'] == true ||
            bodyStr.contains('account_deleted') ||
            bodyStr.contains('"deleted":true');

        if (isSuspended || isDeactivated || isDeleted || (response.statusCode == 200 && data['valid'] == false)) {
          final String msg = (data['message'] ?? '').toString().trim();
          final String title = isSuspended
              ? 'Account Suspended'
              : (isDeactivated ? 'Account Deactivated' : 'Account Deleted');
          final String defaultMsg = isSuspended
              ? 'Your shop account has been suspended by the administrator. You have been logged out. Please contact support for assistance.'
              : (isDeactivated
                  ? 'Your shop account has been deactivated by the administrator. You have been logged out.'
                  : 'Your account has been deleted by an administrator.');
          _triggerImmediateAccountDeletedLogout(msg.isNotEmpty ? msg : defaultMsg, title);
        }
      }
    } catch (_) {
      // Do not log out on transient offline errors
    }
  }

  Future<void> _triggerImmediateAccountDeletedLogout([String? message, String? title]) async {
    if (_isAccountDeletedLoggingOut) return;
    _isAccountDeletedLoggingOut = true;

    _sessionWatchdogTimer?.cancel();
    _chatNotificationTimer?.cancel();
    _postArrowHideTimer?.cancel();

    ReelAudioManager.stopAll();
    FeedVideoManager.stopAll();

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.clear();
      await ReelsCacheManager.instance.emptyCache();
      await FirebaseAuth.instance.signOut();
      HomeScreen.newPostNotifier.value = null;
      HomeScreen.globalDeletedPostNotifier.value = null;
    } catch (_) {}

    if (!mounted) return;

    setState(() {
      _reelsData.clear();
      _homeFeedData.clear();
      _profileReels.clear();
      _profilePosts.clear();
      _followingRestaurants.clear();
    });

    final String effectiveTitle = (title != null && title.isNotEmpty)
        ? title
        : ((message ?? '').toLowerCase().contains('suspend')
            ? 'Account Suspended'
            : ((message ?? '').toLowerCase().contains('deactivat') ? 'Account Deactivated' : 'Account Deleted'));

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: const Color(0xFF1E232C),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            const Icon(Icons.person_off_rounded, color: Colors.redAccent, size: 28),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                effectiveTitle,
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18),
              ),
            ),
          ],
        ),
        content: Text(
          message ?? 'Your account has been suspended or deleted by an administrator. You have been logged out.',
          style: const TextStyle(color: Colors.white70, fontSize: 14, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(dialogCtx);
              Navigator.pushAndRemoveUntil(
                context,
                MaterialPageRoute(builder: (_) => const LoginScreen(initialIsSignUp: false)),
                (route) => false,
              );
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFF35C2C1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Text(
                'OK',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _handleNotificationTap() {
    final data = NotificationService.notificationTapNotifier.value;
    if (data != null && mounted) {
      final String type = data['type']?.toString() ?? '';
      final String reelId = data['reelId']?.toString() ?? '';

      if (type == 'follow') {
        final fromUser = data['fromUsername']?.toString() ?? data['sender']?.toString() ?? '';
        if (fromUser.isNotEmpty) {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => BrandProfileScreen(
                brandName: fromUser,
                brandLogo: data['userPhoto']?.toString() ?? '',
              ),
            ),
          );
        } else {
          _showNotificationsModal();
        }
      } else if (type == 'like' || type == 'comment' || type == 'reply' || reelId.isNotEmpty) {
        _openReelFromPushNotification(data);
      } else if (type == 'chat') {
        final String? targetUser = data['sender']?.toString() ?? data['username']?.toString() ?? data['fromUsername']?.toString();
        if (targetUser != null && targetUser.isNotEmpty) {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => DirectChatScreen(
                targetUsername: targetUser,
                targetUserPhoto: data['userPhoto']?.toString() ?? '',
                targetRole: 'shopowner',
              ),
            ),
          );
        }
      } else {
        _showNotificationsModal();
      }
      NotificationService.notificationTapNotifier.value = null;
    }
  }

  Future<void> _openReelFromPushNotification(Map<String, dynamic> data) async {
    final String type = data['type']?.toString() ?? 'like';
    final String reelId = data['reelId']?.toString() ?? '';

    // Show loading indicator
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator(color: Color(0xFFE9610B))),
    );

    try {
      List<Map<String, dynamic>> reelsList = [];
      int targetIndex = -1;

      // 1. Search home feed _reelsData first (preserves full deal overlay & Claim button)
      if (_reelsData.isNotEmpty) {
        reelsList = _reelsData.map((e) => Map<String, dynamic>.from(e)).toList();
        if (reelId.isNotEmpty) {
          for (int i = 0; i < reelsList.length; i++) {
            final r = reelsList[i];
            final id1 = r['id']?.toString() ?? '';
            final id2 = r['_id']?.toString() ?? '';
            if (id1 == reelId || id2 == reelId || (id1.isNotEmpty && reelId.contains(id1)) || (id2.isNotEmpty && reelId.contains(id2))) {
              targetIndex = i;
              break;
            }
          }
        }
      }

      // 2. If target reel not found in _reels, fetch published reels of current user
      if (targetIndex == -1 && _profileName.isNotEmpty) {
        try {
          final url = '${ApiConfig.baseUrl}/user/reels?limit=50&username=${Uri.encodeComponent(_profileName)}';
          final response = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 4));
          if (response.statusCode == 200) {
            final List<dynamic> list = jsonDecode(response.body);
            final userReels = list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
            if (userReels.isNotEmpty) {
              if (reelId.isNotEmpty) {
                for (int i = 0; i < userReels.length; i++) {
                  final r = userReels[i];
                  final id1 = r['id']?.toString() ?? '';
                  final id2 = r['_id']?.toString() ?? '';
                  if (id1 == reelId || id2 == reelId || (id1.isNotEmpty && reelId.contains(id1)) || (id2.isNotEmpty && reelId.contains(id2))) {
                    targetIndex = i;
                    reelsList = userReels;
                    break;
                  }
                }
              }
              if (targetIndex == -1 && reelsList.isEmpty) {
                reelsList = userReels;
                targetIndex = 0;
              }
            }
          }
        } catch (e) {
          debugPrint("Error fetching user reels for push notification: $e");
        }
      }

      // 3. If target reel still not found, fetch all reels from server
      if (targetIndex == -1) {
        try {
          final response = await http.get(Uri.parse('${ApiConfig.baseUrl}/user/reels')).timeout(const Duration(seconds: 4));
          if (response.statusCode == 200) {
            final List<dynamic> list = jsonDecode(response.body);
            final allReels = list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
            if (allReels.isNotEmpty) {
              if (reelId.isNotEmpty) {
                for (int i = 0; i < allReels.length; i++) {
                  final r = allReels[i];
                  final id1 = r['id']?.toString() ?? '';
                  final id2 = r['_id']?.toString() ?? '';
                  if (id1 == reelId || id2 == reelId || (id1.isNotEmpty && reelId.contains(id1)) || (id2.isNotEmpty && reelId.contains(id2))) {
                    targetIndex = i;
                    reelsList = allReels;
                    break;
                  }
                }
              }
              if (targetIndex == -1 && reelsList.isEmpty) {
                reelsList = allReels;
                targetIndex = 0;
              }
            }
          }
        } catch (e) {
          debugPrint("Error fetching all reels for push notification: $e");
        }
      }

      if (targetIndex == -1) targetIndex = 0;

      if (!mounted) return;
      Navigator.pop(context); // Close loading dialog

      if (reelsList.isNotEmpty) {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ProfileReelsPlayerScreen(
              reels: reelsList,
              initialIndex: targetIndex,
              autoOpenComments: type == 'comment' || type == 'reply',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) Navigator.pop(context);
    }
  }

  void _startChatNotificationPolling() {
    _chatNotificationTimer?.cancel();
    _pollChatAndNotificationsOnce();
    _chatNotificationTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      _pollChatAndNotificationsOnce();
    });
  }

  Future<void> _pollChatAndNotificationsOnce() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final myUsername = _profileName.isNotEmpty
          ? _profileName
          : (prefs.getString('userName') ?? prefs.getString('username') ?? prefs.getString('userEmail')?.split('@').first ?? '');

      if (myUsername.isEmpty) {
        if (mounted && !_isConversationsLoaded) {
          setState(() => _isConversationsLoaded = true);
        }
        return;
      }

      // Register FCM token with backend to ensure closed-app push notifications work
      NotificationService().registerTokenForUser(myUsername);

      final response = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/user/chat/conversations?username=${Uri.encodeComponent(myUsername)}'),
      ).timeout(const Duration(seconds: 5));

      if (response.statusCode == 200) {
        final List<dynamic> conversations = jsonDecode(response.body);
        conversations.sort((a, b) {
          final DateTime dtA = DateTime.tryParse(a['createdAt']?.toString() ?? '') ?? DateTime(1970);
          final DateTime dtB = DateTime.tryParse(b['createdAt']?.toString() ?? '') ?? DateTime(1970);
          return dtB.compareTo(dtA);
        });

        int unreadTotal = 0;
        Map<String, dynamic>? newestUnreadConv;

        for (final c in conversations) {
          final msgText = c['lastMessage']?.toString() ?? c['message']?.toString() ?? '';
          final msgType = c['type']?.toString() ?? c['messageType']?.toString() ?? '';
          final isNotif = msgType == 'like' ||
              msgType == 'comment' ||
              msgType == 'reply' ||
              msgType == 'follow' ||
              msgText.contains('Liked') ||
              msgText.contains('liked') ||
              msgText.contains('Commented') ||
              msgText.contains('commented') ||
              msgText.contains('following') ||
              msgText.contains('Replied') ||
              msgText.contains('❤️') ||
              msgText.contains('💬') ||
              msgText.contains('↩️') ||
              msgText.contains('👤');

          if (!isNotif && c['unread'] == true) {
            unreadTotal++;
            if (newestUnreadConv == null) {
              newestUnreadConv = c;
            }
          }
        }

        if (mounted) {
          setState(() {
            _cachedConversationsList = conversations;
            _isConversationsLoaded = true;
            _unreadChatCount = unreadTotal;
          });
          prefs.setString('cached_conversations_$myUsername', jsonEncode(conversations));

          // Trigger In-App Notification Banner for genuine unread chat messages!
          if (newestUnreadConv != null) {
            final String timeKey = newestUnreadConv['createdAt']?.toString() ?? '';
            if (_lastNotifiedMessageTime != timeKey && timeKey.isNotEmpty) {
              _lastNotifiedMessageTime = timeKey;
              final sender = newestUnreadConv['username']?.toString() ?? 'Someone';
              final msgText = newestUnreadConv['lastMessage']?.toString() ?? '';

              NotificationService().showNotification(
                title: 'Message from $sender',
                body: msgText,
                payload: jsonEncode({'sender': sender}),
              );
            }
          }
        }
        await _refreshNotificationCount();
      } else {
        if (mounted && !_isConversationsLoaded) {
          setState(() => _isConversationsLoaded = true);
        }
      }

      // Poll activity notifications (getNotifications syncs from backend and triggers push banners internally)
      await NotificationStorage.getNotifications(myUsername);
      await _refreshNotificationCount();
    } catch (e) {
      debugPrint('Chat & Notification polling error: $e');
      if (mounted && !_isConversationsLoaded) {
        setState(() => _isConversationsLoaded = true);
      }
    }
  }

  String _formatChatTimestamp(String? iso) {
    if (iso == null || iso.isEmpty) return '';
    try {
      final dt = DateTime.parse(iso).toLocal();
      final now = DateTime.now();
      final diff = now.difference(dt);

      if (diff.inSeconds < 60) return 'Just now';
      if (diff.inMinutes < 60) return '${diff.inMinutes}m';
      if (diff.inHours < 24) return '${diff.inHours}h';
      if (diff.inDays < 7) return '${diff.inDays}d';
      return '${dt.day}/${dt.month}';
    } catch (_) {
      return '';
    }
  }

  void _handleNewPost() async {
    final newPost = HomeScreen.newPostNotifier.value;
    if (newPost != null) {
      final newPostId = newPost['id']?.toString();
      final pendingFeedItemId = newPost['feedItemId']?.toString();
      final postMap = Map<String, dynamic>.from(newPost);
      postMap['isLocal'] = true;

      debugPrint("LOGCAT_DEBUG_UPLOAD: [HomeFinal] received newPost in HomeScreen");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [HomeFinal] completedPostId = $newPostId");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [HomeFinal] isFinalComposited = ${postMap['isFinalComposited']}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [HomeFinal] videoUrl = ${postMap['videoUrl']}");

      setState(() {
        void updatePostInList(List<Map<String, dynamic>> list) {
          final idx = list.indexWhere((item) => _isSamePost(item, postMap));
          if (idx != -1) {
            final existing = list[idx];
            final updated = Map<String, dynamic>.from(existing);
            updated.addAll(postMap);
            if (postMap['videoUrl'] != null && postMap['videoUrl'].toString().isNotEmpty) {
              updated['videoUrl'] = postMap['videoUrl'];
            }
            updated['isFinalComposited'] = postMap['isFinalComposited'] ?? existing['isFinalComposited'] ?? true;
            list.removeAt(idx);
            list.insert(0, updated);
          } else {
            list.insert(0, postMap);
          }
        }

        if (postMap['type'] != 'POST') {
          updatePostInList(_reelsData);
        }
        updatePostInList(_homeFeedData);
        if (postMap['type'] == 'POST') {
          updatePostInList(_profilePosts);
        } else {
          updatePostInList(_profileReels);
        }
        _focusedReelIndex = 0;
      });
      if (_feedPageController.hasClients) {
        _feedPageController.jumpToPage(0);
      }
      
      // Give backend 800ms to complete DB write operations, then fetch and refresh page 1!
      Future.delayed(const Duration(milliseconds: 800), () {
        if (mounted) {
          _fetchFeedFromApi(loadMore: false);
        }
      });

      // Save to SharedPreferences local persistence backup
      try {
        final prefs = await SharedPreferences.getInstance();
        final savedReels = prefs.getStringList('local_shared_reels') ?? [];
        final List<Map<String, dynamic>> localItems = [postMap];

        for (final s in savedReels) {
          try {
            final map = Map<String, dynamic>.from(jsonDecode(s));
            if (!_isSamePost(map, postMap)) {
              localItems.add(map);
            }
          } catch (_) {}
        }
        await prefs.setStringList('local_shared_reels', localItems.map((e) => jsonEncode(e)).toList());
        await prefs.setString('cached_reels_json', jsonEncode(_reelsData));
        await prefs.setString('cached_home_feed_json', jsonEncode(_homeFeedData));
        debugPrint("Reel saved to SharedPreferences local persistence successfully!");
      } catch (e) {
        debugPrint("Error saving reel to SharedPreferences: $e");
      }

      HomeScreen.newPostNotifier.value = null;
    }
  }

  Future<void> _loadCachedFeedAndReels() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final reelsJson = prefs.getString('cached_reels_json');
      final feedJson = prefs.getString('cached_home_feed_json');
      final followingJson = prefs.getString('cached_following_restaurants');
      final rawDeletedIds = prefs.getStringList('deleted_reel_ids') ?? [];
      final deletedIds = rawDeletedIds.where((k) => !k.startsWith('http') && !k.startsWith('/') && !k.startsWith('file:') && !k.contains('\\') && !k.contains('/') && !isGenericMediaUrl(k)).toSet();
      if (rawDeletedIds.length != deletedIds.length) {
        prefs.setStringList('deleted_reel_ids', deletedIds.toList());
      }

      bool isDeletedItem(Map<String, dynamic> item) {
        final id = item['id']?.toString().trim();
        if (id != null && id.isNotEmpty && deletedIds.contains(id)) return true;
        final serverId = item['serverId']?.toString().trim();
        if (serverId != null && serverId.isNotEmpty && deletedIds.contains(serverId)) return true;
        final feedItemId = item['feedItemId']?.toString().trim();
        if (feedItemId != null && feedItemId.isNotEmpty && deletedIds.contains(feedItemId)) return true;
        return false;
      }

      final localReelsStrings = prefs.getStringList('local_shared_reels') ?? [];
      final List<Map<String, dynamic>> localReels = [];
      final Set<String> seenLocalIds = {};
      bool dirtyLocalCache = false;
      for (final str in localReelsStrings) {
        try {
          final map = Map<String, dynamic>.from(jsonDecode(str));
          final cleanMap = _cleanItemForJson(map);
          if (str.contains('thumbnailBytes') || str.contains('rawBytes') || str.contains('bytes')) {
            dirtyLocalCache = true;
          }
          final idStr = cleanMap['id']?.toString();
          if (!isDeletedItem(cleanMap)) {
            if (idStr != null) seenLocalIds.add(idStr);
            localReels.add(cleanMap);
          }
        } catch (_) {}
      }
      if (dirtyLocalCache) {
        prefs.setStringList('local_shared_reels', localReels.take(30).map((e) => jsonEncode(_cleanItemForJson(e))).toList());
      }

      final currentRole = (_userRole.isNotEmpty ? _userRole : (prefs.getString('userRole') ?? 'user')).trim().toLowerCase();
      final isShop = currentRole == 'shopowner' || currentRole == 'shop' || currentRole == 'vendor';
      final myShopName = _profileName.isNotEmpty
          ? _profileName
          : (prefs.getString('userName') ?? prefs.getString('username') ?? prefs.getString('userEmail')?.split('@').first ?? '');
      final myShopEmail = _profileEmail.isNotEmpty
          ? _profileEmail
          : (prefs.getString('userEmail') ?? '');

      bool matchesShop(Map<String, dynamic> item) {
        if (item['isLocal'] == true) {
          final lName = (item['username'] ?? item['userName'] ?? '').toString().trim().toLowerCase();
          if (lName.isNotEmpty && myShopName.isNotEmpty && lName != myShopName.toLowerCase()) {
            return false;
          }
          return true;
        }
        final uname = (item['username'] ?? item['userName'] ?? item['productAgentName'] ?? item['name'] ?? '').toString().trim().toLowerCase();
        final uemail = (item['email'] ?? item['userEmail'] ?? '').toString().trim().toLowerCase();
        final uagent = (item['productAgentName'] ?? '').toString().trim().toLowerCase();
        final uid = (item['uid'] ?? item['userId'] ?? item['user_id'] ?? '').toString().trim().toLowerCase();
        final myUid = (FirebaseAuth.instance.currentUser?.uid ?? prefs.getString('auth_token') ?? '').trim().toLowerCase();

        if (myShopName.isEmpty && myShopEmail.isEmpty) return false;

        final nameMatch = myShopName.isNotEmpty && (
            uname == myShopName.toLowerCase() ||
            uagent == myShopName.toLowerCase() ||
            uname.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '') == myShopName.toLowerCase().replaceAll(RegExp(r'[^a-zA-Z0-9]'), '')
        );
        final emailMatch = myShopEmail.isNotEmpty && (
            uemail == myShopEmail.toLowerCase() ||
            uname == myShopEmail.split('@').first.toLowerCase()
        );
        final uidMatch = uid.isNotEmpty && myUid.isNotEmpty && (uid == myUid);

        return nameMatch || emailMatch || uidMatch;
      }

      if (reelsJson != null && reelsJson.isNotEmpty) {
        final List<dynamic> decoded = jsonDecode(reelsJson);
        final List<Map<String, dynamic>> reelsList = [];

        for (final d in decoded) {
          final item = Map<String, dynamic>.from(d);
          if (!isDeletedItem(item)) {
            if (!reelsList.any((r) => _isSamePost(r, item))) {
              reelsList.add(item);
            }
          }
        }
        for (final l in localReels) {
          if (!isDeletedItem(l) && l['type'] != 'POST') {
            if (!reelsList.any((r) => _isSamePost(r, l))) {
              reelsList.insert(0, l);
            }
          }
        }
        if (isShop) {
          reelsList.retainWhere((r) => matchesShop(r));
        }
        _reelsData.clear();
        _reelsData.addAll(_deduplicateMediaList(reelsList));
      } else if (localReels.isNotEmpty) {
        final filteredLocal = localReels.where((r) => !isDeletedItem(r) && r['type'] != 'POST' && (!isShop || matchesShop(r))).toList();
        _reelsData.clear();
        _reelsData.addAll(_deduplicateMediaList(filteredLocal));
      }

      if (feedJson != null && feedJson.isNotEmpty) {
        final List<dynamic> decoded = jsonDecode(feedJson);
        final List<Map<String, dynamic>> feedList = [];

        for (final d in decoded) {
          final item = Map<String, dynamic>.from(d);
          if (!isDeletedItem(item)) {
            if (!feedList.any((r) => _isSamePost(r, item))) {
              feedList.add(item);
            }
          }
        }
        for (final l in localReels) {
          if (!isDeletedItem(l)) {
            if (!feedList.any((r) => _isSamePost(r, l))) {
              feedList.insert(0, l);
            }
          }
        }
        if (isShop) {
          feedList.retainWhere((r) => matchesShop(r));
        }
        _homeFeedData.clear();
        _homeFeedData.addAll(_deduplicateMediaList(feedList));
      } else if (localReels.isNotEmpty) {
        final filteredLocal = localReels.where((r) => !isDeletedItem(r) && (!isShop || matchesShop(r))).toList();
        _homeFeedData.clear();
        _homeFeedData.addAll(_deduplicateMediaList(filteredLocal));
      }

      if (followingJson != null && followingJson.isNotEmpty) {
        final List<dynamic> decoded = jsonDecode(followingJson);
        _followingRestaurants = List<dynamic>.from(decoded);
      }

      if (_reelsData.isNotEmpty || _homeFeedData.isNotEmpty || _followingRestaurants.isNotEmpty) {
        if (mounted) {
          setState(() {
            _isLoadingApi = false;
          });
        }
      }
    } catch (e) {
      debugPrint("Error loading cached reels/feed: $e");
    }
  }

  void removePostFromFeed(String id, [Map<String, dynamic>? postMap]) {
    final cleanId = id.trim();
    final lPath = postMap?['localVideoPath']?.toString().trim() ?? '';
    final lImgPath = postMap?['localImagePath']?.toString().trim() ?? '';
    final vUrl = postMap?['videoUrl']?.toString().trim() ?? '';

    debugPrint("================ LOCAL REMOVE ================");
    debugPrint("[TARGET ID]        : $cleanId");
    debugPrint("[ALL IDS BEFORE]   : ${_reelsData.map((r) => r['id']).toList()}");

    bool isTarget(Map<String, dynamic> item) {
      if (postMap != null && _isSamePost(item, postMap)) return true;
      final itemId = item['id']?.toString().trim();
      if (cleanId.isNotEmpty && itemId != null && itemId == cleanId) return true;
      final sId = item['serverId']?.toString().trim();
      if (cleanId.isNotEmpty && sId != null && sId == cleanId) return true;
      final fId = item['feedItemId']?.toString().trim();
      if (cleanId.isNotEmpty && fId != null && fId == cleanId) return true;
      if (cleanId.isNotEmpty && item['videoUrl']?.toString().trim() == cleanId) return true;
      if (cleanId.isNotEmpty && item['imageUrl']?.toString().trim() == cleanId) return true;
      if (lPath.isNotEmpty && item['localVideoPath']?.toString().trim() == lPath) return true;
      if (lImgPath.isNotEmpty && item['localImagePath']?.toString().trim() == lImgPath) return true;
      if (vUrl.isNotEmpty && item['videoUrl']?.toString().trim() == vUrl) return true;
      return false;
    }

    setState(() {
      _reelsData.removeWhere(isTarget);
      _homeFeedData.removeWhere(isTarget);
      _savedReelsData.removeWhere(isTarget);
      _profileReels.removeWhere(isTarget);
      _profilePosts.removeWhere(isTarget);
      if (_focusedReelIndex >= _reelsData.length) {
        _focusedReelIndex = (_reelsData.length - 1).clamp(0, 999999);
      }
    });

    debugPrint("[ALL IDS AFTER]    : ${_reelsData.map((r) => r['id']).toList()}");
    debugPrint("[REMAINING REELS]  : ${_reelsData.length}");
    debugPrint("==============================================");

    try {
      SharedPreferences.getInstance().then((prefs) async {
        final rawDeleted = prefs.getStringList('deleted_reel_ids') ?? [];
        final deletedIds = rawDeleted.where((k) => !k.startsWith('http') && !k.startsWith('/') && !k.startsWith('file:') && !k.contains('\\') && !k.contains('/') && !isGenericMediaUrl(k)).toList();
        void addDeletedKey(String? k) {
          final s = k?.toString().trim() ?? '';
          if (s.isNotEmpty && !s.startsWith('http') && !s.startsWith('/') && !s.startsWith('file:') && !s.contains('\\') && !s.contains('/') && !isGenericMediaUrl(s) && !deletedIds.contains(s)) {
            deletedIds.add(s);
          }
        }
        addDeletedKey(cleanId);
        if (postMap != null) {
          addDeletedKey(postMap['id']?.toString());
          addDeletedKey(postMap['serverId']?.toString());
          addDeletedKey(postMap['feedItemId']?.toString());
        }
        await prefs.setStringList('deleted_reel_ids', deletedIds);

        await prefs.setString('cached_reels_json', jsonEncode(_reelsData.take(50).map((e) => _cleanItemForJson(e)).toList()));
        await prefs.setString('cached_home_feed_json', jsonEncode(_homeFeedData.take(50).map((e) => _cleanItemForJson(e)).toList()));
        if (_profileName.isNotEmpty) {
          await prefs.setString('cached_profile_reels_$_profileName', jsonEncode(_profileReels.take(50).map((e) => _cleanItemForJson(e)).toList()));
          await prefs.setString('cached_profile_posts_$_profileName', jsonEncode(_profilePosts.take(50).map((e) => _cleanItemForJson(e)).toList()));
        }

        // Clean local_shared_reels
        final localReelsStrings = prefs.getStringList('local_shared_reels') ?? [];
        final updatedLocal = localReelsStrings.where((str) {
          try {
            final decoded = jsonDecode(str);
            return !isTarget(decoded is Map ? Map<String, dynamic>.from(decoded) : {});
          } catch (_) {
            return true;
          }
        }).toList();
        await prefs.setStringList('local_shared_reels', updatedLocal);

        // Clean all cached brand and profile reels & posts
        final allKeys = prefs.getKeys();
        for (final k in allKeys) {
          if (k.startsWith('cached_brand_reels_') || k.startsWith('cached_brand_posts_') ||
              k.startsWith('cached_profile_reels_') || k.startsWith('cached_profile_posts_')) {
            final strVal = prefs.getString(k);
            if (strVal != null && strVal.isNotEmpty) {
              try {
                final List<dynamic> dec = jsonDecode(strVal);
                final fil = dec.where((item) => !isTarget(item is Map ? Map<String, dynamic>.from(item) : {})).toList();
                await prefs.setString(k, jsonEncode(fil));
              } catch (_) {}
            }
          }
        }
      });
    } catch (_) {}
  }

  void _navigateToReelInTab(Map<String, dynamic> post) {
    ReelAudioManager.stopAll();
    FeedVideoManager.stopAll();
    int targetIdx = _reelsData.indexWhere((r) => _isSamePost(r, post));
    if (targetIdx < 0) {
      _reelsData.insert(0, post);
      targetIdx = 0;
    }
    setState(() {
      _activeNavIndex = 1;
      _focusedReelIndex = targetIdx;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_feedPageController.hasClients) {
        _feedPageController.jumpToPage(targetIdx);
      }
    });
  }

  Future<void> _fetchFeedFromApi({bool loadMore = false}) async {
    debugPrint("LOGCAT_DEBUG: [HomeScreen] Fetching feed from API. LoadMore: $loadMore, Offset: $_reelsOffset");
    if (loadMore) {
      if (!_hasMoreReels || _isFetchingMore) return;
      _isFetchingMore = true;
    } else {
      _reelsOffset = 0;
      _hasMoreReels = true;
      if (_reelsData.isEmpty && _homeFeedData.isEmpty) {
        setState(() {
          _isLoadingApi = true;
        });
      }
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      final currentRole = (_userRole.isNotEmpty ? _userRole : (prefs.getString('userRole') ?? 'user')).trim().toLowerCase();
      final isShop = currentRole == 'shopowner' || currentRole == 'shop' || currentRole == 'vendor';
      final myShopName = _profileName.isNotEmpty
          ? _profileName
          : (prefs.getString('userName') ?? prefs.getString('username') ?? prefs.getString('userEmail')?.split('@').first ?? '');

      // Fetch shared reels from the Node server endpoint
      List<dynamic> backendReels = [];
      try {
        if (isShop && myShopName.isNotEmpty) {
          // If shopowner, ONLY fetch this shop's specific reels directly from backend database
          final shopUrl = '${ApiConfig.baseUrl}/user/reels?limit=50&offset=$_reelsOffset&username=${Uri.encodeComponent(myShopName)}';
          debugPrint("LOGCAT_DEBUG: [HomeScreen] GET shop specific reels: $shopUrl");
          final shopResponse = await http.get(Uri.parse(shopUrl));
          if (shopResponse.statusCode == 200) {
            backendReels = jsonDecode(shopResponse.body);
            debugPrint("LOGCAT_DEBUG: [HomeScreen] Fetched ${backendReels.length} shop reels from server.");
          }
        } else {
          final globalUrl = '${ApiConfig.baseUrl}/user/reels?limit=50&offset=$_reelsOffset';
          debugPrint("LOGCAT_DEBUG: [HomeScreen] GET request to: $globalUrl");
          final globalResponse = await http.get(Uri.parse(globalUrl));
          debugPrint("LOGCAT_DEBUG: [HomeScreen] API response code: ${globalResponse.statusCode}");
          if (globalResponse.statusCode == 200) {
            backendReels = jsonDecode(globalResponse.body);
            debugPrint("LOGCAT_DEBUG: [HomeScreen] Fetched ${backendReels.length} reels from server.");
          }
        }
      } catch (err) {
        debugPrint("LOGCAT_DEBUG: [HomeScreen] Connection/Parsing error: $err");
      }

      if (backendReels.length < 50) {
        _hasMoreReels = false;
      }

      final sampleJsonData = {
        "response": {
          "feedList": backendReels
        },
        "status": true
      };

      await _parseBaltApiResponse(sampleJsonData, loadMore: loadMore);
      _reelsOffset += backendReels.length;
    } catch (e) {
      print('Error parsing API feed: $e');
    }

    setState(() {
      _isLoadingApi = false;
      _isFetchingMore = false;
    });
    _fetchFollowingRestaurants();
  }

  Future<void> _parseBaltApiResponse(Map<String, dynamic> decoded, {bool loadMore = false}) async {
    if (decoded['status'] == true && decoded['response'] != null) {
      final resp = decoded['response'];
      
      // Support single unified array ('reels' or 'feedList') as well as separate arrays
      final List<dynamic> rawFeed = [
        ...?resp['feedList'],
        ...?resp['reels'],
        ...?resp['reelsList'],
        ...?resp['postsList'],
        ...?resp['signupDealsList'],
        ...?resp['latestDealsList'],
      ];
      
      final prefs = await SharedPreferences.getInstance();
      final rawDeleted = prefs.getStringList('deleted_reel_ids') ?? [];
      final deletedIds = rawDeleted.where((k) => !k.startsWith('http') && !k.startsWith('/') && !k.startsWith('file:') && !k.contains('\\') && !k.contains('/') && !isGenericMediaUrl(k)).toSet();

      bool isDeletedItem(Map<String, dynamic> item) {
        final id = item['id']?.toString().trim();
        if (id != null && id.isNotEmpty && deletedIds.contains(id)) return true;
        final serverId = item['serverId']?.toString().trim();
        if (serverId != null && serverId.isNotEmpty && deletedIds.contains(serverId)) return true;
        final feedItemId = item['feedItemId']?.toString().trim();
        if (feedItemId != null && feedItemId.isNotEmpty && deletedIds.contains(feedItemId)) return true;
        return false;
      }

      final List<Map<String, dynamic>> apiItems = [];
      for (final item in rawFeed) {
        final itemId = item['id']?.toString().trim();
        final videoUrl = item['videoUrl'] ?? item['dealVideo'] ?? item['mediaUrl'];
        final imageUrl = item['imageUrl'] ?? item['productImage'] ?? item['dealImage'];

        if (itemId != null && itemId.isNotEmpty && deletedIds.contains(itemId)) continue;

        final rawType = (item['type'] ?? item['productType'] ?? 'REEL').toString().toUpperCase();
        final rawVideo = (videoUrl ?? '').toString().trim();
        final bool hasValidVideo = rawVideo.isNotEmpty && (rawVideo.startsWith('http') || (item['isLocal'] == true && File(rawVideo).existsSync()));
        final isPost = rawType == 'POST' || rawType == 'POSE' || rawType == 'PHOTO';
        final isLocallyLiked = itemId != null && prefs.getBool('liked_reel_$itemId') == true;

        final audioUrl = item['audioUrl'] ?? item['audioPath'] ?? item['audio'] ?? item['musicUrl'];
        final audioPath = item['audioPath'] ?? item['audioUrl'] ?? item['audio'] ?? item['musicUrl'];
        final audioClips = item['audioClips'];
        final musicName = item['musicName'] ?? item['audioTitle'];
        final localImagePath = item['localImagePath'];
        final bool hasAudio = (audioUrl != null && audioUrl.toString().trim().isNotEmpty) ||
            (audioPath != null && audioPath.toString().trim().isNotEmpty) ||
            (audioClips != null && audioClips.isNotEmpty);

        final String? effectiveMusicName = isPost
            ? (hasAudio ? (musicName ?? 'Original Audio') : null)
            : (musicName ?? (hasAudio ? 'Original Audio' : 'Original Sound - ${item['userName'] ?? item['username'] ?? 'Balt'}'));

        apiItems.add({
          'id': itemId,
          'type': isPost ? 'POST' : 'REEL',
          'videoUrl': isPost ? null : (videoUrl ?? 'https://vjs.zencdn.net/v/oceans.mp4'),
          'imageUrl': imageUrl ?? 'https://res.cloudinary.com/ddpoints/f_auto,q_auto,w_200/product/8e84d22af5a169fc.png',
          'localImagePath': localImagePath,
          'localVideoPath': item['localVideoPath'],
          'username': item['userName'] ?? item['username'] ?? item['productAgentName'] ?? 'balt.user',
          'userName': item['userName'] ?? item['username'] ?? item['productAgentName'] ?? 'balt.user',
          'email': item['email'] ?? item['userEmail'] ?? '',
          'userEmail': item['userEmail'] ?? item['email'] ?? '',
          'productAgentName': item['productAgentName'] ?? item['username'] ?? item['userName'] ?? '',
          'uid': item['uid'] ?? item['userId'] ?? item['user_id'] ?? '',
          'caption': item['caption'] ?? item['productName'] ?? '',
          'musicName': effectiveMusicName,
          'audioUrl': audioUrl,
          'audioPath': audioPath,
          'audioClips': audioClips,
          'textClips': item['textClips'],
          'videoClips': item['videoClips'],
          'stickers': item['stickers'],
          'filterName': item['filterName'],
          'isMuted': item['isMuted'] == true,
          'videoVolume': item['videoVolume'],
          'musicVolume': item['musicVolume'],
          'imageDurationMs': item['imageDurationMs'],
          'isFinalComposited': item['isFinalComposited'],
          'hasBurnedInText': item['hasBurnedInText'],
          'trimStartMs': item['trimStartMs'],
          'trimEndMs': item['trimEndMs'],
          'likes': item['likesCount'] ?? item['likes'] ?? '0',
          'comments': item['commentsCount'] ?? item['comments'] ?? '0',
          'shares': item['sharesCount'] ?? item['shares'] ?? '0',
          'views': item['viewsCount'] ?? item['views'] ?? '0',
          'swipes': item['swipesCount'] ?? item['swipes_count'] ?? item['swipes'] ?? '0',
          'swipeCount': int.tryParse((item['swipesCount'] ?? item['swipes_count'] ?? item['swipes'] ?? '0').toString()) ?? 0,
          'isLiked': item['isLiked'] == true || item['productFavourite'] == 1 || isLocallyLiked,
          'userPhoto': item['userPhoto'] ?? item['productAgentImage'],
          'location': item['location'],
          'dealTitle': item['dealTitle'],
          'dealDescription': item['dealDescription'],
          'dealPrice': item['dealPrice'],
          'dealExpiry': item['dealExpiry'],
          'buyProduct': item['buyProduct'],
          'getProduct': item['getProduct'],
          'comments_disabled': item['comments_disabled'] == true || item['comments_disabled'] == 1 || item['comments_disabled'] == '1' || item['comments_disabled'] == 'true',
          'likes_disabled': item['likes_disabled'] == true || item['likes_disabled'] == 1 || item['likes_disabled'] == '1' || item['likes_disabled'] == 'true',
          'shares_disabled': item['shares_disabled'] == true || item['shares_disabled'] == 1 || item['shares_disabled'] == '1' || item['shares_disabled'] == 'true',
          'createdAt': item['created_at'] ?? item['createdAt'] ?? item['timestamp'] ?? item['time'],
          'created_at': item['created_at'] ?? item['createdAt'] ?? item['timestamp'] ?? item['time'],
        });
        SwipeTrackerService.syncServerItemSwipe(apiItems.last);
      }

      final localReelsStrings = prefs.getStringList('local_shared_reels') ?? [];
      final List<Map<String, dynamic>> localReels = [];
      final Set<String> seenLocalIds = {};
      for (final str in localReelsStrings) {
        try {
          final map = Map<String, dynamic>.from(jsonDecode(str));
          final idStr = map['id']?.toString();
          if (!isDeletedItem(map)) {
            if (idStr != null) seenLocalIds.add(idStr);
            localReels.add(map);
          }
        } catch (_) {}
      }

      // Sync local editing metadata (textClips, videoClips, stickers, interaction settings) into apiItems if backend didn't return them
      for (final a in apiItems) {
        for (final l in localReels) {
          if (_isSamePost(l, a)) {
            if (a['textClips'] == null && l['textClips'] != null) a['textClips'] = l['textClips'];
            if (a['videoClips'] == null && l['videoClips'] != null) a['videoClips'] = l['videoClips'];
            if (a['stickers'] == null && l['stickers'] != null) a['stickers'] = l['stickers'];
            if (a['localVideoPath'] == null && l['localVideoPath'] != null) a['localVideoPath'] = l['localVideoPath'];
            if (a['localImagePath'] == null && l['localImagePath'] != null) a['localImagePath'] = l['localImagePath'];
            if (l['comments_disabled'] != null) a['comments_disabled'] = l['comments_disabled'];
            if (l['likes_disabled'] != null) a['likes_disabled'] = l['likes_disabled'];
            if (l['shares_disabled'] != null) a['shares_disabled'] = l['shares_disabled'];
            break;
          }
        }
      }

      if (apiItems.isNotEmpty) {
        // Asynchronously pre-cache videos in the background WITHOUT blocking UI rendering!
        _preCacheApiReels(apiItems);
      }

      if (apiItems.isNotEmpty || localReels.isNotEmpty) {
        setState(() {
          final roleLower = (_userRole.isNotEmpty ? _userRole : (prefs.getString('userRole') ?? 'user')).trim().toLowerCase();
          final isShop = roleLower == 'shopowner' || roleLower == 'shop' || roleLower == 'vendor';
          final myShopName = _profileName.isNotEmpty
              ? _profileName
              : (prefs.getString('userName') ?? prefs.getString('username') ?? prefs.getString('userEmail')?.split('@').first ?? '');
          final myShopEmail = _profileEmail.isNotEmpty
              ? _profileEmail
              : (prefs.getString('userEmail') ?? '');

          bool matchesShop(Map<String, dynamic> item) {
            if (item['isLocal'] == true) {
              final lName = (item['username'] ?? item['userName'] ?? '').toString().trim().toLowerCase();
              if (lName.isNotEmpty && myShopName.isNotEmpty && lName != myShopName.toLowerCase()) {
                return false;
              }
              return true;
            }
            final uname = (item['username'] ?? item['userName'] ?? item['productAgentName'] ?? '').toString().trim().toLowerCase();
            final uemail = (item['email'] ?? item['userEmail'] ?? '').toString().trim().toLowerCase();
            final uagent = (item['productAgentName'] ?? '').toString().trim().toLowerCase();
            final uid = (item['uid'] ?? item['userId'] ?? item['user_id'] ?? '').toString().trim().toLowerCase();
            final myUid = (FirebaseAuth.instance.currentUser?.uid ?? prefs.getString('auth_token') ?? '').trim().toLowerCase();

            if (myShopName.isEmpty && myShopEmail.isEmpty) return false;

            final nameMatch = myShopName.isNotEmpty && (
                uname == myShopName.toLowerCase() ||
                uagent == myShopName.toLowerCase() ||
                uname.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '') == myShopName.toLowerCase().replaceAll(RegExp(r'[^a-zA-Z0-9]'), '')
            );
            final emailMatch = myShopEmail.isNotEmpty && (
                uemail == myShopEmail.toLowerCase() ||
                uname == myShopEmail.split('@').first.toLowerCase()
            );
            final uidMatch = uid.isNotEmpty && myUid.isNotEmpty && (uid == myUid);

            return nameMatch || emailMatch || uidMatch;
          }

          if (loadMore) {
            final Set<String> existingIds = _reelsData.map((e) => e['id']?.toString() ?? '').toSet();
            for (final item in apiItems) {
              if (isShop && !matchesShop(item)) continue;
              final id = item['id']?.toString();
              if (id != null && !existingIds.contains(id)) {
                existingIds.add(id);
                if (item['type'] != 'POST') {
                  _reelsData.add(item);
                }
                _homeFeedData.add(item);
              } else {
                final existing = _homeFeedData.firstWhere((e) => _isSamePost(e, item), orElse: () => {});
                if (existing.isNotEmpty) {
                  existing['likes'] = item['likes'] ?? existing['likes'];
                  existing['comments'] = item['comments'] ?? existing['comments'];
                  existing['views'] = item['views'] ?? existing['views'];
                  existing['shares'] = item['shares'] ?? existing['shares'];
                  existing['swipes'] = item['swipes'] ?? existing['swipes'];
                  if (item['isLiked'] == true) existing['isLiked'] = true;
                }
              }
            }
          } else {
            final List<Map<String, dynamic>> activeLocalUploads = [];
            final List<Map<String, dynamic>> publishedList = [];

            // 1. Sync localReels with API items (clear isLocal if already on server, update likes & comments)
            bool localReelsChanged = false;
            for (final l in localReels) {
              final matchingApi = apiItems.firstWhere(
                (a) => _isSamePost(a, l),
                orElse: () => {},
              );
              if (matchingApi.isNotEmpty) {
                l['isLocal'] = false;
                if (matchingApi['id'] != null) l['serverId'] = matchingApi['id'].toString();
                l['likes'] = matchingApi['likes'] ?? l['likes'] ?? '0';
                l['comments'] = matchingApi['comments'] ?? l['comments'] ?? '0';
                l['views'] = matchingApi['views'] ?? l['views'] ?? '0';
                l['shares'] = matchingApi['shares'] ?? l['shares'] ?? '0';
                l['swipes'] = matchingApi['swipes'] ?? l['swipes'] ?? '0';
                if (matchingApi['isLiked'] == true) l['isLiked'] = true;
                localReelsChanged = true;
              }
            }
            if (localReelsChanged) {
              prefs.setStringList('local_shared_reels', localReels.map((e) => jsonEncode(_cleanItemForJson(e))).toList());
            }

            // 2. Gather ONLY genuinely pending in-flight local uploads (NOT already published on server)
            for (final cur in _homeFeedData) {
              if (cur['isLocal'] == true && !apiItems.any((a) => _isSamePost(a, cur))) {
                if (!isShop || matchesShop(cur)) {
                  if (!activeLocalUploads.any((r) => _isSamePost(r, cur))) {
                    activeLocalUploads.add(cur);
                  }
                }
              }
            }
            for (final l in localReels) {
              if (!isShop || matchesShop(l)) {
                if (l['isLocal'] == true && !apiItems.any((a) => _isSamePost(a, l))) {
                  if (!activeLocalUploads.any((r) => _isSamePost(r, l))) {
                    activeLocalUploads.add(l);
                  }
                } else if (!publishedList.any((r) => _isSamePost(r, l))) {
                  publishedList.add(l);
                }
              }
            }

            // 3. Merge API items into published list (taking real-time server engagement stats)
            for (final a in apiItems) {
              if (isShop && !matchesShop(a)) continue;
              final idx = publishedList.indexWhere((r) => _isSamePost(r, a));
              if (idx == -1) {
                publishedList.add(a);
              } else {
                final localItem = publishedList[idx];
                if (a['id'] != null) {
                  localItem['serverId'] = a['id'].toString();
                  localItem['id'] = a['id'].toString();
                }
                if (a['videoUrl'] != null && a['videoUrl'].toString().startsWith('http')) {
                  localItem['videoUrl'] = a['videoUrl'];
                }
                if (a['imageUrl'] != null && a['imageUrl'].toString().startsWith('http')) {
                  localItem['imageUrl'] = a['imageUrl'];
                }
                localItem['likes'] = a['likes'] ?? localItem['likes'] ?? '0';
                localItem['views'] = a['views'] ?? localItem['views'] ?? '0';
                localItem['comments'] = a['comments'] ?? localItem['comments'] ?? '0';
                localItem['shares'] = a['shares'] ?? localItem['shares'] ?? '0';
                localItem['swipes'] = a['swipes'] ?? localItem['swipes'] ?? '0';
                if (a['isLiked'] == true) localItem['isLiked'] = true;
                localItem['isLocal'] = false;
                if (a['textClips'] != null && (a['textClips'] as List).isNotEmpty) {
                  localItem['textClips'] = a['textClips'];
                } else if (localItem['textClips'] != null) {
                  a['textClips'] = localItem['textClips'];
                }
                if (a['videoClips'] != null && (a['videoClips'] as List).isNotEmpty) {
                  localItem['videoClips'] = a['videoClips'];
                } else if (localItem['videoClips'] != null) {
                  a['videoClips'] = localItem['videoClips'];
                }
              }
            }

            // 4. Sort published items by newest ID / createdAt descending
            publishedList.sort((a, b) {
              final idA = int.tryParse(a['id']?.toString() ?? a['serverId']?.toString() ?? '0') ?? 0;
              final idB = int.tryParse(b['id']?.toString() ?? b['serverId']?.toString() ?? '0') ?? 0;
              if (idA != 0 && idB != 0) return idB.compareTo(idA);
              final timeA = (a['createdAt'] ?? a['created_at'] ?? '').toString();
              final timeB = (b['createdAt'] ?? b['created_at'] ?? '').toString();
              return timeB.compareTo(timeA);
            });

            // 5. Combine active local uploads (at top) followed by sorted published items
            final List<Map<String, dynamic>> mergedReels = [
              ...activeLocalUploads,
              ...publishedList.where((p) => !activeLocalUploads.any((a) => _isSamePost(a, p))),
            ];

            if (isShop) {
              mergedReels.retainWhere((item) => matchesShop(item));
            }

            _reelsData.clear();
            _reelsData.addAll(mergedReels.where((item) => item['type'] != 'POST'));
            _homeFeedData.clear();
            _homeFeedData.addAll(mergedReels);
          }
        });

        // Save to SharedPreferences for instant local loading
        try {
          prefs.setString('cached_reels_json', jsonEncode(_reelsData.take(50).map((e) => _cleanItemForJson(e)).toList()));
          prefs.setString('cached_home_feed_json', jsonEncode(_homeFeedData.take(50).map((e) => _cleanItemForJson(e)).toList()));
        } catch (e) {
          debugPrint("Error saving reels cache: $e");
        }
      } else {
        if (!loadMore) {
          setState(() {
            _reelsData.clear();
            _homeFeedData.clear();
          });
          try {
            prefs.remove('cached_reels_json');
            prefs.remove('cached_home_feed_json');
          } catch (_) {}
        }
      }
    }
  }

  Future<void> _preCacheApiReels(List<Map<String, dynamic>> items) async {
    // Gentle sequential caching: wait 2 seconds so the active video gets full bandwidth to stream immediately
    Future.delayed(const Duration(seconds: 2), () async {
      int count = 0;
      for (final item in items) {
        if (!mounted) break;
        if (item['type'] == 'REEL') {
          final videoUrl = item['videoUrl']?.toString();
          if (videoUrl != null && videoUrl.startsWith('http')) {
            count++;
            try {
              await ReelsCacheManager.instance.getSingleFile(videoUrl);
              debugPrint("LOGCAT_DEBUG: [SoftCache] Pre-cached reel: $videoUrl");
            } catch (e) {
              debugPrint("LOGCAT_DEBUG: [SoftCache] Pre-cache error: $e");
            }
            if (count >= 2) break;
            await Future.delayed(const Duration(milliseconds: 1200));
          }
        }
      }
    });
  }

  void _showNotificationsModal() {
    final username = _profileName.isNotEmpty ? _profileName : 'balt.user';
    debugPrint("LOGCAT_DEBUG: [_showNotificationsModal] Opening NotificationScreen with currentUsername='$username'");
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => NotificationScreen(
          currentUsername: username,
          currentUserPhoto: _profilePhotoUrl,
          homeFeedData: _homeFeedData,
        ),
      ),
    ).then((_) {
      _refreshNotificationCount();
    });
  }

  Future<void> _refreshNotificationCount() async {
    final username = _profileName.isNotEmpty ? _profileName : 'balt.user';
    debugPrint("LOGCAT_DEBUG: [_refreshNotificationCount] Checking unread for username='$username'");
    final count = await NotificationStorage.getUnreadCount(username);
    debugPrint("LOGCAT_DEBUG: [_refreshNotificationCount] Unread count=$count");
    if (mounted) {
      setState(() {
        _unreadNotificationCount = count;
      });
    }
  }

  bool _isShopUser() {
    return true;
  }

  bool _matchesCurrentShop(Map<String, dynamic> item) {
    final myName = _profileName.trim().toLowerCase();
    final myEmail = _profileEmail.trim().toLowerCase();

    if (myName.isEmpty && myEmail.isEmpty) return false;

    final itemUsername = (item['username'] ?? item['userName'] ?? item['productAgentName'] ?? item['name'] ?? '').toString().trim().toLowerCase();
    final itemEmail = (item['email'] ?? item['userEmail'] ?? '').toString().trim().toLowerCase();
    final itemAgent = (item['productAgentName'] ?? '').toString().trim().toLowerCase();

    if (item['isLocal'] == true) {
      if (itemUsername.isNotEmpty && myName.isNotEmpty && itemUsername != myName) {
        return false;
      }
      if (itemEmail.isNotEmpty && myEmail.isNotEmpty && itemEmail != myEmail) {
        return false;
      }
      return true;
    }

    if (myName.isNotEmpty) {
      if (itemUsername == myName || itemAgent == myName) return true;
      final cleanItem = itemUsername.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '');
      final cleanMy = myName.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '');
      if (cleanItem.isNotEmpty && cleanMy.isNotEmpty && cleanItem == cleanMy) return true;
    }

    if (myEmail.isNotEmpty) {
      if (itemEmail == myEmail) return true;
      final emailPrefix = myEmail.split('@').first;
      if (emailPrefix.isNotEmpty && (itemUsername == emailPrefix || itemEmail.startsWith(emailPrefix))) return true;
    }

    return false;
  }

  Widget _buildHomeFeedTab() {
    final effectiveFeed = _isShopUser()
        ? _homeFeedData.where((post) => _matchesCurrentShop(post)).toList()
        : _homeFeedData;

    return SafeArea(
      child: RefreshIndicator(
        onRefresh: () async {
          await _fetchFeedFromApi(loadMore: false);
        },
        child: ListView(
          key: const PageStorageKey<String>('home_feed_scroll_key'),
          physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
          padding: EdgeInsets.zero,
          children: [
          // 1. Header Row (Location Selector & Chat Icon)
          Padding(
            padding: const EdgeInsets.fromLTRB(16.0, 4.0, 16.0, 8.0),
            child: Row(
              children: [
                GestureDetector(
                  onTap: _showLocationSelectorBottomSheet,
                  child: Row(
                    children: [
                      const Icon(Icons.location_on, color: Color(0xFFE9610B), size: 24),
                      const SizedBox(width: 4),
                      Text(
                        _currentCity,
                        style: GoogleFonts.inter(
                          color: Colors.black,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(width: 2),
                      const Icon(Icons.keyboard_arrow_down, color: Colors.black, size: 22),
                    ],
                  ),
                ),
                const Spacer(),
                Stack(
                  children: [
                    IconButton(
                      onPressed: _showNotificationsModal,
                      icon: const Icon(
                        Icons.notifications_none_outlined,
                        color: Colors.black,
                        size: 28,
                      ),
                    ),
                    if (_unreadNotificationCount > 0)
                      Positioned(
                        right: 6,
                        top: 6,
                        child: Container(
                          padding: const EdgeInsets.all(4),
                          decoration: const BoxDecoration(
                            color: Color(0xFFE9610B),
                            shape: BoxShape.circle,
                          ),
                          constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
                          child: Text(
                            _unreadNotificationCount > 99 ? '99+' : _unreadNotificationCount.toString(),
                            style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),

          // 2. Brand Horizontal List (Stories) - Hide for Shop Owners
          if (_userRole != 'shopowner')
            SizedBox(
              height: 110,
              child: _followingRestaurants.isEmpty
                  ? const Center(
                      child: Text(
                        'No followed restaurants',
                        style: TextStyle(color: Colors.black54, fontSize: 13),
                      ),
                    )
                  : ListView.builder(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 12.0),
                      physics: const BouncingScrollPhysics(),
                      itemCount: _followingRestaurants.length,
                      itemBuilder: (context, index) {
                        final rest = _followingRestaurants[index];
                        final name = (rest['username'] ?? rest['name'] ?? 'Restaurant').toString().trim();
                        final bio = (rest['bio'] ?? rest['description'] ?? '').toString();
                        final category = (rest['category'] ?? rest['type'] ?? '').toString();
                        final phone = (rest['phoneNumber'] ?? rest['phone'] ?? '').toString();
                        final website = (rest['website'] ?? '').toString();
                        final email = (rest['email'] ?? '').toString();
                        String logo = (rest['userPhoto'] ?? rest['logo'] ?? '').toString().trim();

                        if (logo.isEmpty || !logo.startsWith('http') || logo.contains('photo-1568901346375')) {
                          for (final r in _registeredRestaurants) {
                            final rName = (r['username'] ?? r['name'] ?? r['restaurantName'] ?? '').toString().trim().toLowerCase();
                            if (rName.isNotEmpty && (rName == name.toLowerCase() || rName.contains(name.toLowerCase()) || name.toLowerCase().contains(rName))) {
                              final p = (r['userPhoto'] ?? r['logo'] ?? '').toString().trim();
                              if (p.isNotEmpty && p.startsWith('http') && !p.contains('photo-1568901346375')) {
                                logo = p;
                                rest['userPhoto'] = p;
                                rest['logo'] = p;
                                break;
                              }
                            }
                          }
                        }

                        final restId = rest['id'] is int ? rest['id'] as int : int.tryParse(rest['id']?.toString() ?? '');
                        return _buildBrandStory(
                          name,
                          logo,
                          bio,
                          category,
                          phone,
                          website,
                          email,
                          targetUserId: restId,
                        );
                      },
                    ),
            ),

          // 2.25. Instagram-style Reel Upload Progress Banner
          const ReelUploadProgressBanner(),

          // 2.5. Dynamic Post Feed Items (shared reels/posts)
          if (_isLoadingApi && effectiveFeed.isEmpty)
            Container(
              height: 280,
              alignment: Alignment.center,
              child: const Center(
                child: CircularProgressIndicator(
                  color: Color(0xFF1E232C),
                ),
              ),
            )
          else if (effectiveFeed.isNotEmpty)
            ...effectiveFeed.map((post) => _buildDynamicFeedPost(post)).toList()
          else
            Container(
              height: 320,
              alignment: Alignment.center,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.video_library_outlined, size: 64, color: Colors.grey[400]),
                  const SizedBox(height: 16),
                  Text(
                    _userRole == 'shopowner' ? 'No Posts or Reels Yet' : 'No posts available yet.',
                    style: const TextStyle(color: Colors.black54, fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _userRole == 'shopowner'
                        ? 'Posts & Reels you create will appear here.'
                        : 'Be the first to share a post!',
                    style: const TextStyle(color: Colors.black38, fontSize: 13),
                  ),
                ],
              ),
            ),
        ],
        ),
      ),
    );
  }

  Widget _buildBrandStory(
    String name, 
    String imageUrl, 
    String bio, 
    String category, 
    String phone, 
    String website,
    String email, {
    int? targetUserId,
  }) {
    String resolvedPhoto = imageUrl.trim();
    bool hasValidImage = resolvedPhoto.isNotEmpty &&
        resolvedPhoto.startsWith('http') &&
        !resolvedPhoto.contains('photo-1568901346375');

    // 1. Search in registered restaurants
    if (!hasValidImage) {
      for (final rest in _registeredRestaurants) {
        final rName = (rest['username'] ?? rest['name'] ?? rest['restaurantName'] ?? '').toString().trim().toLowerCase();
        final targetName = name.trim().toLowerCase();
        if (rName.isNotEmpty && (rName == targetName || rName.contains(targetName) || targetName.contains(rName))) {
          final p = (rest['userPhoto'] ?? rest['logo'] ?? '').toString().trim();
          if (p.isNotEmpty && p.startsWith('http') && !p.contains('photo-1568901346375')) {
            resolvedPhoto = p;
            hasValidImage = true;
            break;
          }
        }
      }
    }

    // 2. Search in home feed data
    if (!hasValidImage) {
      for (final post in _homeFeedData) {
        final u = (post['username'] ?? '').toString().trim().toLowerCase();
        final p = (post['userPhoto'] ?? '').toString().trim();
        if (u.isNotEmpty && (u == name.trim().toLowerCase() || u.contains(name.trim().toLowerCase()) || name.trim().toLowerCase().contains(u)) &&
            p.isNotEmpty &&
            p.startsWith('http') &&
            !p.contains('photo-1568901346375')) {
          resolvedPhoto = p;
          hasValidImage = true;
          break;
        }
      }
    }

    // 3. Search in reels data
    if (!hasValidImage) {
      for (final reel in _reelsData) {
        final u = (reel['username'] ?? '').toString().trim().toLowerCase();
        final p = (reel['userPhoto'] ?? reel['profilePhoto'] ?? '').toString().trim();
        if (u.isNotEmpty && (u == name.trim().toLowerCase() || u.contains(name.trim().toLowerCase()) || name.trim().toLowerCase().contains(u)) &&
            p.isNotEmpty &&
            p.startsWith('http') &&
            !p.contains('photo-1568901346375')) {
          resolvedPhoto = p;
          hasValidImage = true;
          break;
        }
      }
    }

    return GestureDetector(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => BrandProfileScreen(
              brandName: name,
              brandLogo: resolvedPhoto,
              bio: bio,
              category: category,
              phone: phone,
              website: website,
              email: email,
              targetUserId: targetUserId,
            ),
          ),
        );
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8.0),
        child: Column(
          children: [
            Container(
              width: 70,
              height: 70,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFFF5F5F5),
                border: Border.all(color: const Color(0xFFE2E8F0), width: 1.5),
              ),
              clipBehavior: Clip.antiAlias,
              child: hasValidImage
                  ? CachedNetworkImage(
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
                    )
                  : Image.asset(
                      'assets/icons/avatar_placeholder.png',
                      fit: BoxFit.cover,
                    ),
            ),
            const SizedBox(height: 6),
            SizedBox(
              width: 75,
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.black87,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  bool _isDealExpired(Map<String, dynamic> dealData) {
    return isDealExpiredNow(dealData);
  }

  Widget _buildDynamicFeedPost(Map<String, dynamic> post) {
    // Automatically strip ONLY deal details, discount, and offer price if expired;
    // keep post/reel published and preserve original content, likes, comments, shares, and views.
    stripExpiredDealFields(post);

    final username = post['username'] ?? post['userName'] ?? post['name'] ?? 'balt.user';
    final userPhoto = post['userPhoto'] ?? post['user_photo'] ?? post['profilePic'] ?? '';
    final location = (post['location'] ?? post['city'] ?? '1.2 miles away').toString();
    String captionText = cleanCaptionWithoutDealData(post['caption']?.toString() ?? '');

    Map<String, dynamic> dealData = {
      'id': post['id'] ?? post['serverId'],
      'serverId': post['serverId'] ?? post['id'],
      'sourceItem': post,
      'type': post['type'],
      'dealTitle': post['dealTitle'],
      'dealDescription': post['dealDescription'],
      'dealPrice': post['offerPrice'] ?? post['dealPrice'],
      'offerPrice': post['offerPrice'] ?? post['dealPrice'],
      'originalPrice': post['originalPrice'],
      'discount': post['discount'] ?? post['dealDiscount'],
      'dealExpiry': post['dealExpiryDateTime'] ?? post['dealExpiry'] ?? post['expiryDate'],
      'dealExpiryDateTime': post['dealExpiryDateTime'] ?? post['dealExpiry'],
      'dealSwipeLimit': post['dealSwipeLimit'] ?? post['maxSwipes'],
      'maxSwipes': post['maxSwipes'] ?? post['dealSwipeLimit'],
      'caption': post['caption'],
      'buyProduct': post['buyProduct'],
      'getProduct': post['getProduct'],
      'username': username,
      'userPhoto': userPhoto,
      'location': location,
    };

    final bool isDealExpired = _isDealExpired(dealData) || isDealExpiredNow(post);
    if (isDealExpired) {
      dealData['dealTitle'] = null;
      dealData['dealDescription'] = null;
      dealData['dealPrice'] = null;
      dealData['offerPrice'] = null;
      dealData['originalPrice'] = null;
      dealData['discount'] = null;
    }
    final bool isFinal = checkIsFinalComposited(post);
    final String localVid = post['localVideoPath']?.toString() ?? '';
    final String rawVidUrl = post['videoUrl']?.toString() ?? post['dealVideo']?.toString() ?? post['mediaUrl']?.toString() ?? post['video_url']?.toString() ?? '';
    final String resolvedVid = resolveSourceVideo(post);
    final String videoUrl = (isFinal && rawVidUrl.isNotEmpty && rawVidUrl.startsWith('http'))
        ? rawVidUrl
        : ((localVid.isNotEmpty && !localVid.startsWith('http') && File(localVid).existsSync() && File(localVid).lengthSync() > 1000)
            ? localVid
            : (resolvedVid.isNotEmpty ? resolvedVid : rawVidUrl));
    final imageUrl = post['imageUrl']?.toString() ?? post['thumbnailUrl']?.toString() ?? post['thumbnail']?.toString() ?? post['coverUrl']?.toString() ?? post['localImagePath']?.toString() ?? '';
    final displayUserPhoto = userPhoto.isNotEmpty ? userPhoto : 'https://res.cloudinary.com/ddpoints/f_auto,q_auto,w_100/empty_user.png';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
          child: Row(
            children: [
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    final postUserId = post['userId'] is int ? post['userId'] as int : int.tryParse(post['userId']?.toString() ?? post['user_id']?.toString() ?? '');
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => BrandProfileScreen(
                          brandName: username,
                          brandLogo: displayUserPhoto,
                          bio: 'Fresh deals & unique offers from $username.',
                          category: 'American- Fried Chicken',
                          phone: '',
                          website: 'www.${username.toLowerCase().replaceAll(' ', '')}.com',
                          email: '',
                          targetUserId: postUserId,
                        ),
                      ),
                    );
                  },
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.grey[200],
                          image: (userPhoto.isNotEmpty &&
                                  userPhoto.startsWith('http') &&
                                  !userPhoto.contains('photo-1568901346375'))
                              ? DecorationImage(
                                  image: CachedNetworkImageProvider(userPhoto),
                                  fit: BoxFit.cover,
                                )
                              : const DecorationImage(
                                  image: AssetImage('assets/icons/placeholder.png'),
                                  fit: BoxFit.cover,
                                ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              username,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.black,
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                            const SizedBox(height: 2),
                            RotatingLocationTimeSubtitle(
                              location: location,
                              createdAt: post['createdAt'] ?? post['created_at'] ?? post['id'],
                              isDarkTheme: false,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FeedPostFollowButton(targetUsername: username, userPhoto: userPhoto),
              _buildFeedPostMoreButton(post),
            ],
          ),
        ),
        AspectRatio(
          aspectRatio: 9 / 16,
          child: Container(
            color: Colors.black,
            child: Stack(
              children: [
                Positioned.fill(
                  child: ClipRRect(
                    child: FeedVideoPlayerCard(
                      key: ValueKey('feed_player_${post['id']}_${checkIsFinalComposited(post, videoUrl: videoUrl) ? 'final' : 'pending'}_${videoUrl}_${post['localImagePath'] ?? ''}_${post['imageUrl'] ?? ''}'),
                      post: post,
                      videoUrl: videoUrl,
                      imageUrl: imageUrl,
                      isTabActive: _activeNavIndex == 0,
                      onTapNavigateToReels: () {
                        _navigateToReelInTab(post);
                      },
                    ),
                  ),
                ),
                if (post['musicName'] != null && post['musicName'].toString().isNotEmpty)
                  Positioned(
                    left: 12,
                    bottom: 12,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.music_note, color: Colors.white, size: 14),
                          const SizedBox(width: 4),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 180),
                            child: Text(
                              post['musicName'].toString(),
                              style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (!isDealExpired &&
            dealData['dealTitle'] != null &&
            dealData['dealTitle'].toString().trim().isNotEmpty)
          GestureDetector(
            onTap: () {
              showDealClaimBottomSheet(context, dealData);
            },
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xFFF05123), Color(0xFFFF6B00)],
                ),
              ),
              child: Row(
                children: [
                  const Icon(Icons.local_offer_rounded, color: Colors.white, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      (dealData['dealTitle'] ?? 'Claim Offer').toString(),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14.5,
                        fontWeight: FontWeight.bold,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if ((dealData['discount'] ?? '').toString().trim().isNotEmpty) ...[
                    Container(
                      margin: const EdgeInsets.only(left: 6),
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.22),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        dealData['discount'].toString(),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                  if ((dealData['offerPrice'] ?? dealData['dealPrice'] ?? '').toString().trim().isNotEmpty) ...[
                    const SizedBox(width: 8),
                    Text(
                      (dealData['offerPrice'] ?? dealData['dealPrice']).toString(),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Text(
                      'Claim Offer',
                      style: TextStyle(
                        color: Color(0xFFF05123),
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        Builder(
          builder: (context) {
            SwipeTrackerService.loadItemSwipeCount(post);
            return const SizedBox.shrink();
          },
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
          child: Row(
            children: [
              Builder(
                builder: (context) {
                  final bool likesDisabled = post['likes_disabled'] == true || post['likes_disabled'] == 1 || post['likes_disabled'] == 'true';
                  if (likesDisabled) return const SizedBox.shrink();
                  return Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      FeedPostLikeButton(post: post),
                      const SizedBox(width: 16),
                    ],
                  );
                },
              ),
              Builder(
                builder: (context) {
                  final bool commentsDisabled = post['comments_disabled'] == true || post['comments_disabled'] == 1 || post['comments_disabled'] == 'true';
                  if (commentsDisabled) return const SizedBox.shrink();
                  return Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      GestureDetector(
                        onTap: () async {
                          await showCommentsBottomSheet(context, post);
                          if (mounted) setState(() {});
                        },
                        child: Row(
                          children: [
                            SvgPicture.asset('assets/icons/chat.svg', width: 24, height: 24, colorFilter: const ColorFilter.mode(Colors.black, BlendMode.srcIn)),
                            const SizedBox(width: 6),
                            Text(
                              post['comments']?.toString() ?? '0',
                              style: const TextStyle(color: Colors.black, fontSize: 16, fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 16),
                    ],
                  );
                },
              ),
              SvgPicture.asset('assets/icons/seen.svg', width: 24, height: 24, colorFilter: const ColorFilter.mode(Colors.black, BlendMode.srcIn)),
              const SizedBox(width: 6),
              Text(
                post['views']?.toString() ?? '1',
                style: const TextStyle(color: Colors.black, fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(width: 16),
              ValueListenableBuilder<int>(
                valueListenable: SwipeTrackerService.swipeUpdateNotifier,
                builder: (context, _, __) {
                  final int swipesCount = SwipeTrackerService.getItemSwipeCountSync(post);
                  return GestureDetector(
                    onTap: () => SwipeTrackerService.showSwipeAnalyticsBottomSheet(context, post),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.swipe_rounded, size: 22, color: Colors.black87),
                        const SizedBox(width: 5),
                        Text(
                          swipesCount.toString(),
                          style: const TextStyle(color: Colors.black, fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  );
                },
              ),
              Builder(
                builder: (context) {
                  final bool sharesDisabled = post['shares_disabled'] == true || post['shares_disabled'] == 1 || post['shares_disabled'] == 'true';
                  if (sharesDisabled) return const SizedBox.shrink();
                  return Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox(width: 16),
                      GestureDetector(
                        onTap: () => showShareBottomSheet(context, post),
                        child: Row(
                          children: [
                            SvgPicture.asset('assets/icons/send.svg', width: 24, height: 24, colorFilter: const ColorFilter.mode(Colors.black, BlendMode.srcIn)),
                            const SizedBox(width: 6),
                            Text(
                              post['shares']?.toString() ?? '0',
                              style: const TextStyle(color: Colors.black, fontSize: 16, fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
              const Spacer(),
              FeedPostSaveButton(post: post),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0),
          child: RichText(
            text: TextSpan(
              style: const TextStyle(color: Colors.black87, fontSize: 14, height: 1.3),
              children: [
                TextSpan(
                  text: '$username ',
                  style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.black),
                ),
                TextSpan(text: captionText),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
      ],
    );
  }

  Widget _buildReelsTab() {
    final effectiveReels = _isShopUser()
        ? _reelsData.where((reel) => _matchesCurrentShop(reel)).toList()
        : _reelsData;

    return ReelsTab(
      reels: effectiveReels,
      isLoading: _isLoadingApi,
      userRole: _userRole,
      pageController: _feedPageController,
      focusedIndex: _focusedReelIndex,
      isTabActive: _activeNavIndex == 1,
      isAddPageOpen: _isAddPageOpen,
      onRefresh: () => _fetchFeedFromApi(loadMore: false),
      onPageChanged: (index) {
        setState(() {
          _focusedReelIndex = index;
        });
        if (index >= effectiveReels.length - 2) {
          _fetchFeedFromApi(loadMore: true);
        }
        final nextIndex = index + 1;
        if (nextIndex < effectiveReels.length) {
          final nextReel = effectiveReels[nextIndex];
          final nextVideoUrl = nextReel['videoUrl']?.toString() ?? '';
          if (nextVideoUrl.isNotEmpty && nextVideoUrl.startsWith('http')) {
            ReelsCacheManager.instance.getSingleFile(nextVideoUrl).then((_) {}).catchError((_) {});
          }
        }
      },
      onDelete: (reelItem) {
        final idStr = reelItem['id']?.toString().trim() ?? '';
        removePostFromFeed(idStr, reelItem);
        if (idStr.isNotEmpty) {
          HomeScreen.globalDeletedPostNotifier.value = idStr;
        }
        if (_focusedReelIndex >= effectiveReels.length) {
          _focusedReelIndex = (effectiveReels.length - 1).clamp(0, 999999);
        }
      },
      onBackPress: _handleBackPress,
    );
  }

  void _showLogoutConfirmationDialog() {
    bool showLoginDetails = false;
    String dialogShopName = _profileName.trim();
    String dialogEmail = _profileEmail.trim();
    String dialogPassword = _profilePassword.trim();
    bool fetchTriggered = false;

    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (BuildContext dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            if (!fetchTriggered) {
              fetchTriggered = true;
              SharedPreferences.getInstance().then((prefs) async {
                final pName = (prefs.getString('userName') ?? prefs.getString('username') ?? dialogShopName).trim();
                final pEmail = (prefs.getString('userEmail') ?? dialogEmail).trim();
                final pPass = (prefs.getString('userPassword') ?? dialogPassword).trim();
                if (dialogContext.mounted) {
                  setDialogState(() {
                    if (pName.isNotEmpty) dialogShopName = pName;
                    if (pEmail.isNotEmpty) dialogEmail = pEmail;
                    if (pPass.isNotEmpty) dialogPassword = pPass;
                  });
                }
                if ((dialogPassword.isEmpty || dialogEmail.isEmpty) && dialogShopName.isNotEmpty) {
                  try {
                    final res = await http.get(
                      Uri.parse('${ApiConfig.baseUrl}/auth/user-by-name/${Uri.encodeComponent(dialogShopName)}'),
                    );
                    if (res.statusCode == 200) {
                      final uData = jsonDecode(res.body);
                      final fEmail = (uData['email'] ?? '').toString().trim();
                      final fPass = (uData['password'] ?? '').toString().trim();
                      if (fEmail.isNotEmpty) {
                        _profileEmail = fEmail;
                        await prefs.setString('userEmail', fEmail);
                      }
                      if (fPass.isNotEmpty) {
                        _profilePassword = fPass;
                        await prefs.setString('userPassword', fPass);
                      }
                      if (dialogContext.mounted) {
                        setDialogState(() {
                          if (fEmail.isNotEmpty) dialogEmail = fEmail;
                          if (fPass.isNotEmpty) dialogPassword = fPass;
                        });
                      }
                    }
                  } catch (_) {}
                }
              });
            }

            return Dialog(
              backgroundColor: Colors.transparent,
              insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
              child: Container(
                padding: const EdgeInsets.fromLTRB(22, 24, 22, 22),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: const Color(0xFFE2E8F0), width: 1.2),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF0F172A).withOpacity(0.14),
                      blurRadius: 32,
                      offset: const Offset(0, 12),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 60,
                      height: 60,
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF2F2),
                        shape: BoxShape.circle,
                        border: Border.all(color: const Color(0xFFFECACA), width: 1.2),
                      ),
                      child: const Center(
                        child: Icon(
                          Icons.logout_rounded,
                          color: Color(0xFFEF4444),
                          size: 28,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Log Out',
                      style: TextStyle(
                        color: Color(0xFF0F172A),
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Are you sure you want to log out of your account?',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Color(0xFF64748B),
                        fontSize: 13.5,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 18),
                    // Smart Shop Login Details Card with Hide / Show Toggle
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFFE2E8F0), width: 1),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(6),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFFFF7ED),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(color: const Color(0xFFFED7AA)),
                                    ),
                                    child: const Icon(
                                      Icons.vpn_key_rounded,
                                      size: 14,
                                      color: Color(0xFFE95325),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  const Text(
                                    'Shop Login Details',
                                    style: TextStyle(
                                      color: Color(0xFF0F172A),
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                              GestureDetector(
                                onTap: () {
                                  setDialogState(() {
                                    showLoginDetails = !showLoginDetails;
                                  });
                                },
                                behavior: HitTestBehavior.opaque,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                  decoration: BoxDecoration(
                                    color: showLoginDetails
                                        ? const Color(0xFFFFF7ED)
                                        : Colors.white,
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(
                                      color: showLoginDetails
                                          ? const Color(0xFFFDBA74)
                                          : const Color(0xFFCBD5E1),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        showLoginDetails
                                            ? Icons.visibility_off_outlined
                                            : Icons.visibility_outlined,
                                        size: 14,
                                        color: showLoginDetails
                                            ? const Color(0xFFE95325)
                                            : const Color(0xFF475569),
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        showLoginDetails ? 'Hide' : 'Show',
                                        style: TextStyle(
                                          color: showLoginDetails
                                              ? const Color(0xFFE95325)
                                              : const Color(0xFF475569),
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Container(height: 1, color: const Color(0xFFE2E8F0)),
                          const SizedBox(height: 10),
                          if (dialogShopName.isNotEmpty) ...[
                            Row(
                              children: [
                                const Icon(Icons.storefront_rounded, size: 15, color: Color(0xFF64748B)),
                                const SizedBox(width: 8),
                                const SizedBox(
                                  width: 64,
                                  child: Text(
                                    'Shop',
                                    style: TextStyle(
                                      color: Color(0xFF64748B),
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: Text(
                                    dialogShopName,
                                    style: const TextStyle(
                                      color: Color(0xFF0F172A),
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                          ],
                          Row(
                            children: [
                              const Icon(Icons.email_outlined, size: 15, color: Color(0xFF64748B)),
                              const SizedBox(width: 8),
                              const SizedBox(
                                width: 64,
                                child: Text(
                                  'Email',
                                  style: TextStyle(
                                    color: Color(0xFF64748B),
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Text(
                                  showLoginDetails
                                      ? (dialogEmail.isNotEmpty ? dialogEmail : 'Not set')
                                      : (dialogEmail.isNotEmpty
                                          ? (dialogEmail.contains('@')
                                              ? '${dialogEmail.substring(0, dialogEmail.indexOf('@') > 2 ? 2 : 1)}••••@${dialogEmail.split('@').last}'
                                              : '••••••••')
                                          : '••••••••'),
                                  style: const TextStyle(
                                    color: Color(0xFF0F172A),
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              const Icon(Icons.lock_outline_rounded, size: 15, color: Color(0xFF64748B)),
                              const SizedBox(width: 8),
                              const SizedBox(
                                width: 64,
                                child: Text(
                                  'Password',
                                  style: TextStyle(
                                    color: Color(0xFF64748B),
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Text(
                                  showLoginDetails
                                      ? (dialogPassword.isNotEmpty ? dialogPassword : '••••••••')
                                      : '••••••••',
                                  style: TextStyle(
                                    color: const Color(0xFF0F172A),
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: showLoginDetails ? 0.3 : 2.0,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        Expanded(
                          child: GestureDetector(
                            onTap: () => Navigator.pop(dialogContext),
                            child: Container(
                              height: 46,
                              decoration: BoxDecoration(
                                color: const Color(0xFFF1F5F9),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: const Color(0xFFE2E8F0)),
                              ),
                              alignment: Alignment.center,
                              child: const Text(
                                'Cancel',
                                style: TextStyle(
                                  color: Color(0xFF334155),
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: GestureDetector(
                            onTap: () async {
                              Navigator.pop(dialogContext);
                              try {
                                final prefs = await SharedPreferences.getInstance();
                                await prefs.clear();
                                await ReelsCacheManager.instance.emptyCache();
                                await FirebaseAuth.instance.signOut();
                                HomeScreen.newPostNotifier.value = null;
                                HomeScreen.globalDeletedPostNotifier.value = null;
                              } catch (_) {}
                              if (!mounted) return;
                              setState(() {
                                _reelsData.clear();
                                _homeFeedData.clear();
                                _profileReels.clear();
                                _profilePosts.clear();
                                _followingRestaurants.clear();
                              });
                              Navigator.pushAndRemoveUntil(
                                context,
                                MaterialPageRoute(builder: (_) => const LoginScreen(initialIsSignUp: false)),
                                (route) => false,
                              );
                            },
                            child: Container(
                              height: 46,
                              decoration: BoxDecoration(
                                color: const Color(0xFFEF4444),
                                borderRadius: BorderRadius.circular(14),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(0xFFEF4444).withOpacity(0.28),
                                    blurRadius: 10,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                              ),
                              alignment: Alignment.center,
                              child: const Text(
                                'Log Out',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildRestaurantsTab() {
    return RestaurantsTab(
      registeredRestaurants: List<Map<String, dynamic>>.from(_registeredRestaurants.whereType<Map<String, dynamic>>()),
      homeFeedData: _homeFeedData,
      reelsData: _reelsData,
      currentCity: _currentCity,
      unreadNotificationCount: _unreadNotificationCount,
      unreadChatCount: _unreadChatCount,
      profilePhotoUrl: _profilePhotoUrl,
      onLocationTap: _showLocationSelectorBottomSheet,
      onNotificationTap: _showNotificationsModal,
      onChatIconTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => _buildChatListScreenWrapper()),
        );
      },
      onLogoutTap: _showLogoutConfirmationDialog,
      onRefresh: () => _fetchRestaurants(),
    );
  }

  Widget _buildProfileTab() {
    return FutureBuilder<SharedPreferences>(
      future: SharedPreferences.getInstance(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator(color: Colors.white));
        }
        
        final prefs = snapshot.data!;
        final String email = _profileEmail.isNotEmpty ? _profileEmail : (prefs.getString('userEmail') ?? 'user@example.com');
        final String name = _profileName.isNotEmpty ? _profileName : (prefs.getString('userName') ?? 'Lemma Rose');
        final String role = _profileRole.isNotEmpty ? _profileRole : (prefs.getString('userRole') ?? 'user');

        final rawDeleted = prefs.getStringList('deleted_reel_ids') ?? [];
        final deletedIds = rawDeleted.where((k) => !k.startsWith('http') && !k.startsWith('/') && !k.startsWith('file:') && !k.contains('\\') && !k.contains('/') && !isGenericMediaUrl(k)).toSet();

        bool isDeletedItem(Map<String, dynamic> item) {
          final id = item['id']?.toString().trim();
          if (id != null && id.isNotEmpty && deletedIds.contains(id)) return true;
          final serverId = item['serverId']?.toString().trim();
          if (serverId != null && serverId.isNotEmpty && deletedIds.contains(serverId)) return true;
          final feedItemId = item['feedItemId']?.toString().trim();
          if (feedItemId != null && feedItemId.isNotEmpty && deletedIds.contains(feedItemId)) return true;
          return false;
        }

        final visibleProfileReels = _profileReels.where((r) => !isDeletedItem(r)).toList();
        final visibleProfilePosts = _profilePosts.where((p) => !isDeletedItem(p)).toList();

        if (role == 'shopowner') {
          String coverToUse = _shopCoverUrl;
          if (coverToUse.isEmpty) {
            coverToUse = prefs.getString('shopCoverImage') ??
                         prefs.getString('profile_cover_$name') ??
                         prefs.getString('profile_cover_$_profileName') ??
                         (_restaurantCovers[name.toLowerCase().trim()] ?? '');
          }
          if (coverToUse.isNotEmpty && !coverToUse.startsWith('http')) {
            coverToUse = 'https://firebasestorage.googleapis.com/v0/b/${ApiConfig.storageBucket}/o/profile_covers%2F$coverToUse';
          }

          return BrandProfileScreen(
            brandName: name,
            brandLogo: _profilePhotoUrl,
            bio: _shopownerBio,
            category: _shopownerCategory,
            phone: _shopownerPhone,
            website: _shopownerWebsite,
            email: email,
            coverImage: coverToUse,
            targetUserId: _myUserId,
            location: _shopownerLocation.isNotEmpty ? _shopownerLocation : (prefs.getString('userLocation') ?? prefs.getString('shopLocation') ?? prefs.getString('location') ?? ''),
            address: _shopownerAddress.isNotEmpty ? _shopownerAddress : (prefs.getString('userAddress') ?? prefs.getString('shopAddress') ?? prefs.getString('address') ?? ''),
            openingHours: _shopownerOpeningHours.isNotEmpty ? _shopownerOpeningHours : (prefs.getString('userOpeningHours') ?? prefs.getString('shopOpeningHours') ?? prefs.getString('openingHours') ?? ''),
            showBackButton: false,
            isOwner: true,
            onLogout: _showLogoutConfirmationDialog,
            onEditProfile: () => _showEditProfileDialog(
              name,
              _shopownerBio,
              _shopownerPhone,
              _shopownerCategory,
              _shopownerWebsite,
              email,
            ),
            onCreateMedia: () async {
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
          );
        } else {
          // --- Regular User/Customer Profile (Light Theme matching mockup) ---
          final String phone = prefs.getString('userPhone') ?? prefs.getString('phoneNumber') ?? '';
          final String displayPhone = phone.isNotEmpty ? phone : (email.contains('@') ? '044 23 445 5775' : email);
          final String currentBio = prefs.getString('userBio') ?? prefs.getString('bio') ?? '';
          final String photoToUse = _profilePhotoUrl.isNotEmpty
              ? _profilePhotoUrl
              : (prefs.getString('userPhoto') ?? prefs.getString('profilePhoto') ?? '');

          return SafeArea(
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                child: Column(
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: IconButton(
                        icon: const Icon(Icons.arrow_back, color: Colors.black, size: 26),
                        onPressed: () => _handleBackPress(),
                      ),
                    ),
                    const SizedBox(height: 6),
                    // Centered Large Circle Avatar
                    Center(
                      child: Container(
                        width: 110,
                        height: 110,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: Color(0xFFE2E8F0),
                        ),
                        child: ClipOval(
                          child: (photoToUse.isNotEmpty &&
                                  photoToUse.startsWith('http') &&
                                  !photoToUse.contains('photo-1494790108377') &&
                                  !photoToUse.contains('photo-1568901346375'))
                              ? CachedNetworkImage(
                                  imageUrl: photoToUse,
                                  width: 110,
                                  height: 110,
                                  fit: BoxFit.cover,
                                  placeholder: (context, url) => const Center(
                                    child: SizedBox(
                                      width: 24,
                                      height: 24,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.5,
                                        color: Color(0xFFE9610B),
                                      ),
                                    ),
                                  ),
                                  errorWidget: (context, url, error) => const Center(
                                    child: Icon(Icons.person, size: 70, color: Color(0xFFCBD5E1)),
                                  ),
                                )
                              : (photoToUse.isNotEmpty && File(photoToUse).existsSync())
                                  ? Image.file(
                                      File(photoToUse),
                                      width: 110,
                                      height: 110,
                                      fit: BoxFit.cover,
                                    )
                                  : const Center(
                                      child: Icon(Icons.person, size: 70, color: Color(0xFFCBD5E1)),
                                    ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    // Username
                    Center(
                      child: Text(
                        name,
                        style: const TextStyle(
                          color: Color(0xFF0F172A),
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    // Phone / Subtitle
                    Center(
                      child: Text(
                        displayPhone,
                        style: const TextStyle(
                          color: Color(0xFF94A3B8),
                          fontSize: 14,
                          letterSpacing: 0.3,
                        ),
                      ),
                    ),
                    if (currentBio.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Center(
                        child: Text(
                          currentBio,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Color(0xFF64748B),
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),

                    // Two Buttons Row: [Edit profile] [Share profile]
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8.0),
                      child: Row(
                        children: [
                          Expanded(
                            child: GestureDetector(
                              onTap: () => _showCustomerEditProfile(
                                name,
                                phone,
                                email,
                              ),
                              child: Container(
                                height: 38,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFEFEFEF),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                alignment: Alignment.center,
                                child: const Text(
                                  'Edit profile',
                                  style: TextStyle(
                                    color: Colors.black87,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 14,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: GestureDetector(
                              onTap: _shareUserProfile,
                              child: Container(
                                height: 38,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFEFEFEF),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                alignment: Alignment.center,
                                child: const Text(
                                  'Share profile',
                                  style: TextStyle(
                                    color: Colors.black87,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 14,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Quick Actions Row: Profile | Search | Notification | Options
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8.0),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          _buildQuickActionItem(
                            icon: Icons.person_outline_rounded,
                            label: 'Profile',
                            onTap: () => _showCustomerEditProfile(
                              name,
                              phone,
                              email,
                            ),
                          ),
                          Container(height: 28, width: 1, color: const Color(0xFFF1F5F9)),
                          _buildQuickActionItem(
                            icon: Icons.search_rounded,
                            label: 'Search',
                            onTap: () {
                              setState(() {
                                _activeNavIndex = 2;
                              });
                            },
                          ),
                          Container(height: 28, width: 1, color: const Color(0xFFF1F5F9)),
                          _buildQuickActionItem(
                            icon: Icons.notifications_none_rounded,
                            label: 'Notification',
                            onTap: _showNotificationsModal,
                          ),
                          Container(height: 28, width: 1, color: const Color(0xFFF1F5F9)),
                          _buildQuickActionItem(
                            icon: Icons.more_horiz_rounded,
                            label: 'Options',
                            onTap: _showProfileOptionsBottomSheet,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Divider(color: Color(0xFFF1F5F9), height: 1, thickness: 1),

                    // Vertical Menu List Items
                    _buildCustomerMenuItem(
                      Icons.bookmark_border_rounded,
                      'Saved',
                      () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => const SavedReelsScreen()),
                        );
                      },
                    ),
                    _buildCustomerMenuItem(
                      Icons.notifications_none_rounded,
                      'Notification settings',
                      _showNotificationSettingsBottomSheet,
                    ),
                    _buildCustomerMenuItem(
                      Icons.shield_outlined,
                      'Account privacy',
                      _showAccountPrivacyBottomSheet,
                    ),
                    _buildCustomerMenuItem(
                      Icons.people_outline_rounded,
                      'Following',
                      _showCustomerFollowingBottomSheet,
                    ),
                    _buildCustomerMenuItem(
                      Icons.favorite_border_rounded,
                      'Favourites',
                      () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => FavouritesScreen(
                              homeFeedData: _homeFeedData,
                              reelsData: _reelsData,
                            ),
                          ),
                        );
                      },
                    ),
                    _buildCustomerMenuItem(
                      Icons.logout_rounded,
                      'Logout',
                      _showLogoutConfirmationDialog,
                    ),
                  ],
                ),
              ),
            ),
          );
        }
      },
    );
  }

  Widget _buildQuickActionItem({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: const Color(0xFF162D4A), size: 26),
              const SizedBox(height: 6),
              Text(
                label,
                style: const TextStyle(
                  color: Color(0xFF64748B),
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCustomerMenuItem(IconData icon, String title, VoidCallback onTap) {
    return Column(
      children: [
        InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16.0, horizontal: 8.0),
            child: Row(
              children: [
                Icon(icon, color: const Color(0xFF162D4A), size: 24),
                const SizedBox(width: 18),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      color: Color(0xFF0F172A),
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const Icon(
                  Icons.chevron_right_rounded,
                  color: Color(0xFFCBD5E1),
                  size: 22,
                ),
              ],
            ),
          ),
        ),
        const Divider(color: Color(0xFFF1F5F9), height: 1, thickness: 1),
      ],
    );
  }

  void _showNicknameDialog(String currentName) {
    final controller = TextEditingController(text: currentName);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Edit Nickname', style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
        content: TextField(
          controller: controller,
          autofocus: true,
          style: const TextStyle(color: Colors.black87),
          decoration: const InputDecoration(
            hintText: 'Enter your nickname',
            hintStyle: TextStyle(color: Colors.grey),
            focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: Color(0xFFE9610B), width: 2)),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFE9610B),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () async {
              final newName = controller.text.trim();
              if (newName.isNotEmpty) {
                final prefs = await SharedPreferences.getInstance();
                await prefs.setString('userName', newName);
                if (mounted) {
                  setState(() {
                    _profileName = newName;
                  });
                }
              }
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Save', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  void _shareUserProfile() async {
    final prefs = await SharedPreferences.getInstance();
    final name = prefs.getString('userName') ?? prefs.getString('username') ?? _profileName;
    final shareText = 'Check out @$name on Insta Marketing!\nhttps://baltreels.app/profile/$name';
    try {
      await Share.share(shareText);
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: shareText));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Profile link copied to clipboard!'),
            backgroundColor: Color(0xFF1E232C),
            duration: Duration(seconds: 2),
          ),
        );
      }
    }
  }

  void _showCustomerFollowingBottomSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (BuildContext ctx) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return Container(
              height: MediaQuery.of(context).size.height * 0.75,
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
                      color: const Color(0xFFCBD5E1),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Following',
                          style: TextStyle(
                            color: Color(0xFF0F172A),
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            '${_followingRestaurants.length}',
                            style: const TextStyle(
                              color: Color(0xFF64748B),
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Divider(color: Color(0xFFF1F5F9), height: 1),
                  Expanded(
                    child: _followingRestaurants.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(32.0),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Container(
                                    width: 72,
                                    height: 72,
                                    decoration: const BoxDecoration(
                                      color: Color(0xFFF8FAFC),
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      Icons.person_add_outlined,
                                      size: 36,
                                      color: Color(0xFF94A3B8),
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  const Text(
                                    'Not following anyone yet',
                                    style: TextStyle(
                                      color: Color(0xFF0F172A),
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  const Text(
                                    'Follow restaurants and creators to see their deals and reels.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: Color(0xFF64748B),
                                      fontSize: 13,
                                    ),
                                  ),
                                  const SizedBox(height: 20),
                                  ElevatedButton(
                                    onPressed: () {
                                      Navigator.pop(ctx);
                                      setState(() {
                                        _activeNavIndex = 3;
                                      });
                                    },
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFFE9610B),
                                      foregroundColor: Colors.white,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                                    ),
                                    child: const Text('Explore Restaurants'),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : ListView.separated(
                            physics: const BouncingScrollPhysics(),
                            itemCount: _followingRestaurants.length,
                            separatorBuilder: (_, __) => const Divider(
                              color: Color(0xFFF1F5F9),
                              height: 1,
                              indent: 72,
                            ),
                            itemBuilder: (context, index) {
                              final item = _followingRestaurants[index];
                              final username = (item['username'] ?? item['name'] ?? item['restaurantName'] ?? 'Restaurant').toString();
                              final category = (item['category'] ?? item['type'] ?? item['bio'] ?? 'Restaurant').toString();
                              String photo = (item['userPhoto'] ?? item['logo'] ?? '').toString().trim();
                              if (photo.isEmpty || !photo.startsWith('http') || photo.contains('photo-1568901346375')) {
                                for (final r in _registeredRestaurants) {
                                  final rName = (r['username'] ?? r['name'] ?? r['restaurantName'] ?? '').toString().trim().toLowerCase();
                                  if (rName.isNotEmpty && (rName == username.trim().toLowerCase() || rName.contains(username.trim().toLowerCase()) || username.trim().toLowerCase().contains(rName))) {
                                    final p = (r['userPhoto'] ?? r['logo'] ?? '').toString().trim();
                                    if (p.isNotEmpty && p.startsWith('http') && !p.contains('photo-1568901346375')) {
                                      photo = p;
                                      break;
                                    }
                                  }
                                }
                              }
                              final bool hasValidPhoto = photo.isNotEmpty &&
                                  photo.startsWith('http') &&
                                  !photo.contains('photo-1568901346375');

                              return ListTile(
                                leading: CircleAvatar(
                                  radius: 22,
                                  backgroundColor: const Color(0xFFE9610B).withOpacity(0.1),
                                  backgroundImage: hasValidPhoto
                                      ? NetworkImage(photo) as ImageProvider
                                      : const AssetImage('assets/icons/avatar_placeholder.png'),
                                ),
                                title: Text(
                                  username,
                                  style: const TextStyle(
                                    color: Color(0xFF0F172A),
                                    fontWeight: FontWeight.bold,
                                    fontSize: 15,
                                  ),
                                ),
                                subtitle: Text(
                                  category,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Color(0xFF64748B),
                                    fontSize: 12,
                                  ),
                                ),
                                trailing: OutlinedButton(
                                  onPressed: () async {
                                    final prefs = await SharedPreferences.getInstance();
                                    await prefs.setBool('following_$username', false);
                                    FeedPostFollowButton.globalFollowNotifier.value = {
                                      'username': username,
                                      'isFollowing': false,
                                      'userPhoto': photo,
                                    };
                                    setState(() {
                                      _followingRestaurants.removeAt(index);
                                    });
                                    setSheetState(() {});
                                    await prefs.setString(
                                      'cached_following_restaurants',
                                      jsonEncode(_followingRestaurants),
                                    );
                                  },
                                  style: OutlinedButton.styleFrom(
                                    side: const BorderSide(color: Color(0xFFE2E8F0)),
                                    backgroundColor: const Color(0xFFF8FAFC),
                                    foregroundColor: const Color(0xFF0F172A),
                                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                                    minimumSize: const Size(80, 32),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                  ),
                                  child: const Text(
                                    'Following',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                onTap: () {
                                  Navigator.pop(ctx);
                                  final targetId = item['id'] is int ? item['id'] as int : int.tryParse(item['id']?.toString() ?? '');
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => BrandProfileScreen(
                                        brandName: username,
                                        brandLogo: photo,
                                        bio: item['bio'] ?? '',
                                        category: category,
                                        phone: item['phoneNumber'] ?? '',
                                        website: item['website'] ?? '',
                                        email: item['email'] ?? '',
                                        targetUserId: targetId,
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
      },
    );
  }

  void _showAccountPrivacyBottomSheet() {
    bool isPrivate = false;
    bool activityStatus = true;
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 24.0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.grey[300],
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Account Privacy',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(height: 20),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    activeColor: const Color(0xFFE9610B),
                    title: const Text(
                      'Private account',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Color(0xFF0F172A)),
                    ),
                    subtitle: const Text(
                      'When your account is public, your profile and posts can be seen by anyone.',
                      style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                    ),
                    value: isPrivate,
                    onChanged: (val) {
                      setSheetState(() => isPrivate = val);
                    },
                  ),
                  const Divider(height: 24),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    activeColor: const Color(0xFFE9610B),
                    title: const Text(
                      'Activity status',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Color(0xFF0F172A)),
                    ),
                    subtitle: const Text(
                      'Allow accounts you follow and anyone you message to see when you were last active.',
                      style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                    ),
                    value: activityStatus,
                    onChanged: (val) {
                      setSheetState(() => activityStatus = val);
                    },
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _showNotificationSettingsBottomSheet() {
    bool pushEnabled = true;
    bool chatAlerts = true;
    bool promoAlerts = false;
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 24.0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.grey[300],
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Notification Settings',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(height: 20),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    activeColor: const Color(0xFFE9610B),
                    title: const Text('Push notifications', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Color(0xFF0F172A))),
                    subtitle: const Text('Receive notifications for deals and updates', style: TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                    value: pushEnabled,
                    onChanged: (v) => setSheetState(() => pushEnabled = v),
                  ),
                  const Divider(height: 20),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    activeColor: const Color(0xFFE9610B),
                    title: const Text('Chat messages', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Color(0xFF0F172A))),
                    subtitle: const Text('Get notified when a restaurant replies to you', style: TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                    value: chatAlerts,
                    onChanged: (v) => setSheetState(() => chatAlerts = v),
                  ),
                  const Divider(height: 20),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    activeColor: const Color(0xFFE9610B),
                    title: const Text('Promotional alerts', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Color(0xFF0F172A))),
                    subtitle: const Text('Offers, discounts, and trending reels in your city', style: TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                    value: promoAlerts,
                    onChanged: (v) => setSheetState(() => promoAlerts = v),
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _showProfileOptionsBottomSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 20.0, horizontal: 16.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(color: Colors.grey[300], borderRadius: BorderRadius.circular(2)),
              ),
            ),
            const SizedBox(height: 16),
            ListTile(
              leading: const Icon(Icons.help_outline, color: Color(0xFF162D4A)),
              title: const Text('Help & Support', style: TextStyle(fontWeight: FontWeight.w600, color: Color(0xFF0F172A))),
              onTap: () {
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Support email: support@dealdioltd.com')));
              },
            ),
            ListTile(
              leading: const Icon(Icons.info_outline, color: Color(0xFF162D4A)),
              title: const Text('About Balt App', style: TextStyle(fontWeight: FontWeight.w600, color: Color(0xFF0F172A))),
              subtitle: const Text('Version 1.0.0', style: TextStyle(fontSize: 12, color: Colors.grey)),
              onTap: () => Navigator.pop(ctx),
            ),
            ListTile(
              leading: const Icon(Icons.share_outlined, color: Color(0xFF162D4A)),
              title: const Text('Share Balt App', style: TextStyle(fontWeight: FontWeight.w600, color: Color(0xFF0F172A))),
              onTap: () {
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Sharing Balt App...')));
              },
            ),
          ],
        ),
      ),
    );
  }

  bool get _isAdminUser {
    final email = _profileEmail.trim().toLowerCase();
    final name = _profileName.trim().toLowerCase();
    final role = _userRole.trim().toLowerCase();
    return email == 'admin123@gmail.com' ||
        email == 'admin123' ||
        name == 'admin123' ||
        email.startsWith('admin123@') ||
        role == 'admin';
  }

  @override
  Widget build(BuildContext context) {
    final bool isWhiteTheme = !_isAdminUser && (_activeNavIndex == 0 || _activeNavIndex == 2 || _activeNavIndex == 3 || _activeNavIndex == 4);
    return PopScope(
      canPop: _activeNavIndex == 0 || _isAdminUser,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _handleBackPress();
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: isWhiteTheme
            ? SystemUiOverlayStyle.dark.copyWith(
                statusBarColor: Colors.transparent,
                statusBarIconBrightness: Brightness.dark,
                statusBarBrightness: Brightness.light,
              )
            : SystemUiOverlayStyle.light.copyWith(
                statusBarColor: Colors.transparent,
                statusBarIconBrightness: Brightness.light,
                statusBarBrightness: Brightness.dark,
              ),
        child: Scaffold(
          backgroundColor: isWhiteTheme ? Colors.white : Colors.black,
          body: _buildBody(),
          bottomNavigationBar: _buildBottomNavigationBar(),
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_isAdminUser) {
      return const NewMediaScreen(isStandaloneAdmin: true);
    }
    return IndexedStack(
      index: _activeNavIndex.clamp(0, 4),
      children: [
        _buildHomeFeedTab(),
        _buildReelsTab(),
        _buildSearchTab(),
        _userRole == 'shopowner' ? _buildChatListTab() : _buildRestaurantsTab(),
        _buildProfileTab(),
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
    final bool isWhiteTheme = !_isAdminUser &&
        (_activeNavIndex == 0 ||
            _activeNavIndex == 2 ||
            _activeNavIndex == 3 ||
            _activeNavIndex == 4);
    final Color activeColor = isWhiteTheme ? const Color(0xFFE9610B) : Colors.white;
    final Color inactiveColor = isWhiteTheme ? Colors.black54 : Colors.white.withOpacity(0.5);
    final Color barBg = isWhiteTheme ? Colors.white : Colors.black;

    return Container(
      color: barBg,
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: SafeArea(
        top: false,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _buildNavItem(0, Icons.home, Icons.home_outlined, activeColor, inactiveColor),
            _buildNavItem(
              1,
              Icons.play_circle_filled,
              Icons.play_circle_outline,
              activeColor,
              inactiveColor,
              customIconBuilder: (color) => ReelTabIcon(color: color, size: 26),
            ),
            _userRole == 'shopowner'
                ? _buildCreateButton()
                : _buildNavItem(2, Icons.search, Icons.search, activeColor, inactiveColor),
            _userRole == 'shopowner'
                ? _buildNavItem(3, Icons.chat_bubble, Icons.chat_bubble_outline, activeColor, inactiveColor, svgAsset: 'assets/icons/chat.svg')
                : _buildNavItem(3, Icons.storefront, Icons.storefront_outlined, activeColor, inactiveColor),
            _buildNavItem(4, Icons.person, Icons.person_outline, activeColor, inactiveColor),
          ],
        ),
      ),
    );
  }

  Widget _buildNavItem(int index, IconData selectedIcon, IconData outlineIcon, Color activeCol, Color inactiveCol, {String? svgAsset, Widget Function(Color color)? customIconBuilder}) {
    final bool isActive = _activeNavIndex == index;
    final Color color = isActive ? activeCol : inactiveCol;
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _switchTab(index),
        child: Container(
          height: 48,
          alignment: Alignment.center,
          child: customIconBuilder != null
              ? customIconBuilder(color)
              : svgAsset != null
                  ? SvgPicture.asset(
                      svgAsset,
                      width: 26,
                      height: 26,
                      colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
                    )
                  : Icon(
                      isActive ? selectedIcon : outlineIcon,
                      color: color,
                      size: 28,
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

