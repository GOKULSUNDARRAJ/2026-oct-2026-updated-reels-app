import 'dart:convert';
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
    'https://dealdio.com/ddapp_v3_test/',
    'https://dealdio.com/ddapp_v3/',
    'https://www.dealdio.com/ddapp_v3/',
    'https://www.dealdio.com/ddapp_v2/',
  ];

  static const String _endpoint = 'checkRegisterV1';
  static const String _clientId = 'dealDio';
  static const String _clientSecret = 'de@lDiONgR';
  static const String _grantType = 'password';

  /// Authenticate or register user with phone number and optional verificationId / referralCode against MyDD Points API
  static Future<MyDDAuthResult> loginWithPhone({
    required String mobile,
    required String countryCode,
    String countryId = '228',
    String? name,
    String? referralCode,
    String? verificationId,
    String? deviceId,
  }) async {
    final cleanMobile = mobile.replaceAll(RegExp(r'[\s\-()]+'), '').trim();
    final devId = deviceId ?? 'balt_user_dev_${DateTime.now().millisecondsSinceEpoch}';
    final effectiveName = (name != null && name.trim().isNotEmpty)
        ? name.trim()
        : 'User_${cleanMobile.length > 4 ? cleanMobile.substring(cleanMobile.length - 4) : cleanMobile}';

    String? lastErrorMessage;

    for (final baseUrl in _baseUrls) {
      try {
        final url = Uri.parse('$baseUrl$_endpoint');
        debugPrint('[MyDDAuth] Attempting Phone Login at: $url for mobile: $cleanMobile, countryId: $countryId');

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
            'userCountry': countryId,
            'userMobile': cleanMobile,
            'deviceID': devId,
            'mobileType': 'A',
            'userType': '1',
            'device_token': '',
            'device_mode': '1',
            'password': '',
            'name': effectiveName,
            'userName': effectiveName,
            'email': '$cleanMobile@gmail.com',
            'postEmail': '$cleanMobile@gmail.com',
            'referalCode': referralCode?.trim() ?? '',
            'verificationID': verificationId ?? '',
            'socialLoginInputToken': '',
          },
        ).timeout(const Duration(seconds: 4));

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
                userName: userMap['userName']?.toString() ?? effectiveName,
                userEmail: userMap['userEmail']?.toString() ?? '$cleanMobile@gmail.com',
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
        debugPrint('[MyDDAuth] Phone login error on $baseUrl: $e');
      }
    }

    return MyDDAuthResult(
      success: false,
      errorMessage: lastErrorMessage ?? 'Phone verification failed on MyDD Points. Please try again.',
    );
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
            'socialLoginInputToken': '',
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

  /// Fetch user wallet stores and point list from MyDD Points API (getMyPointListV3)
  /// Reference: ActivityStorePoints.kt & LoadInterface.kt
  static Future<Map<String, dynamic>?> fetchWalletStorePoints({
    required String accessToken,
    String latitude = '51.5074',
    String longitude = '-0.1278',
    int offset = 0,
    int count = 20,
  }) async {
    final cleanToken = accessToken.replaceFirst(RegExp(r'^Bearer\s+', caseSensitive: false), '').trim();
    for (final baseUrl in _baseUrls) {
      try {
        final url = Uri.parse('${baseUrl}getMyPointListV3');
        final response = await http.post(
          url,
          headers: {
            'Content-Type': 'application/x-www-form-urlencoded',
            'Accept': 'application/json',
            'Authorization': 'Bearer $cleanToken',
          },
          body: {
            'latitude': latitude,
            'long': longitude,
            'offset': offset.toString(),
            'count': count.toString(),
            'catId': '0',
            'categoryIds': '0',
            'type': '1',
          },
        ).timeout(const Duration(seconds: 4));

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
        debugPrint('[MyDDAuth] fetchWalletStorePoints error on $baseUrl: $e');
      }
    }
    return null;
  }

  /// Fetch user points history log from MyDD Points API (secure/getMyPointsHistory)
  /// Reference: HistoryPointsFragment.kt, HistoryVoucherFragment.kt, LoadInterface.kt
  static Future<Map<String, dynamic>?> fetchPointsHistory({
    required String accessToken,
    int offset = 0,
    int count = 20,
  }) async {
    final cleanToken = accessToken.replaceFirst(RegExp(r'^Bearer\s+', caseSensitive: false), '').trim();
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
          ).timeout(const Duration(seconds: 4));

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

  /// Fetch full store/agent details including dealsList, giftCardList, and banners
  static Future<Map<String, dynamic>?> fetchAgentDetails({
    required String agentId,
    String? latitude,
    String? longitude,
  }) async {
    for (final baseUrl in _baseUrls) {
      try {
        final url = Uri.parse('${baseUrl}getAgentDetailsV3');
        final response = await http.post(
          url,
          headers: {
            'Content-Type': 'application/x-www-form-urlencoded',
            'Accept': 'application/json',
          },
          body: {
            'agentId': agentId,
            'latitude': latitude ?? '51.5074',
            'long': longitude ?? '-0.1278',
          },
        ).timeout(const Duration(seconds: 4));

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
        debugPrint('[MyDDAuth] fetchAgentDetails error on $baseUrl: $e');
      }
    }
    return null;
  }

  /// Helper to ensure a live MyDD access token is available
  static Future<String?> ensureValidAccessToken() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('mydd_access_token') ??
        prefs.getString('accessToken') ??
        prefs.getString('access_token') ??
        prefs.getString('jwtToken') ??
        prefs.getString('auth_token');
    if (token != null && token.isNotEmpty && !token.startsWith('mydd_phone_')) {
      return token;
    }
    final mobile = prefs.getString('userMobile') ?? prefs.getString('userPhone') ?? '';
    final countryCode = prefs.getString('userCountryCode') ?? '+44';
    if (mobile.isNotEmpty) {
      try {
        final res = await loginWithPhone(
          mobile: mobile,
          countryCode: countryCode,
          name: prefs.getString('userName') ?? 'Reels Member',
        ).timeout(const Duration(seconds: 4));
        if (res.accessToken != null && res.accessToken!.isNotEmpty) {
          await prefs.setString('mydd_access_token', res.accessToken!);
          return res.accessToken;
        }
      } catch (_) {}
    }
    return prefs.getString('auth_token');
  }
}
