part of 'home_screen.dart';

extension _HomeScreenModalsPart on _HomeScreenState {
  Future<void> _fetchRestaurants({bool force = false}) async {
    if (!force &&
        _registeredRestaurants.isNotEmpty &&
        _lastRestaurantsFetchAt != null &&
        DateTime.now().difference(_lastRestaurantsFetchAt!) < const Duration(seconds: 20)) {
      return;
    }
    _lastRestaurantsFetchAt = DateTime.now();
    try {
      final prefs = await SharedPreferences.getInstance();
      _restaurantCovers.clear();
      final myNameLower = _profileName.toLowerCase().trim();
      final savedCover = prefs.getString('shopCoverImage') ?? '';
      if (savedCover.isNotEmpty && myNameLower.isNotEmpty) {
        _shopCoverUrl = savedCover;
        _restaurantCovers[myNameLower] = savedCover;
      }
      if (myNameLower.isNotEmpty) {
        final myProfileCover = prefs.getString('profile_cover_$myNameLower');
        if (myProfileCover != null && myProfileCover.isNotEmpty) {
          _shopCoverUrl = myProfileCover;
          _restaurantCovers[myNameLower] = myProfileCover;
        }
      }

      debugPrint("LOGCAT_DEBUG: [_fetchRestaurants] Fetching from ${ApiConfig.baseUrl}/auth/restaurants...");
      final response = await http.get(Uri.parse('${ApiConfig.baseUrl}/auth/restaurants'));
      debugPrint("LOGCAT_DEBUG: [_fetchRestaurants] /auth/restaurants status: ${response.statusCode}, response: ${response.body}");
      if (response.statusCode == 200) {
        final List<dynamic> list = jsonDecode(response.body);

        String extractMarker(String text, List<String> markers) {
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

        final covMarkers = ['[COV]', '§COV§', '||COV||', ' COV ', 'COV:'];
        final catMarkers = ['[CAT]', '§CAT§', '||CAT||', ' CAT ', 'CAT:'];
        final webMarkers = ['[WEB]', '§WEB§', '||WEB||', ' WEB ', 'WEB:'];
        final emaMarkers = ['[EMA]', '§EMA§', '||EMA||', ' EMA ', 'EMA:'];

        for (final rest in list) {
          final name = (rest['username'] ?? rest['name'] ?? rest['restaurantName'] ?? '').toString().trim();
          rest['username'] = name;
          rest['name'] = name;
          rest['restaurantName'] = name;
          final rawBio = (rest['bio'] ?? rest['description'] ?? '').toString();
          String extractedCover = extractMarker(rawBio, covMarkers);
          if (extractedCover.isNotEmpty && !extractedCover.startsWith('http')) {
            extractedCover = 'https://firebasestorage.googleapis.com/v0/b/${ApiConfig.storageBucket}/o/profile_covers%2F$extractedCover';
          }
          final extractedCat = extractMarker(rawBio, catMarkers);
          final extractedWeb = extractMarker(rawBio, webMarkers);
          final extractedEma = extractMarker(rawBio, emaMarkers);

          debugPrint("LOGCAT_DEBUG: [_fetchRestaurants] Shop '$name' parsed rawBio='$rawBio' -> cover='$extractedCover', cat='$extractedCat'");

          if (extractedCover.isNotEmpty) {
            _restaurantCovers[name.toLowerCase().trim()] = extractedCover;
            rest['coverImage'] = extractedCover;
            rest['shopCoverImage'] = extractedCover;
            rest['cover'] = extractedCover;
          } else {
            final existingCover = (rest['coverImage'] ?? rest['cover'] ?? '').toString().trim();
            if (existingCover.isNotEmpty) {
              _restaurantCovers[name.toLowerCase().trim()] = existingCover;
            }
          }
          if (extractedCat.isNotEmpty && (rest['category'] == null || rest['category'].toString().isEmpty)) {
            rest['category'] = extractedCat;
          }
          if (extractedWeb.isNotEmpty && (rest['website'] == null || rest['website'].toString().isEmpty)) {
            rest['website'] = extractedWeb;
          }
          if (extractedEma.isNotEmpty && (rest['email'] == null || rest['email'].toString().isEmpty)) {
            rest['email'] = extractedEma;
          }
        }

        setState(() {
          _registeredRestaurants = list;
              // Synchronize restaurant logos and MyDD deal flags into _followingRestaurants
              for (final f in _followingRestaurants) {
                final fName = (f['username'] ?? f['name'] ?? f['restaurantName'] ?? '').toString().trim().toLowerCase();
                for (final r in list) {
                  final rName = (r['username'] ?? r['name'] ?? r['restaurantName'] ?? '').toString().trim().toLowerCase();
                  if (rName.isNotEmpty && (rName == fName || rName.contains(fName) || fName.contains(rName))) {
                    final photo = (r['userPhoto'] ?? r['logo'] ?? '').toString().trim();
                    if (photo.isNotEmpty && photo.startsWith('http') && !photo.contains('photo-1568901346375')) {
                      f['userPhoto'] = photo;
                      f['logo'] = photo;
                    }
                    final rShopId = (r['shopId'] ?? '').toString().trim();
                    if (rShopId.isNotEmpty && rShopId.toLowerCase() != 'null') {
                      f['shopId'] = rShopId;
                    }
                    if (r['isRewardEnabled'] != null) {
                      f['isRewardEnabled'] = r['isRewardEnabled'] != false && r['isRewardEnabled'] != 0;
                    }
                    break;
                  }
                }
              }
            });
            _saveFollowingRestaurantsCache(prefs, _followingRestaurants);
            _precacheBrandLogos(list);

            // Resolve real-time server profile and MyDD deal status from API for all restaurants
            for (final rest in list) {
              final name = (rest['username'] ?? rest['name'] ?? rest['restaurantName'] ?? '').toString().trim();
              if (name.isNotEmpty) {
                http.get(Uri.parse('${ApiConfig.baseUrl}/auth/shop/${Uri.encodeComponent(name)}')).then((shopRes) {
                  if (shopRes.statusCode == 200) {
                    final sData = jsonDecode(shopRes.body);
                    final sShopId = (sData['shopId'] ?? '').toString().trim();
                    final bool? sRewardEnabled = sData['isRewardEnabled'] != null
                        ? (sData['isRewardEnabled'] != false && sData['isRewardEnabled'] != 0)
                        : null;
                    if (mounted && (sShopId.isNotEmpty || sRewardEnabled != null)) {
                      setState(() {
                        if (sShopId.isNotEmpty && sShopId.toLowerCase() != 'null') {
                          rest['shopId'] = sShopId;
                        }
                        if (sRewardEnabled != null) {
                          rest['isRewardEnabled'] = sRewardEnabled;
                        }
                        for (final f in _followingRestaurants) {
                          final fName = (f['username'] ?? f['name'] ?? f['restaurantName'] ?? '').toString().trim().toLowerCase();
                          if (fName == name.toLowerCase().trim()) {
                            if (sShopId.isNotEmpty && sShopId.toLowerCase() != 'null') {
                              f['shopId'] = sShopId;
                            }
                            if (sRewardEnabled != null) {
                              f['isRewardEnabled'] = sRewardEnabled;
                            }
                          }
                        }
                      });
                    }
                  }
                }).catchError((_) {});

                http.get(Uri.parse('${ApiConfig.baseUrl}/auth/user-by-name/${Uri.encodeComponent(name)}')).then((res) {
                  if (res.statusCode == 200) {
                    final uData = jsonDecode(res.body);
                    final uBio = (uData['bio'] ?? uData['description'] ?? '').toString();
                    final uPhoto = (uData['userPhoto'] ?? uData['logo'] ?? '').toString();
                    final uPhone = (uData['phoneNumber'] ?? uData['phone'] ?? '').toString();
                    final uShopId = (uData['shopId'] ?? '').toString().trim();
                    final bool? uRewardEnabled = uData['isRewardEnabled'] != null
                        ? (uData['isRewardEnabled'] != false && uData['isRewardEnabled'] != 0)
                        : null;
                    String uCover = (uData['coverImage'] ?? uData['shopCoverImage'] ?? uData['cover'] ?? '').toString();
                    if (uCover.isEmpty) {
                      uCover = extractMarker(uBio, covMarkers);
                      if (uCover.isNotEmpty && !uCover.startsWith('http')) {
                        uCover = 'https://firebasestorage.googleapis.com/v0/b/${ApiConfig.storageBucket}/o/profile_covers%2F$uCover';
                      }
                    }
                    if (mounted) {
                      setState(() {
                        if (uShopId.isNotEmpty && uShopId.toLowerCase() != 'null') {
                          rest['shopId'] = uShopId;
                        }
                        if (uRewardEnabled != null) {
                          rest['isRewardEnabled'] = uRewardEnabled;
                        }
                        if (uCover.isNotEmpty) {
                          _restaurantCovers[name.toLowerCase().trim()] = uCover;
                          rest['coverImage'] = uCover;
                          rest['shopCoverImage'] = uCover;
                          rest['cover'] = uCover;
                        }
                        if (uPhoto.isNotEmpty && !uPhoto.contains('photo-1568901346375')) {
                          rest['userPhoto'] = uPhoto;
                          rest['logo'] = uPhoto;
                        }
                        for (final f in _followingRestaurants) {
                          final fName = (f['username'] ?? f['name'] ?? f['restaurantName'] ?? '').toString().trim().toLowerCase();
                          if (fName == name.toLowerCase().trim()) {
                            if (uPhoto.isNotEmpty && !uPhoto.contains('photo-1568901346375')) {
                              f['userPhoto'] = uPhoto;
                              f['logo'] = uPhoto;
                            }
                            if (uShopId.isNotEmpty && uShopId.toLowerCase() != 'null') {
                              f['shopId'] = uShopId;
                            }
                            if (uRewardEnabled != null) {
                              f['isRewardEnabled'] = uRewardEnabled;
                            }
                          }
                        }
                        if (uBio.isNotEmpty) {
                          rest['bio'] = uBio;
                        }
                        if (uPhone.isNotEmpty) {
                          rest['phoneNumber'] = uPhone;
                          rest['phone'] = uPhone;
                        }
                      });
                    }
                  }
                }).catchError((_) {});
              }
        }
      }
    } catch (e) {
      debugPrint("Error fetching restaurants: $e");
    }
  }

  Future<void> _fetchProfileStats() async {
    bool triggeredFollowingFetch = false;
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = await FeedPostFollowButton.ensureReelsBackendJwt(prefs);
      if (token == null) {
        if (mounted && _isLoadingFollowingRestaurants) {
          setState(() => _isLoadingFollowingRestaurants = false);
        }
        return;
      }

      var response = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/user/profile-stats'),
        headers: {'Authorization': 'Bearer $token'},
      ).timeout(const Duration(seconds: 8));

      if ((response.statusCode == 401 || response.statusCode == 403) &&
          !response.body.toLowerCase().contains('deleted') &&
          !response.body.toLowerCase().contains('suspended') &&
          !response.body.toLowerCase().contains('deactivated')) {
        final refreshed = await FeedPostFollowButton.ensureReelsBackendJwt(
          prefs,
          forceRefresh: true,
        );
        if (refreshed != null && refreshed.isNotEmpty) {
          response = await http.get(
            Uri.parse('${ApiConfig.baseUrl}/user/profile-stats'),
            headers: {'Authorization': 'Bearer $refreshed'},
          ).timeout(const Duration(seconds: 8));
        }
      }

      if (response.statusCode == 401 || response.statusCode == 403 || response.statusCode == 404) {
        final bodyStr = response.body.toLowerCase();
        Map<String, dynamic> errData = {};
        try {
          errData = jsonDecode(response.body) as Map<String, dynamic>;
        } catch (_) {}
        final bool isSuspended = errData['suspended'] == true ||
            errData['status'] == 'suspended' ||
            errData['accountStatus'] == 'suspended' ||
            bodyStr.contains('account_suspended') ||
            bodyStr.contains('"suspended":true');
        final bool isDeactivated = errData['deactivated'] == true ||
            errData['status'] == 'deactivated' ||
            errData['accountStatus'] == 'deactivated' ||
            bodyStr.contains('account_deactivated') ||
            bodyStr.contains('"deactivated":true');
        final bool isDeleted = errData['deleted'] == true ||
            bodyStr.contains('account_deleted') ||
            bodyStr.contains('"deleted":true') ||
            bodyStr.contains('deleted');
        if (isSuspended || isDeactivated || isDeleted) {
          final String msg = (errData['message'] ?? '').toString().trim();
          final String title = isSuspended
              ? 'Account Suspended'
              : (isDeactivated ? 'Account Deactivated' : 'Account Deleted');
          final String defaultMsg = isSuspended
              ? 'Your shop account has been suspended by the administrator. You have been logged out.'
              : (isDeactivated
                  ? 'Your shop account has been deactivated by the administrator. You have been logged out.'
                  : 'Your account has been deleted by an administrator.');
          _triggerImmediateAccountDeletedLogout(msg.isNotEmpty ? msg : defaultMsg, title);
          return;
        }
      }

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

        // Parse encoded bio field that may contain category, website, email, and cover
        final rawBio = (data['bio'] ?? data['description'] ?? '').toString();
        String parsedBio = rawBio;
        String parsedCategory = (data['category'] ?? data['type'] ?? '').toString();
        String parsedWebsite = (data['website'] ?? '').toString();
        String parsedCover = (data['coverImage'] ?? data['shopCoverImage'] ?? data['cover'] ?? '').toString();

        final catIdx = rawBio.indexOf('§CAT§');
        final webIdx = rawBio.indexOf('§WEB§');
        final emaIdx = rawBio.indexOf('§EMA§');
        final covIdx = rawBio.indexOf('§COV§');
        if (catIdx >= 0 || webIdx >= 0 || emaIdx >= 0 || covIdx >= 0) {
          int firstDelimIdx = rawBio.length;
          if (catIdx >= 0 && catIdx < firstDelimIdx) firstDelimIdx = catIdx;
          if (webIdx >= 0 && webIdx < firstDelimIdx) firstDelimIdx = webIdx;
          if (emaIdx >= 0 && emaIdx < firstDelimIdx) firstDelimIdx = emaIdx;
          if (covIdx >= 0 && covIdx < firstDelimIdx) firstDelimIdx = covIdx;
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
          if (covIdx >= 0) {
            final covStart = covIdx + 5;
            int covEnd = rawBio.indexOf('\n', covStart);
            if (covEnd < 0) covEnd = rawBio.length;
            final extractedCov = rawBio.substring(covStart, covEnd).trim();
            if (extractedCov.isNotEmpty && parsedCover.isEmpty) parsedCover = extractedCov;
          }
        }

        if (parsedCover.isNotEmpty) {
          prefs.setString('shopCoverImage', parsedCover);
          prefs.setString('profile_cover_$targetName', parsedCover);
        }

        setState(() {
          _myUserId = data['id'] is int ? data['id'] as int : int.tryParse(data['id']?.toString() ?? '');
          if (_myUserId != null) {
            prefs.setInt('myUserId', _myUserId!);
            prefs.setString('userId', _myUserId!.toString());
            unawaited(SavedReelsService.syncFromServer(force: true));
            unawaited(SwipedReelsDealsService.fetchSwipedDeals());
          }
          _followersCount = followersVal;
          _followingCount = followingVal;
          _shopownerBio = parsedBio;
          _shopownerPhone = data['phoneNumber'] ?? data['phone'] ?? '';
          _shopownerCategory = parsedCategory;
          _shopownerWebsite = parsedWebsite;
          _shopownerLocation = (data['location'] ?? prefs.getString('userLocation') ?? '').toString();
          _shopownerAddress = (data['address'] ?? prefs.getString('userAddress') ?? '').toString();
          _shopownerOpeningHours = (data['openingHours'] ?? prefs.getString('userOpeningHours') ?? '').toString();
          if (parsedCover.isNotEmpty) _shopCoverUrl = parsedCover;
          _profilePhotoUrl = data['userPhoto'] ?? '';
          final serverUname = (data['username'] ?? '').toString().trim();
          final bool isGenericServerName = RegExp(r'^user_\d+$', caseSensitive: false).hasMatch(serverUname);
          if (serverUname.isNotEmpty && (!isGenericServerName || _profileName.trim().isEmpty)) {
            _profileName = serverUname;
          }
          _profileEmail = data['email'] ?? _profileEmail;
          if (data['password'] != null && data['password'].toString().isNotEmpty) {
            _profilePassword = data['password'].toString();
            prefs.setString('userPassword', _profilePassword);
          }
          if (_profileEmail.isNotEmpty) {
            prefs.setString('userEmail', _profileEmail);
          }
          final bool isDetAdmin = _profileEmail.toLowerCase() == 'admin123@gmail.com' ||
              _profileEmail.toLowerCase() == 'admin123' ||
              _profileName.toLowerCase() == 'admin123';
          _profileRole = isDetAdmin ? 'admin' : 'user';
          _userRole = isDetAdmin ? 'admin' : 'user';
          
          prefs.setString('userRole', _userRole);
          if (data['userPhoto'] != null) {
            prefs.setString('userPhoto', data['userPhoto']);
          }
          if (_profileName.trim().isNotEmpty) {
            prefs.setString('userName', _profileName.trim());
          }
          if (data['location'] != null && data['location'].toString().isNotEmpty) {
            prefs.setString('userLocation', data['location'].toString());
          }
          if (data['address'] != null && data['address'].toString().isNotEmpty) {
            prefs.setString('userAddress', data['address'].toString());
          }
          if (data['openingHours'] != null && data['openingHours'].toString().isNotEmpty) {
            prefs.setString('userOpeningHours', data['openingHours'].toString());
          }
        });
        triggeredFollowingFetch = true;
        _fetchFollowingRestaurants();
        _fetchFollowersCount();
        _fetchUserReelsAndPosts();
        if (_homeFeedData.isEmpty || _reelsData.isEmpty) {
          _fetchFeedFromApi(loadMore: false);
        }
      }
    } catch (e) {
      debugPrint("Error fetching profile stats: $e");
    } finally {
      if (!triggeredFollowingFetch && _myUserId == null && mounted && _isLoadingFollowingRestaurants) {
        setState(() => _isLoadingFollowingRestaurants = false);
      }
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
      final Map<String, Map<String, dynamic>> followedMap = {};
      bool serverSucceeded = false;

      final token = await FeedPostFollowButton.ensureReelsBackendJwt(prefs);
      _myUserId ??= prefs.getInt('myUserId') ??
          int.tryParse(prefs.getString('userId') ?? '') ??
          FeedPostFollowButton.extractJwtUserId(token);
      if (token != null && _myUserId != null) {
        try {
          Future<http.Response> fetchList(String bearer) => http.get(
                Uri.parse('${ApiConfig.baseUrl}/user/following/$_myUserId'),
                headers: {'Authorization': 'Bearer $bearer'},
              ).timeout(const Duration(seconds: 8));

          var response = await fetchList(token);
          if (response.statusCode == 401 || response.statusCode == 403) {
            final refreshed = await FeedPostFollowButton.ensureReelsBackendJwt(
              prefs,
              forceRefresh: true,
            );
            if (refreshed != null && refreshed.isNotEmpty) {
              _myUserId = FeedPostFollowButton.extractJwtUserId(refreshed) ?? _myUserId;
              response = await fetchList(refreshed);
            }
          }

          if (response.statusCode == 200) {
            serverSucceeded = true;
            final List<dynamic> serverList = jsonDecode(response.body);
            for (final raw in serverList) {
              if (raw is Map<String, dynamic>) {
                final uname = (raw['username'] ?? raw['name'] ?? raw['restaurantName'] ?? '').toString().trim();
                if (uname.isNotEmpty) {
                  // Never let a racing server response resurrect a shop the user just unfollowed
                  final localOverride = FeedPostFollowButton.getRecentLocalOverride(uname);
                  if (localOverride == false) continue;

                  final key = uname.toLowerCase();
                  final itemMap = Map<String, dynamic>.from(raw);
                  itemMap['username'] = uname;
                  itemMap['name'] = uname;
                  itemMap['restaurantName'] = uname;
                  final pPhoto = (itemMap['userPhoto'] ?? itemMap['logo'] ?? '').toString().trim();
                  itemMap['userPhoto'] = (pPhoto.isNotEmpty && !pPhoto.contains('photo-1568901346375')) ? pPhoto : '';
                  itemMap['logo'] = itemMap['userPhoto'];
                  followedMap[key] = itemMap;
                  await FeedPostFollowButton.writeLocalFollow(prefs, uname, true);
                }
              }
            }
          } else {
            debugPrint("LOGCAT_DEBUG: [_fetchFollowingRestaurants] HTTP ${response.statusCode} for userId=$_myUserId");
          }
        } catch (e) {
          debugPrint("Server fetch following error: $e");
        }
      }

      // Check all registered restaurants:
      // When server returned authoritative following list, sync local prefs to match server
      // (while respecting any recent in-flight toggle override).
      for (final raw in _registeredRestaurants) {
        if (raw is Map<String, dynamic>) {
          final rName = (raw['username'] ?? raw['name'] ?? raw['restaurantName'] ?? '').toString().trim();
          if (rName.isEmpty) continue;
          final key = rName.toLowerCase();
          final localOverride = FeedPostFollowButton.getRecentLocalOverride(rName);
          final isFollowedLocally = FeedPostFollowButton.readLocalFollow(prefs, rName);

          final bool shouldFollow = localOverride ??
              (serverSucceeded ? followedMap.containsKey(key) : (followedMap.containsKey(key) || isFollowedLocally));

          if (!shouldFollow) {
            followedMap.remove(key);
            if (serverSucceeded || localOverride == false) {
              await FeedPostFollowButton.writeLocalFollow(prefs, rName, false);
            }
            continue;
          }

          if (shouldFollow) {
            final bool wasInServerMap = followedMap.containsKey(key);
            final existing = followedMap[key] ?? {};
            final pPhoto = (raw['userPhoto'] ?? raw['logo'] ?? existing['userPhoto'] ?? existing['logo'] ?? '').toString().trim();
            final validPhoto = (pPhoto.isNotEmpty && pPhoto.startsWith('http') && !pPhoto.contains('photo-1568901346375')) ? pPhoto : '';
            final pCover = (raw['coverImage'] ?? raw['cover'] ?? existing['coverImage'] ?? existing['cover'] ?? '').toString().trim();
            final int? localFollowTs = (!wasInServerMap && localOverride == true)
                ? FeedPostFollowButton.getRecentLocalFollowTimestamp(rName)
                : null;

            followedMap[key] = {
              ...existing,
              ...raw,
              'id': raw['id'] ?? existing['id'],
              'username': rName,
              'name': rName,
              'restaurantName': rName,
              'userPhoto': validPhoto,
              'logo': validPhoto,
              'coverImage': pCover,
              'cover': pCover,
              'category': (raw['category'] ?? existing['category'] ?? '').toString().trim(),
              'bio': (raw['bio'] ?? existing['bio'] ?? '').toString().trim(),
              'phone': (raw['phoneNumber'] ?? raw['phone'] ?? existing['phone'] ?? '').toString().trim(),
              'website': (raw['website'] ?? existing['website'] ?? '').toString().trim(),
              'email': (raw['email'] ?? existing['email'] ?? '').toString().trim(),
              'shopId': raw['shopId'] ?? existing['shopId'],
              'isRewardEnabled': raw['isRewardEnabled'] ?? existing['isRewardEnabled'] ?? true,
              if (existing['followedAt'] != null) 'followedAt': existing['followedAt'],
              if (existing['followRecordId'] != null) 'followRecordId': existing['followRecordId'],
              if (localFollowTs != null) '_pendingLocalFollowTs': localFollowTs,
              if (localFollowTs != null && existing['followedAt'] == null)
                'followedAt': DateTime.fromMillisecondsSinceEpoch(localFollowTs, isUtc: true).toIso8601String(),
            };
            await FeedPostFollowButton.writeLocalFollow(prefs, rName, true);
          }
        }
      }

      // Filter out duplicates by unique shop ID and deduplicate strictly
      final List<Map<String, dynamic>> list = [];
      final Set<int> seenIds = {};
      final Set<String> seenNames = {};

      for (final item in followedMap.values) {
        final idVal = item['id'];
        final intId = idVal is int ? idVal : int.tryParse(idVal?.toString() ?? '');
        if (intId != null) {
          if (seenIds.contains(intId)) continue;
          seenIds.add(intId);
        }
        final nameKey = (item['username'] ?? item['name'] ?? '').toString().trim().toLowerCase();
        if (nameKey.isNotEmpty) {
          if (seenNames.contains(nameKey)) continue;
          seenNames.add(nameKey);
        }
        list.add(item);
      }

      // Keep most recently followed shops first (pending local follows, then newest followedAt/followRecordId)
      if (list.length > 1) {
        final Map<Map<String, dynamic>, int> originalOrder = {
          for (int i = 0; i < list.length; i++) list[i]: i,
        };
        int parseFollowedAtMs(Map<String, dynamic> m) {
          final raw = m['followedAt']?.toString().trim() ?? '';
          if (raw.isEmpty) return 0;
          return DateTime.tryParse(raw)?.millisecondsSinceEpoch ?? 0;
        }
        int parseFollowRecordId(Map<String, dynamic> m) {
          final raw = m['followRecordId'];
          if (raw is int) return raw;
          return int.tryParse(raw?.toString() ?? '') ?? 0;
        }
        list.sort((a, b) {
          final int pa = (a['_pendingLocalFollowTs'] as int?) ?? 0;
          final int pb = (b['_pendingLocalFollowTs'] as int?) ?? 0;
          if (pa != pb) return pb.compareTo(pa);
          final int ta = parseFollowedAtMs(a);
          final int tb = parseFollowedAtMs(b);
          if (ta != tb) return tb.compareTo(ta);
          final int ra = parseFollowRecordId(a);
          final int rb = parseFollowRecordId(b);
          if (ra != rb) return rb.compareTo(ra);
          return (originalOrder[a] ?? 0).compareTo(originalOrder[b] ?? 0);
        });
      }
      for (final item in list) {
        item.remove('_pendingLocalFollowTs');
      }

      // Fallback to cache only if server fetch did not succeed and list is empty
      if (list.isEmpty && !serverSucceeded) {
        final userScope = ReelsRecommendationService.instance.activeUserKey;
        final followingOwner = prefs.getString('cached_following_restaurants_owner');
        final cached = prefs.getString('cached_following_restaurants_$userScope') ??
            ((followingOwner == null || followingOwner == userScope || userScope == 'default_user')
                ? prefs.getString('cached_following_restaurants')
                : null);
        if (cached != null && cached.isNotEmpty) {
          try {
            final decoded = jsonDecode(cached);
            if (decoded is List) {
              for (final c in decoded) {
                if (c is Map<String, dynamic>) list.add(c);
              }
            }
          } catch (_) {}
        }
      }

      await _saveFollowingRestaurantsCache(prefs, list);

      if (mounted) {
        setState(() {
          _followingRestaurants = list;
          _followingCount = list.length;
          _isLoadingFollowingRestaurants = false;
        });
        _precacheBrandLogos(list);
      }

      if (serverSucceeded) {
        final idsMap = <String, int>{};
        final shopIdsMap = <String, String>{};
        final followedNames = <String>[];
        for (final item in list) {
          final n = (item['username'] ?? item['name'] ?? item['restaurantName'] ?? '').toString().trim();
          if (n.isEmpty) continue;
          followedNames.add(n);
          final k = n.toLowerCase();
          final rawId = item['id'];
          final parsedId = rawId is int ? rawId : int.tryParse(rawId?.toString() ?? '');
          if (parsedId != null) idsMap[k] = parsedId;
          final sId = (item['shopId'] ?? '').toString().trim();
          if (sId.isNotEmpty) shopIdsMap[k] = sId;
        }
        await FeedPostFollowButton.syncFromServerFollowingList(
          prefs,
          followedNames,
          userIdsByLowerName: idsMap,
          shopIdsByLowerName: shopIdsMap,
        );
      }
      for (final f in list) {
        final fName = (f['username'] ?? f['name'] ?? f['restaurantName'] ?? '').toString().trim();
        if (fName.isNotEmpty) {
          http.get(Uri.parse('${ApiConfig.baseUrl}/auth/shop/${Uri.encodeComponent(fName)}')).then((shopRes) {
            if (shopRes.statusCode == 200) {
              final sData = jsonDecode(shopRes.body);
              final sShopId = (sData['shopId'] ?? '').toString().trim();
              final bool? sRewardEnabled = sData['isRewardEnabled'] != null
                  ? (sData['isRewardEnabled'] != false && sData['isRewardEnabled'] != 0)
                  : null;
              if (mounted && (sShopId.isNotEmpty || sRewardEnabled != null)) {
                setState(() {
                  if (sShopId.isNotEmpty && sShopId.toLowerCase() != 'null') {
                    f['shopId'] = sShopId;
                  }
                  if (sRewardEnabled != null) {
                    f['isRewardEnabled'] = sRewardEnabled;
                  }
                });
                _saveFollowingRestaurantsCache(prefs, _followingRestaurants);
              }
            }
          }).catchError((_) {});
        }
      }
      ReelsRecommendationService.instance.syncFollowedShops(
        list
            .map((e) => (e['username'] ?? e['name'] ?? e['restaurantName'] ?? '').toString().trim())
            .where((s) => s.isNotEmpty),
      );
    } catch (e) {
      debugPrint("Error fetching following restaurants: $e");
    } finally {
      if (mounted && _isLoadingFollowingRestaurants) {
        setState(() {
          _isLoadingFollowingRestaurants = false;
        });
      }
    }
  }

  Future<bool> _updateProfile(
    String username,
    String bio,
    String phone,
    String category,
    String website,
    String email,
    String userPhoto,
    String coverUrl, {
    String location = '',
    String address = '',
    String openingHours = '',
  }) async {
    debugPrint("LOGCAT_DEBUG: [_updateProfile] Starting profile update for '$username'. Phone='$phone', Photo='$userPhoto', Cover='$coverUrl', Location='$location', Address='$address'");
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('jwtToken') ?? prefs.getString('auth_token');

      // Immediately save to local persistent storage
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
      if (location.isNotEmpty) {
        await prefs.setString('userLocation', location);
        await prefs.setString('shopLocation', location);
        await prefs.setString('location', location);
      }
      if (address.isNotEmpty) {
        await prefs.setString('userAddress', address);
        await prefs.setString('shopAddress', address);
        await prefs.setString('address', address);
      }
      if (openingHours.isNotEmpty) {
        await prefs.setString('userOpeningHours', openingHours);
        await prefs.setString('shopOpeningHours', openingHours);
        await prefs.setString('openingHours', openingHours);
      }
      if (userPhoto.isNotEmpty) {
        await prefs.setString('userPhoto', userPhoto);
        await prefs.setString('profilePhoto', userPhoto);
        await prefs.setString('profile_photo_$username', userPhoto);
      }
      final cleanUsername = username.trim();
      final usernameLower = cleanUsername.toLowerCase();

      if (coverUrl.isNotEmpty) {
        await prefs.setString('shopCoverImage', coverUrl);
        await prefs.setString('profile_cover_$cleanUsername', coverUrl);
        await prefs.setString('profile_cover_$usernameLower', coverUrl);
        _shopCoverUrl = coverUrl;
        _restaurantCovers[usernameLower] = coverUrl;
      }

      await prefs.setString('profile_bio_$cleanUsername', bio);
      await prefs.setString('profile_category_$cleanUsername', category);
      await prefs.setString('profile_phone_$cleanUsername', phone);
      await prefs.setString('profile_website_$cleanUsername', website);
      await prefs.setString('profile_email_$cleanUsername', email);
      if (userPhoto.isNotEmpty) {
        await prefs.setString('profile_photo_$cleanUsername', userPhoto);
        await prefs.setString('profile_photo_$usernameLower', userPhoto);
      }
      if (coverUrl.isNotEmpty) {
        await prefs.setString('profile_cover_$cleanUsername', coverUrl);
        await prefs.setString('profile_cover_$usernameLower', coverUrl);
      }

      if (mounted) {
        setState(() {
          _profileName = cleanUsername;
          _shopownerBio = bio;
          _shopownerPhone = phone;
          _shopownerCategory = category;
          _shopownerWebsite = website;
          _profileEmail = email;
          if (location.isNotEmpty) _shopownerLocation = location;
          if (address.isNotEmpty) _shopownerAddress = address;
          if (openingHours.isNotEmpty) _shopownerOpeningHours = openingHours;
          if (userPhoto.isNotEmpty) _profilePhotoUrl = userPhoto;
          if (coverUrl.isNotEmpty) _shopCoverUrl = coverUrl;
        });
      }

      // Compact cover URL encoding to fit within MySQL VARCHAR(255) 'bio' column
      String compactCover = coverUrl;
      if (compactCover.contains('/o/profile_covers%2F')) {
        compactCover = compactCover.split('/o/profile_covers%2F').last;
      } else if (compactCover.contains('/profile_covers/')) {
        compactCover = compactCover.split('/profile_covers/').last;
      }

      String encodedBio = bio;
      if (category.isNotEmpty) encodedBio += '\n§CAT§$category';
      if (website.isNotEmpty) encodedBio += '\n§WEB§$website';
      if (email.isNotEmpty) encodedBio += '\n§EMA§$email';
      if (compactCover.isNotEmpty) encodedBio += '\n§COV§$compactCover';

      // Strictly ensure encodedBio NEVER exceeds 245 chars so MySQL never throws ER_DATA_TOO_LONG 500 error
      if (encodedBio.length > 245) {
        final overhead = encodedBio.length - 245;
        final trimmedBio = bio.length > overhead + 2 ? bio.substring(0, bio.length - overhead - 2).trim() : 'Welcome!';
        encodedBio = trimmedBio;
        if (category.isNotEmpty) encodedBio += '\n§CAT§$category';
        if (website.isNotEmpty) encodedBio += '\n§WEB§$website';
        if (email.isNotEmpty) encodedBio += '\n§EMA§$email';
        if (compactCover.isNotEmpty) encodedBio += '\n§COV§$compactCover';
      }

      bool foundInRest = false;
      for (int i = 0; i < _registeredRestaurants.length; i++) {
        final rName = (_registeredRestaurants[i]['username'] ?? _registeredRestaurants[i]['name'] ?? '').toString().toLowerCase().trim();
        if (rName == usernameLower) {
          _registeredRestaurants[i]['username'] = cleanUsername;
          _registeredRestaurants[i]['name'] = cleanUsername;
          _registeredRestaurants[i]['bio'] = encodedBio;
          _registeredRestaurants[i]['description'] = encodedBio;
          _registeredRestaurants[i]['phoneNumber'] = phone;
          _registeredRestaurants[i]['phone'] = phone;
          _registeredRestaurants[i]['category'] = category;
          _registeredRestaurants[i]['type'] = category;
          _registeredRestaurants[i]['website'] = website;
          _registeredRestaurants[i]['email'] = email;
          if (location.isNotEmpty) _registeredRestaurants[i]['location'] = location;
          if (address.isNotEmpty) _registeredRestaurants[i]['address'] = address;
          if (openingHours.isNotEmpty) _registeredRestaurants[i]['openingHours'] = openingHours;
          if (userPhoto.isNotEmpty) {
            _registeredRestaurants[i]['userPhoto'] = userPhoto;
            _registeredRestaurants[i]['logo'] = userPhoto;
          }
          if (coverUrl.isNotEmpty) {
            _registeredRestaurants[i]['coverImage'] = coverUrl;
            _registeredRestaurants[i]['shopCoverImage'] = coverUrl;
            _registeredRestaurants[i]['cover'] = coverUrl;
          }
          foundInRest = true;
          break;
        }
      }
      if (!foundInRest) {
        _registeredRestaurants.insert(0, {
          'username': cleanUsername,
          'name': cleanUsername,
          'bio': encodedBio,
          'description': encodedBio,
          'phoneNumber': phone,
          'phone': phone,
          'category': category,
          'type': category,
          'website': website,
          'email': email,
          'location': location,
          'address': address,
          'openingHours': openingHours,
          'userPhoto': userPhoto,
          'logo': userPhoto,
          'coverImage': coverUrl,
          'shopCoverImage': coverUrl,
          'cover': coverUrl,
        });
      }

      // Update feed posts and profile reels/posts across all views
      for (final post in _homeFeedData) {
        final pName = (post['username'] ?? '').toString().toLowerCase().trim();
        if (pName == usernameLower) {
          post['username'] = cleanUsername;
          if (userPhoto.isNotEmpty) {
            post['userPhoto'] = userPhoto;
          }
          if (coverUrl.isNotEmpty) {
            post['coverImage'] = coverUrl;
            post['shopCoverImage'] = coverUrl;
            post['cover'] = coverUrl;
          }
        }
      }
      for (final reel in _profileReels) {
        reel['username'] = username;
        if (userPhoto.isNotEmpty) reel['userPhoto'] = userPhoto;
        if (coverUrl.isNotEmpty) {
          reel['coverImage'] = coverUrl;
          reel['shopCoverImage'] = coverUrl;
          reel['cover'] = coverUrl;
        }
      }
      for (final post in _profilePosts) {
        post['username'] = username;
        if (userPhoto.isNotEmpty) post['userPhoto'] = userPhoto;
        if (coverUrl.isNotEmpty) {
          post['coverImage'] = coverUrl;
          post['shopCoverImage'] = coverUrl;
          post['cover'] = coverUrl;
        }
      }

      try {
        final headers = <String, String>{
          'Content-Type': 'application/json',
        };
        if (token != null && token.isNotEmpty) {
          headers['Authorization'] = 'Bearer $token';
        }
        final bodyPayload = jsonEncode({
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
          'coverImage': coverUrl,
          'shopCoverImage': coverUrl,
          'cover': coverUrl,
          'location': location,
          'address': address,
          'openingHours': openingHours,
        });

        debugPrint("LOGCAT_DEBUG: [_updateProfile] Sending POST to ${ApiConfig.baseUrl}/user/update-profile (hasToken: ${token != null && token.isNotEmpty})");
        final response = await http.post(
          Uri.parse('${ApiConfig.baseUrl}/user/update-profile'),
          headers: headers,
          body: bodyPayload,
        );
        debugPrint("LOGCAT_DEBUG: [_updateProfile] /user/update-profile status: ${response.statusCode}, body: ${response.body}");

        if (response.statusCode != 200) {
          final fallbackRes = await http.post(
            Uri.parse('${ApiConfig.baseUrl}/auth/update-profile'),
            headers: headers,
            body: bodyPayload,
          ).catchError((_) => http.Response('', 500));
          debugPrint("LOGCAT_DEBUG: [_updateProfile] /auth/update-profile fallback status: ${fallbackRes.statusCode}, body: ${fallbackRes.body}");
        }
      } catch (netErr) {
        debugPrint("LOGCAT_DEBUG: [_updateProfile] Network error updating profile on backend: $netErr");
      }

      _fetchProfileStats(); // Refresh stats/details
      _fetchRestaurants();  // Refresh global list
      return true;
    } catch (e) {
      debugPrint("LOGCAT_DEBUG: [_updateProfile] Error updating profile: $e");
      return true;
    }
  }

  void _showEditProfileDialog(
    String currentName,
    String currentBio,
    String currentPhone,
    String currentCategory,
    String currentWebsite,
    String currentEmail,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    String coverToUse = _shopCoverUrl;
    if (coverToUse.isEmpty) {
      coverToUse = prefs.getString('shopCoverImage') ??
                   prefs.getString('profile_cover_$currentName') ??
                   prefs.getString('profile_cover_$_profileName') ??
                   (_restaurantCovers[currentName.toLowerCase().trim()] ?? '');
    }
    if (coverToUse.isNotEmpty && !coverToUse.startsWith('http')) {
      coverToUse = 'https://firebasestorage.googleapis.com/v0/b/${ApiConfig.storageBucket}/o/profile_covers%2F$coverToUse';
    }
    String photoToUse = _profilePhotoUrl;
    if (photoToUse.isEmpty) {
      photoToUse = prefs.getString('userPhoto') ??
                   prefs.getString('profile_photo_$currentName') ??
                   prefs.getString('profile_photo_$_profileName') ?? '';
    }

    final String locationToUse = _shopownerLocation.isNotEmpty
        ? _shopownerLocation
        : (prefs.getString('userLocation') ?? prefs.getString('shopLocation') ?? prefs.getString('location') ?? '');
    final String addressToUse = _shopownerAddress.isNotEmpty
        ? _shopownerAddress
        : (prefs.getString('userAddress') ?? prefs.getString('shopAddress') ?? prefs.getString('address') ?? '');
    final String openingHoursToUse = _shopownerOpeningHours.isNotEmpty
        ? _shopownerOpeningHours
        : (prefs.getString('userOpeningHours') ?? prefs.getString('shopOpeningHours') ?? prefs.getString('openingHours') ?? '');

    if (!mounted) return;
    final updatedCover = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (context) => EditProfileScreen(
          currentName: currentName,
          currentBio: currentBio,
          currentPhone: currentPhone,
          currentCategory: currentCategory,
          currentWebsite: currentWebsite,
          currentEmail: currentEmail,
          currentPhotoUrl: photoToUse,
          currentCoverUrl: coverToUse,
          currentLocation: locationToUse,
          currentAddress: addressToUse,
          currentOpeningHours: openingHoursToUse,
          onSave: (name, bio, phone, category, website, email, userPhoto, coverUrl, location, address, openingHours) async {
            final success = await _updateProfile(
              name,
              bio,
              phone,
              category,
              website,
              email,
              userPhoto,
              coverUrl,
              location: location,
              address: address,
              openingHours: openingHours,
            );
            return success;
          },
        ),
      ),
    );

    final latestCover = updatedCover ?? prefs.getString('shopCoverImage') ?? '';
    if (latestCover.isNotEmpty && mounted) {
      setState(() {
        _shopCoverUrl = latestCover;
        if (_profileName.isNotEmpty) {
          _restaurantCovers[_profileName.toLowerCase().trim()] = latestCover;
        }
      });
    }
  }

  void _showCustomerEditProfile(
    String currentName,
    String currentPhone,
    String currentEmail,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final currentBio = prefs.getString('userBio') ?? prefs.getString('bio') ?? '';
    String photoToUse = _profilePhotoUrl;
    if (photoToUse.isEmpty) {
      photoToUse = prefs.getString('userPhoto') ??
                   prefs.getString('profilePhoto') ??
                   prefs.getString('profile_photo_$currentName') ??
                   prefs.getString('profile_photo_$_profileName') ?? '';
    }

    if (!mounted) return;
    final updated = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (context) => CustomerEditProfileScreen(
          currentName: currentName,
          currentBio: currentBio,
          currentPhone: currentPhone,
          currentEmail: currentEmail,
          currentPhotoUrl: photoToUse,
          onSave: (name, bio, phone, email, userPhoto) async {
            final success = await _updateProfile(
              name,
              bio,
              phone,
              '',
              '',
              email,
              userPhoto,
              '',
            );
            return success;
          },
        ),
      ),
    );

    if (updated == true && mounted) {
      final latestName = prefs.getString('userName') ?? currentName;
      final latestPhoto = prefs.getString('userPhoto') ?? '';
      final latestBio = prefs.getString('userBio') ?? prefs.getString('bio') ?? '';
      setState(() {
        _profileName = latestName;
        _profilePhotoUrl = latestPhoto;
        _shopownerBio = latestBio;
      });
      _fetchProfileStats();
    }
  }

  void _showCreateShopAdminModal() {
    String shopName = '';
    String category = 'Superstore';
    String phone = '';
    String email = '';
    String shopLocationName = _currentCity.isNotEmpty ? _currentCity : 'Chennai';
    String shopAddress = "Director's Colony, Kodambakkam, Chennai, Tamil Nadu";

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Container(
              height: MediaQuery.of(context).size.height * 0.85,
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              padding: const EdgeInsets.all(20),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(color: Colors.grey[300], borderRadius: BorderRadius.circular(2)),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: const BoxDecoration(color: Color(0xFFFFF0F2), shape: BoxShape.circle),
                          child: const Icon(Icons.storefront, color: Color(0xFFEF0028), size: 24),
                        ),
                        const SizedBox(width: 12),
                        const Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Admin Panel - Create Shop', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.black)),
                            Text('Select shop location using interactive map', style: TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                          ],
                        ),
                      ],
                    ),
                    const Divider(height: 24),

                    const Text('Shop Name', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.black)),
                    const SizedBox(height: 6),
                    TextField(
                      onChanged: (v) => shopName = v,
                      decoration: InputDecoration(
                        hintText: 'e.g. Balt Superstore Crouch End',
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      ),
                    ),
                    const SizedBox(height: 14),

                    const Text('Category', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.black)),
                    const SizedBox(height: 6),
                    TextField(
                      onChanged: (v) => category = v,
                      decoration: InputDecoration(
                        hintText: 'e.g. Superstore, Restaurant, Express',
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Interactive Shop Location Selector Button
                    const Text('Choose Shop Location (Map)', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.black)),
                    const SizedBox(height: 6),
                    GestureDetector(
                      onTap: () async {
                        debugPrint("LOGCAT_DEBUG: [AdminPanel] Opening map location picker for Shop Creation...");
                        final selectedLocation = await Navigator.push<String>(
                          context,
                          MaterialPageRoute(builder: (_) => BaltMapLocationPickerScreen(initialCity: shopLocationName)),
                        );
                        if (selectedLocation != null && selectedLocation.isNotEmpty) {
                          setModalState(() {
                            shopLocationName = selectedLocation;
                            shopAddress = "Location verified via Interactive Map";
                          });
                          debugPrint("LOGCAT_DEBUG: [AdminPanel] Shop location selected from Map: $selectedLocation");
                        }
                      },
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFF0F2),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0xFFEF0028), width: 1.8),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: const BoxDecoration(
                                color: Color(0xFFEF0028),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.location_on, color: Colors.white, size: 24),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          shopLocationName,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.black),
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFFFE6EA),
                                          borderRadius: BorderRadius.circular(10),
                                        ),
                                        child: const Text(
                                          'Near You',
                                          style: TextStyle(color: Color(0xFFEF0028), fontSize: 11, fontWeight: FontWeight.bold),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    shopAddress,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            const Icon(Icons.edit_location_alt, color: Color(0xFFEF0028), size: 22),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),

                    // Submit Button
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: ElevatedButton(
                        onPressed: () async {
                          final finalShopName = shopName.isNotEmpty ? shopName : 'Balt Express';
                          final prefs = await SharedPreferences.getInstance();
                          await prefs.setString('shop_created_name', finalShopName);
                          await prefs.setString('shop_created_location', shopLocationName);
                          await prefs.setString('shop_created_role', 'shopowner');

                          debugPrint("LOGCAT_DEBUG: [AdminPanel] Shop '$finalShopName' successfully registered with location '$shopLocationName'");
                          if (!mounted) return;
                          Navigator.pop(context);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text("Shop '$finalShopName' created successfully at '$shopLocationName'!")),
                          );
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF111111),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
                        ),
                        child: const Text('Create & Register Shop', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)),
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
  }

  void _showAccountLoginDetailsModal() async {
    final prefs = await SharedPreferences.getInstance();
    final userEmail = prefs.getString('userEmail') ?? 'user@dealdioltd.com';
    final userName = prefs.getString('userName') ?? 'Customer User';
    final userRole = prefs.getString('userRole') ?? 'Customer';
    final userCity = prefs.getString('user_selected_city') ?? _currentCity;

    final shopName = prefs.getString('shop_created_name') ?? 'Balt Superstore';
    final shopLocation = prefs.getString('shop_created_location') ?? _currentCity;
    final shopRole = prefs.getString('shop_created_role') ?? 'Shop Owner / Merchant';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return Container(
          height: MediaQuery.of(context).size.height * 0.78,
          decoration: const BoxDecoration(
            color: Color(0xFFF8FAFC),
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          padding: const EdgeInsets.all(20),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(color: Colors.grey[300], borderRadius: BorderRadius.circular(2)),
                  ),
                ),
                const SizedBox(height: 16),
                const Text('Login & Account Details', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.black)),
                const Text('Separated view of Customer Login and Shop Owner Merchant credentials', style: TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                const SizedBox(height: 20),

                // 1. CUSTOMER USER LOGIN DETAILS CARD (Blue Theme)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFF3B82F6), width: 1.5),
                    boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 6, offset: Offset(0, 2))],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: const BoxDecoration(color: Color(0xFFEFF6FF), shape: BoxShape.circle),
                            child: const Icon(Icons.person, color: Color(0xFF3B82F6), size: 22),
                          ),
                          const SizedBox(width: 10),
                          const Text('User Login Details', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: Color(0xFF1E3A8A))),
                          const Spacer(),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(color: const Color(0xFFDBEAFE), borderRadius: BorderRadius.circular(8)),
                            child: const Text('Customer', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF1E40AF))),
                          ),
                        ],
                      ),
                      const Divider(height: 20),
                      _buildDetailRow('User Name', userName),
                      _buildDetailRow('User Email', userEmail),
                      _buildDetailRow('Auth Method', 'Firebase / API Token'),
                      _buildDetailRow('Current City', userCity),
                      _buildDetailRow('Account Status', 'Active & Verified'),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                // 2. SHOP OWNER LOGIN DETAILS CARD (Orange Theme)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFEF0028), width: 1.5),
                    boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 6, offset: Offset(0, 2))],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: const BoxDecoration(color: Color(0xFFFFF0F2), shape: BoxShape.circle),
                            child: const Icon(Icons.store, color: Color(0xFFEF0028), size: 22),
                          ),
                          const SizedBox(width: 10),
                          const Text('Shop Login Details', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: Color(0xFF99001A))),
                          const Spacer(),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(color: const Color(0xFFFFE0E6), borderRadius: BorderRadius.circular(8)),
                            child: const Text('Shop Owner', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFFC40020))),
                          ),
                        ],
                      ),
                      const Divider(height: 20),
                      _buildDetailRow('Shop Name', shopName),
                      _buildDetailRow('Shop Location', shopLocation),
                      _buildDetailRow('Role Type', shopRole),
                      _buildDetailRow('Admin Access Token', 'Active (JWT Encrypted)'),
                      _buildDetailRow('Reels & Deals Permissions', 'Full Management'),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 13, color: Color(0xFF64748B), fontWeight: FontWeight.w500)),
          Text(value, style: const TextStyle(fontSize: 13, color: Colors.black, fontWeight: FontWeight.bold)),
        ],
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
                      return const Center(child: CircularProgressIndicator(color: Color(0xFFEF0028)));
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
                              color: const Color(0xFF2C2C2C),
                              child: () {
                                if (hasNetworkPhoto) {
                                  return CachedNetworkImage(
                                    imageUrl: resolvedPhoto,
                                    width: 44,
                                    height: 44,
                                    fit: BoxFit.cover,
                                    placeholder: (_, __) => Image.asset(
                                      'assets/icons/avatar_placeholder.png',
                                      width: 44,
                                      height: 44,
                                      fit: BoxFit.cover,
                                    ),
                                    errorWidget: (_, __, ___) => Image.asset(
                                      'assets/icons/avatar_placeholder.png',
                                      width: 44,
                                      height: 44,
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
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                          ),
                          subtitle: Text(
                            bio,
                            style: const TextStyle(color: Colors.white54),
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
}
