import 'dart:async';
import 'dart:convert';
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

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _fadeAnimation;
  late Animation<double> _scaleAnimation;
  bool _hasNavigated = false;

  @override
  void initState() {
    super.initState();
    
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );

    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeIn),
    );

    _scaleAnimation = Tween<double>(begin: 0.85, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOutBack),
    );

    _controller.forward();

    // Check token after 1.2 seconds and navigate safely
    Future.delayed(const Duration(milliseconds: 1200), _checkAuthAndNavigate);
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

        // Check backend if non-admin user account still exists
        if (!isAdmin) {
          try {
            final verifyRes = await http.post(
              Uri.parse('${ApiConfig.baseUrl}/auth/verify-session'),
              headers: {
                'Content-Type': 'application/json',
                if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
              },
              body: jsonEncode({
                'email': userEmail,
                'username': prefs.getString('userName'),
              }),
            ).timeout(const Duration(seconds: 3));

            if (verifyRes.statusCode == 403 || verifyRes.statusCode == 401 || verifyRes.statusCode == 404) {
              final bodyStr = verifyRes.body.toLowerCase();
              if (bodyStr.contains('suspended') || bodyStr.contains('deactivated') || bodyStr.contains('account_deleted') || bodyStr.contains('"deleted":true') || bodyStr.contains('deleted')) {
                debugPrint("LOGCAT_DEBUG: [SplashScreen] Account suspended/deactivated/deleted by admin. Clearing session.");
                await prefs.clear();
                await FirebaseAuth.instance.signOut();
                if (mounted) {
                  String errorMsg = 'Your account has been logged out by the administrator.';
                  try {
                    final data = jsonDecode(verifyRes.body);
                    final isSusp = data['suspended'] == true || data['status'] == 'suspended' || bodyStr.contains('suspended');
                    final isDeact = data['deactivated'] == true || data['status'] == 'deactivated' || bodyStr.contains('deactivated');
                    final reason = data['reason'] != null && data['reason'].toString().trim().isNotEmpty ? data['reason'].toString().trim() : null;

                    if (isSusp) {
                      errorMsg = reason != null
                          ? 'Your shop account has been suspended by the administrator.\n\nReason: $reason\n\nYou have been logged out. Please contact support for assistance.'
                          : (data['message'] ?? 'Your shop account has been suspended by the administrator. You have been logged out. Please contact support for assistance.');
                    } else if (isDeact) {
                      errorMsg = reason != null
                          ? 'Your shop account has been deactivated.\n\nReason: $reason\n\nYou have been logged out.'
                          : (data['message'] ?? 'Your shop account has been deactivated. You have been logged out.');
                    } else if (data['message'] != null) {
                      errorMsg = data['message'];
                    }
                  } catch (_) {
                    if (bodyStr.contains('suspended')) {
                      errorMsg = 'Your shop account has been suspended by the administrator. You have been logged out. Please contact support for assistance.';
                    } else if (bodyStr.contains('deactivated')) {
                      errorMsg = 'Your shop account has been deactivated. You have been logged out.';
                    } else {
                      errorMsg = 'Your account has been deleted by an administrator.';
                    }
                  }
                  Navigator.of(context).pushReplacement(
                    MaterialPageRoute(builder: (_) => LoginScreen(initialIsSignUp: false, initialErrorMessage: errorMsg)),
                  );
                  return;
                }
              }
            }
          } catch (e) {
            debugPrint("LOGCAT_DEBUG: [SplashScreen] verify-session check timeout/offline: $e");
          }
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
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const Color brandColor = Colors.white;
    const Color accentColor = Color(0xFFFFB800); // Balt Gold

    return Scaffold(
      backgroundColor: Colors.black,
      body: Center(
        child: FadeTransition(
          opacity: _fadeAnimation,
          child: ScaleTransition(
            scale: _scaleAnimation,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Logo/Brand Symbol box
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.05),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: Colors.white.withOpacity(0.1),
                      width: 1.5,
                    ),
                  ),
                  child: const Text(
                    'B/alt.',
                    style: TextStyle(
                      fontSize: 42,
                      fontWeight: FontWeight.w900,
                      color: brandColor,
                      letterSpacing: -1.0,
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                // App Title text
                const Text(
                  'R E E L S',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: accentColor,
                    letterSpacing: 8.0,
                  ),
                ),
                const SizedBox(height: 60),
                // Modern subtle indicator
                const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation<Color>(Colors.white38),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
