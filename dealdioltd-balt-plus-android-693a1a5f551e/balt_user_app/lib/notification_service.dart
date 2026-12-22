import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:permission_handler/permission_handler.dart';
import 'api_config.dart';

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  static final ValueNotifier<Map<String, dynamic>?> notificationTapNotifier = ValueNotifier(null);

  final FlutterLocalNotificationsPlugin _localNotifications = FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;

    // 1. Android & iOS Initialization Settings
    const AndroidInitializationSettings androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
    const DarwinInitializationSettings iosSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    const InitializationSettings settings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
    );

    await _localNotifications.initialize(
      settings,
      onDidReceiveNotificationResponse: (NotificationResponse response) {
        debugPrint('Notification tapped with payload: ${response.payload}');
        if (response.payload != null && response.payload!.isNotEmpty) {
          try {
            final data = jsonDecode(response.payload!);
            notificationTapNotifier.value = Map<String, dynamic>.from(data);
          } catch (e) {
            notificationTapNotifier.value = {'type': 'like'};
          }
        } else {
          notificationTapNotifier.value = {'type': 'like'};
        }
      },
    );

    // Create high importance Android notification channels
    const AndroidNotificationChannel activityChannel = AndroidNotificationChannel(
      'activity_channel',
      'Activity Notifications',
      description: 'Notifications for likes, comments, and followers',
      importance: Importance.max,
      playSound: true,
      enableVibration: true,
    );

    const AndroidNotificationChannel chatChannel = AndroidNotificationChannel(
      'chat_messages_channel',
      'Chat Messages',
      description: 'Notifications for direct chat messages',
      importance: Importance.max,
      playSound: true,
      enableVibration: true,
    );

    final androidPlugin = _localNotifications.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    await androidPlugin?.createNotificationChannel(activityChannel);
    await androidPlugin?.createNotificationChannel(chatChannel);

    // Request Android 13+ (API 33+) Notification Permission for Google Pixel & Stock Android
    try {
      await _localNotifications
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();

      if (await Permission.notification.isDenied) {
        await Permission.notification.request();
      }
    } catch (e) {
      debugPrint('Android 13+ permission request error: $e');
    }

    // 2. Request FCM permissions
    try {
      final FirebaseMessaging messaging = FirebaseMessaging.instance;
      NotificationSettings permissions = await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
        provisional: false,
      );
      debugPrint('FCM permission status: ${permissions.authorizationStatus}');

      // Get device FCM token
      final String? fcmToken = await messaging.getToken();
      if (fcmToken != null) {
        debugPrint('FCM Device Token: $fcmToken');
        await _registerFcmTokenWithBackend(fcmToken);
      }

      // Refresh token listener
      messaging.onTokenRefresh.listen((newToken) {
        _registerFcmTokenWithBackend(newToken);
      });

      // Foreground message listener
      FirebaseMessaging.onMessage.listen((RemoteMessage message) async {
        final rawTitle = (message.notification?.title ?? message.data['title'] ?? message.data['fromUsername'] ?? '').toString();
        final rawBody = (message.notification?.body ?? message.data['body'] ?? message.data['messageText'] ?? message.data['message'] ?? '').toString();
        debugPrint('LOGCAT_DEBUG: [FCM] Message received title="$rawTitle", body="$rawBody", data=${message.data}');

        try {
          final prefs = await SharedPreferences.getInstance();
          final currentUsername = (prefs.getString('userName') ?? prefs.getString('username') ?? '').trim().toLowerCase();

          final fromUser = (message.data['fromUsername'] ??
                  message.data['from_username'] ??
                  message.data['sender'] ??
                  message.data['senderUsername'] ??
                  message.data['sender_username'] ??
                  message.data['from'] ??
                  rawTitle)
              .toString()
              .trim()
              .toLowerCase();

          final toUser = (message.data['toUsername'] ??
                  message.data['to_username'] ??
                  message.data['recipient'] ??
                  message.data['receiver'] ??
                  message.data['to'] ??
                  '')
              .toString()
              .trim()
              .toLowerCase();

          if (currentUsername.isNotEmpty) {
            // Rule 1: Suppress if WE are the sender of this notification (our own action)
            if (fromUser.isNotEmpty && fromUser == currentUsername) {
              debugPrint('LOGCAT_DEBUG: [FCM] Suppressed self-action notification from "$fromUser" on device logged in as "$currentUsername"');
              return;
            }

            // Rule 2: Suppress if this notification is addressed to someone else
            if (toUser.isNotEmpty && toUser != currentUsername) {
              debugPrint('LOGCAT_DEBUG: [FCM] Suppressed notification intended for recipient "$toUser" on device logged in as "$currentUsername"');
              return;
            }

            // Rule 3: For reel likes/comments, if rawTitle matches currentUsername, we are the sender (e.g. gokulsundar4545 liked KFC's reel)
            if ((rawBody.contains('Liked') || rawBody.contains('liked') || rawBody.contains('Commented') || rawBody.contains('commented')) &&
                rawTitle.trim().toLowerCase() == currentUsername) {
              debugPrint('LOGCAT_DEBUG: [FCM] Suppressed reel notification where title "$rawTitle" matches current user "$currentUsername"');
              return;
            }
          }
        } catch (e) {
          debugPrint('LOGCAT_DEBUG: [FCM] Error checking payload: $e');
        }

        if (rawTitle.isNotEmpty && rawBody.isNotEmpty) {
          showNotification(title: rawTitle, body: rawBody, payload: jsonEncode(message.data));
        }
      });

      // Background FCM message tap listener (when app in background)
      FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
        debugPrint('LOGCAT_DEBUG: [FCM] Notification opened app with data: ${message.data}');
        final Map<String, dynamic> data = Map<String, dynamic>.from(message.data);
        if (data.isEmpty || data['type'] == null) {
          data['type'] = 'like';
        }
        notificationTapNotifier.value = data;
      });

      // Cold start FCM message tap listener (when app completely closed)
      FirebaseMessaging.instance.getInitialMessage().then((RemoteMessage? message) {
        if (message != null) {
          debugPrint('LOGCAT_DEBUG: [FCM] Initial notification opened app with data: ${message.data}');
          final Map<String, dynamic> data = Map<String, dynamic>.from(message.data);
          if (data.isEmpty || data['type'] == null) {
            data['type'] = 'like';
          }
          notificationTapNotifier.value = data;
        }
      });
    } catch (e) {
      debugPrint('FCM init error: $e');
    }

    // Check cold start for local notification tap
    try {
      final launchDetails = await _localNotifications.getNotificationAppLaunchDetails();
      if (launchDetails != null && launchDetails.didNotificationLaunchApp) {
        final payload = launchDetails.notificationResponse?.payload;
        if (payload != null && payload.isNotEmpty) {
          try {
            final data = jsonDecode(payload);
            notificationTapNotifier.value = Map<String, dynamic>.from(data);
          } catch (_) {
            notificationTapNotifier.value = {'type': 'like'};
          }
        } else {
          notificationTapNotifier.value = {'type': 'like'};
        }
      }
    } catch (e) {
      debugPrint('Cold start local notification check error: $e');
    }
  }

  String? _lastSyncedFcmKey;
  DateTime? _lastSyncedFcmAt;
  bool _isSyncingFcmToken = false;

  Future<void> _postFcmTokenToBackend({
    required String token,
    String? usernameOverride,
  }) async {
    if (_isSyncingFcmToken) return;
    _isSyncingFcmToken = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('fcmToken', token);
      final myUsername = (usernameOverride != null && usernameOverride.trim().isNotEmpty)
          ? usernameOverride.trim()
          : (prefs.getString('userName') ?? prefs.getString('username') ?? '').trim();
      final userId = prefs.getInt('myUserId') ?? int.tryParse(prefs.getString('userId') ?? '');
      final email = (prefs.getString('userEmail') ?? '').trim();
      final phone = (prefs.getString('userMobile') ?? prefs.getString('userPhone') ?? '').trim();
      final jwt = (prefs.getString('jwtToken') ?? prefs.getString('auth_token') ?? '').trim();

      if (userId == null && email.isEmpty && phone.isEmpty && myUsername.isEmpty) {
        return;
      }

      final syncKey = '${userId ?? ''}|$email|$phone|$myUsername|$token';
      final now = DateTime.now();
      if (_lastSyncedFcmKey == syncKey &&
          _lastSyncedFcmAt != null &&
          now.difference(_lastSyncedFcmAt!).inSeconds < 60) {
        return;
      }

      final headers = <String, String>{'Content-Type': 'application/json'};
      if (jwt.split('.').length == 3) {
        headers['Authorization'] = 'Bearer $jwt';
      }

      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/user/update-fcm-token'),
        headers: headers,
        body: jsonEncode({
          if (userId != null) 'userId': userId,
          if (email.isNotEmpty) 'email': email,
          if (phone.isNotEmpty) 'phoneNumber': phone,
          if (myUsername.isNotEmpty) 'username': myUsername,
          'fcmToken': token,
          'token': token,
        }),
      ).timeout(const Duration(seconds: 8));
      if (response.statusCode == 200) {
        _lastSyncedFcmKey = syncKey;
        _lastSyncedFcmAt = now;
      }
      debugPrint("LOGCAT_DEBUG: update-fcm-token response status: ${response.statusCode}");
    } catch (e) {
      debugPrint('Register FCM token error: $e');
    } finally {
      _isSyncingFcmToken = false;
    }
  }

  Future<void> _registerFcmTokenWithBackend(String token) async {
    await _postFcmTokenToBackend(token: token);
  }

  Future<void> registerTokenForUser(String username) async {
    if (username.trim().isEmpty) return;
    try {
      final messaging = FirebaseMessaging.instance;
      final String? token = await messaging.getToken().timeout(const Duration(seconds: 4));
      if (token != null && token.isNotEmpty) {
        await _postFcmTokenToBackend(token: token, usernameOverride: username.trim());
      }
    } catch (e) {
      debugPrint("LOGCAT_DEBUG: Error registering FCM token for user $username: $e");
    }
  }

  Future<void> showNotification({
    required String title,
    required String body,
    String? payload,
    String? senderAvatarUrl,
  }) async {
    // Clean and format body to Instagram-style notification banner
    String cleanBody = body.replaceAll(RegExp(r'\s*\[reelId:[^\]]+\]'), '').trim();

    // Remove leading icons if present
    if (cleanBody.startsWith('❤️ ')) cleanBody = cleanBody.substring(3).trim();
    if (cleanBody.startsWith('💬 ')) cleanBody = cleanBody.substring(3).trim();
    if (cleanBody.startsWith('↩️ ')) cleanBody = cleanBody.substring(3).trim();
    if (cleanBody.startsWith('👤 ')) cleanBody = cleanBody.substring(3).trim();

    final senderName = title.isNotEmpty ? title : 'User';
    final lowerBody = cleanBody.toLowerCase();

    if (lowerBody == 'liked your reel.' || lowerBody == 'liked your reel') {
      cleanBody = '$senderName liked your reel.';
    } else if (lowerBody == 'commented on your reel.' || lowerBody == 'commented on your reel') {
      cleanBody = '$senderName commented on your reel.';
    } else if (lowerBody == 'started following your shop.' || lowerBody == 'started following your shop' || lowerBody == 'started following you.' || lowerBody == 'started following you') {
      cleanBody = '$senderName started following your shop.';
    } else if (lowerBody.startsWith('commented:')) {
      final commentContent = cleanBody.substring(10).trim();
      cleanBody = '$senderName commented: $commentContent';
    } else if (lowerBody.startsWith('replied:')) {
      final replyContent = cleanBody.substring(8).trim();
      cleanBody = '$senderName replied: $replyContent';
    } else if (!lowerBody.startsWith(senderName.toLowerCase())) {
      if (lowerBody.startsWith('liked') || lowerBody.startsWith('commented') || lowerBody.startsWith('replied') || lowerBody.startsWith('started')) {
        cleanBody = '$senderName $cleanBody';
      }
    }

    // Determine notification type from payload or body text
    bool isActivityNotification = false;
    if (payload != null && payload.isNotEmpty) {
      try {
        final data = jsonDecode(payload);
        final t = data['type']?.toString() ?? '';
        if (t == 'like' || t == 'comment' || t == 'reply' || t == 'follow') {
          isActivityNotification = true;
        }
      } catch (_) {}
    }
    if (!isActivityNotification) {
      final lb = cleanBody.toLowerCase();
      if (lb.contains('liked') || lb.contains('commented') || lb.contains('following') || lb.contains('replied')) {
        isActivityNotification = true;
      }
    }

    final AndroidNotificationDetails androidDetails;

    if (isActivityNotification) {
      // Standard activity notification (Instagram style: clean body, no reply/mute buttons, no duplicate title header line)
      androidDetails = AndroidNotificationDetails(
        'activity_channel',
        'Activity Notifications',
        channelDescription: 'Notifications for likes, comments, and followers',
        importance: Importance.max,
        priority: Priority.high,
        showWhen: true,
        playSound: true,
        enableVibration: true,
        styleInformation: BigTextStyleInformation(
          cleanBody,
          contentTitle: title.isNotEmpty ? title : 'RedCherry',
          htmlFormatContentTitle: false,
          htmlFormatBigText: false,
        ),
        category: AndroidNotificationCategory.social,
        actions: null, // NO Reply / Mark as read / Mute buttons
      );
    } else {
      // Direct message chat notification
      final Person sender = Person(
        name: title,
        key: title,
        icon: null,
      );

      final Message message = Message(
        cleanBody,
        DateTime.now(),
        sender,
      );

      final MessagingStyleInformation messagingStyle = MessagingStyleInformation(
        sender,
        groupConversation: false,
        conversationTitle: title,
        messages: [message],
      );

      androidDetails = AndroidNotificationDetails(
        'chat_messages_channel',
        'Chat Messages',
        channelDescription: 'Notifications for direct chat messages',
        importance: Importance.max,
        priority: Priority.high,
        showWhen: true,
        playSound: true,
        enableVibration: true,
        styleInformation: messagingStyle,
        category: AndroidNotificationCategory.message,
        actions: const [
          AndroidNotificationAction(
            'action_reply',
            'Reply',
            inputs: [
              AndroidNotificationActionInput(
                label: 'Type message...',
              ),
            ],
            showsUserInterface: true,
          ),
          AndroidNotificationAction(
            'action_read',
            'Mark as read',
            showsUserInterface: false,
          ),
          AndroidNotificationAction(
            'action_mute',
            'Mute',
            showsUserInterface: false,
          ),
        ],
      );
    }

    final NotificationDetails details = NotificationDetails(
      android: androidDetails,
      iOS: const DarwinNotificationDetails(presentAlert: true, presentBadge: true, presentSound: true),
    );

    String? finalPayload = payload;
    if (finalPayload == null || finalPayload.isEmpty) {
      finalPayload = jsonEncode({
        'type': isActivityNotification ? (lowerBody.contains('liked') ? 'like' : (lowerBody.contains('commented') ? 'comment' : 'follow')) : 'chat',
        'fromUsername': senderName,
        'message': cleanBody,
      });
    }

    await _localNotifications.show(
      DateTime.now().millisecondsSinceEpoch.remainder(100000),
      title.isNotEmpty ? title : 'RedCherry',
      cleanBody,
      details,
      payload: finalPayload,
    );
  }

  Future<void> showUploadProgressNotification({
    required int id,
    required String title,
    required int progress,
    int maxProgress = 100,
    String? thumbnailPath,
    Uint8List? thumbnailBytes,
  }) async {
    AndroidBitmap<Object>? largeIcon;
    if (thumbnailPath != null && thumbnailPath.isNotEmpty && File(thumbnailPath).existsSync()) {
      largeIcon = FilePathAndroidBitmap(thumbnailPath);
    } else if (thumbnailBytes != null && thumbnailBytes.isNotEmpty) {
      largeIcon = ByteArrayAndroidBitmap(thumbnailBytes);
    }

    final AndroidNotificationDetails androidDetails = AndroidNotificationDetails(
      'reel_upload_channel',
      'Reel Uploads',
      channelDescription: 'Progress notifications for uploading reels and posts',
      importance: Importance.low,
      priority: Priority.low,
      onlyAlertOnce: true,
      showProgress: true,
      maxProgress: maxProgress,
      progress: progress,
      ongoing: progress < maxProgress,
      autoCancel: false,
      largeIcon: largeIcon,
    );
    final NotificationDetails details = NotificationDetails(
      android: androidDetails,
      iOS: const DarwinNotificationDetails(presentAlert: true, presentBadge: false, presentSound: false),
    );

    await _localNotifications.show(
      id,
      title,
      progress < maxProgress ? 'Uploading Reel... $progress%' : 'Finishing upload...',
      details,
    );
  }

  Future<void> showUploadCompleteNotification({
    required int id,
    required String title,
    required String body,
    String? thumbnailPath,
    Uint8List? thumbnailBytes,
  }) async {
    AndroidBitmap<Object>? largeIcon;
    if (thumbnailPath != null && thumbnailPath.isNotEmpty && File(thumbnailPath).existsSync()) {
      largeIcon = FilePathAndroidBitmap(thumbnailPath);
    } else if (thumbnailBytes != null && thumbnailBytes.isNotEmpty) {
      largeIcon = ByteArrayAndroidBitmap(thumbnailBytes);
    }

    final AndroidNotificationDetails androidDetails = AndroidNotificationDetails(
      'reel_upload_channel',
      'Reel Uploads',
      channelDescription: 'Progress notifications for uploading reels and posts',
      importance: Importance.high,
      priority: Priority.high,
      playSound: true,
      enableVibration: true,
      ongoing: false,
      autoCancel: true,
      largeIcon: largeIcon,
    );
    final NotificationDetails details = NotificationDetails(
      android: androidDetails,
      iOS: const DarwinNotificationDetails(presentAlert: true, presentBadge: true, presentSound: true),
    );

    await _localNotifications.show(
      id,
      title,
      body,
      details,
    );
  }

  Future<void> cancelNotification(int id) async {
    try {
      await _localNotifications.cancel(id);
    } catch (_) {}
  }
}
