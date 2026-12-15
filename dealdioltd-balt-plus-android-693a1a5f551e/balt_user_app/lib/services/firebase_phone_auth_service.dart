import 'dart:convert';
import 'dart:io';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../api_config.dart';
import '../country_data.dart';
import '../mydd_auth_service.dart';
import '../widgets/home_feed_widgets.dart';
import '../widgets/my_wallet_bottom_sheet.dart';

/// Shared helper for hybrid MyDD Points + Firebase Phone OTP authentication,
/// Reels Backend sync, and local session persistence.
class FirebasePhoneAuthService {
  static bool _isCompletingSignIn = false;

  static bool get isCompletingSignIn => _isCompletingSignIn;

  /// Normalizes a user-entered mobile number by stripping whitespace, symbols,
  /// and leading trunk zeroes when combined with an international country code.
  static String normalizeMobileNumber(String rawInput) {
    String cleaned = rawInput.replaceAll(RegExp(r'[\s\-()]+'), '').trim();
    if (cleaned.startsWith('0') && cleaned.length > 7) {
      cleaned = cleaned.replaceFirst(RegExp(r'^0+'), '');
    }
    return cleaned;
  }

  /// Maps Firebase Auth error codes to concise, user-friendly messages.
  static String mapFirebaseError(FirebaseAuthException e) {
    switch (e.code) {
      case 'invalid-verification-code':
        return 'Invalid verification code. Please check the 6-digit OTP and try again.';
      case 'session-expired':
      case 'code-expired':
        return 'The OTP code has expired. Please tap Resend to request a new code.';
      case 'invalid-phone-number':
        return 'Please enter a valid mobile number with the correct country code.';
      case 'too-many-requests':
        return 'Too many OTP requests from this device. Please wait a few minutes and try again.';
      case 'quota-exceeded':
        return 'SMS verification quota exceeded. Please try again later.';
      case 'operation-not-allowed':
        if ((e.message ?? '').toLowerCase().contains('region')) {
          return 'SMS verification is not enabled for this country yet. Enable it in Firebase Auth → Settings → SMS region policy.';
        }
        return 'Phone OTP login is not enabled in Firebase Console. Enable Authentication → Sign-in method → Phone.';
      case 'missing-client-identifier':
      case 'app-not-authorized':
      case 'invalid-app-credential':
        return 'App verification failed. Please add this app\'s SHA-1 & SHA-256 keys in Firebase Console.';
      case 'captcha-check-failed':
        return 'Security verification failed. Please try again.';
      case 'network-request-failed':
        return 'Network error. Please check your internet connection and try again.';
      default:
        final msg = e.message?.trim();
        if (msg != null && msg.isNotEmpty) {
          return msg;
        }
        return 'Phone verification failed (${e.code}). Please try again.';
    }
  }

