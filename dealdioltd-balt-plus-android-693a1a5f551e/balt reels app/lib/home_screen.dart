import 'dart:io';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:visibility_detector/visibility_detector.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'new_media_screen.dart';
import 'brand_profile_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'login_screen.dart';
import 'api_config.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:share_plus/share_plus.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'direct_chat_screen.dart';
import 'notification_service.dart';
class ReelsCacheManager {
  static const key = 'reelsCacheKey';
  static final CacheManager instance = CacheManager(
    Config(
      key,
      stalePeriod: const Duration(days: 3),
      maxNrOfCacheObjects: 50,
    ),
  );
}

class HomeScreen extends StatefulWidget {
  static final ValueNotifier<Map<String, dynamic>?> newPostNotifier = ValueNotifier(null);

  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool _isLoadingApi = false;
  int _focusedReelIndex = 0;
  int _activeNavIndex = 0;
  late PageController _feedPageController;
  String _userRole = 'user';
  List<dynamic> _registeredRestaurants = [];
  int _followersCount = 0;
  int _followingCount = 0;
  String _shopownerBio = 'Welcome to our restaurant profile!';
  String _shopownerPhone = '';
  String _shopownerCategory = 'American - Chicken Burger';
  String _shopownerWebsite = 'www.mcdonalds.com';
  String _profilePhotoUrl = '';
  String _profileName = '';
  String _profileEmail = '';
  String _profileRole = 'user';
  int? _myUserId;
  List<dynamic> _followingRestaurants = [];
  final List<Map<String, dynamic>> _homeFeedData = [];

  final List<Map<String, dynamic>> _reelsData = [];

  int _reelsOffset = 0;
  bool _hasMoreReels = true;
  bool _isFetchingMore = false;
  List<Map<String, dynamic>> _profileReels = [];
  List<Map<String, dynamic>> _profilePosts = [];
  List<Map<String, dynamic>> _savedReelsData = [];
  bool _isLoadingProfileMedia = false;
  int _selectedProfileTab = 0; // 0 = Reels (Default first tab), 1 = Posts, 2 = Saved
  Timer? _chatNotificationTimer;
  int _unreadChatCount = 0;
  String? _lastNotifiedMessageTime;
  List<dynamic> _cachedConversationsList = [];
  bool _isConversationsLoaded = false;

