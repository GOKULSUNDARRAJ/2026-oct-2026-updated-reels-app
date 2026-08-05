import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'dart:async';
import 'package:shared_preferences/shared_preferences.dart';
import 'api_config.dart';

class DirectChatScreen extends StatefulWidget {
  final String targetUsername;
  final String targetUserPhoto;
  final String targetRole;

  const DirectChatScreen({
    Key? key,
    required this.targetUsername,
    required this.targetUserPhoto,
    required this.targetRole,
  }) : super(key: key);

  @override
  State<DirectChatScreen> createState() => _DirectChatScreenState();
}

class _DirectChatScreenState extends State<DirectChatScreen> {
  final TextEditingController _messageController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  List<Map<String, dynamic>> _messages = [];
  bool _isLoading = true;
  String _currentUsername = 'balt.user';
  Timer? _pollingTimer;

  @override
  void initState() {
    super.initState();
    _loadCurrentUserAndFetch();
  }

  @override
  void dispose() {
    _pollingTimer?.cancel();
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadCurrentUserAndFetch() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _currentUsername = prefs.getString('userName') ?? prefs.getString('username') ?? 'balt.user';
    } catch (e) {
      debugPrint('Load current user error: $e');
    }

    await _fetchMessages();

    // Start 3-second polling for real-time messages
    _pollingTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      _fetchMessages(silent: true);
    });
  }

  Future<void> _fetchMessages({bool silent = false}) async {
    if (!silent && mounted) {
      setState(() => _isLoading = true);
    }

    try {
      final response = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/user/chat/messages?sender=$_currentUsername&receiver=${widget.targetUsername}'),
      );

      if (response.statusCode == 200) {
        final List<dynamic> decoded = jsonDecode(response.body);
        if (mounted) {
          setState(() {
            _messages = List<Map<String, dynamic>>.from(decoded);
            _isLoading = false;
          });

          // Scroll to bottom
          if (!silent) {
            _scrollToBottom();
          }
        }
      }
    } catch (e) {
      debugPrint('Fetch messages error: $e');
      if (mounted && !silent) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _sendMessage() async {
    final text = _messageController.text.trim();
    if (text.isEmpty) return;

    _messageController.clear();

    // Optimistically add message
    final tempMsg = {
      'sender_username': _currentUsername,
      'receiver_username': widget.targetUsername,
      'message_text': text,
      'created_at': DateTime.now().toIso8601String(),
    };

    if (mounted) {
      setState(() {
        _messages.add(tempMsg);
      });
      _scrollToBottom();
    }

    try {
      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/user/chat/send'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'sender': _currentUsername,
          'receiver': widget.targetUsername,
          'messageText': text,
        }),
      );

      if (response.statusCode == 200) {
        _fetchMessages(silent: true);
      }
    } catch (e) {
      debugPrint('Send message error: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF16181B),
      appBar: AppBar(
        backgroundColor: const Color(0xFF16181B),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        title: Row(
          children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: const Color(0xFFE9610B),
              backgroundImage: widget.targetUserPhoto.isNotEmpty && widget.targetUserPhoto.startsWith('http')
                  ? NetworkImage(widget.targetUserPhoto)
                  : null,
              child: widget.targetUserPhoto.isEmpty || !widget.targetUserPhoto.startsWith('http')
                  ? const Icon(Icons.person, color: Colors.white, size: 18)
                  : null,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.targetUsername,
                    style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (widget.targetRole == 'shopowner')
                    const Text(
                      '🏬 Shop Account',
                      style: TextStyle(color: Color(0xFFFFB800), fontSize: 11, fontWeight: FontWeight.bold),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          const Divider(color: Colors.white10, height: 1),

          // Message List
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: Color(0xFFE9610B)))
                : (_messages.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.chat_bubble_outline, color: Colors.white24, size: 54),
                            const SizedBox(height: 12),
                            Text(
                              'Start conversation with @${widget.targetUsername}',
                              style: const TextStyle(color: Colors.white54, fontSize: 14),
                            ),
                          ],
                        ),
                      )
                    : ListView.builder(
                        controller: _scrollController,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        itemCount: _messages.length,
                        itemBuilder: (context, index) {
                          final msg = _messages[index];
                          final isMe = msg['sender_username'] == _currentUsername;
                          final text = msg['message_text'] ?? '';

                          return Align(
                            alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
                            child: Container(
                              margin: const EdgeInsets.symmetric(vertical: 4),
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              constraints: BoxConstraints(
                                maxWidth: MediaQuery.of(context).size.width * 0.75,
                              ),
                              decoration: BoxDecoration(
                                color: isMe ? const Color(0xFFE9610B) : const Color(0xFF2C2F36),
                                borderRadius: BorderRadius.only(
                                  topLeft: const Radius.circular(16),
                                  topRight: const Radius.circular(16),
                                  bottomLeft: Radius.circular(isMe ? 16 : 4),
                                  bottomRight: Radius.circular(isMe ? 4 : 16),
                                ),
                              ),
                              child: Text(
                                text,
                                style: const TextStyle(color: Colors.white, fontSize: 15, height: 1.3),
                              ),
                            ),
                          );
                        },
                      )),
          ),

          // Input Bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            color: const Color(0xFF22252B),
            child: SafeArea(
              child: Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      decoration: BoxDecoration(
                        color: const Color(0xFF16181B),
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: Colors.white10),
                      ),
                      child: TextField(
                        controller: _messageController,
                        style: const TextStyle(color: Colors.white, fontSize: 15),
                        textCapitalization: TextCapitalization.sentences,
                        decoration: const InputDecoration(
                          hintText: 'Type a message...',
                          hintStyle: TextStyle(color: Colors.white38, fontSize: 14),
                          border: InputBorder.none,
                          contentPadding: EdgeInsets.symmetric(vertical: 10),
                        ),
                        onSubmitted: (_) => _sendMessage(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: _sendMessage,
                    child: Container(
                      width: 44,
                      height: 44,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: Color(0xFFE9610B),
                      ),
                      child: const Icon(Icons.send, color: Colors.white, size: 20),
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
}
