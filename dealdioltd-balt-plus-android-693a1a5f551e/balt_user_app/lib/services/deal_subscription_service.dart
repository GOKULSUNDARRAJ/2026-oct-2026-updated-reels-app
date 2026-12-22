import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../api_config.dart';

/// Immutable snapshot of a customer's deal swipe allowance and £2/month Unlimited Pass.
class DealSubscriptionStatus {
  static const int defaultFreeLimit = 100;
  static const double monthlyPriceGbp = 2.0;
  static const int planDurationDays = 30;

  final String userKey;
  final String packageMode; // 'paid' | 'free'
  final bool freeSwipesTrialEnabled;
  final int freeSwipesTrialLimit;
  final int freeLimit;
  final int freeSwipesUsed;
  final int totalDealSwipes;
  final bool isSubscribed;
  final String subscriptionStatus; // 'free' | 'active' | 'expired'
  final DateTime? subscriptionStartedAt;
  final DateTime? subscriptionExpiresAt;
  final String? paymentMethod;
  final String? paymentProvider;
  final bool autoRenew;
  final String? stripeSubscriptionId;
  final DateTime? cancelledAt;

  const DealSubscriptionStatus({
    this.userKey = 'guest',
    this.packageMode = 'paid',
    this.freeSwipesTrialEnabled = true,
    this.freeSwipesTrialLimit = defaultFreeLimit,
    this.freeLimit = defaultFreeLimit,
    this.freeSwipesUsed = 0,
    this.totalDealSwipes = 0,
    this.isSubscribed = false,
    this.subscriptionStatus = 'free',
    this.subscriptionStartedAt,
    this.subscriptionExpiresAt,
    this.paymentMethod,
    this.paymentProvider,
    this.autoRenew = true,
    this.stripeSubscriptionId,
    this.cancelledAt,
  });

  bool get isFreeMode => packageMode.toLowerCase() == 'free';

  bool get hasValidActiveSubscription {
    if (!isSubscribed) return false;
    if (subscriptionExpiresAt == null) return true;
    return subscriptionExpiresAt!.isAfter(DateTime.now());
  }

  int get effectiveTrialLimit =>
      freeSwipesTrialLimit > 0 ? freeSwipesTrialLimit : defaultFreeLimit;

  int get remainingFreeSwipes => freeSwipesTrialEnabled
      ? (effectiveTrialLimit - freeSwipesUsed).clamp(0, effectiveTrialLimit)
      : 0;

  bool get inFreeTrial =>
      freeSwipesTrialEnabled && freeSwipesUsed < effectiveTrialLimit;

  /// Locked ONLY when not subscribed, +100 free swipes trial is disabled or finished,
  /// AND Admin selected Paid Mode. When Free Mode is enabled, users are never locked.
  bool get isLocked =>
      !hasValidActiveSubscription && !inFreeTrial && !isFreeMode;

  int get daysRemaining {
    if (!hasValidActiveSubscription || subscriptionExpiresAt == null) return 0;
    final diffMs = subscriptionExpiresAt!.difference(DateTime.now()).inMilliseconds;
    if (diffMs <= 0) return 0;
    return (diffMs / (1000 * 60 * 60 * 24)).ceil();
  }

  double get freeUsageProgress => freeSwipesTrialEnabled && effectiveTrialLimit > 0
      ? (freeSwipesUsed / effectiveTrialLimit).clamp(0.0, 1.0)
      : 1.0;

