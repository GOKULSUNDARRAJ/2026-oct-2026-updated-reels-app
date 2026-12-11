import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../../api_config.dart';
import '../../direct_chat_screen.dart';
import '../../brand_profile_screen.dart';

class ChatListTab extends StatefulWidget {
  final bool isConversationsLoaded;
  final List<Map<String, dynamic>> cachedConversationsList;
  final Future<void> Function() onRefresh;
  final bool showBackButton;
  final VoidCallback? onBackPress;

  const ChatListTab({
    super.key,
    required this.isConversationsLoaded,
    required this.cachedConversationsList,
    required this.onRefresh,
    this.showBackButton = false,
    this.onBackPress,
  });

  @override
  State<ChatListTab> createState() => _ChatListTabState();
}

class _ChatListTabState extends State<ChatListTab> {
  String? _selectedPartner;
  bool _isDeleting = false;
  bool _localLoaded = false;
  List<Map<String, dynamic>> _localConversations = [];
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _localConversations = List<Map<String, dynamic>>.from(widget.cachedConversationsList);
    _localLoaded = widget.isConversationsLoaded;
    _fetchConversationsDirectly();
  }

  @override
  void didUpdateWidget(covariant ChatListTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.cachedConversationsList.isNotEmpty || widget.isConversationsLoaded) {
      _localConversations = List<Map<String, dynamic>>.from(widget.cachedConversationsList);
      if (widget.isConversationsLoaded) {
        _localLoaded = true;
      }
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _fetchConversationsDirectly() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final myUsername = (prefs.getString('userName') ??
              prefs.getString('username') ??
              prefs.getString('userEmail')?.split('@').first ??
              '')
          .trim();

      if (myUsername.isEmpty) {
        if (mounted) {
          setState(() => _localLoaded = true);
        }
        return;
      }

      // 1. Load cached conversations immediately if available
      final cachedJson = prefs.getString('cached_conversations_$myUsername');
      if (cachedJson != null && cachedJson.isNotEmpty && _localConversations.isEmpty) {
        try {
          final List<dynamic> decoded = jsonDecode(cachedJson);
          if (mounted) {
            setState(() {
              _localConversations = decoded
                  .whereType<Map>()
                  .map((e) => Map<String, dynamic>.from(e))
                  .toList();
              _localLoaded = true;
            });
          }
        } catch (_) {}
      }

      // 2. Fetch fresh conversations from backend
      final response = await http
          .get(
            Uri.parse(
              '${ApiConfig.baseUrl}/user/chat/conversations?username=${Uri.encodeComponent(myUsername)}',
            ),
          )
          .timeout(const Duration(seconds: 6));

      if (response.statusCode == 200) {
        final List<dynamic> conversations = jsonDecode(response.body);
        conversations.sort((a, b) {
          final DateTime dtA = DateTime.tryParse(a['createdAt']?.toString() ?? '') ?? DateTime(1970);
          final DateTime dtB = DateTime.tryParse(b['createdAt']?.toString() ?? '') ?? DateTime(1970);
          return dtB.compareTo(dtA);
        });

        final parsedList = conversations
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();

        await prefs.setString('cached_conversations_$myUsername', jsonEncode(parsedList));

        if (mounted) {
          setState(() {
            _localConversations = parsedList;
            _localLoaded = true;
          });
        }
      }
    } catch (e) {
      debugPrint('Direct conversations fetch error: $e');
    } finally {
      if (mounted) {
        setState(() => _localLoaded = true);
      }
    }
  }

  String _formatChatTimestamp(String? iso) {
    if (iso == null || iso.isEmpty) return '';
    try {
      final dt = DateTime.parse(iso).toLocal();
      final now = DateTime.now();
      final diff = now.difference(dt);
      if (diff.inDays == 0) {
        final hour = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
        final minute = dt.minute.toString().padLeft(2, '0');
        final ampm = dt.hour >= 12 ? 'PM' : 'AM';
        return '$hour:$minute $ampm';
      } else if (diff.inDays == 1) {
        return 'Yesterday';
      } else if (diff.inDays < 7) {
        const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
        return days[dt.weekday - 1];
      } else {
        return '${dt.day}/${dt.month}';
      }
    } catch (_) {
      return '';
    }
  }

  Future<void> _confirmDeleteConversation(String partner) async {
    final bool? confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'Delete conversation?',
          style: TextStyle(color: Color(0xFF0F172A), fontWeight: FontWeight.bold, fontSize: 18),
        ),
        content: Text(
          'This will permanently delete your chat messages with $partner.',
          style: const TextStyle(color: Color(0xFF64748B), fontSize: 14, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text(
              'Cancel',
              style: TextStyle(color: Color(0xFF64748B), fontWeight: FontWeight.w600),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF0028),
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await _deleteConversation(partner);
    }
  }

  Future<void> _deleteConversation(String partner) async {
    setState(() => _isDeleting = true);
    try {
      final prefs = await SharedPreferences.getInstance();
      final myUsername = prefs.getString('userName') ?? prefs.getString('username') ?? '';

      // Clear SharedPreferences caches for this chat
      await prefs.remove('cached_chat_messages_${myUsername}_$partner');
      await prefs.remove('cached_chat_messages_${partner}_$myUsername');
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      await prefs.setInt('chat_cleared_timestamp_${myUsername}_$partner', nowMs);

      // Call backend clear endpoint
      await http.post(
        Uri.parse('${ApiConfig.baseUrl}/user/chat/clear'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'sender': myUsername,
          'receiver': partner,
        }),
      );

      // Remove from local list
      setState(() {
        widget.cachedConversationsList.removeWhere(
          (item) => (item['username']?.toString().toLowerCase() == partner.toLowerCase()),
        );
        _localConversations.removeWhere(
          (item) => (item['username']?.toString().toLowerCase() == partner.toLowerCase()),
        );
        _selectedPartner = null;
        _isDeleting = false;
      });

      // Update cached conversations in SharedPreferences
      if (myUsername.isNotEmpty) {
        await prefs.setString('cached_conversations_$myUsername', jsonEncode(_localConversations));
      }

      await widget.onRefresh();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Conversation with $partner deleted')),
        );
      }
    } catch (e) {
      debugPrint('Error deleting conversation: $e');
      if (mounted) {
        setState(() => _isDeleting = false);
      }
    }
  }

  List<Map<String, dynamic>> get _effectiveConversations {
    final source = _localConversations.isNotEmpty
        ? _localConversations
        : widget.cachedConversationsList;
    if (_searchQuery.trim().isEmpty) return source;
    final q = _searchQuery.trim().toLowerCase();
    return source.where((item) {
      final partner = (item['username'] ?? '').toString().toLowerCase();
      final lastMsg = (item['lastMessage'] ?? '').toString().toLowerCase();
      return partner.contains(q) || lastMsg.contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final bool isSelecting = _selectedPartner != null;

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,
        automaticallyImplyLeading: false,
        leading: isSelecting
            ? IconButton(
                icon: const Icon(Icons.close, color: Color(0xFF0F172A), size: 24),
                onPressed: () {
                  setState(() {
                    _selectedPartner = null;
                  });
                },
              )
            : (widget.showBackButton
                ? IconButton(
                    icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Color(0xFF0F172A), size: 20),
                    onPressed: widget.onBackPress ?? () => Navigator.pop(context),
                  )
                : null),
        title: Text(
          isSelecting ? _selectedPartner! : 'Messages',
          style: const TextStyle(
            color: Color(0xFF0F172A),
            fontSize: 22,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.3,
          ),
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (isSelecting) ...[
            IconButton(
              icon: const Icon(Icons.delete_outline_rounded, color: Color(0xFFEF0028), size: 26),
              tooltip: 'Delete Conversation',
              onPressed: _isDeleting ? null : () => _confirmDeleteConversation(_selectedPartner!),
            ),
            const SizedBox(width: 8),
          ] else ...[
            IconButton(
              icon: const Icon(Icons.refresh_rounded, color: Color(0xFF64748B), size: 22),
              tooltip: 'Refresh Messages',
              onPressed: () async {
                await _fetchConversationsDirectly();
                await widget.onRefresh();
              },
            ),
            const SizedBox(width: 4),
          ],
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(color: const Color(0xFFF1F5F9), height: 1),
        ),
      ),
      body: _buildChatListBody(),
    );
  }

  Widget _buildChatListBody() {
    final isLoaded = _localLoaded || widget.isConversationsLoaded;
    final allItems = _localConversations.isNotEmpty
        ? _localConversations
        : widget.cachedConversationsList;

    if (!isLoaded && allItems.isEmpty) {
      return const Center(
        child: CircularProgressIndicator(color: Color(0xFFEF0028)),
      );
    }

    if (allItems.isEmpty) {
      return RefreshIndicator(
        color: const Color(0xFFEF0028),
        backgroundColor: Colors.white,
        onRefresh: () async {
          await _fetchConversationsDirectly();
          await widget.onRefresh();
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
          children: [
            SizedBox(height: MediaQuery.of(context).size.height * 0.22),
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 84,
                      height: 84,
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFF0F2),
                        shape: BoxShape.circle,
                        border: Border.all(color: const Color(0xFFFFE0E6), width: 1.5),
                      ),
                      child: const Icon(
                        Icons.chat_bubble_outline_rounded,
                        size: 38,
                        color: Color(0xFFEF0028),
                      ),
                    ),
                    const SizedBox(height: 20),
                    const Text(
                      'No messages yet',
                      style: TextStyle(
                        color: Color(0xFF0F172A),
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Follow a shop and tap Message to start chatting!',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Color(0xFF64748B),
                        fontSize: 14,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }

    final displayList = _effectiveConversations;

    return Column(
      children: [
        // Search Bar
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Container(
            height: 44,
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: TextField(
              controller: _searchController,
              onChanged: (val) => setState(() => _searchQuery = val),
              style: const TextStyle(color: Color(0xFF0F172A), fontSize: 14),
              decoration: InputDecoration(
                hintText: 'Search messages...',
                hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 14),
                prefixIcon: const Icon(Icons.search_rounded, color: Color(0xFF94A3B8), size: 20),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear_rounded, color: Color(0xFF94A3B8), size: 18),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _searchQuery = '');
                        },
                      )
                    : null,
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(vertical: 11),
              ),
            ),
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            color: const Color(0xFFEF0028),
            backgroundColor: Colors.white,
            onRefresh: () async {
              await _fetchConversationsDirectly();
              await widget.onRefresh();
              if (mounted) setState(() {});
            },
            child: displayList.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                    children: const [
                      SizedBox(height: 100),
                      Center(
                        child: Text(
                          'No matching conversations found',
                          style: TextStyle(color: Color(0xFF64748B), fontSize: 14),
                        ),
                      ),
                    ],
                  )
                : ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    itemCount: displayList.length,
                    separatorBuilder: (_, __) => const Divider(
                      color: Color(0xFFF1F5F9),
                      height: 1,
                      indent: 80,
                      endIndent: 16,
                    ),
                    itemBuilder: (context, index) {
                      final item = displayList[index];
                      final partner = item['username']?.toString() ?? 'Shop';
                      String rawLastMsg = item['lastMessage']?.toString() ?? '';
                      final unread = item['unread'] == true;
                      final String timeStr = _formatChatTimestamp(item['createdAt']?.toString());

                      // Clean display subtitle if last message was an activity notification tag
                      if (rawLastMsg.contains('Liked') ||
                          rawLastMsg.contains('liked') ||
                          rawLastMsg.contains('Commented') ||
                          rawLastMsg.contains('commented') ||
                          rawLastMsg.contains('following') ||
                          rawLastMsg.contains('Replied') ||
                          rawLastMsg.contains('❤️') ||
                          rawLastMsg.contains('💬') ||
                          rawLastMsg.contains('↩️') ||
                          rawLastMsg.contains('👤') ||
                          rawLastMsg.contains('[reelId:')) {
                        rawLastMsg = 'Tap to view message';
                      }

                      final userPhoto = (item['userPhoto'] ?? item['photo'] ?? item['logo'] ?? '').toString().trim();
                      final bool hasValidPhoto = userPhoto.isNotEmpty &&
                          userPhoto.startsWith('http') &&
                          !userPhoto.contains('photo-1568901346375');

                      final isSelected = _selectedPartner != null &&
                          _selectedPartner!.toLowerCase() == partner.toLowerCase();
                      final requestStatus = item['requestStatus']?.toString().toLowerCase();
                      final isPending = requestStatus == 'pending';

                      return Material(
                        color: isSelected
                            ? const Color(0xFFFFF0F2)
                            : (unread ? const Color(0xFFFFFBF7) : Colors.white),
                        child: InkWell(
                          onLongPress: () {
                            setState(() {
                              _selectedPartner = partner;
                            });
                          },
                          onTap: () {
                            if (_selectedPartner != null) {
                              setState(() {
                                if (_selectedPartner!.toLowerCase() == partner.toLowerCase()) {
                                  _selectedPartner = null;
                                } else {
                                  _selectedPartner = partner;
                                }
                              });
                              return;
                            }
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => DirectChatScreen(
                                  targetUsername: partner,
                                  targetUserPhoto: hasValidPhoto ? userPhoto : '',
                                  targetRole: item['role']?.toString() ?? 'shopowner',
                                  initialRequestStatus:
                                      item['requestStatus']?.toString() ?? (isPending ? 'pending' : null),
                                ),
                              ),
                            ).then((_) async {
                              await _fetchConversationsDirectly();
                              await widget.onRefresh();
                              if (mounted) setState(() {});
                            });
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                            child: Row(
                              children: [
                                // Avatar
                                GestureDetector(
                                  onTap: (item['role']?.toString() ?? 'shopowner') == 'shopowner'
                                      ? () {
                                          Navigator.push(
                                            context,
                                            MaterialPageRoute(
                                              builder: (_) => BrandProfileScreen(
                                                brandName: partner,
                                                brandLogo: hasValidPhoto ? userPhoto : '',
                                              ),
                                            ),
                                          );
                                        }
                                      : null,
                                  child: Stack(
                                    children: [
                                      Container(
                                        width: 52,
                                        height: 52,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: const Color(0xFFF1F5F9),
                                          border: Border.all(
                                            color: isSelected
                                                ? const Color(0xFFEF0028)
                                                : const Color(0xFFE2E8F0),
                                            width: isSelected ? 2 : 1,
                                          ),
                                        ),
                                        clipBehavior: Clip.antiAlias,
                                        child: hasValidPhoto
                                            ? CachedNetworkImage(
                                                imageUrl: userPhoto,
                                                fit: BoxFit.cover,
                                                fadeInDuration: Duration.zero,
                                                fadeOutDuration: Duration.zero,
                                                placeholder: (_, __) => Image.asset(
                                                  'assets/icons/avatar_placeholder.png',
                                                  fit: BoxFit.cover,
                                                ),
                                                errorWidget: (_, __, ___) => Image.asset(
                                                  'assets/icons/avatar_placeholder.png',
                                                  fit: BoxFit.cover,
                                                ),
                                              )
                                            : Image.asset(
                                                'assets/icons/avatar_placeholder.png',
                                                fit: BoxFit.cover,
                                              ),
                                      ),
                                      if (unread && !isSelected)
                                        Positioned(
                                          right: 0,
                                          bottom: 0,
                                          child: Container(
                                            width: 13,
                                            height: 13,
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFEF0028),
                                              shape: BoxShape.circle,
                                              border: Border.all(color: Colors.white, width: 2),
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 14),
                                // Partner Name & Last Message
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          Expanded(
                                            child: Text(
                                              partner,
                                              style: TextStyle(
                                                color: const Color(0xFF0F172A),
                                                fontWeight: unread ? FontWeight.w800 : FontWeight.w600,
                                                fontSize: 16,
                                              ),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                          if (timeStr.isNotEmpty)
                                            Text(
                                              timeStr,
                                              style: TextStyle(
                                                color: unread
                                                    ? const Color(0xFFEF0028)
                                                    : const Color(0xFF94A3B8),
                                                fontSize: 12,
                                                fontWeight:
                                                    unread ? FontWeight.w700 : FontWeight.w500,
                                              ),
                                            ),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              isPending && rawLastMsg.isEmpty
                                                  ? 'Pending Acceptance'
                                                  : (rawLastMsg.isNotEmpty
                                                      ? rawLastMsg
                                                      : 'Tap to message'),
                                              style: TextStyle(
                                                color: isPending
                                                    ? const Color(0xFFD97706)
                                                    : (unread
                                                        ? const Color(0xFF0F172A)
                                                        : const Color(0xFF64748B)),
                                                fontSize: 13.5,
                                                fontWeight:
                                                    unread ? FontWeight.w600 : FontWeight.w400,
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          if (isSelected)
                                            const Icon(
                                              Icons.check_circle_rounded,
                                              color: Color(0xFFEF0028),
                                              size: 22,
                                            )
                                          else if (isPending)
                                            Container(
                                              padding: const EdgeInsets.symmetric(
                                                horizontal: 8,
                                                vertical: 3,
                                              ),
                                              decoration: BoxDecoration(
                                                color: const Color(0xFFFEF3C7),
                                                borderRadius: BorderRadius.circular(10),
                                                border: Border.all(
                                                  color: const Color(0xFFF59E0B).withOpacity(0.5),
                                                ),
                                              ),
                                              child: const Text(
                                                'Pending',
                                                style: TextStyle(
                                                  color: Color(0xFFD97706),
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            )
                                          else if (unread)
                                            Container(
                                              width: 9,
                                              height: 9,
                                              decoration: const BoxDecoration(
                                                shape: BoxShape.circle,
                                                color: Color(0xFFEF0028),
                                              ),
                                            )
                                          else
                                            const Icon(
                                              Icons.chevron_right_rounded,
                                              color: Color(0xFFCBD5E1),
                                              size: 20,
                                            ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ),
      ],
    );
  }
}
