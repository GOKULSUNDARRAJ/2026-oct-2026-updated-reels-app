import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import 'package:cached_network_image/cached_network_image.dart';
import 'package:video_player/video_player.dart';
import 'package:path_provider/path_provider.dart';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import '../api_config.dart';
import '../mydd_auth_service.dart';
import '../notification_model.dart';
import '../deal_claim_bottom_sheet.dart';
import '../screens/favourites_screen.dart';
import '../services/reels_recommendation_service.dart';
import '../services/deal_subscription_service.dart';
import 'home_feed_utils.dart';
import 'likes_and_plays_bottom_sheet.dart';

class FeedPostLikeButton extends StatefulWidget {
  final Map<String, dynamic> post;

  const FeedPostLikeButton({Key? key, required this.post}) : super(key: key);

  @override
  State<FeedPostLikeButton> createState() => _FeedPostLikeButtonState();
}

class _FeedPostLikeButtonState extends State<FeedPostLikeButton>
    with SingleTickerProviderStateMixin {
  bool _isLiked = false;
  int _likesCount = 0;
  late final AnimationController _bounceController;
  late final Animation<double> _bounceScale;

  @override
  void initState() {
    super.initState();
    _bounceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 380),
    );
    _bounceScale = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(begin: 1.0, end: 0.75)
            .chain(CurveTween(curve: Curves.easeOut)),
        weight: 18,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 0.75, end: 1.32)
            .chain(CurveTween(curve: Curves.easeOutBack)),
        weight: 42,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 1.32, end: 0.93)
            .chain(CurveTween(curve: Curves.easeInOut)),
        weight: 20,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 0.93, end: 1.0)
            .chain(CurveTween(curve: Curves.easeOut)),
        weight: 20,
      ),
    ]).animate(_bounceController);
    _initFromPost();
  }

  @override
  void dispose() {
    _bounceController.dispose();
    super.dispose();
  }

  void _initFromPost() {
    _isLiked = widget.post['isLiked'] == true;
    final rawLikes = widget.post['likes']?.toString() ?? '0';
    _likesCount = int.tryParse(rawLikes) ?? 0;
    if (_likesCount >= 6000) _likesCount = 0;
    _loadLikedState();
  }

  @override
  void didUpdateWidget(FeedPostLikeButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    final rawLikes = widget.post['likes']?.toString() ?? '0';
    final parsed = int.tryParse(rawLikes) ?? 0;
    if (parsed < 6000 && parsed != _likesCount) {
      setState(() {
        _likesCount = parsed;
      });
    }
    if (widget.post['isLiked'] != oldWidget.post['isLiked']) {
      final bool nextLiked = widget.post['isLiked'] == true;
      if (nextLiked != _isLiked) {
        setState(() {
          _isLiked = nextLiked;
        });
        _bounceController.forward(from: 0.0);
      }
    }
  }

  void _loadLikedState() async {
    final postId = widget.post['id'] ?? widget.post['serverId'];
    if (postId != null) {
      final prefs = await SharedPreferences.getInstance();
      final localLiked = prefs.getBool('liked_reel_$postId');
      if (localLiked != null && mounted) {
        setState(() {
          _isLiked = localLiked;
        });
      }
    }
  }

  void _handleLikeTap() {
    final bool likesDisabled = widget.post['likes_disabled'] == true || widget.post['likes_disabled'] == 1 || widget.post['likes_disabled'] == 'true';
    if (likesDisabled) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Likes are turned off for this post'),
          behavior: SnackBarBehavior.floating,
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }
    HapticFeedback.lightImpact();
    setState(() {
      _isLiked = !_isLiked;
      if (_isLiked) {
        _likesCount++;
      } else {
        if (_likesCount > 0) _likesCount--;
      }
    });
    _bounceController.forward(from: 0.0);
    widget.post['likes'] = _likesCount.toString();
    widget.post['isLiked'] = _isLiked;
    ReelsRecommendationService.instance.recordReelInteraction(
      widget.post,
      isLiked: _isLiked,
    );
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

        if (response.statusCode == 403) {
          if (mounted) {
            setState(() {
              widget.post['likes_disabled'] = true;
              _isLiked = false;
              if (_likesCount > 0) _likesCount--;
            });
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Likes are turned off for this post'),
                behavior: SnackBarBehavior.floating,
                duration: Duration(seconds: 2),
              ),
            );
          }
          return;
        }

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
    final bool likesDisabled = widget.post['likes_disabled'] == true || widget.post['likes_disabled'] == 1 || widget.post['likes_disabled'] == 'true';
    if (likesDisabled) return const SizedBox.shrink();
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onTap: _handleLikeTap,
          behavior: HitTestBehavior.opaque,
          child: ScaleTransition(
            scale: _bounceScale,
            child: Icon(
              _isLiked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
              color: _isLiked ? const Color(0xFFFF2D55) : Colors.black,
              size: 28,
            ),
          ),
        ),
        if (!likesDisabled) ...[
          const SizedBox(width: 6),
          GestureDetector(
            onTap: () {
              showLikesAndPlaysBottomSheet(context, widget.post, _likesCount);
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
      ],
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
    ReelsRecommendationService.instance.recordReelInteraction(
      widget.post,
      isLiked: widget.post['isLiked'] == true,
      isSaved: _isSaved,
    );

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
        color: _isSaved ? const Color(0xFFEF0028) : Colors.black,
        size: 26,
      ),
    );
  }
}