  /// Completes sign-in after MyDD's `POST secure/numberVerification` verified
  /// the 4-digit LocalSMS OTP (`smsType == "1"`).
  static Future<bool> completeLocalSmsSignIn({
    required MyDDAuthResult verifiedResult,
    required String accessToken,
    String? refreshToken,
    String? resolvedBaseUrl,
    required CountryItem country,
    required String cleanMobile,
    required String fullPhoneNumber,
    required String enteredName,
    required String referralCode,
  }) async {
    if (_isCompletingSignIn) return false;
    _isCompletingSignIn = true;

    try {
      final effectiveName =
          enteredName.trim().isNotEmpty ? enteredName.trim() : cleanMobile;

      final String finalEmail = (verifiedResult.userEmail != null &&
              verifiedResult.userEmail!.trim().isNotEmpty)
          ? verifiedResult.userEmail!.trim()
          : '$cleanMobile@gmail.com';
      final String finalUsername = (verifiedResult.userName != null &&
              verifiedResult.userName!.trim().isNotEmpty)
          ? verifiedResult.userName!.trim()
          : effectiveName;

      // Resolve actual userCountryId returned by DD server (fallback to selected country)
      String resolvedCountryId = country.id;
      final dynamic respMap = verifiedResult.rawResponse?['response'];
      if (respMap is Map && respMap['userCountryId'] != null) {
        final cid = respMap['userCountryId'].toString().trim();
        if (cid.isNotEmpty) resolvedCountryId = cid;
      }

      // Sync with Reels Backend (/user/checkRegister)
      await _syncReelsBackend(
        cleanMobile: cleanMobile,
        fullPhoneNumber: fullPhoneNumber,
        finalEmail: finalEmail,
        finalUsername: finalUsername,
        referralCode: referralCode,
      );

      // Persist verified MyDD LocalSMS session
      final prefs = await SharedPreferences.getInstance();
      await _persistMyddSession(
        prefs: prefs,
        token: accessToken,
        refreshToken: refreshToken,
        resolvedBaseUrl: resolvedBaseUrl ?? verifiedResult.resolvedBaseUrl,
        resolvedCountryId: resolvedCountryId,
        smsType: '1',
        loginProvider: 'mydd_local_sms_otp',
        country: country,
        finalEmail: finalEmail,
        finalUsername: finalUsername,
        fullPhoneNumber: fullPhoneNumber,
        myddResult: verifiedResult,
      );

      // Best-effort fetch live DD profile to populate QR UUID immediately
      try {
        final profile = await MyDDAuthService.fetchUserProfile(
          accessToken: accessToken,
        );
        if (profile != null) {
          final userDetails = profile['userDetails'];
          if (userDetails is List && userDetails.isNotEmpty) {
            final first = userDetails[0];
            if (first is Map) {
              final qrUuid = (first['userQRuuid'] ?? '').toString().trim();
              final qrCode = (first['userQRCode'] ?? '').toString().trim();
              if (qrUuid.isNotEmpty) {
                await prefs.setString('mydd_user_uuid', qrUuid);
              }
              if (qrCode.isNotEmpty) {
                await prefs.setString('mydd_qrcode', qrCode);
              }
            }
          }
        }
      } catch (e) {
        debugPrint('[PhoneAuth] Post-LocalSMS profile sync note: $e');
      }

      return true;
    } finally {
      _isCompletingSignIn = false;
    }
  }

  /// Completes sign-in immediately when MyDD returns `smsType == "0"` (auto-verified).
  static Future<bool> completeAutoVerifiedMyddSignIn({
    required MyDDAuthResult myddResult,
    required CountryItem country,
    required String cleanMobile,
    required String fullPhoneNumber,
    required String enteredName,
    required String referralCode,
  }) async {
    if (_isCompletingSignIn) return false;
    _isCompletingSignIn = true;

    try {
      final effectiveName =
          enteredName.trim().isNotEmpty ? enteredName.trim() : cleanMobile;
      final token = (myddResult.accessToken ?? '').trim().isNotEmpty
          ? myddResult.accessToken!.trim()
          : 'mydd_phone_${DateTime.now().millisecondsSinceEpoch}';
      final finalEmail = (myddResult.userEmail != null &&
              myddResult.userEmail!.trim().isNotEmpty)
          ? myddResult.userEmail!.trim()
          : '$cleanMobile@gmail.com';
      final finalUsername = (myddResult.userName != null &&
              myddResult.userName!.trim().isNotEmpty)
          ? myddResult.userName!.trim()
          : effectiveName;

      final String? reelsJwt = await _syncReelsBackend(
        cleanMobile: cleanMobile,
        fullPhoneNumber: fullPhoneNumber,
        finalEmail: finalEmail,
        finalUsername: finalUsername,
        referralCode: referralCode,
      );

      final prefs = await SharedPreferences.getInstance();
      await _persistMyddSession(
        prefs: prefs,
        token: token,
        reelsBackendJwt: reelsJwt,
        refreshToken: myddResult.refreshToken,
        resolvedBaseUrl: myddResult.resolvedBaseUrl,
        resolvedCountryId: country.id,
        smsType: '0',
        loginProvider: 'mydd_auto_verified',
        country: country,
        finalEmail: finalEmail,
        finalUsername: finalUsername,
        fullPhoneNumber: fullPhoneNumber,
        myddResult: myddResult,
      );

      return true;
    } finally {
      _isCompletingSignIn = false;
    }
  }

