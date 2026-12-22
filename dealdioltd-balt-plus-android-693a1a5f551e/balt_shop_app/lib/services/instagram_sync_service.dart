import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../api_config.dart';
import '../publish_reel_screen.dart';
import '../screens/instagram_sync_screen.dart';

class InstagramPendingReel {
  final int id;
  final String igMediaId;
  final String shortcode;
  final String permalink;
  final String sourceType;
  final String videoUrl;
  final String thumbnailUrl;
  final String caption;
  final DateTime? igTimestamp;
  final String status;

  const InstagramPendingReel({
    required this.id,
    required this.igMediaId,
    required this.shortcode,
    required this.permalink,
    required this.sourceType,
    required this.videoUrl,
    required this.thumbnailUrl,
    required this.caption,
    required this.igTimestamp,
    required this.status,
  });

  factory InstagramPendingReel.fromJson(Map<String, dynamic> json) {
    DateTime? parsedTs;
    final rawTs = (json['igTimestamp'] ?? json['createdAt'] ?? '').toString();
    if (rawTs.isNotEmpty) {
      parsedTs = DateTime.tryParse(rawTs)?.toLocal();
    }
    return InstagramPendingReel(
      id: (json['id'] is int) ? json['id'] as int : (int.tryParse(json['id']?.toString() ?? '') ?? 0),
      igMediaId: (json['igMediaId'] ?? '').toString(),
      shortcode: (json['shortcode'] ?? '').toString(),
      permalink: (json['permalink'] ?? '').toString(),
      sourceType: (json['sourceType'] ?? 'api_sync').toString(),
      videoUrl: (json['videoUrl'] ?? '').toString(),
      thumbnailUrl: (json['thumbnailUrl'] ?? '').toString(),
      caption: (json['caption'] ?? '').toString(),
      igTimestamp: parsedTs,
      status: (json['status'] ?? 'pending').toString(),
    );
  }
}

class InstagramConnectionStatus {
  final bool connected;
  final bool oauthConfigured;
  final String redirectUri;
  final String webhookUrl;
  final int pendingCount;
  final String igUsername;
  final String igProfilePic;
  final String igAccountType;
  final bool autoSyncEnabled;
  final DateTime? lastSyncedAt;

  const InstagramConnectionStatus({
    this.connected = false,
    this.oauthConfigured = false,
    this.redirectUri = '',
    this.webhookUrl = '',
    this.pendingCount = 0,
    this.igUsername = '',
    this.igProfilePic = '',
    this.igAccountType = 'BUSINESS',
    this.autoSyncEnabled = true,
    this.lastSyncedAt,
  });

  factory InstagramConnectionStatus.fromJson(Map<String, dynamic> json) {
    final acct = json['account'] is Map ? Map<String, dynamic>.from(json['account'] as Map) : null;
    DateTime? lastSync;
    if (acct?['lastSyncedAt'] != null) {
      lastSync = DateTime.tryParse(acct!['lastSyncedAt'].toString())?.toLocal();
    }
    return InstagramConnectionStatus(
      connected: json['connected'] == true,
      oauthConfigured: json['oauthConfigured'] == true,
      redirectUri: (json['redirectUri'] ?? '').toString(),
      webhookUrl: (json['webhookUrl'] ?? '').toString(),
      pendingCount: (json['pendingCount'] is int)
          ? json['pendingCount'] as int
          : (int.tryParse(json['pendingCount']?.toString() ?? '0') ?? 0),
      igUsername: (acct?['igUsername'] ?? '').toString(),
      igProfilePic: (acct?['igProfilePic'] ?? '').toString(),
      igAccountType: (acct?['igAccountType'] ?? 'BUSINESS').toString(),
      autoSyncEnabled: acct == null ? true : (acct['autoSyncEnabled'] != false),
      lastSyncedAt: lastSync,
    );
  }
}

class InstagramSyncService {
  InstagramSyncService._();
  static final InstagramSyncService instance = InstagramSyncService._();

