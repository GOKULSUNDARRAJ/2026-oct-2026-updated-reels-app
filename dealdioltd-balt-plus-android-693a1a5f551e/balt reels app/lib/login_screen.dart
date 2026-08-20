import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'home_screen.dart';
import 'api_config.dart';

class LoginScreen extends StatefulWidget {
  final bool initialIsSignUp;

  const LoginScreen({
    super.key,
    this.initialIsSignUp = false,
  });

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  late bool _isSignUp;

  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _referralController = TextEditingController();

  bool _agreedToTerms = false;
  bool _isLoading = false;
  bool _obscurePassword = true;

  @override
  void initState() {
    super.initState();
    _isSignUp = widget.initialIsSignUp;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _referralController.dispose();
    super.dispose();
  }

  void _switchMode(bool isSignUp) {
    setState(() {
      _isSignUp = isSignUp;
      _agreedToTerms = false;
    });
  }

  Future<void> _handleAction() async {
    if (_isSignUp) {
      await _register();
    } else {
      await _login();
    }
  }

  // -------------------------------------------------------------
  // Helper: Verify if account belongs to a Shop/Restaurant
  // -------------------------------------------------------------
  Future<Map<String, dynamic>?> _checkIfShopOwner(String email, [String? username]) async {
    try {
      final cleanEmail = email.trim().toLowerCase();
      final cleanPrefix = cleanEmail.split('@').first;
      final cleanUsername = (username ?? cleanPrefix).trim().toLowerCase();

      // 1. Check /auth/restaurants directory
      final restResponse = await http.get(Uri.parse('${ApiConfig.baseUrl}/auth/restaurants')).timeout(const Duration(seconds: 10));
      if (restResponse.statusCode == 200) {
        final List<dynamic> list = jsonDecode(restResponse.body);
        for (final rest in list) {
          final rName = (rest['username'] ?? rest['name'] ?? rest['restaurantName'] ?? '').toString().trim();
          final rNameLower = rName.toLowerCase();
          final rEmail = (rest['email'] ?? '').toString().trim().toLowerCase();
          final rBio = (rest['bio'] ?? rest['description'] ?? '').toString();

          final bool emailMatch = (rEmail.isNotEmpty && rEmail == cleanEmail) ||
              rBio.toLowerCase().contains('ema $cleanEmail') ||
              rBio.toLowerCase().contains('ema:$cleanEmail') ||
              rBio.toLowerCase().contains('§ema§$cleanEmail');

          final bool nameMatch = rNameLower.isNotEmpty && (rNameLower == cleanPrefix || rNameLower == cleanUsername || rNameLower == cleanEmail);

          if (emailMatch || nameMatch) {
            String cover = (rest['coverImage'] ?? rest['shopCoverImage'] ?? rest['cover'] ?? '').toString();
            final photo = (rest['userPhoto'] ?? rest['logo'] ?? '').toString();
            return {
              'isShop': true,
              'username': rName.isNotEmpty ? rName : cleanPrefix,
              'cover': cover,
              'photo': photo,
              'role': 'shopowner',
            };
          }
        }
      }

      // 2. Check /auth/user-by-name
      final userByNameRes = await http.get(Uri.parse('${ApiConfig.baseUrl}/auth/user-by-name/${Uri.encodeComponent(cleanPrefix)}')).timeout(const Duration(seconds: 10));
      if (userByNameRes.statusCode == 200) {
        final uData = jsonDecode(userByNameRes.body);
        final uRole = (uData['role'] ?? '').toString().toLowerCase();
        if (uRole == 'shopowner' || uRole == 'shop' || uRole == 'vendor') {
          return {
            'isShop': true,
            'username': uData['username'] ?? cleanPrefix,
            'cover': uData['coverImage'] ?? uData['shopCoverImage'] ?? '',
            'photo': uData['userPhoto'] ?? '',
            'role': 'shopowner',
          };
        }
      }
    } catch (e) {
      debugPrint("Shop lookup exception: $e");
    }
    return null;
  }

  // -------------------------------------------------------------
  // LOGIN FLOW (Supports both Users and Admin-created Shop Owners)
  // -------------------------------------------------------------
  Future<void> _login() async {
    final String email = _emailController.text.trim();
    final String password = _passwordController.text;

    if (email.isEmpty || password.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter your email and password')),
      );
      return;
    }

    setState(() {
      _isLoading = true;
    });