  /// Strictly verifies [credential] with Firebase Auth (`smsType == "2"` / FCM),
  /// then persists the MyDD session and syncs Reels Backend.
  ///
  /// Throws [FirebaseAuthException] if OTP verification fails — never bypasses
  /// Firebase verification.
  static Future<bool> completePhoneSignIn({
    required PhoneAuthCredential credential,
    required CountryItem country,
    required String cleanMobile,
    required String fullPhoneNumber,
    required String enteredName,
    required String referralCode,
    String? verificationId,
    MyDDAuthResult? preFetchedMyddResult,
  }) async {
    if (_isCompletingSignIn) {
      return false;
    }
    _isCompletingSignIn = true;

    try {
      final effectiveName =
          enteredName.trim().isNotEmpty ? enteredName.trim() : cleanMobile;

      // 1. Strictly authenticate with Firebase Auth (DO NOT swallow errors)
      final UserCredential userCredential =
          await FirebaseAuth.instance.signInWithCredential(credential);
      final User? firebaseUser = userCredential.user;
      if (firebaseUser == null) {
        throw FirebaseAuthException(
          code: 'user-not-found',
          message: 'Firebase sign-in succeeded without a user record.',
        );
      }

      debugPrint(
        '[PhoneAuth] Verified Firebase Phone Auth UID: ${firebaseUser.uid}',
      );

      // Update display name in Firebase profile (best-effort)
      try {
        if ((firebaseUser.displayName ?? '').trim().isEmpty ||
            enteredName.trim().isNotEmpty) {
          await firebaseUser.updateDisplayName(effectiveName);
          await firebaseUser.reload();
        }
      } catch (e) {
        debugPrint('[PhoneAuth] Firebase displayName update note: $e');
      }

      final String? firebaseIdToken = await firebaseUser.getIdToken();

      // 2. Reuse MyDD result from Step 1 checkRegisterV1 if already fetched;
      // otherwise make one clean call.
      final MyDDAuthResult myddResult = preFetchedMyddResult ??
          await MyDDAuthService.loginWithPhone(
            mobile: cleanMobile,
            countryCode: country.code,
            countryId: country.id,
            forceCountryId: true,
            name: effectiveName,
            referralCode: referralCode.trim(),
            verificationId: verificationId ?? '',
          );

      final String finalToken = (myddResult.accessToken != null &&
              myddResult.accessToken!.isNotEmpty)
          ? myddResult.accessToken!
          : (firebaseIdToken ??
              'mydd_phone_${DateTime.now().millisecondsSinceEpoch}');

      final String finalEmail = (myddResult.userEmail != null &&
              myddResult.userEmail!.trim().isNotEmpty)
          ? myddResult.userEmail!.trim()
          : '$cleanMobile@gmail.com';
      final String finalUsername = (myddResult.userName != null &&
              myddResult.userName!.isNotEmpty)
          ? myddResult.userName!
          : effectiveName;

      // 3. Register / Sync in Reels App Backend (/user/checkRegister)
      final String? reelsJwt = await _syncReelsBackend(
        cleanMobile: cleanMobile,
        fullPhoneNumber: fullPhoneNumber,
        finalEmail: finalEmail,
        finalUsername: finalUsername,
        referralCode: referralCode,
      );

      // 4. Persist session in SharedPreferences
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('firebase_uid', firebaseUser.uid);

      String resolvedCountryId = country.id;
      final dynamic respMap = myddResult.rawResponse?['response'];
      if (respMap is Map && respMap['userCountryId'] != null) {
        final cid = respMap['userCountryId'].toString().trim();
        if (cid.isNotEmpty) resolvedCountryId = cid;
      }

      await _persistMyddSession(
        prefs: prefs,
        token: finalToken,
        reelsBackendJwt: reelsJwt,
        refreshToken: myddResult.refreshToken,
        resolvedBaseUrl: myddResult.resolvedBaseUrl,
        resolvedCountryId: resolvedCountryId,
        smsType: myddResult.smsType ?? '2',
        loginProvider: 'firebase_phone_otp',
        country: country,
        finalEmail: finalEmail,
        finalUsername: finalUsername,
        fullPhoneNumber: fullPhoneNumber,
        myddResult: myddResult,
      );

      return true;
    } finally {
      _isCompletingSignIn = false;
    }
  }

