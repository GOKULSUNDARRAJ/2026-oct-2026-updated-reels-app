import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../api_config.dart';
import '../login_screen.dart';
import '../widgets/reel_player.dart';
import 'deal_subscription_service.dart';
import 'monetization_service.dart';

/// Centralized Global Account Status & Real-Time Event Manager.
class AccountStatusManager with WidgetsBindingObserver {
  static final AccountStatusManager instance = AccountStatusManager._internal();
  AccountStatusManager._internal();

  /// Global navigator key allowing dialogs and navigation from anywhere in the app
  static final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

  /// Global notifier broadcasting shop status changes to all active user app screens
  /// Payload: { 'shopId': int, 'username': String, 'status': 'active'|'suspended'|'deactivated' }
  final ValueNotifier<Map<String, dynamic>?> shopStatusNotifier = ValueNotifier<Map<String, dynamic>?>(null);

  bool _initialized = false;
  bool _isHandlingSuspension = false;
  Timer? _watchdogTimer;
  http.Client? _sseClient;
  bool _isConnectingSse = false;
  bool _sseActive = false;

  /// Initialize listeners and watchdog
  void init() {
    if (_initialized) return;
    _initialized = true;

    WidgetsBinding.instance.addObserver(this);
    startRealtimeStream();
    startWatchdog();
  }