    // 1. Check if this is a registered Shop Owner in backend database
    final shopInfo = await _checkIfShopOwner(email);

    // 2. First check MySQL Auth Login (For Admin-created Shop Owners & MySQL users)
    try {
      // Try JSON login first
      var mysqlLoginResponse = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/auth/login'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'email': email,
          'username': email,
          'password': password,
        }),
      ).timeout(const Duration(seconds: 15));

      if (mysqlLoginResponse.statusCode != 200) {
        // Fallback to form urlencoded
        mysqlLoginResponse = await http.post(
          Uri.parse('${ApiConfig.baseUrl}/auth/login'),
          headers: {'Content-Type': 'application/x-www-form-urlencoded'},
          body: {
            'email': email,
            'password': password,
          },
        ).timeout(const Duration(seconds: 15));
      }

      if (mysqlLoginResponse.statusCode == 200) {
        final data = json.decode(mysqlLoginResponse.body);
        final String? token = data['token'] ?? data['access_token'];
        String? role = data['user']?['role'] ?? data['role'];
        String? username = data['user']?['username'] ?? data['user']?['name'] ?? data['username'];

        final bool isShop = (shopInfo != null) || (role != null && (role.toLowerCase() == 'shopowner' || role.toLowerCase() == 'shop' || role.toLowerCase() == 'vendor'));

        final finalRole = isShop ? 'shopowner' : (role ?? 'user');
        final finalUsername = (isShop && shopInfo != null && shopInfo['username'] != null)
            ? shopInfo['username']
            : (username ?? email.split('@').first);

        if (token != null && token.isNotEmpty) {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('auth_token', token);
          await prefs.setString('userEmail', email);
          await prefs.setString('userName', finalUsername);
          await prefs.setString('userRole', finalRole);
          if (isShop && shopInfo?['cover'] != null) {
            await prefs.setString('shopCoverImage', shopInfo!['cover']);
          }

          if (!mounted) return;
          setState(() {
            _isLoading = false;
          });

          // Navigate to Home Feed (initialNavIndex: 0)
          Navigator.pushAndRemoveUntil(
            context,
            MaterialPageRoute(
              builder: (_) => const HomeScreen(initialNavIndex: 0),
            ),
            (route) => false,
          );
          return;
        }
      }
    } catch (e) {
      debugPrint("MYSQL LOGIN ERROR/FALLBACK: $e");
    }

    // 3. Fallback to Firebase Authentication
    try {
      final userCredential = await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: email,
        password: password,
      );

      if (userCredential.user != null) {
        if (!userCredential.user!.emailVerified) {
          await userCredential.user?.sendEmailVerification();
          setState(() {
            _isLoading = false;
          });
          if (!mounted) return;
          _showVerificationDialog();
          return;
        }

        // If email belongs to a Shop Owner, log in directly as shopowner
        if (shopInfo != null) {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('auth_token', 'shop_firebase_token_${userCredential.user!.uid}');
          await prefs.setString('userEmail', email);
          await prefs.setString('userName', shopInfo['username'] ?? email.split('@').first);
          await prefs.setString('userRole', 'shopowner');
          if (shopInfo['cover'] != null) {
            await prefs.setString('shopCoverImage', shopInfo['cover']);
          }

          if (!mounted) return;
          setState(() {
            _isLoading = false;
          });

          Navigator.pushAndRemoveUntil(
            context,
            MaterialPageRoute(builder: (_) => const HomeScreen(initialNavIndex: 0)),
            (route) => false,
          );
          return;
        }

        // Regular user: Email is verified, sync with backend
        await _registerWithBackend();
        return;
      }
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
      });
      String message = 'Login failed';
      if (e.code == 'user-not-found') {
        message = 'No account found with this email. Please sign up.';
      } else if (e.code == 'wrong-password') {
        message = 'Incorrect password. Please try again.';
      } else if (e.code == 'invalid-email') {
        message = 'Please enter a valid email address.';
      } else if (e.message != null) {
        message = e.message!;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Login error: $e')),
      );
    }
  }

  // -------------------------------------------------------------
  // SIGN UP FLOW (App registration is strictly for Users/Customers)
  // -------------------------------------------------------------
  Future<void> _register() async {
    final String name = _nameController.text.trim();
    final String email = _emailController.text.trim();
    final String password = _passwordController.text;

    if (name.isEmpty || email.isEmpty || password.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please fill all required fields')),
      );
      return;
    }

    if (password.length < 6) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Password must be at least 6 characters')),
      );
      return;
    }

    if (!_agreedToTerms) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please agree to Terms & Conditions and Privacy Policy')),
      );
      return;
    }

    setState(() {
      _isLoading = true;
    });

    try {
      UserCredential userCredential;
      try {
        // 1. Create User in Firebase
        userCredential = await FirebaseAuth.instance.createUserWithEmailAndPassword(
          email: email,
          password: password,
        );

        // Set display name in Firebase
        await userCredential.user?.updateDisplayName(name);

        // 2. Send Verification Email
        await userCredential.user?.sendEmailVerification();

        setState(() {
          _isLoading = false;
        });

        // 3. Show Verification Dialog
        if (!mounted) return;
        _showVerificationDialog();
        return;
      } on FirebaseAuthException catch (e) {
        if (e.code == 'email-already-in-use') {
          // Account already exists, try signing in
          userCredential = await FirebaseAuth.instance.signInWithEmailAndPassword(
            email: email,
            password: password,
          );

          if (userCredential.user != null && !userCredential.user!.emailVerified) {
            await userCredential.user?.sendEmailVerification();
            setState(() {
              _isLoading = false;
            });
            if (!mounted) return;
            _showVerificationDialog();
            return;
          } else {
            await _registerWithBackend();
            return;
          }
        } else {
          rethrow;
        }
      }
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message ?? 'Registration failed')),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Registration error: $e')),
      );
    }
  }

  void _showVerificationDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        bool isChecking = false;
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              backgroundColor: const Color(0xFF202126),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              title: const Row(
                children: [
                  Icon(Icons.mark_email_read_outlined, color: Color(0xFFE9610B), size: 28),
                  SizedBox(width: 10),
                  Text('Verify Your Email', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                ],
              ),
              content: const Text(
                'A verification link has been sent to your email address. Please check your inbox (or spam) and click the link to verify your account.',
                style: TextStyle(color: Colors.white70, fontSize: 14, height: 1.4),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFE9610B),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  onPressed: isChecking ? null : () async {
                    setDialogState(() => isChecking = true);

                    User? user = FirebaseAuth.instance.currentUser;
                    await user?.reload();
                    user = FirebaseAuth.instance.currentUser;

                    if (user != null && user.emailVerified) {
                      Navigator.pop(context);
                      _registerWithBackend();
                    } else {
                      setDialogState(() => isChecking = false);
                      if (!mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Email not verified yet. Please check your inbox.')),
                      );
                    }
                  },
                  child: isChecking
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                      : const Text('I\'ve Verified', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _registerWithBackend() async {
    setState(() {
      _isLoading = true;
    });

    try {
      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/user/checkRegister'),
        headers: {
          'Content-Type': 'application/x-www-form-urlencoded',
        },
        body: {
          "grant_type": "password",
          "client_id": "saalai_app",
          "email": _emailController.text.trim(),
          "password": _passwordController.text,
          "userMobile": _emailController.text.trim(),
          "deviceID": "balt_device_id_123",
          "mobileType": "A",
          "deviceToken": "balt_device_token",
          "name": _nameController.text.trim().isNotEmpty ? _nameController.text.trim() : _emailController.text.split('@').first,
          "referalCode": _referralController.text.trim(),
        },
      ).timeout(const Duration(seconds: 30));

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['status'] == true) {
          final prefs = await SharedPreferences.getInstance();
          final String? accessToken = data['response']?['access_token'];

          if (accessToken != null) {
            final shopInfo = await _checkIfShopOwner(_emailController.text.trim());
            final isShop = shopInfo != null;
            final finalRole = isShop ? 'shopowner' : 'user';
            final finalName = (isShop && shopInfo['username'] != null)
                ? shopInfo['username']
                : (_nameController.text.trim().isNotEmpty ? _nameController.text.trim() : _emailController.text.split('@').first);

            await prefs.setString('auth_token', accessToken);
            await prefs.setString('userEmail', _emailController.text.trim());
            await prefs.setString('userName', finalName);
            await prefs.setString('userRole', finalRole);
            if (isShop && shopInfo['cover'] != null) {
              await prefs.setString('shopCoverImage', shopInfo['cover']);
            }

            if (!mounted) return;
            Navigator.pushAndRemoveUntil(
              context,
              MaterialPageRoute(builder: (_) => const HomeScreen(initialNavIndex: 0)),
              (route) => false,
            );
            return;
          }
        } else {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(data['message'] ?? 'Registration failed')),
          );
        }
      } else {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Server error ${response.statusCode}: ${response.body}')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Network error: $e')),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  void _showForgotPasswordDialog() {
    final TextEditingController resetEmailController = TextEditingController(text: _emailController.text.trim());
    showDialog(
      context: context,
      builder: (context) {
        bool isSending = false;
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              backgroundColor: const Color(0xFF202126),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              title: const Text('Reset Password', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Enter your registered email address to receive password reset instructions.', style: TextStyle(color: Colors.white70, fontSize: 13)),
                  const SizedBox(height: 16),
                  TextField(
                    controller: resetEmailController,
                    keyboardType: TextInputType.emailAddress,
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      hintText: 'Email address',
                      hintStyle: const TextStyle(color: Color(0xFF828993)),
                      filled: true,
                      fillColor: const Color(0xFF1F222A),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFE9610B)),
                  onPressed: isSending ? null : () async {
                    final email = resetEmailController.text.trim();
                    if (email.isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please enter your email')));
                      return;
                    }
                    setDialogState(() => isSending = true);
                    try {
                      await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
                      if (!mounted) return;
                      Navigator.pop(context);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Password reset email sent. Please check your inbox.')),
                      );
                    } catch (e) {
                      setDialogState(() => isSending = false);
                      if (!mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Error sending reset email: $e')),
                      );
                    }
                  },
                  child: isSending
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                      : const Text('Send Reset Link', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    const Color brandColor = Colors.white;
    const Color accentColor = Color(0xFFE9610B); // Bold Instagram/Balt Orange
    const Color backgroundColor = Color(0xFF121318); // Modern sleek dark background

    return Scaffold(
      backgroundColor: backgroundColor,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 30),

              // Instagram / Balt Header Branding
              const Center(
                child: Text(
                  'B/alt.',
                  style: TextStyle(
                    fontSize: 44,
                    fontWeight: FontWeight.w900,
                    color: brandColor,
                    letterSpacing: -1.0,
                  ),
                ),
              ),
              const SizedBox(height: 8),

              Center(
                child: Text(
                  _isSignUp ? 'Create your account' : 'Log in to your account',
                  style: const TextStyle(
                    fontSize: 18,
                    color: Colors.white70,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),

              const SizedBox(height: 24),

              // Instagram-style Segment Tab Switcher (Log In / Sign Up)
              Container(
                height: 44,
                decoration: BoxDecoration(
                  color: const Color(0xFF1F222A),
                  borderRadius: BorderRadius.circular(22),
                ),
                padding: const EdgeInsets.all(4),
                child: Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: () => _switchMode(false),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          decoration: BoxDecoration(
                            color: !_isSignUp ? accentColor : Colors.transparent,
                            borderRadius: BorderRadius.circular(18),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            'Log In',
                            style: TextStyle(
                              color: !_isSignUp ? Colors.white : Colors.white60,
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: GestureDetector(
                        onTap: () => _switchMode(true),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          decoration: BoxDecoration(
                            color: _isSignUp ? accentColor : Colors.transparent,
                            borderRadius: BorderRadius.circular(18),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            'Create Account',
                            style: TextStyle(
                              color: _isSignUp ? Colors.white : Colors.white60,
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 28),

              // Form Inputs
              Column(
                children: [
                  // Name field (Only in Sign Up mode)
                  if (_isSignUp) ...[
                    _buildTextField('Name', _nameController, icon: Icons.person_outline),
                    const SizedBox(height: 16),
                  ],

                  // Email field
                  _buildTextField('Email', _emailController, keyboardType: TextInputType.emailAddress, icon: Icons.email_outlined),
                  const SizedBox(height: 16),

                  // Password field
                  _buildPasswordField(),

                  // Forgot Password Button (In Log In mode)
                  if (!_isSignUp) ...[
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: _showForgotPasswordDialog,
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                        ),
                        child: const Text(
                          'Forgot Password?',
                          style: TextStyle(color: accentColor, fontSize: 13, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                  ],

                  // Referral Code & Terms (Only in Sign Up mode)
                  if (_isSignUp) ...[
                    const SizedBox(height: 16),
                    _buildTextField('Referral Code (optional)', _referralController, icon: Icons.card_giftcard_outlined),
                    const SizedBox(height: 20),

                    // Terms and Conditions Checkbox
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        SizedBox(
                          width: 24,
                          height: 24,
                          child: Checkbox(
                            value: _agreedToTerms,
                            onChanged: (val) {
                              setState(() {
                                _agreedToTerms = val ?? false;
                              });
                            },
                            activeColor: accentColor,
                            checkColor: Colors.white,
                            side: const BorderSide(color: Color(0xFF828993), width: 1.5),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: RichText(
                            text: TextSpan(
                              style: const TextStyle(
                                color: Color(0xFF828993),
                                fontSize: 12.5,
                                height: 1.35,
                                fontWeight: FontWeight.w500,
                              ),
                              children: [
                                const TextSpan(text: 'By signing in, you are agreeing to our '),
                                TextSpan(
                                  text: 'Terms and Conditions',
                                  style: const TextStyle(color: accentColor, fontWeight: FontWeight.bold),
                                  recognizer: TapGestureRecognizer()
                                    ..onTap = () {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        const SnackBar(content: Text('Terms & Conditions: Please visit balt.app/terms')),
                                      );
                                    },
                                ),
                                const TextSpan(text: ' and '),
                                TextSpan(
                                  text: 'Privacy Policy',
                                  style: const TextStyle(color: accentColor, fontWeight: FontWeight.bold),
                                  recognizer: TapGestureRecognizer()
                                    ..onTap = () {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        const SnackBar(content: Text('Privacy Policy: Please visit balt.app/privacy')),
                                      );
                                    },
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],

                  const SizedBox(height: 28),

                  // Main Action Button (Submit ->)
                  InkWell(
                    onTap: _isLoading ? null : _handleAction,
                    borderRadius: BorderRadius.circular(100),
                    child: Container(
                      width: double.infinity,
                      height: 50,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFFE9610B), Color(0xFFFF7A00)],
                          begin: Alignment.centerLeft,
                          end: Alignment.centerRight,
                        ),
                        borderRadius: BorderRadius.circular(100),
                        boxShadow: [
                          BoxShadow(
                            color: accentColor.withOpacity(0.35),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: _isLoading
                            ? const [
                                SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(
                                    color: Colors.white,
                                    strokeWidth: 2.5,
                                  ),
                                ),
                              ]
                            : [
                                Text(
                                  _isSignUp ? 'Submit' : 'Log In',
                                  style: const TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                const Icon(Icons.arrow_forward_rounded, color: Colors.white, size: 20),
                              ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 24),

                  // Footer Switch Link
                  Center(
                    child: TextButton(
                      onPressed: () => _switchMode(!_isSignUp),
                      child: RichText(
                        text: TextSpan(
                          style: const TextStyle(fontSize: 14, color: Colors.white70),
                          children: [
                            TextSpan(text: _isSignUp ? 'Already have an account? ' : "Don't have an account? "),
                            TextSpan(
                              text: _isSignUp ? 'Log In' : 'Sign Up',
                              style: const TextStyle(color: accentColor, fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTextField(
    String hint,
    TextEditingController controller, {
    TextInputType keyboardType = TextInputType.text,
    IconData? icon,
  }) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      style: const TextStyle(color: Colors.white, fontSize: 15),
      cursorColor: const Color(0xFFE9610B),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: Color(0xFF828993), fontSize: 14),
        filled: true,
        fillColor: const Color(0xFF1F222A),
        prefixIcon: icon != null ? Icon(icon, color: const Color(0xFF828993), size: 20) : null,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: Colors.white10, width: 1),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: Color(0xFFE9610B), width: 1.5),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 16.0),
      ),
    );
  }

  Widget _buildPasswordField() {
    return TextField(
      controller: _passwordController,
      obscureText: _obscurePassword,
      style: const TextStyle(color: Colors.white, fontSize: 15),
      cursorColor: const Color(0xFFE9610B),
      decoration: InputDecoration(
        hintText: 'Password',
        hintStyle: const TextStyle(color: Color(0xFF828993), fontSize: 14),
        filled: true,
        fillColor: const Color(0xFF1F222A),
        prefixIcon: const Icon(Icons.lock_outline, color: Color(0xFF828993), size: 20),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: Colors.white10, width: 1),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: Color(0xFFE9610B), width: 1.5),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 16.0),
        suffixIcon: IconButton(
          icon: Icon(
            _obscurePassword ? Icons.visibility_off_outlined : Icons.visibility_outlined,
            color: const Color(0xFF828993),
            size: 20,
          ),
          onPressed: () {
            setState(() {
              _obscurePassword = !_obscurePassword;
            });
          },
        ),
      ),
    );
  }
}
