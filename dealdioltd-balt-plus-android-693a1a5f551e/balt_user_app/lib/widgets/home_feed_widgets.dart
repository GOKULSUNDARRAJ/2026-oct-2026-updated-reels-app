import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
import '../services/saved_reels_service.dart';
import 'home_feed_shimmer.dart';
import 'home_feed_utils.dart';
import 'likes_and_plays_bottom_sheet.dart';

class FeedPostLikeButton extends StatefulWidget {
  final Map<String, dynamic> post;

  /// Broadcasts authoritative/optimistic like updates across Home, Reels, Profile,
  /// Brand Profile, Saved Reels, and Likes sheets.
  static final ValueNotifier<Map<String, dynamic>?> globalLikeNotifier =
      ValueNotifier(null);

  static final Map<String, Map<String, dynamic>> _likeStateCache = {};
  static final Map<String, Map<String, dynamic>> _recentLocalToggles = {};
  static final Set<String> _inFlightToggles = {};
  static final Map<String, Future<Map<String, dynamic>?>> _inFlightFetches = {};
  static const int _recentToggleTtlMs = 12000;

  const FeedPostLikeButton({Key? key, required this.post}) : super(key: key);

  static String? resolvePostId(Map<String, dynamic> post) {
    final rawServerId = post['serverId']?.toString().trim() ?? '';
    final rawId = post['id']?.toString().trim() ?? '';
    if (rawServerId.isNotEmpty && int.tryParse(rawServerId) != null) {
      return rawServerId;
    }
    if (rawId.isNotEmpty && int.tryParse(rawId) != null) {
      return rawId;
    }
    if (rawServerId.isNotEmpty) return rawServerId;
    return rawId.isNotEmpty ? rawId : null;
  }

  static int parseLikeCount(dynamic raw) {
    if (raw == null) return 0;
    if (raw is int) return raw < 0 ? 0 : raw;
    if (raw is num) {
      final v = raw.toInt();
      return v < 0 ? 0 : v;
    }
    final parsed = int.tryParse(raw.toString().trim()) ?? 0;
    return parsed < 0 ? 0 : parsed;
  }

  static bool isLikesDisabled(Map<String, dynamic> post) {
    final v = post['likes_disabled'];
    return v == true || v == 1 || v == '1' || v == 'true';
  }

  static bool isToggleInFlight(String? reelId) =>
      reelId != null && reelId.isNotEmpty && _inFlightToggles.contains(reelId);

  static bool hasActiveLocalToggle(String reelId) {
    if (_inFlightToggles.contains(reelId)) return true;
    final rec = _recentLocalToggles[reelId];
    if (rec == null) return false;
    final ts = (rec['ts'] as int?) ?? 0;
    if (DateTime.now().millisecondsSinceEpoch - ts > _recentToggleTtlMs) {
      _recentLocalToggles.remove(reelId);
      return false;
    }
    return true;
  }

  static Map<String, dynamic>? getCachedState(String? reelId) {
    if (reelId == null || reelId.isEmpty) return null;
    final cached = _likeStateCache[reelId];
    return cached == null ? null : Map<String, dynamic>.from(cached);
  }

  static void _emitLikeEvent({
    required String id,
    required bool isLiked,
    required int likesCount,
    bool? likesDisabled,
  }) {
    globalLikeNotifier.value = {
      'id': id,
      'isLiked': isLiked,
      'likesCount': likesCount,
      if (likesDisabled != null) 'likesDisabled': likesDisabled,
      'ts': DateTime.now().millisecondsSinceEpoch,
    };
  }

  /// Applies authoritative server like fields onto [item] and the shared cache,
  /// while preserving any in-flight or very recent user toggle.
  static void syncFromServer(
    Map<String, dynamic> item, {
    SharedPreferences? prefs,
    bool notify = false,
  }) {
    final reelId = resolvePostId(item);
    if (reelId == null || reelId.isEmpty) return;

    final int nowMs = DateTime.now().millisecondsSinceEpoch;
    final int serverCount = parseLikeCount(
      item['likesCount'] ?? item['likes_count'] ?? item['likes'],
    );
    final bool hasViewer = item['hasViewerLikeState'] == true;
    final bool serverLiked = item['isLiked'] == true;

    if (hasActiveLocalToggle(reelId)) {
      final active = _recentLocalToggles[reelId] ?? _likeStateCache[reelId];
      if (active != null) {
        final bool activeLiked = active['isLiked'] == true;
        final int activeCount = parseLikeCount(active['likesCount']);
        item['isLiked'] = activeLiked;
        item['likes'] = activeCount.toString();
        item['likesCount'] = activeCount;
        item['hasViewerLikeState'] = true;
      }
      return;
    }

    final existing = _likeStateCache[reelId];
    bool effectiveLiked;
    if (hasViewer) {
      effectiveLiked = serverLiked && serverCount > 0;
    } else if (existing != null && existing['authoritative'] == true) {
      effectiveLiked = (existing['isLiked'] == true) && serverCount > 0;
    } else {
      final bool? localPref = prefs?.getBool('liked_reel_$reelId');
      effectiveLiked = (serverLiked || localPref == true) && serverCount > 0;
    }

    final bool changed = existing == null ||
        existing['isLiked'] != effectiveLiked ||
        existing['likesCount'] != serverCount;

    _likeStateCache[reelId] = {
      'isLiked': effectiveLiked,
      'likesCount': serverCount,
      'authoritative': hasViewer || (existing?['authoritative'] == true),
      'ts': nowMs,
    };

    item['likes'] = serverCount.toString();
    item['likesCount'] = serverCount;
    item['isLiked'] = effectiveLiked;
    item['hasViewerLikeState'] =
        hasViewer || (existing?['authoritative'] == true);

    if (prefs != null && (hasViewer || (!effectiveLiked && prefs.getBool('liked_reel_$reelId') == true))) {
      unawaited(prefs.setBool('liked_reel_$reelId', effectiveLiked));
    }

    if (notify && changed) {
      _emitLikeEvent(
        id: reelId,
        isLiked: effectiveLiked,
        likesCount: serverCount,
      );
    }
  }

  /// Syncs a live count (and optional viewer like flag) from endpoints such as
  /// `/likers`, `/like`, or background live-settings polling.
  static void syncServerLikeCount(
    String reelId,
    int count, {
    bool? isLiked,
    bool authoritative = false,
    bool? likesDisabled,
    SharedPreferences? prefs,
  }) {
    final cleanId = reelId.trim();
    if (cleanId.isEmpty) return;
    final int safeCount = count < 0 ? 0 : count;
    if (hasActiveLocalToggle(cleanId) && likesDisabled != true) return;

    final existing = _likeStateCache[cleanId];
    bool effectiveLiked;
    if (likesDisabled == true) {
      effectiveLiked = false;
    } else if (isLiked != null) {
      effectiveLiked = isLiked && safeCount > 0;
    } else if (existing != null) {
      effectiveLiked = (existing['isLiked'] == true) && safeCount > 0;
    } else {
      effectiveLiked = false;
    }

    final bool changed = existing == null ||
        existing['isLiked'] != effectiveLiked ||
        existing['likesCount'] != safeCount ||
        likesDisabled == true;

    _likeStateCache[cleanId] = {
      'isLiked': effectiveLiked,
      'likesCount': safeCount,
      'authoritative': authoritative || (existing?['authoritative'] == true),
      'ts': DateTime.now().millisecondsSinceEpoch,
    };

    if (prefs != null && (authoritative || (!effectiveLiked && prefs.getBool('liked_reel_$cleanId') == true))) {
      unawaited(prefs.setBool('liked_reel_$cleanId', effectiveLiked));
    }

    if (changed) {
      _emitLikeEvent(
        id: cleanId,
        isLiked: effectiveLiked,
        likesCount: safeCount,
        likesDisabled: likesDisabled,
      );
    }
  }