class FeedPostFollowButton extends StatefulWidget {
  static final ValueNotifier<Map<String, dynamic>?> globalFollowNotifier = ValueNotifier<Map<String, dynamic>?>(null);

  /// Short-lived local toggle guard so in-flight background GETs can never
  /// revert a user's just-tapped Follow/Unfollow action back to stale state.
  static final Map<String, Map<String, dynamic>> _recentLocalToggles = {};

  /// Session TTL cache + in-flight deduplication so fast-scrolling multiple posts
  /// from the same shop never triggers a storm of duplicate HTTP calls.
  static final Map<String, Map<String, dynamic>> _followLookupCache = {};
  static final Map<String, Future<Map<String, dynamic>?>> _inFlightFollowLookups = {};

  static void recordLocalToggle(String username, bool isFollowing) {
    final key = username.trim().toLowerCase();
    if (key.isEmpty) return;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    _recentLocalToggles[key] = {
      'isFollowing': isFollowing,
      'ts': nowMs,
    };
    final existing = _followLookupCache[key];
    if (existing != null) {
      existing['following'] = isFollowing;
      existing['ts'] = nowMs;
    }
  }

  static bool? getRecentLocalOverride(
    String username, {
    int ttlMs = 10000,
  }) {
    final key = username.trim().toLowerCase();
    if (key.isEmpty) return null;
    final entry = _recentLocalToggles[key];
    if (entry == null) return null;
    final int ts = (entry['ts'] as int?) ?? 0;
    if (DateTime.now().millisecondsSinceEpoch - ts > ttlMs) {
      _recentLocalToggles.remove(key);
      return null;
    }
    return entry['isFollowing'] == true;
  }

