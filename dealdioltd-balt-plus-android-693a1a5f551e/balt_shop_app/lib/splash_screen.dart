import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'home_screen.dart';
import 'login_screen.dart';
import 'api_config.dart';
import 'services/app_update_service.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with TickerProviderStateMixin {
  late AnimationController _introController;
  late AnimationController _spinnerController;
  late Animation<double> _fadeAnimation;
  late Animation<double> _scaleAnimation;
  bool _hasNavigated = false;

  @override
  void initState() {
    super.initState();

    _introController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );

    _spinnerController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1050),
    )..repeat();

    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _introController,
        curve: Curves.easeOut,
      ),
    );

    _scaleAnimation = Tween<double>(begin: 0.94, end: 1.0).animate(
      CurvedAnimation(
        parent: _introController,
        curve: Curves.easeOutCubic,
      ),
    );

    _introController.forward();

    // Check token after 1.8 seconds and navigate safely
    Future.delayed(const Duration(milliseconds: 1800), _checkAuthAndNavigate);
  }

  Future<void> _checkAuthAndNavigate() async {
    if (_hasNavigated || !mounted) return;
    _hasNavigated = true;

    // Check Admin Panel App Update policy (Hard Update = Update only; Soft Update = Update + Later)
    final bool canProceed = await AppUpdateService.checkAndPromptOnSplash(context);
    if (!canProceed || !mounted) return;

    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('auth_token') ?? prefs.getString('jwtToken');
      final userEmail = prefs.getString('userEmail');
      final currentFirebaseUser = FirebaseAuth.instance.currentUser;
      final role = prefs.getString('userRole') ?? 'shopowner';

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
                              color: const Color(0xFFEF0028),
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
    _spinnerController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Size screenSize = MediaQuery.of(context).size;
    final double logoWidth = (screenSize.width * 0.76).clamp(230.0, 340.0);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
        systemNavigationBarColor: Colors.white,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: Colors.white,
        body: Stack(
          fit: StackFit.expand,
          children: [
            Align(
              alignment: const Alignment(0, -0.04),
              child: ScaleTransition(
                scale: _scaleAnimation,
                child: Image.asset(
                  'assets/icons/splash_logo.png',
                  width: logoWidth,
                  fit: BoxFit.contain,
                  filterQuality: FilterQuality.high,
                ),
              ),
            ),
            Positioned(
              bottom: screenSize.height * 0.16,
              left: 0,
              right: 0,
              child: FadeTransition(
                opacity: _fadeAnimation,
                child: Center(
                  child: AnimatedBuilder(
                    animation: _spinnerController,
                    builder: (context, _) {
                      return CustomPaint(
                        size: const Size(42, 42),
                        painter: _SplashGradientRingPainter(
                          progress: _spinnerController.value,
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SplashGradientRingPainter extends CustomPainter {
  final double progress;

  const _SplashGradientRingPainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    const double strokeWidth = 3.6;
    final Offset center = Offset(size.width / 2, size.height / 2);
    final double radius = (size.width - strokeWidth) / 2;
    final Rect rect = Rect.fromCircle(center: center, radius: radius);

    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(progress * 2 * math.pi - math.pi / 2);
    canvas.translate(-center.dx, -center.dy);

    final Paint paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..shader = const SweepGradient(
        startAngle: 0.0,
        endAngle: 2 * math.pi,
        colors: [
          Color(0x00EF0028),
          Color(0x28FF4D6A),
          Color(0x99FF2A4D),
          Color(0xFFEF0028),
        ],
        stops: [0.05, 0.35, 0.72, 0.96],
      ).createShader(rect);

    canvas.drawArc(rect, 0.16, math.pi * 1.80, false, paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _SplashGradientRingPainter oldDelegate) {
    return oldDelegate.progress != progress;
  }
}