  DealSubscriptionStatus copyWith({
    String? userKey,
    String? packageMode,
    bool? freeSwipesTrialEnabled,
    int? freeSwipesTrialLimit,
    int? freeLimit,
    int? freeSwipesUsed,
    int? totalDealSwipes,
    bool? isSubscribed,
    String? subscriptionStatus,
    DateTime? subscriptionStartedAt,
    DateTime? subscriptionExpiresAt,
    String? paymentMethod,
    String? paymentProvider,
    bool? autoRenew,
    String? stripeSubscriptionId,
    DateTime? cancelledAt,
  }) {
    final nextTrialEnabled =
        freeSwipesTrialEnabled ?? this.freeSwipesTrialEnabled;
    final nextTrialLimit = freeSwipesTrialLimit ?? this.freeSwipesTrialLimit;
    final nextFreeLimit =
        freeLimit ?? (nextTrialEnabled ? nextTrialLimit : 0);
    return DealSubscriptionStatus(
      userKey: userKey ?? this.userKey,
      packageMode: packageMode ?? this.packageMode,
      freeSwipesTrialEnabled: nextTrialEnabled,
      freeSwipesTrialLimit: nextTrialLimit,
      freeLimit: nextFreeLimit,
      freeSwipesUsed: freeSwipesUsed ?? this.freeSwipesUsed,
      totalDealSwipes: totalDealSwipes ?? this.totalDealSwipes,
      isSubscribed: isSubscribed ?? this.isSubscribed,
      subscriptionStatus: subscriptionStatus ?? this.subscriptionStatus,
      subscriptionStartedAt: subscriptionStartedAt ?? this.subscriptionStartedAt,
      subscriptionExpiresAt: subscriptionExpiresAt ?? this.subscriptionExpiresAt,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      paymentProvider: paymentProvider ?? this.paymentProvider,
      autoRenew: autoRenew ?? this.autoRenew,
      stripeSubscriptionId: stripeSubscriptionId ?? this.stripeSubscriptionId,
      cancelledAt: cancelledAt ?? this.cancelledAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'userKey': userKey,
        'packageMode': packageMode,
        'freeSwipesTrialEnabled': freeSwipesTrialEnabled,
        'freeSwipesTrialLimit': freeSwipesTrialLimit,
        'freeLimit': freeSwipesTrialEnabled ? effectiveTrialLimit : 0,
        'freeSwipesUsed': freeSwipesUsed,
        'totalDealSwipes': totalDealSwipes,
        'isSubscribed': hasValidActiveSubscription,
        'subscriptionStatus': hasValidActiveSubscription ? 'active' : subscriptionStatus,
        'subscriptionStartedAt': subscriptionStartedAt?.toIso8601String(),
        'subscriptionExpiresAt': subscriptionExpiresAt?.toIso8601String(),
        'paymentMethod': paymentMethod,
        'paymentProvider': paymentProvider,
        'autoRenew': autoRenew,
        'stripeSubscriptionId': stripeSubscriptionId,
        'cancelledAt': cancelledAt?.toIso8601String(),
      };

  factory DealSubscriptionStatus.fromJson(Map<String, dynamic> json) {
    DateTime? parseDt(dynamic raw) {
      if (raw == null) return null;
      final str = raw.toString().trim();
      if (str.isEmpty || str == 'null') return null;
      return DateTime.tryParse(str);
    }

    final expiresAt = parseDt(json['subscriptionExpiresAt']);
    final rawSubscribed = json['isSubscribed'] == true ||
        json['subscriptionStatus']?.toString().toLowerCase() == 'active';
    final bool active = rawSubscribed &&
        (expiresAt == null || expiresAt.isAfter(DateTime.now()));
    final int used = (json['freeSwipesUsed'] as num?)?.toInt() ?? 0;
    final int total = (json['totalDealSwipes'] as num?)?.toInt() ?? used;
    final rawMode = (json['packageMode'] ?? json['dealPackageMode'] ?? 'paid')
        .toString()
        .trim()
        .toLowerCase();
    final String mode = rawMode == 'free' ? 'free' : 'paid';
    final rawTrialEnabled = json['freeSwipesTrialEnabled'];
    final bool trialEnabled = rawTrialEnabled == null
        ? true
        : (rawTrialEnabled is bool
            ? rawTrialEnabled
            : rawTrialEnabled.toString().toLowerCase() != 'false' &&
                rawTrialEnabled.toString() != '0');
    final int parsedTrialLimit =
        (json['freeSwipesTrialLimit'] as num?)?.toInt() ??
            ((json['freeLimit'] as num?)?.toInt() ?? defaultFreeLimit);
    final int trialLimit =
        parsedTrialLimit > 0 ? parsedTrialLimit : defaultFreeLimit;
    final int effectiveLimit = trialEnabled ? trialLimit : 0;

    return DealSubscriptionStatus(
      userKey: (json['userKey'] ?? 'guest').toString(),
      packageMode: mode,
      freeSwipesTrialEnabled: trialEnabled,
      freeSwipesTrialLimit: trialLimit,
      freeLimit: effectiveLimit,
      freeSwipesUsed: used < 0 ? 0 : used,
      totalDealSwipes: total < used ? used : total,
      isSubscribed: active,
      subscriptionStatus: active
          ? 'active'
          : (expiresAt != null && !expiresAt.isAfter(DateTime.now())
              ? 'expired'
              : 'free'),
      subscriptionStartedAt: parseDt(json['subscriptionStartedAt']),
      subscriptionExpiresAt: expiresAt,
      paymentMethod: json['paymentMethod']?.toString(),
      paymentProvider: json['paymentProvider']?.toString(),
      autoRenew: json['autoRenew'] == null ? active : (json['autoRenew'] == true || json['autoRenew'] == 1),
      stripeSubscriptionId: json['stripeSubscriptionId']?.toString(),
      cancelledAt: parseDt(json['cancelledAt']),
    );
  }
}

/// Manages the 100 free deal swipes allowance and the £2/month Unlimited Deal Swipes pass.
/// Persists locally per user in SharedPreferences and syncs with the backend MySQL database.
class DealSubscriptionService {
  DealSubscriptionService._();
  static final DealSubscriptionService instance = DealSubscriptionService._();