  Future<void> _loadSavedReels() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedJson = prefs.getString('saved_reels_json');
      if (savedJson != null && savedJson.isNotEmpty) {
        final List<dynamic> decoded = jsonDecode(savedJson);
        if (mounted) {
          setState(() {
            _savedReelsData = List<Map<String, dynamic>>.from(decoded);
          });
        }
      } else {
        if (mounted) {
          setState(() {
            _savedReelsData = [];
          });
        }
      }
    } catch (e) {
      debugPrint('Load saved reels error: $e');
    }
  }

  Widget _buildSavedReelsGrid() {
    if (_savedReelsData.isEmpty) {
      return Container(
        height: 240,
        alignment: Alignment.center,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: const [
            Icon(Icons.bookmark_border, color: Colors.white38, size: 48),
            SizedBox(height: 12),
            Text(
              'No saved reels yet',
              style: TextStyle(color: Colors.white70, fontSize: 16, fontWeight: FontWeight.bold),
            ),
            SizedBox(height: 6),
            Text(
              'Save reels by tapping the bookmark icon while watching!',
              style: TextStyle(color: Colors.white38, fontSize: 12),
            ),
          ],
        ),
      );
    }

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.all(2.0),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 2.0,
        mainAxisSpacing: 2.0,
        childAspectRatio: 1.0,
      ),
      itemCount: _savedReelsData.length,
      itemBuilder: (context, index) {
        final item = _savedReelsData[index];
        final url = item['imageUrl']?.toString() ?? '';
        final hasVideo = item['videoUrl'] != null && item['videoUrl'].toString().isNotEmpty;

        return GestureDetector(
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => ProfileReelsPlayerScreen(
                  reels: _savedReelsData,
                  initialIndex: index,
                ),
              ),
            );
          },
          child: Stack(
            fit: StackFit.expand,
            children: [
              url.isNotEmpty
                  ? Image.network(url, fit: BoxFit.cover)
                  : Container(color: Colors.grey[900]),
              if (hasVideo)
                const Positioned(
                  top: 8,
                  right: 8,
                  child: Icon(Icons.play_arrow, color: Colors.white, size: 20),
                ),
            ],
          ),
        );
      },
    );
  }

  @override
  void initState() {
    super.initState();
    _loadUserRole();
    _feedPageController = PageController();
    HomeScreen.newPostNotifier.addListener(_handleNewPost);
    FeedPostFollowButton.globalFollowNotifier.addListener(_handleGlobalFollowStateChange);
    _loadCachedFeedAndReels();
    _fetchFeedFromApi();
    _syncUserWithBackend();
    _fetchRestaurants();
    _fetchProfileStats();
    _fetchUserReelsAndPosts();
    _loadCachedConversations();
    _startChatNotificationPolling();
    NotificationService().init();
    NotificationService.notificationTapNotifier.addListener(_handleNotificationTap);
  }

  void _handleGlobalFollowStateChange() {
    final event = FeedPostFollowButton.globalFollowNotifier.value;
    if (event != null && mounted) {
      final targetUser = event['username']?.toString();
      final isF = event['isFollowing'] == true;

      if (targetUser != null && targetUser.isNotEmpty) {
        setState(() {
          if (_profileName.isNotEmpty && targetUser.trim().toLowerCase() == _profileName.trim().toLowerCase()) {
            if (isF) {
              _followersCount = (_followersCount == 0) ? 1 : _followersCount + 1;
            } else if (_followersCount > 0) {
              _followersCount--;
            }
          }

          if (isF) {
            final existingIndex = _followingRestaurants.indexWhere((r) {
              final uname = (r['username'] ?? r['name'] ?? r['restaurantName'] ?? '').toString();
              return uname.toLowerCase() == targetUser.toLowerCase();
            });
            if (existingIndex == -1) {
              _followingRestaurants.insert(0, {
                'username': targetUser,
                'name': targetUser,
                'restaurantName': targetUser,
                'userPhoto': event['userPhoto'] ?? 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150',
              });
            }
          } else {
            _followingRestaurants.removeWhere((r) {
              final uname = (r['username'] ?? r['name'] ?? r['restaurantName'] ?? '').toString();
              return uname.toLowerCase() == targetUser.toLowerCase();
            });
          }
        });
      }
      _fetchFollowingRestaurants();
      _fetchProfileStats();
    }
  }

  Future<void> _loadCachedConversations() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final myUsername = _profileName.isNotEmpty
          ? _profileName
          : (prefs.getString('userName') ?? prefs.getString('username') ?? prefs.getString('userEmail')?.split('@').first ?? 'balt.user');
      final cachedJson = prefs.getString('cached_conversations_$myUsername');
      if (cachedJson != null && cachedJson.isNotEmpty) {
        final List<dynamic> list = jsonDecode(cachedJson);
        if (mounted) {
          setState(() {
            _cachedConversationsList = list;
            _isConversationsLoaded = true;
          });
        }
      }
    } catch (e) {
      debugPrint('Load cached conversations error: $e');
    }
  }

  Future<void> _fetchUserReelsAndPosts() async {
    final prefs = await SharedPreferences.getInstance();
    final name = _profileName.isNotEmpty ? _profileName : (prefs.getString('userName') ?? '');

    // Load cached profile reels & posts instantly
    try {
      final cachedProfileReels = prefs.getString('cached_profile_reels_$name');
      final cachedProfilePosts = prefs.getString('cached_profile_posts_$name');
      if (cachedProfileReels != null) {
        _profileReels = List<Map<String, dynamic>>.from(jsonDecode(cachedProfileReels));
      }
      if (cachedProfilePosts != null) {
        _profilePosts = List<Map<String, dynamic>>.from(jsonDecode(cachedProfilePosts));
      }
      if (_profileReels.isEmpty && _profilePosts.isEmpty) {
        final List<String> localSaved = prefs.getStringList('local_shared_reels') ?? [];
        if (localSaved.isNotEmpty) {
          final List<Map<String, dynamic>> localItems = localSaved
              .map((s) => jsonDecode(s) as Map<String, dynamic>)
              .toList();
          _profileReels = localItems.where((i) => i['type'] == 'REEL').toList();
          _profilePosts = localItems.where((i) => i['type'] == 'POST').toList();
        }
      }
    } catch (e) {
      debugPrint("Error loading cached profile media: $e");
    }

    if (name.isEmpty) return;

    try {
      final url = '${ApiConfig.baseUrl}/user/reels?limit=50&username=$name';
      debugPrint("LOGCAT_DEBUG: [Profile] Fetching profile media for user: $name");
      final response = await http.get(Uri.parse(url));
      if (response.statusCode == 200) {
        final List<dynamic> rawMedia = jsonDecode(response.body);
        final List<Map<String, dynamic>> parsedReels = [];
        final List<Map<String, dynamic>> parsedPosts = [];

        for (final item in rawMedia) {
          final rawType = (item['type'] ?? 'REEL').toString().toUpperCase();
          final isPost = rawType == 'POST' || rawType == 'POSE' || rawType == 'PHOTO';
          final id = item['id'];
          final videoUrl = item['videoUrl'] ?? item['dealVideo'] ?? item['mediaUrl'] ?? '';
          final imageUrl = item['imageUrl'] ?? item['productImage'] ?? item['dealImage'] ?? '';
          final isLocallyLiked = id != null && prefs.getBool('liked_reel_$id') == true;
          
          final mediaItem = {
            'id': id,
            'type': isPost ? 'POST' : 'REEL',
            'videoUrl': videoUrl,
            'imageUrl': imageUrl,
            'caption': item['caption'] ?? '',
            'username': item['userName'] ?? item['username'] ?? _profileName,
            'userPhoto': item['userPhoto'] ?? _profilePhotoUrl,
            'musicName': item['musicName'] ?? 'Original Sound - ${_profileName.isNotEmpty ? _profileName : "Balt"}',
            'likes': item['likesCount'] ?? item['likes'] ?? '0',
            'comments': item['commentsCount'] ?? item['comments'] ?? '0',
            'shares': item['sharesCount'] ?? item['shares'] ?? '0',
            'views': item['viewsCount'] ?? item['views'] ?? '0',
            'isLiked': item['isLiked'] == true || isLocallyLiked,
          };

          if (isPost) {
            parsedPosts.add(mediaItem);
          } else {
            parsedReels.add(mediaItem);
          }
        }

        if (mounted) {
          setState(() {
            _profileReels = parsedReels;
            _profilePosts = parsedPosts;
          });
        }
        try {
          prefs.setString('cached_profile_reels_$name', jsonEncode(_profileReels));
          prefs.setString('cached_profile_posts_$name', jsonEncode(_profilePosts));
        } catch (_) {}
      }
    } catch (e) {
      debugPrint("LOGCAT_DEBUG: [Profile] Error fetching media: $e");
    } finally {
      if (mounted) {
        setState(() {
          _isLoadingProfileMedia = false;
        });
      }
    }
  }

  Future<void> _fetchRestaurants() async {
    try {
      final response = await http.get(Uri.parse('${ApiConfig.baseUrl}/auth/restaurants'));
      if (response.statusCode == 200) {
        setState(() {
          _registeredRestaurants = jsonDecode(response.body);
        });
      }
    } catch (e) {
      debugPrint("Error fetching restaurants: $e");
    }
  }

  Future<void> _fetchProfileStats() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('jwtToken') ?? prefs.getString('auth_token');
      if (token == null) return;

      final response = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/user/profile-stats'),
        headers: {'Authorization': 'Bearer $token'},
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        int followersVal = 0;
        if (data['followersCount'] != null) {
          followersVal = int.tryParse(data['followersCount'].toString()) ?? 0;
        } else if (data['followers'] != null) {
          followersVal = int.tryParse(data['followers'].toString()) ?? 0;
        }

        int followingVal = 0;
        if (data['followingCount'] != null) {
          followingVal = int.tryParse(data['followingCount'].toString()) ?? 0;
        } else if (data['following'] != null) {
          followingVal = int.tryParse(data['following'].toString()) ?? 0;
        }

        final targetName = data['username'] ?? _profileName;
        final isFollowedLocally = prefs.getBool('following_$targetName') == true;
        final savedFollowerCount = prefs.getInt('follower_count_$targetName') ?? 0;
        if (followersVal < savedFollowerCount) {
          followersVal = savedFollowerCount;
        }
        if (followersVal == 0 && isFollowedLocally) {
          followersVal = 1;
        }

        // Parse encoded bio field that may contain category and website
        final rawBio = (data['bio'] ?? data['description'] ?? '').toString();
        String parsedBio = rawBio;
        String parsedCategory = (data['category'] ?? data['type'] ?? '').toString();
        String parsedWebsite = (data['website'] ?? '').toString();

        final catIdx = rawBio.indexOf('§CAT§');
        final webIdx = rawBio.indexOf('§WEB§');
        if (catIdx >= 0 || webIdx >= 0) {
          int firstDelimIdx = rawBio.length;
          if (catIdx >= 0 && catIdx < firstDelimIdx) firstDelimIdx = catIdx;
          if (webIdx >= 0 && webIdx < firstDelimIdx) firstDelimIdx = webIdx;
          parsedBio = rawBio.substring(0, firstDelimIdx).trimRight();

          if (catIdx >= 0) {
            final catStart = catIdx + 5;
            int catEnd = rawBio.indexOf('\n', catStart);
            if (catEnd < 0) catEnd = rawBio.length;
            final extractedCat = rawBio.substring(catStart, catEnd).trim();
            if (extractedCat.isNotEmpty && parsedCategory.isEmpty) parsedCategory = extractedCat;
          }
          if (webIdx >= 0) {
            final webStart = webIdx + 5;
            int webEnd = rawBio.indexOf('\n', webStart);
            if (webEnd < 0) webEnd = rawBio.length;
            final extractedWeb = rawBio.substring(webStart, webEnd).trim();
            if (extractedWeb.isNotEmpty && parsedWebsite.isEmpty) parsedWebsite = extractedWeb;
          }
        }

        setState(() {
          _myUserId = data['id'];
          _followersCount = followersVal;
          _followingCount = followingVal;
          _shopownerBio = parsedBio;
          _shopownerPhone = data['phoneNumber'] ?? data['phone'] ?? '';
          _shopownerCategory = parsedCategory;
          _shopownerWebsite = parsedWebsite;
          _profilePhotoUrl = data['userPhoto'] ?? '';
          _profileName = data['username'] ?? _profileName;
          _profileEmail = data['email'] ?? _profileEmail;
          _profileRole = data['role'] ?? _profileRole;
          _userRole = data['role'] ?? _userRole;
          
          prefs.setString('userRole', _userRole);
          if (data['userPhoto'] != null) {
            prefs.setString('userPhoto', data['userPhoto']);
          }
          if (data['username'] != null) {
            prefs.setString('userName', data['username']);
          }
        });
        _fetchFollowingRestaurants();
        _fetchFollowersCount();
      }
    } catch (e) {
      debugPrint("Error fetching profile stats: $e");
    }
  }

  Future<void> _fetchFollowersCount() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      int count = 0;
      final token = prefs.getString('jwtToken') ?? prefs.getString('auth_token');
      if (token != null && _myUserId != null) {
        final response = await http.get(
          Uri.parse('${ApiConfig.baseUrl}/user/followers/$_myUserId'),
          headers: {'Authorization': 'Bearer $token'},
        );
        if (response.statusCode == 200) {
          final List<dynamic> list = jsonDecode(response.body);
          count = list.length;
        }
      }

      final isFollowedLocally = prefs.getBool('following_$_profileName') == true;
      final savedFollowerCount = prefs.getInt('follower_count_$_profileName') ?? 0;
      if (count < savedFollowerCount) {
        count = savedFollowerCount;
      }
      if (count == 0 && isFollowedLocally) {
        count = 1;
      }

      if (mounted) {
        setState(() {
          _followersCount = count;
        });
      }
    } catch (e) {
      debugPrint("Error fetching followers count: $e");
    }
  }

  Future<void> _fetchFollowingRestaurants() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      List<dynamic> list = [];

      final token = prefs.getString('jwtToken') ?? prefs.getString('auth_token');
      if (token != null && _myUserId != null) {
        try {
          final response = await http.get(
            Uri.parse('${ApiConfig.baseUrl}/user/following/$_myUserId'),
            headers: {'Authorization': 'Bearer $token'},
          );

          if (response.statusCode == 200) {
            final List<dynamic> serverList = jsonDecode(response.body);
            list = List<dynamic>.from(serverList);
            for (final item in list) {
              final uname = (item['username'] ?? item['name'] ?? item['restaurantName'] ?? '').toString();
              if (uname.isNotEmpty) {
                await prefs.setBool('following_$uname', true);
              }
            }
          }
        } catch (e) {
          debugPrint("Server fetch following error: $e");
        }
      }

      // 1. Check all authors in home feed to see if any are followed in SharedPreferences!
      for (final post in _homeFeedData) {
        final uname = (post['username'] ?? '').toString();
        if (uname.isNotEmpty && prefs.getBool('following_$uname') == true) {
          final exists = list.any((r) {
            final u = (r['username'] ?? r['name'] ?? r['restaurantName'] ?? '').toString();
            return u.toLowerCase() == uname.toLowerCase();
          });
          if (!exists) {
            list.insert(0, {
              'username': uname,
              'name': uname,
              'restaurantName': uname,
              'userPhoto': post['userPhoto'] ?? 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150',
            });
          }
        }
      }

      // 2. Also preserve any existing items in _followingRestaurants that are still followed!
      for (final existing in _followingRestaurants) {
        final uname = (existing['username'] ?? existing['name'] ?? existing['restaurantName'] ?? '').toString();
        if (uname.isNotEmpty && prefs.getBool('following_$uname') != false) {
          final exists = list.any((r) {
            final u = (r['username'] ?? r['name'] ?? r['restaurantName'] ?? '').toString();
            return u.toLowerCase() == uname.toLowerCase();
          });
          if (!exists) {
            list.insert(0, existing);
          }
        }
      }

      if (mounted) {
        setState(() {
          _followingRestaurants = list;
        });
      }
    } catch (e) {
      debugPrint("Error fetching following restaurants: $e");
    }
  }

  Future<bool> _updateProfile(String username, String bio, String phone, String category, String website, String email, String userPhoto) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('jwtToken') ?? prefs.getString('auth_token');
      if (token == null) return false;

      // Encode category, website, and email into bio field since backend only stores bio + phoneNumber
      // Format: actualBio\n§CAT§category\n§WEB§website\n§EMA§email
      String encodedBio = bio;
      if (category.isNotEmpty) encodedBio += '\n§CAT§$category';
      if (website.isNotEmpty) encodedBio += '\n§WEB§$website';
      if (email.isNotEmpty) encodedBio += '\n§EMA§$email';

      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/user/update-profile'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode({
          'username': username,
          'bio': encodedBio,
          'description': encodedBio,
          'phoneNumber': phone,
          'phone': phone,
          'category': category,
          'type': category,
          'website': website,
          'email': email,
          'userPhoto': userPhoto,
          'logo': userPhoto,
        }),
      );

      if (response.statusCode == 200) {
        await prefs.setString('userName', username);
        await prefs.setString('bio', bio);
        await prefs.setString('userBio', bio);
        await prefs.setString('phoneNumber', phone);
        await prefs.setString('userPhone', phone);
        await prefs.setString('category', category);
        await prefs.setString('userCategory', category);
        await prefs.setString('website', website);
        await prefs.setString('userWebsite', website);
        await prefs.setString('userEmail', email);
        if (userPhoto.isNotEmpty) {
          await prefs.setString('userPhoto', userPhoto);
        }

        for (final targetName in [username, 'Myddpoints', _profileName]) {
          if (targetName.isNotEmpty) {
            await prefs.setString('profile_bio_$targetName', bio);
            await prefs.setString('profile_category_$targetName', category);
            await prefs.setString('profile_phone_$targetName', phone);
            await prefs.setString('profile_website_$targetName', website);
            await prefs.setString('profile_email_$targetName', email);
            if (userPhoto.isNotEmpty) {
              await prefs.setString('profile_photo_$targetName', userPhoto);
            }
          }
        }

        if (mounted) {
          setState(() {
            _profileName = username;
            _shopownerBio = bio;
            _shopownerPhone = phone;
            _shopownerCategory = category;
            _shopownerWebsite = website;
            _profileEmail = email;
            if (userPhoto.isNotEmpty) _profilePhotoUrl = userPhoto;
          });
        }
        _fetchProfileStats(); // Refresh stats/details
        _fetchRestaurants();  // Refresh global list
        return true;
      } else {
        return false;
      }
    } catch (e) {
      debugPrint("Error updating profile: $e");
      return false;
    }
  }

  void _showEditProfileDialog(
    String currentName,
    String currentBio,
    String currentPhone,
    String currentCategory,
    String currentWebsite,
    String currentEmail,
  ) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => EditProfileScreen(
          currentName: currentName,
          currentBio: currentBio,
          currentPhone: currentPhone,
          currentCategory: currentCategory,
          currentWebsite: currentWebsite,
          currentEmail: currentEmail,
          currentPhotoUrl: _profilePhotoUrl,
          onSave: (name, bio, phone, category, website, email, userPhoto) async {
            final success = await _updateProfile(name, bio, phone, category, website, email, userPhoto);
            return success;
          },
        ),
      ),
    );
  }

  void _showFollowListBottomSheet(String type, int targetId) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (BuildContext context) {
        return Container(
          height: MediaQuery.of(context).size.height * 0.7,
          decoration: const BoxDecoration(
            color: Color(0xFF1E1E1E),
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(
            children: [
              Container(
                margin: const EdgeInsets.symmetric(vertical: 12),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Text(
                  type == 'followers' ? 'Followers' : 'Following',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const Divider(color: Colors.white10),
              Expanded(
                child: FutureBuilder<List<dynamic>>(
                  future: () async {
                    try {
                      final prefs = await SharedPreferences.getInstance();
                      final token = prefs.getString('jwtToken') ?? prefs.getString('auth_token');
                      if (token == null) return [];

                      final response = await http.get(
                        Uri.parse('${ApiConfig.baseUrl}/user/$type/$targetId'),
                        headers: {'Authorization': 'Bearer $token'},
                      );

                      if (response.statusCode == 200) {
                        return jsonDecode(response.body) as List<dynamic>;
                      }
                    } catch (e) {
                      debugPrint("Error fetching follow list: $e");
                    }
                    return [];
                  }(),
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator(color: Color(0xFFE9610B)));
                    }
                    if (snapshot.hasError || !snapshot.hasData || snapshot.data!.isEmpty) {
                      return Center(
                        child: Text(
                          type == 'followers' ? 'No followers yet' : 'Not following anyone yet',
                          style: const TextStyle(color: Colors.white54, fontSize: 16),
                        ),
                      );
                    }
                    final list = snapshot.data!;
                    return ListView.builder(
                      physics: const BouncingScrollPhysics(),
                      itemCount: list.length,
                      itemBuilder: (context, index) {
                        final item = list[index];
                        final username = item['username'] ?? 'User';
                        final bio = item['bio'] ?? 'Welcome to my profile!';
                        return ListTile(
                          leading: const CircleAvatar(
                            backgroundColor: Color(0xFFE9610B),
                            child: Icon(Icons.person, color: Colors.white),
                          ),
                          title: Text(
                            username,
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                          ),
                          subtitle: Text(
                            bio,
                            style: const TextStyle(color: Colors.white54),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                            decoration: BoxDecoration(
                              color: const Color(0xFF2C2C2C),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Text(
                              'Message',
                              style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _loadUserRole() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _userRole = prefs.getString('userRole') ?? 'user';
      _profileName = prefs.getString('userName') ?? '';
      _profileEmail = prefs.getString('userEmail') ?? '';
      _profileRole = prefs.getString('userRole') ?? 'user';
    });
  }

  Future<void> _syncUserWithBackend() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        debugPrint("MYSQL_LOG: [HomeScreen] Auto-syncing user to MySQL backend...");
        debugPrint("MYSQL_LOG: [HomeScreen] URL: ${ApiConfig.baseUrl}/user/checkRegister");
        final response = await http.post(
          Uri.parse('${ApiConfig.baseUrl}/user/checkRegister'),
          headers: {
            'Content-Type': 'application/x-www-form-urlencoded',
          },
          body: {
            "grant_type": "password",
            "client_id": "saalai_app",
            "email": user.email ?? '',
            "password": "AutoSyncPassword123", // Dummy pass since it is an auto-sync bypass/lookup
            "userMobile": user.email ?? '',
            "deviceID": "balt_device_id_123",
            "mobileType": "A",
            "deviceToken": "balt_device_token",
            "name": user.email != null ? user.email!.split('@')[0] : 'balt.user',
            "referalCode": "",
          },
        ).timeout(const Duration(seconds: 10));
        debugPrint("MYSQL_LOG: [HomeScreen] Success Status Code: ${response.statusCode}");
        debugPrint("MYSQL_LOG: [HomeScreen] Success Response Body: ${response.body}");
        if (response.statusCode == 200) {
          final resData = jsonDecode(response.body);
          if (resData['status'] == true && resData['response'] != null && resData['response']['access_token'] != null) {
            final token = resData['response']['access_token'];
            final prefs = await SharedPreferences.getInstance();
            await prefs.setString('jwtToken', token);
            debugPrint("MYSQL_LOG: [HomeScreen] Token saved successfully in auto-sync");
            _fetchProfileStats();
          }
        }
      } else {
        debugPrint("MYSQL_LOG: [HomeScreen] Sync skipped: No current Firebase user found");
      }
    } catch (e, stack) {
      debugPrint("MYSQL_LOG: [HomeScreen] Error syncing to MySQL: $e");
      debugPrint("MYSQL_LOG: [HomeScreen] Stacktrace: $stack");
    }
  }

  @override
  void dispose() {
    _chatNotificationTimer?.cancel();
    NotificationService.notificationTapNotifier.removeListener(_handleNotificationTap);
    HomeScreen.newPostNotifier.removeListener(_handleNewPost);
    FeedPostFollowButton.globalFollowNotifier.removeListener(_handleGlobalFollowStateChange);
    _feedPageController.dispose();
    super.dispose();
  }

  void _handleNotificationTap() {
    final data = NotificationService.notificationTapNotifier.value;
    if (data != null && mounted) {
      final String? targetUser = data['sender']?.toString() ?? data['username']?.toString();
      if (targetUser != null && targetUser.isNotEmpty) {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => DirectChatScreen(
              targetUsername: targetUser,
              targetUserPhoto: data['userPhoto']?.toString() ?? '',
              targetRole: 'shopowner',
            ),
          ),
        );
      }
      NotificationService.notificationTapNotifier.value = null;
    }
  }

  void _startChatNotificationPolling() {
    _chatNotificationTimer?.cancel();
    _chatNotificationTimer = Timer.periodic(const Duration(seconds: 4), (_) async {
      try {
        final prefs = await SharedPreferences.getInstance();
        final myUsername = _profileName.isNotEmpty
            ? _profileName
            : (prefs.getString('userName') ?? prefs.getString('username') ?? prefs.getString('userEmail')?.split('@').first ?? '');

        if (myUsername.isEmpty) return;

        final response = await http.get(
          Uri.parse('${ApiConfig.baseUrl}/user/chat/conversations?username=$myUsername'),
        ).timeout(const Duration(seconds: 4));

        if (response.statusCode == 200) {
          final List<dynamic> conversations = jsonDecode(response.body);
          conversations.sort((a, b) {
            final DateTime dtA = DateTime.tryParse(a['createdAt']?.toString() ?? '') ?? DateTime(1970);
            final DateTime dtB = DateTime.tryParse(b['createdAt']?.toString() ?? '') ?? DateTime(1970);
            return dtB.compareTo(dtA);
          });

          int unreadTotal = 0;
          Map<String, dynamic>? newestUnreadConv;

          for (final c in conversations) {
            if (c['unread'] == true) {
              unreadTotal++;
              if (newestUnreadConv == null) {
                newestUnreadConv = c;
              }
            }
          }

          if (mounted) {
            setState(() {
              _cachedConversationsList = conversations;
              _isConversationsLoaded = true;
              _unreadChatCount = unreadTotal;
            });
            prefs.setString('cached_conversations_$myUsername', jsonEncode(conversations));

            // Trigger In-App Notification SnackBar Banner for new unread message!
            if (newestUnreadConv != null) {
              final String timeKey = newestUnreadConv['createdAt']?.toString() ?? '';
              if (_lastNotifiedMessageTime != timeKey && timeKey.isNotEmpty) {
                _lastNotifiedMessageTime = timeKey;
                final sender = newestUnreadConv['username']?.toString() ?? 'Someone';
                final msgText = newestUnreadConv['lastMessage']?.toString() ?? '';

                // Trigger Local Heads-Up System Push Notification Banner
                NotificationService().showNotification(
                  title: 'Message from $sender',
                  body: msgText,
                  payload: jsonEncode({'sender': sender}),
                );
              }
            }
          }
        }
      } catch (e) {
        debugPrint('Chat polling error: $e');
      }
    });
  }

  String _formatChatTimestamp(String? iso) {
    if (iso == null || iso.isEmpty) return '';
    try {
      final dt = DateTime.parse(iso).toLocal();
      final now = DateTime.now();
      final diff = now.difference(dt);

      if (diff.inSeconds < 60) return 'Just now';
      if (diff.inMinutes < 60) return '${diff.inMinutes}m';
      if (diff.inHours < 24) return '${diff.inHours}h';
      if (diff.inDays < 7) return '${diff.inDays}d';
      return '${dt.day}/${dt.month}';
    } catch (_) {
      return '';
    }
  }

  void _handleNewPost() async {
    final newPost = HomeScreen.newPostNotifier.value;
    if (newPost != null) {
      setState(() {
        _reelsData.insert(0, newPost);
        _homeFeedData.insert(0, newPost);
        _focusedReelIndex = 0;
      });
      if (_feedPageController.hasClients) {
        _feedPageController.animateToPage(
          0,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
      
      // Give backend 800ms to complete DB write operations, then fetch and refresh page 1!
      Future.delayed(const Duration(milliseconds: 800), () {
        if (mounted) {
          _fetchFeedFromApi(loadMore: false);
        }
      });

      // Save to SharedPreferences local persistence backup
      try {
        final prefs = await SharedPreferences.getInstance();
        final savedReels = prefs.getStringList('local_shared_reels') ?? [];
        savedReels.insert(0, jsonEncode(newPost));
        await prefs.setStringList('local_shared_reels', savedReels);
        debugPrint("Reel saved to SharedPreferences local persistence successfully!");
      } catch (e) {
        debugPrint("Error saving reel to SharedPreferences: $e");
      }

      HomeScreen.newPostNotifier.value = null;
    }
  }

  Future<void> _loadCachedFeedAndReels() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final reelsJson = prefs.getString('cached_reels_json');
      final feedJson = prefs.getString('cached_home_feed_json');

      if (reelsJson != null && reelsJson.isNotEmpty) {
        final List<dynamic> decoded = jsonDecode(reelsJson);
        _reelsData.clear();
        _reelsData.addAll(List<Map<String, dynamic>>.from(decoded));
      }

      if (feedJson != null && feedJson.isNotEmpty) {
        final List<dynamic> decoded = jsonDecode(feedJson);
        _homeFeedData.clear();
        _homeFeedData.addAll(List<Map<String, dynamic>>.from(decoded));
      }

      if (_reelsData.isNotEmpty || _homeFeedData.isNotEmpty) {
        if (mounted) {
          setState(() {
            _isLoadingApi = false;
          });
        }
      }
    } catch (e) {
      debugPrint("Error loading cached reels/feed: $e");
    }
  }

  Future<void> _fetchFeedFromApi({bool loadMore = false}) async {
    debugPrint("LOGCAT_DEBUG: [HomeScreen] Fetching feed from API. LoadMore: $loadMore, Offset: $_reelsOffset");
    if (loadMore) {
      if (!_hasMoreReels || _isFetchingMore) return;
      _isFetchingMore = true;
    } else {
      _reelsOffset = 0;
      _hasMoreReels = true;
      if (_reelsData.isEmpty && _homeFeedData.isEmpty) {
        setState(() {
          _isLoadingApi = true;
        });
      }
    }

    try {
      // Fetch shared reels from the Node server endpoint
      List<dynamic> backendReels = [];
      try {
        final url = '${ApiConfig.baseUrl}/user/reels?limit=5&offset=$_reelsOffset';
        debugPrint("LOGCAT_DEBUG: [HomeScreen] GET request to: $url");
        final response = await http.get(Uri.parse(url));
        debugPrint("LOGCAT_DEBUG: [HomeScreen] API response code: ${response.statusCode}");
        if (response.statusCode == 200) {
          backendReels = jsonDecode(response.body);
          debugPrint("LOGCAT_DEBUG: [HomeScreen] Fetched ${backendReels.length} reels from server.");
          debugPrint("LOGCAT_DEBUG: [HomeScreen] Server response body: ${response.body}");
        } else {
          debugPrint("LOGCAT_DEBUG: [HomeScreen] API call failed: ${response.body}");
        }
      } catch (err) {
        debugPrint("LOGCAT_DEBUG: [HomeScreen] Connection/Parsing error: $err");
      }

      if (backendReels.length < 5) {
        _hasMoreReels = false;
      }

      final sampleJsonData = {
        "response": {
          "feedList": backendReels
        },
        "status": true
      };

      await _parseBaltApiResponse(sampleJsonData, loadMore: loadMore);
      _reelsOffset += backendReels.length;
    } catch (e) {
      print('Error parsing API feed: $e');
    }

    setState(() {
      _isLoadingApi = false;
      _isFetchingMore = false;
    });
    _fetchFollowingRestaurants();
  }

  Future<void> _parseBaltApiResponse(Map<String, dynamic> decoded, {bool loadMore = false}) async {
    if (decoded['status'] == true && decoded['response'] != null) {
      final resp = decoded['response'];
      
      // Support single unified array ('reels' or 'feedList') as well as separate arrays
      final List<dynamic> rawFeed = [
        ...?resp['feedList'],
        ...?resp['reels'],
        ...?resp['reelsList'],
        ...?resp['postsList'],
        ...?resp['signupDealsList'],
        ...?resp['latestDealsList'],
      ];
      
      final prefs = await SharedPreferences.getInstance();
      final List<Map<String, dynamic>> apiItems = [];
      for (final item in rawFeed) {
        final rawType = (item['type'] ?? item['productType'] ?? 'REEL').toString().toUpperCase();
        final isPost = rawType == 'POST' || rawType == 'POSE' || rawType == 'PHOTO';
        
        final videoUrl = item['videoUrl'] ?? item['dealVideo'] ?? item['mediaUrl'];
        final imageUrl = item['imageUrl'] ?? item['productImage'] ?? item['dealImage'];
        final itemId = item['id'];
        final isLocallyLiked = itemId != null && prefs.getBool('liked_reel_$itemId') == true;

        apiItems.add({
          'id': itemId,
          'type': isPost ? 'POST' : 'REEL',
          'videoUrl': isPost ? null : (videoUrl ?? 'https://vjs.zencdn.net/v/oceans.mp4'),
          'imageUrl': imageUrl ?? 'https://res.cloudinary.com/ddpoints/f_auto,q_auto,w_200/product/8e84d22af5a169fc.png',
          'username': item['userName'] ?? item['username'] ?? item['productAgentName'] ?? 'balt.user',
          'caption': item['caption'] ?? item['productName'] ?? '',
          'musicName': item['musicName'] ?? 'Original Sound - ${item['userName'] ?? 'Balt'}',
          'likes': item['likesCount'] ?? item['likes'] ?? '0',
          'comments': item['commentsCount'] ?? item['comments'] ?? '0',
          'shares': item['sharesCount'] ?? item['shares'] ?? '0',
          'views': item['viewsCount'] ?? item['views'] ?? '0',
          'isLiked': item['isLiked'] == true || item['productFavourite'] == 1 || isLocallyLiked,
          'userPhoto': item['userPhoto'] ?? item['productAgentImage'],
          'location': item['location'],
        });
      }

      if (apiItems.isNotEmpty) {
        setState(() {
          if (loadMore) {
            _reelsData.addAll(apiItems);
            _homeFeedData.addAll(apiItems);
          } else {
            _reelsData.clear();
            _reelsData.addAll(apiItems);
            _homeFeedData.clear();
            _homeFeedData.addAll(apiItems);
          }
        });

        // Save to SharedPreferences for instant local loading
        try {
          prefs.setString('cached_reels_json', jsonEncode(_reelsData));
          prefs.setString('cached_home_feed_json', jsonEncode(_homeFeedData));
        } catch (e) {
          debugPrint("Error saving reels cache: $e");
        }
      } else {
        if (!loadMore) {
          setState(() {
            _reelsData.clear();
            _homeFeedData.clear();
          });
          try {
            prefs.remove('cached_reels_json');
            prefs.remove('cached_home_feed_json');
            prefs.remove('local_shared_reels');
          } catch (_) {}
        }
      }
    }
  }

  Widget _buildHomeFeedTab() {
    return SafeArea(
      child: RefreshIndicator(
        onRefresh: () async {
          await _fetchFeedFromApi(loadMore: false);
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
          children: [
          // 1. Header Row (Location & Notifications)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
            child: Row(
              children: [
                const Icon(Icons.location_on, color: Color(0xFFE9610B), size: 28),
                const SizedBox(width: 6),
                const Text(
                  'London',
                  style: TextStyle(
                    color: Colors.black,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(width: 4),
                const Icon(Icons.keyboard_arrow_down, color: Colors.black, size: 24),
                const Spacer(),
                IconButton(
                  onPressed: () {},
                  icon: const Icon(Icons.notifications_none, color: Colors.black, size: 28),
                ),
              ],
            ),
          ),

          // 2. Brand Horizontal List (Stories) - Hide for Shop Owners
          if (_userRole != 'shopowner')
            SizedBox(
              height: 110,
              child: _followingRestaurants.isEmpty
                  ? const Center(
                      child: Text(
                        'No followed restaurants',
                        style: TextStyle(color: Colors.black54, fontSize: 13),
                      ),
                    )
                  : ListView.builder(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 12.0),
                      physics: const BouncingScrollPhysics(),
                      itemCount: _followingRestaurants.length,
                      itemBuilder: (context, index) {
                        final rest = _followingRestaurants[index];
                        final name = rest['username'] ?? rest['name'] ?? 'Restaurant';
                        final bio = rest['bio'] ?? rest['description'] ?? '';
                        final category = rest['category'] ?? rest['type'] ?? '';
                        final phone = rest['phoneNumber'] ?? rest['phone'] ?? '';
                        final website = rest['website'] ?? '';
                        final email = rest['email'] ?? '';
                        final logo = rest['userPhoto'] ?? rest['logo'] ?? 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150';
                        return _buildBrandStory(
                          name,
                          logo,
                          bio,
                          category,
                          phone,
                          website,
                          email,
                        );
                      },
                    ),
            ),

          // 2.5. Dynamic Post Feed Items (shared reels/posts)
          if (_homeFeedData.isNotEmpty)
            ..._homeFeedData.map((post) => _buildDynamicFeedPost(post)).toList(),

          if (_homeFeedData.isEmpty)
            Container(
              height: 300,
              alignment: Alignment.center,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.video_library_outlined, size: 64, color: Colors.grey[400]),
                  const SizedBox(height: 16),
                  const Text(
                    'No posts available yet.',
                    style: TextStyle(color: Colors.black54, fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Be the first to share a post!',
                    style: TextStyle(color: Colors.black38, fontSize: 13),
                  ),
                ],
              ),
            ),
        ],
        ),
      ),
    );
  }

  Widget _buildBrandStory(
    String name, 
    String imageUrl, 
    String bio, 
    String category, 
    String phone, 
    String website,
    String email,
  ) {
    return GestureDetector(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => BrandProfileScreen(
              brandName: name,
              brandLogo: imageUrl,
              bio: bio,
              category: category,
              phone: phone,
              website: website,
              email: email,
            ),
          ),
        );
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8.0),
        child: Column(
          children: [
            Container(
              width: 70,
              height: 70,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFFE9610B), width: 2),
                image: DecorationImage(
                  image: NetworkImage(imageUrl),
                  fit: BoxFit.cover,
                ),
              ),
            ),
            const SizedBox(height: 6),
            SizedBox(
              width: 75,
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.black87,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReelsTab() {
    return Stack(
      children: [
        // Vertical PageView of Reels
        _reelsData.isEmpty
            ? Container(
                color: Colors.black,
                alignment: Alignment.center,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.movie_creation_outlined, size: 64, color: Colors.grey[800]),
                    const SizedBox(height: 16),
                    const Text(
                      'No Reels available.',
                      style: TextStyle(color: Colors.white70, fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Tap + to record and share a new reel!',
                      style: TextStyle(color: Colors.white38, fontSize: 13),
                    ),
                  ],
                ),
              )
            : RefreshIndicator(
                onRefresh: () async {
                  await _fetchFeedFromApi(loadMore: false);
                },
                child: PageView.builder(
                  controller: _feedPageController,
                  physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                  scrollDirection: Axis.vertical,
                  itemCount: _reelsData.length,
                  onPageChanged: (index) {
                    setState(() {
                      _focusedReelIndex = index;
                    });
                    if (index >= _reelsData.length - 2) {
                      _fetchFeedFromApi(loadMore: true);
                    }
                    
                    // Pre-cache the next reel in the background to make scrolling instant
                    if (index + 1 < _reelsData.length) {
                      final nextReel = _reelsData[index + 1];
                      final nextVideoUrl = nextReel['videoUrl']?.toString() ?? '';
                      if (nextVideoUrl.isNotEmpty && nextVideoUrl.startsWith('http')) {
                        debugPrint("LOGCAT_DEBUG: [Preload] Pre-caching next video URL in background: $nextVideoUrl");
                        ReelsCacheManager.instance.downloadFile(nextVideoUrl).catchError((e) {
                          debugPrint("LOGCAT_DEBUG: [Preload] Pre-cache download error: $e");
                          return null;
                        });
                      }
                    }
                  },
                  itemBuilder: (context, index) {
                    return ReelPlayer(
                      reelData: _reelsData[index],
                      isFocused: _focusedReelIndex == index,
                    );
                  },
                ),
              ),
        
        // Top Header Overlay Bar (Back Arrow, Reels Title, Camera Icon)
        SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 4.0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    icon: const Icon(Icons.arrow_back, color: Colors.white, size: 28),
                    onPressed: () {
                      setState(() {
                        _activeNavIndex = 0; // Navigate back to Home feed tab
                      });
                    },
                  ),
                  const Text(
                    'Reels',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      shadows: [Shadow(color: Colors.black54, blurRadius: 4)],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.camera_alt_outlined, color: Colors.white, size: 26),
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (context) => const NewMediaScreen()),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildRestaurantsTab() {
    final List<Map<String, dynamic>> restaurants = _registeredRestaurants.map<Map<String, dynamic>>((rest) {
      final name = rest['username'] ?? 'Restaurant';
      final phone = rest['phoneNumber'] ?? '';
      final website = 'www.${name.toString().toLowerCase().replaceAll(' ', '')}.com';
      return {
        'name': name,
        'logo': 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150',
        'category': 'Restaurant / Café',
        'address': 'London, UK',
        'bio': 'Fresh deals & unique tastes from $name.',
        'phone': phone,
        'website': website,
      };
    }).toList();

    return SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Header (Location & Notifications)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
            child: Row(
              children: [
                const Icon(Icons.location_on, color: Color(0xFFE9610B), size: 28),
                const SizedBox(width: 6),
                const Text(
                  'London',
                  style: TextStyle(
                    color: Colors.black,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(width: 4),
                const Icon(Icons.keyboard_arrow_down, color: Colors.black, size: 24),
                const Spacer(),
                IconButton(
                  onPressed: () {},
                  icon: const Icon(Icons.notifications_none, color: Colors.black, size: 28),
                ),
              ],
            ),
          ),

          // 2. Section Title: "Restaurants" with orange underline indicator
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Restaurants',
                  style: TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.w900,
                    fontStyle: FontStyle.italic,
                    fontFamily: 'serif',
                    color: Colors.black,
                  ),
                ),
                const SizedBox(height: 4),
                Container(
                  width: 75,
                  height: 4,
                  color: const Color(0xFFE9610B),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // 3. Vertical Restaurants List
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
              physics: const BouncingScrollPhysics(),
              itemCount: restaurants.length,
              itemBuilder: (context, index) {
                final rest = restaurants[index];
                return GestureDetector(
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => BrandProfileScreen(
                          brandName: rest['name'],
                          brandLogo: rest['logo'],
                          bio: rest['bio'],
                          category: rest['category'],
                          phone: rest['phone'],
                          website: rest['website'],
                          email: rest['email'] ?? '',
                        ),
                      ),
                    );
                  },
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 16.0),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16.0),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.04),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    padding: const EdgeInsets.all(12.0),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Logo
                        Container(
                          width: 80,
                          height: 80,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.black12),
                            image: DecorationImage(
                              image: NetworkImage(rest['logo']),
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                        const SizedBox(width: 16),
                        // Information
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                rest['name'],
                                style: const TextStyle(
                                  color: Colors.black,
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  const Icon(Icons.restaurant_menu, size: 14, color: Colors.purple),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      rest['category'],
                                      style: const TextStyle(
                                        color: Colors.black54,
                                        fontSize: 13,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  const Icon(Icons.location_on, size: 14, color: Colors.blue),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      rest['address'],
                                      style: const TextStyle(
                                        color: Colors.black54,
                                        fontSize: 13,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              // Badges row
                              Row(
                                children: [
                                  const Icon(Icons.navigation, size: 13, color: Colors.redAccent),
                                  const SizedBox(width: 4),
                                  const Text('1.0 mi', style: TextStyle(color: Colors.black87, fontSize: 12, fontWeight: FontWeight.bold)),
                                  const SizedBox(width: 14),
                                  const Icon(Icons.person, size: 13, color: Colors.deepPurpleAccent),
                                  const SizedBox(width: 4),
                                  const Text('1.0 mi', style: TextStyle(color: Colors.black87, fontSize: 12, fontWeight: FontWeight.bold)),
                                  const SizedBox(width: 14),
                                  const Icon(Icons.local_offer, size: 13, color: Color(0xFF4CAF50)),
                                  const SizedBox(width: 4),
                                  const Text(
                                    '18 Deals',
                                    style: TextStyle(
                                      color: Color(0xFF4CAF50),
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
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
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProfileTab() {
    return FutureBuilder<SharedPreferences>(
      future: SharedPreferences.getInstance(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator(color: Colors.white));
        }
        
        final prefs = snapshot.data!;
        final String email = _profileEmail.isNotEmpty ? _profileEmail : (prefs.getString('userEmail') ?? 'user@example.com');
        final String name = _profileName.isNotEmpty ? _profileName : (prefs.getString('userName') ?? 'Lemma Rose');
        final String role = _profileRole.isNotEmpty ? _profileRole : (prefs.getString('userRole') ?? 'user');

        if (role == 'shopowner') {
          // --- Shop Owner Profile (Dark Theme) ---
          return Scaffold(
            backgroundColor: Colors.black,
            appBar: AppBar(
              backgroundColor: Colors.black,
              elevation: 0,
              title: Text(
                name,
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
              ),
              actions: [
                IconButton(
                  icon: const Icon(Icons.logout, color: Colors.redAccent),
                  onPressed: () async {
                    await prefs.clear();
                    if (!mounted) return;
                    Navigator.pushAndRemoveUntil(
                      context,
                      MaterialPageRoute(builder: (_) => const LoginScreen()),
                      (route) => false,
                    );
                  },
                ),
              ],
            ),
            body: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Row(
                      children: [
                        Container(
                          width: 80,
                          height: 80,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.white24,
                            image: DecorationImage(
                              image: NetworkImage(
                                _profilePhotoUrl.isNotEmpty
                                    ? _profilePhotoUrl
                                    : 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150',
                              ),
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                        const SizedBox(width: 24),
                        Expanded(
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceAround,
                            children: [
                              Column(
                                children: [
                                  Text(
                                    '${_profilePosts.length}',
                                    style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                                  ),
                                  const SizedBox(height: 4),
                                  const Text('Posts', style: TextStyle(color: Colors.white70, fontSize: 12)),
                                ],
                              ),
                              Column(
                                children: [
                                  Text(
                                    '${_profileReels.length}',
                                    style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                                  ),
                                  const SizedBox(height: 4),
                                  const Text('Reels', style: TextStyle(color: Colors.white70, fontSize: 12)),
                                ],
                              ),
                              GestureDetector(
                                onTap: () {
                                  if (_myUserId != null) {
                                    _showFollowListBottomSheet('followers', _myUserId!);
                                  }
                                },
                                child: Column(
                                  children: [
                                    Text(
                                      '$_followersCount',
                                      style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                                    ),
                                    const SizedBox(height: 4),
                                    const Text('Followers', style: TextStyle(color: Colors.white70, fontSize: 12)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _shopownerBio,
                          style: const TextStyle(color: Colors.white70, fontSize: 14, height: 1.3),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            const Icon(Icons.restaurant_menu, color: Colors.purpleAccent, size: 16),
                            const SizedBox(width: 8),
                            Text(
                              _shopownerCategory,
                              style: const TextStyle(color: Colors.white70, fontSize: 14),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            const Icon(Icons.phone, color: Colors.redAccent, size: 16),
                            const SizedBox(width: 8),
                            Text(
                              _shopownerPhone.isNotEmpty ? _shopownerPhone : 'Add Phone',
                              style: const TextStyle(color: Colors.white70, fontSize: 14),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            const Icon(Icons.link, color: Colors.orangeAccent, size: 16),
                            const SizedBox(width: 8),
                            Text(
                              _shopownerWebsite.isNotEmpty ? _shopownerWebsite : 'Add Website',
                              style: const TextStyle(color: Colors.blueAccent, fontSize: 14, decoration: TextDecoration.underline),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            const Icon(Icons.email, color: Colors.tealAccent, size: 16),
                            const SizedBox(width: 8),
                            Text(
                              email.isNotEmpty ? email : 'Add Email',
                              style: const TextStyle(color: Colors.white70, fontSize: 14),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            onPressed: () => _showEditProfileDialog(
                              name,
                              _shopownerBio,
                              _shopownerPhone,
                              _shopownerCategory,
                              _shopownerWebsite,
                              email,
                            ),
                            icon: const Icon(Icons.edit, size: 14, color: Colors.white),
                            label: const Text('Edit Profile', style: TextStyle(fontSize: 13, color: Colors.white, fontWeight: FontWeight.bold)),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFFE9610B),
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  Container(height: 1, color: Colors.white12),
                  
                  // Tab selection row
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      IconButton(
                        icon: Icon(
                          Icons.video_library_outlined,
                          color: _selectedProfileTab == 0 ? const Color(0xFFFFB800) : Colors.white54,
                          size: 26,
                        ),
                        onPressed: () {
                          setState(() {
                            _selectedProfileTab = 0;
                          });
                        },
                      ),
                      IconButton(
                        icon: Icon(
                          Icons.grid_on,
                          color: _selectedProfileTab == 1 ? const Color(0xFFFFB800) : Colors.white54,
                          size: 26,
                        ),
                        onPressed: () {
                          setState(() {
                            _selectedProfileTab = 1;
                          });
                        },
                      ),
                      IconButton(
                        icon: Icon(
                          _selectedProfileTab == 2 ? Icons.bookmark : Icons.bookmark_border,
                          color: _selectedProfileTab == 2 ? const Color(0xFFFFB800) : Colors.white54,
                          size: 26,
                        ),
                        onPressed: () {
                          _loadSavedReels();
                          setState(() {
                            _selectedProfileTab = 2;
                          });
                        },
                      ),
                    ],
                  ),
                  Container(height: 1, color: Colors.white12),

                  Builder(
                    builder: (context) {
                      if (_isLoadingProfileMedia) {
                        return const Center(
                          child: Padding(
                            padding: EdgeInsets.symmetric(vertical: 40.0),
                            child: CircularProgressIndicator(color: Color(0xFFFFB800)),
                          ),
                        );
                      }

                      if (_selectedProfileTab == 2) {
                        return _buildSavedReelsGrid();
                      }

                      final activeList = _selectedProfileTab == 0 ? _profileReels : _profilePosts;
                      if (activeList.isEmpty) {
                        return Center(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 60.0),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  _selectedProfileTab == 0 ? Icons.video_library_outlined : Icons.grid_on_outlined,
                                  color: Colors.white24,
                                  size: 48,
                                ),
                                Text(
                                  _selectedProfileTab == 0 ? 'No Reels shared yet' : 'No Posts shared yet',
                                  style: const TextStyle(color: Colors.white54, fontSize: 15),
                                ),
                              ],
                            ),
                          ),
                        );
                      }

                      return GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        padding: const EdgeInsets.all(2.0),
                        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 3,
                          crossAxisSpacing: 2.0,
                          mainAxisSpacing: 2.0,
                          childAspectRatio: 1.0,
                        ),
                        itemCount: activeList.length,
                        itemBuilder: (context, index) {
                          final List<String> foodPlaceholders = [
                            'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=300', // Burger
                            'https://images.unsplash.com/photo-1513104890138-7c749659a591?w=300', // Pizza
                            'https://images.unsplash.com/photo-1473093295043-cdd812d0e601?w=300', // Pasta
                            'https://images.unsplash.com/photo-1512621776951-a57141f2eefd?w=300', // Salad
                            'https://images.unsplash.com/photo-1551024601-bec78aea704b?w=300', // Dessert
                          ];

                          final item = activeList[index];
                          final rawImageUrl = item['imageUrl']?.toString() ?? '';
                          final rawVideoUrl = item['videoUrl']?.toString() ?? '';
                          final hasVideo = item['type'] == 'REEL' || rawVideoUrl.isNotEmpty;

                          String displayUrl = rawImageUrl;
                          final isVideoFile = displayUrl.toLowerCase().endsWith('.mp4') || displayUrl.toLowerCase().endsWith('.mov');
                          if (displayUrl.isEmpty || isVideoFile) {
                            displayUrl = rawVideoUrl;
                          }
                          if (displayUrl.isEmpty || displayUrl.toLowerCase().endsWith('.mp4') || displayUrl.toLowerCase().endsWith('.mov')) {
                            displayUrl = foodPlaceholders[index % foodPlaceholders.length];
                          }

                          return GestureDetector(
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (context) => ProfileReelsPlayerScreen(
                                    reels: activeList,
                                    initialIndex: index,
                                  ),
                                ),
                              );
                            },
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                Image.network(
                                  displayUrl,
                                  fit: BoxFit.cover,
                                  errorBuilder: (context, error, stackTrace) {
                                    return Container(
                                      color: Colors.grey[900],
                                      child: const Center(
                                        child: Icon(Icons.movie_creation_outlined, color: Colors.white38, size: 28),
                                      ),
                                    );
                                  },
                                ),
                                if (hasVideo)
                                  const Positioned(
                                    top: 8,
                                    right: 8,
                                    child: Icon(Icons.play_arrow, color: Colors.white, size: 20),
                                  ),
                              ],
                            ),
                          );
                        },
                      );
                    },
                  ),
                ],
              ),
            ),
          );
        } else {
          // --- Regular User/Customer Profile (Light Theme matching mockup) ---
          return Scaffold(
            backgroundColor: Colors.white,
            appBar: AppBar(
              backgroundColor: Colors.white,
              elevation: 0,
              leading: IconButton(
                icon: const Icon(Icons.arrow_back, color: Colors.black),
                onPressed: () {
                  setState(() {
                    _activeNavIndex = 0; // Go back to home feed tab
                  });
                },
              ),
              title: const Text(
                'Profile',
                style: TextStyle(
                  color: Colors.black,
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                  fontStyle: FontStyle.italic,
                  fontFamily: 'serif',
                ),
              ),
              centerTitle: true,
            ),
            body: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Profile photo, name, and phone/email row
                    Row(
                      children: [
                        Container(
                          width: 80,
                          height: 80,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            image: const DecorationImage(
                              image: NetworkImage('https://images.unsplash.com/photo-1494790108377-be9c29b29330?w=150'),
                              fit: BoxFit.cover,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withOpacity(0.05),
                                blurRadius: 10,
                                offset: const Offset(0, 4),
                              )
                            ],
                          ),
                        ),
                        const SizedBox(width: 16),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name,
                              style: const TextStyle(
                                color: Colors.black,
                                fontSize: 24,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              email.contains('@') ? '044 23 445 5775' : email, // show phone mockup fallback
                              style: const TextStyle(
                                color: Colors.black54,
                                fontSize: 16,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),

                    // Edit Profile & Dynamic Following Buttons row
                    Row(
                      children: [
                        Expanded(
                          child: GestureDetector(
                            onTap: () => _showEditProfileDialog(
                              name,
                              _shopownerBio,
                              _shopownerPhone,
                              _shopownerCategory,
                              _shopownerWebsite,
                              email,
                            ),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: Colors.black12, width: 1.5),
                              ),
                              child: const Center(
                                child: Text(
                                  'Edit Profile',
                                  style: TextStyle(
                                    color: Colors.black,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 16,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: GestureDetector(
                            onTap: () {
                              if (_myUserId != null) {
                                _showFollowListBottomSheet('following', _myUserId!);
                              }
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: Colors.black12, width: 1.5),
                              ),
                              child: Center(
                                child: Text(
                                  '$_followingCount Following',
                                  style: const TextStyle(
                                    color: Colors.black,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 16,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 36),

                    // Vertical Menu List Items
                    _buildCustomerMenuItem(Icons.bookmark_outline, 'Saved', () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const SavedReelsScreen()),
                      );
                    }),
                    _buildCustomerMenuItem(Icons.notifications_none, 'Notification', () {}),
                    _buildCustomerMenuItem(Icons.lock_outline, 'Account privacy', () {}),
                    _buildCustomerMenuItem(Icons.favorite_border, 'Favourites', () {}),
                    _buildCustomerMenuItem(Icons.logout, 'Logout', () async {
                      await prefs.clear();
                      if (!mounted) return;
                      Navigator.pushAndRemoveUntil(
                        context,
                        MaterialPageRoute(builder: (_) => const LoginScreen()),
                        (route) => false,
                      );
                    }),
                  ],
                ),
              ),
            ),
          );
        }
      },
    );
  }

  Widget _buildCustomerMenuItem(IconData icon, String title, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12.0),
        child: Row(
          children: [
            Icon(icon, color: Colors.black87, size: 24),
            const SizedBox(width: 16),
            Text(
              title,
              style: const TextStyle(
                color: Colors.black87,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isWhiteTheme = _activeNavIndex == 0;
    return Scaffold(
      backgroundColor: isWhiteTheme ? Colors.white : Colors.black,
      body: _buildBody(),
      bottomNavigationBar: _buildBottomNavigationBar(),
    );
  }

  Widget _buildBody() {
    switch (_activeNavIndex) {
      case 0:
        return _buildHomeFeedTab();
      case 1:
        return _buildReelsTab();
      case 2:
        return _buildHomeFeedTab();
      case 3:
        return _buildChatListTab();
      case 4:
        return _buildProfileTab();
      default:
        return _buildHomeFeedTab();
    }
  }

  Widget _buildChatListTab() {
    return Scaffold(
      backgroundColor: const Color(0xFF16181B),
      appBar: AppBar(
        backgroundColor: const Color(0xFF16181B),
        elevation: 0,
        title: const Text(
          'Messages',
          style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold),
        ),
      ),
      body: Builder(
        builder: (context) {
          if (!_isConversationsLoaded && _cachedConversationsList.isEmpty) {
            return const Center(child: CircularProgressIndicator(color: Color(0xFFE9610B)));
          }

          if (_cachedConversationsList.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Image.asset('assets/icons/ic_send.png', width: 64, height: 64, color: Colors.white24),
                  const SizedBox(height: 16),
                  const Text(
                    'No messages yet',
                    style: TextStyle(color: Colors.white70, fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Follow a shop and tap Message to start chatting!',
                    style: TextStyle(color: Colors.white38, fontSize: 13),
                  ),
                ],
              ),
            );
          }

          return RefreshIndicator(
            onRefresh: () async {
              if (mounted) setState(() {});
            },
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(vertical: 8),
              itemCount: _cachedConversationsList.length,
              separatorBuilder: (_, __) => const Divider(color: Colors.white10, height: 1, indent: 70),
              itemBuilder: (context, index) {
                final item = _cachedConversationsList[index];
                final partner = item['username']?.toString() ?? 'Shop';
                final lastMsg = item['lastMessage']?.toString() ?? '';
                final unread = item['unread'] == true;
                final String timeStr = _formatChatTimestamp(item['createdAt']?.toString());

                return ListTile(
                  leading: CircleAvatar(
                    radius: 24,
                    backgroundColor: const Color(0xFFE9610B),
                    child: Text(
                      partner.isNotEmpty ? partner.substring(0, 1).toUpperCase() : 'S',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18),
                    ),
                  ),
                  title: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        partner,
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                      if (timeStr.isNotEmpty)
                        Text(
                          timeStr,
                          style: TextStyle(
                            color: unread ? const Color(0xFFE9610B) : Colors.white38,
                            fontSize: 12,
                            fontWeight: unread ? FontWeight.bold : FontWeight.normal,
                          ),
                        ),
                    ],
                  ),
                  subtitle: Text(
                    lastMsg,
                    style: TextStyle(
                      color: unread ? Colors.white : Colors.white54,
                      fontWeight: unread ? FontWeight.bold : FontWeight.normal,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: unread
                      ? Container(
                          width: 10,
                          height: 10,
                          decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFFE9610B)),
                        )
                      : const Icon(Icons.arrow_forward_ios, color: Colors.white24, size: 14),
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => DirectChatScreen(
                          targetUsername: partner,
                          targetUserPhoto: '',
                          targetRole: 'shopowner',
                        ),
                      ),
                    ).then((_) {
                      if (mounted) setState(() {});
                    });
                  },
                );
              },
            ),
          );
        },
      ),
    );
  }

  Widget _buildBottomNavigationBar() {
    final bool isHome = _activeNavIndex == 0;
    final Color activeColor = isHome ? const Color(0xFFE9610B) : Colors.white;
    final Color inactiveColor = isHome ? Colors.black45 : Colors.white.withOpacity(0.5);
    final Color barBg = isHome ? Colors.white : Colors.black;

    return Container(
      color: barBg,
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: SafeArea(
        top: false,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _buildNavItem(0, Icons.home, Icons.home_outlined, activeColor, inactiveColor),
            _buildNavItem(1, Icons.play_circle_filled, Icons.play_circle_outline, activeColor, inactiveColor),
            _userRole == 'shopowner'
                ? _buildCreateButton()
                : _buildNavItem(2, Icons.search, Icons.search, activeColor, inactiveColor),
            Stack(
              clipBehavior: Clip.none,
              children: [
                _buildNavItem(3, Icons.chat_bubble, Icons.chat_bubble_outline, activeColor, inactiveColor, svgAsset: 'assets/icons/chat.svg'),
                if (_unreadChatCount > 0)
                  Positioned(
                    right: 2,
                    top: 2,
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: const BoxDecoration(
                        color: Color(0xFFFF3B30),
                        shape: BoxShape.circle,
                      ),
                      constraints: const BoxConstraints(
                        minWidth: 16,
                        minHeight: 16,
                      ),
                      child: Text(
                        '$_unreadChatCount',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
              ],
            ),
            _buildNavItem(4, Icons.person, Icons.person_outline, activeColor, inactiveColor),
          ],
        ),
      ),
    );
  }

  Widget _buildNavItem(int index, IconData selectedIcon, IconData outlineIcon, Color activeCol, Color inactiveCol, {String? svgAsset}) {
    final bool isActive = _activeNavIndex == index;
    return GestureDetector(
      onTap: () {
        setState(() {
          _activeNavIndex = index;
        });
        if (index == 4) {
          _fetchProfileStats();
          _fetchUserReelsAndPosts();
        }
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6.0),
        child: svgAsset != null
            ? SvgPicture.asset(
                svgAsset,
                width: 26,
                height: 26,
                colorFilter: ColorFilter.mode(isActive ? activeCol : inactiveCol, BlendMode.srcIn),
              )
            : Icon(
                isActive ? selectedIcon : outlineIcon,
                color: isActive ? activeCol : inactiveCol,
                size: 28,
              ),
      ),
    );
  }

  Widget _buildCreateButton() {
    return GestureDetector(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (context) => const NewMediaScreen()),
        );
      },
      child: Container(
        width: 48,
        height: 32,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
        ),
        child: const Center(
          child: Icon(
            Icons.add,
            color: Colors.black,
            size: 22,
          ),
        ),
      ),
    );
  }

  void _showUploadPickerSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        padding: const EdgeInsets.all(24),
        decoration: const BoxDecoration(
          color: Color(0xFF1C1C1E),
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 24),
            const Text(
              'Create Reel',
              style: TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            ListTile(
              leading: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.05),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.videocam_outlined, color: Colors.white),
              ),
              title: const Text('Record Video', style: TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Camera recorder placeholder opened')),
                );
              },
            ),
            const Divider(color: Colors.white12),
            ListTile(
              leading: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.05),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.video_library_outlined, color: Colors.white),
              ),
              title: const Text('Upload from Gallery', style: TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Gallery selector placeholder opened')),
                );
              },
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  void _showPostOptions(BuildContext context, Map<String, dynamic> post) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1C1C1E),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (context) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.delete_outline, color: Colors.redAccent),
                title: const Text('Delete Post', style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold)),
                onTap: () async {
                  Navigator.pop(context);
                  final id = post['id'];
                  if (id == null) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Cannot delete: Missing post ID')),
                    );
                    return;
                  }
                  
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Deleting post...'), duration: Duration(seconds: 1)),
                  );

                  try {
                    final response = await http.delete(
                      Uri.parse('${ApiConfig.baseUrl}/user/reels/$id'),
                    );
                    if (response.statusCode == 200) {
                      setState(() {
                        _homeFeedData.removeWhere((item) => item['id'] == id);
                        _reelsData.removeWhere((item) => item['id'] == id);
                      });
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Post deleted successfully')),
                      );
                    } else {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Failed to delete post: ${response.statusCode}')),
                      );
                    }
                  } catch (e) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Error: $e')),
                    );
                  }
                },
              ),
              ListTile(
                leading: const Icon(Icons.close, color: Colors.white70),
                title: const Text('Cancel', style: TextStyle(color: Colors.white70)),
                onTap: () => Navigator.pop(context),
              ),
            ],
          ),
        );
      },
    );
  }
}