  /// Fetches authoritative like count & viewer `isLiked` for a single numeric reel ID.
  /// Used when rendering items loaded from local cache / Saved Reels / chats.
  static Future<Map<String, dynamic>?> fetchReelLikeState(
    String reelId, {
    bool force = false,
  }) {
    final cleanId = reelId.trim();
    if (cleanId.isEmpty || int.tryParse(cleanId) == null) {
      return Future.value(null);
    }
    if (!force) {
      final cached = _likeStateCache[cleanId];
      if (cached != null &&
          cached['authoritative'] == true &&
          DateTime.now().millisecondsSinceEpoch - ((cached['ts'] as int?) ?? 0) <
              15000) {
        return Future.value(Map<String, dynamic>.from(cached));
      }
      final existing = _inFlightFetches[cleanId];
      if (existing != null) return existing;
    }

    final future = () async {
      try {
        final prefs = await SharedPreferences.getInstance();
        final token = await FeedPostFollowButton.ensureReelsBackendJwt(prefs);
        final int? viewerId = FeedPostFollowButton.extractJwtUserId(token) ??
            prefs.getInt('myUserId') ??
            prefs.getInt('user_id') ??
            int.tryParse(prefs.getString('userId') ?? '');
        final String viewerUsername = (prefs.getString('userName') ??
                prefs.getString('username') ??
                '')
            .trim();
        final queryParams = <String, String>{};
        if (viewerId != null && viewerId > 0) {
          queryParams['viewerId'] = viewerId.toString();
        }
        if (viewerUsername.isNotEmpty) {
          queryParams['viewerUsername'] = viewerUsername;
        }
        final uri = Uri.parse('${ApiConfig.baseUrl}/user/reels/$cleanId/like')
            .replace(queryParameters: queryParams.isEmpty ? null : queryParams);
        final res = await http.get(
          uri,
          headers: {
            if (token != null && token.isNotEmpty)
              'Authorization': 'Bearer $token',
          },
        ).timeout(const Duration(seconds: 6));

        if (res.statusCode == 200) {
          final data = jsonDecode(res.body);
          if (data is Map) {
            final int count =
                parseLikeCount(data['likesCount'] ?? data['likes']);
            final bool hasViewer = data['hasViewerLikeState'] == true;
            final bool liked = data['isLiked'] == true;
            final bool disabled = data['likes_disabled'] == true;
            syncServerLikeCount(
              cleanId,
              count,
              isLiked: hasViewer ? liked : null,
              authoritative: hasViewer,
              likesDisabled: disabled ? true : null,
              prefs: prefs,
            );
            return getCachedState(cleanId);
          }
        }
      } catch (e) {
        debugPrint('Fetch reel like state error ($cleanId): $e');
      } finally {
        _inFlightFetches.remove(cleanId);
      }
      return null;
    }();

    _inFlightFetches[cleanId] = future;
    return future;
  }