  static const MethodChannel _shareChannel = MethodChannel('cherry_shop_share_intent');

  final ValueNotifier<int> pendingCountNotifier = ValueNotifier<int>(0);
  final ValueNotifier<InstagramConnectionStatus> statusNotifier =
      ValueNotifier<InstagramConnectionStatus>(const InstagramConnectionStatus());

  bool _listenersInitialized = false;
  bool _isHandlingSharedPayload = false;
  Timer? _foregroundPollTimer;

  Future<Map<String, String>> _buildAuthHeaders() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('jwtToken') ?? prefs.getString('auth_token') ?? prefs.getString('jwt_token') ?? '';
    return <String, String>{
      'Content-Type': 'application/json',
      if (token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  Future<Map<String, String>> _buildShopQueryParams() async {
    final prefs = await SharedPreferences.getInstance();
    final userId = prefs.getInt('user_id')?.toString() ?? prefs.getString('userId') ?? '';
    final username = (prefs.getString('userName') ?? prefs.getString('username') ?? '').trim();
    return <String, String>{
      if (userId.isNotEmpty) 'userId': userId,
      if (username.isNotEmpty) 'username': username,
    };
  }

  Future<InstagramConnectionStatus> fetchStatus() async {
    try {
      final headers = await _buildAuthHeaders();
      final query = await _buildShopQueryParams();
      final uri = Uri.parse('${ApiConfig.baseUrl}/instagram/status').replace(queryParameters: query);
      final resp = await http.get(uri, headers: headers).timeout(const Duration(seconds: 8));
      if (resp.statusCode == 200) {
        final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
        final st = InstagramConnectionStatus.fromJson(decoded);
        statusNotifier.value = st;
        pendingCountNotifier.value = st.pendingCount;
        return st;
      }
    } catch (e) {
      debugPrint('[InstagramSync] fetchStatus error: $e');
    }
    return statusNotifier.value;
  }

  Future<List<InstagramPendingReel>> fetchPendingReels() async {
    try {
      final headers = await _buildAuthHeaders();
      final query = await _buildShopQueryParams();
      final uri = Uri.parse('${ApiConfig.baseUrl}/instagram/pending').replace(queryParameters: query);
      final resp = await http.get(uri, headers: headers).timeout(const Duration(seconds: 10));
      if (resp.statusCode == 200) {
        final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
        final list = (decoded['pending'] as List<dynamic>? ?? [])
            .whereType<Map>()
            .map((e) => InstagramPendingReel.fromJson(Map<String, dynamic>.from(e)))
            .toList();
        pendingCountNotifier.value = list.length;
        return list;
      }
    } catch (e) {
      debugPrint('[InstagramSync] fetchPendingReels error: $e');
    }
    return const [];
  }

  Future<Map<String, dynamic>> fetchAuthUrl() async {
    final headers = await _buildAuthHeaders();
    final query = await _buildShopQueryParams();
    final uri = Uri.parse('${ApiConfig.baseUrl}/instagram/auth-url').replace(queryParameters: query);
    final resp = await http.get(uri, headers: headers).timeout(const Duration(seconds: 10));
    final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
    if (resp.statusCode >= 400) {
      throw Exception(decoded['error'] ?? 'Could not get Instagram connect link');
    }
    return decoded;
  }

  Future<Map<String, dynamic>> syncNow() async {
    final headers = await _buildAuthHeaders();
    final query = await _buildShopQueryParams();
    final uri = Uri.parse('${ApiConfig.baseUrl}/instagram/sync');
    final resp = await http
        .post(uri, headers: headers, body: jsonEncode(query))
        .timeout(const Duration(seconds: 45));
    final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
    if (resp.statusCode >= 400) {
      throw Exception(decoded['error'] ?? 'Instagram sync failed');
    }
    final pendingList = (decoded['pending'] as List<dynamic>? ?? [])
        .whereType<Map>()
        .map((e) => InstagramPendingReel.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    pendingCountNotifier.value = pendingList.length;
    await fetchStatus();
    return {
      'checked': decoded['checked'] ?? 0,
      'imported': decoded['imported'] ?? 0,
      'pending': pendingList,
    };
  }

  Future<void> setAutoSync(bool enabled) async {
    final headers = await _buildAuthHeaders();
    final query = await _buildShopQueryParams();
    await http
        .post(
          Uri.parse('${ApiConfig.baseUrl}/instagram/auto-sync'),
          headers: headers,
          body: jsonEncode({...query, 'enabled': enabled}),
        )
        .timeout(const Duration(seconds: 10));
    await fetchStatus();
  }

  Future<void> disconnect() async {
    final headers = await _buildAuthHeaders();
    final query = await _buildShopQueryParams();
    await http
        .post(
          Uri.parse('${ApiConfig.baseUrl}/instagram/disconnect'),
          headers: headers,
          body: jsonEncode(query),
        )
        .timeout(const Duration(seconds: 10));
    await fetchStatus();
  }

  Future<InstagramPendingReel> importFromUrl(String rawUrl) async {
    final headers = await _buildAuthHeaders();
    final query = await _buildShopQueryParams();
    final resp = await http
        .post(
          Uri.parse('${ApiConfig.baseUrl}/instagram/import-link'),
          headers: headers,
          body: jsonEncode({...query, 'url': rawUrl.trim()}),
        )
        .timeout(const Duration(seconds: 45));
    final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
    if (resp.statusCode >= 400 || decoded['reel'] == null) {
      throw Exception(decoded['error'] ?? 'Could not import Instagram reel');
    }
    final reel = InstagramPendingReel.fromJson(Map<String, dynamic>.from(decoded['reel'] as Map));
    unawaited(fetchStatus());
    return reel;
  }

  Future<void> markPublished(int pendingId, {int? publishedReelId}) async {
    try {
      final headers = await _buildAuthHeaders();
      final query = await _buildShopQueryParams();
      await http
          .post(
            Uri.parse('${ApiConfig.baseUrl}/instagram/pending/$pendingId/published'),
            headers: headers,
            body: jsonEncode({
              ...query,
              if (publishedReelId != null) 'publishedReelId': publishedReelId,
            }),
          )
          .timeout(const Duration(seconds: 10));
      unawaited(fetchStatus());
    } catch (e) {
      debugPrint('[InstagramSync] markPublished error: $e');
    }
  }

  Future<void> dismissPending(int pendingId) async {
    final headers = await _buildAuthHeaders();
    final query = await _buildShopQueryParams();
    final uri = Uri.parse('${ApiConfig.baseUrl}/instagram/pending/$pendingId')
        .replace(queryParameters: query);
    await http.delete(uri, headers: headers).timeout(const Duration(seconds: 10));
    unawaited(fetchStatus());
  }

  /// Downloads a remote reel MP4 to a local temp file so PublishReelScreen
  /// can preview, edit cover, attach deals, and publish identically to gallery reels.
  Future<String> _downloadFileLocally(String remoteUrl, String prefix, String ext) async {
    final tempDir = await getTemporaryDirectory();
    final outFile = File('${tempDir.path}/${prefix}_${DateTime.now().millisecondsSinceEpoch}$ext');
    final resp = await http.get(Uri.parse(remoteUrl)).timeout(const Duration(seconds: 45));
    if (resp.statusCode < 200 || resp.statusCode >= 300 || resp.bodyBytes.length < 1024) {
      throw Exception('Failed to download reel media (HTTP ${resp.statusCode})');
    }
    await outFile.writeAsBytes(resp.bodyBytes, flush: true);
    return outFile.path;
  }

  /// Extracts a first-frame JPG cover if no local thumbnail is already available.
  Future<String?> _extractLocalCoverFrame(String videoPath) async {
    try {
      final tempDir = await getTemporaryDirectory();
      final thumbPath = '${tempDir.path}/ig_cover_${DateTime.now().millisecondsSinceEpoch}.jpg';
      await FFmpegKit.execute('-y -i "$videoPath" -ss 00:00:00.200 -vframes 1 -q:v 2 "$thumbPath"');
      final f = File(thumbPath);
      if (f.existsSync() && f.lengthSync() > 500) {
        return f.path;
      }
    } catch (_) {}
    return null;
  }

  /// Opens directly into PublishReelScreen ("New reel") if exactly 1 auto-synced
  /// Instagram reel is waiting; otherwise opens InstagramSyncScreen.
  Future<void> openLatestOrSyncScreen(BuildContext context) async {
    final pending = await fetchPendingReels();
    if (!context.mounted) return;
    if (pending.length == 1) {
      final reel = pending.first;
      await openInPublishReelScreen(
        context,
        remoteVideoUrl: reel.videoUrl,
        thumbnailUrl: reel.thumbnailUrl,
        caption: reel.caption,
        instagramPendingId: reel.id,
      );
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const InstagramSyncScreen()),
    );
    unawaited(fetchStatus());
  }

  /// Downloads (if remote) and opens the exact "New reel" (PublishReelScreen)
  /// so the shop admin can review, edit caption/location, toggle Add deal, and Share.
  Future<void> openInPublishReelScreen(
    BuildContext context, {
    String? localVideoPath,
    String? remoteVideoUrl,
    String? thumbnailUrl,
    String caption = '',
    int? instagramPendingId,
  }) async {
    bool dialogShowing = false;
    void closeDialog() {
      if (dialogShowing && context.mounted) {
        dialogShowing = false;
        Navigator.of(context, rootNavigator: true).pop();
      }
    }

    try {
      String resolvedLocalVideo = (localVideoPath ?? '').trim();
      String? resolvedCoverPath;

      final bool needsDownload = resolvedLocalVideo.isEmpty || !File(resolvedLocalVideo).existsSync();
      if (needsDownload) {
        if (remoteVideoUrl == null || !remoteVideoUrl.startsWith('http')) {
          throw Exception('Video file is unavailable for this Instagram reel.');
        }
        if (context.mounted) {
          dialogShowing = true;
          showDialog(
            context: context,
            barrierDismissible: false,
            builder: (_) => PopScope(
              canPop: false,
              child: Dialog(
                backgroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 22, vertical: 24),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 26,
                        height: 26,
                        child: CircularProgressIndicator(color: Color(0xFFEF0028), strokeWidth: 2.6),
                      ),
                      SizedBox(width: 16),
                      Expanded(
                        child: Text(
                          'Preparing Instagram reel...',
                          style: TextStyle(
                            color: Colors.black87,
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }
        resolvedLocalVideo = await _downloadFileLocally(remoteVideoUrl, 'ig_publish_reel', '.mp4');
      }

      if (thumbnailUrl != null && thumbnailUrl.startsWith('http')) {
        try {
          resolvedCoverPath = await _downloadFileLocally(thumbnailUrl, 'ig_publish_thumb', '.jpg');
        } catch (_) {}
      }
      resolvedCoverPath ??= await _extractLocalCoverFrame(resolvedLocalVideo);

      closeDialog();
      if (!context.mounted) return;

      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => PublishReelScreen(
            mediaPath: resolvedLocalVideo,
            isVideo: true,
            coverPath: resolvedCoverPath,
            initialCaption: caption,
            instagramPendingId: instagramPendingId,
          ),
        ),
      );
      unawaited(fetchStatus());
    } catch (e) {
      closeDialog();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString().replaceFirst('Exception: ', '')),
            backgroundColor: const Color(0xFFEF0028),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  /// Initializes Android Share Sheet receiver + deep link listener once on HomeScreen.
  void initGlobalListeners(BuildContext Function() getContext) {
    if (_listenersInitialized) return;
    _listenersInitialized = true;

    // 1. Listen for warm Android Share Sheet pushes (Share -> Cherry Shop from Instagram)
    _shareChannel.setMethodCallHandler((call) async {
      if (call.method == 'onSharedPayload' && call.arguments is Map) {
        final payload = Map<String, dynamic>.from(call.arguments as Map);
        await _handleSharedPayload(getContext(), payload);
      }
    });

    // 2. Check cold-start OAuth callback / shared intent payload
    Future.delayed(const Duration(milliseconds: 500), () async {
      try {
        final dynamic initial = await _shareChannel.invokeMethod('getInitialSharedPayload');
        if (initial is Map) {
          final payload = Map<String, dynamic>.from(initial);
          final ctx = getContext();
          if (ctx.mounted) {
            await _handleSharedPayload(ctx, payload);
          }
        }
      } catch (_) {}
    });

    // 3. Periodically check for newly auto-synced Instagram reels while app is open
    _foregroundPollTimer?.cancel();
    _foregroundPollTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      unawaited(fetchStatus());
    });
  }

  Future<void> _handleSharedPayload(BuildContext context, Map<String, dynamic> payload) async {
    if (_isHandlingSharedPayload || !context.mounted) return;
    _isHandlingSharedPayload = true;
    try {
      final type = (payload['type'] ?? '').toString();
      final text = (payload['text'] ?? '').toString().trim();
      final localPath = (payload['path'] ?? '').toString().trim();

      if (type == 'oauth_callback') {
        final status = (payload['status'] ?? '').toString();
        final igUser = (payload['username'] ?? '').toString();
        unawaited(fetchStatus());
        if (context.mounted && status == 'success') {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                igUser.isNotEmpty
                    ? 'Connected Instagram @$igUser! Syncing your reels...'
                    : 'Instagram connected! Syncing your reels...',
              ),
              backgroundColor: const Color(0xFF059669),
              behavior: SnackBarBehavior.floating,
            ),
          );
          Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const InstagramSyncScreen()),
          );
        }
        return;
      }

