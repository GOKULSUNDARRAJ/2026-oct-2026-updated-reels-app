import 'dart:io';
import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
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
  Map<String, String> _parseEncodedBio(String rawBio) {
    String bio = rawBio;
    String category = '';
    String website = '';
    String email = '';
    String cover = '';

    String extractMarkerVal(String text, List<String> markers) {
      for (final m in markers) {
        final idx = text.indexOf(m);
        if (idx >= 0) {
          final start = idx + m.length;
          int end = text.indexOf('\n', start);
          if (end < 0) end = text.length;
          final val = text.substring(start, end).trim();
          if (val.isNotEmpty) return val;
        }
      }
      return '';
    }

    final catMarkers = ['[CAT]', '§CAT§', '||CAT||', ' CAT '];
    final webMarkers = ['[WEB]', '§WEB§', '||WEB||', ' WEB '];
    final emaMarkers = ['[EMA]', '§EMA§', '||EMA||', ' EMA '];
    final covMarkers = ['[COV]', '§COV§', '||COV||', ' COV '];

    int firstDelimIdx = rawBio.length;
    for (final markers in [catMarkers, webMarkers, emaMarkers, covMarkers]) {
      for (final m in markers) {
        final idx = rawBio.indexOf(m);
        if (idx >= 0 && idx < firstDelimIdx) {
          firstDelimIdx = idx;
        }
      }
    }

    bio = rawBio.substring(0, firstDelimIdx).trimRight();
    category = extractMarkerVal(rawBio, catMarkers);
    website = extractMarkerVal(rawBio, webMarkers);
    email = extractMarkerVal(rawBio, emaMarkers);
    cover = extractMarkerVal(rawBio, covMarkers);
    if (cover.isNotEmpty && !cover.startsWith('http')) {
      cover = 'https://firebasestorage.googleapis.com/v0/b/${ApiConfig.storageBucket}/o/profile_covers%2F$cover';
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
    HomeScreen.globalDeletedPostNotifier.addListener(_onGlobalDeletedPost);
  }

  void _onGlobalDeletedPost() {
    final deletedId = HomeScreen.globalDeletedPostNotifier.value;
    if (deletedId != null && deletedId.isNotEmpty && mounted) {
      setState(() {
        _userReels.removeWhere((r) => r['id']?.toString().trim() == deletedId.trim() ||
            r['localVideoPath']?.toString().trim() == deletedId.trim() ||
            r['localImagePath']?.toString().trim() == deletedId.trim());
        _userPosts.removeWhere((p) => p['id']?.toString().trim() == deletedId.trim() ||
            p['localVideoPath']?.toString().trim() == deletedId.trim() ||
            p['localImagePath']?.toString().trim() == deletedId.trim());
      });
    }
  }

  bool _isSamePost(Map<String, dynamic> a, Map<String, dynamic> b) {
    final idA = a['id']?.toString().trim();
    final idB = b['id']?.toString().trim();
    if (idA != null && idB != null && idA.isNotEmpty && idB.isNotEmpty && idA == idB) return true;

    final sIdA = a['serverId']?.toString().trim();
    final sIdB = b['serverId']?.toString().trim();
    if (sIdA != null && sIdA.isNotEmpty && (sIdA == idB || sIdA == sIdB)) return true;
    if (sIdB != null && sIdB.isNotEmpty && (sIdB == idA || sIdB == sIdA)) return true;

    final fIdA = a['feedItemId']?.toString().trim();
    final fIdB = b['feedItemId']?.toString().trim();
    if (fIdA != null && fIdA.isNotEmpty && (fIdA == idB || fIdA == fIdB || fIdA == sIdB)) return true;
    if (fIdB != null && fIdB.isNotEmpty && (fIdB == idA || fIdB == fIdA || fIdB == sIdA)) return true;

    // Match optimistic local post with confirmed server post by unique uploaded HTTP media URL
    final vidA = (a['videoUrl'] ?? a['dealVideo'] ?? a['mediaUrl'])?.toString().trim();
    final vidB = (b['videoUrl'] ?? b['dealVideo'] ?? b['mediaUrl'])?.toString().trim();
    if (vidA != null && vidB != null && vidA.isNotEmpty && vidB.isNotEmpty && vidA.startsWith('http') && !isGenericMediaUrl(vidA) && vidA == vidB) {
      return true;
    }

    final imgA = (a['imageUrl'] ?? a['productImage'] ?? a['dealImage'] ?? a['thumbnailUrl'] ?? a['coverUrl'])?.toString().trim();
    final imgB = (b['imageUrl'] ?? b['productImage'] ?? b['dealImage'] ?? b['thumbnailUrl'] ?? b['coverUrl'])?.toString().trim();
    if (imgA != null && imgB != null && imgA.isNotEmpty && imgB.isNotEmpty && imgA.startsWith('http') && !isGenericMediaUrl(imgA) && imgA == imgB) {
      return true;
    }

    return false;
  }

  List<Map<String, dynamic>> _deduplicateMediaList(List<Map<String, dynamic>> list) {
    final List<Map<String, dynamic>> result = [];
    for (final item in list) {
      final existingIndex = result.indexWhere((r) => _isSamePost(r, item));
      if (existingIndex == -1) {
        result.add(item);
      } else {
        // Merge richer local fields if available
        final existing = result[existingIndex];
        if (item['localVideoPath'] != null && existing['localVideoPath'] == null) existing['localVideoPath'] = item['localVideoPath'];
        if (item['localImagePath'] != null && existing['localImagePath'] == null) existing['localImagePath'] = item['localImagePath'];
        if (item['videoClips'] != null && existing['videoClips'] == null) existing['videoClips'] = item['videoClips'];
        if (item['audioClips'] != null && existing['audioClips'] == null) existing['audioClips'] = item['audioClips'];
      }
    }
    return result;
  }

  Future<void> _loadCachedBrandMedia() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final brandKey = widget.brandName.trim().toLowerCase();
      final cachedReelsJson = prefs.getString('cached_brand_reels_$brandKey');
      final cachedPostsJson = prefs.getString('cached_brand_posts_$brandKey');
      final cachedLogo = prefs.getString('cached_brand_logo_$brandKey');
      final rawDeleted = prefs.getStringList('deleted_reel_ids') ?? [];
      final deletedIds = rawDeleted.where((k) => !isGenericMediaUrl(k) && !k.contains('_')).toSet();

      bool isDeleted(Map<String, dynamic> m) {
        final id = m['id']?.toString().trim();
        if (id != null && id.isNotEmpty && deletedIds.contains(id)) return true;
        final serverId = m['serverId']?.toString().trim();
        if (serverId != null && serverId.isNotEmpty && deletedIds.contains(serverId)) return true;
        final feedItemId = m['feedItemId']?.toString().trim();
        if (feedItemId != null && feedItemId.isNotEmpty && deletedIds.contains(feedItemId)) return true;
        return false;
      }

      List<Map<String, dynamic>> cachedReels = [];
      List<Map<String, dynamic>> cachedPosts = [];

      if (cachedReelsJson != null && cachedReelsJson.isNotEmpty) {
        final List<dynamic> dec = jsonDecode(cachedReelsJson);
        cachedReels = dec.map((e) => Map<String, dynamic>.from(e as Map)).where((m) => !isDeleted(m)).toList();
      }
      if (cachedPostsJson != null && cachedPostsJson.isNotEmpty) {
        final List<dynamic> dec = jsonDecode(cachedPostsJson);
        cachedPosts = dec.map((e) => Map<String, dynamic>.from(e as Map)).where((m) => !isDeleted(m)).toList();
      }

      final localSaved = prefs.getStringList('local_shared_reels') ?? [];
      for (final s in localSaved) {
        try {
          final m = jsonDecode(s) as Map<String, dynamic>;
          if (isDeleted(m)) continue;
          final u = (m['username'] ?? m['userName'] ?? '').toString().trim().toLowerCase();
          if (u == brandKey) {
            final isPost = m['type'] == 'POST' || m['type'] == 'PHOTO' || m['type'] == 'IMAGE';
            if (isPost) {
              if (!cachedPosts.any((p) => _isSamePost(p, m))) {
                cachedPosts.insert(0, m);
              }
            } else {
              if (!cachedReels.any((r) => _isSamePost(r, m))) {
                cachedReels.insert(0, m);
              }
            }
          }
        } catch (_) {}
      }

      cachedReels = _deduplicateMediaList(cachedReels);
      cachedPosts = _deduplicateMediaList(cachedPosts);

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
      final prefs = await SharedPreferences.getInstance();
      final rawDeleted = prefs.getStringList('deleted_reel_ids') ?? [];
      final deletedIds = rawDeleted.toSet();

      bool isDeleted(Map<String, dynamic> m) {
        final id = m['id']?.toString().trim();
        if (id != null && id.isNotEmpty && deletedIds.contains(id)) return true;
        final serverId = m['serverId']?.toString().trim();
        if (serverId != null && serverId.isNotEmpty && deletedIds.contains(serverId)) return true;
        final feedItemId = m['feedItemId']?.toString().trim();
        if (feedItemId != null && feedItemId.isNotEmpty && deletedIds.contains(feedItemId)) return true;
        return false;
      }

      final url = '${ApiConfig.baseUrl}/user/reels?limit=50&username=${Uri.encodeComponent(widget.brandName)}';
      final response = await http.get(Uri.parse(url));
      if (response.statusCode == 200) {
        final List<dynamic> rawMedia = jsonDecode(response.body);
        final List<Map<String, dynamic>> parsedReels = [];
        final List<Map<String, dynamic>> parsedPosts = [];
        String? foundUserPhoto;

        final localSaved = prefs.getStringList('local_shared_reels') ?? [];
        final List<Map<String, dynamic>> localSavedItems = [];
        for (final s in localSaved) {
          try {
            final m = jsonDecode(s) as Map<String, dynamic>;
            final mid = m['id']?.toString().trim();
            if (!isDeleted(m) && (mid == null || !deletedIds.contains(mid))) {
              localSavedItems.add(m);
            }
          } catch (_) {}
        }

        for (final item in rawMedia) {
          final itemId = item['id']?.toString().trim();
          if (itemId != null && itemId.isNotEmpty && deletedIds.contains(itemId)) continue;
          if (item is Map && isDeleted(Map<String, dynamic>.from(item))) continue;

          final rawType = (item['type'] ?? 'REEL').toString().toUpperCase();
          final videoUrl = (item['videoUrl'] ?? item['dealVideo'] ?? item['mediaUrl'] ?? '').toString().trim();
          final imageUrl = (item['imageUrl'] ?? item['productImage'] ?? item['dealImage'] ?? '').toString().trim();
          final bool hasValidVideo = videoUrl.isNotEmpty && (videoUrl.startsWith('http') || videoUrl.endsWith('.mp4'));
          final isPost = rawType == 'POST' || rawType == 'POSE' || rawType == 'PHOTO' || !hasValidVideo;
          final uPhoto = (item['userPhoto'] ?? item['user_photo'] ?? item['authorPhoto'] ?? '').toString();

          if (uPhoto.isNotEmpty && uPhoto.startsWith('http') && !uPhoto.contains('photo-1568901346375') && foundUserPhoto == null) {
            foundUserPhoto = uPhoto;
          }

          final Map<String, dynamic> mediaItem = Map<String, dynamic>.from(item is Map ? item : {});
          mediaItem['id'] = item['id'];
          mediaItem['type'] = isPost ? 'POST' : 'REEL';
          mediaItem['videoUrl'] = isPost ? null : videoUrl;
          mediaItem['imageUrl'] = imageUrl;
          mediaItem['caption'] = item['caption'] ?? '';
          mediaItem['username'] = item['userName'] ?? item['username'] ?? widget.brandName;
          mediaItem['userPhoto'] = uPhoto.isNotEmpty ? uPhoto : widget.brandLogo;
          mediaItem['musicName'] = item['musicName'] ?? 'Original Sound';
          mediaItem['likes'] = item['likesCount'] ?? item['likes'] ?? '0';
          mediaItem['comments'] = item['commentsCount'] ?? item['comments'] ?? '0';
          mediaItem['shares'] = item['sharesCount'] ?? item['shares'] ?? '0';
          mediaItem['views'] = item['viewsCount'] ?? item['views'] ?? '0';

          // Enrich with local metadata if available
          for (final l in localSavedItems) {
            if (_isSamePost(l, mediaItem)) {
              if (l['localVideoPath'] != null) mediaItem['localVideoPath'] = l['localVideoPath'];
              if (l['localImagePath'] != null) mediaItem['localImagePath'] = l['localImagePath'];
              if (l['videoClips'] != null) mediaItem['videoClips'] = l['videoClips'];
              if (l['audioClips'] != null) mediaItem['audioClips'] = l['audioClips'];
              if (l['isFinalComposited'] != null) mediaItem['isFinalComposited'] = l['isFinalComposited'];
              break;
            }
          }

          if (isPost) {
            if (!parsedPosts.any((p) => _isSamePost(p, mediaItem))) {
              parsedPosts.add(mediaItem);
            }
          } else {
            if (!parsedReels.any((r) => _isSamePost(r, mediaItem))) {
              parsedReels.add(mediaItem);
            }
          }
        }

        // Also add any local unpublished/pending reels for this brand (avoid duplicates)
        for (final l in localSavedItems) {
          if (isDeleted(l)) continue;
          final u = (l['username'] ?? l['userName'] ?? '').toString().trim().toLowerCase();
          if (u == widget.brandName.trim().toLowerCase()) {
            final rawType = (l['type'] ?? 'REEL').toString().toUpperCase();
            final lVid = (l['videoUrl'] ?? l['localVideoPath'] ?? '').toString().trim();
            final bool hasValidVideo = lVid.isNotEmpty && (lVid.startsWith('http') || lVid.endsWith('.mp4') || File(lVid).existsSync());
            final isPost = rawType == 'POST' || rawType == 'PHOTO' || rawType == 'IMAGE' || !hasValidVideo;
            if (isPost) {
              if (!parsedPosts.any((p) => _isSamePost(p, l))) {
                parsedPosts.insert(0, l);
              }
            } else {
              if (!parsedReels.any((r) => _isSamePost(r, l))) {
                parsedReels.insert(0, l);
              }
            }
          }
        }

        final uniqueReels = _deduplicateMediaList(parsedReels);
        final uniquePosts = _deduplicateMediaList(parsedPosts);

        if (mounted) {
          setState(() {
            _userReels = uniqueReels;
            _userPosts = uniquePosts;
            _isLoadingMedia = false;
            if (foundUserPhoto != null && foundUserPhoto.isNotEmpty) {
              _logoUrl = foundUserPhoto;
            }
          });

          // Save deduplicated lists to local disk cache (SharedPreferences)
          try {
            final brandKey = widget.brandName.trim().toLowerCase();
            await prefs.setString('cached_brand_reels_$brandKey', jsonEncode(uniqueReels));
            await prefs.setString('cached_brand_posts_$brandKey', jsonEncode(uniquePosts));
            if (foundUserPhoto != null && foundUserPhoto.isNotEmpty) {
              await prefs.setString('cached_brand_logo_$brandKey', foundUserPhoto);
            }
            debugPrint("LOGCAT_DEBUG: [BrandProfile] Saved ${uniqueReels.length} unique reels to local cache for ${widget.brandName}");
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
    HomeScreen.globalDeletedPostNotifier.removeListener(_onGlobalDeletedPost);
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

      if (userName.isNotEmpty && userName.trim().toLowerCase() == widget.brandName.trim().toLowerCase()) {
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
                            image: (displayLogo.isNotEmpty &&
                                    displayLogo.startsWith('http') &&
                                    !displayLogo.contains('photo-1568901346375'))
                                ? DecorationImage(
                                    image: NetworkImage(displayLogo),
                                    fit: BoxFit.cover,
                                  )
                                : const DecorationImage(
                                    image: AssetImage('assets/icons/avatar_placeholder.png'),
                                    fit: BoxFit.cover,
                                  ),
                          ),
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
                  Tab(icon: ReelTabIcon(color: Colors.black87, size: 24)),
                  Tab(icon: Icon(Icons.grid_on_rounded, size: 26)),
                ],
              ),
            ),
          ];
        },
        body: Builder(
          builder: (context) {
            final displayReels = _userReels;
            final displayPosts = _userPosts;

            return TabBarView(
              controller: _tabController,
              children: [
                // Tab 0: Reels Only (Videos)
                _buildMediaGrid(
                  displayReels,
                  isReelTab: true,
                ),
                // Tab 1: Photo Posts Only
                _buildMediaGrid(
                  displayPosts,
                  isReelTab: false,
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  String _resolveMediaThumbnail(Map<String, dynamic> item) {
    final candidates = [
      item['localImagePath'],
      item['coverPath'],
      item['customCoverPath'],
      item['coverImagePath'],
      item['coverUrl'],
      item['imageUrl'],
      item['thumbnailUrl'],
      item['thumbnail'],
      item['productImage'],
      item['dealImage'],
      item['mediaPath'],
    ];
    for (final c in candidates) {
      if (c != null && c.toString().trim().isNotEmpty) {
        final str = c.toString().trim();
        final clean = str.startsWith('file://') ? str.replaceFirst('file://', '') : str;
        if (clean.startsWith('http') || File(clean).existsSync()) {
          final lower = clean.toLowerCase().split('?').first;
          if (lower.endsWith('.jpg') || lower.endsWith('.jpeg') || lower.endsWith('.png') || lower.endsWith('.webp') || lower.contains('cloudinary') || lower.contains('unsplash') || lower.contains('firebasestorage') || (!lower.endsWith('.mp4') && !lower.endsWith('.mov'))) {
            return clean;
          }
        }
      }
    }
    if (item['videoClips'] is List && (item['videoClips'] as List).isNotEmpty) {
      for (final clip in (item['videoClips'] as List)) {
        if (clip is Map) {
          final cp = (clip['localImagePath'] ?? clip['coverPath'] ?? clip['customCoverPath'] ?? clip['mediaPath'] ?? clip['path'] ?? clip['imagePath'] ?? clip['mockUrl'])?.toString().trim() ?? '';
          final clean = cp.startsWith('file://') ? cp.replaceFirst('file://', '') : cp;
          if (clean.isNotEmpty && (clean.startsWith('http') || File(clean).existsSync())) {
            final lower = clean.toLowerCase().split('?').first;
            if (lower.endsWith('.jpg') || lower.endsWith('.jpeg') || lower.endsWith('.png') || lower.endsWith('.webp')) {
              return clean;
            }
          }
        }
      }
    }
    return '';
  }

  Widget _buildMediaGrid(List<Map<String, dynamic>> mediaList, {required bool isReelTab}) {
    if (_isLoadingMedia) {
      return const Center(child: CircularProgressIndicator(color: Colors.black26));
    }

    if (mediaList.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 48.0, horizontal: 24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.black.withOpacity(0.04),
                  border: Border.all(color: Colors.black12, width: 1.5),
                ),
                child: Icon(
                  isReelTab ? Icons.videocam_outlined : Icons.grid_on_rounded,
                  color: const Color(0xFFE9610B),
                  size: 34,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                isReelTab ? 'No Reels shared yet' : 'No Posts shared yet',
                style: const TextStyle(color: Colors.black87, fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              Text(
                isReelTab
                    ? 'When ${widget.brandName} shares reels, they will appear here.'
                    : 'When ${widget.brandName} shares posts, they will appear here.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.black54, fontSize: 13),
              ),
            ],
          ),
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
        final String rawImageUrl = _resolveMediaThumbnail(item);
        final String rawVideoUrl = (item['videoUrl'] ?? item['dealVideo'] ?? item['mediaUrl'] ?? item['localVideoPath'] ?? '').toString().trim();
        final bool isVideo = isReelTab && item['type'] == 'REEL' && rawVideoUrl.isNotEmpty && !rawVideoUrl.endsWith('.jpg') && !rawVideoUrl.endsWith('.jpeg') && !rawVideoUrl.endsWith('.png');

        final cleanImg = rawImageUrl.startsWith('file://') ? rawImageUrl.replaceFirst('file://', '') : rawImageUrl;
        final bool isHttpImg = cleanImg.startsWith('http');
        final bool isLocalImg = cleanImg.isNotEmpty && !isHttpImg && File(cleanImg).existsSync();

        Widget thumbnailWidget;
        if (isHttpImg) {
          thumbnailWidget = CachedNetworkImage(
            imageUrl: cleanImg,
            fit: BoxFit.cover,
            placeholder: (_, __) => const ProfileThumbnailPlaceholder(),
            errorWidget: (_, __, ___) {
              if (rawVideoUrl.isNotEmpty) {
                return VideoThumbnailTile(
                  videoUrl: rawVideoUrl,
                  fallbackImageUrl: cleanImg,
                );
              }
              return const ProfileThumbnailPlaceholder();
            },
          );
        } else if (isLocalImg) {
          thumbnailWidget = Image.file(
            File(cleanImg),
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => const ProfileThumbnailPlaceholder(),
          );
        } else if (rawVideoUrl.isNotEmpty) {
          thumbnailWidget = VideoThumbnailTile(
            videoUrl: rawVideoUrl,
            fallbackImageUrl: cleanImg,
          );
        } else {
          thumbnailWidget = const ProfileThumbnailPlaceholder();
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
