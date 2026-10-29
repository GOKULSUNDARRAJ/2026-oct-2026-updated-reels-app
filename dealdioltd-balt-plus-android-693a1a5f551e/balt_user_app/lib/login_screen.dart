import 'dart:async';
import 'dart:convert';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'home_screen.dart';
import 'api_config.dart';
import 'mydd_auth_service.dart';
import 'country_data.dart';

class LoginScreen extends StatefulWidget {
  final bool initialIsSignUp;
  final String? initialErrorMessage;

  const LoginScreen({
    super.key,
    this.initialIsSignUp = false,
    this.initialErrorMessage,
  });

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  // Reels Design Palette (Matching reference mockup media_1787327849209.png)
  static const Color _primaryDark = Color(0xFF1E232C);
  static const Color _accentCyan = Color(0xFF35C2C1);
  static const Color _inputFill = Color(0xFFF7F8F9);
  static const Color _inputBorder = Color(0xFFE8ECF4);
  static const Color _hintGrey = Color(0xFF8391A1);
  static const Color _subtleGrey = Color(0xFF6A707C);

  // Form Controllers
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _referralController = TextEditingController();

  // 6-digit OTP Controllers and Focus Nodes
  final List<TextEditingController> _otpControllers =
      List.generate(6, (_) => TextEditingController());
  final List<FocusNode> _otpFocusNodes =
      List.generate(6, (_) => FocusNode());

  CountryItem _selectedCountry = defaultCountry;

  bool _isOtpScreen = false;
  bool _isLoading = false;
  bool _agreedToTerms = true;

  String? _verificationId;
  int? _resendToken;

