import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../api_config.dart';
import '../widgets/home_feed_utils.dart';

/// Canonical per-account identity helper shared across Saved Reels, Swiped Reel Deals,
/// and Deal Claim tracking so accounts with the same display name never collide.
class UserAccountIdentity {
  final String userKey;
  final String userId;
  final String phone;
  final String email;
  final String username;

  const UserAccountIdentity({
    required this.userKey,
    required this.userId,
    required this.phone,
    required this.email,
    required this.username,
  });

  bool get isGuest => userKey.isEmpty || userKey == 'guest';

  bool get hasStrongUniqueId =>
      userId.isNotEmpty || phone.isNotEmpty || email.isNotEmpty;

  Map<String, String> toQueryParams() {
    final map = <String, String>{};
    if (!isGuest) map['userKey'] = userKey;
    if (userId.isNotEmpty) map['userId'] = userId;
    if (phone.isNotEmpty) map['phone'] = phone;
    if (email.isNotEmpty) map['email'] = email;
    // Only send non-unique display name when no strong unique identifier exists.
    if (!hasStrongUniqueId && username.isNotEmpty) {
      map['username'] = username;
      map['displayName'] = username;
    }
    return map;
  }

  Map<String, dynamic> toBodyFields() {
    return {
      'userKey': userKey,
      if (userId.isNotEmpty) 'userId': userId,
      if (phone.isNotEmpty) 'userPhone': phone,
      if (email.isNotEmpty) 'userEmail': email,
      if (username.isNotEmpty) 'username': username,
      if (username.isNotEmpty) 'displayName': username,
    };
  }

  static Future<UserAccountIdentity> resolve([SharedPreferences? existingPrefs]) async {
    final prefs = existingPrefs ?? await SharedPreferences.getInstance();

    final rawUid = (prefs.getString('userId') ??
            prefs.getInt('myUserId')?.toString() ??
            prefs.getInt('user_id')?.toString() ??
            '')
        .trim();
    final userId = (rawUid.isNotEmpty && rawUid != '0' && rawUid != 'null') ? rawUid : '';

    final rawEmail = (prefs.getString('userEmail') ?? '').trim().toLowerCase();
    final email = (rawEmail.isNotEmpty && rawEmail != 'null' && rawEmail.contains('@'))
        ? rawEmail
        : '';

    final rawPhone = (prefs.getString('userPhone') ??
            prefs.getString('userMobile') ??
            prefs.getString('mydd_mobile') ??
            prefs.getString('mobile') ??
            '')
        .trim();
    final cleanPhone = rawPhone.replaceAll(RegExp(r'[^0-9+]'), '');
    final phone = cleanPhone.replaceAll('+', '').length >= 6 ? cleanPhone : '';

    final username = (prefs.getString('userName') ?? prefs.getString('username') ?? '').trim();
    final lowerUser = username.toLowerCase();

    String key;
    if (userId.isNotEmpty) {
      key = 'uid:$userId';
    } else if (phone.isNotEmpty) {
      key = 'phone:$phone';
    } else if (email.isNotEmpty) {
      key = 'email:$email';
    } else if (lowerUser.isNotEmpty && lowerUser != 'guest' && lowerUser != 'user') {
      key = 'user:$lowerUser';
    } else {
      key = 'guest';
    }

    return UserAccountIdentity(
      userKey: key,
      userId: userId,
      phone: phone,
      email: email,
      username: username,
    );
  }
}

/// Central reactive store & backend sync service for Saved/Bookmarked Reels.
/// Persists strictly per user account on MySQL (`/api/user/saved-reels`) so saved reels
/// survive logout/re-login and never leak between different accounts.
class SavedReelsService {
  SavedReelsService._();

  static final ValueNotifier<int> versionNotifier = ValueNotifier<int>(0);

  static String _loadedUserKey = '';
  static bool _hasSyncedServer = false;
  static List<Map<String, dynamic>> _cachedReels = <Map<String, dynamic>>[];
  static final Set<String> _savedIds = <String>{};

  static List<Map<String, dynamic>> get cachedReels =>
      List<Map<String, dynamic>>.unmodifiable(_cachedReels);

  static Set<String> get savedIds => Set<String>.unmodifiable(_savedIds);

  static String _prefsKeyFor(String userKey) => 'saved_reels_v2_$userKey';

  static String resolveReelId(dynamic raw) {
    if (raw == null) return '';
    if (raw is Map) {
      final id = (raw['serverId'] ?? raw['id'] ?? raw['reelId'] ?? raw['feedItemId'] ?? '')
          .toString()
          .trim();
      return (id.isNotEmpty && id != 'null') ? id : '';
    }
    final s = raw.toString().trim();
    return (s.isNotEmpty && s != 'null') ? s : '';
  }

  static bool isSavedSync(dynamic rawReelOrId) {
    final id = resolveReelId(rawReelOrId);
    if (id.isEmpty) return false;
    return _savedIds.contains(id);
  }

  /// Clears all in-memory saved reels state (MUST be called on Logout & Account Switch).
  static void clearSessionCache() {
    _loadedUserKey = '';
    _hasSyncedServer = false;
    _cachedReels = <Map<String, dynamic>>[];
    _savedIds.clear();
    versionNotifier.value++;
  }

  static Future<void> _writeLocalCache(
    SharedPreferences prefs,
    String userKey,
    List<Map<String, dynamic>> reels,
  ) async {
    if (userKey.isEmpty || userKey == 'guest') return;
    final encoded = jsonEncode(reels.map(cleanFeedItemForJson).toList());
    await prefs.setString(_prefsKeyFor(userKey), encoded);
    await prefs.setString('saved_reels_json', encoded);
    final ids = reels.map(resolveReelId).where((id) => id.isNotEmpty).toList();
    await prefs.setStringList('saved_posts_ids', ids);
  }

