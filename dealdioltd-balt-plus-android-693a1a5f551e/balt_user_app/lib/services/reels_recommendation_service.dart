import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../api_config.dart';

/// Priority tiers for the Smart Reels & Home Feed:
/// 1. Followed shop + nearby shop
/// 2. Followed shop
/// 3. Nearby shop
/// 4. Personalized reels (based on likes, watch time, completed videos, shares, saves, comments, category affinity)
/// 5. Trending reels (popular recent content, also used as cold-start anchor)
/// 6. New shop discovery
enum ReelPriorityTier {
  followedNearby, // Tier 1
  followed, // Tier 2
  nearby, // Tier 3
  personalized, // Tier 4
  trending, // Tier 5
  newShop, // Tier 6
}

extension ReelPriorityTierExtension on ReelPriorityTier {
  int get rank {
    switch (this) {
      case ReelPriorityTier.followedNearby:
        return 1;
      case ReelPriorityTier.followed:
        return 2;
      case ReelPriorityTier.nearby:
        return 3;
      case ReelPriorityTier.personalized:
        return 4;
      case ReelPriorityTier.trending:
        return 5;
      case ReelPriorityTier.newShop:
        return 6;
    }
  }

  String get categoryKey {
    switch (this) {
      case ReelPriorityTier.followedNearby:
        return 'followed_nearby';
      case ReelPriorityTier.followed:
        return 'followed';
      case ReelPriorityTier.nearby:
        return 'nearby';
      case ReelPriorityTier.personalized:
        return 'personalized';
      case ReelPriorityTier.trending:
        return 'trending';
      case ReelPriorityTier.newShop:
        return 'new_shop';
    }
  }
}

/// Configurable weighted ranking model for personalized Home & Reels feeds.
class ReelRankingWeights {
  final double followedShopWeight;
  final double nearbyBaseWeight;
  final double nearbyDistanceMaxBonus;
  final double nearbyCityBonus;
  final double followedNearbySynergyWeight;
  final double likeBaseWeight;
  final double likePerCountWeight;
  final double watchBaseWeight;
  final double watchDurationPerSecWeight;
  final double completionBaseWeight;
  final double completionPerCountWeight;
  final double shareBaseWeight;
  final double sharePerCountWeight;
  final double saveBaseWeight;
  final double savePerCountWeight;
  final double categoryMatchBaseWeight;
  final double skipReelPenaltyWeight;
  final double skipShopPerCountPenaltyWeight;
  final double dealBonusWeight;
  final double coldStartEngagementMultiplier;
  final double engagementMultiplier;
  final double newShopDiscoveryWeight;
  final double freshnessMaxWeight;
  final double coldStartFreshnessMaxWeight;
  final double freshnessDecayPerDay;
  final double seenPenaltyWeight;
  final double seenRecencyStepPenalty;
  final double creatorDiversityDecayWeight;
  final int maxConsecutiveSameCreator;

  double get skipShopPerCountPenalty => skipShopPerCountPenaltyWeight;

  const ReelRankingWeights({
    this.followedShopWeight = 650.0,
    this.nearbyBaseWeight = 350.0,
    this.nearbyDistanceMaxBonus = 120.0,
    this.nearbyCityBonus = 280.0,
    this.followedNearbySynergyWeight = 400.0,
    this.likeBaseWeight = 160.0,
    this.likePerCountWeight = 20.0,
    this.watchBaseWeight = 90.0,
    this.watchDurationPerSecWeight = 3.5,
    this.completionBaseWeight = 110.0,
    this.completionPerCountWeight = 28.0,
    this.shareBaseWeight = 95.0,
    this.sharePerCountWeight = 25.0,
    this.saveBaseWeight = 85.0,
    this.savePerCountWeight = 15.0,
    this.categoryMatchBaseWeight = 85.0,
    this.skipReelPenaltyWeight = 450.0,
    this.skipShopPerCountPenaltyWeight = 45.0,
    this.dealBonusWeight = 35.0,
    this.coldStartEngagementMultiplier = 2.2,
    this.engagementMultiplier = 1.0,
    this.newShopDiscoveryWeight = 65.0,
    this.freshnessMaxWeight = 50.0,
    this.coldStartFreshnessMaxWeight = 85.0,
    this.freshnessDecayPerDay = 3.5,
    this.seenPenaltyWeight = 1800.0,
    this.seenRecencyStepPenalty = 1.5,
    this.creatorDiversityDecayWeight = 110.0,
    this.maxConsecutiveSameCreator = 1,
  });

  ReelRankingWeights copyWith({
    double? followedShopWeight,
    double? nearbyBaseWeight,
    double? nearbyDistanceMaxBonus,
    double? nearbyCityBonus,
    double? followedNearbySynergyWeight,
    double? likeBaseWeight,
    double? likePerCountWeight,
    double? watchBaseWeight,
    double? watchDurationPerSecWeight,
    double? completionBaseWeight,
    double? completionPerCountWeight,
    double? shareBaseWeight,
    double? sharePerCountWeight,
    double? saveBaseWeight,
    double? savePerCountWeight,
    double? categoryMatchBaseWeight,
    double? skipReelPenaltyWeight,
    double? skipShopPerCountPenaltyWeight,
    double? dealBonusWeight,
    double? coldStartEngagementMultiplier,
    double? engagementMultiplier,
    double? newShopDiscoveryWeight,
    double? freshnessMaxWeight,
    double? coldStartFreshnessMaxWeight,
    double? freshnessDecayPerDay,
    double? seenPenaltyWeight,
    double? seenRecencyStepPenalty,
    double? creatorDiversityDecayWeight,
    int? maxConsecutiveSameCreator,
  }) {
    return ReelRankingWeights(
      followedShopWeight: followedShopWeight ?? this.followedShopWeight,
      nearbyBaseWeight: nearbyBaseWeight ?? this.nearbyBaseWeight,
      nearbyDistanceMaxBonus:
          nearbyDistanceMaxBonus ?? this.nearbyDistanceMaxBonus,
      nearbyCityBonus: nearbyCityBonus ?? this.nearbyCityBonus,
      followedNearbySynergyWeight:
          followedNearbySynergyWeight ?? this.followedNearbySynergyWeight,
      likeBaseWeight: likeBaseWeight ?? this.likeBaseWeight,
      likePerCountWeight: likePerCountWeight ?? this.likePerCountWeight,
      watchBaseWeight: watchBaseWeight ?? this.watchBaseWeight,
      watchDurationPerSecWeight:
          watchDurationPerSecWeight ?? this.watchDurationPerSecWeight,
      completionBaseWeight: completionBaseWeight ?? this.completionBaseWeight,
      completionPerCountWeight:
          completionPerCountWeight ?? this.completionPerCountWeight,
      shareBaseWeight: shareBaseWeight ?? this.shareBaseWeight,
      sharePerCountWeight: sharePerCountWeight ?? this.sharePerCountWeight,
      saveBaseWeight: saveBaseWeight ?? this.saveBaseWeight,
      savePerCountWeight: savePerCountWeight ?? this.savePerCountWeight,
      categoryMatchBaseWeight:
          categoryMatchBaseWeight ?? this.categoryMatchBaseWeight,
      skipReelPenaltyWeight:
          skipReelPenaltyWeight ?? this.skipReelPenaltyWeight,
      skipShopPerCountPenaltyWeight:
          skipShopPerCountPenaltyWeight ?? this.skipShopPerCountPenaltyWeight,
      dealBonusWeight: dealBonusWeight ?? this.dealBonusWeight,
      coldStartEngagementMultiplier:
          coldStartEngagementMultiplier ?? this.coldStartEngagementMultiplier,
      engagementMultiplier: engagementMultiplier ?? this.engagementMultiplier,
      newShopDiscoveryWeight:
          newShopDiscoveryWeight ?? this.newShopDiscoveryWeight,
      freshnessMaxWeight: freshnessMaxWeight ?? this.freshnessMaxWeight,
      coldStartFreshnessMaxWeight:
          coldStartFreshnessMaxWeight ?? this.coldStartFreshnessMaxWeight,
      freshnessDecayPerDay: freshnessDecayPerDay ?? this.freshnessDecayPerDay,
      seenPenaltyWeight: seenPenaltyWeight ?? this.seenPenaltyWeight,
      seenRecencyStepPenalty:
          seenRecencyStepPenalty ?? this.seenRecencyStepPenalty,
      creatorDiversityDecayWeight:
          creatorDiversityDecayWeight ?? this.creatorDiversityDecayWeight,
      maxConsecutiveSameCreator:
          maxConsecutiveSameCreator ?? this.maxConsecutiveSameCreator,
    );
  }
}

/// Real-time telemetry and adaptive playback metrics for cold-start time,
/// time to first frame (TTFF), swipe-to-play latency, buffering ratio,
/// API latency, and video controller memory footprint.
class FeedPerformanceMetrics {
  DateTime _appStartTime = DateTime.now();
  int? _appStartTimestampMs;
  DateTime? _pendingSwipeTime;
  int? _pendingSwipeTimestampMs;

  int? coldStartToCachedFeedMs;
  final List<int> _ttffSamplesMs = <int>[];
  final List<int> _swipeToPlaySamplesMs = <int>[];
  final List<int> _apiLatencySamplesMs = <int>[];
  int totalBufferingMs = 0;
  int totalPlaybackWatchMs = 0;
  int activeControllerCount = 0;
  int pooledControllerCount = 0;
  int memoryLimitBytes = 120 * 1024 * 1024; // 120 MB budget
  int maxPreloadVideoSizeBytes = 25 * 1024 * 1024; // 25 MB max for auto-preload
  bool isOffline = false;

  void markColdStartBegin({int? timestampMs, DateTime? timestamp}) {
    _appStartTime = timestamp ?? DateTime.now();
    _appStartTimestampMs = timestampMs;
    coldStartToCachedFeedMs = null;
  }

  void markColdStartBegun([DateTime? timestamp]) {
    markColdStartBegin(timestamp: timestamp);
  }

  void recordCachedFeedRendered({int? timestampMs, int? overrideElapsedMs}) {
    if (overrideElapsedMs != null) {
      coldStartToCachedFeedMs = math.max(0, overrideElapsedMs);
      return;
    }
    if (timestampMs != null && _appStartTimestampMs != null) {
      coldStartToCachedFeedMs = math.max(0, timestampMs - _appStartTimestampMs!);
      return;
    }
    if (coldStartToCachedFeedMs != null) return;
    coldStartToCachedFeedMs =
        math.max(0, DateTime.now().difference(_appStartTime).inMilliseconds);
  }

  int get coldStartToCacheRenderMs => coldStartToCachedFeedMs ?? 0;

  void recordTimeToFirstFrame(int ms) {
    if (ms < 0) return;
    _ttffSamplesMs.add(ms);
    if (_ttffSamplesMs.length > 50) _ttffSamplesMs.removeAt(0);
  }

  int get firstFrameTimeMs => lastTimeToFirstFrameMs;

  void markSwipeStarted({int? timestampMs, DateTime? timestamp}) {
    _pendingSwipeTime = timestamp ?? DateTime.now();
    _pendingSwipeTimestampMs = timestampMs;
  }

  void recordSwipePlaybackStarted({int? timestampMs, int? overrideLatencyMs}) {
    int? latency = overrideLatencyMs;
    if (latency == null &&
        timestampMs != null &&
        _pendingSwipeTimestampMs != null) {
      latency = math.max(0, timestampMs - _pendingSwipeTimestampMs!);
      _pendingSwipeTimestampMs = null;
    }
    if (latency == null && _pendingSwipeTime != null) {
      latency = math.max(
          0, DateTime.now().difference(_pendingSwipeTime!).inMilliseconds);
      _pendingSwipeTime = null;
    }
    if (latency != null && latency >= 0) {
      _swipeToPlaySamplesMs.add(latency);
      if (_swipeToPlaySamplesMs.length > 50) _swipeToPlaySamplesMs.removeAt(0);
    }
  }

  void recordPlaybackWatchTime(int watchMs) {
    if (watchMs > 0) totalPlaybackWatchMs += watchMs;
  }

  void recordBufferingEvent([int durationMs = 0]) {
    if (durationMs > 0) totalBufferingMs += durationMs;
  }

  void recordApiLatency(int ms, {bool succeeded = true}) {
    isOffline = !succeeded;
    if (ms >= 0) {
      _apiLatencySamplesMs.add(ms);
      if (_apiLatencySamplesMs.length > 50) _apiLatencySamplesMs.removeAt(0);
    }
  }

  void updateControllerPoolState({
    required int activeCount,
    required int pooledCount,
  }) {
    activeControllerCount = math.max(0, activeCount);
    pooledControllerCount = math.max(0, pooledCount);
  }

  int get pooledControllersCount => pooledControllerCount;

  int get lastTimeToFirstFrameMs =>
      _ttffSamplesMs.isNotEmpty ? _ttffSamplesMs.last : 0;

  double get averageTimeToFirstFrameMs => _ttffSamplesMs.isEmpty
      ? 0.0
      : _ttffSamplesMs.reduce((a, b) => a + b) / _ttffSamplesMs.length;

  int get lastSwipeToPlayLatencyMs =>
      _swipeToPlaySamplesMs.isNotEmpty ? _swipeToPlaySamplesMs.last : 0;

  double get averageSwipeToPlayLatencyMs => _swipeToPlaySamplesMs.isEmpty
      ? 0.0
      : _swipeToPlaySamplesMs.reduce((a, b) => a + b) /
          _swipeToPlaySamplesMs.length;

  int get lastApiLatencyMs =>
      _apiLatencySamplesMs.isNotEmpty ? _apiLatencySamplesMs.last : 0;

  double get averageApiLatencyMs => _apiLatencySamplesMs.isEmpty
      ? 0.0
      : _apiLatencySamplesMs.reduce((a, b) => a + b) /
          _apiLatencySamplesMs.length;

  double get bufferingRatio {
    final total = totalPlaybackWatchMs + totalBufferingMs;
    if (total <= 0) return 0.0;
    return (totalBufferingMs / total).clamp(0.0, 1.0);
  }

  /// Estimated decoder + buffer memory footprint (~18 MB per active/prepared controller).
  double get estimatedControllerMemoryMb =>
      (activeControllerCount + pooledControllerCount) * 18.0;

  int get estimatedMemoryBytes =>
      (activeControllerCount + pooledControllerCount) * 18 * 1024 * 1024;

  bool get isSlowNetwork =>
      isOffline || averageApiLatencyMs > 1800.0 || bufferingRatio > 0.30;

  /// Computes how many upcoming videos (0, 1, or 2) should be preloaded based on
  /// network speed, memory limits, and candidate video file size.
  int recommendedPreloadCount({int? videoSizeBytes, int maxAllowed = 2}) {
    if (isOffline) return 0;
    if (estimatedMemoryBytes >= memoryLimitBytes) return 0;
    if (videoSizeBytes != null && videoSizeBytes > maxPreloadVideoSizeBytes) {
      return 0;
    }
    if (isSlowNetwork) {
      return math.min(1, maxAllowed);
    }
    if (videoSizeBytes != null &&
        videoSizeBytes > (maxPreloadVideoSizeBytes ~/ 2)) {
      return math.min(1, maxAllowed);
    }
    final remainingBudgetControllers =
        ((memoryLimitBytes - estimatedMemoryBytes) ~/ (18 * 1024 * 1024))
            .clamp(0, maxAllowed);
    return remainingBudgetControllers;
  }

