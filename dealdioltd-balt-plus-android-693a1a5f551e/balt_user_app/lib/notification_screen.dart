import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:cached_network_image/cached_network_image.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'notification_model.dart';
import 'direct_chat_screen.dart';
import 'api_config.dart';
import 'home_screen.dart';
import 'mydd_auth_service.dart';
import 'screens/product_detail_screen.dart';
import 'screens/my_deals_screen.dart';
import 'theme/app_theme.dart';
import 'theme/responsive_layout.dart';

class _UnifiedNotification {
  final bool isMydd;
  final DateTime timestamp;
  final String? rawDateText;
  final NotificationItem? reelItem;
  final Map<String, dynamic>? myddItem;
  bool isRead;

  _UnifiedNotification({
    required this.isMydd,
    required this.timestamp,
    this.rawDateText,
    this.reelItem,
    this.myddItem,
    this.isRead = false,
  });
}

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

class _NotificationScreenState extends State<NotificationScreen>
    with SingleTickerProviderStateMixin {
  static const String _myddNotifCacheKey = 'cached_mydd_notifications_v1';
  static const int _myddPageSize = 20;

  List<NotificationItem> _reelNotifications = [];
  List<Map<String, dynamic>> _myddNotifications = [];
  final Set<String> _locallyReadMyddIds = {};

  bool _isLoading = true;
  bool _isLoadingMoreMydd = false;
  bool _hasMoreMydd = true;
  int _myddOffset = 0;

  final ScrollController _scrollController = ScrollController();
  late final AnimationController _shimmerController;

  @override
  void initState() {
    super.initState();
    _shimmerController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat();
    _scrollController.addListener(_onScroll);
    _loadCachedThenFetch();
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _shimmerController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    if (_isLoadingMoreMydd || !_hasMoreMydd || _isLoading) return;
    final pos = _scrollController.position;
    if (pos.pixels >= pos.maxScrollExtent - 220) {
      _loadMoreMyddNotifications();
    }
  }

  Future<void> _loadCachedThenFetch() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final cachedMyddStr = prefs.getString(_myddNotifCacheKey);
      if (cachedMyddStr != null && cachedMyddStr.isNotEmpty) {
        final decoded = jsonDecode(cachedMyddStr);
        if (decoded is List && decoded.isNotEmpty && mounted) {
          setState(() {
            _myddNotifications = decoded
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList();
          });
        }
      }
    } catch (_) {}
    await _loadNotifications();
  }

  Future<void> _loadNotifications() async {
    debugPrint(
      "LOGCAT_DEBUG: [NotificationScreen] _loadNotifications called for username='${widget.currentUsername}'",
    );
    _myddOffset = 0;
    _hasMoreMydd = true;

    try {
      final results = await Future.wait<dynamic>([
        NotificationStorage.getNotifications(widget.currentUsername),
        MyDDAuthService.fetchNotifications(
          offset: 0,
          count: _myddPageSize,
        ),
      ]);

      final reelItems = results[0] as List<NotificationItem>;
      final myddItems = results[1] as List<Map<String, dynamic>>;

      debugPrint(
        "LOGCAT_DEBUG: [NotificationScreen] Loaded ${reelItems.length} Reels & ${myddItems.length} MyDD notifications",
      );

      NotificationStorage.markAllAsRead(widget.currentUsername);

      if (myddItems.isNotEmpty) {
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(_myddNotifCacheKey, jsonEncode(myddItems));
        } catch (_) {}
      }

      if (mounted) {
        setState(() {
          _reelNotifications = reelItems;
          if (myddItems.isNotEmpty || _myddNotifications.isEmpty) {
            _myddNotifications = myddItems;
          }
          _hasMoreMydd = myddItems.length >= _myddPageSize;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint("LOGCAT_DEBUG: [NotificationScreen] Load error: $e");
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _loadMoreMyddNotifications() async {
    if (_isLoadingMoreMydd || !_hasMoreMydd) return;
    setState(() => _isLoadingMoreMydd = true);

    try {
      final nextOffset = _myddOffset + 1;
      final more = await MyDDAuthService.fetchNotifications(
        offset: nextOffset,
        count: _myddPageSize,
      );

      if (!mounted) return;
      if (more.isEmpty) {
        setState(() {
          _hasMoreMydd = false;
          _isLoadingMoreMydd = false;
        });
        return;
      }

      final existingIds = _myddNotifications
          .map((e) => (e['notificationId'] ?? '').toString())
          .where((id) => id.isNotEmpty)
          .toSet();
      final fresh = more.where((e) {
        final id = (e['notificationId'] ?? '').toString();
        return id.isEmpty || !existingIds.contains(id);
      }).toList();

      setState(() {
        _myddOffset = nextOffset;
        _myddNotifications = [..._myddNotifications, ...fresh];
        _hasMoreMydd = more.length >= _myddPageSize && fresh.isNotEmpty;
        _isLoadingMoreMydd = false;
      });
    } catch (e) {
      debugPrint("LOGCAT_DEBUG: [NotificationScreen] Load more MyDD error: $e");
      if (mounted) {
        setState(() => _isLoadingMoreMydd = false);
      }
    }
  }

  /// Parse SPAR / MyDD `notificationCreatedDate` formats (mirrors NotificationListAdapter.kt)
  DateTime _parseMyddDate(dynamic raw) {
    final s = (raw ?? '').toString().trim();
    if (s.isEmpty) return DateTime.now();

    // 1. Standard ISO / MySQL "yyyy-MM-dd HH:mm:ss"
    final isoCandidate = s.contains(' ') && !s.contains('T') ? s.replaceFirst(' ', 'T') : s;
    final direct = DateTime.tryParse(isoCandidate);
    if (direct != null) return direct.isUtc ? direct.toLocal() : direct;

    // 2. "dd-MM-yyyy HH:mm:ss" or "dd/MM/yyyy HH:mm:ss"
    final dmyMatch = RegExp(
      r'^(\d{1,2})[-/](\d{1,2})[-/](\d{4})(?:[ T](\d{1,2}):(\d{2})(?::(\d{2}))?)?$',
    ).firstMatch(s);
    if (dmyMatch != null) {
      final day = int.tryParse(dmyMatch.group(1) ?? '') ?? 1;
      final month = int.tryParse(dmyMatch.group(2) ?? '') ?? 1;
      final year = int.tryParse(dmyMatch.group(3) ?? '') ?? DateTime.now().year;
      final hour = int.tryParse(dmyMatch.group(4) ?? '0') ?? 0;
      final minute = int.tryParse(dmyMatch.group(5) ?? '0') ?? 0;
      final second = int.tryParse(dmyMatch.group(6) ?? '0') ?? 0;
      return DateTime(year, month, day, hour, minute, second);
    }

    // 3. Unix epoch seconds or milliseconds
    final ts = int.tryParse(s);
    if (ts != null) {
      final millis = ts < 10000000000 ? ts * 1000 : ts;
      return DateTime.fromMillisecondsSinceEpoch(millis);
    }

    return DateTime.now();
  }

  List<_UnifiedNotification> _getVisibleNotifications() {
    final List<_UnifiedNotification> merged = [];

    for (final r in _reelNotifications) {
      merged.add(
        _UnifiedNotification(
          isMydd: false,
          timestamp: r.timestamp,
          reelItem: r,
          isRead: r.isRead,
        ),
      );
    }

    for (final m in _myddNotifications) {
      final rawDate = (m['notificationCreatedDate'] ?? m['createdDate'] ?? '').toString().trim();
      final idStr = (m['notificationId'] ?? '').toString().trim();
      final statusVal = int.tryParse((m['notificationStatus'] ?? '1').toString()) ?? 1;
      // In SPAR/MyDD, notificationStatus == 0 means unread, 1 means read
      final bool isRead = statusVal != 0 || _locallyReadMyddIds.contains(idStr);
      merged.add(
        _UnifiedNotification(
          isMydd: true,
          timestamp: _parseMyddDate(rawDate),
          rawDateText: rawDate.isNotEmpty ? rawDate : null,
          myddItem: m,
          isRead: isRead,
        ),
      );
    }

    // Mingle Reels and MyDD Points notifications strictly newest-first by timestamp
    merged.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return merged;
  }

  String _timeAgo(DateTime dateTime) {
    final now = DateTime.now();
    final diff = now.difference(dateTime);
    if (diff.isNegative || diff.inSeconds < 60) return 'Just now';
    if (diff.inMinutes < 60) {
      return diff.inMinutes == 1 ? '1 min ago' : '${diff.inMinutes} mins ago';
    }
    if (diff.inHours < 24) {
      return diff.inHours == 1 ? '1 hr ago' : '${diff.inHours} hrs ago';
    }
    if (diff.inDays < 7) {
      return diff.inDays == 1 ? '1 day ago' : '${diff.inDays} days ago';
    }
    final weeks = (diff.inDays / 7).floor();
    if (weeks < 4) return weeks == 1 ? '1 week ago' : '$weeks weeks ago';
    final months = (diff.inDays / 30).floor();
    if (months < 12) return months == 1 ? '1 month ago' : '$months months ago';
    final years = (diff.inDays / 365).floor();
    return years == 1 ? '1 year ago' : '$years years ago';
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
        return const Color(0xFFEF0028);
      case 'chat_request_accepted':
        return const Color(0xFF4CAF50);
      case 'chat_request_declined':
        return Colors.redAccent;
      default:
        return Colors.grey;
    }
  }

  void _onReelNotificationTap(NotificationItem item) {
    if (item.type == 'follow') {
      return;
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
      _openReelForNotification(item);
    }
  }

  Future<void> _onMyddNotificationTap(Map<String, dynamic> notif) async {
    final notifId = (notif['notificationId'] ?? '').toString().trim();
    final notiType = int.tryParse((notif['notificationType'] ?? '0').toString()) ?? 0;
    final memberId = (notif['notificationMemberId'] ?? '').toString().trim();
    final agentId = (notif['notificationAgentId'] ?? '').toString().trim();
    final webUrl = (notif['webPageURL'] ?? '').toString().trim();
    final storeName = _resolveStoreName(notif);

    // Mark read on server & locally (mirrors NotificationFragment.updateNotificationDetails)
    if (notifId.isNotEmpty) {
      if (mounted) {
        setState(() {
          _locallyReadMyddIds.add(notifId);
          notif['notificationStatus'] = 1;
        });
      }
      MyDDAuthService.markNotificationRead(notificationId: notifId);
    }

    // Type 2: Open Product / Deal Details (mirrors NotificationListAdapter.kt)
    if (notiType == 2 && memberId.isNotEmpty && memberId != '0') {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => const Center(
          child: CircularProgressIndicator(color: Color(0xFFEF0028)),
        ),
      );
      try {
        final detailRes = await MyDDAuthService.fetchProductDetails(
          productId: memberId,
          agentId: agentId,
        );
        if (!mounted) return;
        Navigator.pop(context);
        if (detailRes != null && detailRes['productDetails'] is Map<String, dynamic>) {
          final deal = Map<String, dynamic>.from(detailRes['productDetails'] as Map);
          final related = (detailRes['dealsList'] is List)
              ? (detailRes['dealsList'] as List)
                  .whereType<Map>()
                  .map((e) => Map<String, dynamic>.from(e))
                  .toList()
              : <Map<String, dynamic>>[];
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => ProductDetailScreen(
                deal: deal,
                allDeals: related,
                shopName: storeName,
                shopId: agentId.isNotEmpty ? agentId : null,
              ),
            ),
          );
          return;
        }
      } catch (e) {
        debugPrint("LOGCAT_DEBUG: [_onMyddNotificationTap] Product detail error: $e");
        if (mounted) Navigator.pop(context);
      }
      if (mounted) _showMyddNotificationDetailSheet(notif);
      return;
    }

    // Type 3 or 5: Open My Deals
    if (notiType == 3 || notiType == 5) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => const MyDealsScreen(),
        ),
      );
      return;
    }

    // Type 6: Open external Web URL
    if (notiType == 6 && webUrl.isNotEmpty) {
      final uri = Uri.tryParse(webUrl.startsWith('http') ? webUrl : 'https://$webUrl');
      if (uri != null && await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
        return;
      }
    }

    // Default / fallback: Show full notification detail modal
    if (mounted) {
      _showMyddNotificationDetailSheet(notif);
    }
  }

  void _showMyddNotificationDetailSheet(Map<String, dynamic> notif) {
    final title = (notif['notificationSubject'] ?? 'Notification').toString().trim();
    final desc = (notif['notificationDescription'] ?? '').toString().trim();
    final storeName = _resolveStoreName(notif);
    final rawDate = (notif['notificationCreatedDate'] ?? '').toString().trim();
    final timeText = _timeAgo(_parseMyddDate(rawDate));
    final webUrl = (notif['webPageURL'] ?? '').toString().trim();

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.grey[300],
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: const BoxDecoration(
                        color: Color(0xFFFFE6EA),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.notifications_active_rounded,
                        color: Color(0xFFEF0028),
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title.isNotEmpty ? title : 'Notification',
                            style: TextStyle(fontFamily: 'Inter', 
                              color: const Color(0xFF0A1123),
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '$storeName • $timeText',
                            style: TextStyle(fontFamily: 'Inter', 
                              color: const Color(0xFF6B7280),
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (desc.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text(
                    desc,
                    style: TextStyle(fontFamily: 'Inter', 
                      color: const Color(0xFF374151),
                      fontSize: 14,
                      height: 1.5,
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                Row(
                  children: [
                    if (webUrl.isNotEmpty)
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(right: 10),
                          child: ElevatedButton.icon(
                            onPressed: () async {
                              Navigator.pop(ctx);
                              final uri = Uri.tryParse(
                                webUrl.startsWith('http') ? webUrl : 'https://$webUrl',
                              );
                              if (uri != null) {
                                await launchUrl(uri, mode: LaunchMode.externalApplication);
                              }
                            },
                            icon: const Icon(Icons.open_in_new_rounded, size: 18),
                            label: const Text('Open Link'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF6A4CB6),
                              foregroundColor: Colors.white,
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(vertical: 13),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                        ),
                      ),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () => Navigator.pop(ctx),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFEF0028),
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: Text(
                          'Close',
                          style: TextStyle(fontFamily: 'Inter', fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  String _resolveStoreName(Map<String, dynamic> notif) {
    final agentName = (notif['notificationAgentName'] ?? '').toString().trim();
    if (agentName.isNotEmpty && agentName.toLowerCase() != 'null') return agentName;
    final location = (notif['notificationLocation'] ?? '').toString().trim();
    if (location.isNotEmpty && location.toLowerCase() != 'null') return location;
    return 'Store';
  }

  Future<void> _openReelForNotification(NotificationItem item) async {
    final reelId = item.reelId ?? '';

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator(color: Color(0xFFEF0028))),
    );

    try {
      List<Map<String, dynamic>> reelsList = [];
      int targetIndex = -1;

      if (widget.homeFeedData.isNotEmpty) {
        reelsList = widget.homeFeedData.map((e) => Map<String, dynamic>.from(e)).toList();
        if (reelId.isNotEmpty) {
          for (int i = 0; i < reelsList.length; i++) {
            final r = reelsList[i];
            final id1 = r['id']?.toString() ?? '';
            final id2 = r['_id']?.toString() ?? '';
            if (id1 == reelId ||
                id2 == reelId ||
                (id1.isNotEmpty && reelId.contains(id1)) ||
                (id2.isNotEmpty && reelId.contains(id2))) {
              targetIndex = i;
              break;
            }
          }
        }
      }

      if (targetIndex == -1 && widget.currentUsername.isNotEmpty) {
        try {
          final url =
              '${ApiConfig.baseUrl}/user/reels?limit=50&username=${Uri.encodeComponent(widget.currentUsername)}';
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
                  if (id1 == reelId ||
                      id2 == reelId ||
                      (id1.isNotEmpty && reelId.contains(id1)) ||
                      (id2.isNotEmpty && reelId.contains(id2))) {
                    targetIndex = i;
                    reelsList = userReels;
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

      if (targetIndex == -1) {
        try {
          final response = await http
              .get(Uri.parse('${ApiConfig.baseUrl}/user/reels'))
              .timeout(const Duration(seconds: 4));
          if (response.statusCode == 200) {
            final List<dynamic> list = jsonDecode(response.body);
            final allReels = list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
            if (allReels.isNotEmpty) {
              if (reelId.isNotEmpty) {
                for (int i = 0; i < allReels.length; i++) {
                  final r = allReels[i];
                  final id1 = r['id']?.toString() ?? '';
                  final id2 = r['_id']?.toString() ?? '';
                  if (id1 == reelId ||
                      id2 == reelId ||
                      (id1.isNotEmpty && reelId.contains(id1)) ||
                      (id2.isNotEmpty && reelId.contains(id2))) {
                    targetIndex = i;
                    reelsList = allReels;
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

      if (targetIndex == -1) {
        targetIndex = 0;
      }

      if (!mounted) return;
      Navigator.pop(context);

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
        Navigator.pop(context);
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
    final visible = _getVisibleNotifications();
    final HnfAppColors hnf = HnfAppColors.of(context);

    return Scaffold(
      backgroundColor: hnf.surfaceSubtle,
      appBar: AppBar(
        backgroundColor: hnf.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, color: HnfAppColors.of(context).border),
        ),
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: HnfAppColors.of(context).ink),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Notifications',
          style: TextStyle(
            fontFamily: kAppFontFamily,
            color: HnfAppColors.of(context).ink,
            fontSize: 21,
            fontWeight: FontWeight.w700,
          ),
        ),
        centerTitle: false,
      ),
      body: ResponsiveConstrainedBody(
        maxWidth: 720.0,
        child: _isLoading && visible.isEmpty
            ? _buildShimmerList()
            : visible.isEmpty
                ? RefreshIndicator(
                    onRefresh: _loadNotifications,
                    color: HnfAppColors.of(context).primary,
                    child: ListView(
                      physics: ResponsiveLayout.scrollPhysics(
                        context,
                        alwaysScrollable: true,
                      ),
                      children: [
                        SizedBox(height: MediaQuery.of(context).size.height * 0.24),
                        Center(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 32),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.notifications_none_outlined,
                                  size: 76,
                                  color: HnfAppColors.of(context).borderStrong,
                                ),
                                const SizedBox(height: 16),
                                Text(
                                  'No notifications yet',
                                  style: TextStyle(
                                    fontFamily: kAppFontFamily,
                                    color: HnfAppColors.of(context).inkSecondary,
                                    fontSize: 17,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'New activity, offers, and alerts will appear here.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontFamily: kAppFontFamily,
                                    color: HnfAppColors.of(context).inkMuted,
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w400,
                                    height: 1.4,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                : RefreshIndicator(
                    onRefresh: _loadNotifications,
                    color: HnfAppColors.of(context).primary,
                    child: _buildNotificationList(visible),
                  ),
      ),
    );
  }

  Widget _buildShimmerList() {
    return AnimatedBuilder(
      animation: _shimmerController,
      builder: (context, _) {
        final double slide = _shimmerController.value * 2 - 1;
        return ListView.builder(
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
          itemCount: 6,
          itemBuilder: (_, __) {
            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE5E7EB)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      _shimmerBox(32, 32, 99, slide),
                      const SizedBox(width: 10),
                      Expanded(child: _shimmerBox(double.infinity, 15, 6, slide)),
                    ],
                  ),
                  const SizedBox(height: 10),
                  _shimmerBox(double.infinity, 12, 6, slide),
                  const SizedBox(height: 6),
                  _shimmerBox(210, 12, 6, slide),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _shimmerBox(130, 12, 6, slide),
                      _shimmerBox(60, 12, 6, slide),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _shimmerBox(double width, double height, double radius, double slide) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        gradient: LinearGradient(
          begin: Alignment(-1.0 + slide, 0),
          end: Alignment(1.0 + slide, 0),
          colors: const [
            Color(0xFFECEFF3),
            Color(0xFFF8F9FB),
            Color(0xFFECEFF3),
          ],
        ),
      ),
    );
  }

  Widget _buildNotificationList(List<_UnifiedNotification> notifications) {
    final Map<String, List<_UnifiedNotification>> grouped = {};
    for (final item in notifications) {
      final section = _getSectionTitle(item.timestamp);
      grouped.putIfAbsent(section, () => []);
      grouped[section]!.add(item);
    }

    const sectionOrder = ['Today', 'This Week', 'This Month', 'Earlier'];
    final orderedSections = sectionOrder.where((s) => grouped.containsKey(s)).toList();

    return ListView.builder(
      controller: _scrollController,
      physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
      padding: const EdgeInsets.only(top: 6, bottom: 24),
      itemCount: orderedSections.length + (_isLoadingMoreMydd ? 1 : 0),
      itemBuilder: (context, sectionIndex) {
        if (sectionIndex >= orderedSections.length) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Center(
              child: SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(
                  strokeWidth: 2.4,
                  color: Color(0xFFEF0028),
                ),
              ),
            ),
          );
        }

        final section = orderedSections[sectionIndex];
        final items = grouped[section]!;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
              child: Text(
                section,
                style: TextStyle(fontFamily: 'Inter', 
                  color: const Color(0xFF0A1123),
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            ...items.map((item) => item.isMydd
                ? _buildMyddNotificationCard(item)
                : _buildReelNotificationCard(item.reelItem!)),
          ],
        );
      },
    );
  }

  /// SPAR / MyDD Points Notification Card (references SPAR's adapnotification.xml)
  Widget _buildMyddNotificationCard(_UnifiedNotification unified) {
    final notif = unified.myddItem!;
    final title = (notif['notificationSubject'] ?? '').toString().trim();
    final description = (notif['notificationDescription'] ?? '').toString().trim();
    final storeName = _resolveStoreName(notif);
    final timeLabel = _timeAgo(unified.timestamp);
    final bool isUnread = !unified.isRead;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
      child: Material(
        color: isUnread ? const Color(0xFFFFFBF7) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => _onMyddNotificationTap(notif),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isUnread ? const Color(0xFFFFB3C0) : const Color(0xFFE5E7EB),
                width: 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Row: Bell Icon + Subject
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 30,
                      height: 30,
                      margin: const EdgeInsets.only(top: 1),
                      decoration: const BoxDecoration(
                        color: Color(0xFFFEE2E2),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.notifications_active_rounded,
                        size: 16,
                        color: Color(0xFFEF4444),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        title.isNotEmpty ? title : 'Notification',
                        style: TextStyle(fontFamily: 'Inter', 
                          color: const Color(0xFF0A1123),
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          height: 1.25,
                        ),
                      ),
                    ),
                  ],
                ),

                // Description
                if (description.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    description,
                    style: TextStyle(fontFamily: 'Inter', 
                      color: const Color(0xFF4B5563),
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      height: 1.4,
                    ),
                  ),
                ],

                // Bottom Row: Storefront Icon + Store Name + Relative Time (SPAR layout)
                const SizedBox(height: 12),
                Row(
                  children: [
                    const Icon(
                      Icons.storefront_rounded,
                      size: 15,
                      color: Color(0xFF6A4CB6),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        storeName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontFamily: 'Inter', 
                          color: const Color(0xFF0A1123),
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      timeLabel,
                      style: TextStyle(fontFamily: 'Inter', 
                        color: const Color(0xFFEF0028),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Reels App Notification Card (harmonized with SPAR card style)
  Widget _buildReelNotificationCard(NotificationItem item) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
      child: Material(
        color: item.isRead ? Colors.white : const Color(0xFFFFF0F2),
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => _onReelNotificationTap(item),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: item.isRead ? const Color(0xFFE5E7EB) : const Color(0xFFFFB3C0),
                width: 1,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // Avatar with activity icon overlay
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    ClipOval(
                      child: Container(
                        width: 46,
                        height: 46,
                        color: const Color(0xFFF1F5F9),
                        child: (item.fromUserPhoto.isNotEmpty &&
                                item.fromUserPhoto.startsWith('http') &&
                                !item.fromUserPhoto.contains('photo-1568901346375'))
                            ? CachedNetworkImage(
                                imageUrl: item.fromUserPhoto,
                                fit: BoxFit.cover,
                                width: 46,
                                height: 46,
                                placeholder: (context, url) => const Center(
                                  child: SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.0,
                                      color: Color(0xFFEF0028),
                                    ),
                                  ),
                                ),
                                errorWidget: (context, url, error) => Center(
                                  child: Text(
                                    item.fromUsername.trim().isNotEmpty
                                        ? item.fromUsername.trim()[0].toUpperCase()
                                        : '?',
                                    style: const TextStyle(
                                      color: Color(0xFFEF0028),
                                      fontSize: 19,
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
                                    color: Color(0xFFEF0028),
                                    fontSize: 19,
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
                // Text content
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text.rich(
                        TextSpan(
                          style: const TextStyle(fontFamily: 'Inter'),
                          children: [
                            TextSpan(
                              text: item.fromUsername,
                              style: const TextStyle(
                                fontFamily: 'Inter',
                                color: Color(0xFF0A1123),
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            TextSpan(
                              text: ' ${item.message}',
                              style: const TextStyle(
                                fontFamily: 'Inter',
                                color: Color(0xFF374151),
                                fontSize: 13.5,
                              ),
                            ),
                          ],
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 5),
                      Text(
                        _timeAgo(item.timestamp),
                        style: TextStyle(fontFamily: 'Inter', 
                          color: const Color(0xFFEF0028),
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                // Reel thumbnail
                if (item.reelThumbnail != null &&
                    item.reelThumbnail!.isNotEmpty &&
                    item.reelThumbnail!.startsWith('http'))
                  Padding(
                    padding: const EdgeInsets.only(left: 10),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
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
                              child: CircularProgressIndicator(
                                strokeWidth: 1.5,
                                color: Color(0xFFEF0028),
                              ),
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
        ),
      ),
    );
  }
}
