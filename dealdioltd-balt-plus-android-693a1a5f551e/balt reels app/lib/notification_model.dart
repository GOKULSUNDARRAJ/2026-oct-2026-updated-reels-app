import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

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
    final prefs = await SharedPreferences.getInstance();
    final key = '${_storageKey}_$username';
    final jsonStr = prefs.getString(key);
    if (jsonStr == null || jsonStr.isEmpty) return [];

    try {
      final List<dynamic> list = jsonDecode(jsonStr);
      final items = list.map((e) => NotificationItem.fromJson(e)).toList();
      items.sort((a, b) => b.timestamp.compareTo(a.timestamp));
      return items;
    } catch (e) {
      return [];
    }
  }

  static Future<void> addNotification(String username, NotificationItem item) async {
    final prefs = await SharedPreferences.getInstance();
    final key = '${_storageKey}_$username';
    final existing = await getNotifications(username);

    // Prevent duplicate notifications (same id)
    if (existing.any((n) => n.id == item.id)) return;

    existing.insert(0, item);

    // Keep max 100 notifications
    final trimmed = existing.take(100).toList();
    await prefs.setString(key, jsonEncode(trimmed.map((e) => e.toJson()).toList()));
  }

  static Future<int> getUnreadCount(String username) async {
    final items = await getNotifications(username);
    return items.where((n) => !n.isRead).length;
  }

  static Future<void> markAllAsRead(String username) async {
    final prefs = await SharedPreferences.getInstance();
    final key = '${_storageKey}_$username';
    final items = await getNotifications(username);
    for (final item in items) {
      item.isRead = true;
    }
    await prefs.setString(key, jsonEncode(items.map((e) => e.toJson()).toList()));
  }

  static Future<void> markAsRead(String username, String notificationId) async {
    final prefs = await SharedPreferences.getInstance();
    final key = '${_storageKey}_$username';
    final items = await getNotifications(username);
    for (final item in items) {
      if (item.id == notificationId) {
        item.isRead = true;
        break;
      }
    }
    await prefs.setString(key, jsonEncode(items.map((e) => e.toJson()).toList()));
  }

  /// Create and store a notification for a target user
  static Future<void> createNotification({
    required String type,
    required String fromUsername,
    required String fromUserPhoto,
    required String toUsername,
    required String message,
    String? reelId,
    String? reelThumbnail,
  }) async {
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
    await addNotification(toUsername, item);
  }
}
