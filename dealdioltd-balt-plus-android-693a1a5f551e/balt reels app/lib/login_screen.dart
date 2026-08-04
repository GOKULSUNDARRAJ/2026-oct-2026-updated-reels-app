import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'home_screen.dart';
import 'new_media_screen.dart';
import 'api_config.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _referralController = TextEditingController();
  bool _agreedToTerms = false;
  bool _isLoading = false;
  bool _obscurePassword = true;

  Future<void> _submit() async {
    if (_emailController.text.isEmpty || _passwordController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please fill all required fields')),
      );
      return;
    }
    if (!_agreedToTerms) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please agree to Terms & Conditions')),
      );
      return;
    }

    setState(() {
      _isLoading = true;
    });

    try {
      // 1. Direct MySQL Login check for Admin-created Shop Owners
      final mysqlLoginResponse = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/auth/login'),
        headers: {'Content-Type': 'application/x-www-form-urlencoded'},
        body: {
          'email': _emailController.text.trim(),
          'password': _passwordController.text,
        },
      ).timeout(const Duration(seconds: 25));

      if (mysqlLoginResponse.statusCode == 200) {
        final data = json.decode(mysqlLoginResponse.body);
        final String? token = data['token'];
        final String? role = data['user']?['role'];
        final String? username = data['user']?['username'];

        if (token != null && role == 'shopowner') {
          // Save credentials and redirect directly to Upload Reels screen
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('auth_token', token);
          await prefs.setString('userEmail', _emailController.text.trim());
          await prefs.setString('userName', username ?? '');
          await prefs.setString('userRole', 'shopowner');

          setState(() {
            _isLoading = false;
          });

          if (!mounted) return;
          Navigator.pushAndRemoveUntil(
            context,
            MaterialPageRoute(builder: (_) => const HomeScreen()),
            (route) => false,
          );
          return;
        }
      }
    } catch (e) {
      debugPrint("MYSQL LOGIN FALLBACK: $e");
    }

    // Default Firebase Auth + backend sync flow (Customer/User signup & verification)
    try {
      UserCredential userCredential;
      try {
        // 1. Create User in Firebase
        userCredential = await FirebaseAuth.instance.createUserWithEmailAndPassword(
          email: _emailController.text.trim(),
          password: _passwordController.text,
        );

        // 2. Send Verification Email
        await userCredential.user?.sendEmailVerification();

        setState(() {
          _isLoading = false;
        });

        // 3. Show Verification Dialog
        if (!mounted) return;
        _showVerificationDialog();
        return; // wait for dialog
      } on FirebaseAuthException catch (e) {
        if (e.code == 'email-already-in-use') {
          // Attempt to login instead
          userCredential = await FirebaseAuth.instance.signInWithEmailAndPassword(
            email: _emailController.text.trim(),
            password: _passwordController.text,
          );
          
          if (userCredential.user != null && !userCredential.user!.emailVerified) {
             // Resend verification email and show dialog
             await userCredential.user?.sendEmailVerification();
             setState(() {
               _isLoading = false;
             });
             if (!mounted) return;
             _showVerificationDialog();
             return; // wait for dialog
          } else {
             // They are verified and logged in!
             _registerWithBackend();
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
        SnackBar(content: Text(e.message ?? 'Authentication failed')),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: $e')),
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
              backgroundColor: const Color(0xFF2A2D36),
              title: const Text('Verify Your Email', style: TextStyle(color: Colors.white)),
              content: const Text(
                'A verification link has been sent to your email address. Please check your inbox and click the link to verify. Then click the button below.',
                style: TextStyle(color: Colors.white70),
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.pop(context);
                  },
                  child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFE9610B)),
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
                        const SnackBar(content: Text('Email not verified yet. Please check your inbox or spam folder.')),
                      );
                    }
                  },
                  child: isChecking 
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)) 
                      : const Text('I\'ve Verified', style: TextStyle(color: Colors.white)),
                ),
              ],
            );
          }
        );
      },
    );
  }

  Future<void> _registerWithBackend() async {
    setState(() {
      _isLoading = true;
    });

    try {
      // Connect to the local Music App API backend on port 3001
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
          "name": _nameController.text.trim(),
          "referalCode": _referralController.text.trim(),
        },
      ).timeout(const Duration(seconds: 30));

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['status'] == true) {
          final prefs = await SharedPreferences.getInstance();
          final String? accessToken = data['response']?['access_token'];
          
          if (accessToken != null) {
            // Save access token to SharedPreferences so app stays logged in
            await prefs.setString('auth_token', accessToken);
            await prefs.setString('userEmail', _emailController.text.trim());
            await prefs.setString('userName', _nameController.text.trim());
          }
          
          if (!mounted) return;
          Navigator.pushAndRemoveUntil(
            context,
            MaterialPageRoute(builder: (_) => const HomeScreen()),
            (route) => false,
          );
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

  @override
  Widget build(BuildContext context) {
    const brandColor = Colors.white;
    const accentColor = Color(0xFFE9610B); // Orange theme
    const backgroundColor = Color(0xFF181A20); // darkGray

    return Scaffold(
      backgroundColor: backgroundColor,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 10.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 40),
              // Logo placeholder
              const Center(
                child: Text(
                  'B/alt.',
                  style: TextStyle(
                    fontSize: 42,
                    fontWeight: FontWeight.w900,
                    color: brandColor,
                    letterSpacing: -1.0,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              const Center(
                child: Text(
                  'Create your account',
                  style: TextStyle(
                    fontSize: 18,
                    color: Colors.white70,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              const SizedBox(height: 40),

              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10.0),
                child: Column(
                  children: [
                    _buildTextField('Name', _nameController),
                    const SizedBox(height: 20),

                    _buildTextField('Email', _emailController, keyboardType: TextInputType.emailAddress),
                    const SizedBox(height: 20),

                    _buildPasswordField(),
                    const SizedBox(height: 20),

                    _buildTextField('Referral Code (optional)', _referralController),
                    const SizedBox(height: 25),

                    // Checkbox and Terms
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
                            side: const BorderSide(color: Color(0xFF828993)),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: RichText(
                            text: TextSpan(
                              style: const TextStyle(
                                color: Color(0xFF828993),
                                fontSize: 13,
                                height: 1.3,
                                fontWeight: FontWeight.bold,
                              ),
                              children: [
                                const TextSpan(text: 'By signing in, you are agreeing to our '),
                                TextSpan(
                                  text: 'Terms and Conditions',
                                  style: const TextStyle(color: accentColor, fontWeight: FontWeight.bold),
                                  recognizer: TapGestureRecognizer()..onTap = () {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(content: Text('Terms & Conditions Clicked')),
                                    );
                                  },
                                ),
                                const TextSpan(text: ' and '),
                                TextSpan(
                                  text: 'Privacy Policy',
                                  style: const TextStyle(color: accentColor, fontWeight: FontWeight.bold),
                                  recognizer: TapGestureRecognizer()..onTap = () {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(content: Text('Privacy Policy Clicked')),
                                    );
                                  },
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 35),

                    // Submit Button
                    InkWell(
                      onTap: _isLoading ? null : _submit,
                      borderRadius: BorderRadius.circular(100),
                      child: Container(
                        width: double.infinity,
                        height: 48,
                        decoration: BoxDecoration(
                          color: accentColor,
                          borderRadius: BorderRadius.circular(100),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: _isLoading
                            ? const [
                                SizedBox(
                                  width: 24,
                                  height: 24,
                                  child: CircularProgressIndicator(
                                    color: Colors.white,
                                    strokeWidth: 2.5,
                                  ),
                                )
                              ]
                            : const [
                                Text(
                                  'Submit',
                                  style: TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                  ),
                                ),
                                SizedBox(width: 8),
                                Icon(Icons.arrow_forward, color: Colors.white),
                              ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTextField(String hint, TextEditingController controller, {TextInputType keyboardType = TextInputType.text}) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      style: const TextStyle(color: Colors.white),
      cursorColor: const Color(0xFFE9610B),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: Color(0xFF828993)),
        filled: true,
        fillColor: const Color(0xFF1F222A),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide.none,
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 14.0),
      ),
    );
  }

  Widget _buildPasswordField() {
    return TextField(
      controller: _passwordController,
      obscureText: _obscurePassword,
      style: const TextStyle(color: Colors.white),
      cursorColor: const Color(0xFFE9610B),
      decoration: InputDecoration(
        hintText: 'Password',
        hintStyle: const TextStyle(color: Color(0xFF828993)),
        filled: true,
        fillColor: const Color(0xFF1F222A),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide.none,
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 14.0),
        suffixIcon: IconButton(
          icon: Icon(
            _obscurePassword ? Icons.visibility_off : Icons.visibility,
            color: const Color(0xFF828993),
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