  static const int freeDealSwipeLimit = DealSubscriptionStatus.defaultFreeLimit;
  static const String _cachePrefix = 'deal_sub_status_v1_';

  final ValueNotifier<DealSubscriptionStatus> statusNotifier =
      ValueNotifier<DealSubscriptionStatus>(const DealSubscriptionStatus());

  DealSubscriptionStatus get currentStatus => statusNotifier.value;
  bool get isLocked => currentStatus.isLocked;
  bool get isSubscribed => currentStatus.hasValidActiveSubscription;
  int get freeSwipesUsed => currentStatus.freeSwipesUsed;
  int get remainingFreeSwipes => currentStatus.remainingFreeSwipes;

  bool _isSyncing = false;
  bool _pendingRefresh = false;

  void resetSession() {
    _isSyncing = false;
    _pendingRefresh = false;
    final cur = statusNotifier.value;
    statusNotifier.value = DealSubscriptionStatus(
      packageMode: cur.packageMode,
      freeSwipesTrialEnabled: cur.freeSwipesTrialEnabled,
      freeSwipesTrialLimit: cur.freeSwipesTrialLimit,
      freeLimit: cur.freeSwipesTrialEnabled ? cur.effectiveTrialLimit : 0,
    );
  }

  /// Applies live Super Admin Package Mode (`paid` / `free`) and `+100 Free Swipes`
  /// trial policy immediately whenever `/monetization/config` refreshes.
  void applyPolicyFromConfig({
    required String packageMode,
    required bool freeSwipesTrialEnabled,
    required int freeSwipesTrialLimit,
  }) {
    final normalizedMode =
        packageMode.trim().toLowerCase() == 'free' ? 'free' : 'paid';
    final normalizedLimit =
        freeSwipesTrialLimit > 0 ? freeSwipesTrialLimit : DealSubscriptionStatus.defaultFreeLimit;
    final cur = statusNotifier.value;
    final updated = cur.copyWith(
      packageMode: normalizedMode,
      freeSwipesTrialEnabled: freeSwipesTrialEnabled,
      freeSwipesTrialLimit: normalizedLimit,
      freeLimit: freeSwipesTrialEnabled ? normalizedLimit : 0,
    );
    statusNotifier.value = updated;
    if (updated.userKey != 'guest') {
      unawaited(_saveLocalCache(updated));
    }
  }

  Future<Map<String, String>> _resolveUserIdentity() async {
    final prefs = await SharedPreferences.getInstance();
    final email = (prefs.getString('userEmail') ?? '').trim().toLowerCase();
    final phone = (prefs.getString('userPhone') ??
            prefs.getString('userMobile') ??
            prefs.getString('mydd_mobile') ??
            prefs.getString('mobile') ??
            '')
        .trim();
    final username =
        (prefs.getString('userName') ?? prefs.getString('username') ?? '').trim();
    final userId = (prefs.getInt('myUserId')?.toString() ??
            prefs.getInt('user_id')?.toString() ??
            prefs.getString('userId') ??
            '')
        .trim();

    String userKey = '';
    if (email.isNotEmpty) {
      userKey = 'email:$email';
    } else if (phone.isNotEmpty) {
      userKey = 'phone:${phone.replaceAll(RegExp(r'[^0-9+]'), '')}';
    } else if (userId.isNotEmpty) {
      userKey = 'uid:$userId';
    } else if (username.isNotEmpty) {
      userKey = 'user:${username.toLowerCase()}';
    } else {
      userKey = 'guest';
    }

    return {
      'userKey': userKey,
      'userId': userId,
      'email': email,
      'phone': phone,
      'username': username,
    };
  }

