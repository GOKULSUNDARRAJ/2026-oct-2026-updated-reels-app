import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'country_data.dart';
import 'home_screen.dart';
import 'mydd_auth_service.dart';
import 'otp_screen.dart';
import 'services/firebase_phone_auth_service.dart';
import 'services/monetization_service.dart';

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
  static const Color _primaryDark = Color(0xFF1E232C);
  static const Color _accentRed = Color(0xFFEF0028);
  static const Color _inputFill = Color(0xFFF7F8F9);
  static const Color _inputBorder = Color(0xFFE8ECF4);
  static const Color _hintGrey = Color(0xFF8391A1);
  static const Color _subtleGrey = Color(0xFF6A707C);

  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _referralController = TextEditingController();

  CountryItem _selectedCountry = defaultCountry;

  bool _isLoading = false;
  bool _agreedToTerms = true;
  String? _errorMessage;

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
    _nameController.dispose();
    _phoneController.dispose();
    _referralController.dispose();
    super.dispose();
  }

  void _showSnackbar(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w600,
          ),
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
  // Country Picker Modal (No Flag Icons)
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
                        prefixIcon:
                            Icon(Icons.search, color: _hintGrey, size: 20),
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
                              _errorMessage = null;
                            });
                            Navigator.pop(context);
                          },
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 2,
                          ),
                          title: Text(
                            country.name,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: isSelected
                                  ? FontWeight.bold
                                  : FontWeight.w500,
                              color: isSelected ? _accentRed : _primaryDark,
                            ),
                          ),
                          trailing: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? _accentRed.withValues(alpha: 0.12)
                                  : Colors.grey.shade100,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              '+${country.code}',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: isSelected ? _accentRed : _subtleGrey,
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
  // Send OTP Verification Code (Matches official MyDD Points flow:
  // checkRegisterV1 -> smsType 1: MyDD 4-digit LocalSMS + numberVerification,
  // smsType 2: Firebase 6-digit Phone OTP, smsType 0: auto-verified)
  // -------------------------------------------------------------
  Future<void> _sendOtp() async {
    final cleanMobile =
        FirebasePhoneAuthService.normalizeMobileNumber(_phoneController.text);

    if (cleanMobile.isEmpty) {
      setState(() => _errorMessage = 'Please enter your mobile phone number.');
      return;
    }

    if (cleanMobile.length < 6) {
      setState(() {
        _errorMessage = 'Please enter a valid mobile phone number.';
      });
      return;
    }

    if (!_agreedToTerms) {
      setState(() {
        _errorMessage = 'Please agree to the Terms & Conditions to continue.';
      });
      return;
    }

    FocusScope.of(context).unfocus();

    final country = _selectedCountry;
    final bool isIndia = country.code.replaceAll('+', '').trim() == '91' ||
        country.id.trim() == '97';
    final fullPhoneNumber = '+${country.code}$cleanMobile';
    final enteredName = _nameController.text.trim();
    final referralCode = _referralController.text.trim();

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    // Pull latest Super Admin MyDD Base URL before sending OTP so admin URL updates apply immediately
    try {
      final cfg = await MonetizationService.instance
          .fetchConfig(forceRefresh: true)
          .timeout(const Duration(seconds: 3));
      await MyDDAuthService.applyConfiguredBaseUrl(cfg.myddBaseUrl);
    } catch (_) {}

    debugPrint(
      '[PhoneAuth] Step 1: Calling MyDD checkRegisterV1 (${MyDDAuthService.baseUrl}) for $fullPhoneNumber (countryId=${country.id}, isIndia=$isIndia)',
    );

    // Clear any stale local cooldown when user explicitly initiates a fresh login
    MyDDAuthService.clearRateLimitState();

    MyDDAuthResult? myddResult;
    try {
      myddResult = await MyDDAuthService.loginWithPhone(
        mobile: cleanMobile,
        countryCode: country.code,
        countryId: country.id,
        forceCountryId: true,
        name: enteredName,
        referralCode: referralCode,
        verificationId: '',
      );
    } catch (e) {
      debugPrint('[PhoneAuth] MyDD checkRegisterV1 exception: $e');
    }

    if (!mounted) return;

    // 1. MyDD LocalSMS OTP flow (smsType == "1", or India +91 which ALWAYS uses LocalSMS)
    // MyDD checkRegisterV1 returns:
    // - error_type == "202": new/unverified device; MyDD sent a 4-digit SMS OTP and
    //   issued a pending token that activates upon POST secure/numberVerification.
    // - error_type == "201" (with userId): device is ALREADY verified by MyDD and the
    //   issued token is already active (matches SignUpActivity.kt:748-776). Passing a
    //   "201" token to secure/numberVerification is rejected with 401 by MyDD because
    //   that endpoint only accepts pending "202" tokens.
    if (myddResult != null &&
        myddResult.success &&
        (myddResult.smsType == '1' ||
            (isIndia && myddResult.smsType != '0')) &&
        (myddResult.accessToken ?? '').isNotEmpty) {
      final bool isAlreadyVerifiedDevice =
          (myddResult.errorType == '201' || myddResult.errorType == '200') &&
              (myddResult.userId ?? '').trim().isNotEmpty;

      if (isAlreadyVerifiedDevice) {
        debugPrint(
          '[PhoneAuth] MyDD returned smsType=${myddResult.smsType} with error_type=${myddResult.errorType} '
          '(userId=${myddResult.userId}) — device already verified by MyDD. Completing sign-in.',
        );
        final completed =
            await FirebasePhoneAuthService.completeAutoVerifiedMyddSignIn(
          myddResult: myddResult,
          country: country,
          cleanMobile: cleanMobile,
          fullPhoneNumber: fullPhoneNumber,
          enteredName: enteredName,
          referralCode: referralCode,
          smsType: '1',
          loginProvider: 'mydd_verified_device',
        );
        if (!mounted) return;
        if (completed) {
          Navigator.of(context).pushAndRemoveUntil(
            MaterialPageRoute(builder: (_) => const HomeScreen()),
            (route) => false,
          );
        } else {
          setState(() => _isLoading = false);
        }
        return;
      }

      debugPrint(
        '[PhoneAuth] MyDD LocalSMS active (smsType=${myddResult.smsType}, error_type=${myddResult.errorType}, isIndia=$isIndia). Navigating to 4-digit OtpScreen.',
      );
      setState(() {
        _isLoading = false;
        _errorMessage = null;
      });
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => OtpScreen(
            mode: OtpVerificationMode.myddLocalSms,
            otpLength: 4,
            country: country,
            cleanMobile: cleanMobile,
            fullPhoneNumber: fullPhoneNumber,
            enteredName: enteredName,
            referralCode: referralCode,
            myddAuthResult: myddResult,
          ),
        ),
      );
      return;
    }

    // 2. MyDD auto-verified flow (smsType == "0")
    if (myddResult != null && myddResult.success && myddResult.smsType == '0') {
      debugPrint('[PhoneAuth] MyDD returned smsType=0 (auto-verified).');
      final completed =
          await FirebasePhoneAuthService.completeAutoVerifiedMyddSignIn(
        myddResult: myddResult,
        country: country,
        cleanMobile: cleanMobile,
        fullPhoneNumber: fullPhoneNumber,
        enteredName: enteredName,
        referralCode: referralCode,
      );
      if (!mounted) return;
      if (completed) {
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const HomeScreen()),
          (route) => false,
        );
      } else {
        setState(() => _isLoading = false);
      }
      return;
    }

    // If DD explicitly rate-limited this request with (TM), report cleanly
    if (myddResult != null &&
        !myddResult.success &&
        MyDDAuthService.isRateLimited) {
      setState(() {
        _isLoading = false;
        _errorMessage =
            'Too many login attempts right now. Please wait 1–2 minutes and try again.';
      });
      return;
    }

    // India (+91) must ALWAYS use LocalSMS — never fall back to Firebase 6-digit OTP
    if (isIndia) {
      debugPrint(
        '[PhoneAuth] India (+91) blocked from Firebase fallback. MyDD LocalSMS failed: '
        'baseUrl=${MyDDAuthService.baseUrl}, errorType=${myddResult?.errorType}, msg=${myddResult?.errorMessage}',
      );
      setState(() {
        _isLoading = false;
        _errorMessage = (myddResult?.errorMessage != null &&
                myddResult!.errorMessage!.trim().isNotEmpty)
            ? myddResult.errorMessage!.trim()
            : 'Unable to send Local SMS OTP right now. Please try again.';
      });
      return;
    }

    // 3. Firebase Phone OTP flow (smsType == "2" / FCM, e.g., UK +44, US +1, etc.)
    debugPrint(
      '[PhoneAuth] Requesting Firebase 6-digit SMS OTP for: $fullPhoneNumber (smsType=${myddResult?.smsType})',
    );

    final preFetchedMydd = (myddResult != null && myddResult.success)
        ? myddResult
        : null;

    try {
      await FirebaseAuth.instance.verifyPhoneNumber(
        phoneNumber: fullPhoneNumber,
        timeout: const Duration(seconds: 60),
        verificationCompleted: (PhoneAuthCredential credential) async {
          debugPrint('[PhoneAuth] Instant verification completed by Firebase');
          if (!mounted) return;
          setState(() => _isLoading = true);
          try {
            final completed =
                await FirebasePhoneAuthService.completePhoneSignIn(
              credential: credential,
              country: country,
              cleanMobile: cleanMobile,
              fullPhoneNumber: fullPhoneNumber,
              enteredName: enteredName,
              referralCode: referralCode,
              preFetchedMyddResult: preFetchedMydd,
            );
            if (!mounted) return;
            if (completed) {
              Navigator.of(context).pushAndRemoveUntil(
                MaterialPageRoute(builder: (_) => const HomeScreen()),
                (route) => false,
              );
            } else {
              setState(() => _isLoading = false);
            }
          } on FirebaseAuthException catch (e) {
            debugPrint(
              '[PhoneAuth] Instant verification sign-in error: ${e.code} - ${e.message}',
            );
            if (!mounted) return;
            final msg = FirebasePhoneAuthService.mapFirebaseError(e);
            setState(() {
              _isLoading = false;
              _errorMessage = msg;
            });
          } catch (e) {
            debugPrint('[PhoneAuth] Instant verification completion error: $e');
            if (!mounted) return;
            setState(() {
              _isLoading = false;
              _errorMessage = 'Sign-in failed. Please try again.';
            });
          }
        },
        verificationFailed: (FirebaseAuthException e) {
          debugPrint(
            '[PhoneAuth] Firebase verificationFailed: ${e.code} - ${e.message}',
          );
          if (!mounted) return;
          final msg = FirebasePhoneAuthService.mapFirebaseError(e);
          setState(() {
            _isLoading = false;
            _errorMessage = msg;
          });
        },
        codeSent: (String verificationId, int? resendToken) {
          debugPrint(
            '[PhoneAuth] Firebase OTP sent, verificationId: $verificationId',
          );
          if (!mounted) return;
          setState(() {
            _isLoading = false;
            _errorMessage = null;
          });
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => OtpScreen(
                mode: OtpVerificationMode.firebase,
                otpLength: 6,
                country: country,
                cleanMobile: cleanMobile,
                fullPhoneNumber: fullPhoneNumber,
                enteredName: enteredName,
                referralCode: referralCode,
                verificationId: verificationId,
                resendToken: resendToken,
                myddAuthResult: preFetchedMydd,
              ),
            ),
          );
        },
        codeAutoRetrievalTimeout: (String verificationId) {
          debugPrint('[PhoneAuth] Auto-retrieval timeout: $verificationId');
        },
      );
    } on FirebaseAuthException catch (e) {
      debugPrint(
          '[PhoneAuth] verifyPhoneNumber FirebaseAuthException: ${e.code}');
      if (!mounted) return;
      final msg = FirebasePhoneAuthService.mapFirebaseError(e);
      setState(() {
        _isLoading = false;
        _errorMessage = msg;
      });
    } catch (e) {
      debugPrint('[PhoneAuth] verifyPhoneNumber unexpected error: $e');
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = 'Failed to send verification code. Please try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasError = _errorMessage != null && _errorMessage!.isNotEmpty;

    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 36),

              // Welcome Title Heading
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

              // Full Name Field (Optional)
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
                    color: _primaryDark,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w500,
                  ),
                  cursorColor: _primaryDark,
                  decoration: const InputDecoration(
                    hintText: 'Enter your name (optional)',
                    hintStyle: TextStyle(
                      color: _hintGrey,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w400,
                    ),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 16.0,
                      vertical: 13.0,
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 12),

              // Combined Country Selector + Phone Number Field
              Container(
                decoration: BoxDecoration(
                  color: _inputFill,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: hasError
                        ? _accentRed.withValues(alpha: 0.6)
                        : _inputBorder,
                    width: 1.0,
                  ),
                ),
                child: Row(
                  children: [
                    InkWell(
                      onTap: _isLoading ? null : _openCountryPicker,
                      borderRadius: const BorderRadius.horizontal(
                        left: Radius.circular(8),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14.0,
                          vertical: 13.0,
                        ),
                        child: Row(
                          children: [
                            Text(
                              '+${_selectedCountry.code}',
                              style: const TextStyle(
                                color: _primaryDark,
                                fontSize: 14.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(width: 4),
                            const Icon(
                              Icons.keyboard_arrow_down,
                              size: 18,
                              color: _subtleGrey,
                            ),
                          ],
                        ),
                      ),
                    ),
                    Container(
                      width: 1,
                      height: 22,
                      color: _inputBorder,
                    ),
                    Expanded(
                      child: TextField(
                        controller: _phoneController,
                        keyboardType: TextInputType.phone,
                        textInputAction: TextInputAction.done,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        onChanged: (_) {
                          if (_errorMessage != null) {
                            setState(() => _errorMessage = null);
                          }
                        },
                        onSubmitted: (_) {
                          if (!_isLoading) _sendOtp();
                        },
                        style: const TextStyle(
                          color: _primaryDark,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                        ),
                        cursorColor: _primaryDark,
                        decoration: const InputDecoration(
                          hintText: 'Enter your phone number',
                          hintStyle: TextStyle(
                            color: _hintGrey,
                            fontSize: 14.5,
                            fontWeight: FontWeight.w400,
                          ),
                          border: InputBorder.none,
                          isDense: true,
                          contentPadding: EdgeInsets.symmetric(
                            horizontal: 14.0,
                            vertical: 13.0,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 12),

              // Referral / Promo Code Field (Optional)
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
                    color: _primaryDark,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w500,
                  ),
                  cursorColor: _primaryDark,
                  decoration: const InputDecoration(
                    hintText: 'Referral / Promo code (optional)',
                    hintStyle: TextStyle(
                      color: _hintGrey,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w400,
                    ),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 16.0,
                      vertical: 13.0,
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 16),

              // Terms & Conditions Checkbox
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  SizedBox(
                    height: 22,
                    width: 22,
                    child: Checkbox(
                      value: _agreedToTerms,
                      activeColor: _accentRed,
                      checkColor: Colors.white,
                      side: const BorderSide(
                        color: Color(0xFF94A3B8),
                        width: 1.5,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(4),
                      ),
                      onChanged: (val) => setState(() {
                        _agreedToTerms = val ?? false;
                        if (_agreedToTerms && _errorMessage != null) {
                          _errorMessage = null;
                        }
                      }),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          color: _subtleGrey,
                          fontSize: 13,
                        ),
                        children: [
                          const TextSpan(
                              text: 'By continuing, you agree to our '),
                          TextSpan(
                            text: 'Terms & Conditions',
                            style: const TextStyle(
                              color: _accentRed,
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

              if (hasError) ...[
                const SizedBox(height: 14),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF1F3),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: _accentRed.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 1),
                        child: Icon(
                          Icons.error_outline_rounded,
                          size: 18,
                          color: _accentRed,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _errorMessage!,
                          style: const TextStyle(
                            color: Color(0xFFB4001E),
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            height: 1.35,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 22),

              // Primary Action Button: Send Code
              GestureDetector(
                onTap: _isLoading ? null : _sendOtp,
                behavior: HitTestBehavior.opaque,
                child: Container(
                  width: double.infinity,
                  height: 50,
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
          ),
        ),
      ),
    );
  }
}