  /// App lifecycle listener: revalidate account status immediately upon returning from background
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      debugPrint("LOGCAT_DEBUG: [AccountStatusManager] App resumed. Revalidating session status...");
      verifyCurrentSessionStatus();
      if (!_sseActive) {
        startRealtimeStream();
      }
    }
  }

  /// Extract identity from SharedPreferences, FirebaseAuth, and decoded JWT token fallback
  Map<String, String> _resolveIdentity(SharedPreferences prefs) {
    String myUserId = prefs.getInt('userId')?.toString() ?? prefs.getString('user_id')?.toString() ?? '';
    String myUsername = (prefs.getString('userName') ?? prefs.getString('username') ?? '').trim();
    String myEmail = (prefs.getString('userEmail') ?? prefs.getString('email') ?? '').trim();
    String myRole = (prefs.getString('userRole') ?? prefs.getString('role') ?? '').trim();

    if (myEmail.isEmpty) {
      try {
        myEmail = (FirebaseAuth.instance.currentUser?.email ?? '').trim();
      } catch (_) {}
    }

    final token = prefs.getString('jwtToken') ?? prefs.getString('auth_token') ?? prefs.getString('access_token') ?? prefs.getString('token');
    if (token != null && token.contains('.')) {
      try {
        final parts = token.split('.');
        if (parts.length >= 2) {
          final normalized = base64Url.normalize(parts[1]);
          final payload = jsonDecode(utf8.decode(base64Url.decode(normalized)));
          if (myUserId.isEmpty && payload['id'] != null) {
            myUserId = payload['id'].toString();
          }
          if (myUsername.isEmpty && payload['username'] != null) {
            myUsername = payload['username'].toString().trim();
          }
          if (myEmail.isEmpty && payload['email'] != null) {
            myEmail = payload['email'].toString().trim();
          }
          if (myRole.isEmpty && payload['role'] != null) {
            myRole = payload['role'].toString().trim();
          }
        }
      } catch (_) {}
    }

    return {
      'userId': myUserId,
      'username': myUsername,
      'email': myEmail,
      'role': myRole,
    };
  }

  /// Connect to backend Server-Sent Events (SSE) real-time event pipeline
  Future<void> startRealtimeStream() async {
    if (_isConnectingSse || _isHandlingSuspension) return;
    _isConnectingSse = true;

    try {
      final prefs = await SharedPreferences.getInstance();
      final identity = _resolveIdentity(prefs);
      final myUserId = identity['userId']!;
      final myUsername = identity['username']!;

      final uri = Uri.parse('${ApiConfig.baseUrl}/auth/realtime-events?userId=$myUserId&username=${Uri.encodeComponent(myUsername)}');
      debugPrint("LOGCAT_DEBUG: [AccountStatusManager] Connecting SSE stream to: $uri");

      _sseClient?.close();
      _sseClient = http.Client();

      final request = http.Request('GET', uri);
      request.headers['Accept'] = 'text/event-stream';
      request.headers['Cache-Control'] = 'no-cache';

      final response = await _sseClient!.send(request);
      _sseActive = true;
      _isConnectingSse = false;

      String currentEvent = 'message';
      response.stream
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen((line) {
        final trimmed = line.trim();
        if (trimmed.isEmpty) return;

        if (trimmed.startsWith('event:')) {
          currentEvent = trimmed.substring(6).trim();
        } else if (trimmed.startsWith('data:')) {
          final rawData = trimmed.substring(5).trim();
          _handleRawSseEvent(currentEvent, rawData);
          currentEvent = 'message';
        }
      }, onError: (err) {
        debugPrint("LOGCAT_DEBUG: [AccountStatusManager] SSE Stream error: $err");
        _sseActive = false;
        _scheduleSseReconnect();
      }, onDone: () {
        debugPrint("LOGCAT_DEBUG: [AccountStatusManager] SSE Stream closed");
        _sseActive = false;
        _scheduleSseReconnect();
      }, cancelOnError: true);
    } catch (e) {
      debugPrint("LOGCAT_DEBUG: [AccountStatusManager] Failed to connect SSE stream: $e");
      _isConnectingSse = false;
      _sseActive = false;
      _scheduleSseReconnect();
    }
  }

  void _scheduleSseReconnect() {
    if (_isHandlingSuspension) return;
    Timer(const Duration(seconds: 4), () {
      if (!_sseActive && !_isHandlingSuspension) {
        startRealtimeStream();
      }
    });
  }

  /// Parse and process incoming SSE real-time events
  void _handleRawSseEvent(String event, String rawData) {
    debugPrint("LOGCAT_DEBUG: [AccountStatusManager] Received SSE event='$event', data='$rawData'");
    try {
      final Map<String, dynamic> data = jsonDecode(rawData);
      if (event == 'policy_updated') {
        unawaited(MonetizationService.instance.fetchConfig(forceRefresh: true));
        unawaited(DealSubscriptionService.instance.refreshFromServer());
        return;
      }
      if (event == 'subscription_updated') {
        unawaited(_handleSubscriptionUpdatedEvent(data));
        return;
      }
      if (event == 'account_status_changed' || event == 'shop_status_changed' || data.containsKey('status')) {
        handleStatusChangeEvent(data);
      }
    } catch (e) {
      debugPrint("LOGCAT_DEBUG: [AccountStatusManager] SSE parse error: $e");
    }
  }

  Future<void> _handleSubscriptionUpdatedEvent(Map<String, dynamic> data) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final identity = _resolveIdentity(prefs);
      final myUid = identity['userId']!.trim();
      final myEmail = identity['email']!.trim().toLowerCase();
      final myPhoneDigits = (prefs.getString('userPhone') ?? prefs.getString('userMobile') ?? '')
          .replaceAll(RegExp(r'[^0-9]'), '');
      final myPhoneLast10 = myPhoneDigits.length > 10
          ? myPhoneDigits.substring(myPhoneDigits.length - 10)
          : myPhoneDigits;

      final evUid = (data['userId'] ?? '').toString().trim();
      final evEmail = (data['email'] ?? '').toString().trim().toLowerCase();
      final evUserKey = (data['userKey'] ?? '').toString().trim().toLowerCase();
      final evPhoneDigits = (data['phone'] ?? '').toString().replaceAll(RegExp(r'[^0-9]'), '');
      final evPhoneLast10 = evPhoneDigits.length > 10
          ? evPhoneDigits.substring(evPhoneDigits.length - 10)
          : evPhoneDigits;

      final bool matches =
          (evUid.isNotEmpty && myUid.isNotEmpty && evUid == myUid) ||
          (evEmail.isNotEmpty && myEmail.isNotEmpty && evEmail == myEmail) ||
          (evUserKey.isNotEmpty && myEmail.isNotEmpty && evUserKey == 'email:$myEmail') ||
          (evPhoneLast10.length >= 7 && myPhoneLast10.length >= 7 && evPhoneLast10 == myPhoneLast10) ||
          (evUid.isEmpty && evEmail.isEmpty && evUserKey.isEmpty && evPhoneLast10.isEmpty);

      if (matches) {
        debugPrint("LOGCAT_DEBUG: [AccountStatusManager] Instant subscription_updated SSE matched current user — refreshing DealSubscriptionService!");
        await DealSubscriptionService.instance.refreshFromServer();
      }
    } catch (e) {
      debugPrint("LOGCAT_DEBUG: [AccountStatusManager] subscription_updated error: $e");
    }
  }

  /// Centralized handler for real-time status change payload (from SSE or FCM)
  Future<void> handleStatusChangeEvent(Map<String, dynamic> data) async {
    final status = (data['status'] ?? '').toString().toLowerCase().trim();
    if (status.isEmpty) return;

    final targetUsername = (data['username'] ?? data['userName'] ?? '').toString().toLowerCase().trim();
    final targetUserId = data['userId'] != null ? data['userId'].toString().trim() : (data['shopId'] != null ? data['shopId'].toString().trim() : null);
    final targetEmail = (data['email'] ?? '').toString().toLowerCase().trim();
    final reason = data['reason'] != null && data['reason'].toString().trim().isNotEmpty ? data['reason'].toString().trim() : null;

    final prefs = await SharedPreferences.getInstance();
    final identity = _resolveIdentity(prefs);
    final myUsername = identity['username']!.toLowerCase();
    final rawMyUserId = identity['userId']!;
    final myEmail = identity['email']!.toLowerCase();
    final myRole = identity['role']!.toLowerCase();

    // Check if this status change targets the CURRENT logged-in account
    bool isMe = false;
    if (targetUserId != null && targetUserId.isNotEmpty && rawMyUserId.isNotEmpty && targetUserId == rawMyUserId) {
      isMe = true;
    } else if (targetUsername.isNotEmpty && myUsername.isNotEmpty && targetUsername == myUsername) {
      isMe = true;
    } else if (targetEmail.isNotEmpty && myEmail.isNotEmpty && targetEmail == myEmail) {
      isMe = true;
    }

    // Bypass check for super-admin
    if (myUsername == 'admin123' || myRole == 'admin' || myEmail == 'admin123@gmail.com') {
      isMe = false;
    }

    if (isMe) {
      if (status == 'suspended' || status == 'deactivated') {
        debugPrint("LOGCAT_DEBUG: [AccountStatusManager] CURRENT ACCOUNT $status by Admin! Triggering instant logout.");
        triggerImmediateLogoutDialog(status: status, reason: reason);
      }
    } else {
      // Broadcast to all active screens in User App to immediately purge content
      debugPrint("LOGCAT_DEBUG: [AccountStatusManager] Broadcasting shop status change for '$targetUsername' (status=$status)");
      shopStatusNotifier.value = {
        'shopId': targetUserId,
        'username': targetUsername,
        'status': status,
        'timestamp': DateTime.now().millisecondsSinceEpoch,
      };
      if (status == 'suspended' || status == 'deactivated') {
        verifyCurrentSessionStatus();
      }
    }
  }

  /// High-frequency watchdog periodically verifying live account status via /verify-session
  void startWatchdog() {
    _watchdogTimer?.cancel();
    _watchdogTimer = Timer.periodic(const Duration(milliseconds: 2000), (_) {
      verifyCurrentSessionStatus();
    });
  }

  /// Verify session with backend
  Future<void> verifyCurrentSessionStatus() async {
    if (_isHandlingSuspension) return;

    try {
      final prefs = await SharedPreferences.getInstance();
      final identity = _resolveIdentity(prefs);
      final token = prefs.getString('jwtToken') ?? prefs.getString('auth_token') ?? prefs.getString('access_token') ?? prefs.getString('token');
      final email = identity['email']!;
      final username = identity['username']!;
      final userId = identity['userId']!;
      final role = identity['role']!;

      if (username.toLowerCase() == 'admin123' || email.toLowerCase() == 'admin123@gmail.com' || role.toLowerCase() == 'admin') {
        return;
      }

      if ((token == null || token.isEmpty) && email.isEmpty && username.isEmpty && userId.isEmpty) {
        return;
      }

      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/auth/verify-session'),
        headers: {
          'Content-Type': 'application/json',
          if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
        },
        body: jsonEncode({
          if (userId.isNotEmpty) 'userId': int.tryParse(userId) ?? userId,
          'username': username,
          'email': email,
        }),
      ).timeout(const Duration(seconds: 4));

      if (response.statusCode == 403 || response.statusCode == 401 || response.statusCode == 404) {
        final bodyStr = response.body.toLowerCase();
        if (bodyStr.contains('suspended') || bodyStr.contains('account_suspended')) {
          String? reason;
          try {
            final data = jsonDecode(response.body);
            reason = data['reason'] != null && data['reason'].toString().trim().isNotEmpty ? data['reason'].toString().trim() : null;
          } catch (_) {}
          triggerImmediateLogoutDialog(status: 'suspended', reason: reason);
        } else if (bodyStr.contains('deactivated') || bodyStr.contains('account_deactivated')) {
          String? reason;
          try {
            final data = jsonDecode(response.body);
            reason = data['reason'] != null && data['reason'].toString().trim().isNotEmpty ? data['reason'].toString().trim() : null;
          } catch (_) {}
          triggerImmediateLogoutDialog(status: 'deactivated', reason: reason);
        } else if (bodyStr.contains('account_deleted') || bodyStr.contains('"deleted":true')) {
          triggerImmediateLogoutDialog(status: 'deleted');
        }
      }
    } catch (_) {}
  }

  /// Instantly halts playback, wipes local session, and displays the blocking alert popup
  void triggerImmediateLogoutDialog({required String status, String? reason}) async {
    if (_isHandlingSuspension) return;
    _isHandlingSuspension = true;

    // 1. Stop all video & audio playback across the entire app
    try {
      ReelAudioManager.stopAll();
      FeedVideoManager.stopAll();
    } catch (_) {}

    // 2. Securely wipe local authentication session & tokens & Firebase session
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.clear();
      await FirebaseAuth.instance.signOut();
    } catch (e) {
      debugPrint("Error clearing preferences on logout: $e");
    }

    // 3. Close SSE connection
    try {
      _sseClient?.close();
      _sseActive = false;
    } catch (_) {}

    // 4. Cancel watchdog timer
    _watchdogTimer?.cancel();

    final statusLower = status.toLowerCase();
    final isSuspended = statusLower == 'suspended';
    final isDeleted = statusLower == 'deleted';
    final dialogTitle = isSuspended
        ? 'Account Suspended'
        : (isDeleted ? 'Account Deleted' : 'Account Deactivated');

    final String baseMessage = isSuspended
        ? 'Your account has been suspended by the administrator. You have been logged out. Please contact support for assistance.'
        : (isDeleted
            ? 'Your account has been deleted by the administrator. You have been logged out.'
            : 'Your account has been deactivated. You have been logged out.');

    final String finalMessage = (reason != null && reason.isNotEmpty)
        ? '$baseMessage\n\nReason: $reason'
        : baseMessage;

    // 5. Display the blocking alert popup on the root navigator context (works across any screen!)
    final context = navigatorKey.currentContext;
    if (context != null) {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (ctx) {
          return PopScope(
            canPop: false,
            child: AlertDialog(
              backgroundColor: const Color(0xFF1E1E1E),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(
                  color: (isSuspended || isDeleted) ? Colors.redAccent.withOpacity(0.5) : Colors.orangeAccent.withOpacity(0.5),
                  width: 1.5,
                ),
              ),
              title: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: ((isSuspended || isDeleted) ? Colors.redAccent : Colors.orangeAccent).withOpacity(0.15),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      (isSuspended || isDeleted) ? Icons.block_rounded : Icons.power_settings_new_rounded,
                      color: (isSuspended || isDeleted) ? Colors.redAccent : Colors.orangeAccent,
                      size: 28,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      dialogTitle,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              content: Text(
                finalMessage,
                style: const TextStyle(
                  color: Color(0xFFCCCCCC),
                  fontSize: 14,
                  height: 1.45,
                ),
              ),
              actions: [
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () {
                      _isHandlingSuspension = false;
                      navigatorKey.currentState?.pushAndRemoveUntil(
                        MaterialPageRoute(
                          builder: (_) => const LoginScreen(initialIsSignUp: false),
                        ),
                        (route) => false,
                      );
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: (isSuspended || isDeleted) ? Colors.redAccent : const Color(0xFFFFB800),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      elevation: 0,
                    ),
                    child: const Text(
                      'OK',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      );
    } else {
      // Fallback if context is not yet available: redirect directly to LoginScreen
      _isHandlingSuspension = false;
      navigatorKey.currentState?.pushAndRemoveUntil(
        MaterialPageRoute(
          builder: (_) => const LoginScreen(initialIsSignUp: false),
        ),
        (route) => false,
      );
    }
  }

  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _watchdogTimer?.cancel();
    _sseClient?.close();
  }
}
