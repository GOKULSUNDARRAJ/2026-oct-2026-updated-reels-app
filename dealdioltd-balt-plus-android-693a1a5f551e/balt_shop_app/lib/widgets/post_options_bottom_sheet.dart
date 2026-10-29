import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;
import '../api_config.dart';
import '../home_screen.dart';
import 'home_feed_utils.dart';
import '../audio_cache_manager.dart';

void showGlobalPostOptionsSheet(
  BuildContext context,
  Map<String, dynamic> post, [
  VoidCallback? onDeleteCallback,
  VoidCallback? onSettingsChanged,
]) async {
  final prefs = await SharedPreferences.getInstance();
  final userRole = (prefs.getString('userRole') ?? 'user').trim().toLowerCase();

  // Only the owner of the post or admin can manage options / delete
  final currentUsername = (prefs.getString('userName') ?? prefs.getString('username') ?? '').trim().toLowerCase();
  final postOwner = (post['username'] ?? post['userName'] ?? '').toString().trim().toLowerCase();
  final isOwner = postOwner.isNotEmpty && postOwner == currentUsername;
  final isAdmin = userRole == 'admin';
  final isShopOwner = userRole == 'shopowner' && (postOwner.isEmpty || postOwner == currentUsername);

  if (!isOwner && !isAdmin && !isShopOwner) {
    return;
  }

  if (!context.mounted) return;

  showModalBottomSheet(
    context: context,
    backgroundColor: const Color(0xFF1C1C1E),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (ctx) {
      return StatefulBuilder(
        builder: (ctx, setModalState) {
          final bool commentsDisabled = post['comments_disabled'] == true || post['comments_disabled'] == 1 || post['comments_disabled'] == 'true';
          final bool likesDisabled = post['likes_disabled'] == true || post['likes_disabled'] == 1 || post['likes_disabled'] == 'true';
          final bool sharesDisabled = post['shares_disabled'] == true || post['shares_disabled'] == 1 || post['shares_disabled'] == 'true';

          return SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Top Drag Handle
                Container(
                  margin: const EdgeInsets.only(top: 10, bottom: 6),
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),

                // Comments Switch Tile
                ListTile(
                  leading: Icon(
                    !commentsDisabled ? Icons.chat_bubble_outline : Icons.speaker_notes_off_outlined,
                    color: Colors.white,
                  ),
                  title: const Text(
                    'Comments',
                    style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 15),
                  ),
                  subtitle: Text(
                    !commentsDisabled ? 'Allowed & visible on post' : 'Turned off (hidden from post)',
                    style: TextStyle(
                      color: !commentsDisabled ? Colors.white54 : const Color(0xFFFF9800),
                      fontSize: 12,
                    ),
                  ),
                  trailing: Switch(
                    value: !commentsDisabled,
                    activeColor: const Color(0xFFF05123),
                    onChanged: (bool enabled) async {
                      setModalState(() {
                        post['comments_disabled'] = !enabled;
                      });
                      await _togglePostSetting(context, post, 'comments', !enabled, onSettingsChanged);
                    },
                  ),
                  onTap: () async {
                    final nextValue = !commentsDisabled;
                    setModalState(() {
                      post['comments_disabled'] = nextValue;
                    });
                    await _togglePostSetting(context, post, 'comments', nextValue, onSettingsChanged);
                  },
                ),

                // Likes Switch Tile
                ListTile(
                  leading: Icon(
                    !likesDisabled ? Icons.favorite_border : Icons.heart_broken_outlined,
                    color: Colors.white,
                  ),
                  title: const Text(
                    'Likes',
                    style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 15),
                  ),
                  subtitle: Text(
                    !likesDisabled ? 'Allowed & visible on post' : 'Turned off (hidden from post)',
                    style: TextStyle(
                      color: !likesDisabled ? Colors.white54 : const Color(0xFFFF9800),
                      fontSize: 12,
                    ),
                  ),
                  trailing: Switch(
                    value: !likesDisabled,
                    activeColor: const Color(0xFFF05123),
                    onChanged: (bool enabled) async {
                      setModalState(() {
                        post['likes_disabled'] = !enabled;
                      });
                      await _togglePostSetting(context, post, 'likes', !enabled, onSettingsChanged);
                    },
                  ),
                  onTap: () async {
                    final nextValue = !likesDisabled;
                    setModalState(() {
                      post['likes_disabled'] = nextValue;
                    });
                    await _togglePostSetting(context, post, 'likes', nextValue, onSettingsChanged);
                  },
                ),

                // Sharing Switch Tile
                ListTile(
                  leading: Icon(
                    !sharesDisabled ? Icons.send_rounded : Icons.send_and_archive_outlined,
                    color: Colors.white,
                  ),
                  title: const Text(
                    'Sharing',
                    style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 15),
                  ),
                  subtitle: Text(
                    !sharesDisabled ? 'Allowed & visible on post' : 'Turned off (hidden from post)',
                    style: TextStyle(
                      color: !sharesDisabled ? Colors.white54 : const Color(0xFFFF9800),
                      fontSize: 12,
                    ),
                  ),
                  trailing: Switch(
                    value: !sharesDisabled,
                    activeColor: const Color(0xFFF05123),
                    onChanged: (bool enabled) async {
                      setModalState(() {
                        post['shares_disabled'] = !enabled;
                      });
                      await _togglePostSetting(context, post, 'shares', !enabled, onSettingsChanged);
                    },
                  ),
                  onTap: () async {
                    final nextValue = !sharesDisabled;
                    setModalState(() {
                      post['shares_disabled'] = nextValue;
                    });
                    await _togglePostSetting(context, post, 'shares', nextValue, onSettingsChanged);
                  },
                ),

                const Divider(color: Colors.white12, height: 1),

                // Delete Post Option
                ListTile(
                  leading: const Icon(Icons.delete_outline, color: Colors.redAccent),
                  title: const Text('Delete Post', style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold, fontSize: 15)),
                  onTap: () async {
                    Navigator.pop(ctx);
                    final id = post['id'];
                    final idStr = id?.toString().trim() ?? '';
                    final videoUrl = post['videoUrl']?.toString().trim() ?? '';
                    final localVideoPath = post['localVideoPath']?.toString().trim() ?? '';
                    final localImagePath = post['localImagePath']?.toString().trim() ?? '';

                    if (idStr.isEmpty && localVideoPath.isEmpty && localImagePath.isEmpty) {
                      debugPrint("[REEL DELETE ERROR] Missing reelId for selected Reel");
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Cannot delete Reel: Missing ID')),
                      );
                      return;
                    }

                    debugPrint("================ REEL DELETE ================");
                    debugPrint("[SELECTED REEL ID] : $idStr");
                    debugPrint("[OWNER UID]        : ${post['uid'] ?? post['userId'] ?? FirebaseAuth.instance.currentUser?.uid}");
                    debugPrint("[REEL URL]         : $videoUrl");
                    debugPrint("[DELETE REQUEST]   : ${ApiConfig.baseUrl}/user/reels/$idStr");

                    // 1. Send API DELETE requests to all backend endpoints
                    if (idStr.isNotEmpty) {
                      try {
                        final prefs = await SharedPreferences.getInstance();
                        final token = prefs.getString('auth_token') ?? prefs.getString('jwtToken');
                        final headers = {
                          if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
                        };

                        final List<String> deleteUrls = [
                          '${ApiConfig.baseUrl}/user/reels/$idStr',
                          '${ApiConfig.baseUrl}/reels/$idStr',
                          '${ApiConfig.baseUrl}/user/delete-reel/$idStr',
                          '${ApiConfig.baseUrl}/auth/reels/$idStr',
                        ];
                        for (final url in deleteUrls) {
                          http.delete(Uri.parse(url), headers: headers).catchError((_) => http.Response('', 500));
                        }
                      } catch (e) {
                        debugPrint("API delete error: $e");
                      }
                    }

                    // 2. Global notification broadcast to update all open screens instantly
                    HomeScreen.globalDeletedPostNotifier.value = idStr;

                    if (onDeleteCallback != null) {
                      onDeleteCallback();
                    }

                    // 3. Remove from SharedPreferences local cache matching all identifiers
                    try {
                      final prefs = await SharedPreferences.getInstance();

                      // Add all possible unique IDs & paths to deleted IDs list
                      final rawDeleted = prefs.getStringList('deleted_reel_ids') ?? [];
                      final deletedIds = rawDeleted.where((k) => !k.startsWith('http') && !k.startsWith('/') && !k.startsWith('file:') && !k.contains('\\') && !k.contains('/') && !isGenericMediaUrl(k)).toList();
                      void addDeletedKey(String? k) {
                        final s = k?.toString().trim() ?? '';
                        if (s.isNotEmpty && !s.startsWith('http') && !s.startsWith('/') && !s.startsWith('file:') && !s.contains('\\') && !s.contains('/') && !isGenericMediaUrl(s) && !deletedIds.contains(s)) {
                          deletedIds.add(s);
                        }
                      }
                      addDeletedKey(idStr);
                      addDeletedKey(post['id']?.toString());
                      addDeletedKey(post['serverId']?.toString());
                      addDeletedKey(post['feedItemId']?.toString());
                      await prefs.setStringList('deleted_reel_ids', deletedIds);

                      bool isThisTarget(Map<String, dynamic> item) {
                        if (isSameReelPost(item, post)) return true;
                        final itemId = item['id']?.toString().trim();
                        if (idStr.isNotEmpty && itemId != null && itemId == idStr) return true;
                        final sId = item['serverId']?.toString().trim();
                        if (idStr.isNotEmpty && sId != null && sId == idStr) return true;
                        final fId = item['feedItemId']?.toString().trim();
                        if (idStr.isNotEmpty && fId != null && fId == idStr) return true;
                        if (localVideoPath.isNotEmpty && item['localVideoPath']?.toString().trim() == localVideoPath) return true;
                        if (localImagePath.isNotEmpty && item['localImagePath']?.toString().trim() == localImagePath) return true;
                        if (videoUrl.isNotEmpty && item['videoUrl']?.toString().trim() == videoUrl) return true;
                        return false;
                      }

                      // Clean local_shared_reels
                      final localReelsStrings = prefs.getStringList('local_shared_reels') ?? [];
                      final updatedLocal = localReelsStrings.where((str) {
                        try {
                          final decoded = jsonDecode(str);
                          return !isThisTarget(decoded is Map ? Map<String, dynamic>.from(decoded) : {});
                        } catch (_) {
                          return true;
                        }
                      }).toList();
                      await prefs.setStringList('local_shared_reels', updatedLocal);

                      // Clean cached_reels_json
                      final cachedReels = prefs.getString('cached_reels_json');
                      if (cachedReels != null && cachedReels.isNotEmpty) {
                        final List<dynamic> decoded = jsonDecode(cachedReels);
                        final filtered = decoded.where((item) => !isThisTarget(Map<String, dynamic>.from(item))).toList();
                        await prefs.setString('cached_reels_json', jsonEncode(filtered));
                      }

                      // Clean cached_home_feed_json
                      final cachedFeed = prefs.getString('cached_home_feed_json');
                      if (cachedFeed != null && cachedFeed.isNotEmpty) {
                        final List<dynamic> decoded = jsonDecode(cachedFeed);
                        final filtered = decoded.where((item) => !isThisTarget(Map<String, dynamic>.from(item))).toList();
                        await prefs.setString('cached_home_feed_json', jsonEncode(filtered));
                      }

                      // Clean saved_reels_json
                      final savedJson = prefs.getString('saved_reels_json');
                      if (savedJson != null && savedJson.isNotEmpty) {
                        try {
                          final List<dynamic> decoded = jsonDecode(savedJson);
                          final filtered = decoded.where((item) => !isThisTarget(Map<String, dynamic>.from(item))).toList();
                          await prefs.setString('saved_reels_json', jsonEncode(filtered));
                        } catch (_) {}
                      }

                      // Clean favourite_items_json
                      final favJson = prefs.getString('favourite_items_json');
                      if (favJson != null && favJson.isNotEmpty) {
                        try {
                          final List<dynamic> decoded = jsonDecode(favJson);
                          final filtered = decoded.where((item) => !isThisTarget(Map<String, dynamic>.from(item))).toList();
                          await prefs.setString('favourite_items_json', jsonEncode(filtered));
                        } catch (_) {}
                      }

                      // Clean all cached profile and brand feeds
                      final allKeys = prefs.getKeys();
                      for (final k in allKeys) {
                        if (k.startsWith('cached_profile_reels_') || k.startsWith('cached_profile_posts_') ||
                            k.startsWith('cached_brand_reels_') || k.startsWith('cached_brand_posts_')) {
                          final strVal = prefs.getString(k);
                          if (strVal != null && strVal.isNotEmpty) {
                            try {
                              final List<dynamic> dec = jsonDecode(strVal);
                              final fil = dec.where((item) => !isThisTarget(Map<String, dynamic>.from(item))).toList();
                              await prefs.setString(k, jsonEncode(fil));
                            } catch (_) {}
                          }
                        }
                      }

                      debugPrint("[LOCAL REMOVE]     : $idStr");
                      debugPrint("==============================================");
                    } catch (e) {
                      debugPrint("Error clearing post from SharedPreferences: $e");
                    }

                    // Remove cached video file from disk
                    if (videoUrl.isNotEmpty && videoUrl.startsWith('http')) {
                      try {
                        await ReelsCacheManager.instance.removeFile(videoUrl);
                      } catch (_) {}
                    }

                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Post deleted successfully'),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  },
                ),

                // Close Option
                ListTile(
                  leading: const Icon(Icons.close, color: Colors.white70),
                  title: const Text('Close', style: TextStyle(color: Colors.white70, fontSize: 15)),
                  onTap: () => Navigator.pop(ctx),
                ),
              ],
            ),
          );
        },
      );
    },
  );
}