  Map<String, dynamic> toSnapshot() => <String, dynamic>{
        'coldStartToCacheRenderMs': coldStartToCacheRenderMs,
        'coldStartToCachedFeedMs': coldStartToCachedFeedMs ?? 0,
        'firstFrameTimeMs': firstFrameTimeMs,
        'lastTimeToFirstFrameMs': lastTimeToFirstFrameMs,
        'averageTimeToFirstFrameMs': averageTimeToFirstFrameMs,
        'lastSwipeToPlayLatencyMs': lastSwipeToPlayLatencyMs,
        'averageSwipeToPlayLatencyMs': averageSwipeToPlayLatencyMs,
        'bufferingRatio': bufferingRatio,
        'lastApiLatencyMs': lastApiLatencyMs,
        'averageApiLatencyMs': averageApiLatencyMs,
        'estimatedControllerMemoryMb': estimatedControllerMemoryMb,
        'estimatedMemoryBytes': estimatedMemoryBytes,
        'activeControllerCount': activeControllerCount,
        'pooledControllerCount': pooledControllerCount,
        'pooledControllersCount': pooledControllersCount,
        'isSlowNetwork': isSlowNetwork,
      };

  Map<String, dynamic> toSummaryMap() => toSnapshot();

  void reset() {
    _appStartTime = DateTime.now();
    _appStartTimestampMs = null;
    _pendingSwipeTime = null;
    _pendingSwipeTimestampMs = null;
    coldStartToCachedFeedMs = null;
    _ttffSamplesMs.clear();
    _swipeToPlaySamplesMs.clear();
    _apiLatencySamplesMs.clear();
    totalBufferingMs = 0;
    totalPlaybackWatchMs = 0;
    activeControllerCount = 0;
    pooledControllerCount = 0;
    isOffline = false;
  }
}

/// Per-user recommendation profile state so multiple users never share
/// recommendation history in memory or in persistent storage.
class _UserRecommendationProfile {
  final Set<String> followedShops = <String>{};
  final Map<String, int> likedShopCounts = <String, int>{};
  final Map<String, int> watchedShopCounts = <String, int>{};
  final Map<String, int> shopWatchTimeMs = <String, int>{};
  final Map<String, int> completedShopCounts = <String, int>{};
  final Map<String, int> skippedShopCounts = <String, int>{};
  final Map<String, int> sharedShopCounts = <String, int>{};
  final Map<String, int> savedShopCounts = <String, int>{};
  final Map<String, double> categoryWeights = <String, double>{};
  final Set<String> interestedCategories = <String>{};
  final List<String> seenReelIds = <String>[];
  final Map<String, int> impressionCounts = <String, int>{};
  final Set<String> skippedReelIds = <String>{};
  final Set<String> completedReelIds = <String>{};
  final Map<String, String> verifiedVideoPaths = <String, String>{};
  final Map<String, int> verifiedVideoSizes = <String, int>{};
  final Map<String, int> verifiedVideoAccessMs = <String, int>{};
  final Map<String, String> cachedThumbnailPaths = <String, String>{};
  final Map<String, int> downloadRetryCounts = <String, int>{};
  final List<Map<String, dynamic>> pendingRankedReels = <Map<String, dynamic>>[];
  int refreshGeneration = 0;
  String? nextCursor;
  bool hasMore = true;
  int followedHomeWatermarkId = 0;
  bool hasRefreshedFollowedHome = false;
  final Set<String> acknowledgedFollowedHomeIds = <String>{};
  final Set<String> promotedFreshFollowedIds = <String>{};
  int latestObservedFollowedReelId = 0;
  int latestObservedFeedMaxId = 0;
  final Set<String> lastRefreshTopIds = <String>{};

  void clear() {
    followedShops.clear();
    likedShopCounts.clear();
    watchedShopCounts.clear();
    shopWatchTimeMs.clear();
    completedShopCounts.clear();
    skippedShopCounts.clear();
    sharedShopCounts.clear();
    savedShopCounts.clear();
    categoryWeights.clear();
    interestedCategories.clear();
    seenReelIds.clear();
    impressionCounts.clear();
    skippedReelIds.clear();
    completedReelIds.clear();
    verifiedVideoPaths.clear();
    verifiedVideoSizes.clear();
    verifiedVideoAccessMs.clear();
    cachedThumbnailPaths.clear();
    downloadRetryCounts.clear();
    pendingRankedReels.clear();
    refreshGeneration = 0;
    nextCursor = null;
    hasMore = true;
    followedHomeWatermarkId = 0;
    hasRefreshedFollowedHome = false;
    acknowledgedFollowedHomeIds.clear();
    promotedFreshFollowedIds.clear();
    latestObservedFollowedReelId = 0;
    latestObservedFeedMaxId = 0;
    lastRefreshTopIds.clear();
  }
}

/// Service that manages per-user recommendation profiles, location permission,
/// user interaction signals (follows, likes, watch time, video completions,
/// quick skips, shares, saves, comments, deal claims), backend interaction sync,
/// and 6-tier personalized ranking & interleaving for the Home and Reels feeds.
class ReelsRecommendationService {
  ReelsRecommendationService._internal();
  static final ReelsRecommendationService instance =
      ReelsRecommendationService._internal();

  static const String _prefsKeyLocationGranted = 'smart_reels_loc_granted';
  static const String _prefsKeyUserLat = 'smart_reels_user_lat';
  static const String _prefsKeyUserLng = 'smart_reels_user_lng';
  static const String _prefsKeyUserCity = 'smart_reels_user_city';
  static const String _prefsKeyActiveUser = 'smart_reels_active_user_key';

  final Map<String, _UserRecommendationProfile> _profilesByUserKey =
      <String, _UserRecommendationProfile>{};
  final Set<String> _loadedProfileKeys = <String>{};

  String _activeUserKey = 'default_user';
  String? _activeUserId;
  String? _activeUsername;
  String? _activeUserEmail;

  _UserRecommendationProfile get _profile =>
      _profilesByUserKey.putIfAbsent(
        _activeUserKey,
        () => _UserRecommendationProfile(),
      );

  Set<String> get _followedShops => _profile.followedShops;
  Map<String, int> get _likedShopCounts => _profile.likedShopCounts;
  Map<String, int> get _watchedShopCounts => _profile.watchedShopCounts;
  Map<String, int> get _shopWatchTimeMs => _profile.shopWatchTimeMs;
  Map<String, int> get _completedShopCounts => _profile.completedShopCounts;
  Map<String, int> get _skippedShopCounts => _profile.skippedShopCounts;
  Map<String, int> get _sharedShopCounts => _profile.sharedShopCounts;
  Map<String, int> get _savedShopCounts => _profile.savedShopCounts;
  Map<String, double> get _categoryWeights => _profile.categoryWeights;
  Set<String> get _interestedCategories => _profile.interestedCategories;
  List<String> get _seenReelIds => _profile.seenReelIds;
  Set<String> get _skippedReelIds => _profile.skippedReelIds;
  Set<String> get _completedReelIds => _profile.completedReelIds;
  Map<String, int> get _impressionCounts => _profile.impressionCounts;

  /// Configurable weights for the personalized ranking model.
  ReelRankingWeights weights = const ReelRankingWeights();

  /// Updates the ranking weights at runtime and notifies listeners.
  void configureWeights(ReelRankingWeights newWeights) {
    weights = newWeights;
    signalsChangedNotifier.value++;
  }

  /// Telemetry & performance metrics tracker (cold-start, TTFF, swipe latency,
  /// buffering ratio, API latency, and video controller pool memory usage).
  final FeedPerformanceMetrics metrics = FeedPerformanceMetrics();

  /// Cache TTL (30 minutes) before cached feed metadata is considered expired.
  static const int cacheTtlMs = 30 * 60 * 1000;

  /// Returns true if a cache timestamp (in ms since epoch) is still fresh.
  bool isCacheFresh(int? timestampMs, {int? nowMs}) {
    if (timestampMs == null || timestampMs <= 0) return false;
    final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    return (now - timestampMs) <= cacheTtlMs;
  }

  /// Notifies listeners (e.g. HomeScreen) when user signals change so upcoming
  /// unseen reels can be dynamically re-ranked without interrupting playback.
  final ValueNotifier<int> signalsChangedNotifier = ValueNotifier<int>(0);

  bool _locationPermissionGranted = false;
  double? _userLat;
  double? _userLng;
  String _userCity = '';
  double nearbyRadiusKm = 25.0;
  bool networkSyncEnabled = true;

  String get activeUserKey => _activeUserKey;
  String? get activeUserId => _activeUserId;
  String? get activeUsername => _activeUsername;
  String? get activeUserEmail => _activeUserEmail;

  bool get locationPermissionGranted => _locationPermissionGranted;
  double? get userLat => _locationPermissionGranted ? _userLat : null;
  double? get userLng => _locationPermissionGranted ? _userLng : null;
  String get userCity => _locationPermissionGranted ? _userCity : '';

  Set<String> get followedShops => Set.unmodifiable(_followedShops);
  Set<String> get likedShops => Set.unmodifiable(_likedShopCounts.keys);
  Set<String> get watchedShops => Set.unmodifiable(_watchedShopCounts.keys);
  Map<String, int> get shopWatchTimeMs => Map.unmodifiable(_shopWatchTimeMs);
  Set<String> get completedShops => Set.unmodifiable(_completedShopCounts.keys);
  Set<String> get skippedShops => Set.unmodifiable(_skippedShopCounts.keys);
  Set<String> get sharedShops => Set.unmodifiable(_sharedShopCounts.keys);
  Set<String> get savedShops => Set.unmodifiable(_savedShopCounts.keys);
  Set<String> get interestedCategories =>
      Set.unmodifiable(_interestedCategories);
  List<String> get seenReelIds => List.unmodifiable(_seenReelIds);
  Set<String> get skippedReelIds => Set.unmodifiable(_skippedReelIds);
  Set<String> get completedReelIds => Set.unmodifiable(_completedReelIds);
  Map<String, int> get impressionCounts => Map.unmodifiable(_impressionCounts);
  Map<String, String> get verifiedVideoPaths =>
      Map.unmodifiable(_profile.verifiedVideoPaths);
  Map<String, int> get verifiedVideoSizes =>
      Map.unmodifiable(_profile.verifiedVideoSizes);
  Map<String, String> get cachedThumbnailPaths =>
      Map.unmodifiable(_profile.cachedThumbnailPaths);
  List<Map<String, dynamic>> get pendingRankedReels =>
      List.unmodifiable(_profile.pendingRankedReels);
  int get refreshGeneration => _profile.refreshGeneration;
  String? get nextCursor => _profile.nextCursor;
  bool get hasMore => _profile.hasMore;

  /// Configurable per-user video cache storage limit in bytes (default: 150 MB).
  int maxVideoCacheStorageBytes = 150 * 1024 * 1024;

  /// Minimum valid local video file size in bytes (default: 1 KB).
  int minValidVideoFileBytes = 1024;

  /// Maximum download retry attempts per reel before backing off (default: 3).
  int maxDownloadRetries = 3;

  int _cacheAccessSequence = 0;

  /// Total bytes currently used by verified local video files for the active user.
  int get currentCachedVideoBytes =>
      _profile.verifiedVideoSizes.values.fold<int>(0, (sum, b) => sum + b);

  /// Updates the cursor-based pagination state for the active user.
  void updatePaginationCursor({String? nextCursor, bool? hasMore}) {
    if (nextCursor != null) {
      _profile.nextCursor = nextCursor.isEmpty ? null : nextCursor;
    }
    if (hasMore != null) {
      _profile.hasMore = hasMore;
    }
  }

  /// True when the active user has no followed shops and no positive interaction history.
  bool get isColdStartUser =>
      _followedShops.isEmpty &&
      _likedShopCounts.isEmpty &&
      _watchedShopCounts.isEmpty &&
      _shopWatchTimeMs.isEmpty &&
      _completedShopCounts.isEmpty &&
      _sharedShopCounts.isEmpty &&
      _savedShopCounts.isEmpty &&
      _interestedCategories.isEmpty;

  static String normalizeKey(String? raw) {
    if (raw == null) return '';
    return raw.trim().toLowerCase().replaceFirst(RegExp(r'^@+'), '');
  }

  static String normalizeCompact(String? raw) {
    return normalizeKey(raw).replaceAll(RegExp(r'\s+'), '');
  }

  static String buildUserScopeKey({
    String? userId,
    String? username,
    String? email,
  }) {
    final cleanId = (userId ?? '').trim();
    if (cleanId.isNotEmpty && cleanId != '0' && cleanId != 'null') {
      return 'uid_${normalizeCompact(cleanId)}';
    }
    final cleanUser = normalizeCompact(username);
    if (cleanUser.isNotEmpty &&
        cleanUser != 'balt.user' &&
        cleanUser != 'guest' &&
        cleanUser != 'null') {
      return 'usr_$cleanUser';
    }
    final cleanEmail = normalizeCompact(email);
    if (cleanEmail.isNotEmpty &&
        cleanEmail != 'user@example.com' &&
        cleanEmail != 'null') {
      return 'eml_$cleanEmail';
    }
    if (cleanUser.isNotEmpty) return 'usr_$cleanUser';
    return 'default_user';
  }

  String _scopedPrefKey(String baseKey) => '${baseKey}__$_activeUserKey';

  /// Sets the active authenticated user so that all recommendation signals,
  /// watch history, seen reel IDs, and cached preferences are strictly isolated
  /// per user.
  Future<void> setActiveUser({
    String? userId,
    String? username,
    String? email,
    bool syncFromBackend = true,
  }) async {
    _activeUserId = (userId != null && userId.trim().isNotEmpty)
        ? userId.trim()
        : null;
    _activeUsername = (username != null && username.trim().isNotEmpty)
        ? username.trim()
        : null;
    _activeUserEmail = (email != null && email.trim().isNotEmpty)
        ? email.trim()
        : null;

    final newKey = buildUserScopeKey(
      userId: _activeUserId,
      username: _activeUsername,
      email: _activeUserEmail,
    );
    final bool alreadyLoaded = _loadedProfileKeys.contains(newKey);
    _activeUserKey = newKey;
    _profilesByUserKey.putIfAbsent(
      _activeUserKey,
      () => _UserRecommendationProfile(),
    );

    if (!alreadyLoaded) {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_prefsKeyActiveUser, _activeUserKey);
        await _loadProfileFromPrefs(prefs, _activeUserKey);
        _loadedProfileKeys.add(_activeUserKey);
      } catch (_) {}

