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
    final rawMsg = json['message']?.toString() ?? '';
    String? rId = json['reelId']?.toString();
    if (rId == null || rId.isEmpty) {
      final match = RegExp(r'\[reelId:([^\]]+)\]').firstMatch(rawMsg);
      if (match != null) {
        rId = match.group(1);
      }
    }
    final cleanMsg = rawMsg.replaceAll(RegExp(r'\s*\[reelId:[^\]]+\]'), '');

    return NotificationItem(
      id: json['id']?.toString() ?? '',
      type: json['type']?.toString() ?? '',
      fromUsername: json['fromUsername']?.toString() ?? '',
      fromUserPhoto: json['fromUserPhoto']?.toString() ?? '',
      toUsername: json['toUsername']?.toString() ?? '',
      message: cleanMsg,
      reelId: rId,
      reelThumbnail: json['reelThumbnail']?.toString(),
      timestamp: DateTime.tryParse(json['timestamp']?.toString() ?? '') ?? DateTime.now(),
      isRead: json['isRead'] == true || json['isRead'] == 1 || json['isRead'] == '1',
    );
  }
}

class NotificationStorage {
  static const String _storageKey = 'app_notifications';

  /// Get notifications for a user from the dedicated notifications endpoint with local cache fallback
  static Future<List<NotificationItem>> getNotifications(String username) async {
    debugPrint("LOGCAT_DEBUG: [NotificationStorage] getNotifications called for username='$username'");
    if (username.trim().isEmpty) return [];

    final prefs = await SharedPreferences.getInstance();
    final lowerUsername = username.trim().toLowerCase();
    final key = '${_storageKey}_$lowerUsername';

    // 1. Fetch remote notifications from dedicated /user/notifications API
    try {
      final token = prefs.getString('jwtToken') ?? prefs.getString('auth_token');
      final response = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/user/notifications?username=${Uri.encodeComponent(username.trim())}'),
        headers: {
          if (token != null) 'Authorization': 'Bearer $token',
        },
      ).timeout(const Duration(seconds: 4));

      if (response.statusCode == 200) {
        final List<dynamic> serverItems = jsonDecode(response.body);
        final List<NotificationItem> items = serverItems.map((e) => NotificationItem.fromJson(e)).toList();
        items.sort((a, b) => b.timestamp.compareTo(a.timestamp));

        // Cache server items locally
        await prefs.setString(key, jsonEncode(items.map((e) => e.toJson()).toList()));
        debugPrint("LOGCAT_DEBUG: [NotificationStorage] Loaded ${items.length} notifications from API for '$username'");
        return items;
      }
    } catch (e) {
      debugPrint("LOGCAT_DEBUG: [NotificationStorage] Remote notification sync info: $e");
    }

    // 2. Fallback to local SharedPreferences cache
    final jsonStr = prefs.getString(key) ?? prefs.getString('${_storageKey}_$username');
    if (jsonStr != null && jsonStr.isNotEmpty) {
      try {
        final List<dynamic> list = jsonDecode(jsonStr);
        final items = list.map((e) => NotificationItem.fromJson(e)).toList();
        items.sort((a, b) => b.timestamp.compareTo(a.timestamp));
        debugPrint("LOGCAT_DEBUG: [NotificationStorage] Loaded ${items.length} notifications from cache for '$username'");
        return items;
      } catch (e) {
        debugPrint("LOGCAT_DEBUG: [NotificationStorage] Error parsing cached notifications: $e");
      }
    }