  /// Automatically follows a shop when a user swipes/claims one of its reel/post
  /// deals while not already following that shop. Updates local state, global UI
  /// buttons + Home followed-shops bar, MySQL `/auth/follow`, and MyDD follow.
  static Future<bool> autoFollowShopOnDealSwipe({
    required String shopUsername,
    String? userPhoto,
    int? targetUserId,
    String? shopId,
  }) async {
    final cleanShop = shopUsername.trim();
    if (cleanShop.isEmpty ||
        cleanShop.toLowerCase() == 'balt shop' ||
        cleanShop.toLowerCase() == 'unknown') {
      return false;
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      final myUsername =
          (prefs.getString('userName') ?? prefs.getString('username') ?? '').trim();
      final myRole = (prefs.getString('userRole') ?? 'user').trim().toLowerCase();

      // Never follow self
      if (myUsername.isNotEmpty &&
          myUsername.toLowerCase() == cleanShop.toLowerCase()) {
        return false;
      }
      if (myRole == 'shopowner' &&
          myUsername.toLowerCase() == cleanShop.toLowerCase()) {
        return false;
      }

      // Already following -> nothing to do
      if (prefs.getBool('following_$cleanShop') == true) {
        return false;
      }
      for (final k in prefs.getKeys()) {
        if (k.startsWith('following_') &&
            k.substring('following_'.length).trim().toLowerCase() ==
                cleanShop.toLowerCase() &&
            prefs.getBool(k) == true) {
          return false;
        }
      }

      // 1. Persist local follow state & optimistic UI broadcast
      await prefs.setBool('following_$cleanShop', true);
      final countKey = 'follower_count_$cleanShop';
      final currentCount = prefs.getInt(countKey) ?? 0;
      await prefs.setInt(countKey, currentCount + 1 > 0 ? currentCount + 1 : 1);

      ReelsRecommendationService.instance.recordFollowChange(cleanShop, true);

      final cleanPhoto = (userPhoto ?? '').trim();
      globalFollowNotifier.value = {
        'username': cleanShop,
        'isFollowing': true,
        'userPhoto': cleanPhoto,
        'source': 'deal_swipe_auto_follow',
      };

      // 2. Create follow notification for the shop
      try {
        final fromUser = myUsername.isNotEmpty ? myUsername : 'balt.user';
        final myPhoto =
            prefs.getString('userPhoto') ?? prefs.getString('profilePhoto') ?? '';
        await NotificationStorage.createNotification(
          type: 'follow',
          fromUsername: fromUser,
          fromUserPhoto: myPhoto,
          toUsername: cleanShop,
          message: 'started following your shop.',
        );
      } catch (_) {}

      // 3. Resolve shop userId + MyDD shopId & persist to backend /auth/follow
      int? resolvedUserId = targetUserId;
      String resolvedShopId = (shopId ?? '').trim();
      String resolvedPhoto = cleanPhoto;

      if (resolvedUserId == null || resolvedShopId.isEmpty) {
        try {
          final userRes = await http
              .get(
                Uri.parse(
                  '${ApiConfig.baseUrl}/auth/user-by-name/${Uri.encodeComponent(cleanShop)}',
                ),
              )
              .timeout(const Duration(seconds: 5));
          if (userRes.statusCode == 200) {
            final userData = jsonDecode(userRes.body);
            if (userData is Map) {
              resolvedUserId ??= userData['id'] is int
                  ? userData['id'] as int
                  : int.tryParse(userData['id']?.toString() ?? '');
              if (resolvedShopId.isEmpty) {
                resolvedShopId = (userData['shopId'] ?? '').toString().trim();
              }
              if (resolvedPhoto.isEmpty) {
                resolvedPhoto =
                    (userData['userPhoto'] ?? userData['logo'] ?? '')
                        .toString()
                        .trim();
              }
            }
          }
        } catch (e) {
          debugPrint('[AutoFollowOnSwipe] user lookup error: $e');
        }
      }

      final token = prefs.getString('jwtToken') ?? prefs.getString('auth_token');
      if (resolvedUserId != null && token != null && token.isNotEmpty) {
        try {
          await http
              .post(
                Uri.parse('${ApiConfig.baseUrl}/auth/follow'),
                headers: {
                  'Content-Type': 'application/json',
                  'Authorization': 'Bearer $token',
                },
                body: jsonEncode({'followingId': resolvedUserId}),
              )
              .timeout(const Duration(seconds: 6));
        } catch (e) {
          debugPrint('[AutoFollowOnSwipe] /auth/follow error: $e');
        }
      }

      // 4. Sync MyDD follow if this shop has a linked MyDD shopId
      if (resolvedShopId.isNotEmpty &&
          resolvedShopId.toLowerCase() != 'null') {
        try {
          MyDDAuthService.followAgent(agentId: resolvedShopId);
        } catch (e) {
          debugPrint('[AutoFollowOnSwipe] MyDD followAgent error: $e');
        }
      }

      // 5. Re-notify after backend commit so HomeScreen fetches the committed MySQL row
      globalFollowNotifier.value = {
        'username': cleanShop,
        'isFollowing': true,
        'userPhoto': resolvedPhoto,
        'source': 'deal_swipe_auto_follow_synced',
        'syncedAt': DateTime.now().millisecondsSinceEpoch,
      };
      return true;
    } catch (e) {
      debugPrint('[AutoFollowOnSwipe] error: $e');
      return false;
    }
  }

  final String targetUsername;
  final int? targetUserId;
  final String? shopId;
  final String? userPhoto;
  final bool isDarkTheme;
  final Color? followBgColor;
  final double? minWidth;
  final double? height;
  final double borderRadius;
  final double fontSize;
  final VoidCallback? onFollowTap;

  const FeedPostFollowButton({
    Key? key,
    required this.targetUsername,
    this.targetUserId,
    this.shopId,
    this.userPhoto,
    this.isDarkTheme = false,
    this.followBgColor,
    this.minWidth,
    this.height,
    this.borderRadius = 8,
    this.fontSize = 13,
    this.onFollowTap,
  }) : super(key: key);