  // Countdown timer for OTP resend
  Timer? _timer;
  int _secondsRemaining = 60;
  bool _canResend = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialErrorMessage != null &&
        widget.initialErrorMessage!.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _showSnackbar(widget.initialErrorMessage!, isError: true);
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _nameController.dispose();
    _phoneController.dispose();
    _referralController.dispose();
    for (final c in _otpControllers) {
      c.dispose();
    }
    for (final f in _otpFocusNodes) {
      f.dispose();
    }
    super.dispose();
  }

  void _startResendTimer() {
    _timer?.cancel();
    setState(() {
      _secondsRemaining = 60;
      _canResend = false;
    });

    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_secondsRemaining > 1) {
        setState(() {
          _secondsRemaining--;
        });
      } else {
        setState(() {
          _secondsRemaining = 0;
          _canResend = true;
        });
        timer.cancel();
      }
    });
  }

  void _showSnackbar(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
        ),
        backgroundColor: isError ? Colors.redAccent.shade700 : _primaryDark,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        margin: const EdgeInsets.all(16),
        duration: const Duration(seconds: 4),
      ),
    );
  }

  // -------------------------------------------------------------
  // Country Picker Modal (Reels Style)
  // -------------------------------------------------------------
  void _openCountryPicker() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        String filter = '';
        return StatefulBuilder(
          builder: (context, setModalState) {
            final filteredCountries = allCountries.where((c) {
              final query = filter.toLowerCase().trim();
              if (query.isEmpty) return true;
              return c.name.toLowerCase().contains(query) ||
                  c.code.contains(query) ||
                  c.shortName.toLowerCase().contains(query);
            }).toList();

            return Container(
              height: MediaQuery.of(context).size.height * 0.75,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              child: Column(
                children: [
                  Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 14),
                    decoration: BoxDecoration(
                      color: _inputBorder,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const Text(
                    'Select Country',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: _primaryDark,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    decoration: BoxDecoration(
                      color: _inputFill,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: _inputBorder),
                    ),
                    child: TextField(
                      autofocus: false,
                      onChanged: (val) {
                        setModalState(() {
                          filter = val;
                        });
                      },
                      style: const TextStyle(color: _primaryDark, fontSize: 14),
                      decoration: const InputDecoration(
                        hintText: 'Search country or code...',
                        hintStyle: TextStyle(color: _hintGrey, fontSize: 14),
                        prefixIcon: Icon(Icons.search, color: _hintGrey, size: 20),
                        border: InputBorder.none,
                        contentPadding: EdgeInsets.symmetric(vertical: 12),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: ListView.builder(
                      itemCount: filteredCountries.length,
                      itemBuilder: (context, index) {
                        final country = filteredCountries[index];
                        final isSelected = country.id == _selectedCountry.id &&
                            country.code == _selectedCountry.code;

                        return ListTile(
                          onTap: () {
                            setState(() {
                              _selectedCountry = country;
                            });
                            Navigator.pop(context);
                          },
                          leading: Text(
                            country.flag,
                            style: const TextStyle(fontSize: 24),
                          ),
                          title: Text(
                            country.name,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                              color: isSelected ? _accentCyan : _primaryDark,
                            ),
                          ),
                          trailing: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? _accentCyan.withOpacity(0.12)
                                  : Colors.grey.shade100,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              '+${country.code}',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: isSelected ? _accentCyan : _subtleGrey,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  // -------------------------------------------------------------
  // Step 1: Send Verification Code
  // -------------------------------------------------------------
  Future<void> _sendOtp({bool isResend = false}) async {
    final phoneText =
        _phoneController.text.replaceAll(RegExp(r'[\s\-()]+'), '').trim();

    if (phoneText.isEmpty) {
      _showSnackbar('Please enter your mobile phone number', isError: true);
      return;
    }

    if (!_agreedToTerms) {
      _showSnackbar('Please agree to the Terms & Privacy Policy to continue', isError: true);
      return;
    }

    final fullPhoneNumber = '+${_selectedCountry.code}$phoneText';
    setState(() => _isLoading = true);

    debugPrint('[PhoneAuth] Sending SMS verification code to: $fullPhoneNumber');

    try {
      await FirebaseAuth.instance.verifyPhoneNumber(
        phoneNumber: fullPhoneNumber,
        timeout: const Duration(seconds: 60),
        verificationCompleted: (PhoneAuthCredential credential) async {
          debugPrint('[PhoneAuth] Instant verification completed by Firebase');
          await _completeRegistrationAndSignIn(credential, fullPhoneNumber);
        },
        verificationFailed: (FirebaseAuthException e) {
          debugPrint('[PhoneAuth] Verification failed: ${e.code} - ${e.message}');
          if (!mounted) return;
          setState(() => _isLoading = false);
          _handleFirebaseFailureDialog(e, fullPhoneNumber, phoneText);
        },
        codeSent: (String verificationId, int? resendToken) {
          debugPrint('[PhoneAuth] Code sent, verificationId: $verificationId');
          if (!mounted) return;
          setState(() {
            _verificationId = verificationId;
            _resendToken = resendToken;
            _isOtpScreen = true;
            _isLoading = false;
          });
          _startResendTimer();
          _showSnackbar('Verification code sent to $fullPhoneNumber');
          Future.delayed(const Duration(milliseconds: 300), () {
            if (_otpFocusNodes.isNotEmpty && mounted) {
              _otpFocusNodes[0].requestFocus();
            }
          });
        },
        codeAutoRetrievalTimeout: (String verificationId) {
          _verificationId = verificationId;
        },
        forceResendingToken: isResend ? _resendToken : null,
      );
    } catch (e) {
      debugPrint('[PhoneAuth] Send error: $e');
      if (!mounted) return;
      setState(() => _isLoading = false);
      _showSnackbar('Failed to send SMS code: $e', isError: true);
    }
  }

  void _handleFirebaseFailureDialog(
      FirebaseAuthException e, String fullPhoneNumber, String cleanMobile) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          'SMS Verification',
          style: TextStyle(fontWeight: FontWeight.bold, color: _primaryDark),
        ),
        content: Text(
          'Firebase SMS notice (${e.code}).\n\n'
          'Would you like to register directly in Reels app and MyDD Points for this number?',
          style: const TextStyle(fontSize: 14, color: _subtleGrey, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel', style: TextStyle(color: _hintGrey)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: _primaryDark,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () async {
              Navigator.pop(ctx);
              await _completeDirectRegistration(cleanMobile, fullPhoneNumber);
            },
            child: const Text('Continue', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------
  // Step 2: Verify OTP
  // -------------------------------------------------------------
  Future<void> _verifyOtp() async {
    final otpCode = _otpControllers.map((c) => c.text.trim()).join();
    if (otpCode.length < 6) {
      _showSnackbar('Please enter the full 6-digit verification code', isError: true);
      return;
    }

    final cleanMobile =
        _phoneController.text.replaceAll(RegExp(r'[\s\-()]+'), '').trim();
    final fullPhoneNumber = '+${_selectedCountry.code}$cleanMobile';

    setState(() => _isLoading = true);

    try {
      if (_verificationId != null && _verificationId!.isNotEmpty) {
        final credential = PhoneAuthProvider.credential(
          verificationId: _verificationId!,
          smsCode: otpCode,
        );
        await _completeRegistrationAndSignIn(credential, fullPhoneNumber);
      } else {
        await _completeDirectRegistration(cleanMobile, fullPhoneNumber);
      }
    } on FirebaseAuthException catch (e) {
      debugPrint('[PhoneAuth] OTP verification failed: ${e.code}');
      if (!mounted) return;
      setState(() => _isLoading = false);
      if (e.code == 'invalid-verification-code') {
        _showSnackbar('Invalid code. Please enter the correct OTP.', isError: true);
      } else {
        _showSnackbar(e.message ?? 'Verification failed', isError: true);
      }
    } catch (e) {
      debugPrint('[PhoneAuth] Verification error: $e');
      if (!mounted) return;
      setState(() => _isLoading = false);
      _showSnackbar('Verification failed: $e', isError: true);
    }
  }

  // -------------------------------------------------------------
  // Complete Registration & Sign In (Firebase + MyDD Points + Reels Backend)
  // -------------------------------------------------------------
  Future<void> _completeRegistrationAndSignIn(
      PhoneAuthCredential credential, String fullPhoneNumber) async {
    try {
      final cleanMobile =
          _phoneController.text.replaceAll(RegExp(r'[\s\-()]+'), '').trim();
      final enteredName = _nameController.text.trim();
      final effectiveName = enteredName.isNotEmpty
          ? enteredName
          : cleanMobile;

      // 1. Sign In & Register in Reels App Firebase Auth
      UserCredential? userCredential;
      try {
        userCredential =
            await FirebaseAuth.instance.signInWithCredential(credential);
        debugPrint('[PhoneAuth] Successfully signed in to Reels Firebase with UID: ${userCredential.user?.uid}');
      } catch (e) {
        debugPrint('[PhoneAuth] Firebase signInWithCredential note: $e');
      }

      // Ensure Firebase User Profile is updated in Reels App Firebase
      if (FirebaseAuth.instance.currentUser != null) {
        try {
          await FirebaseAuth.instance.currentUser?.updateDisplayName(effectiveName);
          await FirebaseAuth.instance.currentUser?.reload();
        } catch (e) {
          debugPrint('[PhoneAuth] Error updating Firebase profile: $e');
        }
      }

      final firebaseIdToken = await FirebaseAuth.instance.currentUser?.getIdToken();

      // 2. Call MyDD Points Function (checkRegisterV1)
      final myddResult = await MyDDAuthService.loginWithPhone(
        mobile: cleanMobile,
        countryCode: _selectedCountry.code,
        countryId: _selectedCountry.id,
        name: effectiveName,
        referralCode: _referralController.text.trim(),
        verificationId: _verificationId ?? firebaseIdToken,
      );

      final String finalToken = (myddResult.accessToken != null &&
              myddResult.accessToken!.isNotEmpty)
          ? myddResult.accessToken!
          : (firebaseIdToken ??
              'mydd_phone_${DateTime.now().millisecondsSinceEpoch}');

      final String finalEmail = '$cleanMobile@gmail.com';

      final String finalUsername = (myddResult.userName != null &&
              myddResult.userName!.isNotEmpty)
          ? myddResult.userName!
          : effectiveName;

      // 3. Register / Sync in Reels App Backend (/user/checkRegister)
      try {
        final devId = 'balt_user_dev_${cleanMobile}';
        await http
            .post(
              Uri.parse('${ApiConfig.baseUrl}/user/checkRegister'),
              headers: {'Content-Type': 'application/x-www-form-urlencoded'},
              body: {
                "grant_type": "password",
                "client_id": "saalai_app",
                "email": finalEmail,
                "password": "BaltUser_$cleanMobile",
                "userMobile": fullPhoneNumber,
                "deviceID": devId,
                "mobileType": "A",
                "deviceToken": "balt_device_token",
                "name": finalUsername,
                "referalCode": _referralController.text.trim(),
              },
            )
            .timeout(const Duration(seconds: 15));
      } catch (e) {
        debugPrint('[PhoneAuth] Reels Backend checkRegister note: $e');
      }

      // 4. Persist User Session in SharedPreferences
      await _persistSessionAndNavigate(
        token: finalToken,
        email: finalEmail,
        username: finalUsername,
        phone: fullPhoneNumber,
        myddResult: myddResult,
      );
    } catch (e) {
      debugPrint('[PhoneAuth] Error in completion pipeline: $e');
      if (!mounted) return;
      setState(() => _isLoading = false);
      _showSnackbar('Authentication error: $e', isError: true);
    }
  }

  // -------------------------------------------------------------
  // Complete Direct Registration (Test Mode / Emulators)
  // -------------------------------------------------------------
  Future<void> _completeDirectRegistration(
      String cleanMobile, String fullPhoneNumber) async {
    setState(() => _isLoading = true);
    try {
      final enteredName = _nameController.text.trim();
      final effectiveName = enteredName.isNotEmpty
          ? enteredName
          : cleanMobile;

      // 1. Ensure user is registered in Reels Firebase Auth
      final syntheticEmail = '$cleanMobile@gmail.com';
      try {
        await FirebaseAuth.instance.signInWithEmailAndPassword(
          email: syntheticEmail,
          password: 'BaltUser_$cleanMobile',
        );
      } catch (_) {
        try {
          await FirebaseAuth.instance.createUserWithEmailAndPassword(
            email: syntheticEmail,
            password: 'BaltUser_$cleanMobile',
          );
        } catch (e) {
          debugPrint('[PhoneAuth] Firebase fallback user creation note: $e');
        }
      }

      if (FirebaseAuth.instance.currentUser != null) {
        try {
          await FirebaseAuth.instance.currentUser?.updateDisplayName(effectiveName);
          await FirebaseAuth.instance.currentUser?.reload();
        } catch (_) {}
      }

      final firebaseIdToken = await FirebaseAuth.instance.currentUser?.getIdToken();

      // 2. Call MyDD Points Function (checkRegisterV1)
      final myddResult = await MyDDAuthService.loginWithPhone(
        mobile: cleanMobile,
        countryCode: _selectedCountry.code,
        countryId: _selectedCountry.id,
        name: effectiveName,
        referralCode: _referralController.text.trim(),
        verificationId: 'direct_mydd_auth',
      );

      final String finalToken = (myddResult.accessToken != null &&
              myddResult.accessToken!.isNotEmpty)
          ? myddResult.accessToken!
          : (firebaseIdToken ?? 'mydd_phone_${DateTime.now().millisecondsSinceEpoch}');

      final String finalEmail = '$cleanMobile@gmail.com';

      final String finalUsername = (myddResult.userName != null &&
              myddResult.userName!.isNotEmpty)
          ? myddResult.userName!
          : effectiveName;

      // 3. Sync with Reels Backend
      try {
        final devId = 'balt_user_dev_${cleanMobile}';
        await http
            .post(
              Uri.parse('${ApiConfig.baseUrl}/user/checkRegister'),
              headers: {'Content-Type': 'application/x-www-form-urlencoded'},
              body: {
                "grant_type": "password",
                "client_id": "saalai_app",
                "email": finalEmail,
                "password": "BaltUser_$cleanMobile",
                "userMobile": fullPhoneNumber,
                "deviceID": devId,
                "mobileType": "A",
                "deviceToken": "balt_device_token",
                "name": finalUsername,
                "referalCode": _referralController.text.trim(),
              },
            )
            .timeout(const Duration(seconds: 15));
      } catch (e) {
        debugPrint('[PhoneAuth] Reels Backend sync note: $e');
      }

      await _persistSessionAndNavigate(
        token: finalToken,
        email: finalEmail,
        username: finalUsername,
        phone: fullPhoneNumber,
        myddResult: myddResult,
      );
    } catch (e) {
      debugPrint('[PhoneAuth] Direct registration error: $e');
      if (!mounted) return;
      setState(() => _isLoading = false);
      _showSnackbar('Registration error: $e', isError: true);
    }
  }

  // -------------------------------------------------------------
  // Session Persistence & Navigation to HomeScreen
  // -------------------------------------------------------------
  Future<void> _persistSessionAndNavigate({
    required String token,
    required String email,
    required String username,
    required String phone,
    required MyDDAuthResult myddResult,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('auth_token', token);
    await prefs.setString('jwtToken', token);
    await prefs.setString('userEmail', email);
    await prefs.setString('userName', username);
    await prefs.setString('userMobile', phone);
    await prefs.setString('userPhone', phone);
    await prefs.setString('userRole', 'user');
    await prefs.setString('login_provider', 'myddpoints_phone');
    await prefs.setBool('is_mydd_user', true);

    if (myddResult.userPhoto != null && myddResult.userPhoto!.isNotEmpty) {
      await prefs.setString('userPhoto', myddResult.userPhoto!);
    }
    if (myddResult.accessToken != null && myddResult.accessToken!.isNotEmpty) {
      await prefs.setString('mydd_access_token', myddResult.accessToken!);
    }
    if (myddResult.userId != null) {
      await prefs.setString('mydd_user_id', myddResult.userId!);
    }
    if (myddResult.userQRCode != null) {
      await prefs.setString('mydd_qrcode', myddResult.userQRCode!);
    }
    if (myddResult.userQRuuid != null) {
      await prefs.setString('mydd_user_uuid', myddResult.userQRuuid!);
    }

    if (!mounted) return;
    setState(() => _isLoading = false);

    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const HomeScreen()),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 16.0),
          child: _isOtpScreen ? _buildOtpView() : _buildPhoneInputView(),
        ),
      ),
    );
  }

  // -------------------------------------------------------------
  // View 1: Phone Input (Reels UI Style)
  // -------------------------------------------------------------
  Widget _buildPhoneInputView() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),

        // 1. Back Button (<) matching Reels UI
        GestureDetector(
          onTap: () {
            if (Navigator.canPop(context)) {
              Navigator.pop(context);
            }
          },
          behavior: HitTestBehavior.opaque,
          child: Container(
            width: 41,
            height: 41,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _inputBorder, width: 1.0),
            ),
            alignment: Alignment.center,
            child: const Padding(
              padding: EdgeInsets.only(left: 6.0),
              child: Icon(Icons.arrow_back_ios, size: 18, color: _primaryDark),
            ),
          ),
        ),

        const SizedBox(height: 32),

        // 2. Large Welcome Title Heading matching Reels UI
        const Text(
          'Welcome back! Glad\nto see you, Again!',
          style: TextStyle(
            fontSize: 30,
            fontWeight: FontWeight.w800,
            color: _primaryDark,
            height: 1.25,
            letterSpacing: -0.5,
          ),
        ),

        const SizedBox(height: 32),

        // 3. Full Name Field (Reels UI Style)
        Container(
          decoration: BoxDecoration(
            color: _inputFill,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: _inputBorder, width: 1.0),
          ),
          child: TextField(
            controller: _nameController,
            textCapitalization: TextCapitalization.words,
            style: const TextStyle(
                color: _primaryDark, fontSize: 15, fontWeight: FontWeight.w500),
            cursorColor: _primaryDark,
            decoration: const InputDecoration(
              hintText: 'Enter your name (optional)',
              hintStyle: TextStyle(
                  color: _hintGrey, fontSize: 15, fontWeight: FontWeight.w400),
              border: InputBorder.none,
              contentPadding:
                  EdgeInsets.symmetric(horizontal: 18.0, vertical: 18.0),
            ),
          ),
        ),

        const SizedBox(height: 16),

        // 4. Combined Country Selector + Phone Number Field (Reels UI Style)
        Container(
          decoration: BoxDecoration(
            color: _inputFill,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: _inputBorder, width: 1.0),
          ),
          child: Row(
            children: [
              InkWell(
                onTap: _openCountryPicker,
                borderRadius:
                    const BorderRadius.horizontal(left: Radius.circular(8)),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 14.0, vertical: 18.0),
                  child: Row(
                    children: [
                      Text(_selectedCountry.flag,
                          style: const TextStyle(fontSize: 20)),
                      const SizedBox(width: 6),
                      Text(
                        '+${_selectedCountry.code}',
                        style: const TextStyle(
                          color: _primaryDark,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: 4),
                      const Icon(Icons.keyboard_arrow_down,
                          size: 18, color: _subtleGrey),
                    ],
                  ),
                ),
              ),
              Container(
                width: 1,
                height: 28,
                color: _inputBorder,
              ),
              Expanded(
                child: TextField(
                  controller: _phoneController,
                  keyboardType: TextInputType.phone,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  style: const TextStyle(
                      color: _primaryDark,
                      fontSize: 15,
                      fontWeight: FontWeight.w600),
                  cursorColor: _primaryDark,
                  decoration: const InputDecoration(
                    hintText: 'Enter your phone number',
                    hintStyle: TextStyle(
                        color: _hintGrey,
                        fontSize: 15,
                        fontWeight: FontWeight.w400),
                    border: InputBorder.none,
                    contentPadding:
                        EdgeInsets.symmetric(horizontal: 14.0, vertical: 18.0),
                  ),
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 16),

        // 5. Promo / Referral Code Field (Optional)
        Container(
          decoration: BoxDecoration(
            color: _inputFill,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: _inputBorder, width: 1.0),
          ),
          child: TextField(
            controller: _referralController,
            textCapitalization: TextCapitalization.characters,
            style: const TextStyle(
                color: _primaryDark, fontSize: 15, fontWeight: FontWeight.w500),
            cursorColor: _primaryDark,
            decoration: const InputDecoration(
              hintText: 'Referral / Promo code (optional)',
              hintStyle: TextStyle(
                  color: _hintGrey, fontSize: 15, fontWeight: FontWeight.w400),
              border: InputBorder.none,
              contentPadding:
                  EdgeInsets.symmetric(horizontal: 18.0, vertical: 18.0),
            ),
          ),
        ),

        const SizedBox(height: 18),

        // 6. Terms & Conditions
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            SizedBox(
              height: 22,
              width: 22,
              child: Checkbox(
                value: _agreedToTerms,
                activeColor: _primaryDark,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(4)),
                onChanged: (val) => setState(() => _agreedToTerms = val ?? false),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: RichText(
                text: TextSpan(
                  style: const TextStyle(color: _subtleGrey, fontSize: 13),
                  children: [
                    const TextSpan(text: 'By continuing, you agree to our '),
                    TextSpan(
                      text: 'Terms & Conditions',
                      style: const TextStyle(
                        color: _accentCyan,
                        fontWeight: FontWeight.bold,
                      ),
                      recognizer: TapGestureRecognizer()
                        ..onTap = () {
                          _showSnackbar('Terms & Conditions');
                        },
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),

        const SizedBox(height: 28),

        // 7. Primary Action Button (Solid Dark Reels Button)
        GestureDetector(
          onTap: _isLoading ? null : () => _sendOtp(isResend: false),
          behavior: HitTestBehavior.opaque,
          child: Container(
            width: double.infinity,
            height: 56,
            decoration: BoxDecoration(
              color: _primaryDark,
              borderRadius: BorderRadius.circular(8),
            ),
            alignment: Alignment.center,
            child: _isLoading
                ? const SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(
                      color: Colors.white,
                      strokeWidth: 2.5,
                    ),
                  )
                : const Text(
                    'Send Code',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
          ),
        ),

        const SizedBox(height: 24),
      ],
    );
  }

  // -------------------------------------------------------------
  // View 2: OTP Verification (Reels UI Style)
  // -------------------------------------------------------------
  Widget _buildOtpView() {
    final cleanMobile =
        _phoneController.text.replaceAll(RegExp(r'[\s\-()]+'), '').trim();
    final fullNumber = '+${_selectedCountry.code} $cleanMobile';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),

        // Back Button (<)
        GestureDetector(
          onTap: () {
            setState(() {
              _isOtpScreen = false;
            });
          },
          behavior: HitTestBehavior.opaque,
          child: Container(
            width: 41,
            height: 41,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _inputBorder, width: 1.0),
            ),
            alignment: Alignment.center,
            child: const Padding(
              padding: EdgeInsets.only(left: 6.0),
              child: Icon(Icons.arrow_back_ios, size: 18, color: _primaryDark),
            ),
          ),
        ),

        const SizedBox(height: 32),

        // Title Heading
        const Text(
          'OTP Verification',
          style: TextStyle(
            fontSize: 30,
            fontWeight: FontWeight.w800,
            color: _primaryDark,
            height: 1.25,
            letterSpacing: -0.5,
          ),
        ),
        const SizedBox(height: 12),

        RichText(
          text: TextSpan(
            style: const TextStyle(
              fontSize: 15,
              color: _subtleGrey,
              height: 1.4,
            ),
            children: [
              const TextSpan(
                  text: 'Enter the verification code we just sent on your mobile number '),
              TextSpan(
                text: fullNumber,
                style: const TextStyle(
                  color: _primaryDark,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const TextSpan(text: '.'),
            ],
          ),
        ),

        const SizedBox(height: 8),

        // Edit Number Link
        InkWell(
          onTap: () => setState(() => _isOtpScreen = false),
          child: const Padding(
            padding: EdgeInsets.symmetric(vertical: 4),
            child: Text(
              'Wrong phone number? Edit',
              style: TextStyle(
                color: _accentCyan,
                fontSize: 14,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),

        const SizedBox(height: 32),

        // 6 OTP Digit Boxes in Reels Style
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: List.generate(6, (index) {
            return SizedBox(
              width: 48,
              height: 60,
              child: TextField(
                controller: _otpControllers[index],
                focusNode: _otpFocusNodes[index],
                textAlign: TextAlign.center,
                keyboardType: TextInputType.number,
                maxLength: 1,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: _primaryDark,
                ),
                cursorColor: _primaryDark,
                decoration: InputDecoration(
                  counterText: '',
                  filled: true,
                  fillColor: _inputFill,
                  contentPadding: EdgeInsets.zero,
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide:
                        const BorderSide(color: _inputBorder, width: 1.0),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide:
                        const BorderSide(color: _accentCyan, width: 2.0),
                  ),
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                ],
                onChanged: (val) {
                  // Handle pasting full 6-digit code into single field
                  if (val.length > 1) {
                    final cleanVal = val.replaceAll(RegExp(r'\D'), '');
                    for (int i = 0; i < 6 && i < cleanVal.length; i++) {
                      _otpControllers[i].text = cleanVal[i];
                    }
                    if (cleanVal.length >= 6) {
                      _otpFocusNodes[5].unfocus();
                      _verifyOtp();
                    }
                    return;
                  }

                  if (val.isNotEmpty) {
                    if (index < 5) {
                      _otpFocusNodes[index + 1].requestFocus();
                    } else {
                      _otpFocusNodes[index].unfocus();
                      _verifyOtp();
                    }
                  } else {
                    if (index > 0) {
                      _otpFocusNodes[index - 1].requestFocus();
                    }
                  }
                },
              ),
            );
          }),
        ),

        const SizedBox(height: 32),

        // Primary Action: "Verify" (Solid Dark Reels Button)
        GestureDetector(
          onTap: _isLoading ? null : _verifyOtp,
          behavior: HitTestBehavior.opaque,
          child: Container(
            width: double.infinity,
            height: 56,
            decoration: BoxDecoration(
              color: _primaryDark,
              borderRadius: BorderRadius.circular(8),
            ),
            alignment: Alignment.center,
            child: _isLoading
                ? const SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(
                      color: Colors.white,
                      strokeWidth: 2.5,
                    ),
                  )
                : const Text(
                    'Verify',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
          ),
        ),

        const SizedBox(height: 36),

        // Footer Resend Link matching Reels UI
        Center(
          child: RichText(
            text: TextSpan(
              style: const TextStyle(
                fontSize: 15,
                color: _primaryDark,
                fontWeight: FontWeight.w500,
              ),
              children: [
                const TextSpan(text: "Didn't receive code? "),
                TextSpan(
                  text: _canResend
                      ? 'Resend'
                      : 'Resend in ${_formatTimer(_secondsRemaining)}',
                  style: TextStyle(
                    color: _canResend ? _accentCyan : _subtleGrey,
                    fontWeight: FontWeight.bold,
                  ),
                  recognizer: TapGestureRecognizer()
                    ..onTap = _canResend
                        ? () {
                            if (!_isLoading) {
                              _sendOtp(isResend: true);
                            }
                          }
                        : null,
                ),
              ],
            ),
          ),
        ),

        const SizedBox(height: 24),
      ],
    );
  }

  String _formatTimer(int totalSeconds) {
    final minutes = totalSeconds ~/ 60;
    final seconds = totalSeconds % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }
}
