import 'dart:async';
import 'dart:io';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import 'package:video_player/video_player.dart';
import 'package:audioplayers/audioplayers.dart';
import '../api_config.dart';
import '../services/reels_recommendation_service.dart';

/// Optimizes a video or thumbnail URL for CDN delivery.
String optimizeMediaUrlForCdn(String? rawUrl, {bool isVideo = false}) {
  if (rawUrl == null) return '';
  String clean = rawUrl.trim();
  if (clean.isEmpty) return '';
  if (clean.startsWith('/uploads')) {
    clean = '${ApiConfig.baseUrl.replaceAll('/api', '')}$clean';
  }
  if (clean.startsWith('http://res.cloudinary.com/')) {
    clean = clean.replaceFirst('http://', 'https://');
  }
  if (clean.contains('res.cloudinary.com') &&
      clean.contains('/upload/') &&
      !clean.contains('/upload/q_auto')) {
    clean = clean.replaceFirst(
      '/upload/',
      isVideo ? '/upload/q_auto,vc_auto/' : '/upload/q_auto,f_auto/',
    );
  }
  return clean;
}

/// Ensures iOS AVAudioSession is active in `.playback` + `.mixWithOthers`
/// before playing reels/videos or music (even if the Ring/Silent switch is on
/// or the session was deactivated after switching from another app).
class IosAudioSessionHelper {
  static const MethodChannel _channel = MethodChannel('com.balt.audio_session');
  static int _lastEnsureMs = 0;

  static Future<void> ensurePlayback({bool force = false}) async {
    if (!Platform.isIOS) return;
    final int now = DateTime.now().millisecondsSinceEpoch;
    if (!force && (now - _lastEnsureMs) < 250) return;
    _lastEnsureMs = now;
    try {
      await _channel.invokeMethod('ensurePlayback');
    } catch (_) {}
  }
}

/// Resolves a playable audio source (existing local file or HTTP/HTTPS URL),
/// safely skipping stale private sandbox paths from other apps/devices
/// (e.g. `/var/mobile/Containers/...`) so playback falls back to `audioUrl`.
String? resolvePlayableAudioSource(
  Map<String, dynamic>? data, {
  Map<String, dynamic>? clip,
}) {
  String? pickValid(dynamic candidate) {
    if (candidate == null) return null;
    String raw = candidate.toString().trim();
    if (raw.isEmpty || raw == 'null') return null;
    if (raw.startsWith('file://')) {
      raw = raw.replaceFirst('file://', '');
    }
    if (raw.startsWith('http://') || raw.startsWith('https://')) {
      return raw;
    }
    if (raw.startsWith('/uploads')) {
      return optimizeMediaUrlForCdn(raw, isVideo: false);
    }
    try {
      final f = File(raw);
      if (f.existsSync() && f.lengthSync() > 100) {
        return raw;
      }
    } catch (_) {}
    return null;
  }

  if (clip != null) {
    for (final c in [
      clip['localPath'],
      clip['audioPath'],
      clip['audioUrl'],
      clip['path'],
      clip['url'],
    ]) {
      final valid = pickValid(c);
      if (valid != null) return valid;
    }
  }

  if (data != null) {
    final rawClips = data['audioClips'];
    if (rawClips is List && rawClips.isNotEmpty && rawClips.first is Map) {
      final first = Map<String, dynamic>.from(rawClips.first as Map);
      for (final c in [
        first['localPath'],
        first['audioPath'],
        first['audioUrl'],
        first['path'],
        first['url'],
      ]) {
        final valid = pickValid(c);
        if (valid != null) return valid;
      }
    }
    for (final c in [
      data['audioPath'],
      data['audioUrl'],
      data['soundUrl'],
      data['musicUrl'],
      data['audio'],
    ]) {
      final valid = pickValid(c);
      if (valid != null) return valid;
    }
  }
  return null;
}

class ReelAudioManager {
  static String? _activeReelId;
  static AudioPlayer? _activeBgPlayer;
  static List<AudioPlayer>? _activeMultiAudioPlayers;

  static String? get activeReelId => _activeReelId;

