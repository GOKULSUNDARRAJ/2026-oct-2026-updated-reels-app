import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import 'notification_service.dart';
import 'api_config.dart';

class NotificationItem {
  final String id;
  final String type; // 'follow', 'like', 'comment', 'reply'
  final String fromUsername;
  final String fromUserPhoto;
  final String toUsername;
  final String message;
  final String? reelId;
  final String? reelThumbnail;
  final DateTime timestamp;
  bool isRead;

  NotificationItem({
    required this.id,
    required this.type,
    required this.fromUsername,
    required this.fromUserPhoto,
    required this.toUsername,
    required this.message,
    this.reelId,
    this.reelThumbnail,
    required this.timestamp,
    this.isRead = false,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'type': type,
    'fromUsername': fromUsername,
    'fromUserPhoto': fromUserPhoto,
    'toUsername': toUsername,
    'message': message,
    'reelId': reelId,
    'reelThumbnail': reelThumbnail,
    'timestamp': timestamp.toIso8601String(),
    'isRead': isRead,
  };

  factory NotificationItem.fromJson(Map<String, dynamic> json) {
    return NotificationItem(
      id: json['id'] ?? '',
      type: json['type'] ?? '',
      fromUsername: json['fromUsername'] ?? '',
      fromUserPhoto: json['fromUserPhoto'] ?? '',
      toUsername: json['toUsername'] ?? '',
      message: json['message'] ?? '',
      reelId: json['reelId'],
      reelThumbnail: json['reelThumbnail'],
      timestamp: DateTime.tryParse(json['timestamp'] ?? '') ?? DateTime.now(),
      isRead: json['isRead'] == true,
    );
  }
}

class NotificationStorage {
  static const String _storageKey = 'app_notifications';

  static Future<List<NotificationItem>> getNotifications(String username) async {
    debugPrint("LOGCAT_DEBUG: [NotificationStorage] getNotifications called for username='$username'");
    if (username.trim().isEmpty) return [];

    final prefs = await SharedPreferences.getInstance();
    final lowerUsername = username.trim().toLowerCase();

    // 0. Fetch remote notifications from backend chat pipeline for cross-device synchronization
    try {
      final response = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/user/chat/conversations?username=${Uri.encodeComponent(username)}'),
      ).timeout(const Duration(seconds: 4));

      if (response.statusCode == 200) {
        final List<dynamic> conversations = jsonDecode(response.body);
        final currentUsername = prefs.getString('userName') ?? prefs.getString('username') ?? '';

        for (final c in conversations) {
          try {
            final type = c['type']?.toString() ?? c['messageType']?.toString() ?? 'text';
            final partner = c['username']?.toString() ?? c['name']?.toString() ?? '';
            final actualSender = c['lastSender']?.toString() ?? c['sender']?.toString() ?? c['last_sender']?.toString() ?? c['sender_username']?.toString() ?? '';
            final msg = c['lastMessage']?.toString() ?? c['messageText']?.toString() ?? c['message']?.toString() ?? c['text']?.toString() ?? '';
            final photo = c['userPhoto']?.toString() ?? c['user_photo']?.toString() ?? c['profilePic']?.toString() ?? '';
            final rId = c['reelId']?.toString();
            final timeStr = c['createdAt']?.toString() ?? c['timestamp']?.toString() ?? DateTime.now().toIso8601String();
            final dt = DateTime.tryParse(timeStr) ?? DateTime.now();

            // Skip items where WE are the actual sender of the message/like
            if (actualSender.isNotEmpty && actualSender.trim().toLowerCase() == username.trim().toLowerCase()) {
              debugPrint("LOGCAT_DEBUG: [NotificationStorage] Skipped self-sent notification item in conversations for '$username'");
              continue;
            }

            final sender = (actualSender.isNotEmpty && actualSender.trim().toLowerCase() != username.trim().toLowerCase())
                ? actualSender
                : partner;

            final isNotificationType = type == 'like' ||
                type == 'comment' ||
                type == 'reply' ||
                type == 'follow' ||
                msg.contains('Liked') ||
                msg.contains('liked') ||
                msg.contains('Commented') ||
                msg.contains('commented') ||
                msg.contains('following') ||
                msg.contains('Replied');

            if (isNotificationType && sender.isNotEmpty && sender.toLowerCase() != username.toLowerCase()) {
              final notifType = type != 'text'
                  ? type
                  : (msg.contains('Liked') || msg.contains('liked')
                      ? 'like'
                      : (msg.contains('Commented') || msg.contains('commented') ? 'comment' : (msg.contains('following') ? 'follow' : 'like')));

              final notifItem = NotificationItem(
                id: '${notifType}_${sender}_${username}_${dt.millisecondsSinceEpoch}',
                type: notifType,
                fromUsername: sender,
                fromUserPhoto: photo,
                toUsername: username,
                message: msg,
                reelId: rId,
                timestamp: dt,
              );

              final bool isNew = await addNotification(username, notifItem);

              // If a new notification arrived on recipient's device, trigger heads-up push banner!
              if (isNew && currentUsername.isNotEmpty && username.trim().toLowerCase() == currentUsername.trim().toLowerCase()) {
                try {
                  final title = sender.isNotEmpty ? sender : 'Balt App';
                  debugPrint("LOGCAT_DEBUG: [NotificationStorage] Triggered cross-device push banner on '$username' for '$notifType' from '$sender'");
                  await NotificationService().showNotification(
                    title: title,
                    body: notifItem.message,
                    payload: jsonEncode({
                      'type': notifType,
                      'fromUsername': sender,
                      'toUsername': username,
                      'reelId': rId,
                    }),
                  );
                } catch (e) {
                  debugPrint("LOGCAT_DEBUG: [NotificationStorage] Error triggering push banner: $e");
                }
              }
            }
          } catch (e) {
            debugPrint("LOGCAT_DEBUG: [NotificationStorage] Error parsing item in conversation list: $e");
          }
        }
      }
    } catch (e) {
      debugPrint("LOGCAT_DEBUG: [NotificationStorage] Remote notification sync info: $e");
    }
    