    return [];
  }

  static Future<bool> addNotification(String username, NotificationItem item) async {
    debugPrint("LOGCAT_DEBUG: [NotificationStorage] addNotification for targetUser='$username', type='${item.type}', from='${item.fromUsername}', msg='${item.message}'");
    final prefs = await SharedPreferences.getInstance();
    final lowerUsername = username.trim().toLowerCase();
    final key = '${_storageKey}_$lowerUsername';

    List<NotificationItem> existing = [];
    final jsonStr = prefs.getString(key);
    if (jsonStr != null && jsonStr.isNotEmpty) {
      try {
        final List<dynamic> list = jsonDecode(jsonStr);
        existing = list.map((e) => NotificationItem.fromJson(e)).toList();
      } catch (_) {}
    }

    bool isNew = false;
    final existingIdx = existing.indexWhere((n) => n.id == item.id || (n.type == item.type && n.fromUsername == item.fromUsername && n.reelId == item.reelId));
    if (existingIdx != -1) {
      existing[existingIdx] = item;
    } else {
      isNew = true;
      existing.insert(0, item);
    }

    final trimmed = existing.take(100).toList();
    await prefs.setString(key, jsonEncode(trimmed.map((e) => e.toJson()).toList()));
    return isNew;
  }

  static Future<int> getUnreadCount(String username) async {
    if (username.trim().isEmpty) return 0;
    try {
      final response = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/user/notifications/unread-count?username=${Uri.encodeComponent(username.trim())}'),
      ).timeout(const Duration(seconds: 3));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final count = int.tryParse(data['count'].toString()) ?? 0;
        debugPrint("LOGCAT_DEBUG: [NotificationStorage] Unread count from API for '$username' = $count");
        return count;
      }
    } catch (_) {}

    final items = await getNotifications(username);
    final count = items.where((n) => !n.isRead).length;
    debugPrint("LOGCAT_DEBUG: [NotificationStorage] Unread count from local cache for '$username' = $count");
    return count;
  }

  static Future<void> markAllAsRead(String username) async {
    debugPrint("LOGCAT_DEBUG: [NotificationStorage] markAllAsRead for '$username'");
    final prefs = await SharedPreferences.getInstance();
    final lowerUsername = username.trim().toLowerCase();
    final key = '${_storageKey}_$lowerUsername';

    // 1. Mark in local cache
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

    // 2. Call backend to mark read
    try {
      await http.post(
        Uri.parse('${ApiConfig.baseUrl}/user/notifications/read'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'username': username.trim()}),
      ).timeout(const Duration(seconds: 3));
    } catch (e) {
      debugPrint("LOGCAT_DEBUG: [NotificationStorage] Error calling backend markAllAsRead: $e");
    }
  }

  /// Create and store a notification in the dedicated notifications system.
  /// NEVER creates or sends a direct chat message, NEVER modifies chat history!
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
    if (fromUsername.trim().toLowerCase() == toUsername.trim().toLowerCase()) return; // Don't notify self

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

    // 1. Save strictly for the recipient user in local cache for immediate feedback
    await addNotification(toUsername, item);

    final prefs = await SharedPreferences.getInstance();
    final currentUsername = prefs.getString('userName') ?? prefs.getString('username') ?? '';

    // 2. Trigger local Android Heads-Up System Notification Banner ONLY if the logged-in user on this device IS the recipient
    if (currentUsername.isNotEmpty && toUsername.trim().toLowerCase() == currentUsername.trim().toLowerCase()) {
      try {
        final title = fromUsername.isNotEmpty ? fromUsername : 'RedCherry Shop';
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
    }

    // 3. Send notification to dedicated backend /user/notifications/create endpoint (NOT /user/chat/send!)
    try {
      final token = prefs.getString('jwtToken') ?? prefs.getString('auth_token');

      await http.post(
        Uri.parse('${ApiConfig.baseUrl}/user/notifications/create'),
        headers: {
          if (token != null) 'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'type': type,
          'fromUsername': fromUsername,
          'fromUserPhoto': fromUserPhoto,
          'toUsername': toUsername,
          'message': message,
          'reelId': reelId,
          'reelThumbnail': reelThumbnail,
        }),
      ).timeout(const Duration(seconds: 4));

      debugPrint("LOGCAT_DEBUG: [NotificationStorage] Remote notification created successfully on server for '$toUsername'");
    } catch (e) {
      debugPrint("LOGCAT_DEBUG: [NotificationStorage] Remote notification API error: $e");
    }
  }
}