  static Future<List<Map<String, dynamic>>> _readLocalCache(
    SharedPreferences prefs,
    String userKey,
  ) async {
    if (userKey.isEmpty || userKey == 'guest') return <Map<String, dynamic>>[];
    final raw = prefs.getString(_prefsKeyFor(userKey));
    if (raw == null || raw.trim().isEmpty) return <Map<String, dynamic>>[];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
    } catch (_) {}
    return <Map<String, dynamic>>[];
  }

  /// Hydrates saved reels for the active user on startup/login so bookmark icons
  /// and SavedReelsScreen are immediately accurate after logout/re-login.
  static Future<List<Map<String, dynamic>>> syncFromServer({bool force = false}) async {
    final prefs = await SharedPreferences.getInstance();
    final identity = await UserAccountIdentity.resolve(prefs);

    if (identity.isGuest) {
      if (_cachedReels.isNotEmpty || _savedIds.isNotEmpty || _loadedUserKey.isNotEmpty) {
        clearSessionCache();
      }
      return <Map<String, dynamic>>[];
    }

    final bool accountChanged = _loadedUserKey != identity.userKey;
    if (accountChanged) {
      _loadedUserKey = identity.userKey;
      _hasSyncedServer = false;
      _cachedReels = await _readLocalCache(prefs, identity.userKey);
      _savedIds
        ..clear()
        ..addAll(_cachedReels.map(resolveReelId).where((id) => id.isNotEmpty));
      versionNotifier.value++;
    }

    if (!force && _hasSyncedServer) {
      return _cachedReels;
    }

    try {
      final queryParams = identity.toQueryParams();
      if (queryParams.isNotEmpty) {
        final uri = Uri.parse('${ApiConfig.baseUrl}/user/saved-reels')
            .replace(queryParameters: queryParams);
        final res = await http.get(uri).timeout(const Duration(seconds: 10));
        if (res.statusCode == 200) {
          final decoded = jsonDecode(res.body);
          final rawList = (decoded is Map && decoded['reels'] is List)
              ? decoded['reels'] as List
              : const [];

          // Guard against account switch mid-flight
          final latestIdentity = await UserAccountIdentity.resolve(prefs);
          if (latestIdentity.userKey != identity.userKey) {
            return _cachedReels;
          }

          final serverReels = rawList
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();

          _cachedReels = serverReels;
          _savedIds
            ..clear()
            ..addAll(serverReels.map(resolveReelId).where((id) => id.isNotEmpty));
          if (decoded is Map && decoded['savedIds'] is List) {
            for (final id in decoded['savedIds'] as List) {
              final s = id.toString().trim();
              if (s.isNotEmpty && s != 'null') _savedIds.add(s);
            }
          }
          _hasSyncedServer = true;
          await _writeLocalCache(prefs, identity.userKey, serverReels);
          versionNotifier.value++;
          return _cachedReels;
        }
      }
    } catch (e) {
      debugPrint('[SavedReelsService] syncFromServer error: $e');
    }

    return _cachedReels;
  }

  static Future<List<Map<String, dynamic>>> fetchSavedReels({
    bool forceRefresh = true,
  }) {
    return syncFromServer(force: forceRefresh);
  }

  /// Toggles bookmark state locally (optimistic) AND persists on the backend MySQL DB.
  static Future<void> toggleSave(
    Map<String, dynamic> reel, {
    required bool isSaved,
  }) async {
    final reelId = resolveReelId(reel);
    if (reelId.isEmpty) return;

    final prefs = await SharedPreferences.getInstance();
    final identity = await UserAccountIdentity.resolve(prefs);
    if (identity.isGuest) return;

    if (_loadedUserKey != identity.userKey) {
      _loadedUserKey = identity.userKey;
      _cachedReels = await _readLocalCache(prefs, identity.userKey);
      _savedIds
        ..clear()
        ..addAll(_cachedReels.map(resolveReelId).where((id) => id.isNotEmpty));
    }

    final updatedList = List<Map<String, dynamic>>.from(_cachedReels);
    final existingIdx = updatedList.indexWhere(
      (r) => resolveReelId(r) == reelId || isSameFeedPost(r, reel),
    );

    if (isSaved) {
      _savedIds.add(reelId);
      final cleaned = cleanFeedItemForJson(reel);
      cleaned['isSaved'] = true;
      cleaned['savedAt'] = DateTime.now().toIso8601String();
      if (existingIdx >= 0) {
        updatedList.removeAt(existingIdx);
      }
      updatedList.insert(0, cleaned);
    } else {
      _savedIds.remove(reelId);
      if (existingIdx >= 0) {
        updatedList.removeAt(existingIdx);
      }
    }

    _cachedReels = updatedList;
    await prefs.setBool('saved_reel_$reelId', isSaved);
    await prefs.setBool('saved_post_$reelId', isSaved);
    await _writeLocalCache(prefs, identity.userKey, updatedList);
    versionNotifier.value++;

    // Persist to backend MySQL so it survives logout & re-login across devices
    final numericId = int.tryParse(reelId);
    if (numericId != null && numericId > 0 && numericId < 100000000000) {
      try {
        await http
            .post(
              Uri.parse('${ApiConfig.baseUrl}/user/saved-reels/toggle'),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({
                'reelId': numericId,
                'isSaved': isSaved,
                ...identity.toBodyFields(),
              }),
            )
            .timeout(const Duration(seconds: 8));
      } catch (e) {
        debugPrint('[SavedReelsService] toggleSave backend sync error: $e');
      }
    }
  }
}