class FeedPostLikeButton extends StatefulWidget {
  final Map<String, dynamic> post;

  const FeedPostLikeButton({Key? key, required this.post}) : super(key: key);

  @override
  State<FeedPostLikeButton> createState() => _FeedPostLikeButtonState();
}

class _FeedPostLikeButtonState extends State<FeedPostLikeButton> {
  bool _isLiked = false;
  int _likesCount = 0;

  @override
  void initState() {
    super.initState();
    _isLiked = widget.post['isLiked'] == true;
    final rawLikes = widget.post['likes']?.toString() ?? '0';
    _likesCount = int.tryParse(rawLikes) ?? 0;
    if (_likesCount >= 6000) _likesCount = 0;
    _loadLikedState();
  }

  void _loadLikedState() async {
    final postId = widget.post['id'];
    if (postId != null) {
      final prefs = await SharedPreferences.getInstance();
      if (_likesCount == 0) {
        await prefs.remove('liked_reel_$postId');
        if (mounted) {
          setState(() {
            _isLiked = false;
          });
        }
      } else {
        final localLiked = prefs.getBool('liked_reel_$postId');
        if (localLiked != null && mounted) {
          setState(() {
            _isLiked = localLiked;
          });
        }
      }
    }
  }

  void _handleLikeTap() {
    setState(() {
      _isLiked = !_isLiked;
      if (_isLiked) {
        _likesCount++;
      } else {
        if (_likesCount > 0) _likesCount--;
      }
    });
    _syncLikeWithApi();
  }