  /// Loads cached state immediately for zero UI latency, then syncs with backend.
  Future<DealSubscriptionStatus> init({bool forceRemote = true}) async {
    final identity = await _resolveUserIdentity();
    final userKey = identity['userKey']!;

    await _loadLocalCache(userKey);
    if (forceRemote && userKey != 'guest') {
      unawaited(refreshFromServer());
    }
    return currentStatus;
  }

  Future<void> _loadLocalCache(String userKey) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('$_cachePrefix$userKey');
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        final cur = statusNotifier.value;
        final cached = DealSubscriptionStatus.fromJson(decoded).copyWith(
          packageMode: cur.packageMode,
          freeSwipesTrialEnabled: cur.freeSwipesTrialEnabled,
          freeSwipesTrialLimit: cur.freeSwipesTrialLimit,
        );
        statusNotifier.value = cached;
        return;
      }

      // Migrate any existing local claimed deals count on first run so existing users stay accurate
      final username = prefs.getString('userName') ?? prefs.getString('username') ?? '';
      int historicalCount = 0;
      if (username.isNotEmpty) {
        final prefix = 'claimed_count_${username}_';
        for (final key in prefs.getKeys()) {
          if (key.startsWith(prefix)) {
            historicalCount += prefs.getInt(key) ?? 0;
          }
        }
      }
      final cur = statusNotifier.value;
      final initial = DealSubscriptionStatus(
        userKey: userKey,
        packageMode: cur.packageMode,
        freeSwipesTrialEnabled: cur.freeSwipesTrialEnabled,
        freeSwipesTrialLimit: cur.freeSwipesTrialLimit,
        freeLimit: cur.freeSwipesTrialEnabled ? cur.effectiveTrialLimit : 0,
        freeSwipesUsed: historicalCount,
        totalDealSwipes: historicalCount,
      );
      statusNotifier.value = initial;
      await _saveLocalCache(initial);
    } catch (e) {
      debugPrint('DealSubscriptionService._loadLocalCache error: $e');
    }
  }

  Future<void> _saveLocalCache(DealSubscriptionStatus status) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        '$_cachePrefix${status.userKey}',
        jsonEncode(status.toJson()),
      );
    } catch (_) {}
  }

  Future<DealSubscriptionStatus> refreshFromServer() async {
    if (_isSyncing) {
      _pendingRefresh = true;
      return currentStatus;
    }
    _isSyncing = true;
    try {
      final identity = await _resolveUserIdentity();
      final userKey = identity['userKey']!;
      if (userKey == 'guest') return currentStatus;

      final uri = Uri.parse('${ApiConfig.baseUrl}/user/subscription/status').replace(
        queryParameters: {
          'userKey': userKey,
          if (identity['userId']!.isNotEmpty) 'userId': identity['userId']!,
          if (identity['email']!.isNotEmpty) 'email': identity['email']!,
          if (identity['phone']!.isNotEmpty) 'phone': identity['phone']!,
          if (identity['username']!.isNotEmpty) 'username': identity['username']!,
        },
      );
      final res = await http.get(uri).timeout(const Duration(seconds: 6));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        final remote = DealSubscriptionStatus.fromJson(data);
        final local = currentStatus;

        // Take the authoritative remote status immediately (including Admin resets like 100 -> 0).
        final bool sameUser = local.userKey == remote.userKey;
        final merged = DealSubscriptionStatus(
          userKey: remote.userKey,
          packageMode: remote.packageMode,
          freeSwipesTrialEnabled: remote.freeSwipesTrialEnabled,
          freeSwipesTrialLimit: remote.freeSwipesTrialLimit,
          freeLimit: remote.freeLimit,
          freeSwipesUsed: remote.freeSwipesUsed,
          totalDealSwipes: sameUser
              ? (remote.totalDealSwipes >= local.totalDealSwipes
                  ? remote.totalDealSwipes
                  : local.totalDealSwipes)
              : remote.totalDealSwipes,
          isSubscribed: remote.hasValidActiveSubscription,
          subscriptionStatus: remote.subscriptionStatus,
          subscriptionStartedAt: remote.subscriptionStartedAt,
          subscriptionExpiresAt: remote.subscriptionExpiresAt,
          paymentMethod: remote.paymentMethod,
          paymentProvider: remote.paymentProvider,
          autoRenew: remote.autoRenew,
          stripeSubscriptionId: remote.stripeSubscriptionId,
          cancelledAt: remote.cancelledAt,
        );
        statusNotifier.value = merged;
        await _saveLocalCache(merged);
        return merged;
      }
    } catch (e) {
      debugPrint('DealSubscriptionService.refreshFromServer error: $e');
    } finally {
      _isSyncing = false;
      if (_pendingRefresh) {
        _pendingRefresh = false;
        unawaited(refreshFromServer());
      }
    }
    return currentStatus;
  }

  /// Records a completed deal claim swipe locally and on the backend.
  Future<DealSubscriptionStatus> recordDealSwipe() async {
    final identity = await _resolveUserIdentity();
    final userKey = identity['userKey']!;
    if (currentStatus.userKey != userKey) {
      await _loadLocalCache(userKey);
    }

    final current = currentStatus;
    final bool shouldCountTrial = !current.hasValidActiveSubscription &&
        current.freeSwipesTrialEnabled &&
        current.freeSwipesUsed < current.effectiveTrialLimit;
    final optimistic = current.copyWith(
      userKey: userKey,
      freeSwipesUsed: shouldCountTrial
          ? current.freeSwipesUsed + 1
          : current.freeSwipesUsed,
      totalDealSwipes: current.totalDealSwipes + 1,
    );
    statusNotifier.value = optimistic;
    await _saveLocalCache(optimistic);

    if (userKey == 'guest') return optimistic;

    try {
      final res = await http
          .post(
            Uri.parse('${ApiConfig.baseUrl}/user/subscription/record-swipe'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(identity),
          )
          .timeout(const Duration(seconds: 6));

      if (res.statusCode == 200 || res.statusCode == 402) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        final synced = DealSubscriptionStatus.fromJson(data);
        statusNotifier.value = synced;
        await _saveLocalCache(synced);
        return synced;
      }
    } catch (e) {
      debugPrint('DealSubscriptionService.recordDealSwipe sync error: $e');
    }
    return optimistic;
  }

  /// Activates the 1-Month Unlimited Deal Swipes subscription (£2/month).
  Future<DealSubscriptionStatus> subscribeOneMonth({
    String paymentMethod = 'card_gbp',
    String? paymentReference,
  }) async {
    final identity = await _resolveUserIdentity();
    final userKey = identity['userKey']!;
    if (currentStatus.userKey != userKey) {
      await _loadLocalCache(userKey);
    }

    try {
      final res = await http
          .post(
            Uri.parse('${ApiConfig.baseUrl}/user/subscription/subscribe'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              ...identity,
              'paymentMethod': paymentMethod,
              'paymentReference':
                  paymentReference ?? 'gbp2_1m_${DateTime.now().millisecondsSinceEpoch}',
            }),
          )
          .timeout(const Duration(seconds: 10));

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        final active = DealSubscriptionStatus.fromJson(data);
        statusNotifier.value = active;
        await _saveLocalCache(active);
        return active;
      }
    } catch (e) {
      debugPrint('DealSubscriptionService.subscribeOneMonth API error: $e');
    }

    // Offline fallback activation so UX never breaks if network briefly drops
    // (stacks +30 days onto existing expiry when already active, matching backend).
    final now = DateTime.now();
    final currentExpiry = currentStatus.subscriptionExpiresAt;
    final baseTime = (currentStatus.hasValidActiveSubscription &&
            currentExpiry != null &&
            currentExpiry.isAfter(now))
        ? currentExpiry
        : now;
    final expiresAt =
        baseTime.add(const Duration(days: DealSubscriptionStatus.planDurationDays));
    final fallbackActive = currentStatus.copyWith(
      userKey: userKey,
      isSubscribed: true,
      subscriptionStatus: 'active',
      subscriptionStartedAt: currentStatus.subscriptionStartedAt ?? now,
      subscriptionExpiresAt: expiresAt,
      paymentMethod: paymentMethod,
    );
    statusNotifier.value = fallbackActive;
    await _saveLocalCache(fallbackActive);
    return fallbackActive;
  }
}
