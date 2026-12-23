import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Result model representing the outcome of a MyDD Points authentication attempt.
class MyDDAuthResult {
  final bool success;
  final String? accessToken;
  final String? refreshToken;
  final String? userId;
  final String? userName;
  final String? userEmail;
  final String? userPhoto;
  final String? userQRCode;
  final String? userQRuuid;
  final String? smsType;
  final String? errorType;
  final String? resolvedBaseUrl;
  final String? errorMessage;
  final Map<String, dynamic>? rawResponse;

  MyDDAuthResult({
    required this.success,
    this.accessToken,
    this.refreshToken,
    this.userId,
    this.userName,
    this.userEmail,
    this.userPhoto,
    this.userQRCode,
    this.userQRuuid,
    this.smsType,
    this.errorType,
    this.resolvedBaseUrl,
    this.errorMessage,
    this.rawResponse,
  });
}

/// Service connecting Reels App to MyDD Points native API
/// Reference native app: dealdioltd-dd-point-android-f82a30d4054d
/// - Default BASE_URL: https://dealdio.com/ddapp_v3_test/
/// - Dynamically configurable from Reels Super Admin -> Settings -> MyDD Points API Base URL
/// - UrlConstant.URL_CHECK_REGISTER: checkRegisterV1
/// - KeyConstant: client_id=dealDio, client_secret=de@lDiONgR, grant_type=password
class MyDDAuthService {
  static const String defaultBaseUrl = 'https://dealdio.com/ddapp_v3_test/';
  static const String _adminBaseUrlPrefsKey = 'admin_mydd_base_url_v1';

  static String _configuredBaseUrl = defaultBaseUrl;

  /// Active MyDD Points API base URL (remotely configurable from Super Admin).
  static String get baseUrl => _configuredBaseUrl;

  static List<String> get _baseUrls => [_configuredBaseUrl];

  static String _normalizeBaseUrl(String? raw) {
    String s = (raw ?? '').trim();
    if (s.isEmpty) return defaultBaseUrl;
    if (!s.startsWith('http://') && !s.startsWith('https://')) {
      s = 'https://$s';
    }
    final uri = Uri.tryParse(s);
    if (uri == null || !uri.hasAuthority) return defaultBaseUrl;
    if (!s.endsWith('/')) s = '$s/';
    return s;
  }

