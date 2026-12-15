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
import 'services/account_status_manager.dart';
import 'services/deep_link_service.dart';
import 'services/monetization_service.dart';

import 'package:visibility_detector/visibility_detector.dart';

const String apiBaseUrl = 'https://reels.cabera.com';

@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    await Firebase.initializeApp();
    debugPrint("Handling background FCM message: ${message.messageId}");
    await NotificationService().init();
    if (message.data.containsKey('status') || message.data['type'] == 'SHOP_STATUS_CHANGED' || message.data['type'] == 'ACCOUNT_STATUS_CHANGED') {
      AccountStatusManager.instance.handleStatusChangeEvent(message.data);
    }
    final String rawTitle = (message.notification?.title ?? message.data['title'] ?? message.data['fromUsername'] ?? 'RedCherry').toString();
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
  // Keep decoded shop logos and recent thumbnails pinned in RAM across tab switches
  PaintingBinding.instance.imageCache.maximumSize = 600;
  PaintingBinding.instance.imageCache.maximumSizeBytes = 150 * 1024 * 1024;
  VisibilityDetectorController.instance.updateInterval = Duration.zero;
  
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

  AccountStatusManager.instance.init();
  DeepLinkService.instance.init();
  // Background safety verification if user returns via baltreels://stripe-return
  // even after dismissing the subscription sheet.
  DeepLinkService.instance.stripeReturnStream.listen((event) {
    if (event.isSuccess && event.sessionId.isNotEmpty) {
      MonetizationService.instance.verifyStripeSession(event.sessionId);
    } else if (!event.isSuccess) {
      MonetizationService.instance.clearPendingStripeSession();
    }
  });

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
      navigatorKey: AccountStatusManager.navigatorKey,
      title: 'RedCherry',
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
          cursorColor: Color(0xFFEF0028),
          selectionColor: Color(0x66EF0028),
          selectionHandleColor: Color(0xFFEF0028),
        ),
        useMaterial3: true,
      ),
      home: const SplashScreen(),
    );
  }
}
