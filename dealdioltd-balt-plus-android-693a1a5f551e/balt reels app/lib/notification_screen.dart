import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart' hide Config;
import 'package:http/http.dart' as http;
import 'package:cached_network_image/cached_network_image.dart';
import 'notification_model.dart';
import 'brand_profile_screen.dart';
import 'direct_chat_screen.dart';
import 'api_config.dart';
import 'home_screen.dart';

class NotificationScreen extends StatefulWidget {
  final String currentUsername;
  final String? currentUserPhoto;
  final List<Map<String, dynamic>> homeFeedData;

  const NotificationScreen({
    super.key,
    required this.currentUsername,
    this.currentUserPhoto,
    this.homeFeedData = const [],
  });

  @override
  State<NotificationScreen> createState() => _NotificationScreenState();
}

class _NotificationScreenState extends State<NotificationScreen> {
  List<NotificationItem> _notifications = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadNotifications();
  }

  Future<void> _loadNotifications() async {
    debugPrint("LOGCAT_DEBUG: [NotificationScreen] _loadNotifications called for username='${widget.currentUsername}'");
    final items = await NotificationStorage.getNotifications(widget.currentUsername);
    debugPrint("LOGCAT_DEBUG: [NotificationScreen] Loaded ${items.length} notifications for '${widget.currentUsername}'");
    for (final item in items) {
      debugPrint("LOGCAT_DEBUG: [NotificationScreen] -> type='${item.type}', from='${item.fromUsername}', msg='${item.message}', read=${item.isRead}");
    }
    await NotificationStorage.markAllAsRead(widget.currentUsername);
    if (mounted) {
      setState(() {
        _notifications = items;
        _isLoading = false;
      });
    }
  }

  String _timeAgo(DateTime dateTime) {
    final now = DateTime.now();
    final diff = now.difference(dateTime);
    if (diff.inSeconds < 60) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    if (diff.inDays < 30) return '${(diff.inDays / 7).floor()}w ago';
    return '${(diff.inDays / 30).floor()}mo ago';
  }

  String _getSectionTitle(DateTime dateTime) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final notifDay = DateTime(dateTime.year, dateTime.month, dateTime.day);
    final diff = today.difference(notifDay).inDays;

    if (diff <= 0) return 'Today';
    if (diff <= 7) return 'This Week';
    if (diff <= 30) return 'This Month';
    return 'Earlier';
  }

  IconData _getNotificationIcon(String type) {
    switch (type) {
      case 'follow':
        return Icons.person_add_alt_1;
      case 'like':
        return Icons.favorite;
      case 'comment':
        return Icons.comment;
      case 'reply':
        return Icons.reply;
      case 'chat_request':
      case 'chat_request_accepted':
      case 'chat_request_declined':
      case 'chat':
        return Icons.chat_bubble_rounded;
      default:
        return Icons.notifications;
    }
  }

  Color _getNotificationColor(String type) {
    switch (type) {
      case 'follow':
        return const Color(0xFF4FC3F7);
      case 'like':
        return const Color(0xFFFF4081);
      case 'comment':
        return const Color(0xFFFFB800);
      case 'reply':
        return const Color(0xFF69F0AE);
      case 'chat_request':
        return const Color(0xFFE9610B);
      case 'chat_request_accepted':
        return const Color(0xFF4CAF50);
      case 'chat_request_declined':
        return Colors.redAccent;
      default:
        return Colors.grey;
    }
  }

  void _onNotificationTap(NotificationItem item) {
    if (item.type == 'follow') {
      // Tapping a follow notification opens the user's profile or shop
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => BrandProfileScreen(
            brandName: item.fromUsername,
            brandLogo: item.fromUserPhoto,
            bio: '',
            category: '',
            phone: '',
            website: '',
            email: '',
          ),
        ),
      );
    } else if (item.type == 'chat_request' ||
               item.type == 'chat_request_accepted' ||
               item.type == 'chat_request_declined' ||
               item.type == 'chat') {
      String? initStatus;
      if (item.type == 'chat_request') {
        initStatus = 'pending';
      } else if (item.type == 'chat_request_accepted') {
        initStatus = 'accepted';
      } else if (item.type == 'chat_request_declined') {
        initStatus = 'declined';
      }
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => DirectChatScreen(
            targetUsername: item.fromUsername,
            targetUserPhoto: item.fromUserPhoto,
            targetRole: 'shopowner',
            initialRequestStatus: initStatus,
          ),
        ),
      );
    } else {
      // For like, comment, reply, or any reel notification, open the target reel
      _openReelForNotification(item);
    }
  }

  Future<void> _openReelForNotification(NotificationItem item) async {
    final reelId = item.reelId ?? '';
    final thumb = item.reelThumbnail ?? '';

    // Show loading indicator
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator(color: Color(0xFFE9610B))),
    );

    try {
      List<Map<String, dynamic>> reelsList = [];
      int targetIndex = -1;

      // 1. First search widget.homeFeedData for exact matching reel (preserves full deal overlay & Claim button)
      if (widget.homeFeedData.isNotEmpty) {
        reelsList = widget.homeFeedData.map((e) => Map<String, dynamic>.from(e)).toList();
        if (reelId.isNotEmpty) {
          for (int i = 0; i < reelsList.length; i++) {
            final r = reelsList[i];
            final id1 = r['id']?.toString() ?? '';
            final id2 = r['_id']?.toString() ?? '';
            if (id1 == reelId || id2 == reelId || (id1.isNotEmpty && reelId.contains(id1)) || (id2.isNotEmpty && reelId.contains(id2))) {
              targetIndex = i;
              debugPrint("LOGCAT_DEBUG: [_openReelForNotification] Matched reel in homeFeedData at index $i (targetId=$reelId)");
              break;
            }
          }
        }
      }

      // 2. If target reel not found in homeFeedData, fetch recipient's own published reels
      if (targetIndex == -1 && widget.currentUsername.isNotEmpty) {
        try {
          final url = '${ApiConfig.baseUrl}/user/reels?limit=50&username=${Uri.encodeComponent(widget.currentUsername)}';
          final response = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 4));
          if (response.statusCode == 200) {
            final List<dynamic> list = jsonDecode(response.body);
            final userReels = list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
            if (userReels.isNotEmpty) {
              if (reelId.isNotEmpty) {
                for (int i = 0; i < userReels.length; i++) {
                  final r = userReels[i];
                  final id1 = r['id']?.toString() ?? '';
                  final id2 = r['_id']?.toString() ?? '';
                  if (id1 == reelId || id2 == reelId || (id1.isNotEmpty && reelId.contains(id1)) || (id2.isNotEmpty && reelId.contains(id2))) {
                    targetIndex = i;
                    reelsList = userReels;
                    debugPrint("LOGCAT_DEBUG: [_openReelForNotification] Matched reel in userReels at index $i (targetId=$reelId)");
                    break;
                  }
                }
              }
              if (targetIndex == -1 && reelsList.isEmpty) {
                reelsList = userReels;
                targetIndex = 0;
              }
            }
          }
        } catch (e) {
          debugPrint("Error fetching user reels: $e");
        }
      }

      // 3. If target reel still not found, fetch all reels from server
      if (targetIndex == -1) {
        try {
          final response = await http.get(Uri.parse('${ApiConfig.baseUrl}/user/reels')).timeout(const Duration(seconds: 4));
          if (response.statusCode == 200) {
            final List<dynamic> list = jsonDecode(response.body);
            final allReels = list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
            if (allReels.isNotEmpty) {
              if (reelId.isNotEmpty) {
                for (int i = 0; i < allReels.length; i++) {
                  final r = allReels[i];
                  final id1 = r['id']?.toString() ?? '';
                  final id2 = r['_id']?.toString() ?? '';
                  if (id1 == reelId || id2 == reelId || (id1.isNotEmpty && reelId.contains(id1)) || (id2.isNotEmpty && reelId.contains(id2))) {
                    targetIndex = i;
                    reelsList = allReels;
                    debugPrint("LOGCAT_DEBUG: [_openReelForNotification] Matched reel in allReels at index $i (targetId=$reelId)");
                    break;
                  }
                }
              }
              if (targetIndex == -1 && reelsList.isEmpty) {
                reelsList = allReels;
                targetIndex = 0;
              }
            }
          }
        } catch (e) {
          debugPrint("Error fetching all reels: $e");
        }
      }

      // 4. Fallback index safety
      if (targetIndex == -1) {
        targetIndex = 0;
      }

      if (!mounted) return;
      Navigator.pop(context); // Close loading indicator

      if (reelsList.isNotEmpty) {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ProfileReelsPlayerScreen(
              reels: reelsList,
              initialIndex: targetIndex,
              autoOpenComments: item.type == 'comment' || item.type == 'reply',
            ),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Reel not found or has been deleted'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        Navigator.pop(context); // Close loading indicator
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error opening reel: $e'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.black),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Notifications',
          style: GoogleFonts.inter(
            color: Colors.black,
            fontSize: 22,
            fontWeight: FontWeight.bold,
          ),
        ),
        centerTitle: false,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: Color(0xFFE9610B)))
          : _notifications.isEmpty
              ? RefreshIndicator(
                  onRefresh: _loadNotifications,
                  color: const Color(0xFFE9610B),
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                    children: [
                      SizedBox(height: MediaQuery.of(context).size.height * 0.25),
                      Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.notifications_none_outlined, size: 80, color: Colors.grey[300]),
                            const SizedBox(height: 16),
                            Text(
                              'No notifications yet',
                              style: GoogleFonts.inter(
                                color: Colors.grey[500],
                                fontSize: 18,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'When someone follows you, likes or comments\non your reels, you\'ll see it here.',
                              textAlign: TextAlign.center,
                              style: GoogleFonts.inter(
                                color: Colors.grey[400],
                                fontSize: 14,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _loadNotifications,
                  color: const Color(0xFFE9610B),
                  child: _buildNotificationList(),
                ),
    );
  }

  Widget _buildNotificationList() {
    // Group notifications by section
    final Map<String, List<NotificationItem>> grouped = {};
    for (final item in _notifications) {
      final section = _getSectionTitle(item.timestamp);
      grouped.putIfAbsent(section, () => []);
      grouped[section]!.add(item);
    }

    // Order sections
    const sectionOrder = ['Today', 'This Week', 'This Month', 'Earlier'];
    final orderedSections = sectionOrder.where((s) => grouped.containsKey(s)).toList();

    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: orderedSections.length,
      itemBuilder: (context, sectionIndex) {
        final section = orderedSections[sectionIndex];
        final items = grouped[section]!;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Text(
                section,
                style: GoogleFonts.inter(
                  color: Colors.black,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            ...items.map((item) => _buildNotificationTile(item)),
          ],
        );
      },
    );
  }

  Widget _buildNotificationTile(NotificationItem item) {
    return InkWell(
      onTap: () => _onNotificationTap(item),
      child: Container(
        color: item.isRead ? Colors.white : const Color(0xFFFFF8F0),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Avatar with type icon overlay
            Stack(
              clipBehavior: Clip.none,
              children: [
                ClipOval(
                  child: Container(
                    width: 48,
                    height: 48,
                    color: const Color(0xFFF1F5F9),
                    child: (item.fromUserPhoto.isNotEmpty &&
                            item.fromUserPhoto.startsWith('http') &&
                            !item.fromUserPhoto.contains('photo-1568901346375'))
                        ? CachedNetworkImage(
                            imageUrl: item.fromUserPhoto,
                            fit: BoxFit.cover,
                            width: 48,
                            height: 48,
                            placeholder: (context, url) => const Center(
                              child: SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.0,
                                  color: Color(0xFFE9610B),
                                ),
                              ),
                            ),
                            errorWidget: (context, url, error) => Center(
                              child: Text(
                                item.fromUsername.trim().isNotEmpty
                                    ? item.fromUsername.trim()[0].toUpperCase()
                                    : '?',
                                style: const TextStyle(
                                  color: Color(0xFFE9610B),
                                  fontSize: 20,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          )
                        : Center(
                            child: Text(
                              item.fromUsername.trim().isNotEmpty
                                  ? item.fromUsername.trim()[0].toUpperCase()
                                  : '?',
                              style: const TextStyle(
                                color: Color(0xFFE9610B),
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                  ),
                ),
                Positioned(
                  bottom: -2,
                  right: -2,
                  child: Container(
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(
                      color: _getNotificationColor(item.type),
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 2),
                    ),
                    child: Icon(
                      _getNotificationIcon(item.type),
                      size: 10,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(width: 12),
            // Notification text
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  RichText(
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    text: TextSpan(
                      children: [
                        TextSpan(
                          text: item.fromUsername,
                          style: GoogleFonts.inter(
                            color: Colors.black,
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        TextSpan(
                          text: ' ${item.message}',
                          style: GoogleFonts.inter(
                            color: Colors.black87,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _timeAgo(item.timestamp),
                    style: GoogleFonts.inter(
                      color: Colors.grey[500],
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            // Reel thumbnail for like/comment/reply
            if (item.reelThumbnail != null && item.reelThumbnail!.isNotEmpty && item.reelThumbnail!.startsWith('http'))
              Padding(
                padding: const EdgeInsets.only(left: 8),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: CachedNetworkImage(
                    imageUrl: item.reelThumbnail!,
                    width: 44,
                    height: 44,
                    fit: BoxFit.cover,
                    placeholder: (context, url) => Container(
                      width: 44,
                      height: 44,
                      color: Colors.grey[200],
                      child: const Center(
                        child: SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 1.5, color: Color(0xFFE9610B)),
                        ),
                      ),
                    ),
                    errorWidget: (_, __, ___) => const SizedBox.shrink(),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
