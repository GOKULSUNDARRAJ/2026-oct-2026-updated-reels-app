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
    final rawMsg = json['message'] ?? '';
    String? rId = json['reelId'];
    if (rId == null || rId.toString().isEmpty) {
      final match = RegExp(r'\[reelId:([^\]]+)\]').firstMatch(rawMsg);
      if (match != null) {
        rId = match.group(1);
      }
    }
    final cleanMsg = rawMsg.replaceAll(RegExp(r'\s*\[reelId:[^\]]+\]'), '');

    return NotificationItem(
      id: json['id'] ?? '',
      type: json['type'] ?? '',
      fromUsername: json['fromUsername'] ?? '',
      fromUserPhoto: json['fromUserPhoto'] ?? '',
      toUsername: json['toUsername'] ?? '',
      message: cleanMsg,
      reelId: rId,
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

    // 0. Fetch remote notifications from /user/chat/conversations for cross-device sync
    // Backend returns unread=true ONLY on the recipient's device, unread=false on sender's device
    try {
      final currentUsername = (prefs.getString('userName') ?? prefs.getString('username') ?? '').trim().toLowerCase();
      final response = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/user/chat/conversations?username=${Uri.encodeComponent(username)}'),
      ).timeout(const Duration(seconds: 4));

      if (response.statusCode == 200) {
        final List<dynamic> conversations = jsonDecode(response.body);
        debugPrint("LOGCAT_DEBUG: [NotificationStorage] Fetched ${conversations.length} conversations for '$username'");

          try {
            final partner = c['username']?.toString() ?? '';
            final msg = c['lastMessage']?.toString() ?? '';
            final isUnread = c['unread'] == true;
            final timeStr = c['createdAt']?.toString() ?? DateTime.now().toIso8601String();
            final dt = DateTime.tryParse(timeStr) ?? DateTime.now();

            // Extract embedded reelId tag from message or conversation object
            String? extractedReelId = c['reelId']?.toString() ?? c['postId']?.toString() ?? c['reel_id']?.toString();
            if (extractedReelId == null || extractedReelId.isEmpty) {
              final match = RegExp(r'\[reelId:([^\]]+)\]').firstMatch(msg);
              if (match != null) {
                extractedReelId = match.group(1);
              }
            }

            // Clean visible display message
            final cleanMsg = msg.replaceAll(RegExp(r'\s*\[reelId:[^\]]+\]'), '');

            // Only process notification-type messages (likes, comments, follows)
            final isNotificationType =
                msg.contains('Liked') || msg.contains('liked') ||
                msg.contains('Commented') || msg.contains('commented') ||
                msg.contains('following') || msg.contains('Replied') ||
                msg.contains('❤️') || msg.contains('💬') || msg.contains('↩️') || msg.contains('👤');

            // ONLY store and show notifications on the RECIPIENT's device (unread=true)
            // On the sender's device, unread=false so we skip entirely
            if (!isUnread || !isNotificationType || partner.isEmpty) {
              if (!isUnread && isNotificationType) {
                debugPrint("LOGCAT_DEBUG: [NotificationStorage] Skipped sender-side conversation: unread=false, partner='$partner'");
              }
              continue;
            }

            // Determine the notification type from the message text
            final notifType = (msg.contains('Liked') || msg.contains('liked') || msg.contains('❤️'))
                ? 'like'
                : (msg.contains('Commented') || msg.contains('commented') || msg.contains('💬'))
                    ? 'comment'
                    : (msg.contains('following') || msg.contains('👤'))
                        ? 'follow'
                        : 'like';

            final notifItem = NotificationItem(
              id: '${notifType}_${partner}_${username}_${dt.millisecondsSinceEpoch}',
              type: notifType,
              fromUsername: partner,
              fromUserPhoto: c['userPhoto']?.toString() ?? '',
              toUsername: username,
              message: cleanMsg,
              reelId: extractedReelId,
              timestamp: dt,
            );

            final bool isNew = await addNotification(username, notifItem);

            // Trigger push banner for new notifications on recipient's device
            if (isNew &&
                currentUsername.isNotEmpty &&
                username.trim().toLowerCase() == currentUsername &&
                partner.trim().toLowerCase() != currentUsername) {
              try {
                debugPrint("LOGCAT_DEBUG: [NotificationStorage] Push banner on '$username': '$notifType' from '$partner'");
                await NotificationService().showNotification(
                  title: partner,
                  body: msg,
                  payload: jsonEncode({
                    'type': notifType,
                    'fromUsername': partner,
                    'toUsername': username,
                  }),
                );
              } catch (e) {
                debugPrint("LOGCAT_DEBUG: [NotificationStorage] Error showing push banner: $e");
              }
            }
          } catch (e) {
            debugPrint("LOGCAT_DEBUG: [NotificationStorage] Error parsing conversation: $e");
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

      // Post to chat pipeline - this is the ONLY working delivery path to the backend
      // The backend sets unread=false for sender, unread=true for recipient
      try {
        final reelTag = (reelId != null && reelId.isNotEmpty) ? ' [reelId:$reelId]' : '';
        final notifText = type == 'like'
            ? '❤️ Liked your reel$reelTag'
            : (type == 'comment'
                ? '💬 Commented: $message$reelTag'
                : (type == 'reply' ? '↩️ Replied: $message$reelTag' : '👤 Started following you'));

        await http.post(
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
        debugPrint("LOGCAT_DEBUG: [NotificationStorage] Chat send dispatched for recipient '$toUsername'");
      } catch (e) {
        debugPrint("LOGCAT_DEBUG: [NotificationStorage] Chat send info: $e");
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
