import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'country_data.dart';
import 'home_screen.dart';
import 'mydd_auth_service.dart';
import 'services/firebase_phone_auth_service.dart';

enum OtpVerificationMode {
  myddLocalSms,
  firebase,
}

class OtpScreen extends StatefulWidget {
  final OtpVerificationMode mode;
  final int otpLength;
  final CountryItem country;
  final String cleanMobile;
  final String fullPhoneNumber;
  final String enteredName;
  final String referralCode;

  // For Firebase OTP mode (smsType == 2)
  final String? verificationId;
  final int? resendToken;

  // For MyDD LocalSMS mode (smsType == 1) & shared MyDD session handoff
  final MyDDAuthResult? myddAuthResult;

  const OtpScreen({
    super.key,
    required this.mode,
    required this.otpLength,
    required this.country,
    required this.cleanMobile,
    required this.fullPhoneNumber,
    required this.enteredName,
    required this.referralCode,
    this.verificationId,
    this.resendToken,
    this.myddAuthResult,
  });

  @override
  State<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends State<OtpScreen> {
  static const Color _primaryDark = Color(0xFF1E232C);
  static const Color _accentRed = Color(0xFFEF0028);
  static const Color _inputFill = Color(0xFFF7F8F9);
  static const Color _inputBorder = Color(0xFFE8ECF4);
  static const Color _subtleGrey = Color(0xFF6A707C);

  late final List<TextEditingController> _controllers;
  late final List<FocusNode> _focusNodes;
  late final List<FocusNode> _keyboardFocusNodes;

  String? _verificationId;
  int? _resendToken;
  MyDDAuthResult? _activeMyddResult;

  bool _isVerifying = false;
  bool _isResending = false;
  String? _errorMessage;

  Timer? _timer;
  int _secondsRemaining = 60;
  bool _canResend = false;

  int get _otpLen => widget.otpLength;

  @override
  void initState() {
    super.initState();
    _controllers = List.generate(_otpLen, (_) => TextEditingController());
    _focusNodes = List.generate(_otpLen, (_) => FocusNode());
    _keyboardFocusNodes =
        List.generate(_otpLen, (_) => FocusNode(skipTraversal: true));

    _verificationId = widget.verificationId;
    _resendToken = widget.resendToken;
    _activeMyddResult = widget.myddAuthResult;
    _startResendTimer();

    for (final node in _focusNodes) {
      node.addListener(_onFocusChanged);
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _focusNodes.isNotEmpty) {
        _focusNodes[0].requestFocus();
      }
    });
  }

  void _onFocusChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _timer?.cancel();
    for (final node in _focusNodes) {
      node.removeListener(_onFocusChanged);
      node.dispose();
    }
    for (final node in _keyboardFocusNodes) {
      node.dispose();
    }
    for (final c in _controllers) {
      c.dispose();
    }
    super.dispose();
  }

  String get _currentOtp => _controllers.map((c) => c.text.trim()).join();

  bool get _isOtpComplete => _currentOtp.length == _otpLen;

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
        setState(() => _secondsRemaining--);
      } else {
        setState(() {
          _secondsRemaining = 0;
          _canResend = true;
        });
        timer.cancel();
      }
    });
  }

  void _clearOtpFields({bool focusFirst = true}) {
    for (final c in _controllers) {
      c.clear();
    }
    if (focusFirst && mounted && _focusNodes.isNotEmpty) {
      _focusNodes[0].requestFocus();
    }
    if (mounted) setState(() {});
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

  void _handleDigitInput(int index, String rawValue) {
    final digits = rawValue.replaceAll(RegExp(r'\D'), '');

    if (_errorMessage != null) {
      setState(() => _errorMessage = null);
    }

    // Handle full SMS autofill or clipboard paste into any box
    if (digits.length > 1) {
      final startIdx = digits.length >= _otpLen ? 0 : index;
      for (int i = 0; i < digits.length && (startIdx + i) < _otpLen; i++) {
        final target = _controllers[startIdx + i];
        target.text = digits[i];
        target.selection = TextSelection.collapsed(offset: target.text.length);
      }

      final nextIdx = startIdx + digits.length;
      if (nextIdx >= _otpLen || _isOtpComplete) {
        FocusScope.of(context).unfocus();
        setState(() {});
        if (_isOtpComplete && !_isVerifying) {
          _verifyOtp();
        }
      } else {
        _focusNodes[nextIdx].requestFocus();
        setState(() {});
      }
      return;
    }

    if (digits.isNotEmpty) {
      final singleDigit = digits[digits.length - 1];
      if (_controllers[index].text != singleDigit) {
        _controllers[index].text = singleDigit;
        _controllers[index].selection =
            const TextSelection.collapsed(offset: 1);
      }

      if (index < _otpLen - 1) {
        _focusNodes[index + 1].requestFocus();
      } else {
        _focusNodes[index].unfocus();
        if (_isOtpComplete && !_isVerifying) {
          _verifyOtp();
        }
      }
    } else if (index > 0) {
      _focusNodes[index - 1].requestFocus();
    }

    setState(() {});
  }

  void _handleKeyEvent(int index, KeyEvent event) {
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.backspace &&
        _controllers[index].text.isEmpty &&
        index > 0) {
      _controllers[index - 1].clear();
      _focusNodes[index - 1].requestFocus();
      setState(() => _errorMessage = null);
    }
  }

  Future<void> _verifyOtp() async {
    final otpCode = _currentOtp;
    if (otpCode.length < _otpLen) {
      setState(() {
        _errorMessage =
            'Please enter all $_otpLen digits of your verification code.';
      });
      return;
    }

    if (_isVerifying || FirebasePhoneAuthService.isCompletingSignIn) return;

    FocusScope.of(context).unfocus();
    setState(() {
      _isVerifying = true;
      _errorMessage = null;
    });

    if (widget.mode == OtpVerificationMode.myddLocalSms) {
      await _verifyMyddLocalSmsOtp(otpCode);
    } else {
      await _verifyFirebaseOtp(otpCode);
    }
  }

  Future<void> _verifyMyddLocalSmsOtp(String otpCode) async {
    final activeResult = _activeMyddResult ?? widget.myddAuthResult;
    final pendingToken = (activeResult?.accessToken ?? '').trim();
    if (pendingToken.isEmpty) {
      setState(() {
        _isVerifying = false;
        _errorMessage = 'Session expired. Please go back and request a new code.';
      });
      return;
    }

    try {
      final verifyRes = await MyDDAuthService.verifyLocalSmsOtp(
        accessToken: pendingToken,
        verificationCode: otpCode,
        preferredBaseUrl: activeResult?.resolvedBaseUrl,
      );

      if (!mounted) return;

      if (!verifyRes.success) {
        setState(() {
          _isVerifying = false;
          _errorMessage = verifyRes.errorMessage ??
              'Invalid verification code. Please try again.';
          if (verifyRes.errorType == '401') {
            _canResend = true;
            _secondsRemaining = 0;
            _timer?.cancel();
          }
        });
        _clearOtpFields(focusFirst: true);
        return;
      }

      final completed = await FirebasePhoneAuthService.completeLocalSmsSignIn(
        verifiedResult: verifyRes,
        accessToken: pendingToken,
        refreshToken: activeResult?.refreshToken,
        resolvedBaseUrl:
            verifyRes.resolvedBaseUrl ?? activeResult?.resolvedBaseUrl,
        country: widget.country,
        cleanMobile: widget.cleanMobile,
        fullPhoneNumber: widget.fullPhoneNumber,
        enteredName: widget.enteredName,
        referralCode: widget.referralCode,
      );

      if (!mounted) return;
      if (completed) {
        TextInput.finishAutofillContext();
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const HomeScreen()),
          (route) => false,
        );
      } else {
        setState(() => _isVerifying = false);
      }
    } catch (e) {
      debugPrint('[OtpScreen] LocalSMS verification error: $e');
      if (!mounted) return;
      setState(() {
        _isVerifying = false;
        _errorMessage = 'Unable to verify OTP right now. Please try again.';
      });
    }
  }

  Future<void> _verifyFirebaseOtp(String otpCode) async {
    if (_verificationId == null || _verificationId!.isEmpty) {
      setState(() {
        _isVerifying = false;
        _errorMessage = 'Verification session expired. Please tap Resend.';
      });
      return;
    }

    try {
      final credential = PhoneAuthProvider.credential(
        verificationId: _verificationId!,
        smsCode: otpCode,
      );

      final completed = await FirebasePhoneAuthService.completePhoneSignIn(
        credential: credential,
        country: widget.country,
        cleanMobile: widget.cleanMobile,
        fullPhoneNumber: widget.fullPhoneNumber,
        enteredName: widget.enteredName,
        referralCode: widget.referralCode,
        verificationId: _verificationId,
        preFetchedMyddResult: widget.myddAuthResult,
      );

      if (!mounted) return;
      if (completed) {
        TextInput.finishAutofillContext();
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const HomeScreen()),
          (route) => false,
        );
      } else {
        setState(() => _isVerifying = false);
      }
    } on FirebaseAuthException catch (e) {
      debugPrint(
        '[OtpScreen] Firebase OTP verification failed: ${e.code} - ${e.message}',
      );
      if (!mounted) return;
      final friendlyMsg = FirebasePhoneAuthService.mapFirebaseError(e);
      setState(() {
        _isVerifying = false;
        _errorMessage = friendlyMsg;
      });
      if (e.code == 'invalid-verification-code') {
        _clearOtpFields(focusFirst: true);
      }
    } catch (e) {
      debugPrint('[OtpScreen] Unexpected verification error: $e');
      if (!mounted) return;
      setState(() {
        _isVerifying = false;
        _errorMessage = 'Unable to verify OTP right now. Please try again.';
      });
    }
  }

  Future<void> _resendOtp() async {
    if (!_canResend || _isResending || _isVerifying) return;

    setState(() {
      _isResending = true;
      _errorMessage = null;
    });

    if (widget.mode == OtpVerificationMode.myddLocalSms) {
      final activeResult = _activeMyddResult ?? widget.myddAuthResult;
      final pendingToken = (activeResult?.accessToken ?? '').trim();
      String? msg;
      if (pendingToken.isNotEmpty) {
        msg = await MyDDAuthService.resendLocalSmsOtp(
          accessToken: pendingToken,
          preferredBaseUrl: activeResult?.resolvedBaseUrl,
        );
      }

      // If the pending token expired/was invalidated (e.g. HTTP 401), re-initiate
      // checkRegisterV1 to obtain a fresh pending OTP session.
      if (msg == null) {
        final refreshed = await MyDDAuthService.loginWithPhone(
          mobile: widget.cleanMobile,
          countryCode: widget.country.code,
          countryId: widget.country.id,
          forceCountryId: true,
          name: widget.enteredName,
          referralCode: widget.referralCode,
          verificationId: '',
        );
        if (!mounted) return;
        if (refreshed.success && (refreshed.accessToken ?? '').isNotEmpty) {
          _activeMyddResult = refreshed;
          final bool isAlreadyVerified =
              (refreshed.errorType == '201' || refreshed.errorType == '200') &&
                  (refreshed.userId ?? '').trim().isNotEmpty;
          if (isAlreadyVerified) {
            final completed =
                await FirebasePhoneAuthService.completeAutoVerifiedMyddSignIn(
              myddResult: refreshed,
              country: widget.country,
              cleanMobile: widget.cleanMobile,
              fullPhoneNumber: widget.fullPhoneNumber,
              enteredName: widget.enteredName,
              referralCode: widget.referralCode,
              smsType: refreshed.smsType ?? '1',
              loginProvider: 'mydd_verified_device',
            );
            if (!mounted) return;
            setState(() => _isResending = false);
            if (completed) {
              TextInput.finishAutofillContext();
              Navigator.of(context).pushAndRemoveUntil(
                MaterialPageRoute(builder: (_) => const HomeScreen()),
                (route) => false,
              );
            }
            return;
          }
          msg = 'A new verification code has been sent.';
        } else if (refreshed.errorMessage != null &&
            refreshed.errorMessage!.trim().isNotEmpty) {
          setState(() {
            _isResending = false;
            _errorMessage = refreshed.errorMessage;
          });
          return;
        }
      }

      if (!mounted) return;
      setState(() => _isResending = false);
      if (msg != null) {
        _clearOtpFields(focusFirst: true);
        _startResendTimer();
        _showSnackbar(msg);
      } else {
        setState(() {
          _errorMessage = 'Could not resend OTP right now. Please try again.';
        });
      }
      return;
    }

    debugPrint('[OtpScreen] Resending Firebase OTP to ${widget.fullPhoneNumber}');

    try {
      await FirebaseAuth.instance.verifyPhoneNumber(
        phoneNumber: widget.fullPhoneNumber,
        timeout: const Duration(seconds: 60),
        forceResendingToken: _resendToken,
        verificationCompleted: (PhoneAuthCredential credential) async {
          debugPrint('[OtpScreen] Instant verification completed after resend');
          if (!mounted) return;
          setState(() {
            _isResending = false;
            _isVerifying = true;
          });
          try {
            final completed =
                await FirebasePhoneAuthService.completePhoneSignIn(
              credential: credential,
              country: widget.country,
              cleanMobile: widget.cleanMobile,
              fullPhoneNumber: widget.fullPhoneNumber,
              enteredName: widget.enteredName,
              referralCode: widget.referralCode,
              verificationId: _verificationId,
              preFetchedMyddResult: widget.myddAuthResult,
            );
            if (!mounted) return;
            if (completed) {
              TextInput.finishAutofillContext();
              Navigator.of(context).pushAndRemoveUntil(
                MaterialPageRoute(builder: (_) => const HomeScreen()),
                (route) => false,
              );
            }
          } on FirebaseAuthException catch (e) {
            if (!mounted) return;
            setState(() {
              _isVerifying = false;
              _errorMessage = FirebasePhoneAuthService.mapFirebaseError(e);
            });
          } catch (_) {
            if (!mounted) return;
            setState(() {
              _isVerifying = false;
              _errorMessage =
                  'Auto-verification failed. Please enter the SMS code manually.';
            });
          }
        },
        verificationFailed: (FirebaseAuthException e) {
          debugPrint('[OtpScreen] Resend failed: ${e.code} - ${e.message}');
          if (!mounted) return;
          final msg = FirebasePhoneAuthService.mapFirebaseError(e);
          setState(() {
            _isResending = false;
            _errorMessage = msg;
          });
        },
        codeSent: (String newVerificationId, int? newResendToken) {
          debugPrint(
              '[OtpScreen] New OTP sent, verificationId: $newVerificationId');
          if (!mounted) return;
          setState(() {
            _verificationId = newVerificationId;
            _resendToken = newResendToken;
            _isResending = false;
            _errorMessage = null;
          });
          _clearOtpFields(focusFirst: true);
          _startResendTimer();
          _showSnackbar(
            'A new verification code was sent to ${widget.fullPhoneNumber}',
          );
        },
        codeAutoRetrievalTimeout: (String verificationId) {
          _verificationId = verificationId;
        },
      );
    } catch (e) {
      debugPrint('[OtpScreen] Resend exception: $e');
      if (!mounted) return;
      setState(() {
        _isResending = false;
        _errorMessage = 'Failed to resend code. Please try again.';
      });
    }
  }

  String _formatTimer(int totalSeconds) {
    final minutes = totalSeconds ~/ 60;
    final seconds = totalSeconds % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final formattedPhone = '+${widget.country.code} ${widget.cleanMobile}';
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
              const SizedBox(height: 8),

              // Back Button (<)
              GestureDetector(
                onTap: _isVerifying ? null : () => Navigator.pop(context),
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
                    child: Icon(
                      Icons.arrow_back_ios,
                      size: 18,
                      color: _primaryDark,
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 28),

              // Heading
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

              const SizedBox(height: 10),

              Text.rich(
                TextSpan(
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 15,
                    color: _subtleGrey,
                    height: 1.45,
                  ),
                  children: [
                    TextSpan(
                      text:
                          'Enter the $_otpLen-digit verification code sent to ',
                    ),
                    TextSpan(
                      text: formattedPhone,
                      style: const TextStyle(
                        color: _primaryDark,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const TextSpan(text: '.'),
                  ],
                ),
              ),

              const SizedBox(height: 6),

              // Change Phone Number Link
              GestureDetector(
                onTap: _isVerifying ? null : () => Navigator.pop(context),
                child: const Padding(
                  padding: EdgeInsets.symmetric(vertical: 4),
                  child: Text(
                    'Wrong phone number? Change',
                    style: TextStyle(
                      color: _accentRed,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 28),

              // 4-Digit (MyDD LocalSMS) or 6-Digit (Firebase) OTP Input Boxes
              AutofillGroup(
                child: Row(
                  mainAxisAlignment: _otpLen <= 4
                      ? MainAxisAlignment.spaceBetween
                      : MainAxisAlignment.start,
                  children: List.generate(_otpLen, (index) {
                    final isFocused = _focusNodes[index].hasFocus;
                    final hasDigit = _controllers[index].text.isNotEmpty;

                    final Color borderColor = hasError
                        ? _accentRed
                        : isFocused
                            ? _accentRed
                            : hasDigit
                                ? _primaryDark
                                : _inputBorder;

                    final double borderWidth =
                        (isFocused || hasError) ? 1.8 : (hasDigit ? 1.3 : 1.0);

                    final Color fillColor = hasError
                        ? const Color(0xFFFFF1F3)
                        : (isFocused || hasDigit)
                            ? Colors.white
                            : _inputFill;

                    final double gap = _otpLen <= 4 ? 14.0 : 8.0;

                    return Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(
                          right: index < _otpLen - 1 ? gap : 0.0,
                        ),
                        child: KeyboardListener(
                          focusNode: _keyboardFocusNodes[index],
                          onKeyEvent: (event) => _handleKeyEvent(index, event),
                          child: Container(
                            height: 58,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: fillColor,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: borderColor,
                                width: borderWidth,
                              ),
                            ),
                            child: TextField(
                              controller: _controllers[index],
                              focusNode: _focusNodes[index],
                              enabled: !_isVerifying,
                              textAlign: TextAlign.center,
                              keyboardType: TextInputType.number,
                              textInputAction: index < _otpLen - 1
                                  ? TextInputAction.next
                                  : TextInputAction.done,
                              autofillHints: index == 0
                                  ? const [AutofillHints.oneTimeCode]
                                  : null,
                              style: const TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w700,
                                color: _primaryDark,
                              ),
                              cursorColor: _accentRed,
                              decoration: const InputDecoration(
                                filled: false,
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                disabledBorder: InputBorder.none,
                                isDense: true,
                                contentPadding: EdgeInsets.zero,
                              ),
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                              ],
                              onTap: () {
                                final ctrl = _controllers[index];
                                if (ctrl.text.isNotEmpty) {
                                  ctrl.selection = TextSelection(
                                    baseOffset: 0,
                                    extentOffset: ctrl.text.length,
                                  );
                                }
                              },
                              onChanged: (val) => _handleDigitInput(index, val),
                              onSubmitted: (_) {
                                if (_isOtpComplete && !_isVerifying) {
                                  _verifyOtp();
                                }
                              },
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                ),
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

              const SizedBox(height: 26),

              // Verify Button
              GestureDetector(
                onTap: (_isVerifying || !_isOtpComplete) ? null : _verifyOtp,
                behavior: HitTestBehavior.opaque,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: double.infinity,
                  height: 50,
                  decoration: BoxDecoration(
                    color: (_isOtpComplete || _isVerifying)
                        ? _primaryDark
                        : _primaryDark.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  alignment: Alignment.center,
                  child: _isVerifying
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2.5,
                          ),
                        )
                      : const Text(
                          'Verify & Continue',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                ),
              ),

              const SizedBox(height: 28),

              // Resend Code Footer
              Center(
                child: _isResending
                    ? const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              color: _accentRed,
                              strokeWidth: 2,
                            ),
                          ),
                          SizedBox(width: 8),
                          Text(
                            'Sending new code...',
                            style: TextStyle(
                              fontSize: 14.5,
                              color: _subtleGrey,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      )
                    : Text.rich(
                        TextSpan(
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 14.5,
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
                                color: _canResend ? _accentRed : _subtleGrey,
                                fontWeight: FontWeight.w700,
                              ),
                              recognizer: TapGestureRecognizer()
                                ..onTap = _canResend ? _resendOtp : null,
                            ),
                          ],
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