  Future<void> _syncLikeWithApi() async {
    final postId = widget.post['id'];
    if (postId != null) {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool('liked_reel_$postId', _isLiked);

        widget.post['isLiked'] = _isLiked;
        widget.post['likes'] = _likesCount.toString();

        final currentUsername = prefs.getString('userName') ?? prefs.getString('username') ?? 'balt.user';
        final currentPhoto = prefs.getString('userPhoto') ?? prefs.getString('profilePhoto') ?? '';

        final token = prefs.getString('jwtToken') ?? prefs.getString('auth_token');
        final response = await http.post(
          Uri.parse('${ApiConfig.baseUrl}/user/reels/$postId/like'),
          headers: {
            if (token != null) 'Authorization': 'Bearer $token',
            'Content-Type': 'application/json',
          },
          body: jsonEncode({
            'action': _isLiked ? 'like' : 'unlike',
            'isLiked': _isLiked,
            'username': currentUsername,
            'userPhoto': currentPhoto,
            'name': currentUsername,
          }),
        );

        if (response.statusCode == 200) {
          final resData = jsonDecode(response.body);
          final serverLikes = resData['likes'] ?? resData['likesCount'];
          if (serverLikes != null) {
            final parsedServerLikes = int.tryParse(serverLikes.toString()) ?? _likesCount;
            if (mounted) {
              setState(() {
                _likesCount = parsedServerLikes;
                widget.post['likes'] = parsedServerLikes.toString();
                widget.post['isLiked'] = _isLiked;
              });
            }
          }
        }
      } catch (e) {
        debugPrint('Feed post like sync error: $e');
      }
    }
  }

  String _formatNumber(int count) {
    if (count >= 1000000) {
      return '${(count / 1000000).toStringAsFixed(1)}M';
    } else if (count >= 1000) {
      return '${(count / 1000).toStringAsFixed(1)}K';
    }
    return count.toString();
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onTap: _handleLikeTap,
          behavior: HitTestBehavior.opaque,
          child: Icon(
            _isLiked ? Icons.favorite : Icons.favorite_border,
            color: _isLiked ? Colors.redAccent : Colors.black,
            size: 28,
          ),
        ),
        const SizedBox(width: 6),
        GestureDetector(
          onTap: () {
            _showLikesAndPlaysBottomSheet(context, widget.post, _likesCount);
          },
          behavior: HitTestBehavior.opaque,
          child: Text(
            _formatNumber(_likesCount),
            style: const TextStyle(
              color: Colors.black,
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ],
    );
  }
}

