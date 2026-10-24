import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'dart:async';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:image_picker/image_picker.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'api_config.dart';
import 'home_screen.dart';
import 'services/account_status_manager.dart';

class DirectChatScreen extends StatefulWidget {
  final String targetUsername;
  final String targetUserPhoto;
  final String targetRole;
  final String? initialRequestStatus;

  const DirectChatScreen({
    Key? key,
    required this.targetUsername,
    required this.targetUserPhoto,
    required this.targetRole,
    this.initialRequestStatus,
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
  Map<String, dynamic>? _replyingToMessage;
  Set<String> _activeReelIds = {};
  Set<String> _deletedReelIds = {};
  List<Map<String, dynamic>> _activeReels = [];
  bool _activeReelsFetched = false;
  String _requestStatus = 'none'; // 'none', 'pending', 'accepted', 'declined'
  bool _isRequestRequired = false;
  bool _currentUserIsShop = false;
  bool _canSend = true;
  bool _isRespondingToRequest = false;
  bool _isTargetAccountUnavailable = false;

  void _onGlobalDeletedPostInChat() {
    final delId = HomeScreen.globalDeletedPostNotifier.value;
    if (delId != null && mounted) {
      setState(() {
        _deletedReelIds.add(delId);
        _activeReelIds.remove(delId);
      });
    }
  }

  String? _extractReelId(Map<String, dynamic> msg) {
    if (msg['reelId'] != null) return msg['reelId'].toString();
    if (msg['reel_id'] != null) return msg['reel_id'].toString();
    
    final text = (msg['message_text'] ?? msg['messageText'] ?? '').toString();
    if (text.contains('/reel/')) {
      final parts = text.split('/reel/');
      if (parts.length > 1) {
        final idPart = parts.last.trim().split(RegExp(r'[\s\n\?]')).first;
        if (idPart.isNotEmpty) return idPart;
      }
    }
    return null;
  }

  bool _isReelUnavailable(Map<String, dynamic> msg) {
    if (msg['is_deleted'] == true || msg['isDeleted'] == true || msg['is_unavailable'] == true) {
      return true;
    }
    final text = (msg['message_text'] ?? msg['messageText'] ?? '').toString();
    final isReelMsg = text.contains('Reel by @') || text.contains('/reel/');
    if (!isReelMsg) return false;

    final reelId = _extractReelId(msg);
    if (reelId != null) {
      if (_deletedReelIds.contains(reelId)) {
        return true;
      }
      if (_activeReelsFetched && !_activeReelIds.contains(reelId)) {
        return true;
      }
    }
    return false;
  }

  Future<void> _verifyReelsAvailability() async {
    try {
      final response = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/user/reels'),
      ).timeout(const Duration(seconds: 5));

      if (response.statusCode == 200) {
        final List<dynamic> reels = jsonDecode(response.body);
        final Set<String> activeIds = {};
        final List<Map<String, dynamic>> activeList = [];
        for (final r in reels) {
          if (r is Map) {
            final id = r['id']?.toString();
            if (id != null && id.isNotEmpty) {
              activeIds.add(id);
              activeList.add(Map<String, dynamic>.from(r));
            }
          }
        }
        if (mounted) {
          setState(() {
            _activeReelIds = activeIds;
            _activeReels = activeList;
            _activeReelsFetched = true;
          });
        }
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setStringList('cached_active_reel_ids', activeIds.toList());
        } catch (_) {}
      }
    } catch (e) {
      debugPrint("Error verifying reels availability: $e");
    }
  }

