import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'home_screen.dart';
import 'login_screen.dart';
import 'new_media_screen.dart';
import 'api_config.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with TickerProviderStateMixin {
  late AnimationController _introController;
  late AnimationController _loopController;
  late Animation<double> _fadeAnimation;
  late Animation<double> _scaleAnimation;
  late Animation<Offset> _slideAnimation;
  late Animation<double> _subtitleFade;
  bool _hasNavigated = false;

  @override
  void initState() {
    super.initState();

    _introController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );

    _loopController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..repeat();

    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _introController,
        curve: const Interval(0.0, 0.55, curve: Curves.easeOut),
      ),
    );

    _scaleAnimation = Tween<double>(begin: 0.55, end: 1.0).animate(
      CurvedAnimation(
        parent: _introController,
        curve: const Interval(0.0, 0.75, curve: Curves.easeOutBack),
      ),
    );

    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, 0.35),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _introController,
        curve: const Interval(0.25, 0.85, curve: Curves.easeOutCubic),
      ),
    );

    _subtitleFade = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _introController,
        curve: const Interval(0.45, 1.0, curve: Curves.easeOut),
      ),
    );

    _introController.forward();

    // Check token after 1.8 seconds and navigate safely
    Future.delayed(const Duration(milliseconds: 1800), _checkAuthAndNavigate);
  }

  Future<void> _checkAuthAndNavigate() async {
    if (_hasNavigated || !mounted) return;
    _hasNavigated = true;

    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('auth_token') ?? prefs.getString('jwtToken');
      final userEmail = prefs.getString('userEmail');
      final currentFirebaseUser = FirebaseAuth.instance.currentUser;
      final role = prefs.getString('userRole') ?? 'user';

      final bool hasActiveSession = (token != null && token.isNotEmpty) ||
          (userEmail != null && userEmail.isNotEmpty) ||
          (currentFirebaseUser != null);

      debugPrint("LOGCAT_DEBUG: [SplashScreen] Auth status: hasActiveSession=$hasActiveSession, role=$role, email=$userEmail");

      if (!mounted) return;

      if (hasActiveSession) {
        final bool isAdmin = (userEmail?.toLowerCase() == 'admin123@gmail.com') ||
            (prefs.getString('userName')?.toLowerCase() == 'admin123') ||
            (role.toLowerCase() == 'admin');

        // Check backend if non-admin user account still exists or is suspended/deactivated
        if (!isAdmin) {
          try {
            final checkEmail = (userEmail ?? currentFirebaseUser?.email ?? '').trim();
            final verifyRes = await http.post(
              Uri.parse('${ApiConfig.baseUrl}/auth/verify-session'),
              headers: {
                'Content-Type': 'application/json',
                if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
              },
              body: jsonEncode({
                'email': checkEmail,
                'username': prefs.getString('userName'),
              }),
            ).timeout(const Duration(seconds: 4));

            if (verifyRes.statusCode == 401 || verifyRes.statusCode == 403 || verifyRes.statusCode == 404 || verifyRes.statusCode == 200) {
              final bodyStr = verifyRes.body.toLowerCase();
              Map<String, dynamic> data = {};
              try {
                data = jsonDecode(verifyRes.body) as Map<String, dynamic>;
              } catch (_) {}

              final bool isSuspended = data['suspended'] == true ||
                  data['status'] == 'suspended' ||
                  data['accountStatus'] == 'suspended' ||
                  bodyStr.contains('account_suspended') ||
                  bodyStr.contains('"suspended":true');
              final bool isDeactivated = data['deactivated'] == true ||
                  data['status'] == 'deactivated' ||
                  data['accountStatus'] == 'deactivated' ||
                  bodyStr.contains('account_deactivated') ||
                  bodyStr.contains('"deactivated":true');
              final bool isDeleted = data['deleted'] == true ||
                  bodyStr.contains('account_deleted') ||
                  bodyStr.contains('"deleted":true');

              if (isSuspended || isDeactivated || isDeleted || (verifyRes.statusCode == 200 && data['valid'] == false)) {
                debugPrint("LOGCAT_DEBUG: [SplashScreen] Account suspended/deactivated/deleted. Clearing session and showing popup.");
                await prefs.clear();
                await FirebaseAuth.instance.signOut();
                if (mounted) {
                  final String title = isSuspended
                      ? 'Account Suspended'
                      : (isDeactivated ? 'Account Deactivated' : 'Account Deleted');
                  final String msg = (data['message'] ?? '').toString().trim();
                  final String defaultMsg = isSuspended
                      ? 'Your shop account has been suspended by the administrator. You have been logged out. Please contact support for assistance.'
                      : (isDeactivated
                          ? 'Your shop account has been deactivated by the administrator. You have been logged out.'
                          : 'Your account has been deleted by an administrator.');
                  await showDialog(
                    context: context,
                    barrierDismissible: false,
                    builder: (dialogCtx) => AlertDialog(
                      backgroundColor: const Color(0xFF1E232C),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      title: Row(
                        children: [
                          const Icon(Icons.person_off_rounded, color: Colors.redAccent, size: 28),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              title,
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18),
                            ),
                          ),
                        ],
                      ),
                      content: Text(
                        msg.isNotEmpty ? msg : defaultMsg,
                        style: const TextStyle(color: Colors.white70, fontSize: 14, height: 1.4),
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(dialogCtx),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                            decoration: BoxDecoration(
                              color: const Color(0xFF35C2C1),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Text(
                              'OK',
                              style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                  if (mounted) {
                    Navigator.of(context).pushReplacement(
                      MaterialPageRoute(builder: (_) => const LoginScreen(initialIsSignUp: false)),
                    );
                  }
                  return;
                }
              }
            }
          } catch (e) {
            debugPrint("LOGCAT_DEBUG: [SplashScreen] verify-session check timeout/offline: $e");
          }
        }

        if (!isAdmin) {
          // Verify that the active session actually belongs to a registered Shop account
          bool isValidShop = false;
          final checkEmail = (userEmail ?? currentFirebaseUser?.email ?? '').trim().toLowerCase();
          final checkPrefix = checkEmail.split('@').first;
          final checkName = (prefs.getString('userName') ?? checkPrefix).trim().toLowerCase();
          try {
            final restRes = await http.get(Uri.parse('${ApiConfig.baseUrl}/auth/restaurants')).timeout(const Duration(seconds: 4));
            if (restRes.statusCode == 200) {
              final decoded = jsonDecode(restRes.body);
              final List<dynamic> list = decoded is List ? decoded : (decoded is Map && decoded['value'] is List ? decoded['value'] : []);
              for (final rest in list) {
                final rName = (rest['username'] ?? rest['name'] ?? rest['restaurantName'] ?? '').toString().trim().toLowerCase();
                final rEmail = (rest['email'] ?? '').toString().trim().toLowerCase();
                final rBio = (rest['bio'] ?? rest['description'] ?? '').toString().toLowerCase();
                final bool emailMatch = checkEmail.isNotEmpty && (rEmail == checkEmail || rBio.contains('ema $checkEmail') || rBio.contains('ema:$checkEmail') || rBio.contains('§ema§$checkEmail'));
                final bool nameMatch = rName.isNotEmpty && (rName == checkPrefix || rName == checkName || rName == checkEmail);
                if (emailMatch || nameMatch) {
                  isValidShop = true;
                  break;
                }
              }
            }
            if (!isValidShop && checkName.isNotEmpty) {
              final uRes = await http.get(Uri.parse('${ApiConfig.baseUrl}/auth/user-by-name/${Uri.encodeComponent(checkName)}')).timeout(const Duration(seconds: 4));
              if (uRes.statusCode == 200) {
                final uData = jsonDecode(uRes.body);
                final uRole = (uData['role'] ?? '').toString().toLowerCase();
                if (uRole == 'shopowner' || uRole == 'shop' || uRole == 'vendor') {
                  isValidShop = true;
                }
              }
            }
            if (!isValidShop) {
              await prefs.clear();
              await FirebaseAuth.instance.signOut();
              if (mounted) {
                Navigator.of(context).pushReplacement(
                  MaterialPageRoute(builder: (_) => const LoginScreen(initialIsSignUp: false)),
                );
                return;
              }
            }
          } catch (_) {}
          await prefs.setString('userRole', 'shopowner');
        }
        if (!mounted) return;
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const HomeScreen(initialNavIndex: 0)),
        );
      } else {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const LoginScreen(initialIsSignUp: false)),
        );
      }
    } catch (e) {
      debugPrint("LOGCAT_DEBUG: [SplashScreen] Auth check error: $e");
      if (mounted) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const LoginScreen(initialIsSignUp: false)),
        );
      }
    }
  }

  @override
  void dispose() {
    _introController.dispose();
    _loopController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF070913),
      body: AnimatedBuilder(
        animation: Listenable.merge([_introController, _loopController]),
        builder: (context, _) {
          final double loopVal = _loopController.value;
          final double pulse = 0.5 + 0.5 * math.sin(loopVal * 2 * math.pi);
          final double ring1Progress = loopVal;
          final double ring2Progress = (loopVal + 0.5) % 1.0;

          return Stack(
            fit: StackFit.expand,
            children: [
              // 1. Ambient Animated Glow Orbs
              Positioned(
                top: -80 + 25 * math.sin(loopVal * 2 * math.pi),
                left: -60 + 20 * math.cos(loopVal * 2 * math.pi),
                child: Container(
                  width: 300,
                  height: 300,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        const Color(0xFFFF2E63).withOpacity(0.22),
                        const Color(0xFFFF6D00).withOpacity(0.08),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),
              Positioned(
                bottom: -100 + 25 * math.cos(loopVal * 2 * math.pi),
                right: -70 + 20 * math.sin(loopVal * 2 * math.pi),
                child: Container(
                  width: 320,
                  height: 320,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        const Color(0xFFFFB800).withOpacity(0.18),
                        const Color(0xFF35C2C1).withOpacity(0.08),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),

              // 2. Center Animated Brand Emblem + Typography
              Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    // Animated Emblem with Expanding Ripple Rings
                    FadeTransition(
                      opacity: _fadeAnimation,
                      child: ScaleTransition(
                        scale: _scaleAnimation,
                        child: SizedBox(
                          width: 170,
                          height: 170,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              // Outer expanding pulse ring 1
                              Transform.scale(
                                scale: 0.75 + ring1Progress * 0.75,
                                child: Container(
                                  width: 120,
                                  height: 120,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(36),
                                    border: Border.all(
                                      color: const Color(0xFFFF6D00)
                                          .withOpacity((1.0 - ring1Progress) * 0.38),
                                      width: 1.8,
                                    ),
                                  ),
                                ),
                              ),
                              // Outer expanding pulse ring 2
                              Transform.scale(
                                scale: 0.75 + ring2Progress * 0.75,
                                child: Container(
                                  width: 120,
                                  height: 120,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(36),
                                    border: Border.all(
                                      color: const Color(0xFFFF2E63)
                                          .withOpacity((1.0 - ring2Progress) * 0.32),
                                      width: 1.5,
                                    ),
                                  ),
                                ),
                              ),
                              // Glowing backdrop shadow
                              Container(
                                width: 108,
                                height: 108,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(32),
                                  boxShadow: [
                                    BoxShadow(
                                      color: const Color(0xFFFF3D57)
                                          .withOpacity(0.35 + 0.15 * pulse),
                                      blurRadius: 32 + 12 * pulse,
                                      spreadRadius: 2 + 3 * pulse,
                                    ),
                                    BoxShadow(
                                      color: const Color(0xFFFF9100)
                                          .withOpacity(0.25 + 0.1 * pulse),
                                      blurRadius: 20,
                                      offset: const Offset(0, 8),
                                    ),
                                  ],
                                ),
                              ),
                              // Main 3D Gradient Squircle Emblem
                              Transform.rotate(
                                angle: 0.03 * math.sin(loopVal * 2 * math.pi),
                                child: Container(
                                  width: 108,
                                  height: 108,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(30),
                                    gradient: const LinearGradient(
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                      colors: [
                                        Color(0xFFFF2E63),
                                        Color(0xFFFF6D00),
                                        Color(0xFFFFB800),
                                      ],
                                    ),
                                    border: Border.all(
                                      color: Colors.white.withOpacity(0.32),
                                      width: 1.8,
                                    ),
                                  ),
                                  child: Stack(
                                    alignment: Alignment.center,
                                    children: [
                                      // Subtle top glass reflection
                                      Positioned(
                                        top: 0,
                                        left: 0,
                                        right: 0,
                                        height: 52,
                                        child: Container(
                                          decoration: BoxDecoration(
                                            borderRadius: const BorderRadius.vertical(
                                              top: Radius.circular(28),
                                            ),
                                            gradient: LinearGradient(
                                              begin: Alignment.topCenter,
                                              end: Alignment.bottomCenter,
                                              colors: [
                                                Colors.white.withOpacity(0.28),
                                                Colors.white.withOpacity(0.0),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                      // Reels Play + Store Icon
                                      const Icon(
                                        Icons.play_arrow_rounded,
                                        color: Colors.white,
                                        size: 62,
                                      ),
                                      Positioned(
                                        bottom: 12,
                                        right: 12,
                                        child: Container(
                                          padding: const EdgeInsets.all(5),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFF0F172A),
                                            shape: BoxShape.circle,
                                            border: Border.all(
                                              color: Colors.white,
                                              width: 1.5,
                                            ),
                                          ),
                                          child: const Icon(
                                            Icons.storefront_rounded,
                                            color: Color(0xFFFFB800),
                                            size: 14,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(height: 22),

                    // Slide + Fade App Title
                    SlideTransition(
                      position: _slideAnimation,
                      child: FadeTransition(
                        opacity: _subtitleFade,
                        child: Column(
                          children: [
                            ShaderMask(
                              shaderCallback: (bounds) => const LinearGradient(
                                colors: [
                                  Colors.white,
                                  Color(0xFFFFE0B2),
                                  Colors.white,
                                ],
                              ).createShader(bounds),
                              child: const Text(
                                'Insta Shop',
                                style: TextStyle(
                                  fontSize: 34,
                                  fontWeight: FontWeight.w900,
                                  color: Colors.white,
                                  letterSpacing: -0.6,
                                  height: 1.1,
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withOpacity(0.06),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: Colors.white.withOpacity(0.12),
                                  width: 1,
                                ),
                              ),
                              child: const Text(
                                'MERCHANT & CREATOR STUDIO',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFFFFB800),
                                  letterSpacing: 2.8,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // 3. Bottom Animated Wave Bars & Progress Indicator
              Positioned(
                bottom: 56,
                left: 0,
                right: 0,
                child: FadeTransition(
                  opacity: _subtitleFade,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Animated Equalizer / Reel Bars
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: List.generate(5, (index) {
                          final double phase = (loopVal * 2 * math.pi) + (index * 0.7);
                          final double barHeight = 8.0 + 12.0 * (0.5 + 0.5 * math.sin(phase));
                          return Container(
                            margin: const EdgeInsets.symmetric(horizontal: 3),
                            width: 4,
                            height: barHeight,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(99),
                              gradient: const LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Color(0xFFFF2E63),
                                  Color(0xFFFF9100),
                                ],
                              ),
                            ),
                          );
                        }),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        'LOADING STUDIO',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: Colors.white.withOpacity(0.45),
                          letterSpacing: 3.0,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
