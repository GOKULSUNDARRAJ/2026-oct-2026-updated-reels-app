import 'dart:io';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:path_provider/path_provider.dart';
import 'splash_screen.dart';

const String apiBaseUrl = 'https://reels-app-service.onrender.com';

Future<void> _initNoMediaDirectories() async {
  try {
    final tempDir = await getTemporaryDirectory();
    final nomediaTemp = File('${tempDir.path}/.nomedia');
    if (!nomediaTemp.existsSync()) {
      await nomediaTemp.create();
    }
    final docDir = await getApplicationDocumentsDirectory();
    final nomediaDoc = File('${docDir.path}/.nomedia');
    if (!nomediaDoc.existsSync()) {
      await nomediaDoc.create();
    }
  } catch (_) {}
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await _initNoMediaDirectories();
  
  try {
    await Firebase.initializeApp();
  } catch (e) {
    debugPrint('Firebase initialization failed: $e');
  }

  // Catch any unhandled asynchronous errors globally (e.g. from third-party plugins)
  PlatformDispatcher.instance.onError = (error, stack) {
    debugPrint('Caught global asynchronous error: $error');
    // Returning true tells Flutter that the error has been handled,
    // which prevents the default crash or exception reporting.
    return true;
  };

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Balt Reels',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: Colors.black,
        primaryColor: Colors.white,
        colorScheme: const ColorScheme.dark(
          primary: Colors.white,
          secondary: Color(0xFFFFB800), // Balt Gold
          surface: Colors.black,
        ),
        useMaterial3: true,
      ),
      home: const SplashScreen(),
    );
  }
}