      if (syncFromBackend && networkSyncEnabled) {
        unawaited(fetchUserInteractionsFromBackend());
      }
    }
  }

  /// Load persisted signals from SharedPreferences for the current user.
  Future<void> init({
    String? userId,
    String? username,
    String? email,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final resolvedUserId =
          userId ?? prefs.getString('userId') ?? prefs.getInt('userId')?.toString();
      final resolvedUsername =
          username ?? prefs.getString('userName') ?? prefs.getString('username');
      final resolvedEmail =
          email ?? prefs.getString('userEmail') ?? prefs.getString('email');

      if ((resolvedUserId != null && resolvedUserId.isNotEmpty) ||
          (resolvedUsername != null && resolvedUsername.isNotEmpty) ||
          (resolvedEmail != null && resolvedEmail.isNotEmpty)) {
        _activeUserId = resolvedUserId;
        _activeUsername = resolvedUsername;
        _activeUserEmail = resolvedEmail;
        _activeUserKey = buildUserScopeKey(
          userId: resolvedUserId,
          username: resolvedUsername,
          email: resolvedEmail,
        );
      } else {
        _activeUserKey =
            prefs.getString(_prefsKeyActiveUser) ?? 'default_user';
      }

      if (!_loadedProfileKeys.contains(_activeUserKey)) {
        await _loadProfileFromPrefs(prefs, _activeUserKey);
        _loadedProfileKeys.add(_activeUserKey);
      }

      _locationPermissionGranted =
          prefs.getBool(_prefsKeyLocationGranted) ?? false;
      if (prefs.containsKey(_prefsKeyUserLat)) {
        _userLat = prefs.getDouble(_prefsKeyUserLat);
      }
      if (prefs.containsKey(_prefsKeyUserLng)) {
        _userLng = prefs.getDouble(_prefsKeyUserLng);
      }
      _userCity = prefs.getString(_prefsKeyUserCity) ?? '';
    } catch (_) {}
  }

  Future<void> _loadProfileFromPrefs(
    SharedPreferences prefs,
    String userScopeKey,
  ) async {
    final profile = _profilesByUserKey.putIfAbsent(
      userScopeKey,
      () => _UserRecommendationProfile(),
    );

    String keyFor(String base) => '${base}__$userScopeKey';

    final followed = prefs.getStringList(keyFor('smart_reels_followed_shops')) ??
        (userScopeKey == 'default_user'
            ? (prefs.getStringList('smart_reels_followed_shops') ?? [])
            : <String>[]);
    profile.followedShops
      ..clear()
      ..addAll(followed.map(normalizeKey).where((s) => s.isNotEmpty));

    void loadIntMap(String baseKey, Map<String, int> target, {String? legacyKey}) {
      final raw = prefs.getString(keyFor(baseKey)) ??
          (userScopeKey == 'default_user' && legacyKey != null
              ? prefs.getString(legacyKey)
              : null);
      if (raw != null && raw.isNotEmpty) {
        try {
          final decoded = jsonDecode(raw);
          if (decoded is Map) {
            target.clear();
            decoded.forEach((k, v) {
              final key = normalizeKey(k.toString());
              if (key.isNotEmpty) {
                target[key] = (v is num) ? v.toInt() : 1;
              }
            });
          }
        } catch (_) {}
      }
    }

    loadIntMap(
      'smart_reels_liked_shops',
      profile.likedShopCounts,
      legacyKey: 'smart_reels_liked_shops',
    );
    loadIntMap(
      'smart_reels_watched_shops',
      profile.watchedShopCounts,
      legacyKey: 'smart_reels_watched_shops',
    );
    loadIntMap('smart_reels_watch_time_ms', profile.shopWatchTimeMs);
    loadIntMap('smart_reels_completed_shops', profile.completedShopCounts);
    loadIntMap('smart_reels_skipped_shops', profile.skippedShopCounts);
    loadIntMap('smart_reels_shared_shops', profile.sharedShopCounts);
    loadIntMap('smart_reels_saved_shops', profile.savedShopCounts);

    final cats = prefs.getStringList(keyFor('smart_reels_categories')) ??
        (userScopeKey == 'default_user'
            ? (prefs.getStringList('smart_reels_categories') ?? [])
            : <String>[]);
    profile.interestedCategories
      ..clear()
      ..addAll(cats.map(normalizeKey).where((s) => s.isNotEmpty));

    final catWeightsRaw = prefs.getString(keyFor('smart_reels_cat_weights'));
    profile.categoryWeights.clear();
    if (catWeightsRaw != null && catWeightsRaw.isNotEmpty) {
      try {
        final decoded = jsonDecode(catWeightsRaw);
        if (decoded is Map) {
          decoded.forEach((k, v) {
            final key = normalizeKey(k.toString());
            if (key.isNotEmpty && v is num) {
              profile.categoryWeights[key] = v.toDouble();
            }
          });
        }
      } catch (_) {}
    }
    for (final c in profile.interestedCategories) {
      profile.categoryWeights.putIfAbsent(c, () => 2.0);
    }

    final seen = prefs.getStringList(keyFor('smart_reels_seen_ids')) ??
        (userScopeKey == 'default_user'
            ? (prefs.getStringList('smart_reels_seen_ids') ?? [])
            : <String>[]);
    profile.seenReelIds
      ..clear()
      ..addAll(seen.where((s) => s.trim().isNotEmpty));

    final skipped = prefs.getStringList(keyFor('smart_reels_skipped_ids')) ?? [];
    profile.skippedReelIds
      ..clear()
      ..addAll(skipped.where((s) => s.trim().isNotEmpty));

    final completed =
        prefs.getStringList(keyFor('smart_reels_completed_ids')) ?? [];
    profile.completedReelIds
      ..clear()
      ..addAll(completed.where((s) => s.trim().isNotEmpty));

    profile.refreshGeneration =
        prefs.getInt(keyFor('smart_reels_refresh_gen')) ?? 0;
    profile.followedHomeWatermarkId =
        prefs.getInt(keyFor('smart_reels_followed_home_wm')) ?? 0;
    profile.hasRefreshedFollowedHome =
        prefs.getBool(keyFor('smart_reels_followed_home_refreshed')) ?? false;
    final ackedFollowed =
        prefs.getStringList(keyFor('smart_reels_followed_home_ack_ids')) ?? [];
    profile.acknowledgedFollowedHomeIds
      ..clear()
      ..addAll(ackedFollowed.where((s) => s.trim().isNotEmpty));

    final verifiedPathsRaw = prefs.getString(keyFor('smart_reels_verified_paths'));
    profile.verifiedVideoPaths.clear();
    if (verifiedPathsRaw != null && verifiedPathsRaw.isNotEmpty) {
      try {
        final decoded = jsonDecode(verifiedPathsRaw);
        if (decoded is Map) {
          decoded.forEach((k, v) {
            final rid = k.toString().trim();
            final p = (v ?? '').toString().trim();
            if (rid.isNotEmpty && p.isNotEmpty) {
              profile.verifiedVideoPaths[rid] = p;
            }
          });
        }
      } catch (_) {}
    }

    final verifiedSizesRaw = prefs.getString(keyFor('smart_reels_verified_sizes'));
    profile.verifiedVideoSizes.clear();
    if (verifiedSizesRaw != null && verifiedSizesRaw.isNotEmpty) {
      try {
        final decoded = jsonDecode(verifiedSizesRaw);
        if (decoded is Map) {
          decoded.forEach((k, v) {
            final rid = k.toString().trim();
            if (rid.isNotEmpty && v is num) {
              profile.verifiedVideoSizes[rid] = v.toInt();
            }
          });
        }
      } catch (_) {}
    }

    final verifiedThumbsRaw = prefs.getString(keyFor('smart_reels_cached_thumbs'));
    profile.cachedThumbnailPaths.clear();
    if (verifiedThumbsRaw != null && verifiedThumbsRaw.isNotEmpty) {
      try {
        final decoded = jsonDecode(verifiedThumbsRaw);
        if (decoded is Map) {
          decoded.forEach((k, v) {
            final rid = k.toString().trim();
            final p = (v ?? '').toString().trim();
            if (rid.isNotEmpty && p.isNotEmpty) {
              profile.cachedThumbnailPaths[rid] = p;
            }
          });
        }
      } catch (_) {}
    }
  }

  Future<void> _persistSignals() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKeyActiveUser, _activeUserKey);
      await prefs.setStringList(
        _scopedPrefKey('smart_reels_followed_shops'),
        _followedShops.toList(),
      );
      await prefs.setString(
        _scopedPrefKey('smart_reels_liked_shops'),
        jsonEncode(_likedShopCounts),
      );
      await prefs.setString(
        _scopedPrefKey('smart_reels_watched_shops'),
        jsonEncode(_watchedShopCounts),
      );
      await prefs.setString(
        _scopedPrefKey('smart_reels_watch_time_ms'),
        jsonEncode(_shopWatchTimeMs),
      );
      await prefs.setString(
        _scopedPrefKey('smart_reels_completed_shops'),
        jsonEncode(_completedShopCounts),
      );
      await prefs.setString(
        _scopedPrefKey('smart_reels_skipped_shops'),
        jsonEncode(_skippedShopCounts),
      );
      await prefs.setString(
        _scopedPrefKey('smart_reels_shared_shops'),
        jsonEncode(_sharedShopCounts),
      );
      await prefs.setString(
        _scopedPrefKey('smart_reels_saved_shops'),
        jsonEncode(_savedShopCounts),
      );
      await prefs.setStringList(
        _scopedPrefKey('smart_reels_categories'),
        _interestedCategories.toList(),
      );
      await prefs.setString(
        _scopedPrefKey('smart_reels_cat_weights'),
        jsonEncode(_categoryWeights),
      );

      if (_seenReelIds.length > 350) {
        _seenReelIds.removeRange(0, _seenReelIds.length - 350);
      }
      await prefs.setStringList(
        _scopedPrefKey('smart_reels_seen_ids'),
        _seenReelIds,
      );
      await prefs.setStringList(
        _scopedPrefKey('smart_reels_skipped_ids'),
        _skippedReelIds.take(200).toList(),
      );
      await prefs.setStringList(
        _scopedPrefKey('smart_reels_completed_ids'),
        _completedReelIds.take(250).toList(),
      );
      await prefs.setInt(
        _scopedPrefKey('smart_reels_refresh_gen'),
        _profile.refreshGeneration,
      );
      await prefs.setInt(
        _scopedPrefKey('smart_reels_followed_home_wm'),
        _profile.followedHomeWatermarkId,
      );
      await prefs.setBool(
        _scopedPrefKey('smart_reels_followed_home_refreshed'),
        _profile.hasRefreshedFollowedHome,
      );
      final ackedList = _profile.acknowledgedFollowedHomeIds.toList();
      final trimmedAcked = ackedList.length > 200
          ? ackedList.sublist(ackedList.length - 200)
          : ackedList;
      await prefs.setStringList(
        _scopedPrefKey('smart_reels_followed_home_ack_ids'),
        trimmedAcked,
      );
      await prefs.setString(
        _scopedPrefKey('smart_reels_verified_paths'),
        jsonEncode(_profile.verifiedVideoPaths),
      );
      await prefs.setString(
        _scopedPrefKey('smart_reels_verified_sizes'),
        jsonEncode(_profile.verifiedVideoSizes),
      );
      await prefs.setString(
        _scopedPrefKey('smart_reels_cached_thumbs'),
        jsonEncode(_profile.cachedThumbnailPaths),
      );

      await prefs.setBool(_prefsKeyLocationGranted, _locationPermissionGranted);
      if (_userLat != null) {
        await prefs.setDouble(_prefsKeyUserLat, _userLat!);
      }
      if (_userLng != null) {
        await prefs.setDouble(_prefsKeyUserLng, _userLng!);
      }
      await prefs.setString(_prefsKeyUserCity, _userCity);
    } catch (_) {}
  }

  /// Requests location permission from the user before accessing location.
  /// If permission is denied, sets [locationPermissionGranted] to false and
  /// continues using followed shops and personalized recommendations.
  Future<bool> requestLocationPermission({
    Future<PermissionStatus> Function()? customRequester,
  }) async {
    try {
      if (kIsWeb) {
        _locationPermissionGranted = true;
        await _persistSignals();
        return true;
      }
      PermissionStatus status;
      if (customRequester != null) {
        status = await customRequester();
      } else {
        status = await Permission.locationWhenInUse.status;
        if (status.isDenied || status.isRestricted) {
          status = await Permission.locationWhenInUse.request();
        }
      }
      _locationPermissionGranted = status.isGranted || status.isLimited;
    } catch (_) {
      _locationPermissionGranted = false;
    }
    await _persistSignals();
    return _locationPermissionGranted;
  }

  /// Explicitly set location permission state (useful for tests or manual toggles).
  void setLocationPermissionGranted(bool granted) {
    _locationPermissionGranted = granted;
    _persistSignals();
  }

  /// Update user's current coordinates and/or city.
  void updateUserLocation({
    double? lat,
    double? lng,
    String? city,
    bool? permissionGranted,
  }) {
    if (permissionGranted != null) {
      _locationPermissionGranted = permissionGranted;
    }
    if (lat != null && !lat.isNaN) _userLat = lat;
    if (lng != null && !lng.isNaN) _userLng = lng;
    if (city != null) {
      final clean = city.trim();
      if (clean.toLowerCase() != 'detecting...' &&
          clean.toLowerCase() != 'select location') {
        _userCity = clean;
      }
    }
    _persistSignals();
    signalsChangedNotifier.value++;
  }

  /// Sync full set of followed shops for the active user.
  void syncFollowedShops(Iterable<String> shops) {
    _followedShops.clear();
    for (final s in shops) {
      final k = normalizeKey(s);
      final c = normalizeCompact(s);
      if (k.isNotEmpty) _followedShops.add(k);
      if (c.isNotEmpty) _followedShops.add(c);
    }
    _persistSignals();
  }

  /// Record a follow or unfollow event dynamically.
  void recordFollowChange(String shopName, bool isFollowing) {
    final k = normalizeKey(shopName);
    final c = normalizeCompact(shopName);
    if (isFollowing) {
      if (k.isNotEmpty) _followedShops.add(k);
      if (c.isNotEmpty) _followedShops.add(c);
    } else {
      _followedShops.remove(k);
      _followedShops.remove(c);
    }
    _persistSignals();
    signalsChangedNotifier.value++;
  }

  /// Records the highest reel/post IDs returned by the backend (overall and for
  /// followed shops) so Home refresh knows which followed-shop posts the user
  /// has already seen.
  void updateObservedFeedWatermarks({
    int? maxFollowedReelId,
    int? maxFeedReelId,
    Iterable<Map<String, dynamic>>? items,
  }) {
    if (maxFollowedReelId != null &&
        maxFollowedReelId > _profile.latestObservedFollowedReelId) {
      _profile.latestObservedFollowedReelId = maxFollowedReelId;
    }
    if (maxFeedReelId != null &&
        maxFeedReelId > _profile.latestObservedFeedMaxId) {
      _profile.latestObservedFeedMaxId = maxFeedReelId;
    }
    if (items != null) {
      for (final item in items) {
        final nid = _extractNumericReelId(item);
        if (nid <= 0) continue;
        if (nid > _profile.latestObservedFeedMaxId) {
          _profile.latestObservedFeedMaxId = nid;
        }
        if (item['isFollowedShop'] == true ||
            item['isFreshFollowedPriority'] == true) {
          if (nid > _profile.latestObservedFollowedReelId) {
            _profile.latestObservedFollowedReelId = nid;
          }
        }
      }
    }
  }

  static int _extractNumericReelId(Map<String, dynamic> item) {
    final raw = (item['id'] ?? item['serverId'] ?? '').toString().trim();
    return int.tryParse(raw) ?? 0;
  }

  static int _extractCreatedMs(Map<String, dynamic> item) {
    final raw =
        (item['createdAt'] ?? item['created_at'] ?? '').toString().trim();
    if (raw.isEmpty) return 0;
    final dt = DateTime.tryParse(raw);
    return dt?.millisecondsSinceEpoch ?? 0;
  }

  /// Called when the user pulls to refresh on the Home feed.
  /// Advances the refresh generation so seen reels rotate and new/unseen
  /// content is prioritized at the top based on latest interactions.
  /// When [isHomeRefresh] is true, acknowledges any followed-shop posts/reels
  /// that were promoted at the top of Home so the feed returns to the previous
  /// personalized recommendation logic until a followed shop posts something new.
  void prepareForHomeRefresh({
    Iterable<Map<String, dynamic>>? visibleTopReels,
    Iterable<Map<String, dynamic>>? homeFeedItems,
    bool isHomeRefresh = true,
  }) {
    _profile.refreshGeneration++;
    _profile.nextCursor = null;
    _profile.hasMore = true;
    _profile.lastRefreshTopIds.clear();
    if (visibleTopReels != null) {
      int topCaptured = 0;
      for (final r in visibleTopReels) {
        final id = (r['id'] ?? r['serverId'] ?? '').toString().trim();
        if (id.isNotEmpty) {
          _seenReelIds.remove(id);
          _seenReelIds.add(id);
          if (topCaptured < 2) {
            _profile.lastRefreshTopIds.add(id);
            topCaptured++;
          }
        }
      }
    }
    if (isHomeRefresh) {
      _profile.hasRefreshedFollowedHome = true;
      _profile.acknowledgedFollowedHomeIds
          .addAll(_profile.promotedFreshFollowedIds);

      int nextWatermark = math.max(
        _profile.followedHomeWatermarkId,
        _profile.latestObservedFollowedReelId,
      );
      if (homeFeedItems != null) {
        for (final item in homeFeedItems) {
          final idStr = (item['id'] ?? item['serverId'] ?? '').toString().trim();
          final nid = _extractNumericReelId(item);
          final bool isFollowed = item['isFollowedShop'] == true ||
              item['isFreshFollowedPriority'] == true;
          if (item['isFreshFollowedPriority'] == true && idStr.isNotEmpty) {
            _profile.acknowledgedFollowedHomeIds.add(idStr);
            item['isFreshFollowedPriority'] = false;
          }
          if (isFollowed && nid > nextWatermark) {
            nextWatermark = nid;
          }
        }
      }
      // If user hasn't followed any shop with posts yet, anchor watermark to
      // latest feed ID so old posts of shops followed later don't hijack Home.
      if (nextWatermark == 0 && _profile.latestObservedFeedMaxId > 0) {
        nextWatermark = _profile.latestObservedFeedMaxId;
      }
      _profile.followedHomeWatermarkId = nextWatermark;
      _profile.promotedFreshFollowedIds.clear();
    }
    _persistSignals();
  }

  /// Prioritizes newly posted reels/posts from followed shops FIRST at the top
  /// of the Home feed (newest first) until the user refreshes Home, after which
  /// the exact previous personalized recommendation order is preserved.
  List<Map<String, dynamic>> prioritizeFreshFollowedForHome(
    List<Map<String, dynamic>> rankedItems, {
    Set<String>? extraFollowedShops,
    bool recordAsPromoted = true,
    DateTime? now,
  }) {
    if (rankedItems.isEmpty) return rankedItems;

    final effectiveFollowed = <String>{..._followedShops};
    if (extraFollowedShops != null) {
      for (final s in extraFollowedShops) {
        final k = normalizeKey(s);
        final c = normalizeCompact(s);
        if (k.isNotEmpty) effectiveFollowed.add(k);
        if (c.isNotEmpty) effectiveFollowed.add(c);
      }
    }

    bool isFromFollowedShop(Map<String, dynamic> item) {
      if (item['isFollowedShop'] == true ||
          item['isFreshFollowedPriority'] == true) {
        return true;
      }
      if (effectiveFollowed.isEmpty) return false;
      final shopName = (item['restaurantName'] ??
              item['username'] ??
              item['userName'] ??
              '')
          .toString();
      final k = normalizeKey(shopName);
      final c = normalizeCompact(shopName);
      return (k.isNotEmpty && effectiveFollowed.contains(k)) ||
          (c.isNotEmpty && effectiveFollowed.contains(c));
    }

    final localUploads = <Map<String, dynamic>>[];
    final nonLocal = <Map<String, dynamic>>[];
    for (final item in rankedItems) {
      if (item['isLocal'] == true) {
        localUploads.add(item);
      } else {
        nonLocal.add(item);
      }
    }

    final bool hasServerPriorityFlags =
        nonLocal.any((item) => item['isFreshFollowedPriority'] == true);
    final int watermark = _profile.followedHomeWatermarkId;
    final Set<String> acked = _profile.acknowledgedFollowedHomeIds;
    final List<Map<String, dynamic>> freshFollowed = <Map<String, dynamic>>[];

    if (_profile.hasRefreshedFollowedHome) {
      // After refresh: ONLY promote brand-new followed-shop reels/posts posted
      // after the user's last refresh watermark and not already acknowledged.
      for (final item in nonLocal) {
        final idStr = (item['id'] ?? item['serverId'] ?? '').toString().trim();
        if (idStr.isNotEmpty && acked.contains(idStr)) continue;
        final nid = _extractNumericReelId(item);
        final bool isNewAfterWatermark = nid > watermark;
        if ((item['isFreshFollowedPriority'] == true ||
                isFromFollowedShop(item)) &&
            isNewAfterWatermark) {
          freshFollowed.add(item);
        }
      }
    } else if (hasServerPriorityFlags) {
      // Initial Home load before first refresh: trust server-identified fresh
      // followed-shop posts/reels (excluding any already acknowledged IDs).
      for (final item in nonLocal) {
        final idStr = (item['id'] ?? item['serverId'] ?? '').toString().trim();
        if (idStr.isNotEmpty && acked.contains(idStr)) continue;
        if (item['isFreshFollowedPriority'] == true) {
          freshFollowed.add(item);
        }
      }
    } else {
      // Cached/offline initial Home load before first refresh: mirror backend
      // rule (promote ONLY the single latest unacknowledged followed-shop post/reel one time).
      final followedCandidates = nonLocal.where((item) {
        final idStr = (item['id'] ?? item['serverId'] ?? '').toString().trim();
        if (idStr.isNotEmpty && acked.contains(idStr)) return false;
        return isFromFollowedShop(item);
      }).toList();

      if (followedCandidates.isNotEmpty) {
        followedCandidates.sort((a, b) {
          final cCmp = _extractCreatedMs(b).compareTo(_extractCreatedMs(a));
          if (cCmp != 0) return cCmp;
          return _extractNumericReelId(b).compareTo(_extractNumericReelId(a));
        });
        freshFollowed.add(followedCandidates.first);
      }
    }

    if (freshFollowed.isEmpty) {
      return rankedItems;
    }

    freshFollowed.sort((a, b) {
      final cCmp = _extractCreatedMs(b).compareTo(_extractCreatedMs(a));
      if (cCmp != 0) return cCmp;
      return _extractNumericReelId(b).compareTo(_extractNumericReelId(a));
    });

    final freshIds = <String>{};
    for (final item in freshFollowed) {
      item['isFreshFollowedPriority'] = true;
      final idStr = (item['id'] ?? item['serverId'] ?? '').toString().trim();
      if (idStr.isNotEmpty) {
        freshIds.add(idStr);
      }
      final nid = _extractNumericReelId(item);
      if (nid > _profile.latestObservedFollowedReelId) {
        _profile.latestObservedFollowedReelId = nid;
      }
    }

    if (recordAsPromoted) {
      _profile.promotedFreshFollowedIds.addAll(freshIds);
    }

    final remaining = nonLocal.where((item) {
      final idStr = (item['id'] ?? item['serverId'] ?? '').toString().trim();
      if (idStr.isNotEmpty) return !freshIds.contains(idStr);
      return !freshFollowed.contains(item);
    }).toList();

    return <Map<String, dynamic>>[
      ...localUploads,
      ...freshFollowed,
      ...remaining,
    ];
  }

  /// Marks a reel as seen (impression) without inflating positive watch score.
  void markReelSeen(Map<String, dynamic> reel) {
    final id = (reel['id'] ?? reel['serverId'] ?? '').toString().trim();
    if (id.isEmpty) return;
    _seenReelIds.remove(id);
    _seenReelIds.add(id);
    _impressionCounts[id] = (_impressionCounts[id] ?? 0) + 1;
    _persistSignals();
    if (networkSyncEnabled) {
      unawaited(_syncInteractionEventToBackend(reel, type: 'impression'));
    }
  }

  /// Record that the user watched a reel, including optional watch duration in ms
  /// and whether the video played to completion.
  void recordReelWatch(
    Map<String, dynamic> reel, {
    int watchTimeMs = 0,
    bool isCompleted = false,
  }) {
    final id = (reel['id'] ?? reel['serverId'] ?? '').toString().trim();
    if (id.isNotEmpty) {
      _seenReelIds.remove(id);
      _seenReelIds.add(id);
      _impressionCounts[id] = (_impressionCounts[id] ?? 0) + 1;
    }
    final shop = normalizeKey(
      (reel['restaurantName'] ?? reel['username'] ?? '').toString(),
    );
    final shopCompact = normalizeCompact(shop);
    if (shop.isNotEmpty) {
      _watchedShopCounts[shop] = (_watchedShopCounts[shop] ?? 0) + 1;
      if (watchTimeMs > 0) {
        _shopWatchTimeMs[shop] = (_shopWatchTimeMs[shop] ?? 0) + watchTimeMs;
        if (shopCompact.isNotEmpty && shopCompact != shop) {
          _shopWatchTimeMs[shopCompact] =
              (_shopWatchTimeMs[shopCompact] ?? 0) + watchTimeMs;
        }
      }
    }
    if (isCompleted) {
      if (id.isNotEmpty) {
        _completedReelIds.add(id);
        _skippedReelIds.remove(id);
      }
      if (shop.isNotEmpty) {
        _completedShopCounts[shop] = (_completedShopCounts[shop] ?? 0) + 1;
      }
    } else if (watchTimeMs >= 3000 && id.isNotEmpty) {
      _skippedReelIds.remove(id);
    }

    final double catBoost = isCompleted
        ? 3.0
        : (watchTimeMs >= 8000 ? 2.5 : (watchTimeMs >= 3000 ? 1.5 : 1.0));
    final category = normalizeKey(
      (reel['category'] ?? reel['dealCategory'] ?? '').toString(),
    );
    if (category.isNotEmpty) {
      _interestedCategories.add(category);
      _bumpCategoryWeight(category, catBoost);
    }
    _extractKeywordsFromCaption(
      (reel['caption'] ?? reel['dealTitle'] ?? '').toString(),
      weight: catBoost,
    );
    _persistSignals();

    if (networkSyncEnabled) {
      unawaited(
        _syncInteractionEventToBackend(
          reel,
          type: isCompleted ? 'complete' : 'watch',
          watchTimeMs: watchTimeMs,
          isCompleted: isCompleted,
        ),
      );
    }
  }

  /// Record that the user finished watching a video reel (100% completion / loop).
  void recordVideoCompleted(
    Map<String, dynamic> reel, {
    int watchTimeMs = 0,
  }) {
    recordReelWatch(
      reel,
      watchTimeMs: watchTimeMs > 0 ? watchTimeMs : 5000,
      isCompleted: true,
    );
    signalsChangedNotifier.value++;
  }

  /// Record that the user quickly skipped past a reel (< 2 seconds) without
  /// engaging, acting as a negative personalization signal.
  void recordReelSkip(
    Map<String, dynamic> reel, {
    int watchTimeMs = 0,
  }) {
    final id = (reel['id'] ?? reel['serverId'] ?? '').toString().trim();
    if (id.isNotEmpty) {
      _seenReelIds.remove(id);
      _seenReelIds.add(id);
      // Do not mark as skipped if the user already liked or completed this reel
      if (_completedReelIds.contains(id) || reel['isLiked'] == true) {
        return;
      }
      _skippedReelIds.add(id);
    }
    final shop = normalizeKey(
      (reel['restaurantName'] ?? reel['username'] ?? '').toString(),
    );
    if (shop.isNotEmpty && !_followedShops.contains(shop)) {
      _skippedShopCounts[shop] = (_skippedShopCounts[shop] ?? 0) + 1;
    }
    final category = normalizeKey(
      (reel['category'] ?? reel['dealCategory'] ?? '').toString(),
    );
    if (category.isNotEmpty && _categoryWeights.containsKey(category)) {
      final updated = (_categoryWeights[category]! - 0.5).clamp(0.0, 50.0);
      if (updated <= 0.2) {
        _categoryWeights.remove(category);
        _interestedCategories.remove(category);
      } else {
        _categoryWeights[category] = updated;
      }
    }
    _persistSignals();
    if (networkSyncEnabled) {
      unawaited(
        _syncInteractionEventToBackend(
          reel,
          type: 'skip',
          watchTimeMs: watchTimeMs,
          isSkipped: true,
        ),
      );
    }
  }

  /// Record a user interaction (like, unlike, share, save, comment, or deal claim).
  void recordReelInteraction(
    Map<String, dynamic> reel, {
    bool isLiked = true,
    bool? isSaved,
    bool isShared = false,
    bool isCommented = false,
    bool isDealClaimed = false,
    int weight = 2,
  }) {
    final id = (reel['id'] ?? reel['serverId'] ?? '').toString().trim();
    final shop = normalizeKey(
      (reel['restaurantName'] ?? reel['username'] ?? '').toString(),
    );

    if (shop.isNotEmpty) {
      if (isShared) {
        _sharedShopCounts[shop] = (_sharedShopCounts[shop] ?? 0) + 1;
      }
      if (isSaved != null) {
        if (isSaved) {
          _savedShopCounts[shop] = (_savedShopCounts[shop] ?? 0) + 1;
        } else {
          final cur = _savedShopCounts[shop] ?? 0;
          if (cur <= 1) {
            _savedShopCounts.remove(shop);
          } else {
            _savedShopCounts[shop] = cur - 1;
          }
        }
      }
      if (isCommented || isDealClaimed) {
        _savedShopCounts[shop] = (_savedShopCounts[shop] ?? 0) + 1;
      }

      if (!isShared && isSaved == null && !isCommented && !isDealClaimed) {
        if (isLiked) {
          _likedShopCounts[shop] = (_likedShopCounts[shop] ?? 0) + weight;
        } else {
          final current = _likedShopCounts[shop] ?? 0;
          if (current <= weight) {
            _likedShopCounts.remove(shop);
          } else {
            _likedShopCounts[shop] = current - weight;
          }
        }
      } else if (isLiked &&
          !isShared &&
          isSaved != false &&
          (reel['isLiked'] == true)) {
        _likedShopCounts[shop] = (_likedShopCounts[shop] ?? 0) + 1;
      }
    }

    final bool isPositive = isLiked ||
        isShared ||
        (isSaved == true) ||
        isCommented ||
        isDealClaimed;

    if (isPositive) {
      if (id.isNotEmpty) {
        _skippedReelIds.remove(id);
      }
      final category = normalizeKey(
        (reel['category'] ?? reel['dealCategory'] ?? '').toString(),
      );
      final double boost = isDealClaimed
          ? 4.0
          : (isShared ? 3.5 : (isSaved == true ? 3.0 : weight.toDouble()));
      if (category.isNotEmpty) {
        _interestedCategories.add(category);
        _bumpCategoryWeight(category, boost);
      }
      _extractKeywordsFromCaption(
        (reel['caption'] ?? reel['dealTitle'] ?? '').toString(),
        weight: boost,
      );
    }

    _persistSignals();
    signalsChangedNotifier.value++;

    if (networkSyncEnabled) {
      String actionType = isLiked ? 'like' : 'unlike';
      if (isShared) actionType = 'share';
      if (isSaved != null) actionType = isSaved ? 'save' : 'unsave';
      if (isCommented) actionType = 'comment';
      if (isDealClaimed) actionType = 'deal_claim';

      unawaited(
        _syncInteractionEventToBackend(
          reel,
          type: actionType,
          isLiked: (!isShared && isSaved == null && !isCommented && !isDealClaimed)
              ? isLiked
              : null,
          isSaved: isSaved,
          isShared: isShared,
          isCommented: isCommented,
          isDealClaimed: isDealClaimed,
        ),
      );
    }
  }

  void _bumpCategoryWeight(String category, double delta) {
    final clean = normalizeKey(category);
    if (clean.isEmpty) return;
    _categoryWeights[clean] =
        ((_categoryWeights[clean] ?? 0.0) + delta).clamp(0.0, 60.0);
  }

  void _extractKeywordsFromCaption(String text, {double weight = 1.5}) {
    if (text.isEmpty) return;
    final hashtagMatches = RegExp(r'#([a-zA-Z0-9_]{3,})').allMatches(text);
    for (final m in hashtagMatches) {
      final tag = normalizeKey(m.group(1));
      if (tag.isNotEmpty) {
        _interestedCategories.add(tag);
        _bumpCategoryWeight(tag, weight);
      }
    }
    const commonCategories = [
      'food',
      'burger',
      'pizza',
      'cafe',
      'coffee',
      'fashion',
      'salon',
      'beauty',
      'fitness',
      'gym',
      'electronics',
      'grocery',
      'bakery',
      'dessert',
      'restaurant',
      'clothing',
      'jewelry',
      'spa',
      'biryani',
      'chicken',
      'pasta',
      'sushi',
      'tacos',
      'drinks',
    ];
    final lower = text.toLowerCase();
    for (final kw in commonCategories) {
      if (lower.contains(kw)) {
        _interestedCategories.add(kw);
        _bumpCategoryWeight(kw, weight);
      }
    }
    if (_interestedCategories.length > 45) {
      final list = _interestedCategories.toList();
      _interestedCategories
        ..clear()
        ..addAll(list.sublist(list.length - 45));
    }
  }

  Future<void> _syncInteractionEventToBackend(
    Map<String, dynamic> reel, {
    required String type,
    int watchTimeMs = 0,
    bool? isLiked,
    bool? isSaved,
    bool isCompleted = false,
    bool isSkipped = false,
    bool isShared = false,
    bool isCommented = false,
    bool isDealClaimed = false,
  }) async {
    try {
      final rawId = reel['serverId'] ?? reel['id'];
      final int? reelId =
          rawId is int ? rawId : int.tryParse((rawId ?? '').toString().trim());
      if (reelId == null || reelId <= 0) return;

      final prefs = await SharedPreferences.getInstance();
      final token =
          prefs.getString('jwtToken') ?? prefs.getString('auth_token');
      final userId = _activeUserId ??
          prefs.getString('userId') ??
          prefs.getInt('userId')?.toString();
      final username = _activeUsername ??
          prefs.getString('userName') ??
          prefs.getString('username') ??
          '';
      final email = _activeUserEmail ??
          prefs.getString('userEmail') ??
          prefs.getString('email') ??
          '';

      final shopUsername =
          (reel['restaurantName'] ?? reel['username'] ?? '').toString().trim();
      final category =
          (reel['category'] ?? reel['dealCategory'] ?? '').toString().trim();

      await http
          .post(
            Uri.parse('${ApiConfig.baseUrl}/user/reels/interactions'),
            headers: {
              'Content-Type': 'application/json',
              if (token != null && token.isNotEmpty)
                'Authorization': 'Bearer $token',
            },
            body: jsonEncode({
              'userKey': _activeUserKey,
              if (userId != null && userId.isNotEmpty) 'userId': userId,
              if (username.isNotEmpty) 'username': username,
              if (email.isNotEmpty) 'email': email,
              'reelId': reelId,
              'type': type,
              'shopUsername': shopUsername,
              'category': category,
              'watchTimeMs': watchTimeMs,
              if (isLiked != null) 'isLiked': isLiked,
              if (isSaved != null) 'isSaved': isSaved,
              'isCompleted': isCompleted,
              'isSkipped': isSkipped,
              'isShared': isShared,
              'isCommented': isCommented,
              'isDealClaimed': isDealClaimed,
            }),
          )
          .timeout(const Duration(seconds: 4));
    } catch (_) {}
  }

  /// Pulls the authenticated user's persisted interaction history from the backend
  /// and merges it into the current user's profile.
  Future<void> fetchUserInteractionsFromBackend() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final token =
          prefs.getString('jwtToken') ?? prefs.getString('auth_token');
      final userId = _activeUserId ??
          prefs.getString('userId') ??
          prefs.getInt('userId')?.toString();
      final username = _activeUsername ??
          prefs.getString('userName') ??
          prefs.getString('username') ??
          '';
      final email = _activeUserEmail ??
          prefs.getString('userEmail') ??
          prefs.getString('email') ??
          '';

      if ((userId == null || userId.isEmpty) &&
          username.isEmpty &&
          email.isEmpty &&
          (token == null || token.isEmpty)) {
        return;
      }

      final uri = Uri.parse('${ApiConfig.baseUrl}/user/reels/interactions')
          .replace(queryParameters: {
        'userKey': _activeUserKey,
        if (userId != null && userId.isNotEmpty) 'userId': userId,
        if (username.isNotEmpty) 'username': username,
        if (email.isNotEmpty) 'email': email,
      });

      final response = await http.get(
        uri,
        headers: {
          if (token != null && token.isNotEmpty)
            'Authorization': 'Bearer $token',
        },
      ).timeout(const Duration(seconds: 5));

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        final rows = decoded is Map ? decoded['interactions'] : null;
        if (rows is List && rows.isNotEmpty) {
          for (final item in rows) {
            if (item is! Map) continue;
            final rid = (item['reelId'] ?? '').toString().trim();
            final shop = normalizeKey(item['shopUsername']?.toString());
            final cat = normalizeKey(item['category']?.toString());
            final liked = item['liked'] == 1 || item['liked'] == true;
            final saved = item['saved'] == 1 || item['saved'] == true;
            final sharedCnt = _parseMetric(item['sharedCount']);
            final watchMs = _parseMetric(item['watchTimeMs']);
            final completedCnt = _parseMetric(item['completedCount']);
            final skipCnt = _parseMetric(item['skipCount']);

            if (liked && shop.isNotEmpty) {
              _likedShopCounts[shop] = math.max(_likedShopCounts[shop] ?? 0, 2);
            }
            if (saved && shop.isNotEmpty) {
              _savedShopCounts[shop] = math.max(_savedShopCounts[shop] ?? 0, 1);
            }
            if (sharedCnt > 0 && shop.isNotEmpty) {
              _sharedShopCounts[shop] =
                  math.max(_sharedShopCounts[shop] ?? 0, sharedCnt);
            }
            if (watchMs > 0 && shop.isNotEmpty) {
              _watchedShopCounts[shop] =
                  math.max(_watchedShopCounts[shop] ?? 0, 1);
              _shopWatchTimeMs[shop] =
                  math.max(_shopWatchTimeMs[shop] ?? 0, watchMs);
            }
            if (completedCnt > 0) {
              if (rid.isNotEmpty) _completedReelIds.add(rid);
              if (shop.isNotEmpty) {
                _completedShopCounts[shop] =
                    math.max(_completedShopCounts[shop] ?? 0, completedCnt);
              }
            }
            if (skipCnt > 0 && !liked && !saved && completedCnt == 0) {
              if (rid.isNotEmpty) _skippedReelIds.add(rid);
              if (shop.isNotEmpty) {
                _skippedShopCounts[shop] =
                    math.max(_skippedShopCounts[shop] ?? 0, skipCnt);
              }
            }
            if (cat.isNotEmpty && (liked || saved || completedCnt > 0 || watchMs >= 4000)) {
              _interestedCategories.add(cat);
              _bumpCategoryWeight(cat, 2.0);
            }
            if (rid.isNotEmpty && (watchMs >= 2000 || completedCnt > 0 || liked)) {
              if (!_seenReelIds.contains(rid)) {
                _seenReelIds.add(rid);
              }
            }
          }
          await _persistSignals();
          signalsChangedNotifier.value++;
        }
      }
    } catch (_) {}
  }

  /// Clears all state for testing.
  void clearAllForTest() {
    _profilesByUserKey.clear();
    _loadedProfileKeys.clear();
    _activeUserKey = 'default_user';
    _activeUserId = null;
    _activeUsername = null;
    _activeUserEmail = null;
    _locationPermissionGranted = false;
    _userLat = null;
    _userLng = null;
    _userCity = '';
    networkSyncEnabled = false;
    weights = const ReelRankingWeights();
    maxVideoCacheStorageBytes = 150 * 1024 * 1024;
    minValidVideoFileBytes = 1024;
    maxDownloadRetries = 3;
    _cacheAccessSequence = 0;
    metrics.reset();
  }

  /// Builds query parameters for `/api/user/reels` server-side ranking & pagination.
  Map<String, String> buildFeedQueryParameters({
    required int limit,
    required int offset,
    String? cursor,
    String? viewerId,
    String? viewerUsername,
    String? viewerEmail,
    bool isRefresh = false,
    bool prioritizeFollowedFresh = true,
  }) {
    final effectiveViewerId = viewerId ?? _activeUserId;
    final effectiveViewerUsername = viewerUsername ?? _activeUsername;
    final effectiveViewerEmail = viewerEmail ?? _activeUserEmail;
    final effectiveCursor = cursor ??
        ((!isRefresh && offset > 0) ? _profile.nextCursor : null);

    final params = <String, String>{
      'smartFeed': 'true',
      'excludeExpiredDeals': 'true',
      'limit': limit.toString(),
      'offset': offset.toString(),
      if (effectiveCursor != null && effectiveCursor.trim().isNotEmpty)
        'cursor': effectiveCursor.trim(),
      'locationGranted': _locationPermissionGranted ? 'true' : 'false',
      'userKey': _activeUserKey,
      'sessionSeed': _profile.refreshGeneration.toString(),
      if (isRefresh) 'refresh': 'true',
      if (isRefresh && _profile.lastRefreshTopIds.isNotEmpty)
        'excludeTopIds': _profile.lastRefreshTopIds.join(','),
      if (prioritizeFollowedFresh) ...{
        'prioritizeFollowedFresh': 'true',
        'followedHomeRefreshed':
            _profile.hasRefreshedFollowedHome ? 'true' : 'false',
        'followedWatermarkId': _profile.followedHomeWatermarkId.toString(),
      },
    };
    if (prioritizeFollowedFresh &&
        _profile.acknowledgedFollowedHomeIds.isNotEmpty) {
      final ackedList = _profile.acknowledgedFollowedHomeIds.toList();
      final recentAcked = ackedList.length > 100
          ? ackedList.sublist(ackedList.length - 100)
          : ackedList;
      params['ackedFollowedIds'] = recentAcked.join(',');
    }
    if (effectiveViewerId != null && effectiveViewerId.trim().isNotEmpty) {
      params['viewerId'] = effectiveViewerId.trim();
    }
    if (effectiveViewerUsername != null &&
        effectiveViewerUsername.trim().isNotEmpty) {
      params['viewerUsername'] = effectiveViewerUsername.trim();
    }
    if (effectiveViewerEmail != null &&
        effectiveViewerEmail.trim().isNotEmpty) {
      params['viewerEmail'] = effectiveViewerEmail.trim();
    }
    if (_locationPermissionGranted) {
      if (_userLat != null && !_userLat!.isNaN) {
        params['lat'] = _userLat!.toStringAsFixed(6);
      }
      if (_userLng != null && !_userLng!.isNaN) {
        params['lng'] = _userLng!.toStringAsFixed(6);
      }
      if (_userCity.trim().isNotEmpty) {
        params['city'] = _userCity.trim();
      }
    }
    if (_followedShops.isNotEmpty) {
      params['followedShops'] = _followedShops.take(60).join(',');
    }
    if (_likedShopCounts.isNotEmpty) {
      params['likedShops'] = _likedShopCounts.keys.take(40).join(',');
    }
    if (_watchedShopCounts.isNotEmpty) {
      params['watchedShops'] = _watchedShopCounts.keys.take(40).join(',');
    }
    if (_completedShopCounts.isNotEmpty) {
      params['completedShops'] = _completedShopCounts.keys.take(40).join(',');
    }
    if (_skippedShopCounts.isNotEmpty) {
      params['skippedShops'] = _skippedShopCounts.keys.take(40).join(',');
    }
    if (_sharedShopCounts.isNotEmpty) {
      params['sharedShops'] = _sharedShopCounts.keys.take(40).join(',');
    }
    if (_savedShopCounts.isNotEmpty) {
      params['savedShops'] = _savedShopCounts.keys.take(40).join(',');
    }
    if (_skippedReelIds.isNotEmpty) {
      params['skippedReelIds'] = _skippedReelIds.take(60).join(',');
    }
    if (_completedReelIds.isNotEmpty) {
      params['completedReelIds'] = _completedReelIds.take(60).join(',');
    }
    if (_interestedCategories.isNotEmpty) {
      params['categories'] = _interestedCategories.take(30).join(',');
    }
    if (_seenReelIds.isNotEmpty) {
      final recentSeen = _seenReelIds.length > 80
          ? _seenReelIds.sublist(_seenReelIds.length - 80)
          : _seenReelIds;
      params['seenReelIds'] = recentSeen.join(',');
    }
    return params;
  }

  /// Haversine distance in kilometers between two lat/lng points.
  static double calculateDistanceKm(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    const double earthRadiusKm = 6371.0;
    final double dLat = _degToRad(lat2 - lat1);
    final double dLon = _degToRad(lon2 - lon1);
    final double a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_degToRad(lat1)) *
            math.cos(_degToRad(lat2)) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    final double c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return earthRadiusKm * c;
  }

  static double _degToRad(double deg) => deg * (math.pi / 180.0);

  /// Checks whether a deal expiry string represents a past (expired) date.
  static bool isDealExpiryPast(String? rawExpiry, {DateTime? now}) {
    if (rawExpiry == null) return false;
    final clean = rawExpiry.trim();
    if (clean.isEmpty) return false;
    final referenceNow = now ?? DateTime.now();

    DateTime? parsed = DateTime.tryParse(clean);
    if (parsed == null) {
      final m = RegExp(
        r'^(\d{1,2})[\/\-](\d{1,2})[\/\-](\d{4})(?:\s+(\d{1,2}):(\d{2})\s*(AM|PM)?)?',
        caseSensitive: false,
      ).firstMatch(clean);
      if (m != null) {
        final d = int.tryParse(m.group(1)!) ?? 1;
        final mo = int.tryParse(m.group(2)!) ?? 1;
        final y = int.tryParse(m.group(3)!) ?? referenceNow.year;
        int hr = m.group(4) != null ? (int.tryParse(m.group(4)!) ?? 23) : 23;
        final mn = m.group(5) != null ? (int.tryParse(m.group(5)!) ?? 59) : 59;
        final ampm = (m.group(6) ?? '').toUpperCase();
        if (ampm == 'PM' && hr < 12) hr += 12;
        if (ampm == 'AM' && hr == 12) hr = 0;
        parsed = DateTime(y, mo, d, hr, mn, 59);
      }
    }
    if (parsed == null) return false;
    return referenceNow.isAfter(parsed);
  }

  /// Checks if a reel is eligible to be shown in the customer feed:
  /// - Excludes deleted/archived/rejected reels
  /// - Excludes suspended/deactivated/banned shops
  /// - Excludes unpublished/removed/unavailable content
  /// - Excludes expired deals (or strips expired deal metadata when requested)
  static bool isReelEligibleAndSanitize(
    Map<String, dynamic> reel, {
    bool excludeReelIfDealExpired = true,
    Set<String>? deletedIds,
    Set<String>? suspendedShopNames,
    DateTime? now,
  }) {
    final idStr = (reel['id'] ?? reel['serverId'] ?? '').toString().trim();
    if (deletedIds != null && idStr.isNotEmpty && deletedIds.contains(idStr)) {
      return false;
    }
    if (reel['isDeleted'] == true || reel['deleted'] == true) {
      return false;
    }

    final status = (reel['status'] ?? '').toString().trim().toLowerCase();
    final shopStatus =
        (reel['shopStatus'] ?? reel['userStatus'] ?? reel['accountStatus'] ?? '')
            .toString()
            .trim()
            .toLowerCase();
    if (status == 'removed' ||
        status == 'suspended' ||
        status == 'deactivated' ||
        status == 'deleted' ||
        status == 'archived' ||
        status == 'rejected' ||
        status == 'draft' ||
        status == 'unpublished_by_admin' ||
        status == 'unpublished_by_shop' ||
        shopStatus == 'suspended' ||
        shopStatus == 'deactivated' ||
        shopStatus == 'banned' ||
        shopStatus == 'deleted') {
      return false;
    }

    if (reel['isSuspended'] == true ||
        reel['shopSuspended'] == true ||
        reel['isActive'] == false) {
      return false;
    }

    if (suspendedShopNames != null && suspendedShopNames.isNotEmpty) {
      final shopKey = normalizeKey(
        (reel['restaurantName'] ?? reel['username'] ?? '').toString(),
      );
      final shopCompact = normalizeCompact(shopKey);
      if ((shopKey.isNotEmpty && suspendedShopNames.contains(shopKey)) ||
          (shopCompact.isNotEmpty &&
              suspendedShopNames.contains(shopCompact))) {
        return false;
      }
    }

    if (reel.containsKey('isPublished') &&
        (reel['isPublished'] == false || reel['isPublished'] == 0)) {
      return false;
    }
    if (reel.containsKey('adminPublished') &&
        (reel['adminPublished'] == false || reel['adminPublished'] == 0)) {
      return false;
    }
    if (reel.containsKey('shopPublished') &&
        (reel['shopPublished'] == false || reel['shopPublished'] == 0)) {
      return false;
    }

    final videoUrl = (reel['videoUrl'] ??
            reel['url'] ??
            reel['mediaUrl'] ??
            reel['localVideoPath'] ??
            '')
        .toString()
        .trim();
    final imageUrl = (reel['imageUrl'] ??
            reel['productImage'] ??
            reel['dealImage'] ??
            reel['localImagePath'] ??
            '')
        .toString()
        .trim();
    if (videoUrl.isEmpty && imageUrl.isEmpty) {
      return false;
    }

    // Check deal expiration
    String expiryStr = (reel['dealExpiryDateTime'] ??
            reel['dealExpiry'] ??
            reel['expiryDate'] ??
            '')
        .toString()
        .trim();

    final caption = (reel['caption'] ?? '').toString();
    if (expiryStr.isEmpty && caption.contains('||DEAL_DATA:')) {
      try {
        final jsonPart =
            caption.split('||DEAL_DATA:')[1].split('||')[0].trim();
        final dealMap = jsonDecode(jsonPart);
        if (dealMap is Map) {
          expiryStr = (dealMap['dealExpiryDateTime'] ??
                  dealMap['dealExpiry'] ??
                  dealMap['expiryDate'] ??
                  '')
              .toString()
              .trim();
        }
      } catch (_) {}
    }

    if (expiryStr.isNotEmpty && isDealExpiryPast(expiryStr, now: now)) {
      if (excludeReelIfDealExpired) {
        return false;
      }
      // Strip expired deal fields
      reel['hasDeal'] = false;
      reel['dealTitle'] = '';
      reel['dealSubtitle'] = '';
      reel['dealDiscount'] = '';
      if (caption.contains('||DEAL_DATA:')) {
        reel['caption'] = caption.split('||DEAL_DATA:')[0].trim();
      }
    }

    return true;
  }

  static int _parseMetric(dynamic value) {
    if (value == null) return 0;
    if (value is num) return value.toInt();
    final str = value.toString().trim().toUpperCase();
    if (str.isEmpty) return 0;
    if (str.endsWith('M')) {
      final n = double.tryParse(str.substring(0, str.length - 1)) ?? 0;
      return (n * 1000000).round();
    }
    if (str.endsWith('K')) {
      final n = double.tryParse(str.substring(0, str.length - 1)) ?? 0;
      return (n * 1000).round();
    }
    return int.tryParse(str.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
  }

  /// Ranks, deduplicates, and interleaves a list of reels/posts according to the
  /// 6-tier personalized specification:
  /// 1. Followed shop + nearby shop
  /// 2. Followed shop
  /// 3. Nearby shop
  /// 4. Personalized reels (likes, watch time, completions, shares, saves, category)
  /// 5. Trending reels (popular recent content, also cold-start priority)
  /// 6. New shop discovery
  List<Map<String, dynamic>> rankAndInterleaveReels(
    List<Map<String, dynamic>> rawReels, {
    Set<String>? extraFollowedShops,
    Set<String>? deletedIds,
    Set<String>? suspendedShopNames,
    bool excludeExpiredDealReels = true,
    DateTime? now,
  }) {
    final referenceNow = now ?? DateTime.now();
    final effectiveFollowed = <String>{..._followedShops};
    if (extraFollowedShops != null) {
      for (final s in extraFollowedShops) {
        final k = normalizeKey(s);
        final c = normalizeCompact(s);
        if (k.isNotEmpty) effectiveFollowed.add(k);
        if (c.isNotEmpty) effectiveFollowed.add(c);
      }
    }

    final bool coldStart = effectiveFollowed.isEmpty && isColdStartUser;

    // 1. Filter out invalid, deleted, suspended, unavailable, or expired-deal reels & deduplicate
    final deduped = <Map<String, dynamic>>[];
    final seenIdsInBatch = <String>{};
    final seenMediaSigs = <String>{};

    for (final original in rawReels) {
      final r = Map<String, dynamic>.from(original);
      if (!isReelEligibleAndSanitize(
        r,
        excludeReelIfDealExpired: excludeExpiredDealReels,
        deletedIds: deletedIds,
        suspendedShopNames: suspendedShopNames,
        now: referenceNow,
      )) {
        continue;
      }

      final idStr = (r['id'] ?? '').toString().trim();
      final shopStr = normalizeCompact(
          (r['restaurantName'] ?? r['username'] ?? '').toString());
      final mediaUrl = (r['videoUrl'] ??
              r['url'] ??
              r['mediaUrl'] ??
              r['imageUrl'] ??
              '')
          .toString()
          .trim();
      final mediaSig = '$shopStr|$mediaUrl';

      if (idStr.isNotEmpty && seenIdsInBatch.contains(idStr)) continue;
      if (mediaUrl.isNotEmpty && seenMediaSigs.contains(mediaSig)) continue;

      if (idStr.isNotEmpty) seenIdsInBatch.add(idStr);
      if (mediaUrl.isNotEmpty) seenMediaSigs.add(mediaSig);
      deduped.add(r);
    }

    if (deduped.isEmpty) return [];

    // Count reels per shop to help detect new shops
    final reelCountByShop = <String, int>{};
    for (final r in deduped) {
      final k = normalizeCompact(
          (r['restaurantName'] ?? r['username'] ?? '').toString());
      if (k.isNotEmpty) {
        reelCountByShop[k] = (reelCountByShop[k] ?? 0) + 1;
      }
    }

    final seenSet = _seenReelIds.toSet();
    final hasUserCoords =
        _locationPermissionGranted && _userLat != null && _userLng != null;
    final activeCity =
        _locationPermissionGranted ? normalizeKey(_userCity) : '';
    final creatorSeenCountInScoring = <String, int>{};

    // 2. Score & classify each reel into Tiers 1..6
    for (final r in deduped) {
      final idStr = (r['id'] ?? '').toString().trim();
      final shopName =
          (r['restaurantName'] ?? r['username'] ?? '').toString();
      final shopKey = normalizeKey(shopName);
      final shopCompact = normalizeCompact(shopName);

      final isFollowed = (r['isFollowedShop'] == true) ||
          effectiveFollowed.contains(shopKey) ||
          effectiveFollowed.contains(shopCompact);

      double? distanceKm;
      if (_locationPermissionGranted && r['distanceKm'] is num) {
        distanceKm = (r['distanceKm'] as num).toDouble();
      } else if (hasUserCoords) {
        final sLat = _toDouble(r['shopLatitude'] ?? r['latitude'] ?? r['lat']);
        final sLng =
            _toDouble(r['shopLongitude'] ?? r['longitude'] ?? r['lng']);
        if (sLat != null && sLng != null) {
          distanceKm = calculateDistanceKm(_userLat!, _userLng!, sLat, sLng);
        }
      }

      bool isCityMatch = false;
      if (_locationPermissionGranted && activeCity.length >= 2) {
        final locHaystack =
            '${r['shopLocation'] ?? ''} ${r['location'] ?? ''} ${r['address'] ?? ''} ${r['city'] ?? ''} ${r['caption'] ?? ''}'
                .toLowerCase();
        isCityMatch = locHaystack.contains(activeCity);
      }

      final isNearby = _locationPermissionGranted &&
          ((r['isNearbyShop'] == true) ||
              (distanceKm != null && distanceKm <= nearbyRadiusKm) ||
              isCityMatch);

      final likedCount =
          (_likedShopCounts[shopKey] ?? 0) + (_likedShopCounts[shopCompact] ?? 0);
      final watchedCount = (_watchedShopCounts[shopKey] ?? 0) +
          (_watchedShopCounts[shopCompact] ?? 0);
      final watchTimeMs = (_shopWatchTimeMs[shopKey] ?? 0) +
          (_shopWatchTimeMs[shopCompact] ?? 0);
      final completedCount = (_completedShopCounts[shopKey] ?? 0) +
          (_completedShopCounts[shopCompact] ?? 0);
      final skippedCount = (_skippedShopCounts[shopKey] ?? 0) +
          (_skippedShopCounts[shopCompact] ?? 0);
      final sharedCount = (_sharedShopCounts[shopKey] ?? 0) +
          (_sharedShopCounts[shopCompact] ?? 0);
      final savedCount = (_savedShopCounts[shopKey] ?? 0) +
          (_savedShopCounts[shopCompact] ?? 0);
      final isReelLikedByViewer = r['isLiked'] == true;
      final isReelCompleted =
          idStr.isNotEmpty && _completedReelIds.contains(idStr);
      final isReelSkipped = idStr.isNotEmpty && _skippedReelIds.contains(idStr);

      final contentHaystack =
          '${r['category'] ?? ''} ${r['dealCategory'] ?? ''} ${r['caption'] ?? ''} ${r['dealTitle'] ?? ''}'
              .toLowerCase();
      bool hasCategoryMatch = false;
      double matchedCategoryWeight = 0.0;
      for (final cat in _interestedCategories) {
        if (cat.length >= 3 && contentHaystack.contains(cat)) {
          hasCategoryMatch = true;
          matchedCategoryWeight += (_categoryWeights[cat] ?? 2.0);
        }
      }

      final isPersonalized = (r['recommendationCategory'] == 'personalized') ||
          likedCount > 0 ||
          watchedCount > 0 ||
          watchTimeMs >= 3000 ||
          completedCount > 0 ||
          sharedCount > 0 ||
          savedCount > 0 ||
          isReelLikedByViewer ||
          hasCategoryMatch;

      final likesNum = _parseMetric(r['likes']);
      final commentsNum = _parseMetric(r['comments']);
      final sharesNum = _parseMetric(r['shares']);
      final swipesNum = _parseMetric(r['swipesCount'] ?? r['swipes']);
      final viewsNum = _parseMetric(r['views']);

      final engagementScore = likesNum * 4.0 +
          commentsNum * 6.0 +
          sharesNum * 8.0 +
          swipesNum * 3.0 +
          math.min(viewsNum * 0.2, 100.0);

      final isTrending = engagementScore >= 15.0 ||
          likesNum >= 3 ||
          swipesNum >= 5 ||
          viewsNum >= 100;

      final explicitNewShop =
          (r['isNewShop'] == true) || (r['isNew'] == true);
      bool isNewShop = explicitNewShop ||
          ((reelCountByShop[shopCompact] ?? 0) <= 2 && !isTrending);
      final shopCreatedRaw = (r['shopCreatedAt'] ?? '').toString();
      if (shopCreatedRaw.isNotEmpty) {
        final createdDt = DateTime.tryParse(shopCreatedRaw);
        if (createdDt != null &&
            referenceNow.difference(createdDt).inDays <= 7) {
          isNewShop = true;
        }
      }

      ReelPriorityTier tier;
      if (isFollowed && isNearby) {
        tier = ReelPriorityTier.followedNearby; // Tier 1
      } else if (isFollowed) {
        tier = ReelPriorityTier.followed; // Tier 2
      } else if (isNearby) {
        tier = ReelPriorityTier.nearby; // Tier 3
      } else if (isPersonalized) {
        tier = ReelPriorityTier.personalized; // Tier 4
      } else if (coldStart && (isTrending || r['hasDeal'] == true)) {
        tier = ReelPriorityTier.trending; // Tier 5 (popular recent for cold start)
      } else if (explicitNewShop && engagementScore < 50.0) {
        tier = ReelPriorityTier.newShop; // Tier 6
      } else if (isTrending) {
        tier = ReelPriorityTier.trending; // Tier 5
      } else if (isNewShop) {
        tier = ReelPriorityTier.newShop; // Tier 6
      } else {
        tier = ReelPriorityTier.trending;
      }

      double score = 0.0;
      if (isFollowed) score += weights.followedShopWeight;
      if (isNearby) {
        score += weights.nearbyBaseWeight;
        if (distanceKm != null) {
          score += math.max(
            0.0,
            weights.nearbyDistanceMaxBonus *
                (1.0 - distanceKm / math.max(nearbyRadiusKm, 1.0)),
          );
        } else if (isCityMatch) {
          score += weights.nearbyCityBonus;
        }
      }
      if (isFollowed && isNearby) {
        // Extra synergy boost when a followed shop is also nearby
        score += weights.followedNearbySynergyWeight;
      }
      if (likedCount > 0 || isReelLikedByViewer) {
        score += weights.likeBaseWeight +
            math.min(likedCount * weights.likePerCountWeight, 100.0);
      }
      if (watchedCount > 0 || watchTimeMs > 0) {
        final double watchSec = watchTimeMs / 1000.0;
        score += weights.watchBaseWeight +
            math.min(
              watchedCount * 15.0 +
                  watchSec * weights.watchDurationPerSecWeight,
              115.0,
            );
      }
      if (completedCount > 0 || isReelCompleted) {
        score += weights.completionBaseWeight +
            math.min(completedCount * weights.completionPerCountWeight, 95.0);
      }
      if (sharedCount > 0) {
        score += weights.shareBaseWeight +
            math.min(sharedCount * weights.sharePerCountWeight, 85.0);
      }
      if (savedCount > 0) {
        score += weights.saveBaseWeight +
            math.min(savedCount * weights.savePerCountWeight, 75.0);
      }
      if (hasCategoryMatch) {
        score += weights.categoryMatchBaseWeight +
            math.min(matchedCategoryWeight * 8.0, 75.0);
      }

      // Negative skip penalty
      if (isReelSkipped) {
        score -= weights.skipReelPenaltyWeight;
      }
      if (skippedCount > 0 && !isFollowed) {
        final netSkips =
            math.max(0, skippedCount - (likedCount + completedCount));
        score -= math.min(220.0, netSkips * weights.skipShopPerCountPenalty);
      }

      if (r['hasDeal'] == true ||
          (r['dealTitle'] != null &&
              r['dealTitle'].toString().trim().isNotEmpty)) {
        score += weights.dealBonusWeight;
      }
      score += math.min(
        220.0,
        engagementScore *
            (coldStart
                ? weights.coldStartEngagementMultiplier
                : weights.engagementMultiplier),
      );
      if (isNewShop) {
        score += weights.newShopDiscoveryWeight;
      }

      // Recency boost (especially helpful for cold-start users and fresh reels)
      final createdRaw =
          (r['createdAt'] ?? r['created_at'] ?? '').toString().trim();
      if (createdRaw.isNotEmpty) {
        final createdDt = DateTime.tryParse(createdRaw);
        if (createdDt != null) {
          final ageHours =
              math.max(0, referenceNow.difference(createdDt).inHours);
          final ageDays = ageHours / 24.0;
          final maxFresh = coldStart
              ? weights.coldStartFreshnessMaxWeight
              : weights.freshnessMaxWeight;
          score += math.max(
            0.0,
            maxFresh - ageDays * weights.freshnessDecayPerDay,
          );
        }
      }

      // Creator diversity decay: penalize subsequent reels from the same shop
      // so one shop does not dominate the feed.
      if (shopCompact.isNotEmpty) {
        final occ = creatorSeenCountInScoring[shopCompact] ?? 0;
        creatorSeenCountInScoring[shopCompact] = occ + 1;
        if (occ > 0) {
          score -= occ * weights.creatorDiversityDecayWeight;
        }
      }

      // Seen history acts as a ranking penalty, not an absolute exclusion when content is limited.
      final isSeen = idStr.isNotEmpty && seenSet.contains(idStr);
      if (isSeen) {
        final seenIdx = _seenReelIds.indexOf(idStr);
        final recencyPenalty =
            seenIdx >= 0 ? (seenIdx * weights.seenRecencyStepPenalty) : 0.0;
        final impPenalty =
            ((_impressionCounts[idStr] ?? 1) - 1).clamp(0, 10) * 120.0;
        score -= (weights.seenPenaltyWeight + recencyPenalty + impPenalty);
      }

      r['recommendationTier'] = tier.rank;
      r['recommendationCategory'] = tier.categoryKey;
      r['recommendationScore'] = (score * 10).round() / 10.0;
      r['distanceKm'] =
          distanceKm != null ? (distanceKm * 10).round() / 10.0 : null;
      r['isFollowedShop'] = isFollowed;
      r['isNearbyShop'] = isNearby;
      r['isNewShop'] = isNewShop;
      r['isColdStartRecommendation'] = coldStart;
      r['_isSeen'] = isSeen;
      r['_shopKey'] = shopCompact.isNotEmpty ? shopCompact : idStr;
    }

    final unseenPool = deduped.where((r) => r['_isSeen'] != true).toList();
    final seenPool = deduped.where((r) => r['_isSeen'] == true).toList();

    List<Map<String, dynamic>> interleavedSeen = _interleaveBuckets(
      seenPool,
      isColdStart: coldStart,
    );
    // When all eligible reels have been seen and user refreshes Home, rotate
    // the seen pool slightly if no unseen reels exist so the top of the feed
    // feels fresh while still respecting personalized ranking.
    if (unseenPool.isEmpty &&
        interleavedSeen.length > 1 &&
        _profile.refreshGeneration > 0) {
      final shift = _profile.refreshGeneration % interleavedSeen.length;
      if (shift > 0) {
        interleavedSeen = <Map<String, dynamic>>[
          ...interleavedSeen.sublist(shift),
          ...interleavedSeen.sublist(0, shift),
        ];
      }
    }

    var ranked = <Map<String, dynamic>>[
      ..._interleaveBuckets(unseenPool, isColdStart: coldStart),
      ...interleavedSeen,
    ];

    // On pull-to-refresh, avoid repeating the exact top card(s) the user was
    // just viewing so Home refreshes like Instagram with a fresh post on top.
    if (_profile.lastRefreshTopIds.isNotEmpty && ranked.length > 1) {
      final firstId = (ranked.first['id'] ?? ranked.first['serverId'] ?? '').toString().trim();
      if (firstId.isNotEmpty && _profile.lastRefreshTopIds.contains(firstId)) {
        final nextFreshIdx = ranked.indexWhere((item) {
          final id = (item['id'] ?? item['serverId'] ?? '').toString().trim();
          return id.isNotEmpty && !_profile.lastRefreshTopIds.contains(id);
        });
        if (nextFreshIdx > 0) {
          final movedOut = ranked.sublist(0, nextFreshIdx);
          ranked = <Map<String, dynamic>>[
            ...ranked.sublist(nextFreshIdx),
            ...movedOut,
          ];
        }
      }
    }

    for (final r in ranked) {
      r.remove('_isSeen');
      r.remove('_shopKey');
    }
    return ranked;
  }

  List<Map<String, dynamic>> _interleaveBuckets(
    List<Map<String, dynamic>> pool, {
    bool isColdStart = false,
  }) {
    if (pool.length <= 1) return List<Map<String, dynamic>>.from(pool);

    final buckets = <int, List<Map<String, dynamic>>>{
      1: <Map<String, dynamic>>[], // Followed + Nearby
      2: <Map<String, dynamic>>[], // Followed
      3: <Map<String, dynamic>>[], // Nearby
      4: <Map<String, dynamic>>[], // Personalized
      5: <Map<String, dynamic>>[], // Trending
      6: <Map<String, dynamic>>[], // New shop discovery
    };

    for (final r in pool) {
      final t = (r['recommendationTier'] as int?) ?? 5;
      (buckets[t] ?? buckets[5]!).add(r);
    }

    for (final list in buckets.values) {
      list.sort((a, b) {
        final sA = (a['recommendationScore'] as num?)?.toDouble() ?? 0.0;
        final sB = (b['recommendationScore'] as num?)?.toDouble() ?? 0.0;
        final cmp = sB.compareTo(sA);
        if (cmp != 0) return cmp;
        final idA = int.tryParse((a['id'] ?? '0').toString()) ?? 0;
        final idB = int.tryParse((b['id'] ?? '0').toString()) ?? 0;
        return idB.compareTo(idA);
      });
    }

    const List<List<int>> personalizedSchedule = [
      [1, 2, 3, 4, 5, 6],
      [2, 1, 3, 4, 5, 6],
      [3, 1, 2, 4, 5, 6],
      [4, 1, 2, 3, 5, 6],
      [1, 2, 3, 5, 4, 6],
      [5, 4, 3, 2, 1, 6],
      [6, 4, 5, 3, 2, 1],
      [1, 2, 3, 4, 5, 6],
      [3, 2, 4, 5, 6, 1],
      [4, 5, 6, 3, 2, 1],
    ];

    const List<List<int>> coldStartSchedule = [
      [3, 5, 6, 1, 2, 4],
      [5, 3, 6, 4, 1, 2],
      [3, 6, 5, 4, 1, 2],
      [5, 6, 3, 4, 1, 2],
      [6, 5, 3, 4, 1, 2],
    ];

    final schedule = isColdStart ? coldStartSchedule : personalizedSchedule;

    Map<String, dynamic>? pickDiverseFromBucket(
      List<Map<String, dynamic>> bucket,
      Set<String> recentShops,
    ) {
      if (bucket.isEmpty) return null;
      if (recentShops.isNotEmpty) {
        final diffIdx = bucket.indexWhere(
          (item) => !recentShops.contains((item['_shopKey'] ?? '').toString()),
        );
        if (diffIdx >= 0) {
          return bucket.removeAt(diffIdx);
        }
      }
      return null;
    }

    final result = <Map<String, dynamic>>[];
    int step = 0;
    while (result.length < pool.length) {
      final prefOrder = schedule[step % schedule.length];
      final recentShops = <String>{};
      if (result.isNotEmpty) {
        final s1 = (result.last['_shopKey'] ?? '').toString();
        if (s1.isNotEmpty) recentShops.add(s1);
      }
      if (result.length >= 2) {
        final s2 = (result[result.length - 2]['_shopKey'] ?? '').toString();
        if (s2.isNotEmpty) recentShops.add(s2);
      }

      Map<String, dynamic>? picked;
      // Pass 1: Enforce creator diversity across recent 2 slots
      if (recentShops.isNotEmpty) {
        for (final tierNum in prefOrder) {
          picked = pickDiverseFromBucket(buckets[tierNum]!, recentShops);
          if (picked != null) break;
        }
      }
      // Pass 2: Enforce creator diversity against just the immediate previous slot
      if (picked == null && result.isNotEmpty) {
        final lastShop = (result.last['_shopKey'] ?? '').toString();
        if (lastShop.isNotEmpty) {
          for (final tierNum in prefOrder) {
            picked = pickDiverseFromBucket(buckets[tierNum]!, {lastShop});
            if (picked != null) break;
          }
        }
      }
      // Pass 3: Fallback when only one creator remains across all buckets
      if (picked == null) {
        for (final tierNum in prefOrder) {
          if (buckets[tierNum]!.isNotEmpty) {
            picked = buckets[tierNum]!.removeAt(0);
            break;
          }
        }
      }
      if (picked == null) break;
      result.add(picked);
      step++;
    }
    return result;
  }

  /// Merges [incomingReels] with [existingFeed] and deduplicates by reel ID:
  /// - Retains [existingFeed] when [incomingReels] is empty.
  /// - Updates existing reel maps in-place when IDs match so active video
  ///   controllers and UI state do not reset unnecessarily.
  /// - Preserves [activePlayingReelId] in its current position during background
  ///   or pull-to-refresh merges when requested.
  List<Map<String, dynamic>> mergeAndDeduplicateFeeds({
    required List<Map<String, dynamic>> existingFeed,
    required List<Map<String, dynamic>> incomingReels,
    String? activePlayingReelId,
    bool isLoadMore = false,
  }) {
    if (incomingReels.isEmpty) {
      return List<Map<String, dynamic>>.from(existingFeed);
    }
    if (existingFeed.isEmpty) {
      final result = <Map<String, dynamic>>[];
      final seenIds = <String>{};
      for (final item in incomingReels) {
        final id = (item['id'] ?? item['serverId'] ?? '').toString().trim();
        if (id.isNotEmpty) {
          if (seenIds.contains(id)) continue;
          seenIds.add(id);
        }
        result.add(item);
      }
      return result;
    }

    final existingById = <String, Map<String, dynamic>>{};
    for (final item in existingFeed) {
      final id = (item['id'] ?? item['serverId'] ?? '').toString().trim();
      if (id.isNotEmpty) {
        existingById[id] = item;
      }
    }

    if (isLoadMore) {
      final merged = List<Map<String, dynamic>>.from(existingFeed);
      final seenIds = existingById.keys.toSet();
      for (final item in incomingReels) {
        final id = (item['id'] ?? item['serverId'] ?? '').toString().trim();
        if (id.isNotEmpty && seenIds.contains(id)) {
          existingById[id]!..addAll(item);
          continue;
        }
        if (id.isNotEmpty) seenIds.add(id);
        merged.add(item);
      }
      return merged;
    }

    // Background / pull-to-refresh merge:
    // Update matching map instances in-place to avoid unnecessary widget/controller resets.
    final merged = <Map<String, dynamic>>[];
    final seenIds = <String>{};

    for (final item in incomingReels) {
      final id = (item['id'] ?? item['serverId'] ?? '').toString().trim();
      if (id.isNotEmpty) {
        if (seenIds.contains(id)) continue;
        seenIds.add(id);
        if (existingById.containsKey(id)) {
          final existingMap = existingById[id]!;
          existingMap.addAll(item);
          merged.add(existingMap);
          continue;
        }
      }
      merged.add(item);
    }

    // Retain any existing valid reels that were not in the new batch at the tail
    for (final item in existingFeed) {
      final id = (item['id'] ?? item['serverId'] ?? '').toString().trim();
      if (id.isNotEmpty && !seenIds.contains(id)) {
        seenIds.add(id);
        merged.add(item);
      }
    }

    // If a reel is actively playing and we want to avoid resetting its slot:
    if (activePlayingReelId != null && activePlayingReelId.trim().isNotEmpty) {
      final activeId = activePlayingReelId.trim();
      final oldIdx = existingFeed.indexWhere(
        (r) => (r['id'] ?? r['serverId'] ?? '').toString().trim() == activeId,
      );
      final newIdx = merged.indexWhere(
        (r) => (r['id'] ?? r['serverId'] ?? '').toString().trim() == activeId,
      );
      if (oldIdx >= 0 && newIdx >= 0 && oldIdx != newIdx && oldIdx < merged.length) {
        final activeItem = merged.removeAt(newIdx);
        merged.insert(oldIdx, activeItem);
      }
    }

    return merged;
  }

  /// Dynamically re-ranks upcoming reels in [currentFeed] after [focusedIndex]
  /// when the user follows a shop, changes location, or interacts with a reel,
  /// preserving reels at `0..focusedIndex` so the currently playing video is
  /// never interrupted.
  List<Map<String, dynamic>> rerankUpcomingReels(
    List<Map<String, dynamic>> currentFeed, {
    required int focusedIndex,
    Set<String>? extraFollowedShops,
  }) {
    if (currentFeed.length <= 1) {
      return List<Map<String, dynamic>>.from(currentFeed);
    }
    final safeIndex = focusedIndex.clamp(0, currentFeed.length - 1);
    if (safeIndex >= currentFeed.length - 1) {
      return List<Map<String, dynamic>>.from(currentFeed);
    }
    final lockedPrefix = currentFeed.sublist(0, safeIndex + 1);
    final upcoming = currentFeed.sublist(safeIndex + 1);
    final rerankedUpcoming = rankAndInterleaveReels(
      upcoming,
      extraFollowedShops: extraFollowedShops,
    );
    return <Map<String, dynamic>>[
      ...lockedPrefix,
      ...rerankedUpcoming,
    ];
  }

  /// Returns true if [headerBytes] look like an HTML/JSON/XML error payload
  /// instead of a binary video container.
  static bool isLikelyCorruptHeader(List<int>? headerBytes) {
    if (headerBytes == null || headerBytes.isEmpty) return false;
    final sample = headerBytes.take(64).toList();
    final ascii = String.fromCharCodes(
      sample.where((b) => b >= 32 && b <= 126),
    ).trimLeft().toLowerCase();
    if (ascii.startsWith('<!doctype') ||
        ascii.startsWith('<html') ||
        ascii.startsWith('<error') ||
        ascii.startsWith('{"error"') ||
        ascii.startsWith('{"message"') ||
        ascii.contains('accessdenied')) {
      return true;
    }
    return false;
  }

  /// Verifies that a downloaded local video file is non-empty, meets the
  /// minimum byte threshold, has a valid binary header, and marks the reel as
  /// cached & ready to play for the active user.
  /// Never marks a reel as ready until the local video is verified and playable.
  bool verifyAndMarkReelReady(
    Map<String, dynamic> reel, {
    String? localFilePath,
    int? fileSizeBytes,
    List<int>? headerBytes,
    String? localThumbnailPath,
    Set<String> protectedReelIds = const <String>{},
  }) {
    final reelId = (reel['id'] ?? reel['serverId'] ?? '').toString().trim();
    final rawPath =
        (localFilePath ?? reel['localVideoPath'] ?? '').toString().trim();
    final cleanPath = rawPath.startsWith('file://')
        ? rawPath.replaceFirst('file://', '')
        : rawPath;
    final size = fileSizeBytes ??
        (reel['localVideoSizeBytes'] as num?)?.toInt() ??
        (reel['videoSizeBytes'] as num?)?.toInt();

    if (reelId.isEmpty ||
        cleanPath.isEmpty ||
        cleanPath.startsWith('http') ||
        reel['isVideoCorrupt'] == true ||
        reel['isPlayable'] == false ||
        size == null ||
        size < minValidVideoFileBytes ||
        isLikelyCorruptHeader(headerBytes)) {
      try {
        reel['isVideoReady'] = false;
      } catch (_) {}
      if (reelId.isNotEmpty) {
        _profile.verifiedVideoPaths.remove(reelId);
        _profile.verifiedVideoSizes.remove(reelId);
        _profile.verifiedVideoAccessMs.remove(reelId);
      }
      return false;
    }

    try {
      reel['localVideoPath'] = cleanPath;
      reel['localVideoSizeBytes'] = size;
      reel['isVideoReady'] = true;
      reel['isPlayable'] = true;
    } catch (_) {}
    if (localThumbnailPath != null && localThumbnailPath.trim().isNotEmpty) {
      final cleanThumb = localThumbnailPath.trim();
      try {
        reel['localThumbnailPath'] = cleanThumb;
      } catch (_) {}
      _profile.cachedThumbnailPaths[reelId] = cleanThumb;
    }

    _profile.verifiedVideoPaths[reelId] = cleanPath;
    _profile.verifiedVideoSizes[reelId] = size;
    _profile.verifiedVideoAccessMs[reelId] = ++_cacheAccessSequence;
    _profile.downloadRetryCounts.remove(reelId);
    _profile.pendingRankedReels.removeWhere(
      (r) => (r['id'] ?? r['serverId'] ?? '').toString().trim() == reelId,
    );

    enforceVideoCacheStorageLimit(
      protectedReelIds: <String>{...protectedReelIds, reelId},
    );
    _persistSignals();
    return true;
  }

  /// Returns the number of failed download attempts recorded for [reelId].
  int getDownloadRetryCount(String reelId) {
    final cleanId = reelId.trim();
    if (cleanId.isEmpty) return 0;
    return _profile.downloadRetryCounts[cleanId] ?? 0;
  }

  /// Returns true if [reelId] has not yet exhausted [maxDownloadRetries].
  bool canRetryDownload(String reelId) {
    return getDownloadRetryCount(reelId) < maxDownloadRetries;
  }

  /// Records a failed video download or verification attempt for [reelId],
  /// ensuring the reel is not marked ready and incrementing its retry count.
  int recordDownloadFailure(String reelId, {Map<String, dynamic>? reel}) {
    final cleanId = reelId.trim();
    if (reel != null) {
      reel['isVideoReady'] = false;
    }
    if (cleanId.isEmpty) return 0;
    _profile.verifiedVideoPaths.remove(cleanId);
    _profile.verifiedVideoSizes.remove(cleanId);
    _profile.verifiedVideoAccessMs.remove(cleanId);
    final nextCount = (_profile.downloadRetryCounts[cleanId] ?? 0) + 1;
    _profile.downloadRetryCounts[cleanId] = nextCount;
    return nextCount;
  }

  /// Resets the download retry counter for [reelId].
  void resetDownloadRetries(String reelId) {
    _profile.downloadRetryCounts.remove(reelId.trim());
  }

  /// Enforces [maxVideoCacheStorageBytes] for the active user by evicting the
  /// least-recently-used cached videos (excluding [protectedReelIds]).
  List<String> enforceVideoCacheStorageLimit({
    Set<String> protectedReelIds = const <String>{},
  }) {
    final evictedIds = <String>[];
    if (maxVideoCacheStorageBytes <= 0) return evictedIds;

    while (currentCachedVideoBytes > maxVideoCacheStorageBytes) {
      String? lruReelId;
      int oldestAccess = 1 << 62;
      _profile.verifiedVideoSizes.forEach((rid, _) {
        if (protectedReelIds.contains(rid)) return;
        final access = _profile.verifiedVideoAccessMs[rid] ?? 0;
        if (lruReelId == null || access < oldestAccess) {
          lruReelId = rid;
          oldestAccess = access;
        }
      });
      if (lruReelId == null) break;
      _profile.verifiedVideoPaths.remove(lruReelId);
      _profile.verifiedVideoSizes.remove(lruReelId);
      _profile.verifiedVideoAccessMs.remove(lruReelId);
      evictedIds.add(lruReelId!);
    }
    return evictedIds;
  }

  /// Checks whether [reel] is eligible AND its local video is verified,
  /// cached, and ready to play for the active user.
  bool isReelReadyToPlay(
    Map<String, dynamic> reel, {
    Set<String>? deletedIds,
    Set<String>? suspendedShopNames,
    bool excludeExpiredDealReels = true,
    DateTime? now,
  }) {
    if (!isReelEligibleAndSanitize(
      reel,
      excludeReelIfDealExpired: excludeExpiredDealReels,
      deletedIds: deletedIds,
      suspendedShopNames: suspendedShopNames,
      now: now,
    )) {
      return false;
    }

    if (reel['isVideoCorrupt'] == true || reel['isPlayable'] == false) {
      return false;
    }

    final rawType =
        (reel['type'] ?? reel['productType'] ?? 'REEL').toString().toUpperCase();
    if (rawType == 'POST' || rawType == 'PHOTO' || rawType == 'IMAGE') {
      return reel['isMediaReady'] != false;
    }

    final reelId = (reel['id'] ?? reel['serverId'] ?? '').toString().trim();
    if (reelId.isNotEmpty && _profile.verifiedVideoPaths.containsKey(reelId)) {
      final path = _profile.verifiedVideoPaths[reelId] ?? '';
      final size = _profile.verifiedVideoSizes[reelId] ?? 0;
      if (path.isNotEmpty &&
          !path.startsWith('http') &&
          size >= minValidVideoFileBytes) {
        try {
          reel['localVideoPath'] = path;
          reel['localVideoSizeBytes'] = size;
          reel['isVideoReady'] = true;
        } catch (_) {}
        final cachedThumb = _profile.cachedThumbnailPaths[reelId];
        if (cachedThumb != null && cachedThumb.isNotEmpty) {
          try {
            reel['localThumbnailPath'] ??= cachedThumb;
          } catch (_) {}
        }
        _profile.verifiedVideoAccessMs[reelId] = ++_cacheAccessSequence;
        return true;
      }
    }

    final localPath = (reel['localVideoPath'] ?? '').toString().trim();
    final cleanLocal = localPath.startsWith('file://')
        ? localPath.replaceFirst('file://', '')
        : localPath;
    if (cleanLocal.isNotEmpty && !cleanLocal.startsWith('http')) {
      final explicitReady = reel['isVideoReady'] == true;
      final isLocalUpload = reel['isLocal'] == true;
      final size = (reel['localVideoSizeBytes'] as num?)?.toInt() ??
          (reel['videoSizeBytes'] as num?)?.toInt();
      if (explicitReady &&
          (size == null || size >= minValidVideoFileBytes)) {
        final effectiveSize = size ?? minValidVideoFileBytes;
        if (reelId.isNotEmpty) {
          _profile.verifiedVideoPaths[reelId] = cleanLocal;
          _profile.verifiedVideoSizes[reelId] = effectiveSize;
          _profile.verifiedVideoAccessMs[reelId] = ++_cacheAccessSequence;
        }
        return true;
      }
      if (isLocalUpload && reel['isVideoReady'] != false) {
        return true;
      }
    }

    return false;
  }

  /// Ranks all eligible reels for the active user and partitions them into:
  /// - `'ready'`: reels whose local video is verified, cached, and ready to play
  ///   (ordered by personalized rank, skipping unready high-ranked reels temporarily).
  /// - `'pending'`: ranked reels that are not yet cached/ready, queued for
  ///   background download and verification.
  Map<String, List<Map<String, dynamic>>> partitionRankedReelsByReadiness(
    List<Map<String, dynamic>> rawReels, {
    Set<String>? extraFollowedShops,
    Set<String>? deletedIds,
    Set<String>? suspendedShopNames,
    bool excludeExpiredDealReels = true,
    DateTime? now,
  }) {
    final ranked = rankAndInterleaveReels(
      rawReels,
      extraFollowedShops: extraFollowedShops,
      deletedIds: deletedIds,
      suspendedShopNames: suspendedShopNames,
      excludeExpiredDealReels: excludeExpiredDealReels,
      now: now,
    );

    final ready = <Map<String, dynamic>>[];
    final pending = <Map<String, dynamic>>[];

    final rawById = <String, Map<String, dynamic>>{};
    for (final raw in rawReels) {
      final rid = (raw['id'] ?? raw['serverId'] ?? '').toString().trim();
      if (rid.isNotEmpty) {
        rawById[rid] = raw;
      }
    }

    for (int i = 0; i < ranked.length; i++) {
      final item = ranked[i];
      item['rankOrder'] = i;
      final rid = (item['id'] ?? item['serverId'] ?? '').toString().trim();
      final sourceMap = rid.isNotEmpty ? rawById[rid] : null;
      if (sourceMap != null && !identical(sourceMap, item)) {
        try {
          sourceMap['rankOrder'] = i;
          sourceMap['recommendationScore'] = item['recommendationScore'];
          sourceMap['recommendationTier'] = item['recommendationTier'];
          sourceMap['recommendationCategory'] = item['recommendationCategory'];
        } catch (_) {}
      }
      if (isReelReadyToPlay(
        item,
        deletedIds: deletedIds,
        suspendedShopNames: suspendedShopNames,
        excludeExpiredDealReels: excludeExpiredDealReels,
        now: now,
      )) {
        ready.add(item);
      } else {
        item['isVideoReady'] = false;
        pending.add(item);
      }
    }

    _profile.pendingRankedReels
      ..clear()
      ..addAll(pending);

    return <String, List<Map<String, dynamic>>>{
      'ready': ready,
      'pending': pending,
    };
  }

  /// Builds the cache-first Home feed containing ONLY reels whose video is
  /// verified, cached, and ready to play, ordered by personalized rank (skipping
  /// unready higher-ranked reels temporarily while keeping them in
  /// [pendingRankedReels] for background preparation).
  List<Map<String, dynamic>> buildReadyHomeFeed(
    List<Map<String, dynamic>> rawReels, {
    Set<String>? extraFollowedShops,
    Set<String>? deletedIds,
    Set<String>? suspendedShopNames,
    bool excludeExpiredDealReels = true,
    DateTime? now,
  }) {
    final partitioned = partitionRankedReelsByReadiness(
      rawReels,
      extraFollowedShops: extraFollowedShops,
      deletedIds: deletedIds,
      suspendedShopNames: suspendedShopNames,
      excludeExpiredDealReels: excludeExpiredDealReels,
      now: now,
    );
    return partitioned['ready']!;
  }

  /// Inserts a background-prepared [readyReel] into [currentFeed] at its
  /// appropriate personalized rank position AFTER the currently playing reel
  /// (`activePlayingIndex` / `activePlayingReelId`), so the currently playing
  /// reel is never interrupted.
  List<Map<String, dynamic>> insertReadyReelIntoFeed({
    required List<Map<String, dynamic>> currentFeed,
    required Map<String, dynamic> readyReel,
    int? activePlayingIndex,
    String? activePlayingReelId,
    Set<String>? deletedIds,
    Set<String>? suspendedShopNames,
    bool excludeExpiredDealReels = true,
    DateTime? now,
  }) {
    if (!isReelReadyToPlay(
      readyReel,
      deletedIds: deletedIds,
      suspendedShopNames: suspendedShopNames,
      excludeExpiredDealReels: excludeExpiredDealReels,
      now: now,
    )) {
      return List<Map<String, dynamic>>.from(currentFeed);
    }

    final readyId =
        (readyReel['id'] ?? readyReel['serverId'] ?? '').toString().trim();
    if (readyId.isNotEmpty) {
      _profile.pendingRankedReels.removeWhere(
        (r) => (r['id'] ?? r['serverId'] ?? '').toString().trim() == readyId,
      );
    }

    final updated = List<Map<String, dynamic>>.from(currentFeed);
    if (updated.isEmpty) {
      return <Map<String, dynamic>>[readyReel];
    }

    // Deduplicate: if already in the feed, update in-place without moving active slot
    if (readyId.isNotEmpty) {
      final existingIdx = updated.indexWhere(
        (r) => (r['id'] ?? r['serverId'] ?? '').toString().trim() == readyId,
      );
      if (existingIdx >= 0) {
        updated[existingIdx].addAll(readyReel);
        return updated;
      }
    }

    // Determine locked prefix so we NEVER interrupt the currently playing reel
    int lockedIndex = 0;
    if (activePlayingIndex != null && activePlayingIndex >= 0) {
      lockedIndex = activePlayingIndex.clamp(0, updated.length - 1);
    } else if (activePlayingReelId != null &&
        activePlayingReelId.trim().isNotEmpty) {
      final foundIdx = updated.indexWhere(
        (r) =>
            (r['id'] ?? r['serverId'] ?? '').toString().trim() ==
            activePlayingReelId.trim(),
      );
      if (foundIdx >= 0) {
        lockedIndex = foundIdx;
      }
    }

    final int minInsertIndex = (lockedIndex + 1).clamp(0, updated.length);
    final int? readyRankOrder = (readyReel['rankOrder'] as num?)?.toInt();
    final double readyScore =
        (readyReel['recommendationScore'] as num?)?.toDouble() ?? 0.0;

    int insertAt = updated.length;
    for (int i = minInsertIndex; i < updated.length; i++) {
      final existing = updated[i];
      final int? existingRankOrder = (existing['rankOrder'] as num?)?.toInt();
      final double existingScore =
          (existing['recommendationScore'] as num?)?.toDouble() ?? 0.0;

      if (readyRankOrder != null && existingRankOrder != null) {
        if (readyRankOrder < existingRankOrder) {
          insertAt = i;
          break;
        }
      } else if (readyScore > existingScore) {
        insertAt = i;
        break;
      }
    }

    updated.insert(insertAt, readyReel);
    return updated;
  }

  static double? _toDouble(dynamic val) {
    if (val == null) return null;
    if (val is num) return val.toDouble();
    return double.tryParse(val.toString().trim());
  }
}