  @override
  State<FeedPostFollowButton> createState() => _FeedPostFollowButtonState();
}

class _FeedPostFollowButtonState extends State<FeedPostFollowButton> {
  bool _isFollowing = false;
  bool _isMe = false;
  int? _targetUserId;
  String? _shopId;

  @override
  void initState() {
    super.initState();
    _targetUserId = widget.targetUserId;
    _shopId = widget.shopId?.trim().isNotEmpty == true ? widget.shopId!.trim() : null;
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
    final recentOverride = FeedPostFollowButton.getRecentLocalOverride(widget.targetUsername);
    final isFollowedLocally = recentOverride ?? (prefs.getBool('following_${widget.targetUsername}') == true);
    if (mounted) {
      setState(() {
        _isFollowing = isFollowedLocally;
      });
    }

    try {
      final token = prefs.getString('jwtToken') ?? prefs.getString('auth_token');
      final rawName = widget.targetUsername.trim();
      if (rawName.isNotEmpty) {
        final cacheKey = rawName.toLowerCase();
        final nowMs = DateTime.now().millisecondsSinceEpoch;
        final cached = FeedPostFollowButton._followLookupCache[cacheKey];
        if (cached != null && (nowMs - ((cached['ts'] as int?) ?? 0)) < 60000) {
          _targetUserId ??= cached['userId'] as int?;
          if ((_shopId == null || _shopId!.isEmpty) && cached['shopId'] != null) {
            _shopId = cached['shopId'].toString();
          }
          final activeOverride = FeedPostFollowButton.getRecentLocalOverride(widget.targetUsername);
          final cachedFollowing = activeOverride ?? (cached['following'] as bool?);
          if (cachedFollowing != null && mounted && _isFollowing != cachedFollowing) {
            setState(() {
              _isFollowing = cachedFollowing;
            });
          }
          return;
        }

        final future = FeedPostFollowButton._inFlightFollowLookups.putIfAbsent(
          cacheKey,
          () async {
            try {
              int? resolvedId = _targetUserId;
              String? resolvedShop = _shopId;
              if (resolvedId == null) {
                final userResponse = await http
                    .get(
                      Uri.parse('${ApiConfig.baseUrl}/auth/user-by-name/${Uri.encodeComponent(rawName)}'),
                    )
                    .timeout(const Duration(seconds: 4));
                if (userResponse.statusCode == 200) {
                  final userData = jsonDecode(userResponse.body);
                  resolvedId = userData['id'] is int
                      ? userData['id'] as int
                      : int.tryParse(userData['id']?.toString() ?? '');
                  if ((resolvedShop == null || resolvedShop.isEmpty) && userData['shopId'] != null) {
                    resolvedShop = userData['shopId'].toString().trim();
                  }
                }
              }

              bool? isF;
              if (resolvedId != null && token != null && token.isNotEmpty) {
                final statusResponse = await http
                    .get(
                      Uri.parse('${ApiConfig.baseUrl}/auth/follow-status/$resolvedId'),
                      headers: {'Authorization': 'Bearer $token'},
                    )
                    .timeout(const Duration(seconds: 4));
                if (statusResponse.statusCode == 200) {
                  final statusData = jsonDecode(statusResponse.body);
                  isF = statusData['following'] == true;
                }
              }
              final result = <String, dynamic>{
                'userId': resolvedId,
                'shopId': resolvedShop,
                'following': isF,
                'ts': DateTime.now().millisecondsSinceEpoch,
              };
              FeedPostFollowButton._followLookupCache[cacheKey] = result;
              return result;
            } catch (_) {
              return null;
            } finally {
              FeedPostFollowButton._inFlightFollowLookups.remove(cacheKey);
            }
          },
        );

        final result = await future;
        if (result != null) {
          _targetUserId ??= result['userId'] as int?;
          if ((_shopId == null || _shopId!.isEmpty) && result['shopId'] != null) {
            _shopId = result['shopId'].toString();
          }
          if (result['following'] is bool) {
            final activeOverride = FeedPostFollowButton.getRecentLocalOverride(widget.targetUsername);
            final bool isF = activeOverride ?? (result['following'] as bool);
            await prefs.setBool('following_${widget.targetUsername}', isF);
            if (mounted && _isFollowing != isF) {
              setState(() {
                _isFollowing = isF;
              });
            }
          }
        }
      }
    } catch (_) {}
  }

