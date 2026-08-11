import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart' hide Config;
import 'notification_model.dart';
import 'brand_profile_screen.dart';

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

    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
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
      default:
        return Colors.grey;
    }
  }

  void _onNotificationTap(NotificationItem item) {
    if (item.type == 'follow') {
      // Navigate to the follower's profile
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => BrandProfileScreen(
            brandName: item.fromUsername,
            brandLogo: item.fromUserPhoto,
            bio: '',
            category: '',
            phone: '',
            website: '',
          ),
        ),
      );
    }
    // For like/comment/reply, you could navigate to the reel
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
              ? Center(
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
    const sectionOrder = ['Today', 'Yesterday', 'This Week', 'This Month', 'Earlier'];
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
                CircleAvatar(
                  radius: 24,
                  backgroundColor: Colors.grey[200],
                  backgroundImage: item.fromUserPhoto.isNotEmpty && item.fromUserPhoto.startsWith('http')
                      ? NetworkImage(item.fromUserPhoto)
                      : null,
                  child: item.fromUserPhoto.isEmpty || !item.fromUserPhoto.startsWith('http')
                      ? Text(
                          item.fromUsername.isNotEmpty ? item.fromUsername[0].toUpperCase() : '?',
                          style: const TextStyle(
                            color: Color(0xFFE9610B),
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        )
                      : null,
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
                  child: Image.network(
                    item.reelThumbnail!,
                    width: 44,
                    height: 44,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
