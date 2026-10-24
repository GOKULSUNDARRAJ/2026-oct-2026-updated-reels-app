import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../../api_config.dart';
import '../../direct_chat_screen.dart';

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
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Delete conversation?', style: TextStyle(color: Color(0xFF1A1A1A), fontWeight: FontWeight.bold, fontSize: 18)),
        content: Text(
          'This will permanently delete your chat messages with $partner.',
          style: const TextStyle(color: Color(0xFF666666), fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel', style: TextStyle(color: Color(0xFF757575), fontWeight: FontWeight.w600)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFE53935),
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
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
        widget.cachedConversationsList.removeWhere((item) => (item['username']?.toString().toLowerCase() == partner.toLowerCase()));
        _selectedPartner = null;
        _isDeleting = false;
      });

      // Update cached conversations in SharedPreferences
      if (myUsername.isNotEmpty) {
        await prefs.setString('cached_conversations_$myUsername', jsonEncode(widget.cachedConversationsList));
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

  @override
  Widget build(BuildContext context) {
    final bool isSelecting = _selectedPartner != null;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
      ),
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(
          backgroundColor: Colors.white,
          elevation: 0,
          scrolledUnderElevation: 0,
          surfaceTintColor: Colors.transparent,
          systemOverlayStyle: SystemUiOverlayStyle.dark,
          automaticallyImplyLeading: false,
          leading: isSelecting
              ? IconButton(
                  icon: const Icon(Icons.close, color: Color(0xFF1A1A1A), size: 24),
                  onPressed: () {
                    setState(() {
                      _selectedPartner = null;
                    });
                  },
                )
              : (widget.showBackButton
                  ? IconButton(
                      icon: const Icon(Icons.arrow_back, color: Color(0xFF1A1A1A), size: 24),
                      onPressed: widget.onBackPress ?? () => Navigator.pop(context),
                    )
                  : null),
          title: Text(
            isSelecting ? _selectedPartner! : 'Messages',
            style: const TextStyle(
              color: Color(0xFF1A1A1A),
              fontSize: 22,
              fontWeight: FontWeight.bold,
              letterSpacing: -0.4,
            ),
            overflow: TextOverflow.ellipsis,
          ),
          bottom: const PreferredSize(
            preferredSize: Size.fromHeight(1),
            child: Divider(height: 1, color: Color(0xFFEEEEEE)),
          ),
          actions: [
            if (isSelecting) ...[
              IconButton(
                icon: const Icon(Icons.delete_outline, color: Color(0xFFE53935), size: 26),
                tooltip: 'Delete Conversation',
                onPressed: _isDeleting ? null : () => _confirmDeleteConversation(_selectedPartner!),
              ),
              const SizedBox(width: 8),
            ],
          ],
        ),
        body: _buildChatListBody(),
      ),
    );
  }

  Widget _buildChatListBody() {
    if (!widget.isConversationsLoaded && widget.cachedConversationsList.isEmpty) {
      return const Center(child: CircularProgressIndicator(color: Color(0xFFE9610B)));
    }

    if (widget.cachedConversationsList.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFFFFF3E0),
                  border: Border.all(color: const Color(0xFFFFD1B2), width: 1.5),
                ),
                child: const Icon(
                  Icons.chat_bubble_outline_rounded,
                  color: Color(0xFFE9610B),
                  size: 38,
                ),
              ),
              const SizedBox(height: 20),
              const Text(
                'No messages yet',
                style: TextStyle(
                  color: Color(0xFF1A1A1A),
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Follow a shop and tap Message to start chatting!',
                textAlign: TextAlign.center,
                style: TextStyle(color: Color(0xFF757575), fontSize: 14),
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      color: const Color(0xFFE9610B),
      backgroundColor: Colors.white,
      onRefresh: () async {
        await widget.onRefresh();
        if (mounted) setState(() {});
      },
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(vertical: 4),
        itemCount: widget.cachedConversationsList.length,
        separatorBuilder: (_, __) => const Divider(color: Color(0xFFF2F2F7), height: 1, indent: 78),
        itemBuilder: (context, index) {
          final item = widget.cachedConversationsList[index];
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
            rawLastMsg = 'Tap to message';
          }

          final userPhoto = (item['userPhoto'] ?? item['photo'] ?? item['logo'] ?? '').toString().trim();
          final bool hasValidPhoto = userPhoto.isNotEmpty &&
              userPhoto.startsWith('http') &&
              !userPhoto.contains('photo-1568901346375');

          final isSelected = _selectedPartner != null && _selectedPartner!.toLowerCase() == partner.toLowerCase();
          final requestStatus = item['requestStatus']?.toString().toLowerCase();
          final isPending = requestStatus == 'pending';

          return Material(
            color: isSelected ? const Color(0xFFFFF3E0) : Colors.white,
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
                      initialRequestStatus: item['requestStatus']?.toString() ?? (isPending ? 'pending' : null),
                    ),
                  ),
                ).then((_) {
                  if (mounted) setState(() {});
                });
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Row(
                  children: [
                    Container(
                      width: 50,
                      height: 50,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: const Color(0xFFF2F4F7),
                        border: isSelected
                            ? Border.all(color: const Color(0xFFE9610B), width: 2.5)
                            : Border.all(color: const Color(0xFFE5E7EB), width: 1.2),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: hasValidPhoto
                          ? CachedNetworkImage(
                              imageUrl: userPhoto,
                              fit: BoxFit.cover,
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
                    const SizedBox(width: 14),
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
                                    color: const Color(0xFF1A1A1A),
                                    fontWeight: unread ? FontWeight.bold : FontWeight.w600,
                                    fontSize: 16,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (timeStr.isNotEmpty)
                                Text(
                                  timeStr,
                                  style: TextStyle(
                                    color: unread ? const Color(0xFFE9610B) : const Color(0xFF8E8E93),
                                    fontSize: 12,
                                    fontWeight: unread ? FontWeight.bold : FontWeight.normal,
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Text(
                            isPending && rawLastMsg.isEmpty ? 'Pending Acceptance' : rawLastMsg,
                            style: TextStyle(
                              color: isPending
                                  ? const Color(0xFFE65100)
                                  : (unread ? const Color(0xFF1A1A1A) : const Color(0xFF666666)),
                              fontWeight: unread ? FontWeight.w600 : FontWeight.normal,
                              fontSize: 14,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (isSelected)
                      const Icon(Icons.check_circle, color: Color(0xFFE9610B), size: 22)
                    else if (isPending)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFF3E0),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFFFB74D), width: 1),
                        ),
                        child: const Text(
                          'Pending',
                          style: TextStyle(
                            color: Color(0xFFE65100),
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      )
                    else if (unread)
                      Container(
                        width: 9,
                        height: 9,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: Color(0xFFE9610B),
                        ),
                      )
                    else
                      const Icon(Icons.chevron_right_rounded, color: Color(0xFFD1D5DB), size: 20),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