void _showLikesAndPlaysBottomSheet(BuildContext context, Map<String, dynamic> reelData, int likesCount) {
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

  @override
  void initState() {
    super.initState();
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
    final reelId = widget.reelData['id'];
    if (reelId != null) {
      try {
        final url = '${ApiConfig.baseUrl}/user/reels/$reelId/likers';
        final response = await http.get(Uri.parse(url));
        if (response.statusCode == 200) {
          final List<dynamic> rawList = jsonDecode(response.body);
          final List<Map<String, dynamic>> list = rawList.map((item) => {
            'username': item['username'] ?? 'balt.user',
            'name': item['name'] ?? item['username'] ?? 'Balt User',
            'userPhoto': item['userPhoto'] ?? '',
          }).toList();

          if (mounted) {
            setState(() {
              _allLikers = list;
              _filteredLikers = list;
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
                '${widget.likesCount}',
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
                            onTap: () {
                              Navigator.pop(context);
                              // Open user shop/profile detail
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
                            },
                          );
                        },
                      )),
          ),
        ],
      ),
    );
  }
}

void _showShareBottomSheet(BuildContext context, Map<String, dynamic> reelData) {
  final reelId = reelData['id']?.toString() ?? '1';
  final username = reelData['username']?.toString() ?? 'balt.user';
  final deepLinkUrl = '${ApiConfig.baseUrl}/reel/$reelId';
  final shareMessage = 'Watch Reel by @$username on Balt App! 🎬✨\n$deepLinkUrl';

  showModalBottomSheet(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (context) {
      return Container(
        padding: const EdgeInsets.all(20.0),
        decoration: const BoxDecoration(
          color: Color(0xFF16181B), // Dark bottom sheet background
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Top Drag Handle
            Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Share to',
              style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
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
                      backgroundColor: const Color(0xFF22252B),
                      shape: const RoundedRectangleBorder(
                        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
                      ),
                      builder: (ctx) {
                        return Container(
                          padding: const EdgeInsets.all(16),
                          height: 350,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Send Reel via Message',
                                style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                              ),
                              Expanded(
                                child: FutureBuilder<http.Response>(
                                  future: http.get(Uri.parse('${ApiConfig.baseUrl}/auth/restaurants')),
                                  builder: (c, snapshot) {
                                    if (!snapshot.hasData) {
                                      return const Center(child: CircularProgressIndicator(color: Color(0xFFE9610B)));
                                    }
                                    List<dynamic> usersList = [];
                                    try {
                                      usersList = jsonDecode(snapshot.data!.body);
                                    } catch (_) {}

                                    if (usersList.isEmpty) {
                                      return const Center(child: Text('No users found', style: TextStyle(color: Colors.white70)));
                                    }

                                    return ListView.builder(
                                      itemCount: usersList.length,
                                      itemBuilder: (c, i) {
                                        final item = usersList[i];
                                        final targetUser = (item['username'] ?? item['name'] ?? '').toString();
                                        if (targetUser.isEmpty || targetUser == currentUsername) return const SizedBox.shrink();

                                        return ListTile(
                                          leading: CircleAvatar(
                                            backgroundColor: const Color(0xFFE9610B),
                                            child: Text(targetUser[0].toUpperCase(), style: const TextStyle(color: Colors.white)),
                                          ),
                                          title: Text(targetUser, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                                          trailing: Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFE9610B),
                                              borderRadius: BorderRadius.circular(20),
                                            ),
                                            child: const Text('Send', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
                                          ),
                                          onTap: () async {
                                            Navigator.pop(ctx);
                                            try {
                                              final videoUrl = reelData['videoUrl'] ?? reelData['mediaUrl'] ?? '';
                                              final imageUrl = reelData['imageUrl'] ?? reelData['productImage'] ?? reelData['thumbnail'] ?? '';
                                              final caption = reelData['caption'] ?? 'Watch awesome reel!';
                                              final originalAuthor = reelData['username'] ?? reelData['userName'] ?? username;
                                              final authorPhoto = reelData['userPhoto'] ?? reelData['user_photo'] ?? '';
                                              final thumbUrl = (imageUrl.toString().isNotEmpty && imageUrl.toString().startsWith('http')) ? imageUrl : videoUrl;
                                              await http.post(
                                                Uri.parse('${ApiConfig.baseUrl}/user/chat/send'),
                                                headers: {'Content-Type': 'application/json'},
                                                body: jsonEncode({
                                                  'sender': currentUsername,
                                                  'receiver': targetUser,
                                                  'messageText': '🎬 Reel by @$originalAuthor: $caption\n$deepLinkUrl',
                                                  'imageUrl': thumbUrl,
                                                  'videoUrl': videoUrl,
                                                  'authorUsername': originalAuthor,
                                                  'authorPhoto': authorPhoto,
                                                }),
                                              );
                                              if (context.mounted) {
                                                ScaffoldMessenger.of(context).showSnackBar(
                                                  SnackBar(content: Text('Reel sent to @$targetUser! 🚀')),
                                                );
                                              }
                                            } catch (e) {
                                              debugPrint("Send reel chat error: $e");
                                            }
                                          },
                                        );
                                      },
                                    );
                                  },
                                ),
                              ),
                            ],
                          ),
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
                          color: Color(0xFFE9610B), // Balt Orange
                        ),
                        child: const Icon(Icons.send_rounded, color: Colors.white, size: 26),
                      ),
                      const SizedBox(height: 8),
                      const Text('Direct Chat', style: TextStyle(color: Colors.white70, fontSize: 13)),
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
                          color: Color(0xFF25D366), // WhatsApp Green
                        ),
                        child: const Icon(Icons.chat_bubble, color: Colors.white, size: 28),
                      ),
                      const SizedBox(height: 8),
                      const Text('WhatsApp', style: TextStyle(color: Colors.white70, fontSize: 13)),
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
                          color: Color(0xFF4F98FF), // Accent Blue
                        ),
                        child: const Icon(Icons.share, color: Colors.white, size: 28),
                      ),
                      const SizedBox(height: 8),
                      const Text('More Apps', style: TextStyle(color: Colors.white70, fontSize: 13)),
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
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: Color(0xFF3A3D44),
                        ),
                        child: const Icon(Icons.link, color: Colors.white, size: 28),
                      ),
                      const SizedBox(height: 8),
                      const Text('Copy Link', style: TextStyle(color: Colors.white70, fontSize: 13)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
          ],
        ),
      );
    },
  );
}

