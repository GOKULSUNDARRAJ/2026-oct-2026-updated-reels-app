import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import 'package:cached_network_image/cached_network_image.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:share_plus/share_plus.dart';
import '../api_config.dart';
import '../brand_profile_screen.dart';
import 'home_feed_utils.dart';
import 'home_feed_widgets.dart';

void showLikesAndPlaysBottomSheet(BuildContext context, Map<String, dynamic> reelData, int likesCount) {

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (context) {
      return LikesAndPlaysBottomSheet(
        reelData: reelData,
        likesCount: likesCount,
      );
    },
  );
}

class LikesAndPlaysBottomSheet extends StatefulWidget {
  final Map<String, dynamic> reelData;
  final int likesCount;

  const LikesAndPlaysBottomSheet({
    Key? key,
    required this.reelData,
    required this.likesCount,
  }) : super(key: key);

  @override
  State<LikesAndPlaysBottomSheet> createState() => _LikesAndPlaysBottomSheetState();
}

class _LikesAndPlaysBottomSheetState extends State<LikesAndPlaysBottomSheet> {
  final TextEditingController _searchController = TextEditingController();
  List<Map<String, dynamic>> _allLikers = [];
  List<Map<String, dynamic>> _filteredLikers = [];
  bool _isLoading = true;
  late int _displayLikesCount;

  @override
  void initState() {
    super.initState();
    _displayLikesCount = widget.likesCount < 0 ? 0 : widget.likesCount;
    _fetchLikers();
    _searchController.addListener(_onSearchChanged);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged() {
    final query = _searchController.text.toLowerCase().trim();
    setState(() {
      if (query.isEmpty) {
        _filteredLikers = List.from(_allLikers);
      } else {
        _filteredLikers = _allLikers.where((u) {
          final username = (u['username'] ?? '').toString().toLowerCase();
          final name = (u['name'] ?? '').toString().toLowerCase();
          return username.contains(query) || name.contains(query);
        }).toList();
      }
    });
  }

  Future<void> _fetchLikers() async {
    final reelId = FeedPostLikeButton.resolvePostId(widget.reelData);
    if (reelId != null && reelId.isNotEmpty) {
      try {
        final url = '${ApiConfig.baseUrl}/user/reels/$reelId/likers';
        final response = await http.get(Uri.parse(url));
        if (response.statusCode == 200) {
          final List<dynamic> rawList = jsonDecode(response.body);
          final List<Map<String, dynamic>> list = rawList.map((item) => {
            'username': item['username'] ?? 'balt.user',
            'name': item['name'] ?? item['username'] ?? 'Balt User',
            'userPhoto': item['userPhoto'] ?? '',
            'role': item['role'] ?? 'user',
            'user_id': item['user_id'],
          }).toList();

          widget.reelData['likes'] = list.length.toString();
          widget.reelData['likesCount'] = list.length;
          FeedPostLikeButton.syncServerLikeCount(reelId, list.length);

          if (mounted) {
            setState(() {
              _allLikers = list;
              _filteredLikers = list;
              _displayLikesCount = list.length;
              _isLoading = false;
            });
            return;
          }
        }
      } catch (e) {
        debugPrint('Fetch likers error: $e');
      }
    }

    if (mounted) {
      setState(() {
        _allLikers = [];
        _filteredLikers = [];
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.70,
      decoration: const BoxDecoration(
        color: Color(0xFF16181B), // Dark bottom sheet background matching screenshot
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        children: [
          // 1. Top Drag Handle Bar
          const SizedBox(height: 10),
          Container(
            width: 38,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.white24,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 16),

          // 2. Title Header: "Likes and plays"
          const Text(
            'Likes and plays',
            style: TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),

          // 3. Stats Row (Heart count & Eye plays count)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.favorite_border, color: Colors.white, size: 18),
              const SizedBox(width: 6),
              Text(
                '$_displayLikesCount',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 24),
              const Icon(Icons.remove_red_eye_outlined, color: Colors.white, size: 18),
              const SizedBox(width: 6),
              Text(
                widget.reelData['views']?.toString() ?? '1',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // 4. Search Bar Input
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0),
            child: Container(
              height: 44,
              decoration: BoxDecoration(
                color: const Color(0xFF2C2F36), // Dark input background from screenshot
                borderRadius: BorderRadius.circular(10),
              ),
              child: TextField(
                controller: _searchController,
                style: const TextStyle(color: Colors.white, fontSize: 15),
                decoration: const InputDecoration(
                  hintText: 'Search',
                  hintStyle: TextStyle(color: Colors.white38, fontSize: 15),
                  prefixIcon: Icon(Icons.search, color: Colors.white38, size: 20),
                  border: InputBorder.none,
                  contentPadding: EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // 5. Likers User List (Without Follow Button!)
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: Colors.white38))
                : (_filteredLikers.isEmpty
                    ? Center(
                        child: Text(
                          _allLikers.isEmpty ? 'No likes yet' : 'No matching users',
                          style: const TextStyle(color: Colors.white38, fontSize: 14),
                        ),
                      )
                    : ListView.builder(
                        itemCount: _filteredLikers.length,
                        itemBuilder: (context, index) {
                          final user = _filteredLikers[index];
                          final username = user['username'] ?? 'balt.user';
                          final name = user['name'] ?? username;
                          final userPhoto = (user['userPhoto'] ?? '').toString();

                          return ListTile(
                            contentPadding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 4.0),
                            leading: CircleAvatar(
                              radius: 24,
                              backgroundColor: Colors.grey[800],
                              backgroundImage: userPhoto.isNotEmpty && userPhoto.startsWith('http')
                                  ? NetworkImage(userPhoto)
                                  : null,
                              child: userPhoto.isEmpty || !userPhoto.startsWith('http')
                                  ? const Icon(Icons.person, color: Colors.white70)
                                  : null,
                            ),
                            title: Text(
                              username,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                              ),
                            ),
                            subtitle: Text(
                              name,
                              style: const TextStyle(
                                color: Colors.white54,
                                fontSize: 13,
                              ),
                            ),
                            onTap: (user['role'] ?? 'user').toString().toLowerCase() == 'shopowner'
                                ? () {
                                    Navigator.pop(context);
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (context) => BrandProfileScreen(
                                          brandName: username,
                                          brandLogo: userPhoto,
                                          bio: '',
                                          category: '',
                                          phone: '',
                                          website: '',
                                          email: '',
                                        ),
                                      ),
                                    );
                                  }
                                : null,
                          );
                        },
                      )),
          ),
        ],
      ),
    );
  }
}

