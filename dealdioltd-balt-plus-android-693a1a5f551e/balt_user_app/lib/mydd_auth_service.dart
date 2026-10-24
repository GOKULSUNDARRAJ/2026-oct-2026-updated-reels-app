import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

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
    this.errorMessage,
    this.rawResponse,
  });
}

/// Service connecting Reels App to MyDD Points native authentication API
/// Reference native app: dealdioltd-dd-point-android-f82a30d4054d
/// - UrlConstant.BASE_URL: https://dealdio.com/ddapp_v3/ & https://dealdio.com/ddapp_v3_test/
/// - UrlConstant.URL_CHECK_REGISTER: checkRegisterV1
/// - KeyConstant: client_id=dealDio, client_secret=de@lDiONgR, grant_type=password
class MyDDAuthService {
  static const List<String> _baseUrls = [
    'https://dealdio.com/ddapp_v3/',
    'https://dealdio.com/ddapp_v3_test/',
    'https://www.dealdio.com/ddapp_v3/',
    'https://www.dealdio.com/ddapp_v2/',
  ];

  static const String _endpoint = 'checkRegisterV1';
  static const String _clientId = 'dealDio';
  static const String _clientSecret = 'de@lDiONgR';
  static const String _grantType = 'password';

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
            'socialLoginInputToken': '',
            'referalCode': '',
            'verificationID': '',
          },
        ).timeout(const Duration(seconds: 10));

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
                userQRCode: userMap['userQRCode']?.toString(),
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
        ).timeout(const Duration(seconds: 12));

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
                userQRCode: responseData['userQRCode']?.toString(),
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
}