    // 1. Try exact key first
    final key = '${_storageKey}_$username';
    final jsonStr = prefs.getString(key);
    
    if (jsonStr != null && jsonStr.isNotEmpty) {
      try {
        final List<dynamic> list = jsonDecode(jsonStr);
        final items = list.map((e) => NotificationItem.fromJson(e)).toList();
        items.sort((a, b) => b.timestamp.compareTo(a.timestamp));
        debugPrint("LOGCAT_DEBUG: [NotificationStorage] Loaded ${items.length} notifications for '$username' from key='$key'");
        return items;
      } catch (e) {
        debugPrint("LOGCAT_DEBUG: [NotificationStorage] ERROR parsing notifications for '$username': $e");
      }
    }

    // 2. Try lowercased key
    final lowerKey = '${_storageKey}_$lowerUsername';
    if (lowerKey != key) {
      final lowerJsonStr = prefs.getString(lowerKey);
      if (lowerJsonStr != null && lowerJsonStr.isNotEmpty) {
        try {
          final List<dynamic> list = jsonDecode(lowerJsonStr);
          final items = list.map((e) => NotificationItem.fromJson(e)).toList();
          items.sort((a, b) => b.timestamp.compareTo(a.timestamp));
          debugPrint("LOGCAT_DEBUG: [NotificationStorage] Loaded ${items.length} notifications for '$username' from lowerKey='$lowerKey'");
          return items;
        } catch (_) {}
      }
    }

    // 3. Fallback search strictly matching toUsername == lowerUsername
    final keys = prefs.getKeys().where((k) => k.startsWith(_storageKey));
    final Map<String, NotificationItem> resultMap = {};

    for (final k in keys) {
      final str = prefs.getString(k);
      if (str != null && str.isNotEmpty) {
        try {
          final List<dynamic> list = jsonDecode(str);
          for (final e in list) {
            final item = NotificationItem.fromJson(e);
            if (item.toUsername.trim().toLowerCase() == lowerUsername) {
              resultMap[item.id] = item;
            }
          }
        } catch (_) {}
      }
    }

