import 'dart:convert';
import 'dart:io';
import 'dart:ui';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:path_provider/path_provider.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'notification_service.dart';
import 'splash_screen.dart';
import 'audio_cache_manager.dart';
import 'mydd_auth_service.dart';
import 'services/account_status_manager.dart';
import 'services/set_deal_config_service.dart';

import 'package:visibility_detector/visibility_detector.dart';

const String apiBaseUrl = 'https://reels.cabera.com';

const FirebaseOptions _iosShopFirebaseOptions = FirebaseOptions(
  apiKey: 'AIzaSyCuzRmknAAojjO1_S4pM35l0y3iFfIsQb0',
  appId: '1:602608475232:ios:0a600308e8c8557f477705',
  messagingSenderId: '602608475232',
  projectId: 'reels-app-b2f42',
  storageBucket: 'reels-app-b2f42.firebasestorage.app',
  iosBundleId: 'com.deal.ShopReelsApp',
);

Future<void> _ensureFirebaseInitialized() async {
  if (Firebase.apps.isNotEmpty) return;
  try {
    await Firebase.initializeApp();
  } catch (e) {
    debugPrint('Default Firebase.initializeApp() failed: $e');
    if (Platform.isIOS && Firebase.apps.isEmpty) {
      await Firebase.initializeApp(options: _iosShopFirebaseOptions);
      debugPrint('Firebase initialized with explicit iOS Shop FirebaseOptions fallback.');
    } else {
      rethrow;
    }
  }
}

@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    await _ensureFirebaseInitialized();
    debugPrint("Handling background FCM message: ${message.messageId}");
    await NotificationService().init();
    if (message.data.containsKey('status') || message.data['type'] == 'SHOP_STATUS_CHANGED' || message.data['type'] == 'ACCOUNT_STATUS_CHANGED') {
      AccountStatusManager.instance.handleStatusChangeEvent(message.data);
    }
    final String rawTitle = (message.notification?.title ?? message.data['title'] ?? message.data['fromUsername'] ?? 'RedCherry Shop').toString();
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
    await _ensureFirebaseInitialized();
    FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);
  } catch (e) {
    debugPrint('Firebase initialization failed: $e');
  }

  AccountStatusManager.instance.init();
  await MyDDAuthService.initConfiguredBaseUrl();
  await SetDealConfigService.instance.initFromCache();

  // Run background directory cleanup, live MyDD base URL sync, Set Deal config sync, and audio preload asynchronously
  Future.microtask(() {
    AudioPlayer.global.setAudioContext(AudioContext(
      android: const AudioContextAndroid(
        contentType: AndroidContentType.music,
        usageType: AndroidUsageType.media,
        audioFocus: AndroidAudioFocus.none,
      ),
      iOS: AudioContextIOS(
        category: AVAudioSessionCategory.playback,
        options: const {AVAudioSessionOptions.mixWithOthers},
      ),
    )).catchError((_) {});
    MyDDAuthService.syncConfiguredBaseUrlFromAdmin();
    SetDealConfigService.instance.fetchConfig(forceRefresh: true);
    _initNoMediaDirectories().catchError((e) => debugPrint("Error in _initNoMediaDirectories: $e"));
    AudioCacheManager.instance.initAndPreloadCatalog();
  });

  runApp(const MyApp());
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      MyDDAuthService.syncConfiguredBaseUrlFromAdmin();
      SetDealConfigService.instance.fetchConfig(forceRefresh: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    const String appFontFamily = 'Inter';
    final TextTheme interTextTheme = Typography.material2021()
        .white
        .apply(fontFamily: appFontFamily);

    return MaterialApp(
      navigatorKey: AccountStatusManager.navigatorKey,
      title: 'RedCherry Shop',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        fontFamily: appFontFamily,
        textTheme: interTextTheme,
        primaryTextTheme: interTextTheme,
        cupertinoOverrideTheme: const CupertinoThemeData(
          textTheme: CupertinoTextThemeData(
            textStyle: TextStyle(fontFamily: appFontFamily),
          ),
        ),
        scaffoldBackgroundColor: Colors.black,
        primaryColor: Colors.white,
        colorScheme: const ColorScheme.dark(
          primary: Colors.white,
          secondary: Color(0xFFFFB800), // Balt Gold
          surface: Colors.black,
        ),
        appBarTheme: const AppBarTheme(
          titleTextStyle: TextStyle(
            fontFamily: appFontFamily,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            textStyle: const TextStyle(
              fontFamily: appFontFamily,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            textStyle: const TextStyle(
              fontFamily: appFontFamily,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(
            textStyle: const TextStyle(
              fontFamily: appFontFamily,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            textStyle: const TextStyle(
              fontFamily: appFontFamily,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        inputDecorationTheme: const InputDecorationTheme(
          hintStyle: TextStyle(fontFamily: appFontFamily, fontWeight: FontWeight.w400),
          labelStyle: TextStyle(fontFamily: appFontFamily, fontWeight: FontWeight.w500),
        ),
        tabBarTheme: const TabBarThemeData(
          labelStyle: TextStyle(fontFamily: appFontFamily, fontWeight: FontWeight.w600),
          unselectedLabelStyle: TextStyle(fontFamily: appFontFamily, fontWeight: FontWeight.w500),
        ),
        snackBarTheme: const SnackBarThemeData(
          contentTextStyle: TextStyle(fontFamily: appFontFamily, fontWeight: FontWeight.w500),
        ),
        dialogTheme: const DialogThemeData(
          titleTextStyle: TextStyle(fontFamily: appFontFamily, fontSize: 18, fontWeight: FontWeight.w700),
          contentTextStyle: TextStyle(fontFamily: appFontFamily, fontSize: 14, fontWeight: FontWeight.w400),
        ),
        textSelectionTheme: const TextSelectionThemeData(
          cursorColor: Color(0xFFEF0028),
          selectionColor: Color(0x66EF0028),
          selectionHandleColor: Color(0xFFEF0028),
        ),
        useMaterial3: true,
      ),
      builder: (context, child) {
        final media = MediaQuery.of(context);
        return MediaQuery(
          data: media.copyWith(textScaler: media.textScaler),
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: const SplashScreen(),
    );
  }
}