      if (type == 'video' && localPath.isNotEmpty && File(localPath).existsSync()) {
        await openInPublishReelScreen(
          context,
          localVideoPath: localPath,
          caption: text,
        );
        return;
      }

      if (text.contains('instagram.com') || text.contains('instagr.am')) {
        bool showingLoader = false;
        if (context.mounted) {
          showingLoader = true;
          showDialog(
            context: context,
            barrierDismissible: false,
            builder: (_) => PopScope(
              canPop: false,
              child: Dialog(
                backgroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 22, vertical: 24),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 26,
                        height: 26,
                        child: CircularProgressIndicator(color: Color(0xFFEF0028), strokeWidth: 2.6),
                      ),
                      SizedBox(width: 16),
                      Expanded(
                        child: Text(
                          'Importing reel from Instagram...',
                          style: TextStyle(color: Colors.black87, fontSize: 15, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }
        try {
          final imported = await importFromUrl(text);
          if (showingLoader && context.mounted) {
            Navigator.of(context, rootNavigator: true).pop();
            showingLoader = false;
          }
          if (context.mounted) {
            await openInPublishReelScreen(
              context,
              remoteVideoUrl: imported.videoUrl,
              thumbnailUrl: imported.thumbnailUrl,
              caption: imported.caption,
              instagramPendingId: imported.id,
            );
          }
        } catch (e) {
          if (showingLoader && context.mounted) {
            Navigator.of(context, rootNavigator: true).pop();
          }
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(e.toString().replaceFirst('Exception: ', '')),
                backgroundColor: const Color(0xFFEF0028),
                behavior: SnackBarBehavior.floating,
                duration: const Duration(seconds: 5),
              ),
            );
          }
        }
      }
    } finally {
      _isHandlingSharedPayload = false;
    }
  }

  void disposeListeners() {
    _foregroundPollTimer?.cancel();
    _foregroundPollTimer = null;
    _listenersInitialized = false;
  }
}
