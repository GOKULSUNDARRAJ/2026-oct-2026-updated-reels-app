import 'dart:io';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'api_config.dart';
import 'direct_chat_screen.dart';
import 'home_screen.dart';

class BrandProfileScreen extends StatefulWidget {
  final String brandName;
  final String brandLogo;
  final String bio;
  final String category;
  final String phone;
  final String website;
  final String email;
  final String coverImage;

  const BrandProfileScreen({
    Key? key,
    required this.brandName,
    required this.brandLogo,
    required this.bio,
    required this.category,
    required this.phone,
    required this.website,
    this.email = '',
    this.coverImage = '',
  }) : super(key: key);

  @override
  State<BrandProfileScreen> createState() => _BrandProfileScreenState();
}

class _BrandProfileScreenState extends State<BrandProfileScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  bool _isFollowing = false;
  int? _targetUserId;
  String? _targetUserRole;
  bool _isLoading = true;
  int _followersCount = 0;

  List<Map<String, dynamic>> _userReels = [];
  List<Map<String, dynamic>> _userPosts = [];
  bool _isLoadingMedia = true;

  String _bio = '';
  String _category = '';
  String _phone = '';
  String _website = '';
  String _email = '';
  String _logoUrl = '';
  String _coverUrl = '';

  // Static list of food deal images to populate the grid
  final List<Map<String, dynamic>> _deals = [
    {
      'imageUrl': 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=500',
      'isReel': true,
    },
    {
      'imageUrl': 'https://images.unsplash.com/photo-1550547660-d9450f859349?w=500',
      'isReel': false,
    },
    {
      'imageUrl': 'https://images.unsplash.com/photo-1571066811602-71683a3f680d?w=500',
      'isReel': false,
    },
  ];

  /// Parse bio field that may contain encoded category, website, email, and cover.
  /// Format: actualBio\n§CAT§category\n§WEB§website\n§EMA§email\n§COV§coverUrl
  static Map<String, String> _parseEncodedBio(String rawBio) {
    String bio = rawBio;
    String category = '';
    String website = '';
    String email = '';
    String cover = '';

    final catIdx = rawBio.indexOf('§CAT§');
    final webIdx = rawBio.indexOf('§WEB§');
    final emaIdx = rawBio.indexOf('§EMA§');
    final covIdx = rawBio.indexOf('§COV§');

    if (catIdx >= 0 || webIdx >= 0 || emaIdx >= 0 || covIdx >= 0) {
      // Find the earliest delimiter to extract the actual bio text
      int firstDelimIdx = rawBio.length;
      if (catIdx >= 0 && catIdx < firstDelimIdx) firstDelimIdx = catIdx;
      if (webIdx >= 0 && webIdx < firstDelimIdx) firstDelimIdx = webIdx;
      if (emaIdx >= 0 && emaIdx < firstDelimIdx) firstDelimIdx = emaIdx;
      if (covIdx >= 0 && covIdx < firstDelimIdx) firstDelimIdx = covIdx;

      // Get the pure bio (everything before the first delimiter, trimmed of trailing newline)
      bio = rawBio.substring(0, firstDelimIdx).trimRight();

      // Extract category
      if (catIdx >= 0) {
        final catStart = catIdx + 5; // length of '§CAT§'
        int catEnd = rawBio.indexOf('\n', catStart);
        if (catEnd < 0) catEnd = rawBio.length;
        category = rawBio.substring(catStart, catEnd).trim();
      }

      // Extract website
      if (webIdx >= 0) {
        final webStart = webIdx + 5; // length of '§WEB§'
        int webEnd = rawBio.indexOf('\n', webStart);
        if (webEnd < 0) webEnd = rawBio.length;
        website = rawBio.substring(webStart, webEnd).trim();
      }

      // Extract email
      if (emaIdx >= 0) {
        final emaStart = emaIdx + 5; // length of '§EMA§'
        int emaEnd = rawBio.indexOf('\n', emaStart);
        if (emaEnd < 0) emaEnd = rawBio.length;
        email = rawBio.substring(emaStart, emaEnd).trim();
      }

      // Extract cover
      if (covIdx >= 0) {
        final covStart = covIdx + 5; // length of '§COV§'
        int covEnd = rawBio.indexOf('\n', covStart);
        if (covEnd < 0) covEnd = rawBio.length;
        cover = rawBio.substring(covStart, covEnd).trim();
      }
    }

    return {'bio': bio, 'category': category, 'website': website, 'email': email, 'cover': cover};
  }
  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);

    // Parse encoded bio to extract category, website, email, and cover
    final parsed = _parseEncodedBio(widget.bio);
    _bio = parsed['bio'] ?? widget.bio;
    _category = (widget.category.isNotEmpty) ? widget.category : (parsed['category'] ?? '');
    _phone = widget.phone;
    _website = (widget.website.isNotEmpty) ? widget.website : (parsed['website'] ?? '');
    _email = (widget.email.isNotEmpty) ? widget.email : (parsed['email'] ?? '');
    _logoUrl = widget.brandLogo;
    _coverUrl = widget.coverImage.isNotEmpty ? widget.coverImage : (parsed['cover'] ?? '');

    _loadCachedBrandMedia();
    _initializeFollowStatus();
    _fetchBrandMedia();
    FeedPostFollowButton.globalFollowNotifier.addListener(_onGlobalFollowChanged);
  }

  Future<void> _loadCachedBrandMedia() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final brandKey = widget.brandName.trim().toLowerCase();
      final cachedReelsJson = prefs.getString('cached_brand_reels_$brandKey');
      final cachedPostsJson = prefs.getString('cached_brand_posts_$brandKey');
      final cachedLogo = prefs.getString('cached_brand_logo_$brandKey');

      List<Map<String, dynamic>> cachedReels = [];
      List<Map<String, dynamic>> cachedPosts = [];

      if (cachedReelsJson != null && cachedReelsJson.isNotEmpty) {
        cachedReels = List<Map<String, dynamic>>.from(jsonDecode(cachedReelsJson));
      }
      if (cachedPostsJson != null && cachedPostsJson.isNotEmpty) {
        cachedPosts = List<Map<String, dynamic>>.from(jsonDecode(cachedPostsJson));
      }

      if (mounted && (cachedReels.isNotEmpty || cachedPosts.isNotEmpty)) {
        debugPrint("LOGCAT_DEBUG: [BrandProfile] Loaded ${cachedReels.length} reels instantly from local cache for ${widget.brandName}");
        setState(() {
          _userReels = cachedReels;
          _userPosts = cachedPosts;
          if (cachedLogo != null && cachedLogo.isNotEmpty) {
            _logoUrl = cachedLogo;
          }
          _isLoadingMedia = false;
        });
      }
    } catch (e) {
      debugPrint("Error loading cached brand media: $e");
    }
  }

  Future<void> _fetchBrandMedia() async {
    try {
      final url = '${ApiConfig.baseUrl}/user/reels?limit=50&username=${Uri.encodeComponent(widget.brandName)}';
      final response = await http.get(Uri.parse(url));
      if (response.statusCode == 200) {
        final List<dynamic> rawMedia = jsonDecode(response.body);
        final List<Map<String, dynamic>> parsedReels = [];
        final List<Map<String, dynamic>> parsedPosts = [];
        String? foundUserPhoto;

        for (final item in rawMedia) {
          final rawType = (item['type'] ?? 'REEL').toString().toUpperCase();
          final isPost = rawType == 'POST' || rawType == 'POSE' || rawType == 'PHOTO';
          final videoUrl = item['videoUrl'] ?? item['dealVideo'] ?? item['mediaUrl'] ?? '';
          final imageUrl = item['imageUrl'] ?? item['productImage'] ?? item['dealImage'] ?? '';
          final uPhoto = (item['userPhoto'] ?? item['user_photo'] ?? item['authorPhoto'] ?? '').toString();

          if (uPhoto.isNotEmpty && uPhoto.startsWith('http') && !uPhoto.contains('photo-1568901346375') && foundUserPhoto == null) {
            foundUserPhoto = uPhoto;
          }

          final mediaItem = {
            'id': item['id'],
            'type': isPost ? 'POST' : 'REEL',
            'videoUrl': videoUrl,
            'imageUrl': imageUrl,
            'caption': item['caption'] ?? '',
            'username': item['userName'] ?? item['username'] ?? widget.brandName,
            'userPhoto': uPhoto.isNotEmpty ? uPhoto : widget.brandLogo,
            'musicName': item['musicName'] ?? 'Original Sound',
            'likes': item['likesCount'] ?? item['likes'] ?? '0',
            'comments': item['commentsCount'] ?? item['comments'] ?? '0',
            'shares': item['sharesCount'] ?? item['shares'] ?? '0',
            'views': item['viewsCount'] ?? item['views'] ?? '0',
          };

          if (isPost) {
            parsedPosts.add(mediaItem);
          } else {
            parsedReels.add(mediaItem);
          }
        }

        if (mounted) {
          setState(() {
            _userReels = parsedReels;
            _userPosts = parsedPosts;
            _isLoadingMedia = false;
            if (foundUserPhoto != null && foundUserPhoto.isNotEmpty) {
              _logoUrl = foundUserPhoto;
            }
          });

          // Save to local disk cache (SharedPreferences) for 0ms instant loading next time
          try {
            final prefs = await SharedPreferences.getInstance();
            final brandKey = widget.brandName.trim().toLowerCase();
            await prefs.setString('cached_brand_reels_$brandKey', jsonEncode(parsedReels));
            await prefs.setString('cached_brand_posts_$brandKey', jsonEncode(parsedPosts));
            if (foundUserPhoto != null && foundUserPhoto.isNotEmpty) {
              await prefs.setString('cached_brand_logo_$brandKey', foundUserPhoto);
            }
            debugPrint("LOGCAT_DEBUG: [BrandProfile] Saved ${parsedReels.length} reels to local cache for ${widget.brandName}");
          } catch (e) {
            debugPrint("Error saving brand media cache: $e");
          }
        }
      }
    } catch (e) {
      debugPrint("Error fetching brand media: $e");
    } finally {
      if (mounted) setState(() => _isLoadingMedia = false);
    }
  }

  @override
  void dispose() {
    FeedPostFollowButton.globalFollowNotifier.removeListener(_onGlobalFollowChanged);
    _tabController.dispose();
    super.dispose();
  }

  void _onGlobalFollowChanged() {
    final event = FeedPostFollowButton.globalFollowNotifier.value;
    if (event != null && mounted) {
      final uname = event['username']?.toString();
      final isF = event['isFollowing'] == true;
      if (uname != null && uname.trim().toLowerCase() == widget.brandName.trim().toLowerCase()) {
        setState(() {
          _isFollowing = isF;
        });
      }
    }
  }

  Future<void> _initializeFollowStatus() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final userRole = prefs.getString('userRole') ?? 'user';
      final userName = prefs.getString('userName') ?? prefs.getString('username') ?? '';
      final myUserPhoto = prefs.getString('userPhoto') ?? prefs.getString('profilePhoto') ?? '';

      if (userName.isNotEmpty && (userName.trim().toLowerCase() == widget.brandName.trim().toLowerCase() || widget.brandName.toLowerCase() == 'myddpoints' || widget.brandName.toLowerCase() == 'kfc chickens')) {
        final savedBio = prefs.getString('userBio') ?? prefs.getString('bio') ?? '';
        final savedCat = prefs.getString('userCategory') ?? prefs.getString('category') ?? '';
        final savedPhone = prefs.getString('userPhone') ?? prefs.getString('phoneNumber') ?? '';
        final savedWeb = prefs.getString('userWebsite') ?? prefs.getString('website') ?? '';
        final savedEmail = prefs.getString('userEmail') ?? '';
        final savedCover = prefs.getString('shopCoverImage') ?? '';
        if (mounted) {
          setState(() {
            if (myUserPhoto.isNotEmpty && myUserPhoto.startsWith('http') && !myUserPhoto.contains('photo-1568901346375')) _logoUrl = myUserPhoto;
            if (savedBio.isNotEmpty) _bio = savedBio;
            if (savedCat.isNotEmpty) _category = savedCat;
            if (savedPhone.isNotEmpty) _phone = savedPhone;
            if (savedWeb.isNotEmpty) _website = savedWeb;
            if (savedEmail.isNotEmpty) _email = savedEmail;
            if (savedCover.isNotEmpty) _coverUrl = savedCover;
          });
        }
      }

      // 0. Check local SharedPreferences immediately!
      final isFollowedLocally = prefs.getBool('following_${widget.brandName}') == true;
      if (mounted) {
        setState(() {
          _isFollowing = isFollowedLocally;
          _isLoading = false;
        });
      }

      // 1. Resolve brandName to user profile in backend (no token required)
      try {
        final userResponse = await http.get(
          Uri.parse('${ApiConfig.baseUrl}/auth/user-by-name/${Uri.encodeComponent(widget.brandName)}'),
        );

        if (userResponse.statusCode == 200) {
          final userData = jsonDecode(userResponse.body);
          _targetUserId = userData['id'];
          _targetUserRole = userData['role'];

          // The backend only stores bio and phoneNumber.
          // Category and website are encoded inside the bio field.
          final rawBio = (userData['bio'] ?? userData['description'] ?? '').toString();
          final parsed = _parseEncodedBio(rawBio);
          final b = parsed['bio'] ?? '';
          final c = (userData['category'] ?? parsed['category'] ?? '').toString();
          final p = (userData['phone'] ?? userData['phoneNumber'] ?? '').toString();
          final w = (userData['website'] ?? parsed['website'] ?? '').toString();
          final em = (userData['email'] ?? parsed['email'] ?? '').toString();
          final l = (userData['userPhoto'] ?? userData['logo'] ?? '').toString();

          final cov = (userData['coverImage'] ?? userData['shopCoverImage'] ?? userData['cover'] ?? parsed['cover'] ?? '').toString();

          debugPrint("BrandProfile API for ${widget.brandName}: bio=$b, cat=$c, phone=$p, web=$w, email=$em, cov=$cov");

          if (mounted) {
            setState(() {
              if (b.isNotEmpty) _bio = b;
              if (c.isNotEmpty) _category = c;
              if (p.isNotEmpty) _phone = p;
              if (w.isNotEmpty) _website = w;
              if (em.isNotEmpty) _email = em;
              if (l.isNotEmpty) _logoUrl = l;
              if (cov.isNotEmpty) _coverUrl = cov;
            });
          }
        }
      } catch (e) {
        debugPrint("Error fetching brand user info: $e");
      }

      // 1b. Also try /auth/restaurants to get all profile data from encoded bio
      try {
        final restResponse = await http.get(Uri.parse('${ApiConfig.baseUrl}/auth/restaurants'));
        if (restResponse.statusCode == 200) {
          final List<dynamic> restaurants = jsonDecode(restResponse.body);
          for (final r in restaurants) {
            final rName = (r['username'] ?? r['name'] ?? r['restaurantName'] ?? '').toString();
            if (rName.trim().toLowerCase() == widget.brandName.trim().toLowerCase()) {
              final rawRestBio = (r['bio'] ?? r['description'] ?? '').toString();
              final restParsed = _parseEncodedBio(rawRestBio);
              final rc = (r['category'] ?? restParsed['category'] ?? '').toString();
              final rw = (r['website'] ?? restParsed['website'] ?? '').toString();
              final rb = restParsed['bio'] ?? '';
              final rp = (r['phone'] ?? r['phoneNumber'] ?? '').toString();
              final rem = (r['email'] ?? restParsed['email'] ?? '').toString();
              final rl = (r['userPhoto'] ?? r['logo'] ?? '').toString();
              final rcov = (r['coverImage'] ?? r['shopCoverImage'] ?? r['cover'] ?? restParsed['cover'] ?? '').toString();
              if (mounted) {
                setState(() {
                  // Always apply parsed values — they're the source of truth from server
                  if (rb.isNotEmpty) _bio = rb;
                  if (rc.isNotEmpty) _category = rc;
                  if (rw.isNotEmpty) _website = rw;
                  if (rp.isNotEmpty) _phone = rp;
                  if (rem.isNotEmpty) _email = rem;
                  if (rl.isNotEmpty) _logoUrl = rl;
                  if (rcov.isNotEmpty) _coverUrl = rcov;
                });
              }
              break;
            }
          }
        }
      } catch (e) {
        debugPrint("Error fetching restaurants fallback: $e");
      }

      // 2. Load brand-specific saved profile values from SharedPreferences (takes precedence)
      // Only use brand-specific keys — generic keys belong to the logged-in user, not this brand
      final savedBio = prefs.getString('profile_bio_${widget.brandName}');
      final savedCat = prefs.getString('profile_category_${widget.brandName}');
      final savedCover = prefs.getString('profile_cover_${widget.brandName}');
      if (savedCover != null && savedCover.isNotEmpty && mounted) {
        setState(() {
          _coverUrl = savedCover;
        });
      }
      final savedPhone = prefs.getString('profile_phone_${widget.brandName}');
      final savedWeb = prefs.getString('profile_website_${widget.brandName}');
      final savedEmail = prefs.getString('profile_email_${widget.brandName}');
      final savedPhoto = prefs.getString('profile_photo_${widget.brandName}');

      if (mounted) {
        setState(() {
          if (savedBio != null && savedBio.isNotEmpty) _bio = savedBio;
          if (savedCat != null && savedCat.isNotEmpty) _category = savedCat;
          if (savedPhone != null && savedPhone.isNotEmpty) _phone = savedPhone;
          if (savedWeb != null && savedWeb.isNotEmpty) _website = savedWeb;
          if (savedEmail != null && savedEmail.isNotEmpty) _email = savedEmail;
          if (savedPhoto != null && savedPhoto.isNotEmpty) _logoUrl = savedPhoto;
        });
      }

      // 2. Fetch followers count and follow status
      final token = prefs.getString('jwtToken') ?? prefs.getString('auth_token');
      if (_targetUserId != null) {
        // Fetch actual followers count from API
        try {
          final followersRes = await http.get(
            Uri.parse('${ApiConfig.baseUrl}/user/followers/$_targetUserId'),
            headers: {if (token != null) 'Authorization': 'Bearer $token'},
          );
          if (followersRes.statusCode == 200) {
            final List<dynamic> fList = jsonDecode(followersRes.body);
            if (mounted) {
              setState(() {
                _followersCount = fList.length;
              });
            }
          }
        } catch (e) {
          debugPrint("Error fetching followers list: $e");
        }

        // Apply local follow fallback if count is 0 and locally followed
        final savedFollowerCount = prefs.getInt('follower_count_${widget.brandName}') ?? 0;
        if (_followersCount < savedFollowerCount) {
          _followersCount = savedFollowerCount;
        }
        if (_followersCount == 0 && isFollowedLocally) {
          _followersCount = 1;
        }

        // Fetch follow status if logged-in user is different from this brand
        if (token != null && userName.trim().toLowerCase() != widget.brandName.trim().toLowerCase()) {
          try {
            final statusResponse = await http.get(
              Uri.parse('${ApiConfig.baseUrl}/auth/follow-status/$_targetUserId'),
              headers: {'Authorization': 'Bearer $token'},
            );

            if (statusResponse.statusCode == 200) {
              final statusData = jsonDecode(statusResponse.body);
              final isF = (statusData['following'] == true) || isFollowedLocally;
              await prefs.setBool('following_${widget.brandName}', isF);
              FeedPostFollowButton.globalFollowNotifier.value = {
                'username': widget.brandName,
                'isFollowing': isF,
              };
              int countVal = _followersCount;
              if (statusData['followersCount'] != null) {
                countVal = int.tryParse(statusData['followersCount'].toString()) ?? countVal;
              } else if (statusData['followers'] != null) {
                countVal = int.tryParse(statusData['followers'].toString()) ?? countVal;
              } else if (isF && countVal == 0) {
                countVal = 1;
              }

              if (mounted) {
                setState(() {
                  _isFollowing = isF;
                  _followersCount = countVal;
                });
              }
            }
          } catch (e) {
            debugPrint("Error fetching follow status: $e");
          }
        }
      }
    } catch (e) {
      debugPrint("Error initializing follow status: $e");
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _toggleFollow() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final userRole = prefs.getString('userRole') ?? 'user';
      final userName = prefs.getString('userName') ?? '';

      if (userRole == 'shopowner' && userName == widget.brandName) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Owners cannot follow their own restaurant."),
            backgroundColor: Colors.orangeAccent,
          ),
        );
        return;
      }
      final newFollow = !_isFollowing;
      await prefs.setBool('following_${widget.brandName}', newFollow);

      final countKey = 'follower_count_${widget.brandName}';
      final currentCount = prefs.getInt(countKey) ?? 0;
      if (newFollow) {
        await prefs.setInt(countKey, currentCount + 1 > 0 ? currentCount + 1 : 1);
      } else {
        await prefs.setInt(countKey, currentCount > 0 ? currentCount - 1 : 0);
      }

      FeedPostFollowButton.globalFollowNotifier.value = {
        'username': widget.brandName,
        'isFollowing': newFollow,
      };

      setState(() {
        _isFollowing = newFollow;
        if (_isFollowing) {
          _followersCount++;
        } else {
          _followersCount = (_followersCount > 0) ? _followersCount - 1 : 0;
        }
      });

      if (_targetUserId != null) {
        final token = prefs.getString('jwtToken') ?? prefs.getString('auth_token');
        if (token != null) {
          final url = newFollow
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
      }
    } catch (e) {
      debugPrint("Error toggling follow: $e");
    }
  }

  Future<void> _handleMessageTap() async {
    final prefs = await SharedPreferences.getInstance();
    final myRole = prefs.getString('userRole') ?? 'user';

    // Rule 1: Customers CANNOT message other customers (Only Shops)
    if (myRole == 'user' && _targetUserRole == 'user') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Customers can only message registered Shops.'),
          behavior: SnackBarBehavior.floating,
          duration: Duration(seconds: 3),
        ),
      );
      return;
    }

    // Rule 2: Customer can ONLY message Shop IF they follow the shop!
    if (myRole == 'user' && !_isFollowing) {
      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          backgroundColor: const Color(0xFF22252B),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Row(
            children: [
              Icon(Icons.lock, color: Color(0xFFFFB800), size: 24),
              SizedBox(width: 8),
              Text('Follow Required', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
            ],
          ),
          content: Text(
            'You must follow ${widget.brandName} before you can send them a direct message.',
            style: const TextStyle(color: Colors.white70, fontSize: 14),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel', style: TextStyle(color: Colors.white38)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFE9610B),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              onPressed: () async {
                Navigator.pop(context);
                await _toggleFollow();
                if (_isFollowing && mounted) {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => DirectChatScreen(
                        targetUsername: widget.brandName,
                        targetUserPhoto: widget.brandLogo,
                        targetRole: _targetUserRole ?? 'shopowner',
                      ),
                    ),
                  );
                }
              },
              child: const Text('Follow & Message', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      );
      return;
    }

    // Allowed -> Open DirectChatScreen
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => DirectChatScreen(
          targetUsername: widget.brandName,
          targetUserPhoto: widget.brandLogo,
          targetRole: _targetUserRole ?? 'shopowner',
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
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(
            children: [
              Container(
                margin: const EdgeInsets.symmetric(vertical: 12),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.black12,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Text(
                  type == 'followers' ? 'Followers' : 'Following',
                  style: const TextStyle(
                    color: Colors.black,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const Divider(color: Colors.black12),
              Expanded(
                child: FutureBuilder<List<dynamic>>(
                  future: () async {
                    List<dynamic> list = [];
                    try {
                      final prefs = await SharedPreferences.getInstance();
                      final token = prefs.getString('jwtToken') ?? prefs.getString('auth_token');
                      if (token != null) {
                        final response = await http.get(
                          Uri.parse('${ApiConfig.baseUrl}/user/$type/$targetId'),
                          headers: {'Authorization': 'Bearer $token'},
                        );

                        if (response.statusCode == 200) {
                          list = jsonDecode(response.body) as List<dynamic>;
                        }
                      }
                      if (type == 'followers' && list.isEmpty && _isFollowing) {
                        final myName = prefs.getString('userName') ?? 'You';
                        list = [
                          {
                            'username': myName,
                            'bio': 'Following ${widget.brandName}',
                          }
                        ];
                      }
                    } catch (e) {
                      debugPrint("Error fetching follow list: $e");
                    }
                    return list;
                  }(),
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator(color: Color(0xFFE9610B)));
                    }
                    if (snapshot.hasError || !snapshot.hasData || snapshot.data!.isEmpty) {
                      return Center(
                        child: Text(
                          type == 'followers' ? 'No followers yet' : 'Not following anyone yet',
                          style: const TextStyle(color: Colors.black54, fontSize: 16),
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
                            style: const TextStyle(color: Colors.black, fontWeight: FontWeight.bold),
                          ),
                          subtitle: Text(
                            bio,
                            style: const TextStyle(color: Colors.black54),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF5F5F5),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: Colors.black12),
                            ),
                            child: const Text(
                              'Message',
                              style: TextStyle(color: Colors.black87, fontSize: 12, fontWeight: FontWeight.bold),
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.black, size: 28),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          widget.brandName,
          style: const TextStyle(
            color: Colors.black,
            fontSize: 22,
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: const [],
      ),
      body: NestedScrollView(
        headerSliverBuilder: (context, innerBoxIsScrolled) {
          // Safety: always parse bio to strip any encoded §CAT§/§WEB§ markers
          String rawDisplayBio = _bio.isNotEmpty ? _bio : widget.bio;
          final displayParsed = _parseEncodedBio(rawDisplayBio);
          final displayBio = displayParsed['bio'] ?? rawDisplayBio;
          final displayCat = _category.isNotEmpty ? _category : (displayParsed['category'] ?? widget.category);
          final displayPhone = _phone.isNotEmpty ? _phone : widget.phone;
          final displayWeb = _website.isNotEmpty ? _website : (displayParsed['website'] ?? widget.website);
          final displayEmail = _email.isNotEmpty ? _email : (displayParsed['email'] ?? widget.email);
          final displayLogo = _logoUrl.isNotEmpty ? _logoUrl : widget.brandLogo;
          final displayCover = _coverUrl.isNotEmpty ? _coverUrl : (displayParsed['cover'] ?? widget.coverImage);

          return [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Brand Logo and Stats Row
                    Row(
                      children: [
                        Container(
                          width: 85,
                          height: 85,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: const Color(0xFFF5F5F5),
                            border: Border.all(color: Colors.black12),
                            image: displayLogo.isNotEmpty &&
                                    displayLogo.startsWith('http') &&
                                    !displayLogo.contains('photo-1568901346375')
                                ? DecorationImage(
                                    image: NetworkImage(displayLogo),
                                    fit: BoxFit.cover,
                                  )
                                : null,
                          ),
                          child: (displayLogo.isEmpty ||
                                  !displayLogo.startsWith('http') ||
                                  displayLogo.contains('photo-1568901346375'))
                              ? Center(
                                  child: Text(
                                    widget.brandName.isNotEmpty ? widget.brandName[0].toUpperCase() : 'S',
                                    style: const TextStyle(
                                      color: Color(0xFFE9610B),
                                      fontSize: 32,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                )
                              : null,
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceAround,
                            children: [

                              Column(
                                children: [
                                  Text(
                                    '${_userReels.length}',
                                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.black),
                                  ),
                                  const SizedBox(height: 4),
                                  const Text('Reels', style: TextStyle(fontSize: 12, color: Colors.black54)),
                                ],
                              ),
                              Column(
                                children: [
                                  Text(
                                    '${_userPosts.length}',
                                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.black),
                                  ),
                                  const SizedBox(height: 4),
                                  const Text('Posts', style: TextStyle(fontSize: 12, color: Colors.black54)),
                                ],
                              ),
                              GestureDetector(
                                onTap: () {
                                  if (_targetUserId != null) {
                                    _showFollowListBottomSheet('followers', _targetUserId!);
                                  }
                                },
                                child: Column(
                                  children: [
                                    Text(
                                      '$_followersCount',
                                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.black),
                                    ),
                                    const SizedBox(height: 4),
                                    const Text('Followers', style: TextStyle(fontSize: 12, color: Colors.black54)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Brand Name
                    Text(
                      widget.brandName,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: Colors.black,
                      ),
                    ),
                    if (displayBio.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        displayBio,
                        style: const TextStyle(
                          fontSize: 15,
                          color: Colors.black87,
                          height: 1.3,
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),

                    // Tags & Details
                    if (displayCat.isNotEmpty) ...[
                      Row(
                        children: [
                          const Icon(Icons.restaurant_menu, size: 18, color: Colors.black54),
                          const SizedBox(width: 8),
                          Text(
                            displayCat,
                            style: const TextStyle(fontSize: 14, color: Colors.black87, fontWeight: FontWeight.w500),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                    ],
                    if (displayPhone.isNotEmpty) ...[
                      Row(
                        children: [
                          const Icon(Icons.phone, size: 18, color: Colors.black54),
                          const SizedBox(width: 8),
                          Text(
                            displayPhone,
                            style: const TextStyle(fontSize: 14, color: Colors.black87),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                    ],
                    if (displayWeb.isNotEmpty) ...[
                      Row(
                        children: [
                          const Icon(Icons.launch, size: 18, color: Colors.black54),
                          const SizedBox(width: 8),
                          Text(
                            displayWeb,
                            style: const TextStyle(
                              fontSize: 14,
                              color: Color(0xFF1E88E5),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                    ],
                    if (displayEmail.isNotEmpty) ...[
                      Row(
                        children: [
                          const Icon(Icons.email, size: 18, color: Colors.black54),
                          const SizedBox(width: 8),
                          Text(
                            displayEmail,
                            style: const TextStyle(fontSize: 14, color: Colors.black87),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                    ],
                    const SizedBox(height: 20),

                    // Following and Message Buttons
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: _isLoading ? null : _toggleFollow,
                            style: OutlinedButton.styleFrom(
                              side: const BorderSide(color: Colors.black12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              backgroundColor: _isFollowing ? Colors.white : const Color(0xFFE9610B),
                            ),
                            child: _isLoading
                                ? const SizedBox(
                                    height: 20,
                                    width: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      valueColor: AlwaysStoppedAnimation<Color>(Colors.grey),
                                    ),
                                  )
                                : Text(
                                    _isFollowing ? 'Following' : 'Follow',
                                    style: TextStyle(
                                      color: _isFollowing ? Colors.black : Colors.white,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 16,
                                    ),
                                  ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: OutlinedButton(
                            onPressed: _handleMessageTap,
                            style: OutlinedButton.styleFrom(
                              side: const BorderSide(color: Colors.black12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                            ),
                            child: const Text(
                              'Message',
                              style: TextStyle(
                                color: Colors.black,
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: TabBar(
                controller: _tabController,
                isScrollable: false,
                indicatorColor: const Color(0xFFFFB800),
                indicatorWeight: 3.0,
                labelColor: Colors.black,
                unselectedLabelColor: Colors.black38,
                tabs: const [
                  Tab(icon: Icon(Icons.video_library_outlined, size: 26)),
                  Tab(icon: Icon(Icons.grid_on_rounded, size: 26)),
                ],
              ),
            ),
          ];
        },
        body: Builder(
          builder: (context) {
            final List<Map<String, dynamic>> reelsOnly = _userReels.where((r) {
              final vUrl = (r['videoUrl'] ?? r['dealVideo'] ?? r['mediaUrl'] ?? '').toString();
              return vUrl.isNotEmpty && vUrl.startsWith('http');
            }).toList();

            final List<Map<String, dynamic>> postsOnly = [..._userPosts, ..._userReels.where((r) {
              final vUrl = (r['videoUrl'] ?? r['dealVideo'] ?? r['mediaUrl'] ?? '').toString();
              return vUrl.isEmpty || !vUrl.startsWith('http') || r['type'] == 'POST';
            })];

            final displayReels = reelsOnly.isNotEmpty ? reelsOnly : _userReels;
            final displayPosts = postsOnly.isNotEmpty ? postsOnly : _userPosts;

            return TabBarView(
              controller: _tabController,
              children: [
                // Tab 0: Reels Only (Videos)
                _buildMediaGrid(
                  displayReels.isNotEmpty 
                      ? displayReels 
                      : _deals.where((d) => d['isReel'] == true).toList(), 
                  isReelTab: true,
                ),
                // Tab 1: Photo Posts Only
                _buildMediaGrid(
                  displayPosts.isNotEmpty 
                      ? displayPosts 
                      : _deals.where((d) => d['isReel'] != true).toList(), 
                  isReelTab: false,
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildMediaGrid(List<Map<String, dynamic>> mediaList, {required bool isReelTab}) {
    if (_isLoadingMedia) {
      return const Center(child: CircularProgressIndicator(color: Colors.black26));
    }

    if (mediaList.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              isReelTab ? Icons.video_library_outlined : Icons.grid_on_outlined,
              color: Colors.black26,
              size: 48,
            ),
            const SizedBox(height: 8),
            Text(
              isReelTab ? 'No Reels shared yet' : 'No Posts shared yet',
              style: const TextStyle(color: Colors.black54, fontSize: 15),
            ),
          ],
        ),
      );
    }

    return GridView.builder(
      padding: const EdgeInsets.all(2.0),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 2.0,
        mainAxisSpacing: 2.0,
        childAspectRatio: 1.0,
      ),
      itemCount: mediaList.length,
      itemBuilder: (context, index) {
        final item = mediaList[index];
        final String rawImageUrl = (item['imageUrl'] ?? item['thumbnailUrl'] ?? item['productImage'] ?? item['dealImage'] ?? '').toString();
        final String rawVideoUrl = (item['videoUrl'] ?? item['dealVideo'] ?? item['mediaUrl'] ?? item['localVideoPath'] ?? '').toString();
        final bool isVideo = item['type'] == 'REEL' || rawVideoUrl.isNotEmpty || (item['isReel'] == true);

        final bool hasHttpImage = rawImageUrl.isNotEmpty && (rawImageUrl.startsWith('http') || rawImageUrl.startsWith('/'));

        Widget thumbnailWidget;
        if (hasHttpImage) {
          thumbnailWidget = Image.network(
            rawImageUrl,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) {
              if (rawVideoUrl.isNotEmpty) {
                return VideoThumbnailTile(
                  videoUrl: rawVideoUrl,
                  fallbackImageUrl: rawImageUrl,
                );
              }
              return Image.network(
                'https://images.unsplash.com/photo-1546069901-ba9599a7e63c?w=500',
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Container(color: Colors.grey[900], child: const Icon(Icons.image, color: Colors.white38)),
              );
            },
          );
        } else if (rawImageUrl.isNotEmpty && File(rawImageUrl).existsSync()) {
          thumbnailWidget = Image.file(
            File(rawImageUrl),
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => Container(color: Colors.grey[900], child: const Icon(Icons.image, color: Colors.white38)),
          );
        } else if (rawVideoUrl.isNotEmpty) {
          thumbnailWidget = VideoThumbnailTile(
            videoUrl: rawVideoUrl,
            fallbackImageUrl: rawImageUrl,
          );
        } else {
          thumbnailWidget = Image.network(
            'https://images.unsplash.com/photo-1546069901-ba9599a7e63c?w=500',
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => Container(color: Colors.grey[900], child: const Icon(Icons.image, color: Colors.white38)),
          );
        }

        return GestureDetector(
          onTap: () async {
            final dynamic navResult = await Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => ProfileReelsPlayerScreen(
                  reels: mediaList,
                  initialIndex: index,
                  onReelDeleted: () {
                    _fetchBrandMedia();
                  },
                ),
              ),
            );
            if (navResult is int && mounted) {
              Navigator.pop(context, navResult);
            } else if (navResult == true && mounted) {
              _fetchBrandMedia();
              setState(() {});
            }
          },
          child: Stack(
            fit: StackFit.expand,
            children: [
              thumbnailWidget,
              if (isVideo)
                const Positioned(
                  top: 8,
                  right: 8,
                  child: Icon(
                    Icons.play_arrow_rounded,
                    color: Colors.white,
                    size: 22,
                    shadows: [Shadow(color: Colors.black87, blurRadius: 4)],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