  static void setActiveReel(
    String reelId, {
    AudioPlayer? bgPlayer,
    List<AudioPlayer>? multiPlayers,
  }) {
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

/// Single Source of Truth Video/Audio Manager & Adjacent Controller Pool for Home/Reels Feed.
/// - Keeps one active video controller and a small configurable pool of adjacent prepared controllers.
/// - Preloads the next 1–2 videos according to network conditions, memory limits, and video size.
/// - Reuses prepared controllers on swipe and disposes of distant controllers safely.
/// - Ensures only the active reel plays with audio.
/// - Cancels stale preload/init requests during rapid swipes.
class FeedVideoManager {
  static String? _activeVideoKey;
  static VideoPlayerController? _activeController;
  static AudioPlayer? _activeAudioPlayer;
  static List<AudioPlayer>? _activeMultiAudioPlayers;

  /// Configurable maximum number of adjacent prepared controllers kept in memory.
  static int maxPoolSize = 2;

  /// Configurable maximum number of upcoming videos to preload ahead (1–2).
  static int maxPreloadAhead = 2;

  /// Runtime flags for adaptive preloading under memory or network pressure.
  static bool isLowMemoryMode = false;
  static bool isSlowNetwork = false;

  static int _preloadGenerationToken = 0;
  static int get preloadGenerationToken => _preloadGenerationToken;

  static final Map<String, VideoPlayerController> _pooledControllers =
      <String, VideoPlayerController>{};
  static final Map<String, int> _pooledMeta = <String, int>{};

  static int get pooledControllerCount => _pooledMeta.length;
  static List<String> get pooledUrls => List.unmodifiable(_pooledMeta.keys);
  static String? get activeVideoKey => _activeVideoKey;
  static VideoPlayerController? get activeController => _activeController;

  /// Global mute state for all reels on the Home page (default: true = muted on app launch)
  static final ValueNotifier<bool> isMutedNotifier = ValueNotifier<bool>(true);
  static bool get isMuted => isMutedNotifier.value;

  /// Tracks whether the Home feed is actively scrolling/flinging so video cards
  /// defer heavy native decoder initialization until scrolling settles.
  static final ValueNotifier<bool> isHomeScrollingNotifier = ValueNotifier<bool>(false);
  static Timer? _homeScrollSafetyTimer;
  static bool get isHomeScrolling => isHomeScrollingNotifier.value;

  static void setHomeScrolling(bool scrolling) {
    _homeScrollSafetyTimer?.cancel();
    _homeScrollSafetyTimer = null;
    if (scrolling) {
      // Safety net in case a modal/tab-switch interrupts a fling before ScrollEndNotification
      _homeScrollSafetyTimer = Timer(const Duration(milliseconds: 900), () {
        if (isHomeScrollingNotifier.value) {
          isHomeScrollingNotifier.value = false;
        }
      });
    }
    if (isHomeScrollingNotifier.value != scrolling) {
      isHomeScrollingNotifier.value = scrolling;
    }
  }

  /// Tracks active Home feed video initialization count to avoid exhausting
  /// hardware decoders during fast scrolling on slow networks.
  static int _activeHomeVideoInits = 0;
  static bool tryAcquireHomeVideoInitSlot() {
    if (_activeHomeVideoInits >= 1) return false;
    _activeHomeVideoInits++;
    return true;
  }

  static void releaseHomeVideoInitSlot() {
    if (_activeHomeVideoInits > 0) {
      _activeHomeVideoInits--;
    }
  }

  static void setMuted(bool muted) {
    if (isMutedNotifier.value != muted) {
      isMutedNotifier.value = muted;
    }
  }

  static void toggleMute() {
    isMutedNotifier.value = !isMutedNotifier.value;
  }

  static String normalizePoolUrl(String rawUrl) {
    return optimizeMediaUrlForCdn(rawUrl.trim(), isVideo: true);
  }

  static void _syncTelemetry() {
    final activeCnt = _activeController != null || _activeVideoKey != null ? 1 : 0;
    ReelsRecommendationService.instance.metrics.updateControllerPoolState(
      activeCount: activeCnt,
      pooledCount: _pooledMeta.length,
    );
  }

  /// Computes how many upcoming videos (0, 1, or 2) to preload based on network
  /// latency, buffering ratio, memory limits, and estimated video size.
  static int computeAdaptivePreloadCount({
    int? apiLatencyMs,
    double? bufferingRatio,
    int? estimatedSizeBytes,
  }) {
    if (isLowMemoryMode || maxPoolSize <= 0) return 0;
    final metrics = ReelsRecommendationService.instance.metrics;
    final effectiveLatency = apiLatencyMs ?? metrics.lastApiLatencyMs;
    final effectiveBuffering = bufferingRatio ?? metrics.bufferingRatio;
    if (effectiveBuffering > 0.35) {
      return 1;
    }
    if (isSlowNetwork ||
        effectiveLatency > 1200 ||
        (estimatedSizeBytes != null && estimatedSizeBytes > 20 * 1024 * 1024)) {
      return 1;
    }
    return math.min(maxPreloadAhead, maxPoolSize).clamp(1, 2);
  }

  /// Sets the single active video controller and pauses/mutes any previous active
  /// or pooled controllers so only the active reel plays with audio.
  static void setActive(
    String key,
    VideoPlayerController? controller, {
    AudioPlayer? audioPlayer,
    List<AudioPlayer>? multiAudioPlayers,
  }) {
    if (_activeVideoKey != null && _activeVideoKey != key) {
      try {
        _activeController?.setVolume(0.0);
        _activeController?.pause();
        _activeAudioPlayer?.pause();
        if (_activeMultiAudioPlayers != null) {
          for (final p in _activeMultiAudioPlayers!) {
            try {
              p.pause();
            } catch (_) {}
          }
        }
      } catch (_) {}
    }
    // Ensure all pooled controllers remain strictly muted and paused
    for (final c in _pooledControllers.values) {
      if (!identical(c, controller)) {
        try {
          c.setVolume(0.0);
          if (c.value.isPlaying) c.pause();
        } catch (_) {}
      }
    }
    _activeVideoKey = key;
    _activeController = controller;
    _activeAudioPlayer = audioPlayer;
    _activeMultiAudioPlayers = multiAudioPlayers;
    _syncTelemetry();
  }

  /// Reuses a prepared controller from the adjacent pool on swipe if available.
  static VideoPlayerController? takePreparedController(String rawUrl) {
    final key = normalizePoolUrl(rawUrl);
    if (key.isEmpty) return null;
    _pooledMeta.remove(key);
    final controller = _pooledControllers.remove(key);
    _syncTelemetry();
    return controller;
  }

  /// Checks whether a URL is currently prepared in the adjacent pool.
  static bool isUrlPrepared(String rawUrl) {
    final key = normalizePoolUrl(rawUrl);
    return key.isNotEmpty && _pooledMeta.containsKey(key);
  }

  /// Parks an initialized controller in the adjacent pool (muted & paused),
  /// evicting the oldest entry if the pool exceeds [maxPoolSize].
  static void parkPreparedController(
    String rawUrl,
    VideoPlayerController controller, {
    int? reelIndex,
  }) {
    final key = normalizePoolUrl(rawUrl);
    if (key.isEmpty || maxPoolSize <= 0) {
      try {
        controller.dispose();
      } catch (_) {}
      return;
    }
    try {
      controller.setVolume(0.0);
      controller.pause();
    } catch (_) {}

    if (_pooledControllers.containsKey(key)) {
      final prev = _pooledControllers.remove(key);
      if (prev != null && !identical(prev, controller)) {
        try {
          prev.dispose();
        } catch (_) {}
      }
    }
    while (_pooledMeta.length >= maxPoolSize && _pooledMeta.isNotEmpty) {
      final oldestKey = _pooledMeta.keys.first;
      _pooledMeta.remove(oldestKey);
      final evicted = _pooledControllers.remove(oldestKey);
      try {
        evicted?.dispose();
      } catch (_) {}
    }
    _pooledControllers[key] = controller;
    _pooledMeta[key] = reelIndex ?? 0;
    _syncTelemetry();
  }

  /// Registers a prepared video URL in the pool metadata (applying [maxPoolSize]
  /// eviction). Useful both for tracking preloaded streams and deterministic testing.
  static void registerPreparedUrl(String rawUrl, {int? reelIndex}) {
    final key = normalizePoolUrl(rawUrl);
    if (key.isEmpty || maxPoolSize <= 0) return;
    if (_pooledMeta.containsKey(key)) {
      _pooledMeta[key] = reelIndex ?? _pooledMeta[key] ?? 0;
      return;
    }
    while (_pooledMeta.length >= maxPoolSize && _pooledMeta.isNotEmpty) {
      final oldestKey = _pooledMeta.keys.first;
      _pooledMeta.remove(oldestKey);
      final evicted = _pooledControllers.remove(oldestKey);
      try {
        evicted?.dispose();
      } catch (_) {}
    }
    _pooledMeta[key] = reelIndex ?? 0;
    _syncTelemetry();
  }

  /// Safely disposes of controllers in the pool that are distant from [activeIndex].
  static void disposeDistantControllers(
    int activeIndex, {
    int keepBehind = 1,
    int? keepAhead,
  }) {
    final maxAhead = keepAhead ?? math.max(maxPreloadAhead, maxPoolSize);
    final keysToRemove = <String>[];
    _pooledMeta.forEach((key, idx) {
      if (idx < activeIndex - keepBehind || idx > activeIndex + maxAhead) {
        keysToRemove.add(key);
      }
    });
    for (final key in keysToRemove) {
      _pooledMeta.remove(key);
      final ctrl = _pooledControllers.remove(key);
      try {
        ctrl?.pause();
        ctrl?.dispose();
      } catch (_) {}
    }
    _syncTelemetry();
  }

  /// Cancels any in-flight preload operations during rapid swipes.
  static int cancelInFlightPreloads() {
    return ++_preloadGenerationToken;
  }

  /// Preloads the next 1–2 video reels adjacent to [activeIndex] according to
  /// network conditions, memory limits, and video size, while disposing distant controllers.
  static Future<void> preloadAdjacentReels(
    List<Map<String, dynamic>> reels,
    int activeIndex, {
    int? maxPreload,
    bool metadataOnly = false,
  }) async {
    final int token = ++_preloadGenerationToken;
    disposeDistantControllers(activeIndex);
    if (reels.isEmpty || activeIndex < 0 || activeIndex >= reels.length) return;

    final int count = maxPreload ?? computeAdaptivePreloadCount();
    if (count <= 0) return;

    for (int offset = 1; offset <= count; offset++) {
      if (token != _preloadGenerationToken) return; // Cancelled by newer swipe
      final targetIdx = activeIndex + offset;
      if (targetIdx >= reels.length) break;

      final item = reels[targetIdx];
      if (checkIsImageMedia(item)) continue;

      final rawVideo = resolveSourceVideo(item);
      final normalizedUrl = normalizePoolUrl(rawVideo);
      if (normalizedUrl.isEmpty) continue;

      // Skip if video size metadata exceeds 35MB on slow network
      final fileSize = item['videoSizeBytes'] ?? item['fileSize'];
      if (fileSize is num && fileSize > 35 * 1024 * 1024 && isSlowNetwork) {
        continue;
      }

      if (_pooledMeta.containsKey(normalizedUrl)) {
        _pooledMeta[normalizedUrl] = targetIdx;
        continue;
      }

      if (metadataOnly) {
        registerPreparedUrl(normalizedUrl, reelIndex: targetIdx);
        continue;
      }

      try {
        final localVid = (item['localVideoPath'] ?? '').toString().trim();
        final cleanLocal = localVid.startsWith('file://')
            ? localVid.replaceFirst('file://', '')
            : localVid;
        if (cleanLocal.isNotEmpty &&
            !cleanLocal.startsWith('http') &&
            File(cleanLocal).existsSync() &&
            File(cleanLocal).lengthSync() >=
                ReelsRecommendationService.instance.minValidVideoFileBytes) {
          final ctrl = VideoPlayerController.file(
            File(cleanLocal),
            videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
          );
          try {
            await ctrl.initialize().timeout(const Duration(seconds: 4));
          } catch (_) {
            unawaited(ctrl.dispose().catchError((_) {}));
            rethrow;
          }
          if (token != _preloadGenerationToken) {
            await ctrl.dispose();
            return;
          }
          await ctrl.setLooping(true);
          await ctrl.setVolume(0.0);
          parkPreparedController(normalizedUrl, ctrl, reelIndex: targetIdx);
        } else if (normalizedUrl.startsWith('http')) {
          if (isSlowNetwork) {
            // Avoid saturating slow connections with speculative full-MP4 preloads
            continue;
          }
          // Warm file cache in background and prepare controller
          unawaited(
            ReelsCacheManager.downloadAndVerifyReel(item)
                .then((_) {})
                .catchError((_) {}),
          );
          final ctrl = VideoPlayerController.networkUrl(
            Uri.parse(normalizedUrl),
            videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
          );
          try {
            await ctrl.initialize().timeout(const Duration(seconds: 6));
          } catch (_) {
            unawaited(ctrl.dispose().catchError((_) {}));
            rethrow;
          }
          if (token != _preloadGenerationToken) {
            await ctrl.dispose();
            return;
          }
          await ctrl.setLooping(true);
          await ctrl.setVolume(0.0);
          parkPreparedController(normalizedUrl, ctrl, reelIndex: targetIdx);
        } else if (File(normalizedUrl).existsSync()) {
          final ctrl = VideoPlayerController.file(
            File(normalizedUrl),
            videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
          );
          try {
            await ctrl.initialize().timeout(const Duration(seconds: 4));
          } catch (_) {
            unawaited(ctrl.dispose().catchError((_) {}));
            rethrow;
          }
          if (token != _preloadGenerationToken) {
            await ctrl.dispose();
            return;
          }
          await ctrl.setLooping(true);
          await ctrl.setVolume(0.0);
          parkPreparedController(normalizedUrl, ctrl, reelIndex: targetIdx);
        }
      } catch (_) {
        // In unit test environments or when native video decoding is unavailable,
        // still record the prepared slot if within pool bounds.
        if (token == _preloadGenerationToken) {
          registerPreparedUrl(normalizedUrl, reelIndex: targetIdx);
        }
      }
    }
  }

  static void stopAll() {
    try {
      _activeController?.pause();
      _activeAudioPlayer?.pause();
      if (_activeMultiAudioPlayers != null) {
        for (final p in _activeMultiAudioPlayers!) {
          try {
            p.pause();
          } catch (_) {}
        }
      }
    } catch (_) {}
    _activeVideoKey = null;
    _activeController = null;
    _activeAudioPlayer = null;
    _activeMultiAudioPlayers = null;
    _syncTelemetry();
  }

  /// Disposes all pooled controllers and stops active playback (used on logout,
  /// account switch, or dispose).
  static void disposeAllPooledControllers() {
    _preloadGenerationToken++;
    for (final ctrl in _pooledControllers.values) {
      try {
        ctrl.pause();
        ctrl.dispose();
      } catch (_) {}
    }
    _pooledControllers.clear();
    _pooledMeta.clear();
    stopAll();
    ReelAudioManager.stopAll();
  }

  static bool isActive(String key) {
    return _activeVideoKey != null && _activeVideoKey == key;
  }
}
class ReelsCacheManager {
  static const key = 'reelsCacheKey';
  static final CacheManager instance = CacheManager(
    Config(
      key,
      stalePeriod: const Duration(days: 3),
      maxNrOfCacheObjects: 50,
    ),
  );

  /// Verifies that [file] exists on disk, meets [minBytes], and has a valid
  /// binary header (not an HTML/JSON error response).
  static Future<bool> verifyLocalVideoFile(
    File? file, {
    int? minBytes,
  }) async {
    if (file == null) return false;
    try {
      if (!file.existsSync()) return false;
      final int length = file.lengthSync();
      final int requiredBytes =
          minBytes ?? ReelsRecommendationService.instance.minValidVideoFileBytes;
      if (length < requiredBytes) return false;
      final List<int> header = await file.openRead(0, 64).fold<List<int>>(
        <int>[],
        (prev, element) => prev..addAll(element),
      );
      if (ReelsRecommendationService.isLikelyCorruptHeader(header)) {
        return false;
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Checks whether [reel] already has a verified local video file on disk or
  /// in [ReelsCacheManager], and if so marks it ready in [ReelsRecommendationService].
  static Future<bool> checkCachedReelReady(
    Map<String, dynamic> reel, {
    Set<String> protectedReelIds = const <String>{},
  }) async {
    final service = ReelsRecommendationService.instance;
    if (checkIsImageMedia(reel)) {
      reel['isVideoReady'] = true;
      return true;
    }
    if (service.isReelReadyToPlay(reel)) {
      final existingLocal = (reel['localVideoPath'] ?? '').toString().trim();
      if (existingLocal.isNotEmpty && !existingLocal.startsWith('http')) {
        final f = File(
          existingLocal.startsWith('file://')
              ? existingLocal.replaceFirst('file://', '')
              : existingLocal,
        );
        if (await verifyLocalVideoFile(f)) {
          return true;
        }
      }
    }

    // 1. Check explicit localVideoPath on the reel map
    final rawLocal = (reel['localVideoPath'] ?? '').toString().trim();
    final cleanLocal = rawLocal.startsWith('file://')
        ? rawLocal.replaceFirst('file://', '')
        : rawLocal;
    if (cleanLocal.isNotEmpty && !cleanLocal.startsWith('http')) {
      final localFile = File(cleanLocal);
      if (await verifyLocalVideoFile(localFile)) {
        return service.verifyAndMarkReelReady(
          reel,
          localFilePath: localFile.path,
          fileSizeBytes: localFile.lengthSync(),
          protectedReelIds: protectedReelIds,
        );
      }
    }

    // 2. Check flutter_cache_manager disk cache for the video URL
    final rawVideo = resolveSourceVideo(reel);
    final videoUrl = optimizeMediaUrlForCdn(rawVideo, isVideo: true);
    if (videoUrl.isNotEmpty && videoUrl.startsWith('http')) {
      try {
        final cachedInfo = await instance.getFileFromCache(videoUrl);
        if (cachedInfo != null && await verifyLocalVideoFile(cachedInfo.file)) {
          return service.verifyAndMarkReelReady(
            reel,
            localFilePath: cachedInfo.file.path,
            fileSizeBytes: cachedInfo.file.lengthSync(),
            protectedReelIds: protectedReelIds,
          );
        }
      } catch (_) {}
    }

    return false;
  }

  /// Downloads and caches [reel]'s thumbnail and video locally with retry
  /// handling, verifies local video playability, and marks the reel as ready
  /// in [ReelsRecommendationService] only when verification succeeds.
  static Future<bool> downloadAndVerifyReel(
    Map<String, dynamic> reel, {
    int? maxRetries,
    Future<File?> Function(String url)? customDownloader,
    Set<String> protectedReelIds = const <String>{},
  }) async {
    final service = ReelsRecommendationService.instance;
    if (await checkCachedReelReady(reel, protectedReelIds: protectedReelIds)) {
      return true;
    }

    final reelId = (reel['id'] ?? reel['serverId'] ?? '').toString().trim();
    if (reelId.isEmpty) return false;

    // Cache thumbnail in the background if available
    final thumbUrl = optimizeMediaUrlForCdn(
      (reel['thumbnailUrl'] ?? reel['imageUrl'] ?? '').toString(),
      isVideo: false,
    );
    String? cachedThumbPath;
    if (thumbUrl.isNotEmpty && thumbUrl.startsWith('http') && customDownloader == null) {
      try {
        final thumbFile = await instance
            .getSingleFile(thumbUrl)
            .timeout(const Duration(seconds: 4));
        if (thumbFile.existsSync() && thumbFile.lengthSync() > 0) {
          cachedThumbPath = thumbFile.path;
          reel['localThumbnailPath'] = cachedThumbPath;
        }
      } catch (_) {}
    }

    final rawVideo = resolveSourceVideo(reel);
    final videoUrl = optimizeMediaUrlForCdn(rawVideo, isVideo: true);
    if (videoUrl.isEmpty || !videoUrl.startsWith('http')) {
      return false;
    }

    final int allowedRetries = maxRetries ?? service.maxDownloadRetries;
    while (service.getDownloadRetryCount(reelId) < allowedRetries) {
      try {
        final File? downloadedFile = customDownloader != null
            ? await customDownloader(videoUrl)
            : await instance
                .getSingleFile(videoUrl)
                .timeout(const Duration(seconds: 15));

        if (downloadedFile != null &&
            await verifyLocalVideoFile(downloadedFile)) {
          final List<int> header = await downloadedFile
              .openRead(0, 64)
              .fold<List<int>>(<int>[], (p, e) => p..addAll(e));
          final marked = service.verifyAndMarkReelReady(
            reel,
            localFilePath: downloadedFile.path,
            fileSizeBytes: downloadedFile.lengthSync(),
            headerBytes: header,
            localThumbnailPath: cachedThumbPath,
            protectedReelIds: protectedReelIds,
          );
          if (marked) {
            return true;
          }
        }
        if (customDownloader == null) {
          await instance.removeFile(videoUrl).catchError((_) {});
        }
      } catch (_) {
        if (customDownloader == null) {
          await instance.removeFile(videoUrl).catchError((_) {});
        }
      }

      final attempt = service.recordDownloadFailure(reelId, reel: reel);
      if (attempt >= allowedRetries) break;
      if (customDownloader == null) {
        await Future.delayed(Duration(milliseconds: 250 * attempt));
      }
    }

    return false;
  }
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
    final bool anyVideo = clips.any((c) => c is Map && c['isVideo'] == true);
    if (anyVideo) return false;
    if (clips.first is Map && clips.first['isVideo'] == false) return true;
  }

  if (data['type'] == 'POST' || data['type'] == 'PHOTO' || data['type'] == 'IMAGE') return true;
  if (data['imageUrls'] is List && (data['imageUrls'] as List).isNotEmpty) return true;
  if (data['images'] is List && (data['images'] as List).isNotEmpty) return true;

  final embedded = extractDealDataFromCaption(
    data['caption']?.toString() ?? data['description']?.toString(),
  );
  if (embedded['isPost'] == true ||
      (embedded['imageUrls'] is List && (embedded['imageUrls'] as List).isNotEmpty)) {
    return true;
  }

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

List<String> resolvePostImageUrls(Map<String, dynamic>? data) {
  if (data == null) return <String>[];

  bool isValidImageCandidate(String raw) {
    final str = raw.trim();
    if (str.isEmpty) return false;
    final clean = str.startsWith('file://') ? str.replaceFirst('file://', '') : str;
    final lower = clean.toLowerCase().split('?').first;
    if (lower.endsWith('.mp4') ||
        lower.endsWith('.mov') ||
        lower.endsWith('.mkv') ||
        lower.endsWith('.webm') ||
        lower.endsWith('.avi')) {
      return false;
    }
    if (clean.startsWith('http') || clean.startsWith('https')) return true;
    try {
      return File(clean).existsSync();
    } catch (_) {
      return false;
    }
  }

  String normalizePath(String raw) {
    final str = raw.trim();
    return str.startsWith('file://') ? str.replaceFirst('file://', '') : str;
  }

  final List<String> results = <String>[];
  void addFromList(dynamic listCandidate) {
    if (listCandidate is! List) return;
    for (final item in listCandidate) {
      if (item == null) continue;
      final s = normalizePath(item.toString());
      if (isValidImageCandidate(s) && !results.contains(s)) {
        results.add(s);
      }
    }
  }

  addFromList(data['localImagePaths']);
  if (results.isEmpty) {
    addFromList(data['imageUrls']);
  }
  if (results.isEmpty) {
    addFromList(data['images']);
  }
  if (results.isEmpty) {
    final embedded = extractDealDataFromCaption(
      data['caption']?.toString() ?? data['description']?.toString(),
    );
    addFromList(embedded['imageUrls']);
    if (results.isEmpty) {
      addFromList(embedded['images']);
    }
  }
  if (results.isEmpty && data['videoClips'] is List) {
    for (final clip in (data['videoClips'] as List)) {
      if (clip is Map && clip['isVideo'] != true) {
        final p = normalizePath(
          (clip['mediaPath'] ?? clip['imageUrl'] ?? clip['localImagePath'] ?? clip['path'] ?? '').toString(),
        );
        if (isValidImageCandidate(p) && !results.contains(p)) {
          results.add(p);
        }
      }
    }
  }
  if (results.isEmpty) {
    final single = resolveImagePath(data);
    if (single.isNotEmpty) {
      results.add(normalizePath(single));
    }
  }
  return results;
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

/// Parses a deal expiry value (ISO-8601 DateTime string, YYYY-MM-DD HH:mm, or YYYY-MM-DD).
/// If only a date is provided (no time component), it expires at 23:59:59 of that date.
DateTime? parseDealExpiryDateTime(dynamic rawExpiry) {
  if (rawExpiry == null) return null;
  final str = rawExpiry.toString().trim();
  if (str.isEmpty || str.toLowerCase() == 'null') return null;

  final parsed = DateTime.tryParse(str);
  if (parsed != null) {
    final localDt = parsed.isUtc ? parsed.toLocal() : parsed;
    // If string had no time part (e.g. "2026-10-20"), treat as end of that day 23:59:59
    if (!str.contains(':') && !str.contains('T')) {
      return DateTime(localDt.year, localDt.month, localDt.day, 23, 59, 59);
    }
    return localDt;
  }

  // Try DD/MM/YYYY or DD/MM/YYYY HH:mm format
  final slashMatch = RegExp(r'^(\d{1,2})/(\d{1,2})/(\d{4})(?:\s+(\d{1,2}):(\d{2}))?').firstMatch(str);
  if (slashMatch != null) {
    final day = int.tryParse(slashMatch.group(1)!) ?? 1;
    final month = int.tryParse(slashMatch.group(2)!) ?? 1;
    final year = int.tryParse(slashMatch.group(3)!) ?? 2026;
    final hour = slashMatch.group(4) != null ? (int.tryParse(slashMatch.group(4)!) ?? 23) : 23;
    final minute = slashMatch.group(5) != null ? (int.tryParse(slashMatch.group(5)!) ?? 59) : 59;
    return DateTime(year, month, day, hour, minute, slashMatch.group(4) != null ? 0 : 59);
  }

  return null;
}

/// Formats deal expiry into a clean human-readable date & time string.
String formatDealExpiryDisplay(dynamic rawExpiry) {
  final dt = parseDealExpiryDateTime(rawExpiry);
  if (dt == null) return rawExpiry?.toString() ?? '';
  final day = dt.day.toString().padLeft(2, '0');
  final month = dt.month.toString().padLeft(2, '0');
  final year = dt.year.toString();
  final rawStr = rawExpiry.toString().trim();
  if (!rawStr.contains(':') && !rawStr.contains('T')) {
    return '$day/$month/$year';
  }
  final hour12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
  final minute = dt.minute.toString().padLeft(2, '0');
  final amPm = dt.hour >= 12 ? 'PM' : 'AM';
  return '$day/$month/$year • ${hour12.toString().padLeft(2, '0')}:$minute $amPm';
}

/// Extracts embedded ||DEAL_DATA:{...}|| JSON map from caption/description if present.
Map<String, dynamic> extractDealDataFromCaption(String? rawCaption) {
  if (rawCaption == null || !rawCaption.contains('DEAL_DATA:')) return <String, dynamic>{};
  try {
    final bool hasPipeSpace = rawCaption.contains('|| DEAL_DATA:');
    final String delimiter = hasPipeSpace ? '|| DEAL_DATA:' : '||DEAL_DATA:';
    final parts = rawCaption.split(delimiter);
    if (parts.length > 1) {
      String dealStr = parts[1].trim();
      if (dealStr.endsWith('||')) {
        dealStr = dealStr.substring(0, dealStr.length - 2).trim();
      }
      final decoded = jsonDecode(dealStr);
      if (decoded is Map) {
        return Map<String, dynamic>.from(decoded);
      }
    }
  } catch (_) {}
  return <String, dynamic>{};
}

/// Strips ||DEAL_DATA:...|| metadata from caption while keeping the user's original caption intact.
String cleanCaptionWithoutDealData(String? rawCaption) {
  if (rawCaption == null || rawCaption.isEmpty) return '';
  if (!rawCaption.contains('DEAL_DATA:')) return rawCaption;
  final idx1 = rawCaption.indexOf('||DEAL_DATA:');
  if (idx1 >= 0) {
    return rawCaption.substring(0, idx1).trim();
  }
  final idx2 = rawCaption.indexOf('|| DEAL_DATA:');
  if (idx2 >= 0) {
    return rawCaption.substring(0, idx2).trim();
  }
  return rawCaption;
}

/// Returns true if the deal attached to [item] has an expiry date/time and current time is past it.
bool isDealExpiredNow(Map<String, dynamic>? item) {
  if (item == null || item.isEmpty) return false;
  dynamic rawExp = item['dealExpiryDateTime'] ??
      item['dealExpiry'] ??
      item['expiryDate'] ??
      item['expiry'];

  if (rawExp == null || rawExp.toString().trim().isEmpty) {
    final embedded = extractDealDataFromCaption(
      item['caption']?.toString() ?? item['description']?.toString(),
    );
    if (embedded.isNotEmpty) {
      rawExp = embedded['dealExpiryDateTime'] ??
          embedded['dealExpiry'] ??
          embedded['expiryDate'] ??
          embedded['expiry'];
    }
  }

  final expiryDt = parseDealExpiryDateTime(rawExp);
  if (expiryDt == null) return false;
  return DateTime.now().isAfter(expiryDt);
}

/// Automatically strips ONLY deal details, discount, and offer price when a deal expires,
/// while keeping the reel/post published and preserving original content, caption, likes,
/// comments, shares, and views completely unchanged.
/// If the deal is still active, ensures embedded deal fields (including discount & offerPrice)
/// are unpacked onto the item map for consistent display.
Map<String, dynamic> stripExpiredDealFields(Map<String, dynamic> item) {
  // First unpack embedded deal data if present in caption
  final rawCaption = item['caption']?.toString() ?? '';
  final embedded = extractDealDataFromCaption(rawCaption);
  if (embedded.isNotEmpty) {
    if (embedded['isPost'] == true) {
      item['type'] = 'POST';
    }
    if (embedded['imageUrls'] is List && (embedded['imageUrls'] as List).isNotEmpty) {
      final List<String> embeddedImgs = (embedded['imageUrls'] as List)
          .map((e) => e.toString().trim())
          .where((s) => s.isNotEmpty)
          .toList();
      if (embeddedImgs.isNotEmpty) {
        item['imageUrls'] ??= embeddedImgs;
        item['images'] ??= embeddedImgs;
      }
    }
    if (embedded['hasDeal'] != false) {
      item['dealTitle'] ??= embedded['title'] ?? embedded['dealTitle'];
      item['dealDescription'] ??= embedded['description'] ?? embedded['dealDescription'] ?? embedded['offerType'];
      item['dealPrice'] ??= embedded['offerPrice'] ?? embedded['price'] ?? embedded['dealPrice'];
      item['offerPrice'] ??= embedded['offerPrice'] ?? embedded['price'] ?? embedded['dealPrice'];
      item['originalPrice'] ??= embedded['originalPrice'] ?? embedded['price'];
      item['discount'] ??= embedded['discount'] ?? embedded['dealDiscount'];
      item['dealDiscount'] ??= embedded['discount'] ?? embedded['dealDiscount'];
      item['buyProduct'] ??= embedded['buyProduct'];
      item['getProduct'] ??= embedded['getProduct'];
      item['dealChannel'] ??= embedded['availableThrough'] ?? embedded['dealChannel'];
      item['dealExpiry'] ??= embedded['dealExpiry'] ?? embedded['dealExpiryDateTime'];
      item['dealExpiryDateTime'] ??= embedded['dealExpiryDateTime'] ?? embedded['dealExpiry'];
      item['dealSwipeLimit'] ??= embedded['dealSwipeLimit'] ?? embedded['maxSwipes'];
      item['maxSwipes'] ??= embedded['maxSwipes'] ?? embedded['dealSwipeLimit'];
    } else {
      item['isDealEnabled'] = false;
      item['hasDeal'] = false;
    }
  }

  if (isDealExpiredNow(item)) {
    // Strip ONLY deal details, discount, and offer price — NEVER delete or unpublish the reel/post!
    item['dealTitle'] = null;
    item['dealDescription'] = null;
    item['dealPrice'] = null;
    item['offerPrice'] = null;
    item['originalPrice'] = null;
    item['discount'] = null;
    item['dealDiscount'] = null;
    item['buyProduct'] = null;
    item['getProduct'] = null;
    item['dealCategory'] = null;
    item['dealChannel'] = null;
    item['dealExpiry'] = null;
    item['dealExpiryDateTime'] = null;
    item['dealSwipeLimit'] = null;
    item['maxSwipes'] = null;
    item['dealData'] = null;
    item['selectedDeal'] = null;
    item['isDealEnabled'] = false;
    item['hasDeal'] = false;
    item['dealExpiredRemoved'] = true;

    if (rawCaption.contains('DEAL_DATA:')) {
      item['caption'] = cleanCaptionWithoutDealData(rawCaption);
    }
    final rawDesc = item['description']?.toString() ?? '';
    if (rawDesc.contains('DEAL_DATA:')) {
      item['description'] = cleanCaptionWithoutDealData(rawDesc);
    }
  }
  return item;
}

/// Service that tracks completed user swipes through Reels and Posts separately,
/// counting each completed swipe once and syncing with local storage & backend.
class SwipeTrackerService {
  static bool isShopAdminApp = false;
  static final ValueNotifier<int> swipeUpdateNotifier = ValueNotifier<int>(0);
  static final Map<String, int> _lastSwipeTimeByItem = <String, int>{};
  static final Map<String, int> _itemSwipesCache = <String, int>{};
  static final Map<String, List<Map<String, dynamic>>> _itemSwipedUsersCache =
      <String, List<Map<String, dynamic>>>{};
  static final Map<String, int> _itemSwipesLastFetchedMs = <String, int>{};
  static final Set<String> _inFlightSwipeLoads = <String>{};

  static bool isPostItem(Map<String, dynamic> item) {
    final t = (item['type'] ?? '').toString().toUpperCase().trim();
    if (t == 'POST' || t == 'PHOTO' || t == 'IMAGE') return true;
    if (t == 'REEL') return false;
    return checkIsImageMedia(item);
  }

  static String resolveItemId(Map<String, dynamic> item) {
    final id = (item['serverId'] ?? item['id'] ?? item['feedItemId'] ?? '').toString().trim();
    if (id.isNotEmpty && id != 'null') return id;
    final media = (item['videoUrl'] ?? item['imageUrl'] ?? item['localVideoPath'] ?? item['localImagePath'] ?? '').toString().trim();
    if (media.isNotEmpty) return media.hashCode.abs().toString();
    return '';
  }

  static String resolveShopKey(Map<String, dynamic> item) {
    final raw = (item['username'] ??
            item['brandName'] ??
            item['userName'] ??
            item['productAgentName'] ??
            '')
        .toString()
        .trim()
        .replaceAll('@', '')
        .toLowerCase();
    return raw;
  }

  static List<Map<String, dynamic>> _parseSwipedUsersList(dynamic rawList) {
    if (rawList is! List) return <Map<String, dynamic>>[];
    final result = <Map<String, dynamic>>[];
    for (final entry in rawList) {
      if (entry is Map) {
        final map = Map<String, dynamic>.from(entry);
        final uname = (map['username'] ?? map['userKey'] ?? 'User').toString().trim();
        final sc = int.tryParse((map['swipeCount'] ?? map['swipes'] ?? '1').toString()) ?? 1;
        final dsc = int.tryParse((map['dealSwipeCount'] ?? '0').toString()) ?? 0;
        result.add({
          'username': uname.isNotEmpty ? uname : 'User',
          'userPhoto': (map['userPhoto'] ?? map['user_photo'] ?? '').toString().trim(),
          'swipeCount': sc > 0 ? sc : 1,
          'dealSwipeCount': dsc >= 0 ? dsc : 0,
          'updatedAt': (map['updatedAt'] ?? map['updated_at'] ?? '').toString(),
        });
      }
    }
    return result;
  }

  /// Synchronously returns the list of users who swiped [item] and how many times each swiped.
  static List<Map<String, dynamic>> getItemSwipedUsersSync(Map<String, dynamic> item) {
    final itemId = resolveItemId(item);
    if (itemId.isNotEmpty && _itemSwipedUsersCache.containsKey(itemId)) {
      return _itemSwipedUsersCache[itemId]!;
    }
    final fromItem = _parseSwipedUsersList(item['swipedUsers']);
    if (itemId.isNotEmpty && fromItem.isNotEmpty) {
      _itemSwipedUsersCache[itemId] = fromItem;
    }
    return fromItem;
  }

  /// Syncs the authoritative swipe count returned from the server for [item].
  static void syncServerItemSwipe(Map<String, dynamic> item) {
    final itemId = resolveItemId(item);
    final serverSwipes = int.tryParse(
          (item['swipesCount'] ?? item['swipes_count'] ?? item['swipes'] ?? item['swipeCount'] ?? '0').toString(),
        ) ??
        0;
    item['swipes'] = serverSwipes.toString();
    item['swipeCount'] = serverSwipes;
    final parsedUsers = _parseSwipedUsersList(item['swipedUsers']);
    if (itemId.isNotEmpty) {
      final prev = _itemSwipesCache[itemId];
      _itemSwipesCache[itemId] = serverSwipes;
      if (parsedUsers.isNotEmpty) {
        _itemSwipedUsersCache[itemId] = parsedUsers;
      }
      SharedPreferences.getInstance().then((prefs) {
        prefs.setInt('item_swipes_$itemId', serverSwipes);
      }).catchError((_) {});
      if (prev != serverSwipes || parsedUsers.isNotEmpty) {
        swipeUpdateNotifier.value++;
      }
    }
  }

  /// Synchronously returns the authoritative user swipe count for [item].
  static int getItemSwipeCountSync(Map<String, dynamic> item) {
    final itemId = resolveItemId(item);
    final fromMap = int.tryParse(
          (item['swipes'] ?? item['swipesCount'] ?? item['swipeCount'] ?? '0').toString(),
        ) ??
        0;
    if (itemId.isEmpty) return fromMap;
    if (_itemSwipesCache.containsKey(itemId)) {
      return _itemSwipesCache[itemId]!;
    }
    _itemSwipesCache[itemId] = fromMap;
    return fromMap;
  }

  /// Loads the latest per-item swipe count and user swipe breakdown from the backend.
  static Future<int> loadItemSwipeCount(
    Map<String, dynamic> item, {
    bool force = false,
  }) async {
    try {
      final itemId = resolveItemId(item);
      final fromMap = int.tryParse(
            (item['swipes'] ?? item['swipesCount'] ?? item['swipeCount'] ?? '0').toString(),
          ) ??
          0;
      if (itemId.isEmpty) return fromMap;

      int current = _itemSwipesCache[itemId] ?? fromMap;
      _itemSwipesCache[itemId] = current;
      item['swipes'] = current.toString();
      item['swipeCount'] = current;

      final existingUsers = _parseSwipedUsersList(item['swipedUsers']);
      if (existingUsers.isNotEmpty && !_itemSwipedUsersCache.containsKey(itemId)) {
        _itemSwipedUsersCache[itemId] = existingUsers;
      }

      if (!force && FeedVideoManager.isHomeScrolling) {
        return current;
      }

      final numericId = int.tryParse(item['serverId']?.toString() ?? item['id']?.toString() ?? '');
      if (numericId != null && numericId < 100000000000) {
        final nowMs = DateTime.now().millisecondsSinceEpoch;
        final lastFetched = _itemSwipesLastFetchedMs[itemId] ?? 0;
        if (_inFlightSwipeLoads.contains(itemId) || (!force && (nowMs - lastFetched) < 15000)) {
          return current;
        }
        _inFlightSwipeLoads.add(itemId);
        try {
          final res = await http
              .get(Uri.parse('${ApiConfig.baseUrl}/user/reels/$numericId/swipe'))
              .timeout(const Duration(seconds: 4));
          _itemSwipesLastFetchedMs[itemId] = DateTime.now().millisecondsSinceEpoch;
          if (res.statusCode == 200) {
            final decoded = jsonDecode(res.body);
            final serverSwipes = int.tryParse(
                  (decoded['swipesCount'] ?? decoded['swipes'] ?? '0').toString(),
                ) ??
                0;
            final serverUsers = _parseSwipedUsersList(decoded['swipedUsers']);
            final prev = _itemSwipesCache[itemId];
            final prevUsersLen = _itemSwipedUsersCache[itemId]?.length ?? -1;
            _itemSwipesCache[itemId] = serverSwipes;
            _itemSwipedUsersCache[itemId] = serverUsers;
            item['swipedUsers'] = serverUsers;
            final prefs = await SharedPreferences.getInstance();
            await prefs.setInt('item_swipes_$itemId', serverSwipes);
            item['swipes'] = serverSwipes.toString();
            item['swipeCount'] = serverSwipes;
            if (prev != serverSwipes || prevUsersLen != serverUsers.length) {
              swipeUpdateNotifier.value++;
            }
            return serverSwipes;
          }
        } finally {
          _inFlightSwipeLoads.remove(itemId);
        }
      }
      return current;
    } catch (_) {
      return getItemSwipeCountSync(item);
    }
  }

  /// Records a completed user swipe for a Reel or Post and syncs with the backend.
  static Future<bool> recordCompletedSwipe(
    Map<String, dynamic> item, {
    String? forceType,
    bool isDealClaimSwipe = false,
    Map<String, dynamic>? sourceItem,
  }) async {
    try {
      // Shop Admin App NEVER increments swipe counts or records self-swipes (neither views nor own deal swipes)
      if (isShopAdminApp) {
        return false;
      }

      final itemId = resolveItemId(item);
      if (itemId.isEmpty) return false;

      final prefs = await SharedPreferences.getInstance();
      final userRole = (prefs.getString('userRole') ?? 'user').trim().toLowerCase();
      if (userRole == 'shopowner' || userRole == 'shop' || userRole == 'admin') {
        return false;
      }

      // Also block self-swipe if logged-in username matches the reel/post owner
      final loggedInName = (prefs.getString('userName') ?? prefs.getString('username') ?? '').trim().toLowerCase();
      final ownerName = (item['username'] ?? item['brandName'] ?? item['shopName'] ?? sourceItem?['username'] ?? '').toString().trim().toLowerCase();
      if (loggedInName.isNotEmpty && ownerName.isNotEmpty && loggedInName == ownerName) {
        return false;
      }

      final now = DateTime.now().millisecondsSinceEpoch;
      if (!isDealClaimSwipe) {
        final lastTime = _lastSwipeTimeByItem[itemId] ?? 0;
        if ((now - lastTime) < 1000) {
          return false;
        }
        _lastSwipeTimeByItem[itemId] = now;
      }

      final bool isPost = forceType != null
          ? forceType.toUpperCase() == 'POST'
          : isPostItem(item);
      final String contentType = isPost ? 'POST' : 'REEL';
      final displayUser = (prefs.getString('userName') ?? prefs.getString('username') ?? prefs.getString('userEmail') ?? 'guest').trim();
      final currentUser = displayUser.toLowerCase();
      final currentUserPhoto = (prefs.getString('userPhoto') ?? prefs.getString('profilePhoto') ?? '').trim();

      // 1. Optimistically increment per-item swipe count and user breakdown
      final itemKey = 'item_swipes_$itemId';
      final baseSwipes = getItemSwipeCountSync(item);
      final currentItemSwipes = baseSwipes + 1;
      _itemSwipesCache[itemId] = currentItemSwipes;
      await prefs.setInt(itemKey, currentItemSwipes);
      item['swipes'] = currentItemSwipes.toString();
      item['swipeCount'] = currentItemSwipes;
      if (sourceItem != null) {
        sourceItem['swipes'] = currentItemSwipes.toString();
        sourceItem['swipeCount'] = currentItemSwipes;
      }

      final currentUsers = List<Map<String, dynamic>>.from(getItemSwipedUsersSync(item));
      final existingIdx = currentUsers.indexWhere(
        (u) => (u['username'] ?? '').toString().trim().toLowerCase() == currentUser,
      );
      if (existingIdx >= 0) {
        final updated = Map<String, dynamic>.from(currentUsers[existingIdx]);
        updated['swipeCount'] = ((int.tryParse(updated['swipeCount']?.toString() ?? '1') ?? 1) + 1);
        if (isDealClaimSwipe) {
          updated['dealSwipeCount'] = ((int.tryParse(updated['dealSwipeCount']?.toString() ?? '0') ?? 0) + 1);
        }
        if (currentUserPhoto.isNotEmpty) {
          updated['userPhoto'] = currentUserPhoto;
        }
        currentUsers.removeAt(existingIdx);
        currentUsers.insert(0, updated);
      } else {
        currentUsers.insert(0, {
          'username': displayUser.isNotEmpty ? displayUser : 'User',
          'userPhoto': currentUserPhoto,
          'swipeCount': 1,
          'dealSwipeCount': isDealClaimSwipe ? 1 : 0,
          'updatedAt': DateTime.now().toIso8601String(),
        });
      }
      _itemSwipedUsersCache[itemId] = currentUsers;
      item['swipedUsers'] = currentUsers;
      if (sourceItem != null) {
        sourceItem['swipedUsers'] = currentUsers;
      }

      swipeUpdateNotifier.value++;

      // 2. Sync with backend so Shop Dashboard, User App & Admin Dashboard receive real-time counts
      final numericId = int.tryParse(item['serverId']?.toString() ?? item['id']?.toString() ?? '');
      if (numericId != null && numericId < 100000000000) {
        try {
          final res = await http
              .post(
                Uri.parse('${ApiConfig.baseUrl}/user/reels/$numericId/swipe'),
                headers: {'Content-Type': 'application/json'},
                body: jsonEncode({
                  'type': contentType,
                  'username': currentUser,
                  'displayName': displayUser,
                  'userPhoto': currentUserPhoto,
                  'userRole': isShopAdminApp ? 'shopowner' : 'user',
                  'shopUsername': item['username'] ?? item['brandName'] ?? '',
                  'isDealClaimSwipe': isDealClaimSwipe,
                }),
              )
              .timeout(const Duration(seconds: 6));
          if (res.statusCode == 200) {
            final decoded = jsonDecode(res.body);
            final serverSwipes = int.tryParse(
                  (decoded['swipesCount'] ?? decoded['swipes'] ?? '0').toString(),
                ) ??
                currentItemSwipes;
            final serverUsers = _parseSwipedUsersList(decoded['swipedUsers']);
            _itemSwipesCache[itemId] = serverSwipes;
            if (serverUsers.isNotEmpty) {
              _itemSwipedUsersCache[itemId] = serverUsers;
              item['swipedUsers'] = serverUsers;
              if (sourceItem != null) {
                sourceItem['swipedUsers'] = serverUsers;
              }
            }
            await prefs.setInt(itemKey, serverSwipes);
            item['swipes'] = serverSwipes.toString();
            item['swipeCount'] = serverSwipes;
            if (sourceItem != null) {
              sourceItem['swipes'] = serverSwipes.toString();
              sourceItem['swipeCount'] = serverSwipes;
            }
            swipeUpdateNotifier.value++;
          }
        } catch (_) {}
      }

      return true;
    } catch (e) {
      debugPrint('SwipeTrackerService.recordCompletedSwipe error: $e');
      return false;
    }
  }

  /// Opens the Reel / Post Swipe Analytics bottom sheet showing total swipes, deal limit,
  /// and the list of users who swiped along with how many times each user swiped.
  static void showSwipeAnalyticsBottomSheet(BuildContext context, Map<String, dynamic> item) {
    loadItemSwipeCount(item, force: true);
    stripExpiredDealFields(item);
    final bool isPost = isPostItem(item);
    final rawLimit = item['dealSwipeLimit'] ?? item['maxSwipes'];
    final int? dealSwipeLimit = rawLimit != null ? int.tryParse(rawLimit.toString()) : null;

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
          valueListenable: swipeUpdateNotifier,
          builder: (context, _, __) {
            final String itemOwnerLower = (item['username'] ?? item['brandName'] ?? item['shopName'] ?? '')
                .toString()
                .trim()
                .toLowerCase();
            final List<Map<String, dynamic>> swipedUsers = getItemSwipedUsersSync(item)
                .where((u) {
                  final uName = (u['username'] ?? '').toString().trim().toLowerCase();
                  return itemOwnerLower.isEmpty || uName != itemOwnerLower;
                })
                .toList();
            final int sumFromUsers = swipedUsers.fold<int>(
              0,
              (acc, u) => acc + (int.tryParse((u['swipeCount'] ?? '1').toString()) ?? 1),
            );
            final int liveCount = swipedUsers.isNotEmpty ? sumFromUsers : getItemSwipeCountSync(item);
            final int uniqueUsersCount = swipedUsers.isNotEmpty
                ? swipedUsers.length
                : (liveCount > 0 ? 1 : 0);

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
                    color: const Color(0xFFEF0028).withOpacity(0.16),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.swipe_rounded, color: Color(0xFFEF0028), size: 28),
                ),
                const SizedBox(height: 10),
                Text(
                  isPost ? 'Post Swipe Analytics' : 'Reel Swipe Analytics',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Users who swiped & how many times each user swiped',
                  style: TextStyle(
                    color: Colors.white.withOpacity(0.55),
                    fontSize: 12.5,
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.06),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.white.withOpacity(0.1)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isPost ? 'Users Swiped This Post' : 'Users Swiped This Reel',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '$uniqueUsersCount ${uniqueUsersCount == 1 ? "User" : "Users"} • $liveCount Total ${liveCount == 1 ? "Swipe" : "Swipes"}',
                            style: TextStyle(
                              color: Colors.white.withOpacity(0.45),
                              fontSize: 11.5,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                      Text(
                        liveCount.toString(),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                ),
                if (dealSwipeLimit != null && dealSwipeLimit > 0) ...[
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEF0028).withOpacity(0.12),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFEF0028).withOpacity(0.3)),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Deal Swipe Limit Per User',
                          style: TextStyle(
                            color: Colors.white70,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          '$dealSwipeLimit ${dealSwipeLimit == 1 ? "Time" : "Times"}',
                          style: const TextStyle(
                            color: Color(0xFFFFB800),
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'SWIPED BY USERS (${swipedUsers.length})',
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
                if (swipedUsers.isEmpty)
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
                      itemCount: swipedUsers.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (context, idx) {
                        final u = swipedUsers[idx];
                        final uname = (u['username'] ?? 'User').toString().trim();
                        final uphoto = (u['userPhoto'] ?? '').toString().trim();
                        final int uSwipes = int.tryParse((u['swipeCount'] ?? '1').toString()) ?? 1;
                        final int uDealSwipes = int.tryParse((u['dealSwipeCount'] ?? '0').toString()) ?? 0;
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
                                    colors: [Color(0xFFEF0028), Color(0xFFFF3355)],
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
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontWeight: FontWeight.bold,
                                                fontSize: 15,
                                              ),
                                            ),
                                          ),
                                        )
                                      : Center(
                                          child: Text(
                                            initial,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontWeight: FontWeight.bold,
                                              fontSize: 15,
                                            ),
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
                                      uDealSwipes > 0
                                          ? 'Swiped $uSwipes ${uSwipes == 1 ? "time" : "times"} • Claimed $uDealSwipes ${uDealSwipes == 1 ? "deal" : "deals"}'
                                          : 'Swiped this ${isPost ? "post" : "reel"}',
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
                                  color: const Color(0xFFEF0028).withOpacity(0.18),
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(color: const Color(0xFFEF0028).withOpacity(0.45)),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.swipe_rounded,
                                      color: Color(0xFFFFB800),
                                      size: 14,
                                    ),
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

  /// Reads separate Reel Swipes, Post Swipes, and Total Swipes for a shop from active items / server.
  static Future<Map<String, int>> getShopSwipeStats(
    String shopUsername, {
    List<Map<String, dynamic>>? items,
    int? backendReelSwipes,
    int? backendPostSwipes,
  }) async {
    int itemsReelSwipes = 0;
    int itemsPostSwipes = 0;

    if (items != null && items.isNotEmpty) {
      final seenIds = <String>{};
      for (final item in items) {
        final id = resolveItemId(item);
        if (id.isEmpty || !seenIds.add(id)) continue;
        final effectiveSwipes = getItemSwipeCountSync(item);
        if (isPostItem(item)) {
          itemsPostSwipes += effectiveSwipes;
        } else {
          itemsReelSwipes += effectiveSwipes;
        }
      }
      return {
        'reelSwipes': itemsReelSwipes,
        'postSwipes': itemsPostSwipes,
        'totalSwipes': itemsReelSwipes + itemsPostSwipes,
      };
    }

    final finalReelSwipes = backendReelSwipes ?? 0;
    final finalPostSwipes = backendPostSwipes ?? 0;

    return {
      'reelSwipes': finalReelSwipes,
      'postSwipes': finalPostSwipes,
      'totalSwipes': finalReelSwipes + finalPostSwipes,
    };
  }
}