  Future<void> _toggleFollow() async {
    widget.onFollowTap?.call();
    final newStatus = !_isFollowing;
    debugPrint("LOGCAT_DEBUG: [_toggleFollow] called, newStatus=$newStatus, targetUsername='${widget.targetUsername}'");
    FeedPostFollowButton.recordLocalToggle(widget.targetUsername, newStatus);
    setState(() {
      _isFollowing = newStatus;
    });
    ReelsRecommendationService.instance.recordFollowChange(
      widget.targetUsername,
      newStatus,
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('following_${widget.targetUsername}', newStatus);

    final countKey = 'follower_count_${widget.targetUsername}';
    final currentCount = prefs.getInt(countKey) ?? 0;
    if (newStatus) {
      await prefs.setInt(countKey, currentCount + 1 > 0 ? currentCount + 1 : 1);
    } else {
      await prefs.setInt(countKey, currentCount > 0 ? currentCount - 1 : 0);
    }

    // Optimistically update UI & Home followed-shops bar immediately WITHOUT firing
    // a racing GET /user/following before POST /auth/follow or /unfollow completes.
    FeedPostFollowButton.globalFollowNotifier.value = {
      'username': widget.targetUsername,
      'isFollowing': newStatus,
      'userPhoto': widget.userPhoto,
      'skipRefetch': true,
      'ts': DateTime.now().millisecondsSinceEpoch,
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
          _targetUserId = userData['id'] is int
              ? userData['id']
              : int.tryParse(userData['id']?.toString() ?? '');
          if ((_shopId == null || _shopId!.isEmpty) && userData['shopId'] != null) {
            _shopId = userData['shopId'].toString().trim();
          }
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

      if (_shopId != null && _shopId!.isNotEmpty) {
        if (newStatus) {
          MyDDAuthService.followAgent(agentId: _shopId!).catchError((_) => false);
        } else {
          MyDDAuthService.unfollowAgent(agentId: _shopId!).catchError((_) => false);
        }
      }

      // Now that server state is persisted, trigger a clean refresh across HomeScreen
      FeedPostFollowButton.globalFollowNotifier.value = {
        'username': widget.targetUsername,
        'isFollowing': newStatus,
        'userPhoto': widget.userPhoto,
        'synced': true,
        'ts': DateTime.now().millisecondsSinceEpoch,
      };
    } catch (e) {
      debugPrint("LOGCAT_DEBUG: [_toggleFollow] Follow toggle error: $e");
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isMe) return const SizedBox.shrink();

    final Color buttonBg = _isFollowing
        ? (widget.isDarkTheme ? Colors.white24 : const Color(0xFFEFEFEF))
        : (widget.followBgColor ?? const Color(0xFF262626));

    final Color textColor = _isFollowing
        ? (widget.isDarkTheme ? Colors.white : Colors.black)
        : Colors.white;

    return GestureDetector(
      onTap: _toggleFollow,
      behavior: HitTestBehavior.opaque,
      child: Container(
        constraints: widget.minWidth != null
            ? BoxConstraints(minWidth: widget.minWidth!, minHeight: widget.height ?? 0)
            : null,
        height: widget.height,
        alignment: widget.minWidth != null || widget.height != null ? Alignment.center : null,
        padding: EdgeInsets.symmetric(
          horizontal: widget.minWidth != null ? 18 : 16,
          vertical: widget.height != null ? 0 : 7,
        ),
        decoration: BoxDecoration(
          color: buttonBg,
          borderRadius: BorderRadius.circular(widget.borderRadius),
        ),
        child: Text(
          _isFollowing ? 'Following' : 'Follow',
          style: TextStyle(
            color: textColor,
            fontSize: widget.fontSize,
            fontWeight: FontWeight.bold,
          ),
        ),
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
            color: _claimed ? Colors.green : const Color(0xFFEF0028),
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
                      color: _claimed ? Colors.green : const Color(0xFFEF0028),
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

    return ListenableBuilder(
      listenable: Listenable.merge([
        DealSubscriptionService.instance.statusNotifier,
        DealClaimStateTracker.versionNotifier,
      ]),
      builder: (context, _) {
        final subStatus = DealSubscriptionService.instance.currentStatus;
        final bool isClaimed = DealClaimStateTracker.isDealClaimedSync(widget.post);
        final bool isLocked = !isClaimed && subStatus.isLocked;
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
                        Color(0xFF5A0A18),
                        Color(0xFF2C040C),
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
                            border: Border.all(color: const Color(0xFFC41634).withOpacity(0.4), width: 12),
                          ),
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          // Gold LIMITED TIME / LOCKED / ALREADY CLAIMED Badge
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: isClaimed ? const Color(0xFF10B981) : const Color(0xFFFAD055),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              isClaimed
                                  ? 'ALREADY CLAIMED'
                                  : (isLocked ? 'DEAL DETAILS LOCKED' : 'LIMITED TIME'),
                              style: TextStyle(
                                color: isClaimed ? Colors.white : const Color(0xFF33060E),
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 0.4,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            isLocked ? 'Exclusive Shop Deal Available' : title,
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
                            isLocked
                                ? 'Subscribe (£2/month) to reveal offer & swipe unlimited'
                                : '$product · $formattedPrice',
                            style: const TextStyle(
                              color: Color(0xFFF5C6CE),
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
                          (userPhoto.isNotEmpty &&
                                  userPhoto.startsWith('http') &&
                                  !userPhoto.contains('photo-1568901346375'))
                              ? Container(
                                  width: 38,
                                  height: 38,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: const Color(0xFFFFF5F7),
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
                                    color: const Color(0xFFFFF5F7),
                                    border: Border.all(color: Colors.grey[200]!),
                                    image: const DecorationImage(
                                      image: AssetImage('assets/icons/placeholder.png'),
                                      fit: BoxFit.cover,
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
                        isLocked
                            ? 'You have used ${subStatus.freeLimit} free deal swipes. Tap to unlock full deal details with the £2/month Unlimited Pass.'
                            : description,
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
                          color: isClaimed ? const Color(0xFFECFDF5) : const Color(0xFFFFF0F2),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isClaimed ? const Color(0xFFA7F3D0) : const Color(0xFFFFB3C0),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              isClaimed
                                  ? Icons.check_circle_rounded
                                  : (isLocked ? Icons.lock_rounded : Icons.storefront_rounded),
                              color: isClaimed ? const Color(0xFF059669) : const Color(0xFFEF0028),
                              size: 18,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                isClaimed
                                    ? 'Already Claimed · Tap to show redeemed deal at shop'
                                    : (isLocked
                                        ? 'Subscribe 1 month (£2) for unlimited deal swipes'
                                        : 'Swipe only in front of the shop to claim (1-time swipe only)'),
                                style: TextStyle(
                                  color: isClaimed ? const Color(0xFF065F46) : const Color(0xFF99001A),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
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
      },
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

/// Instagram-style minimal rotating gradient arc pagination loader.
class InstagramPaginationLoader extends StatefulWidget {
  final double size;
  final double strokeWidth;
  final Color color;

  const InstagramPaginationLoader({
    Key? key,
    this.size = 30.0,
    this.strokeWidth = 2.2,
    this.color = const Color(0xFF8E8E93),
  }) : super(key: key);

  @override
  State<InstagramPaginationLoader> createState() => _InstagramPaginationLoaderState();
}

class _InstagramPaginationLoaderState extends State<InstagramPaginationLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: RotationTransition(
        turns: _controller,
        child: CustomPaint(
          size: Size.square(widget.size),
          painter: _InstagramArcPainter(
            strokeWidth: widget.strokeWidth,
            color: widget.color,
          ),
        ),
      ),
    );
  }
}

class _InstagramArcPainter extends CustomPainter {
  final double strokeWidth;
  final Color color;

  const _InstagramArcPainter({
    required this.strokeWidth,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final deflated = rect.deflate(strokeWidth / 2);
    final sweep = SweepGradient(
      startAngle: 0.0,
      endAngle: math.pi * 2,
      colors: [
        color.withOpacity(0.0),
        color.withOpacity(0.18),
        color.withOpacity(0.65),
        color,
      ],
      stops: const [0.0, 0.35, 0.78, 1.0],
    );
    final paint = Paint()
      ..shader = sweep.createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(deflated, 0.25, math.pi * 1.65, false, paint);
  }

  @override
  bool shouldRepaint(covariant _InstagramArcPainter oldDelegate) =>
      oldDelegate.strokeWidth != strokeWidth || oldDelegate.color != color;
}

