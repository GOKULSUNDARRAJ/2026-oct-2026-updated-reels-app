part of 'brand_profile_screen.dart';

extension _BrandProfileHelpersPart on _BrandProfileScreenState {
  Future<void> _initializeFollowStatus() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final userRole = prefs.getString('userRole') ?? 'user';
      final userName = prefs.getString('userName') ?? prefs.getString('username') ?? '';
      final myUserPhoto = prefs.getString('userPhoto') ?? prefs.getString('profilePhoto') ?? '';

      if (widget.isOwner) {
        final savedBio = prefs.getString('userBio') ?? prefs.getString('bio') ?? '';
        final savedCat = prefs.getString('userCategory') ?? prefs.getString('category') ?? '';
        final savedPhone = prefs.getString('userPhone') ?? prefs.getString('phoneNumber') ?? '';
        final savedWeb = prefs.getString('userWebsite') ?? prefs.getString('website') ?? '';
        final savedEmail = prefs.getString('userEmail') ?? '';
        final savedCover = prefs.getString('shopCoverImage') ?? '';
        if (mounted) {
          setState(() {
            _isOwner = true;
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
      final token = prefs.getString('jwtToken') ?? prefs.getString('auth_token');
      if (mounted) {
        setState(() {
          _isFollowing = isFollowedLocally;
        });
      }

      // 1. Fetch complete real-time Shop Details from our dedicated API endpoint!
      final shopIdentifier = (_targetUserId != null) ? _targetUserId.toString() : Uri.encodeComponent(widget.brandName);
      try {
        final shopRes = await http.get(
          Uri.parse('${ApiConfig.baseUrl}/auth/shop/$shopIdentifier'),
          headers: {if (token != null) 'Authorization': 'Bearer $token'},
        );

        if (shopRes.statusCode == 200) {
          final shopData = jsonDecode(shopRes.body);
          if (mounted) {
            setState(() {
              _targetUserId = shopData['id'] ?? _targetUserId;
              _targetUserRole = shopData['role'] ?? _targetUserRole;
              if ((shopData['bio'] ?? '').toString().isNotEmpty) {
                final pb = _parseEncodedBio(shopData['bio'].toString());
                _bio = pb['bio'] ?? '';
                if (_category.isEmpty && (pb['category'] ?? '').isNotEmpty) _category = pb['category']!;
                if (_website.isEmpty && (pb['website'] ?? '').isNotEmpty) _website = pb['website']!;
                if (_email.isEmpty && (pb['email'] ?? '').isNotEmpty) _email = pb['email']!;
              }
              if ((shopData['category'] ?? '').toString().isNotEmpty) _category = shopData['category'].toString();
              if ((shopData['phoneNumber'] ?? shopData['phone'] ?? '').toString().isNotEmpty) {
                _phone = (shopData['phoneNumber'] ?? shopData['phone']).toString();
              }
              if ((shopData['website'] ?? '').toString().isNotEmpty) _website = shopData['website'].toString();
              if ((shopData['email'] ?? '').toString().isNotEmpty) _email = shopData['email'].toString();
              if ((shopData['userPhoto'] ?? '').toString().isNotEmpty) _logoUrl = shopData['userPhoto'].toString();
              if ((shopData['coverImage'] ?? '').toString().isNotEmpty) _coverUrl = shopData['coverImage'].toString();
              if ((shopData['address'] ?? '').toString().isNotEmpty) _address = shopData['address'].toString();
              if ((shopData['location'] ?? '').toString().isNotEmpty) _location = shopData['location'].toString();
              if (shopData['latitude'] != null) _latitude = double.tryParse(shopData['latitude'].toString());
              if (shopData['longitude'] != null) _longitude = double.tryParse(shopData['longitude'].toString());
              if ((shopData['openingHours'] ?? '').toString().isNotEmpty) _openingHours = shopData['openingHours'].toString();
              if ((shopData['status'] ?? '').toString().isNotEmpty) _shopStatus = shopData['status'].toString();
              _isVerified = shopData['isVerified'] == true || shopData['isVerified'] == 1;
              if (shopData['followersCount'] != null) _followersCount = (shopData['followersCount'] as num).toInt();
              if (shopData['followingCount'] != null) _followingCount = (shopData['followingCount'] as num).toInt();
              if (shopData['postsCount'] != null) _postsCount = (shopData['postsCount'] as num).toInt();
              if (shopData['reelsCount'] != null) _reelsCount = (shopData['reelsCount'] as num).toInt();
              if (shopData['reelSwipes'] != null) _reelSwipes = (shopData['reelSwipes'] as num).toInt();
              if (shopData['postSwipes'] != null) _postSwipes = (shopData['postSwipes'] as num).toInt();
              if (shopData['totalSwipes'] != null) {
                _totalSwipes = (shopData['totalSwipes'] as num).toInt();
              } else {
                _totalSwipes = _reelSwipes + _postSwipes;
              }
              _isFollowing = (shopData['isFollowing'] == true) || isFollowedLocally;
              _createdAt = (shopData['createdAt'] ?? '').toString();
              final newShopId = (shopData['shopId'] ?? '').toString().trim();
              if (newShopId.isNotEmpty) {
                _shopId = newShopId;
              }
              if (shopData['isRewardEnabled'] != null) {
                _isRewardEnabled = shopData['isRewardEnabled'] != false && shopData['isRewardEnabled'] != 0;
              }
              _syncTabController();
              _isLoading = false;
            });
            _refreshSwipeStats();
            _fetchBrandMedia();
            if (_hasRewardsTab) {
              _fetchShopRewards();
            }
            return;
          }
        }
      } catch (e) {
        debugPrint("Error calling /auth/shop/$shopIdentifier: $e");
      }

      // Fallback 1: Resolve brandName to user profile in backend (legacy)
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

          final newShopId = (userData['shopId'] ?? '').toString().trim();
          final bool? newRewardEnabled = userData['isRewardEnabled'] != null
              ? (userData['isRewardEnabled'] != false && userData['isRewardEnabled'] != 0)
              : null;

          if (mounted) {
            setState(() {
              if (b.isNotEmpty) _bio = b;
              if (c.isNotEmpty) _category = c;
              if (p.isNotEmpty) _phone = p;
              if (w.isNotEmpty) _website = w;
              if (em.isNotEmpty) _email = em;
              if (l.isNotEmpty) _logoUrl = l;
              _coverUrl = cov;
              if (newShopId.isNotEmpty) _shopId = newShopId;
              if (newRewardEnabled != null) _isRewardEnabled = newRewardEnabled;
              _syncTabController();
            });
            if (_hasRewardsTab) {
              _fetchShopRewards();
            }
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
                  _coverUrl = rcov;
                });
              }
              break;
            }
          }
        }
      } catch (e) {
        debugPrint("Error fetching restaurants fallback: $e");
      }

      // 2. Load brand-specific saved profile values from SharedPreferences (only as offline fallback)
      final savedBio = prefs.getString('profile_bio_${widget.brandName}');
      final savedCat = prefs.getString('profile_category_${widget.brandName}');
      final savedCover = prefs.getString('profile_cover_${widget.brandName}');
      final savedPhone = prefs.getString('profile_phone_${widget.brandName}');
      final savedWeb = prefs.getString('profile_website_${widget.brandName}');
      final savedEmail = prefs.getString('profile_email_${widget.brandName}');
      final savedPhoto = prefs.getString('profile_photo_${widget.brandName}');

      if (mounted) {
        setState(() {
          if (_bio.isEmpty && savedBio != null && savedBio.isNotEmpty) _bio = savedBio;
          if (_category.isEmpty && savedCat != null && savedCat.isNotEmpty) _category = savedCat;
          if (_coverUrl.isEmpty && savedCover != null && savedCover.isNotEmpty) _coverUrl = savedCover;
          if (_phone.isEmpty && savedPhone != null && savedPhone.isNotEmpty) _phone = savedPhone;
          if (_website.isEmpty && savedWeb != null && savedWeb.isNotEmpty) _website = savedWeb;
          if (_email.isEmpty && savedEmail != null && savedEmail.isNotEmpty) _email = savedEmail;
          if (_logoUrl.isEmpty && savedPhoto != null && savedPhoto.isNotEmpty) _logoUrl = savedPhoto;
        });
      }

      // 2. Fetch followers count and follow status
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

      if (newFollow && widget.brandName.isNotEmpty) {
        final myUsername = prefs.getString('userName') ?? prefs.getString('username') ?? 'balt.user';
        final myPhoto = prefs.getString('userPhoto') ?? prefs.getString('profilePhoto') ?? '';
        NotificationStorage.createNotification(
          type: 'follow',
          fromUsername: myUsername,
          fromUserPhoto: myPhoto,
          toUsername: widget.brandName,
          message: 'started following your shop.',
        );
      }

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

      if (_shopId != null && _shopId!.isNotEmpty) {
        try {
          if (newFollow) {
            MyDDAuthService.followAgent(agentId: _shopId!);
          } else {
            MyDDAuthService.unfollowAgent(agentId: _shopId!);
          }
        } catch (e) {
          debugPrint("[BrandProfile] Error syncing MyDD follow: $e");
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
                child: Row(
                  children: [
                    Text(
                      type == 'followers' ? 'Followers' : 'Following',
                      style: const TextStyle(
                        color: Colors.black,
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (type == 'followers' && _ddFollowersCount > 0) ...[
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: const Color(0xFFE9610B).withOpacity(0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '${_followersCount + _ddFollowersCount} Total',
                          style: const TextStyle(
                            color: Color(0xFFE9610B),
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ],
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
                        final myPhoto = prefs.getString('userPhoto') ?? '';
                        list = [
                          {
                            'username': myName,
                            'bio': 'Following ${widget.brandName}',
                            'userPhoto': myPhoto,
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
                    final list = snapshot.data ?? [];
                    final bool showDdRow = (type == 'followers' && _ddFollowersCount > 0);

                    if (list.isEmpty && !showDdRow) {
                      return Center(
                        child: Text(
                          type == 'followers' ? 'No followers yet' : 'Not following anyone yet',
                          style: const TextStyle(color: Colors.black54, fontSize: 16),
                        ),
                      );
                    }

                    final int totalItems = list.length + (showDdRow ? 1 : 0);

                    return ListView.builder(
                      physics: const BouncingScrollPhysics(),
                      itemCount: totalItems,
                      itemBuilder: (context, index) {
                        if (showDdRow && index == 0) {
                          return ListTile(
                            leading: Container(
                              width: 44,
                              height: 44,
                              decoration: const BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [Color(0xFFE9610B), Color(0xFFFF9800)],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.stars_rounded, color: Colors.white, size: 24),
                            ),
                            title: Row(
                              children: [
                                const Text(
                                  'MyDD Point Followers',
                                  style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold),
                                ),
                                if (_shopId != null && _shopId!.isNotEmpty) ...[
                                  const SizedBox(width: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFE9610B).withOpacity(0.12),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      '#$_shopId',
                                      style: const TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                        color: Color(0xFFE9610B),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            subtitle: Text(
                              '$_ddFollowersCount members following on DD Point',
                              style: const TextStyle(color: Colors.black54),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            trailing: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: const Color(0xFFE9610B).withOpacity(0.1),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                '$_ddFollowersCount',
                                style: const TextStyle(
                                  color: Color(0xFFE9610B),
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12.5,
                                ),
                              ),
                            ),
                          );
                        }

                        final itemIndex = showDdRow ? index - 1 : index;
                        final item = list[itemIndex];
                        final username = (item['username'] ?? 'User').toString();
                        final bio = (item['bio'] ?? 'Welcome to my profile!').toString();
                        final rawPhoto = (item['userPhoto'] ?? item['photoUrl'] ?? item['avatar'] ?? item['profilePhoto'] ?? '').toString().trim();
                        String resolvedPhoto = rawPhoto;
                        if (resolvedPhoto.isNotEmpty && !resolvedPhoto.startsWith('http') && !File(resolvedPhoto).existsSync()) {
                          resolvedPhoto = 'https://firebasestorage.googleapis.com/v0/b/${ApiConfig.storageBucket}/o/profile_photos%2F$resolvedPhoto';
                        }
                        final bool hasNetworkPhoto = resolvedPhoto.startsWith('http') && !resolvedPhoto.contains('photo-1568901346375');
                        final bool hasLocalPhoto = resolvedPhoto.isNotEmpty && !resolvedPhoto.startsWith('http') && File(resolvedPhoto).existsSync();

                        return ListTile(
                          onTap: () {
                            Navigator.pop(context);
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => BrandProfileScreen(
                                  brandName: username,
                                  brandLogo: resolvedPhoto,
                                ),
                              ),
                            );
                          },
                          leading: ClipRRect(
                            borderRadius: BorderRadius.circular(22),
                            child: Container(
                              width: 44,
                              height: 44,
                              color: const Color(0xFFF1F5F9),
                              child: () {
                                if (hasNetworkPhoto) {
                                  return CachedNetworkImage(
                                    imageUrl: resolvedPhoto,
                                    fit: BoxFit.cover,
                                    placeholder: (_, __) => Image.asset(
                                      'assets/icons/avatar_placeholder.png',
                                      fit: BoxFit.cover,
                                    ),
                                    errorWidget: (_, __, ___) => Image.asset(
                                      'assets/icons/avatar_placeholder.png',
                                      fit: BoxFit.cover,
                                    ),
                                  );
                                }
                                if (hasLocalPhoto) {
                                  return Image.file(
                                    File(resolvedPhoto),
                                    fit: BoxFit.cover,
                                  );
                                }
                                return Image.asset(
                                  'assets/icons/avatar_placeholder.png',
                                  fit: BoxFit.cover,
                                );
                              }(),
                            ),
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

  Future<void> _launchUrl(String urlString) async {
    if (urlString.trim().isEmpty) return;
    String target = urlString.trim();
    if (!target.startsWith('http://') && !target.startsWith('https://')) {
      target = 'https://$target';
    }
    try {
      if (mounted) {
        await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => InAppWebViewScreen(
              url: target,
              title: widget.brandName.isNotEmpty ? widget.brandName : target,
            ),
          ),
        );
        return;
      }
      final uri = Uri.parse(target);
      await launchUrl(
        uri,
        mode: LaunchMode.inAppWebView,
        webViewConfiguration: const WebViewConfiguration(
          enableJavaScript: true,
          enableDomStorage: true,
        ),
      );
    } catch (e) {
      debugPrint("Error launching url $urlString: $e");
    }
  }

  Future<void> _launchPhone(String phone) async {
    if (phone.trim().isEmpty) return;
    try {
      final clean = phone.replaceAll(RegExp(r'[^0-9+]'), '');
      final uri = Uri.parse('tel:$clean');
      bool launched = false;
      try {
        launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
      } catch (_) {}
      if (!launched) {
        await launchUrl(uri);
      }
    } catch (e) {
      debugPrint("Error launching phone $phone: $e");
    }
  }

  Future<void> _launchEmail(String email) async {
    if (email.trim().isEmpty) return;
    try {
      final uri = Uri.parse('mailto:${email.trim()}');
      bool launched = false;
      try {
        launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
      } catch (_) {}
      if (!launched) {
        await launchUrl(uri);
      }
    } catch (e) {
      debugPrint("Error launching email $email: $e");
    }
  }

  Future<void> _openInMaps() async {
    String rawDest = '';
    if (_address.trim().isNotEmpty) {
      final cleanAddr = _address.trim();
      final cleanLoc = _location.trim();
      if (cleanLoc.isNotEmpty && !cleanAddr.toLowerCase().contains(cleanLoc.toLowerCase())) {
        rawDest = '$cleanAddr, $cleanLoc';
      } else {
        rawDest = cleanAddr;
      }
    } else if (_location.trim().isNotEmpty) {
      rawDest = _location.trim();
    } else {
      rawDest = widget.brandName.trim();
    }

    if (!mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ShopDirectionsMapScreen(
          shopName: widget.brandName,
          address: rawDest,
          shopLat: _latitude,
          shopLng: _longitude,
        ),
      ),
    );
  }

  Future<void> _shareShop() async {
    try {
      final shareText = 'Check out ${widget.brandName}!\n'
          '${_category.isNotEmpty ? "$_category\n" : ""}'
          '${_address.isNotEmpty ? "$_address\n" : ""}'
          '${_website.isNotEmpty ? "$_website\n" : ""}'
          'https://reels.cabera.com/shop/${_targetUserId ?? widget.brandName}';
      await Share.share(shareText);
    } catch (e) {
      debugPrint("Error sharing shop: $e");
    }
  }

  Widget _buildInfoCard({
    required String title,
    required IconData icon,
    required Widget child,
    Widget? action,
  }) {
    return Container(
      padding: const EdgeInsets.all(16.0),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.black12.withOpacity(0.08)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.02),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: const Color(0xFFE9610B)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: Colors.black,
                  ),
                ),
              ),
              if (action != null) action,
            ],
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }

  Widget _buildContactRow({
    required IconData icon,
    required String label,
    required String actionTitle,
    required VoidCallback onTap,
  }) {
    return Row(
      children: [
        Icon(icon, size: 18, color: Colors.black54),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            label,
            style: const TextStyle(fontSize: 14, color: Colors.black87),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        GestureDetector(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xFFE9610B).withOpacity(0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              actionTitle,
              style: const TextStyle(
                color: Color(0xFFE9610B),
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildQuickAction(IconData icon, String label, VoidCallback onTap) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: const Color(0xFFF9FAFB),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Colors.black12.withOpacity(0.08)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 18, color: const Color(0xFFE9610B)),
              const SizedBox(height: 3),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: Colors.black87,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Map<String, dynamic>> _parseWeeklySchedule(String raw) {
    const days = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
    final defaultMap = {
      'Monday': '10:00 AM – 12:00 AM',
      'Tuesday': '11:00 AM – 9:00 PM',
      'Wednesday': '10:00 AM – 10:00 PM',
      'Thursday': '10:00 AM – 10:00 PM',
      'Friday': '10:00 AM – 11:00 PM',
      'Saturday': '9:00 AM – 11:00 PM',
      'Sunday': 'Closed',
    };

    if (raw.trim().isEmpty) {
      return days.map((d) => {
        'day': d,
        'hours': defaultMap[d] ?? '10:00 AM – 11:00 PM',
        'isClosed': (defaultMap[d] ?? '').toLowerCase() == 'closed',
      }).toList();
    }

    // Check if JSON
    if (raw.trim().startsWith('{') && raw.trim().endsWith('}')) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          return days.map((d) {
            final val = (decoded[d] ?? decoded[d.toLowerCase()] ?? decoded[d.substring(0, 3)])?.toString() ?? 'Closed';
            return {
              'day': d,
              'hours': val,
              'isClosed': val.toLowerCase().contains('closed'),
            };
          }).toList();
        }
      } catch (_) {}
    }

    // Check if multi-line formatted (e.g. Monday: 10:00 AM – 12:00 AM)
    final lines = raw.split(RegExp(r'[\r\n]+')).map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
    final scheduleMap = <String, String>{};

    for (final line in lines) {
      for (final day in days) {
        final prefix = RegExp('^${day}[:\\-\\s]+', caseSensitive: false);
        if (prefix.hasMatch(line)) {
          final hours = line.replaceFirst(prefix, '').trim();
          scheduleMap[day] = hours.isNotEmpty ? hours : 'Closed';
          break;
        }
      }
    }

    if (scheduleMap.isNotEmpty) {
      return days.map((d) {
        final val = scheduleMap[d] ?? 'Closed';
        return {
          'day': d,
          'hours': val,
          'isClosed': val.toLowerCase().contains('closed'),
        };
      }).toList();
    }

    // Legacy single line (e.g., "Mon - Sun: 10:00 AM - 11:00 PM" or "10:00 AM - 11:00 PM")
    String singleHours = raw.trim();
    final colonIdx = singleHours.indexOf(':');
    if (colonIdx > 0 && colonIdx < 15 && singleHours.toLowerCase().contains('mon')) {
      singleHours = singleHours.substring(colonIdx + 1).trim();
    }

    return days.map((d) => {
      'day': d,
      'hours': singleHours.isNotEmpty ? singleHours : '10:00 AM – 11:00 PM',
      'isClosed': singleHours.toLowerCase().contains('closed'),
    }).toList();
  }

  bool _computeIsShopOpen() {
    if (_shopStatus.toLowerCase() == 'suspended' ||
        _shopStatus.toLowerCase() == 'closed' ||
        _shopStatus.toLowerCase() == 'deactivated') {
      return false;
    }
    final weekly = _parseWeeklySchedule(_openingHours);
    final weekday = DateTime.now().weekday; // 1 = Monday, 7 = Sunday
    const days = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
    final todayName = days[(weekday - 1).clamp(0, 6)];
    Map<String, dynamic>? todayEntry;
    for (final e in weekly) {
      if ((e['day'] ?? '').toString().toLowerCase() == todayName.toLowerCase()) {
        todayEntry = e;
        break;
      }
    }
    if (todayEntry != null && todayEntry['isClosed'] == true) {
      return false;
    }
    return true;
  }

  Widget _buildAboutTab() {
    final bool isOpen = _computeIsShopOpen();
    final parsedBioMap = _parseEncodedBio(_bio);
    final String cleanBio = (parsedBioMap['bio'] ?? '').isNotEmpty
        ? parsedBioMap['bio']!
        : (_bio.split('\n').where((l) => !l.contains('§')).join('\n').trim());
    return ListView(
      physics: const ClampingScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 16.0),
      children: [
        // 1. Business Bio Card
        _buildInfoCard(
          title: 'About the Business',
          icon: Icons.info_outline_rounded,
          child: Text(
            cleanBio.isNotEmpty ? cleanBio : 'Welcome to ${widget.brandName}! Explore our posts and reels to see our latest deals, products, and updates.',
            style: const TextStyle(fontSize: 14, color: Colors.black87, height: 1.4),
          ),
        ),
        const SizedBox(height: 14),

        // 2. Location & Address Card
        _buildInfoCard(
          title: 'Location & Address',
          icon: Icons.location_on_outlined,
          action: (_address.isNotEmpty || _location.isNotEmpty)
              ? GestureDetector(
                  onTap: _openInMaps,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE9610B).withOpacity(0.1),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.directions, size: 14, color: Color(0xFFE9610B)),
                        SizedBox(width: 4),
                        Text(
                          'Directions',
                          style: TextStyle(
                            color: Color(0xFFE9610B),
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _address.isNotEmpty ? _address : (_location.isNotEmpty ? _location : 'Address available upon request'),
                style: const TextStyle(fontSize: 14, color: Colors.black87, fontWeight: FontWeight.w500),
              ),
              if (_location.isNotEmpty &&
                  _address.isNotEmpty &&
                  _location.trim().toLowerCase() != _address.trim().toLowerCase()) ...[
                const SizedBox(height: 4),
                Text(_location, style: const TextStyle(fontSize: 13, color: Colors.black54)),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 3. Opening Hours Card (Weekly Day-by-Day Schedule)
        _buildInfoCard(
          title: 'Business Hours',
          icon: Icons.access_time_rounded,
          child: Builder(
            builder: (context) {
              final weeklySchedule = _parseWeeklySchedule(_openingHours);
              final weekday = DateTime.now().weekday; // 1 = Monday, 7 = Sunday
              const days = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
              final todayName = days[(weekday - 1).clamp(0, 6)];

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: isOpen ? const Color(0xFF10B981) : const Color(0xFFEF4444),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        isOpen ? 'Currently Open' : 'Currently Closed',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: isOpen ? const Color(0xFF10B981) : const Color(0xFFEF4444),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  // Day-by-Day Schedule Container
                  Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    child: Column(
                      children: weeklySchedule.map((item) {
                        final String day = item['day'] ?? '';
                        final String hours = item['hours'] ?? '';
                        final bool isClosed = item['isClosed'] == true;
                        final bool isToday = day.toLowerCase() == todayName.toLowerCase();

                        return Container(
                          margin: const EdgeInsets.symmetric(vertical: 2.5),
                          padding: isToday
                              ? const EdgeInsets.symmetric(horizontal: 8, vertical: 6)
                              : const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                          decoration: isToday
                              ? BoxDecoration(
                                  color: const Color(0xFFE9610B).withOpacity(0.09),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: const Color(0xFFE9610B).withOpacity(0.2)),
                                )
                              : null,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    day,
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: isToday ? FontWeight.bold : FontWeight.w600,
                                      color: isToday ? const Color(0xFFE9610B) : const Color(0xFF334155),
                                    ),
                                  ),
                                  if (isToday) ...[
                                    const SizedBox(width: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFE9610B),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: const Text(
                                        'Today',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 9,
                                          fontWeight: FontWeight.bold,
                                          letterSpacing: 0.2,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              Text(
                                hours,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: isToday ? FontWeight.bold : FontWeight.normal,
                                  color: isClosed
                                      ? const Color(0xFFEF4444)
                                      : (isToday ? const Color(0xFF0F172A) : const Color(0xFF64748B)),
                                ),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        const SizedBox(height: 14),

        // 4. Contact Information Card
        _buildInfoCard(
          title: 'Contact Information',
          icon: Icons.contact_phone_outlined,
          child: Column(
            children: [
              if (_phone.isNotEmpty) ...[
                _buildContactRow(
                  icon: Icons.phone_outlined,
                  label: _phone,
                  actionTitle: 'Call',
                  onTap: () => _launchPhone(_phone),
                ),
                if (_email.isNotEmpty || _website.isNotEmpty) const Divider(height: 18),
              ],
              if (_email.isNotEmpty) ...[
                _buildContactRow(
                  icon: Icons.email_outlined,
                  label: _email,
                  actionTitle: 'Email',
                  onTap: () => _launchEmail(_email),
                ),
                if (_website.isNotEmpty) const Divider(height: 18),
              ],
              if (_website.isNotEmpty) ...[
                _buildContactRow(
                  icon: Icons.language_rounded,
                  label: _website,
                  actionTitle: 'Visit',
                  onTap: () => _launchUrl(_website),
                ),
              ],
              if (_phone.isEmpty && _email.isEmpty && _website.isEmpty)
                const Text('Contact details not provided yet.', style: TextStyle(fontSize: 13, color: Colors.black54)),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 5. Verification & Details Card
        _buildInfoCard(
          title: 'Shop Verification',
          icon: Icons.verified_user_outlined,
          child: Row(
            children: [
              Icon(
                _isVerified ? Icons.verified : Icons.storefront_rounded,
                color: _isVerified ? const Color(0xFF1D9BF0) : Colors.black45,
                size: 28,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _isVerified ? 'Verified Business Partner' : 'Registered Merchant',
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.black87),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Account status: ${_shopStatus.toUpperCase()}',
                      style: const TextStyle(fontSize: 12, color: Colors.black54),
                    ),
                    if (_createdAt.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        'Member since: ${_createdAt.split("T").first}',
                        style: const TextStyle(fontSize: 12, color: Colors.black45),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 36),
      ],
    );
  }

  Future<void> _fetchShopRewards() async {
    if (!mounted || !_hasRewardsTab) return;
    setState(() {
      _isLoadingRewards = true;
    });

    try {
      final shopIdentifier = (_targetUserId != null) ? _targetUserId.toString() : Uri.encodeComponent(widget.brandName);
      final url = Uri.parse('${ApiConfig.baseUrl}/auth/shop/$shopIdentifier/rewards');
      final res = await http.get(url).timeout(const Duration(seconds: 5));

      if (res.statusCode == 200 && mounted) {
        final data = jsonDecode(res.body);
        if (data is Map<String, dynamic>) {
          final List rawDeals = (data['deals'] is List) ? data['deals'] : [];
          final List rawBanners = (data['banners'] is List) ? data['banners'] : [];
          final List rawGiftCards = (data['giftCards'] is List) ? data['giftCards'] : [];

          final agentDetails = data['agentDetails'];
          int ddFollowers = _ddFollowersCount;
          int ddVisits = _ddVisitCount;
          if (agentDetails is Map) {
            if (agentDetails['followingCount'] != null) {
              ddFollowers = (agentDetails['followingCount'] as num?)?.toInt() ?? ddFollowers;
            }
            if (agentDetails['visitCount'] != null) {
              ddVisits = (agentDetails['visitCount'] as num?)?.toInt() ?? ddVisits;
            }
          } else {
            if (data['ddFollowersCount'] != null) {
              ddFollowers = (data['ddFollowersCount'] as num?)?.toInt() ?? ddFollowers;
            }
            if (data['ddVisitCount'] != null) {
              ddVisits = (data['ddVisitCount'] as num?)?.toInt() ?? ddVisits;
            }
          }

          final parsedDeals = rawDeals.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
          setState(() {
            _shopRewardsData = data;
            _shopDeals = parsedDeals.isNotEmpty ? parsedDeals : _getDefaultShopDeals();
            _ddFollowersCount = ddFollowers;
            _ddVisitCount = ddVisits;
            _isLoadingRewards = false;
          });
          return;
        }
      }
    } catch (e) {
      debugPrint('[BrandProfile] Error fetching shop rewards: $e');
    }

    if (mounted) {
      setState(() {
        _isLoadingRewards = false;
      });
    }
  }

  void _onClaimDeal(Map<String, dynamic> deal) {
    final title = (deal['dealName'] ?? deal['dealTitle'] ?? deal['title'] ?? 'Store Deal').toString();
    final description = (deal['dealDescription'] ?? deal['description'] ?? '').toString();
    final image = (deal['dealImage'] ?? deal['image'] ?? _logoUrl).toString();
    final currency = (deal['productCurrency'] ?? '£').toString().trim();
    final curPrefix = currency.isNotEmpty ? (currency.length > 1 ? '$currency ' : currency) : '';

    String finalPrice = (deal['productFinalPrice'] ?? deal['dealFinalPrice'] ?? deal['productPrice'] ?? deal['price'] ?? deal['offerPrice'] ?? '').toString().trim();
    String originalPrice = (deal['productPrice'] ?? deal['dealPrice'] ?? deal['originalPrice'] ?? '').toString().trim();
    finalPrice = finalPrice.replaceAll(RegExp(r'^[£$Rs\s]+'), '');
    originalPrice = originalPrice.replaceAll(RegExp(r'^[£$Rs\s]+'), '');

    String discount = (deal['productDiscountPercentage'] ?? deal['dealDiscount'] ?? deal['discount'] ?? '').toString().trim();
    discount = discount.replaceAll('%', '').replaceAll(RegExp(r'off', caseSensitive: false), '').trim();
    final expireDate = (deal['dealExpiredDate'] ?? deal['dealExpireFormatted'] ?? deal['dealExpiry'] ?? '').toString();

    final formattedDeal = {
      'id': deal['dealId'] ?? deal['id'] ?? 'deal_${DateTime.now().millisecondsSinceEpoch}',
      'dealTitle': title,
      'title': title,
      'dealImage': image,
      'imageUrl': image,
      'dealDescription': description,
      'description': description,
      'offerPrice': finalPrice.isNotEmpty ? '$curPrefix$finalPrice' : '',
      'dealPrice': finalPrice.isNotEmpty ? '$curPrefix$finalPrice' : '',
      'price': finalPrice.isNotEmpty ? '$curPrefix$finalPrice' : '',
      'originalPrice': originalPrice.isNotEmpty ? '$curPrefix$originalPrice' : '',
      'discount': discount.isNotEmpty ? '$discount% OFF' : '',
      'username': widget.brandName,
      'shopName': widget.brandName,
      'userPhoto': _logoUrl,
      'dealSwipeLimit': 1,
      'maxSwipes': 1,
      'dealExpireDate': expireDate,
      'dealExpireFormatted': expireDate,
      'sourceItem': deal,
    };
    showDealClaimBottomSheet(context, formattedDeal);
  }

  Widget _buildRewardsTab() {
    if (_isLoadingRewards && _shopDeals.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(32.0),
          child: CircularProgressIndicator(
            valueColor: AlwaysStoppedAnimation<Color>(Color(0xFFE9610B)),
          ),
        ),
      );
    }

    final List<Map<String, dynamic>> displayDeals = _shopDeals.isNotEmpty
        ? _shopDeals
        : _getDefaultShopDeals();

    if (displayDeals.isEmpty) {
      return RefreshIndicator(
        color: const Color(0xFFE9610B),
        onRefresh: _fetchShopRewards,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 48.0),
          children: [
            Center(
              child: Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.black.withOpacity(0.04),
                  border: Border.all(color: Colors.black12, width: 1.5),
                ),
                child: const Icon(
                  Icons.local_offer_outlined,
                  color: Color(0xFFE9610B),
                  size: 30,
                ),
              ),
            ),
            const SizedBox(height: 12),
            const Center(
              child: Text(
                'No Deals Available',
                style: TextStyle(
                  color: Color(0xFF0A1123),
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(height: 6),
            Center(
              child: Text(
                'When ${widget.brandName} offers deals, they will appear here.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.black54, fontSize: 13),
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      color: const Color(0xFFE9610B),
      onRefresh: _fetchShopRewards,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16.0, 16.0, 16.0, 36.0),
        children: [
          Row(
            children: [
              const Text(
                'All Deals',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF0A1123),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '(${displayDeals.length})',
                style: TextStyle(
                  fontSize: 14,
                  color: Colors.grey.shade600,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              childAspectRatio: 0.62,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
            ),
            itemCount: displayDeals.length,
            itemBuilder: (ctx, idx) => _buildDealCard(displayDeals[idx], isGrid: true),
          ),
        ],
      ),
    );
  }

  Widget _buildDealCard(Map<String, dynamic> deal, {bool isGrid = false}) {
    final title = (deal['dealName'] ?? deal['dealTitle'] ?? deal['title'] ?? 'SPECIAL OFFER').toString().trim().toUpperCase();
    final image = (deal['dealImage'] ?? deal['image'] ?? '').toString().trim();

    // Parse discount
    String rawDiscount = (deal['productDiscountPercentage'] ?? deal['dealDiscount'] ?? deal['discount'] ?? '').toString().trim();
    rawDiscount = rawDiscount.replaceAll('%', '').replaceAll(RegExp(r'off', caseSensitive: false), '').trim();
    final hasDiscount = rawDiscount.isNotEmpty && rawDiscount != '0' && rawDiscount != '0.0';
    final discountText = hasDiscount ? '$rawDiscount% off' : '';

    // Parse prices
    final currency = (deal['productCurrency'] ?? 'Rs').toString().trim();
    String finalPrice = (deal['productFinalPrice'] ?? deal['dealFinalPrice'] ?? deal['price'] ?? deal['offerPrice'] ?? '').toString().trim();
    String originalPrice = (deal['productPrice'] ?? deal['dealPrice'] ?? deal['originalPrice'] ?? '').toString().trim();

    // Clean currency prefixes if already attached
    finalPrice = finalPrice.replaceAll(RegExp(r'^[£$Rs\s]+'), '');
    originalPrice = originalPrice.replaceAll(RegExp(r'^[£$Rs\s]+'), '');

    // Format currency string
    final curPrefix = currency.isNotEmpty ? (currency.length > 1 ? '$currency ' : currency) : '';
    final finalPriceFormatted = finalPrice.isNotEmpty ? '$curPrefix$finalPrice' : '';
    final originalPriceFormatted = (originalPrice.isNotEmpty && originalPrice != finalPrice) ? '$curPrefix$originalPrice' : '';

    // Days left
    final dateStr = (deal['dealExpiredDate'] ?? deal['dealExpireFormatted'] ?? deal['dealExpiry'] ?? deal['dealExpiryDateTime'] ?? '').toString().trim();
    final daysLeft = _formatDealDaysLeft(dateStr);

    return InkWell(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ProductDetailScreen(
              deal: deal,
              allDeals: _shopDeals,
              shopName: widget.brandName,
              shopLogo: _logoUrl,
              shopAddress: _address,
              shopId: _shopId,
            ),
          ),
        );
      },
      borderRadius: BorderRadius.circular(16),
      child: Container(
        width: isGrid ? null : 152,
        height: isGrid ? null : 252,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE5E7EB), width: 1.1),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1. Product Image Container (Rounded with light gray bg)
            Container(
              height: 108,
              width: double.infinity,
              decoration: BoxDecoration(
                color: const Color(0xFFF9FAFB),
                borderRadius: BorderRadius.circular(12),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: image.isNotEmpty && image.startsWith('http')
                    ? CachedNetworkImage(
                        imageUrl: image,
                        fit: BoxFit.contain,
                        placeholder: (_, __) => const Center(
                          child: SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF00A859)),
                          ),
                        ),
                        errorWidget: (_, __, ___) => const Center(
                          child: Icon(Icons.storefront_rounded, color: Color(0xFF9CA3AF), size: 36),
                        ),
                      )
                    : const Center(
                        child: Icon(Icons.storefront_rounded, color: Color(0xFF9CA3AF), size: 36),
                      ),
              ),
            ),
            const SizedBox(height: 6),

            // 2. Green Discount Badge (e.g. "29% off")
            if (hasDiscount)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                decoration: BoxDecoration(
                  color: const Color(0xFF00A859),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  discountText,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              )
            else
              const SizedBox(height: 19),

            const SizedBox(height: 6),

            // 3. Product Name (2 lines max, uppercase, bold)
            Expanded(
              child: Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF0A1123),
                  height: 1.25,
                ),
              ),
            ),

            // 4. Price Row: Final Price in Green, Original Price in Gray Strikethrough
            Row(
              children: [
                if (finalPriceFormatted.isNotEmpty)
                  Text(
                    finalPriceFormatted,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF00A859),
                    ),
                  ),
                if (originalPriceFormatted.isNotEmpty) ...[
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      originalPriceFormatted,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF9CA3AF),
                        decoration: TextDecoration.lineThrough,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ],
            ),

            // 5. Expiry (e.g. "277 days left" in orange)
            if (daysLeft.isNotEmpty) ...[
              const SizedBox(height: 5),
              Text(
                daysLeft,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFFEA580C),
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _formatDealDaysLeft(String? dateStr) {
    if (dateStr == null || dateStr.trim().isEmpty) return '';
    final trimmed = dateStr.trim();
    if (trimmed.toLowerCase().contains('day')) return trimmed;
    try {
      final parsed = DateTime.tryParse(trimmed);
      if (parsed != null) {
        final now = DateTime.now();
        final diff = parsed.difference(now);
        final days = diff.inDays;
        if (days > 1) return '$days days left';
        if (days == 1) return '1 day left';
        if (days == 0) {
          final hours = diff.inHours;
          if (hours > 0) return '$hours hours left';
          return 'Ends today';
        }
        if (diff.isNegative) return 'Expired';
      }
    } catch (_) {}
    return trimmed;
  }

  List<Map<String, dynamic>> _getDefaultShopDeals() {
    return [
      {
        'dealId': 'makkal_deal_munchee',
        'productId': '677050',
        'dealName': 'MUNCHEE SUPER CREAM CRACKER 190G',
        'dealImage': 'https://m.media-amazon.com/images/I/71RNJ4NIXGL.jpg',
        'dealDescription': 'Munchee Super Cream Cracker 190g',
        'productPrice': '200',
        'productDiscountPercentage': '30',
        'productFinalPrice': '140',
        'productCurrency': 'Rs',
        'dealExpiredDate': '277 days left',
        'dealAvailability': '27.10.2026 - 31.07.2027',
        'agentName': 'SPAR Supermarket - Thalawathugoda',
        'agentDistance': '685.14km',
        'source': 'shop_catalog',
      },
      {
        'dealId': 'makkal_deal_1',
        'productId': '677051',
        'dealName': 'STEUARTS ORIGINAL BOPF TEA 400G',
        'dealImage': 'https://res.cloudinary.com/ddpoints/f_auto,q_auto,w_800/agent/banner/1669644441922.jpg',
        'dealDescription': 'Finest Ceylon BOPF Black Tea from Steuarts. Pure Ceylon richness in every cup.',
        'productPrice': '650',
        'productDiscountPercentage': '29',
        'productFinalPrice': '460',
        'productCurrency': 'Rs',
        'dealExpiredDate': '277 days left',
        'dealAvailability': '27.10.2026 - 31.07.2027',
        'agentName': 'SPAR Supermarket - Thalawathugoda',
        'agentDistance': '685.14km',
        'source': 'shop_catalog',
      },
      {
        'dealId': 'makkal_deal_2',
        'productId': '677052',
        'dealName': 'MAGGI COCONUT MILK POWDER 300G',
        'dealImage': 'https://res.cloudinary.com/ddpoints/f_auto,q_auto,w_800/agent/banner/1669644546349.jpg',
        'dealDescription': 'Authentic Sri Lankan Coconut Milk Powder for curries, desserts and cooking.',
        'productPrice': '750',
        'productDiscountPercentage': '15',
        'productFinalPrice': '640',
        'productCurrency': 'Rs',
        'dealExpiredDate': '277 days left',
        'dealAvailability': '27.10.2026 - 31.07.2027',
        'agentName': 'SPAR Supermarket - Thalawathugoda',
        'agentDistance': '685.14km',
        'source': 'shop_catalog',
      },
      {
        'dealId': 'makkal_deal_3',
        'productId': '677053',
        'dealName': 'CEYLON SPICES & CURRY POWDER COMBO',
        'dealImage': 'https://res.cloudinary.com/ddpoints/f_auto,q_auto,w_800/agent/banner/1669644615949.jpg',
        'dealDescription': 'Roasted curry powder and selected spices combo for aromatic traditional curry.',
        'productPrice': '1600',
        'productDiscountPercentage': '31',
        'productFinalPrice': '1100',
        'productCurrency': 'Rs',
        'dealExpiredDate': '277 days left',
        'dealAvailability': '27.10.2026 - 31.07.2027',
        'agentName': 'SPAR Supermarket - Thalawathugoda',
        'agentDistance': '685.14km',
        'source': 'shop_catalog',
      },
    ];
  }
}