  Future<void> _openSharedReel(Map<String, dynamic> msg) async {
    final text = (msg['message_text'] ?? msg['messageText'] ?? '').toString();
    final reelId = _extractReelId(msg);
    final String? imgUrl = msg['image_url'] ?? msg['imageUrl'];

    if (!text.contains('/reel/') && !text.contains('Reel by @')) {
      if (imgUrl != null && imgUrl.isNotEmpty) {
        _viewFullImage(imgUrl);
      }
      return;
    }

    Map<String, dynamic>? foundReel;

    // 1. Check in _activeReels
    if (reelId != null && _activeReels.isNotEmpty) {
      try {
        final match = _activeReels.firstWhere(
          (r) => r['id']?.toString() == reelId.toString(),
          orElse: () => {},
        );
        if (match.isNotEmpty) {
          foundReel = Map<String, dynamic>.from(match);
        }
      } catch (_) {}
    }

    // 2. Check local SharedPreferences caches
    if (foundReel == null && reelId != null) {
      try {
        final prefs = await SharedPreferences.getInstance();
        final localList = prefs.getStringList('local_shared_reels') ?? [];
        for (final str in localList) {
          try {
            final m = jsonDecode(str);
            if (m['id']?.toString() == reelId.toString()) {
              foundReel = Map<String, dynamic>.from(m);
              break;
            }
          } catch (_) {}
        }

        if (foundReel == null) {
          final cachedReelsJson = prefs.getString('cached_reels_json');
          if (cachedReelsJson != null && cachedReelsJson.isNotEmpty) {
            final List<dynamic> list = jsonDecode(cachedReelsJson);
            for (final r in list) {
              if (r['id']?.toString() == reelId.toString()) {
                foundReel = Map<String, dynamic>.from(r);
                break;
              }
            }
          }
        }

        if (foundReel == null) {
          final cachedFeedJson = prefs.getString('cached_home_feed_json');
          if (cachedFeedJson != null && cachedFeedJson.isNotEmpty) {
            final List<dynamic> list = jsonDecode(cachedFeedJson);
            for (final r in list) {
              if (r['id']?.toString() == reelId.toString()) {
                foundReel = Map<String, dynamic>.from(r);
                break;
              }
            }
          }
        }
      } catch (_) {}
    }

    // 3. Fallback: Fetch directly from server /user/reels
    if (foundReel == null && reelId != null) {
      try {
        final res = await http.get(Uri.parse('${ApiConfig.baseUrl}/user/reels')).timeout(const Duration(seconds: 5));
        if (res.statusCode == 200) {
          final List<dynamic> list = jsonDecode(res.body);
          for (final r in list) {
            if (r['id']?.toString() == reelId.toString()) {
              foundReel = Map<String, dynamic>.from(r);
              break;
            }
          }
        }
      } catch (_) {}
    }

    String authorName = (foundReel?['username'] ?? foundReel?['userName'] ?? msg['author_username'] ?? msg['authorUsername'] ?? msg['sender_username'] ?? widget.targetUsername).toString();
    if (text.contains('Reel by @')) {
      try {
        authorName = text.split('Reel by @').last.split(':').first.trim();
      } catch (_) {}
    }

    String cleanCaption = foundReel?['caption']?.toString() ?? text;
    if (cleanCaption.contains('Reel by @')) {
      final cParts = cleanCaption.split(':');
      if (cParts.length > 1) {
        cleanCaption = cParts.sublist(1).join(':').trim();
      }
    }
    if (cleanCaption.contains('http://') || cleanCaption.contains('https://')) {
      cleanCaption = cleanCaption.split('http')[0].trim();
    }
    if (cleanCaption.contains('||DEAL_DATA:')) {
      cleanCaption = cleanCaption.split('||DEAL_DATA:')[0].trim();
    }

    final rawVideoUrl = (foundReel?['videoUrl'] ?? foundReel?['video_url'] ?? foundReel?['video'] ?? foundReel?['mediaUrl'] ?? foundReel?['media_url'] ?? msg['video_url'] ?? msg['videoUrl'] ?? '').toString();
    final rawImageUrl = (foundReel?['imageUrl'] ?? foundReel?['image_url'] ?? foundReel?['thumbnail'] ?? foundReel?['thumbnailUrl'] ?? msg['image_url'] ?? msg['imageUrl'] ?? imgUrl ?? '').toString();
    final rawType = (foundReel?['type'] ?? foundReel?['productType'] ?? 'REEL').toString().toUpperCase();
    final isPost = rawType == 'POST' || rawType == 'PHOTO' || rawType == 'POSE';

    final effectiveVideoUrl = rawVideoUrl.isNotEmpty
        ? rawVideoUrl
        : (isPost ? null : 'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/BigBuckBunny.mp4');

    final fullReel = <String, dynamic>{
      'id': foundReel?['id']?.toString() ?? reelId ?? '1',
      'type': isPost ? 'POST' : 'REEL',
      if (effectiveVideoUrl != null) 'videoUrl': effectiveVideoUrl,
      'imageUrl': rawImageUrl.isNotEmpty ? rawImageUrl : 'https://res.cloudinary.com/ddpoints/f_auto,q_auto,w_200/product/8e84d22af5a169fc.png',
      if (foundReel?['localImagePath'] != null) 'localImagePath': foundReel!['localImagePath'],
      if (foundReel?['localVideoPath'] != null) 'localVideoPath': foundReel!['localVideoPath'],
      'username': authorName,
      'userPhoto': foundReel?['userPhoto'] ?? foundReel?['user_photo'] ?? msg['author_photo'] ?? msg['authorPhoto'] ?? '',
      'caption': cleanCaption,
      'musicName': foundReel?['musicName'] ?? foundReel?['audioTitle'] ?? 'Original Audio',
      'audioUrl': foundReel?['audioUrl'] ?? foundReel?['audioPath'],
      'audioPath': foundReel?['audioPath'] ?? foundReel?['audioUrl'],
      'audioClips': foundReel?['audioClips'],
      'videoClips': foundReel?['videoClips'],
      'likes': foundReel?['likesCount'] ?? foundReel?['likes'] ?? '0',
      'comments': foundReel?['commentsCount'] ?? foundReel?['comments'] ?? '0',
      'shares': foundReel?['sharesCount'] ?? foundReel?['shares'] ?? '0',
      'views': foundReel?['viewsCount'] ?? foundReel?['views'] ?? '1',
      'isLiked': foundReel?['isLiked'] == true,
      'comments_disabled': foundReel?['comments_disabled'] == true || foundReel?['comments_disabled'] == 1 || foundReel?['comments_disabled'] == '1' || foundReel?['comments_disabled'] == 'true',
      'likes_disabled': foundReel?['likes_disabled'] == true || foundReel?['likes_disabled'] == 1 || foundReel?['likes_disabled'] == '1' || foundReel?['likes_disabled'] == 'true',
      'shares_disabled': foundReel?['shares_disabled'] == true || foundReel?['shares_disabled'] == 1 || foundReel?['shares_disabled'] == '1' || foundReel?['shares_disabled'] == 'true',
      'location': foundReel?['location'],
      'createdAt': foundReel?['created_at'] ?? foundReel?['createdAt'] ?? msg['created_at'] ?? msg['createdAt'] ?? DateTime.now().toIso8601String(),
      'created_at': foundReel?['created_at'] ?? foundReel?['createdAt'] ?? msg['created_at'] ?? msg['createdAt'] ?? DateTime.now().toIso8601String(),
      if (foundReel?['dealTitle'] != null) 'dealTitle': foundReel!['dealTitle'],
      if (foundReel?['dealDescription'] != null) 'dealDescription': foundReel!['dealDescription'],
      if (foundReel?['dealPrice'] != null) 'dealPrice': foundReel!['dealPrice'],
    };

    if (mounted) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => ProfileReelsPlayerScreen(
            reels: [fullReel],
            initialIndex: 0,
          ),
        ),
      );
    }
  }

  String get _requestCacheKey => 'cached_chat_request_status_${_currentUsername}_${widget.targetUsername}';

  @override
  void initState() {
    super.initState();
    if (widget.initialRequestStatus != null && widget.initialRequestStatus!.isNotEmpty) {
      _requestStatus = widget.initialRequestStatus!;
      _isRequestRequired = (_requestStatus == 'pending' || _requestStatus == 'accepted' || _requestStatus == 'declined');
      if (_requestStatus == 'pending') {
        _canSend = false;
      }
    }
    HomeScreen.globalDeletedPostNotifier.addListener(_onGlobalDeletedPostInChat);
    AccountStatusManager.instance.shopStatusNotifier.addListener(_onShopStatusChangeInChat);
    _loadCurrentUserAndFetch();
  }

  @override
  void dispose() {
    HomeScreen.globalDeletedPostNotifier.removeListener(_onGlobalDeletedPostInChat);
    AccountStatusManager.instance.shopStatusNotifier.removeListener(_onShopStatusChangeInChat);
    _pollingTimer?.cancel();
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onShopStatusChangeInChat() {
    final data = AccountStatusManager.instance.shopStatusNotifier.value;
    if (data == null || !mounted) return;
    final status = (data['status'] ?? '').toString().toLowerCase().trim();
    final targetUsername = (data['username'] ?? '').toString().toLowerCase().trim();

    if (targetUsername.isNotEmpty && targetUsername == widget.targetUsername.trim().toLowerCase()) {
      if (status == 'suspended' || status == 'deactivated') {
        setState(() {
          _isTargetAccountUnavailable = true;
          _canSend = false;
        });
      } else if (status == 'active') {
        setState(() {
          _isTargetAccountUnavailable = false;
          _canSend = true;
        });
      }
    }
  }

  String get _cacheKey => 'cached_chat_messages_${_currentUsername}_${widget.targetUsername}';

  Future<void> _loadCurrentUserAndFetch() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _currentUsername = prefs.getString('userName') ?? prefs.getString('username') ?? 'balt.user';
      final myRole = (prefs.getString('role') ?? prefs.getString('userRole') ?? '').toLowerCase();
      final isMyShop = (myRole == 'shopowner');

      // 0. Load cached request status INSTANTLY on frame 0
      final cachedReqJson = prefs.getString(_requestCacheKey);
      if (cachedReqJson != null && cachedReqJson.isNotEmpty) {
        try {
          final reqMap = jsonDecode(cachedReqJson);
          _requestStatus = reqMap['status']?.toString() ?? _requestStatus;
          _isRequestRequired = reqMap['isRequestRequired'] == true;
          _currentUserIsShop = reqMap['currentUserIsShop'] ?? isMyShop;
          _canSend = reqMap['canSend'] ?? (_requestStatus == 'accepted' || isMyShop);
        } catch (_) {}
      } else {
        _currentUserIsShop = isMyShop;
        if (widget.initialRequestStatus != null && widget.initialRequestStatus!.isNotEmpty) {
          _requestStatus = widget.initialRequestStatus!;
          _isRequestRequired = true;
          if (_requestStatus == 'pending' && !_currentUserIsShop) {
            _canSend = false;
          }
        }
      }

      // 1. Load deleted reel IDs & cached active reel IDs instantly on frame 0
      final deletedList = prefs.getStringList('deleted_reel_ids') ?? [];
      _deletedReelIds = deletedList.toSet();

      final cachedActive = prefs.getStringList('cached_active_reel_ids') ?? [];
      if (cachedActive.isNotEmpty) {
        _activeReelIds = cachedActive.toSet();
        _activeReelsFetched = true;
      }

      // 2. Load cached messages from local storage INSTANTLY
      final cachedJson = prefs.getString(_cacheKey);
      final clearTimestamp = prefs.getInt('chat_cleared_timestamp_${_currentUsername}_${widget.targetUsername}') ?? 0;

      if (cachedJson != null && cachedJson.isNotEmpty) {
        List<dynamic> decoded = jsonDecode(cachedJson);
        decoded = decoded.where((msg) {
          final type = (msg['type'] ?? msg['message_type'] ?? '').toString().toLowerCase().trim();
          final txt = (msg['message_text'] ?? msg['messageText'] ?? '').toString().toLowerCase();
          final isNotif = type == 'like' ||
              type == 'comment' ||
              type == 'reply' ||
              type == 'follow' ||
              txt.contains('liked your') ||
              txt.contains('commented') ||
              txt.contains('started following') ||
              txt.contains('liked reel');
          return !isNotif;
        }).toList();

        if (clearTimestamp > 0) {
          decoded = decoded.where((msg) {
            final createdAtStr = msg['created_at'] ?? msg['createdAt'];
            if (createdAtStr == null) return false;
            final msgTime = DateTime.tryParse(createdAtStr.toString())?.millisecondsSinceEpoch ?? 0;
            return msgTime > clearTimestamp;
          }).toList();
        }

        // Fast Heuristic: If shop owner is viewing messages from customer and has never replied yet,
        // and no request status is set yet, immediately display the Acceptance Card!
        if (_currentUserIsShop && decoded.isNotEmpty && (_requestStatus == 'none' || _requestStatus.isEmpty)) {
          final hasShopReply = decoded.any((m) =>
            (m['sender_username'] ?? m['sender'])?.toString().toLowerCase() == _currentUsername.toLowerCase());
          if (!hasShopReply) {
            _requestStatus = 'pending';
            _isRequestRequired = true;
          }
        }

        if (mounted) {
          setState(() {
            _messages = List<Map<String, dynamic>>.from(decoded);
            _isLoading = false; // Zero delay! Display cached messages and request status immediately!
          });
          _scrollToBottom();
        }
      } else {
        if (mounted) {
          setState(() {
            _isLoading = false;
          });
        }
      }
    } catch (e) {
      debugPrint('Load current user error: $e');
    }

    // 3. Mark as read in background without blocking
    _markAsRead();

    // 4. Fetch request status and messages in parallel!
    await Future.wait([
      _fetchRequestStatus(),
      _fetchMessages(silent: _messages.isNotEmpty),
    ]);
    _verifyReelsAvailability();

    // Start 3-second polling for real-time messages & seen status updates
    _pollingTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      _fetchRequestStatus();
      _fetchMessages(silent: true);
      _verifyReelsAvailability();
    });
  }

  Future<void> _fetchRequestStatus() async {
    try {
      final response = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/user/chat/request/status?sender=$_currentUsername&receiver=${widget.targetUsername}'),
      ).timeout(const Duration(seconds: 4));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final status = data['status']?.toString() ?? 'none';
        final isReqRequired = data['isRequestRequired'] == true;
        final isShop = data['currentUserIsShop'] == true;
        final canSend = data['canSend'] == true;

        if (mounted) {
          setState(() {
            _requestStatus = status;
            _isRequestRequired = isReqRequired;
            _currentUserIsShop = isShop;
            _canSend = canSend;
          });
        }

        // Save to cache so next time it loads in 0ms!
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(_requestCacheKey, jsonEncode({
            'status': status,
            'isRequestRequired': isReqRequired,
            'currentUserIsShop': isShop,
            'canSend': canSend,
          }));
        } catch (_) {}
      }
    } catch (e) {
      debugPrint('Fetch request status error: $e');
    }
  }

  Future<void> _respondToRequest(String action) async {
    if (_isRespondingToRequest) return;
    setState(() => _isRespondingToRequest = true);

    try {
      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/user/chat/request/respond'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'sender': _currentUsername,
          'targetUser': widget.targetUsername,
          'action': action,
        }),
      ).timeout(const Duration(seconds: 6));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final newStatus = data['requestStatus']?.toString() ?? (action == 'accept' ? 'accepted' : 'declined');
        if (mounted) {
          setState(() {
            _requestStatus = newStatus;
            _canSend = (newStatus == 'accepted');
            _isRespondingToRequest = false;
          });

          // Save updated status to cache immediately
          try {
            final prefs = await SharedPreferences.getInstance();
            await prefs.setString(_requestCacheKey, jsonEncode({
              'status': newStatus,
              'isRequestRequired': _isRequestRequired,
              'currentUserIsShop': _currentUserIsShop,
              'canSend': _canSend,
            }));
          } catch (_) {}

          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(action == 'accept' ? 'Chat request accepted! 🎉' : 'Chat request declined.'),
              backgroundColor: action == 'accept' ? const Color(0xFF4CAF50) : Colors.redAccent,
            ),
          );
        }
      } else {
        if (mounted) setState(() => _isRespondingToRequest = false);
      }
    } catch (e) {
      debugPrint('Respond to request error: $e');
      if (mounted) setState(() => _isRespondingToRequest = false);
    }
  }

  Future<void> _markAsRead() async {
    try {
      await http.post(
        Uri.parse('${ApiConfig.baseUrl}/user/chat/read'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'sender': widget.targetUsername,
          'receiver': _currentUsername,
        }),
      ).timeout(const Duration(seconds: 4));
    } catch (e) {
      debugPrint('Mark as read error: $e');
    }
  }

  Future<void> _clearAllChatMessages() async {
    try {
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_cacheKey);
      await prefs.remove(_requestCacheKey);
      await prefs.setInt('chat_cleared_timestamp_${_currentUsername}_${widget.targetUsername}', nowMs);
      await prefs.setInt('chat_cleared_timestamp_${widget.targetUsername}_${_currentUsername}', nowMs);

      // Call backend API to delete chat thread for both sender & receiver
      await http.post(
        Uri.parse('${ApiConfig.baseUrl}/user/chat/clear'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'sender': _currentUsername,
          'receiver': widget.targetUsername,
        }),
      );

      if (mounted) {
        setState(() {
          _messages = [];
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('All chat messages deleted 🧹')),
        );
      }
    } catch (e) {
      debugPrint('Clear chat error: $e');
    }
  }

  Future<void> _fetchMessages({bool silent = false}) async {
    if (!silent && _messages.isEmpty && mounted) {
      setState(() => _isLoading = true);
    }

    try {
      await _markAsRead();

      final prefs = await SharedPreferences.getInstance();
      final clearTimestamp = prefs.getInt('chat_cleared_timestamp_${_currentUsername}_${widget.targetUsername}') ?? 0;

      final response = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/user/chat/messages?sender=$_currentUsername&receiver=${widget.targetUsername}'),
      ).timeout(const Duration(seconds: 8));

      if (response.statusCode == 200) {
        final List<dynamic> decoded = jsonDecode(response.body);
        if (mounted) {
          List<Map<String, dynamic>> newMessages = List<Map<String, dynamic>>.from(decoded);
          
          // Filter out notification events (likes, comments, follows) from the chat screen view
          newMessages = newMessages.where((msg) {
            final type = (msg['type'] ?? msg['message_type'] ?? '').toString().toLowerCase().trim();
            final txt = (msg['message_text'] ?? msg['messageText'] ?? '').toString().toLowerCase();
            final isNotif = type == 'like' ||
                type == 'comment' ||
                type == 'reply' ||
                type == 'follow' ||
                txt.contains('liked your') ||
                txt.contains('commented') ||
                txt.contains('started following') ||
                txt.contains('liked reel');
            return !isNotif;
          }).toList();

          if (clearTimestamp > 0) {
            newMessages = newMessages.where((msg) {
              final createdAtStr = msg['created_at'] ?? msg['createdAt'];
              if (createdAtStr == null) return false;
              final msgTime = DateTime.tryParse(createdAtStr.toString())?.millisecondsSinceEpoch ?? 0;
              return msgTime > clearTimestamp;
            }).toList();
          }

          // Map local_file paths, reply_image_url, and uploading states onto incoming messages
          for (final newMsg in newMessages) {
            final newUrl = newMsg['image_url'] ?? newMsg['imageUrl'];
            final newId = newMsg['id']?.toString();
            final newText = newMsg['message_text'] ?? newMsg['messageText'];
            final existing = _messages.firstWhere(
              (m) => (newId != null && m['id']?.toString() == newId) ||
                     (newUrl != null && newUrl.toString().isNotEmpty && (m['image_url'] == newUrl || m['imageUrl'] == newUrl)) ||
                     (newText != null && m['message_text'] == newText),
              orElse: () => {},
            );
            if (existing.isNotEmpty) {
              if (existing['local_file'] != null) {
                newMsg['local_file'] = existing['local_file'];
              }
              if (newMsg['reply_image_url'] == null && existing['reply_image_url'] != null) {
                newMsg['reply_image_url'] = existing['reply_image_url'];
              }
            }
          }

          // Keep any currently uploading temporary messages that haven't landed on server yet
          final uploadingMsgs = _messages.where((m) => m['is_uploading'] == true).toList();
          for (final u in uploadingMsgs) {
            if (!newMessages.any((nm) => nm['id'] == u['id'])) {
              newMessages.add(u);
            }
          }

          setState(() {
            _messages = newMessages;
            _isLoading = false;
          });

          // Save to local storage for offline / zero-loading screen opens
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(_cacheKey, jsonEncode(newMessages));

          if (!silent) {
            _scrollToBottom();
          }
        }
      }
    } catch (e) {
      debugPrint('Fetch messages error: $e');
    } finally {
      if (mounted && _messages.isNotEmpty) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          0.0,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _sendMessage() async {
    if (_isTargetAccountUnavailable) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('This shop account is currently unavailable.')),
      );
      return;
    }

    final text = _messageController.text.trim();
    if (text.isEmpty) return;

    if (_isRequestRequired && !_canSend) {
      if (_requestStatus == 'pending' && !_currentUserIsShop) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Chat request pending acceptance. You can send only one message until the shop accepts.')),
        );
        return;
      }
      if (_requestStatus == 'declined') {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('This chat request was declined.')),
        );
        return;
      }
    }

    final replyData = _replyingToMessage;
    _messageController.clear();
    setState(() {
      _replyingToMessage = null;
    });

    String fullText = text;
    String? replyImgUrl;
    if (replyData != null) {
      final replySender = (replyData['sender_username'] ?? replyData['sender'] ?? replyData['senderUsername'] ?? '').toString();
      final actualReplySender = replySender.isNotEmpty ? replySender : (replyData['isMe'] == true ? _currentUsername : widget.targetUsername);
      var replyContent = (replyData['message_text'] ?? replyData['messageText'] ?? (replyData['image_url'] != null ? 'Photo' : '')).toString();
      if (replyContent.startsWith('↪ Replying to @')) {
        final lines = replyContent.split('\n');
        replyContent = lines.length > 1 ? lines.skip(1).join('\n') : replyContent;
      }
      // Remove surrounding quotes if present
      replyImgUrl = replyData['image_url'] ?? replyData['imageUrl'] ?? replyData['videoUrl'] ?? replyData['video_url'] ?? replyData['reel_thumbnail'];
      if (replyImgUrl == null && (replyData['message_text']?.toString().contains('Reel by @') == true || replyData['message_text']?.toString().contains('/reel/') == true)) {
        // If quoted message is a Reel
        replyImgUrl = 'REEL';
      }
      fullText = '↪ Replying to @$actualReplySender: "$replyContent"\n$text';
    }

    // Optimistically add text message
    final tempMsg = {
      'sender_username': _currentUsername,
      'receiver_username': widget.targetUsername,
      'message_text': fullText,
      'reply_image_url': replyImgUrl,
      'created_at': DateTime.now().toIso8601String(),
      'is_read': false,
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
          'messageText': fullText,
          'replyImageUrl': replyImgUrl,
        }),
      );

      if (response.statusCode == 200) {
        final resData = jsonDecode(response.body);
        if (resData['requestStatus'] != null) {
          final reqSt = resData['requestStatus'].toString();
          setState(() {
            _requestStatus = reqSt;
            _isRequestRequired = true;
            if (_requestStatus == 'pending' && !_currentUserIsShop) {
              _canSend = false;
            }
          });
          try {
            final prefs = await SharedPreferences.getInstance();
            await prefs.setString(_requestCacheKey, jsonEncode({
              'status': reqSt,
              'isRequestRequired': true,
              'currentUserIsShop': _currentUserIsShop,
              'canSend': _canSend,
            }));
          } catch (_) {}
        }
        _fetchMessages(silent: true);
      } else if (response.statusCode == 403) {
        final errData = jsonDecode(response.body);
        final code = errData['code']?.toString();
        if (mounted) {
          setState(() {
            if (code == 'RECIPIENT_ACCOUNT_UNAVAILABLE' || code == 'ACCOUNT_UNAVAILABLE' || code == 'SHOP_ACCOUNT_SUSPENDED' || code == 'SHOP_ACCOUNT_DEACTIVATED') {
              _isTargetAccountUnavailable = true;
              _canSend = false;
            } else if (code == 'REQUEST_PENDING') {
              _requestStatus = 'pending';
              _canSend = false;
            } else if (code == 'REQUEST_DECLINED') {
              _requestStatus = 'declined';
              _canSend = false;
            }
            _messages.removeWhere((m) => m['message_text'] == fullText && m['id'] == null);
          });
          try {
            final prefs = await SharedPreferences.getInstance();
            await prefs.setString(_requestCacheKey, jsonEncode({
              'status': _requestStatus,
              'isRequestRequired': true,
              'currentUserIsShop': _currentUserIsShop,
              'canSend': _canSend,
            }));
          } catch (_) {}
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(errData['message']?.toString() ?? errData['error']?.toString() ?? 'Message not allowed.')),
          );
        }
      }
    } catch (e) {
      debugPrint('Send message error: $e');
    }
  }

  Future<void> _pickAndSendImage(ImageSource source) async {
    if (_isRequestRequired && !_canSend) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_requestStatus == 'pending'
              ? 'Chat request pending acceptance. Only 1 message allowed until accepted.'
              : 'Chat request was declined.'),
        ),
      );
      return;
    }

    try {
      final picker = ImagePicker();
      final XFile? file = await picker.pickImage(source: source, imageQuality: 85, maxWidth: 1280);
      if (file == null) return;

      if (!mounted) return;
      final result = await Navigator.push<Map<String, dynamic>>(
        context,
        MaterialPageRoute(
          builder: (context) => ImageCaptionPreviewScreen(
            imageFile: File(file.path),
            targetUsername: widget.targetUsername,
          ),
        ),
      );

      if (result == null) return;
      final String caption = result['caption'] ?? '';

      final bytes = await file.readAsBytes();
      final base64Img = 'data:image/jpeg;base64,${base64Encode(bytes)}';

      final tempMsgId = 'upload_${DateTime.now().millisecondsSinceEpoch}';
      final tempMsg = {
        'id': tempMsgId,
        'sender_username': _currentUsername,
        'receiver_username': widget.targetUsername,
        'message_text': caption,
        'image_url': base64Img,
        'local_file': file.path,
        'created_at': DateTime.now().toIso8601String(),
        'is_read': false,
        'is_uploading': true,
        'upload_progress': 0.0,
      };

      if (mounted) {
        setState(() {
          _messages.add(tempMsg);
        });
        _scrollToBottom();
      }

      String imageUrlToSave = base64Img;
      try {
        final timestamp = DateTime.now().millisecondsSinceEpoch;
        final storageRef = FirebaseStorage.instanceFor(bucket: ApiConfig.storageBucket).ref().child('chat_images/chat_${_currentUsername}_$timestamp.jpg');
        debugPrint("FIREBASE_STORAGE: Uploading chat image to Thirai TV Firebase Storage...");
        final uploadTask = storageRef.putFile(
          File(file.path),
          SettableMetadata(contentType: 'image/jpeg'),
        );

        uploadTask.snapshotEvents.listen((TaskSnapshot snapshot) {
          final progress = snapshot.bytesTransferred / snapshot.totalBytes;
          if (mounted) {
            setState(() {
              tempMsg['upload_progress'] = progress;
            });
          }
        });

        final snapshot = await uploadTask;
        imageUrlToSave = await snapshot.ref.getDownloadURL();
        debugPrint("FIREBASE_STORAGE: Chat image upload successful! Permanent URL: $imageUrlToSave");
      } catch (fbErr) {
        debugPrint("FIREBASE_STORAGE: Chat image upload error: $fbErr");
      }

      if (mounted) {
        setState(() {
          tempMsg['image_url'] = imageUrlToSave;
          tempMsg['is_uploading'] = false;
        });
      }

      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/user/chat/send'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'sender': _currentUsername,
          'receiver': widget.targetUsername,
          'messageText': caption.isNotEmpty ? caption : '📷 Photo',
          'imageUrl': imageUrlToSave,
        }),
      );

      if (response.statusCode == 200) {
        _fetchMessages(silent: true);
      }
    } catch (e) {
      debugPrint('Pick and send image error: $e');
    }
  }

  void _showImagePickerOptions() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => SafeArea(
        child: Wrap(
          children: [
            Center(
              child: Container(
                margin: const EdgeInsets.only(top: 10, bottom: 8),
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFE5E7EB),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            ListTile(
              leading: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF3E0),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.photo_library_outlined, color: Color(0xFFE9610B), size: 22),
              ),
              title: const Text('Choose from Gallery', style: TextStyle(color: Color(0xFF1A1A1A), fontWeight: FontWeight.w600, fontSize: 15)),
              onTap: () {
                Navigator.pop(context);
                _pickAndSendImage(ImageSource.gallery);
              },
            ),
            ListTile(
              leading: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF3E0),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.camera_alt_outlined, color: Color(0xFFE9610B), size: 22),
              ),
              title: const Text('Take a Photo', style: TextStyle(color: Color(0xFF1A1A1A), fontWeight: FontWeight.w600, fontSize: 15)),
              onTap: () {
                Navigator.pop(context);
                _pickAndSendImage(ImageSource.camera);
              },
            ),
            const SizedBox(height: 10),
          ],
        ),
      ),
    );
  }

  void _viewFullImage(String url) {
    showDialog(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(10),
        child: Stack(
          alignment: Alignment.topRight,
          children: [
            InteractiveViewer(
              child: url.startsWith('data:image')
                  ? Image.memory(base64Decode(url.split(',').last))
                  : Image.network(url, errorBuilder: (_, __, ___) => const Icon(Icons.broken_image, color: Colors.white, size: 64)),
            ),
            IconButton(
              icon: const Icon(Icons.close, color: Colors.white, size: 30),
              onPressed: () => Navigator.pop(context),
            ),
          ],
        ),
      ),
    );
  }

  String _formatMessageTime(dynamic createdAt) {
    if (createdAt == null) return '';
    try {
      final dt = DateTime.parse(createdAt.toString()).toLocal();
      final hour = dt.hour.toString().padLeft(2, '0');
      final minute = dt.minute.toString().padLeft(2, '0');
      return '$hour:$minute';
    } catch (_) {
      return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
      ),
      child: Scaffold(
        backgroundColor: const Color(0xFFF7F8FA),
        appBar: AppBar(
          backgroundColor: Colors.white,
          elevation: 0,
          scrolledUnderElevation: 0,
          surfaceTintColor: Colors.transparent,
          systemOverlayStyle: SystemUiOverlayStyle.dark,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back, color: Color(0xFF1A1A1A)),
            onPressed: () => Navigator.pop(context),
          ),
          title: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFFF2F4F7),
                  border: Border.all(color: const Color(0xFFE5E7EB), width: 1),
                ),
                clipBehavior: Clip.antiAlias,
                child: (widget.targetUserPhoto.isNotEmpty &&
                        widget.targetUserPhoto.startsWith('http') &&
                        !widget.targetUserPhoto.contains('photo-1568901346375'))
                    ? Image.network(
                        widget.targetUserPhoto,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Image.asset(
                          'assets/icons/avatar_placeholder.png',
                          fit: BoxFit.cover,
                        ),
                      )
                    : Image.asset(
                        'assets/icons/avatar_placeholder.png',
                        fit: BoxFit.cover,
                      ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.targetUsername,
                      style: const TextStyle(
                        color: Color(0xFF1A1A1A),
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (widget.targetRole == 'shopowner')
                      Container(
                        margin: const EdgeInsets.only(top: 2),
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFF3E0),
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: const Color(0xFFFFB74D), width: 0.8),
                        ),
                        child: const Text(
                          '🏬 Shop Account',
                          style: TextStyle(
                            color: Color(0xFFE65100),
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            PopupMenuButton<String>(
              icon: const Icon(Icons.more_vert, color: Color(0xFF1A1A1A)),
              color: Colors.white,
              surfaceTintColor: Colors.transparent,
              elevation: 4,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              onSelected: (value) {
                if (value == 'clear') {
                  _clearAllChatMessages();
                }
              },
              itemBuilder: (context) => [
                const PopupMenuItem(
                  value: 'clear',
                  child: Row(
                    children: [
                      Icon(Icons.delete_outline, color: Color(0xFFE53935), size: 20),
                      SizedBox(width: 10),
                      Text('Clear Chat', style: TextStyle(color: Color(0xFFE53935), fontWeight: FontWeight.bold)),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
        body: Column(
          children: [
            const Divider(color: Color(0xFFEEEEEE), height: 1),

            // Request status banner (Pending Acceptance / Request Declined)
            if (_isRequestRequired && _requestStatus == 'pending' && !_currentUserIsShop)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: const BoxDecoration(
                  color: Color(0xFFFFFBEB),
                  border: Border(bottom: BorderSide(color: Color(0xFFFDE68A))),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.access_time_rounded, color: Color(0xFFD97706), size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Pending Acceptance',
                            style: TextStyle(color: Color(0xFFD97706), fontWeight: FontWeight.bold, fontSize: 13),
                          ),
                          Text(
                            'Waiting for ${widget.targetUsername} to accept your chat request.',
                            style: const TextStyle(color: Color(0xFF92400E), fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

            if (_isRequestRequired && _requestStatus == 'declined')
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: const BoxDecoration(
                  color: Color(0xFFFEF2F2),
                  border: Border(bottom: BorderSide(color: Color(0xFFFECACA))),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.cancel_outlined, color: Color(0xFFDC2626), size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Request Declined',
                            style: TextStyle(color: Color(0xFFDC2626), fontWeight: FontWeight.bold, fontSize: 13),
                          ),
                          Text(
                            '${widget.targetUsername} declined this chat request.',
                            style: const TextStyle(color: Color(0xFF991B1B), fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

          // Message List
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: Color(0xFFE9610B)))
                : (_messages.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(20),
                              decoration: const BoxDecoration(
                                color: Color(0xFFFFF3E0),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.chat_bubble_outline_rounded, color: Color(0xFFE9610B), size: 44),
                            ),
                            const SizedBox(height: 16),
                            Text(
                              'Start conversation with @${widget.targetUsername}',
                              style: const TextStyle(color: Color(0xFF1A1A1A), fontSize: 16, fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 4),
                            const Text(
                              'Send a message to begin the chat',
                              style: TextStyle(color: Color(0xFF8E8E93), fontSize: 13),
                            ),
                          ],
                        ),
                      )
                    : ListView.builder(
                        controller: _scrollController,
                        reverse: true,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        itemCount: _messages.length,
                        itemBuilder: (context, index) {
                          final msg = _messages[_messages.length - 1 - index];
                          final isMe = msg['sender_username'] == _currentUsername;
                          final text = msg['message_text'] ?? '';
                          final String? imgUrl = msg['image_url'] ?? msg['imageUrl'];
                          final bool isRead = msg['is_read'] == true || msg['is_read'] == 1 || msg['isRead'] == true;

                          final isReelMsg = text.contains('Reel by @') || text.contains('/reel/');
                          final isReelUnavailable = isReelMsg && _isReelUnavailable(msg);
                          final isHasImage = imgUrl != null && imgUrl.isNotEmpty && !isReelUnavailable;
                          final isMediaMsg = (isReelMsg && !isReelUnavailable || isHasImage) && !text.startsWith('↪ Replying to @');
                          final isReplyMsg = text.startsWith('↪ Replying to @');
                          String headerLabel = '';
                          String quoteText = '';
                          String replyImg = '';
                          String actualMsgText = text;

                          if (isReplyMsg) {
                            final firstLine = text.split('\n').first;
                            actualMsgText = text.split('\n').skip(1).join('\n');
                            final replySender = firstLine.split('Replying to @').last.split(':').first.trim();
                            // msg['sender_username'] is the sender of this reply message
                            // replySender is the sender of the original message being replied to
                            final replyMsgAuthor = (msg['sender_username'] ?? msg['sender'] ?? '').toString().toLowerCase();

                            final isAuthorSelfReply = replySender.isNotEmpty && (replySender.toLowerCase() == replyMsgAuthor);

                             if (firstLine.contains('": "')) {
                               quoteText = firstLine.split('": "').last.replaceAll('"', '');
                             } else if (firstLine.contains(': "')) {
                               quoteText = firstLine.split(': "').last.replaceAll('"', '');
                             } else if (firstLine.contains(':')) {
                               quoteText = firstLine.split(':').skip(1).join(':').replaceAll('"', '').trim();
                             }

                             if (quoteText.contains('Reel by @')) {
                               final parts = quoteText.split(':');
                               if (parts.length > 1) {
                                 quoteText = parts.skip(1).join(':').trim();
                               }
                             }
                             replyImg = (msg['reply_image_url'] ?? msg['replyImageUrl'] ?? '').toString();
                             if (replyImg.isEmpty) {
                               final refMsg = _messages.firstWhere(
                                 (m) => (m['message_text']?.toString().contains(quoteText) == true) ||
                                        (quoteText.isNotEmpty && m['message_text']?.toString().endsWith(quoteText) == true),
                                 orElse: () => {},
                               );
                               if (refMsg.isNotEmpty) {
                                 replyImg = (refMsg['image_url'] ?? refMsg['imageUrl'] ?? refMsg['videoUrl'] ?? refMsg['video_url'] ?? '').toString();
                               }
                             }

                            if (isMe) {
                              headerLabel = isAuthorSelfReply ? 'You replied to yourself' : 'You replied';
                            } else {
                              headerLabel = isAuthorSelfReply ? 'Replied to themselves' : 'Replied to you';
                            }
                          }

                          final msgWidget = Align(
                            alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
                            child: Container(
                              margin: const EdgeInsets.symmetric(vertical: 6),
                              child: Column(
                                crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  // Header Label OUTSIDE the message bubble
                                  if (isReplyMsg && headerLabel.isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 4, right: 6, left: 6),
                                      child: Text(
                                        headerLabel,
                                        style: const TextStyle(color: Color(0xFF8E8E93), fontSize: 12, fontWeight: FontWeight.w500),
                                      ),
                                    ),
                                  // Quoted Reel/Media Card OUTSIDE / ABOVE the text bubble
                                  if (isReplyMsg && replyImg.isNotEmpty && replyImg != 'REEL')
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 6),
                                      child: GestureDetector(
                                        onTap: () {
                                          _openSharedReel({
                                            'message_text': quoteText,
                                            'image_url': replyImg,
                                            'video_url': replyImg,
                                          });
                                        },
                                        child: Container(
                                          width: 140,
                                          height: 220,
                                          clipBehavior: Clip.antiAlias,
                                          decoration: BoxDecoration(
                                            borderRadius: BorderRadius.circular(16),
                                            color: Colors.black45,
                                          ),
                                          child: Stack(
                                            alignment: Alignment.center,
                                            children: [
                                              Image.network(
                                                replyImg,
                                                width: 140,
                                                height: 220,
                                                fit: BoxFit.cover,
                                                errorBuilder: (_, __, ___) => Container(
                                                  color: Colors.black54,
                                                  child: const Center(
                                                    child: Icon(Icons.movie_creation_outlined, color: Colors.white70, size: 36),
                                                  ),
                                                ),
                                              ),
                                              Container(
                                                padding: const EdgeInsets.all(8),
                                                decoration: const BoxDecoration(
                                                  color: Colors.black45,
                                                  shape: BoxShape.circle,
                                                ),
                                                child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 28),
                                              ),
                                              Positioned(
                                                bottom: 8,
                                                left: 8,
                                                child: Container(
                                                  padding: const EdgeInsets.all(3),
                                                  decoration: const BoxDecoration(
                                                    color: Colors.black54,
                                                    shape: BoxShape.circle,
                                                  ),
                                                  child: const Icon(Icons.play_arrow, color: Colors.white, size: 12),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      if (!isMe && isReelMsg && !isReelUnavailable) ...[
                                        CircleAvatar(
                                          radius: 14,
                                          backgroundColor: const Color(0xFFE9610B),
                                          child: Text(
                                            widget.targetUsername.isNotEmpty ? widget.targetUsername[0].toUpperCase() : 'U',
                                            style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                      ],
                                      Container(
                                        padding: (isMediaMsg || isReelUnavailable) ? EdgeInsets.zero : const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                        constraints: BoxConstraints(
                                          maxWidth: MediaQuery.of(context).size.width * (isReelMsg ? (isReelUnavailable ? 0.72 : 0.60) : 0.75),
                                        ),
                                        decoration: BoxDecoration(
                                          color: (isMediaMsg || isReelUnavailable)
                                              ? Colors.transparent
                                              : (isMe ? const Color(0xFFE9610B) : Colors.white),
                                          borderRadius: BorderRadius.only(
                                            topLeft: const Radius.circular(18),
                                            topRight: const Radius.circular(18),
                                            bottomLeft: Radius.circular(isMe ? 18 : 4),
                                            bottomRight: Radius.circular(isMe ? 4 : 18),
                                          ),
                                          border: (!isMe && !isMediaMsg && !isReelUnavailable)
                                              ? Border.all(color: const Color(0xFFEAECF0), width: 1)
                                              : null,
                                          boxShadow: (!isMe && !isMediaMsg && !isReelUnavailable)
                                              ? [
                                                  BoxShadow(
                                                    color: Colors.black.withOpacity(0.04),
                                                    blurRadius: 4,
                                                    offset: const Offset(0, 1),
                                                  ),
                                                ]
                                              : null,
                                        ),
                                        child: Column(
                                          crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            // Quoted message INSIDE message bubble (for text quotes)
                                            if (isReplyMsg && (replyImg.isEmpty || replyImg == 'REEL'))
                                              Container(
                                                margin: const EdgeInsets.only(bottom: 6),
                                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                                decoration: BoxDecoration(
                                                  color: isMe ? Colors.white.withOpacity(0.2) : const Color(0xFFF2F4F7),
                                                  borderRadius: BorderRadius.circular(12),
                                                  border: isMe ? null : Border.all(color: const Color(0xFFE5E7EB)),
                                                ),
                                                child: Row(
                                                  mainAxisSize: MainAxisSize.min,
                                                  children: [
                                                    if (replyImg == 'REEL' || quoteText.contains('Reel by @')) ...[
                                                      Icon(Icons.movie_creation_outlined, color: isMe ? Colors.white70 : const Color(0xFF667085), size: 18),
                                                      const SizedBox(width: 6),
                                                    ],
                                                    Flexible(
                                                      fit: FlexFit.loose,
                                                      child: Text(
                                                        quoteText.isNotEmpty ? quoteText : 'Reel',
                                                        style: TextStyle(
                                                          color: isMe ? Colors.white : const Color(0xFF344054),
                                                          fontSize: 13,
                                                          height: 1.2,
                                                        ),
                                                        maxLines: 2,
                                                        overflow: TextOverflow.ellipsis,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),

                                            if (isReelUnavailable)
                                              GestureDetector(
                                                onTap: () {
                                                  ScaffoldMessenger.of(context).showSnackBar(
                                                    const SnackBar(
                                                      content: Text('This content is no longer available'),
                                                      behavior: SnackBarBehavior.floating,
                                                      duration: Duration(seconds: 2),
                                                    ),
                                                  );
                                                },
                                                child: Container(
                                                  margin: const EdgeInsets.only(bottom: 6),
                                                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                                                  constraints: BoxConstraints(
                                                    maxWidth: MediaQuery.of(context).size.width * 0.72,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: Colors.white,
                                                    borderRadius: BorderRadius.circular(18),
                                                    border: Border.all(color: const Color(0xFFE5E7EB), width: 1),
                                                    boxShadow: [
                                                      BoxShadow(
                                                        color: Colors.black.withOpacity(0.04),
                                                        blurRadius: 4,
                                                        offset: const Offset(0, 1),
                                                      ),
                                                    ],
                                                  ),
                                                  child: Column(
                                                    crossAxisAlignment: CrossAxisAlignment.start,
                                                    mainAxisSize: MainAxisSize.min,
                                                    children: const [
                                                      Text(
                                                        'Message unavailable',
                                                        style: TextStyle(
                                                          color: Color(0xFF1A1A1A),
                                                          fontSize: 15,
                                                          fontWeight: FontWeight.bold,
                                                        ),
                                                      ),
                                                      SizedBox(height: 6),
                                                      Text(
                                                        'This content may have been deleted by its owner or hidden by their privacy settings.',
                                                        style: TextStyle(
                                                          color: Color(0xFF667085),
                                                          fontSize: 13,
                                                          height: 1.35,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              )
                                            else if (imgUrl != null && imgUrl.isNotEmpty)
                                              GestureDetector(
                                                onTap: () => _openSharedReel(msg),
                                                child: Stack(
                                                  alignment: Alignment.center,
                                                  children: [
                                                    Container(
                                                      margin: const EdgeInsets.only(bottom: 6),
                                                      width: isReelMsg ? 190 : 240,
                                                      height: isReelMsg ? 310 : 260,
                                                      clipBehavior: Clip.antiAlias,
                                                      decoration: BoxDecoration(
                                                        borderRadius: BorderRadius.circular(18),
                                                      ),
                                                      child: Builder(
                                                        builder: (context) {
                                                          final displayUrl = (imgUrl != null && imgUrl.isNotEmpty)
                                                              ? imgUrl
                                                              : (msg['videoUrl']?.toString() ?? '');

                                                          if (msg['local_file'] != null && File(msg['local_file']).existsSync()) {
                                                            return Image.file(
                                                              File(msg['local_file']),
                                                              fit: BoxFit.cover,
                                                              width: isReelMsg ? 190 : 240,
                                                              height: isReelMsg ? 310 : 260,
                                                            );
                                                          }

                                                          if (displayUrl.startsWith('data:image')) {
                                                            return Image.memory(
                                                              base64Decode(displayUrl.split(',').last),
                                                              fit: BoxFit.cover,
                                                              width: isReelMsg ? 190 : 240,
                                                              height: isReelMsg ? 310 : 260,
                                                            );
                                                          }

                                                          if (displayUrl.endsWith('.mp4') || displayUrl.contains('.mp4?')) {
                                                            return Container(
                                                              color: Colors.black87,
                                                              child: const Center(
                                                                child: Icon(Icons.movie_creation_outlined, color: Colors.white70, size: 48),
                                                              ),
                                                            );
                                                          }

                                                          return Image.network(
                                                            displayUrl,
                                                            fit: BoxFit.cover,
                                                            width: isReelMsg ? 190 : 240,
                                                            height: isReelMsg ? 310 : 260,
                                                            gaplessPlayback: true,
                                                            errorBuilder: (_, __, ___) => Container(
                                                              color: Colors.black87,
                                                              child: const Center(
                                                                child: Icon(Icons.movie_creation_outlined, color: Colors.white70, size: 48),
                                                              ),
                                                            ),
                                                          );
                                                        },
                                                      ),
                                                    ),
                                                    // Top Header overlay with Username (Instagram Reel style)
                                                    if (text.contains('Reel by @'))
                                                      Positioned(
                                                        top: 8,
                                                        left: 8,
                                                        right: 8,
                                                        child: Row(
                                                          children: [
                                                            CircleAvatar(
                                                              radius: 12,
                                                              backgroundColor: const Color(0xFFE9610B),
                                                              child: Text(
                                                                text.split('Reel by @').last.split(':').first[0].toUpperCase(),
                                                                style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                                                              ),
                                                            ),
                                                            const SizedBox(width: 6),
                                                            Expanded(
                                                              child: Text(
                                                                text.split('Reel by @').last.split(':').first,
                                                                style: const TextStyle(
                                                                  color: Colors.white,
                                                                  fontSize: 12,
                                                                  fontWeight: FontWeight.bold,
                                                                  shadows: [Shadow(color: Colors.black54, blurRadius: 4)],
                                                                ),
                                                                maxLines: 1,
                                                                overflow: TextOverflow.ellipsis,
                                                              ),
                                                            ),
                                                          ],
                                                        ),
                                                      ),

                                                    // Center Play Button Icon Overlay for Reel
                                                    if (text.contains('/reel/') || text.contains('Reel by @'))
                                                      Container(
                                                        padding: const EdgeInsets.all(12),
                                                        decoration: const BoxDecoration(
                                                          color: Colors.black45,
                                                          shape: BoxShape.circle,
                                                        ),
                                                        child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 36),
                                                      ),

                                                    // Bottom Left Reel Icon Badge
                                                    if (text.contains('/reel/') || text.contains('Reel by @'))
                                                      Positioned(
                                                        bottom: 12,
                                                        left: 10,
                                                        child: Container(
                                                          padding: const EdgeInsets.all(4),
                                                          decoration: const BoxDecoration(
                                                            color: Colors.black54,
                                                            shape: BoxShape.circle,
                                                          ),
                                                          child: const Icon(Icons.play_arrow, color: Colors.white, size: 14),
                                                        ),
                                                      ),

                                                    if (msg['is_uploading'] == true) ...[
                                                      Positioned.fill(
                                                        child: Container(
                                                          decoration: BoxDecoration(
                                                            color: Colors.black45,
                                                            borderRadius: BorderRadius.circular(16),
                                                          ),
                                                        ),
                                                      ),
                                                      Positioned(
                                                        bottom: 12,
                                                        left: 12,
                                                        child: Container(
                                                          padding: const EdgeInsets.all(4),
                                                          decoration: BoxDecoration(
                                                            color: Colors.black.withOpacity(0.8),
                                                            borderRadius: BorderRadius.circular(20),
                                                          ),
                                                          child: Row(
                                                            mainAxisSize: MainAxisSize.min,
                                                            children: [
                                                              SizedBox(
                                                                width: 24,
                                                                height: 24,
                                                                child: Stack(
                                                                  alignment: Alignment.center,
                                                                  children: [
                                                                    CircularProgressIndicator(
                                                                      value: (msg['upload_progress'] as double?) ?? 0.3,
                                                                      strokeWidth: 2.5,
                                                                      color: Colors.white,
                                                                      backgroundColor: Colors.white24,
                                                                    ),
                                                                    const Icon(Icons.close, color: Colors.white, size: 14),
                                                                  ],
                                                                ),
                                                              ),
                                                            ],
                                                          ),
                                                        ),
                                                      ),
                                                    ],
                                                  ],
                                                ),
                                              ),
                                            if (actualMsgText.isNotEmpty && actualMsgText != '📷 Photo' && !actualMsgText.contains('Reel by @') && !actualMsgText.contains('/reel/'))
                                              Padding(
                                                padding: const EdgeInsets.only(top: 2),
                                                child: Text(
                                                  actualMsgText,
                                                  style: TextStyle(color: isMe ? Colors.white : const Color(0xFF1A1A1A), fontSize: 15, height: 1.3),
                                                ),
                                              ),
                                            const SizedBox(height: 4),
                                            Row(
                                              mainAxisSize: MainAxisSize.min,
                                              mainAxisAlignment: MainAxisAlignment.end,
                                              children: [
                                                Text(
                                                  _formatMessageTime(msg['created_at']),
                                                  style: TextStyle(color: isMe ? Colors.white.withOpacity(0.85) : const Color(0xFF98A2B3), fontSize: 10),
                                                ),
                                                if (isMe) ...[
                                                  const SizedBox(width: 4),
                                                  Icon(
                                                    Icons.done_all,
                                                    size: 16,
                                                    color: isRead ? const Color(0xFF81D4FA) : Colors.white70, // Blue double check when SEEN
                                                  ),
                                                ],
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                      if (!isMe && isReelMsg && !isReelUnavailable) ...[
                                        const SizedBox(width: 8),
                                        Column(
                                          mainAxisAlignment: MainAxisAlignment.end,
                                          children: [
                                            Container(
                                              padding: const EdgeInsets.all(8),
                                              decoration: BoxDecoration(
                                                color: Colors.white,
                                                shape: BoxShape.circle,
                                                border: Border.all(color: const Color(0xFFE5E7EB)),
                                                boxShadow: [
                                                  BoxShadow(
                                                    color: Colors.black.withOpacity(0.04),
                                                    blurRadius: 4,
                                                    offset: const Offset(0, 1),
                                                  ),
                                                ],
                                              ),
                                              child: const Icon(Icons.near_me_outlined, color: Color(0xFF475467), size: 18),
                                            ),
                                            const SizedBox(height: 14),
                                          ],
                                        ),
                                      ],
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          );

                          return Dismissible(
                            key: Key(msg['id']?.toString() ?? UniqueKey().toString()),
                            direction: isMe ? DismissDirection.endToStart : DismissDirection.startToEnd,
                            confirmDismiss: (direction) async {
                              if (mounted) {
                                setState(() {
                                  _replyingToMessage = msg;
                                });
                              }
                              return false; // Don't delete message, just trigger reply banner!
                            },
                            background: Container(
                              alignment: Alignment.centerLeft,
                              padding: const EdgeInsets.only(left: 20),
                              child: const Icon(Icons.reply_rounded, color: Color(0xFFE9610B), size: 26),
                            ),
                            secondaryBackground: Container(
                              alignment: Alignment.centerRight,
                              padding: const EdgeInsets.only(right: 20),
                              child: const Icon(Icons.reply_rounded, color: Color(0xFFE9610B), size: 26),
                            ),
                            child: msgWidget,
                          );
                        },
                      )),
          ),

          // Replying Preview Banner (Instagram style)
          if (_replyingToMessage != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: const BoxDecoration(
                color: Color(0xFFF2F4F7),
                border: Border(
                  top: BorderSide(color: Color(0xFFEAECF0), width: 1),
                  left: BorderSide(color: Color(0xFFE9610B), width: 3.5),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          ((_replyingToMessage!['sender_username']?.toString().toLowerCase() == _currentUsername.toLowerCase()) ||
                           (_replyingToMessage!['sender']?.toString().toLowerCase() == _currentUsername.toLowerCase()))
                              ? 'Replying to yourself'
                              : 'Replying to @${_replyingToMessage!['sender_username'] ?? _replyingToMessage!['sender'] ?? widget.targetUsername}',
                          style: const TextStyle(color: Color(0xFFE9610B), fontSize: 12, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          (_replyingToMessage!['image_url'] != null && _replyingToMessage!['image_url'].toString().isNotEmpty)
                              ? 'Photo'
                              : (_replyingToMessage!['message_text'] ?? 'Message'),
                          style: const TextStyle(color: Color(0xFF475467), fontSize: 13),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  if (_replyingToMessage!['image_url'] != null && _replyingToMessage!['image_url'].toString().isNotEmpty) ...[
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: Image.network(
                        _replyingToMessage!['image_url'],
                        width: 32,
                        height: 32,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => const Icon(Icons.image, color: Color(0xFF98A2B3), size: 24),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  GestureDetector(
                    onTap: () {
                      setState(() {
                        _replyingToMessage = null;
                      });
                    },
                    child: const Icon(Icons.close, color: Color(0xFF667085), size: 20),
                  ),
                ],
              ),
            ),

          // Bottom area: Acceptance Card for Shop, Disabled bar for Pending User, Declined bar, or Normal Input
          _buildBottomChatArea(),
        ],
      ),
    ),
  );
}

  Widget _buildBottomChatArea() {
    // 1. If shop viewing a pending request from a customer
    if (_isRequestRequired && _currentUserIsShop && _requestStatus == 'pending') {
      return Container(
        margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFFFFE0B2), width: 1.2),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFFE9610B).withOpacity(0.08),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
            BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF3E0),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.mark_chat_unread_outlined, color: Color(0xFFE9610B), size: 20),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Chat Request from @${widget.targetUsername}',
                      style: const TextStyle(color: Color(0xFF1A1A1A), fontWeight: FontWeight.bold, fontSize: 15),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                '@${widget.targetUsername} wants to send you messages. Accept this request to chat freely.',
                style: const TextStyle(color: Color(0xFF667085), fontSize: 13, height: 1.35),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _isRespondingToRequest ? null : () => _respondToRequest('decline'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFFD92D20),
                        backgroundColor: const Color(0xFFFEF3F2),
                        side: const BorderSide(color: Color(0xFFFDA29B)),
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      child: const Text('Decline', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: _isRespondingToRequest ? null : () => _respondToRequest('accept'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFE9610B),
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      child: _isRespondingToRequest
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Text('Accept', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    // 2. If regular customer viewing a pending request
    if (_isRequestRequired && !_currentUserIsShop && _requestStatus == 'pending') {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: const BoxDecoration(
          color: Color(0xFFFFFBEB),
          border: Border(top: BorderSide(color: Color(0xFFFDE68A))),
        ),
        child: SafeArea(
          top: false,
          child: Row(
            children: [
              const Icon(Icons.access_time_rounded, color: Color(0xFFD97706), size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Pending Acceptance • Waiting for ${widget.targetUsername} to accept',
                  style: const TextStyle(color: Color(0xFF92400E), fontSize: 13, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
      );
    }

    // 3. If request was declined
    if (_isRequestRequired && _requestStatus == 'declined') {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: const BoxDecoration(
          color: Color(0xFFFEF2F2),
          border: Border(top: BorderSide(color: Color(0xFFFECACA))),
        ),
        child: const SafeArea(
          top: false,
          child: Row(
            children: [
              Icon(Icons.cancel_outlined, color: Color(0xFFDC2626), size: 20),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Request Declined • You cannot send messages in this conversation',
                  style: TextStyle(color: Color(0xFF991B1B), fontSize: 13, fontWeight: FontWeight.w500),
                ),
              ),
            ],
          ),
        ),
      );
    }

    // 4. Shop Account Inactive / Unavailable
    if (_isTargetAccountUnavailable) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: Color(0xFFEEEEEE), width: 1)),
        ),
        child: SafeArea(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.redAccent.withOpacity(0.12),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.redAccent.withOpacity(0.3)),
            ),
            child: const Row(
              children: [
                Icon(Icons.info_outline, color: Colors.redAccent, size: 20),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'This shop account is currently unavailable.',
                    style: TextStyle(color: Colors.redAccent, fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    // 5. Default / Unlocked: Normal Input Bar
    return _buildNormalInputBar();
  }

  Widget _buildNormalInputBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Color(0xFFEEEEEE), width: 1)),
      ),
      child: SafeArea(
        child: Row(
          children: [
            IconButton(
              icon: const Icon(Icons.camera_alt_outlined, color: Color(0xFFE9610B), size: 24),
              onPressed: _showImagePickerOptions,
            ),
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                decoration: BoxDecoration(
                  color: const Color(0xFFF2F4F7),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: const Color(0xFFE5E7EB)),
                ),
                child: TextField(
                  controller: _messageController,
                  style: const TextStyle(color: Color(0xFF1A1A1A), fontSize: 15),
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    hintText: 'Type a message...',
                    hintStyle: TextStyle(color: Color(0xFF98A2B3), fontSize: 14),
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
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFFE9610B),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFFE9610B).withOpacity(0.3),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: const Icon(Icons.send_rounded, color: Colors.white, size: 20),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ImageCaptionPreviewScreen extends StatefulWidget {
  final File imageFile;
  final String targetUsername;

  const ImageCaptionPreviewScreen({
    Key? key,
    required this.imageFile,
    required this.targetUsername,
  }) : super(key: key);

  @override
  State<ImageCaptionPreviewScreen> createState() => _ImageCaptionPreviewScreenState();
}

class _ImageCaptionPreviewScreenState extends State<ImageCaptionPreviewScreen> {
  final TextEditingController _captionController = TextEditingController();

  @override
  void dispose() {
    _captionController.dispose();
    super.dispose();
  }

  void _onSend() {
    Navigator.pop(context, {
      'caption': _captionController.text.trim(),
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(
          children: [
            // Top Bar (Cancel, Tools)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
              child: Row(
                children: [
                  GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: const BoxDecoration(
                        color: Colors.black54,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.close, color: Colors.white, size: 24),
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.download, color: Colors.white),
                    onPressed: () {},
                  ),
                  IconButton(
                    icon: const Icon(Icons.crop, color: Colors.white),
                    onPressed: () {},
                  ),
                  IconButton(
                    icon: const Icon(Icons.sentiment_satisfied_alt, color: Colors.white),
                    onPressed: () {},
                  ),
                  IconButton(
                    icon: const Icon(Icons.title, color: Colors.white),
                    onPressed: () {},
                  ),
                  IconButton(
                    icon: const Icon(Icons.edit, color: Colors.white),
                    onPressed: () {},
                  ),
                ],
              ),
            ),

            // Center Image Preview
            Expanded(
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  image: DecorationImage(
                    image: FileImage(widget.imageFile),
                    fit: BoxFit.contain,
                  ),
                ),
              ),
            ),

            // Bottom Caption & Recipient Bar (Matching WhatsApp design)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              color: Colors.black,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Add a caption input
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1E222A),
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.add_photo_alternate_outlined, color: Colors.white70, size: 22),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: _captionController,
                            style: const TextStyle(color: Colors.white, fontSize: 15),
                            decoration: const InputDecoration(
                              hintText: 'Add a caption...',
                              hintStyle: TextStyle(color: Colors.white38, fontSize: 15),
                              border: InputBorder.none,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),

                  // Target Recipient indicator & Green Send Floating Button
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1E222A),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          widget.targetUsername,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const Spacer(),
                      GestureDetector(
                        onTap: _onSend,
                        child: Container(
                          width: 50,
                          height: 50,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: Color(0xFF00A884), // WhatsApp Green Send Button
                          ),
                          child: const Icon(Icons.send, color: Colors.white, size: 22),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