void _showCommentsBottomSheet(BuildContext context, Map<String, dynamic> reelData) {
  showModalBottomSheet(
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

    final commentText = text.trim();
    _commentController.clear();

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

      if (response.statusCode == 200) {
        final resData = jsonDecode(response.body);
        final totalCount = resData['totalComments'];
        if (totalCount != null) {
          widget.reelData['comments'] = totalCount.toString();
        }
        _fetchComments();
      }
    } catch (e) {
      debugPrint('Post comment error: $e');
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

    return Container(
      height: MediaQuery.of(context).size.height * 0.78,
      margin: EdgeInsets.only(bottom: bottomInset),
      decoration: const BoxDecoration(
        color: Color(0xFF16181B), // Dark background matching screenshot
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
              color: Colors.white24,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 12),

          // 2. Threaded Comments List View
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: Colors.white38))
                : (topLevelComments.isEmpty
                    ? const Center(
                        child: Text(
                          'No comments yet.\nBe the first to comment!',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.white38, fontSize: 14),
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
          Container(
            height: 42,
            padding: const EdgeInsets.symmetric(horizontal: 16.0),
            color: const Color(0xFF16181B),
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
          if (_replyToUsername != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 6.0),
              color: const Color(0xFF22252B),
              child: Row(
                children: [
                  Text(
                    'Replying to @$_replyToUsername',
                    style: const TextStyle(color: Color(0xFF4F98FF), fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  const Spacer(),
                  GestureDetector(
                    onTap: () {
                      setState(() {
                        _replyToParentId = null;
                        _replyToUsername = null;
                      });
                    },
                    child: const Icon(Icons.close, color: Colors.white54, size: 18),
                  ),
                ],
              ),
            ),

          // 4. Bottom Input Bar Area
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14.0, vertical: 8.0),
              color: const Color(0xFF16181B),
              child: Row(
                children: [
                  // Current User Circle Avatar
                  CircleAvatar(
                    radius: 18,
                    backgroundColor: Colors.grey[800],
                    backgroundImage: _currentUserPhoto.isNotEmpty && _currentUserPhoto.startsWith('http')
                        ? NetworkImage(_currentUserPhoto)
                        : null,
                    child: _currentUserPhoto.isEmpty || !_currentUserPhoto.startsWith('http')
                        ? const Icon(Icons.person, color: Colors.white70, size: 18)
                        : null,
                  ),
                  const SizedBox(width: 10),

                  // Pill Input Field
                  Expanded(
                    child: Container(
                      height: 44,
                      padding: const EdgeInsets.symmetric(horizontal: 14.0),
                      decoration: BoxDecoration(
                        color: const Color(0xFF2C2F36), // Input pill background from screenshot
                        borderRadius: BorderRadius.circular(22),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _commentController,
                              focusNode: _focusNode,
                              style: const TextStyle(color: Colors.white, fontSize: 14),
                              decoration: InputDecoration(
                                hintText: _replyToUsername != null ? 'Add a reply...' : 'What do you think of this?',
                                hintStyle: const TextStyle(color: Colors.white38, fontSize: 14),
                                border: InputBorder.none,
                                isDense: true,
                              ),
                              onSubmitted: (val) => _postComment(val),
                            ),
                          ),
                          const Icon(Icons.image_outlined, color: Colors.white54, size: 22),
                          const SizedBox(width: 10),
                          const Icon(Icons.sentiment_satisfied_alt, color: Colors.white54, size: 22),
                          const SizedBox(width: 6),
                          GestureDetector(
                            onTap: () => _postComment(_commentController.text),
                            child: const Icon(Icons.send_rounded, color: Color(0xFFE9610B), size: 22),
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

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Avatar
          CircleAvatar(
            radius: isReply ? 16 : 18,
            backgroundColor: Colors.grey[800],
            backgroundImage: userPhoto.isNotEmpty && userPhoto.startsWith('http')
                ? NetworkImage(userPhoto)
                : null,
            child: userPhoto.isEmpty || !userPhoto.startsWith('http')
                ? Icon(Icons.person, color: Colors.white70, size: isReply ? 14 : 16)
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
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(width: 6),
                    const Text(
                      '3h',
                      style: TextStyle(color: Colors.white38, fontSize: 12),
                    ),
                    if (isAuthor) ...[
                      const SizedBox(width: 6),
                      const Text(
                        '• Author',
                        style: TextStyle(color: Colors.white54, fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 3),

                // Comment Text (with soft blue @mention styling matching screenshot)
                RichText(
                  text: TextSpan(
                    style: const TextStyle(color: Colors.white, fontSize: 14, height: 1.3),
                    children: [
                      if (mentionPart.isNotEmpty)
                        TextSpan(
                          text: '$mentionPart ',
                          style: const TextStyle(color: Color(0xFF4F98FF), fontWeight: FontWeight.w600),
                        ),
                      TextSpan(text: restText),
                    ],
                  ),
                ),
                // Action Links (Reply & See translation) - Only for top-level comments
                if (!isReply) ...[
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      GestureDetector(
                        onTap: () {
                          if (commentId != null) {
                            _startReply(commentId, username);
                          }
                        },
                        child: const Text(
                          'Reply',
                          style: TextStyle(color: Colors.white54, fontSize: 12, fontWeight: FontWeight.bold),
                        ),
                      ),
                      const SizedBox(width: 16),
                      const Text(
                        'See translation',
                        style: TextStyle(color: Colors.white38, fontSize: 12),
                      ),
                    ],
                  ),
                ],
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
                    color: isLiked ? Colors.redAccent : Colors.white38,
                    size: 16,
                  ),
                  if (likesCount > 0) ...[
                    const SizedBox(height: 2),
                    Text(
                      '$likesCount',
                      style: const TextStyle(color: Colors.white38, fontSize: 11),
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

class FeedPostSaveButton extends StatefulWidget {
  final Map<String, dynamic> post;

  const FeedPostSaveButton({Key? key, required this.post}) : super(key: key);

  @override
  State<FeedPostSaveButton> createState() => _FeedPostSaveButtonState();
}

class _FeedPostSaveButtonState extends State<FeedPostSaveButton> {
  bool _isSaved = false;

  @override
  void initState() {
    super.initState();
    _loadSavedState();
  }

  void _loadSavedState() async {
    final postId = widget.post['id'];
    if (postId != null) {
      final prefs = await SharedPreferences.getInstance();
      final localSaved = prefs.getBool('saved_reel_$postId') == true;
      if (mounted) {
        setState(() {
          _isSaved = localSaved;
        });
      }
    }
  }

  void _handleSaveTap() async {
    final postId = widget.post['id'];
    if (postId == null) return;

    setState(() {
      _isSaved = !_isSaved;
    });

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('saved_reel_$postId', _isSaved);

      final savedJson = prefs.getString('saved_reels_json');
      List<Map<String, dynamic>> currentSaved = [];
      if (savedJson != null && savedJson.isNotEmpty) {
        try {
          final List<dynamic> decoded = jsonDecode(savedJson);
          currentSaved = List<Map<String, dynamic>>.from(decoded);
        } catch (_) {}
      }

      final existingIndex = currentSaved.indexWhere((r) => r['id'].toString() == postId.toString());
      if (_isSaved) {
        if (existingIndex < 0) {
          currentSaved.add(widget.post);
        }
      } else {
        if (existingIndex >= 0) {
          currentSaved.removeAt(existingIndex);
        }
      }
      await prefs.setString('saved_reels_json', jsonEncode(currentSaved));

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_isSaved ? 'Post saved to profile!' : 'Post removed from saved!'),
            duration: const Duration(seconds: 1),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      debugPrint('Save post error: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: _handleSaveTap,
      behavior: HitTestBehavior.opaque,
      child: Icon(
        _isSaved ? Icons.bookmark : Icons.bookmark_border,
        color: _isSaved ? const Color(0xFFE9610B) : Colors.black,
        size: 26,
      ),
    );
  }
}

class FeedPostFollowButton extends StatefulWidget {
  static final ValueNotifier<Map<String, dynamic>?> globalFollowNotifier = ValueNotifier<Map<String, dynamic>?>(null);

  final String targetUsername;
  final String? userPhoto;
  final bool isDarkTheme;

  const FeedPostFollowButton({
    Key? key,
    required this.targetUsername,
    this.userPhoto,
    this.isDarkTheme = false,
  }) : super(key: key);

  @override
  State<FeedPostFollowButton> createState() => _FeedPostFollowButtonState();
}

class _FeedPostFollowButtonState extends State<FeedPostFollowButton> {
  bool _isFollowing = false;
  bool _isMe = false;
  int? _targetUserId;

  @override
  void initState() {
    super.initState();
    _checkFollowStatus();
    FeedPostFollowButton.globalFollowNotifier.addListener(_onGlobalFollowChanged);
  }

  @override
  void dispose() {
    FeedPostFollowButton.globalFollowNotifier.removeListener(_onGlobalFollowChanged);
    super.dispose();
  }

  void _onGlobalFollowChanged() {
    final event = FeedPostFollowButton.globalFollowNotifier.value;
    if (event != null && mounted) {
      final uname = event['username']?.toString();
      final isF = event['isFollowing'] == true;
      if (uname != null && uname.trim().toLowerCase() == widget.targetUsername.trim().toLowerCase()) {
        setState(() {
          _isFollowing = isF;
        });
      }
    }
  }

  Future<void> _checkFollowStatus() async {
    final prefs = await SharedPreferences.getInstance();
    final currentUsername = prefs.getString('userName') ?? prefs.getString('username') ?? '';
    if (currentUsername.isNotEmpty && widget.targetUsername.isNotEmpty &&
        currentUsername.trim().toLowerCase() == widget.targetUsername.trim().toLowerCase()) {
      if (mounted) setState(() => _isMe = true);
      return;
    }
    final isFollowedLocally = prefs.getBool('following_${widget.targetUsername}') == true;
    if (mounted) {
      setState(() {
        _isFollowing = isFollowedLocally;
      });
    }

    try {
      final token = prefs.getString('jwtToken') ?? prefs.getString('auth_token');
      if (widget.targetUsername.isNotEmpty) {
        final userResponse = await http.get(
          Uri.parse('${ApiConfig.baseUrl}/auth/user-by-name/${Uri.encodeComponent(widget.targetUsername)}'),
        );
        if (userResponse.statusCode == 200) {
          final userData = jsonDecode(userResponse.body);
          _targetUserId = userData['id'];

          if (_targetUserId != null && token != null) {
            final statusResponse = await http.get(
              Uri.parse('${ApiConfig.baseUrl}/auth/follow-status/$_targetUserId'),
              headers: {'Authorization': 'Bearer $token'},
            );
            if (statusResponse.statusCode == 200) {
              final statusData = jsonDecode(statusResponse.body);
              final isF = (statusData['following'] == true) || isFollowedLocally;
              await prefs.setBool('following_${widget.targetUsername}', isF);
              if (mounted) {
                setState(() {
                  _isFollowing = isF;
                });
              }
            }
          }
        }
      }
    } catch (_) {}
  }

  Future<void> _toggleFollow() async {
    final newStatus = !_isFollowing;
    setState(() {
      _isFollowing = newStatus;
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('following_${widget.targetUsername}', newStatus);

    final countKey = 'follower_count_${widget.targetUsername}';
    final currentCount = prefs.getInt(countKey) ?? 0;
    if (newStatus) {
      await prefs.setInt(countKey, currentCount + 1 > 0 ? currentCount + 1 : 1);
    } else {
      await prefs.setInt(countKey, currentCount > 0 ? currentCount - 1 : 0);
    }

    FeedPostFollowButton.globalFollowNotifier.value = {
      'username': widget.targetUsername,
      'isFollowing': newStatus,
      'userPhoto': widget.userPhoto,
    };

    try {
      final token = prefs.getString('jwtToken') ?? prefs.getString('auth_token');
      if (_targetUserId == null && widget.targetUsername.isNotEmpty) {
        final userResponse = await http.get(
          Uri.parse('${ApiConfig.baseUrl}/auth/user-by-name/${Uri.encodeComponent(widget.targetUsername)}'),
        );
        if (userResponse.statusCode == 200) {
          final userData = jsonDecode(userResponse.body);
          _targetUserId = userData['id'];
        }
      }

      if (_targetUserId != null && token != null) {
        final url = newStatus
            ? '${ApiConfig.baseUrl}/auth/follow'
            : '${ApiConfig.baseUrl}/auth/unfollow';

        await http.post(
          Uri.parse(url),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $token',
          },
          body: jsonEncode({'followingId': _targetUserId}),
        );
      }
    } catch (e) {
      debugPrint("Follow toggle error: $e");
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isMe) return const SizedBox.shrink();

    final Color buttonBg = _isFollowing
        ? (widget.isDarkTheme ? Colors.white24 : const Color(0xFFEFEFEF))
        : const Color(0xFF262626);

    final Color textColor = _isFollowing
        ? (widget.isDarkTheme ? Colors.white : Colors.black)
        : Colors.white;

    return GestureDetector(
      onTap: _toggleFollow,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
        decoration: BoxDecoration(
          color: buttonBg,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          _isFollowing ? 'Following' : 'Follow',
          style: TextStyle(
            color: textColor,
            fontSize: 13,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }
}

extension _HomeScreenPostBuilder on _HomeScreenState {
  Widget _buildDynamicFeedPost(Map<String, dynamic> post) {
    final username = post['username'] ?? 'balt.user';
    final captionText = post['caption'] ?? '';
    final videoUrl = post['videoUrl']?.toString() ?? '';
    final imageUrl = post['imageUrl']?.toString() ?? '';
    final userPhoto = post['userPhoto'] ?? 'https://res.cloudinary.com/ddpoints/f_auto,q_auto,w_100/empty_user.png';

    final location = (post['location'] ?? '').toString();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Post Header
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.grey[200],
                  image: DecorationImage(
                    image: NetworkImage(userPhoto),
                    fit: BoxFit.cover,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    username,
                    style: const TextStyle(
                      color: Colors.black,
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                  if (location.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      location,
                      style: const TextStyle(
                        color: Colors.black54,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ],
              ),
              const Spacer(),
              FeedPostFollowButton(targetUsername: username, userPhoto: userPhoto),
              const SizedBox(width: 4),
              IconButton(
                icon: const Icon(Icons.more_horiz, color: Colors.black),
                onPressed: () => _showPostOptions(context, post),
              ),
            ],
          ),
        ),

        // Post Media
        AspectRatio(
          aspectRatio: 9 / 16, // Instagram vertical video ratio
          child: videoUrl.isNotEmpty
              ? ClipRRect(
                  child: FeedVideoPlayerCard(videoUrl: videoUrl),
                )
              : (imageUrl.isNotEmpty
                  ? Image.network(imageUrl, fit: BoxFit.cover)
                  : Container(color: Colors.grey[300])),
        ),

        // Action Buttons Row
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
          child: Row(
            children: [
              FeedPostLikeButton(post: post),
              const SizedBox(width: 16),
              GestureDetector(
                onTap: () => _showCommentsBottomSheet(context, post),
                child: Row(
                  children: [
                    SvgPicture.asset('assets/icons/chat.svg', width: 24, height: 24, colorFilter: const ColorFilter.mode(Colors.black, BlendMode.srcIn)),
                    const SizedBox(width: 6),
                    Text(
                      post['comments']?.toString() ?? '0',
                      style: const TextStyle(color: Colors.black, fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              SvgPicture.asset('assets/icons/seen.svg', width: 24, height: 24, colorFilter: const ColorFilter.mode(Colors.black, BlendMode.srcIn)),
              const SizedBox(width: 6),
              Text(
                post['views']?.toString() ?? '1',
                style: const TextStyle(color: Colors.black, fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(width: 16),
              GestureDetector(
                onTap: () => _showShareBottomSheet(context, post),
                child: Row(
                  children: [
                    SvgPicture.asset('assets/icons/send.svg', width: 24, height: 24, colorFilter: const ColorFilter.mode(Colors.black, BlendMode.srcIn)),
                    const SizedBox(width: 6),
                    Text(
                      post['shares']?.toString() ?? '0',
                      style: const TextStyle(color: Colors.black, fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              FeedPostSaveButton(post: post),
            ],
          ),
        ),

        // Caption
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0),
          child: RichText(
            text: TextSpan(
              style: const TextStyle(color: Colors.black87, fontSize: 14, height: 1.3),
              children: [
                TextSpan(
                  text: '$username ',
                  style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.black),
                ),
                TextSpan(text: captionText),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        const Divider(color: Colors.black12, height: 1),
        const SizedBox(height: 10),
      ],
    );
  }
}

class ReelPlayer extends StatefulWidget {
  final Map<String, dynamic> reelData;
  final bool isFocused;

  const ReelPlayer({
    super.key,
    required this.reelData,
    required this.isFocused,
  });

  @override
  State<ReelPlayer> createState() => _ReelPlayerState();
}

class _ReelPlayerState extends State<ReelPlayer> {
  VideoPlayerController? _controller;
  AudioPlayer? _bgAudioPlayer;
  bool _isInitialized = false;
  bool _isSaved = false;
  bool _isLiked = false;
  int _likesCount = 0;
  bool _showHeartAnimation = false;
  bool _showPlayOverlay = false;
  bool _userPaused = false;
  List<Map<String, dynamic>> _videoClipsData = [];
  int _currentClipIndex = 0;

  @override
  void initState() {
    super.initState();
    _isLiked = widget.reelData['isLiked'] == true;
    final rawLikes = widget.reelData['likes']?.toString() ?? '0';
    _likesCount = int.tryParse(rawLikes) ?? 0;
    if (_likesCount >= 6000) _likesCount = 0;
    _loadLikedState();
    _loadSavedState();

    final rawClips = widget.reelData['videoClips'] as List<dynamic>?;
    if (rawClips != null && rawClips.isNotEmpty) {
      _videoClipsData = List<Map<String, dynamic>>.from(rawClips);
    }
    if (widget.reelData['type'] != 'POST') {
      _initializeVideo();
    }
    _initializeAudio();
  }

  void _loadSavedState() async {
    final reelId = widget.reelData['id'];
    if (reelId != null) {
      final prefs = await SharedPreferences.getInstance();
      final isSavedLocal = prefs.getBool('saved_reel_$reelId') == true;
      if (mounted) {
        setState(() {
          _isSaved = isSavedLocal;
        });
      }
    }
  }

  void _handleSaveTap() async {
    final reelId = widget.reelData['id'];
    if (reelId == null) return;

    setState(() {
      _isSaved = !_isSaved;
    });

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('saved_reel_$reelId', _isSaved);

      final savedJson = prefs.getString('saved_reels_json');
      List<Map<String, dynamic>> currentSaved = [];
      if (savedJson != null && savedJson.isNotEmpty) {
        try {
          final List<dynamic> decoded = jsonDecode(savedJson);
          currentSaved = List<Map<String, dynamic>>.from(decoded);
        } catch (_) {}
      }

      final existingIndex = currentSaved.indexWhere((r) => r['id'].toString() == reelId.toString());
      if (_isSaved) {
        if (existingIndex < 0) {
          currentSaved.add(widget.reelData);
        }
      } else {
        if (existingIndex >= 0) {
          currentSaved.removeAt(existingIndex);
        }
      }
      await prefs.setString('saved_reels_json', jsonEncode(currentSaved));

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_isSaved ? 'Reel saved to profile!' : 'Reel removed from saved!'),
            duration: const Duration(seconds: 1),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      debugPrint('Save reel error: $e');
    }
  }

  void _loadLikedState() async {
    final reelId = widget.reelData['id'];
    if (reelId != null) {
      final prefs = await SharedPreferences.getInstance();
      if (_likesCount == 0) {
        await prefs.remove('liked_reel_$reelId');
        if (mounted) {
          setState(() {
            _isLiked = false;
          });
        }
      } else {
        final localLiked = prefs.getBool('liked_reel_$reelId');
        if (localLiked != null && mounted) {
          setState(() {
            _isLiked = localLiked;
          });
        }
      }
    }
  }

  void _handleDoubleTapLike() {
    setState(() {
      _showHeartAnimation = true;
      if (!_isLiked) {
        _isLiked = true;
        _likesCount++;
        _syncLikeWithApi();
      }
    });

    Future.delayed(const Duration(milliseconds: 850), () {
      if (mounted) {
        setState(() {
          _showHeartAnimation = false;
        });
      }
    });
  }

  void _handleHeartTap() {
    setState(() {
      _isLiked = !_isLiked;
      if (_isLiked) {
        _likesCount++;
      } else {
        if (_likesCount > 0) _likesCount--;
      }
    });
    _syncLikeWithApi();
  }

  Future<void> _syncLikeWithApi() async {
    final reelId = widget.reelData['id'];
    if (reelId != null) {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool('liked_reel_$reelId', _isLiked);

        // Update in-memory map locally first
        widget.reelData['isLiked'] = _isLiked;
        widget.reelData['likes'] = _likesCount.toString();

        final currentUsername = prefs.getString('userName') ?? prefs.getString('username') ?? 'balt.user';
        final currentPhoto = prefs.getString('userPhoto') ?? prefs.getString('profilePhoto') ?? '';

        final token = prefs.getString('jwtToken') ?? prefs.getString('auth_token');
        final response = await http.post(
          Uri.parse('${ApiConfig.baseUrl}/user/reels/$reelId/like'),
          headers: {
            if (token != null) 'Authorization': 'Bearer $token',
            'Content-Type': 'application/json',
          },
          body: jsonEncode({
            'action': _isLiked ? 'like' : 'unlike',
            'isLiked': _isLiked,
            'username': currentUsername,
            'userPhoto': currentPhoto,
            'name': currentUsername,
          }),
        );

        if (response.statusCode == 200) {
          final resData = jsonDecode(response.body);
          final serverLikes = resData['likes'] ?? resData['likesCount'];
          if (serverLikes != null) {
            final parsedServerLikes = int.tryParse(serverLikes.toString()) ?? _likesCount;
            if (mounted) {
              setState(() {
                _likesCount = parsedServerLikes;
                widget.reelData['likes'] = parsedServerLikes.toString();
                widget.reelData['isLiked'] = _isLiked;
              });
            }
          }
        }
      } catch (e) {
        debugPrint('Like sync error: $e');
      }
    }
  }

  String _formatNumber(int count) {
    if (count >= 1000000) {
      return '${(count / 1000000).toStringAsFixed(1)}M';
    } else if (count >= 1000) {
      return '${(count / 1000).toStringAsFixed(1)}K';
    }
    return count.toString();
  }

  List<Map<String, dynamic>> _audioClipsData = [];
  List<AudioPlayer> _audioPlayersList = [];

  void _initializeAudio() async {
    final rawAudioClips = widget.reelData['audioClips'] as List<dynamic>?;
    if (rawAudioClips != null && rawAudioClips.isNotEmpty) {
      _audioClipsData = List<Map<String, dynamic>>.from(rawAudioClips);
      for (final ac in _audioClipsData) {
        final player = AudioPlayer();
        final urlStr = ac['audioUrl'] ?? ac['localPath'] ?? widget.reelData['audioUrl'] ?? widget.reelData['audioPath'];
        if (urlStr != null && urlStr.toString().isNotEmpty) {
          try {
            await player.setAudioContext(AudioContext(
              android: const AudioContextAndroid(
                contentType: AndroidContentType.music,
                usageType: AndroidUsageType.media,
                audioFocus: AndroidAudioFocus.none,
              ),
              iOS: AudioContextIOS(
                category: AVAudioSessionCategory.ambient,
                options: const {},
              ),
            ));

            if (urlStr.toString().startsWith('http')) {
              await player.setSourceUrl(urlStr.toString());
            } else {
              final file = File(urlStr.toString());
              if (file.existsSync()) {
                await player.setSourceDeviceFile(urlStr.toString());
              } else {
                await player.setSourceUrl('https://www.soundhelix.com/examples/mp3/SoundHelix-Song-1.mp3');
              }
            }
            final vol = (ac['volume'] as num?)?.toDouble() ?? 1.0;
            await player.setVolume(vol);
            _audioPlayersList.add(player);
          } catch (e) {
            print('Multi-audio clip init error: $e');
          }
        }
      }
    } else {
      String? audioUrl = widget.reelData['audioUrl'] ?? widget.reelData['audioPath'];
      if ((audioUrl == null || audioUrl.toString().isEmpty) && widget.reelData['musicName'] != null) {
        audioUrl = 'https://www.soundhelix.com/examples/mp3/SoundHelix-Song-1.mp3';
      }

      if (audioUrl != null && audioUrl.toString().isNotEmpty) {
        final videoUrl = widget.reelData['videoUrl']?.toString() ?? '';
        if (videoUrl.contains('final_output.mp4') || videoUrl.contains('cache/')) {
          print('Local rendered video detected. Skipping separate background audio player initialization.');
          return;
        }
        try {
          _bgAudioPlayer = AudioPlayer();
          await _bgAudioPlayer!.setAudioContext(AudioContext(
            android: const AudioContextAndroid(
              contentType: AndroidContentType.music,
              usageType: AndroidUsageType.media,
              audioFocus: AndroidAudioFocus.none,
            ),
            iOS: AudioContextIOS(
              category: AVAudioSessionCategory.ambient,
              options: const {},
            ),
          ));

          final urlStr = audioUrl.toString();
          if (urlStr.startsWith('http')) {
            await _bgAudioPlayer!.setSourceUrl(urlStr);
          } else {
            final file = File(urlStr);
            if (file.existsSync()) {
              await _bgAudioPlayer!.setSourceDeviceFile(urlStr);
            } else {
              await _bgAudioPlayer!.setSourceUrl('https://www.soundhelix.com/examples/mp3/SoundHelix-Song-1.mp3');
            }
          }
          await _bgAudioPlayer!.setVolume(1.0);
          _bgAudioPlayer!.setReleaseMode(ReleaseMode.loop);
          if (widget.isFocused && mounted) {
            await _bgAudioPlayer!.resume();
          }
        } catch (e) {
          print('Audio init error: $e');
        }
      }
    }
  }

  Future<void> _initializeVideo() async {
    if (_videoClipsData.isNotEmpty) {
      await _loadClipAtIndex(_currentClipIndex);
    } else {
      final videoUrl = widget.reelData['videoUrl'];
      if (videoUrl == null || videoUrl.toString().isEmpty) return;
      await _loadVideoFromUrlOrPath(videoUrl.toString(), null);
    }
  }

  Future<void> _loadClipAtIndex(int index) async {
    if (index < 0 || index >= _videoClipsData.length) return;
    final clip = _videoClipsData[index];
    final path = clip['mediaPath'] ?? clip['mockUrl'] ?? widget.reelData['videoUrl'] ?? '';
    await _loadVideoFromUrlOrPath(path.toString(), clip);
  }

  Future<void> _loadVideoFromUrlOrPath(String path, Map<String, dynamic>? clipData) async {
    if (path.isEmpty) return;

    final oldController = _controller;
    oldController?.removeListener(_videoListener);

    try {
      if (path.startsWith('http')) {
        try {
          final file = await ReelsCacheManager.instance.getSingleFile(path);
          _controller = VideoPlayerController.file(file);
        } catch (e) {
          debugPrint("Cache failed for Reels tab, playing from network: $e");
          _controller = VideoPlayerController.networkUrl(Uri.parse(path));
        }
      } else {
        final localFile = File(path);
        if (localFile.existsSync()) {
          _controller = VideoPlayerController.file(localFile);
        } else {
          debugPrint("Local reel file missing: $path, using network fallback");
          _controller = VideoPlayerController.networkUrl(Uri.parse('https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/BigBuckBunny.mp4'));
        }
      }

      await _controller!.initialize();
      _controller!.setLooping(false);
      _controller!.addListener(_videoListener);

      // Apply Speed multiplier
      final speed = (clipData?['speed'] as num?)?.toDouble() ?? 1.0;
      if (speed != 1.0 && speed > 0) {
        await _controller!.setPlaybackSpeed(speed);
      }

      // Apply Volume: Mute original video track only if user explicitly tapped mute.
      // If it is a locally rendered video (which already has the correct mix and mute logic applied to the file itself),
      // play it at 1.0 volume so the background music is audible.
      final bool isLocalRender = path.contains('final_output.mp4') || path.contains('cache/');
      final isMuted = widget.reelData['isMuted'] == true;
      final vol = isLocalRender ? 1.0 : (isMuted ? 0.0 : ((clipData?['volume'] as num?)?.toDouble() ?? 1.0));
      await _controller!.setVolume(vol);

      // Apply Trim start point
      final trimStartMs = (clipData?['trimStartMs'] as num?)?.toInt() ?? (widget.reelData['trimStartMs'] as num?)?.toInt() ?? 0;
      if (trimStartMs > 0) {
        await _controller!.seekTo(Duration(milliseconds: trimStartMs));
      }

      if (widget.isFocused && mounted && !_userPaused) {
        _controller!.play();
      }

      if (mounted) {
        setState(() {
          _isInitialized = true;
        });
      }

      oldController?.dispose();
    } catch (e) {
      print('Video init error: $e');
    }
  }

  void _videoListener() {
    if (_controller != null && _controller!.value.isInitialized && mounted) {
      // Sync multi-audio tracks or single background audio player with video position
      if (widget.isFocused && !_userPaused) {
        if (_audioPlayersList.isNotEmpty && _audioClipsData.isNotEmpty) {
          final int videoPosMs = _controller!.value.position.inMilliseconds;
          for (int i = 0; i < _audioClipsData.length && i < _audioPlayersList.length; i++) {
            final ac = _audioClipsData[i];
            final p = _audioPlayersList[i];
            final startMs = (ac['startTimeMs'] as num?)?.toInt() ?? 0;
            final durationMs = (ac['durationMs'] as num?)?.toInt() ?? 15000;
            final trimStartMs = (ac['trimStartMs'] as num?)?.toInt() ?? 0;

            final isWithinWindow = videoPosMs >= startMs && videoPosMs < (startMs + durationMs);

            if (_controller!.value.isPlaying && isWithinWindow) {
              if (p.state != PlayerState.playing) {
                final offsetMs = trimStartMs + (videoPosMs - startMs);
                p.seek(Duration(milliseconds: offsetMs.clamp(0, 300000))).then((_) {
                  p.resume();
                });
              }
            } else {
              if (p.state == PlayerState.playing) {
                p.pause();
              }
            }
          }
        } else if (_bgAudioPlayer != null) {
          if (_controller!.value.isPlaying && _bgAudioPlayer!.state != PlayerState.playing) {
            _bgAudioPlayer!.resume();
          }
        }
      }

      final clipData = _videoClipsData.isNotEmpty ? _videoClipsData[_currentClipIndex] : null;
      final trimStartMs = (clipData?['trimStartMs'] as num?)?.toInt() ?? (widget.reelData['trimStartMs'] as num?)?.toInt() ?? 0;
      final trimEndMs = (clipData?['trimEndMs'] as num?)?.toInt() ?? (widget.reelData['trimEndMs'] as num?)?.toInt() ?? 0;

      final isAtEnd = (trimEndMs > 0 && _controller!.value.position.inMilliseconds >= trimEndMs) ||
          (_controller!.value.position >= _controller!.value.duration);

      if (isAtEnd) {
        if (_videoClipsData.length > 1) {
          // Advance to next clip in sequence
          _currentClipIndex = (_currentClipIndex + 1) % _videoClipsData.length;
          _loadClipAtIndex(_currentClipIndex);
        } else {
          // Loop current single clip
          _controller!.seekTo(Duration(milliseconds: trimStartMs)).then((_) {
            if (widget.isFocused && !_userPaused && mounted && _controller != null) {
              _controller!.play();
            }
          });
        }
      }
    }
  }

  Future<void> _syncLatestCountsFromServer() async {
    final reelId = widget.reelData['id'];
    if (reelId == null) return;
    try {
      // Record view count ping on server
      http.post(Uri.parse('${ApiConfig.baseUrl}/user/reels/$reelId/view')).catchError((_) {});

      final url = '${ApiConfig.baseUrl}/user/reels?limit=50';
      final response = await http.get(Uri.parse(url));
      if (response.statusCode == 200) {
        final List<dynamic> list = jsonDecode(response.body);
        final item = list.firstWhere(
          (element) => element['id'].toString() == reelId.toString(),
          orElse: () => null,
        );
        if (item != null && mounted) {
          final serverLikesStr = item['likes']?.toString() ?? '0';
          final serverViewsStr = item['views']?.toString() ?? '1';
          final parsedLikes = int.tryParse(serverLikesStr) ?? _likesCount;
          if (parsedLikes < 6000) {
            setState(() {
              _likesCount = parsedLikes;
              widget.reelData['likes'] = parsedLikes.toString();
              widget.reelData['views'] = serverViewsStr;
            });
          }
        }
      }
    } catch (e) {
      debugPrint('Sync reel count error: $e');
    }
  }

  @override
  void didUpdateWidget(covariant ReelPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isFocused != oldWidget.isFocused) {
      _userPaused = false;
      if (widget.isFocused) {
        _syncLatestCountsFromServer();
      }
    }
    if (widget.isFocused) {
      if (!_userPaused) {
        if (_isInitialized && _controller != null) {
          _controller!.play();
        }
        _bgAudioPlayer?.resume();
      }
    } else {
      if (_isInitialized && _controller != null) {
        _controller!.pause();
      }
      _bgAudioPlayer?.pause();
      for (final p in _audioPlayersList) {
        p.pause();
      }
    }
  }

  @override
  void dispose() {
    _controller?.removeListener(_videoListener);
    _controller?.dispose();
    _bgAudioPlayer?.stop();
    _bgAudioPlayer?.dispose();
    for (final p in _audioPlayersList) {
      p.stop();
      p.dispose();
    }
    super.dispose();
  }

  void _togglePlay() {
    if (_controller == null || !_isInitialized) return;
    if (_controller!.value.isPlaying) {
      _controller!.pause();
      _bgAudioPlayer?.pause();
      setState(() {
        _showPlayOverlay = true;
        _userPaused = true;
      });
    } else {
      _controller!.play();
      _bgAudioPlayer?.resume();
      setState(() {
        _showPlayOverlay = false;
        _userPaused = false;
      });
    }
  }

  ColorFilter? _getFilterByName(String? name) {
    if (name == null || name == 'Normal' || name == 'No effect') return null;
    final n = name.toLowerCase();
    if (n.contains('aqua') || n.contains('glitter')) {
      return const ColorFilter.mode(Color(0x4400BFFF), BlendMode.color);
    } else if (n.contains('tiny') || n.contains('army')) {
      return const ColorFilter.mode(Color(0x330000FF), BlendMode.color);
    } else if (n.contains('fisheye')) {
      return const ColorFilter.mode(Color(0x3300E5FF), BlendMode.color);
    } else if (n.contains('bloom')) {
      return const ColorFilter.mode(Color(0x44FF1493), BlendMode.color);
    } else if (n.contains('black') || n.contains('mono') || n.contains('bw')) {
      return const ColorFilter.matrix(<double>[
        0.33, 0.59, 0.11, 0.0, 0.0,
        0.33, 0.59, 0.11, 0.0, 0.0,
        0.33, 0.59, 0.11, 0.0, 0.0,
        0.0,  0.0,  0.0,  1.0, 0.0,
      ]);
    } else if (n.contains('dazzling') || n.contains('sepia') || n.contains('warm') || n.contains('classic')) {
      return const ColorFilter.matrix(<double>[
        0.393, 0.769, 0.189, 0.0, 0.0,
        0.349, 0.686, 0.168, 0.0, 0.0,
        0.272, 0.534, 0.131, 0.0, 0.0,
        0.0,   0.0,   0.0,   1.0, 0.0,
      ]);
    } else if (n.contains('summer') || n.contains('sun')) {
      return const ColorFilter.mode(Color(0x33FFA500), BlendMode.color);
    } else if (n.contains('twilight')) {
      return const ColorFilter.mode(Color(0x444B0082), BlendMode.color);
    } else if (n.contains('idyllic')) {
      return const ColorFilter.mode(Color(0x33FFB6C1), BlendMode.color);
    } else if (n.contains('flame') || n.contains('fire')) {
      return const ColorFilter.mode(Color(0x33FF4500), BlendMode.color);
    } else if (n.contains('vintage')) {
      return const ColorFilter.matrix(<double>[
        0.9, 0.0, 0.0, 0.0, 0.0,
        0.0, 0.8, 0.0, 0.0, 0.0,
        0.0, 0.0, 0.5, 0.0, 0.0,
        0.0, 0.0, 0.0, 1.0, 0.0,
      ]);
    } else if (n.contains('neon')) {
      return const ColorFilter.mode(Color(0x3300FFFF), BlendMode.color);
    } else if (n.contains('cyberpunk')) {
      return const ColorFilter.mode(Color(0x339400D3), BlendMode.color);
    } else if (n.contains('golden')) {
      return const ColorFilter.mode(Color(0x33FF8C00), BlendMode.color);
    }
    return const ColorFilter.matrix(<double>[
      0.393, 0.769, 0.189, 0.0, 0.0,
      0.349, 0.686, 0.168, 0.0, 0.0,
      0.272, 0.534, 0.131, 0.0, 0.0,
      0.0,   0.0,   0.0,   1.0, 0.0,
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final isPost = widget.reelData['type'] == 'POST';
    final imageUrl = widget.reelData['imageUrl'];
    final clipData = _videoClipsData.isNotEmpty ? _videoClipsData[_currentClipIndex] : null;
    final isFitMode = clipData?['isFitMode'] == true;
    final activeFilterName = clipData?['filterName'] ?? widget.reelData['filterName'];
    final filter = _getFilterByName(activeFilterName);
    final textClips = widget.reelData['textClips'] as List<dynamic>?;
    final stickers = widget.reelData['stickers'] as List<dynamic>?;

    Widget mediaContent;

    if (isPost) {
      mediaContent = InteractiveViewer(
        minScale: 1.0,
        maxScale: 3.0,
        child: Center(
          child: imageUrl != null && imageUrl.toString().startsWith('http')
              ? Image.network(
                  imageUrl,
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => Container(color: Colors.black),
                )
              : (imageUrl != null && File(imageUrl).existsSync()
                  ? Image.file(
                      File(imageUrl),
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) => Container(color: Colors.black),
                    )
                  : Container(color: Colors.black)),
        ),
      );
    } else if (_isInitialized && _controller != null) {
      mediaContent = SizedBox.expand(
        child: FittedBox(
          fit: isFitMode ? BoxFit.contain : BoxFit.cover,
          child: SizedBox(
            width: _controller!.value.size.width > 0 ? _controller!.value.size.width : 1080,
            height: _controller!.value.size.height > 0 ? _controller!.value.size.height : 1920,
            child: VideoPlayer(_controller!),
          ),
        ),
      );
    } else {
      mediaContent = const Center(
        child: CircularProgressIndicator(
          valueColor: AlwaysStoppedAnimation<Color>(Colors.white38),
        ),
      );
    }

    if (filter != null) {
      mediaContent = ColorFiltered(
        colorFilter: filter,
        child: mediaContent,
      );
    }

    return VisibilityDetector(
      key: Key(widget.reelData['videoUrl']?.toString() ?? widget.reelData['id']?.toString() ?? UniqueKey().toString()),
      onVisibilityChanged: (visibilityInfo) {
        if (visibilityInfo.visibleFraction * 100 < 50) {
          if (_isInitialized && _controller != null && _controller!.value.isPlaying) {
            _controller!.pause();
            _bgAudioPlayer?.pause();
            for (final p in _audioPlayersList) {
              p.pause();
            }
          }
        } else {
          _syncLatestCountsFromServer();
          if (_isInitialized && widget.isFocused && _controller != null && !_controller!.value.isPlaying && !_userPaused) {
            _controller!.play();
            _bgAudioPlayer?.resume();
          }
        }
      },
      child: GestureDetector(
        onTap: isPost ? null : _togglePlay,
        onDoubleTap: _handleDoubleTapLike,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Background Media
            mediaContent,

            // Bursting Heart Animation Overlay on Double Tap
            if (_showHeartAnimation)
              Center(
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0.5, end: 1.25),
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.elasticOut,
                  builder: (context, scale, child) {
                    return Transform.scale(
                      scale: scale,
                      child: Icon(
                        Icons.favorite,
                        color: Colors.redAccent.withOpacity(0.95),
                        size: 110,
                        shadows: const [
                          Shadow(color: Colors.black45, blurRadius: 12),
                        ],
                      ),
                    );
                  },
                ),
              ),

            // Seek Progress Bar at the bottom of the video viewport
            if (!isPost && _isInitialized && _controller != null)
              Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                child: ValueListenableBuilder(
                  valueListenable: _controller!,
                  builder: (context, VideoPlayerValue value, child) {
                    final int duration = value.duration.inMilliseconds;
                    final int position = value.position.inMilliseconds;
                    double progress = 0.0;
                    if (duration > 0) {
                      progress = position / duration;
                    }
                    return Container(
                      height: 2, // Thin progress bar
                      width: double.infinity,
                      alignment: Alignment.centerLeft,
                      color: Colors.white.withOpacity(0.15),
                      child: FractionallySizedBox(
                        widthFactor: progress.clamp(0.0, 1.0),
                        child: Container(
                          color: Colors.white, // White seek progress bar
                        ),
                      ),
                    );
                  },
                ),
              ),

            // Text Overlay Clips
            if (textClips != null && textClips.isNotEmpty)
              for (final tc in textClips)
                Positioned(
                  left: (tc['positionDx'] as num? ?? 0.3).toDouble() * MediaQuery.of(context).size.width,
                  top: (tc['positionDy'] as num? ?? 0.4).toDouble() * MediaQuery.of(context).size.height,
                  child: Text(
                    tc['text']?.toString() ?? '',
                    style: TextStyle(
                      color: const Color(0xFFFFD60A),
                      fontSize: (tc['fontSize'] as num?)?.toDouble() ?? 28.0,
                      fontWeight: FontWeight.w900,
                      fontStyle: FontStyle.italic,
                      fontFamily: 'cursive',
                      shadows: const [
                        Shadow(offset: Offset(-1.5, -1.5), color: Colors.black87, blurRadius: 2.0),
                        Shadow(offset: Offset(1.5, -1.5), color: Colors.black87, blurRadius: 2.0),
                        Shadow(offset: Offset(1.5, 1.5), color: Colors.black87, blurRadius: 2.0),
                        Shadow(offset: Offset(-1.5, 1.5), color: Colors.black87, blurRadius: 2.0),
                      ],
                    ),
                  ),
                ),

            // Sticker Overlays
            if (stickers != null && stickers.isNotEmpty)
              for (int i = 0; i < stickers.length; i++)
                Positioned(
                  left: 100.0 + (i * 40),
                  top: 220.0 + (i * 40),
                  child: Text(
                    stickers[i].toString(),
                    style: const TextStyle(fontSize: 44),
                  ),
                ),

            // Play Overlay Icon when paused
            if (!isPost && _isInitialized && _controller != null && !_controller!.value.isPlaying)
              Center(
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.5),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.play_arrow,
                    size: 45,
                    color: Colors.white,
                  ),
                ),
              ),

            // Right-Side Interaction Column Overlay
            Positioned(
              right: 16,
              bottom: 80,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Like Button
                  Column(
                    children: [
                      GestureDetector(
                        onTap: _handleHeartTap,
                        child: Icon(
                          _isLiked ? Icons.favorite : Icons.favorite_border,
                          color: _isLiked ? Colors.redAccent : Colors.white,
                          size: 32,
                        ),
                      ),
                      const SizedBox(height: 4),
                      GestureDetector(
                        onTap: () {
                          _showLikesAndPlaysBottomSheet(context, widget.reelData, _likesCount);
                        },
                        child: Text(
                          _formatNumber(_likesCount),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            shadows: [Shadow(color: Colors.black54, blurRadius: 4)],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // Comment Button
                  GestureDetector(
                    onTap: () => _showCommentsBottomSheet(context, widget.reelData),
                    child: Column(
                      children: [
                        SvgPicture.asset('assets/icons/chat.svg', width: 28, height: 28, colorFilter: const ColorFilter.mode(Colors.white, BlendMode.srcIn)),
                        const SizedBox(height: 4),
                        Text(
                          _formatNumber(int.tryParse(widget.reelData['comments']?.toString() ?? '0') ?? 0),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            shadows: [Shadow(color: Colors.black54, blurRadius: 4)],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Direct Message (Send) Button
                  GestureDetector(
                    onTap: () => _showShareBottomSheet(context, widget.reelData),
                    child: Column(
                      children: [
                        SvgPicture.asset('assets/icons/send.svg', width: 28, height: 28, colorFilter: const ColorFilter.mode(Colors.white, BlendMode.srcIn)),
                        const SizedBox(height: 4),
                        Text(
                          _formatNumber(int.tryParse(widget.reelData['shares']?.toString() ?? '0') ?? 0),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            shadows: [Shadow(color: Colors.black54, blurRadius: 4)],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Bookmark (Save) Button
                  GestureDetector(
                    onTap: _handleSaveTap,
                    child: Column(
                      children: [
                        Icon(
                          _isSaved ? Icons.bookmark : Icons.bookmark_border,
                          color: _isSaved ? const Color(0xFFFFB800) : Colors.white,
                          size: 30,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _formatNumber(_isSaved ? 1 : 0),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            shadows: [Shadow(color: Colors.black54, blurRadius: 4)],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // More Options (Vert Dots)
                  const Icon(Icons.more_vert, color: Colors.white, size: 28),
                  const SizedBox(height: 20),

                  // Creator profile icon/avatar at the bottom of the column
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 2),
                      image: DecorationImage(
                        image: NetworkImage(
                          widget.reelData['userPhoto'] ??
                              'https://res.cloudinary.com/ddpoints/f_auto,q_auto,w_100/empty_user.png',
                        ),
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Bottom-Left Info Overlay (Avatar, Username, Follow button, Caption)
            Positioned(
              left: 16,
              bottom: 40,
              right: 100,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      // Creator Round Profile Avatar
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 1.5),
                          image: DecorationImage(
                            image: NetworkImage(
                              widget.reelData['userPhoto'] ??
                                  'https://res.cloudinary.com/ddpoints/f_auto,q_auto,w_100/empty_user.png',
                            ),
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),

                      // Username & Location Column
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.reelData['username'] ?? 'balt.user',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              shadows: [Shadow(color: Colors.black87, blurRadius: 4)],
                            ),
                          ),
                          if ((widget.reelData['location'] ?? '').toString().isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              widget.reelData['location'].toString(),
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                shadows: [Shadow(color: Colors.black87, blurRadius: 4)],
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(width: 12),

                      // Follow Button
                      FeedPostFollowButton(
                        targetUsername: widget.reelData['username'] ?? 'balt.user',
                        isDarkTheme: true,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Caption Text
                  Text(
                    widget.reelData['caption'] ?? '',
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      shadows: [Shadow(color: Colors.black87, blurRadius: 4)],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProfileAvatar() {
    final String firstLetter = widget.reelData['username']?[0]?.toUpperCase() ?? 'U';
    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 1.5),
      ),
      child: CircleAvatar(
        backgroundColor: Colors.white24,
        child: Text(
          firstLetter,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 16,
          ),
        ),
      ),
    );
  }

  Widget _buildControlButton(IconData icon, String count, {Color color = Colors.white, VoidCallback? onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          Icon(
            icon,
            size: 32,
            color: color,
          ),
          const SizedBox(height: 4),
          Text(
            count,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}

class FeedVideoPlayerCard extends StatefulWidget {
  final String videoUrl;
  const FeedVideoPlayerCard({Key? key, required this.videoUrl}) : super(key: key);

  @override
  State<FeedVideoPlayerCard> createState() => _FeedVideoPlayerCardState();
}

class _FeedVideoPlayerCardState extends State<FeedVideoPlayerCard> {
  VideoPlayerController? _controller;
  bool _isInitialized = false;

  @override
  void initState() {
    super.initState();
    _initController();
  }

  void _initController() async {
    final path = widget.videoUrl;
    if (path.startsWith('http')) {
      try {
        final file = await ReelsCacheManager.instance.getSingleFile(path);
        _controller = VideoPlayerController.file(file);
      } catch (e) {
        debugPrint("Cache failed for Feed card, playing from network: $e");
        _controller = VideoPlayerController.networkUrl(Uri.parse(path));
      }
    } else {
      final localFile = File(path);
      if (localFile.existsSync()) {
        _controller = VideoPlayerController.file(localFile);
      } else {
        debugPrint("Local feed video file missing: $path, using network fallback");
        _controller = VideoPlayerController.networkUrl(Uri.parse('https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/BigBuckBunny.mp4'));
      }
    }

    try {
      await _controller!.initialize();
      await _controller!.setVolume(1.0);
      _controller!.setLooping(true);
      if (mounted) {
        setState(() {
          _isInitialized = true;
        });
        _controller!.play();
      }
    } catch (e) {
      print('FeedVideoPlayerCard init error: $e');
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_isInitialized || _controller == null) {
      return Container(
        color: const Color(0xFF2C2C2E),
        child: const Center(
          child: CircularProgressIndicator(color: Color(0xFFFFD60A)),
        ),
      );
    }

    return VisibilityDetector(
      key: Key(widget.videoUrl),
      onVisibilityChanged: (visibilityInfo) {
        final visiblePercentage = visibilityInfo.visibleFraction * 100;
        if (visiblePercentage >= 50) {
          if (_isInitialized && _controller != null && !_controller!.value.isPlaying) {
            _controller!.play();
            if (mounted) setState(() {});
          }
        } else {
          if (_isInitialized && _controller != null && _controller!.value.isPlaying) {
            _controller!.pause();
            if (mounted) setState(() {});
          }
        }
      },
      child: GestureDetector(
        onTap: () {
          if (_controller != null) {
            setState(() {
              final currentVol = _controller!.value.volume;
              if (currentVol > 0.0) {
                _controller!.setVolume(0.0);
              } else {
                _controller!.setVolume(1.0);
              }
            });
          }
        },
        child: Stack(
          alignment: Alignment.center,
          children: [
            AspectRatio(
              aspectRatio: _controller!.value.aspectRatio > 0 ? _controller!.value.aspectRatio : 9 / 16,
              child: VideoPlayer(_controller!),
            ),
            if (!_controller!.value.isPlaying)
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(0.5),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.play_arrow, color: Colors.white, size: 30),
              ),
            // Floating Volume controller (Mute/Unmute speaker icon) at bottom right of feed card
            Positioned(
              bottom: 12,
              right: 12,
              child: GestureDetector(
                onTap: () {
                  if (_controller != null) {
                    setState(() {
                      final currentVol = _controller!.value.volume;
                      if (currentVol > 0.0) {
                        _controller!.setVolume(0.0);
                      } else {
                        _controller!.setVolume(1.0);
                      }
                    });
                  }
                },
                child: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.5),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    (_controller?.value.volume ?? 1.0) == 0.0
                        ? Icons.volume_off
                        : Icons.volume_up,
                    color: Colors.white,
                    size: 16,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ProfileReelsPlayerScreen extends StatefulWidget {
  final List<Map<String, dynamic>> reels;
  final int initialIndex;

  const ProfileReelsPlayerScreen({
    Key? key,
    required this.reels,
    required this.initialIndex,
  }) : super(key: key);

  @override
  State<ProfileReelsPlayerScreen> createState() => _ProfileReelsPlayerScreenState();
}

class _ProfileReelsPlayerScreenState extends State<ProfileReelsPlayerScreen> {
  late PageController _pageController;
  late int _currentIndex;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    _pageController = PageController(initialPage: widget.initialIndex);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white, size: 28),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Reels',
          style: TextStyle(
            color: Colors.white,
            fontSize: 22,
            fontWeight: FontWeight.bold,
            shadows: [Shadow(color: Colors.black54, blurRadius: 4)],
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.camera_alt_outlined, color: Colors.white, size: 26),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const NewMediaScreen()),
              );
            },
          ),
        ],
      ),
      extendBodyBehindAppBar: true,
      body: PageView.builder(
        controller: _pageController,
        scrollDirection: Axis.vertical,
        itemCount: widget.reels.length,
        onPageChanged: (index) {
          setState(() {
            _currentIndex = index;
          });
        },
        itemBuilder: (context, index) {
          return ReelPlayer(
            reelData: widget.reels[index],
            isFocused: _currentIndex == index,
          );
        },
      ),
    );
  }
}

class EditProfileScreen extends StatefulWidget {
  final String currentName;
  final String currentBio;
  final String currentPhone;
  final String currentCategory;
  final String currentWebsite;
  final String currentEmail;
  final String currentPhotoUrl;
  final Future<bool> Function(String name, String bio, String phone, String category, String website, String email, String userPhoto) onSave;

  const EditProfileScreen({
    Key? key,
    required this.currentName,
    required this.currentBio,
    required this.currentPhone,
    required this.currentCategory,
    required this.currentWebsite,
    required this.currentEmail,
    required this.currentPhotoUrl,
    required this.onSave,
  }) : super(key: key);

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  late TextEditingController _nameController;
  late TextEditingController _bioController;
  late TextEditingController _categoryController;
  late TextEditingController _phoneController;
  late TextEditingController _websiteController;
  late TextEditingController _emailController;
  late String _avatarUrl;
  bool _isUploadingAvatar = false;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.currentName);
    _bioController = TextEditingController(text: widget.currentBio);
    _categoryController = TextEditingController(text: widget.currentCategory);
    _phoneController = TextEditingController(text: widget.currentPhone);
    _websiteController = TextEditingController(text: widget.currentWebsite);
    _emailController = TextEditingController(text: widget.currentEmail);
    _avatarUrl = widget.currentPhotoUrl;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _bioController.dispose();
    _categoryController.dispose();
    _phoneController.dispose();
    _websiteController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _pickAndUploadAvatar() async {
    try {
      final picker = ImagePicker();
      final pickedFile = await picker.pickImage(source: ImageSource.gallery, imageQuality: 85);
      if (pickedFile == null) return;

      setState(() {
        _isUploadingAvatar = true;
      });

      final file = File(pickedFile.path);
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final fileName = "avatar_${timestamp}.jpg";

      FirebaseStorage storage;
      try {
        storage = FirebaseStorage.instanceFor(bucket: ApiConfig.storageBucket);
      } catch (_) {
        storage = FirebaseStorage.instance;
      }

      try {
        final storageRef = storage.ref().child('profile_photos/$fileName');
        debugPrint("FIREBASE_STORAGE: Uploading avatar to Firebase Storage...");
        final uploadTask = await storageRef.putFile(
          file,
          SettableMetadata(contentType: 'image/jpeg'),
        );
        final downloadUrl = await uploadTask.ref.getDownloadURL();
        setState(() {
          _avatarUrl = downloadUrl;
        });
        debugPrint("FIREBASE_STORAGE: Avatar upload successful! Permanent URL: $_avatarUrl");
      } catch (fbErr) {
        debugPrint("FIREBASE_STORAGE: Storage bucket upload error: $fbErr. Retrying default bucket...");
        try {
          final fallbackRef = FirebaseStorage.instance.ref().child('profile_photos/$fileName');
          final uploadTask = await fallbackRef.putFile(
            file,
            SettableMetadata(contentType: 'image/jpeg'),
          );
          final downloadUrl = await uploadTask.ref.getDownloadURL();
          setState(() {
            _avatarUrl = downloadUrl;
          });
        } catch (e2) {
          debugPrint("FIREBASE_STORAGE: Default bucket avatar upload error: $e2");
        }
      }
    } catch (e) {
      debugPrint("Error picking/uploading avatar: $e");
    } finally {
      setState(() {
        _isUploadingAvatar = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.close, color: Colors.white, size: 28),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Edit profile',
          style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold),
        ),
        actions: [
          if (_isSaving)
            const Center(
              child: Padding(
                padding: EdgeInsets.only(right: 16.0),
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(color: Color(0xFFE9610B), strokeWidth: 2),
                ),
              ),
            )
          else
            IconButton(
              icon: const Icon(Icons.check, color: Color(0xFFE9610B), size: 28),
              onPressed: () async {
                setState(() => _isSaving = true);
                final success = await widget.onSave(
                  _nameController.text.trim(),
                  _bioController.text.trim(),
                  _phoneController.text.trim(),
                  _categoryController.text.trim(),
                  _websiteController.text.trim(),
                  _emailController.text.trim(),
                  _avatarUrl,
                );
                setState(() => _isSaving = false);
                if (success && mounted) {
                  Navigator.pop(context);
                }
              },
            ),
        ],
      ),
      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Profile image section
            Center(
              child: Column(
                children: [
                  GestureDetector(
                    onTap: _pickAndUploadAvatar,
                    child: Container(
                      width: 90,
                      height: 90,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white24, width: 1),
                        image: DecorationImage(
                          image: NetworkImage(
                            _avatarUrl.isNotEmpty
                                ? _avatarUrl
                                : 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150',
                          ),
                          fit: BoxFit.cover,
                        ),
                      ),
                      child: _isUploadingAvatar
                          ? Container(
                              decoration: const BoxDecoration(
                                shape: BoxShape.circle,
                                color: Colors.black54,
                              ),
                              child: const Center(
                                child: CircularProgressIndicator(color: Color(0xFFE9610B)),
                              ),
                            )
                          : null,
                    ),
                  ),
                  const SizedBox(height: 12),
                  GestureDetector(
                    onTap: _pickAndUploadAvatar,
                    child: const Text(
                      'Edit picture or avatar',
                      style: TextStyle(
                        color: Color(0xFF3897F0),
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Name Field
            _buildInstagramTextField('Name', _nameController),

            // Bio Field
            _buildInstagramTextField('Bio', _bioController, maxLines: 3),

            // Category Field
            _buildInstagramTextField('Category', _categoryController),

            // Phone Field
            _buildInstagramTextField('Phone Number', _phoneController),

            // Website Field
            _buildInstagramTextField('Website', _websiteController),

            // Email Field
            _buildInstagramTextField('Email Address', _emailController),

            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }

  Widget _buildInstagramTextField(String label, TextEditingController controller, {int maxLines = 1}) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF1C1C1E),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(color: Colors.white54, fontSize: 11),
          ),
          const SizedBox(height: 2),
          TextField(
            controller: controller,
            style: const TextStyle(color: Colors.white, fontSize: 16),
            maxLines: maxLines,
            decoration: const InputDecoration(
              isDense: true,
              contentPadding: EdgeInsets.zero,
              border: InputBorder.none,
            ),
          ),
        ],
      ),
    );
  }
}

class SavedReelsScreen extends StatefulWidget {
  const SavedReelsScreen({Key? key}) : super(key: key);

  @override
  State<SavedReelsScreen> createState() => _SavedReelsScreenState();
}

class _SavedReelsScreenState extends State<SavedReelsScreen> {
  List<Map<String, dynamic>> _savedReels = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadSavedReels();
  }

  Future<void> _loadSavedReels() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedJson = prefs.getString('saved_reels_json');
      if (savedJson != null && savedJson.isNotEmpty) {
        final List<dynamic> decoded = jsonDecode(savedJson);
        if (mounted) {
          setState(() {
            _savedReels = List<Map<String, dynamic>>.from(decoded);
            _isLoading = false;
          });
          return;
        }
      }
    } catch (e) {
      debugPrint('Load saved reels error: $e');
    }
    if (mounted) {
      setState(() {
        _savedReels = [];
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        elevation: 0,
        title: const Text('Saved Reels', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: Color(0xFFFFB800)))
          : (_savedReels.isEmpty
              ? const Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.bookmark_border, color: Colors.white38, size: 64),
                      SizedBox(height: 16),
                      Text(
                        'No saved reels yet',
                        style: TextStyle(color: Colors.white70, fontSize: 18, fontWeight: FontWeight.bold),
                      ),
                      SizedBox(height: 8),
                      Text(
                        'Save reels by tapping the bookmark icon while watching!',
                        style: TextStyle(color: Colors.white38, fontSize: 13),
                      ),
                    ],
                  ),
                )
              : GridView.builder(
                  padding: const EdgeInsets.all(4.0),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    crossAxisSpacing: 3.0,
                    mainAxisSpacing: 3.0,
                    childAspectRatio: 1.0,
                  ),
                  itemCount: _savedReels.length,
                  itemBuilder: (context, index) {
                    final item = _savedReels[index];
                    final imageUrl = item['imageUrl']?.toString() ?? '';
                    final videoUrl = item['videoUrl']?.toString() ?? '';

                    return GestureDetector(
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => ProfileReelsPlayerScreen(
                              reels: _savedReels,
                              initialIndex: index,
                            ),
                          ),
                        );
                      },
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          imageUrl.isNotEmpty
                              ? Image.network(imageUrl, fit: BoxFit.cover)
                              : Container(color: Colors.grey[900]),
                          if (videoUrl.isNotEmpty)
                            const Positioned(
                              top: 6,
                              right: 6,
                              child: Icon(Icons.play_arrow, color: Colors.white, size: 20),
                            ),
                        ],
                      ),
                    );
                  },
                )),
    );
  }
}
