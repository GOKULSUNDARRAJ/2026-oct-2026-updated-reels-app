import 'dart:convert';
import 'dart:io';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:path_provider/path_provider.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'notification_service.dart';
import 'splash_screen.dart';
import 'audio_cache_manager.dart';

const String apiBaseUrl = 'https://reels-app-service.onrender.com';

@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    await Firebase.initializeApp();
    debugPrint("Handling background FCM message: ${message.messageId}");
    await NotificationService().init();
    final String rawTitle = (message.notification?.title ?? message.data['title'] ?? message.data['fromUsername'] ?? 'Balt App').toString();
    final String rawBody = (message.notification?.body ?? message.data['body'] ?? message.data['messageText'] ?? message.data['message'] ?? '').toString();
    if (rawTitle.isNotEmpty && rawBody.isNotEmpty) {
      await NotificationService().showNotification(
        title: rawTitle,
        body: rawBody,
        payload: jsonEncode(message.data),
      );
    }
  } catch (e) {
    debugPrint("Error handling background message: $e");
  }
}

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
    
    // Purge any old EditedReel_ or temporary camera files created prior to the hidden storage update
    final List<String> publicFolders = [
      '/storage/emulated/0/Movies',
      '/storage/emulated/0/DCIM/Camera',
      '/storage/emulated/0/DCIM',
    ];
    for (final folderPath in publicFolders) {
      final dir = Directory(folderPath);
      if (dir.existsSync()) {
        final entities = dir.listSync();
        for (final entity in entities) {
          if (entity is File) {
            final fileName = entity.path.split('/').last;
            if (fileName.startsWith('EditedReel_') ||
                fileName.startsWith('rec_') ||
                fileName.startsWith('final_output_') ||
                fileName.startsWith('processed_clip_') ||
                fileName == 'concat_video.mp4') {
              try {
                entity.deleteSync();
                debugPrint("LOGCAT_DEBUG: Cleaned old app video file: ${entity.path}");
              } catch (_) {}
            }
          }
        }
      }
    }
  } catch (_) {}
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // Catch any unhandled asynchronous errors globally (e.g. from third-party plugins)
  PlatformDispatcher.instance.onError = (error, stack) {
    debugPrint('Caught global asynchronous error: $error');
    return true;
  };

  try {
    await Firebase.initializeApp();
    FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);
  } catch (e) {
    debugPrint('Firebase initialization failed: $e');
  }

  // Run background directory cleanup and audio preload asynchronously
  Future.microtask(() {
    _initNoMediaDirectories().catchError((e) => debugPrint("Error in _initNoMediaDirectories: $e"));
    AudioCacheManager.instance.initAndPreloadCatalog();
  });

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
        textSelectionTheme: const TextSelectionThemeData(
          cursorColor: Color(0xFF5CC8BD),
          selectionColor: Color(0x665CC8BD),
          selectionHandleColor: Color(0xFF5CC8BD),
        ),
        useMaterial3: true,
      ),
      home: const SplashScreen(),
    );
  }
}