  /// Loads cached Super Admin MyDD Base URL on cold startup before any MyDD call.
  /// If a previous session token was saved for a different MyDD host/path, clears
  /// the stale token so the app cleanly authenticates against the configured server.
  static Future<void> initConfiguredBaseUrl() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final cached = prefs.getString(_adminBaseUrlPrefsKey);
      final normalized = _normalizeBaseUrl(cached);
      _configuredBaseUrl = normalized;
      await _reconcileSessionBaseUrl(prefs, normalized);
      debugPrint('[MyDDAuth] Initialized MyDD baseUrl: $_configuredBaseUrl');
    } catch (e) {
      debugPrint('[MyDDAuth] initConfiguredBaseUrl warning: $e');
    }
  }

  /// Applies & persists the live Super Admin MyDD Base URL from `/api/monetization/config`.
  static Future<void> applyConfiguredBaseUrl(String? rawUrl) async {
    final normalized = _normalizeBaseUrl(rawUrl);
    final changed = normalized != _configuredBaseUrl;
    _configuredBaseUrl = normalized;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_adminBaseUrlPrefsKey, normalized);
      await _reconcileSessionBaseUrl(prefs, normalized);
      if (changed) {
        clearRateLimitState();
        debugPrint('[MyDDAuth] Updated MyDD baseUrl from Super Admin: $_configuredBaseUrl');
      }
    } catch (e) {
      debugPrint('[MyDDAuth] applyConfiguredBaseUrl warning: $e');
    }
  }

  static Future<void> _reconcileSessionBaseUrl(
    SharedPreferences prefs,
    String activeBase,
  ) async {
    final prevSessionBase = (prefs.getString('mydd_v3_base_url') ?? '').trim();
    if (prevSessionBase.isNotEmpty && _normalizeBaseUrl(prevSessionBase) != activeBase) {
      await prefs.setString('mydd_v3_base_url', activeBase);
      await prefs.remove('mydd_v3_access_token');
      await prefs.remove('mydd_access_token');
      await prefs.remove('mydd_refresh_token');
      debugPrint('[MyDDAuth] Cleared stale MyDD tokens after server switch ($prevSessionBase -> $activeBase)');
    }
  }

  static const String _endpoint = 'checkRegisterV1';
  static const String _clientId = 'dealDio';
  static const String _clientSecret = 'de@lDiONgR';
  static const String _grantType = 'password';

  static DateTime? _rateLimitedUntil;
  static String? lastWalletAuthError;

  static bool get isRateLimited =>
      _rateLimitedUntil != null && DateTime.now().isBefore(_rateLimitedUntil!);

  static void clearRateLimitState() {
    _rateLimitedUntil = null;
    lastWalletAuthError = null;
  }

  /// Generates & persists a stable 16-char lowercase hex device ID matching
  /// Android's Settings.Secure.ANDROID_ID used by the native MyDD Points app.
  static Future<String> _getOrCreateStableDeviceId() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final existing = (prefs.getString('mydd_device_id') ?? '').trim();
      if (existing.length == 16 && RegExp(r'^[0-9a-f]+$').hasMatch(existing)) {
        return existing;
      }
      final rng = Random.secure();
      final created = List.generate(
        16,
        (_) => rng.nextInt(16).toRadixString(16),
      ).join();
      await prefs.setString('mydd_device_id', created);
      return created;
    } catch (_) {
      return '5ca7b0f165fa8369';
    }
  }

  /// Fetches the live Firebase Cloud Messaging device token for MyDD checkRegisterV1
  /// (matching SignUpActivity.kt / VerifyNumber.kt).
  static Future<String> _getLiveFcmToken() async {
    try {
      final token = await FirebaseMessaging.instance
          .getToken()
          .timeout(const Duration(seconds: 4));
      if (token != null && token.trim().isNotEmpty) {
        return token.trim();
      }
    } catch (e) {
      debugPrint('[MyDDAuth] FCM token fetch note: $e');
    }
    return '';
  }

  static Future<List<String>> _orderedWalletBaseUrls() async {
    return [baseUrl];
  }

  /// Helper to split a phone string like "+449944510661" or "+919944510661" into
  /// (localMobile, countryId) matching SPAR / MyDD country IDs.
  static Map<String, String> _normalizeMobileAndCountry(String rawMobile, String? rawCountryCode, String fallbackCountryId) {
    String cleaned = rawMobile.replaceAll(RegExp(r'[\s\-()]+'), '').trim();
    String resolvedCountryId = fallbackCountryId;

    if (cleaned.startsWith('+44')) {
      cleaned = cleaned.substring(3);
      resolvedCountryId = '228';
    } else if (cleaned.startsWith('0044')) {
      cleaned = cleaned.substring(4);
      resolvedCountryId = '228';
    } else if (cleaned.startsWith('+91')) {
      cleaned = cleaned.substring(3);
      resolvedCountryId = '97';
    } else if (cleaned.startsWith('0091')) {
      cleaned = cleaned.substring(4);
      resolvedCountryId = '97';
    } else if (cleaned.startsWith('+94')) {
      cleaned = cleaned.substring(3);
      resolvedCountryId = '203';
    } else if (cleaned.startsWith('0094')) {
      cleaned = cleaned.substring(4);
      resolvedCountryId = '203';
    } else if (cleaned.startsWith('+1')) {
      cleaned = cleaned.substring(2);
      resolvedCountryId = '229';
    } else if (cleaned.startsWith('+')) {
      cleaned = cleaned.substring(1);
    } else if (rawCountryCode != null && rawCountryCode.trim().isNotEmpty) {
      final cc = rawCountryCode.replaceAll('+', '').trim();
      if (cc == '44') resolvedCountryId = '228';
      if (cc == '91') resolvedCountryId = '97';
      if (cc == '94') resolvedCountryId = '203';
      if (cc == '1') resolvedCountryId = '229';
    }

    return {'mobile': cleaned, 'countryId': resolvedCountryId};
  }

  /// Authenticate or register user with phone number and optional verificationId / referralCode against SPAR / MyDD Points API
  static Future<MyDDAuthResult> loginWithPhone({
    required String mobile,
    required String countryCode,
    String countryId = '228',
    bool forceCountryId = false,
    String? name,
    String? referralCode,
    String? verificationId,
    String? deviceId,
  }) async {
    if (isRateLimited) {
      debugPrint('[MyDDAuth] Skipping checkRegisterV1 during rate-limit cooldown until $_rateLimitedUntil');
      return MyDDAuthResult(
        success: false,
        errorMessage: 'Too many requests to DD server. Please wait a moment and try again.',
      );
    }

    final norm = _normalizeMobileAndCountry(mobile, countryCode, countryId);
    final cleanMobile = norm['mobile']!;
    final resolvedCountryId = forceCountryId ? countryId : norm['countryId']!;
    final devId = (deviceId != null && deviceId.trim().isNotEmpty)
        ? deviceId.trim()
        : await _getOrCreateStableDeviceId();
    final fcmToken = await _getLiveFcmToken();
    final mobileType = (!kIsWeb && Platform.isIOS) ? 'I' : 'A';
    final submittedName = (name ?? '').trim();
    final effectiveName = submittedName.isNotEmpty
        ? submittedName
        : 'User_${cleanMobile.length > 4 ? cleanMobile.substring(cleanMobile.length - 4) : cleanMobile}';

    String? lastErrorMessage;

    // Strictly use the Super Admin configured MyDD Points API base URL.
    final authBaseUrls = [baseUrl];

    for (final baseUrl in authBaseUrls) {
      try {
        final url = Uri.parse('$baseUrl$_endpoint');
        debugPrint('[MyDDAuth] Attempting Phone Login at: $url for mobile: $cleanMobile, countryId: $resolvedCountryId, deviceID: $devId');

        // Match CheckRegistrationTask.java + VerifyNumber.kt exactly
        // Send empty name/userName when not entered so MyDD preserves existing userName.
        final req = http.MultipartRequest('POST', url);
        req.headers['Accept'] = 'application/json';
        req.headers['User-Agent'] = 'okhttp/4.9.0';
        req.fields.addAll({
          'inputToken': '',
          'grant_type': _grantType,
          'client_id': _clientId,
          'client_secret': _clientSecret,
          'userCountry': resolvedCountryId,
          'userMobile': cleanMobile,
          'deviceID': devId,
          'mobileType': mobileType,
          'userType': '1',
          'device_token': fcmToken,
          'device_mode': '1',
          'password': '',
          'name': submittedName,
          'userName': submittedName,
          'referalCode': referralCode?.trim() ?? '',
          'userEmail': '',
          'email': '',
          'userfile': '',
          'verificationID': verificationId ?? '',
        });

        final streamed = await req.send().timeout(const Duration(seconds: 12));
        final response = await http.Response.fromStream(streamed);

        debugPrint('[MyDDAuth] Phone Login status: ${response.statusCode}, response: ${response.body}');

        if (response.statusCode == 200 || response.statusCode == 201) {
          final dynamic parsed = jsonDecode(response.body);
          if (parsed is Map<String, dynamic>) {
            final bool statusTrue = parsed['status'] == true ||
                parsed['status'] == 'true' ||
                parsed['status'] == 1 ||
                parsed['result'] == true ||
                parsed['result'] == 'true';

            final String? errorType = parsed['error_type']?.toString();
            final dynamic responseData = parsed['response'];

            final bool isSuccess = (statusTrue || errorType == '200' || errorType == '201' || errorType == '202') &&
                responseData is Map<String, dynamic> &&
                (responseData['access_token'] != null || responseData['userId'] != null);

            if (isSuccess) {
              _rateLimitedUntil = null;
              lastWalletAuthError = null;
              final Map<String, dynamic> userMap = responseData;
              return MyDDAuthResult(
                success: true,
                accessToken: userMap['access_token']?.toString(),
                refreshToken: userMap['refresh_token']?.toString(),
                userId: userMap['userId']?.toString(),
                userName: userMap['userName']?.toString() ?? effectiveName,
                userEmail: userMap['userEmail']?.toString(),
                userPhoto: userMap['userPhoto']?.toString(),
                userQRCode: userMap['userQRCode']?.toString() ?? userMap['userQRuuid']?.toString(),
                userQRuuid: userMap['userQRuuid']?.toString() ?? userMap['userQRCode']?.toString(),
                smsType: userMap['smsType']?.toString(),
                errorType: errorType,
                resolvedBaseUrl: baseUrl,
                rawResponse: parsed,
              );
            } else {
              final String msg = (parsed['message']?.toString() ?? '').trim();
              final lowerMsg = msg.toLowerCase();
              if (lowerMsg.contains('(tm)') || lowerMsg.contains('support team')) {
                _rateLimitedUntil = DateTime.now().add(const Duration(seconds: 90));
                lastWalletAuthError = 'rate_limited';
                debugPrint('[MyDDAuth] Rate-limited by DD server ($msg). Backing off for 90s.');
                return MyDDAuthResult(
                  success: false,
                  errorType: errorType,
                  errorMessage: msg.isNotEmpty ? msg : 'Rate limited by DD server',
                  rawResponse: parsed,
                );
              }
              if (msg.isNotEmpty) {
                lastErrorMessage = msg;
              }
              // Server returned a definitive HTTP 200 JSON response; do not hammer backup URLs
              break;
            }
          }
        } else {
          lastErrorMessage =
              'Local SMS server error (HTTP ${response.statusCode}) at $baseUrl';
        }
      } catch (e) {
        debugPrint('[MyDDAuth] Phone login error on $baseUrl: $e');
        lastErrorMessage = 'Unable to reach Local SMS server ($baseUrl).';
      }
    }

    return MyDDAuthResult(
      success: false,
      errorMessage: lastErrorMessage ?? 'Phone verification failed. Please try again.',
    );
  }

  /// Verifies the 4-digit LocalSMS OTP sent by MyDD (`smsType == "1"`).
  /// Reference: VerifyOTPForLocalSmsActivity.kt -> LoadInterface.kt (`POST secure/numberVerification`)
  ///
  /// Passing the pending `accessToken` from `checkRegisterV1` + `verificationCode`
  /// activates the token on the DD server (`error_type: "201"`, `userId`, `userName`, etc.)
  /// so `getMyPointListV3` returns all live wallet cards immediately!
  static Future<MyDDAuthResult> verifyLocalSmsOtp({
    required String accessToken,
    required String verificationCode,
    String? preferredBaseUrl,
  }) async {
    final cleanToken =
        accessToken.replaceFirst(RegExp(r'^Bearer\s+', caseSensitive: false), '').trim();
    final targetBase = (preferredBaseUrl != null && preferredBaseUrl.trim().isNotEmpty)
        ? preferredBaseUrl.trim()
        : baseUrl;

    try {
      final url = Uri.parse('${targetBase}secure/numberVerification');
      debugPrint('[MyDDAuth] Verifying LocalSMS OTP at: $url');
      final response = await http.post(
        url,
        headers: {
          'Content-Type': 'application/x-www-form-urlencoded',
          'Accept': 'application/json',
          'User-Agent': 'okhttp/4.9.0',
          'Authorization': 'Bearer $cleanToken',
        },
        body: {
          'verificationCode': verificationCode.trim(),
        },
      ).timeout(const Duration(seconds: 12));

      debugPrint('[MyDDAuth] NumberVerification status: ${response.statusCode}, body: ${response.body}');

      if (response.statusCode == 200 || response.statusCode == 201) {
        final dynamic parsed = jsonDecode(response.body);
        if (parsed is Map<String, dynamic>) {
          final String errType = parsed['error_type']?.toString() ?? '';
          final bool statusTrue = parsed['status'] == true ||
              parsed['status'] == 'true' ||
              parsed['status'] == 1;
          final dynamic respObj = parsed['response'];

          if ((errType == '201' || errType == '200' || statusTrue) &&
              respObj is Map<String, dynamic>) {
            lastWalletAuthError = null;
            return MyDDAuthResult(
              success: true,
              accessToken: cleanToken,
              userId: respObj['userId']?.toString(),
              userName: respObj['userName']?.toString(),
              userEmail: respObj['userEmail']?.toString(),
              userPhoto: respObj['userPhoto']?.toString(),
              userQRCode: respObj['userQRCode']?.toString() ?? respObj['userQRuuid']?.toString(),
              userQRuuid: respObj['userQRuuid']?.toString() ?? respObj['userQRCode']?.toString(),
              errorType: errType,
              resolvedBaseUrl: targetBase,
              rawResponse: parsed,
            );
          }

          final String msg = (parsed['message']?.toString() ?? '').trim();
          return MyDDAuthResult(
            success: false,
            errorType: errType,
            errorMessage: msg.isNotEmpty
                ? msg
                : 'Invalid verification code. Please check your SMS OTP and try again.',
            rawResponse: parsed,
          );
        }
      } else if (response.statusCode == 401) {
        return MyDDAuthResult(
          success: false,
          errorType: '401',
          errorMessage:
              'Verification session expired. Please tap Resend to get a new code.',
        );
      }
    } catch (e) {
      debugPrint('[MyDDAuth] verifyLocalSmsOtp error: $e');
      return MyDDAuthResult(
        success: false,
        errorMessage: 'Network error while verifying OTP. Please try again.',
      );
    }

    return MyDDAuthResult(
      success: false,
      errorMessage: 'Unable to verify OTP. Please try again.',
    );
  }

  /// Resends the MyDD LocalSMS OTP (`POST secure/reSendVerificationCode`).
  static Future<String?> resendLocalSmsOtp({
    required String accessToken,
    String? preferredBaseUrl,
  }) async {
    final cleanToken =
        accessToken.replaceFirst(RegExp(r'^Bearer\s+', caseSensitive: false), '').trim();
    final targetBase = (preferredBaseUrl != null && preferredBaseUrl.trim().isNotEmpty)
        ? preferredBaseUrl.trim()
        : baseUrl;

    try {
      final url = Uri.parse('${targetBase}secure/reSendVerificationCode');
      final response = await http.post(
        url,
        headers: {
          'Content-Type': 'application/x-www-form-urlencoded',
          'Accept': 'application/json',
          'User-Agent': 'okhttp/4.9.0',
          'Authorization': 'Bearer $cleanToken',
        },
      ).timeout(const Duration(seconds: 12));

      debugPrint('[MyDDAuth] reSendVerificationCode status: ${response.statusCode}, body: ${response.body}');
      if (response.statusCode == 200 || response.statusCode == 201) {
        final dynamic parsed = jsonDecode(response.body);
        if (parsed is Map<String, dynamic>) {
          return parsed['message']?.toString() ?? 'Verification code resent.';
        }
      }
    } catch (e) {
      debugPrint('[MyDDAuth] resendLocalSmsOtp error: $e');
    }
    return null;
  }

  /// Authenticate user with email/mobile and password against MyDD Points API
  static Future<MyDDAuthResult> login({
    required String emailOrMobile,
    required String password,
    String? deviceId,
  }) async {
    final cleanInput = emailOrMobile.trim();
    final cleanPassword = password;
    final devId = deviceId ?? 'balt_reels_dev_${DateTime.now().millisecondsSinceEpoch}';

    String? lastErrorMessage;

    for (final baseUrl in _baseUrls) {
      try {
        final url = Uri.parse('$baseUrl$_endpoint');
        debugPrint('[MyDDAuth] Attempting MyDD Points login at: $url for: $cleanInput');

        final response = await http.post(
          url,
          headers: {
            'Content-Type': 'application/x-www-form-urlencoded',
            'Accept': 'application/json',
          },
          body: {
            'grant_type': _grantType,
            'client_id': _clientId,
            'client_secret': _clientSecret,
            'email': cleanInput,
            'password': cleanPassword,
            'userMobile': cleanInput,
            'userCountry': '44',
            'name': cleanInput.contains('@') ? cleanInput.split('@').first : cleanInput,
            'userName': cleanInput.contains('@') ? cleanInput.split('@').first : cleanInput,
            'deviceID': devId,
            'mobileType': 'A',
            'userType': '1',
            'device_token': '',
            'device_mode': '1',
            'userEmail': cleanInput,
            'inputToken': '',
            'socialLoginInputToken': '',
            'userfile': '',
            'referalCode': '',
            'verificationID': '',
          },
        ).timeout(const Duration(seconds: 3));

        debugPrint('[MyDDAuth] Status ${response.statusCode}, response: ${response.body}');

        if (response.statusCode == 200 || response.statusCode == 201) {
          final dynamic parsed = jsonDecode(response.body);
          if (parsed is Map<String, dynamic>) {
            final bool statusTrue = parsed['status'] == true ||
                parsed['status'] == 'true' ||
                parsed['status'] == 1 ||
                parsed['result'] == true ||
                parsed['result'] == 'true';

            final String? errorType = parsed['error_type']?.toString();
            final dynamic responseData = parsed['response'];

            // In DD Point, success returns error_type: "200" and response object with tokens and user details
            final bool isSuccess = (statusTrue || errorType == '200' || errorType == '201') &&
                responseData is Map<String, dynamic> &&
                (responseData['access_token'] != null || responseData['userId'] != null);

            if (isSuccess) {
              final Map<String, dynamic> userMap = responseData;
              return MyDDAuthResult(
                success: true,
                accessToken: userMap['access_token']?.toString(),
                refreshToken: userMap['refresh_token']?.toString(),
                userId: userMap['userId']?.toString(),
                userName: userMap['userName']?.toString() ??
                    (cleanInput.contains('@') ? cleanInput.split('@').first : cleanInput),
                userEmail: userMap['userEmail']?.toString() ??
                    (cleanInput.contains('@') ? cleanInput : ''),
                userPhoto: userMap['userPhoto']?.toString(),
                userQRCode: userMap['userQRCode']?.toString() ?? userMap['userQRuuid']?.toString(),
                userQRuuid: userMap['userQRuuid']?.toString() ?? userMap['userQRCode']?.toString(),
                rawResponse: parsed,
              );
            } else {
              final String? msg = parsed['message']?.toString();
              if (msg != null && msg.isNotEmpty && !msg.toLowerCase().contains('support team')) {
                lastErrorMessage = msg;
              }
            }
          }
        }
      } catch (e) {
        debugPrint('[MyDDAuth] Error contacting $baseUrl: $e');
      }
    }

    return MyDDAuthResult(
      success: false,
      errorMessage: lastErrorMessage ?? 'Invalid email or password. Please verify your credentials.',
    );
  }

  /// Register new user with MyDD Points API
  static Future<MyDDAuthResult> register({
    required String email,
    required String password,
    required String name,
    String? mobile,
    String? referralCode,
    String? deviceId,
  }) async {
    final cleanEmail = email.trim();
    final cleanPassword = password;
    final cleanName = name.trim().isNotEmpty ? name.trim() : cleanEmail.split('@').first;
    final cleanMobile = (mobile != null && mobile.trim().isNotEmpty) ? mobile.trim() : cleanEmail;
    final devId = deviceId ?? 'balt_reels_dev_${DateTime.now().millisecondsSinceEpoch}';

    String? lastErrorMessage;

    for (final baseUrl in _baseUrls) {
      try {
        final url = Uri.parse('$baseUrl$_endpoint');
        final response = await http.post(
          url,
          headers: {
            'Content-Type': 'application/x-www-form-urlencoded',
            'Accept': 'application/json',
          },
          body: {
            'grant_type': _grantType,
            'client_id': _clientId,
            'client_secret': _clientSecret,
            'email': cleanEmail,
            'password': cleanPassword,
            'userMobile': cleanMobile,
            'userCountry': '44',
            'name': cleanName,
            'userName': cleanName,
            'deviceID': devId,
            'mobileType': 'A',
            'userType': '1',
            'device_token': '',
            'device_mode': '1',
            'socialLoginInputToken': '',
            'referalCode': referralCode?.trim() ?? '',
            'verificationID': '',
          },
        ).timeout(const Duration(seconds: 4));

        if (response.statusCode == 200 || response.statusCode == 201) {
          final dynamic parsed = jsonDecode(response.body);
          if (parsed is Map<String, dynamic>) {
            final dynamic responseData = parsed['response'];
            if (responseData is Map<String, dynamic> &&
                (responseData['access_token'] != null || responseData['userId'] != null)) {
              return MyDDAuthResult(
                success: true,
                accessToken: responseData['access_token']?.toString(),
                refreshToken: responseData['refresh_token']?.toString(),
                userId: responseData['userId']?.toString(),
                userName: responseData['userName']?.toString() ?? cleanName,
                userEmail: responseData['userEmail']?.toString() ?? cleanEmail,
                userPhoto: responseData['userPhoto']?.toString(),
                userQRCode: responseData['userQRCode']?.toString() ?? responseData['userQRuuid']?.toString(),
                userQRuuid: responseData['userQRuuid']?.toString() ?? responseData['userQRCode']?.toString(),
                rawResponse: parsed,
              );
            }
          }
        }
      } catch (e) {
        debugPrint('[MyDDAuth] Register error: $e');
      }
    }

    return MyDDAuthResult(
      success: false,
      errorMessage: lastErrorMessage ?? 'Registration failed',
    );
  }

  /// Fetch user profile details from MyDD Points API (secure/getMyProfileV1)
  static Future<Map<String, dynamic>?> fetchUserProfile({
    required String accessToken,
    String latitude = '0.0',
    String longitude = '0.0',
  }) async {
    for (final baseUrl in _baseUrls) {
      try {
        final url = Uri.parse('${baseUrl}secure/getMyProfileV1');
        final response = await http.post(
          url,
          headers: {
            'Content-Type': 'application/x-www-form-urlencoded',
            'Accept': 'application/json',
            'Authorization': 'Bearer $accessToken',
          },
          body: {
            'latitude': latitude,
            'long': longitude,
          },
        ).timeout(const Duration(seconds: 3));

        if (response.statusCode == 200 || response.statusCode == 201) {
          final dynamic parsed = jsonDecode(response.body);
          if (parsed is Map<String, dynamic>) {
            final dynamic res = parsed['response'];
            if (res is Map<String, dynamic>) {
              return res;
            }
          }
        }
      } catch (e) {
        debugPrint('[MyDDAuth] fetchUserProfile error on $baseUrl: $e');
      }
    }
    return null;
  }

  /// Fetch user wallet stores / reward vouchers from MyDD Points API (getMyPointListV3)
  /// Reference: ActivityStorePoints.kt (`type = '1'`) & MyVouchersFragment.kt (`type = '2'`)
  static Future<Map<String, dynamic>?> fetchWalletStorePoints({
    required String accessToken,
    String latitude = '13.0827',
    String longitude = '80.2707',
    int offset = 0,
    int count = 10,
    String type = '1',
  }) async {
    Future<Map<String, dynamic>?> attempt(String tok) async {
      final cleanToken = tok.replaceFirst(RegExp(r'^Bearer\s+', caseSensitive: false), '').trim();
      final walletUrls = await _orderedWalletBaseUrls();
      for (final baseUrl in walletUrls) {
        try {
          final url = Uri.parse('${baseUrl}getMyPointListV3');
          final response = await http.post(
            url,
            headers: {
              'Content-Type': 'application/x-www-form-urlencoded',
              'Accept': 'application/json',
              'User-Agent': 'okhttp/4.9.0',
              'Authorization': 'Bearer $cleanToken',
            },
            body: {
              'latitude': latitude,
              'long': longitude,
              'offset': offset.toString(),
              'count': count.toString(),
              'catId': '0',
              'categoryIds': '0',
              'type': type,
            },
          ).timeout(const Duration(seconds: 10));

          if (response.statusCode == 200 || response.statusCode == 201) {
            final dynamic parsed = jsonDecode(response.body);
            if (parsed is Map<String, dynamic>) {
              final dynamic res = parsed['response'];
              if (res is Map<String, dynamic>) {
                lastWalletAuthError = null;
                return res;
              }
            }
          } else if (response.statusCode == 401) {
            debugPrint('[MyDDAuth] fetchWalletStorePoints 401 on $baseUrl: ${response.body}');
            lastWalletAuthError = 'token_revoked';
            return null;
          }
        } catch (e) {
          debugPrint('[MyDDAuth] fetchWalletStorePoints error on $baseUrl: $e');
        }
      }
      return null;
    }

    final first = await attempt(accessToken);
    if (first != null) return first;

    if (isRateLimited) return null;

    // If cached token expired or was from an old backend, refresh once and retry
    final refreshed = await ensureValidAccessToken(forceRefresh: true);
    if (refreshed != null && refreshed.isNotEmpty && refreshed != accessToken) {
      return await attempt(refreshed);
    }
    return null;
  }

  /// Fetch user points history log from SPAR / MyDD Points API (secure/getMyPointsHistory)
  /// Reference: HistoryPointsFragment.kt, HistoryVoucherFragment.kt, LoadInterface.kt
  static Future<Map<String, dynamic>?> fetchPointsHistory({
    required String accessToken,
    int offset = 0,
    int count = 20,
  }) async {
    Future<Map<String, dynamic>?> attempt(String tok) async {
      final cleanToken = tok.replaceFirst(RegExp(r'^Bearer\s+', caseSensitive: false), '').trim();
      for (final baseUrl in _baseUrls) {
        for (final endpoint in ['secure/getMyPointsHistory', 'getMyPointsHistory']) {
          try {
            final url = Uri.parse('$baseUrl$endpoint');
            final response = await http.post(
              url,
              headers: {
                'Content-Type': 'application/x-www-form-urlencoded',
                'Accept': 'application/json',
                'Authorization': 'Bearer $cleanToken',
              },
              body: {
                'offset': offset.toString(),
                'count': count.toString(),
              },
            ).timeout(const Duration(seconds: 12));

            if (response.statusCode == 200 || response.statusCode == 201) {
              final dynamic parsed = jsonDecode(response.body);
              if (parsed is Map<String, dynamic>) {
                final dynamic res = parsed['response'];
                if (res is Map<String, dynamic>) {
                  return res;
                }
              }
            }
          } catch (e) {
            debugPrint('[MyDDAuth] fetchPointsHistory error on $baseUrl$endpoint: $e');
          }
        }
      }
      return null;
    }

    final first = await attempt(accessToken);
    if (first != null) return first;

    final refreshed = await ensureValidAccessToken(forceRefresh: true);
    if (refreshed != null && refreshed.isNotEmpty && refreshed != accessToken) {
      return await attempt(refreshed);
    }
    return null;
  }

  /// Request voucher redemption from MyDD Points API (secure/getVoucherRedeem)
  static Future<Map<String, dynamic>?> redeemStoreVoucher({
    required String accessToken,
    required String voucherId,
    required String agentId,
    required String voucherPrice,
  }) async {
    for (final baseUrl in _baseUrls) {
      for (final endpoint in ['secure/getVoucherRedeem', 'getVoucherRedeem']) {
        try {
          final url = Uri.parse('$baseUrl$endpoint');
          final response = await http.post(
            url,
            headers: {
              'Content-Type': 'application/x-www-form-urlencoded',
              'Accept': 'application/json',
              'Authorization': 'Bearer $accessToken',
            },
            body: {
              'voucherIds': voucherId,
              'voucherId': voucherId,
              'agentId': agentId,
              'price': voucherPrice,
              'voucherPrice': voucherPrice,
            },
          ).timeout(const Duration(seconds: 3));

          if (response.statusCode == 200 || response.statusCode == 201) {
            final dynamic parsed = jsonDecode(response.body);
            if (parsed is Map<String, dynamic>) {
              final dynamic res = parsed['response'];
              if (res is Map<String, dynamic>) {
                return res;
              }
            }
          }
        } catch (e) {
          debugPrint('[MyDDAuth] redeemStoreVoucher error on $baseUrl$endpoint: $e');
        }
      }
    }
    return null;
  }

  /// Follow an agent / shop on MyDD Point (secure/updateFollowAgent)
  static Future<bool> followAgent({
    required String agentId,
    String? accessToken,
  }) async {
    final token = accessToken ?? await ensureValidAccessToken();
    if (token == null || token.isEmpty) return false;
    final cleanToken = token.replaceFirst(RegExp(r'^Bearer\s+', caseSensitive: false), '').trim();

    for (final baseUrl in _baseUrls) {
      try {
        final url = Uri.parse('${baseUrl}secure/updateFollowAgent');
        final response = await http.post(
          url,
          headers: {
            'Content-Type': 'application/x-www-form-urlencoded',
            'Accept': 'application/json',
            'Authorization': 'Bearer $cleanToken',
          },
          body: {'agentId': agentId},
        ).timeout(const Duration(seconds: 4));

        if (response.statusCode == 200 || response.statusCode == 201) {
          debugPrint('[MyDDAuth] Successfully followed agent $agentId on $baseUrl');
          return true;
        }
      } catch (e) {
        debugPrint('[MyDDAuth] followAgent error on $baseUrl: $e');
      }
    }
    return false;
  }

  /// Unfollow an agent / shop on MyDD Point (secure/updateUnFollowAgent)
  static Future<bool> unfollowAgent({
    required String agentId,
    String? accessToken,
  }) async {
    final token = accessToken ?? await ensureValidAccessToken();
    if (token == null || token.isEmpty) return false;
    final cleanToken = token.replaceFirst(RegExp(r'^Bearer\s+', caseSensitive: false), '').trim();

    for (final baseUrl in _baseUrls) {
      try {
        final url = Uri.parse('${baseUrl}secure/updateUnFollowAgent');
        final response = await http.post(
          url,
          headers: {
            'Content-Type': 'application/x-www-form-urlencoded',
            'Accept': 'application/json',
            'Authorization': 'Bearer $cleanToken',
          },
          body: {'agentId': agentId},
        ).timeout(const Duration(seconds: 4));

        if (response.statusCode == 200 || response.statusCode == 201) {
          debugPrint('[MyDDAuth] Successfully unfollowed agent $agentId on $baseUrl');
          return true;
        }
      } catch (e) {
        debugPrint('[MyDDAuth] unfollowAgent error on $baseUrl: $e');
      }
    }
    return false;
  }

  /// Fetch participating stores/merchants from MyDD Points API (searchMerchants)
  static Future<List<Map<String, dynamic>>> fetchParticipatingMerchants({
    String? latitude,
    String? longitude,
    String? mobile,
  }) async {
    final List<Map<String, dynamic>> allMerchants = [];
    final Set<String> seenIds = {};

    // Coordinates to query: primary + India (so user's store INDIA BUSINESS is always included)
    final coordsToQuery = <Map<String, String>>[];
    final primLat = (latitude != null && latitude.isNotEmpty && latitude != '0.0') ? latitude : '51.5074';
    final primLng = (longitude != null && longitude.isNotEmpty && longitude != '0.0') ? longitude : '-0.1278';
    coordsToQuery.add({'lat': primLat, 'lng': primLng});
    coordsToQuery.add({'lat': '13.0827', 'lng': '80.2707'});

    for (final coord in coordsToQuery) {
      for (final baseUrl in _baseUrls) {
        try {
          final url = Uri.parse('${baseUrl}searchMerchants');
          final response = await http.post(
            url,
            headers: {
              'Content-Type': 'application/x-www-form-urlencoded',
              'Accept': 'application/json',
            },
            body: {
              'latitude': coord['lat']!,
              'long': coord['lng']!,
            },
          ).timeout(const Duration(seconds: 4));

          if (response.statusCode == 200 || response.statusCode == 201) {
            final dynamic parsed = jsonDecode(response.body);
            if (parsed is Map<String, dynamic>) {
              final dynamic res = parsed['response'];
              if (res is Map<String, dynamic>) {
                final agentList = res['agentList'];
                if (agentList is List) {
                  for (final agent in agentList) {
                    if (agent is Map<String, dynamic>) {
                      final id = agent['agentId']?.toString() ?? '';
                      if (id.isNotEmpty && !seenIds.contains(id)) {
                        seenIds.add(id);
                        allMerchants.add(agent);
                      }
                    }
                  }
                  break; // Proceed to next coordinate set
                }
              }
            }
          }
        } catch (e) {
          debugPrint('[MyDDAuth] fetchParticipatingMerchants error on $baseUrl: $e');
        }
      }
    }

    // Sort: prioritize user's own business or matching phone number to the top
    if (mobile != null && mobile.isNotEmpty) {
      final clean = mobile.replaceAll(RegExp(r'[^0-9]'), '');
      allMerchants.sort((a, b) {
        final aPhone = a['agentMobile']?.toString().replaceAll(RegExp(r'[^0-9]'), '') ?? '';
        final bPhone = b['agentMobile']?.toString().replaceAll(RegExp(r'[^0-9]'), '') ?? '';
        final aMatches = clean.contains(aPhone) || (aPhone.length > 5 && clean.endsWith(aPhone));
        final bMatches = clean.contains(bPhone) || (bPhone.length > 5 && clean.endsWith(bPhone));
        if (aMatches && !bMatches) return -1;
        if (!aMatches && bMatches) return 1;
        return 0;
      });
    }

    return allMerchants;
  }

  /// Fetch category deals / live offers from MyDD Points API (getCategoryDealsList)
  /// Fetch category deals / live offers from MyDD Points API (getCategoryDealsList)
  /// Reference: LoadInterface.kt
  static Future<List<Map<String, dynamic>>> fetchCategoryDealsList({
    String categoryId = '0',
    String? latitude,
    String? longitude,
    int offset = 0,
    int count = 20,
  }) async {
    for (final baseUrl in _baseUrls) {
      try {
        final url = Uri.parse('${baseUrl}getCategoryDealsList');
        final response = await http.post(
          url,
          headers: {
            'Content-Type': 'application/x-www-form-urlencoded',
            'Accept': 'application/json',
          },
          body: {
            'catId': categoryId,
            'categoryId': categoryId,
            'latitude': latitude ?? '51.5074',
            'long': longitude ?? '-0.1278',
            'offset': offset.toString(),
            'count': count.toString(),
            'type': '1',
          },
        ).timeout(const Duration(seconds: 4));

        if (response.statusCode == 200 || response.statusCode == 201) {
          final dynamic parsed = jsonDecode(response.body);
          if (parsed is Map<String, dynamic>) {
            final dynamic res = parsed['response'];
            if (res is Map<String, dynamic>) {
              final deals = res['dealsList'];
              if (deals is List) {
                return deals.whereType<Map<String, dynamic>>().toList();
              }
            }
          }
        }
      } catch (e) {
        debugPrint('[MyDDAuth] fetchCategoryDealsList error on $baseUrl: $e');
      }
    }
    return [];
  }

  /// Fetch full store/agent details including live user wallet, vouchers, dealsList, giftCardList, and banners
  /// Endpoint: POST getAgentDetailsV4 (with Bearer token when logged in so wallet fields are populated)
  static Future<Map<String, dynamic>?> fetchAgentDetails({
    required String agentId,
    String? latitude,
    String? longitude,
    String? accessToken,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final savedLat = prefs.getDouble('smart_reels_user_lat');
    final savedLng = prefs.getDouble('smart_reels_user_lng');
    final latStr = (latitude != null && latitude.isNotEmpty && latitude != '0.0')
        ? latitude
        : ((savedLat != null && savedLat != 0) ? savedLat.toString() : '13.0827');
    final lngStr = (longitude != null && longitude.isNotEmpty && longitude != '0.0')
        ? longitude
        : ((savedLng != null && savedLng != 0) ? savedLng.toString() : '80.2707');

    Future<Map<String, dynamic>?> attempt(String? tok) async {
      final cleanToken = tok?.replaceFirst(RegExp(r'^Bearer\s+', caseSensitive: false), '').trim();
      for (final baseUrl in _baseUrls) {
        for (final endpoint in const ['getAgentDetailsV4', 'getAgentDetailsV3']) {
          try {
            final url = Uri.parse('$baseUrl$endpoint');
            final response = await http.post(
              url,
              headers: {
                'Content-Type': 'application/x-www-form-urlencoded',
                'Accept': 'application/json',
                if (cleanToken != null && cleanToken.isNotEmpty) 'Authorization': 'Bearer $cleanToken',
              },
              body: {
                'agentId': agentId.trim(),
                'latitude': latStr,
                'long': lngStr,
              },
            ).timeout(const Duration(seconds: 8));

            if (response.statusCode == 401 || response.statusCode == 403) {
              debugPrint('[MyDDAuth] $endpoint auth ${response.statusCode} on $baseUrl');
              return null;
            }

            if (response.statusCode == 200 || response.statusCode == 201) {
              final dynamic parsed = jsonDecode(response.body);
              if (parsed is Map<String, dynamic>) {
                final dynamic res = parsed['response'];
                if (res is Map<String, dynamic>) {
                  final details = res['agentDetails'];
                  if (details is List && details.isNotEmpty) {
                    final first = details[0];
                    if (first is Map<String, dynamic>) {
                      return first;
                    }
                  }
                }
              }
            }
          } catch (e) {
            debugPrint('[MyDDAuth] $endpoint error on $baseUrl: $e');
          }
        }
      }
      return null;
    }

    final token = (accessToken != null && accessToken.isNotEmpty)
        ? accessToken
        : await ensureValidAccessToken();
    final first = await attempt(token);
    if (first != null) return first;

    if (token != null && token.isNotEmpty) {
      final refreshed = await ensureValidAccessToken(forceRefresh: true);
      if (refreshed != null && refreshed.isNotEmpty && refreshed != token) {
        final second = await attempt(refreshed);
        if (second != null) return second;
      }
    }

    // Final public fallback (without auth header) so shop details still load if guest
    return await attempt(null);
  }

  /// Fetch all deal categories (latest, favourite, daily, signup, promotion)
  /// Reference: SPAR Rewards NewMyDealsActivity.kt -> secure/getAllTenDealsV1
  static Future<Map<String, List<Map<String, dynamic>>>> fetchAllTenDeals({
    String? latitude,
    String? longitude,
    String? accessToken,
  }) async {
    final emptyResult = <String, List<Map<String, dynamic>>>{
      'latest': [],
      'favourite': [],
      'daily': [],
      'signup': [],
      'promotions': [],
    };

    Future<Map<String, List<Map<String, dynamic>>>?> attempt(String? tok) async {
      final cleanToken = tok?.replaceFirst(RegExp(r'^Bearer\s+', caseSensitive: false), '').trim();
      for (final baseUrl in _baseUrls) {
        for (final endpoint in ['secure/getAllTenDealsV1', 'getAllTenDealsV1']) {
          try {
            final url = Uri.parse('$baseUrl$endpoint');
            final headers = <String, String>{
              'Content-Type': 'application/x-www-form-urlencoded',
              'Accept': 'application/json',
              if (cleanToken != null && cleanToken.isNotEmpty) 'Authorization': 'Bearer $cleanToken',
            };
            final response = await http.post(
              url,
              headers: headers,
              body: {
                'latitude': (latitude != null && latitude.isNotEmpty) ? latitude : '13.0827',
                'long': (longitude != null && longitude.isNotEmpty) ? longitude : '80.2707',
              },
            ).timeout(const Duration(seconds: 10));

            if (response.statusCode == 200 || response.statusCode == 201) {
              final dynamic parsed = jsonDecode(response.body);
              if (parsed is Map<String, dynamic>) {
                final dynamic res = parsed['response'];
                if (res is Map<String, dynamic>) {
                  List<Map<String, dynamic>> parseList(dynamic raw) {
                    if (raw is List) {
                      return raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
                    }
                    return [];
                  }

                  final latest = parseList(res['latestDealsList'] ?? res['latestDeals']);
                  final fav = parseList(res['favouriteDealsList'] ?? res['favouriteDeals']);
                  final daily = parseList(res['dailyDealsList'] ?? res['dailyDeals']);
                  final signup = parseList(res['signupDealsList'] ?? res['signupDeals']);
                  final promo = parseList(res['promotionDealsList'] ?? res['promotionDeals']);

                  if (latest.isNotEmpty || fav.isNotEmpty || daily.isNotEmpty || signup.isNotEmpty || promo.isNotEmpty) {
                    return {
                      'latest': latest,
                      'favourite': fav,
                      'daily': daily,
                      'signup': signup,
                      'promotions': promo,
                    };
                  }
                }
              }
            }
          } catch (e) {
            debugPrint('[MyDDAuth] fetchAllTenDeals error on $baseUrl$endpoint: $e');
          }
        }
      }
      return null;
    }

    final token = accessToken ?? await ensureValidAccessToken();
    final first = await attempt(token);
    if (first != null) return first;

    final refreshed = await ensureValidAccessToken(forceRefresh: true);
    if (refreshed != null && refreshed.isNotEmpty && refreshed != token) {
      final second = await attempt(refreshed);
      if (second != null) return second;
    }
    return emptyResult;
  }

  /// Toggle favourite status for a deal on MyDD Points API (secure/updateFavouriteDeal)
  /// Toggle favourite/like state for a deal on SPAR / MyDD API (secure/updateFavouriteDeal)
  /// Reference: LatestProductDetails.kt & LoadInterface.kt
  /// Server-side toggle: POST secure/updateFavouriteDeal with form field `dealId`
  static Future<bool> toggleFavouriteDeal({
    required String dealId,
    String? accessToken,
  }) async {
    final cleanDealId = dealId.replaceFirst(RegExp(r'^(dd_|reel_|makkal_deal_)'), '').trim();
    if (cleanDealId.isEmpty) return false;

    Future<bool> attempt(String tok) async {
      final cleanToken = tok.replaceFirst(RegExp(r'^Bearer\s+', caseSensitive: false), '').trim();
      for (final baseUrl in _baseUrls) {
        try {
          final url = Uri.parse('${baseUrl}secure/updateFavouriteDeal');
          final response = await http.post(
            url,
            headers: {
              'Content-Type': 'application/x-www-form-urlencoded',
              'Accept': 'application/json',
              'Authorization': 'Bearer $cleanToken',
            },
            body: {'dealId': cleanDealId},
          ).timeout(const Duration(seconds: 10));

          if (response.statusCode == 200 || response.statusCode == 201) {
            try {
              final dynamic parsed = jsonDecode(response.body);
              if (parsed is Map<String, dynamic>) {
                final errType = parsed['error_type']?.toString() ?? '';
                final status = parsed['status'] == true ||
                    parsed['status']?.toString().toLowerCase() == 'true';
                if (status || errType == '200') {
                  return true;
                }
                continue;
              }
            } catch (_) {}
            return true;
          }
        } catch (e) {
          debugPrint('[MyDDAuth] toggleFavouriteDeal error on $baseUrl: $e');
        }
      }
      return false;
    }

    final token = (accessToken != null && accessToken.isNotEmpty)
        ? accessToken
        : await ensureValidAccessToken();
    if (token != null && token.isNotEmpty) {
      if (await attempt(token)) return true;
    }

    final refreshed = await ensureValidAccessToken(forceRefresh: true);
    if (refreshed != null && refreshed.isNotEmpty && refreshed != token) {
      return await attempt(refreshed);
    }
    return false;
  }

  /// Fetch ALL live SPAR deals without the 10-item cap via POST getAllDealsV1
  /// Reference: LatestDeals.kt (`dealType = "2"`, `agentIds = "0"`, `categoryIds = "0"`)
  static Future<List<Map<String, dynamic>>> fetchAllDealsV1({
    String? latitude,
    String? longitude,
    String dealType = '2',
    int offset = 0,
    int count = 100,
    String? accessToken,
  }) async {
    final latStr = (latitude != null && latitude.isNotEmpty && latitude != '0.0') ? latitude : '13.0827';
    final lngStr = (longitude != null && longitude.isNotEmpty && longitude != '0.0') ? longitude : '80.2707';

    final token = (accessToken != null && accessToken.isNotEmpty)
        ? accessToken
        : await ensureValidAccessToken();
    final cleanToken = token?.replaceFirst(RegExp(r'^Bearer\s+', caseSensitive: false), '').trim();

    for (final baseUrl in _baseUrls) {
      try {
        final response = await http.post(
          Uri.parse('${baseUrl}getAllDealsV1'),
          headers: {
            'Content-Type': 'application/x-www-form-urlencoded',
            'Accept': 'application/json',
            if (cleanToken != null && cleanToken.isNotEmpty) 'Authorization': 'Bearer $cleanToken',
          },
          body: {
            'agentIds': '0',
            'latitude': latStr,
            'long': lngStr,
            'offset': offset.toString(),
            'count': count.toString(),
            'categoryIds': '0',
            'dealType': dealType,
          },
        ).timeout(const Duration(seconds: 10));

        if (response.statusCode == 200 || response.statusCode == 201) {
          final dynamic parsed = jsonDecode(response.body);
          if (parsed is Map<String, dynamic> && parsed['response'] is Map) {
            final res = parsed['response'] as Map;
            final rawList = res['dealsList'] ?? res['latestDealsList'] ?? res['productList'];
            if (rawList is List) {
              return rawList.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
            }
          }
        }
      } catch (e) {
        debugPrint('[MyDDAuth] fetchAllDealsV1 error on $baseUrl: $e');
      }
    }
    return <Map<String, dynamic>>[];
  }

  /// Fetch user's live favourite/liked deals from SPAR / MyDD API (secure/getMyFavouriteDeals)
  /// Reference: LoadInterface.kt
  static Future<List<Map<String, dynamic>>> fetchMyFavouriteDeals({
    String? latitude,
    String? longitude,
    int offset = 0,
    int count = 50,
    String? accessToken,
  }) async {
    final latStr = (latitude != null && latitude.isNotEmpty && latitude != '0.0') ? latitude : '13.0827';
    final lngStr = (longitude != null && longitude.isNotEmpty && longitude != '0.0') ? longitude : '80.2707';

    Future<List<Map<String, dynamic>>?> attempt(String tok) async {
      final cleanToken = tok.replaceFirst(RegExp(r'^Bearer\s+', caseSensitive: false), '').trim();
      for (final baseUrl in _baseUrls) {
        try {
          final url = Uri.parse('${baseUrl}secure/getMyFavouriteDeals');
          final response = await http.post(
            url,
            headers: {
              'Content-Type': 'application/x-www-form-urlencoded',
              'Accept': 'application/json',
              'Authorization': 'Bearer $cleanToken',
            },
            body: {
              'latitude': latStr,
              'long': lngStr,
              'offset': offset.toString(),
              'count': count.toString(),
            },
          ).timeout(const Duration(seconds: 10));

          if (response.statusCode == 200 || response.statusCode == 201) {
            final dynamic parsed = jsonDecode(response.body);
            if (parsed is Map<String, dynamic>) {
              final dynamic res = parsed['response'];
              if (res is Map<String, dynamic>) {
                final rawList = res['favouriteProductList'] ?? res['favouriteDealsList'] ?? res['dealsList'];
                if (rawList is List) {
                  return rawList.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
                }
                return <Map<String, dynamic>>[];
              }
            }
          }
        } catch (e) {
          debugPrint('[MyDDAuth] fetchMyFavouriteDeals error on $baseUrl: $e');
        }
      }
      return null;
    }

    final token = (accessToken != null && accessToken.isNotEmpty)
        ? accessToken
        : await ensureValidAccessToken();
    if (token != null && token.isNotEmpty) {
      final first = await attempt(token);
      if (first != null) return first;
    }

    final refreshed = await ensureValidAccessToken(forceRefresh: true);
    if (refreshed != null && refreshed.isNotEmpty && refreshed != token) {
      final second = await attempt(refreshed);
      if (second != null) return second;
    }
    return <Map<String, dynamic>>[];
  }

  /// Fetch live deals across SPAR / MyDD merchants via getAllMerchantsList + getAgentDetailsV4
  /// Works even without an authenticated Bearer token (public endpoints on MyDD base URL).
  static Future<List<Map<String, dynamic>>> fetchLiveMerchantDeals({
    String? latitude,
    String? longitude,
  }) async {
    final latStr = (latitude != null && latitude.isNotEmpty && latitude != '0.0') ? latitude : '13.0827';
    final lngStr = (longitude != null && longitude.isNotEmpty && longitude != '0.0') ? longitude : '80.2707';

    final List<Map<String, dynamic>> allDeals = [];
    final Set<String> seenDealIds = {};

    for (final base in _baseUrls) {
      try {
        final merchantsRes = await http.post(
          Uri.parse('${base}getAllMerchantsList'),
          headers: {
            'Content-Type': 'application/x-www-form-urlencoded',
            'Accept': 'application/json',
          },
          body: {
            'latitude': latStr,
            'long': lngStr,
            'offset': '0',
            'count': '30',
            'categoryId': '0',
          },
        ).timeout(const Duration(seconds: 6));

        if (merchantsRes.statusCode != 200 && merchantsRes.statusCode != 201) continue;
        final parsed = jsonDecode(merchantsRes.body);
        final rawAgents = (parsed is Map && parsed['response'] is Map)
            ? parsed['response']['agentList']
            : null;
        if (rawAgents is! List || rawAgents.isEmpty) continue;

        final agents = rawAgents.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();

        // Prioritize stores with deals enabled or Thalawathugoda / flagship branches first
        agents.sort((a, b) {
          final aHas = a['agentDealEnabled']?.toString() == '1' || a['dealButtonEnable']?.toString() == 'true' ? 1 : 0;
          final bHas = b['agentDealEnabled']?.toString() == '1' || b['dealButtonEnable']?.toString() == 'true' ? 1 : 0;
          if (aHas != bHas) return bHas.compareTo(aHas);
          final aThala = (a['agentCompanyName']?.toString().toLowerCase().contains('thalaw') ?? false) ? 1 : 0;
          final bThala = (b['agentCompanyName']?.toString().toLowerCase().contains('thalaw') ?? false) ? 1 : 0;
          return bThala.compareTo(aThala);
        });

        final targetAgents = agents.take(15).toList();
        await Future.wait(targetAgents.map((agent) async {
          final agentId = agent['agentId']?.toString() ?? '';
          if (agentId.isEmpty) return;
          try {
            http.Response? detRes;
            for (final ep in const ['getAgentDetailsV4', 'getAgentDetailsV3']) {
              final candidate = await http.post(
                Uri.parse('$base$ep'),
                headers: {
                  'Content-Type': 'application/x-www-form-urlencoded',
                  'Accept': 'application/json',
                },
                body: {
                  'agentId': agentId,
                  'latitude': latStr,
                  'long': lngStr,
                },
              ).timeout(const Duration(seconds: 6));
              if (candidate.statusCode == 200 || candidate.statusCode == 201) {
                detRes = candidate;
                break;
              }
            }

            if (detRes != null && (detRes.statusCode == 200 || detRes.statusCode == 201)) {
              final detParsed = jsonDecode(detRes.body);
              final detailsList = (detParsed is Map && detParsed['response'] is Map)
                  ? detParsed['response']['agentDetails']
                  : null;
              if (detailsList is List && detailsList.isNotEmpty && detailsList[0] is Map) {
                final detail = Map<String, dynamic>.from(detailsList[0] as Map);
                final dealsList = detail['dealsList'];
                if (dealsList is List && dealsList.isNotEmpty) {
                  final agentLogo = (agent['agentImage'] ?? detail['agentImage'] ?? '').toString().trim();
                  final agentDist = (agent['agentDistance'] ?? detail['agentDistance'] ?? '').toString().trim();
                  final agentName = (detail['agentCompanyName'] ?? agent['agentCompanyName'] ?? '').toString().trim();
                  final agentAddr = (detail['agentAddress'] ?? agent['agentAddress'] ?? '').toString().trim();

                  for (final rawDeal in dealsList) {
                    if (rawDeal is! Map) continue;
                    final deal = Map<String, dynamic>.from(rawDeal);
                    final dId = (deal['dealId'] ?? deal['productId'] ?? '').toString().trim();
                    final key = dId.isNotEmpty ? dId : '${deal['dealName']}_$agentId';
                    if (seenDealIds.contains(key)) continue;
                    seenDealIds.add(key);

                    if ((deal['agentImage'] ?? '').toString().trim().isEmpty && agentLogo.isNotEmpty) {
                      deal['agentImage'] = agentLogo;
                      deal['productAgentImage'] = agentLogo;
                    }
                    if ((deal['agentName'] ?? '').toString().trim().isEmpty && agentName.isNotEmpty) {
                      deal['agentName'] = agentName;
                      deal['productAgentName'] = agentName;
                    }
                    if ((deal['agentAddress'] ?? '').toString().trim().isEmpty && agentAddr.isNotEmpty) {
                      deal['agentAddress'] = agentAddr;
                    }
                    final rawD = (deal['agentDistance'] ?? deal['productDistance'] ?? '').toString().trim();
                    if (rawD.isEmpty && agentDist.isNotEmpty) {
                      deal['agentDistance'] = agentDist;
                      deal['productDistance'] = agentDist;
                    } else if (rawD.isNotEmpty && RegExp(r'^\d+(\.\d+)?$').hasMatch(rawD)) {
                      deal['agentDistance'] = '${rawD}km';
                      deal['productDistance'] = '${rawD}km';
                    }
                    allDeals.add(deal);
                  }
                }
              }
            }
          } catch (_) {}
        }));

        if (allDeals.isNotEmpty) {
          return allDeals;
        }
      } catch (e) {
        debugPrint('[MyDDAuth] fetchLiveMerchantDeals error on $base: $e');
      }
    }

    return allDeals;
  }

  /// Fetch full product/deal details from SPAR / MyDD API (getProductDetailsV1)
  /// Reference: LatestProductDetails.kt & LoadInterface.kt
  static Future<Map<String, dynamic>?> fetchProductDetails({
    required String productId,
    required String agentId,
    String? latitude,
    String? longitude,
    String? accessToken,
  }) async {
    final cleanProductId = productId.replaceFirst(RegExp(r'^(dd_|reel_|makkal_deal_)'), '').trim();
    if (cleanProductId.isEmpty) return null;

    final prefs = await SharedPreferences.getInstance();
    final savedLat = prefs.getDouble('smart_reels_user_lat');
    final savedLng = prefs.getDouble('smart_reels_user_lng');
    final latStr = (latitude != null && latitude.isNotEmpty)
        ? latitude
        : ((savedLat != null && savedLat != 0) ? savedLat.toString() : '13.0827');
    final lngStr = (longitude != null && longitude.isNotEmpty)
        ? longitude
        : ((savedLng != null && savedLng != 0) ? savedLng.toString() : '80.2707');

    final token = accessToken ?? await ensureValidAccessToken();
    final cleanToken = token?.replaceFirst(RegExp(r'^Bearer\s+', caseSensitive: false), '').trim();

    for (final base in _baseUrls) {
      try {
        final response = await http.post(
          Uri.parse('${base}getProductDetailsV1'),
          headers: {
            'Content-Type': 'application/x-www-form-urlencoded',
            'Accept': 'application/json',
            if (cleanToken != null && cleanToken.isNotEmpty) 'Authorization': 'Bearer $cleanToken',
          },
          body: {
            'productId': cleanProductId,
            'agentId': agentId.trim(),
            'latitude': latStr,
            'long': lngStr,
          },
        ).timeout(const Duration(seconds: 8));

        if (response.statusCode == 200 || response.statusCode == 201) {
          final parsed = jsonDecode(response.body);
          if (parsed is Map<String, dynamic> && parsed['response'] is Map) {
            final res = Map<String, dynamic>.from(parsed['response'] as Map);
            final detailsList = res['productDetails'];
            if (detailsList is List && detailsList.isNotEmpty && detailsList[0] is Map) {
              final detail = Map<String, dynamic>.from(detailsList[0] as Map);
              final related = (res['dealsList'] is List)
                  ? (res['dealsList'] as List)
                      .whereType<Map>()
                      .map((e) => Map<String, dynamic>.from(e))
                      .toList()
                  : <Map<String, dynamic>>[];
              return {
                'productDetails': detail,
                'dealsList': related,
              };
            }
          }
        }
      } catch (e) {
        debugPrint('[MyDDAuth] fetchProductDetails error on $base: $e');
      }
    }
    return null;
  }

  /// Fetch user's Visit Deals from MyDD Points API (getVisitDeals)
  /// Reference: VisitDealsFragment.kt & LoadInterface.kt
  static Future<List<Map<String, dynamic>>> fetchVisitDeals({
    String? latitude,
    String? longitude,
    int offset = 0,
    int count = 20,
    String agentId = '',
    String? accessToken,
  }) async {
    final latStr = (latitude != null && latitude.isNotEmpty && latitude != '0.0') ? latitude : '13.0827';
    final lngStr = (longitude != null && longitude.isNotEmpty && longitude != '0.0') ? longitude : '80.2707';

    Future<List<Map<String, dynamic>>?> attempt(String tok) async {
      final cleanToken = tok.replaceFirst(RegExp(r'^Bearer\s+', caseSensitive: false), '').trim();
      for (final baseUrl in _baseUrls) {
        try {
          final url = Uri.parse('${baseUrl}getVisitDeals');
          final response = await http.post(
            url,
            headers: {
              'Content-Type': 'application/x-www-form-urlencoded',
              'Accept': 'application/json',
              'Authorization': 'Bearer $cleanToken',
            },
            body: {
              'latitude': latStr,
              'long': lngStr,
              'offset': offset.toString(),
              'count': count.toString(),
              'agentId': agentId,
            },
          ).timeout(const Duration(seconds: 10));

          if (response.statusCode == 200 || response.statusCode == 201) {
            final dynamic parsed = jsonDecode(response.body);
            if (parsed is Map<String, dynamic>) {
              final dynamic res = parsed['response'];
              if (res is Map<String, dynamic>) {
                final rawList = res['freeDealsList'] ?? res['visitDealsList'] ?? res['dealsList'];
                if (rawList is List) {
                  return rawList.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
                }
                return <Map<String, dynamic>>[];
              }
            }
          }
        } catch (e) {
          debugPrint('[MyDDAuth] fetchVisitDeals error on $baseUrl: $e');
        }
      }
      return null;
    }

    final token = (accessToken != null && accessToken.isNotEmpty)
        ? accessToken
        : await ensureValidAccessToken();
    if (token != null && token.isNotEmpty) {
      final first = await attempt(token);
      if (first != null) return first;
    }

    final refreshed = await ensureValidAccessToken(forceRefresh: true);
    if (refreshed != null && refreshed.isNotEmpty && refreshed != token) {
      final second = await attempt(refreshed);
      if (second != null) return second;
    }
    return <Map<String, dynamic>>[];
  }

  /// Fetch friend referral details from SPAR / MyDD API
  /// Reference: Refer_FriendActivity.kt & LoadInterface.kt
  /// - Store-specific referral: POST secure/getAgentRecommendFriend (with agentId)
  /// - General referral fallback: POST secure/getReferFriend
  static Future<Map<String, dynamic>?> fetchReferFriend({
    String? agentId,
    String? accessToken,
  }) async {
    Future<Map<String, dynamic>?> attempt(String tok) async {
      final cleanToken = tok.replaceFirst(RegExp(r'^Bearer\s+', caseSensitive: false), '').trim();
      final cleanAgentId = (agentId ?? '').trim();

      final endpoints = <MapEntry<String, Map<String, String>>>[
        if (cleanAgentId.isNotEmpty)
          MapEntry('secure/getAgentRecommendFriend', {'agentId': cleanAgentId}),
        const MapEntry('secure/getReferFriend', {}),
      ];

      for (final ep in endpoints) {
        for (final baseUrl in _baseUrls) {
          try {
            final url = Uri.parse('$baseUrl${ep.key}');
            final response = await http.post(
              url,
              headers: {
                'Content-Type': 'application/x-www-form-urlencoded',
                'Accept': 'application/json',
                'Authorization': 'Bearer $cleanToken',
              },
              body: ep.value.isEmpty ? null : ep.value,
            ).timeout(const Duration(seconds: 10));

            if (response.statusCode == 200 || response.statusCode == 201) {
              final dynamic parsed = jsonDecode(response.body);
              if (parsed is Map<String, dynamic>) {
                final dynamic res = parsed['response'];
                if (res is Map<String, dynamic>) {
                  final dynamic list = res['userRefer'];
                  if (list is List && list.isNotEmpty && list.first is Map) {
                    final item = Map<String, dynamic>.from(list.first as Map);
                    item['_sourceEndpoint'] = ep.key;
                    return item;
                  }
                }
              }
            }
          } catch (e) {
            debugPrint('[MyDDAuth] fetchReferFriend error on $baseUrl${ep.key}: $e');
          }
        }
      }
      return null;
    }

    final token = (accessToken != null && accessToken.isNotEmpty)
        ? accessToken
        : await ensureValidAccessToken();
    if (token != null && token.isNotEmpty) {
      final first = await attempt(token);
      if (first != null) return first;
    }

    final refreshed = await ensureValidAccessToken(forceRefresh: true);
    if (refreshed != null && refreshed.isNotEmpty && refreshed != token) {
      return await attempt(refreshed);
    }
    return null;
  }

  /// Fetch MyDD Points / SPAR store & reward notifications
  /// Reference: NotificationFragment.kt, ApiResponse.kt & LoadInterface.kt
  /// Endpoint: POST secure/getNotifications (latitude, long, agentId, offset, count)
  static Future<List<Map<String, dynamic>>> fetchNotifications({
    String agentId = '',
    int offset = 0,
    int count = 20,
    String? latitude,
    String? longitude,
    String? accessToken,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final savedLat = prefs.getDouble('smart_reels_user_lat');
    final savedLng = prefs.getDouble('smart_reels_user_lng');
    final latStr = (latitude != null && latitude.isNotEmpty && latitude != '0.0')
        ? latitude
        : ((savedLat != null && savedLat != 0) ? savedLat.toString() : '13.0827');
    final lngStr = (longitude != null && longitude.isNotEmpty && longitude != '0.0')
        ? longitude
        : ((savedLng != null && savedLng != 0) ? savedLng.toString() : '80.2707');

    Future<List<Map<String, dynamic>>?> attempt(String tok) async {
      final cleanToken = tok.replaceFirst(RegExp(r'^Bearer\s+', caseSensitive: false), '').trim();
      for (final baseUrl in _baseUrls) {
        try {
          final url = Uri.parse('${baseUrl}secure/getNotifications');
          final response = await http.post(
            url,
            headers: {
              'Content-Type': 'application/x-www-form-urlencoded',
              'Accept': 'application/json',
              'Authorization': 'Bearer $cleanToken',
            },
            body: {
              'latitude': latStr,
              'long': lngStr,
              'agentId': agentId.trim(),
              'offset': offset.toString(),
              'count': count.toString(),
            },
          ).timeout(const Duration(seconds: 10));

          if (response.statusCode == 401 || response.statusCode == 403) {
            debugPrint('[MyDDAuth] fetchNotifications auth ${response.statusCode} on $baseUrl');
            return null;
          }

          if (response.statusCode == 200 || response.statusCode == 201) {
            final dynamic parsed = jsonDecode(response.body);
            if (parsed is Map<String, dynamic>) {
              final statusStr = (parsed['status'] ?? '').toString().toLowerCase();
              final errorType = (parsed['errorType'] ?? '').toString();
              final msgStr = (parsed['message'] ?? '').toString().toLowerCase();
              if (errorType == '401' || msgStr.contains('unauthorized') || msgStr.contains('invalid token')) {
                return null;
              }
              final dynamic res = parsed['response'];
              if (res is Map<String, dynamic>) {
                final dynamic rawList = res['notification'] ?? res['notifications'] ?? res['notificationList'];
                if (rawList is List) {
                  return rawList
                      .whereType<Map>()
                      .map((e) => Map<String, dynamic>.from(e))
                      .toList();
                }
                return <Map<String, dynamic>>[];
              }
              if (statusStr == 'false' || statusStr == 'true') {
                return <Map<String, dynamic>>[];
              }
            }
          }
        } catch (e) {
          debugPrint('[MyDDAuth] fetchNotifications error on $baseUrl: $e');
        }
      }
      return null;
    }

    final token = (accessToken != null && accessToken.isNotEmpty)
        ? accessToken
        : await ensureValidAccessToken();
    if (token != null && token.isNotEmpty) {
      final first = await attempt(token);
      if (first != null) return first;
    }

    final refreshed = await ensureValidAccessToken(forceRefresh: true);
    if (refreshed != null && refreshed.isNotEmpty && refreshed != token) {
      final second = await attempt(refreshed);
      if (second != null) return second;
    }
    return <Map<String, dynamic>>[];
  }

  /// Mark a MyDD Points / SPAR notification as read / viewed
  /// Reference: NotificationFragment.kt & LoadInterface.kt
  /// Endpoint: POST secure/getNotificationsDetails (notificationId)
  static Future<bool> markNotificationRead({
    required String notificationId,
    String? accessToken,
  }) async {
    final cleanId = notificationId.trim();
    if (cleanId.isEmpty) return false;

    final token = (accessToken != null && accessToken.isNotEmpty)
        ? accessToken
        : await ensureValidAccessToken();
    if (token == null || token.isEmpty) return false;
    final cleanToken = token.replaceFirst(RegExp(r'^Bearer\s+', caseSensitive: false), '').trim();

    for (final baseUrl in _baseUrls) {
      try {
        final response = await http.post(
          Uri.parse('${baseUrl}secure/getNotificationsDetails'),
          headers: {
            'Content-Type': 'application/x-www-form-urlencoded',
            'Accept': 'application/json',
            'Authorization': 'Bearer $cleanToken',
          },
          body: {'notificationId': cleanId},
        ).timeout(const Duration(seconds: 6));

        if (response.statusCode == 200 || response.statusCode == 201) {
          return true;
        }
      } catch (e) {
        debugPrint('[MyDDAuth] markNotificationRead error on $baseUrl: $e');
      }
    }
    return false;
  }

  static Future<String?>? _inFlightTokenRefresh;

  /// Helper to ensure a live MyDD Points OAuth access token is available.
  /// Stored under dedicated key `mydd_v3_access_token` so tokens always match MyDD's base URL.
  /// Deduplicates concurrent refreshes and automatically resolves the registered MyDD countryId
  /// (avoiding unverified `error_type: 202` revoked tokens).
  static Future<String?> ensureValidAccessToken({bool forceRefresh = false}) async {
    final prefs = await SharedPreferences.getInstance();
    if (!forceRefresh) {
      final cachedToken = prefs.getString('mydd_v3_access_token');
      final hasVerifiedCountry = (prefs.getString('mydd_v3_country_id') ?? '').isNotEmpty;
      if (cachedToken != null &&
          cachedToken.isNotEmpty &&
          !cachedToken.startsWith('mydd_phone_') &&
          hasVerifiedCountry) {
        return cachedToken;
      }
    }

    if (_inFlightTokenRefresh != null) {
      return await _inFlightTokenRefresh;
    }

    final future = _refreshAccessTokenInternal(prefs);
    _inFlightTokenRefresh = future;
    try {
      return await future;
    } finally {
      if (identical(_inFlightTokenRefresh, future)) {
        _inFlightTokenRefresh = null;
      }
    }
  }

  static Future<String?> _tryRefreshWithRefreshToken(SharedPreferences prefs) async {
    final refreshToken = (prefs.getString('mydd_refresh_token') ?? '').trim();
    if (refreshToken.isEmpty) return null;
    final targetBase = baseUrl;
    try {
      final url = Uri.parse('${targetBase}refreshToken');
      final response = await http.post(
        url,
        headers: {
          'Content-Type': 'application/x-www-form-urlencoded',
          'Accept': 'application/json',
          'User-Agent': 'okhttp/4.9.0',
        },
        body: {
          'grant_type': 'refresh_token',
          'client_id': _clientId,
          'client_secret': _clientSecret,
          'refresh_token': refreshToken,
        },
      ).timeout(const Duration(seconds: 8));
      if (response.statusCode == 200 || response.statusCode == 201) {
        final dynamic parsed = jsonDecode(response.body);
        if (parsed is Map<String, dynamic>) {
          final dynamic resp = parsed['response'];
          if (resp is Map<String, dynamic>) {
            final newAccess = (resp['access_token'] ?? '').toString().trim();
            final newRefresh = (resp['refresh_token'] ?? '').toString().trim();
            if (newAccess.isNotEmpty) {
              await prefs.setString('mydd_v3_access_token', newAccess);
              await prefs.setString('mydd_access_token', newAccess);
              if (newRefresh.isNotEmpty) {
                await prefs.setString('mydd_refresh_token', newRefresh);
              }
              lastWalletAuthError = null;
              debugPrint('[MyDDAuth] Refreshed MyDD token via /refreshToken');
              return newAccess;
            }
          }
        }
      }
    } catch (e) {
      debugPrint('[MyDDAuth] _tryRefreshWithRefreshToken error: $e');
    }
    return null;
  }

  static Future<String?> _refreshAccessTokenInternal(SharedPreferences prefs) async {
    if (isRateLimited) {
      return prefs.getString('mydd_v3_access_token') ?? prefs.getString('mydd_access_token');
    }

    // 1. Prefer OAuth refresh_token before calling checkRegisterV1 (avoids revoking
    // verified LocalSMS sessions or triggering DD (TM) rate limits).
    final refreshedViaOAuth = await _tryRefreshWithRefreshToken(prefs);
    if (refreshedViaOAuth != null && refreshedViaOAuth.isNotEmpty) {
      return refreshedViaOAuth;
    }

    // Never silently call checkRegisterV1 for a LocalSMS-verified account because
    // checkRegisterV1 sends a new SMS OTP and revokes the existing verified token!
    final loginSmsType = (prefs.getString('mydd_login_sms_type') ?? '').trim();
    if (loginSmsType == '1') {
      debugPrint('[MyDDAuth] Skipping background checkRegisterV1 for LocalSMS-verified user');
      return prefs.getString('mydd_v3_access_token') ?? prefs.getString('mydd_access_token');
    }

    final mobile = prefs.getString('userMobile') ??
        prefs.getString('userPhone') ??
        prefs.getString('phoneNumber') ??
        '';
    final savedCountryCode = prefs.getString('userCountryCode') ?? '';
    final effectiveCountryCode = savedCountryCode.isNotEmpty
        ? savedCountryCode
        : (mobile.trim().startsWith('+44') ? '+44' : (mobile.trim().startsWith('+94') ? '+94' : '+91'));
    final savedVerifiedCountryId = (prefs.getString('mydd_v3_country_id') ?? '').trim();

    if (mobile.isNotEmpty) {
      // Build a minimal candidate list to avoid triggering DD server (TM) rate limits:
      // 1) previously verified countryId, 2) UK (228 - primary MyDD Points region),
      // 3) user's dial code country (only if different from 228).
      final List<String> candidateCountryIds = [];
      void addCandidate(String cid) {
        if (cid.isNotEmpty && !candidateCountryIds.contains(cid)) {
          candidateCountryIds.add(cid);
        }
      }

      if (savedVerifiedCountryId.isNotEmpty) addCandidate(savedVerifiedCountryId);
      addCandidate('228');
      if (effectiveCountryCode.contains('94')) {
        addCandidate('203');
      } else if (effectiveCountryCode.contains('91')) {
        addCandidate('97');
      }

      final userName = prefs.getString('userName') ?? 'Reels Member';
      String? fallbackToken;

      for (final cid in candidateCountryIds) {
        if (isRateLimited) break;
        try {
          final res = await loginWithPhone(
            mobile: mobile,
            countryCode: effectiveCountryCode,
            countryId: cid,
            forceCountryId: true,
            name: userName,
          ).timeout(const Duration(seconds: 12));

          final tok = res.accessToken;
          if (tok != null && tok.isNotEmpty) {
            final errType = res.rawResponse?['error_type']?.toString() ?? '';
            final hasUserId = res.userId != null && res.userId!.trim().isNotEmpty;
            final bool isActiveSession = errType == '201' || errType == '200' || hasUserId;

            if (isActiveSession) {
              await prefs.setString('mydd_v3_country_id', cid);
              await prefs.setString('mydd_v3_access_token', tok);
              await prefs.setString('mydd_access_token', tok);
              if (res.refreshToken != null && res.refreshToken!.isNotEmpty) {
                await prefs.setString('mydd_refresh_token', res.refreshToken!);
              }
              if (res.userId != null && res.userId!.isNotEmpty) {
                await prefs.setString('mydd_user_id', res.userId!);
              }
              if (res.userQRCode != null && res.userQRCode!.isNotEmpty) {
                await prefs.setString('mydd_qrcode', res.userQRCode!);
              }
              if (res.userQRuuid != null && res.userQRuuid!.isNotEmpty) {
                await prefs.setString('mydd_user_uuid', res.userQRuuid!);
              }
              debugPrint('[MyDDAuth] Verified active token obtained with countryId=$cid (error_type=$errType, userId=${res.userId})');
              return tok;
            }
            fallbackToken ??= tok;
          }
        } catch (e) {
          debugPrint('[MyDDAuth] ensureValidAccessToken error (countryId=$cid): $e');
        }
      }

      if (fallbackToken != null && fallbackToken.isNotEmpty) {
        await prefs.setString('mydd_v3_access_token', fallbackToken);
        await prefs.setString('mydd_access_token', fallbackToken);
        return fallbackToken;
      }
    }
    return prefs.getString('mydd_v3_access_token') ?? prefs.getString('mydd_access_token');
  }
}