  /// Centralized, serialized like toggle shared by Home feed and ReelPlayer.
  /// Handles optimistic UI update, valid Reels JWT, single 401/403 refresh retry,
  /// authoritative server count reconciliation, likes_disabled check, and rollback.
  static Future<void> toggleLike({
    required BuildContext context,
    required Map<String, dynamic> post,
    required bool prevLiked,
    required int prevCount,
    bool? forceTargetLiked,
  }) async {
    if (isLikesDisabled(post)) {
      if (context.mounted) {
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

    final bool targetLiked = forceTargetLiked ?? !prevLiked;
    if (targetLiked == prevLiked) return;

    final String? reelId = resolvePostId(post);
    if (reelId != null && reelId.isNotEmpty && _inFlightToggles.contains(reelId)) {
      return;
    }

    final int safePrevCount = prevCount < 0 ? 0 : prevCount;
    final int targetCount = targetLiked
        ? safePrevCount + 1
        : (safePrevCount > 0 ? safePrevCount - 1 : 0);
    final int nowMs = DateTime.now().millisecondsSinceEpoch;

    post['isLiked'] = targetLiked;
    post['likes'] = targetCount.toString();
    post['likesCount'] = targetCount;
    post['hasViewerLikeState'] = true;

    if (reelId != null && reelId.isNotEmpty) {
      _inFlightToggles.add(reelId);
      _recentLocalToggles[reelId] = {
        'isLiked': targetLiked,
        'likesCount': targetCount,
        'ts': nowMs,
      };
      _likeStateCache[reelId] = {
        'isLiked': targetLiked,
        'likesCount': targetCount,
        'authoritative': true,
        'ts': nowMs,
      };
      _emitLikeEvent(
        id: reelId,
        isLiked: targetLiked,
        likesCount: targetCount,
      );
    }

    ReelsRecommendationService.instance.recordReelInteraction(
      post,
      isLiked: targetLiked,
    );

    if (reelId == null || reelId.isEmpty) return;

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('liked_reel_$reelId', targetLiked);
      await FavouritesManager.toggleFavourite(post, targetLiked);

      if (int.tryParse(reelId) == null) {
        // Local-only unpublished reel — keep optimistic local state only.
        return;
      }

      final String currentUsername = (prefs.getString('userName') ??
              prefs.getString('username') ??
              prefs.getString('userEmail')?.split('@').first ??
              '')
          .trim();
      final String currentPhoto = (prefs.getString('userPhoto') ??
              prefs.getString('profilePhoto') ??
              '')
          .trim();

      Future<http.Response> sendLike(String? jwt) {
        return http
            .post(
              Uri.parse('${ApiConfig.baseUrl}/user/reels/$reelId/like'),
              headers: {
                if (jwt != null && jwt.isNotEmpty) 'Authorization': 'Bearer $jwt',
                'Content-Type': 'application/json',
              },
              body: jsonEncode({
                'action': targetLiked ? 'like' : 'unlike',
                'isLiked': targetLiked,
                if (currentUsername.isNotEmpty) 'username': currentUsername,
                if (currentUsername.isNotEmpty) 'name': currentUsername,
                if (currentPhoto.isNotEmpty) 'userPhoto': currentPhoto,
              }),
            )
            .timeout(const Duration(seconds: 10));
      }

      String? token = await FeedPostFollowButton.ensureReelsBackendJwt(prefs);
      http.Response response = await sendLike(token);

      bool isDisabled403(http.Response r) {
        if (r.statusCode != 403) return false;
        try {
          final d = jsonDecode(r.body);
          if (d is Map) {
            if (d['likesDisabled'] == true || d['likes_disabled'] == true) {
              return true;
            }
            final msg = '${d['error'] ?? ''} ${d['message'] ?? ''}'.toLowerCase();
            if (msg.contains('turned off') || msg.contains('disabled')) {
              return true;
            }
          }
        } catch (_) {}
        return false;
      }

      if (response.statusCode == 401 ||
          (response.statusCode == 403 && !isDisabled403(response))) {
        final refreshed = await FeedPostFollowButton.ensureReelsBackendJwt(
          prefs,
          forceRefresh: true,
        );
        if (refreshed != null && refreshed.isNotEmpty && refreshed != token) {
          response = await sendLike(refreshed);
        }
      }

      if (isDisabled403(response)) {
        post['likes_disabled'] = true;
        post['isLiked'] = false;
        post['likes'] = safePrevCount.toString();
        post['likesCount'] = safePrevCount;
        _recentLocalToggles.remove(reelId);
        _likeStateCache[reelId] = {
          'isLiked': false,
          'likesCount': safePrevCount,
          'authoritative': true,
          'ts': DateTime.now().millisecondsSinceEpoch,
        };
        await prefs.setBool('liked_reel_$reelId', false);
        await FavouritesManager.toggleFavourite(post, false);
        _emitLikeEvent(
          id: reelId,
          isLiked: false,
          likesCount: safePrevCount,
          likesDisabled: true,
        );
        if (context.mounted) {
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
        final int serverLikes = (resData is Map)
            ? parseLikeCount(
                resData['likesCount'] ?? resData['likes'] ?? targetCount,
              )
            : targetCount;
        final bool serverLiked = (resData is Map && resData['isLiked'] is bool)
            ? resData['isLiked'] as bool
            : targetLiked;
        final int doneMs = DateTime.now().millisecondsSinceEpoch;

        post['isLiked'] = serverLiked;
        post['likes'] = serverLikes.toString();
        post['likesCount'] = serverLikes;
        post['hasViewerLikeState'] = true;

        _recentLocalToggles[reelId] = {
          'isLiked': serverLiked,
          'likesCount': serverLikes,
          'ts': doneMs,
        };
        _likeStateCache[reelId] = {
          'isLiked': serverLiked,
          'likesCount': serverLikes,
          'authoritative': true,
          'ts': doneMs,
        };
        if (serverLiked != targetLiked) {
          await prefs.setBool('liked_reel_$reelId', serverLiked);
          await FavouritesManager.toggleFavourite(post, serverLiked);
        }
        _emitLikeEvent(
          id: reelId,
          isLiked: serverLiked,
          likesCount: serverLikes,
        );

        if (serverLiked && !prevLiked) {
          final reelOwner =
              (post['username'] ?? post['userName'] ?? '').toString().trim();
          final fromName =
              currentUsername.isNotEmpty ? currentUsername : 'Someone';
          if (reelOwner.isNotEmpty &&
              reelOwner.toLowerCase() != fromName.toLowerCase()) {
            final reelThumb = post['imageUrl']?.toString() ??
                post['thumbnailUrl']?.toString() ??
                '';
            unawaited(
              NotificationStorage.createNotification(
                type: 'like',
                fromUsername: fromName,
                fromUserPhoto: currentPhoto,
                toUsername: reelOwner,
                message: 'liked your reel.',
                reelId: reelId,
                reelThumbnail: reelThumb,
              ).catchError((_) {}),
            );
          }
        }
        return;
      }

      debugPrint(
        'Like sync failed for reel $reelId: HTTP ${response.statusCode} ${response.body}',
      );
      await _rollbackLike(prefs, reelId, post, prevLiked, safePrevCount);
    } catch (e) {
      debugPrint('Like sync error for reel $reelId: $e');
      try {
        final prefs = await SharedPreferences.getInstance();
        await _rollbackLike(prefs, reelId, post, prevLiked, safePrevCount);
      } catch (_) {}
    } finally {
      _inFlightToggles.remove(reelId);
    }
  }

  static Future<void> _rollbackLike(
    SharedPreferences prefs,
    String reelId,
    Map<String, dynamic> post,
    bool prevLiked,
    int prevCount,
  ) async {
    _recentLocalToggles.remove(reelId);
    post['isLiked'] = prevLiked;
    post['likes'] = prevCount.toString();
    post['likesCount'] = prevCount;
    _likeStateCache[reelId] = {
      'isLiked': prevLiked,
      'likesCount': prevCount,
      'authoritative': _likeStateCache[reelId]?['authoritative'] == true,
      'ts': DateTime.now().millisecondsSinceEpoch,
    };
    await prefs.setBool('liked_reel_$reelId', prevLiked);
    await FavouritesManager.toggleFavourite(post, prevLiked);
    _emitLikeEvent(id: reelId, isLiked: prevLiked, likesCount: prevCount);
  }

  /// Clears all cached like state on logout or account switch so liked hearts
  /// never leak across accounts on the same device.
  static Future<void> clearSessionCache({SharedPreferences? prefs}) async {
    _likeStateCache.clear();
    _recentLocalToggles.clear();
    _inFlightToggles.clear();
    _inFlightFetches.clear();
    if (prefs != null) {
      for (final k in prefs.getKeys().toList()) {
        if (k.startsWith('liked_reel_')) {
          await prefs.remove(k);
        }
      }
      await prefs.remove('favourite_items_json');
    }
    globalLikeNotifier.value = {
      'clearAll': true,
      'ts': DateTime.now().millisecondsSinceEpoch,
    };
  }

  @override
  State<FeedPostLikeButton> createState() => _FeedPostLikeButtonState();
}

class _FeedPostLikeButtonState extends State<FeedPostLikeButton>
    with SingleTickerProviderStateMixin {
  String? _boundReelId;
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
    FeedPostLikeButton.globalLikeNotifier.addListener(_onGlobalLikeChanged);
    _initFromPost();
  }

  @override
  void dispose() {
    FeedPostLikeButton.globalLikeNotifier.removeListener(_onGlobalLikeChanged);
    _bounceController.dispose();
    super.dispose();
  }

  void _initFromPost() {
    _boundReelId = FeedPostLikeButton.resolvePostId(widget.post);
    final cached = FeedPostLikeButton.getCachedState(_boundReelId);
    final bool postAuthoritative = widget.post['hasViewerLikeState'] == true;

    if (cached != null) {
      _likesCount = FeedPostLikeButton.parseLikeCount(cached['likesCount']);
      _isLiked = cached['isLiked'] == true && _likesCount > 0;
    } else {
      _likesCount = FeedPostLikeButton.parseLikeCount(
        widget.post['likesCount'] ?? widget.post['likes'],
      );
      _isLiked = widget.post['isLiked'] == true && _likesCount > 0;
      if (postAuthoritative && _boundReelId != null) {
        FeedPostLikeButton.syncFromServer(widget.post);
      }
    }

    final bool isAuth =
        (cached != null && cached['authoritative'] == true) || postAuthoritative;
    if (!isAuth &&
        _boundReelId != null &&
        int.tryParse(_boundReelId!) != null) {
      unawaited(FeedPostLikeButton.fetchReelLikeState(_boundReelId!));
    }
  }

  void _onGlobalLikeChanged() {
    final event = FeedPostLikeButton.globalLikeNotifier.value;
    if (event == null || !mounted) return;
    if (event['clearAll'] == true) {
      if (_isLiked) {
        setState(() {
          _isLiked = false;
          widget.post['isLiked'] = false;
        });
      }
      return;
    }
    final eventId = event['id']?.toString().trim();
    if (eventId == null || eventId.isEmpty || eventId != _boundReelId) return;

    final bool nextLiked = event['isLiked'] == true;
    final int nextCount = FeedPostLikeButton.parseLikeCount(event['likesCount']);
    final bool nextDisabled = event['likesDisabled'] == true;
    if (nextLiked != _isLiked || nextCount != _likesCount || nextDisabled) {
      setState(() {
        _isLiked = nextLiked;
        _likesCount = nextCount;
        widget.post['isLiked'] = nextLiked;
        widget.post['likes'] = nextCount.toString();
        widget.post['likesCount'] = nextCount;
        if (nextDisabled) widget.post['likes_disabled'] = true;
      });
    }
  }

  @override
  void didUpdateWidget(FeedPostLikeButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextId = FeedPostLikeButton.resolvePostId(widget.post);
    if (nextId != _boundReelId) {
      _initFromPost();
      return;
    }
    if (nextId != null && FeedPostLikeButton.hasActiveLocalToggle(nextId)) {
      return;
    }
    final cached = FeedPostLikeButton.getCachedState(nextId);
    final int nextCount = cached != null
        ? FeedPostLikeButton.parseLikeCount(cached['likesCount'])
        : FeedPostLikeButton.parseLikeCount(
            widget.post['likesCount'] ?? widget.post['likes'],
          );
    final bool nextLiked = cached != null
        ? (cached['isLiked'] == true && nextCount > 0)
        : (widget.post['isLiked'] == true && nextCount > 0);
    if (nextCount != _likesCount || nextLiked != _isLiked) {
      _likesCount = nextCount;
      _isLiked = nextLiked;
    }
  }

  void _handleLikeTap() {
    if (FeedPostLikeButton.isLikesDisabled(widget.post)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Likes are turned off for this post'),
          behavior: SnackBarBehavior.floating,
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }
    final reelId = _boundReelId;
    if (reelId != null && FeedPostLikeButton._inFlightToggles.contains(reelId)) {
      return;
    }
    HapticFeedback.lightImpact();
    _bounceController.forward(from: 0.0);
    final bool prevLiked = _isLiked;
    final int prevCount = _likesCount;
    if (reelId == null) {
      setState(() {
        _isLiked = !prevLiked;
        _likesCount = _isLiked ? prevCount + 1 : (prevCount > 0 ? prevCount - 1 : 0);
      });
    }
    unawaited(
      FeedPostLikeButton.toggleLike(
        context: context,
        post: widget.post,
        prevLiked: prevLiked,
        prevCount: prevCount,
      ),
    );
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
    if (FeedPostLikeButton.isLikesDisabled(widget.post)) {
      return const SizedBox.shrink();
    }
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
    _isSaved = SavedReelsService.isSavedSync(widget.post);
    SavedReelsService.versionNotifier.addListener(_onSavedStateChanged);
    _loadSavedState();
  }

  @override
  void didUpdateWidget(covariant FeedPostSaveButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (SavedReelsService.resolveReelId(oldWidget.post) !=
        SavedReelsService.resolveReelId(widget.post)) {
      _isSaved = SavedReelsService.isSavedSync(widget.post);
      _loadSavedState();
    }
  }

  @override
  void dispose() {
    SavedReelsService.versionNotifier.removeListener(_onSavedStateChanged);
    super.dispose();
  }

  void _onSavedStateChanged() {
    final synced = SavedReelsService.isSavedSync(widget.post);
    if (mounted && synced != _isSaved) {
      setState(() => _isSaved = synced);
    }
  }

  void _loadSavedState() async {
    final synced = SavedReelsService.isSavedSync(widget.post);
    if (mounted && synced != _isSaved) {
      setState(() => _isSaved = synced);
    }
  }

  void _handleSaveTap() async {
    final postId = widget.post['id'];
    if (postId == null) return;

    final bool nextSaved = !_isSaved;
    setState(() {
      _isSaved = nextSaved;
    });
    ReelsRecommendationService.instance.recordReelInteraction(
      widget.post,
      isLiked: widget.post['isLiked'] == true,
      isSaved: nextSaved,
    );

    try {
      await SavedReelsService.toggleSave(widget.post, isSaved: nextSaved);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(nextSaved ? 'Post saved to profile!' : 'Post removed from saved!'),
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
  static Future<String?>? _inFlightJwtRefresh;

  static String _normKey(String username) => username.trim().toLowerCase();

  /// Decodes the JWT payload map if [token] is a syntactically valid 3-part JWT.
  static Map<String, dynamic>? _decodeJwtPayload(String? token) {
    if (token == null) return null;
    final trimmed = token.trim();
    if (trimmed.isEmpty || trimmed.startsWith('mydd_phone_')) return null;
    final parts = trimmed.split('.');
    if (parts.length != 3) return null;
    try {
      final normalized = base64Url.normalize(parts[1]);
      final decoded = utf8.decode(base64Url.decode(normalized));
      final map = jsonDecode(decoded);
      return map is Map<String, dynamic> ? map : null;
    } catch (_) {
      return null;
    }
  }

  /// Extracts the numeric Reels backend user ID from a Reels JWT.
  static int? extractJwtUserId(String? token) {
    final payload = _decodeJwtPayload(token);
    if (payload == null) return null;
    final rawId = payload['id'];
    if (rawId is int) return rawId;
    return int.tryParse(rawId?.toString() ?? '');
  }

  /// Returns true only if [token] is an unexpired Reels backend JWT (containing
  /// numeric `id` and `role`, and not a Firebase ID token or MyDD OAuth token).
  static bool isReelsBackendJwt(String? token) {
    final payload = _decodeJwtPayload(token);
    if (payload == null) return false;
    // Firebase ID tokens contain `firebase` / `user_id`; MyDD Passport tokens contain `scopes`/`aud` without `role`.
    if (payload.containsKey('firebase') || payload.containsKey('scopes')) return false;
    final int? id = extractJwtUserId(token);
    if (id == null || id <= 0) return false;
    final role = (payload['role'] ?? '').toString().trim();
    if (role.isEmpty) return false;
    final exp = payload['exp'];
    if (exp is num) {
      final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      if (exp.toInt() <= nowSec + 30) return false;
    }
    return true;
  }

  /// Ensures `prefs['jwtToken']` holds a valid Reels backend JWT (signed by the
  /// Reels API), without overwriting `mydd_access_token` / `mydd_v3_access_token`.
  /// Phone-OTP and MyDD auto-verified logins previously stored a MyDD token in
  /// `jwtToken`, causing `/auth/follow`, `/auth/unfollow`, and `/user/following`
  /// to fail silently with HTTP 403.
  static Future<String?> ensureReelsBackendJwt(
    SharedPreferences prefs, {
    bool forceRefresh = false,
    String? fallbackEmail,
    String? fallbackMobile,
    String? fallbackName,
  }) async {
    final existing = (prefs.getString('jwtToken') ?? prefs.getString('auth_token') ?? '').trim();
    if (!forceRefresh && isReelsBackendJwt(existing)) {
      final uid = extractJwtUserId(existing);
      if (uid != null && prefs.getInt('myUserId') != uid) {
        await prefs.setInt('myUserId', uid);
        await prefs.setString('userId', uid.toString());
      }
      return existing;
    }

    final inFlight = _inFlightJwtRefresh;
    if (inFlight != null) return inFlight;

    final future = () async {
      try {
        String email = (prefs.getString('userEmail') ?? fallbackEmail ?? '').trim();
        final String rawMobile = (prefs.getString('userMobile') ??
                prefs.getString('userPhone') ??
                fallbackMobile ??
                '')
            .trim();
        final String cleanDigits = rawMobile.replaceAll(RegExp(r'[^0-9]'), '');
        if (email.isEmpty && cleanDigits.isNotEmpty) {
          email = '$cleanDigits@gmail.com';
        }
        if (email.isEmpty) {
          return isReelsBackendJwt(existing) ? existing : null;
        }
        String name = (prefs.getString('userName') ??
                prefs.getString('username') ??
                fallbackName ??
                '')
            .trim();
        if (name.isEmpty) {
          name = cleanDigits.isNotEmpty ? cleanDigits : email.split('@').first;
        }
        final String mobileType = Platform.isIOS ? 'I' : 'A';
        final res = await http
            .post(
              Uri.parse('${ApiConfig.baseUrl}/user/checkRegister'),
              headers: {'Content-Type': 'application/x-www-form-urlencoded'},
              body: {
                'grant_type': 'password',
                'client_id': 'saalai_app',
                'email': email,
                'password': cleanDigits.isNotEmpty
                    ? 'BaltUser_$cleanDigits'
                    : 'AutoSyncPassword123',
                'userMobile': rawMobile.isNotEmpty ? rawMobile : email,
                'deviceID': cleanDigits.isNotEmpty
                    ? 'balt_user_dev_$cleanDigits'
                    : 'balt_device_id_123',
                'mobileType': mobileType,
                'deviceToken': 'balt_device_token',
                'name': name,
                'referalCode': '',
              },
            )
            .timeout(const Duration(seconds: 8));

        if (res.statusCode == 200) {
          final data = jsonDecode(res.body);
          final newJwt = (data is Map && data['response'] is Map)
              ? (data['response']['access_token'] ?? '').toString().trim()
              : '';
          if (isReelsBackendJwt(newJwt)) {
            // Preserve any prior non-Reels token (e.g. MyDD OAuth token) before updating jwtToken.
            final existingMydd = (prefs.getString('mydd_access_token') ?? '').trim();
            if (existingMydd.isEmpty &&
                existing.isNotEmpty &&
                !existing.startsWith('mydd_phone_') &&
                !isReelsBackendJwt(existing)) {
              await prefs.setString('mydd_access_token', existing);
            }
            await prefs.setString('jwtToken', newJwt);
            await prefs.setString('auth_token', newJwt);
            final uid = extractJwtUserId(newJwt);
            if (uid != null) {
              await prefs.setInt('myUserId', uid);
              await prefs.setString('userId', uid.toString());
            }
            final dynamic rawUser = data['response']['user'];
            if (rawUser is Map) {
              final canonicalName = (rawUser['username'] ?? '').toString().trim();
              final canonicalEmail = (rawUser['email'] ?? '').toString().trim();
              final canonicalPhoto = (rawUser['userPhoto'] ?? '').toString().trim();
              if (canonicalName.isNotEmpty) {
                await prefs.setString('userName', canonicalName);
                await prefs.setString('username', canonicalName);
              }
              if (canonicalEmail.isNotEmpty) {
                await prefs.setString('userEmail', canonicalEmail);
              }
              if (canonicalPhoto.isNotEmpty) {
                await prefs.setString('userPhoto', canonicalPhoto);
              }
            }
            debugPrint('LOGCAT_DEBUG: [AuthJWT] Refreshed valid Reels backend JWT (userId=$uid)');
            return newJwt;
          }
        } else {
          debugPrint('LOGCAT_DEBUG: [AuthJWT] /user/checkRegister returned HTTP ${res.statusCode}');
        }
      } catch (e) {
        debugPrint('LOGCAT_DEBUG: [AuthJWT] ensureReelsBackendJwt error: $e');
      } finally {
        _inFlightJwtRefresh = null;
      }
      return isReelsBackendJwt(existing) ? existing : null;
    }();

    _inFlightJwtRefresh = future;
    return future;
  }

  /// Reads local follow state case-insensitively across normalized and legacy keys.
  static bool readLocalFollow(SharedPreferences prefs, String username) {
    final key = _normKey(username);
    if (key.isEmpty) return false;
    final normVal = prefs.getBool('following_$key');
    if (normVal != null) return normVal;
    for (final k in prefs.getKeys()) {
      if (k.startsWith('following_') &&
          k.substring('following_'.length).trim().toLowerCase() == key) {
        final v = prefs.getBool(k);
        if (v != null) return v;
      }
    }
    return false;
  }

  /// Writes local follow state to normalized lowercase key and keeps any legacy
  /// mixed-case `following_*` key in sync (never leaving divergent duplicates).
  static Future<void> writeLocalFollow(
    SharedPreferences prefs,
    String username,
    bool isFollowing,
  ) async {
    final key = _normKey(username);
    if (key.isEmpty) return;
    final canonical = 'following_$key';
    await prefs.setBool(canonical, isFollowing);
    final rawKey = 'following_${username.trim()}';
    if (rawKey != canonical && prefs.containsKey(rawKey)) {
      await prefs.remove(rawKey);
    }
    for (final k in prefs.getKeys().toList()) {
      if (k != canonical &&
          k.startsWith('following_') &&
          k.substring('following_'.length).trim().toLowerCase() == key) {
        await prefs.remove(k);
      }
    }
  }

  /// Updates the in-memory follow lookup cache immediately so unmounted/remounted
  /// Follow buttons never read a stale 60s cached value after another screen updates.
  static void updateCachedFollowStatus(
    String username,
    bool isFollowing, {
    int? userId,
    String? shopId,
  }) {
    final key = _normKey(username);
    if (key.isEmpty) return;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final existing = _followLookupCache[key];
    _followLookupCache[key] = {
      'userId': userId ?? existing?['userId'],
      'shopId': (shopId != null && shopId.isNotEmpty) ? shopId : existing?['shopId'],
      'following': isFollowing,
      'ts': nowMs,
    };
  }

  /// Synchronizes all local `following_*` SharedPreferences keys, in-memory cache,
  /// and mounted Follow buttons against the authoritative server following list,
  /// while honoring any active recent local toggle override.
  static Future<void> syncFromServerFollowingList(
    SharedPreferences prefs,
    Iterable<String> followedUsernames, {
    Map<String, int>? userIdsByLowerName,
    Map<String, String>? shopIdsByLowerName,
  }) async {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final serverSet = <String>{
      for (final u in followedUsernames)
        if (_normKey(u).isNotEmpty) _normKey(u),
    };

    final effectiveSet = <String>{};
    final keysToEvaluate = <String>{
      ...serverSet,
      ..._followLookupCache.keys,
      ..._recentLocalToggles.keys,
      for (final k in prefs.getKeys())
        if (k.startsWith('following_') && k.substring('following_'.length).trim().isNotEmpty)
          k.substring('following_'.length).trim().toLowerCase(),
    };

    for (final key in keysToEvaluate) {
      final override = getRecentLocalOverride(key);
      final bool isFollowing = override ?? serverSet.contains(key);
      if (isFollowing) effectiveSet.add(key);
      await writeLocalFollow(prefs, key, isFollowing);
      final existing = _followLookupCache[key];
      _followLookupCache[key] = {
        'userId': userIdsByLowerName?[key] ?? existing?['userId'],
        'shopId': shopIdsByLowerName?[key] ?? existing?['shopId'],
        'following': isFollowing,
        'ts': nowMs,
      };
    }

    globalFollowNotifier.value = {
      'batchSync': true,
      'followed': effectiveSet.toList(),
      'ts': nowMs,
    };
  }

  /// Clears all cached follow state on logout or fresh account login.
  static Future<void> clearSessionCache({SharedPreferences? prefs}) async {
    await FeedPostLikeButton.clearSessionCache(prefs: prefs);
    _recentLocalToggles.clear();
    _followLookupCache.clear();
    _inFlightFollowLookups.clear();
    _inFlightJwtRefresh = null;
    if (prefs != null) {
      for (final k in prefs.getKeys().toList()) {
        if (k.startsWith('following_')) {
          await prefs.remove(k);
        }
      }
    }
    globalFollowNotifier.value = {
      'batchSync': true,
      'followed': <String>[],
      'ts': DateTime.now().millisecondsSinceEpoch,
    };
  }

  static void recordLocalToggle(
    String username,
    bool isFollowing, {
    int? userId,
    String? shopId,
  }) {
    final key = _normKey(username);
    if (key.isEmpty) return;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    _recentLocalToggles[key] = {
      'isFollowing': isFollowing,
      'ts': nowMs,
    };
    updateCachedFollowStatus(key, isFollowing, userId: userId, shopId: shopId);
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

  static int? getRecentLocalFollowTimestamp(
    String username, {
    int ttlMs = 10000,
  }) {
    final key = username.trim().toLowerCase();
    if (key.isEmpty) return null;
    final entry = _recentLocalToggles[key];
    if (entry == null || entry['isFollowing'] != true) return null;
    final int ts = (entry['ts'] as int?) ?? 0;
    if (DateTime.now().millisecondsSinceEpoch - ts > ttlMs) {
      _recentLocalToggles.remove(key);
      return null;
    }
    return ts;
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
      if (readLocalFollow(prefs, cleanShop)) {
        return false;
      }

      // 1. Persist local follow state & optimistic UI broadcast
      recordLocalToggle(cleanShop, true, userId: targetUserId, shopId: shopId);
      await writeLocalFollow(prefs, cleanShop, true);
      final countKey = 'follower_count_$cleanShop';
      final currentCount = prefs.getInt(countKey) ?? 0;
      await prefs.setInt(countKey, currentCount + 1 > 0 ? currentCount + 1 : 1);

      ReelsRecommendationService.instance.recordFollowChange(cleanShop, true);

      final cleanPhoto = (userPhoto ?? '').trim();
      globalFollowNotifier.value = {
        'username': cleanShop,
        'isFollowing': true,
        'targetUserId': targetUserId,
        'shopId': shopId,
        'userPhoto': cleanPhoto,
        'skipRefetch': true,
        'source': 'deal_swipe_auto_follow',
        'ts': DateTime.now().millisecondsSinceEpoch,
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

      String? token = await ensureReelsBackendJwt(prefs);
      bool serverSaved = false;
      if (resolvedUserId != null && token != null && token.isNotEmpty) {
        try {
          Future<http.Response> sendFollow(String bearer) => http
              .post(
                Uri.parse('${ApiConfig.baseUrl}/auth/follow'),
                headers: {
                  'Content-Type': 'application/json',
                  'Authorization': 'Bearer $bearer',
                },
                body: jsonEncode({'followingId': resolvedUserId}),
              )
              .timeout(const Duration(seconds: 6));

          var res = await sendFollow(token);
          if (res.statusCode == 401 || res.statusCode == 403) {
            final refreshed = await ensureReelsBackendJwt(prefs, forceRefresh: true);
            if (refreshed != null && refreshed.isNotEmpty) {
              res = await sendFollow(refreshed);
            }
          }
          serverSaved = res.statusCode == 200;
          if (!serverSaved) {
            debugPrint('[AutoFollowOnSwipe] /auth/follow HTTP ${res.statusCode}: ${res.body}');
          }
        } catch (e) {
          debugPrint('[AutoFollowOnSwipe] /auth/follow error: $e');
        }
      }

      if (!serverSaved) {
        recordLocalToggle(cleanShop, false, userId: resolvedUserId, shopId: resolvedShopId);
        await writeLocalFollow(prefs, cleanShop, false);
        ReelsRecommendationService.instance.recordFollowChange(cleanShop, false);
        globalFollowNotifier.value = {
          'username': cleanShop,
          'isFollowing': false,
          'skipRefetch': true,
          'source': 'deal_swipe_auto_follow_reverted',
          'ts': DateTime.now().millisecondsSinceEpoch,
        };
        return false;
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
      updateCachedFollowStatus(cleanShop, true, userId: resolvedUserId, shopId: resolvedShopId);
      globalFollowNotifier.value = {
        'username': cleanShop,
        'isFollowing': true,
        'targetUserId': resolvedUserId,
        'shopId': resolvedShopId,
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
  bool _isToggling = false;
  int? _targetUserId;
  String? _shopId;

  @override
  void initState() {
    super.initState();
    _targetUserId = widget.targetUserId;
    _shopId = widget.shopId?.trim().isNotEmpty == true ? widget.shopId!.trim() : null;
    final key = FeedPostFollowButton._normKey(widget.targetUsername);
    final initialOverride = FeedPostFollowButton.getRecentLocalOverride(key);
    final initialCached = FeedPostFollowButton._followLookupCache[key]?['following'] as bool?;
    if (initialOverride != null) {
      _isFollowing = initialOverride;
    } else if (initialCached != null) {
      _isFollowing = initialCached;
    }
    _checkFollowStatus();
    FeedPostFollowButton.globalFollowNotifier.addListener(_onGlobalFollowChanged);
  }

  @override
  void didUpdateWidget(covariant FeedPostFollowButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.targetUsername.trim().toLowerCase() !=
            widget.targetUsername.trim().toLowerCase() ||
        oldWidget.targetUserId != widget.targetUserId) {
      _isMe = false;
      _targetUserId = widget.targetUserId;
      _shopId = widget.shopId?.trim().isNotEmpty == true ? widget.shopId!.trim() : null;
      final key = FeedPostFollowButton._normKey(widget.targetUsername);
      final override = FeedPostFollowButton.getRecentLocalOverride(key);
      final cached = FeedPostFollowButton._followLookupCache[key]?['following'] as bool?;
      _isFollowing = override ?? cached ?? false;
      _checkFollowStatus();
    }
  }

  @override
  void dispose() {
    FeedPostFollowButton.globalFollowNotifier.removeListener(_onGlobalFollowChanged);
    super.dispose();
  }

  void _onGlobalFollowChanged() {
    final event = FeedPostFollowButton.globalFollowNotifier.value;
    if (event == null || !mounted) return;
    final myKey = FeedPostFollowButton._normKey(widget.targetUsername);
    if (myKey.isEmpty) return;

    if (event['batchSync'] == true && event['followed'] is List) {
      final override = FeedPostFollowButton.getRecentLocalOverride(myKey);
      final followedSet = (event['followed'] as List)
          .map((e) => e.toString().trim().toLowerCase())
          .toSet();
      final bool nextFollowing = override ?? followedSet.contains(myKey);
      if (_isFollowing != nextFollowing) {
        setState(() {
          _isFollowing = nextFollowing;
        });
      }
      return;
    }

    final uname = event['username']?.toString();
    if (uname != null && FeedPostFollowButton._normKey(uname) == myKey) {
      final isF = event['isFollowing'] == true;
      if (event['targetUserId'] is int) {
        _targetUserId ??= event['targetUserId'] as int;
      }
      if (event['shopId'] != null && event['shopId'].toString().trim().isNotEmpty) {
        _shopId ??= event['shopId'].toString().trim();
      }
      if (_isFollowing != isF) {
        setState(() {
          _isFollowing = isF;
        });
      }
    }
  }

  Future<void> _checkFollowStatus() async {
    final expectedKey = FeedPostFollowButton._normKey(widget.targetUsername);
    final prefs = await SharedPreferences.getInstance();
    final currentUsername = prefs.getString('userName') ?? prefs.getString('username') ?? '';
    if (currentUsername.isNotEmpty && widget.targetUsername.isNotEmpty &&
        currentUsername.trim().toLowerCase() == expectedKey) {
      if (mounted && FeedPostFollowButton._normKey(widget.targetUsername) == expectedKey) {
        setState(() => _isMe = true);
      }
      return;
    }
    final recentOverride = FeedPostFollowButton.getRecentLocalOverride(widget.targetUsername);
    final isFollowedLocally = recentOverride ?? FeedPostFollowButton.readLocalFollow(prefs, widget.targetUsername);
    if (mounted &&
        FeedPostFollowButton._normKey(widget.targetUsername) == expectedKey &&
        _isFollowing != isFollowedLocally) {
      setState(() {
        _isFollowing = isFollowedLocally;
      });
    }

    try {
      final rawName = widget.targetUsername.trim();
      if (rawName.isNotEmpty) {
        final cacheKey = rawName.toLowerCase();
        final nowMs = DateTime.now().millisecondsSinceEpoch;
        final cached = FeedPostFollowButton._followLookupCache[cacheKey];
        if (cached != null &&
            cached['following'] is bool &&
            (nowMs - ((cached['ts'] as int?) ?? 0)) < 60000) {
          _targetUserId ??= cached['userId'] as int?;
          if ((_shopId == null || _shopId!.isEmpty) && cached['shopId'] != null) {
            _shopId = cached['shopId'].toString();
          }
          final activeOverride = FeedPostFollowButton.getRecentLocalOverride(widget.targetUsername);
          final cachedFollowing = activeOverride ?? (cached['following'] as bool);
          if (mounted &&
              FeedPostFollowButton._normKey(widget.targetUsername) == expectedKey &&
              _isFollowing != cachedFollowing) {
            setState(() {
              _isFollowing = cachedFollowing;
            });
          }
          return;
        }

        final token = await FeedPostFollowButton.ensureReelsBackendJwt(prefs);
        final future = FeedPostFollowButton._inFlightFollowLookups.putIfAbsent(
          cacheKey,
          () async {
            try {
              int? resolvedId = _targetUserId ?? (cached?['userId'] as int?);
              String? resolvedShop = _shopId ?? cached?['shopId']?.toString();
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
                Future<http.Response> fetchStatus(String bearer) => http
                    .get(
                      Uri.parse('${ApiConfig.baseUrl}/auth/follow-status/$resolvedId'),
                      headers: {'Authorization': 'Bearer $bearer'},
                    )
                    .timeout(const Duration(seconds: 4));
                var statusResponse = await fetchStatus(token);
                if (statusResponse.statusCode == 401 || statusResponse.statusCode == 403) {
                  final refreshed = await FeedPostFollowButton.ensureReelsBackendJwt(
                    prefs,
                    forceRefresh: true,
                  );
                  if (refreshed != null && refreshed.isNotEmpty) {
                    statusResponse = await fetchStatus(refreshed);
                  }
                }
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
              if (isF is bool) {
                FeedPostFollowButton._followLookupCache[cacheKey] = result;
              }
              return result;
            } catch (_) {
              return null;
            } finally {
              FeedPostFollowButton._inFlightFollowLookups.remove(cacheKey);
            }
          },
        );

        final result = await future;
        if (result != null && FeedPostFollowButton._normKey(widget.targetUsername) == expectedKey) {
          _targetUserId ??= result['userId'] as int?;
          if ((_shopId == null || _shopId!.isEmpty) && result['shopId'] != null) {
            _shopId = result['shopId'].toString();
          }
          if (result['following'] is bool) {
            final activeOverride = FeedPostFollowButton.getRecentLocalOverride(widget.targetUsername);
            final bool isF = activeOverride ?? (result['following'] as bool);
            await FeedPostFollowButton.writeLocalFollow(prefs, widget.targetUsername, isF);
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
    if (_isToggling) return;
    _isToggling = true;
    widget.onFollowTap?.call();
    final targetName = widget.targetUsername.trim();
    final previousStatus = _isFollowing;
    final newStatus = !previousStatus;
    debugPrint("LOGCAT_DEBUG: [_toggleFollow] called, newStatus=$newStatus, targetUsername='$targetName'");
    FeedPostFollowButton.recordLocalToggle(
      targetName,
      newStatus,
      userId: _targetUserId,
      shopId: _shopId,
    );
    if (mounted) {
      setState(() {
        _isFollowing = newStatus;
      });
    }
    ReelsRecommendationService.instance.recordFollowChange(
      targetName,
      newStatus,
    );
    final prefs = await SharedPreferences.getInstance();
    await FeedPostFollowButton.writeLocalFollow(prefs, targetName, newStatus);

    final countKey = 'follower_count_$targetName';
    final previousCount = prefs.getInt(countKey) ?? 0;
    if (newStatus) {
      await prefs.setInt(countKey, previousCount + 1 > 0 ? previousCount + 1 : 1);
    } else {
      await prefs.setInt(countKey, previousCount > 0 ? previousCount - 1 : 0);
    }

    // Optimistically update UI & Home followed-shops bar immediately WITHOUT firing
    // a racing GET /user/following before POST /auth/follow or /unfollow completes.
    FeedPostFollowButton.globalFollowNotifier.value = {
      'username': targetName,
      'isFollowing': newStatus,
      'targetUserId': _targetUserId,
      'shopId': _shopId,
      'userPhoto': widget.userPhoto,
      'skipRefetch': true,
      'ts': DateTime.now().millisecondsSinceEpoch,
    };

    Future<void> revertOptimistic(String reason) async {
      debugPrint("LOGCAT_DEBUG: [_toggleFollow] Reverting '$targetName' -> $previousStatus ($reason)");
      FeedPostFollowButton.recordLocalToggle(
        targetName,
        previousStatus,
        userId: _targetUserId,
        shopId: _shopId,
      );
      await FeedPostFollowButton.writeLocalFollow(prefs, targetName, previousStatus);
      await prefs.setInt(countKey, previousCount);
      ReelsRecommendationService.instance.recordFollowChange(targetName, previousStatus);
      if (mounted) {
        setState(() {
          _isFollowing = previousStatus;
        });
      }
      FeedPostFollowButton.globalFollowNotifier.value = {
        'username': targetName,
        'isFollowing': previousStatus,
        'targetUserId': _targetUserId,
        'shopId': _shopId,
        'userPhoto': widget.userPhoto,
        'skipRefetch': true,
        'reverted': true,
        'ts': DateTime.now().millisecondsSinceEpoch,
      };
    }

    try {
      String? token = await FeedPostFollowButton.ensureReelsBackendJwt(prefs);
      if (_targetUserId == null && targetName.isNotEmpty) {
        final userResponse = await http
            .get(
              Uri.parse('${ApiConfig.baseUrl}/auth/user-by-name/${Uri.encodeComponent(targetName)}'),
            )
            .timeout(const Duration(seconds: 5));
        if (userResponse.statusCode == 200) {
          final userData = jsonDecode(userResponse.body);
          _targetUserId = userData['id'] is int
              ? userData['id'] as int
              : int.tryParse(userData['id']?.toString() ?? '');
          if ((_shopId == null || _shopId!.isEmpty) && userData['shopId'] != null) {
            _shopId = userData['shopId'].toString().trim();
          }
        }
      }

      debugPrint("LOGCAT_DEBUG: [_toggleFollow] hasJwt=${token != null}, _targetUserId=$_targetUserId");
      if (_targetUserId == null || token == null || token.isEmpty) {
        await revertOptimistic('missing targetUserId or Reels JWT');
        return;
      }

      final url = newStatus
          ? '${ApiConfig.baseUrl}/auth/follow'
          : '${ApiConfig.baseUrl}/auth/unfollow';

      Future<http.Response> sendToggle(String bearer) => http
          .post(
            Uri.parse(url),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $bearer',
            },
            body: jsonEncode({'followingId': _targetUserId}),
          )
          .timeout(const Duration(seconds: 6));

      var response = await sendToggle(token);
      if (response.statusCode == 401 || response.statusCode == 403) {
        final refreshed = await FeedPostFollowButton.ensureReelsBackendJwt(
          prefs,
          forceRefresh: true,
        );
        if (refreshed != null && refreshed.isNotEmpty) {
          response = await sendToggle(refreshed);
        }
      }

      if (response.statusCode != 200) {
        await revertOptimistic('HTTP ${response.statusCode}: ${response.body}');
        return;
      }

      debugPrint("LOGCAT_DEBUG: [_toggleFollow] Persisted $newStatus for '$targetName' (id=$_targetUserId)");
      FeedPostFollowButton.recordLocalToggle(
        targetName,
        newStatus,
        userId: _targetUserId,
        shopId: _shopId,
      );

      if (newStatus && targetName.isNotEmpty) {
        final myUsername = prefs.getString('userName') ?? prefs.getString('username') ?? 'balt.user';
        final myPhoto = prefs.getString('userPhoto') ?? prefs.getString('profilePhoto') ?? '';
        unawaited(
          NotificationStorage.createNotification(
            type: 'follow',
            fromUsername: myUsername,
            fromUserPhoto: myPhoto,
            toUsername: targetName,
            message: 'started following your shop.',
          ).catchError((_) {}),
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
        'username': targetName,
        'isFollowing': newStatus,
        'targetUserId': _targetUserId,
        'shopId': _shopId,
        'userPhoto': widget.userPhoto,
        'synced': true,
        'ts': DateTime.now().millisecondsSinceEpoch,
      };
    } catch (e) {
      await revertOptimistic('exception: $e');
    } finally {
      _isToggling = false;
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
                            ? (subStatus.freeSwipesTrialEnabled
                                ? 'You have used ${subStatus.effectiveTrialLimit} free deal swipes. Tap to unlock full deal details with the £2/month Unlimited Pass.'
                                : 'Paid Mode is active. Tap to unlock full deal details with the £2/month Unlimited Pass.')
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
  final bool isLight;
  const ProfileThumbnailPlaceholder({
    Key? key,
    this.iconSize = 34,
    this.isLight = false,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Container(
      color: isLight ? const Color(0xFFF3F4F6) : const Color(0xFF1E1E22),
      child: Center(
        child: Icon(
          Icons.image_outlined,
          color: isLight ? const Color(0xFF9CA3AF) : const Color(0xFF5A5A64),
          size: iconSize,
        ),
      ),
    );
  }
}


class VideoThumbnailTile extends StatefulWidget {
  final String videoUrl;
  final String? fallbackImageUrl;
  final bool isLight;

  const VideoThumbnailTile({
    Key? key,
    required this.videoUrl,
    this.fallbackImageUrl,
    this.isLight = false,
  }) : super(key: key);

  @override
  State<VideoThumbnailTile> createState() => _VideoThumbnailTileState();
}

class _VideoThumbnailTileState extends State<VideoThumbnailTile> {
  static int _activeDecoders = 0;
  VideoPlayerController? _controller;
  bool _isInitialized = false;
  bool _isLoading = true;
  int _loadToken = 0;
  File? _cachedImageFile;
  File? _cachedVideoFile;

  @override
  void initState() {
    super.initState();
    _checkLocalCacheAndInit();
  }

  @override
  void didUpdateWidget(covariant VideoThumbnailTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.videoUrl.trim() != oldWidget.videoUrl.trim() ||
        (widget.fallbackImageUrl ?? '').trim() !=
            (oldWidget.fallbackImageUrl ?? '').trim()) {
      _loadToken++;
      _controller?.dispose();
      _controller = null;
      _isInitialized = false;
      _cachedImageFile = null;
      _cachedVideoFile = null;
      _isLoading = true;
      _checkLocalCacheAndInit();
    }
  }

  Future<void> _checkLocalCacheAndInit() async {
    final int token = ++_loadToken;
    final vUrl = widget.videoUrl.trim();
    final fallback = (widget.fallbackImageUrl ?? '').trim();

    debugPrint("LOGCAT_DEBUG: [VideoThumbnailTile] Starting init for url: $vUrl (fallback: $fallback)");

    try {
      // 1. Check local persistent thumbnail cache in SharedPreferences / Disk
      try {
        final prefs = await SharedPreferences.getInstance();
        if (!mounted || token != _loadToken) return;
        final localThumbPath = prefs.getString('local_thumb_${vUrl.hashCode}');
        if (localThumbPath != null && localThumbPath.isNotEmpty) {
          final file = File(localThumbPath);
          if (file.existsSync()) {
            debugPrint("LOGCAT_DEBUG: [VideoThumbnailTile] Found local persistent image thumbnail: $localThumbPath");
            if (mounted && token == _loadToken) {
              setState(() {
                _cachedImageFile = file;
                _isLoading = false;
              });
            }
            return;
          }
        }
      } catch (e) {
        debugPrint("LOGCAT_DEBUG: [VideoThumbnailTile] SharedPreferences check error: $e");
      }

      // 2. Check if fallback image is cached locally via ReelsCacheManager
      if (fallback.isNotEmpty && fallback.startsWith('http') && !isGenericMediaUrl(fallback)) {
        try {
          final cacheFile = await ReelsCacheManager.instance.getSingleFile(fallback);
          if (cacheFile.existsSync() && mounted && token == _loadToken) {
            debugPrint("LOGCAT_DEBUG: [VideoThumbnailTile] Loaded fallback image from cache: ${cacheFile.path}");
            setState(() {
              _cachedImageFile = cacheFile;
              _isLoading = false;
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
        if (!mounted || token != _loadToken) return;
      }

      _activeDecoders++;
      debugPrint("LOGCAT_DEBUG: [VideoThumbnailTile] Active decoders count: $_activeDecoders/2. Initializing video: $vUrl");

      try {
        if (vUrl.startsWith('http')) {
          final fileInfo = await ReelsCacheManager.instance.getFileFromCache(vUrl);
          if (!mounted || token != _loadToken) return;
          if (fileInfo != null && fileInfo.file.existsSync()) {
            debugPrint("LOGCAT_DEBUG: [VideoThumbnailTile] Video is pre-cached on disk: ${fileInfo.file.path}");
            _cachedVideoFile = fileInfo.file;
          } else {
            debugPrint("LOGCAT_DEBUG: [VideoThumbnailTile] Streaming frame over network: $vUrl");
            _controller = VideoPlayerController.networkUrl(
              Uri.parse(vUrl),
              videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
            );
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
              if (mounted && token == _loadToken) {
                setState(() {
                  _cachedImageFile = extractedFile;
                  _isLoading = false;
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
          if (mounted && token == _loadToken) {
            debugPrint("LOGCAT_DEBUG: [VideoThumbnailTile] Video frame successfully initialized & paused for $vUrl");
            setState(() {
              _isInitialized = true;
              _isLoading = false;
            });
          }
        }
      } catch (e) {
        debugPrint("LOGCAT_DEBUG: [VideoThumbnailTile] ERROR initializing video thumbnail for $vUrl: $e");
        if (mounted && token == _loadToken) {
          setState(() {
            _isInitialized = false;
          });
        }
      } finally {
        _activeDecoders = (_activeDecoders - 1).clamp(0, 999);
        debugPrint("LOGCAT_DEBUG: [VideoThumbnailTile] Released decoder slot. Active decoders remaining: $_activeDecoders");
      }
    } finally {
      if (mounted && token == _loadToken && _isLoading) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  void dispose() {
    _loadToken++;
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
    final bool hasValidFallback =
        fallback.isNotEmpty && fallback.startsWith('http') && !isGenericMediaUrl(fallback);

    if (hasValidFallback) {
      return CachedNetworkImage(
        imageUrl: fallback,
        fit: BoxFit.cover,
        fadeInDuration: const Duration(milliseconds: 180),
        placeholder: (context, url) => DarkShimmerBox(isLight: widget.isLight),
        errorWidget: (context, url, error) => _isLoading
            ? DarkShimmerBox(isLight: widget.isLight)
            : ProfileThumbnailPlaceholder(isLight: widget.isLight),
      );
    }

    if (_isLoading) {
      return DarkShimmerBox(isLight: widget.isLight);
    }

    return ProfileThumbnailPlaceholder(isLight: widget.isLight);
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

