import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import '../api_config.dart';
import '../notification_model.dart';

Future<dynamic> showCommentsBottomSheet(BuildContext context, Map<String, dynamic> reelData) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (context) {
      return ReelCommentsBottomSheet(reelData: reelData);
    },
  );
}

class ReelCommentsBottomSheet extends StatefulWidget {
  final Map<String, dynamic> reelData;

  const ReelCommentsBottomSheet({Key? key, required this.reelData}) : super(key: key);

  @override
  State<ReelCommentsBottomSheet> createState() => _ReelCommentsBottomSheetState();
}

class _ReelCommentsBottomSheetState extends State<ReelCommentsBottomSheet> {
  final TextEditingController _commentController = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  List<Map<String, dynamic>> _commentsList = [];
  bool _isLoading = true;
  int? _replyToParentId;
  String? _replyToUsername;
  String _currentUserPhoto = '';
  String _currentUsername = 'balt.user';

  @override
  void initState() {
    super.initState();
    _loadUserInfo();
    _fetchComments();
  }

  @override
  void dispose() {
    _commentController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _loadUserInfo() async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted) {
      setState(() {
        _currentUserPhoto = prefs.getString('userPhoto') ?? prefs.getString('profilePhoto') ?? '';
        _currentUsername = prefs.getString('userName') ?? prefs.getString('username') ?? 'balt.user';
      });
    }
  }

  Future<void> _fetchComments() async {
    final reelId = widget.reelData['id'];
    if (reelId != null) {
      try {
        final url = '${ApiConfig.baseUrl}/user/reels/$reelId/comments';
        final response = await http.get(Uri.parse(url));
        if (response.statusCode == 200) {
          final List<dynamic> rawList = jsonDecode(response.body);
          final List<Map<String, dynamic>> parsedList = List<Map<String, dynamic>>.from(rawList);
          if (mounted) {
            setState(() {
              _commentsList = parsedList;
              _isLoading = false;
            });
            widget.reelData['comments'] = _commentsList.length.toString();
            return;
          }
        }
      } catch (e) {
        debugPrint('Fetch comments error: $e');
      }
    }

    if (mounted) {
      setState(() {
        _commentsList = [];
        _isLoading = false;
      });
    }
  }

  Future<void> _postComment(String text) async {
    if (text.trim().isEmpty) return;
    final reelId = widget.reelData['id'];
    if (reelId == null) return;

    final bool isCommentsDisabled = widget.reelData['comments_disabled'] == true || widget.reelData['comments_disabled'] == 1 || widget.reelData['comments_disabled'] == 'true';
    if (isCommentsDisabled) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Comments are turned off for this post'),
          behavior: SnackBarBehavior.floating,
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }

    final commentText = text.trim();
    _commentController.clear();

    // Capture reply context before clearing
    final isReply = _replyToParentId != null;
    final replyTargetUsername = _replyToUsername;

    // Optimistic UI insert
    final newTempComment = {
      'id': DateTime.now().millisecondsSinceEpoch,
      'reel_id': reelId,
      'parent_id': _replyToParentId,
      'username': _currentUsername,
      'userPhoto': _currentUserPhoto,
      'name': _currentUsername,
      'commentText': _replyToUsername != null ? '@$_replyToUsername $commentText' : commentText,
      'likes': 0,
      'isAuthor': widget.reelData['username'] == _currentUsername,
      'created_at': DateTime.now().toIso8601String(),
    };

    setState(() {
      _commentsList.add(newTempComment);
      _replyToParentId = null;
      _replyToUsername = null;
    });

    try {
      final tokenStr = await SharedPreferences.getInstance();
      final token = tokenStr.getString('jwtToken') ?? tokenStr.getString('auth_token');

      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/user/reels/$reelId/comments'),
        headers: {
          if (token != null) 'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'parent_id': newTempComment['parent_id'],
          'username': _currentUsername,
          'userPhoto': _currentUserPhoto,
          'name': _currentUsername,
          'commentText': newTempComment['commentText'],
          'isAuthor': newTempComment['isAuthor'],
        }),
      );

      if (response.statusCode == 403) {
        if (mounted) {
          setState(() {
            widget.reelData['comments_disabled'] = true;
            _commentsList.removeWhere((c) => c['id'] == newTempComment['id']);
          });
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Comments are turned off for this post'),
              behavior: SnackBarBehavior.floating,
              duration: Duration(seconds: 2),
            ),
          );
        }
        return;
      }

      if (response.statusCode == 200) {
        final resData = jsonDecode(response.body);
        final totalCount = resData['totalComments'];
        if (totalCount != null) {
          widget.reelData['comments'] = totalCount.toString();
        }
        _fetchComments();

        // Create notification for comment or reply
        final reelOwner = widget.reelData['username']?.toString() ?? '';
        final reelThumb = widget.reelData['imageUrl']?.toString() ?? widget.reelData['thumbnailUrl']?.toString() ?? '';
        debugPrint("LOGCAT_DEBUG: [_postComment] isReply=$isReply, replyTarget='$replyTargetUsername', reelOwner='$reelOwner', currentUser='$_currentUsername'");

        final rawComment = (newTempComment['commentText'] ?? '').toString().trim();
        final preview = rawComment.length > 40 ? '${rawComment.substring(0, 40)}...' : rawComment;
        final commentMsg = preview.isNotEmpty ? 'commented: "$preview"' : 'commented on your reel.';
        final replyMsg = preview.isNotEmpty ? 'replied: "$preview"' : 'replied to your comment.';

        if (isReply && replyTargetUsername != null && replyTargetUsername != _currentUsername) {
          debugPrint("LOGCAT_DEBUG: [_postComment] Creating REPLY notification from='$_currentUsername' to='$replyTargetUsername'");
          await NotificationStorage.createNotification(
            type: 'reply',
            fromUsername: _currentUsername,
            fromUserPhoto: _currentUserPhoto,
            toUsername: replyTargetUsername,
            message: replyMsg,
            reelId: reelId.toString(),
            reelThumbnail: reelThumb,
          );
          debugPrint("LOGCAT_DEBUG: [_postComment] Reply notification created");
        } else if (!isReply && reelOwner.isNotEmpty && reelOwner != _currentUsername) {
          debugPrint("LOGCAT_DEBUG: [_postComment] Creating COMMENT notification from='$_currentUsername' to='$reelOwner'");
          await NotificationStorage.createNotification(
            type: 'comment',
            fromUsername: _currentUsername,
            fromUserPhoto: _currentUserPhoto,
            toUsername: reelOwner,
            message: commentMsg,
            reelId: reelId.toString(),
            reelThumbnail: reelThumb,
          );
          debugPrint("LOGCAT_DEBUG: [_postComment] Comment notification created");
        } else {
          debugPrint("LOGCAT_DEBUG: [_postComment] Notification skipped (same user or empty owner)");
        }
      }
    } catch (e) {
      debugPrint('LOGCAT_DEBUG: [_postComment] Post comment error: $e');
    }
  }

  Future<void> _toggleCommentLike(Map<String, dynamic> comment) async {
    final commentId = comment['id'];
    if (commentId == null) return;
    
    final isLikedLocally = comment['isLiked'] == true;
    setState(() {
      comment['isLiked'] = !isLikedLocally;
      final currentLikes = (comment['likes'] as num?)?.toInt() ?? 0;
      comment['likes'] = !isLikedLocally ? currentLikes + 1 : (currentLikes > 0 ? currentLikes - 1 : 0);
    });

    try {
      await http.post(
        Uri.parse('${ApiConfig.baseUrl}/user/comments/$commentId/like'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'action': !isLikedLocally ? 'like' : 'unlike'}),
      );
    } catch (e) {
      debugPrint('Like comment error: $e');
    }
  }

  Future<void> _deleteComment(int commentId) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: const Text('Delete Comment', style: TextStyle(color: Colors.black, fontSize: 17, fontWeight: FontWeight.bold)),
        content: const Text('Are you sure you want to delete this comment?', style: TextStyle(color: Colors.black87, fontSize: 14)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel', style: TextStyle(color: Colors.black54)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFEF4444)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    setState(() {
      _commentsList.removeWhere((c) => c['id'] == commentId);
      for (final c in _commentsList) {
        if (c['replies'] is List) {
          (c['replies'] as List).removeWhere((r) => r['id'] == commentId);
        }
      }
    });

    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('jwtToken') ?? prefs.getString('auth_token');
      await http.delete(
        Uri.parse('${ApiConfig.baseUrl}/user/comments/$commentId'),
        headers: {if (token != null) 'Authorization': 'Bearer $token'},
      );
    } catch (e) {
      debugPrint('Delete comment error: $e');
    }
  }

  void _onQuickEmojiTap(String emoji) {
    _commentController.text = _commentController.text + emoji;
    _commentController.selection = TextSelection.fromPosition(
      TextPosition(offset: _commentController.text.length),
    );
  }

  void _startReply(int parentId, String username) {
    setState(() {
      _replyToParentId = parentId;
      _replyToUsername = username;
    });
    _focusNode.requestFocus();
  }

  List<Map<String, dynamic>> _getTopLevelComments() {
    return _commentsList.where((c) => c['parent_id'] == null).toList();
  }

  List<Map<String, dynamic>> _getRepliesForComment(int parentId) {
    return _commentsList.where((c) => c['parent_id']?.toString() == parentId.toString()).toList();
  }

  @override
  Widget build(BuildContext context) {
    final topLevelComments = _getTopLevelComments();
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final bool isCommentsDisabled = widget.reelData['comments_disabled'] == true || widget.reelData['comments_disabled'] == 1 || widget.reelData['comments_disabled'] == 'true';

    return Container(
      height: MediaQuery.of(context).size.height * 0.78,
      margin: EdgeInsets.only(bottom: bottomInset),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        children: [
          // 1. Drag Handle
          const SizedBox(height: 10),
          Container(
            width: 38,
            height: 4,
            decoration: BoxDecoration(
              color: const Color(0xFFD1D5DB),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 12),

          // 2. Threaded Comments List View
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: Color(0xFFEF0028), strokeWidth: 2.5))
                : (topLevelComments.isEmpty
                    ? const Center(
                        child: Text(
                          'No comments yet.\nBe the first to comment!',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.black54, fontSize: 14),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                        itemCount: topLevelComments.length,
                        itemBuilder: (context, index) {
                          final parent = topLevelComments[index];
                          final parentId = parent['id'];
                          final replies = parentId != null ? _getRepliesForComment(parentId) : <Map<String, dynamic>>[];

                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Parent Comment Item
                              _buildSingleCommentTile(parent, isReply: false),

                              // Nested Replies Items
                              if (replies.isNotEmpty)
                                for (final reply in replies)
                                  Padding(
                                    padding: const EdgeInsets.only(left: 42.0),
                                    child: _buildSingleCommentTile(reply, isReply: true),
                                  ),
                              const SizedBox(height: 12),
                            ],
                          );
                        },
                      )),
          ),

          // 3. Quick Emoji Reactions Bar
          if (!isCommentsDisabled)
            Container(
              height: 44,
              padding: const EdgeInsets.symmetric(horizontal: 16.0),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(
                  top: BorderSide(color: Color(0xFFE5E7EB), width: 0.8),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: ['❤️', '🙌', '🔥', '👏', '😢', '😍', '😮', '😂'].map((emoji) {
                  return GestureDetector(
                    onTap: () => _onQuickEmojiTap(emoji),
                    child: Text(
                      emoji,
                      style: const TextStyle(fontSize: 22),
                    ),
                  );
                }).toList(),
              ),
            ),

          // Replying to banner preview
          if (_replyToUsername != null && !isCommentsDisabled)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 6.0),
              color: const Color(0xFFF3F4F6),
              child: Row(
                children: [
                  Text(
                    'Replying to @$_replyToUsername',
                    style: const TextStyle(color: Color(0xFF2563EB), fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  const Spacer(),
                  GestureDetector(
                    onTap: () {
                      setState(() {
                        _replyToParentId = null;
                        _replyToUsername = null;
                      });
                    },
                    child: const Icon(Icons.close, color: Colors.black54, size: 18),
                  ),
                ],
              ),
            ),

          // 4. Bottom Input Bar Area (or Disabled Banner)
          SafeArea(
            top: false,
            child: isCommentsDisabled
                ? Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 16.0),
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      border: Border(
                        top: BorderSide(color: Color(0xFFE5E7EB), width: 0.8),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: const [
                        Icon(Icons.comments_disabled_outlined, color: Colors.black54, size: 20),
                        SizedBox(width: 8),
                        Text(
                          'Comments are turned off for this post',
                          style: TextStyle(color: Colors.black54, fontSize: 14, fontWeight: FontWeight.w500),
                        ),
                      ],
                    ),
                  )
                : Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14.0, vertical: 8.0),
                    color: Colors.white,
                    child: Row(
                      children: [
                        // Current User Circle Avatar
                        CircleAvatar(
                          radius: 18,
                          backgroundColor: const Color(0xFFE5E7EB),
                          backgroundImage: _currentUserPhoto.isNotEmpty && _currentUserPhoto.startsWith('http')
                              ? NetworkImage(_currentUserPhoto)
                              : null,
                          child: _currentUserPhoto.isEmpty || !_currentUserPhoto.startsWith('http')
                              ? const Icon(Icons.person, color: Colors.black54, size: 18)
                              : null,
                        ),
                        const SizedBox(width: 10),

                        // Pill Input Field
                        Expanded(
                          child: Container(
                            height: 44,
                            padding: const EdgeInsets.symmetric(horizontal: 14.0),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF3F4F6),
                              borderRadius: BorderRadius.circular(22),
                              border: Border.all(color: const Color(0xFFE5E7EB)),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: _commentController,
                                    focusNode: _focusNode,
                                    cursorColor: const Color(0xFFEF0028),
                                    style: const TextStyle(color: Colors.black87, fontSize: 14),
                                    decoration: InputDecoration(
                                      hintText: _replyToUsername != null ? 'Add a reply...' : 'What do you think of this?',
                                      hintStyle: const TextStyle(color: Colors.black45, fontSize: 14),
                                      border: InputBorder.none,
                                      isDense: true,
                                    ),
                                    onSubmitted: (val) => _postComment(val),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                GestureDetector(
                                  onTap: () => _postComment(_commentController.text),
                                  child: const Icon(Icons.send_rounded, color: Color(0xFFEF0028), size: 22),
                                ),
                              ],
                            ),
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

  Widget _buildSingleCommentTile(Map<String, dynamic> comment, {required bool isReply}) {
    final commentId = comment['id'];
    final username = (comment['username'] ?? 'balt.user').toString();
    final userPhoto = (comment['userPhoto'] ?? '').toString();
    final text = (comment['commentText'] ?? '').toString();
    final isAuthor = comment['isAuthor'] == true;
    final isLiked = comment['isLiked'] == true;
    final likesCount = (comment['likes'] as num?)?.toInt() ?? 0;

    // Separate @mention prefix if present in reply
    final isMention = text.startsWith('@');
    String mentionPart = '';
    String restText = text;
    if (isMention) {
      final spaceIndex = text.indexOf(' ');
      if (spaceIndex != -1) {
        mentionPart = text.substring(0, spaceIndex);
        restText = text.substring(spaceIndex);
      } else {
        mentionPart = text;
        restText = '';
      }
    }

    final bool isMyComment = _currentUsername.isNotEmpty && username.trim().toLowerCase() == _currentUsername.trim().toLowerCase();
    final String reelOwner = (widget.reelData['username'] ?? '').toString().trim().toLowerCase();
    final bool isReelOwner = _currentUsername.isNotEmpty && reelOwner.isNotEmpty && reelOwner == _currentUsername.trim().toLowerCase();
    final bool canDelete = (isMyComment || isReelOwner) && commentId != null;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Avatar
          CircleAvatar(
            radius: isReply ? 16 : 18,
            backgroundColor: const Color(0xFFE5E7EB),
            backgroundImage: userPhoto.isNotEmpty && userPhoto.startsWith('http')
                ? NetworkImage(userPhoto)
                : null,
            child: userPhoto.isEmpty || !userPhoto.startsWith('http')
                ? Icon(Icons.person, color: Colors.black54, size: isReply ? 14 : 16)
                : null,
          ),
          const SizedBox(width: 10),

          // Content Column
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Username + Timestamp + Author Badge
                Row(
                  children: [
                    Text(
                      username,
                      style: const TextStyle(
                        color: Colors.black,
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(width: 6),
                    const Text(
                      '3h',
                      style: TextStyle(color: Colors.black45, fontSize: 12),
                    ),
                    if (isAuthor) ...[
                      const SizedBox(width: 6),
                      const Text(
                        '• Author',
                        style: TextStyle(color: Colors.black54, fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 3),

                // Comment Text (with blue @mention styling)
                Text.rich(
                  TextSpan(
                    style: const TextStyle(fontFamily: 'Inter', color: Colors.black87, fontSize: 14, height: 1.3),
                    children: [
                      if (mentionPart.isNotEmpty)
                        TextSpan(
                          text: '$mentionPart ',
                          style: const TextStyle(fontFamily: 'Inter', color: Color(0xFF2563EB), fontWeight: FontWeight.w600),
                        ),
                      TextSpan(text: restText),
                    ],
                  ),
                ),
                // Action Links (Reply & See translation, Delete)
                const SizedBox(height: 4),
                Row(
                  children: [
                    if (!isReply) ...[
                      GestureDetector(
                        onTap: () {
                          if (commentId != null) {
                            _startReply(commentId, username);
                          }
                        },
                        child: const Text(
                          'Reply',
                          style: TextStyle(color: Colors.black54, fontSize: 12, fontWeight: FontWeight.bold),
                        ),
                      ),
                      const SizedBox(width: 16),
                      const Text(
                        'See translation',
                        style: TextStyle(color: Colors.black45, fontSize: 12),
                      ),
                    ],
                    if (canDelete) ...[
                      if (!isReply) const SizedBox(width: 16),
                      GestureDetector(
                        onTap: () => _deleteComment(commentId),
                        child: const Text(
                          'Delete',
                          style: TextStyle(color: Color(0xFFEF4444), fontSize: 12, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),

          // Heart Like Button on Right
          GestureDetector(
            onTap: () => _toggleCommentLike(comment),
            child: Padding(
              padding: const EdgeInsets.only(left: 8.0, top: 4.0),
              child: Column(
                children: [
                  Icon(
                    isLiked ? Icons.favorite : Icons.favorite_border,
                    color: isLiked ? const Color(0xFFFF2D55) : Colors.black45,
                    size: 16,
                  ),
                  if (likesCount > 0) ...[
                    const SizedBox(height: 2),
                    Text(
                      '$likesCount',
                      style: const TextStyle(color: Colors.black54, fontSize: 11),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