    final items = resultMap.values.toList();
    items.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    debugPrint("LOGCAT_DEBUG: [NotificationStorage] Strict search found ${items.length} notifications for '$username'");
    return items;
  }

  static Future<bool> addNotification(String username, NotificationItem item) async {
    debugPrint("LOGCAT_DEBUG: [NotificationStorage] addNotification for targetUser='$username', type='${item.type}', from='${item.fromUsername}', msg='${item.message}'");
    final prefs = await SharedPreferences.getInstance();
    
    // Store strictly under the recipient user's keys
    final keysToUpdate = [
      '${_storageKey}_$username',
      '${_storageKey}_${username.trim().toLowerCase()}',
    ];

    bool isNew = false;
    for (final key in keysToUpdate) {
      List<NotificationItem> existing = [];
      final jsonStr = prefs.getString(key);
      if (jsonStr != null && jsonStr.isNotEmpty) {
        try {
          final List<dynamic> list = jsonDecode(jsonStr);
          existing = list.map((e) => NotificationItem.fromJson(e)).toList();
        } catch (_) {}
      }

      if (!existing.any((n) => n.id == item.id)) {
        isNew = true;
        existing.insert(0, item);
        final trimmed = existing.take(100).toList();
        await prefs.setString(key, jsonEncode(trimmed.map((e) => e.toJson()).toList()));
      }
    }
    debugPrint("LOGCAT_DEBUG: [NotificationStorage] Saved notification strictly for recipient '$username', isNew=$isNew");
    return isNew;
  }

  static Future<int> getUnreadCount(String username) async {
    final items = await getNotifications(username);
    final count = items.where((n) => !n.isRead).length;
    debugPrint("LOGCAT_DEBUG: [NotificationStorage] Unread count for '$username' = $count");
    return count;
  }

  static Future<void> markAllAsRead(String username) async {
    debugPrint("LOGCAT_DEBUG: [NotificationStorage] markAllAsRead for '$username'");
    final prefs = await SharedPreferences.getInstance();
    final keysToUpdate = [
      '${_storageKey}_$username',
      '${_storageKey}_${username.trim().toLowerCase()}',
    ];

    for (final key in keysToUpdate) {
      final jsonStr = prefs.getString(key);
      if (jsonStr != null && jsonStr.isNotEmpty) {
        try {
          final List<dynamic> list = jsonDecode(jsonStr);
          final items = list.map((e) => NotificationItem.fromJson(e)).toList();
          for (final item in items) {
            item.isRead = true;
          }
          await prefs.setString(key, jsonEncode(items.map((e) => e.toJson()).toList()));
        } catch (_) {}
      }
    }
  }

  static Future<void> markAsRead(String username, String notificationId) async {
    final prefs = await SharedPreferences.getInstance();
    final keysToUpdate = [
      '${_storageKey}_$username',
      '${_storageKey}_${username.trim().toLowerCase()}',
    ];

    for (final key in keysToUpdate) {
      final jsonStr = prefs.getString(key);
      if (jsonStr != null && jsonStr.isNotEmpty) {
        try {
          final List<dynamic> list = jsonDecode(jsonStr);
          final items = list.map((e) => NotificationItem.fromJson(e)).toList();
          for (final item in items) {
            if (item.id == notificationId) {
              item.isRead = true;
            }
          }
          await prefs.setString(key, jsonEncode(items.map((e) => e.toJson()).toList()));
        } catch (_) {}
      }
    }
  }