  static Future<String?> _syncReelsBackend({
    required String cleanMobile,
    required String fullPhoneNumber,
    required String finalEmail,
    required String finalUsername,
    required String referralCode,
  }) async {
    try {
      final devId = 'balt_user_dev_$cleanMobile';
      final mobileType = (!kIsWeb && Platform.isIOS) ? 'I' : 'A';
      final res = await http
          .post(
            Uri.parse('${ApiConfig.baseUrl}/user/checkRegister'),
            headers: {'Content-Type': 'application/x-www-form-urlencoded'},
            body: {
              'grant_type': 'password',
              'client_id': 'saalai_app',
              'email': finalEmail,
              'password': 'BaltUser_$cleanMobile',
              'userMobile': fullPhoneNumber,
              'deviceID': devId,
              'mobileType': mobileType,
              'deviceToken': 'balt_device_token',
              'name': finalUsername,
              'referalCode': referralCode.trim(),
            },
          )
          .timeout(const Duration(seconds: 15));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        final jwt = (data is Map && data['response'] is Map)
            ? (data['response']['access_token'] ?? '').toString().trim()
            : '';
        if (FeedPostFollowButton.isReelsBackendJwt(jwt)) {
          return jwt;
        }
      }
    } catch (e) {
      debugPrint('[PhoneAuth] Reels Backend checkRegister note: $e');
    }
    return null;
  }

  static Future<void> _persistMyddSession({
    required SharedPreferences prefs,
    required String token,
    String? reelsBackendJwt,
    String? refreshToken,
    String? resolvedBaseUrl,
    required String resolvedCountryId,
    required String smsType,
    required String loginProvider,
    required CountryItem country,
    required String finalEmail,
    required String finalUsername,
    required String fullPhoneNumber,
    required MyDDAuthResult myddResult,
  }) async {
    MyWalletBottomSheet.clearSessionCache();
    await FeedPostFollowButton.clearSessionCache(prefs: prefs);
    final String effectiveBackendToken =
        (reelsBackendJwt != null && FeedPostFollowButton.isReelsBackendJwt(reelsBackendJwt))
            ? reelsBackendJwt
            : token;
    await prefs.setString('auth_token', effectiveBackendToken);
    await prefs.setString('jwtToken', effectiveBackendToken);
    final int? backendUid = FeedPostFollowButton.extractJwtUserId(effectiveBackendToken);
    if (backendUid != null) {
      await prefs.setInt('myUserId', backendUid);
      await prefs.setString('userId', backendUid.toString());
    }
    await prefs.setString('userEmail', finalEmail);
    await prefs.setString('userName', finalUsername);
    await prefs.setString('userMobile', fullPhoneNumber);
    await prefs.setString('userPhone', fullPhoneNumber);
    await prefs.setString('userCountryCode', '+${country.code}');
    await prefs.setString('userRole', 'user');
    await prefs.setString('login_provider', loginProvider);
    await prefs.setString('mydd_login_sms_type', smsType);
    await prefs.setBool('is_mydd_user', true);

    if (myddResult.userPhoto != null && myddResult.userPhoto!.isNotEmpty) {
      await prefs.setString('userPhoto', myddResult.userPhoto!);
    }

    final String myddToken = (myddResult.accessToken != null &&
            myddResult.accessToken!.isNotEmpty)
        ? myddResult.accessToken!
        : token;

    if (myddToken.isNotEmpty && !myddToken.startsWith('mydd_phone_')) {
      await prefs.setString('mydd_access_token', myddToken);
      await prefs.setString('mydd_v3_access_token', myddToken);
      await prefs.setString('mydd_v3_country_id', resolvedCountryId);
      if (resolvedBaseUrl != null && resolvedBaseUrl.trim().isNotEmpty) {
        await prefs.setString('mydd_v3_base_url', resolvedBaseUrl.trim());
      }
    }

    if (refreshToken != null && refreshToken.trim().isNotEmpty) {
      await prefs.setString('mydd_refresh_token', refreshToken.trim());
    }
    if (myddResult.userId != null && myddResult.userId!.isNotEmpty) {
      await prefs.setString('mydd_user_id', myddResult.userId!);
    }
    if (myddResult.userQRCode != null && myddResult.userQRCode!.isNotEmpty) {
      await prefs.setString('mydd_qrcode', myddResult.userQRCode!);
    }
    if (myddResult.userQRuuid != null && myddResult.userQRuuid!.isNotEmpty) {
      await prefs.setString('mydd_user_uuid', myddResult.userQRuuid!);
    }

    final dynamic rawRespMap = myddResult.rawResponse?['response'];
    if (rawRespMap is Map) {
      final pts = (rawRespMap['userTotalPoints'] ?? '').toString().trim();
      if (pts.isNotEmpty) {
        await prefs.setString('wallet_store_points', pts);
      }
    }
  }
}
