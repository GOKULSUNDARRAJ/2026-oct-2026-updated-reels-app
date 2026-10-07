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
class ReelsCacheManager {
  static const key = 'reelsCacheKey';
  static final CacheManager instance = CacheManager(
    Config(
      key,
      stalePeriod: const Duration(days: 3),
      maxNrOfCacheObjects: 50,
    ),
  );
}

bool isGenericMediaUrl(String? url) {
  if (url == null) return true;
  final s = url.trim().toLowerCase();
  if (s.isEmpty) return true;
  if (s.contains('oceans.mp4') ||
      s.contains('bigbuckbunny') ||
      s.contains('8e84d22af5a169fc') ||
      s.contains('empty_user') ||
      s.contains('photo-1546069901-ba9599a7e63c') ||
      s.contains('photo-1568901346375') ||
      s.contains('photo-1504674900247') ||
      s.contains('photo-1517248135467') ||
      s.contains('photo-1555396273') ||
      s.contains('photo-1526367790999') ||
      s.contains('placeholder') ||
      s.contains('sample')) {
    return true;
  }
  return false;
}

bool isSameFeedPost(Map<String, dynamic> a, Map<String, dynamic> b) {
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

Map<String, dynamic> cleanFeedItemForJson(Map<String, dynamic> item) {
  final Map<String, dynamic> clean = Map<String, dynamic>.from(item);
  clean.remove('thumbnailBytes');
  clean.remove('rawBytes');
  clean.remove('bytes');
  if (clean['videoClips'] is List) {
    clean['videoClips'] = (clean['videoClips'] as List).map((c) {
      if (c is Map) {
        final mc = Map<String, dynamic>.from(c);
        mc.remove('thumbnailBytes');
        mc.remove('rawBytes');
        mc.remove('bytes');
        return mc;
      }
      return c;
    }).toList();
  }
  return clean;
}

class ReelTabIcon extends StatelessWidget {
  final Color color;
  final double size;

  const ReelTabIcon({super.key, required this.color, this.size = 24});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _ReelIconPainter(color: color),
      ),
    );
  }
}

class _ReelIconPainter extends CustomPainter {
  final Color color;

  _ReelIconPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final strokeWidth = size.width * 0.085;
    final strokePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final double pad = strokeWidth / 2 + size.width * 0.02;
    final rect = RRect.fromRectAndRadius(
      Rect.fromLTRB(pad, pad, size.width - pad, size.height - pad),
      Radius.circular(size.width * 0.22),
    );

    // 1. Draw outer rounded box
    canvas.drawRRect(rect, strokePaint);

    // 2. Draw horizontal clapper bar
    final clapperY = size.height * 0.36;
    final Path clapperLine = Path()
      ..moveTo(pad + 0.5, clapperY)
      ..lineTo(size.width - pad - 0.5, clapperY);
    canvas.drawPath(clapperLine, strokePaint);

    // 3. Draw diagonal slashes in the top clapper
    final slash1 = Path()
      ..moveTo(size.width * 0.34, pad + 0.5)
      ..lineTo(size.width * 0.48, clapperY);
    canvas.drawPath(slash1, strokePaint);

    final slash2 = Path()
      ..moveTo(size.width * 0.62, pad + 0.5)
      ..lineTo(size.width * 0.76, clapperY);
    canvas.drawPath(slash2, strokePaint);

    // 4. Draw center play triangle
    final playPath = Path();
    final double left = size.width * 0.39;
    final double right = size.width * 0.66;
    final double top = size.height * 0.50;
    final double bottom = size.height * 0.78;
    final double midY = (top + bottom) / 2;

    playPath.moveTo(left, top);
    playPath.lineTo(right, midY);
    playPath.lineTo(left, bottom);
    playPath.close();

    final playPaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    final playBorderPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth * 0.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    canvas.drawPath(playPath, playPaint);
    canvas.drawPath(playPath, playBorderPaint);
  }

  @override
  bool shouldRepaint(covariant _ReelIconPainter oldDelegate) => oldDelegate.color != color;
}

class DraftTabIcon extends StatelessWidget {
  final Color color;
  final double size;

  const DraftTabIcon({super.key, required this.color, this.size = 24});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _DraftLoopPainter(color: color),
      ),
    );
  }
}

class _DraftLoopPainter extends CustomPainter {
  final Color color;

  _DraftLoopPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final strokeWidth = size.width * 0.095;
    final strokePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final double padX = size.width * 0.16;
    final double padY = size.height * 0.18;
    final double r = size.width * 0.20;

    // 1. Top arrow: starts at bottom-left, goes up, curves right, ends with arrowhead
    final topPath = Path()
      ..moveTo(padX, size.height * 0.60)
      ..lineTo(padX, padY + r)
      ..arcToPoint(
        Offset(padX + r, padY),
        radius: Radius.circular(r),
        clockwise: true,
      )
      ..lineTo(size.width - padX - size.width * 0.04, padY);

    canvas.drawPath(topPath, strokePaint);

    // Top Arrow Head (pointing right)
    final arrowLen = size.width * 0.24;
    final double topArrowTipX = size.width - padX;
    final double topArrowTipY = padY;
    final topHead = Path()
      ..moveTo(topArrowTipX - arrowLen * 0.8, topArrowTipY - arrowLen * 0.7)
      ..lineTo(topArrowTipX, topArrowTipY)
      ..lineTo(topArrowTipX - arrowLen * 0.8, topArrowTipY + arrowLen * 0.7);

    canvas.drawPath(topHead, strokePaint);

    // 2. Bottom arrow: starts at top-right, goes down, curves left, ends with arrowhead
    final bottomPath = Path()
      ..moveTo(size.width - padX, size.height * 0.40)
      ..lineTo(size.width - padX, size.height - padY - r)
      ..arcToPoint(
        Offset(size.width - padX - r, size.height - padY),
        radius: Radius.circular(r),
        clockwise: true,
      )
      ..lineTo(padX + size.width * 0.04, size.height - padY);

    canvas.drawPath(bottomPath, strokePaint);

    // Bottom Arrow Head (pointing left)
    final double btmArrowTipX = padX;
    final double btmArrowTipY = size.height - padY;
    final btmHead = Path()
      ..moveTo(btmArrowTipX + arrowLen * 0.8, btmArrowTipY - arrowLen * 0.7)
      ..lineTo(btmArrowTipX, btmArrowTipY)
      ..lineTo(btmArrowTipX + arrowLen * 0.8, btmArrowTipY + arrowLen * 0.7);

    canvas.drawPath(btmHead, strokePaint);
  }

  @override
  bool shouldRepaint(covariant _DraftLoopPainter oldDelegate) => oldDelegate.color != color;
}

class HomeScreen extends StatefulWidget {
  final int initialNavIndex;
  static final ValueNotifier<Map<String, dynamic>?> newPostNotifier = ValueNotifier(null);
  static final ValueNotifier<String?> globalDeletedPostNotifier = ValueNotifier(null);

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
      if (index == 3) _fetchRestaurants();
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
  String _userRole = 'user';
  List<dynamic> _registeredRestaurants = [];
  int _followersCount = 0;
  int _followingCount = 0;
  String _shopownerBio = 'Welcome to our restaurant profile!';
  String _shopownerPhone = '';
  String _shopownerCategory = 'American - Chicken Burger';
  String _shopownerWebsite = 'www.mcdonalds.com';
  String _profilePhotoUrl = '';
  String _shopCoverUrl = '';
  final Map<String, String> _restaurantCovers = {};
  final TextEditingController _restaurantSearchController = TextEditingController();
  String _restaurantSearchQuery = '';
  String _profileName = '';
  String _profileEmail = '';
  String _profileRole = 'user';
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
      } else if (effectiveEmail.isNotEmpty) {
        // Check /auth/restaurants directory to verify shopowner role and username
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
                effectiveRole = 'shopowner';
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
              _followingRestaurants.insert(0, {
                'username': targetUser,
                'name': targetUser,
                'restaurantName': targetUser,
                'userPhoto': event['userPhoto'] ?? 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150',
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
          final isPost = rawType == 'POST' || rawType == 'POSE' || rawType == 'PHOTO' || !hasValidVideo;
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

          for (final l in localSavedItems) {
            if (_isSamePost(l, mediaItem)) {
              if (l['localVideoPath'] != null) mediaItem['localVideoPath'] = l['localVideoPath'];
              if (l['localImagePath'] != null) mediaItem['localImagePath'] = l['localImagePath'];
              if (l['videoClips'] != null) mediaItem['videoClips'] = l['videoClips'];
              if (l['audioClips'] != null) mediaItem['audioClips'] = l['audioClips'];
              if (l['textClips'] != null) mediaItem['textClips'] = l['textClips'];
              if (l['stickers'] != null) mediaItem['stickers'] = l['stickers'];
              if (l['isFinalComposited'] != null) mediaItem['isFinalComposited'] = l['isFinalComposited'];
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
        });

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

      if (response.statusCode == 401 || response.statusCode == 404) {
        final bodyStr = response.body.toLowerCase();
        if (bodyStr.contains('account_deleted') || bodyStr.contains('"deleted":true') || bodyStr.contains('deleted')) {
          _triggerImmediateAccountDeletedLogout('Your account has been deleted by an administrator.');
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
          if (parsedCover.isNotEmpty) _shopCoverUrl = parsedCover;
          _profilePhotoUrl = data['userPhoto'] ?? '';
          _profileName = data['username'] ?? _profileName;
          _profileEmail = data['email'] ?? _profileEmail;
          _profileRole = data['role'] ?? _profileRole;
          _userRole = data['role'] ?? _userRole;
          
          prefs.setString('userRole', _userRole);
          if (data['userPhoto'] != null) {
            prefs.setString('userPhoto', data['userPhoto']);
          }
          if (data['username'] != null) {
            prefs.setString('userName', data['username']);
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
            list.insert(0, {
              'username': uname,
              'name': uname,
              'restaurantName': uname,
              'userPhoto': post['userPhoto'] ?? 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150',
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
    String coverUrl,
  ) async {
    debugPrint("LOGCAT_DEBUG: [_updateProfile] Starting profile update for '$username'. Phone='$phone', Photo='$userPhoto', Cover='$coverUrl'");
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
          onSave: (name, bio, phone, category, website, email, userPhoto, coverUrl) async {
            final success = await _updateProfile(name, bio, phone, category, website, email, userPhoto, coverUrl);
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
                        final username = item['username'] ?? 'User';
                        final bio = item['bio'] ?? 'Welcome to my profile!';
                        return ListTile(
                          leading: const CircleAvatar(
                            backgroundColor: Color(0xFFE9610B),
                            child: Icon(Icons.person, color: Colors.white),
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
                          trailing: Container(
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
    final savedCity = prefs.getString('user_selected_city');
    setState(() {
      _userRole = prefs.getString('userRole') ?? 'user';
      _profileName = prefs.getString('userName') ?? prefs.getString('username') ?? '';
      _profileEmail = prefs.getString('userEmail') ?? '';
      _profileRole = prefs.getString('userRole') ?? 'user';
      _shopCoverUrl = prefs.getString('shopCoverImage') ?? prefs.getString('profile_cover_$_profileName') ?? '';
      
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
    // Periodically verify session validity every 3.5 seconds
    _sessionWatchdogTimer = Timer.periodic(const Duration(milliseconds: 3500), (_) {
      _verifyUserAccountStatus();
    });
  }

  Future<void> _verifyUserAccountStatus() async {
    if (_isAccountDeletedLoggingOut || !mounted) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('jwtToken') ?? prefs.getString('auth_token');
      final email = (prefs.getString('userEmail') ?? _profileEmail).trim();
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

      if (response.statusCode == 401 || response.statusCode == 404) {
        final bodyStr = response.body.toLowerCase();
        if (bodyStr.contains('account_deleted') || bodyStr.contains('"deleted":true') || bodyStr.contains('deleted')) {
          _triggerImmediateAccountDeletedLogout('Your account has been deleted by an administrator.');
        }
      } else if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['deleted'] == true || data['valid'] == false) {
          _triggerImmediateAccountDeletedLogout(data['message'] ?? 'Your account has been deleted by an administrator.');
        }
      }
    } catch (_) {
      // Do not log out on transient offline errors
    }
  }

  Future<void> _triggerImmediateAccountDeletedLogout([String? message]) async {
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

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: const Color(0xFF1E232C),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: const [
            Icon(Icons.person_off_rounded, color: Colors.redAccent, size: 28),
            SizedBox(width: 10),
            Text(
              'Account Deleted',
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18),
            ),
          ],
        ),
        content: Text(
          message ?? 'Your account has been deleted by an administrator. You have been logged out.',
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

      // Activity notifications (like, comment, reply, follow) or payloads with reelId open the Reels Player page
      if (type == 'like' || type == 'comment' || type == 'reply' || type == 'follow' || reelId.isNotEmpty) {
        _openReelFromPushNotification(data);
      } else {
        // Direct chat message opens DirectChatScreen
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
    _chatNotificationTimer = Timer.periodic(const Duration(seconds: 4), (_) async {
      try {
        final prefs = await SharedPreferences.getInstance();
        final myUsername = _profileName.isNotEmpty
            ? _profileName
            : (prefs.getString('userName') ?? prefs.getString('username') ?? prefs.getString('userEmail')?.split('@').first ?? '');

        if (myUsername.isEmpty) return;

        // Register FCM token with backend to ensure closed-app push notifications work
        NotificationService().registerTokenForUser(myUsername);

        final response = await http.get(
          Uri.parse('${ApiConfig.baseUrl}/user/chat/conversations?username=$myUsername'),
        ).timeout(const Duration(seconds: 4));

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
        }

        // Poll activity notifications (getNotifications syncs from backend and triggers push banners internally)
        await NotificationStorage.getNotifications(myUsername);
        await _refreshNotificationCount();
      } catch (e) {
        debugPrint('Chat & Notification polling error: $e');
      }
    });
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

        updatePostInList(_reelsData);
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
        if (item['isLocal'] == true || item['localVideoPath'] != null || item['localImagePath'] != null) {
          return true;
        }
        final uname = (item['username'] ?? item['userName'] ?? item['productAgentName'] ?? '').toString().trim().toLowerCase();
        final uemail = (item['email'] ?? item['userEmail'] ?? '').toString().trim().toLowerCase();
        final uagent = (item['productAgentName'] ?? '').toString().trim().toLowerCase();
        final uid = (item['uid'] ?? item['userId'] ?? item['user_id'] ?? '').toString().trim().toLowerCase();
        final myUid = (FirebaseAuth.instance.currentUser?.uid ?? prefs.getString('auth_token') ?? '').trim().toLowerCase();

        if (myShopName.isEmpty && myShopEmail.isEmpty) return true;

        final nameMatch = myShopName.isNotEmpty && (
            uname == myShopName.toLowerCase() ||
            uagent == myShopName.toLowerCase() ||
            uname.replaceAll(' ', '') == myShopName.toLowerCase().replaceAll(' ', '')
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

        for (final l in localReels) {
          l['isLocal'] = true;
          if (!isDeletedItem(l)) {
            if (!reelsList.any((r) => _isSamePost(r, l))) {
              reelsList.add(l);
            }
          }
        }
        for (final d in decoded) {
          final item = Map<String, dynamic>.from(d);
          if (!isDeletedItem(item)) {
            if (!reelsList.any((r) => _isSamePost(r, item))) {
              reelsList.add(item);
            }
          }
        }
        _reelsData.clear();
        _reelsData.addAll(_deduplicateMediaList(reelsList));
      } else if (localReels.isNotEmpty) {
        _reelsData.clear();
        _reelsData.addAll(_deduplicateMediaList(localReels.where((r) => !isDeletedItem(r)).toList()));
      }

      if (feedJson != null && feedJson.isNotEmpty) {
        final List<dynamic> decoded = jsonDecode(feedJson);
        final List<Map<String, dynamic>> feedList = [];

        for (final l in localReels) {
          l['isLocal'] = true;
          if (!isDeletedItem(l)) {
            if (!feedList.any((r) => _isSamePost(r, l))) {
              feedList.add(l);
            }
          }
        }
        for (final d in decoded) {
          final item = Map<String, dynamic>.from(d);
          if (!isDeletedItem(item)) {
            if (!feedList.any((r) => _isSamePost(r, item))) {
              feedList.add(item);
            }
          }
        }
        _homeFeedData.clear();
        _homeFeedData.addAll(_deduplicateMediaList(feedList));
      } else if (localReels.isNotEmpty) {
        _homeFeedData.clear();
        _homeFeedData.addAll(_deduplicateMediaList(localReels.where((r) => !isDeletedItem(r)).toList()));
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
        final globalUrl = '${ApiConfig.baseUrl}/user/reels?limit=50&offset=$_reelsOffset';
        debugPrint("LOGCAT_DEBUG: [HomeScreen] GET request to: $globalUrl");
        final globalResponse = await http.get(Uri.parse(globalUrl));
        debugPrint("LOGCAT_DEBUG: [HomeScreen] API response code: ${globalResponse.statusCode}");
        if (globalResponse.statusCode == 200) {
          backendReels = jsonDecode(globalResponse.body);
          debugPrint("LOGCAT_DEBUG: [HomeScreen] Fetched ${backendReels.length} reels from server.");
        }

        // If shopowner, also fetch this shop's specific reels directly from backend database
        if (isShop && myShopName.isNotEmpty && !loadMore) {
          try {
            final shopUrl = '${ApiConfig.baseUrl}/user/reels?limit=50&username=${Uri.encodeComponent(myShopName)}';
            debugPrint("LOGCAT_DEBUG: [HomeScreen] GET shop specific reels: $shopUrl");
            final shopResponse = await http.get(Uri.parse(shopUrl));
            if (shopResponse.statusCode == 200) {
              final List<dynamic> shopReels = jsonDecode(shopResponse.body);
              final Set<dynamic> existingIds = backendReels.map((r) => r['id']).toSet();
              for (final sr in shopReels) {
                if (!existingIds.contains(sr['id'])) {
                  backendReels.insert(0, sr);
                  existingIds.add(sr['id']);
                }
              }
            }
          } catch (shopErr) {
            debugPrint("LOGCAT_DEBUG: [HomeScreen] Error fetching shop specific reels: $shopErr");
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
        final bool hasValidVideo = rawVideo.isNotEmpty && (rawVideo.startsWith('http') || rawVideo.endsWith('.mp4'));
        final isPost = rawType == 'POST' || rawType == 'POSE' || rawType == 'PHOTO' || !hasValidVideo;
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
          'isLiked': item['isLiked'] == true || item['productFavourite'] == 1 || isLocallyLiked,
          'userPhoto': item['userPhoto'] ?? item['productAgentImage'],
          'location': item['location'],
          'dealTitle': item['dealTitle'],
          'dealDescription': item['dealDescription'],
          'dealPrice': item['dealPrice'],
          'dealExpiry': item['dealExpiry'],
          'buyProduct': item['buyProduct'],
          'getProduct': item['getProduct'],
          'createdAt': item['created_at'] ?? item['createdAt'] ?? item['timestamp'] ?? item['time'],
          'created_at': item['created_at'] ?? item['createdAt'] ?? item['timestamp'] ?? item['time'],
        });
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

      // Sync local editing metadata (textClips, videoClips, stickers) into apiItems if backend didn't return them
      for (final a in apiItems) {
        for (final l in localReels) {
          if (_isSamePost(l, a)) {
            if (a['textClips'] == null && l['textClips'] != null) a['textClips'] = l['textClips'];
            if (a['videoClips'] == null && l['videoClips'] != null) a['videoClips'] = l['videoClips'];
            if (a['stickers'] == null && l['stickers'] != null) a['stickers'] = l['stickers'];
            if (a['localVideoPath'] == null && l['localVideoPath'] != null) a['localVideoPath'] = l['localVideoPath'];
            if (a['localImagePath'] == null && l['localImagePath'] != null) a['localImagePath'] = l['localImagePath'];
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
            if (item['isLocal'] == true || item['localVideoPath'] != null || item['localImagePath'] != null) {
              return true;
            }
            final uname = (item['username'] ?? item['userName'] ?? item['productAgentName'] ?? '').toString().trim().toLowerCase();
            final uemail = (item['email'] ?? item['userEmail'] ?? '').toString().trim().toLowerCase();
            final uagent = (item['productAgentName'] ?? '').toString().trim().toLowerCase();
            final uid = (item['uid'] ?? item['userId'] ?? item['user_id'] ?? '').toString().trim().toLowerCase();
            final myUid = (FirebaseAuth.instance.currentUser?.uid ?? prefs.getString('auth_token') ?? '').trim().toLowerCase();

            if (myShopName.isEmpty && myShopEmail.isEmpty) return true;

            final nameMatch = myShopName.isNotEmpty && (
                uname == myShopName.toLowerCase() ||
                uagent == myShopName.toLowerCase() ||
                uname.replaceAll(' ', '') == myShopName.toLowerCase().replaceAll(' ', '')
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
              final id = item['id']?.toString();
              if (id != null && !existingIds.contains(id)) {
                existingIds.add(id);
                _reelsData.add(item);
                _homeFeedData.add(item);
              }
            }
          } else {
            final List<Map<String, dynamic>> activeLocalUploads = [];
            final List<Map<String, dynamic>> publishedList = [];

            // 1. Gather all local uploading / in-memory items
            for (final cur in _homeFeedData) {
              if (cur['isLocal'] == true && !activeLocalUploads.any((r) => _isSamePost(r, cur))) {
                activeLocalUploads.add(cur);
              }
            }
            for (final l in localReels) {
              if (l['isLocal'] == true && !activeLocalUploads.any((r) => _isSamePost(r, l))) {
                activeLocalUploads.add(l);
              } else if (!publishedList.any((r) => _isSamePost(r, l))) {
                publishedList.add(l);
              }
            }

            // 2. Merge API items into published list
            for (final a in apiItems) {
              final idx = publishedList.indexWhere((r) => _isSamePost(r, a));
              if (idx == -1) {
                publishedList.add(a);
              } else {
                final localItem = publishedList[idx];
                if (a['id'] != null) localItem['serverId'] = a['id'].toString();
                if (a['videoUrl'] != null && a['videoUrl'].toString().startsWith('http')) {
                  localItem['videoUrl'] = a['videoUrl'];
                }
                if (a['likes'] != null) localItem['likes'] = a['likes'];
                if (a['views'] != null) localItem['views'] = a['views'];
                if (a['comments'] != null) localItem['comments'] = a['comments'];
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

            // 3. Sort published items by newest ID / createdAt descending
            publishedList.sort((a, b) {
              final idA = int.tryParse(a['id']?.toString() ?? a['serverId']?.toString() ?? '0') ?? 0;
              final idB = int.tryParse(b['id']?.toString() ?? b['serverId']?.toString() ?? '0') ?? 0;
              if (idA != 0 && idB != 0) return idB.compareTo(idA);
              final timeA = (a['createdAt'] ?? a['created_at'] ?? '').toString();
              final timeB = (b['createdAt'] ?? b['created_at'] ?? '').toString();
              return timeB.compareTo(timeA);
            });

            // 4. Combine active local uploads (at top) followed by sorted published items
            final List<Map<String, dynamic>> mergedReels = [
              ...activeLocalUploads,
              ...publishedList.where((p) => !activeLocalUploads.any((a) => _isSamePost(a, p))),
            ];

            _reelsData.clear();
            _reelsData.addAll(mergedReels);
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
        if (!loadMore && _homeFeedData.isEmpty) {
          setState(() {
            _reelsData.clear();
            _homeFeedData.clear();
          });
        }
      }
    }
  }

  Future<void> _preCacheApiReels(List<Map<String, dynamic>> items) async {
    final List<Future> cacheFutures = [];
    for (final item in items) {
      if (item['type'] == 'REEL') {
        final videoUrl = item['videoUrl']?.toString();
        if (videoUrl != null && videoUrl.startsWith('http')) {
          cacheFutures.add(
            ReelsCacheManager.instance.getSingleFile(videoUrl).then((file) {
              if (file.existsSync()) {
                item['localVideoPath'] = file.path;
                debugPrint("LOGCAT_DEBUG: [ParallelCache] Pre-cached reel locally: ${file.path}");
              }
            }).catchError((e) {
              debugPrint("LOGCAT_DEBUG: [ParallelCache] Pre-cache error: $e");
              return null;
            })
          );
        }
      }
    }
    if (cacheFutures.isNotEmpty) {
      // Download initial reels concurrently in parallel for maximum speed
      await Future.wait(cacheFutures.take(5));
    }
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

  Widget _buildHomeFeedTab() {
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
                        final name = rest['username'] ?? rest['name'] ?? 'Restaurant';
                        final bio = rest['bio'] ?? rest['description'] ?? '';
                        final category = rest['category'] ?? rest['type'] ?? '';
                        final phone = rest['phoneNumber'] ?? rest['phone'] ?? '';
                        final website = rest['website'] ?? '';
                        final email = rest['email'] ?? '';
                        final logo = rest['userPhoto'] ?? rest['logo'] ?? '';
                        return _buildBrandStory(
                          name,
                          logo,
                          bio,
                          category,
                          phone,
                          website,
                          email,
                        );
                      },
                    ),
            ),

          // 2.25. Instagram-style Reel Upload Progress Banner
          const ReelUploadProgressBanner(),

          // 2.5. Dynamic Post Feed Items (shared reels/posts)
          if (_isLoadingApi && _homeFeedData.isEmpty)
            Container(
              height: 280,
              alignment: Alignment.center,
              child: const Center(
                child: CircularProgressIndicator(
                  color: Color(0xFF1E232C),
                ),
              ),
            )
          else if (_homeFeedData.isNotEmpty)
            ..._homeFeedData.map((post) => _buildDynamicFeedPost(post)).toList()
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
    String email,
  ) {
    String resolvedPhoto = imageUrl;
    bool hasValidImage = resolvedPhoto.isNotEmpty &&
        resolvedPhoto.startsWith('http') &&
        !resolvedPhoto.contains('photo-1568901346375');

    if (!hasValidImage) {
      for (final post in _homeFeedData) {
        final u = (post['username'] ?? '').toString();
        final p = (post['userPhoto'] ?? '').toString();
        if (u.trim().toLowerCase() == name.trim().toLowerCase() &&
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
                border: hasValidImage ? null : Border.all(color: const Color(0xFFE9610B), width: 2),
                image: hasValidImage
                    ? DecorationImage(
                        image: CachedNetworkImageProvider(resolvedPhoto),
                        fit: BoxFit.cover,
                        onError: (exception, stackTrace) {},
                      )
                    : null,
              ),
              child: !hasValidImage
                  ? Center(
                      child: Text(
                        name.isNotEmpty ? name[0].toUpperCase() : 'S',
                        style: const TextStyle(
                          color: Color(0xFFE9610B),
                          fontSize: 26,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    )
                  : null,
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

  Widget _buildReelsTab() {
    return Stack(
      children: [
        // Vertical PageView of Reels
        (_isLoadingApi && _reelsData.isEmpty)
            ? Container(
                color: Colors.black,
                alignment: Alignment.center,
                child: const Center(
                  child: CircularProgressIndicator(color: Colors.white),
                ),
              )
            : _reelsData.isEmpty
                ? Container(
                    color: Colors.black,
                    alignment: Alignment.center,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.movie_creation_outlined, size: 64, color: Colors.grey[800]),
                        const SizedBox(height: 16),
                        Text(
                          _userRole == 'shopowner' ? 'No Reels Posted Yet' : 'No Reels available.',
                          style: const TextStyle(color: Colors.white70, fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _userRole == 'shopowner'
                              ? 'Tap + to record and share your first reel!'
                              : 'Tap + to record and share a new reel!',
                          style: const TextStyle(color: Colors.white38, fontSize: 13),
                        ),
                      ],
                    ),
                  )
            : RefreshIndicator(
                onRefresh: () async {
                  await _fetchFeedFromApi(loadMore: false);
                },
                child: PageView.builder(
                  controller: _feedPageController,
                  physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                  scrollDirection: Axis.vertical,
                  itemCount: _reelsData.length,
                  onPageChanged: (index) {
                    setState(() {
                      _focusedReelIndex = index;
                    });
                    if (index >= _reelsData.length - 2) {
                      _fetchFeedFromApi(loadMore: true);
                    }
                    
                    // Progressive Prefetching Architecture:
                    // Current Reel (Index N) -> PLAY immediately
                    // Next 2-3 Reels (N+1, N+2, N+3) -> Background prefetch for 0ms instant swipe playback
                    for (int offset = 1; offset <= 3; offset++) {
                      final nextIndex = index + offset;
                      if (nextIndex < _reelsData.length) {
                        final nextReel = _reelsData[nextIndex];
                        final nextVideoUrl = nextReel['videoUrl']?.toString() ?? '';
                        if (nextVideoUrl.isNotEmpty && nextVideoUrl.startsWith('http') && nextReel['localVideoPath'] == null) {
                          debugPrint("LOGCAT_DEBUG: [ProgressiveCache] Prefetching Reel ($nextIndex) in background: $nextVideoUrl");
                          ReelsCacheManager.instance.getSingleFile(nextVideoUrl).then((file) {
                            if (file.existsSync()) {
                              nextReel['localVideoPath'] = file.path;
                              debugPrint("LOGCAT_DEBUG: [ProgressiveCache] Reel ($nextIndex) prefetched & cached: ${file.path}");
                            }
                          }).catchError((e) {
                            debugPrint("LOGCAT_DEBUG: [ProgressiveCache] Prefetch download error: $e");
                            return null;
                          });
                        }
                      }
                    }
                  },
                  itemBuilder: (context, index) {
                    final reelItem = _reelsData[index];
                    final reelId = reelItem['id']?.toString() ?? 'main_reel_$index';
                    return ReelPlayer(
                      key: ValueKey('reel_${reelId}_${checkIsFinalComposited(reelItem) ? 'final' : 'pending'}_${reelItem['videoUrl'] ?? ''}'),
                      reelData: reelItem,
                      isFocused: !_isAddPageOpen && _activeNavIndex == 1 && _focusedReelIndex == index,
                      onDelete: () {
                        final idStr = reelItem['id']?.toString().trim() ?? '';
                        removePostFromFeed(idStr, reelItem);
                        if (idStr.isNotEmpty) {
                          HomeScreen.globalDeletedPostNotifier.value = idStr;
                        }
                        if (_focusedReelIndex >= _reelsData.length) {
                          _focusedReelIndex = (_reelsData.length - 1).clamp(0, 999999);
                        }
                      },
                    );
                  },
                ),
              ),
        
        // Top Header Overlay Bar (Back Arrow, Reels Title, Camera Icon)
        SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 4.0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    icon: const Icon(Icons.arrow_back, color: Colors.white, size: 28),
                    onPressed: () => _handleBackPress(),
                  ),
                  const Text(
                    'Reels',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      shadows: [Shadow(color: Colors.black54, blurRadius: 4)],
                    ),
                  ),
                  const SizedBox(width: 48),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildRestaurantsTab() {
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
          final dTitle = (post['dealTitle'] ?? post['deal_title'] ?? post['caption'] ?? '').toString();
          if (dealText.isEmpty && dTitle.isNotEmpty) {
            dealText = dTitle;
            hasPrimaryDeal = true;
          }
        }
      }

      String cleanDeal = dealText;
      if (cleanDeal.contains('|| DEAL_DATA:')) {
        try {
          final jsonStr = cleanDeal.split('|| DEAL_DATA:').last.trim();
          final parsed = jsonDecode(jsonStr);
          final t = (parsed['title'] ?? parsed['dealTitle'] ?? '').toString();
          final p = (parsed['price'] ?? parsed['dealPrice'] ?? '').toString();
          if (t.isNotEmpty) {
            cleanDeal = p.isNotEmpty ? "$t • $p" : t;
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
      if (cleanDeal.isEmpty) {
        cleanDeal = 'FLAT 50% OFF up to ₹100';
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
        'deliveryTime': (rest['deliveryTime'] ?? '20–30 mins').toString(),
        'distance': (rest['distance'] ?? '1.2 km').toString(),
        'priceInfo': (rest['priceInfo'] ?? '₹200 for one / Free Delivery').toString(),
        'deal': cleanDeal,
        'isPrimaryDeal': hasPrimaryDeal || (rest['isPrimaryDeal'] == true),
      });
    }

    // 2. Also check for any shop accounts with active deals in feed
    for (final post in _homeFeedData) {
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
            cleanDeal = p.isNotEmpty ? "$t • $p" : t;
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
        'deliveryTime': '20–30 mins',
        'distance': '1.0 km',
        'priceInfo': post['dealPrice'] != null ? '₹${post['dealPrice']} for one' : '₹200 for one',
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
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => _buildChatListScreenWrapper(),
                          ),
                        );
                      },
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
                Container(
                  height: 20,
                  width: 1,
                  color: const Color(0xFFCBD5E1),
                  margin: const EdgeInsets.symmetric(horizontal: 10.0),
                ),
                const Icon(
                  Icons.mic,
                  color: Color(0xFFE9610B),
                  size: 22,
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),

          // 3. Section Title: "Restaurants" with black underline indicator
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
                final deliveryTime = (rest['deliveryTime'] ?? '25–30 mins').toString();
                final distance = (rest['distance'] ?? '1.2 km').toString();
                final priceInfo = (rest['priceInfo'] ?? '₹200 for one / Free Delivery').toString();
                final dealText = (rest['deal'] ?? 'FLAT 50% OFF up to ₹100').toString();
                final bool isPrimaryDeal = rest['isPrimaryDeal'] == true;

                return GestureDetector(
                  onTap: () {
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
                  },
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

  void _showLogoutConfirmationDialog() {
    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (BuildContext dialogContext) {
        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
          child: Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: const Color(0xFF1E1F24),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: Colors.white12, width: 1),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.6),
                  blurRadius: 24,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Top Circular Icon Badge
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: Colors.redAccent.withOpacity(0.12),
                    shape: BoxShape.circle,
                  ),
                  child: const Center(
                    child: Icon(
                      Icons.logout_rounded,
                      color: Colors.redAccent,
                      size: 32,
                    ),
                  ),
                ),
                const SizedBox(height: 20),

                // Title
                const Text(
                  'Log Out',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 10),

                // Description
                const Text(
                  'Are you sure you want to log out of your account?',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 14,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 24),

                // Action Buttons Row
                Row(
                  children: [
                    // Cancel Button
                    Expanded(
                      child: GestureDetector(
                        onTap: () => Navigator.pop(dialogContext),
                        child: Container(
                          height: 46,
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.08),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.white12),
                          ),
                          alignment: Alignment.center,
                          child: const Text(
                            'Cancel',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),

                    // Log Out Button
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
                            color: Colors.redAccent,
                            borderRadius: BorderRadius.circular(12),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.redAccent.withOpacity(0.3),
                                blurRadius: 8,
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
                              fontWeight: FontWeight.bold,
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
          // --- Shop Owner Profile (Dark Theme) ---
          return Scaffold(
            backgroundColor: Colors.black,
            appBar: AppBar(
              backgroundColor: Colors.black,
              elevation: 0,
              title: Text(
                name,
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
              ),
              actions: [
                IconButton(
                  icon: const Icon(Icons.logout, color: Colors.redAccent),
                  onPressed: _showLogoutConfirmationDialog,
                ),
              ],
            ),
            body: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Row(
                      children: [
                        Container(
                          width: 80,
                          height: 80,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.white24,
                            image: DecorationImage(
                              image: (_profilePhotoUrl.isNotEmpty && _profilePhotoUrl.startsWith('http') && !_profilePhotoUrl.contains('photo-1568901346375'))
                                  ? NetworkImage(_profilePhotoUrl) as ImageProvider
                                  : const AssetImage('assets/icons/avatar_placeholder.png'),
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                        const SizedBox(width: 24),
                        Expanded(
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceAround,
                            children: [
                               Column(
                                 children: [
                                   Text(
                                     '${visibleProfileReels.length}',
                                     style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                                   ),
                                   const SizedBox(height: 4),
                                   const Text('Reels', style: TextStyle(color: Colors.white70, fontSize: 12)),
                                 ],
                               ),
                               Column(
                                 children: [
                                   Text(
                                     '${visibleProfilePosts.length}',
                                     style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                                   ),
                                   const SizedBox(height: 4),
                                   const Text('Posts', style: TextStyle(color: Colors.white70, fontSize: 12)),
                                 ],
                               ),
                               GestureDetector(
                                 onTap: () {
                                   if (_myUserId != null) {
                                     _showFollowListBottomSheet('followers', _myUserId!);
                                   }
                                 },
                                 child: Column(
                                   children: [
                                     Text(
                                       '$_followersCount',
                                       style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                                     ),
                                     const SizedBox(height: 4),
                                     const Text('Followers', style: TextStyle(color: Colors.white70, fontSize: 12)),
                                   ],
                                 ),
                               ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _shopownerBio,
                          style: const TextStyle(color: Colors.white70, fontSize: 14, height: 1.3),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            const Icon(Icons.restaurant_menu, color: Colors.white70, size: 16),
                            const SizedBox(width: 8),
                            Text(
                              _shopownerCategory,
                              style: const TextStyle(color: Colors.white70, fontSize: 14),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            const Icon(Icons.phone, color: Colors.white70, size: 16),
                            const SizedBox(width: 8),
                            Text(
                              _shopownerPhone.isNotEmpty ? _shopownerPhone : 'Add Phone',
                              style: const TextStyle(color: Colors.white70, fontSize: 14),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            const Icon(Icons.link, color: Colors.white70, size: 16),
                            const SizedBox(width: 8),
                            Text(
                              _shopownerWebsite.isNotEmpty ? _shopownerWebsite : 'Add Website',
                              style: const TextStyle(color: Colors.blueAccent, fontSize: 14),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            const Icon(Icons.email, color: Colors.white70, size: 16),
                            const SizedBox(width: 8),
                            Text(
                              email.isNotEmpty ? email : 'Add Email',
                              style: const TextStyle(color: Colors.white70, fontSize: 14),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            onPressed: () => _showEditProfileDialog(
                              name,
                              _shopownerBio,
                              _shopownerPhone,
                              _shopownerCategory,
                              _shopownerWebsite,
                              email,
                            ),
                            icon: const Icon(Icons.edit, size: 14, color: Colors.white),
                            label: const Text('Edit Profile', style: TextStyle(fontSize: 13, color: Colors.white, fontWeight: FontWeight.bold)),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFFE9610B),
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  Container(height: 1, color: Colors.white12),
                  
                  // Tab selection row
                  Row(
                    children: [
                      // Tab 0: Reels
                      Expanded(
                        child: Align(
                          alignment: Alignment.center,
                          child: IconButton(
                            icon: ReelTabIcon(
                              color: _selectedProfileTab == 0 ? const Color(0xFFFFB800) : Colors.white54,
                              size: 24,
                            ),
                            onPressed: () {
                              setState(() {
                                _selectedProfileTab = 0;
                              });
                            },
                          ),
                        ),
                      ),
                      // Tab 1: All Posts & Media (Middle Grid Tab)
                      Expanded(
                        child: Align(
                          alignment: Alignment.center,
                          child: IconButton(
                            icon: Icon(
                              Icons.grid_on_rounded,
                              color: _selectedProfileTab == 1 ? const Color(0xFFFFB800) : Colors.white54,
                              size: 26,
                            ),
                            onPressed: () {
                              setState(() {
                                _selectedProfileTab = 1;
                              });
                            },
                          ),
                        ),
                      ),
                      // Tab 2: Saved / Bookmarks
                      Expanded(
                        child: Align(
                          alignment: Alignment.center,
                          child: IconButton(
                            icon: Icon(
                              _selectedProfileTab == 2 ? Icons.bookmark : Icons.bookmark_border,
                              color: _selectedProfileTab == 2 ? const Color(0xFFFFB800) : Colors.white54,
                              size: 26,
                            ),
                            onPressed: () {
                              _loadSavedReels();
                              setState(() {
                                _selectedProfileTab = 2;
                              });
                            },
                          ),
                        ),
                      ),
                      // Tab 3: Drafts (4th Tab for Shopowner Drafts)
                      Expanded(
                        child: Align(
                          alignment: Alignment.center,
                          child: IconButton(
                            icon: DraftTabIcon(
                              color: _selectedProfileTab == 3 ? const Color(0xFFFFB800) : Colors.white54,
                              size: 24,
                            ),
                            onPressed: () {
                              _loadDraftsData();
                              setState(() {
                                _selectedProfileTab = 3;
                              });
                            },
                          ),
                        ),
                      ),
                    ],
                  ),
                  Container(height: 1, color: Colors.white12),

                  Builder(
                    builder: (context) {
                      if (_isLoadingProfileMedia) {
                        return const Center(
                          child: Padding(
                            padding: EdgeInsets.symmetric(vertical: 40.0),
                            child: CircularProgressIndicator(color: Color(0xFFFFB800)),
                          ),
                        );
                      }

                      if (_selectedProfileTab == 2) {
                        return _buildSavedReelsGrid();
                      }

                      if (_selectedProfileTab == 3) {
                        return _buildShopDraftsGrid();
                      }

                      final List<Map<String, dynamic>> activeList = _selectedProfileTab == 0
                          ? visibleProfileReels
                          : visibleProfilePosts;

                      if (activeList.isEmpty) {
                        final bool isReels = _selectedProfileTab == 0;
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
                                  child: Icon(
                                    isReels ? Icons.videocam_outlined : Icons.grid_on_rounded,
                                    color: const Color(0xFFE9610B),
                                    size: 38,
                                  ),
                                ),
                                const SizedBox(height: 16),
                                Text(
                                  isReels ? 'No Reels shared yet' : 'No Posts shared yet',
                                  style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  isReels
                                      ? 'When you share video reels, they will appear here.'
                                      : 'When you share photo posts, they will appear here.',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(color: Colors.white60, fontSize: 13),
                                ),
                                const SizedBox(height: 18),
                                ElevatedButton.icon(
                                  onPressed: () {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => NewMediaScreen(initialMode: isReels ? 'REEL' : 'POST'),
                                      ),
                                    );
                                  },
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFFE9610B),
                                    foregroundColor: Colors.white,
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                                    padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 10),
                                  ),
                                  icon: Icon(isReels ? Icons.video_call_rounded : Icons.add_photo_alternate_rounded, size: 18),
                                  label: Text(
                                    isReels ? 'Create Reel' : 'Create Post',
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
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
                          childAspectRatio: 1.0,
                        ),
                        itemCount: activeList.length,
                        itemBuilder: (context, index) {
                          final item = activeList[index];
                          final rawImageUrl = resolveImagePath(item);
                          final rawVideoUrl = (item['videoUrl'] ?? item['dealVideo'] ?? item['mediaUrl'] ?? item['localVideoPath'] ?? '').toString().trim();
                          final cleanImg = rawImageUrl.startsWith('file://') ? rawImageUrl.replaceFirst('file://', '') : rawImageUrl;
                          final bool isHttpImg = cleanImg.startsWith('http');
                          final bool isLocalImg = cleanImg.isNotEmpty && !isHttpImg && File(cleanImg).existsSync();
                          final bool hasVideo = item['type'] == 'REEL' && rawVideoUrl.isNotEmpty && !rawVideoUrl.endsWith('.jpg') && !rawVideoUrl.endsWith('.jpeg') && !rawVideoUrl.endsWith('.png');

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
                  ),
                ],
              ),
            ),
          );
        } else {
          // --- Regular User/Customer Profile (Light Theme matching mockup) ---
          return Scaffold(
            backgroundColor: Colors.white,
            appBar: AppBar(
              backgroundColor: Colors.white,
              elevation: 0,
              leading: IconButton(
                icon: const Icon(Icons.arrow_back, color: Colors.black),
                onPressed: () => _handleBackPress(),
              ),
              title: const Text(
                'Profile',
                style: TextStyle(
                  color: Colors.black,
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                  fontStyle: FontStyle.italic,
                  fontFamily: 'serif',
                ),
              ),
              centerTitle: true,
            ),
            body: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Profile photo, name, and phone/email row
                    Row(
                      children: [
                        Container(
                          width: 80,
                          height: 80,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            image: DecorationImage(
                              image: (_profilePhotoUrl.isNotEmpty && _profilePhotoUrl.startsWith('http') && !_profilePhotoUrl.contains('photo-1494790108377') && !_profilePhotoUrl.contains('photo-1568901346375'))
                                  ? NetworkImage(_profilePhotoUrl) as ImageProvider
                                  : const AssetImage('assets/icons/avatar_placeholder.png'),
                              fit: BoxFit.cover,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withOpacity(0.05),
                                blurRadius: 10,
                                offset: const Offset(0, 4),
                              )
                            ],
                          ),
                        ),
                        const SizedBox(width: 16),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name,
                              style: const TextStyle(
                                color: Colors.black,
                                fontSize: 24,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              email.contains('@') ? '044 23 445 5775' : email, // show phone mockup fallback
                              style: const TextStyle(
                                color: Colors.black54,
                                fontSize: 16,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),

                    // Following Button
                    GestureDetector(
                      onTap: () {
                        if (_myUserId != null) {
                          _showFollowListBottomSheet('following', _myUserId!);
                        }
                      },
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: Colors.black12, width: 1.5),
                        ),
                        child: Center(
                          child: Text(
                            '$_followingCount Following',
                            style: const TextStyle(
                              color: Colors.black,
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 36),

                    // Vertical Menu List Items
                    _buildCustomerMenuItem(Icons.bookmark_outline, 'Saved', () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const SavedReelsScreen()),
                      );
                    }),
                    _buildCustomerMenuItem(Icons.notifications_none, 'Notification', _showNotificationsModal),
                    _buildCustomerMenuItem(Icons.lock_outline, 'Account privacy', () {}),
                    _buildCustomerMenuItem(Icons.favorite_border, 'Favourites', () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => FavouritesScreen(
                            homeFeedData: _homeFeedData,
                            reelsData: _reelsData,
                          ),
                        ),
                      );
                    }),
                    _buildCustomerMenuItem(Icons.logout, 'Logout', _showLogoutConfirmationDialog),
                  ],
                ),
              ),
            ),
          );
        }
      },
    );
  }

  Widget _buildCustomerMenuItem(IconData icon, String title, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12.0),
        child: Row(
          children: [
            Icon(icon, color: Colors.black87, size: 24),
            const SizedBox(width: 16),
            Text(
              title,
              style: const TextStyle(
                color: Colors.black87,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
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
    final bool isWhiteTheme = !_isAdminUser && (_activeNavIndex == 0 || _activeNavIndex == 2 || (_activeNavIndex == 3 && _userRole != 'shopowner'));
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
    return Scaffold(
      backgroundColor: const Color(0xFF16181B),
      appBar: AppBar(
        backgroundColor: const Color(0xFF16181B),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white, size: 26),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Messages',
          style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold),
        ),
      ),
      body: _buildChatListBody(),
    );
  }

  Widget _buildChatListTab() {
    return Scaffold(
      backgroundColor: const Color(0xFF16181B),
      appBar: AppBar(
        backgroundColor: const Color(0xFF16181B),
        elevation: 0,
        title: const Text(
          'Messages',
          style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold),
        ),
      ),
      body: _buildChatListBody(),
    );
  }

  Widget _buildChatListBody() {
    return Builder(
      builder: (context) {
        if (!_isConversationsLoaded && _cachedConversationsList.isEmpty) {
          return const Center(child: CircularProgressIndicator(color: Color(0xFFE9610B)));
        }

        if (_cachedConversationsList.isEmpty) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Image.asset('assets/icons/ic_send.png', width: 64, height: 64, color: Colors.white24),
                const SizedBox(height: 16),
                const Text(
                  'No messages yet',
                  style: TextStyle(color: Colors.white70, fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Follow a shop and tap Message to start chatting!',
                  style: TextStyle(color: Colors.white38, fontSize: 13),
                ),
              ],
            ),
          );
        }

        return RefreshIndicator(
          onRefresh: () async {
            if (mounted) setState(() {});
          },
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(vertical: 8),
            itemCount: _cachedConversationsList.length,
            separatorBuilder: (_, __) => const Divider(color: Colors.white10, height: 1, indent: 70),
            itemBuilder: (context, index) {
              final item = _cachedConversationsList[index];
              final partner = item['username']?.toString() ?? 'Shop';
              String rawLastMsg = item['lastMessage']?.toString() ?? '';
              final unread = item['unread'] == true;
              final String timeStr = _formatChatTimestamp(item['createdAt']?.toString());

              // Clean display subtitle if last message was an activity notification tag
              if (rawLastMsg.contains('Liked') ||
                  rawLastMsg.contains('liked') ||
                  rawLastMsg.contains('Commented') ||
                  rawLastMsg.contains('commented') ||
                  rawLastMsg.contains('following') ||
                  rawLastMsg.contains('Replied') ||
                  rawLastMsg.contains('❤️') ||
                  rawLastMsg.contains('💬') ||
                  rawLastMsg.contains('↩️') ||
                  rawLastMsg.contains('👤') ||
                  rawLastMsg.contains('[reelId:')) {
                rawLastMsg = 'Tap to message';
              }

              return ListTile(
                leading: CircleAvatar(
                  radius: 24,
                  backgroundColor: const Color(0xFFE9610B),
                  child: Text(
                    partner.isNotEmpty ? partner.substring(0, 1).toUpperCase() : 'S',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18),
                  ),
                ),
                title: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      partner,
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                    ),
                    if (timeStr.isNotEmpty)
                      Text(
                        timeStr,
                        style: TextStyle(
                          color: unread ? const Color(0xFFE9610B) : Colors.white38,
                          fontSize: 12,
                          fontWeight: unread ? FontWeight.bold : FontWeight.normal,
                        ),
                      ),
                  ],
                ),
                subtitle: Text(
                  rawLastMsg,
                  style: TextStyle(
                    color: unread ? Colors.white : Colors.white54,
                    fontWeight: unread ? FontWeight.bold : FontWeight.normal,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: unread
                    ? Container(
                        width: 10,
                        height: 10,
                        decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFFE9610B)),
                      )
                    : const Icon(Icons.arrow_forward_ios, color: Colors.white24, size: 14),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => DirectChatScreen(
                        targetUsername: partner,
                        targetUserPhoto: '',
                        targetRole: 'shopowner',
                      ),
                    ),
                  ).then((_) {
                    if (mounted) setState(() {});
                  });
                },
              );
            },
          ),
        );
      },
    );
  }

  Widget _buildSearchTab() {
    final query = _searchQuery.trim().toLowerCase();

    // 1. Filter Reels & Feed Posts
    final List<Map<String, dynamic>> allMedia = [];
    allMedia.addAll(_homeFeedData);
    allMedia.addAll(_reelsData);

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
    final List<Map<String, dynamic>> matchingShops = _registeredRestaurants.where((rest) {
      final name = (rest['username'] ?? rest['name'] ?? '').toString().toLowerCase();
      final category = (rest['category'] ?? '').toString().toLowerCase();
      final phone = (rest['phoneNumber'] ?? '').toString().toLowerCase();
      if (query.isEmpty) return true;
      return name.contains(query) || category.contains(query) || phone.contains(query);
    }).map<Map<String, dynamic>>((rest) {
      final name = (rest['username'] ?? rest['name'] ?? 'Restaurant').toString();
      final phone = (rest['phoneNumber'] ?? '').toString();
      final logo = rest['userPhoto'] ?? rest['logo'] ?? '';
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
              height: 48,
              decoration: BoxDecoration(
                color: Colors.grey[200],
                borderRadius: BorderRadius.circular(24),
              ),
              child: TextField(
                controller: _searchController,
                style: const TextStyle(color: Colors.black87, fontSize: 15),
                onChanged: (val) {
                  setState(() {
                    _searchQuery = val;
                  });
                },
                decoration: InputDecoration(
                  hintText: 'Search reels, shops, deals...',
                  hintStyle: TextStyle(color: Colors.grey[500], fontSize: 14),
                  prefixIcon: const Icon(Icons.search, color: Color(0xFFE9610B), size: 22),
                  suffixIcon: _searchQuery.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.close, color: Colors.grey, size: 18),
                          onPressed: () {
                            _searchController.clear();
                            setState(() {
                              _searchQuery = '';
                            });
                          },
                        )
                      : null,
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
          ),

          // Category Filter Pills: All | Reels | Shops
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 6.0),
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

          // Search Results Body
          Expanded(
            child: (matchingReels.isEmpty && matchingShops.isEmpty)
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.search_off_rounded, color: Colors.grey[400], size: 54),
                        const SizedBox(height: 12),
                        Text(
                          _searchQuery.isEmpty ? 'No reels or shops found' : 'No results for "$_searchQuery"',
                          style: const TextStyle(color: Colors.black54, fontSize: 15, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  )
                : SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Shops Section
                        if (showShops && matchingShops.isNotEmpty) ...[
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                'Shops & Restaurants',
                                style: TextStyle(color: Colors.black, fontSize: 18, fontWeight: FontWeight.bold),
                              ),
                              Text(
                                '${matchingShops.length}',
                                style: const TextStyle(color: Color(0xFFE9610B), fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          ListView.separated(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: matchingShops.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 8),
                            itemBuilder: (context, index) {
                              final shop = matchingShops[index];
                              final logoUrl = (shop['logo'] ?? '').toString();
                              bool hasValidLogo = logoUrl.isNotEmpty && logoUrl.startsWith('http') && !logoUrl.contains('photo-1568901346375');
                              String resolvedLogo = logoUrl;

                              if (!hasValidLogo) {
                                for (final post in _homeFeedData) {
                                  final u = (post['username'] ?? '').toString();
                                  final p = (post['userPhoto'] ?? '').toString();
                                  if (u.trim().toLowerCase() == shop['name'].toString().trim().toLowerCase() &&
                                      p.isNotEmpty &&
                                      p.startsWith('http') &&
                                      !p.contains('photo-1568901346375')) {
                                    resolvedLogo = p;
                                    hasValidLogo = true;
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
                                        brandName: shop['name'],
                                        brandLogo: shop['logo'],
                                        bio: shop['bio'],
                                        category: shop['category'],
                                        phone: shop['phone'],
                                        website: shop['website'],
                                        email: shop['email'] ?? '',
                                      ),
                                    ),
                                  );
                                },
                                child: Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: Colors.grey[100],
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Row(
                                    children: [
                                      CircleAvatar(
                                        radius: 24,
                                        backgroundColor: const Color(0xFFF5F5F5),
                                        backgroundImage: hasValidLogo ? NetworkImage(resolvedLogo) : null,
                                        child: !hasValidLogo
                                            ? Text(
                                                shop['name'].toString().isNotEmpty ? shop['name'].toString()[0].toUpperCase() : 'S',
                                                style: const TextStyle(
                                                  color: Color(0xFFE9610B),
                                                  fontSize: 20,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              )
                                            : null,
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              shop['name'],
                                              style: const TextStyle(color: Colors.black, fontWeight: FontWeight.bold, fontSize: 15),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              shop['category'],
                                              style: const TextStyle(color: Colors.black54, fontSize: 12),
                                            ),
                                          ],
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFE9610B),
                                          borderRadius: BorderRadius.circular(20),
                                        ),
                                        child: const Text('View', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                          const SizedBox(height: 20),
                        ],

                        // Reels Section
                        if (showReels && matchingReels.isNotEmpty) ...[
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                'Reels & Videos',
                                style: TextStyle(color: Colors.black, fontSize: 18, fontWeight: FontWeight.bold),
                              ),
                              Text(
                                '${matchingReels.length}',
                                style: const TextStyle(color: Color(0xFFE9610B), fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          GridView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 3,
                              childAspectRatio: 9 / 16,
                              crossAxisSpacing: 8,
                              mainAxisSpacing: 8,
                            ),
                            itemCount: matchingReels.length,
                            itemBuilder: (context, index) {
                              final item = matchingReels[index];
                              final imageUrl = item['imageUrl'] ?? item['thumbnail'] ?? item['productImage'] ?? '';
                              final caption = item['caption'] ?? '';
                              final username = item['username'] ?? 'user';

                              return GestureDetector(
                                onTap: () {
                                  _navigateToReelInTab(item);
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
    final bool isHome = _activeNavIndex == 0;
    final Color activeColor = isHome ? const Color(0xFFE9610B) : Colors.white;
    final Color inactiveColor = isHome ? Colors.black45 : Colors.white.withOpacity(0.5);
    final Color barBg = isHome ? Colors.white : Colors.black;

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

  void _showPostOptions(BuildContext context, Map<String, dynamic> post) {
    showGlobalPostOptionsSheet(context, post, () {
      setState(() {
        _homeFeedData.removeWhere((item) => item['id']?.toString() == post['id']?.toString());
        _reelsData.removeWhere((item) => item['id']?.toString() == post['id']?.toString());
      });
    });
  }
}

bool isSameReelPost(Map<String, dynamic> a, Map<String, dynamic> b) {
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

  final vidA = (a['videoUrl'] ?? a['dealVideo'] ?? a['mediaUrl'])?.toString().trim();
  final vidB = (b['videoUrl'] ?? b['dealVideo'] ?? b['mediaUrl'])?.toString().trim();
  if (vidA != null && vidB != null && vidA.isNotEmpty && vidB.isNotEmpty && !isGenericMediaUrl(vidA) && vidA == vidB) return true;

  final lVidA = a['localVideoPath']?.toString().trim();
  final lVidB = b['localVideoPath']?.toString().trim();
  if (lVidA != null && lVidB != null && lVidA.isNotEmpty && lVidB.isNotEmpty && !isGenericMediaUrl(lVidA) && lVidA == lVidB) return true;

  final imgA = (a['imageUrl'] ?? a['productImage'] ?? a['dealImage'] ?? a['thumbnailUrl'] ?? a['coverUrl'])?.toString().trim();
  final imgB = (b['imageUrl'] ?? b['productImage'] ?? b['dealImage'] ?? b['thumbnailUrl'] ?? b['coverUrl'])?.toString().trim();
  if (imgA != null && imgB != null && imgA.isNotEmpty && imgB.isNotEmpty && !isGenericMediaUrl(imgA) && imgA == imgB) return true;

  final lImgA = a['localImagePath']?.toString().trim();
  final lImgB = b['localImagePath']?.toString().trim();
  if (lImgA != null && lImgB != null && lImgA.isNotEmpty && lImgB.isNotEmpty && !isGenericMediaUrl(lImgA) && lImgA == lImgB) return true;

  return false;
}

void showGlobalPostOptionsSheet(BuildContext context, Map<String, dynamic> post, VoidCallback? onDeleteCallback) {
  showModalBottomSheet(
    context: context,
    backgroundColor: const Color(0xFF1C1C1E),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (ctx) {
      return SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.delete_outline, color: Colors.redAccent),
              title: const Text('Delete Post', style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold)),
              onTap: () async {
                Navigator.pop(ctx);
                final id = post['id'];
                final idStr = id?.toString().trim() ?? '';
                final videoUrl = post['videoUrl']?.toString().trim() ?? '';
                final localVideoPath = post['localVideoPath']?.toString().trim() ?? '';
                final localImagePath = post['localImagePath']?.toString().trim() ?? '';

                if (idStr.isEmpty && localVideoPath.isEmpty && localImagePath.isEmpty) {
                  debugPrint("[REEL DELETE ERROR] Missing reelId for selected Reel");
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Cannot delete Reel: Missing ID')),
                  );
                  return;
                }

                debugPrint("================ REEL DELETE ================");
                debugPrint("[SELECTED REEL ID] : $idStr");
                debugPrint("[OWNER UID]        : ${post['uid'] ?? post['userId'] ?? FirebaseAuth.instance.currentUser?.uid}");
                debugPrint("[REEL URL]         : $videoUrl");
                debugPrint("[DELETE REQUEST]   : ${ApiConfig.baseUrl}/user/reels/$idStr");

                // 1. Send API DELETE requests to all backend endpoints
                if (idStr.isNotEmpty) {
                  try {
                    final prefs = await SharedPreferences.getInstance();
                    final token = prefs.getString('auth_token') ?? prefs.getString('jwtToken');
                    final headers = {
                      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
                    };

                    final List<String> deleteUrls = [
                      '${ApiConfig.baseUrl}/user/reels/$idStr',
                      '${ApiConfig.baseUrl}/reels/$idStr',
                      '${ApiConfig.baseUrl}/user/delete-reel/$idStr',
                      '${ApiConfig.baseUrl}/auth/reels/$idStr',
                    ];
                    for (final url in deleteUrls) {
                      http.delete(Uri.parse(url), headers: headers).catchError((_) => http.Response('', 500));
                    }
                  } catch (e) {
                    debugPrint("API delete error: $e");
                  }
                }

                // 2. Global notification broadcast to update all open screens instantly
                HomeScreen.globalDeletedPostNotifier.value = idStr;

                if (onDeleteCallback != null) {
                  onDeleteCallback();
                }

                try {
                  final homeState = context.findAncestorStateOfType<_HomeScreenState>();
                  if (homeState != null) {
                    homeState.removePostFromFeed(idStr, post);
                  }
                } catch (_) {}

                // 3. Remove from SharedPreferences local cache matching all identifiers
                try {
                  final prefs = await SharedPreferences.getInstance();

                  // Add all possible unique IDs & paths to deleted IDs list
                  final rawDeleted = prefs.getStringList('deleted_reel_ids') ?? [];
                  final deletedIds = rawDeleted.where((k) => !k.startsWith('http') && !k.startsWith('/') && !k.startsWith('file:') && !k.contains('\\') && !k.contains('/') && !isGenericMediaUrl(k)).toList();
                  void addDeletedKey(String? k) {
                    final s = k?.toString().trim() ?? '';
                    if (s.isNotEmpty && !s.startsWith('http') && !s.startsWith('/') && !s.startsWith('file:') && !s.contains('\\') && !s.contains('/') && !isGenericMediaUrl(s) && !deletedIds.contains(s)) {
                      deletedIds.add(s);
                    }
                  }
                  addDeletedKey(idStr);
                  addDeletedKey(post['id']?.toString());
                  addDeletedKey(post['serverId']?.toString());
                  addDeletedKey(post['feedItemId']?.toString());
                  await prefs.setStringList('deleted_reel_ids', deletedIds);

                  bool isThisTarget(Map<String, dynamic> item) {
                    if (isSameReelPost(item, post)) return true;
                    final itemId = item['id']?.toString().trim();
                    if (idStr.isNotEmpty && itemId != null && itemId == idStr) return true;
                    final sId = item['serverId']?.toString().trim();
                    if (idStr.isNotEmpty && sId != null && sId == idStr) return true;
                    final fId = item['feedItemId']?.toString().trim();
                    if (idStr.isNotEmpty && fId != null && fId == idStr) return true;
                    if (localVideoPath.isNotEmpty && item['localVideoPath']?.toString().trim() == localVideoPath) return true;
                    if (localImagePath.isNotEmpty && item['localImagePath']?.toString().trim() == localImagePath) return true;
                    if (videoUrl.isNotEmpty && item['videoUrl']?.toString().trim() == videoUrl) return true;
                    return false;
                  }

                  // Clean local_shared_reels
                  final localReelsStrings = prefs.getStringList('local_shared_reels') ?? [];
                  final updatedLocal = localReelsStrings.where((str) {
                    try {
                      final decoded = jsonDecode(str);
                      return !isThisTarget(decoded is Map ? Map<String, dynamic>.from(decoded) : {});
                    } catch (_) {
                      return true;
                    }
                  }).toList();
                  await prefs.setStringList('local_shared_reels', updatedLocal);

                  // Clean cached_reels_json
                  final cachedReels = prefs.getString('cached_reels_json');
                  if (cachedReels != null && cachedReels.isNotEmpty) {
                    final List<dynamic> decoded = jsonDecode(cachedReels);
                    final filtered = decoded.where((item) => !isThisTarget(Map<String, dynamic>.from(item))).toList();
                    await prefs.setString('cached_reels_json', jsonEncode(filtered));
                  }

                  // Clean cached_home_feed_json
                  final cachedFeed = prefs.getString('cached_home_feed_json');
                  if (cachedFeed != null && cachedFeed.isNotEmpty) {
                    final List<dynamic> decoded = jsonDecode(cachedFeed);
                    final filtered = decoded.where((item) => !isThisTarget(Map<String, dynamic>.from(item))).toList();
                    await prefs.setString('cached_home_feed_json', jsonEncode(filtered));
                  }

                  // Clean saved_reels_json
                  final savedJson = prefs.getString('saved_reels_json');
                  if (savedJson != null && savedJson.isNotEmpty) {
                    try {
                      final List<dynamic> decoded = jsonDecode(savedJson);
                      final filtered = decoded.where((item) => !isThisTarget(Map<String, dynamic>.from(item))).toList();
                      await prefs.setString('saved_reels_json', jsonEncode(filtered));
                    } catch (_) {}
                  }

                  // Clean favourite_items_json
                  final favJson = prefs.getString('favourite_items_json');
                  if (favJson != null && favJson.isNotEmpty) {
                    try {
                      final List<dynamic> decoded = jsonDecode(favJson);
                      final filtered = decoded.where((item) => !isThisTarget(Map<String, dynamic>.from(item))).toList();
                      await prefs.setString('favourite_items_json', jsonEncode(filtered));
                    } catch (_) {}
                  }

                  // Clean all cached profile and brand feeds
                  final allKeys = prefs.getKeys();
                  for (final k in allKeys) {
                    if (k.startsWith('cached_profile_reels_') || k.startsWith('cached_profile_posts_') ||
                        k.startsWith('cached_brand_reels_') || k.startsWith('cached_brand_posts_')) {
                      final strVal = prefs.getString(k);
                      if (strVal != null && strVal.isNotEmpty) {
                        try {
                          final List<dynamic> dec = jsonDecode(strVal);
                          final fil = dec.where((item) => !isThisTarget(Map<String, dynamic>.from(item))).toList();
                          await prefs.setString(k, jsonEncode(fil));
                        } catch (_) {}
                      }
                    }
                  }

                  debugPrint("[LOCAL REMOVE]     : $idStr");
                  debugPrint("==============================================");
                } catch (e) {
                  debugPrint("Error clearing post from SharedPreferences: $e");
                }

                // Remove cached video file from disk
                if (videoUrl.isNotEmpty && videoUrl.startsWith('http')) {
                  try {
                    await ReelsCacheManager.instance.removeFile(videoUrl);
                  } catch (_) {}
                }

                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Post deleted successfully'),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.close, color: Colors.white70),
              title: const Text('Cancel', style: TextStyle(color: Colors.white70)),
              onTap: () => Navigator.pop(ctx),
            ),
          ],
        ),
      );
    },
  );
}

class FeedPostLikeButton extends StatefulWidget {
  final Map<String, dynamic> post;

  const FeedPostLikeButton({Key? key, required this.post}) : super(key: key);

  @override
  State<FeedPostLikeButton> createState() => _FeedPostLikeButtonState();
}

class _FeedPostLikeButtonState extends State<FeedPostLikeButton> {
  bool _isLiked = false;
  int _likesCount = 0;

  @override
  void initState() {
    super.initState();
    _isLiked = widget.post['isLiked'] == true;
    final rawLikes = widget.post['likes']?.toString() ?? '0';
    _likesCount = int.tryParse(rawLikes) ?? 0;
    if (_likesCount >= 6000) _likesCount = 0;
    _loadLikedState();
  }

  void _loadLikedState() async {
    final postId = widget.post['id'];
    if (postId != null) {
      final prefs = await SharedPreferences.getInstance();
      if (_likesCount == 0) {
        await prefs.remove('liked_reel_$postId');
        if (mounted) {
          setState(() {
            _isLiked = false;
          });
        }
      } else {
        final localLiked = prefs.getBool('liked_reel_$postId');
        if (localLiked != null && mounted) {
          setState(() {
            _isLiked = localLiked;
          });
        }
      }
    }
  }

  void _handleLikeTap() {
    setState(() {
      _isLiked = !_isLiked;
      if (_isLiked) {
        _likesCount++;
      } else {
        if (_likesCount > 0) _likesCount--;
      }
    });
    _syncLikeWithApi();
  }

  Future<void> _syncLikeWithApi() async {
    final postId = widget.post['id'];
    if (postId != null) {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool('liked_reel_$postId', _isLiked);

        widget.post['isLiked'] = _isLiked;
        widget.post['likes'] = _likesCount.toString();

        await FavouritesManager.toggleFavourite(widget.post, _isLiked);

        final currentUsername = prefs.getString('userName') ?? prefs.getString('username') ?? 'balt.user';
        final currentPhoto = prefs.getString('userPhoto') ?? prefs.getString('profilePhoto') ?? '';

        // Create like notification for the reel owner
        if (_isLiked) {
          final reelOwner = widget.post['username']?.toString() ?? '';
          debugPrint("LOGCAT_DEBUG: [HomeFeed_syncLikeWithApi] reelOwner='$reelOwner', currentUsername='$currentUsername'");
          if (reelOwner.isNotEmpty && reelOwner != currentUsername) {
            final reelThumb = widget.post['imageUrl']?.toString() ?? widget.post['thumbnailUrl']?.toString() ?? '';
            debugPrint("LOGCAT_DEBUG: [HomeFeed_syncLikeWithApi] Creating like notification from='$currentUsername' to='$reelOwner'");
            await NotificationStorage.createNotification(
              type: 'like',
              fromUsername: currentUsername,
              fromUserPhoto: currentPhoto,
              toUsername: reelOwner,
              message: 'liked your reel.',
              reelId: postId.toString(),
              reelThumbnail: reelThumb,
            );
            debugPrint("LOGCAT_DEBUG: [HomeFeed_syncLikeWithApi] Like notification created successfully");
          }
        }

        final token = prefs.getString('jwtToken') ?? prefs.getString('auth_token');
        final response = await http.post(
          Uri.parse('${ApiConfig.baseUrl}/user/reels/$postId/like'),
          headers: {
            if (token != null) 'Authorization': 'Bearer $token',
            'Content-Type': 'application/json',
          },
          body: jsonEncode({
            'action': _isLiked ? 'like' : 'unlike',
            'isLiked': _isLiked,
            'username': currentUsername,
            'userPhoto': currentPhoto,
            'name': currentUsername,
          }),
        );

        if (response.statusCode == 200) {
          final resData = jsonDecode(response.body);
          final serverLikes = resData['likes'] ?? resData['likesCount'];
          if (serverLikes != null) {
            final parsedServerLikes = int.tryParse(serverLikes.toString()) ?? _likesCount;
            if (mounted) {
              setState(() {
                _likesCount = parsedServerLikes;
                widget.post['likes'] = parsedServerLikes.toString();
                widget.post['isLiked'] = _isLiked;
              });
            }
          }
        }
      } catch (e) {
        debugPrint('Feed post like sync error: $e');
      }
    }
  }

  String _formatNumber(int count) {
    if (count >= 1000000) {
      return '${(count / 1000000).toStringAsFixed(1)}M';
    } else if (count >= 1000) {
      return '${(count / 1000).toStringAsFixed(1)}K';
    }
    return count.toString();
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onTap: _handleLikeTap,
          behavior: HitTestBehavior.opaque,
          child: Icon(
            _isLiked ? Icons.favorite : Icons.favorite_border,
            color: _isLiked ? Colors.redAccent : Colors.black,
            size: 28,
          ),
        ),
        const SizedBox(width: 6),
        GestureDetector(
          onTap: () {
            _showLikesAndPlaysBottomSheet(context, widget.post, _likesCount);
          },
          behavior: HitTestBehavior.opaque,
          child: Text(
            _formatNumber(_likesCount),
            style: const TextStyle(
              color: Colors.black,
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ],
    );
  }
}

void _showLikesAndPlaysBottomSheet(BuildContext context, Map<String, dynamic> reelData, int likesCount) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (context) {
      return LikesAndPlaysBottomSheet(
        reelData: reelData,
        likesCount: likesCount,
      );
    },
  );
}

class LikesAndPlaysBottomSheet extends StatefulWidget {
  final Map<String, dynamic> reelData;
  final int likesCount;

  const LikesAndPlaysBottomSheet({
    Key? key,
    required this.reelData,
    required this.likesCount,
  }) : super(key: key);

  @override
  State<LikesAndPlaysBottomSheet> createState() => _LikesAndPlaysBottomSheetState();
}

class _LikesAndPlaysBottomSheetState extends State<LikesAndPlaysBottomSheet> {
  final TextEditingController _searchController = TextEditingController();
  List<Map<String, dynamic>> _allLikers = [];
  List<Map<String, dynamic>> _filteredLikers = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _fetchLikers();
    _searchController.addListener(_onSearchChanged);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged() {
    final query = _searchController.text.toLowerCase().trim();
    setState(() {
      if (query.isEmpty) {
        _filteredLikers = List.from(_allLikers);
      } else {
        _filteredLikers = _allLikers.where((u) {
          final username = (u['username'] ?? '').toString().toLowerCase();
          final name = (u['name'] ?? '').toString().toLowerCase();
          return username.contains(query) || name.contains(query);
        }).toList();
      }
    });
  }

  Future<void> _fetchLikers() async {
    final reelId = widget.reelData['id'];
    if (reelId != null) {
      try {
        final url = '${ApiConfig.baseUrl}/user/reels/$reelId/likers';
        final response = await http.get(Uri.parse(url));
        if (response.statusCode == 200) {
          final List<dynamic> rawList = jsonDecode(response.body);
          final List<Map<String, dynamic>> list = rawList.map((item) => {
            'username': item['username'] ?? 'balt.user',
            'name': item['name'] ?? item['username'] ?? 'Balt User',
            'userPhoto': item['userPhoto'] ?? '',
          }).toList();

          if (mounted) {
            setState(() {
              _allLikers = list;
              _filteredLikers = list;
              _isLoading = false;
            });
            return;
          }
        }
      } catch (e) {
        debugPrint('Fetch likers error: $e');
      }
    }

    if (mounted) {
      setState(() {
        _allLikers = [];
        _filteredLikers = [];
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.70,
      decoration: const BoxDecoration(
        color: Color(0xFF16181B), // Dark bottom sheet background matching screenshot
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        children: [
          // 1. Top Drag Handle Bar
          const SizedBox(height: 10),
          Container(
            width: 38,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.white24,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 16),

          // 2. Title Header: "Likes and plays"
          const Text(
            'Likes and plays',
            style: TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),

          // 3. Stats Row (Heart count & Eye plays count)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.favorite_border, color: Colors.white, size: 18),
              const SizedBox(width: 6),
              Text(
                '${widget.likesCount}',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 24),
              const Icon(Icons.remove_red_eye_outlined, color: Colors.white, size: 18),
              const SizedBox(width: 6),
              Text(
                widget.reelData['views']?.toString() ?? '1',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // 4. Search Bar Input
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0),
            child: Container(
              height: 44,
              decoration: BoxDecoration(
                color: const Color(0xFF2C2F36), // Dark input background from screenshot
                borderRadius: BorderRadius.circular(10),
              ),
              child: TextField(
                controller: _searchController,
                style: const TextStyle(color: Colors.white, fontSize: 15),
                decoration: const InputDecoration(
                  hintText: 'Search',
                  hintStyle: TextStyle(color: Colors.white38, fontSize: 15),
                  prefixIcon: Icon(Icons.search, color: Colors.white38, size: 20),
                  border: InputBorder.none,
                  contentPadding: EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // 5. Likers User List (Without Follow Button!)
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: Colors.white38))
                : (_filteredLikers.isEmpty
                    ? Center(
                        child: Text(
                          _allLikers.isEmpty ? 'No likes yet' : 'No matching users',
                          style: const TextStyle(color: Colors.white38, fontSize: 14),
                        ),
                      )
                    : ListView.builder(
                        itemCount: _filteredLikers.length,
                        itemBuilder: (context, index) {
                          final user = _filteredLikers[index];
                          final username = user['username'] ?? 'balt.user';
                          final name = user['name'] ?? username;
                          final userPhoto = (user['userPhoto'] ?? '').toString();

                          return ListTile(
                            contentPadding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 4.0),
                            leading: CircleAvatar(
                              radius: 24,
                              backgroundColor: Colors.grey[800],
                              backgroundImage: userPhoto.isNotEmpty && userPhoto.startsWith('http')
                                  ? NetworkImage(userPhoto)
                                  : null,
                              child: userPhoto.isEmpty || !userPhoto.startsWith('http')
                                  ? const Icon(Icons.person, color: Colors.white70)
                                  : null,
                            ),
                            title: Text(
                              username,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                              ),
                            ),
                            subtitle: Text(
                              name,
                              style: const TextStyle(
                                color: Colors.white54,
                                fontSize: 13,
                              ),
                            ),
                            onTap: () {
                              Navigator.pop(context);
                              // Open user shop/profile detail
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (context) => BrandProfileScreen(
                                    brandName: username,
                                    brandLogo: userPhoto,
                                    bio: '',
                                    category: '',
                                    phone: '',
                                    website: '',
                                    email: '',
                                  ),
                                ),
                              );
                            },
                          );
                        },
                      )),
          ),
        ],
      ),
    );
  }
}

void _showShareBottomSheet(BuildContext context, Map<String, dynamic> reelData) {
  final reelId = reelData['id']?.toString() ?? '1';
  final username = reelData['username']?.toString() ?? 'balt.user';
  final deepLinkUrl = '${ApiConfig.baseUrl}/reel/$reelId';
  final shareMessage = 'Watch Reel by @$username on Balt App! 🎬✨\n$deepLinkUrl';

  showModalBottomSheet(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (context) {
      return Container(
        padding: const EdgeInsets.all(20.0),
        decoration: const BoxDecoration(
          color: Color(0xFF16181B), // Dark bottom sheet background
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Top Drag Handle
            Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Share to',
              style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 24),

            // Share Options Row
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                // 1. Send via Direct Chat (In-App)
                GestureDetector(
                  onTap: () async {
                    Navigator.pop(context);
                    final prefs = await SharedPreferences.getInstance();
                    final currentUsername = prefs.getString('userName') ?? prefs.getString('username') ?? 'balt.user';

                    // Pick a chat partner or open recent chat picker
                    if (!context.mounted) return;
                    showModalBottomSheet(
                      context: context,
                      backgroundColor: const Color(0xFF22252B),
                      shape: const RoundedRectangleBorder(
                        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
                      ),
                      builder: (ctx) {
                        final Set<String> selectedUsers = {};
                        bool isSending = false;

                        return StatefulBuilder(
                          builder: (ctx, setModalState) {
                            return Container(
                              padding: const EdgeInsets.all(16),
                              height: 440,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      const Text(
                                        'Send Reel via Message',
                                        style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                                      ),
                                      if (selectedUsers.isNotEmpty)
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFE9610B).withOpacity(0.2),
                                            borderRadius: BorderRadius.circular(12),
                                          ),
                                          child: Text(
                                            '${selectedUsers.length} selected',
                                            style: const TextStyle(color: Color(0xFFE9610B), fontSize: 13, fontWeight: FontWeight.bold),
                                          ),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  Expanded(
                                    child: FutureBuilder<http.Response>(
                                      future: http.get(Uri.parse('${ApiConfig.baseUrl}/auth/restaurants')),
                                      builder: (c, snapshot) {
                                        if (!snapshot.hasData) {
                                          return const Center(child: CircularProgressIndicator(color: Color(0xFFE9610B)));
                                        }
                                        List<dynamic> usersList = [];
                                        try {
                                          usersList = jsonDecode(snapshot.data!.body);
                                        } catch (_) {}

                                        if (usersList.isEmpty) {
                                          return const Center(child: Text('No users found', style: TextStyle(color: Colors.white70)));
                                        }

                                        return ListView.builder(
                                          itemCount: usersList.length,
                                          itemBuilder: (c, i) {
                                            final item = usersList[i];
                                            final targetUser = (item['username'] ?? item['name'] ?? '').toString();
                                            if (targetUser.isEmpty || targetUser == currentUsername) return const SizedBox.shrink();

                                            final isSelected = selectedUsers.contains(targetUser);

                                            return ListTile(
                                              contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                                              leading: CircleAvatar(
                                                backgroundColor: isSelected ? const Color(0xFFE9610B) : Colors.grey[700],
                                                child: Text(
                                                  targetUser[0].toUpperCase(),
                                                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                                                ),
                                              ),
                                              title: Text(
                                                targetUser,
                                                style: TextStyle(
                                                  color: isSelected ? Colors.white : Colors.white70,
                                                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                                                ),
                                              ),
                                              trailing: GestureDetector(
                                                onTap: () {
                                                  setModalState(() {
                                                    if (isSelected) {
                                                      selectedUsers.remove(targetUser);
                                                    } else {
                                                      selectedUsers.add(targetUser);
                                                    }
                                                  });
                                                },
                                                child: AnimatedContainer(
                                                  duration: const Duration(milliseconds: 200),
                                                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                                                  decoration: BoxDecoration(
                                                    color: isSelected ? const Color(0xFFE9610B) : Colors.transparent,
                                                    borderRadius: BorderRadius.circular(20),
                                                    border: Border.all(
                                                      color: const Color(0xFFE9610B),
                                                      width: 1.5,
                                                    ),
                                                  ),
                                                  child: Row(
                                                    mainAxisSize: MainAxisSize.min,
                                                    children: [
                                                      if (isSelected) ...[
                                                        const Icon(Icons.check, color: Colors.white, size: 16),
                                                        const SizedBox(width: 4),
                                                      ],
                                                      Text(
                                                        isSelected ? 'Selected' : 'Select',
                                                        style: const TextStyle(
                                                          color: Colors.white,
                                                          fontWeight: FontWeight.bold,
                                                          fontSize: 13,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                              onTap: () {
                                                setModalState(() {
                                                  if (isSelected) {
                                                    selectedUsers.remove(targetUser);
                                                  } else {
                                                    selectedUsers.add(targetUser);
                                                  }
                                                });
                                              },
                                            );
                                          },
                                        );
                                      },
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  // Send / Done Button at the bottom
                                  SizedBox(
                                    width: double.infinity,
                                    height: 50,
                                    child: ElevatedButton(
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: selectedUsers.isNotEmpty
                                            ? const Color(0xFFE9610B)
                                            : Colors.grey[800],
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(12),
                                        ),
                                      ),
                                      onPressed: (selectedUsers.isEmpty || isSending)
                                          ? null
                                          : () async {
                                              setModalState(() => isSending = true);
                                              final rawVideo = reelData['videoUrl'] ??
                                                  reelData['video_url'] ??
                                                  reelData['mediaUrl'] ??
                                                  reelData['media_url'] ??
                                                  reelData['dealVideo'] ??
                                                  reelData['video'] ??
                                                  '';
                                              final videoUrl = rawVideo.toString().isNotEmpty
                                                  ? rawVideo.toString()
                                                  : 'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/BigBuckBunny.mp4';
                                              final imageUrl = reelData['imageUrl'] ?? reelData['productImage'] ?? reelData['thumbnail'] ?? '';
                                              String caption = reelData['caption'] ?? 'Watch awesome reel!';
                                              if (caption.contains('||DEAL_DATA:')) {
                                                caption = caption.split('||DEAL_DATA:')[0].trim();
                                              }
                                              final originalAuthor = reelData['username'] ?? reelData['userName'] ?? username;
                                              final authorPhoto = reelData['userPhoto'] ?? reelData['user_photo'] ?? '';
                                              final thumbUrl = (imageUrl.toString().isNotEmpty && imageUrl.toString().startsWith('http')) ? imageUrl : videoUrl;

                                              final List<String> sentUsers = List.from(selectedUsers);
                                              try {
                                                for (final targetUser in sentUsers) {
                                                  await http.post(
                                                    Uri.parse('${ApiConfig.baseUrl}/user/chat/send'),
                                                    headers: {'Content-Type': 'application/json'},
                                                    body: jsonEncode({
                                                      'sender': currentUsername,
                                                      'receiver': targetUser,
                                                      'messageText': '🎬 Reel by @$originalAuthor: $caption\n$deepLinkUrl',
                                                      'imageUrl': thumbUrl,
                                                      'image_url': thumbUrl,
                                                      'videoUrl': videoUrl,
                                                      'video_url': videoUrl,
                                                      'authorUsername': originalAuthor,
                                                      'author_username': originalAuthor,
                                                      'authorPhoto': authorPhoto,
                                                      'author_photo': authorPhoto,
                                                      if (reelData['dealTitle'] != null) 'dealTitle': reelData['dealTitle'],
                                                      if (reelData['dealTitle'] != null) 'deal_title': reelData['dealTitle'],
                                                      if (reelData['dealDescription'] != null) 'dealDescription': reelData['dealDescription'],
                                                      if (reelData['dealDescription'] != null) 'deal_description': reelData['dealDescription'],
                                                      if (reelData['dealPrice'] != null) 'dealPrice': reelData['dealPrice'],
                                                      if (reelData['dealPrice'] != null) 'deal_price': reelData['dealPrice'],
                                                    }),
                                                  );
                                                }
                                                int currentShares = int.tryParse(reelData['shares']?.toString() ?? '0') ?? 0;
                                                currentShares += sentUsers.isNotEmpty ? sentUsers.length : 1;
                                                reelData['shares'] = currentShares.toString();

                                                Navigator.pop(ctx);
                                                if (context.mounted) {
                                                  ScaffoldMessenger.of(context).showSnackBar(
                                                    SnackBar(
                                                      content: Text(
                                                        sentUsers.length == 1
                                                            ? 'Reel sent to @${sentUsers.first}! 🚀'
                                                            : 'Reel sent to ${sentUsers.length} users! 🚀',
                                                      ),
                                                    ),
                                                  );
                                                }
                                              } catch (e) {
                                                debugPrint("Send reel chat error: $e");
                                                setModalState(() => isSending = false);
                                              }
                                            },
                                      child: isSending
                                          ? const SizedBox(
                                              width: 24,
                                              height: 24,
                                              child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                                            )
                                          : Text(
                                              selectedUsers.isEmpty
                                                  ? 'Select users to send'
                                                  : 'Send to (${selectedUsers.length}) Users',
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 16,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        );
                      },
                    );
                  },
                  child: Column(
                    children: [
                      Container(
                        width: 56,
                        height: 56,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: Color(0xFFE9610B), // Balt Orange
                        ),
                        child: const Icon(Icons.send_rounded, color: Colors.white, size: 26),
                      ),
                      const SizedBox(height: 8),
                      const Text('Direct Chat', style: TextStyle(color: Colors.white70, fontSize: 13)),
                    ],
                  ),
                ),

                // 2. WhatsApp Share
                GestureDetector(
                  onTap: () async {
                    Navigator.pop(context);
                    final encodedText = Uri.encodeComponent(shareMessage);
                    final whatsappAppUrl = Uri.parse("whatsapp://send?text=$encodedText");
                    final whatsappWebUrl = Uri.parse("https://api.whatsapp.com/send?text=$encodedText");

                    try {
                      if (await canLaunchUrl(whatsappAppUrl)) {
                        await launchUrl(whatsappAppUrl, mode: LaunchMode.externalApplication);
                      } else {
                        await launchUrl(whatsappWebUrl, mode: LaunchMode.externalApplication);
                      }
                    } catch (e) {
                      debugPrint('WhatsApp launch error: $e');
                    }
                  },
                  child: Column(
                    children: [
                      Container(
                        width: 56,
                        height: 56,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: Color(0xFF25D366), // WhatsApp Green
                        ),
                        child: const Icon(Icons.chat_bubble, color: Colors.white, size: 28),
                      ),
                      const SizedBox(height: 8),
                      const Text('WhatsApp', style: TextStyle(color: Colors.white70, fontSize: 13)),
                    ],
                  ),
                ),

                // 3. Native Share Apps...
                GestureDetector(
                  onTap: () {
                    Navigator.pop(context);
                    Share.share(shareMessage);
                  },
                  child: Column(
                    children: [
                      Container(
                        width: 56,
                        height: 56,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: Color(0xFF4F98FF), // Accent Blue
                        ),
                        child: const Icon(Icons.share, color: Colors.white, size: 28),
                      ),
                      const SizedBox(height: 8),
                      const Text('More Apps', style: TextStyle(color: Colors.white70, fontSize: 13)),
                    ],
                  ),
                ),

                // 4. Copy Link
                GestureDetector(
                  onTap: () {
                    Navigator.pop(context);
                    Clipboard.setData(ClipboardData(text: deepLinkUrl));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Deep link copied to clipboard!'),
                        duration: Duration(seconds: 2),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  },
                  child: Column(
                    children: [
                      Container(
                        width: 56,
                        height: 56,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: Color(0xFF3A3D44),
                        ),
                        child: const Icon(Icons.link, color: Colors.white, size: 28),
                      ),
                      const SizedBox(height: 8),
                      const Text('Copy Link', style: TextStyle(color: Colors.white70, fontSize: 13)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
          ],
        ),
      );
    },
  );
}

void _showCommentsBottomSheet(BuildContext context, Map<String, dynamic> reelData) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (context) {
      return ReelCommentsBottomSheet(reelData: reelData);
    },
  );
}

class ReelCommentsBottomSheet extends StatefulWidget {
  final Map<String, dynamic> reelData;

  const ReelCommentsBottomSheet({Key? key, required this.reelData}) : super(key: key);

  @override
  State<ReelCommentsBottomSheet> createState() => _ReelCommentsBottomSheetState();
}

class _ReelCommentsBottomSheetState extends State<ReelCommentsBottomSheet> {
  final TextEditingController _commentController = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  List<Map<String, dynamic>> _commentsList = [];
  bool _isLoading = true;
  int? _replyToParentId;
  String? _replyToUsername;
  String _currentUserPhoto = '';
  String _currentUsername = 'balt.user';

  @override
  void initState() {
    super.initState();
    _loadUserInfo();
    _fetchComments();
  }

  @override
  void dispose() {
    _commentController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _loadUserInfo() async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted) {
      setState(() {
        _currentUserPhoto = prefs.getString('userPhoto') ?? prefs.getString('profilePhoto') ?? '';
        _currentUsername = prefs.getString('userName') ?? prefs.getString('username') ?? 'balt.user';
      });
    }
  }

  Future<void> _fetchComments() async {
    final reelId = widget.reelData['id'];
    if (reelId != null) {
      try {
        final url = '${ApiConfig.baseUrl}/user/reels/$reelId/comments';
        final response = await http.get(Uri.parse(url));
        if (response.statusCode == 200) {
          final List<dynamic> rawList = jsonDecode(response.body);
          final List<Map<String, dynamic>> parsedList = List<Map<String, dynamic>>.from(rawList);
          if (mounted) {
            setState(() {
              _commentsList = parsedList;
              _isLoading = false;
            });
            return;
          }
        }
      } catch (e) {
        debugPrint('Fetch comments error: $e');
      }
    }

    if (mounted) {
      setState(() {
        _commentsList = [];
        _isLoading = false;
      });
    }
  }

  Future<void> _postComment(String text) async {
    if (text.trim().isEmpty) return;
    final reelId = widget.reelData['id'];
    if (reelId == null) return;

    final commentText = text.trim();
    _commentController.clear();

    // Capture reply context before clearing
    final isReply = _replyToParentId != null;
    final replyTargetUsername = _replyToUsername;

    // Optimistic UI insert
    final newTempComment = {
      'id': DateTime.now().millisecondsSinceEpoch,
      'reel_id': reelId,
      'parent_id': _replyToParentId,
      'username': _currentUsername,
      'userPhoto': _currentUserPhoto,
      'name': _currentUsername,
      'commentText': _replyToUsername != null ? '@$_replyToUsername $commentText' : commentText,
      'likes': 0,
      'isAuthor': widget.reelData['username'] == _currentUsername,
      'created_at': DateTime.now().toIso8601String(),
    };

    setState(() {
      _commentsList.add(newTempComment);
      _replyToParentId = null;
      _replyToUsername = null;
    });

    try {
      final tokenStr = await SharedPreferences.getInstance();
      final token = tokenStr.getString('jwtToken') ?? tokenStr.getString('auth_token');

      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/user/reels/$reelId/comments'),
        headers: {
          if (token != null) 'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'parent_id': newTempComment['parent_id'],
          'username': _currentUsername,
          'userPhoto': _currentUserPhoto,
          'name': _currentUsername,
          'commentText': newTempComment['commentText'],
          'isAuthor': newTempComment['isAuthor'],
        }),
      );

      if (response.statusCode == 200) {
        final resData = jsonDecode(response.body);
        final totalCount = resData['totalComments'];
        if (totalCount != null) {
          widget.reelData['comments'] = totalCount.toString();
        }
        _fetchComments();

        // Create notification for comment or reply
        final reelOwner = widget.reelData['username']?.toString() ?? '';
        final reelThumb = widget.reelData['imageUrl']?.toString() ?? widget.reelData['thumbnailUrl']?.toString() ?? '';
        debugPrint("LOGCAT_DEBUG: [_postComment] isReply=$isReply, replyTarget='$replyTargetUsername', reelOwner='$reelOwner', currentUser='$_currentUsername'");

        if (isReply && replyTargetUsername != null && replyTargetUsername != _currentUsername) {
          debugPrint("LOGCAT_DEBUG: [_postComment] Creating REPLY notification from='$_currentUsername' to='$replyTargetUsername'");
          await NotificationStorage.createNotification(
            type: 'reply',
            fromUsername: _currentUsername,
            fromUserPhoto: _currentUserPhoto,
            toUsername: replyTargetUsername,
            message: 'replied to your comment.',
            reelId: reelId.toString(),
            reelThumbnail: reelThumb,
          );
          debugPrint("LOGCAT_DEBUG: [_postComment] Reply notification created");
        } else if (!isReply && reelOwner.isNotEmpty && reelOwner != _currentUsername) {
          debugPrint("LOGCAT_DEBUG: [_postComment] Creating COMMENT notification from='$_currentUsername' to='$reelOwner'");
          await NotificationStorage.createNotification(
            type: 'comment',
            fromUsername: _currentUsername,
            fromUserPhoto: _currentUserPhoto,
            toUsername: reelOwner,
            message: 'commented on your reel.',
            reelId: reelId.toString(),
            reelThumbnail: reelThumb,
          );
          debugPrint("LOGCAT_DEBUG: [_postComment] Comment notification created");
        } else {
          debugPrint("LOGCAT_DEBUG: [_postComment] Notification skipped (same user or empty owner)");
        }
      }
    } catch (e) {
      debugPrint('LOGCAT_DEBUG: [_postComment] Post comment error: $e');
    }
  }

  Future<void> _toggleCommentLike(Map<String, dynamic> comment) async {
    final commentId = comment['id'];
    if (commentId == null) return;
    
    final isLikedLocally = comment['isLiked'] == true;
    setState(() {
      comment['isLiked'] = !isLikedLocally;
      final currentLikes = (comment['likes'] as num?)?.toInt() ?? 0;
      comment['likes'] = !isLikedLocally ? currentLikes + 1 : (currentLikes > 0 ? currentLikes - 1 : 0);
    });

    try {
      await http.post(
        Uri.parse('${ApiConfig.baseUrl}/user/comments/$commentId/like'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'action': !isLikedLocally ? 'like' : 'unlike'}),
      );
    } catch (e) {
      debugPrint('Like comment error: $e');
    }
  }

  void _onQuickEmojiTap(String emoji) {
    _commentController.text = _commentController.text + emoji;
    _commentController.selection = TextSelection.fromPosition(
      TextPosition(offset: _commentController.text.length),
    );
  }

  void _startReply(int parentId, String username) {
    setState(() {
      _replyToParentId = parentId;
      _replyToUsername = username;
    });
    _focusNode.requestFocus();
  }

  List<Map<String, dynamic>> _getTopLevelComments() {
    return _commentsList.where((c) => c['parent_id'] == null).toList();
  }

  List<Map<String, dynamic>> _getRepliesForComment(int parentId) {
    return _commentsList.where((c) => c['parent_id']?.toString() == parentId.toString()).toList();
  }

  @override
  Widget build(BuildContext context) {
    final topLevelComments = _getTopLevelComments();
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      height: MediaQuery.of(context).size.height * 0.78,
      margin: EdgeInsets.only(bottom: bottomInset),
      decoration: const BoxDecoration(
        color: Color(0xFF16181B), // Dark background matching screenshot
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        children: [
          // 1. Drag Handle
          const SizedBox(height: 10),
          Container(
            width: 38,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.white24,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 12),

          // 2. Threaded Comments List View
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: Colors.white38))
                : (topLevelComments.isEmpty
                    ? const Center(
                        child: Text(
                          'No comments yet.\nBe the first to comment!',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.white38, fontSize: 14),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                        itemCount: topLevelComments.length,
                        itemBuilder: (context, index) {
                          final parent = topLevelComments[index];
                          final parentId = parent['id'];
                          final replies = parentId != null ? _getRepliesForComment(parentId) : <Map<String, dynamic>>[];

                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Parent Comment Item
                              _buildSingleCommentTile(parent, isReply: false),

                              // Nested Replies Items
                              if (replies.isNotEmpty)
                                for (final reply in replies)
                                  Padding(
                                    padding: const EdgeInsets.only(left: 42.0),
                                    child: _buildSingleCommentTile(reply, isReply: true),
                                  ),
                              const SizedBox(height: 12),
                            ],
                          );
                        },
                      )),
          ),

          // 3. Quick Emoji Reactions Bar
          Container(
            height: 42,
            padding: const EdgeInsets.symmetric(horizontal: 16.0),
            color: const Color(0xFF16181B),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: ['❤️', '🙌', '🔥', '👏', '😢', '😍', '😮', '😂'].map((emoji) {
                return GestureDetector(
                  onTap: () => _onQuickEmojiTap(emoji),
                  child: Text(
                    emoji,
                    style: const TextStyle(fontSize: 22),
                  ),
                );
              }).toList(),
            ),
          ),

          // Replying to banner preview
          if (_replyToUsername != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 6.0),
              color: const Color(0xFF22252B),
              child: Row(
                children: [
                  Text(
                    'Replying to @$_replyToUsername',
                    style: const TextStyle(color: Color(0xFF4F98FF), fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  const Spacer(),
                  GestureDetector(
                    onTap: () {
                      setState(() {
                        _replyToParentId = null;
                        _replyToUsername = null;
                      });
                    },
                    child: const Icon(Icons.close, color: Colors.white54, size: 18),
                  ),
                ],
              ),
            ),

          // 4. Bottom Input Bar Area
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14.0, vertical: 8.0),
              color: const Color(0xFF16181B),
              child: Row(
                children: [
                  // Current User Circle Avatar
                  CircleAvatar(
                    radius: 18,
                    backgroundColor: Colors.grey[800],
                    backgroundImage: _currentUserPhoto.isNotEmpty && _currentUserPhoto.startsWith('http')
                        ? NetworkImage(_currentUserPhoto)
                        : null,
                    child: _currentUserPhoto.isEmpty || !_currentUserPhoto.startsWith('http')
                        ? const Icon(Icons.person, color: Colors.white70, size: 18)
                        : null,
                  ),
                  const SizedBox(width: 10),

                  // Pill Input Field
                  Expanded(
                    child: Container(
                      height: 44,
                      padding: const EdgeInsets.symmetric(horizontal: 14.0),
                      decoration: BoxDecoration(
                        color: const Color(0xFF2C2F36), // Input pill background from screenshot
                        borderRadius: BorderRadius.circular(22),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _commentController,
                              focusNode: _focusNode,
                              style: const TextStyle(color: Colors.white, fontSize: 14),
                              decoration: InputDecoration(
                                hintText: _replyToUsername != null ? 'Add a reply...' : 'What do you think of this?',
                                hintStyle: const TextStyle(color: Colors.white38, fontSize: 14),
                                border: InputBorder.none,
                                isDense: true,
                              ),
                              onSubmitted: (val) => _postComment(val),
                            ),
                          ),
                          const Icon(Icons.image_outlined, color: Colors.white54, size: 22),
                          const SizedBox(width: 10),
                          const Icon(Icons.sentiment_satisfied_alt, color: Colors.white54, size: 22),
                          const SizedBox(width: 6),
                          GestureDetector(
                            onTap: () => _postComment(_commentController.text),
                            child: const Icon(Icons.send_rounded, color: Color(0xFFE9610B), size: 22),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSingleCommentTile(Map<String, dynamic> comment, {required bool isReply}) {
    final commentId = comment['id'];
    final username = (comment['username'] ?? 'balt.user').toString();
    final userPhoto = (comment['userPhoto'] ?? '').toString();
    final text = (comment['commentText'] ?? '').toString();
    final isAuthor = comment['isAuthor'] == true;
    final isLiked = comment['isLiked'] == true;
    final likesCount = (comment['likes'] as num?)?.toInt() ?? 0;

    // Separate @mention prefix if present in reply
    final isMention = text.startsWith('@');
    String mentionPart = '';
    String restText = text;
    if (isMention) {
      final spaceIndex = text.indexOf(' ');
      if (spaceIndex != -1) {
        mentionPart = text.substring(0, spaceIndex);
        restText = text.substring(spaceIndex);
      } else {
        mentionPart = text;
        restText = '';
      }
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Avatar
          CircleAvatar(
            radius: isReply ? 16 : 18,
            backgroundColor: Colors.grey[800],
            backgroundImage: userPhoto.isNotEmpty && userPhoto.startsWith('http')
                ? NetworkImage(userPhoto)
                : null,
            child: userPhoto.isEmpty || !userPhoto.startsWith('http')
                ? Icon(Icons.person, color: Colors.white70, size: isReply ? 14 : 16)
                : null,
          ),
          const SizedBox(width: 10),

          // Content Column
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Username + Timestamp + Author Badge
                Row(
                  children: [
                    Text(
                      username,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(width: 6),
                    const Text(
                      '3h',
                      style: TextStyle(color: Colors.white38, fontSize: 12),
                    ),
                    if (isAuthor) ...[
                      const SizedBox(width: 6),
                      const Text(
                        '• Author',
                        style: TextStyle(color: Colors.white54, fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 3),

                // Comment Text (with soft blue @mention styling matching screenshot)
                RichText(
                  text: TextSpan(
                    style: const TextStyle(color: Colors.white, fontSize: 14, height: 1.3),
                    children: [
                      if (mentionPart.isNotEmpty)
                        TextSpan(
                          text: '$mentionPart ',
                          style: const TextStyle(color: Color(0xFF4F98FF), fontWeight: FontWeight.w600),
                        ),
                      TextSpan(text: restText),
                    ],
                  ),
                ),
                // Action Links (Reply & See translation) - Only for top-level comments
                if (!isReply) ...[
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      GestureDetector(
                        onTap: () {
                          if (commentId != null) {
                            _startReply(commentId, username);
                          }
                        },
                        child: const Text(
                          'Reply',
                          style: TextStyle(color: Colors.white54, fontSize: 12, fontWeight: FontWeight.bold),
                        ),
                      ),
                      const SizedBox(width: 16),
                      const Text(
                        'See translation',
                        style: TextStyle(color: Colors.white38, fontSize: 12),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),

          // Heart Like Button on Right
          GestureDetector(
            onTap: () => _toggleCommentLike(comment),
            child: Padding(
              padding: const EdgeInsets.only(left: 8.0, top: 4.0),
              child: Column(
                children: [
                  Icon(
                    isLiked ? Icons.favorite : Icons.favorite_border,
                    color: isLiked ? Colors.redAccent : Colors.white38,
                    size: 16,
                  ),
                  if (likesCount > 0) ...[
                    const SizedBox(height: 2),
                    Text(
                      '$likesCount',
                      style: const TextStyle(color: Colors.white38, fontSize: 11),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class FeedPostSaveButton extends StatefulWidget {
  final Map<String, dynamic> post;

  const FeedPostSaveButton({Key? key, required this.post}) : super(key: key);

  @override
  State<FeedPostSaveButton> createState() => _FeedPostSaveButtonState();
}

class _FeedPostSaveButtonState extends State<FeedPostSaveButton> {
  bool _isSaved = false;

  @override
  void initState() {
    super.initState();
    _loadSavedState();
  }

  void _loadSavedState() async {
    final postId = widget.post['id'];
    if (postId != null) {
      final prefs = await SharedPreferences.getInstance();
      final localSaved = prefs.getBool('saved_reel_$postId') == true;
      if (mounted) {
        setState(() {
          _isSaved = localSaved;
        });
      }
    }
  }

  void _handleSaveTap() async {
    final postId = widget.post['id'];
    if (postId == null) return;

    setState(() {
      _isSaved = !_isSaved;
    });

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('saved_reel_$postId', _isSaved);

      final savedJson = prefs.getString('saved_reels_json');
      List<Map<String, dynamic>> currentSaved = [];
      if (savedJson != null && savedJson.isNotEmpty) {
        try {
          final List<dynamic> decoded = jsonDecode(savedJson);
          currentSaved = List<Map<String, dynamic>>.from(decoded);
        } catch (_) {}
      }

      final existingIndex = currentSaved.indexWhere((r) => r['id'].toString() == postId.toString());
      if (_isSaved) {
        if (existingIndex < 0) {
          currentSaved.add(widget.post);
        }
      } else {
        if (existingIndex >= 0) {
          currentSaved.removeAt(existingIndex);
        }
      }
      await prefs.setString('saved_reels_json', jsonEncode(currentSaved));

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_isSaved ? 'Post saved to profile!' : 'Post removed from saved!'),
            duration: const Duration(seconds: 1),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      debugPrint('Save post error: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: _handleSaveTap,
      behavior: HitTestBehavior.opaque,
      child: Icon(
        _isSaved ? Icons.bookmark : Icons.bookmark_border,
        color: _isSaved ? const Color(0xFFE9610B) : Colors.black,
        size: 26,
      ),
    );
  }
}

class FeedPostFollowButton extends StatefulWidget {
  static final ValueNotifier<Map<String, dynamic>?> globalFollowNotifier = ValueNotifier<Map<String, dynamic>?>(null);

  final String targetUsername;
  final String? userPhoto;
  final bool isDarkTheme;

  const FeedPostFollowButton({
    Key? key,
    required this.targetUsername,
    this.userPhoto,
    this.isDarkTheme = false,
  }) : super(key: key);

  @override
  State<FeedPostFollowButton> createState() => _FeedPostFollowButtonState();
}

class _FeedPostFollowButtonState extends State<FeedPostFollowButton> {
  bool _isFollowing = false;
  bool _isMe = false;
  int? _targetUserId;

  @override
  void initState() {
    super.initState();
    _checkFollowStatus();
    FeedPostFollowButton.globalFollowNotifier.addListener(_onGlobalFollowChanged);
  }

  @override
  void dispose() {
    FeedPostFollowButton.globalFollowNotifier.removeListener(_onGlobalFollowChanged);
    super.dispose();
  }

  void _onGlobalFollowChanged() {
    final event = FeedPostFollowButton.globalFollowNotifier.value;
    if (event != null && mounted) {
      final uname = event['username']?.toString();
      final isF = event['isFollowing'] == true;
      if (uname != null && uname.trim().toLowerCase() == widget.targetUsername.trim().toLowerCase()) {
        setState(() {
          _isFollowing = isF;
        });
      }
    }
  }

  Future<void> _checkFollowStatus() async {
    final prefs = await SharedPreferences.getInstance();
    final currentUsername = prefs.getString('userName') ?? prefs.getString('username') ?? '';
    if (currentUsername.isNotEmpty && widget.targetUsername.isNotEmpty &&
        currentUsername.trim().toLowerCase() == widget.targetUsername.trim().toLowerCase()) {
      if (mounted) setState(() => _isMe = true);
      return;
    }
    final isFollowedLocally = prefs.getBool('following_${widget.targetUsername}') == true;
    if (mounted) {
      setState(() {
        _isFollowing = isFollowedLocally;
      });
    }

    try {
      final token = prefs.getString('jwtToken') ?? prefs.getString('auth_token');
      if (widget.targetUsername.isNotEmpty) {
        final userResponse = await http.get(
          Uri.parse('${ApiConfig.baseUrl}/auth/user-by-name/${Uri.encodeComponent(widget.targetUsername)}'),
        );
        if (userResponse.statusCode == 200) {
          final userData = jsonDecode(userResponse.body);
          _targetUserId = userData['id'];

          if (_targetUserId != null && token != null) {
            final statusResponse = await http.get(
              Uri.parse('${ApiConfig.baseUrl}/auth/follow-status/$_targetUserId'),
              headers: {'Authorization': 'Bearer $token'},
            );
            if (statusResponse.statusCode == 200) {
              final statusData = jsonDecode(statusResponse.body);
              final isF = (statusData['following'] == true) || isFollowedLocally;
              await prefs.setBool('following_${widget.targetUsername}', isF);
              if (mounted) {
                setState(() {
                  _isFollowing = isF;
                });
              }
            }
          }
        }
      }
    } catch (_) {}
  }

  Future<void> _toggleFollow() async {
    final newStatus = !_isFollowing;
    debugPrint("LOGCAT_DEBUG: [_toggleFollow] called, newStatus=$newStatus, targetUsername='${widget.targetUsername}'");
    setState(() {
      _isFollowing = newStatus;
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('following_${widget.targetUsername}', newStatus);

    final countKey = 'follower_count_${widget.targetUsername}';
    final currentCount = prefs.getInt(countKey) ?? 0;
    if (newStatus) {
      await prefs.setInt(countKey, currentCount + 1 > 0 ? currentCount + 1 : 1);
    } else {
      await prefs.setInt(countKey, currentCount > 0 ? currentCount - 1 : 0);
    }

    FeedPostFollowButton.globalFollowNotifier.value = {
      'username': widget.targetUsername,
      'isFollowing': newStatus,
      'userPhoto': widget.userPhoto,
    };

    // Create follow notification BEFORE the API call (so it works even if API fails)
    if (newStatus && widget.targetUsername.isNotEmpty) {
      final myUsername = prefs.getString('userName') ?? prefs.getString('username') ?? 'balt.user';
      final myPhoto = prefs.getString('userPhoto') ?? prefs.getString('profilePhoto') ?? '';
      debugPrint("LOGCAT_DEBUG: [_toggleFollow] Creating follow notification from='$myUsername' to='${widget.targetUsername}'");
      await NotificationStorage.createNotification(
        type: 'follow',
        fromUsername: myUsername,
        fromUserPhoto: myPhoto,
        toUsername: widget.targetUsername,
        message: 'started following your shop.',
      );
      debugPrint("LOGCAT_DEBUG: [_toggleFollow] Follow notification created successfully");
    } else {
      debugPrint("LOGCAT_DEBUG: [_toggleFollow] Skipped notification: newStatus=$newStatus, targetUsername='${widget.targetUsername}'");
    }

    try {
      final token = prefs.getString('jwtToken') ?? prefs.getString('auth_token');
      debugPrint("LOGCAT_DEBUG: [_toggleFollow] token=${token != null ? 'exists' : 'null'}, _targetUserId=$_targetUserId");
      if (_targetUserId == null && widget.targetUsername.isNotEmpty) {
        final userResponse = await http.get(
          Uri.parse('${ApiConfig.baseUrl}/auth/user-by-name/${Uri.encodeComponent(widget.targetUsername)}'),
        );
        if (userResponse.statusCode == 200) {
          final userData = jsonDecode(userResponse.body);
          _targetUserId = userData['id'];
        }
      }

      if (_targetUserId != null && token != null) {
        final url = newStatus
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
    } catch (e) {
      debugPrint("LOGCAT_DEBUG: [_toggleFollow] Follow toggle error: $e");
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isMe) return const SizedBox.shrink();

    final Color buttonBg = _isFollowing
        ? (widget.isDarkTheme ? Colors.white24 : const Color(0xFFEFEFEF))
        : const Color(0xFF262626);

    final Color textColor = _isFollowing
        ? (widget.isDarkTheme ? Colors.white : Colors.black)
        : Colors.white;

    return GestureDetector(
      onTap: _toggleFollow,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
        decoration: BoxDecoration(
          color: buttonBg,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          _isFollowing ? 'Following' : 'Follow',
          style: TextStyle(
            color: textColor,
            fontSize: 13,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }
}

class RotatingLocationTimeSubtitle extends StatefulWidget {
  final String location;
  final dynamic createdAt;
  final TextStyle? style;
  final bool isDarkTheme;

  const RotatingLocationTimeSubtitle({
    Key? key,
    required this.location,
    this.createdAt,
    this.style,
    this.isDarkTheme = false,
  }) : super(key: key);

  @override
  State<RotatingLocationTimeSubtitle> createState() => _RotatingLocationTimeSubtitleState();
}

class _RotatingLocationTimeSubtitleState extends State<RotatingLocationTimeSubtitle> {
  Timer? _timer;
  bool _showLocation = true;

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  @override
  void didUpdateWidget(covariant RotatingLocationTimeSubtitle oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.location != widget.location || oldWidget.createdAt != widget.createdAt) {
      _startTimer();
    }
  }

  void _startTimer() {
    _timer?.cancel();
    final timeStr = _formatRelativeTime(widget.createdAt);
    final hasLoc = widget.location.trim().isNotEmpty;
    final hasTime = timeStr.trim().isNotEmpty;

    // Only alternate if both location and time are available
    if (hasLoc && hasTime) {
      _timer = Timer.periodic(const Duration(seconds: 3), (timer) {
        if (mounted) {
          setState(() {
            _showLocation = !_showLocation;
          });
        }
      });
    } else {
      _showLocation = hasLoc;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String _formatRelativeTime(dynamic rawDate) {
    if (rawDate == null) return '';
    DateTime? dt;
    if (rawDate is DateTime) {
      dt = rawDate;
    } else if (rawDate is int) {
      dt = DateTime.fromMillisecondsSinceEpoch(rawDate);
    } else if (rawDate is String && rawDate.trim().isNotEmpty) {
      dt = DateTime.tryParse(rawDate.trim());
      if (dt == null) {
        final ms = int.tryParse(rawDate.trim());
        if (ms != null) {
          dt = DateTime.fromMillisecondsSinceEpoch(ms);
        }
      }
    }
    if (dt == null) return '';

    final now = DateTime.now();
    final diff = now.difference(dt);

    if (diff.inSeconds < 60) {
      return 'Just now';
    } else if (diff.inMinutes < 60) {
      final mins = diff.inMinutes;
      return '$mins ${mins == 1 ? "min" : "mins"} ago';
    } else if (diff.inHours < 24) {
      final hours = diff.inHours;
      return '$hours ${hours == 1 ? "hour" : "hours"} ago';
    } else if (diff.inDays < 7) {
      final days = diff.inDays;
      return '$days ${days == 1 ? "day" : "days"} ago';
    } else if (diff.inDays < 30) {
      final weeks = (diff.inDays / 7).floor();
      return '$weeks ${weeks == 1 ? "week" : "weeks"} ago';
    } else if (diff.inDays < 365) {
      final months = (diff.inDays / 30).floor();
      return '$months ${months == 1 ? "month" : "months"} ago';
    } else {
      final years = (diff.inDays / 365).floor();
      return '$years ${years == 1 ? "year" : "years"} ago';
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasLoc = widget.location.trim().isNotEmpty;
    final timeStr = _formatRelativeTime(widget.createdAt);
    final hasTime = timeStr.trim().isNotEmpty;

    if (!hasLoc && !hasTime) return const SizedBox.shrink();

    final defaultStyle = TextStyle(
      color: widget.isDarkTheme ? Colors.white70 : Colors.black54,
      fontSize: 12,
      fontWeight: FontWeight.w500,
      shadows: widget.isDarkTheme ? const [Shadow(color: Colors.black87, blurRadius: 4)] : null,
    );

    final currentText = (_showLocation && hasLoc)
        ? widget.location.trim()
        : (hasTime ? timeStr : widget.location.trim());

    final currentKey = (_showLocation && hasLoc) ? 'loc_${widget.location}' : 'time_$timeStr';

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 350),
      transitionBuilder: (child, animation) {
        return FadeTransition(
          opacity: animation,
          child: child,
        );
      },
      child: Text(
        currentText,
        key: ValueKey<String>(currentKey),
        style: widget.style ?? defaultStyle,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}

extension _HomeScreenPostBuilder on _HomeScreenState {
  bool _isDealExpired(Map<String, dynamic> dealData) {
    final expiryVal = dealData['dealExpiry'] ?? dealData['expiryDate'] ?? dealData['expiry'];
    if (expiryVal == null) return false;
    final str = expiryVal.toString().trim();
    if (str.isEmpty) return false;
    try {
      DateTime? expiryDate = DateTime.tryParse(str);
      if (expiryDate != null) {
        final now = DateTime.now();
        final todayStart = DateTime(now.year, now.month, now.day);
        final expiryDay = DateTime(expiryDate.year, expiryDate.month, expiryDate.day);
        if (todayStart.isAfter(expiryDay)) {
          return true; // Expiry date has passed
        }
      }
    } catch (_) {}
    return false;
  }

  Widget _buildDynamicFeedPost(Map<String, dynamic> post) {
    final username = post['username'] ?? post['userName'] ?? post['name'] ?? 'balt.user';
    final userPhoto = post['userPhoto'] ?? post['user_photo'] ?? post['profilePic'] ?? '';
    final location = (post['location'] ?? post['city'] ?? '1.2 miles away').toString();
    String captionText = post['caption']?.toString() ?? '';

    Map<String, dynamic> dealData = {
      'dealTitle': post['dealTitle'],
      'dealDescription': post['dealDescription'],
      'dealPrice': post['dealPrice'],
      'dealExpiry': post['dealExpiry'] ?? post['expiryDate'],
      'buyProduct': post['buyProduct'],
      'getProduct': post['getProduct'],
      'username': username,
      'userPhoto': userPhoto,
      'location': location,
    };
    if (captionText.contains('||DEAL_DATA:')) {
      try {
        final parts = captionText.split('||DEAL_DATA:');
        captionText = parts[0].trim();
        final dealJsonStr = parts[1].split('||')[0];
        final extracted = jsonDecode(dealJsonStr);
        if (extracted is Map) {
          dealData['dealTitle'] = extracted['title'];
          dealData['dealDescription'] = extracted['description'];
          dealData['dealPrice'] = extracted['price'];
          dealData['dealExpiry'] = extracted['dealExpiry'] ?? extracted['expiryDate'];
          dealData['buyProduct'] = extracted['buyProduct'];
          dealData['getProduct'] = extracted['getProduct'];
        }
      } catch (_) {}
    }

    // Automatically remove/hide deal if expiry date has passed
    if (_isDealExpired(dealData)) {
      dealData['dealTitle'] = null;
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
        // Post Header
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
          child: Row(
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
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
                          image: userPhoto.isNotEmpty && userPhoto.startsWith('http')
                              ? DecorationImage(
                                  image: CachedNetworkImageProvider(userPhoto),
                                  fit: BoxFit.cover,
                                )
                              : null,
                        ),
                      ),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          username,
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
                  ],
                ),
              ),
              const Spacer(),
              FeedPostFollowButton(targetUsername: username, userPhoto: userPhoto),
            ],
          ),
        ),

        // Post Media
        AspectRatio(
          aspectRatio: 9 / 16, // Instagram vertical video ratio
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

        if (dealData['dealTitle'] != null && dealData['dealTitle'].toString().isNotEmpty)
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
                children: const [
                  Icon(Icons.local_offer_rounded, color: Colors.white, size: 18),
                  SizedBox(width: 8),
                  Text(
                    'Claim Offer',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          ),

        // Action Buttons Row
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
          child: Row(
            children: [
              FeedPostLikeButton(post: post),
              const SizedBox(width: 16),
              GestureDetector(
                onTap: () => _showCommentsBottomSheet(context, post),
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
              SvgPicture.asset('assets/icons/seen.svg', width: 24, height: 24, colorFilter: const ColorFilter.mode(Colors.black, BlendMode.srcIn)),
              const SizedBox(width: 6),
              Text(
                post['views']?.toString() ?? '1',
                style: const TextStyle(color: Colors.black, fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(width: 16),
              GestureDetector(
                onTap: () => _showShareBottomSheet(context, post),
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
              const Spacer(),
              FeedPostSaveButton(post: post),
            ],
          ),
        ),

        // Caption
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
}

/// Central reliable check for whether a post/reel contains an actual selected music track
bool checkHasSelectedMusic(Map<String, dynamic>? data) {
  if (data == null) return false;

  final dynamic rawClips = data['audioClips'];
  if (rawClips is List && rawClips.isNotEmpty) {
    for (final c in rawClips) {
      if (c is Map) {
        final src = c['localPath']?.toString() ?? c['audioPath']?.toString() ?? c['audioUrl']?.toString();
        final vPath = data['localVideoPath']?.toString() ?? data['videoUrl']?.toString() ?? data['mediaPath']?.toString();
        if (src != null && src.trim().isNotEmpty && src.trim() != vPath?.trim()) {
          return true;
        }
      }
    }
  }

  final String? audioUrl = data['audioUrl']?.toString();
  if (audioUrl != null && audioUrl.trim().isNotEmpty && audioUrl.trim().startsWith('http')) {
    return true;
  }

  final String? audioPath = data['audioPath']?.toString();
  final String? vPath = data['localVideoPath']?.toString() ?? data['videoUrl']?.toString() ?? data['mediaPath']?.toString();
  if (audioPath != null && audioPath.trim().isNotEmpty) {
    if (vPath != null && audioPath.trim() == vPath.trim()) {
      return false;
    }
    if (File(audioPath.trim()).existsSync()) {
      return true;
    }
  }

  return false;
}

/// Central reliable volume resolvers for Video (original audio) and Music
double resolveVideoVolume(Map<String, dynamic>? data) {
  if (data == null) return 1.0;
  if (data['isMuted'] == true) return 0.0;
  final raw = data['videoVolume'] ?? data['originalAudioVolume'];
  if (raw is num) return raw.toDouble().clamp(0.0, 1.0);
  final clips = data['videoClips'];
  if (clips is List && clips.isNotEmpty && clips.first is Map) {
    final v = clips.first['volume'];
    if (v is num) return v.toDouble().clamp(0.0, 1.0);
  }
  return 1.0;
}

double resolveMusicVolume(Map<String, dynamic>? data) {
  if (data == null) return 1.0;
  final raw = data['musicVolume'] ?? data['selectedMusicVolume'] ?? data['audioVolume'];
  if (raw is num) return raw.toDouble().clamp(0.0, 1.0);
  final clips = data['audioClips'];
  if (clips is List && clips.isNotEmpty && clips.first is Map) {
    final v = clips.first['volume'];
    if (v is num) return v.toDouble().clamp(0.0, 1.0);
  }
  return 1.0;
}

int resolveImageDurationMs(Map<String, dynamic>? data) {
  if (data == null) return 7000;
  final rawDur = data['imageDurationMs'] ?? data['reelDurationMs'] ?? data['durationMs'];
  if (rawDur is num && rawDur > 0) return rawDur.toInt();
  final int trimStartMs = (data['trimStartMs'] as num?)?.toInt() ?? 0;
  final int trimEndMs = (data['trimEndMs'] as num?)?.toInt() ?? 0;
  if (trimEndMs > trimStartMs) {
    return trimEndMs - trimStartMs;
  }
  final clips = data['videoClips'];
  if (clips is List && clips.isNotEmpty && clips.first is Map) {
    final dur = clips.first['sourceDurationMs'] ?? clips.first['durationMs'];
    if (dur is num && dur > 0) return dur.toInt();
  }
  final audioClips = data['audioClips'];
  if (audioClips is List && audioClips.isNotEmpty && audioClips.first is Map) {
    final dur = audioClips.first['durationMs'];
    if (dur is num && dur > 0) return dur.toInt();
  }
  return 7000;
}

int resolveReelDurationMs(Map<String, dynamic>? data) {
  if (data == null) return 7000;
  final clips = data['videoClips'];
  if (clips is List && clips.isNotEmpty) {
    int total = 0;
    for (final c in clips) {
      if (c is Map) {
        final start = (c['trimStartMs'] as num?)?.toInt() ?? 0;
        final end = (c['trimEndMs'] as num?)?.toInt() ?? 0;
        final speed = (c['speed'] as num?)?.toDouble() ?? 1.0;
        final rawDur = (c['sourceDurationMs'] as num?)?.toInt() ?? 5000;
        final effectiveDur = (end > start) ? (end - start) : rawDur;
        total += ((effectiveDur > 0 ? effectiveDur : 1000) / (speed > 0 ? speed : 1.0)).round();
      }
    }
    if (total > 0) return total;
  }
  return resolveImageDurationMs(data);
}

int resolveMusicTrimDurationMs(Map<String, dynamic>? data) {
  if (data == null) return 7000;
  final reelDur = resolveReelDurationMs(data);
  final rawClips = data['audioClips'];
  if (rawClips is List && rawClips.isNotEmpty && rawClips.first is Map) {
    final first = rawClips.first;
    final start = (first['trimStartMs'] as num?)?.toInt() ?? 0;
    final end = (first['trimEndMs'] as num?)?.toInt() ?? 0;
    if (end > start) return (end - start).clamp(1000, reelDur);
  }
  final start = (data['trimStartMs'] as num?)?.toInt() ?? 0;
  final end = (data['trimEndMs'] as num?)?.toInt() ?? 0;
  if (end > start) return (end - start).clamp(1000, reelDur);
  final trimDur = (data['trimDurationMs'] as num?)?.toInt();
  if (trimDur != null && trimDur > 0) return trimDur.clamp(1000, reelDur);
  return reelDur;
}

bool checkIsFinalComposited(Map<String, dynamic>? data, {String? videoUrl}) {
  if (data == null) return false;
  if (data['isFinalComposited'] == true) return true;
  final String vUrl = (videoUrl != null && videoUrl.isNotEmpty)
      ? videoUrl
      : (data['videoUrl']?.toString() ?? '');

  if (vUrl.startsWith('http') && !vUrl.contains('BigBuckBunny')) return true;

  return false;
}

bool checkIsImageMedia(Map<String, dynamic>? data, {String? videoUrl}) {
  if (data == null) return false;

  final String vUrl = (videoUrl != null && videoUrl.isNotEmpty)
      ? videoUrl
      : (data['videoUrl']?.toString() ?? data['dealVideo']?.toString() ?? data['mediaUrl']?.toString() ?? data['video_url']?.toString() ?? '');
  final String localVid = data['localVideoPath']?.toString() ?? data['localPath']?.toString() ?? '';

  if (localVid.endsWith('.mp4') || localVid.endsWith('.mov') || localVid.endsWith('.mkv') || localVid.contains('final_composited_') || localVid.contains('rendered_image_')) {
    return false;
  }
  if (vUrl.endsWith('.mp4') || vUrl.endsWith('.mov') || vUrl.endsWith('.mkv') || (vUrl.startsWith('http') && !vUrl.toLowerCase().contains('.jpg') && !vUrl.toLowerCase().contains('.png') && !vUrl.toLowerCase().contains('.jpeg') && !vUrl.toLowerCase().contains('.webp') && !vUrl.contains('BigBuckBunny'))) {
    return false;
  }

  final clips = data['videoClips'];
  if (clips is List && clips.isNotEmpty) {
    if (clips.length > 1) return false;
    final bool anyVideo = clips.any((c) => c is Map && c['isVideo'] == true);
    if (anyVideo) return false;
    if (clips.first is Map && clips.first['isVideo'] == false) return true;
  }

  if (data['type'] == 'POST' || data['type'] == 'PHOTO' || data['type'] == 'IMAGE') return true;

  final String localImg = data['localImagePath']?.toString() ?? '';
  if (localImg.isNotEmpty && (data['type'] == 'POST' || data['type'] == 'PHOTO' || data['type'] == 'IMAGE')) return true;

  final img = data['mediaPath']?.toString() ?? '';
  if (img.isNotEmpty && (img.toLowerCase().endsWith('.jpg') || img.toLowerCase().endsWith('.jpeg') || img.toLowerCase().endsWith('.png') || img.toLowerCase().endsWith('.webp'))) return true;

  // If no valid video source or clips exist, but an image is present, treat as image media
  final sourceVid = resolveSourceVideo(data);
  if (sourceVid.isEmpty && (vUrl.isEmpty || !vUrl.startsWith('http'))) {
    final imgPath = resolveImagePath(data);
    if (imgPath.isNotEmpty) return true;
  }

  return false;
}

String resolveSourceVideo(Map<String, dynamic>? data) {
  if (data == null) return '';

  bool isImgPath(String p) {
    if (p.isEmpty) return false;
    final lower = p.toLowerCase().split('?').first;
    return lower.endsWith('.jpg') || lower.endsWith('.jpeg') || lower.endsWith('.png') || lower.endsWith('.webp') || lower.endsWith('.gif');
  }

  if (data['type'] == 'POST' || data['type'] == 'PHOTO' || data['type'] == 'IMAGE') return '';

  final clips = data['videoClips'];
  if (clips is List && clips.isNotEmpty) {
    final first = clips.first;
    if (first is Map) {
      if (first['isVideo'] == false) return '';
      final p = first['mediaPath']?.toString() ?? first['path']?.toString() ?? first['localPath']?.toString() ?? '';
      if (p.isNotEmpty && (File(p).existsSync() || p.startsWith('http')) && !isImgPath(p)) return p;
    }
  }
  final localVid = data['localVideoPath']?.toString() ?? '';
  if (localVid.isNotEmpty && (File(localVid).existsSync() || localVid.startsWith('http')) && !isImgPath(localVid)) return localVid;
  final localPath = data['localPath']?.toString() ?? '';
  if (localPath.isNotEmpty && (File(localPath).existsSync() || localPath.startsWith('http')) && !isImgPath(localPath)) return localPath;
  final mediaPath = data['mediaPath']?.toString() ?? '';
  if (mediaPath.isNotEmpty && (File(mediaPath).existsSync() || mediaPath.startsWith('http')) && !isImgPath(mediaPath)) return mediaPath;
  final videoUrl = data['videoUrl']?.toString() ?? data['dealVideo']?.toString() ?? data['mediaUrl']?.toString() ?? data['video_url']?.toString() ?? '';
  if (videoUrl.isNotEmpty && !isImgPath(videoUrl)) return videoUrl;
  return '';
}

String resolveImagePath(Map<String, dynamic>? data) {
  if (data == null) return '';

  bool isImageFormat(String p) {
    if (p.isEmpty) return false;
    final clean = p.startsWith('file://') ? p.replaceFirst('file://', '') : p;
    final lower = clean.toLowerCase().split('?').first;
    if (lower.endsWith('.mp4') || lower.endsWith('.mov') || lower.endsWith('.mkv') || lower.endsWith('.webm') || lower.endsWith('.avi')) {
      return false;
    }
    return true;
  }

  String checkCandidate(dynamic candidate) {
    if (candidate == null) return '';
    final str = candidate.toString().trim();
    if (str.isEmpty) return '';
    final clean = str.startsWith('file://') ? str.replaceFirst('file://', '') : str;
    if (isImageFormat(clean)) {
      if (clean.startsWith('http') || clean.startsWith('https')) return clean;
      try {
        if (File(clean).existsSync()) return clean;
      } catch (_) {}
    }
    return '';
  }

  final candidates = [
    data['localImagePath'],
    data['customCoverPath'],
    data['coverImagePath'],
    data['coverPath'],
    data['coverUrl'],
    data['imageUrl'],
    data['image'],
    data['photoUrl'],
    data['productImage'],
    data['dealImage'],
    data['mediaUrl'],
    data['mediaPath'],
    data['url'],
    data['fileUrl'],
    data['thumbnailUrl'],
    data['thumbnail'],
    data['videoUrl'],
  ];

  for (final c in candidates) {
    final res = checkCandidate(c);
    if (res.isNotEmpty) return res;
  }

  if (data['videoClips'] is List && (data['videoClips'] as List).isNotEmpty) {
    for (final clip in (data['videoClips'] as List)) {
      if (clip is Map) {
        final clipCandidates = [
          clip['localImagePath'],
          clip['customCoverPath'],
          clip['coverImagePath'],
          clip['coverPath'],
          clip['mediaPath'],
          clip['path'],
          clip['localPath'],
          clip['imagePath'],
          clip['mockUrl'],
          clip['imageUrl'],
          clip['url'],
        ];
        for (final cc in clipCandidates) {
          final res = checkCandidate(cc);
          if (res.isNotEmpty) return res;
        }
      }
    }
  }

  return '';
}

/// Single Source of Truth Audio Manager for Reels
class ReelAudioManager {
  static String? _activeReelId;
  static AudioPlayer? _activeBgPlayer;
  static List<AudioPlayer>? _activeMultiAudioPlayers;

  static String? get activeReelId => _activeReelId;

  static void setActiveReel(String reelId, {AudioPlayer? bgPlayer, List<AudioPlayer>? multiPlayers}) {
    if (_activeReelId != null && _activeReelId != reelId) {
      try {
        _activeBgPlayer?.pause();
      } catch (_) {}
      if (_activeMultiAudioPlayers != null) {
        for (final p in _activeMultiAudioPlayers!) {
          try {
            p.pause();
          } catch (_) {}
        }
      }
    }
    _activeReelId = reelId;
    _activeBgPlayer = bgPlayer;
    _activeMultiAudioPlayers = multiPlayers;
  }

  static void stopAll() {
    try {
      _activeBgPlayer?.pause();
    } catch (_) {}
    if (_activeMultiAudioPlayers != null) {
      for (final p in _activeMultiAudioPlayers!) {
        try {
          p.pause();
        } catch (_) {}
      }
    }
    _activeReelId = null;
    _activeBgPlayer = null;
    _activeMultiAudioPlayers = null;
  }

  static bool isReelActive(String reelId) {
    return _activeReelId != null && _activeReelId == reelId;
  }
}

/// Single Source of Truth Video/Audio Manager for Home Feed
class FeedVideoManager {
  static String? _activeVideoKey;
  static VideoPlayerController? _activeController;
  static AudioPlayer? _activeAudioPlayer;
  static List<AudioPlayer>? _activeMultiAudioPlayers;

  static void setActive(String key, VideoPlayerController? controller, {AudioPlayer? audioPlayer, List<AudioPlayer>? multiAudioPlayers}) {
    if (_activeVideoKey != null && _activeVideoKey != key) {
      try {
        _activeController?.pause();
        _activeAudioPlayer?.pause();
        if (_activeMultiAudioPlayers != null) {
          for (final p in _activeMultiAudioPlayers!) {
            try { p.pause(); } catch (_) {}
          }
        }
      } catch (_) {}
    }
    _activeVideoKey = key;
    _activeController = controller;
    _activeAudioPlayer = audioPlayer;
    _activeMultiAudioPlayers = multiAudioPlayers;
  }

  static void stopAll() {
    try {
      _activeController?.pause();
      _activeAudioPlayer?.pause();
      if (_activeMultiAudioPlayers != null) {
        for (final p in _activeMultiAudioPlayers!) {
          try { p.pause(); } catch (_) {}
        }
      }
    } catch (_) {}
    _activeVideoKey = null;
    _activeController = null;
    _activeAudioPlayer = null;
    _activeMultiAudioPlayers = null;
  }

  static bool isActive(String key) {
    return _activeVideoKey != null && _activeVideoKey == key;
  }
}

class ReelPlayer extends StatefulWidget {
  final Map<String, dynamic> reelData;
  final bool isFocused;
  final VoidCallback? onDelete;

  const ReelPlayer({
    super.key,
    required this.reelData,
    required this.isFocused,
    this.onDelete,
  });

  @override
  State<ReelPlayer> createState() => _ReelPlayerState();
}

class _ReelPlayerState extends State<ReelPlayer> {
  VideoPlayerController? _controller;
  AudioPlayer? _bgAudioPlayer;
  final List<AudioPlayer> _multiAudioPlayers = [];
  List<Map<String, dynamic>> _multiAudioClipsData = [];
  final Set<int> _homeAudioPlayingClips = <int>{};
  final Set<int> _homeAudioLoadingClips = <int>{};
  Timer? _imageLoopTimer;
  Timer? _imageClipTimer;
  final ValueNotifier<double> _timelineProgressNotifier = ValueNotifier<double>(0.0);
  DateTime? _imageClipStartTime;
  Timer? _imageProgressTicker;
  bool _isInitialized = false;
  bool _isSaved = false;
  bool _isLiked = false;
  int _likesCount = 0;
  bool _showHeartAnimation = false;
  bool _showPlayOverlay = false;
  bool _userPaused = false;
  List<Map<String, dynamic>> _videoClipsData = [];
  int _currentClipIndex = 0;
  bool _hideDealOverlayFor5Sec = false;
  Timer? _dealHideTimer;
  bool _isPlayingWithExternalAudio = false;
  StreamSubscription<Duration>? _audioPosSub;

  void _syncPlaybackState() {
    final reelId = widget.reelData['id']?.toString() ?? widget.key?.toString() ?? 'reel';

    if (widget.isFocused && !_userPaused && mounted) {
      // 1. Set this reel as the single global active reel
      ReelAudioManager.setActiveReel(
        reelId,
        bgPlayer: _bgAudioPlayer,
        multiPlayers: _multiAudioPlayers.isNotEmpty ? _multiAudioPlayers : null,
      );

      // 2. Play video if initialized
      if (_isInitialized && _controller != null && !_controller!.value.isPlaying) {
        _controller!.play();
      }

      // 3. Play audio ONLY if this is the active reel and external audio is active
      if (ReelAudioManager.isReelActive(reelId)) {
        if (_isPlayingWithExternalAudio) {
          if (_multiAudioPlayers.isNotEmpty) {
            final int posMs = _controller?.value.position.inMilliseconds ?? 0;
            _syncAudioTracksForHome(posMs);
          } else if (_bgAudioPlayer != null && _bgAudioPlayer!.state != PlayerState.playing) {
            try {
              debugPrint("LOGCAT_DEBUG_UPLOAD: [ReelPendingAudio] Audio PLAY");
              _bgAudioPlayer!.resume();
            } catch (_) {}
          }
        }
      }
    } else {
      // Not focused or user paused
      if (_isInitialized && _controller != null && _controller!.value.isPlaying) {
        _controller!.pause();
      }
      try {
        _bgAudioPlayer?.pause();
      } catch (_) {}
      for (final p in _multiAudioPlayers) {
        try {
          p.pause();
        } catch (_) {}
      }
      if (ReelAudioManager.isReelActive(reelId)) {
        ReelAudioManager.stopAll();
      }
    }
  }

  void _trigger5SecDealHide() {
    setState(() {
      _hideDealOverlayFor5Sec = true;
    });
    _dealHideTimer?.cancel();
    _dealHideTimer = Timer(const Duration(seconds: 5), () {
      if (mounted) {
        setState(() {
          _hideDealOverlayFor5Sec = false;
        });
      }
    });
  }

  @override
  void initState() {
    super.initState();
    _isLiked = widget.reelData['isLiked'] == true;
    final rawLikes = widget.reelData['likes']?.toString() ?? '0';
    _likesCount = int.tryParse(rawLikes) ?? 0;
    if (_likesCount >= 6000) _likesCount = 0;
    _loadLikedState();
    _loadSavedState();

    final rawClips = widget.reelData['videoClips'] as List<dynamic>?;
    if (rawClips != null && rawClips.isNotEmpty) {
      _videoClipsData = List<Map<String, dynamic>>.from(rawClips);
    }
    final bool isImage = checkIsImageMedia(widget.reelData);
    if (!isImage) {
      _initializeVideo();
    }
    _initializeAudio();
  }

  void _loadSavedState() async {
    final reelId = (widget.reelData['id'] ?? widget.reelData['serverId'] ?? widget.reelData['feedItemId'])?.toString().trim();
    if (reelId != null && reelId.isNotEmpty) {
      final prefs = await SharedPreferences.getInstance();
      bool isSaved = prefs.getBool('saved_post_$reelId') ?? false;
      if (!isSaved) {
        final savedList = prefs.getStringList('saved_posts_ids') ?? [];
        if (savedList.contains(reelId)) {
          isSaved = true;
        }
      }
      if (!isSaved) {
        final savedJson = prefs.getString('saved_reels_json');
        if (savedJson != null && savedJson.isNotEmpty) {
          try {
            final List<dynamic> decoded = jsonDecode(savedJson);
            if (decoded.any((r) => r is Map && (r['id']?.toString() == reelId || r['serverId']?.toString() == reelId || isSameFeedPost(Map<String, dynamic>.from(r), widget.reelData)))) {
              isSaved = true;
            }
          } catch (_) {}
        }
      }
      if (mounted) {
        setState(() {
          _isSaved = isSaved;
        });
      }
    }
  }

  void _handleSaveTap() {
    _toggleSave();
  }

  void _toggleSave() async {
    final reelId = (widget.reelData['id'] ?? widget.reelData['serverId'] ?? widget.reelData['feedItemId'])?.toString().trim();
    if (reelId == null || reelId.isEmpty) return;

    final bool nextState = !_isSaved;
    setState(() {
      _isSaved = nextState;
    });

    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('saved_post_$reelId', nextState);

    final savedList = prefs.getStringList('saved_posts_ids') ?? [];
    if (nextState) {
      if (!savedList.contains(reelId)) {
        savedList.add(reelId);
      }
    } else {
      savedList.remove(reelId);
    }
    await prefs.setStringList('saved_posts_ids', savedList);

    // Sync into saved_reels_json so Saved tab & SavedReelsScreen immediately reflect the saved reel
    try {
      List<Map<String, dynamic>> currentSaved = [];
      final savedJson = prefs.getString('saved_reels_json');
      if (savedJson != null && savedJson.isNotEmpty) {
        try {
          final List<dynamic> decoded = jsonDecode(savedJson);
          currentSaved = decoded.map((e) => Map<String, dynamic>.from(e as Map)).toList();
        } catch (_) {}
      }

      final existingIndex = currentSaved.indexWhere((r) =>
          r['id']?.toString() == reelId ||
          r['serverId']?.toString() == reelId ||
          isSameFeedPost(r, widget.reelData));

      if (nextState) {
        if (existingIndex < 0) {
          currentSaved.insert(0, cleanFeedItemForJson(widget.reelData));
        }
      } else {
        if (existingIndex >= 0) {
          currentSaved.removeAt(existingIndex);
        }
      }
      await prefs.setString('saved_reels_json', jsonEncode(currentSaved));

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(nextState ? 'Reel saved to bookmarks!' : 'Reel removed from bookmarks!'),
            duration: const Duration(seconds: 1),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      debugPrint('Error saving reel to saved_reels_json: $e');
    }
  }

  void _loadLikedState() async {
    final reelId = widget.reelData['id'];
    if (reelId != null) {
      final prefs = await SharedPreferences.getInstance();
      final isLiked = prefs.getBool('liked_reel_$reelId') ?? false;
      if (mounted) {
        setState(() {
          _isLiked = isLiked;
        });
      }
    }
  }

  void _handleDoubleTapLike() {
    if (!_isLiked) {
      _toggleLike();
    }
    setState(() {
      _showHeartAnimation = true;
    });
    Future.delayed(const Duration(milliseconds: 900), () {
      if (mounted) {
        setState(() {
          _showHeartAnimation = false;
        });
      }
    });
  }

  void _handleHeartTap() {
    _toggleLike();
  }

  void _toggleLike() {
    setState(() {
      _isLiked = !_isLiked;
      if (_isLiked) {
        _likesCount++;
      } else {
        if (_likesCount > 0) _likesCount--;
      }
    });
    _syncLikeWithApi();
  }

  Future<void> _syncLikeWithApi() async {
    final reelId = widget.reelData['id'];
    if (reelId != null) {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool('liked_reel_$reelId', _isLiked);

        widget.reelData['isLiked'] = _isLiked;
        widget.reelData['likes'] = _likesCount.toString();

        await FavouritesManager.toggleFavourite(widget.reelData, _isLiked);
        
        final token = prefs.getString('jwtToken') ?? prefs.getString('auth_token');
        await http.post(
          Uri.parse('${ApiConfig.baseUrl}/user/reels/$reelId/like'),
          headers: {
            if (token != null) 'Authorization': 'Bearer $token',
            'Content-Type': 'application/json',
          },
          body: jsonEncode({'action': _isLiked ? 'like' : 'unlike'}),
        );
      } catch (e) {
        debugPrint('Like sync error: $e');
      }
    }
  }

  String _formatNumber(int count) {
    if (count >= 1000000) {
      return '${(count / 1000000).toStringAsFixed(1)}M';
    } else if (count >= 1000) {
      return '${(count / 1000).toStringAsFixed(1)}K';
    }
    return count.toString();
  }

  int _resolveMusicTrimStartMs() {
    num? parseVal(dynamic v) {
      if (v is num) return v;
      if (v != null) return num.tryParse(v.toString());
      return null;
    }

    final rawClips = widget.reelData['audioClips'];
    if (rawClips is List && rawClips.isNotEmpty) {
      final first = rawClips.first;
      if (first is Map) {
        final val = parseVal(first['trimStartMs'])
            ?? parseVal(first['audioStartPosition'])
            ?? parseVal(first['audioStartMs'])
            ?? parseVal(first['startPositionMs'])
            ?? parseVal(first['trimStart']);
        if (val != null && val > 0) {
          return val > 1000 ? val.round() : (val * 1000).round();
        }
      }
    }
    final val = parseVal(widget.reelData['trimStartMs'])
        ?? parseVal(widget.reelData['audioStartPosition'])
        ?? parseVal(widget.reelData['audioStartMs'])
        ?? parseVal(widget.reelData['startPositionMs'])
        ?? parseVal(widget.reelData['trimStart']);
    if (val != null && val > 0) {
      return val > 1000 ? val.round() : (val * 1000).round();
    }
    return 0;
  }

  int _resolveMusicTrimEndMs() {
    num? parseVal(dynamic v) {
      if (v is num) return v;
      if (v != null) return num.tryParse(v.toString());
      return null;
    }

    final rawClips = widget.reelData['audioClips'];
    if (rawClips is List && rawClips.isNotEmpty) {
      final first = rawClips.first;
      if (first is Map) {
        final val = parseVal(first['trimEndMs']) ?? parseVal(first['audioEndMs']) ?? parseVal(first['trimEnd']);
        if (val != null && val > 0) {
          return val > 1000 ? val.round() : (val * 1000).round();
        }
      }
    }
    final val = parseVal(widget.reelData['trimEndMs']) ?? parseVal(widget.reelData['audioEndMs']) ?? parseVal(widget.reelData['trimEnd']);
    if (val != null && val > 0) {
      return val > 1000 ? val.round() : (val * 1000).round();
    }
    return 0;
  }

  void _initializeAudio() async {
    final bool isImage = checkIsImageMedia(widget.reelData);
    final bool isVideo = !isImage;
    final bool hasSelected = checkHasSelectedMusic(widget.reelData);
    final bool isFinalComposited = checkIsFinalComposited(widget.reelData);
    final double videoVol = resolveVideoVolume(widget.reelData);
    final double musicVol = resolveMusicVolume(widget.reelData);
    final int imageDurationMs = resolveImageDurationMs(widget.reelData);
    final int musicStartMs = _resolveMusicTrimStartMs();
    final int musicDurationMs = resolveMusicTrimDurationMs(widget.reelData);
    final int musicStopAtMs = musicStartMs + musicDurationMs;
    final bool isPost = widget.reelData['type'] == 'POST';
    final screenTag = isPost ? "HOME" : "REELS";

    debugPrint('[MusicTrim] SCREEN = $screenTag');
    debugPrint('[MusicTrim] MODE = ${isFinalComposited ? "FINAL" : (hasSelected ? "PENDING" : "ORIGINAL_ONLY")}');
    debugPrint('[MusicTrim] postId = ${widget.reelData['id']}');
    debugPrint('[MusicTrim] isVideo = $isVideo');
    debugPrint('[MusicTrim] hasSelected = $hasSelected');
    debugPrint('[MusicTrim] isFinalComposited = $isFinalComposited');
    debugPrint('[MusicTrim] isFocused = ${widget.isFocused}');
    debugPrint('[MusicTrim] userPaused = $_userPaused');
    debugPrint('[MusicTrim] videoVolume = $videoVol');
    debugPrint('[MusicTrim] musicVolume = $musicVol');
    debugPrint('[MusicTrim] musicStartMs = $musicStartMs');
    debugPrint('[MusicTrim] musicDurationMs = $musicDurationMs');
    debugPrint('[MusicTrim] localVideoPath = ${widget.reelData['localVideoPath']}');
    debugPrint('[MusicTrim] videoUrl = ${widget.reelData['videoUrl']}');

    if (isImage && hasSelected && !isFinalComposited) {
      final imagePath = resolveImagePath(widget.reelData);
      final bool imageExists = imagePath.isNotEmpty && (File(imagePath).existsSync() || imagePath.startsWith('http'));
      debugPrint("LOGCAT_DEBUG_UPLOAD: [ImagePending] SCREEN = REELS");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [ImagePending] isImage = true");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [ImagePending] hasSelectedMusic = true");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [ImagePending] isFinalComposited = false");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [ImagePending] imagePath = $imagePath");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [ImagePending] imageExists = $imageExists");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [ImagePending] trimStartMs = $musicStartMs");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [ImagePending] musicVolume = $musicVol");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [ImagePending] displayingPendingImage = true");

      _isPlayingWithExternalAudio = true;
      _setupExternalAudioPlayerForImage(musicStartMs, imageDurationMs, musicVol);
    } else if (isVideo && hasSelected && !isFinalComposited) {
      final String sourcePath = resolveSourceVideo(widget.reelData);
      final bool sourceExists = sourcePath.isNotEmpty && (File(sourcePath).existsSync() || sourcePath.startsWith('http'));

      debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicTrace] REELS_PENDING");
      debugPrint("LOGCAT_DEBUG_UPLOAD: postId = ${widget.reelData['id']}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: hasSelectedMusic = true");
      debugPrint("LOGCAT_DEBUG_UPLOAD: sourcePath = $sourcePath");
      debugPrint("LOGCAT_DEBUG_UPLOAD: sourceExists = $sourceExists");

      debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicTrace]");
      debugPrint("LOGCAT_DEBUG_UPLOAD: STAGE = REELS_PENDING");
      debugPrint("LOGCAT_DEBUG_UPLOAD: postId = ${widget.reelData['id']}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: isVideo = true");
      debugPrint("LOGCAT_DEBUG_UPLOAD: hasSelectedMusic = true");
      debugPrint("LOGCAT_DEBUG_UPLOAD: videoPath = $sourcePath");
      debugPrint("LOGCAT_DEBUG_UPLOAD: videoExists = $sourceExists");
      debugPrint("LOGCAT_DEBUG_UPLOAD: videoUrl = ${widget.reelData['videoUrl']}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: audioUrl = ${widget.reelData['audioUrl'] ?? widget.reelData['audioPath']}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: audioPath = ${widget.reelData['audioPath'] ?? widget.reelData['audioUrl']}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: audioExists = ${(widget.reelData['audioPath'] != null && File(widget.reelData['audioPath'].toString()).existsSync()) || (widget.reelData['audioUrl'] != null && widget.reelData['audioUrl'].toString().isNotEmpty)}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: trimStartMs = $musicStartMs");
      debugPrint("LOGCAT_DEBUG_UPLOAD: trimDurationMs = $musicDurationMs");
      debugPrint("LOGCAT_DEBUG_UPLOAD: videoVolume = $videoVol");
      debugPrint("LOGCAT_DEBUG_UPLOAD: musicVolume = $musicVol");
      debugPrint("LOGCAT_DEBUG_UPLOAD: isFinalComposited = false");

      debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicSource] REELS_PENDING");
      debugPrint("LOGCAT_DEBUG_UPLOAD: postId = ${widget.reelData['id']}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: sourcePath = $sourcePath");
      debugPrint("LOGCAT_DEBUG_UPLOAD: sourceExists = $sourceExists");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicState] REELS");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicState] postId = ${widget.reelData['id']}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicState]");
      debugPrint("LOGCAT_DEBUG_UPLOAD: --------------------------------");
      debugPrint("LOGCAT_DEBUG_UPLOAD: postId = ${widget.reelData['id']}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: isVideo = true");
      debugPrint("LOGCAT_DEBUG_UPLOAD: hasSelectedMusic = true");
      debugPrint("LOGCAT_DEBUG_UPLOAD: isFinalComposited = false");
      debugPrint("LOGCAT_DEBUG_UPLOAD: sourcePath = $sourcePath");
      debugPrint("LOGCAT_DEBUG_UPLOAD: sourceExists = $sourceExists");
      debugPrint("LOGCAT_DEBUG_UPLOAD: videoUrl = ${widget.reelData['videoUrl']}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: audioUrl = ${widget.reelData['audioUrl'] ?? widget.reelData['audioPath']}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: trimStartMs = $musicStartMs");
      debugPrint("LOGCAT_DEBUG_UPLOAD: trimDurationMs = $musicDurationMs");
      debugPrint("LOGCAT_DEBUG_UPLOAD: videoVolume = $videoVol");
      debugPrint("LOGCAT_DEBUG_UPLOAD: musicVolume = $musicVol");
      debugPrint("LOGCAT_DEBUG_UPLOAD: --------------------------------");

      debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicPending] REELS");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicPending] videoVolume = $videoVol");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicPending] musicVolume = $musicVol");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicPending] trimStartMs = $musicStartMs");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicPending] trimDurationMs = $musicDurationMs");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicPending] musicStopAtMs = $musicStopAtMs");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicPending] SCREEN = REELS");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicPending] isVideo = true");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicPending] hasSelectedMusic = true");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicPending] isFinalComposited = false");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicPending] sourcePath = $sourcePath");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicPending] sourceExists = $sourceExists");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicPending] displayingSourceVideo = $sourceExists");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoAudioSync] REELS_PENDING");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoAudioSync] videoVolume = $videoVol");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoAudioSync] musicVolume = $musicVol");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoAudioSync] originalVideoAudio = ${videoVol > 0 ? 'ENABLED' : 'DISABLED'}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoAudioSync] hasVideoAudioTrack = true");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [VolumeSync] REELS_PENDING");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [VolumeSync] videoVolume = $videoVol");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [VolumeSync] musicVolume = $musicVol");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusic] SCREEN = REELS");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusic] MODE = PENDING");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusic] videoVolume = $videoVol");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusic] externalMusic = true");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusic] trimStartMs = $musicStartMs");

      _isPlayingWithExternalAudio = true;
      _setupExternalAudioPlayer();
    } else if (!hasSelected) {
      if (isVideo) {
        debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusic] SCREEN = REELS");
        debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusic] MODE = ORIGINAL_ONLY");
        debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusic] videoVolume = $videoVol");
        debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusic] externalMusic = false");
      }
      _isPlayingWithExternalAudio = false;
      _bgAudioPlayer?.stop();
      _bgAudioPlayer?.dispose();
      _bgAudioPlayer = null;
      _imageLoopTimer?.cancel();
      _imageLoopTimer = null;
    } else if (isFinalComposited) {
      debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicTrace] REELS_FINAL");
      debugPrint("LOGCAT_DEBUG_UPLOAD: postId = ${widget.reelData['id']}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: hasSelectedMusic = $hasSelected");
      debugPrint("LOGCAT_DEBUG_UPLOAD: videoUrl = ${widget.reelData['videoUrl']}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: isFinalComposited = true");

      debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicTrace]");
      debugPrint("LOGCAT_DEBUG_UPLOAD: STAGE = REELS_FINAL");
      debugPrint("LOGCAT_DEBUG_UPLOAD: postId = ${widget.reelData['id']}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: isVideo = true");
      debugPrint("LOGCAT_DEBUG_UPLOAD: hasSelectedMusic = $hasSelected");
      debugPrint("LOGCAT_DEBUG_UPLOAD: videoPath = ${widget.reelData['localVideoPath'] ?? widget.reelData['mediaPath']}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: videoExists = ${widget.reelData['localVideoPath'] != null && File(widget.reelData['localVideoPath'].toString()).existsSync()}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: videoUrl = ${widget.reelData['videoUrl']}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: audioUrl = ${widget.reelData['audioUrl'] ?? widget.reelData['audioPath']}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: audioPath = ${widget.reelData['audioPath'] ?? widget.reelData['audioUrl']}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: audioExists = true");
      debugPrint("LOGCAT_DEBUG_UPLOAD: trimStartMs = $musicStartMs");
      debugPrint("LOGCAT_DEBUG_UPLOAD: trimDurationMs = $musicDurationMs");
      debugPrint("LOGCAT_DEBUG_UPLOAD: videoVolume = $videoVol");
      debugPrint("LOGCAT_DEBUG_UPLOAD: musicVolume = $musicVol");
      debugPrint("LOGCAT_DEBUG_UPLOAD: isFinalComposited = true");

      debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicFinal] REELS");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicFinal] postId = ${widget.reelData['id']}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicFinal] videoUrl = ${widget.reelData['videoUrl']}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicFinal] isFinalComposited = true");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicState] REELS_FINAL");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicState] postId = ${widget.reelData['id']}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicState]");
      debugPrint("LOGCAT_DEBUG_UPLOAD: --------------------------------");
      debugPrint("LOGCAT_DEBUG_UPLOAD: postId = ${widget.reelData['id']}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: isVideo = true");
      debugPrint("LOGCAT_DEBUG_UPLOAD: hasSelectedMusic = $hasSelected");
      debugPrint("LOGCAT_DEBUG_UPLOAD: isFinalComposited = true");
      debugPrint("LOGCAT_DEBUG_UPLOAD: sourcePath = ${widget.reelData['mediaPath']}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: sourceExists = ${widget.reelData['mediaPath'] != null && File(widget.reelData['mediaPath'].toString()).existsSync()}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: videoUrl = ${widget.reelData['videoUrl']}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: audioUrl = ${widget.reelData['audioUrl'] ?? widget.reelData['audioPath']}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: trimStartMs = $musicStartMs");
      debugPrint("LOGCAT_DEBUG_UPLOAD: trimDurationMs = $musicDurationMs");
      debugPrint("LOGCAT_DEBUG_UPLOAD: videoVolume = $videoVol");
      debugPrint("LOGCAT_DEBUG_UPLOAD: musicVolume = $musicVol");
      debugPrint("LOGCAT_DEBUG_UPLOAD: --------------------------------");

      debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusic] MODE = FINAL");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusic] externalAudioPlayer = disposed");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusic] embeddedMixedAudio = true");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusic] videoVolume = $videoVol");

      _isPlayingWithExternalAudio = false;
      _bgAudioPlayer?.stop();
      _bgAudioPlayer?.dispose();
      _bgAudioPlayer = null;
      _imageLoopTimer?.cancel();
      _imageLoopTimer = null;
    }
  }

  Future<void> _setupExternalAudioPlayerForImage(int musicStartMs, int imageDurationMs, double musicVol) async {
    try {
      final player = AudioPlayer();
      await player.setAudioContext(AudioContext(
        android: const AudioContextAndroid(
          contentType: AndroidContentType.music,
          usageType: AndroidUsageType.media,
          audioFocus: AndroidAudioFocus.none,
        ),
        iOS: AudioContextIOS(
          category: AVAudioSessionCategory.ambient,
          options: const {},
        ),
      ));

      String? soundSource;
      final rawClips = widget.reelData['audioClips'];
      if (rawClips is List && rawClips.isNotEmpty) {
        final first = rawClips.first;
        if (first is Map) {
          soundSource = first['localPath']?.toString() ?? first['audioPath']?.toString() ?? first['audioUrl']?.toString();
        }
      }
      soundSource ??= widget.reelData['audioPath']?.toString() ?? widget.reelData['audioUrl']?.toString();

      if (soundSource != null && soundSource.trim().isNotEmpty) {
        final src = soundSource.trim();
        Source source;
        if (src.startsWith('http')) {
          final cached = await AudioCacheManager.instance.getCachedFilePath(src);
          if (cached != null && File(cached).existsSync() && File(cached).lengthSync() > 1000) {
            source = DeviceFileSource(cached);
          } else {
            source = UrlSource(src);
            AudioCacheManager.instance.preCacheTrack(src).catchError((_) {});
          }
        } else if (File(src).existsSync()) {
          source = DeviceFileSource(src);
        } else {
          source = UrlSource(src);
        }

        await player.setSource(source);
        await player.setVolume(musicVol);
        await player.setReleaseMode(ReleaseMode.stop);
        await player.seek(Duration(milliseconds: musicStartMs));

        if (mounted) {
          _bgAudioPlayer = player;
          _isPlayingWithExternalAudio = true;
          _startImageLoopTimer(imageDurationMs, musicStartMs);
          final reelId = widget.reelData['id']?.toString() ?? widget.key?.toString() ?? 'reel';
          if (widget.isFocused && !_userPaused) {
            ReelAudioManager.setActiveReel(reelId, bgPlayer: player);
            await player.resume();
            _syncPlaybackState();
          }
        }
      }
    } catch (e) {
      debugPrint("LOGCAT_DEBUG_UPLOAD: [ImageMusic] Audio init error: $e");
    }
  }

  void _startImageLoopTimer(int durationMs, int musicStartMs) {
    _imageLoopTimer?.cancel();
    _imageLoopTimer = Timer.periodic(Duration(milliseconds: durationMs), (timer) {
      if (!mounted || _userPaused || !widget.isFocused || _bgAudioPlayer == null) return;
      _bgAudioPlayer!.seek(Duration(milliseconds: musicStartMs)).then((_) {
        if (mounted && !_userPaused && widget.isFocused && _bgAudioPlayer != null) {
          _bgAudioPlayer!.resume().catchError((_) {});
        }
      }).catchError((_) {});
    });
  }

  bool _isHomeAudioReady = false;

  void _syncAudioTracksForHome(int posMs) {
    if (!_isHomeAudioReady || _multiAudioPlayers.isEmpty || _multiAudioClipsData.isEmpty) return;
    final totalReelMs = resolveReelDurationMs(widget.reelData);
    final bool isPost = widget.reelData['type'] == 'POST';
    final screenTag = isPost ? "HOME" : "REELS";

    for (int i = 0; i < _multiAudioPlayers.length && i < _multiAudioClipsData.length; i++) {
      final p = _multiAudioPlayers[i];
      final ac = _multiAudioClipsData[i];

      final int startTimeMs = (ac['startTimeMs'] as num?)?.toInt() ?? 0;
      final int durationMs = (ac['durationMs'] as num?)?.toInt() ?? totalReelMs;
      final int trimStartMs = (ac['trimStartMs'] as num?)?.toInt() ?? 0;
      final int endTimeMs = startTimeMs + durationMs;

      final bool inRange = posMs >= startTimeMs && posMs < endTimeMs;

      if (inRange && widget.isFocused && !_userPaused) {
        if (_homeAudioLoadingClips.contains(i)) continue;

        if (!_homeAudioPlayingClips.contains(i)) {
          _homeAudioLoadingClips.add(i);
          _homeAudioPlayingClips.add(i);

          final int elapsedInClip = posMs - startTimeMs;
          final int targetSourceMs = trimStartMs + elapsedInClip;

          debugPrint('[MusicTrim] SCREEN = $screenTag | Starting audio clip #$i at timeline ${posMs}ms (source seek: ${targetSourceMs}ms)');
          p.seek(Duration(milliseconds: targetSourceMs)).then((_) {
            _homeAudioLoadingClips.remove(i);
            if (widget.isFocused && !_userPaused && mounted && _homeAudioPlayingClips.contains(i)) {
              p.resume().catchError((_) {});
            }
          }).catchError((_) {
            _homeAudioLoadingClips.remove(i);
            _homeAudioPlayingClips.remove(i);
          });
        }
      } else {
        if (_homeAudioPlayingClips.contains(i) || _homeAudioLoadingClips.contains(i)) {
          _homeAudioPlayingClips.remove(i);
          _homeAudioLoadingClips.remove(i);
          p.pause().catchError((_) {});
        }
      }
    }
  }

  Future<void> _setupExternalAudioPlayer() async {
    _isHomeAudioReady = false;
    final int musicStartMs = _resolveMusicTrimStartMs();
    final int musicDurationMs = resolveMusicTrimDurationMs(widget.reelData);
    final int musicStopAtMs = musicStartMs + musicDurationMs;
    final double musicVol = resolveMusicVolume(widget.reelData);
    final bool isPost = widget.reelData['type'] == 'POST';
    final screenTag = isPost ? "HOME" : "REELS";

    debugPrint('[MusicTrim] SCREEN = $screenTag');
    debugPrint('[MusicTrim] MODE = PENDING');
    debugPrint('[MusicTrim] videoPosition = 0');
    debugPrint('[MusicTrim] musicPosition = $musicStartMs');
    debugPrint('[MusicTrim] musicVolume = $musicVol');
    debugPrint('[MusicTrim] ${isPost ? "homePendingStartMs" : "reelsPendingStartMs"} = $musicStartMs');

    final rawClips = widget.reelData['audioClips'];
    if (rawClips is List && rawClips.isNotEmpty) {
      _multiAudioClipsData = List<Map<String, dynamic>>.from(rawClips);
      for (final p in _multiAudioPlayers) {
        p.stop().catchError((_) {});
        p.dispose().catchError((_) {});
      }
      _multiAudioPlayers.clear();
      _homeAudioPlayingClips.clear();
      _homeAudioLoadingClips.clear();

      debugPrint('[MusicTrim] SCREEN = $screenTag | Found ${_multiAudioClipsData.length} multi-audio clips');

      for (int i = 0; i < _multiAudioClipsData.length; i++) {
        final ac = _multiAudioClipsData[i];
        final player = AudioPlayer();
        player.setAudioContext(AudioContext(
          android: const AudioContextAndroid(
            contentType: AndroidContentType.music,
            usageType: AndroidUsageType.media,
            audioFocus: AndroidAudioFocus.none,
          ),
          iOS: AudioContextIOS(
            category: AVAudioSessionCategory.ambient,
            options: const {},
          ),
        )).catchError((_) {});
        _multiAudioPlayers.add(player);

        final String? soundSource = ac['localPath']?.toString() ?? ac['audioPath']?.toString() ?? ac['audioUrl']?.toString();
        if (soundSource != null && soundSource.trim().isNotEmpty) {
          final src = soundSource.trim();
          Source source;
          if (src.startsWith('http')) {
            final cached = await AudioCacheManager.instance.getCachedFilePath(src);
            if (cached != null && File(cached).existsSync() && File(cached).lengthSync() > 1000) {
              source = DeviceFileSource(cached);
            } else {
              source = UrlSource(src);
              AudioCacheManager.instance.preCacheTrack(src).catchError((_) {});
            }
          } else if (File(src).existsSync()) {
            source = DeviceFileSource(src);
          } else {
            source = UrlSource(src);
          }

          await player.setSource(source);
          final double vol = (ac['volume'] as num?)?.toDouble() ?? musicVol;
          await player.setVolume(vol);
          await player.setReleaseMode(ReleaseMode.stop);
          final int trimStart = (ac['trimStartMs'] as num?)?.toInt() ?? 0;
          final int startTime = (ac['startTimeMs'] as num?)?.toInt() ?? 0;
          final int durMs = (ac['durationMs'] as num?)?.toInt() ?? 0;
          debugPrint('[MusicTrim] SCREEN = $screenTag | Clip #$i: "${ac['audioName'] ?? 'Audio'}" | Timeline: ${startTime}ms - ${startTime + durMs}ms (${durMs}ms) | SourceTrim: ${trimStart}ms');
          if (trimStart > 0) {
            await player.seek(Duration(milliseconds: trimStart));
          }
          if (startTime == 0 && widget.isFocused && !_userPaused) {
            _homeAudioPlayingClips.add(i);
            await player.resume();
          }
        }
      }

      if (mounted) {
        _isHomeAudioReady = true;
        _isPlayingWithExternalAudio = true;
        final reelId = widget.reelData['id']?.toString() ?? widget.key?.toString() ?? 'reel';
        if (widget.isFocused && !_userPaused) {
          ReelAudioManager.setActiveReel(reelId, multiPlayers: _multiAudioPlayers);
          if (_isInitialized && _controller != null && !_controller!.value.isPlaying) {
            _controller!.play();
          }
          _syncPlaybackState();
        }
      }
      return;
    }

    try {
      final player = AudioPlayer();
      player.setAudioContext(AudioContext(
        android: const AudioContextAndroid(
          contentType: AndroidContentType.music,
          usageType: AndroidUsageType.media,
          audioFocus: AndroidAudioFocus.none,
        ),
        iOS: AudioContextIOS(
          category: AVAudioSessionCategory.ambient,
          options: const {},
        ),
      )).catchError((_) {});

      String? soundSource;
      if (rawClips is List && rawClips.isNotEmpty) {
        final first = rawClips.first;
        if (first is Map) {
          soundSource = first['localPath']?.toString() ?? first['audioPath']?.toString() ?? first['audioUrl']?.toString();
        }
      }
      soundSource ??= widget.reelData['audioPath']?.toString() ?? widget.reelData['audioUrl']?.toString();

      if (soundSource != null && soundSource.trim().isNotEmpty) {
        final src = soundSource.trim();
        Source source;
        if (src.startsWith('http')) {
          final cached = await AudioCacheManager.instance.getCachedFilePath(src);
          if (cached != null && File(cached).existsSync() && File(cached).lengthSync() > 1000) {
            source = DeviceFileSource(cached);
          } else {
            source = UrlSource(src);
            AudioCacheManager.instance.preCacheTrack(src).catchError((_) {});
          }
        } else if (File(src).existsSync()) {
          source = DeviceFileSource(src);
        } else {
          source = UrlSource(src);
        }

        await player.setSource(source);
        debugPrint("LOGCAT_DEBUG_UPLOAD: [ReelMusicTrim] Audio source loaded");
        await player.setVolume(musicVol);
        await player.setReleaseMode(ReleaseMode.stop);

        debugPrint("LOGCAT_DEBUG_UPLOAD: [ReelMusicTrim] Seeking audio to ${musicStartMs}ms");
        await player.seek(Duration(milliseconds: musicStartMs));

        final currentPos = await player.getCurrentPosition();
        debugPrint("LOGCAT_DEBUG_UPLOAD: [ReelMusicTrim] Audio position after seek = ${currentPos?.inMilliseconds ?? musicStartMs}ms");

        if (mounted) {
          _bgAudioPlayer = player;
          _isPlayingWithExternalAudio = true;
          final reelId = widget.reelData['id']?.toString() ?? widget.key?.toString() ?? 'reel';
          if (widget.isFocused && !_userPaused) {
            ReelAudioManager.setActiveReel(reelId, bgPlayer: player);
            debugPrint("LOGCAT_DEBUG_UPLOAD: [ReelMusicTrim] Starting video");
            if (_isInitialized && _controller != null && !_controller!.value.isPlaying) {
              _controller!.play();
            }
            debugPrint("LOGCAT_DEBUG_UPLOAD: [ReelMusicTrim] Starting external music");
            await player.resume();
            _syncPlaybackState();
          }
        }
      }
    } catch (e) {
      debugPrint("LOGCAT_DEBUG_UPLOAD: [ReelMusicTrim] Audio init error: $e");
    }
  }

  int _calculateReelTimelinePositionMs() {
    if (_videoClipsData.length <= 1) {
      return _controller?.value.position.inMilliseconds ?? 0;
    }
    int cumulativeMs = 0;
    for (int i = 0; i < _currentClipIndex && i < _videoClipsData.length; i++) {
      final c = _videoClipsData[i];
      final int trimStart = (c['trimStartMs'] as num?)?.toInt() ?? 0;
      final int trimEnd = (c['trimEndMs'] as num?)?.toInt() ?? ((c['sourceDurationMs'] as num?)?.toInt() ?? 5000);
      final double speed = (c['speed'] as num?)?.toDouble() ?? 1.0;
      final int rawDur = (trimEnd > trimStart) ? (trimEnd - trimStart) : 5000;
      final int durMs = ((rawDur > 0 ? rawDur : 5000) / (speed > 0 ? speed : 1.0)).round();
      cumulativeMs += durMs;
    }
    final clip = _videoClipsData.isNotEmpty && _currentClipIndex < _videoClipsData.length
        ? _videoClipsData[_currentClipIndex]
        : null;
    final int videoTrimStartMs = (clip?['trimStartMs'] as num?)?.toInt() ?? 0;
    final int clipPos = (_controller?.value.position.inMilliseconds ?? 0) - videoTrimStartMs;
    return cumulativeMs + (clipPos > 0 ? clipPos : 0);
  }

  Future<void> _initializeVideo() async {
    final localVid = widget.reelData['localVideoPath']?.toString() ?? '';
    final bool hasLocalFile = localVid.isNotEmpty &&
        !localVid.startsWith('http') &&
        File(localVid).existsSync() &&
        File(localVid).lengthSync() > 1000;

    String rawPath = '';
    if (hasLocalFile && _videoClipsData.length <= 1) {
      rawPath = localVid;
    } else if (_videoClipsData.length > 1 && !checkIsFinalComposited(widget.reelData)) {
      await _loadClipAtIndex(_currentClipIndex);
      return;
    } else {
      rawPath = resolveSourceVideo(widget.reelData);
      if (rawPath.isEmpty) {
        rawPath = (widget.reelData['videoUrl'] ??
            widget.reelData['video_url'] ??
            widget.reelData['mediaUrl'] ??
            widget.reelData['video'] ??
            '').toString();
      }
    }

    if (rawPath.isNotEmpty) {
      await _loadVideoFromUrlOrPath(rawPath, null);
    } else if (_videoClipsData.isNotEmpty) {
      await _loadClipAtIndex(_currentClipIndex);
    } else {
      if (mounted) {
        setState(() {
          _isInitialized = true;
        });
      }
    }
  }

  Future<void> _loadClipAtIndex(int index) async {
    if (index < 0 || index >= _videoClipsData.length) return;
    _currentClipIndex = index;
    final clip = _videoClipsData[index];
    final path = (clip['mediaPath'] ??
        clip['path'] ??
        clip['localPath'] ??
        clip['imagePath'] ??
        clip['localImagePath'] ??
        clip['mockUrl'] ??
        clip['videoUrl'] ??
        clip['video_url'] ??
        clip['mediaUrl'] ??
        widget.reelData['videoUrl'] ??
        widget.reelData['video_url'] ??
        widget.reelData['mediaUrl'] ??
        '').toString();

    final bool isFinal = checkIsFinalComposited(widget.reelData);
    final String cleanPath = path.startsWith('file://') ? path.replaceFirst('file://', '') : path;
    final bool isClipImage = !isFinal && (
        (clip['isVideo'] == false) ||
        cleanPath.toLowerCase().endsWith('.jpg') ||
        cleanPath.toLowerCase().endsWith('.jpeg') ||
        cleanPath.toLowerCase().endsWith('.png') ||
        cleanPath.toLowerCase().endsWith('.webp')
    );

    if (isClipImage) {
      _imageClipTimer?.cancel();
      _controller?.removeListener(_videoListener);
      _controller?.pause();
      _controller?.dispose();
      _controller = null;

      final int trimStart = (clip['trimStartMs'] as num?)?.toInt() ?? 0;
      final int trimEnd = (clip['trimEndMs'] as num?)?.toInt() ?? ((clip['sourceDurationMs'] as num?)?.toInt() ?? 5000);
      final double speed = (clip['speed'] as num?)?.toDouble() ?? 1.0;
      final int rawDur = (trimEnd > trimStart) ? (trimEnd - trimStart) : 5000;
      final int durMs = ((rawDur > 0 ? rawDur : 5000) / (speed > 0 ? speed : 1.0)).round();

      if (mounted) {
        setState(() {
          _isInitialized = true;
        });
      }

      if (_isPlayingWithExternalAudio && _bgAudioPlayer != null && widget.isFocused && !_userPaused) {
        _bgAudioPlayer!.resume();
        _syncPlaybackState();
      }

      _imageClipStartTime = DateTime.now();
      _imageProgressTicker?.cancel();
      _imageProgressTicker = Timer.periodic(const Duration(milliseconds: 30), (_) {
        if (!mounted || _currentClipIndex >= _videoClipsData.length) return;
        _updateTimelineProgress();
      });

      _imageClipTimer = Timer(Duration(milliseconds: durMs), () {
        _imageProgressTicker?.cancel();
        _imageProgressTicker = null;
        if (mounted && _videoClipsData.length > 1 && !checkIsFinalComposited(widget.reelData)) {
          _currentClipIndex = (_currentClipIndex + 1) % _videoClipsData.length;
          if (_currentClipIndex == 0 && _isPlayingWithExternalAudio && _bgAudioPlayer != null) {
            final int musicStartMs = _resolveMusicTrimStartMs();
            _bgAudioPlayer!.seek(Duration(milliseconds: musicStartMs)).then((_) {
              if (widget.isFocused && !_userPaused && mounted && _bgAudioPlayer != null) {
                _bgAudioPlayer!.resume();
              }
            });
          }
          _loadClipAtIndex(_currentClipIndex);
        }
      });
      return;
    }

    _imageClipTimer?.cancel();
    _imageClipTimer = null;
    _imageProgressTicker?.cancel();
    _imageProgressTicker = null;
    _imageClipStartTime = null;
    await _loadVideoFromUrlOrPath(path, clip);
  }

  Future<void> _loadVideoFromUrlOrPath(String path, Map<String, dynamic>? clipData) async {
    if (path.isEmpty) {
      if (mounted) {
        setState(() {
          _isInitialized = true;
        });
      }
      return;
    }

    final bool isFinal = checkIsFinalComposited(widget.reelData);
    final localVid = widget.reelData['localVideoPath']?.toString() ?? '';
    final bool hasLocalFile = localVid.isNotEmpty &&
        !localVid.startsWith('http') &&
        File(localVid).existsSync() &&
        File(localVid).lengthSync() > 1000;

    if (hasLocalFile && _videoClipsData.length <= 1) {
      path = localVid;
    }

    final oldController = _controller;
    oldController?.removeListener(_videoListener);

    String cleanPath = path.trim();
    if (cleanPath.startsWith('file://')) {
      cleanPath = cleanPath.replaceFirst('file://', '');
    }

    try {
      if (cleanPath.startsWith('http')) {
        final cachedInfo = await ReelsCacheManager.instance.getFileFromCache(cleanPath);
        if (cachedInfo != null && cachedInfo.file.existsSync() && cachedInfo.file.lengthSync() > 1000) {
          _controller = VideoPlayerController.file(cachedInfo.file);
        } else {
          _controller = VideoPlayerController.networkUrl(Uri.parse(cleanPath));
          ReelsCacheManager.instance.getSingleFile(cleanPath).catchError((_) => null);
        }
      } else {
        final localFile = File(cleanPath);
        if (localFile.existsSync()) {
          _controller = VideoPlayerController.file(localFile);
        } else {
          _controller = VideoPlayerController.networkUrl(Uri.parse(cleanPath));
        }
      }

      final bool shouldLoopController = isFinal || hasLocalFile || _videoClipsData.length <= 1;
      await _controller!.initialize().timeout(const Duration(seconds: 8));
      _controller!.setLooping(shouldLoopController);
      _controller!.addListener(_videoListener);

      final speed = (clipData?['speed'] as num?)?.toDouble() ?? 1.0;
      if (speed != 1.0 && speed > 0) {
        await _controller!.setPlaybackSpeed(speed);
      }

      final double effectiveControllerVol = isFinal ? 1.0 : resolveVideoVolume(widget.reelData);
      await _controller!.setVolume(effectiveControllerVol);

      debugPrint("LOGCAT_DEBUG_UPLOAD: [PendingVideoAudio] REELS_PENDING");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [PendingVideoAudio] source = $path");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [PendingVideoAudio] initialized = true");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [PendingVideoAudio] volume = $effectiveControllerVol");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [PendingVideoAudio] isPlaying = true");
      debugPrint("[ReelMusicSync] 🎬 Video initialized in HomeScreen (isFinal: $isFinal, shouldLoop: $shouldLoopController, vol: $effectiveControllerVol)");

      // DO NOT seek the video controller to the music trimStartMs!
      // Only seek video if a specific video clip has a start trim!
      final int videoTrimStartMs = (clipData?['trimStartMs'] as num?)?.toInt() ?? 0;
      if (!isFinal && videoTrimStartMs > 0) {
        await _controller!.seekTo(Duration(milliseconds: videoTrimStartMs));
      } else {
        await _controller!.seekTo(Duration.zero);
      }

      if (widget.isFocused && mounted && !_userPaused) {
        await _controller!.play();
      }

      if (_isPlayingWithExternalAudio && widget.isFocused && !_userPaused) {
        if (_multiAudioPlayers.isNotEmpty) {
          final int posMs = _controller?.value.position.inMilliseconds ?? 0;
          _syncAudioTracksForHome(posMs);
        } else if (_bgAudioPlayer != null) {
          debugPrint("[ReelMusicSync] 🔊 Starting external music player on video init...");
          _bgAudioPlayer!.resume().catchError((e) {
            debugPrint("[ReelMusicSync] ❌ External music resume error: $e");
          });
        }
        _syncPlaybackState();
      }

      if (isFinal) {
        debugPrint("LOGCAT_DEBUG_UPLOAD: [ReelsFinalAudio] finalUrl = $path");
        debugPrint("LOGCAT_DEBUG_UPLOAD: [ReelsFinalAudio] isFinalComposited = true");
        debugPrint("LOGCAT_DEBUG_UPLOAD: [ReelsFinalAudio] audioPlayerStopped = true");
        debugPrint("LOGCAT_DEBUG_UPLOAD: [ReelsFinalAudio] pendingControllerDisposed = true");
        debugPrint("LOGCAT_DEBUG_UPLOAD: [ReelsFinalAudio] finalControllerInitialized = true");
        debugPrint("LOGCAT_DEBUG_UPLOAD: [ReelsFinalAudio] finalControllerVolume = $effectiveControllerVol");
        debugPrint("LOGCAT_DEBUG_UPLOAD: [ReelsFinalAudio] finalControllerPlaying = ${_controller!.value.isPlaying}");
      }

      if (mounted) {
        setState(() {
          _isInitialized = true;
        });
      }
      oldController?.dispose();
    } catch (e) {
      debugPrint('Video init error: $e');
      if (mounted) {
        setState(() {
          _isInitialized = true;
        });
      }
    }
  }

  void _updateTimelineProgress() {
    if (!mounted) return;
    final bool isFinal = checkIsFinalComposited(widget.reelData);
    if (isFinal || _videoClipsData.length <= 1) {
      if (_controller != null && _controller!.value.isInitialized) {
        final dur = _controller!.value.duration.inMilliseconds;
        final pos = _controller!.value.position.inMilliseconds;
        if (dur > 0) {
          _timelineProgressNotifier.value = (pos / dur).clamp(0.0, 1.0);
        }
      }
    } else {
      int getClipDur(Map<String, dynamic>? c) {
        if (c == null) return 5000;
        final start = (c['trimStartMs'] as num?)?.toInt() ?? 0;
        final end = (c['trimEndMs'] as num?)?.toInt() ?? 0;
        final speed = (c['speed'] as num?)?.toDouble() ?? 1.0;
        final rawDur = (c['sourceDurationMs'] as num?)?.toInt() ?? 5000;
        final effectiveDur = (end > start) ? (end - start) : rawDur;
        return ((effectiveDur > 0 ? effectiveDur : 1000) / (speed > 0 ? speed : 1.0)).round();
      }

      int totalTimelineMs = 0;
      for (final c in _videoClipsData) {
        totalTimelineMs += getClipDur(c);
      }

      int accumulatedPastMs = 0;
      for (int i = 0; i < _currentClipIndex && i < _videoClipsData.length; i++) {
        accumulatedPastMs += getClipDur(_videoClipsData[i]);
      }

      int clipElapsed = 0;
      final currentClip = (_currentClipIndex < _videoClipsData.length) ? _videoClipsData[_currentClipIndex] : null;
      final currentClipDur = getClipDur(currentClip);

      if (_controller != null && _controller!.value.isInitialized) {
        final int clipStartTrim = (currentClip?['trimStartMs'] as num?)?.toInt() ?? 0;
        clipElapsed = (_controller!.value.position.inMilliseconds - clipStartTrim).clamp(0, currentClipDur);
      } else if (_imageClipStartTime != null) {
        clipElapsed = DateTime.now().difference(_imageClipStartTime!).inMilliseconds.clamp(0, currentClipDur);
      }

      final int totalCurrentPositionMs = accumulatedPastMs + clipElapsed;
      if (totalTimelineMs > 0) {
        _timelineProgressNotifier.value = (totalCurrentPositionMs / totalTimelineMs).clamp(0.0, 1.0);
      }
    }
  }

  void _videoListener() {
    if (_controller != null && _controller!.value.isInitialized && mounted) {
      _updateTimelineProgress();
      final reelId = widget.reelData['id']?.toString() ?? widget.key?.toString() ?? 'reel';
      final int posMs = _controller!.value.position.inMilliseconds;
      final int durMs = _controller!.value.duration.inMilliseconds;

      // Sync background audio player with video position ONLY if this reel is active & focused
      if (widget.isFocused && !_userPaused && ReelAudioManager.isReelActive(reelId)) {
        if (_isPlayingWithExternalAudio) {
          if (_multiAudioPlayers.isNotEmpty) {
            _syncAudioTracksForHome(_calculateReelTimelinePositionMs());
          } else if (_bgAudioPlayer != null) {
            if (_controller!.value.isPlaying && _bgAudioPlayer!.state != PlayerState.playing) {
              _bgAudioPlayer!.resume();
            } else if (!_controller!.value.isPlaying && _bgAudioPlayer!.state == PlayerState.playing) {
              _bgAudioPlayer!.pause();
            }
          }
        }
      } else {
        // Not active - ensure audio is paused
        if (_bgAudioPlayer != null && _bgAudioPlayer!.state == PlayerState.playing) {
          _bgAudioPlayer!.pause();
        }
        for (final p in _multiAudioPlayers) {
          if (p.state == PlayerState.playing) {
            p.pause().catchError((_) {});
          }
        }
      }

      final bool isFinal = checkIsFinalComposited(widget.reelData);

      final clipData = _videoClipsData.isNotEmpty ? _videoClipsData[_currentClipIndex] : null;
      final int videoTrimStartMs = (clipData?['trimStartMs'] as num?)?.toInt() ?? 0;
      final int videoTrimEndMs = (clipData?['trimEndMs'] as num?)?.toInt() ?? 0;

      final isAtEnd = (!isFinal && videoTrimEndMs > 0 && posMs >= videoTrimEndMs) ||
          (durMs > 0 && (posMs >= durMs - 120 || (!_controller!.value.isPlaying && posMs >= durMs - 400)));

      if (isAtEnd) {
        if (_videoClipsData.length > 1 && !isFinal) {
          _currentClipIndex = (_currentClipIndex + 1) % _videoClipsData.length;
          if (_currentClipIndex == 0 && _isPlayingWithExternalAudio) {
            if (_multiAudioPlayers.isNotEmpty) {
              for (int i = 0; i < _multiAudioPlayers.length && i < _multiAudioClipsData.length; i++) {
                final p = _multiAudioPlayers[i];
                final ac = _multiAudioClipsData[i];
                final int startTimeMs = (ac['startTimeMs'] as num?)?.toInt() ?? 0;
                final int trimStartMs = (ac['trimStartMs'] as num?)?.toInt() ?? 0;
                if (startTimeMs == 0 && widget.isFocused && !_userPaused && mounted) {
                  p.seek(Duration(milliseconds: trimStartMs)).then((_) {
                    if (widget.isFocused && !_userPaused && mounted) {
                      p.resume();
                    }
                  });
                } else {
                  p.pause();
                  p.seek(Duration(milliseconds: trimStartMs));
                }
              }
            } else if (_bgAudioPlayer != null) {
              final int musicStartMs = _resolveMusicTrimStartMs();
              _bgAudioPlayer!.seek(Duration(milliseconds: musicStartMs)).then((_) {
                if (widget.isFocused && !_userPaused && mounted && _bgAudioPlayer != null) {
                  _bgAudioPlayer!.resume();
                }
              });
            }
          }
          _loadClipAtIndex(_currentClipIndex);
        } else {
          // Loop video back to start
          _controller!.seekTo(Duration(milliseconds: isFinal ? 0 : videoTrimStartMs)).then((_) {
            if (widget.isFocused && !_userPaused && mounted && _controller != null) {
              _controller!.play();
            }
          });

          // Restart external audio from music trimStartMs on video loop!
          if (_isPlayingWithExternalAudio) {
            _homeAudioLoadingClips.clear();
            _homeAudioPlayingClips.clear();
            if (_multiAudioPlayers.isNotEmpty) {
              for (int i = 0; i < _multiAudioPlayers.length && i < _multiAudioClipsData.length; i++) {
                final p = _multiAudioPlayers[i];
                final ac = _multiAudioClipsData[i];
                final int startTimeMs = (ac['startTimeMs'] as num?)?.toInt() ?? 0;
                final int trimStartMs = (ac['trimStartMs'] as num?)?.toInt() ?? 0;
                if (startTimeMs == 0 && widget.isFocused && !_userPaused && mounted) {
                  _homeAudioPlayingClips.add(i);
                  p.seek(Duration(milliseconds: trimStartMs)).then((_) {
                    if (widget.isFocused && !_userPaused && mounted && _homeAudioPlayingClips.contains(i)) {
                      p.resume();
                    }
                  });
                } else {
                  p.pause();
                  p.seek(Duration(milliseconds: trimStartMs));
                }
              }
            } else if (_bgAudioPlayer != null) {
              final int musicStartMs = _resolveMusicTrimStartMs();
              _bgAudioPlayer!.seek(Duration(milliseconds: musicStartMs)).then((_) {
                if (widget.isFocused && !_userPaused && mounted && _bgAudioPlayer != null) {
                  _bgAudioPlayer!.resume();
                }
              });
            }
          }
        }
      }
    }
  }

  Future<void> _syncLatestCountsFromServer() async {
    final reelId = widget.reelData['id'];
    if (reelId == null) return;
    try {
      http.post(Uri.parse('${ApiConfig.baseUrl}/user/reels/$reelId/view')).catchError((_) {});
    } catch (e) {
      debugPrint('Sync error: $e');
    }
  }

  @override
  void didUpdateWidget(covariant ReelPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    final wasPending = !checkIsFinalComposited(oldWidget.reelData);
    final isNowFinal = checkIsFinalComposited(widget.reelData);
    final oldUrl = oldWidget.reelData['videoUrl']?.toString() ?? '';
    final newUrl = widget.reelData['videoUrl']?.toString() ?? '';

    if (wasPending && isNowFinal && (newUrl != oldUrl || _isPlayingWithExternalAudio || _bgAudioPlayer != null || _multiAudioPlayers.isNotEmpty)) {
      debugPrint("LOGCAT_DEBUG_UPLOAD: [ReelsFinalAudio] pendingPostId = ${oldWidget.reelData['id']}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [ReelsFinalAudio] completedPostId = ${widget.reelData['id']}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [ReelsFinalAudio] finalVideoUrl = $newUrl");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [ReelsFinalAudio] isFinalComposited = true");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [ReelsFinalAudio] ReelPlayer update");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [ReelsFinalAudio] isFinal = true");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [ReelsFinalAudio] finalUrl = $newUrl");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicFinal] SCREEN = REELS");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicFinal] finalUrl = $newUrl");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicFinal] isFinalComposited = true");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicFinal] stopping pending AudioPlayer");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicFinal] disposing pending VideoPlayer");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicFinal] initializing final VideoPlayer");

      _audioPosSub?.cancel();
      _audioPosSub = null;
      _isPlayingWithExternalAudio = false;
      _bgAudioPlayer?.stop();
      _bgAudioPlayer?.dispose();
      _bgAudioPlayer = null;
      for (final p in _multiAudioPlayers) {
        p.stop().catchError((_) {});
        p.dispose().catchError((_) {});
      }
      _multiAudioPlayers.clear();
      _imageLoopTimer?.cancel();
      _imageLoopTimer = null;

      _controller?.removeListener(_videoListener);
      _controller?.dispose();
      _controller = null;
      _isInitialized = false;

      _initializeVideo();
      _initializeAudio();
      debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicFinal] final video initialized");
      return;
    }

    if (widget.isFocused != oldWidget.isFocused) {
      _userPaused = false;
      if (widget.isFocused) {
        _syncLatestCountsFromServer();
      }
    }
    _syncPlaybackState();
  }

  @override
  void dispose() {
    _audioPosSub?.cancel();
    _audioPosSub = null;
    _dealHideTimer?.cancel();
    _imageLoopTimer?.cancel();
    _imageLoopTimer = null;
    _imageClipTimer?.cancel();
    _imageClipTimer = null;
    _imageProgressTicker?.cancel();
    _imageProgressTicker = null;
    _timelineProgressNotifier.dispose();
    _controller?.removeListener(_videoListener);
    _controller?.dispose();
    _controller = null;
    _bgAudioPlayer?.stop();
    _bgAudioPlayer?.dispose();
    _bgAudioPlayer = null;
    for (final p in _multiAudioPlayers) {
      p.stop().catchError((_) {});
      p.dispose().catchError((_) {});
    }
    _multiAudioPlayers.clear();

    final reelId = widget.reelData['id']?.toString() ?? widget.key?.toString() ?? 'reel';
    if (ReelAudioManager.isReelActive(reelId)) {
      ReelAudioManager.stopAll();
    }
    super.dispose();
  }

  void _togglePlay() {
    final isPost = widget.reelData['type'] == 'POST';
    if (isPost) {
      if (_bgAudioPlayer != null) {
        setState(() {
          _userPaused = !_userPaused;
          _showPlayOverlay = _userPaused;
          if (_userPaused) {
            _bgAudioPlayer?.pause();
          } else {
            _bgAudioPlayer?.resume();
          }
        });
      }
      return;
    }
    if (_controller == null || !_isInitialized) return;
    if (_controller!.value.isPlaying) {
      _controller!.pause();
      _bgAudioPlayer?.pause();
      setState(() {
        _showPlayOverlay = true;
        _userPaused = true;
      });
    } else {
      setState(() {
        _showPlayOverlay = false;
        _userPaused = false;
      });
      _controller!.play();
      _bgAudioPlayer?.resume();
    }
  }

  ColorFilter? _getFilterByName(String? name) {
    if (name == null || name == 'Normal' || name == 'No effect') return null;
    final n = name.toLowerCase();
    if (n.contains('aqua') || n.contains('glitter')) {
      return const ColorFilter.mode(Color(0x4400BFFF), BlendMode.color);
    } else if (n.contains('tiny') || n.contains('army')) {
      return const ColorFilter.mode(Color(0x330000FF), BlendMode.color);
    } else if (n.contains('fisheye')) {
      return const ColorFilter.mode(Color(0x3300E5FF), BlendMode.color);
    } else if (n.contains('bloom')) {
      return const ColorFilter.mode(Color(0x44FF1493), BlendMode.color);
    } else if (n.contains('black') || n.contains('mono') || n.contains('bw')) {
      return const ColorFilter.matrix(<double>[
        0.33, 0.59, 0.11, 0.0, 0.0,
        0.33, 0.59, 0.11, 0.0, 0.0,
        0.33, 0.59, 0.11, 0.0, 0.0,
        0.0,  0.0,  0.0,  1.0, 0.0,
      ]);
    } else if (n.contains('dazzling') || n.contains('sepia') || n.contains('warm') || n.contains('classic')) {
      return const ColorFilter.matrix(<double>[
        0.393, 0.769, 0.189, 0.0, 0.0,
        0.349, 0.686, 0.168, 0.0, 0.0,
        0.272, 0.534, 0.131, 0.0, 0.0,
        0.0,   0.0,   0.0,   1.0, 0.0,
      ]);
    } else if (n.contains('summer') || n.contains('sun')) {
      return const ColorFilter.mode(Color(0x33FFA500), BlendMode.color);
    } else if (n.contains('twilight')) {
      return const ColorFilter.mode(Color(0x444B0082), BlendMode.color);
    } else if (n.contains('idyllic')) {
      return const ColorFilter.mode(Color(0x33FFB6C1), BlendMode.color);
    } else if (n.contains('flame') || n.contains('fire')) {
      return const ColorFilter.mode(Color(0x33FF4500), BlendMode.color);
    } else if (n.contains('vintage')) {
      return const ColorFilter.matrix(<double>[
        0.9, 0.0, 0.0, 0.0, 0.0,
        0.0, 0.8, 0.0, 0.0, 0.0,
        0.0, 0.0, 0.5, 0.0, 0.0,
        0.0, 0.0, 0.0, 1.0, 0.0,
      ]);
    } else if (n.contains('neon')) {
      return const ColorFilter.mode(Color(0x3300FFFF), BlendMode.color);
    } else if (n.contains('cyberpunk')) {
return const ColorFilter.mode(Color(0x339400D3), BlendMode.color);
    } else if (n.contains('golden')) {
      return const ColorFilter.mode(Color(0x33FF8C00), BlendMode.color);
    }
    return const ColorFilter.matrix(<double>[
      0.393, 0.769, 0.189, 0.0, 0.0,
      0.349, 0.686, 0.168, 0.0, 0.0,
      0.272, 0.534, 0.131, 0.0, 0.0,
      0.0,   0.0,   0.0,   1.0, 0.0,
    ]);
  }

  bool _hasBurnedInText(Map<String, dynamic> data) {
    if (data['hasBurnedInText'] == true) return true;
    if (data['isFinalComposited'] == true && (data['textClips'] == null || (data['textClips'] as List).isEmpty)) return true;
    final String localVid = data['localVideoPath']?.toString() ?? data['localPath']?.toString() ?? '';
    if (localVid.isNotEmpty) {
      if (localVid.contains('final_composited_') ||
          localVid.contains('overlay_burned_')) {
        return true;
      }
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final bool isFinal = checkIsFinalComposited(widget.reelData);
    final bool isImage = checkIsImageMedia(widget.reelData);
    final isPost = isImage;
    String captionText = widget.reelData['caption']?.toString() ?? '';
    final reelUsername = widget.reelData['username'] ?? widget.reelData['userName'] ?? widget.reelData['name'] ?? 'balt.user';
    final reelUserPhoto = widget.reelData['userPhoto'] ?? widget.reelData['user_photo'] ?? widget.reelData['profilePic'] ?? '';
    final reelLocation = (widget.reelData['location'] ?? widget.reelData['city'] ?? '1.2 miles away').toString();

    Map<String, dynamic> dealData = {
      'dealTitle': widget.reelData['dealTitle'],
      'dealDescription': widget.reelData['dealDescription'],
      'dealPrice': widget.reelData['dealPrice'],
      'dealExpiry': widget.reelData['dealExpiry'] ?? widget.reelData['expiryDate'],
      'buyProduct': widget.reelData['buyProduct'],
      'getProduct': widget.reelData['getProduct'],
      'username': reelUsername,
      'userPhoto': reelUserPhoto,
      'location': reelLocation,
    };
    if (captionText.contains('||DEAL_DATA:')) {
      try {
        final parts = captionText.split('||DEAL_DATA:');
        captionText = parts[0].trim();
        final dealJsonStr = parts[1].split('||')[0];
        final extracted = jsonDecode(dealJsonStr);
        if (extracted is Map) {
          dealData['dealTitle'] = extracted['title'];
          dealData['dealDescription'] = extracted['description'];
          dealData['dealPrice'] = extracted['price'];
          if (extracted['buyProduct'] != null) dealData['buyProduct'] = extracted['buyProduct'];
          if (extracted['getProduct'] != null) dealData['getProduct'] = extracted['getProduct'];
          if (extracted['dealExpiry'] != null) dealData['dealExpiry'] = extracted['dealExpiry'];
        }
      } catch (_) {}
    }
    final imageUrl = widget.reelData['imageUrl'] ?? widget.reelData['productImage'] ?? widget.reelData['dealImage'];
    final clipData = _videoClipsData.isNotEmpty ? _videoClipsData[_currentClipIndex] : null;
    final isFitMode = clipData?['isFitMode'] == true;
    final activeFilterName = clipData?['filterName'] ?? widget.reelData['filterName'];
    final filter = _getFilterByName(activeFilterName);
    final textClips = widget.reelData['textClips'] as List<dynamic>?;
    final stickers = widget.reelData['stickers'] as List<dynamic>?;

    if (isFinal) {
      final finalUrl = (widget.reelData['videoUrl'] ?? widget.reelData['imageUrl'] ?? '').toString();
      debugPrint('[TextLifecycle] SCREEN = ${isPost ? "HOME" : "REELS"}');
      debugPrint('[TextLifecycle] MODE = FINAL');
      debugPrint('[TextLifecycle] finalUrl = $finalUrl');
      debugPrint('[MusicTrim] MODE = FINAL');
      debugPrint('[MusicTrim] embeddedMusic = true');
      debugPrint('[MusicTrim] externalAudioPlayer = false');
    }

    Widget mediaContent;

    if (isImage) {
      final resolvedImgPath = resolveImagePath(widget.reelData);
      final cleanImgPath = resolvedImgPath.startsWith('file://') ? resolvedImgPath.replaceFirst('file://', '') : resolvedImgPath;
      final bool hasLocalImg = cleanImgPath.isNotEmpty && File(cleanImgPath).existsSync();
      final bool hasHttpImg = cleanImgPath.startsWith('http');

      mediaContent = InteractiveViewer(
        minScale: 1.0,
        maxScale: 3.0,
        child: Center(
          child: hasLocalImg
              ? Image.file(
                  File(cleanImgPath),
                  fit: BoxFit.contain,
                  width: double.infinity,
                  height: double.infinity,
                  errorBuilder: (_, __, ___) => Container(color: Colors.black),
                )
              : (hasHttpImg
                  ? CachedNetworkImage(
                      imageUrl: cleanImgPath,
                      fit: BoxFit.contain,
                      width: double.infinity,
                      height: double.infinity,
                      memCacheWidth: 1080,
                      placeholder: (context, url) => Container(
                        color: Colors.black,
                        child: const Center(
                          child: SizedBox(
                            width: 28,
                            height: 28,
                            child: CircularProgressIndicator(
                              valueColor: AlwaysStoppedAnimation<Color>(Colors.white38),
                              strokeWidth: 2,
                            ),
                          ),
                        ),
                      ),
                      errorWidget: (context, error, stackTrace) => Container(
                        color: Colors.black,
                        child: const Center(
                          child: Icon(Icons.broken_image_outlined, color: Colors.white38, size: 48),
                        ),
                      ),
                    )
                  : Container(color: Colors.black)),
        ),
      );
    } else if (_isInitialized && _controller != null && _controller!.value.isInitialized) {
      mediaContent = SizedBox.expand(
        child: FittedBox(
          fit: BoxFit.contain,
          child: SizedBox(
            width: _controller!.value.size.width > 0 ? _controller!.value.size.width : 1080,
            height: _controller!.value.size.height > 0 ? _controller!.value.size.height : 1920,
            child: VideoPlayer(_controller!),
          ),
        ),
      );
    } else if (_videoClipsData.isNotEmpty && _currentClipIndex < _videoClipsData.length) {
      final currentClip = _videoClipsData[_currentClipIndex];
      final currentPath = (currentClip['mediaPath'] ??
          currentClip['path'] ??
          currentClip['localPath'] ??
          currentClip['imagePath'] ??
          currentClip['localImagePath'] ??
          currentClip['mockUrl'] ??
          '').toString();
      final cleanClipPath = currentPath.startsWith('file://') ? currentPath.replaceFirst('file://', '') : currentPath;
      final bool isClipImage = (currentClip['isVideo'] == false) ||
          cleanClipPath.toLowerCase().endsWith('.jpg') ||
          cleanClipPath.toLowerCase().endsWith('.jpeg') ||
          cleanClipPath.toLowerCase().endsWith('.png') ||
          cleanClipPath.toLowerCase().endsWith('.webp');

      if (isClipImage && cleanClipPath.isNotEmpty) {
        mediaContent = Center(
          child: File(cleanClipPath).existsSync()
              ? Image.file(
                  File(cleanClipPath),
                  fit: BoxFit.contain,
                  width: double.infinity,
                  height: double.infinity,
                  errorBuilder: (_, __, ___) => Container(color: Colors.black),
                )
              : (cleanClipPath.startsWith('http')
                  ? CachedNetworkImage(
                      imageUrl: cleanClipPath,
                      fit: BoxFit.contain,
                      width: double.infinity,
                      height: double.infinity,
                    )
                  : Container(color: Colors.black)),
        );
      } else {
        mediaContent = Stack(
          alignment: Alignment.center,
          children: [
            if (imageUrl != null && imageUrl.toString().startsWith('http'))
              Positioned.fill(
                child: CachedNetworkImage(
                  imageUrl: imageUrl.toString(),
                  fit: BoxFit.contain,
                  memCacheWidth: 1080,
                  placeholder: (context, url) => Container(color: Colors.black),
                  errorWidget: (context, url, error) => Container(color: Colors.black),
                ),
              ),
            if (!_isInitialized)
              const Center(
                child: SizedBox(
                  width: 28,
                  height: 28,
                  child: CircularProgressIndicator(
                    valueColor: AlwaysStoppedAnimation<Color>(Colors.white38),
                    strokeWidth: 2,
                  ),
                ),
              ),
          ],
        );
      }
    } else {
      final String fallbackImg = resolveImagePath(widget.reelData);
      final String cleanFallback = fallbackImg.startsWith('file://') ? fallbackImg.replaceFirst('file://', '') : fallbackImg;
      final bool hasLocal = cleanFallback.isNotEmpty && File(cleanFallback).existsSync();
      final bool hasHttp = cleanFallback.isNotEmpty && cleanFallback.startsWith('http');

      mediaContent = Stack(
        alignment: Alignment.center,
        children: [
          if (hasLocal)
            Positioned.fill(
              child: Image.file(File(cleanFallback), fit: BoxFit.contain),
            )
          else if (hasHttp)
            Positioned.fill(
              child: CachedNetworkImage(
                imageUrl: cleanFallback,
                fit: BoxFit.contain,
                memCacheWidth: 1080,
                placeholder: (context, url) => Container(color: Colors.black),
                errorWidget: (context, url, error) => Container(color: Colors.black),
              ),
            )
          else
            Container(color: Colors.black),
          if (!_isInitialized)
            const Center(
              child: SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(
                  valueColor: AlwaysStoppedAnimation<Color>(Colors.white38),
                  strokeWidth: 2,
                ),
              ),
            ),
        ],
      );
    }

    if (filter != null) {
      mediaContent = ColorFiltered(
        colorFilter: filter,
        child: mediaContent,
      );
    }

    final activeClipData = _videoClipsData.isNotEmpty && _currentClipIndex < _videoClipsData.length
        ? _videoClipsData[_currentClipIndex]
        : (_videoClipsData.isNotEmpty ? _videoClipsData.first : null);
    final double clipScale = (activeClipData?['scale'] as num?)?.toDouble() ?? 1.0;
    final double clipRotation = (activeClipData?['rotation'] as num?)?.toDouble() ?? 0.0;
    final double clipOffsetX = (activeClipData?['offsetX'] as num?)?.toDouble() ?? 0.0;
    final double clipOffsetY = (activeClipData?['offsetY'] as num?)?.toDouble() ?? 0.0;

    if (!isFinal && (clipScale != 1.0 || clipRotation != 0.0 || clipOffsetX != 0.0 || clipOffsetY != 0.0)) {
      mediaContent = Transform(
        alignment: Alignment.center,
        transform: Matrix4.identity()
          ..translate(clipOffsetX, clipOffsetY)
          ..scale(clipScale)
          ..rotateZ(clipRotation),
        child: mediaContent,
      );
    }

    return VisibilityDetector(
      key: Key(widget.reelData['videoUrl']?.toString() ?? widget.reelData['id']?.toString() ?? UniqueKey().toString()),
      onVisibilityChanged: (visibilityInfo) {
        if (visibilityInfo.visibleFraction * 100 < 50) {
          if (_isInitialized && _controller != null && _controller!.value.isPlaying) {
            _controller!.pause();
            _bgAudioPlayer?.pause();
          } else if (isPost && _bgAudioPlayer != null) {
            _bgAudioPlayer?.pause();
          }
        } else {
          _syncLatestCountsFromServer();
          if (_isInitialized && widget.isFocused && _controller != null && !_controller!.value.isPlaying && !_userPaused) {
            _controller!.play();
            _bgAudioPlayer?.resume();
          } else if (isPost && widget.isFocused && _bgAudioPlayer != null && !_userPaused) {
            _bgAudioPlayer?.resume();
          }
        }
      },
      child: GestureDetector(
        onTap: (isPost && _bgAudioPlayer == null) ? null : _togglePlay,
        onDoubleTap: _handleDoubleTapLike,
        onLongPressStart: (_) {
          if (_controller != null && _controller!.value.isPlaying) {
            _controller!.pause();
            _bgAudioPlayer?.pause();
            if (mounted) setState(() {});
          } else if (isPost && _bgAudioPlayer != null) {
            _bgAudioPlayer?.pause();
            if (mounted) setState(() {});
          }
        },
        onLongPressEnd: (_) {
          if (_controller != null && !_controller!.value.isPlaying) {
            _controller!.play();
            _bgAudioPlayer?.resume();
            if (mounted) setState(() {});
          } else if (isPost && _bgAudioPlayer != null && !_userPaused) {
            _bgAudioPlayer?.resume();
            if (mounted) setState(() {});
          }
        },
        onLongPressUp: () {
          if (_controller != null && !_controller!.value.isPlaying) {
            _controller!.play();
            _bgAudioPlayer?.resume();
            if (mounted) setState(() {});
          } else if (isPost && _bgAudioPlayer != null && !_userPaused) {
            _bgAudioPlayer?.resume();
            if (mounted) setState(() {});
          }
        },
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Background Media
            mediaContent,

            // Bursting Heart Animation Overlay on Double Tap
            if (_showHeartAnimation)
              Center(
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0.5, end: 1.25),
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.elasticOut,
                  builder: (context, scale, child) {
                    return Transform.scale(
                      scale: scale,
                      child: Icon(
                        Icons.favorite,
                        color: Colors.redAccent.withOpacity(0.95),
                        size: 110,
                        shadows: const [
                          Shadow(color: Colors.black45, blurRadius: 12),
                        ],
                      ),
                    );
                  },
                ),
              ),

            // Seek Progress Bar at the bottom of the video viewport
            if (!isPost)
              Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                child: ValueListenableBuilder<double>(
                  valueListenable: _timelineProgressNotifier,
                  builder: (context, double progress, child) {
                    return Container(
                      height: 2, // Thin progress bar
                      width: double.infinity,
                      alignment: Alignment.centerLeft,
                      color: Colors.white.withOpacity(0.15),
                      child: FractionallySizedBox(
                        widthFactor: progress.clamp(0.0, 1.0),
                        child: Container(
                          color: Colors.white, // White seek progress bar
                        ),
                      ),
                    );
                  },
                ),
              ),

            // Text Overlay Clips
            if (!_hasBurnedInText(widget.reelData) && textClips != null && textClips.isNotEmpty)
              LayoutBuilder(
                builder: (context, constraints) {
                  final double parentW = constraints.maxWidth;
                  final double parentH = constraints.maxHeight;
                  return ValueListenableBuilder<double>(
                    valueListenable: _timelineProgressNotifier,
                    builder: (context, progress, child) {
                      final int currentPosMs = _calculateReelTimelinePositionMs();
                      final activeClips = getActiveTextClipsFromList(
                        textClips,
                        Duration(milliseconds: currentPosMs),
                        screen: isPost ? 'HOME' : 'REELS',
                        mode: 'PENDING',
                      );
                      return Stack(
                        fit: StackFit.expand,
                        children: [
                          for (final tc in activeClips)
                            ReelTextOverlayWidget(
                              clipData: tc,
                              parentWidth: parentW,
                              parentHeight: parentH,
                            ),
                        ],
                      );
                    },
                  );
                },
              ),

            // Sticker Overlays
            if (!_hasBurnedInText(widget.reelData) && stickers != null && stickers.isNotEmpty)
              for (int i = 0; i < stickers.length; i++)
                Positioned(
                  left: 100.0 + (i * 40),
                  top: 220.0 + (i * 40),
                  child: Text(
                    stickers[i].toString(),
                    style: const TextStyle(fontSize: 44),
                  ),
                ),

            // Play Overlay Icon when paused
            if (!isPost && _isInitialized && _controller != null && !_controller!.value.isPlaying)
              Center(
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.5),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.play_arrow,
                    size: 45,
                    color: Colors.white,
                  ),
                ),
              ),

            // Right-Side Interaction Column Overlay
            Positioned(
              right: 16,
              bottom: (dealData != null && dealData['dealTitle'] != null && dealData['dealTitle'].toString().isNotEmpty) ? 90 : 30,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Like Button
                  Column(
                    children: [
                      GestureDetector(
                        onTap: _handleHeartTap,
                        child: Icon(
                          _isLiked ? Icons.favorite : Icons.favorite_border,
                          color: _isLiked ? Colors.redAccent : Colors.white,
                          size: 32,
                        ),
                      ),
                      const SizedBox(height: 4),
                      GestureDetector(
                        onTap: () {
                          _showLikesAndPlaysBottomSheet(context, widget.reelData, _likesCount);
                        },
                        child: Text(
                          _formatNumber(_likesCount),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            shadows: [Shadow(color: Colors.black54, blurRadius: 4)],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // Comment Button
                  GestureDetector(
                    onTap: () => _showCommentsBottomSheet(context, widget.reelData),
                    child: Column(
                      children: [
                        SvgPicture.asset('assets/icons/chat.svg', width: 28, height: 28, colorFilter: const ColorFilter.mode(Colors.white, BlendMode.srcIn)),
                        const SizedBox(height: 4),
                        Text(
                          _formatNumber(int.tryParse(widget.reelData['comments']?.toString() ?? '0') ?? 0),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            shadows: [Shadow(color: Colors.black54, blurRadius: 4)],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // View Count Display (Next to / under Comment icon)
                  Column(
                    children: [
                      SvgPicture.asset('assets/icons/seen.svg', width: 28, height: 28, colorFilter: const ColorFilter.mode(Colors.white, BlendMode.srcIn)),
                      const SizedBox(height: 4),
                      Text(
                        _formatNumber(int.tryParse(widget.reelData['views']?.toString() ?? '1') ?? 1),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          shadows: [Shadow(color: Colors.black54, blurRadius: 4)],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // Direct Message (Send) Button & Send Count
                  GestureDetector(
                    onTap: () async {
                      _showShareBottomSheet(context, widget.reelData);
                      if (mounted) setState(() {});
                    },
                    child: Column(
                      children: [
                        SvgPicture.asset('assets/icons/send.svg', width: 28, height: 28, colorFilter: const ColorFilter.mode(Colors.white, BlendMode.srcIn)),
                        const SizedBox(height: 4),
                        Text(
                          _formatNumber(int.tryParse(widget.reelData['shares']?.toString() ?? '0') ?? 0),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            shadows: [Shadow(color: Colors.black54, blurRadius: 4)],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Bookmark (Save) Button
                  GestureDetector(
                    onTap: _handleSaveTap,
                    child: Column(
                      children: [
                        Icon(
                          _isSaved ? Icons.bookmark : Icons.bookmark_border,
                          color: _isSaved ? const Color(0xFFFFB800) : Colors.white,
                          size: 30,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _formatNumber(_isSaved ? 1 : 0),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            shadows: [Shadow(color: Colors.black54, blurRadius: 4)],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // More Options (Vert Dots)
                  GestureDetector(
                    onTap: () => showGlobalPostOptionsSheet(context, widget.reelData, widget.onDelete),
                    child: const Icon(Icons.more_vert, color: Colors.white, size: 28),
                  ),
                ],
              ),
            ),

            // Bottom Info & Deal Overlay (Avatar, Username, Follow button, Caption, Deal Card)
            Positioned(
              left: 16,
              bottom: 20,
              right: 70,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      // Creator Round Profile Avatar + Username & Location Column (Tapping opens BrandProfileScreen)
                      Flexible(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            final u = widget.reelData['username'] ?? 'balt.user';
                            final p = widget.reelData['userPhoto'] ?? '';
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => BrandProfileScreen(
                                  brandName: u,
                                  brandLogo: p,
                                  bio: 'Fresh deals & unique offers from $u.',
                                  category: 'American- Fried Chicken',
                                  phone: '',
                                  website: 'www.${u.toLowerCase().replaceAll(' ', '')}.com',
                                  email: '',
                                ),
                              ),
                            );
                          },
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 38,
                                height: 38,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(color: Colors.white, width: 1.5),
                                  image: DecorationImage(
                                    image: CachedNetworkImageProvider(
                                      widget.reelData['userPhoto'] ??
                                          'https://res.cloudinary.com/ddpoints/f_auto,q_auto,w_100/empty_user.png',
                                    ),
                                    fit: BoxFit.cover,
                                    onError: (exception, stackTrace) {},
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),

                              // Username & Location Column
                              Flexible(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      widget.reelData['username'] ?? 'balt.user',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 15,
                                        fontWeight: FontWeight.bold,
                                        shadows: [Shadow(color: Colors.black87, blurRadius: 4)],
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    const SizedBox(height: 2),
                                    RotatingLocationTimeSubtitle(
                                      location: (widget.reelData['location'] ?? '').toString(),
                                      createdAt: widget.reelData['createdAt'] ?? widget.reelData['created_at'] ?? widget.reelData['id'],
                                      isDarkTheme: true,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                      // Claim Button + Curved Arrow in the Yellow Box location next to Chennai, Tamilnadu
                      if (dealData['dealTitle'] != null &&
                          dealData['dealTitle'].toString().isNotEmpty) ...[
                        const SizedBox(width: 30),
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // Curved Hand-Drawn Arrow (Hides for 5 seconds when Claim button is clicked)
                            if (!_hideDealOverlayFor5Sec) ...[
                              const CurvedHandDrawnArrowWidget(),
                              const SizedBox(height: 2),
                            ],
                            GestureDetector(
                              onTap: () {
                                _trigger5SecDealHide(); // Hides ONLY the arrow for 5 seconds
                                showDealClaimBottomSheet(context, dealData);
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(
                                    colors: [Color(0xFFF05123), Color(0xFFFF6B00)],
                                  ),
                                  borderRadius: BorderRadius.circular(18),
                                  boxShadow: const [
                                    BoxShadow(color: Colors.black38, blurRadius: 4, offset: Offset(0, 2)),
                                  ],
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: const [
                                    Icon(Icons.local_offer_rounded, color: Colors.white, size: 14),
                                    SizedBox(width: 4),
                                    Text(
                                      'Claim',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(width: 8),

                      // Follow Button
                      FeedPostFollowButton(
                        targetUsername: widget.reelData['username'] ?? 'balt.user',
                        isDarkTheme: true,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Caption Text
                  Text(
                    captionText,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      shadows: [Shadow(color: Colors.black87, blurRadius: 4)],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProfileAvatar() {
    final String firstLetter = widget.reelData['username']?[0]?.toUpperCase() ?? 'U';
    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 1.5),
      ),
      child: CircleAvatar(
        backgroundColor: Colors.white24,
        child: Text(
          firstLetter,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 16,
          ),
        ),
      ),
    );
  }

  Widget _buildControlButton(IconData icon, String count, {Color color = Colors.white, VoidCallback? onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          Icon(
            icon,
            size: 32,
            color: color,
          ),
          const SizedBox(height: 4),
          Text(
            count,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}

class FeedVideoPlayerCard extends StatefulWidget {
  final Map<String, dynamic>? post;
  final String videoUrl;
  final String? imageUrl;
  final bool isTabActive;
  final VoidCallback? onTapNavigateToReels;

  const FeedVideoPlayerCard({
    Key? key,
    this.post,
    required this.videoUrl,
    this.imageUrl,
    this.isTabActive = true,
    this.onTapNavigateToReels,
  }) : super(key: key);

  @override
  State<FeedVideoPlayerCard> createState() => _FeedVideoPlayerCardState();
}

class _FeedVideoPlayerCardState extends State<FeedVideoPlayerCard> {
  VideoPlayerController? _controller;
  AudioPlayer? _bgAudioPlayer;
  final List<AudioPlayer> _multiAudioPlayers = [];
  List<Map<String, dynamic>> _multiAudioClipsData = [];
  final Set<int> _feedAudioPlayingClips = <int>{};
  final Set<int> _feedAudioLoadingClips = <int>{};
  bool _isFeedAudioReady = false;
  Timer? _imageLoopTimer;
  Timer? _imageClipTimer;
  List<Map<String, dynamic>> _videoClipsData = [];
  int _currentClipIndex = 0;
  bool _isInitialized = false;
  bool _isVisible = false;
  bool _isPlayingWithExternalAudio = false;
  StreamSubscription<Duration>? _audioPosSub;

  @override
  void initState() {
    super.initState();
    final rawClips = widget.post?['videoClips'] as List<dynamic>?;
    if (rawClips != null && rawClips.isNotEmpty) {
      _videoClipsData = List<Map<String, dynamic>>.from(rawClips);
    }
    _initController();
  }

  @override
  void didUpdateWidget(covariant FeedVideoPlayerCard oldWidget) {
    super.didUpdateWidget(oldWidget);

    final bool wasPending = !checkIsFinalComposited(oldWidget.post, videoUrl: oldWidget.videoUrl);
    final bool isNowFinal = checkIsFinalComposited(widget.post, videoUrl: widget.videoUrl);
    final String finalUrl = widget.videoUrl;

    if (wasPending && isNowFinal && finalUrl.isNotEmpty) {
      debugPrint("[MusicTrim] SCREEN = HOME");
      debugPrint("[MusicTrim] MODE = FINAL_READY");
      debugPrint("[MusicTrim] finalUrl = $finalUrl");

      _audioPosSub?.cancel();
      _audioPosSub = null;
      _isPlayingWithExternalAudio = false;
      _isFeedAudioReady = false;
      _imageLoopTimer?.cancel();
      _imageLoopTimer = null;
      _bgAudioPlayer?.stop();
      _bgAudioPlayer?.dispose();
      _bgAudioPlayer = null;
      for (final p in _multiAudioPlayers) {
        p.stop().catchError((_) {});
        p.dispose().catchError((_) {});
      }
      _multiAudioPlayers.clear();
      _feedAudioPlayingClips.clear();
      _feedAudioLoadingClips.clear();

      _controller?.removeListener(_videoListener);
      _controller?.dispose();
      _controller = null;
      _isInitialized = false;
      _initController();
      return;
    }

    if (oldWidget.videoUrl != widget.videoUrl || oldWidget.post?['id'] != widget.post?['id']) {
      _audioPosSub?.cancel();
      _audioPosSub = null;
      _isPlayingWithExternalAudio = false;
      _isFeedAudioReady = false;
      _imageLoopTimer?.cancel();
      _imageLoopTimer = null;
      _bgAudioPlayer?.stop();
      _bgAudioPlayer?.dispose();
      _bgAudioPlayer = null;
      for (final p in _multiAudioPlayers) {
        p.stop().catchError((_) {});
        p.dispose().catchError((_) {});
      }
      _multiAudioPlayers.clear();
      _feedAudioPlayingClips.clear();
      _feedAudioLoadingClips.clear();

      _controller?.removeListener(_videoListener);
      _controller?.dispose();
      _controller = null;
      _isInitialized = false;
      _initController();
      return;
    }

    if (!widget.isTabActive) {
      _controller?.pause();
      _bgAudioPlayer?.pause();
      for (final p in _multiAudioPlayers) {
        p.pause().catchError((_) {});
      }
      if (FeedVideoManager.isActive(widget.videoUrl)) {
        FeedVideoManager.stopAll();
      }
    } else if (widget.isTabActive && _isVisible && _isInitialized) {
      FeedVideoManager.setActive(widget.videoUrl, _controller, audioPlayer: _bgAudioPlayer, multiAudioPlayers: _multiAudioPlayers);
      _controller?.play();
      _bgAudioPlayer?.resume();
      if (_multiAudioPlayers.isNotEmpty) {
        _syncAudioTracksForFeed(_controller?.value.position.inMilliseconds ?? 0);
      }
    }
  }

  void _syncAudioTracksForFeed(int posMs) {
    if (!_isFeedAudioReady || _multiAudioPlayers.isEmpty || _multiAudioClipsData.isEmpty) return;
    final post = widget.post ?? {};
    final totalReelMs = resolveReelDurationMs(post);
    for (int i = 0; i < _multiAudioPlayers.length && i < _multiAudioClipsData.length; i++) {
      final p = _multiAudioPlayers[i];
      final ac = _multiAudioClipsData[i];

      final int startTimeMs = (ac['startTimeMs'] as num?)?.toInt() ?? 0;
      final int durationMs = (ac['durationMs'] as num?)?.toInt() ?? totalReelMs;
      final int trimStartMs = (ac['trimStartMs'] as num?)?.toInt() ?? 0;
      final int endTimeMs = startTimeMs + durationMs;

      final bool inRange = posMs >= startTimeMs && posMs < endTimeMs;

      if (inRange && widget.isTabActive && _isVisible) {
        if (_feedAudioLoadingClips.contains(i)) continue;

        if (!_feedAudioPlayingClips.contains(i)) {
          _feedAudioLoadingClips.add(i);
          _feedAudioPlayingClips.add(i);

          final int elapsedInClip = posMs - startTimeMs;
          final int targetSourceMs = trimStartMs + elapsedInClip;

          debugPrint('[MusicTrim] SCREEN = HOME | Starting audio clip #$i at timeline ${posMs}ms (source seek: ${targetSourceMs}ms)');
          p.seek(Duration(milliseconds: targetSourceMs)).then((_) {
            _feedAudioLoadingClips.remove(i);
            if (widget.isTabActive && _isVisible && mounted && _feedAudioPlayingClips.contains(i)) {
              p.resume().catchError((_) {});
            }
          }).catchError((_) {
            _feedAudioLoadingClips.remove(i);
            _feedAudioPlayingClips.remove(i);
          });
        }
      } else {
        if (_feedAudioPlayingClips.contains(i) || _feedAudioLoadingClips.contains(i)) {
          _feedAudioPlayingClips.remove(i);
          _feedAudioLoadingClips.remove(i);
          p.pause().catchError((_) {});
        }
      }
    }
  }

  void _startImageLoopTimer(int durationMs, int musicStartMs) {
    _imageLoopTimer?.cancel();
    _imageLoopTimer = Timer.periodic(Duration(milliseconds: durationMs), (timer) {
      if (!mounted || _bgAudioPlayer == null || !_isVisible || !widget.isTabActive) return;
      _bgAudioPlayer!.seek(Duration(milliseconds: musicStartMs)).then((_) {
        if (mounted && _isVisible && widget.isTabActive && _bgAudioPlayer != null) {
          _bgAudioPlayer!.resume();
        }
      });
    });
  }

  int _calculateReelTimelinePositionMs() {
    if (_videoClipsData.length <= 1) {
      return _controller?.value.position.inMilliseconds ?? 0;
    }
    int cumulativeMs = 0;
    for (int i = 0; i < _currentClipIndex && i < _videoClipsData.length; i++) {
      final c = _videoClipsData[i];
      final int trimStart = (c['trimStartMs'] as num?)?.toInt() ?? 0;
      final int trimEnd = (c['trimEndMs'] as num?)?.toInt() ?? ((c['sourceDurationMs'] as num?)?.toInt() ?? 5000);
      final double speed = (c['speed'] as num?)?.toDouble() ?? 1.0;
      final int rawDur = (trimEnd > trimStart) ? (trimEnd - trimStart) : 5000;
      final int durMs = ((rawDur > 0 ? rawDur : 5000) / (speed > 0 ? speed : 1.0)).round();
      cumulativeMs += durMs;
    }
    final clip = _videoClipsData.isNotEmpty && _currentClipIndex < _videoClipsData.length
        ? _videoClipsData[_currentClipIndex]
        : null;
    final int videoTrimStartMs = (clip?['trimStartMs'] as num?)?.toInt() ?? 0;
    final int clipPos = (_controller?.value.position.inMilliseconds ?? 0) - videoTrimStartMs;
    return cumulativeMs + (clipPos > 0 ? clipPos : 0);
  }

  void _initController() async {
    final post = widget.post ?? {};
    final bool isFinalComposited = checkIsFinalComposited(post, videoUrl: widget.videoUrl);

    final rawClips = post['videoClips'] as List<dynamic>?;
    if (rawClips != null && rawClips.isNotEmpty) {
      _videoClipsData = List<Map<String, dynamic>>.from(rawClips);
    } else {
      _videoClipsData = [];
    }

    final localVid = post['localVideoPath']?.toString() ?? '';
    final bool hasLocalFile = localVid.isNotEmpty &&
        !localVid.startsWith('http') &&
        File(localVid).existsSync() &&
        File(localVid).lengthSync() > 1000;

    final String vUrl = post['videoUrl']?.toString() ?? widget.videoUrl;
    String path = '';
    if (hasLocalFile && _videoClipsData.length <= 1) {
      path = localVid;
    } else if (isFinalComposited && vUrl.isNotEmpty && vUrl.startsWith('http')) {
      path = vUrl;
    } else if (!isFinalComposited) {
      final resolved = resolveSourceVideo(post);
      if (resolved.isNotEmpty) {
        path = resolved;
      }
    }
    if (path.isEmpty) {
      path = widget.videoUrl;
    }
    if (path.isEmpty) {
      path = resolveSourceVideo(post);
    }

    final bool hasSelected = checkHasSelectedMusic(post);
    final bool isImage = checkIsImageMedia(post, videoUrl: path);
    final bool isVideo = !isImage;
    final double videoVol = resolveVideoVolume(post);
    final double musicVol = resolveMusicVolume(post);
    final int trimStartMs = (post['trimStartMs'] as num?)?.toInt() ?? 0;
    final int trimDurationMs = resolveMusicTrimDurationMs(post);
    final int musicStopAtMs = trimStartMs + trimDurationMs;
    final int imageDurationMs = resolveImageDurationMs(post);

    debugPrint('[MusicTrim] SCREEN = HOME');
    debugPrint('[MusicTrim] MODE = ${isFinalComposited ? "FINAL" : (hasSelected ? "PENDING" : "ORIGINAL_ONLY")}');
    debugPrint('[MusicTrim] postId = ${post['id']}');
    debugPrint('[MusicTrim] isVideo = $isVideo');
    debugPrint('[MusicTrim] hasSelected = $hasSelected');
    debugPrint('[MusicTrim] isFinalComposited = $isFinalComposited');
    debugPrint('[MusicTrim] videoVolume = $videoVol');
    debugPrint('[MusicTrim] musicVolume = $musicVol');
    debugPrint('[MusicTrim] trimStartMs = $trimStartMs');
    debugPrint('[MusicTrim] trimDurationMs = $trimDurationMs');
    debugPrint('[MusicTrim] localVideoPath = $localVid');
    debugPrint('[MusicTrim] resolvedVideoPath = $path');

    if (_videoClipsData.length > 1 && !isFinalComposited) {
      if (hasSelected) {
        _isPlayingWithExternalAudio = true;
        _initExternalAudio(post, trimStartMs);
      } else {
        _isPlayingWithExternalAudio = false;
        _bgAudioPlayer?.stop();
        _bgAudioPlayer?.dispose();
        _bgAudioPlayer = null;
      }
      await _loadClipAtIndex(_currentClipIndex);
      return;
    }

    // Priority 1: Image media (Pending or Final, with or without music)
    if (isImage) {
      final imagePath = resolveImagePath(post);
      if (hasSelected && !isFinalComposited) {
        _isPlayingWithExternalAudio = true;
        _initExternalAudio(post, trimStartMs);
        _startImageLoopTimer(imageDurationMs, trimStartMs);
      } else {
        _isPlayingWithExternalAudio = false;
        _bgAudioPlayer?.stop();
        _bgAudioPlayer?.dispose();
        _bgAudioPlayer = null;
      }

      if (mounted) {
        setState(() {
          _isInitialized = true;
        });
        if (widget.isTabActive && _isVisible && _isPlayingWithExternalAudio && _bgAudioPlayer != null) {
          FeedVideoManager.setActive(widget.videoUrl, null, audioPlayer: _bgAudioPlayer);
          _bgAudioPlayer?.resume();
        }
      }
      return;
    }

    if (hasSelected && !isFinalComposited) {
      _isPlayingWithExternalAudio = true;
      _initExternalAudio(post, trimStartMs);
    } else {
      _isPlayingWithExternalAudio = false;
      _bgAudioPlayer?.stop();
      _bgAudioPlayer?.dispose();
      _bgAudioPlayer = null;
    }

    await _loadVideoFromPath(path, null);
  }

  Future<void> _loadClipAtIndex(int index) async {
    if (index < 0 || index >= _videoClipsData.length) return;
    _currentClipIndex = index;
    final clip = _videoClipsData[index];
    final post = widget.post ?? {};
    final bool isFinal = checkIsFinalComposited(post, videoUrl: widget.videoUrl);
    final path = (clip['mediaPath'] ??
        clip['path'] ??
        clip['localPath'] ??
        clip['imagePath'] ??
        clip['localImagePath'] ??
        clip['mockUrl'] ??
        clip['videoUrl'] ??
        clip['video_url'] ??
        clip['mediaUrl'] ??
        post['videoUrl'] ??
        post['video_url'] ??
        post['mediaUrl'] ??
        '').toString();

    final String cleanPath = path.startsWith('file://') ? path.replaceFirst('file://', '') : path;
    final bool isClipImage = !isFinal && (
        (clip['isVideo'] == false) ||
        cleanPath.toLowerCase().endsWith('.jpg') ||
        cleanPath.toLowerCase().endsWith('.jpeg') ||
        cleanPath.toLowerCase().endsWith('.png') ||
        cleanPath.toLowerCase().endsWith('.webp')
    );

    if (isClipImage) {
      _imageClipTimer?.cancel();
      _controller?.removeListener(_videoListener);
      _controller?.pause();
      _controller?.dispose();
      _controller = null;

      final int trimStart = (clip['trimStartMs'] as num?)?.toInt() ?? 0;
      final int trimEnd = (clip['trimEndMs'] as num?)?.toInt() ?? ((clip['sourceDurationMs'] as num?)?.toInt() ?? 5000);
      final double speed = (clip['speed'] as num?)?.toDouble() ?? 1.0;
      final int rawDur = (trimEnd > trimStart) ? (trimEnd - trimStart) : 5000;
      final int durMs = ((rawDur > 0 ? rawDur : 5000) / (speed > 0 ? speed : 1.0)).round();

      if (mounted) {
        setState(() {
          _isInitialized = true;
        });
      }

      if (_isPlayingWithExternalAudio && _bgAudioPlayer != null && widget.isTabActive && _isVisible) {
        FeedVideoManager.setActive(widget.videoUrl, null, audioPlayer: _bgAudioPlayer);
        _bgAudioPlayer!.resume();
      }

      _imageClipTimer = Timer(Duration(milliseconds: durMs), () {
        if (mounted && _videoClipsData.length > 1 && !checkIsFinalComposited(widget.post, videoUrl: widget.videoUrl)) {
          _currentClipIndex = (_currentClipIndex + 1) % _videoClipsData.length;
          if (_currentClipIndex == 0 && _isPlayingWithExternalAudio && _bgAudioPlayer != null) {
            final int musicStartMs = (widget.post?['trimStartMs'] as num?)?.toInt() ?? 0;
            _bgAudioPlayer!.seek(Duration(milliseconds: musicStartMs)).then((_) {
              if (widget.isTabActive && _isVisible && mounted && _bgAudioPlayer != null) {
                _bgAudioPlayer!.resume();
              }
            });
          }
          _loadClipAtIndex(_currentClipIndex);
        }
      });
      return;
    }

    _imageClipTimer?.cancel();
    _imageClipTimer = null;
    await _loadVideoFromPath(path, clip);
  }

  Future<void> _loadVideoFromPath(String path, Map<String, dynamic>? clipData) async {
    if (path.isEmpty) return;
    String cleanPath = path.trim();
    if (cleanPath.startsWith('file://')) {
      cleanPath = cleanPath.replaceFirst('file://', '');
    }
    final post = widget.post ?? {};
    final localVid = post['localVideoPath']?.toString() ?? '';
    final bool hasLocalFile = localVid.isNotEmpty &&
        !localVid.startsWith('http') &&
        File(localVid).existsSync() &&
        File(localVid).lengthSync() > 1000;
    if (hasLocalFile && _videoClipsData.length <= 1) {
      cleanPath = localVid;
    }
    final bool isFinalComposited = checkIsFinalComposited(post, videoUrl: widget.videoUrl);
    final double videoVol = resolveVideoVolume(post);
    final bool hasSelected = checkHasSelectedMusic(post);
    final int trimStartMs = (post['trimStartMs'] as num?)?.toInt() ?? 0;

    final oldController = _controller;
    oldController?.removeListener(_videoListener);

    try {
      if (cleanPath.startsWith('http')) {
        final cachedInfo = await ReelsCacheManager.instance.getFileFromCache(cleanPath);
        if (cachedInfo != null && cachedInfo.file.existsSync() && cachedInfo.file.lengthSync() > 1000) {
          _controller = VideoPlayerController.file(cachedInfo.file);
        } else {
          _controller = VideoPlayerController.networkUrl(Uri.parse(cleanPath));
          ReelsCacheManager.instance.getSingleFile(cleanPath).catchError((_) => null);
        }
      } else {
        final file = File(cleanPath);
        if (file.existsSync()) {
          _controller = VideoPlayerController.file(file);
        } else {
          _controller = VideoPlayerController.networkUrl(Uri.parse(cleanPath));
        }
      }

      final bool isMultiClipPending = _videoClipsData.length > 1 && !isFinalComposited;
      await _controller!.initialize();
      _controller!.setLooping(!isMultiClipPending);
      _controller!.addListener(_videoListener);

      final speed = (clipData?['speed'] as num?)?.toDouble() ?? 1.0;
      if (speed != 1.0 && speed > 0) {
        await _controller!.setPlaybackSpeed(speed);
      }

      final double effectiveControllerVol = isFinalComposited ? 1.0 : videoVol;
      await _controller!.setVolume(effectiveControllerVol);

      final int videoTrimStartMs = (clipData?['trimStartMs'] as num?)?.toInt() ?? 0;
      if (!isFinalComposited && videoTrimStartMs > 0) {
        await _controller!.seekTo(Duration(milliseconds: videoTrimStartMs));
      } else {
        await _controller!.seekTo(Duration.zero);
      }

      if (mounted) {
        setState(() {
          _isInitialized = true;
        });

        if (widget.isTabActive && _isVisible) {
          FeedVideoManager.setActive(widget.videoUrl, _controller, audioPlayer: _bgAudioPlayer, multiAudioPlayers: _multiAudioPlayers);
          _controller?.play();
        }
      }

      if (hasSelected && !isFinalComposited && _bgAudioPlayer == null && _multiAudioPlayers.isEmpty) {
        _isPlayingWithExternalAudio = true;
        _initExternalAudio(post, trimStartMs);
      } else if (_isPlayingWithExternalAudio && widget.isTabActive && _isVisible) {
        if (_multiAudioPlayers.isNotEmpty) {
          _syncAudioTracksForFeed(_controller?.value.position.inMilliseconds ?? 0);
        } else if (_bgAudioPlayer != null) {
          _bgAudioPlayer!.resume();
        }
      }
      oldController?.dispose();
    } catch (e) {
      debugPrint('FeedVideoPlayer error: $e');
      if (mounted) {
        setState(() {
          _isInitialized = false;
        });
      }
    }
  }

  Future<void> _initExternalAudio(Map<String, dynamic> post, int trimStartMs) async {
    _isFeedAudioReady = false;
    final int trimDurationMs = resolveMusicTrimDurationMs(post);
    final double musicVol = resolveMusicVolume(post);

    final rawClips = post['audioClips'];
    if (rawClips is List && rawClips.isNotEmpty) {
      _multiAudioClipsData = List<Map<String, dynamic>>.from(rawClips);
      for (final p in _multiAudioPlayers) {
        p.stop().catchError((_) {});
        p.dispose().catchError((_) {});
      }
      _multiAudioPlayers.clear();
      _feedAudioPlayingClips.clear();
      _feedAudioLoadingClips.clear();

      debugPrint('[MusicTrim] SCREEN = HOME | Found ${_multiAudioClipsData.length} multi-audio clips');
      for (int i = 0; i < _multiAudioClipsData.length; i++) {
        final ac = _multiAudioClipsData[i];
        final player = AudioPlayer();
        player.setAudioContext(AudioContext(
          android: const AudioContextAndroid(
            contentType: AndroidContentType.music,
            usageType: AndroidUsageType.media,
            audioFocus: AndroidAudioFocus.none,
          ),
          iOS: AudioContextIOS(
            category: AVAudioSessionCategory.ambient,
            options: const {},
          ),
        )).catchError((_) {});
        _multiAudioPlayers.add(player);

        final String? soundSource = ac['localPath']?.toString() ?? ac['audioPath']?.toString() ?? ac['audioUrl']?.toString();
        if (soundSource != null && soundSource.trim().isNotEmpty) {
          final src = soundSource.trim();
          Source source;
          if (src.startsWith('http')) {
            final cached = await AudioCacheManager.instance.getCachedFilePath(src);
            if (cached != null && File(cached).existsSync() && File(cached).lengthSync() > 1000) {
              source = DeviceFileSource(cached);
            } else {
              source = UrlSource(src);
              AudioCacheManager.instance.preCacheTrack(src).catchError((_) {});
            }
          } else if (File(src).existsSync()) {
            source = DeviceFileSource(src);
          } else {
            source = UrlSource(src);
          }

          await player.setSource(source);
          final double vol = (ac['volume'] as num?)?.toDouble() ?? musicVol;
          await player.setVolume(vol);
          await player.setReleaseMode(ReleaseMode.stop);
          final int clipTrimStart = (ac['trimStartMs'] as num?)?.toInt() ?? 0;
          final int startTime = (ac['startTimeMs'] as num?)?.toInt() ?? 0;
          final int durMs = (ac['durationMs'] as num?)?.toInt() ?? 0;
          debugPrint('[MusicTrim] SCREEN = HOME | Clip #$i: "${ac['audioName'] ?? 'Audio'}" | Timeline: ${startTime}ms - ${startTime + durMs}ms (${durMs}ms) | SourceTrim: ${clipTrimStart}ms');
          if (clipTrimStart > 0) {
            await player.seek(Duration(milliseconds: clipTrimStart));
          }
          if (startTime == 0 && widget.isTabActive && _isVisible) {
            _feedAudioPlayingClips.add(i);
            await player.resume();
          }
        }
      }

      if (mounted) {
        _isFeedAudioReady = true;
        _isPlayingWithExternalAudio = true;
        if (widget.isTabActive && _isVisible) {
          FeedVideoManager.setActive(widget.videoUrl, _controller, multiAudioPlayers: _multiAudioPlayers);
          if (_controller != null && !_controller!.value.isPlaying) {
            _controller!.play();
          }
          _syncAudioTracksForFeed(_controller?.value.position.inMilliseconds ?? 0);
        }
      }
      return;
    }

    try {
      final player = AudioPlayer();
      await player.setAudioContext(AudioContext(
        android: const AudioContextAndroid(
          contentType: AndroidContentType.music,
          usageType: AndroidUsageType.media,
          audioFocus: AndroidAudioFocus.none,
        ),
        iOS: AudioContextIOS(
          category: AVAudioSessionCategory.ambient,
          options: const {},
        ),
      ));

      _bgAudioPlayer = player;

      String? soundSource;
      if (rawClips is List && rawClips.isNotEmpty) {
        final first = rawClips.first;
        if (first is Map) {
          final lp = first['localPath']?.toString() ?? first['audioPath']?.toString();
          if (lp != null && lp.isNotEmpty && File(lp).existsSync()) {
            soundSource = lp;
          } else {
            soundSource = first['audioUrl']?.toString() ?? first['path']?.toString();
          }
        }
      }
      if (soundSource == null || soundSource.isEmpty) {
        final ap = post['audioPath']?.toString();
        if (ap != null && ap.isNotEmpty && File(ap).existsSync()) {
          soundSource = ap;
        } else {
          soundSource = post['audioUrl']?.toString() ?? post['soundUrl']?.toString();
        }
      }

      if (soundSource != null && soundSource.trim().isNotEmpty) {
        final src = soundSource.trim();
        Source source;
        if (src.startsWith('http')) {
          source = UrlSource(src);
        } else if (File(src).existsSync()) {
          source = DeviceFileSource(src);
        } else {
          source = UrlSource(src);
        }

        await player.setSource(source);
        await player.setVolume(musicVol);
        await player.setReleaseMode(ReleaseMode.stop);

        if (trimStartMs > 0) {
          await player.seek(Duration(milliseconds: trimStartMs));
        }

        final int musicStopAtMs = trimStartMs + trimDurationMs;
        _audioPosSub?.cancel();
        _audioPosSub = player.onPositionChanged.listen((pos) {
          if (pos.inMilliseconds >= musicStopAtMs) {
            player.pause();
            player.seek(Duration(milliseconds: trimStartMs));
          }
        });

        if (mounted && _isVisible && widget.isTabActive && (_controller == null || _controller!.value.isPlaying)) {
          FeedVideoManager.setActive(widget.videoUrl, _controller, audioPlayer: _bgAudioPlayer);
          await player.resume();
        }
      }
    } catch (e) {
      debugPrint("LOGCAT_DEBUG_UPLOAD: [HomePendingReel] Error setting up external audio: $e");
    }
  }

  void _videoListener() {
    if (_controller != null && _controller!.value.isInitialized && mounted) {
      if (_isPlayingWithExternalAudio) {
        final int timelinePosMs = _calculateReelTimelinePositionMs();
        if (_multiAudioPlayers.isNotEmpty) {
          if (_controller!.value.isPlaying && widget.isTabActive && _isVisible) {
            _syncAudioTracksForFeed(timelinePosMs);
          } else if (!_controller!.value.isPlaying) {
            for (final p in _multiAudioPlayers) {
              if (p.state == PlayerState.playing) {
                p.pause().catchError((_) {});
              }
            }
          }
        } else if (_bgAudioPlayer != null) {
          if (_controller!.value.isPlaying && _bgAudioPlayer!.state != PlayerState.playing) {
            _bgAudioPlayer!.resume();
          } else if (!_controller!.value.isPlaying && _bgAudioPlayer!.state == PlayerState.playing) {
            _bgAudioPlayer!.pause();
          }
        }
      }

      final post = widget.post ?? {};
      final bool isFinal = checkIsFinalComposited(post, videoUrl: widget.videoUrl);
      final clipData = _videoClipsData.isNotEmpty && _currentClipIndex < _videoClipsData.length
          ? _videoClipsData[_currentClipIndex]
          : null;
      final int videoTrimStartMs = (clipData?['trimStartMs'] as num?)?.toInt() ?? 0;
      final int videoTrimEndMs = (clipData?['trimEndMs'] as num?)?.toInt() ?? 0;
      final int posMs = _controller!.value.position.inMilliseconds;
      final int durMs = _controller!.value.duration.inMilliseconds;

      final isAtEnd = (!isFinal && videoTrimEndMs > 0 && posMs >= videoTrimEndMs) ||
          (durMs > 0 && (posMs >= durMs - 120 || (!_controller!.value.isPlaying && posMs >= durMs - 400)));

      if (isAtEnd) {
        if (_videoClipsData.length > 1 && !isFinal) {
          _currentClipIndex = (_currentClipIndex + 1) % _videoClipsData.length;
          debugPrint('[MusicTrim] SCREEN = HOME | Advanced to clip #$_currentClipIndex of ${_videoClipsData.length}');
          if (_currentClipIndex == 0 && _isPlayingWithExternalAudio) {
            if (_multiAudioPlayers.isNotEmpty) {
              _feedAudioLoadingClips.clear();
              _feedAudioPlayingClips.clear();
              for (int i = 0; i < _multiAudioPlayers.length && i < _multiAudioClipsData.length; i++) {
                final p = _multiAudioPlayers[i];
                final ac = _multiAudioClipsData[i];
                final int startTimeMs = (ac['startTimeMs'] as num?)?.toInt() ?? 0;
                final int trimStartMs = (ac['trimStartMs'] as num?)?.toInt() ?? 0;
                if (startTimeMs == 0 && widget.isTabActive && _isVisible && mounted) {
                  _feedAudioPlayingClips.add(i);
                  p.seek(Duration(milliseconds: trimStartMs)).then((_) {
                    if (widget.isTabActive && _isVisible && mounted && _feedAudioPlayingClips.contains(i)) {
                      p.resume();
                    }
                  });
                } else {
                  p.pause();
                  p.seek(Duration(milliseconds: trimStartMs));
                }
              }
            } else if (_bgAudioPlayer != null) {
              final int musicStartMs = (post['trimStartMs'] as num?)?.toInt() ?? 0;
              _bgAudioPlayer!.seek(Duration(milliseconds: musicStartMs)).then((_) {
                if (widget.isTabActive && _isVisible && mounted && _bgAudioPlayer != null) {
                  _bgAudioPlayer!.resume();
                }
              });
            }
          }
          _loadClipAtIndex(_currentClipIndex);
        } else {
          _controller!.seekTo(Duration(milliseconds: isFinal ? 0 : videoTrimStartMs)).then((_) {
            if (widget.isTabActive && _isVisible && mounted && _controller != null) {
              _controller!.play();
            }
          });
          if (_isPlayingWithExternalAudio) {
            if (_multiAudioPlayers.isNotEmpty) {
              _feedAudioLoadingClips.clear();
              _feedAudioPlayingClips.clear();
              for (int i = 0; i < _multiAudioPlayers.length && i < _multiAudioClipsData.length; i++) {
                final p = _multiAudioPlayers[i];
                final ac = _multiAudioClipsData[i];
                final int startTimeMs = (ac['startTimeMs'] as num?)?.toInt() ?? 0;
                final int trimStartMs = (ac['trimStartMs'] as num?)?.toInt() ?? 0;
                if (startTimeMs == 0 && widget.isTabActive && _isVisible && mounted) {
                  _feedAudioPlayingClips.add(i);
                  p.seek(Duration(milliseconds: trimStartMs)).then((_) {
                    if (widget.isTabActive && _isVisible && mounted && _feedAudioPlayingClips.contains(i)) {
                      p.resume();
                    }
                  });
                } else {
                  p.pause();
                  p.seek(Duration(milliseconds: trimStartMs));
                }
              }
            } else if (_bgAudioPlayer != null) {
              final int musicStartMs = (post['trimStartMs'] as num?)?.toInt() ?? 0;
              _bgAudioPlayer!.seek(Duration(milliseconds: musicStartMs)).then((_) {
                if (widget.isTabActive && _isVisible && mounted && _bgAudioPlayer != null) {
                  _bgAudioPlayer!.resume();
                }
              });
            }
          }
        }
      }
    }
  }

  @override
  void dispose() {
    if (FeedVideoManager.isActive(widget.videoUrl)) {
      FeedVideoManager.stopAll();
    }
    _audioPosSub?.cancel();
    _audioPosSub = null;
    _imageLoopTimer?.cancel();
    _imageLoopTimer = null;
    _imageClipTimer?.cancel();
    _imageClipTimer = null;
    _controller?.removeListener(_videoListener);
    _controller?.dispose();
    _bgAudioPlayer?.stop();
    _bgAudioPlayer?.dispose();
    _bgAudioPlayer = null;
    for (final p in _multiAudioPlayers) {
      p.stop().catchError((_) {});
      p.dispose().catchError((_) {});
    }
    _multiAudioPlayers.clear();
    _feedAudioPlayingClips.clear();
    _feedAudioLoadingClips.clear();
    super.dispose();
  }

  Widget _buildTextOverlays(List<dynamic> textClips) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final double parentW = constraints.maxWidth;
        final double parentH = constraints.maxHeight;
        final int currentPosMs = _calculateReelTimelinePositionMs();
        final activeClips = getActiveTextClipsFromList(
          textClips,
          Duration(milliseconds: currentPosMs),
          screen: 'HOME',
          mode: 'PENDING',
        );
        return Stack(
          fit: StackFit.expand,
          children: [
            for (final tc in activeClips)
              ReelTextOverlayWidget(
                clipData: tc is Map<String, dynamic> ? tc : Map<String, dynamic>.from(tc as Map),
                parentWidth: parentW,
                parentHeight: parentH,
              ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final post = widget.post ?? {};
    final bool isFinalComposited = checkIsFinalComposited(post, videoUrl: widget.videoUrl);
    final bool isImage = checkIsImageMedia(post, videoUrl: widget.videoUrl);
    final textClips = (post['textClips'] as List<dynamic>? ?? widget.post?['textClips'] as List<dynamic>?);
    final bool isPendingImageWithMusic = isImage && checkHasSelectedMusic(post) && !isFinalComposited;

    final bool isMultiClipPending = _videoClipsData.isNotEmpty && !isFinalComposited;
    final currentClipData = isMultiClipPending && _currentClipIndex < _videoClipsData.length
        ? _videoClipsData[_currentClipIndex]
        : null;
    final currentClipPath = (currentClipData?['mediaPath'] ??
        currentClipData?['path'] ??
        currentClipData?['localPath'] ??
        currentClipData?['imagePath'] ??
        currentClipData?['localImagePath'] ??
        currentClipData?['mockUrl'] ??
        '').toString();
    final cleanCurrentClipPath = currentClipPath.startsWith('file://') ? currentClipPath.replaceFirst('file://', '') : currentClipPath;
    final bool isCurrentClipImage = isMultiClipPending && (
        (currentClipData?['isVideo'] == false) ||
        cleanCurrentClipPath.toLowerCase().endsWith('.jpg') ||
        cleanCurrentClipPath.toLowerCase().endsWith('.jpeg') ||
        cleanCurrentClipPath.toLowerCase().endsWith('.png') ||
        cleanCurrentClipPath.toLowerCase().endsWith('.webp')
    );

    if (!_isInitialized || (_controller == null && !isImage && !isCurrentClipImage)) {
      final imgUrl = resolveImagePath(post);
      Widget imageWidget;
      if (imgUrl.isNotEmpty) {
        if (imgUrl.startsWith('/') || imgUrl.startsWith('file:')) {
          final filePath = imgUrl.startsWith('file:') ? imgUrl.replaceFirst('file://', '') : imgUrl;
          imageWidget = File(filePath).existsSync()
              ? Image.file(File(filePath), fit: BoxFit.contain, errorBuilder: (_, __, ___) => Container(color: Colors.black))
              : Container(color: Colors.black);
        } else {
          imageWidget = CachedNetworkImage(
            imageUrl: imgUrl,
            fit: BoxFit.contain,
            memCacheWidth: 1080,
            placeholder: (context, url) => Container(color: Colors.black),
            errorWidget: (context, url, error) => Container(color: Colors.black),
          );
        }
      } else {
        imageWidget = Container(color: Colors.black);
      }

      return Container(
        color: Colors.black,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Positioned.fill(child: imageWidget),
            const Center(
              child: SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(color: Color(0xFFFFD60A), strokeWidth: 2),
              ),
            ),
          ],
        ),
      );
    }

    if (isCurrentClipImage) {
      final cleanPath = currentClipPath.startsWith('file://') ? currentClipPath.replaceFirst('file://', '') : currentClipPath;
      final bool hasLocal = cleanPath.isNotEmpty && File(cleanPath).existsSync();
      final bool hasHttp = cleanPath.startsWith('http');

      Widget imageWidget;
      if (hasLocal) {
        imageWidget = Image.file(
          File(cleanPath),
          fit: BoxFit.contain,
          width: double.infinity,
          height: double.infinity,
          errorBuilder: (_, __, ___) => Container(color: Colors.black),
        );
      } else if (hasHttp) {
        imageWidget = CachedNetworkImage(
          imageUrl: cleanPath,
          fit: BoxFit.contain,
          width: double.infinity,
          height: double.infinity,
          memCacheWidth: 1080,
          placeholder: (context, url) => Container(color: Colors.black),
          errorWidget: (context, url, error) => Container(color: Colors.black),
        );
      } else {
        imageWidget = Container(color: Colors.black);
      }

      final activeClipData = _videoClipsData.isNotEmpty && _currentClipIndex < _videoClipsData.length
          ? _videoClipsData[_currentClipIndex]
          : (_videoClipsData.isNotEmpty ? _videoClipsData.first : null);
      final double clipScale = (activeClipData?['scale'] as num?)?.toDouble() ?? 1.0;
      final double clipRotation = (activeClipData?['rotation'] as num?)?.toDouble() ?? 0.0;
      final double clipOffsetX = (activeClipData?['offsetX'] as num?)?.toDouble() ?? 0.0;
      final double clipOffsetY = (activeClipData?['offsetY'] as num?)?.toDouble() ?? 0.0;

      if (!isFinalComposited && (clipScale != 1.0 || clipRotation != 0.0 || clipOffsetX != 0.0 || clipOffsetY != 0.0)) {
        imageWidget = Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..translate(clipOffsetX, clipOffsetY)
            ..scale(clipScale)
            ..rotateZ(clipRotation),
          child: imageWidget,
        );
      }

      return VisibilityDetector(
        key: ValueKey('feed_vis_clip_img_${widget.videoUrl}_${post['id']}_${_currentClipIndex}_${identityHashCode(this)}'),
        onVisibilityChanged: (visibilityInfo) {
          final visiblePercentage = visibilityInfo.visibleFraction * 100;
          if (visiblePercentage >= 35 && widget.isTabActive) {
            _isVisible = true;
            if (_isPlayingWithExternalAudio && _bgAudioPlayer != null) {
              FeedVideoManager.setActive(widget.videoUrl, null, audioPlayer: _bgAudioPlayer);
              _bgAudioPlayer?.resume();
            }
          } else if (visiblePercentage < 20 || !widget.isTabActive) {
            _isVisible = false;
            if (_isPlayingWithExternalAudio && _bgAudioPlayer != null) {
              _bgAudioPlayer?.pause();
            }
            if (FeedVideoManager.isActive(widget.videoUrl)) {
              FeedVideoManager.stopAll();
            }
          }
        },
        child: GestureDetector(
          onTap: () {
            if (widget.onTapNavigateToReels != null) {
              widget.onTapNavigateToReels!();
            }
          },
          child: Stack(
            fit: StackFit.expand,
            alignment: Alignment.center,
            children: [
              imageWidget,
              if (textClips != null && textClips.isNotEmpty && post['hasBurnedInText'] != true)
                _buildTextOverlays(textClips),
              if (_isPlayingWithExternalAudio && _bgAudioPlayer != null)
                Positioned(
                  bottom: 12,
                  right: 12,
                  child: GestureDetector(
                    onTap: () {
                      setState(() {
                        final currentVol = _bgAudioPlayer!.volume;
                        if (currentVol > 0.0) {
                          _bgAudioPlayer!.setVolume(0.0);
                        } else {
                          final savedVol = resolveMusicVolume(post);
                          _bgAudioPlayer!.setVolume(savedVol > 0 ? savedVol : 1.0);
                        }
                      });
                    },
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.6),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        (_bgAudioPlayer?.volume ?? 1.0) > 0.0 ? Icons.volume_up : Icons.volume_off,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    }

    if (isImage) {
      final imgUrl = resolveImagePath(post);
      final cleanPath = imgUrl.startsWith('file://') ? imgUrl.replaceFirst('file://', '') : imgUrl;
      final bool hasLocal = cleanPath.isNotEmpty && File(cleanPath).existsSync();
      final bool hasHttp = cleanPath.startsWith('http');

      Widget imageWidget;
      if (hasLocal) {
        imageWidget = Image.file(
          File(cleanPath),
          fit: BoxFit.contain,
          width: double.infinity,
          height: double.infinity,
          errorBuilder: (_, __, ___) => Container(color: Colors.black),
        );
      } else if (hasHttp) {
        imageWidget = CachedNetworkImage(
          imageUrl: cleanPath,
          fit: BoxFit.contain,
          width: double.infinity,
          height: double.infinity,
          memCacheWidth: 1080,
          placeholder: (context, url) => Container(color: Colors.black),
          errorWidget: (context, url, error) => Container(color: Colors.black),
        );
      } else {
        imageWidget = Container(color: Colors.black);
      }

      final activeClipData = _videoClipsData.isNotEmpty && _currentClipIndex < _videoClipsData.length
          ? _videoClipsData[_currentClipIndex]
          : (_videoClipsData.isNotEmpty ? _videoClipsData.first : null);
      final double clipScale = (activeClipData?['scale'] as num?)?.toDouble() ?? 1.0;
      final double clipRotation = (activeClipData?['rotation'] as num?)?.toDouble() ?? 0.0;
      final double clipOffsetX = (activeClipData?['offsetX'] as num?)?.toDouble() ?? 0.0;
      final double clipOffsetY = (activeClipData?['offsetY'] as num?)?.toDouble() ?? 0.0;

      if (!isFinalComposited && (clipScale != 1.0 || clipRotation != 0.0 || clipOffsetX != 0.0 || clipOffsetY != 0.0)) {
        imageWidget = Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..translate(clipOffsetX, clipOffsetY)
            ..scale(clipScale)
            ..rotateZ(clipRotation),
          child: imageWidget,
        );
      }

      return VisibilityDetector(
        key: ValueKey('feed_vis_img_${widget.videoUrl}_${post['id']}_${identityHashCode(this)}'),
        onVisibilityChanged: (visibilityInfo) {
          final visiblePercentage = visibilityInfo.visibleFraction * 100;
          if (visiblePercentage >= 35 && widget.isTabActive) {
            _isVisible = true;
            if (_isPlayingWithExternalAudio && _bgAudioPlayer != null) {
              FeedVideoManager.setActive(widget.videoUrl, null, audioPlayer: _bgAudioPlayer);
              _bgAudioPlayer?.resume();
            }
          } else if (visiblePercentage < 20 || !widget.isTabActive) {
            _isVisible = false;
            if (_isPlayingWithExternalAudio && _bgAudioPlayer != null) {
              _bgAudioPlayer?.pause();
            }
            if (FeedVideoManager.isActive(widget.videoUrl)) {
              FeedVideoManager.stopAll();
            }
          }
        },
        child: GestureDetector(
          onTap: () {
            if (widget.onTapNavigateToReels != null) {
              widget.onTapNavigateToReels!();
            }
          },
          child: Stack(
            fit: StackFit.expand,
            alignment: Alignment.center,
            children: [
              imageWidget,
              if (textClips != null && textClips.isNotEmpty && post['hasBurnedInText'] != true)
                _buildTextOverlays(textClips),
              if (_isPlayingWithExternalAudio && _bgAudioPlayer != null)
                Positioned(
                  bottom: 12,
                  right: 12,
                  child: GestureDetector(
                    onTap: () {
                      setState(() {
                        final currentVol = _bgAudioPlayer!.volume;
                        if (currentVol > 0.0) {
                          _bgAudioPlayer!.setVolume(0.0);
                        } else {
                          final savedVol = resolveMusicVolume(post);
                          _bgAudioPlayer!.setVolume(savedVol > 0 ? savedVol : 1.0);
                        }
                      });
                    },
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.6),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        (_bgAudioPlayer?.volume ?? 1.0) > 0.0 ? Icons.volume_up : Icons.volume_off,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    }

    return VisibilityDetector(
      key: ValueKey('feed_vis_${widget.videoUrl}_${identityHashCode(this)}'),
      onVisibilityChanged: (visibilityInfo) {
        final visiblePercentage = visibilityInfo.visibleFraction * 100;
        if (visiblePercentage >= 35 && widget.isTabActive) {
          _isVisible = true;
          if (_isInitialized && _controller != null) {
            FeedVideoManager.setActive(widget.videoUrl, _controller!, audioPlayer: _bgAudioPlayer);
            if (!_controller!.value.isPlaying) {
              _controller!.play();
              _bgAudioPlayer?.resume();
              if (mounted) setState(() {});
            }
          }
        } else if (visiblePercentage < 20 || !widget.isTabActive) {
          _isVisible = false;
          if (_isInitialized && _controller != null && _controller!.value.isPlaying) {
            _controller!.pause();
            _bgAudioPlayer?.pause();
            if (mounted) setState(() {});
          }
          if (FeedVideoManager.isActive(widget.videoUrl)) {
            FeedVideoManager.stopAll();
          }
        }
      },
      child: GestureDetector(
        onTap: () {
          if (widget.onTapNavigateToReels != null) {
            widget.onTapNavigateToReels!();
          }
        },
        onLongPressStart: (_) {
          if (_controller != null && _controller!.value.isPlaying) {
            _controller!.pause();
            _bgAudioPlayer?.pause();
            if (mounted) setState(() {});
          }
        },
        onLongPressEnd: (_) {
          if (_controller != null && !_controller!.value.isPlaying && widget.isTabActive && _isVisible) {
            FeedVideoManager.setActive(widget.videoUrl, _controller!, audioPlayer: _bgAudioPlayer);
            _controller!.play();
            _bgAudioPlayer?.resume();
            if (mounted) setState(() {});
          }
        },
        onLongPressUp: () {
          if (_controller != null && !_controller!.value.isPlaying && widget.isTabActive && _isVisible) {
            FeedVideoManager.setActive(widget.videoUrl, _controller!, audioPlayer: _bgAudioPlayer);
            _controller!.play();
            _bgAudioPlayer?.resume();
            if (mounted) setState(() {});
          }
        },
        child: Stack(
          alignment: Alignment.center,
          children: [
            Builder(
              builder: (context) {
                final currentClipData = _videoClipsData.isNotEmpty && _currentClipIndex < _videoClipsData.length
                    ? _videoClipsData[_currentClipIndex]
                    : (_videoClipsData.isNotEmpty ? _videoClipsData.first : null);
                final double clipScale = (currentClipData?['scale'] as num?)?.toDouble() ?? 1.0;
                final double clipRotation = (currentClipData?['rotation'] as num?)?.toDouble() ?? 0.0;
                final double clipOffsetX = (currentClipData?['offsetX'] as num?)?.toDouble() ?? 0.0;
                final double clipOffsetY = (currentClipData?['offsetY'] as num?)?.toDouble() ?? 0.0;

                Widget videoWidget = AspectRatio(
                  aspectRatio: _controller!.value.aspectRatio > 0 ? _controller!.value.aspectRatio : 9 / 16,
                  child: VideoPlayer(_controller!),
                );
                if (!isFinalComposited && (clipScale != 1.0 || clipRotation != 0.0 || clipOffsetX != 0.0 || clipOffsetY != 0.0)) {
                  videoWidget = Transform(
                    alignment: Alignment.center,
                    transform: Matrix4.identity()
                      ..translate(clipOffsetX, clipOffsetY)
                      ..scale(clipScale)
                      ..rotateZ(clipRotation),
                    child: videoWidget,
                  );
                }

                return Center(child: videoWidget);
              },
            ),
            if (textClips != null && textClips.isNotEmpty && post['hasBurnedInText'] != true)
              _buildTextOverlays(textClips),
            if (!_controller!.value.isPlaying)
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(0.5),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.play_arrow, color: Colors.white, size: 30),
              ),
            // Floating Volume controller (Mute/Unmute speaker icon) at bottom right of feed card
            Positioned(
              bottom: 12,
              right: 12,
              child: GestureDetector(
                onTap: () {
                  final post = widget.post ?? {};
                  if (_isPlayingWithExternalAudio && _bgAudioPlayer != null) {
                    setState(() {
                      final currentVol = _bgAudioPlayer!.volume;
                      if (currentVol > 0.0) {
                        _bgAudioPlayer!.setVolume(0.0);
                      } else {
                        final savedVol = resolveMusicVolume(post);
                        _bgAudioPlayer!.setVolume(savedVol > 0 ? savedVol : 1.0);
                      }
                    });
                  } else if (_controller != null) {
                    setState(() {
                      final currentVol = _controller!.value.volume;
                      if (currentVol > 0.0) {
                        _controller!.setVolume(0.0);
                      } else {
                        final savedVol = resolveVideoVolume(post);
                        _controller!.setVolume(savedVol > 0 ? savedVol : 1.0);
                      }
                    });
                  }
                },
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.6),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    (_isPlayingWithExternalAudio ? (_bgAudioPlayer?.volume ?? 1.0) : (_controller?.value.volume ?? 1.0)) > 0.0
                        ? Icons.volume_up
                        : Icons.volume_off,
                    color: Colors.white,
                    size: 20,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ProfileReelsPlayerScreen extends StatefulWidget {
  final List<Map<String, dynamic>> reels;
  final int initialIndex;
  final VoidCallback? onReelDeleted;
  final bool autoOpenComments;

  const ProfileReelsPlayerScreen({
    Key? key,
    required this.reels,
    required this.initialIndex,
    this.onReelDeleted,
    this.autoOpenComments = false,
  }) : super(key: key);

  @override
  State<ProfileReelsPlayerScreen> createState() => _ProfileReelsPlayerScreenState();
}

class _ProfileReelsPlayerScreenState extends State<ProfileReelsPlayerScreen> {
  late PageController _pageController;
  late int _currentIndex;
  bool _hasDeletedReels = false;
  bool _isAddPageOpen = false;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    _pageController = PageController(initialPage: widget.initialIndex);
    if (widget.autoOpenComments && widget.reels.isNotEmpty && widget.initialIndex < widget.reels.length) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _showCommentsBottomSheet(context, widget.reels[widget.initialIndex]);
        }
      });
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return WillPopScope(
      onWillPop: () async {
        Navigator.pop(context, _hasDeletedReels);
        return false;
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back, color: Colors.white, size: 28),
            onPressed: () => Navigator.pop(context, _hasDeletedReels),
          ),
          title: const Text(
            'Reels',
            style: TextStyle(
              color: Colors.white,
              fontSize: 22,
              fontWeight: FontWeight.bold,
              shadows: [Shadow(color: Colors.black54, blurRadius: 4)],
            ),
          ),
          actions: const [
            SizedBox(width: 48),
          ],
        ),
        extendBodyBehindAppBar: true,
        body: widget.reels.isEmpty
            ? const Center(
                child: Text(
                  'No reels available',
                  style: TextStyle(color: Colors.white70, fontSize: 16),
                ),
              )
            : PageView.builder(
                controller: _pageController,
                scrollDirection: Axis.vertical,
                itemCount: widget.reels.length,
                onPageChanged: (index) {
                  setState(() {
                    _currentIndex = index;
                  });
                },
                itemBuilder: (context, index) {
                  final reelItem = widget.reels[index];
                  final reelId = reelItem['id']?.toString() ?? 'profile_reel_$index';
                  return ReelPlayer(
                    key: ValueKey('profile_reel_${reelId}_${checkIsFinalComposited(reelItem) ? 'final' : 'pending'}_${reelItem['videoUrl'] ?? ''}'),
                    reelData: reelItem,
                    isFocused: !_isAddPageOpen && _currentIndex == index,
                    onDelete: () {
                      final delId = reelItem['id']?.toString().trim() ?? '';
                      if (delId.isNotEmpty) {
                        HomeScreen.globalDeletedPostNotifier.value = delId;
                      }
                      setState(() {
                        _hasDeletedReels = true;
                        if (reelItem['id'] != null) {
                          widget.reels.removeWhere((r) => r['id']?.toString() == reelItem['id']?.toString());
                        } else if (index < widget.reels.length) {
                          widget.reels.removeAt(index);
                        }
                        if (widget.onReelDeleted != null) {
                          widget.onReelDeleted!();
                        }
                        if (widget.reels.isEmpty) {
                          Navigator.pop(context, true);
                        } else {
                          if (_currentIndex >= widget.reels.length) {
                            _currentIndex = widget.reels.length - 1;
                          }
                        }
                      });
                    },
                  );
                },
              ),
        bottomNavigationBar: _buildPlayerBottomNav(),
      ),
    );
  }

  Widget _buildPlayerBottomNav() {
    const Color activeColor = Colors.white;
    const Color inactiveColor = Colors.white54;
    const Color barBg = Colors.black;

    return Container(
      color: barBg,
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: SafeArea(
        top: false,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _buildPlayerNavItem(0, Icons.home, Icons.home_outlined, activeColor, inactiveColor),
            _buildPlayerNavItem(
              1,
              Icons.play_circle_filled,
              Icons.play_circle_outline,
              activeColor,
              inactiveColor,
              customIconBuilder: (color) => ReelTabIcon(color: color, size: 26),
            ),
            _buildPlayerCreateButton(),
            _buildPlayerNavItem(3, Icons.chat_bubble, Icons.chat_bubble_outline, activeColor, inactiveColor, svgAsset: 'assets/icons/chat.svg'),
            _buildPlayerNavItem(4, Icons.person, Icons.person_outline, activeColor, inactiveColor),
          ],
        ),
      ),
    );
  }

  Widget _buildPlayerNavItem(int index, IconData selectedIcon, IconData outlineIcon, Color activeCol, Color inactiveCol, {String? svgAsset, Widget Function(Color color)? customIconBuilder}) {
    final bool isActive = index == 1; // Play (Reels) tab is active
    final Color color = isActive ? activeCol : inactiveCol;
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          if (index == 1) return; // Already on Reels tab
          Navigator.pop(context, index);
        },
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

  Widget _buildPlayerCreateButton() {
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () async {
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
}

class EditProfileScreen extends StatefulWidget {
  final String currentName;
  final String currentBio;
  final String currentPhone;
  final String currentCategory;
  final String currentWebsite;
  final String currentEmail;
  final String currentPhotoUrl;
  final String currentCoverUrl;
  final Future<bool> Function(String name, String bio, String phone, String category, String website, String email, String userPhoto, String coverUrl) onSave;

  const EditProfileScreen({
    Key? key,
    required this.currentName,
    required this.currentBio,
    required this.currentPhone,
    required this.currentCategory,
    required this.currentWebsite,
    required this.currentEmail,
    required this.currentPhotoUrl,
    this.currentCoverUrl = '',
    required this.onSave,
  }) : super(key: key);

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  late TextEditingController _nameController;
  late TextEditingController _bioController;
  late TextEditingController _categoryController;
  late TextEditingController _phoneController;
  late TextEditingController _websiteController;
  late TextEditingController _emailController;
  late String _avatarUrl;
  late String _coverUrl;
  bool _isUploadingAvatar = false;
  bool _isUploadingCover = false;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.currentName);
    _bioController = TextEditingController(text: widget.currentBio);
    _categoryController = TextEditingController(text: widget.currentCategory);
    _phoneController = TextEditingController(text: widget.currentPhone);
    _websiteController = TextEditingController(text: widget.currentWebsite);
    _emailController = TextEditingController(text: widget.currentEmail);
    _avatarUrl = widget.currentPhotoUrl;
    String initialCover = widget.currentCoverUrl;
    if (initialCover.isNotEmpty && !initialCover.startsWith('http')) {
      initialCover = 'https://firebasestorage.googleapis.com/v0/b/${ApiConfig.storageBucket}/o/profile_covers%2F$initialCover';
    }
    _coverUrl = initialCover;
    _loadSavedMediaFromStorage();
  }

  Future<void> _loadSavedMediaFromStorage() async {
    final prefs = await SharedPreferences.getInstance();
    if (_coverUrl.isEmpty) {
      String savedCover = prefs.getString('shopCoverImage') ??
          prefs.getString('profile_cover_${widget.currentName}') ??
          prefs.getString('profile_cover_${_nameController.text.trim()}') ??
          '';
      if (savedCover.isNotEmpty) {
        if (!savedCover.startsWith('http')) {
          savedCover = 'https://firebasestorage.googleapis.com/v0/b/${ApiConfig.storageBucket}/o/profile_covers%2F$savedCover';
        }
        if (mounted) {
          setState(() {
            _coverUrl = savedCover;
          });
        }
      }
    }
    if (_avatarUrl.isEmpty) {
      final savedPhoto = prefs.getString('userPhoto') ??
          prefs.getString('profile_photo_${widget.currentName}') ??
          prefs.getString('profile_photo_${_nameController.text.trim()}') ??
          '';
      if (savedPhoto.isNotEmpty && mounted) {
        setState(() {
          _avatarUrl = savedPhoto;
        });
      }
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _bioController.dispose();
    _categoryController.dispose();
    _phoneController.dispose();
    _websiteController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _pickAndUploadCover() async {
    try {
      final picker = ImagePicker();
      final pickedFile = await picker.pickImage(source: ImageSource.gallery, imageQuality: 85);
      if (pickedFile == null) return;

      setState(() {
        _isUploadingCover = true;
      });

      final file = File(pickedFile.path);
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final fileName = "cover_${timestamp}.jpg";

      FirebaseStorage storage;
      try {
        storage = FirebaseStorage.instanceFor(bucket: ApiConfig.storageBucket);
      } catch (_) {
        storage = FirebaseStorage.instance;
      }

      try {
        final storageRef = storage.ref().child('profile_covers/$fileName');
        debugPrint("FIREBASE_STORAGE: Uploading cover to Firebase Storage...");
        final uploadTask = await storageRef.putFile(
          file,
          SettableMetadata(contentType: 'image/jpeg'),
        );
        final downloadUrl = await uploadTask.ref.getDownloadURL();
        if (mounted) {
          setState(() {
            _coverUrl = downloadUrl;
          });
        }
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('shopCoverImage', downloadUrl);
        await prefs.setString('profile_cover_${widget.currentName}', downloadUrl);
        await prefs.setString('profile_cover_${_nameController.text.trim()}', downloadUrl);
        debugPrint("FIREBASE_STORAGE: Cover upload successful! Permanent URL: $_coverUrl");
      } catch (fbErr) {
        debugPrint("FIREBASE_STORAGE: Storage bucket cover upload error: $fbErr. Retrying default bucket...");
        try {
          final fallbackRef = FirebaseStorage.instance.ref().child('profile_covers/$fileName');
          final uploadTask = await fallbackRef.putFile(
            file,
            SettableMetadata(contentType: 'image/jpeg'),
          );
          final downloadUrl = await uploadTask.ref.getDownloadURL();
          if (mounted) {
            setState(() {
              _coverUrl = downloadUrl;
            });
          }
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('shopCoverImage', downloadUrl);
          await prefs.setString('profile_cover_${widget.currentName}', downloadUrl);
          await prefs.setString('profile_cover_${_nameController.text.trim()}', downloadUrl);
        } catch (e2) {
          debugPrint("FIREBASE_STORAGE: Default bucket cover upload error: $e2");
        }
      }
    } catch (e) {
      debugPrint("Error picking/uploading cover: $e");
    } finally {
      if (mounted) {
        setState(() {
          _isUploadingCover = false;
        });
      }
    }
  }

  Future<void> _pickAndUploadAvatar() async {
    try {
      final picker = ImagePicker();
      final pickedFile = await picker.pickImage(source: ImageSource.gallery, imageQuality: 85);
      if (pickedFile == null) return;

      if (!mounted) return;
      final File? croppedFile = await Navigator.push<File>(
        context,
        MaterialPageRoute(
          builder: (context) => ProfileImageCropScreen(imageFile: File(pickedFile.path)),
        ),
      );

      if (croppedFile == null) return;

      setState(() {
        _isUploadingAvatar = true;
      });

      final file = croppedFile;
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final fileName = "avatar_${timestamp}.jpg";

      FirebaseStorage storage;
      try {
        storage = FirebaseStorage.instanceFor(bucket: ApiConfig.storageBucket);
      } catch (_) {
        storage = FirebaseStorage.instance;
      }

      try {
        final storageRef = storage.ref().child('profile_photos/$fileName');
        debugPrint("FIREBASE_STORAGE: Uploading avatar to Firebase Storage...");
        final uploadTask = await storageRef.putFile(
          file,
          SettableMetadata(contentType: 'image/jpeg'),
        );
        final downloadUrl = await uploadTask.ref.getDownloadURL();
        if (mounted) {
          setState(() {
            _avatarUrl = downloadUrl;
          });
        }
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('userPhoto', downloadUrl);
        await prefs.setString('profile_photo_${widget.currentName}', downloadUrl);
        await prefs.setString('profile_photo_${_nameController.text.trim()}', downloadUrl);
        debugPrint("FIREBASE_STORAGE: Avatar upload successful! Permanent URL: $_avatarUrl");
      } catch (fbErr) {
        debugPrint("FIREBASE_STORAGE: Storage bucket upload error: $fbErr. Retrying default bucket...");
        try {
          final fallbackRef = FirebaseStorage.instance.ref().child('profile_photos/$fileName');
          final uploadTask = await fallbackRef.putFile(
            file,
            SettableMetadata(contentType: 'image/jpeg'),
          );
          final downloadUrl = await uploadTask.ref.getDownloadURL();
          if (mounted) {
            setState(() {
              _avatarUrl = downloadUrl;
            });
          }
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('userPhoto', downloadUrl);
          await prefs.setString('profile_photo_${widget.currentName}', downloadUrl);
          await prefs.setString('profile_photo_${_nameController.text.trim()}', downloadUrl);
        } catch (e2) {
          debugPrint("FIREBASE_STORAGE: Default bucket avatar upload error: $e2");
        }
      }
    } catch (e) {
      debugPrint("Error picking/uploading avatar: $e");
    } finally {
      if (mounted) {
        setState(() {
          _isUploadingAvatar = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.close, color: Colors.white, size: 28),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Edit profile',
          style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold),
        ),
        actions: [
          if (_isSaving)
            const Center(
              child: Padding(
                padding: EdgeInsets.only(right: 16.0),
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(color: Color(0xFFE9610B), strokeWidth: 2),
                ),
              ),
            )
          else
            IconButton(
              icon: const Icon(Icons.check, color: Color(0xFFE9610B), size: 28),
              onPressed: () async {
                debugPrint("LOGCAT_DEBUG: [EditProfileScreen] Save checkmark pressed. Name='${_nameController.text.trim()}', Bio='${_bioController.text.trim()}', Phone='${_phoneController.text.trim()}', Category='${_categoryController.text.trim()}', Cover='$_coverUrl', Avatar='$_avatarUrl'");
                setState(() => _isSaving = true);
                final prefs = await SharedPreferences.getInstance();
                if (_coverUrl.isNotEmpty) {
                  await prefs.setString('shopCoverImage', _coverUrl);
                  await prefs.setString('profile_cover_${_nameController.text.trim()}', _coverUrl);
                  await prefs.setString('profile_cover_${widget.currentName}', _coverUrl);
                }
                if (_avatarUrl.isNotEmpty) {
                  await prefs.setString('userPhoto', _avatarUrl);
                  await prefs.setString('profile_photo_${_nameController.text.trim()}', _avatarUrl);
                  await prefs.setString('profile_photo_${widget.currentName}', _avatarUrl);
                }
                final success = await widget.onSave(
                  _nameController.text.trim(),
                  _bioController.text.trim(),
                  _phoneController.text.trim(),
                  _categoryController.text.trim(),
                  _websiteController.text.trim(),
                  _emailController.text.trim(),
                  _avatarUrl,
                  _coverUrl,
                );
                debugPrint("LOGCAT_DEBUG: [EditProfileScreen] widget.onSave completed with success=$success");
                if (mounted) {
                  setState(() => _isSaving = false);
                  if (success) {
                    Navigator.pop(context, _coverUrl);
                  }
                }
              },
            ),
        ],
      ),
      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1. Cover Image Banner + Overlapping Profile Avatar Section
            Stack(
              alignment: Alignment.topCenter,
              clipBehavior: Clip.none,
              children: [
                // Cover Image Banner
                GestureDetector(
                  onTap: _pickAndUploadCover,
                  child: Container(
                    height: 140,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      color: const Color(0xFF1E1E1E),
                      border: Border.all(color: Colors.white12),
                      image: (_coverUrl.isNotEmpty && _coverUrl.startsWith('http') && !_coverUrl.contains('photo-1504674900247') && !_coverUrl.contains('photo-1517248135467'))
                          ? DecorationImage(
                              image: NetworkImage(_coverUrl),
                              fit: BoxFit.cover,
                            )
                          : const DecorationImage(
                              image: AssetImage('assets/icons/cover_placeholder.png'),
                              fit: BoxFit.cover,
                            ),
                    ),
                    child: Stack(
                      children: [
                        if (_isUploadingCover)
                          Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(16),
                              color: Colors.black54,
                            ),
                            child: const Center(
                              child: CircularProgressIndicator(color: Color(0xFFE9610B)),
                            ),
                          ),
                        // Top-right Cover change badge
                        Positioned(
                          top: 10,
                          right: 10,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: Colors.black.withOpacity(0.7),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: Colors.white24),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: const [
                                Icon(Icons.camera_alt, color: Colors.white, size: 14),
                                SizedBox(width: 4),
                                Text(
                                  'Cover',
                                  style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // Overlapping Avatar and Edit Button
                Padding(
                  padding: const EdgeInsets.only(top: 85),
                  child: Column(
                    children: [
                      GestureDetector(
                        onTap: _pickAndUploadAvatar,
                        child: Container(
                          width: 86,
                          height: 86,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: const Color(0xFF121212),
                            border: Border.all(color: Colors.black, width: 3.5),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withOpacity(0.5),
                                blurRadius: 8,
                                offset: const Offset(0, 4),
                              ),
                            ],
                            image: DecorationImage(
                              image: (_avatarUrl.isNotEmpty && _avatarUrl.startsWith('http') && !_avatarUrl.contains('photo-1568901346375'))
                                  ? NetworkImage(_avatarUrl) as ImageProvider
                                  : const AssetImage('assets/icons/avatar_placeholder.png'),
                              fit: BoxFit.cover,
                            ),
                          ),
                          child: _isUploadingAvatar
                              ? Container(
                                  decoration: const BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: Colors.black54,
                                  ),
                                  child: const Center(
                                    child: CircularProgressIndicator(color: Color(0xFFE9610B)),
                                  ),
                                )
                              : null,
                        ),
                      ),
                      const SizedBox(height: 8),
                      GestureDetector(
                        onTap: _pickAndUploadAvatar,
                        child: const Text(
                          'Edit picture or avatar',
                          style: TextStyle(
                            color: Color(0xFF3897F0),
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),

            // Name Field
            _buildInstagramTextField('Name', _nameController),

            // Bio Field
            _buildInstagramTextField('Bio', _bioController, maxLines: 3),

            // Category Field
            _buildInstagramTextField('Category', _categoryController),

            // Phone Field
            _buildInstagramTextField('Phone Number', _phoneController),

            // Website Field
            _buildInstagramTextField('Website', _websiteController),

            // Email Field
            _buildInstagramTextField('Email Address', _emailController),

            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }

  Widget _buildInstagramTextField(String label, TextEditingController controller, {int maxLines = 1}) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF1C1C1E),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(color: Colors.white54, fontSize: 11),
          ),
          const SizedBox(height: 2),
          TextField(
            controller: controller,
            style: const TextStyle(color: Colors.white, fontSize: 16),
            maxLines: maxLines,
            decoration: const InputDecoration(
              isDense: true,
              contentPadding: EdgeInsets.zero,
              border: InputBorder.none,
            ),
          ),
        ],
      ),
    );
  }
}

class SavedReelsScreen extends StatefulWidget {
  const SavedReelsScreen({Key? key}) : super(key: key);

  @override
  State<SavedReelsScreen> createState() => _SavedReelsScreenState();
}

class _SavedReelsScreenState extends State<SavedReelsScreen> {
  List<Map<String, dynamic>> _savedReels = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadSavedReels();
  }

  Future<void> _loadSavedReels() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedJson = prefs.getString('saved_reels_json');
      if (savedJson != null && savedJson.isNotEmpty) {
        final List<dynamic> decoded = jsonDecode(savedJson);
        if (mounted) {
          setState(() {
            _savedReels = List<Map<String, dynamic>>.from(decoded);
            _isLoading = false;
          });
          return;
        }
      }
    } catch (e) {
      debugPrint('Load saved reels error: $e');
    }
    if (mounted) {
      setState(() {
        _savedReels = [];
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        elevation: 0,
        title: const Text('Saved Reels', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: Color(0xFFFFB800)))
          : (_savedReels.isEmpty
              ? const Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.bookmark_border, color: Colors.white38, size: 64),
                      SizedBox(height: 16),
                      Text(
                        'No saved reels yet',
                        style: TextStyle(color: Colors.white70, fontSize: 18, fontWeight: FontWeight.bold),
                      ),
                      SizedBox(height: 8),
                      Text(
                        'Save reels by tapping the bookmark icon while watching!',
                        style: TextStyle(color: Colors.white38, fontSize: 13),
                      ),
                    ],
                  ),
                )
              : GridView.builder(
                  padding: const EdgeInsets.all(4.0),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    crossAxisSpacing: 3.0,
                    mainAxisSpacing: 3.0,
                    childAspectRatio: 1.0,
                  ),
                  itemCount: _savedReels.length,
                  itemBuilder: (context, index) {
                    final item = _savedReels[index];
                    final imageUrl = item['imageUrl']?.toString() ?? '';
                    final videoUrl = item['videoUrl']?.toString() ?? '';

                    return GestureDetector(
                      onTap: () async {
                        final dynamic navResult = await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => ProfileReelsPlayerScreen(
                              reels: _savedReels,
                              initialIndex: index,
                            ),
                          ),
                        );
                        if (navResult is int && mounted) {
                          Navigator.pop(context, navResult);
                        }
                      },
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          imageUrl.isNotEmpty
                              ? Image.network(imageUrl, fit: BoxFit.cover)
                              : Container(color: Colors.grey[900]),
                          if (videoUrl.isNotEmpty)
                            const Positioned(
                              top: 6,
                              right: 6,
                              child: Icon(Icons.play_arrow, color: Colors.white, size: 20),
                            ),
                        ],
                      ),
                    );
                  },
                )),
    );
  }
}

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
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        elevation: 0,
        title: const Text(
          'Favourites',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 20,
          ),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: const Color(0xFFFFB800),
          indicatorWeight: 3,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white54,
          labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
          tabs: [
            Tab(text: 'All (${_allFavourites.length})'),
            Tab(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.movie_creation_outlined, size: 16),
                  const SizedBox(width: 6),
                  Text('Reels (${_reels.length})'),
                ],
              ),
            ),
            Tab(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.grid_on_rounded, size: 16),
                  const SizedBox(width: 6),
                  Text('Posts (${_posts.length})'),
                ],
              ),
            ),
          ],
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: Color(0xFFFFB800)))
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
                  color: Colors.white.withOpacity(0.06),
                ),
                child: const Icon(Icons.favorite_border, color: Colors.white38, size: 56),
              ),
              const SizedBox(height: 18),
              Text(
                emptyTitle,
                style: const TextStyle(color: Colors.white70, fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text(
                emptySubtitle,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white38, fontSize: 13),
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadFavourites,
      color: const Color(0xFFFFB800),
      child: GridView.builder(
        padding: const EdgeInsets.all(4.0),
        physics: const AlwaysScrollableScrollPhysics(),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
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
          final bool isHttpImg = cleanImg.startsWith('http');
          final bool isLocalImg = cleanImg.isNotEmpty && !isHttpImg && File(cleanImg).existsSync();
          final bool isImage = checkIsImageMedia(item);

          Widget thumbnailWidget;
          if (isHttpImg) {
            thumbnailWidget = CachedNetworkImage(
              imageUrl: cleanImg,
              fit: BoxFit.cover,
              placeholder: (_, __) => Container(color: Colors.grey[900]),
              errorWidget: (_, __, ___) {
                if (rawVideoUrl.isNotEmpty) {
                  return VideoThumbnailTile(videoUrl: rawVideoUrl, fallbackImageUrl: cleanImg);
                }
                return Container(color: Colors.grey[900]);
              },
            );
          } else if (isLocalImg) {
            thumbnailWidget = Image.file(
              File(cleanImg),
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => Container(color: Colors.grey[900]),
            );
          } else if (rawVideoUrl.isNotEmpty) {
            thumbnailWidget = VideoThumbnailTile(videoUrl: rawVideoUrl, fallbackImageUrl: cleanImg);
          } else {
            thumbnailWidget = Container(color: Colors.grey[900]);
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

class SwipeToClaimButton extends StatefulWidget {
  final VoidCallback onClaim;
  const SwipeToClaimButton({Key? key, required this.onClaim}) : super(key: key);

  @override
  State<SwipeToClaimButton> createState() => _SwipeToClaimButtonState();
}

class _SwipeToClaimButtonState extends State<SwipeToClaimButton> {
  double _dragPosition = 4.0;
  bool _claimed = false;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxDrag = constraints.maxWidth - 58;
        return Container(
          height: 56,
          decoration: BoxDecoration(
            color: _claimed ? Colors.green : const Color(0xFFE9610B),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Stack(
            alignment: Alignment.centerLeft,
            children: [
              Center(
                child: Text(
                  _claimed ? 'Deal Claimed! 🎉' : 'Swipe to claim deal',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Positioned(
                left: _dragPosition,
                child: GestureDetector(
                  onHorizontalDragUpdate: (details) {
                    if (_claimed) return;
                    setState(() {
                      _dragPosition = (_dragPosition + details.delta.dx).clamp(4.0, maxDrag);
                    });
                  },
                  onHorizontalDragEnd: (details) {
                    if (_claimed) return;
                    if (_dragPosition >= maxDrag * 0.6) {
                      setState(() {
                        _dragPosition = maxDrag;
                        _claimed = true;
                      });
                      widget.onClaim();
                    } else {
                      setState(() {
                        _dragPosition = 4.0;
                      });
                    }
                  },
                  child: Container(
                    width: 50,
                    height: 48,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(8),
                      boxShadow: const [
                        BoxShadow(color: Colors.black26, blurRadius: 4, offset: Offset(0, 2)),
                      ],
                    ),
                    child: Icon(
                      _claimed ? Icons.check : Icons.keyboard_double_arrow_right,
                      color: _claimed ? Colors.green : const Color(0xFFE9610B),
                      size: 26,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class DealCardOverlay extends StatefulWidget {
  final Map<String, dynamic> post;

  const DealCardOverlay({Key? key, required this.post}) : super(key: key);

  @override
  State<DealCardOverlay> createState() => _DealCardOverlayState();
}

class _DealCardOverlayState extends State<DealCardOverlay> {
  @override
  Widget build(BuildContext context) {
    final title = widget.post['dealTitle']?.toString() ??
        widget.post['title']?.toString() ??
        'Curry, Rice & Naan Deal';
    final product = widget.post['buyProduct']?.toString() ??
        widget.post['productName']?.toString() ??
        widget.post['buy_product']?.toString() ??
        'Chicken Tikka Masala';
    final price = widget.post['dealPrice']?.toString() ??
        widget.post['price']?.toString() ??
        '£13.99';
    final description = widget.post['dealDescription']?.toString() ??
        widget.post['description']?.toString() ??
        'A feast of favourites, made for sharing. $title on $product. Terms apply.';

    // Dynamic Shop Details
    final rawShop = widget.post['username']?.toString() ??
        widget.post['userName']?.toString() ??
        widget.post['name']?.toString() ??
        widget.post['shopName']?.toString();
    final shopName = (rawShop != null && rawShop.trim().isNotEmpty) ? rawShop.trim() : 'Balt Shop';

    final userPhoto = widget.post['userPhoto']?.toString() ??
        widget.post['user_photo']?.toString() ??
        widget.post['profilePic']?.toString() ??
        widget.post['user_image']?.toString() ??
        '';

    final rawLocation = widget.post['location']?.toString() ??
        widget.post['city']?.toString() ??
        '1.2 miles away';
    final locationSub = rawLocation.contains('Sponsored')
        ? rawLocation
        : '$rawLocation · Sponsored deal';

    String formattedPrice = price.trim();
    if (formattedPrice.isNotEmpty &&
        !formattedPrice.startsWith('£') &&
        !formattedPrice.startsWith(r'$') &&
        RegExp(r'^\d').hasMatch(formattedPrice)) {
      formattedPrice = '£$formattedPrice';
    }
    if (formattedPrice.isEmpty) formattedPrice = '£13.99';

    return GestureDetector(
      onTap: () {
        showDealClaimBottomSheet(context, widget.post);
      },
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.grey[200]!),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.1),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            // Top Dark Warm Gradient Card Header
            Container(
              height: 150,
              padding: const EdgeInsets.all(16),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color(0xFF5A200B),
                    Color(0xFF2C0F06),
                  ],
                ),
              ),
              child: Stack(
                children: [
                  // Sun Graphic Background Accent
                  Positioned(
                    right: -20,
                    top: -10,
                    child: Container(
                      width: 120,
                      height: 120,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: const Color(0xFFF1AE3E).withOpacity(0.35),
                        border: Border.all(color: const Color(0xFFBC4C23).withOpacity(0.4), width: 12),
                      ),
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      // Gold LIMITED TIME Badge
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFAD055),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Text(
                          'LIMITED TIME',
                          style: TextStyle(
                            color: Color(0xFF301807),
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.4,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        title,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          height: 1.1,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '$product · $formattedPrice',
                        style: const TextStyle(
                          color: Color(0xFFF0D8C8),
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // Card Body with Shop Details & Action Bar
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Shop Avatar + Name + Subtitle Location Row
                  Row(
                    children: [
                      userPhoto.isNotEmpty
                          ? Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: const Color(0xFFFAF5EF),
                                border: Border.all(color: Colors.grey[200]!),
                                image: DecorationImage(
                                  image: NetworkImage(userPhoto),
                                  fit: BoxFit.cover,
                                ),
                              ),
                            )
                          : Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: const Color(0xFFFAF5EF),
                                border: Border.all(color: Colors.grey[200]!),
                              ),
                              child: const Center(
                                child: Icon(
                                  Icons.soup_kitchen_outlined,
                                  color: Color(0xFFB34B22),
                                  size: 20,
                                ),
                              ),
                            ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              shopName,
                              style: const TextStyle(
                                color: Color(0xFF1F291F),
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              locationSub,
                              style: const TextStyle(
                                color: Color(0xFF7A8A7A),
                                fontSize: 12,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // Description Text
                  Text(
                    description,
                    style: const TextStyle(
                      color: Color(0xFF3A4A3A),
                      fontSize: 13,
                      height: 1.4,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 10),

                  // Bottom Claim Action Ticket Box
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF2F5F2),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: const [
                        Icon(
                          Icons.confirmation_number_outlined,
                          color: Color(0xFF556655),
                          size: 18,
                        ),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Tap "Claim deal" and add eligible items to your basket',
                            style: TextStyle(
                              color: Color(0xFF556655),
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ProfileImageCropScreen extends StatefulWidget {
  final File imageFile;

  const ProfileImageCropScreen({Key? key, required this.imageFile}) : super(key: key);

  @override
  State<ProfileImageCropScreen> createState() => _ProfileImageCropScreenState();
}

class _ProfileImageCropScreenState extends State<ProfileImageCropScreen> {
  final TransformationController _transformationController = TransformationController();
  final GlobalKey _cropAreaKey = GlobalKey();
  ui.Image? _decodedImage;
  bool _isCropping = false;

  @override
  void initState() {
    super.initState();
    _loadImage();
  }

  Future<void> _loadImage() async {
    final bytes = await widget.imageFile.readAsBytes();
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    if (mounted) {
      setState(() {
        _decodedImage = frame.image;
      });
    }
  }

  @override
  void dispose() {
    _transformationController.dispose();
    super.dispose();
  }

  Future<void> _cropAndFinish() async {
    if (_decodedImage == null || _isCropping) return;
    setState(() => _isCropping = true);

    try {
      final boundary = _cropAreaKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary != null) {
        final ui.Image image = await boundary.toImage(pixelRatio: 3.0);
        final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
        if (byteData != null) {
          final croppedBytes = byteData.buffer.asUint8List();
          final tempDir = Directory.systemTemp;
          final croppedFile = File('${tempDir.path}/cropped_avatar_${DateTime.now().millisecondsSinceEpoch}.png');
          await croppedFile.writeAsBytes(croppedBytes);
          if (mounted) {
            Navigator.pop(context, croppedFile);
            return;
          }
        }
      }
    } catch (e) {
      debugPrint("Crop error: $e");
    } finally {
      if (mounted) setState(() => _isCropping = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.of(context).size;
    final cropDiameter = screenSize.width * 0.85;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.close, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Crop Profile Photo',
          style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
        ),
        actions: [
          if (_isCropping)
            const Center(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 16.0),
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                ),
              ),
            )
          else
            IconButton(
              icon: const Icon(Icons.check, color: Color(0xFF007AFF), size: 28),
              onPressed: _cropAndFinish,
            ),
        ],
      ),
      body: _decodedImage == null
          ? const Center(child: CircularProgressIndicator(color: Colors.white))
          : Stack(
              children: [
                Center(
                  child: RepaintBoundary(
                    key: _cropAreaKey,
                    child: SizedBox(
                      width: cropDiameter,
                      height: cropDiameter,
                      child: ClipOval(
                        child: Container(
                          color: Colors.black,
                          child: InteractiveViewer(
                            transformationController: _transformationController,
                            boundaryMargin: const EdgeInsets.all(600),
                            minScale: 0.1,
                            maxScale: 5.0,
                            clipBehavior: Clip.none,
                            child: Center(
                              child: RawImage(
                                image: _decodedImage,
                                fit: BoxFit.cover,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                // Circular Overlay Mask
                IgnorePointer(
                  child: CustomPaint(
                    size: Size.infinite,
                    painter: CircleCropOverlayPainter(cropSize: cropDiameter),
                  ),
                ),
                // Bottom Quick Controls Bar (Zoom Out, Reset, Zoom In)
                Positioned(
                  bottom: 30,
                  left: 0,
                  right: 0,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.zoom_out_rounded, color: Colors.white, size: 30),
                        tooltip: 'Zoom Out',
                        onPressed: () {
                          final matrix = _transformationController.value.clone();
                          matrix.scale(0.85);
                          _transformationController.value = matrix;
                        },
                      ),
                      TextButton.icon(
                        icon: const Icon(Icons.refresh_rounded, color: Colors.white70, size: 20),
                        label: const Text('Reset', style: TextStyle(color: Colors.white70, fontSize: 14)),
                        onPressed: () {
                          _transformationController.value = Matrix4.identity();
                        },
                      ),
                      IconButton(
                        icon: const Icon(Icons.zoom_in_rounded, color: Colors.white, size: 30),
                        tooltip: 'Zoom In',
                        onPressed: () {
                          final matrix = _transformationController.value.clone();
                          matrix.scale(1.18);
                          _transformationController.value = matrix;
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}

class CircleCropOverlayPainter extends CustomPainter {
  final double cropSize;

  CircleCropOverlayPainter({required this.cropSize});

  @override
  void paint(Canvas canvas, Size size) {
    final backgroundPaint = Paint()..color = Colors.black.withOpacity(0.70);
    final rect = Rect.fromLTWH(0, 0, size.width, size.height);
    final center = Offset(size.width / 2, size.height / 2);
    final circlePath = Path()..addOval(Rect.fromCircle(center: center, radius: cropSize / 2));
    final outerPath = Path()..addRect(rect);
    final overlayPath = Path.combine(PathOperation.difference, outerPath, circlePath);

    canvas.drawPath(overlayPath, backgroundPaint);

    final borderPaint = Paint()
      ..color = Colors.white70
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    canvas.drawCircle(center, cropSize / 2, borderPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class BaltMapLocationPickerScreen extends StatefulWidget {
  final String initialCity;
  const BaltMapLocationPickerScreen({super.key, required this.initialCity});

  @override
  State<BaltMapLocationPickerScreen> createState() => _BaltMapLocationPickerScreenState();
}

class _BaltMapLocationPickerScreenState extends State<BaltMapLocationPickerScreen> {
  static const String _googleMapsApiKey = 'AIzaSyASiTb1ARp9DmK4Z7sU65ICD6ukJztcsmo';
  final MapController _mapController = MapController();

  double _userLat = 13.0527;
  double _userLng = 80.2233;
  String _addressText = "Lakshmi Towers, Director's Colony, Kodambakkam, Chennai, Tamil Nadu";
  String _selectedPlaceName = 'Lakshmi Towers';
  bool _isLoading = false;
  int _selectedRecentIndex = 0;

  List<Map<String, String>> _recentSearches = [];
  static const String _keyRecentSearches = 'custom_map_recent_searches';

  @override
  void initState() {
    super.initState();
    debugPrint("LOGCAT_DEBUG: [BaltMap] Map screen opened. Initial City: ${widget.initialCity}");
    _loadRecentSearches();
    _autoDetectGpsLocation();
  }

  Future<void> _loadRecentSearches() async {
    final prefs = await SharedPreferences.getInstance();
    final jsonStr = prefs.getString(_keyRecentSearches);
    if (jsonStr != null && jsonStr.isNotEmpty) {
      try {
        final List<dynamic> list = json.decode(jsonStr);
        if (mounted) {
          setState(() {
            _recentSearches = list.map((item) => Map<String, String>.from(item)).toList();
          });
          debugPrint("LOGCAT_DEBUG: [BaltMap] Loaded ${_recentSearches.length} recent searches from SharedPreferences.");
        }
      } catch (e) {
        debugPrint('LOGCAT_DEBUG: [BaltMap] Error loading recent searches: $e');
      }
    }

    if (_recentSearches.isEmpty) {
      _recentSearches = [
        {
          'primary': 'Lakshmi Towers',
          'secondary': "Director's Colony, Kodambakkam, Chennai",
          'tag': 'Near You',
          'lat': '13.0527',
          'lng': '80.2233',
        },
        {
          'primary': 'Balt Rewards (Park Rd)',
          'secondary': '18-20, Park Rd, London, N8 8TD',
          'tag': 'Popular',
          'lat': '51.5833',
          'lng': '-0.1167',
        },
        {
          'primary': 'Balt Express (High St)',
          'secondary': '42 High Street, London, N8 7NX',
          'tag': 'Express',
          'lat': '51.5890',
          'lng': '-0.1120',
        },
        {
          'primary': 'Balt Superstore (Broadway)',
          'secondary': '105 Broadway, Crouch End, London, N8 8AA',
          'tag': 'Superstore',
          'lat': '51.5780',
          'lng': '-0.1240',
        },
      ];
    }
  }

  Future<void> _saveRecentSearch(Map<String, String> item) async {
    final prefs = await SharedPreferences.getInstance();
    _recentSearches.removeWhere((element) =>
        element['primary']?.toLowerCase() == item['primary']?.toLowerCase());
    _recentSearches.insert(0, item);
    if (_recentSearches.length > 10) {
      _recentSearches = _recentSearches.sublist(0, 10);
    }
    await prefs.setString(_keyRecentSearches, json.encode(_recentSearches));
    if (mounted) setState(() {});
    debugPrint("LOGCAT_DEBUG: [BaltMap] Saved recent search: '${item['primary']}' to SharedPreferences.");
  }

  Future<void> _openSearchPage() async {
    debugPrint("LOGCAT_DEBUG: [BaltMap] Opening SearchLocationScreen page...");
    final result = await Navigator.push<Map<String, String>>(
      context,
      MaterialPageRoute(builder: (context) => const SearchLocationScreen()),
    );

    if (result != null) {
      final primary = result['primary'] ?? '';
      final secondary = result['secondary'] ?? '';
      final lat = double.tryParse(result['lat'] ?? '') ?? 13.0527;
      final lng = double.tryParse(result['lng'] ?? '') ?? 80.2233;

      final fullAddress = primary + (secondary.isNotEmpty ? ', $secondary' : '');

      await _saveRecentSearch({
        'primary': primary,
        'secondary': secondary,
        'tag': result['tag'] ?? 'Saved',
        'lat': lat.toString(),
        'lng': lng.toString(),
      });

      setState(() {
        _selectedPlaceName = primary;
        _addressText = fullAddress;
        _userLat = lat;
        _userLng = lng;
        _selectedRecentIndex = 0;
      });

      debugPrint("LOGCAT_DEBUG: [BaltMap] Map moving to selected place: '$primary' (Lat: $lat, Lng: $lng)");
      _mapController.move(ll.LatLng(lat, lng), 14.0);
    }
  }

  Future<void> _autoDetectGpsLocation() async {
    debugPrint("LOGCAT_DEBUG: [BaltMap] Auto-detecting GPS location...");
    setState(() => _isLoading = true);
    try {
      final response = await http.get(Uri.parse('https://ipapi.co/json/')).timeout(const Duration(seconds: 4));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final city = data['city']?.toString() ?? 'Chennai';
        final region = data['region']?.toString() ?? 'Tamil Nadu';
        final country = data['country_name']?.toString() ?? 'India';
        final double? lat = (data['latitude'] as num?)?.toDouble();
        final double? lng = (data['longitude'] as num?)?.toDouble();

        if (mounted) {
          final address = '$region, $country';
          setState(() {
            _selectedPlaceName = city;
            _addressText = '$city, $address';
            if (lat != null && lng != null) {
              _userLat = lat;
              _userLng = lng;
            }
            _selectedRecentIndex = 0;
          });

          await _saveRecentSearch({
            'primary': city,
            'secondary': address,
            'tag': 'GPS',
            'lat': _userLat.toString(),
            'lng': _userLng.toString(),
          });

          debugPrint("LOGCAT_DEBUG: [BaltMap] GPS location detected: $city (Lat: $_userLat, Lng: $_userLng)");
          _mapController.move(ll.LatLng(_userLat, _userLng), 14.0);
        }
      }
    } catch (e) {
      debugPrint("LOGCAT_DEBUG: [BaltMap] GPS detection error: $e");
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: Stack(
        children: [
          // 1. FULL-SCREEN BACKGROUND MAP
          Positioned.fill(
            child: Stack(
              children: [
                FlutterMap(
                  mapController: _mapController,
                  options: MapOptions(
                    initialCenter: ll.LatLng(_userLat, _userLng),
                    initialZoom: 13.0,
                    onTap: (_, point) {
                      debugPrint("LOGCAT_DEBUG: [BaltMap] Map tapped at Lat: ${point.latitude}, Lng: ${point.longitude}");
                      setState(() {
                        _userLat = point.latitude;
                        _userLng = point.longitude;
                        _selectedPlaceName = "Selected Pin Location";
                        _addressText = "${_userLat.toStringAsFixed(4)}, ${_userLng.toStringAsFixed(4)}";
                      });
                      _mapController.move(point, 14.0);
                    },
                  ),
                  children: [
                    TileLayer(
                      urlTemplate: 'https://mt1.google.com/vt/lyrs=m&x={x}&y={y}&z={z}',
                      userAgentPackageName: 'balt.mydd.app',
                    ),
                    CircleLayer(
                      circles: [
                        CircleMarker(
                          point: ll.LatLng(_userLat, _userLng),
                          radius: 140,
                          useRadiusInMeter: false,
                          color: const Color(0xFF64C382).withOpacity(0.40),
                          borderColor: const Color(0xFF4CAE6B),
                          borderStrokeWidth: 2,
                        ),
                      ],
                    ),
                    MarkerLayer(
                      markers: [
                        Marker(
                          point: ll.LatLng(_userLat, _userLng),
                          width: 44,
                          height: 44,
                          child: Container(
                            decoration: BoxDecoration(
                              color: const Color(0xFFFF8000),
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 3),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(0xFFFF8000).withOpacity(0.4),
                                  blurRadius: 10,
                                  spreadRadius: 2,
                                ),
                              ],
                            ),
                            child: const Icon(Icons.location_on, color: Colors.white, size: 24),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),

                // Floating Circular Back Button
                Positioned(
                  top: MediaQuery.of(context).padding.top + 10,
                  left: 16,
                  child: Container(
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(color: Colors.black26, blurRadius: 6, offset: Offset(0, 2)),
                      ],
                    ),
                    child: IconButton(
                      icon: const Icon(Icons.arrow_back, color: Colors.black, size: 22),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // 2. EXPANDABLE DRAGGABLE BOTTOM SHEET
          DraggableScrollableSheet(
            initialChildSize: 0.58,
            minChildSize: 0.35,
            maxChildSize: 0.94,
            builder: (context, scrollController) {
              return Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.12),
                      blurRadius: 16,
                      offset: const Offset(0, -4),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    // Drag Handle Pill
                    const SizedBox(height: 10),
                    Container(
                      width: 44,
                      height: 5,
                      decoration: BoxDecoration(
                        color: const Color(0xFFCBD5E1),
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                    const SizedBox(height: 10),

                    // Header Title & GPS Button
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Row(
                        children: [
                          const Text(
                            'Select Location',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: Colors.black,
                            ),
                          ),
                          const Spacer(),
                          GestureDetector(
                            onTap: _autoDetectGpsLocation,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  colors: [Color(0xFFFF8000), Color(0xFFFA4716)],
                                ),
                                borderRadius: BorderRadius.circular(14),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(0xFFFA4716).withOpacity(0.3),
                                    blurRadius: 4,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: Row(
                                children: [
                                  if (_isLoading)
                                    const SizedBox(
                                      width: 14,
                                      height: 14,
                                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                                    )
                                  else
                                    const Icon(Icons.my_location, color: Colors.white, size: 14),
                                  const SizedBox(width: 5),
                                  const Text(
                                    'GPS',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // SEARCH BAR BUTTON (OPENS DEDICATED CUSTOM SEARCH PAGE MATCHING BALT APP)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: GestureDetector(
                        onTap: _openSearchPage,
                        child: Container(
                          height: 46,
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.search, color: Color(0xFF64748B), size: 20),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  _selectedPlaceName.isNotEmpty ? _selectedPlaceName : 'Search Location / Store',
                                  style: TextStyle(
                                    color: _selectedPlaceName.isNotEmpty ? Colors.black : const Color(0xFF94A3B8),
                                    fontSize: 14,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // RECENT SEARCHES LISTVIEW
                    Expanded(
                      child: ListView.builder(
                        controller: scrollController,
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        itemCount: _recentSearches.length,
                        itemBuilder: (context, index) {
                          final item = _recentSearches[index];
                          final isSelected = _selectedRecentIndex == index;

                          return _buildLocationItemCard(
                            item: item,
                            isSelected: isSelected,
                            onTap: () {
                              final primary = item['primary'] ?? '';
                              final secondary = item['secondary'] ?? '';
                              final lat = double.tryParse(item['lat'] ?? '') ?? 13.0527;
                              final lng = double.tryParse(item['lng'] ?? '') ?? 80.2233;

                              debugPrint("LOGCAT_DEBUG: [BaltMap] User tapped recent search item: '$primary' (Lat: $lat, Lng: $lng)");
                              setState(() {
                                _selectedRecentIndex = index;
                                _userLat = lat;
                                _userLng = lng;
                                _selectedPlaceName = primary;
                                _addressText = primary + (secondary.isNotEmpty ? ', $secondary' : '');
                              });
                              _mapController.move(ll.LatLng(lat, lng), 14.0);
                            },
                          );
                        },
                      ),
                    ),

                    // Sleek Black Pill Confirm Action Button
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                      child: Row(
                        children: [
                          Expanded(
                            child: SizedBox(
                              height: 52,
                              child: ElevatedButton(
                                onPressed: () {
                                  debugPrint("LOGCAT_DEBUG: [BaltMap] Confirmed 'Select Location': '$_selectedPlaceName'");
                                  Navigator.pop(context, _selectedPlaceName);
                                },
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF111111),
                                  elevation: 4,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(26),
                                  ),
                                ),
                                child: const Text(
                                  'Select Location',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Container(
                            height: 52,
                            width: 52,
                            decoration: BoxDecoration(
                              color: const Color(0xFFF1F5F9),
                              shape: BoxShape.circle,
                              border: Border.all(color: const Color(0xFFE2E8F0)),
                            ),
                            child: IconButton(
                              icon: const Icon(Icons.my_location, color: Colors.black87),
                              onPressed: _autoDetectGpsLocation,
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
        ],
      ),
    );
  }

  Widget _buildLocationItemCard({
    required Map<String, String> item,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    final primary = item['primary'] ?? '';
    final secondary = item['secondary'] ?? '';
    final tag = item['tag'] ?? 'Saved';

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFFFFF7ED) : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected ? const Color(0xFFFF8000) : const Color(0xFFE2E8F0),
            width: isSelected ? 2 : 1,
          ),
          boxShadow: [
            BoxShadow(
              color: isSelected
                  ? const Color(0xFFFF8000).withOpacity(0.12)
                  : Colors.black.withOpacity(0.03),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: isSelected ? const Color(0xFFFF8000) : const Color(0xFFF1F5F9),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.location_on,
                color: isSelected ? Colors.white : const Color(0xFF64748B),
                size: 22,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          primary,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: Colors.black,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? const Color(0xFFFF8000).withOpacity(0.15)
                              : const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          tag,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: isSelected
                                ? const Color(0xFFFF8000)
                                : const Color(0xFF64748B),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    secondary.isNotEmpty ? secondary : 'Selected Location',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF64748B),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class SearchLocationScreen extends StatefulWidget {
  const SearchLocationScreen({super.key});

  @override
  State<SearchLocationScreen> createState() => _SearchLocationScreenState();
}

class _SearchLocationScreenState extends State<SearchLocationScreen> {
  static const String _googleMapsApiKey = 'AIzaSyASiTb1ARp9DmK4Z7sU65ICD6ukJztcsmo';
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();

  bool _isSearching = false;
  Timer? _debounceTimer;

  List<Map<String, String>> _searchResults = [];
  List<Map<String, String>> _recentSearches = [];

  static const String _keyRecentSearches = 'custom_map_recent_searches';

  @override
  void initState() {
    super.initState();
    debugPrint("LOGCAT_DEBUG: [SearchLocationScreen] Screen opened.");
    _loadRecentSearches();
    _searchController.addListener(_onSearchQueryChanged);
  }

  Future<void> _loadRecentSearches() async {
    final prefs = await SharedPreferences.getInstance();
    final jsonStr = prefs.getString(_keyRecentSearches);
    if (jsonStr != null && jsonStr.isNotEmpty) {
      try {
        final List<dynamic> list = json.decode(jsonStr);
        if (mounted) {
          setState(() {
            _recentSearches = list.map((item) => Map<String, String>.from(item)).toList();
          });
          debugPrint("LOGCAT_DEBUG: [SearchLocationScreen] Loaded ${_recentSearches.length} recent searches from SharedPreferences.");
        }
      } catch (e) {
        debugPrint('LOGCAT_DEBUG: [SearchLocationScreen] Error loading recent searches: $e');
      }
    }
  }

  Future<void> _saveRecentSearch(Map<String, String> item) async {
    final prefs = await SharedPreferences.getInstance();
    _recentSearches.removeWhere((element) =>
        element['primary']?.toLowerCase() == item['primary']?.toLowerCase());
    _recentSearches.insert(0, item);
    if (_recentSearches.length > 10) {
      _recentSearches = _recentSearches.sublist(0, 10);
    }
    await prefs.setString(_keyRecentSearches, json.encode(_recentSearches));
    debugPrint("LOGCAT_DEBUG: [SearchLocationScreen] Saved recent search: '${item['primary']}' to SharedPreferences.");
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _searchController.removeListener(_onSearchQueryChanged);
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  void _onSearchQueryChanged() {
    final query = _searchController.text.trim();
    if (query.isEmpty) {
      setState(() {
        _searchResults = [];
        _isSearching = false;
      });
      return;
    }

    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 250), () {
      _performSearch(query);
    });
  }

  Future<void> _performSearch(String query) async {
    debugPrint("LOGCAT_DEBUG: [SearchLocationScreen] Performing search for: '$query'");
    setState(() => _isSearching = true);

    // 1. Google Places Autocomplete API
    try {
      final url = Uri.parse(
        'https://maps.googleapis.com/maps/api/place/autocomplete/json?input=${Uri.encodeComponent(query)}&key=$_googleMapsApiKey',
      );
      final response = await http.get(url);
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['status'] == 'OK' && data['predictions'] != null) {
          final List<dynamic> list = data['predictions'];
          final List<Map<String, String>> apiResults = list.map((item) {
            final structured = item['structured_formatting'] ?? {};
            return {
              'primary': (structured['main_text'] ?? item['description'] ?? '').toString(),
              'secondary': (structured['secondary_text'] ?? '').toString(),
              'place_id': (item['place_id'] ?? '').toString(),
              'tag': 'Result',
            };
          }).toList();

          if (mounted) {
            setState(() {
              _searchResults = apiResults;
              _isSearching = false;
            });
            debugPrint("LOGCAT_DEBUG: [SearchLocationScreen] Google Places API returned ${apiResults.length} results.");
            return;
          }
        }
      }
    } catch (e) {
      debugPrint('LOGCAT_DEBUG: [SearchLocationScreen] Google Places API error: $e');
    }

    // 2. OpenStreetMap Nominatim Fallback
    try {
      final url = Uri.parse(
        'https://nominatim.openstreetmap.org/search?q=${Uri.encodeComponent(query)}&format=json&addressdetails=1&limit=8',
      );
      final response = await http.get(url, headers: {'User-Agent': 'balt_reels_app/1.0'});
      if (response.statusCode == 200) {
        final List<dynamic> data = json.decode(response.body);
        if (data.isNotEmpty) {
          final List<Map<String, String>> results = data.map((item) {
            final displayName = (item['display_name'] ?? '').toString();
            final parts = displayName.split(',');
            final primary = parts.isNotEmpty ? parts.first.trim() : displayName;
            final secondary = parts.length > 1 ? parts.sublist(1).join(',').trim() : '';

            return {
              'primary': primary,
              'secondary': secondary,
              'tag': 'Result',
              'lat': (item['lat'] ?? '13.0527').toString(),
              'lng': (item['lon'] ?? '80.2233').toString(),
            };
          }).toList();

          if (mounted) {
            setState(() {
              _searchResults = results;
              _isSearching = false;
            });
            debugPrint("LOGCAT_DEBUG: [SearchLocationScreen] Nominatim API returned ${results.length} results.");
            return;
          }
        }
      }
    } catch (e) {
      debugPrint('LOGCAT_DEBUG: [SearchLocationScreen] Nominatim search error: $e');
    }

    if (mounted) setState(() => _isSearching = false);
  }

  Future<void> _selectLocation(Map<String, String> item) async {
    final placeId = item['place_id'];
    String primary = item['primary']!;
    String secondary = item['secondary'] ?? '';
    double lat = double.tryParse(item['lat'] ?? '') ?? 13.0527;
    double lng = double.tryParse(item['lng'] ?? '') ?? 80.2233;

    if (placeId != null && placeId.isNotEmpty) {
      try {
        final detailsUrl = Uri.parse(
          'https://maps.googleapis.com/maps/api/place/details/json?place_id=$placeId&fields=geometry,formatted_address,name&key=$_googleMapsApiKey',
        );
        final response = await http.get(detailsUrl);
        if (response.statusCode == 200) {
          final data = json.decode(response.body);
          if (data['status'] == 'OK' && data['result'] != null) {
            final result = data['result'];
            final location = result['geometry']['location'];
            lat = (location['lat'] as num).toDouble();
            lng = (location['lng'] as num).toDouble();
            primary = (result['name'] ?? primary).toString();
            secondary = (result['formatted_address'] ?? secondary).toString();
          }
        }
      } catch (e) {
        debugPrint('LOGCAT_DEBUG: [SearchLocationScreen] Place details error: $e');
      }
    }

    final selectedItem = {
      'primary': primary,
      'secondary': secondary,
      'tag': item['tag'] ?? 'Saved',
      'lat': lat.toString(),
      'lng': lng.toString(),
    };

    await _saveRecentSearch(selectedItem);
    debugPrint("LOGCAT_DEBUG: [SearchLocationScreen] Selected location: '$primary' (Lat: $lat, Lng: $lng)");

    if (mounted) {
      Navigator.pop(context, selectedItem);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 1,
        leading: Container(
          margin: const EdgeInsets.all(8),
          decoration: const BoxDecoration(
            color: Color(0xFFF1F5F9),
            shape: BoxShape.circle,
          ),
          child: IconButton(
            icon: const Icon(Icons.arrow_back, color: Colors.black, size: 20),
            onPressed: () => Navigator.pop(context),
          ),
        ),
        titleSpacing: 0,
        title: Container(
          height: 44,
          margin: const EdgeInsets.only(right: 16),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFFF8000), width: 1.5),
          ),
          child: Row(
            children: [
              const Icon(Icons.search, color: Color(0xFFFF8000), size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _searchController,
                  focusNode: _searchFocusNode,
                  autofocus: true,
                  style: const TextStyle(color: Colors.black, fontSize: 15, fontWeight: FontWeight.w500),
                  decoration: const InputDecoration(
                    hintText: 'Search Location / Store',
                    hintStyle: TextStyle(color: Color(0xFF94A3B8), fontSize: 15),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ),
              if (_searchController.text.isNotEmpty)
                GestureDetector(
                  onTap: () {
                    _searchController.clear();
                    setState(() {
                      _searchResults = [];
                    });
                  },
                  child: const Icon(Icons.close, color: Color(0xFF64748B), size: 18),
                ),
            ],
          ),
        ),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_isSearching)
            const LinearProgressIndicator(
              color: Color(0xFFFF8000),
              backgroundColor: Color(0xFFFFF7ED),
            ),

          Expanded(
            child: _searchResults.isNotEmpty
                ? ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    itemCount: _searchResults.length,
                    itemBuilder: (context, index) {
                      final item = _searchResults[index];
                      return _buildResultTile(item);
                    },
                  )
                : _searchController.text.isNotEmpty && !_isSearching
                    ? const Center(
                        child: Text(
                          'No locations found',
                          style: TextStyle(color: Color(0xFF64748B), fontSize: 14),
                        ),
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (_recentSearches.isNotEmpty) ...[
                            const Padding(
                              padding: EdgeInsets.fromLTRB(20, 16, 20, 8),
                              child: Text(
                                'RECENT SEARCHES',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF64748B),
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ),
                            Expanded(
                              child: ListView.builder(
                                padding: const EdgeInsets.symmetric(horizontal: 16),
                                itemCount: _recentSearches.length,
                                itemBuilder: (context, index) {
                                  final item = _recentSearches[index];
                                  return _buildResultTile(item);
                                },
                              ),
                            ),
                          ],
                        ],
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildResultTile(Map<String, String> item) {
    final primary = item['primary'] ?? '';
    final secondary = item['secondary'] ?? '';
    final tag = item['tag'] ?? 'Store';

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: const [
          BoxShadow(
            color: Colors.black12,
            blurRadius: 4,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: ListTile(
        onTap: () => _selectLocation(item),
        leading: Container(
          width: 40,
          height: 40,
          decoration: const BoxDecoration(
            color: Color(0xFFFFF7ED),
            shape: BoxShape.circle,
          ),
          child: const Icon(Icons.location_on, color: Color(0xFFFF8000), size: 22),
        ),
        title: Row(
          children: [
            Expanded(
              child: Text(
                primary,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: Colors.black,
                ),
              ),
            ),
            if (tag.isNotEmpty)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  tag,
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF64748B)),
                ),
              ),
          ],
        ),
        subtitle: secondary.isNotEmpty
            ? Text(
                secondary,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
              )
            : null,
        trailing: const Icon(Icons.arrow_forward_ios, size: 14, color: Color(0xFF94A3B8)),
      ),
    );
  }
}

class ProfileThumbnailPlaceholder extends StatelessWidget {
  final double iconSize;
  const ProfileThumbnailPlaceholder({Key? key, this.iconSize = 34}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFF1E1E22),
      child: Center(
        child: Icon(
          Icons.image_outlined,
          color: const Color(0xFF5A5A64),
          size: iconSize,
        ),
      ),
    );
  }
}

class VideoThumbnailTile extends StatefulWidget {
  final String videoUrl;
  final String? fallbackImageUrl;

  const VideoThumbnailTile({
    Key? key,
    required this.videoUrl,
    this.fallbackImageUrl,
  }) : super(key: key);

  @override
  State<VideoThumbnailTile> createState() => _VideoThumbnailTileState();
}

class _VideoThumbnailTileState extends State<VideoThumbnailTile> {
  static int _activeDecoders = 0;
  VideoPlayerController? _controller;
  bool _isInitialized = false;
  File? _cachedImageFile;
  File? _cachedVideoFile;

  @override
  void initState() {
    super.initState();
    _checkLocalCacheAndInit();
  }

  Future<void> _checkLocalCacheAndInit() async {
    final vUrl = widget.videoUrl.trim();
    final fallback = (widget.fallbackImageUrl ?? '').trim();

    debugPrint("LOGCAT_DEBUG: [VideoThumbnailTile] Starting init for url: $vUrl (fallback: $fallback)");

    // 1. Check local persistent thumbnail cache in SharedPreferences / Disk
    try {
      final prefs = await SharedPreferences.getInstance();
      final localThumbPath = prefs.getString('local_thumb_${vUrl.hashCode}');
      if (localThumbPath != null && localThumbPath.isNotEmpty) {
        final file = File(localThumbPath);
        if (file.existsSync()) {
          debugPrint("LOGCAT_DEBUG: [VideoThumbnailTile] Found local persistent image thumbnail: $localThumbPath");
          if (mounted) {
            setState(() {
              _cachedImageFile = file;
            });
          }
          return;
        }
      }
    } catch (e) {
      debugPrint("LOGCAT_DEBUG: [VideoThumbnailTile] SharedPreferences check error: $e");
    }

    // 2. Check if fallback image is cached locally via ReelsCacheManager
    if (fallback.isNotEmpty && fallback.startsWith('http') && !fallback.contains('photo-1568901346375') && !fallback.contains('8e84d22af5a169fc')) {
      try {
        final cacheFile = await ReelsCacheManager.instance.getSingleFile(fallback);
        if (cacheFile.existsSync() && mounted) {
          debugPrint("LOGCAT_DEBUG: [VideoThumbnailTile] Loaded fallback image from cache: ${cacheFile.path}");
          setState(() {
            _cachedImageFile = cacheFile;
          });
          return;
        }
      } catch (e) {
        debugPrint("LOGCAT_DEBUG: [VideoThumbnailTile] Fallback cache error: $e");
      }
    }

    if (vUrl.isEmpty) {
      debugPrint("LOGCAT_DEBUG: [VideoThumbnailTile] Video URL is empty, skipping video init");
      return;
    }

    // 3. Limit active hardware decoders to 2 max to prevent Android MediaCodec resource exhaustion!
    if (_activeDecoders >= 2) {
      debugPrint("LOGCAT_DEBUG: [VideoThumbnailTile] Decoder limit reached ($_activeDecoders/2). Queuing $vUrl...");
    }
    while (_activeDecoders >= 2) {
      await Future.delayed(const Duration(milliseconds: 150));
      if (!mounted) return;
    }

    _activeDecoders++;
    debugPrint("LOGCAT_DEBUG: [VideoThumbnailTile] Active decoders count: $_activeDecoders/2. Initializing video: $vUrl");

    try {
      if (vUrl.startsWith('http')) {
        final fileInfo = await ReelsCacheManager.instance.getFileFromCache(vUrl);
        if (fileInfo != null && fileInfo.file.existsSync()) {
          debugPrint("LOGCAT_DEBUG: [VideoThumbnailTile] Video is pre-cached on disk: ${fileInfo.file.path}");
          _cachedVideoFile = fileInfo.file;
        } else {
          debugPrint("LOGCAT_DEBUG: [VideoThumbnailTile] Streaming frame over network: $vUrl");
          _controller = VideoPlayerController.networkUrl(Uri.parse(vUrl));
          ReelsCacheManager.instance.getSingleFile(vUrl).catchError((_) => null);
        }
      } else {
        final f = File(vUrl);
        if (f.existsSync()) {
          debugPrint("LOGCAT_DEBUG: [VideoThumbnailTile] Local video file found: ${f.path}");
          _cachedVideoFile = f;
        }
      }

      // If local video file is available on disk, extract JPEG thumbnail using FFmpeg (0 ExoPlayer decoders!)
      final diskVideoFile = _cachedVideoFile ?? (!vUrl.startsWith('http') ? File(vUrl) : null);
      if (diskVideoFile != null && diskVideoFile.existsSync()) {
        try {
          final tempDir = await getTemporaryDirectory();
          final extractedThumbPath = '${tempDir.path}/ffmpeg_thumb_${vUrl.hashCode}.jpg';
          final extractedFile = File(extractedThumbPath);
          if (!extractedFile.existsSync()) {
            final ffmpegCmd = "-y -ss 00:00:00.500 -i \"${diskVideoFile.path}\" -vframes 1 -q:v 2 \"$extractedThumbPath\"";
            await FFmpegKit.execute(ffmpegCmd);
          }
          if (extractedFile.existsSync()) {
            final prefs = await SharedPreferences.getInstance();
            await prefs.setString('local_thumb_${vUrl.hashCode}', extractedThumbPath);
            debugPrint("LOGCAT_DEBUG: [VideoThumbnailTile] Extracted FFmpeg JPEG thumbnail: $extractedThumbPath");
            if (mounted) {
              setState(() {
                _cachedImageFile = extractedFile;
              });
            }
            return;
          }
        } catch (ffmpegErr) {
          debugPrint("LOGCAT_DEBUG: [VideoThumbnailTile] FFmpeg extraction error: $ffmpegErr");
        }
      }

      if (_controller != null) {
        await _controller!.initialize().timeout(const Duration(seconds: 4));
        await _controller!.seekTo(const Duration(milliseconds: 500));
        await _controller!.pause();
        if (mounted) {
          debugPrint("LOGCAT_DEBUG: [VideoThumbnailTile] Video frame successfully initialized & paused for $vUrl");
          setState(() {
            _isInitialized = true;
          });
        }
      }
    } catch (e) {
      debugPrint("LOGCAT_DEBUG: [VideoThumbnailTile] ERROR initializing video thumbnail for $vUrl: $e");
      if (mounted) {
        setState(() {
          _isInitialized = false;
        });
      }
    } finally {
      _activeDecoders = (_activeDecoders - 1).clamp(0, 999);
      debugPrint("LOGCAT_DEBUG: [VideoThumbnailTile] Released decoder slot. Active decoders remaining: $_activeDecoders");
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_cachedImageFile != null && _cachedImageFile!.existsSync()) {
      return Image.file(_cachedImageFile!, fit: BoxFit.cover);
    }

    if (_isInitialized && _controller != null && _controller!.value.isInitialized) {
      return SizedBox.expand(
        child: FittedBox(
          fit: BoxFit.cover,
          clipBehavior: Clip.hardEdge,
          child: SizedBox(
            width: _controller!.value.size.width,
            height: _controller!.value.size.height,
            child: VideoPlayer(_controller!),
          ),
        ),
      );
    }

    final fallback = (widget.fallbackImageUrl ?? '').trim();
    final bool hasValidFallback = fallback.isNotEmpty &&
        fallback.startsWith('http') &&
        !fallback.contains('photo-1568901346375') &&
        !fallback.contains('8e84d22af5a169fc');

    if (hasValidFallback) {
      return CachedNetworkImage(
        imageUrl: fallback,
        fit: BoxFit.cover,
        placeholder: (context, url) => const ProfileThumbnailPlaceholder(),
        errorWidget: (context, url, error) => const ProfileThumbnailPlaceholder(),
      );
    }

    return const ProfileThumbnailPlaceholder();
  }
}

// Hand-drawn Curved Bouncing Arrow Widget pointing down at Claim button
class CurvedHandDrawnArrowWidget extends StatefulWidget {
  const CurvedHandDrawnArrowWidget({Key? key}) : super(key: key);

  @override
  State<CurvedHandDrawnArrowWidget> createState() => _CurvedHandDrawnArrowWidgetState();
}

class _CurvedHandDrawnArrowWidgetState extends State<CurvedHandDrawnArrowWidget>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _bounceAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 750),
      vsync: this,
    )..repeat(reverse: true);
    _bounceAnimation = Tween<double>(begin: -3, end: 3).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _bounceAnimation,
      builder: (context, child) {
        return Transform.translate(
          offset: Offset(0, _bounceAnimation.value),
          child: CustomPaint(
            size: const Size(45, 35),
            painter: CurvedArrowPainter(),
          ),
        );
      },
    );
  }
}

class CurvedArrowPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFFFFB800) // Golden Yellow stroke
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round;

    final shadowPaint = Paint()
      ..color = Colors.black54
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.2
      ..strokeCap = StrokeCap.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2);

    final path = Path();
    // Arc curving from top-right down towards bottom-left
    path.moveTo(size.width * 0.85, 2);
    path.quadraticBezierTo(
      size.width * 0.55, 0,
      size.width * 0.22, size.height * 0.78,
    );

    canvas.drawPath(path, shadowPaint);
    canvas.drawPath(path, paint);

    // Arrowhead at (size.width * 0.22, size.height * 0.78)
    final headPath = Path();
    headPath.moveTo(size.width * 0.04, size.height * 0.52);
    headPath.lineTo(size.width * 0.22, size.height * 0.82);
    headPath.lineTo(size.width * 0.44, size.height * 0.62);

    canvas.drawPath(headPath, shadowPaint);
    canvas.drawPath(headPath, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}