  /// Create and store a notification for a target user & trigger Android System Push Notification Banner
  static Future<void> createNotification({
    required String type,
    required String fromUsername,
    required String fromUserPhoto,
    required String toUsername,
    required String message,
    String? reelId,
    String? reelThumbnail,
  }) async {
    debugPrint("LOGCAT_DEBUG: [NotificationStorage] createNotification type='$type', from='$fromUsername', toUsername='$toUsername', msg='$message', reelId='$reelId'");
    
    if (toUsername.trim().isEmpty) return;

    final id = '${type}_${fromUsername}_${toUsername}_${DateTime.now().millisecondsSinceEpoch}';
    final item = NotificationItem(
      id: id,
      type: type,
      fromUsername: fromUsername,
      fromUserPhoto: fromUserPhoto,
      toUsername: toUsername,
      message: message,
      reelId: reelId,
      reelThumbnail: reelThumbnail,
      timestamp: DateTime.now(),
    );

    // 1. Save strictly for the recipient user (toUsername / Shop)
    await addNotification(toUsername, item);

    final prefs = await SharedPreferences.getInstance();
    final currentUsername = prefs.getString('userName') ?? prefs.getString('username') ?? '';

    // 2. Trigger local Android Heads-Up System Notification Banner ONLY if the current logged-in user IS the recipient
    if (currentUsername.isNotEmpty && toUsername.trim().toLowerCase() == currentUsername.trim().toLowerCase()) {
      try {
        final title = fromUsername.isNotEmpty ? fromUsername : 'Balt App';
        debugPrint("LOGCAT_DEBUG: [NotificationStorage] Triggering Local Android Push Banner for recipient '$toUsername'");
        await NotificationService().showNotification(
          title: title,
          body: message,
          payload: jsonEncode({
            'type': type,
            'fromUsername': fromUsername,
            'toUsername': toUsername,
            'reelId': reelId,
          }),
        );
      } catch (e) {
        debugPrint("LOGCAT_DEBUG: [NotificationStorage] ERROR showing system notification: $e");
      }
    } else {
      debugPrint("LOGCAT_DEBUG: [NotificationStorage] Suppressed local push banner: sender='$currentUsername', recipient='$toUsername'");
    }

    // 3. Send notification to backend server so recipient (Shop) gets it across devices
    try {
      final token = prefs.getString('jwtToken') ?? prefs.getString('auth_token');
      final bodyData = jsonEncode({
        'toUsername': toUsername,
        'fromUsername': fromUsername,
        'fromUserPhoto': fromUserPhoto,
        'type': type,
        'title': fromUsername.isNotEmpty ? fromUsername : 'Balt App',
        'body': message,
        'message': message,
        'reelId': reelId,
        'reelThumbnail': reelThumbnail,
      });

      // Post to real-time chat pipeline so backend server delivers it to recipient across devices
      try {
        final notifText = type == 'like'
            ? '❤️ Liked your reel'
            : (type == 'comment'
                ? '💬 Commented: $message'
                : (type == 'reply' ? '↩️ Replied: $message' : '👤 Started following you'));

        final res = await http.post(
          Uri.parse('${ApiConfig.baseUrl}/user/chat/send'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'sender': fromUsername,
            'receiver': toUsername,
            'fromUsername': fromUsername,
            'toUsername': toUsername,
            'messageText': notifText,
            'type': type,
            'reelId': reelId,
            'userPhoto': fromUserPhoto,
          }),
        ).timeout(const Duration(seconds: 4));
        debugPrint("LOGCAT_DEBUG: [NotificationStorage] Dispatched notification via chat channel status=${res.statusCode} for recipient '$toUsername'");
      } catch (e) {
        debugPrint("LOGCAT_DEBUG: [NotificationStorage] Chat channel dispatch info: $e");
      }

      // Post to notification creation API
      await http.post(
        Uri.parse('${ApiConfig.baseUrl}/user/notifications'),
        headers: {
          if (token != null) 'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: bodyData,
      ).timeout(const Duration(seconds: 4));

      // Post to FCM push notification API
      await http.post(
        Uri.parse('${ApiConfig.baseUrl}/user/send-push-notification'),
        headers: {
          if (token != null) 'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: bodyData,
      ).timeout(const Duration(seconds: 4));

      debugPrint("LOGCAT_DEBUG: [NotificationStorage] Remote backend push notification sent for recipient '$toUsername'");
    } catch (e) {
      debugPrint("LOGCAT_DEBUG: [NotificationStorage] Remote push API response: $e");
    }

    debugPrint("LOGCAT_DEBUG: [NotificationStorage] createNotification COMPLETE for target user '$toUsername'");
  }
}
