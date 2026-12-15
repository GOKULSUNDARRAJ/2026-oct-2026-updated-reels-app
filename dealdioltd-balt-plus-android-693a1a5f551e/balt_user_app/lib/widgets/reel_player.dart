import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:video_player/video_player.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:share_plus/share_plus.dart';
import 'package:http/http.dart' as http;
import '../api_config.dart';
import '../home_screen.dart';
import '../brand_profile_screen.dart';
import '../deal_claim_bottom_sheet.dart';
import 'home_feed_utils.dart';
export 'home_feed_utils.dart'
    show ReelAudioManager, FeedVideoManager, optimizeMediaUrlForCdn;
import 'home_feed_widgets.dart';
import 'likes_and_plays_bottom_sheet.dart';
import 'reel_comments_bottom_sheet.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:visibility_detector/visibility_detector.dart';
import 'reel_text_overlay.dart';
import '../audio_cache_manager.dart';
import 'post_options_bottom_sheet.dart';
import 'rotating_location_time_subtitle.dart';
import '../services/reels_recommendation_service.dart';
import '../services/deal_subscription_service.dart';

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
  Timer? _smoothProgressTicker;
  int _lastReportedVideoPosMs = 0;
  DateTime? _lastReportedVideoWallTime;
  DateTime? _imageAudioLoopStartWallTime;
  bool _isScrubbing = false;
  bool _isSeekInFlight = false;
  int? _queuedSeekMs;
  bool _queuedSeekIsFinal = false;
  bool _isLoopResetInFlight = false;
  bool _isInitialized = false;
  bool _isSaved = false;
  bool _isLiked = false;
  bool _canDelete = false;
  int _likesCount = 0;
  final List<_FloatingHeartBurstData> _floatingHearts = <_FloatingHeartBurstData>[];
  Offset? _lastDoubleTapLocalPosition;
  int _heartBurstSeed = 0;
  int _likeButtonBounceVersion = 0;
  bool _showPlayOverlay = false;
  bool _userPaused = false;
  List<Map<String, dynamic>> _videoClipsData = [];
  int _currentClipIndex = 0;
  int _currentPostImageIndex = 0;
  static final Map<String, Size> _reelPostImageDimensionCache = <String, Size>{};
  final Set<String> _resolvingReelImagePaths = <String>{};

  void _ensureReelPostImageDimensionResolved(String rawPath) {
    final String cleanPath = rawPath.startsWith('file://')
        ? rawPath.replaceFirst('file://', '')
        : rawPath.trim();
    if (cleanPath.isEmpty ||
        _reelPostImageDimensionCache.containsKey(cleanPath) ||
        _resolvingReelImagePaths.contains(cleanPath)) {
      return;
    }
    _resolvingReelImagePaths.add(cleanPath);

    ImageProvider? provider;
    if (cleanPath.startsWith('http')) {
      provider = CachedNetworkImageProvider(cleanPath);
    } else if (File(cleanPath).existsSync()) {
      provider = FileImage(File(cleanPath));
    }
    if (provider == null) {
      _resolvingReelImagePaths.remove(cleanPath);
      return;
    }

    final ImageStream stream = provider.resolve(const ImageConfiguration());
    late final ImageStreamListener listener;
    listener = ImageStreamListener(
      (ImageInfo info, bool synchronousCall) {
        _resolvingReelImagePaths.remove(cleanPath);
        final double w = info.image.width.toDouble();
        final double h = info.image.height.toDouble();
        if (w > 0 && h > 0) {
          _reelPostImageDimensionCache[cleanPath] = Size(w, h);
          if (!synchronousCall && mounted) {
            setState(() {});
          }
        }
        try {
          stream.removeListener(listener);
        } catch (_) {}
      },
      onError: (dynamic _, StackTrace? __) {
        _resolvingReelImagePaths.remove(cleanPath);
        try {
          stream.removeListener(listener);
        } catch (_) {}
      },
    );
    stream.addListener(listener);
  }
  bool _hideDealOverlayFor5Sec = false;
  Timer? _dealHideTimer;
  bool _isPlayingWithExternalAudio = false;
  StreamSubscription<Duration>? _audioPosSub;
  DateTime? _bufferingStartTime;
  int _initRequestToken = 0;

  void _syncPlaybackState() {
    final reelId = widget.reelData['id']?.toString() ?? widget.key?.toString() ?? 'reel';

    if (widget.isFocused && !_userPaused && mounted) {
      // 1. Set this reel as the single global active reel (mutes/pauses all others)
      ReelAudioManager.setActiveReel(
        reelId,
        bgPlayer: _bgAudioPlayer,
        multiPlayers: _multiAudioPlayers.isNotEmpty ? _multiAudioPlayers : null,
      );
      FeedVideoManager.setActive(
        reelId,
        _controller,
        audioPlayer: _bgAudioPlayer,
        multiAudioPlayers: _multiAudioPlayers.isNotEmpty ? _multiAudioPlayers : null,
      );

      // 2. Play video if initialized and ensure only the active reel plays with audio
      if (_isInitialized && _controller != null) {
        final bool isFinal = checkIsFinalComposited(widget.reelData);
        final double activeVol = isFinal ? 1.0 : resolveVideoVolume(widget.reelData);
        _controller!.setVolume(activeVol).catchError((_) {});
        if (!_controller!.value.isPlaying) {
          _controller!.play();
          ReelsRecommendationService.instance.metrics.recordSwipePlaybackStarted();
        }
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
      // Not focused or user paused: mute and pause so background controllers never emit audio
      if (_isInitialized && _controller != null) {
        _controller!.setVolume(0.0).catchError((_) {});
        if (_controller!.value.isPlaying) {
          _controller!.pause();
        }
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

  static const bool kShowShopAdminReelSwipes = true;
  Timer? _swipePollTimer;
  DateTime? _focusStartTime;
  bool _hasCompletedInFocus = false;

  void _flushFocusWatch() {
    final start = _focusStartTime;
    _focusStartTime = null;
    if (start == null || _hasCompletedInFocus) return;
    final ms = DateTime.now().difference(start).inMilliseconds;
    if (ms >= 2000) {
      ReelsRecommendationService.instance.recordReelWatch(widget.reelData, watchTimeMs: ms);
    } else if (ms >= 300 && ms < 2000) {
      ReelsRecommendationService.instance.recordReelSkip(widget.reelData, watchTimeMs: ms);
    }
  }

  String? _boundLikeReelId;

  @override
  void initState() {
    super.initState();
    if (widget.isFocused) {
      _focusStartTime = DateTime.now();
      ReelsRecommendationService.instance.markReelSeen(widget.reelData);
    }
    _initLikeStateFromReel();
    _loadSavedState();
    SwipeTrackerService.loadItemSwipeCount(widget.reelData);
    _swipePollTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (mounted && widget.isFocused) {
        SwipeTrackerService.loadItemSwipeCount(widget.reelData);
      }
    });
    HomeScreen.globalPostSettingsNotifier.addListener(_handleGlobalSettingsChange);
    FeedPostLikeButton.globalLikeNotifier.addListener(_handleGlobalLikeChange);

    final rawClips = widget.reelData['videoClips'] as List<dynamic>?;
    if (rawClips != null && rawClips.isNotEmpty) {
      _videoClipsData = List<Map<String, dynamic>>.from(rawClips);
    }
    final bool isImage = checkIsImageMedia(widget.reelData);
    if (!isImage) {
      _initializeVideo();
    }
    _initializeAudio();
    _smoothProgressTicker = Timer.periodic(const Duration(milliseconds: 16), (_) {
      if (!mounted || !widget.isFocused || _isScrubbing) return;
      _updateTimelineProgress();
    });
  }

  void _handleGlobalSettingsChange() {
    final event = HomeScreen.globalPostSettingsNotifier.value;
    if (event != null && mounted) {
      final targetId = event['id']?.toString().trim();
      final myId = widget.reelData['id']?.toString().trim();
      final myServerId = widget.reelData['serverId']?.toString().trim();
      final myFeedId = widget.reelData['feedItemId']?.toString().trim();
      if (targetId != null && (targetId == myId || targetId == myServerId || targetId == myFeedId || isSameFeedPost(widget.reelData, event))) {
        final setting = event['setting']?.toString();
        final value = event['value'] == true;
        setState(() {
          if (setting == 'comments') widget.reelData['comments_disabled'] = value;
          if (setting == 'likes') widget.reelData['likes_disabled'] = value;
          if (setting == 'shares') widget.reelData['shares_disabled'] = value;
        });
      }
    }
  }

  void _loadSavedState() async {
    final prefs = await SharedPreferences.getInstance();
    final userRole = (prefs.getString('userRole') ?? 'user').trim().toLowerCase();
    final currentUsername = (prefs.getString('userName') ?? prefs.getString('username') ?? '').trim().toLowerCase();
    final reelOwner = (widget.reelData['username'] ?? widget.reelData['userName'] ?? '').toString().trim().toLowerCase();
    final isOwner = reelOwner.isNotEmpty && reelOwner == currentUsername;
    final canDelete = isOwner || userRole == 'admin' || (userRole == 'shopowner' && (reelOwner.isEmpty || reelOwner == currentUsername));

    final reelId = (widget.reelData['id'] ?? widget.reelData['serverId'] ?? widget.reelData['feedItemId'])?.toString().trim();
    bool isSaved = false;
    if (reelId != null && reelId.isNotEmpty) {
      isSaved = prefs.getBool('saved_post_$reelId') ?? false;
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
    }
    if (mounted) {
      setState(() {
        _isSaved = isSaved;
        _canDelete = canDelete;
      });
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
    ReelsRecommendationService.instance.recordReelInteraction(
      widget.reelData,
      isLiked: _isLiked,
      isSaved: nextState,
    );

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

  void _initLikeStateFromReel() {
    _boundLikeReelId = FeedPostLikeButton.resolvePostId(widget.reelData);
    final cached = FeedPostLikeButton.getCachedState(_boundLikeReelId);
    final bool postAuthoritative = widget.reelData['hasViewerLikeState'] == true;

    if (cached != null) {
      _likesCount = FeedPostLikeButton.parseLikeCount(cached['likesCount']);
      _isLiked = cached['isLiked'] == true && _likesCount > 0;
    } else {
      _likesCount = FeedPostLikeButton.parseLikeCount(
        widget.reelData['likesCount'] ?? widget.reelData['likes'],
      );
      _isLiked = widget.reelData['isLiked'] == true && _likesCount > 0;
      if (postAuthoritative && _boundLikeReelId != null) {
        FeedPostLikeButton.syncFromServer(widget.reelData);
      }
    }

    final bool isAuth =
        (cached != null && cached['authoritative'] == true) || postAuthoritative;
    if (!isAuth &&
        _boundLikeReelId != null &&
        int.tryParse(_boundLikeReelId!) != null) {
      unawaited(FeedPostLikeButton.fetchReelLikeState(_boundLikeReelId!));
    }
  }

  void _handleGlobalLikeChange() {
    final event = FeedPostLikeButton.globalLikeNotifier.value;
    if (event == null || !mounted) return;
    if (event['clearAll'] == true) {
      if (_isLiked) {
        setState(() {
          _isLiked = false;
          widget.reelData['isLiked'] = false;
        });
      }
      return;
    }
    final eventId = event['id']?.toString().trim();
    if (eventId == null || eventId.isEmpty || eventId != _boundLikeReelId) return;

    final bool nextLiked = event['isLiked'] == true;
    final int nextCount = FeedPostLikeButton.parseLikeCount(event['likesCount']);
    final bool nextDisabled = event['likesDisabled'] == true;
    if (nextLiked != _isLiked || nextCount != _likesCount || nextDisabled) {
      setState(() {
        _isLiked = nextLiked;
        _likesCount = nextCount;
        widget.reelData['isLiked'] = nextLiked;
        widget.reelData['likes'] = nextCount.toString();
        widget.reelData['likesCount'] = nextCount;
        if (nextDisabled) widget.reelData['likes_disabled'] = true;
      });
    }
  }

  void _handleDoubleTapLike() {
    if (!FeedPostLikeButton.isLikesDisabled(widget.reelData)) {
      if (!_isLiked) {
        _toggleLike(forceTargetLiked: true);
      } else {
        setState(() {
          _likeButtonBounceVersion++;
        });
      }
    }
    HapticFeedback.lightImpact();

    final int id = ++_heartBurstSeed;
    final math.Random rng = math.Random(id * 9973 + DateTime.now().microsecondsSinceEpoch);
    final double direction = (id.isEven ? 1.0 : -1.0);
    final double initialTilt = direction * (0.14 + rng.nextDouble() * 0.14);
    final double horizontalDrift = direction * (10.0 + rng.nextDouble() * 14.0);

    setState(() {
      _floatingHearts.add(
        _FloatingHeartBurstData(
          id: id,
          localPosition: _lastDoubleTapLocalPosition,
          initialTilt: initialTilt,
          horizontalDrift: horizontalDrift,
        ),
      );
    });
  }

  void _handleHeartTap() {
    if (FeedPostLikeButton.isLikesDisabled(widget.reelData)) {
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
    _toggleLike();
  }

  void _toggleLike({bool? forceTargetLiked}) {
    final bool prevLiked = _isLiked;
    final int prevCount = _likesCount;
    final bool targetLiked = forceTargetLiked ?? !prevLiked;
    if (targetLiked == prevLiked) return;
    if (FeedPostLikeButton.isToggleInFlight(_boundLikeReelId)) return;

    setState(() {
      _likeButtonBounceVersion++;
      if (_boundLikeReelId == null) {
        _isLiked = targetLiked;
        _likesCount = targetLiked ? prevCount + 1 : (prevCount > 0 ? prevCount - 1 : 0);
      }
    });

    unawaited(
      FeedPostLikeButton.toggleLike(
        context: context,
        post: widget.reelData,
        prevLiked: prevLiked,
        prevCount: prevCount,
        forceTargetLiked: forceTargetLiked,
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
      debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusic] SCREEN=REELS MODE=PENDING videoVol=$videoVol musicVol=$musicVol trimStartMs=$musicStartMs");
      _isPlayingWithExternalAudio = true;
      _setupExternalAudioPlayer();
    } else if (!hasSelected) {
      if (isVideo) {
        debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusic] SCREEN=REELS MODE=ORIGINAL_ONLY videoVol=$videoVol");
      }
      _isPlayingWithExternalAudio = false;
      _bgAudioPlayer?.stop();
      _bgAudioPlayer?.dispose();
      _bgAudioPlayer = null;
      _imageLoopTimer?.cancel();
      _imageLoopTimer = null;
    } else if (isFinalComposited) {
      debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicTrace] REELS_FINAL postId=${widget.reelData['id']} videoUrl=${widget.reelData['videoUrl']} trimStartMs=$musicStartMs trimDurationMs=$musicDurationMs");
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
          final cached = AudioCacheManager.instance.getCachedFilePathSync(src) ??
              await AudioCacheManager.instance.getCachedFilePath(src);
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
    _imageAudioLoopStartWallTime = DateTime.now();
    _imageLoopTimer = Timer.periodic(Duration(milliseconds: durationMs), (timer) {
      if (!mounted || _userPaused || !widget.isFocused || _bgAudioPlayer == null) return;
      _imageAudioLoopStartWallTime = DateTime.now();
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
          final cached = AudioCacheManager.instance.getCachedFilePathSync(src) ??
              await AudioCacheManager.instance.getCachedFilePath(src);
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
    final int initToken = ++_initRequestToken;
    final int initStartMs = DateTime.now().millisecondsSinceEpoch;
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
    if (cleanPath.startsWith('http') || cleanPath.startsWith('/uploads')) {
      cleanPath = optimizeMediaUrlForCdn(cleanPath, isVideo: true);
    }

    VideoPlayerController? newCtrl;
    bool success = false;

    // 0. Reuse prepared controller from adjacent pool if available
    final pooledCtrl = FeedVideoManager.takePreparedController(cleanPath) ??
        FeedVideoManager.takePreparedController((widget.reelData['videoUrl'] ?? '').toString());
    if (pooledCtrl != null && pooledCtrl.value.isInitialized) {
      newCtrl = pooledCtrl;
      success = true;
      debugPrint("[ReelVideo] Reused prepared controller from pool: $cleanPath");
    }

    // 1. Try pre-cached disk file if it exists and is verified (> 1KB)
    if (!success && cleanPath.startsWith('http')) {
      try {
        final cachedInfo = await ReelsCacheManager.instance.getFileFromCache(cleanPath);
        if (!mounted || initToken != _initRequestToken) {
          oldController?.dispose();
          return;
        }
        if (cachedInfo != null && cachedInfo.file.existsSync() && cachedInfo.file.lengthSync() >= 1024) {
          final testCtrl = VideoPlayerController.file(cachedInfo.file);
          await testCtrl.initialize().timeout(const Duration(seconds: 4));
          if (!mounted || initToken != _initRequestToken) {
            await testCtrl.dispose();
            oldController?.dispose();
            return;
          }
          newCtrl = testCtrl;
          success = true;
          debugPrint("[ReelVideo] Initialized from cache: ${cachedInfo.file.path}");
        }
      } catch (cacheErr) {
        debugPrint("[ReelVideo] Cache file corrupted or failed, purging from cache: $cacheErr");
        ReelsCacheManager.instance.removeFile(cleanPath).catchError((_) {});
      }
    }

    // 2. Try local file if not http
    if (!success && !cleanPath.startsWith('http')) {
      final localFile = File(cleanPath);
      if (localFile.existsSync() && localFile.lengthSync() > 1000) {
        try {
          final testCtrl = VideoPlayerController.file(localFile);
          await testCtrl.initialize().timeout(const Duration(seconds: 5));
          if (!mounted || initToken != _initRequestToken) {
            await testCtrl.dispose();
            oldController?.dispose();
            return;
          }
          newCtrl = testCtrl;
          success = true;
          debugPrint("[ReelVideo] Initialized from local file: $cleanPath");
        } catch (localErr) {
          debugPrint("[ReelVideo] Local file initialization failed: $localErr");
          final fallbackUrl = (widget.reelData['videoUrl'] ?? widget.reelData['video_url'] ?? '').toString();
          if (fallbackUrl.startsWith('http')) {
            cleanPath = optimizeMediaUrlForCdn(fallbackUrl, isVideo: true);
          }
        }
      }
    }

    // 3. Fall back directly to network URL streaming
    if (!success && cleanPath.startsWith('http')) {
      try {
        final testCtrl = VideoPlayerController.networkUrl(Uri.parse(cleanPath));
        await testCtrl.initialize().timeout(const Duration(seconds: 8));
        if (!mounted || initToken != _initRequestToken) {
          await testCtrl.dispose();
          oldController?.dispose();
          return;
        }
        newCtrl = testCtrl;
        success = true;
        debugPrint("[ReelVideo] Initialized via network streaming: $cleanPath");
        ReelsCacheManager.instance.getSingleFile(cleanPath).then((_) {}).catchError((_) {});
      } catch (netErr) {
        debugPrint("[ReelVideo] Network streaming failed: $netErr");
      }
    }

    // 4. One retry for network streaming if first attempt timed out
    if (!success && cleanPath.startsWith('http') && mounted && initToken == _initRequestToken) {
      try {
        await Future.delayed(const Duration(milliseconds: 800));
        if (mounted && initToken == _initRequestToken) {
          final testCtrl = VideoPlayerController.networkUrl(Uri.parse(cleanPath));
          await testCtrl.initialize().timeout(const Duration(seconds: 10));
          if (!mounted || initToken != _initRequestToken) {
            await testCtrl.dispose();
            oldController?.dispose();
            return;
          }
          newCtrl = testCtrl;
          success = true;
          debugPrint("[ReelVideo] Network streaming succeeded on retry: $cleanPath");
        }
      } catch (retryErr) {
        debugPrint("[ReelVideo] Retry failed: $retryErr");
      }
    }

    if (!mounted || initToken != _initRequestToken) {
      newCtrl?.dispose();
      oldController?.dispose();
      return;
    }

    if (!success || newCtrl == null) {
      debugPrint('[ReelVideo] Video failed to initialize after all fallbacks: $cleanPath');
      if (mounted) {
        setState(() {
          _isInitialized = true;
        });
      }
      oldController?.dispose();
      return;
    }

    ReelsRecommendationService.instance.metrics.recordTimeToFirstFrame(
      DateTime.now().millisecondsSinceEpoch - initStartMs,
    );

    try {
      _controller = newCtrl;
      final bool shouldLoopController = isFinal || hasLocalFile || _videoClipsData.length <= 1;
      _controller!.setLooping(shouldLoopController);
      _controller!.addListener(_videoListener);

      final speed = (clipData?['speed'] as num?)?.toDouble() ?? 1.0;
      if (speed != 1.0 && speed > 0) {
        await _controller!.setPlaybackSpeed(speed);
      }

      final double effectiveControllerVol = isFinal ? 1.0 : resolveVideoVolume(widget.reelData);
      await _controller!.setVolume(effectiveControllerVol);

      final int videoTrimStartMs = (clipData?['trimStartMs'] as num?)?.toInt() ?? 0;
      if (!isFinal && videoTrimStartMs > 0) {
        await _controller!.seekTo(Duration(milliseconds: videoTrimStartMs));
      } else {
        await _controller!.seekTo(Duration.zero);
      }

      if (mounted) {
        setState(() {
          _isInitialized = true;
        });
      }

      if (widget.isFocused && mounted && !_userPaused) {
        await _controller!.play();
      }

      if (_isPlayingWithExternalAudio && widget.isFocused && !_userPaused) {
        if (_multiAudioPlayers.isNotEmpty) {
          final int posMs = _controller?.value.position.inMilliseconds ?? 0;
          _syncAudioTracksForHome(posMs);
        } else if (_bgAudioPlayer != null) {
          _bgAudioPlayer!.resume().catchError((_) {});
        }
      }
      _syncPlaybackState();

      if (isFinal) {
        debugPrint("LOGCAT_DEBUG_UPLOAD: [ReelsFinalAudio] finalUrl = $path");
        debugPrint("LOGCAT_DEBUG_UPLOAD: [ReelsFinalAudio] isFinalComposited = true");
      }

      oldController?.dispose();
    } catch (e) {
      debugPrint('ReelVideo setup error: $e');
      if (mounted) {
        setState(() {
          _isInitialized = true;
        });
      }
    }
  }

  int _getSmoothVideoPosMs() {
    if (_controller == null || !_controller!.value.isInitialized) return 0;
    final int rawPos = _controller!.value.position.inMilliseconds;
    final int dur = _controller!.value.duration.inMilliseconds;
    if (!_isSeekInFlight && !_isScrubbing) {
      if (rawPos != _lastReportedVideoPosMs || _lastReportedVideoWallTime == null) {
        _lastReportedVideoPosMs = rawPos;
        _lastReportedVideoWallTime = DateTime.now();
      }
    }
    if (_controller!.value.isPlaying &&
        !_controller!.value.isBuffering &&
        !_userPaused &&
        !_isScrubbing &&
        _lastReportedVideoWallTime != null) {
      final int elapsedMs = DateTime.now().difference(_lastReportedVideoWallTime!).inMilliseconds.clamp(0, 650);
      final double speed = _controller!.value.playbackSpeed > 0 ? _controller!.value.playbackSpeed : 1.0;
      final int interpolated = _lastReportedVideoPosMs + (elapsedMs * speed).round();
      return dur > 0 ? interpolated.clamp(0, dur) : interpolated;
    }
    return _lastReportedVideoPosMs > 0 ? _lastReportedVideoPosMs : rawPos;
  }

  void _seekToProgress(double targetProgress, {required bool isFinal}) {
    final double clampedProgress = targetProgress.clamp(0.0, 1.0);
    _timelineProgressNotifier.value = clampedProgress;

    if (_controller != null && _controller!.value.isInitialized) {
      final int durMs = _controller!.value.duration.inMilliseconds;
      if (durMs > 0) {
        final int targetMs = (clampedProgress * durMs).round().clamp(0, durMs > 40 ? durMs - 40 : durMs);
        _lastReportedVideoPosMs = targetMs;
        _lastReportedVideoWallTime = DateTime.now();
        _dispatchCoalescedVideoSeek(targetMs, isFinal: isFinal);
      }
    } else if (_bgAudioPlayer != null) {
      final int imgDur = resolveImageDurationMs(widget.reelData);
      if (imgDur > 0) {
        final int elapsedMs = (clampedProgress * imgDur).round().clamp(0, imgDur);
        _imageAudioLoopStartWallTime = DateTime.now().subtract(Duration(milliseconds: elapsedMs));
        if (isFinal) {
          final int musicStartMs = _resolveMusicTrimStartMs();
          _bgAudioPlayer!.seek(Duration(milliseconds: musicStartMs + elapsedMs)).catchError((_) {});
        }
      }
    }
  }

  void _dispatchCoalescedVideoSeek(int targetMs, {required bool isFinal}) {
    if (_controller == null || !_controller!.value.isInitialized) return;
    _queuedSeekMs = targetMs;
    _queuedSeekIsFinal = _queuedSeekIsFinal || isFinal;
    if (_isSeekInFlight) return;
    _processNextQueuedSeek();
  }

  Future<void> _processNextQueuedSeek() async {
    if (_isSeekInFlight) return;
    while (_queuedSeekMs != null && mounted && _controller != null && _controller!.value.isInitialized) {
      final int seekTarget = _queuedSeekMs!;
      final bool seekFinal = _queuedSeekIsFinal;
      _queuedSeekMs = null;
      _queuedSeekIsFinal = false;
      _isSeekInFlight = true;
      try {
        await _controller!.seekTo(Duration(milliseconds: seekTarget));
        _lastReportedVideoPosMs = seekTarget;
        _lastReportedVideoWallTime = DateTime.now();
        if (seekFinal && _isPlayingWithExternalAudio) {
          if (_multiAudioPlayers.isNotEmpty) {
            _homeAudioLoadingClips.clear();
            _homeAudioPlayingClips.clear();
            _syncAudioTracksForHome(_calculateReelTimelinePositionMs());
          } else if (_bgAudioPlayer != null) {
            final int musicStartMs = _resolveMusicTrimStartMs();
            await _bgAudioPlayer!.seek(Duration(milliseconds: musicStartMs + seekTarget));
            if (widget.isFocused && !_userPaused && _controller != null && _controller!.value.isPlaying) {
              await _bgAudioPlayer!.resume();
            }
          }
        }
      } catch (_) {
      } finally {
        _isSeekInFlight = false;
      }
    }
  }

  void _updateTimelineProgress() {
    if (!mounted || _isScrubbing) return;
    final bool isFinal = checkIsFinalComposited(widget.reelData);
    if (isFinal || _videoClipsData.length <= 1) {
      if (_controller != null && _controller!.value.isInitialized) {
        final dur = _controller!.value.duration.inMilliseconds;
        final pos = _getSmoothVideoPosMs();
        if (dur > 0) {
          _timelineProgressNotifier.value = (pos / dur).clamp(0.0, 1.0);
        }
      } else if (_bgAudioPlayer != null && _imageAudioLoopStartWallTime != null && !_userPaused) {
        final int imgDur = resolveImageDurationMs(widget.reelData);
        if (imgDur > 0) {
          final int elapsed = DateTime.now().difference(_imageAudioLoopStartWallTime!).inMilliseconds % imgDur;
          _timelineProgressNotifier.value = (elapsed / imgDur).clamp(0.0, 1.0);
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
        clipElapsed = (_getSmoothVideoPosMs() - clipStartTrim).clamp(0, currentClipDur);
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
      final int posMs = _controller!.value.position.inMilliseconds;
      final int durMs = _controller!.value.duration.inMilliseconds;
      if (!_isScrubbing && !_isSeekInFlight) {
        if (posMs != _lastReportedVideoPosMs || _lastReportedVideoWallTime == null) {
          _lastReportedVideoPosMs = posMs;
          _lastReportedVideoWallTime = DateTime.now();
        }
      }
      _updateTimelineProgress();
      final reelId = widget.reelData['id']?.toString() ?? widget.key?.toString() ?? 'reel';
      // Buffering stall watchdog: if stuck buffering for > 4s, kick-start playback
      if (_controller!.value.isBuffering) {
        _bufferingStartTime ??= DateTime.now();
        if (DateTime.now().difference(_bufferingStartTime!).inSeconds >= 4) {
          debugPrint("[ReelVideo] Buffering stall detected (>4s), re-triggering play...");
          ReelsRecommendationService.instance.metrics.recordBufferingEvent(
            DateTime.now().difference(_bufferingStartTime!).inMilliseconds,
          );
          _bufferingStartTime = null;
          if (widget.isFocused && !_userPaused && mounted) {
            _controller!.play().catchError((_) {});
          }
        }
      } else if (_bufferingStartTime != null) {
        ReelsRecommendationService.instance.metrics.recordBufferingEvent(
          DateTime.now().difference(_bufferingStartTime!).inMilliseconds,
        );
        _bufferingStartTime = null;
      }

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

      if (_isScrubbing || _isSeekInFlight || _isLoopResetInFlight) return;

      final bool isFinal = checkIsFinalComposited(widget.reelData);

      final clipData = _videoClipsData.isNotEmpty ? _videoClipsData[_currentClipIndex] : null;
      final int videoTrimStartMs = (clipData?['trimStartMs'] as num?)?.toInt() ?? 0;
      final int videoTrimEndMs = (clipData?['trimEndMs'] as num?)?.toInt() ?? 0;

      final bool hasCustomTrimOrMulti = (_videoClipsData.length > 1 && !isFinal) ||
          (!isFinal && (videoTrimStartMs > 0 || videoTrimEndMs > 0));
      final bool isAtEnd = (!isFinal && videoTrimEndMs > 0 && posMs >= videoTrimEndMs) ||
          (durMs > 0 &&
              ((hasCustomTrimOrMulti || _isPlayingWithExternalAudio)
                  ? (posMs >= durMs - 80 || (!_controller!.value.isPlaying && !_userPaused && posMs >= durMs - 300))
                  : (!_controller!.value.isPlaying && !_userPaused && posMs >= durMs - 200)));

      if (isAtEnd) {
        if (!_hasCompletedInFocus && widget.isFocused) {
          _hasCompletedInFocus = true;
          ReelsRecommendationService.instance.recordVideoCompleted(widget.reelData, watchTimeMs: durMs > 0 ? durMs : 5000);
        }
        if (_videoClipsData.length > 1 && !isFinal) {
          _isLoopResetInFlight = true;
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
          _loadClipAtIndex(_currentClipIndex).whenComplete(() {
            _isLoopResetInFlight = false;
          });
        } else {
          // Loop video back to start
          _isLoopResetInFlight = true;
          final int loopStartMs = isFinal ? 0 : videoTrimStartMs;
          _lastReportedVideoPosMs = loopStartMs;
          _lastReportedVideoWallTime = DateTime.now();
          _controller!.seekTo(Duration(milliseconds: loopStartMs)).then((_) {
            if (widget.isFocused && !_userPaused && mounted && _controller != null) {
              _controller!.play();
            }
          }).whenComplete(() {
            _isLoopResetInFlight = false;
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
      final resolvedId = FeedPostLikeButton.resolvePostId(widget.reelData);
      if (resolvedId != null && int.tryParse(resolvedId) != null) {
        final cached = FeedPostLikeButton.getCachedState(resolvedId);
        if (cached == null || cached['authoritative'] != true) {
          unawaited(FeedPostLikeButton.fetchReelLikeState(resolvedId));
        }
      }
    } catch (e) {
      debugPrint('Sync error: $e');
    }
  }

  @override
  void didUpdateWidget(covariant ReelPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextLikeId = FeedPostLikeButton.resolvePostId(widget.reelData);
    if (nextLikeId != _boundLikeReelId) {
      _initLikeStateFromReel();
    } else if (nextLikeId == null || !FeedPostLikeButton.hasActiveLocalToggle(nextLikeId)) {
      final cached = FeedPostLikeButton.getCachedState(nextLikeId);
      final int nextCount = cached != null
          ? FeedPostLikeButton.parseLikeCount(cached['likesCount'])
          : FeedPostLikeButton.parseLikeCount(
              widget.reelData['likesCount'] ?? widget.reelData['likes'],
            );
      final bool nextLiked = cached != null
          ? (cached['isLiked'] == true && nextCount > 0)
          : (widget.reelData['isLiked'] == true && nextCount > 0);
      if (nextCount != _likesCount) _likesCount = nextCount;
      if (nextLiked != _isLiked) _isLiked = nextLiked;
    }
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
        _focusStartTime = DateTime.now();
        _hasCompletedInFocus = false;
        ReelsRecommendationService.instance.markReelSeen(widget.reelData);
        _syncLatestCountsFromServer();
        if (_isInitialized && _controller != null && !_controller!.value.isPlaying) {
          _controller!.play().catchError((_) {});
        }
      } else {
        _flushFocusWatch();
      }
    }
    _syncPlaybackState();
  }

  @override
  void dispose() {
    _initRequestToken++;
    _flushFocusWatch();
    _swipePollTimer?.cancel();
    HomeScreen.globalPostSettingsNotifier.removeListener(_handleGlobalSettingsChange);
    FeedPostLikeButton.globalLikeNotifier.removeListener(_handleGlobalLikeChange);
    _audioPosSub?.cancel();
    _audioPosSub = null;
    _dealHideTimer?.cancel();
    _imageLoopTimer?.cancel();
    _imageLoopTimer = null;
    _imageClipTimer?.cancel();
    _imageClipTimer = null;
    _imageProgressTicker?.cancel();
    _imageProgressTicker = null;
    _smoothProgressTicker?.cancel();
    _smoothProgressTicker = null;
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
    stripExpiredDealFields(widget.reelData);
    final bool isDealExpired = isDealExpiredNow(widget.reelData);
    String captionText = cleanCaptionWithoutDealData(widget.reelData['caption']?.toString() ?? '');
    final reelUsername = widget.reelData['username'] ?? widget.reelData['userName'] ?? widget.reelData['name'] ?? 'balt.user';
    final reelUserPhoto = widget.reelData['userPhoto'] ?? widget.reelData['user_photo'] ?? widget.reelData['profilePic'] ?? '';
    final reelLocation = (widget.reelData['location'] ?? widget.reelData['city'] ?? '1.2 miles away').toString();

    final extractedDeal = extractDealDataFromCaption(widget.reelData['caption']?.toString() ?? '');
    Map<String, dynamic> dealData = {
      'id': widget.reelData['id'],
      'serverId': widget.reelData['serverId'] ?? widget.reelData['id'],
      'sourceItem': widget.reelData,
      'type': isPost ? 'POST' : 'REEL',
      'dealTitle': isDealExpired ? '' : (widget.reelData['dealTitle'] ?? extractedDeal['title'] ?? extractedDeal['dealTitle'] ?? ''),
      'dealDescription': isDealExpired ? '' : (widget.reelData['dealDescription'] ?? extractedDeal['description'] ?? extractedDeal['dealDescription'] ?? ''),
      'dealPrice': isDealExpired ? '' : (widget.reelData['dealPrice'] ?? extractedDeal['price'] ?? extractedDeal['dealPrice'] ?? ''),
      'offerPrice': isDealExpired ? '' : (widget.reelData['offerPrice'] ?? extractedDeal['offerPrice'] ?? widget.reelData['dealPrice'] ?? extractedDeal['price'] ?? ''),
      'originalPrice': isDealExpired ? '' : (widget.reelData['originalPrice'] ?? extractedDeal['originalPrice'] ?? ''),
      'discount': isDealExpired ? '' : (widget.reelData['discount'] ?? extractedDeal['discount'] ?? ''),
      'dealExpiry': widget.reelData['dealExpiry'] ?? widget.reelData['expiryDate'] ?? extractedDeal['dealExpiry'] ?? '',
      'dealExpiryDateTime': widget.reelData['dealExpiryDateTime'] ?? extractedDeal['dealExpiryDateTime'] ?? '',
      'dealSwipeLimit': widget.reelData['dealSwipeLimit'] ?? widget.reelData['maxSwipes'] ?? extractedDeal['dealSwipeLimit'] ?? extractedDeal['maxSwipes'] ?? 1,
      'maxSwipes': widget.reelData['maxSwipes'] ?? widget.reelData['dealSwipeLimit'] ?? extractedDeal['maxSwipes'] ?? extractedDeal['dealSwipeLimit'] ?? 1,
      'caption': widget.reelData['caption'],
      'buyProduct': isDealExpired ? '' : (widget.reelData['buyProduct'] ?? extractedDeal['buyProduct'] ?? ''),
      'getProduct': isDealExpired ? '' : (widget.reelData['getProduct'] ?? extractedDeal['getProduct'] ?? ''),
      'username': reelUsername,
      'userPhoto': reelUserPhoto,
      'location': reelLocation,
    };
    if (isDealExpiredNow(dealData)) {
      dealData['dealTitle'] = '';
      dealData['dealDescription'] = '';
      dealData['dealPrice'] = '';
      dealData['offerPrice'] = '';
      dealData['originalPrice'] = '';
      dealData['discount'] = '';
      dealData['buyProduct'] = '';
      dealData['getProduct'] = '';
    }
    final bool hasActiveDeal = !isDealExpired &&
        !isDealExpiredNow(dealData) &&
        dealData['dealTitle'] != null &&
        dealData['dealTitle'].toString().trim().isNotEmpty;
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
      final List<String> postImages = resolvePostImageUrls(widget.reelData);
      Widget buildSinglePostPage(String rawPath) {
        final String cleanImgPath =
            rawPath.startsWith('file://') ? rawPath.replaceFirst('file://', '') : rawPath.trim();
        final bool hasLocalImg =
            cleanImgPath.isNotEmpty && !cleanImgPath.startsWith('http') && File(cleanImgPath).existsSync();
        final bool hasHttpImg = cleanImgPath.startsWith('http');

        return InteractiveViewer(
          minScale: 1.0,
          maxScale: 3.0,
          child: Center(
            child: hasLocalImg
                ? Image.file(
                    File(cleanImgPath),
                    fit: BoxFit.contain,
                    width: double.infinity,
                    errorBuilder: (_, __, ___) => Container(color: Colors.black),
                  )
                : (hasHttpImg
                    ? CachedNetworkImage(
                        imageUrl: cleanImgPath,
                        fit: BoxFit.contain,
                        width: double.infinity,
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
      }

      if (postImages.length <= 1) {
        final String singlePath =
            postImages.isNotEmpty ? postImages.first : resolveImagePath(widget.reelData);
        mediaContent = buildSinglePostPage(singlePath);
      } else {
        for (final p in postImages) {
          _ensureReelPostImageDimensionResolved(p);
        }
        final int safeIndex = _currentPostImageIndex.clamp(0, postImages.length - 1);
        final String firstClean = postImages.first.startsWith('file://')
            ? postImages.first.replaceFirst('file://', '')
            : postImages.first.trim();
        final String currentClean = postImages[safeIndex].startsWith('file://')
            ? postImages[safeIndex].replaceFirst('file://', '')
            : postImages[safeIndex].trim();
        mediaContent = LayoutBuilder(
          builder: (context, constraints) {
            final double screenW = constraints.maxWidth;
            final Size? cachedSize = _reelPostImageDimensionCache[currentClean] ??
                _reelPostImageDimensionCache[firstClean];
            final double maxBoxH = (cachedSize != null && cachedSize.width > 0 && cachedSize.height > 0)
                ? (screenW / (cachedSize.width / cachedSize.height)).clamp(120.0, constraints.maxHeight)
                : constraints.maxHeight;
            return Center(
              child: SizedBox(
                width: screenW,
                height: maxBoxH,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    PageView.builder(
                      itemCount: postImages.length,
                      onPageChanged: (index) {
                        if (mounted && _currentPostImageIndex != index) {
                          setState(() {
                            _currentPostImageIndex = index;
                          });
                        }
                      },
                      itemBuilder: (context, index) {
                        return buildSinglePostPage(postImages[index]);
                      },
                    ),
                    Positioned(
                      top: 16,
                      right: 16,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.black.withOpacity(0.72),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(
                          '${safeIndex + 1}/${postImages.length}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      bottom: 14,
                      left: 0,
                      right: 0,
                      child: IgnorePointer(
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: List.generate(postImages.length, (i) {
                            final bool isActive = i == safeIndex;
                            return Container(
                              margin: const EdgeInsets.symmetric(horizontal: 3),
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: isActive
                                    ? const Color(0xFF0095F6)
                                    : Colors.white.withOpacity(0.6),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withOpacity(0.35),
                                    blurRadius: 3,
                                  ),
                                ],
                              ),
                            );
                          }),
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
    } else if (_isInitialized && _controller != null && _controller!.value.isInitialized) {
      mediaContent = Stack(
        alignment: Alignment.center,
        children: [
          SizedBox.expand(
            child: FittedBox(
              fit: BoxFit.contain,
              child: SizedBox(
                width: _controller!.value.size.width > 0 ? _controller!.value.size.width : 1080,
                height: _controller!.value.size.height > 0 ? _controller!.value.size.height : 1920,
                child: VideoPlayer(_controller!),
              ),
            ),
          ),
        ],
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
                  placeholder: (context, url) => Container(color: const Color(0xFF14181F)),
                  errorWidget: (context, url, error) => Container(color: const Color(0xFF14181F)),
                ),
              ),
          ],
        );
      }
    } else {
      final String localThumb = (widget.reelData['localThumbnailPath'] ?? '').toString().trim();
      final String fallbackImg = (localThumb.isNotEmpty && File(localThumb).existsSync())
          ? localThumb
          : resolveImagePath(widget.reelData);
      final String cleanFallback = fallbackImg.startsWith('file://') ? fallbackImg.replaceFirst('file://', '') : fallbackImg;
      final bool hasLocal = cleanFallback.isNotEmpty && !cleanFallback.startsWith('http') && File(cleanFallback).existsSync();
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
                placeholder: (context, url) => Container(color: const Color(0xFF14181F)),
                errorWidget: (context, url, error) => Container(color: const Color(0xFF14181F)),
              ),
            )
          else
            Container(color: const Color(0xFF14181F)),
          if (_isInitialized && !isImage && (_controller == null || !_controller!.value.isInitialized))
            Center(
              child: GestureDetector(
                onTap: () {
                  setState(() {
                    _isInitialized = false;
                  });
                  _initializeVideo();
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.65),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: Colors.white24),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: const [
                      Icon(Icons.refresh, color: Colors.white70, size: 18),
                      SizedBox(width: 8),
                      Text('Tap to retry', style: TextStyle(color: Colors.white70, fontSize: 13)),
                    ],
                  ),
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
        onDoubleTapDown: (details) {
          _lastDoubleTapLocalPosition = details.localPosition;
        },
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

            // Instagram-Style Smooth Floating Gradient Heart Animation Overlay on Double Tap
            if (_floatingHearts.isNotEmpty)
              LayoutBuilder(
                builder: (context, constraints) {
                  final Size areaSize = Size(constraints.maxWidth, constraints.maxHeight);
                  return IgnorePointer(
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        for (final burst in _floatingHearts)
                          _InstagramFloatingHeartBurst(
                            key: ValueKey<int>(burst.id),
                            data: burst,
                            areaSize: areaSize,
                            onCompleted: () {
                              if (!mounted) return;
                              setState(() {
                                _floatingHearts.removeWhere((item) => item.id == burst.id);
                              });
                            },
                          ),
                      ],
                    ),
                  );
                },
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
                  Builder(
                    builder: (context) {
                      final bool likesDisabled = widget.reelData['likes_disabled'] == true || widget.reelData['likes_disabled'] == 1 || widget.reelData['likes_disabled'] == 'true';
                      if (likesDisabled) return const SizedBox.shrink();
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 20),
                        child: Column(
                          children: [
                            GestureDetector(
                              onTap: _handleHeartTap,
                              child: _LikeHeartBounceIcon(
                                isLiked: _isLiked,
                                bounceVersion: _likeButtonBounceVersion,
                                size: 32,
                                unlikedColor: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 4),
                            GestureDetector(
                              onTap: () {
                                showLikesAndPlaysBottomSheet(context, widget.reelData, _likesCount);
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
                      );
                    },
                  ),

                  // Comment Button
                  Builder(
                    builder: (context) {
                      final bool commentsDisabled = widget.reelData['comments_disabled'] == true || widget.reelData['comments_disabled'] == 1 || widget.reelData['comments_disabled'] == 'true';
                      if (commentsDisabled) return const SizedBox.shrink();
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 20),
                        child: GestureDetector(
                          onTap: () async {
                            await showCommentsBottomSheet(context, widget.reelData);
                            if (mounted) setState(() {});
                          },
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
                      );
                    },
                  ),

                  // View Count Display (Next to / under Comment icon)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 20),
                    child: Column(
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
                  ),

                  // User Swipe Count Display (Only shown when reel has an active deal)
                  if (kShowShopAdminReelSwipes && hasActiveDeal)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 20),
                      child: ValueListenableBuilder<int>(
                        valueListenable: SwipeTrackerService.swipeUpdateNotifier,
                        builder: (context, _, __) {
                          final int swipesCount = SwipeTrackerService.getItemSwipeCountSync(widget.reelData);
                          return Column(
                            children: [
                              const Icon(
                                Icons.swipe_rounded,
                                color: Colors.white,
                                size: 28,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                _formatNumber(swipesCount),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                  shadows: [Shadow(color: Colors.black54, blurRadius: 4)],
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),

                  // Direct Message (Send) Button & Send Count
                  Builder(
                    builder: (context) {
                      final bool sharesDisabled = widget.reelData['shares_disabled'] == true || widget.reelData['shares_disabled'] == 1 || widget.reelData['shares_disabled'] == 'true';
                      if (sharesDisabled) return const SizedBox.shrink();
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 20),
                        child: GestureDetector(
                          onTap: () async {
                            ReelsRecommendationService.instance.recordReelInteraction(
                              widget.reelData,
                              isLiked: _isLiked,
                              isShared: true,
                            );
                            showShareBottomSheet(context, widget.reelData);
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
                      );
                    },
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
                  // More Options (Vert Dots) - shown when authorized (creator, admin, shopowner)
                  if (_canDelete) ...[
                    const SizedBox(height: 20),
                    GestureDetector(
                      onTap: () => showGlobalPostOptionsSheet(
                        context,
                        widget.reelData,
                        widget.onDelete,
                        () {
                          if (mounted) setState(() {});
                        },
                      ),
                      child: const Icon(Icons.more_vert, color: Colors.white, size: 28),
                    ),
                  ],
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
                            final targetId = widget.reelData['userId'] is int ? widget.reelData['userId'] as int : int.tryParse(widget.reelData['userId']?.toString() ?? widget.reelData['user_id']?.toString() ?? '');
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
                                  targetUserId: targetId,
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
                                    image: ((widget.reelData['userPhoto'] ?? '').toString().isNotEmpty &&
                                            (widget.reelData['userPhoto'] ?? '').toString().startsWith('http') &&
                                            !(widget.reelData['userPhoto'] ?? '').toString().contains('photo-1568901346375'))
                                        ? CachedNetworkImageProvider(widget.reelData['userPhoto'].toString()) as ImageProvider
                                        : const AssetImage('assets/icons/placeholder.png'),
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
                        ListenableBuilder(
                          listenable: Listenable.merge([
                            DealSubscriptionService.instance.statusNotifier,
                            DealClaimStateTracker.versionNotifier,
                          ]),
                          builder: (context, _) {
                            final subStatus = DealSubscriptionService.instance.currentStatus;
                            final bool isClaimed = DealClaimStateTracker.isDealClaimedSync(dealData);
                            final bool isLocked = !isClaimed && subStatus.isLocked;
                            return Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                // Curved Hand-Drawn Arrow (Hidden when already claimed or during 5s cooldown)
                                if (!isClaimed && !_hideDealOverlayFor5Sec) ...[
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
                                      gradient: isClaimed
                                          ? const LinearGradient(
                                              colors: [Color(0xFF0B6638), Color(0xFF059669)],
                                            )
                                          : const LinearGradient(
                                              colors: [Color(0xFFEF0028), Color(0xFFFF2A4D)],
                                            ),
                                      borderRadius: BorderRadius.circular(18),
                                      boxShadow: const [
                                        BoxShadow(color: Colors.black38, blurRadius: 4, offset: Offset(0, 2)),
                                      ],
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          isClaimed
                                              ? Icons.check_circle_rounded
                                              : (isLocked ? Icons.lock_rounded : Icons.local_offer_rounded),
                                          color: Colors.white,
                                          size: 14,
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          isClaimed
                                              ? 'Claimed'
                                              : (isLocked ? 'Deal' : 'Claim'),
                                          style: const TextStyle(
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
                            );
                          },
                        ),
                      ],
                      const SizedBox(width: 8),

                      // Follow Button
                      FeedPostFollowButton(
                        key: ValueKey('reel_follow_${widget.reelData['id']}_${widget.reelData['username'] ?? ''}'),
                        targetUsername: widget.reelData['username'] ?? 'balt.user',
                        targetUserId: widget.reelData['userId'] is int
                            ? widget.reelData['userId'] as int
                            : int.tryParse((widget.reelData['userId'] ?? '').toString()),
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

            // Interactive Smooth Seek Progress Bar at the bottom of the viewport
            if (!isPost || _bgAudioPlayer != null)
              Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final double barWidth = constraints.maxWidth > 0 ? constraints.maxWidth : MediaQuery.of(context).size.width;
                    return GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapDown: (details) {
                        final double target = (details.localPosition.dx / barWidth).clamp(0.0, 1.0);
                        _seekToProgress(target, isFinal: true);
                      },
                      onHorizontalDragStart: (details) {
                        setState(() {
                          _isScrubbing = true;
                        });
                        final double target = (details.localPosition.dx / barWidth).clamp(0.0, 1.0);
                        _seekToProgress(target, isFinal: false);
                      },
                      onHorizontalDragUpdate: (details) {
                        final double target = (details.localPosition.dx / barWidth).clamp(0.0, 1.0);
                        _seekToProgress(target, isFinal: false);
                      },
                      onHorizontalDragEnd: (_) {
                        setState(() {
                          _isScrubbing = false;
                        });
                        _seekToProgress(_timelineProgressNotifier.value, isFinal: true);
                      },
                      onHorizontalDragCancel: () {
                        setState(() {
                          _isScrubbing = false;
                        });
                        _seekToProgress(_timelineProgressNotifier.value, isFinal: true);
                      },
                      child: Container(
                        height: 24,
                        alignment: Alignment.bottomCenter,
                        color: Colors.transparent,
                        child: ValueListenableBuilder<double>(
                          valueListenable: _timelineProgressNotifier,
                          builder: (context, double progress, child) {
                            final double clamped = progress.clamp(0.0, 1.0);
                            final double barHeight = _isScrubbing ? 5.0 : 2.5;
                            final double thumbX = (barWidth * clamped).clamp(6.0, barWidth - 6.0);
                            return SizedBox(
                              height: _isScrubbing ? 14.0 : 2.5,
                              width: double.infinity,
                              child: Stack(
                                alignment: Alignment.bottomLeft,
                                clipBehavior: Clip.none,
                                children: [
                                  Container(
                                    height: barHeight,
                                    width: double.infinity,
                                    color: Colors.white.withOpacity(0.22),
                                  ),
                                  Container(
                                    height: barHeight,
                                    width: barWidth * clamped,
                                    color: Colors.white,
                                  ),
                                  if (_isScrubbing)
                                    Positioned(
                                      left: thumbX - 6.0,
                                      bottom: (barHeight / 2) - 6.0,
                                      child: Container(
                                        width: 12,
                                        height: 12,
                                        decoration: const BoxDecoration(
                                          color: Colors.white,
                                          shape: BoxShape.circle,
                                          boxShadow: [
                                            BoxShadow(
                                              color: Colors.black38,
                                              blurRadius: 4,
                                              offset: Offset(0, 1),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _FloatingHeartBurstData {
  final int id;
  final Offset? localPosition;
  final double initialTilt;
  final double horizontalDrift;

  const _FloatingHeartBurstData({
    required this.id,
    required this.localPosition,
    required this.initialTilt,
    required this.horizontalDrift,
  });
}

class _InstagramFloatingHeartBurst extends StatefulWidget {
  final _FloatingHeartBurstData data;
  final Size areaSize;
  final VoidCallback onCompleted;

  const _InstagramFloatingHeartBurst({
    super.key,
    required this.data,
    required this.areaSize,
    required this.onCompleted,
  });

  @override
  State<_InstagramFloatingHeartBurst> createState() =>
      _InstagramFloatingHeartBurstState();
}

class _InstagramFloatingHeartBurstState
    extends State<_InstagramFloatingHeartBurst>
    with SingleTickerProviderStateMixin {
  static const double _heartSize = 112.0;

  late final AnimationController _controller;
  late final Animation<double> _scaleAnim;
  late final Animation<double> _dyAnim;
  late final Animation<double> _dxAnim;
  late final Animation<double> _rotationAnim;
  late final Animation<double> _opacityAnim;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 950),
    );

    _scaleAnim = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(begin: 0.0, end: 1.24)
            .chain(CurveTween(curve: Curves.easeOutBack)),
        weight: 22,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 1.24, end: 0.94)
            .chain(CurveTween(curve: Curves.easeInOutCubic)),
        weight: 14,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 0.94, end: 1.05)
            .chain(CurveTween(curve: Curves.easeOutCubic)),
        weight: 16,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 1.05, end: 1.18)
            .chain(CurveTween(curve: Curves.easeInOut)),
        weight: 28,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 1.18, end: 0.88)
            .chain(CurveTween(curve: Curves.easeInCubic)),
        weight: 20,
      ),
    ]).animate(_controller);

    _dyAnim = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(begin: 0.0, end: -10.0)
            .chain(CurveTween(curve: Curves.easeOut)),
        weight: 24,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: -10.0, end: -165.0)
            .chain(CurveTween(curve: Curves.easeInOutCubic)),
        weight: 76,
      ),
    ]).animate(_controller);

    _dxAnim = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(begin: 0.0, end: widget.data.horizontalDrift * 0.35)
            .chain(CurveTween(curve: Curves.easeOut)),
        weight: 30,
      ),
      TweenSequenceItem(
        tween: Tween<double>(
          begin: widget.data.horizontalDrift * 0.35,
          end: widget.data.horizontalDrift,
        ).chain(CurveTween(curve: Curves.easeInOutSine)),
        weight: 70,
      ),
    ]).animate(_controller);

    final double tilt = widget.data.initialTilt;
    _rotationAnim = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(begin: tilt * 1.15, end: -tilt * 0.55)
            .chain(CurveTween(curve: Curves.easeOutCubic)),
        weight: 26,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: -tilt * 0.55, end: tilt * 0.25)
            .chain(CurveTween(curve: Curves.easeInOutSine)),
        weight: 24,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: tilt * 0.25, end: 0.0)
            .chain(CurveTween(curve: Curves.easeOutSine)),
        weight: 50,
      ),
    ]).animate(_controller);

    _opacityAnim = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(begin: 0.0, end: 1.0)
            .chain(CurveTween(curve: Curves.easeOut)),
        weight: 8,
      ),
      TweenSequenceItem(
        tween: ConstantTween<double>(1.0),
        weight: 60,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 1.0, end: 0.0)
            .chain(CurveTween(curve: Curves.easeInCubic)),
        weight: 32,
      ),
    ]).animate(_controller);

    _controller.forward().whenComplete(() {
      if (mounted) {
        widget.onCompleted();
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Offset tapCenter = widget.data.localPosition ??
        Offset(widget.areaSize.width / 2, widget.areaSize.height / 2);

    final double clampedX = tapCenter.dx.clamp(
      _heartSize * 0.55,
      math.max(_heartSize * 0.55, widget.areaSize.width - _heartSize * 0.55),
    );
    final double clampedY = tapCenter.dy.clamp(
      _heartSize * 0.85,
      math.max(_heartSize * 0.85, widget.areaSize.height - _heartSize * 0.55),
    );

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final double t = _controller.value;
        // Smoothly morph gradient from Instagram purple/magenta/pink to warm red/orange/gold
        final double colorMorph = Curves.easeInOut.transform((t * 1.35).clamp(0.0, 1.0));
        final Color c1 = Color.lerp(
          const Color(0xFF833AB4), // Instagram Royal Purple
          const Color(0xFFFF0844), // Vibrant Crimson Pink
          colorMorph,
        )!;
        final Color c2 = Color.lerp(
          const Color(0xFFE1306C), // Instagram Magenta Pink
          const Color(0xFFFF4E50), // Fiery Coral Red
          colorMorph,
        )!;
        final Color c3 = Color.lerp(
          const Color(0xFFFD1D1D), // Warm Red-Orange
          const Color(0xFFF9D423), // Golden Amber
          colorMorph,
        )!;

        return Positioned(
          left: clampedX - (_heartSize / 2) + _dxAnim.value,
          top: clampedY - (_heartSize / 2) + _dyAnim.value,
          child: Opacity(
            opacity: _opacityAnim.value.clamp(0.0, 1.0),
            child: Transform.rotate(
              angle: _rotationAnim.value,
              child: Transform.scale(
                scale: _scaleAnim.value,
                child: SizedBox(
                  width: _heartSize,
                  height: _heartSize,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      // Soft ambient glow / drop shadow
                      Icon(
                        Icons.favorite_rounded,
                        size: _heartSize,
                        color: c2.withOpacity(0.28),
                        shadows: const [
                          Shadow(
                            color: Colors.black38,
                            blurRadius: 18,
                            offset: Offset(0, 6),
                          ),
                        ],
                      ),
                      // Vibrant Instagram gradient heart
                      ShaderMask(
                        blendMode: BlendMode.srcIn,
                        shaderCallback: (Rect bounds) {
                          return LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: <Color>[c1, c2, c3],
                            stops: const <double>[0.0, 0.52, 1.0],
                          ).createShader(bounds);
                        },
                        child: const Icon(
                          Icons.favorite_rounded,
                          size: _heartSize,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _LikeHeartBounceIcon extends StatefulWidget {
  final bool isLiked;
  final int bounceVersion;
  final double size;
  final Color unlikedColor;

  const _LikeHeartBounceIcon({
    required this.isLiked,
    required this.bounceVersion,
    this.size = 32,
    this.unlikedColor = Colors.white,
  });

  @override
  State<_LikeHeartBounceIcon> createState() => _LikeHeartBounceIconState();
}

class _LikeHeartBounceIconState extends State<_LikeHeartBounceIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scaleAnim;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 380),
    );
    _scaleAnim = TweenSequence<double>([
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
    ]).animate(_controller);
  }

  @override
  void didUpdateWidget(covariant _LikeHeartBounceIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.bounceVersion != oldWidget.bounceVersion ||
        widget.isLiked != oldWidget.isLiked) {
      _controller.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ScaleTransition(
      scale: _scaleAnim,
      child: Icon(
        widget.isLiked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
        color: widget.isLiked ? const Color(0xFFFF2D55) : widget.unlikedColor,
        size: widget.size,
      ),
    );
  }
}