Future<void> _togglePostSetting(
  BuildContext context,
  Map<String, dynamic> post,
  String setting,
  bool newValue,
  VoidCallback? onSettingsChanged,
) async {
  final id = post['serverId'] ?? post['id'] ?? post['feedItemId'];
  final idStr = id?.toString().trim() ?? '';
  if (idStr.isEmpty) return;

  // 1. Update in-memory post map
  if (setting == 'comments') {
    post['comments_disabled'] = newValue;
  } else if (setting == 'likes') {
    post['likes_disabled'] = newValue;
  } else if (setting == 'shares') {
    post['shares_disabled'] = newValue;
  }

  // 2. Call onSettingsChanged immediately so UI updates without waiting
  onSettingsChanged?.call();

  // 3. Show instant confirmation SnackBar
  final String label = setting == 'comments' ? 'Comments' : (setting == 'likes' ? 'Likes' : 'Sharing');
  final String action = newValue ? 'turned off (hidden)' : 'turned on (visible)';
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text('$label $action for this post'),
      behavior: SnackBarBehavior.floating,
      duration: const Duration(seconds: 2),
    ),
  );

  // 4. Update local SharedPreferences caches
  try {
    final prefs = await SharedPreferences.getInstance();

    void updateInList(String key) {
      final jsonStr = prefs.getString(key);
      if (jsonStr != null && jsonStr.isNotEmpty) {
        try {
          final List<dynamic> list = jsonDecode(jsonStr);
          for (final item in list) {
            if (item is Map) {
              final itemId = (item['id'] ?? item['serverId'] ?? item['feedItemId'])?.toString().trim();
              if (itemId == idStr || isSameFeedPost(Map<String, dynamic>.from(item), post)) {
                if (setting == 'comments') item['comments_disabled'] = newValue;
                if (setting == 'likes') item['likes_disabled'] = newValue;
                if (setting == 'shares') item['shares_disabled'] = newValue;
              }
            }
          }
          prefs.setString(key, jsonEncode(list));
        } catch (_) {}
      }
    }

    updateInList('cached_home_feed_json');
    updateInList('cached_reels_json');
    updateInList('saved_reels_json');
    updateInList('favourite_items_json');

    // Update local_shared_reels
    final localShared = prefs.getStringList('local_shared_reels') ?? [];
    final updatedLocal = localShared.map((str) {
      try {
        final decoded = jsonDecode(str);
        if (decoded is Map) {
          final itemId = (decoded['id'] ?? decoded['serverId'] ?? decoded['feedItemId'])?.toString().trim();
          if (itemId == idStr || isSameFeedPost(Map<String, dynamic>.from(decoded), post)) {
            if (setting == 'comments') decoded['comments_disabled'] = newValue;
            if (setting == 'likes') decoded['likes_disabled'] = newValue;
            if (setting == 'shares') decoded['shares_disabled'] = newValue;
            return jsonEncode(decoded);
          }
        }
      } catch (_) {}
      return str;
    }).toList();
    await prefs.setStringList('local_shared_reels', updatedLocal);

    // Update profile / brand cache feeds
    final allKeys = prefs.getKeys();
    for (final k in allKeys) {
      if (k.startsWith('cached_profile_reels_') || k.startsWith('cached_profile_posts_') ||
          k.startsWith('cached_brand_reels_') || k.startsWith('cached_brand_posts_')) {
        updateInList(k);
      }
    }

    // 5. Broadcast globally
    HomeScreen.globalPostSettingsNotifier.value = {
      'id': idStr,
      'serverId': post['serverId']?.toString(),
      'feedItemId': post['feedItemId']?.toString(),
      'videoUrl': post['videoUrl']?.toString(),
      'imageUrl': post['imageUrl']?.toString(),
      'setting': setting,
      'value': newValue,
    };

    // 6. Send API request to backend
    final token = prefs.getString('auth_token') ?? prefs.getString('jwtToken');
    final headers = {
      'Content-Type': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
    final body = jsonEncode({
      'setting': setting,
      'value': newValue,
      'serverId': post['serverId']?.toString(),
      'videoUrl': post['videoUrl']?.toString(),
      'imageUrl': post['imageUrl']?.toString(),
      'username': (post['username'] ?? post['userName'])?.toString(),
      if (setting == 'comments') 'comments_disabled': newValue,
      if (setting == 'likes') 'likes_disabled': newValue,
      if (setting == 'shares') 'shares_disabled': newValue,
    });

    final List<String> endpoints = [
      '${ApiConfig.baseUrl}/user/reels/$idStr/toggle-settings',
      '${ApiConfig.baseUrl}/reels/$idStr/toggle-settings',
    ];
    for (final ep in endpoints) {
      http.post(
        Uri.parse(ep),
        headers: headers,
        body: body,
      ).then((res) {
        debugPrint("[toggle-settings] $ep -> ${res.statusCode}");
      }).catchError((e) {
        debugPrint("[toggle-settings] $ep error: $e");
      });
    }
  } catch (e) {
    debugPrint("Error toggling post setting: $e");
  }
}