void showShareBottomSheet(BuildContext context, Map<String, dynamic> reelData) {
  final bool sharesDisabled = reelData['shares_disabled'] == true || reelData['shares_disabled'] == 1 || reelData['shares_disabled'] == 'true';
  if (sharesDisabled) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Sharing is turned off for this post'),
        behavior: SnackBarBehavior.floating,
        duration: Duration(seconds: 2),
      ),
    );
    return;
  }

  final reelId = reelData['id']?.toString() ?? '1';
  final username = reelData['username']?.toString() ?? 'balt.user';
  final deepLinkUrl = '${ApiConfig.baseUrl}/reel/$reelId';
  final shareMessage = 'Watch Reel by @$username on RedCherry! 🎬✨\n$deepLinkUrl';

  showModalBottomSheet(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (context) {
      return Container(
        padding: const EdgeInsets.fromLTRB(20.0, 14.0, 20.0, 20.0),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Top Drag Handle
              Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFCBD5E1),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Share to',
                style: TextStyle(
                  color: Color(0xFF0F172A),
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 24),

              // Share Options Row
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  // 1. Send via Direct Chat (In-App)
                  GestureDetector(
                    onTap: () async {
                      Navigator.pop(context);
                      final prefs = await SharedPreferences.getInstance();
                      final currentUsername = prefs.getString('userName') ?? prefs.getString('username') ?? 'balt.user';

                      // Pick a chat partner or open recent chat picker
                      if (!context.mounted) return;
                      showModalBottomSheet(
                        context: context,
                        backgroundColor: Colors.white,
                        shape: const RoundedRectangleBorder(
                          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
                        ),
                        builder: (ctx) {
                          final Set<String> selectedUsers = {};
                          bool isSending = false;
                          final Future<http.Response> restaurantsFuture =
                              http.get(Uri.parse('${ApiConfig.baseUrl}/auth/restaurants'));

                          return StatefulBuilder(
                            builder: (ctx, setModalState) {
                              return SafeArea(
                                top: false,
                                child: Container(
                                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                                  height: 460,
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Center(
                                        child: Container(
                                          width: 38,
                                          height: 4,
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFCBD5E1),
                                            borderRadius: BorderRadius.circular(2),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 14),
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          const Text(
                                            'Send Reel via Message',
                                            style: TextStyle(
                                              color: Color(0xFF0F172A),
                                              fontSize: 18,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                          if (selectedUsers.isNotEmpty)
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                              decoration: BoxDecoration(
                                                color: const Color(0xFFEF0028).withOpacity(0.12),
                                                borderRadius: BorderRadius.circular(12),
                                              ),
                                              child: Text(
                                                '${selectedUsers.length} selected',
                                                style: const TextStyle(
                                                  color: Color(0xFFEF0028),
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                      const SizedBox(height: 12),
                                      Expanded(
                                        child: FutureBuilder<http.Response>(
                                          future: restaurantsFuture,
                                          builder: (c, snapshot) {
                                            if (!snapshot.hasData) {
                                              return const Center(child: CircularProgressIndicator(color: Color(0xFFEF0028)));
                                            }
                                            List<dynamic> usersList = [];
                                            try {
                                              usersList = jsonDecode(snapshot.data!.body);
                                            } catch (_) {}

                                            if (usersList.isEmpty) {
                                              return const Center(
                                                child: Text(
                                                  'No users found',
                                                  style: TextStyle(color: Color(0xFF64748B)),
                                                ),
                                              );
                                            }

                                            return ListView.builder(
                                              itemCount: usersList.length,
                                              itemBuilder: (c, i) {
                                                final item = usersList[i];
                                                final targetUser = (item['username'] ?? item['name'] ?? '').toString();
                                                if (targetUser.isEmpty || targetUser == currentUsername) return const SizedBox.shrink();

                                                final rawPhoto = (item['userPhoto'] ??
                                                        item['user_photo'] ??
                                                        item['profileImage'] ??
                                                        item['profile_image'] ??
                                                        item['avatar'] ??
                                                        item['coverImage'] ??
                                                        item['cover'] ??
                                                        '')
                                                    .toString()
                                                    .trim();
                                                final photoUrl = optimizeMediaUrlForCdn(rawPhoto);
                                                final bool hasPhoto = photoUrl.isNotEmpty && photoUrl.startsWith('http');
                                                final isSelected = selectedUsers.contains(targetUser);

                                                Widget buildInitialFallback() {
                                                  return Container(
                                                    width: 44,
                                                    height: 44,
                                                    alignment: Alignment.center,
                                                    decoration: BoxDecoration(
                                                      shape: BoxShape.circle,
                                                      color: isSelected
                                                          ? const Color(0xFFEF0028)
                                                          : const Color(0xFFF1F5F9),
                                                    ),
                                                    child: Text(
                                                      targetUser[0].toUpperCase(),
                                                      style: TextStyle(
                                                        color: isSelected ? Colors.white : const Color(0xFF475569),
                                                        fontWeight: FontWeight.bold,
                                                        fontSize: 16,
                                                      ),
                                                    ),
                                                  );
                                                }

                                                return ListTile(
                                                  contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
                                                  leading: Container(
                                                    width: 44,
                                                    height: 44,
                                                    decoration: BoxDecoration(
                                                      shape: BoxShape.circle,
                                                      border: Border.all(
                                                        color: isSelected
                                                            ? const Color(0xFFEF0028)
                                                            : const Color(0xFFE2E8F0),
                                                        width: isSelected ? 2 : 1,
                                                      ),
                                                    ),
                                                    child: ClipOval(
                                                      child: hasPhoto
                                                          ? CachedNetworkImage(
                                                              imageUrl: photoUrl,
                                                              width: 44,
                                                              height: 44,
                                                              fit: BoxFit.cover,
                                                              placeholder: (_, __) => buildInitialFallback(),
                                                              errorWidget: (_, __, ___) => buildInitialFallback(),
                                                            )
                                                          : buildInitialFallback(),
                                                    ),
                                                  ),
                                                  title: Text(
                                                    targetUser,
                                                    style: TextStyle(
                                                      color: isSelected
                                                          ? const Color(0xFF0F172A)
                                                          : const Color(0xFF1E293B),
                                                      fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                                                      fontSize: 15,
                                                    ),
                                                  ),
                                                  trailing: GestureDetector(
                                                    onTap: () {
                                                      setModalState(() {
                                                        if (isSelected) {
                                                          selectedUsers.remove(targetUser);
                                                        } else {
                                                          selectedUsers.add(targetUser);
                                                        }
                                                      });
                                                    },
                                                    child: AnimatedContainer(
                                                      duration: const Duration(milliseconds: 200),
                                                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                                                      decoration: BoxDecoration(
                                                        color: isSelected ? const Color(0xFFEF0028) : Colors.white,
                                                        borderRadius: BorderRadius.circular(20),
                                                        border: Border.all(
                                                          color: const Color(0xFFEF0028),
                                                          width: 1.5,
                                                        ),
                                                      ),
                                                      child: Row(
                                                        mainAxisSize: MainAxisSize.min,
                                                        children: [
                                                          if (isSelected) ...[
                                                            const Icon(Icons.check, color: Colors.white, size: 16),
                                                            const SizedBox(width: 4),
                                                          ],
                                                          Text(
                                                            isSelected ? 'Selected' : 'Select',
                                                            style: TextStyle(
                                                              color: isSelected ? Colors.white : const Color(0xFFEF0028),
                                                              fontWeight: FontWeight.bold,
                                                              fontSize: 13,
                                                            ),
                                                          ),
                                                        ],
                                                      ),
                                                    ),
                                                  ),
                                                  onTap: () {
                                                    setModalState(() {
                                                      if (isSelected) {
                                                        selectedUsers.remove(targetUser);
                                                      } else {
                                                        selectedUsers.add(targetUser);
                                                      }
                                                    });
                                                  },
                                                );
                                              },
                                            );
                                          },
                                        ),
                                      ),
                                      const SizedBox(height: 12),
                                      // Send / Done Button at the bottom
                                      SizedBox(
                                        width: double.infinity,
                                        height: 50,
                                        child: ElevatedButton(
                                          style: ElevatedButton.styleFrom(
                                            elevation: 0,
                                            backgroundColor: const Color(0xFFEF0028),
                                            disabledBackgroundColor: const Color(0xFFE2E8F0),
                                            foregroundColor: Colors.white,
                                            disabledForegroundColor: const Color(0xFF64748B),
                                            shape: RoundedRectangleBorder(
                                              borderRadius: BorderRadius.circular(12),
                                            ),
                                          ),
                                          onPressed: (selectedUsers.isEmpty || isSending)
                                              ? null
                                              : () async {
                                                  setModalState(() => isSending = true);
                                                  final rawVideo = reelData['videoUrl'] ??
                                                      reelData['video_url'] ??
                                                      reelData['mediaUrl'] ??
                                                      reelData['media_url'] ??
                                                      reelData['dealVideo'] ??
                                                      reelData['video'] ??
                                                      '';
                                                  final videoUrl = rawVideo.toString().isNotEmpty
                                                      ? rawVideo.toString()
                                                      : 'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/BigBuckBunny.mp4';
                                                  final imageUrl = reelData['imageUrl'] ?? reelData['productImage'] ?? reelData['thumbnail'] ?? '';
                                                  String caption = reelData['caption'] ?? 'Watch awesome reel!';
                                                  if (caption.contains('||DEAL_DATA:')) {
                                                    caption = caption.split('||DEAL_DATA:')[0].trim();
                                                  }
                                                  final originalAuthor = reelData['username'] ?? reelData['userName'] ?? username;
                                                  final authorPhoto = reelData['userPhoto'] ?? reelData['user_photo'] ?? '';
                                                  final thumbUrl = (imageUrl.toString().isNotEmpty && imageUrl.toString().startsWith('http')) ? imageUrl : videoUrl;

                                                  final List<String> sentUsers = List.from(selectedUsers);
                                                  try {
                                                    for (final targetUser in sentUsers) {
                                                      await http.post(
                                                        Uri.parse('${ApiConfig.baseUrl}/user/chat/send'),
                                                        headers: {'Content-Type': 'application/json'},
                                                        body: jsonEncode({
                                                          'sender': currentUsername,
                                                          'receiver': targetUser,
                                                          'messageText': '🎬 Reel by @$originalAuthor: $caption\n$deepLinkUrl',
                                                          'imageUrl': thumbUrl,
                                                          'image_url': thumbUrl,
                                                          'videoUrl': videoUrl,
                                                          'video_url': videoUrl,
                                                          'authorUsername': originalAuthor,
                                                          'author_username': originalAuthor,
                                                          'authorPhoto': authorPhoto,
                                                          'author_photo': authorPhoto,
                                                          if (reelData['dealTitle'] != null) 'dealTitle': reelData['dealTitle'],
                                                          if (reelData['dealTitle'] != null) 'deal_title': reelData['dealTitle'],
                                                          if (reelData['dealDescription'] != null) 'dealDescription': reelData['dealDescription'],
                                                          if (reelData['dealDescription'] != null) 'deal_description': reelData['dealDescription'],
                                                          if (reelData['dealPrice'] != null) 'dealPrice': reelData['dealPrice'],
                                                          if (reelData['dealPrice'] != null) 'deal_price': reelData['dealPrice'],
                                                        }),
                                                      );
                                                    }
                                                    int currentShares = int.tryParse(reelData['shares']?.toString() ?? '0') ?? 0;
                                                    currentShares += sentUsers.isNotEmpty ? sentUsers.length : 1;
                                                    reelData['shares'] = currentShares.toString();

                                                    Navigator.pop(ctx);
                                                    if (context.mounted) {
                                                      ScaffoldMessenger.of(context).showSnackBar(
                                                        SnackBar(
                                                          content: Text(
                                                            sentUsers.length == 1
                                                                ? 'Reel sent to @${sentUsers.first}! 🚀'
                                                                : 'Reel sent to ${sentUsers.length} users! 🚀',
                                                          ),
                                                        ),
                                                      );
                                                    }
                                                  } catch (e) {
                                                    debugPrint("Send reel chat error: $e");
                                                    setModalState(() => isSending = false);
                                                  }
                                                },
                                          child: isSending
                                              ? const SizedBox(
                                                  width: 24,
                                                  height: 24,
                                                  child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                                                )
                                              : Text(
                                                  selectedUsers.isEmpty
                                                      ? 'Select users to send'
                                                      : 'Send to (${selectedUsers.length}) Users',
                                                  style: TextStyle(
                                                    color: selectedUsers.isEmpty
                                                        ? const Color(0xFF64748B)
                                                        : Colors.white,
                                                    fontSize: 16,
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          );
                        },
                      );
                    },
                    child: Column(
                      children: [
                        Container(
                          width: 56,
                          height: 56,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: Color(0xFFEF0028),
                          ),
                          child: const Icon(Icons.send_rounded, color: Colors.white, size: 26),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Direct Chat',
                          style: TextStyle(
                            color: Color(0xFF334155),
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),

                  // 2. WhatsApp Share
                  GestureDetector(
                    onTap: () async {
                      Navigator.pop(context);
                      final encodedText = Uri.encodeComponent(shareMessage);
                      final whatsappAppUrl = Uri.parse("whatsapp://send?text=$encodedText");
                      final whatsappWebUrl = Uri.parse("https://api.whatsapp.com/send?text=$encodedText");

                      try {
                        if (await canLaunchUrl(whatsappAppUrl)) {
                          await launchUrl(whatsappAppUrl, mode: LaunchMode.externalApplication);
                        } else {
                          await launchUrl(whatsappWebUrl, mode: LaunchMode.externalApplication);
                        }
                      } catch (e) {
                        debugPrint('WhatsApp launch error: $e');
                      }
                    },
                    child: Column(
                      children: [
                        Container(
                          width: 56,
                          height: 56,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: Color(0xFF25D366),
                          ),
                          child: const Icon(Icons.chat_bubble, color: Colors.white, size: 28),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'WhatsApp',
                          style: TextStyle(
                            color: Color(0xFF334155),
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),

                  // 3. Native Share Apps...
                  GestureDetector(
                    onTap: () {
                      Navigator.pop(context);
                      Share.share(shareMessage);
                    },
                    child: Column(
                      children: [
                        Container(
                          width: 56,
                          height: 56,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: Color(0xFF4F98FF),
                          ),
                          child: const Icon(Icons.share, color: Colors.white, size: 28),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'More Apps',
                          style: TextStyle(
                            color: Color(0xFF334155),
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),

                  // 4. Copy Link
                  GestureDetector(
                    onTap: () {
                      Navigator.pop(context);
                      Clipboard.setData(ClipboardData(text: deepLinkUrl));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Deep link copied to clipboard!'),
                          duration: Duration(seconds: 2),
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    },
                    child: Column(
                      children: [
                        Container(
                          width: 56,
                          height: 56,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: const Color(0xFFF1F5F9),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: const Icon(Icons.link, color: Color(0xFF1E293B), size: 28),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Copy Link',
                          style: TextStyle(
                            color: Color(0xFF334155),
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      );
    },
  );
}
