part of 'home_screen.dart';

extension _HomeScreenFeedPart on _HomeScreenState {
  void _startSessionWatchdog() {
    _sessionWatchdogTimer?.cancel();
    _verifyUserAccountStatus();
    // Periodically verify session validity every 2 seconds for instant live logout popup
    _sessionWatchdogTimer = Timer.periodic(const Duration(milliseconds: 2000), (_) {
      _verifyUserAccountStatus();
    });
  }

  Future<void> _verifyUserAccountStatus() async {
    if (_isAccountDeletedLoggingOut || !mounted) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('jwtToken') ?? prefs.getString('auth_token');
      final fbEmail = FirebaseAuth.instance.currentUser?.email ?? '';
      final email = (prefs.getString('userEmail') ?? (_profileEmail.isNotEmpty ? _profileEmail : fbEmail)).trim();
      final username = (prefs.getString('userName') ?? _profileName).trim();
      final role = (prefs.getString('userRole') ?? _userRole).trim();

      // Local super-admin bypass
      if (username.toLowerCase() == 'admin123' || email.toLowerCase() == 'admin123@gmail.com' || role.toLowerCase() == 'admin') {
        return;
      }

      // If user has completely logged out locally, stop watchdog
      if ((token == null || token.isEmpty) && email.isEmpty && username.isEmpty) {
        _sessionWatchdogTimer?.cancel();
        return;
      }

      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/auth/verify-session'),
        headers: {
          'Content-Type': 'application/json',
          if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
        },
        body: jsonEncode({
          'userId': _myUserId,
          'username': username,
          'email': email,
        }),
      ).timeout(const Duration(seconds: 3));

      if (response.statusCode == 401 || response.statusCode == 403 || response.statusCode == 404 || response.statusCode == 200) {
        final bodyStr = response.body.toLowerCase();
        Map<String, dynamic> data = {};
        try {
          data = jsonDecode(response.body) as Map<String, dynamic>;
        } catch (_) {}

        final bool isSuspended = data['suspended'] == true ||
            data['status'] == 'suspended' ||
            data['accountStatus'] == 'suspended' ||
            bodyStr.contains('account_suspended') ||
            bodyStr.contains('"suspended":true');
        final bool isDeactivated = data['deactivated'] == true ||
            data['status'] == 'deactivated' ||
            data['accountStatus'] == 'deactivated' ||
            bodyStr.contains('account_deactivated') ||
            bodyStr.contains('"deactivated":true');
        final bool isDeleted = data['deleted'] == true ||
            bodyStr.contains('account_deleted') ||
            bodyStr.contains('"deleted":true');

        if (isSuspended || isDeactivated || isDeleted || (response.statusCode == 200 && data['valid'] == false)) {
          final String msg = (data['message'] ?? '').toString().trim();
          final String title = isSuspended
              ? 'Account Suspended'
              : (isDeactivated ? 'Account Deactivated' : 'Account Deleted');
          final String defaultMsg = isSuspended
              ? 'Your shop account has been suspended by the administrator. You have been logged out. Please contact support for assistance.'
              : (isDeactivated
                  ? 'Your shop account has been deactivated by the administrator. You have been logged out.'
                  : 'Your account has been deleted by an administrator.');
          _triggerImmediateAccountDeletedLogout(msg.isNotEmpty ? msg : defaultMsg, title);
        }
      }
    } catch (_) {
      // Do not log out on transient offline errors
    }
  }

  Future<void> _triggerImmediateAccountDeletedLogout([String? message, String? title]) async {
    if (_isAccountDeletedLoggingOut) return;
    _isAccountDeletedLoggingOut = true;

    _sessionWatchdogTimer?.cancel();
    _chatNotificationTimer?.cancel();
    _postArrowHideTimer?.cancel();
    _feedFetchRequestToken++;

    ReelAudioManager.stopAll();
    FeedVideoManager.disposeAllPooledControllers();

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.clear();
      await ReelsCacheManager.instance.emptyCache();
      await FirebaseAuth.instance.signOut();
      HomeScreen.newPostNotifier.value = null;
      HomeScreen.globalDeletedPostNotifier.value = null;
    } catch (_) {}

    if (!mounted) return;

    setState(() {
      _reelsData.clear();
      _homeFeedData.clear();
      _profileReels.clear();
      _profilePosts.clear();
      _followingRestaurants.clear();
    });

    final String effectiveTitle = (title != null && title.isNotEmpty)
        ? title
        : ((message ?? '').toLowerCase().contains('suspend')
            ? 'Account Suspended'
            : ((message ?? '').toLowerCase().contains('deactivat') ? 'Account Deactivated' : 'Account Deleted'));

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: const Color(0xFF1E232C),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            const Icon(Icons.person_off_rounded, color: Colors.redAccent, size: 28),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                effectiveTitle,
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18),
              ),
            ),
          ],
        ),
        content: Text(
          message ?? 'Your account has been suspended or deleted by an administrator. You have been logged out.',
          style: const TextStyle(color: Colors.white70, fontSize: 14, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(dialogCtx);
              Navigator.pushAndRemoveUntil(
                context,
                MaterialPageRoute(builder: (_) => const LoginScreen(initialIsSignUp: false)),
                (route) => false,
              );
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFEF0028),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Text(
                'OK',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _handleNotificationTap() {
    final data = NotificationService.notificationTapNotifier.value;
    if (data != null && mounted) {
      final String type = data['type']?.toString() ?? '';
      final String reelId = data['reelId']?.toString() ?? '';

      if (type == 'INSTAGRAM_REEL_SYNCED') {
        InstagramSyncService.instance.openLatestOrSyncScreen(context);
      } else if (type == 'follow') {
        final fromUser = data['fromUsername']?.toString() ?? data['sender']?.toString() ?? '';
        if (fromUser.isNotEmpty) {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => BrandProfileScreen(
                brandName: fromUser,
                brandLogo: data['userPhoto']?.toString() ?? '',
              ),
            ),
          );
        } else {
          _showNotificationsModal();
        }
      } else if (type == 'like' || type == 'comment' || type == 'reply' || reelId.isNotEmpty) {
        _openReelFromPushNotification(data);
      } else if (type == 'chat') {
        final String? targetUser = data['sender']?.toString() ?? data['username']?.toString() ?? data['fromUsername']?.toString();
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
      } else {
        _showNotificationsModal();
      }
      NotificationService.notificationTapNotifier.value = null;
    }
  }

  Future<void> _openReelFromPushNotification(Map<String, dynamic> data) async {
    final String type = data['type']?.toString() ?? 'like';
    final String reelId = data['reelId']?.toString() ?? '';

    // Show loading indicator
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator(color: Color(0xFFEF0028))),
    );

    try {
      List<Map<String, dynamic>> reelsList = [];
      int targetIndex = -1;

      // 1. Search home feed _reelsData first (preserves full deal overlay & Claim button)
      if (_reelsData.isNotEmpty) {
        reelsList = _reelsData.map((e) => Map<String, dynamic>.from(e)).toList();
        if (reelId.isNotEmpty) {
          for (int i = 0; i < reelsList.length; i++) {
            final r = reelsList[i];
            final id1 = r['id']?.toString() ?? '';
            final id2 = r['_id']?.toString() ?? '';
            if (id1 == reelId || id2 == reelId || (id1.isNotEmpty && reelId.contains(id1)) || (id2.isNotEmpty && reelId.contains(id2))) {
              targetIndex = i;
              break;
            }
          }
        }
      }

      // 2. If target reel not found in _reels, fetch published reels of current user
      if (targetIndex == -1 && _profileName.isNotEmpty) {
        try {
          final url = '${ApiConfig.baseUrl}/user/reels?limit=50&username=${Uri.encodeComponent(_profileName)}';
          final response = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 4));
          if (response.statusCode == 200) {
            final List<dynamic> list = jsonDecode(response.body);
            final userReels = list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
            if (userReels.isNotEmpty) {
              if (reelId.isNotEmpty) {
                for (int i = 0; i < userReels.length; i++) {
                  final r = userReels[i];
                  final id1 = r['id']?.toString() ?? '';
                  final id2 = r['_id']?.toString() ?? '';
                  if (id1 == reelId || id2 == reelId || (id1.isNotEmpty && reelId.contains(id1)) || (id2.isNotEmpty && reelId.contains(id2))) {
                    targetIndex = i;
                    reelsList = userReels;
                    break;
                  }
                }
              }
              if (targetIndex == -1 && reelsList.isEmpty) {
                reelsList = userReels;
                targetIndex = 0;
              }
            }
          }
        } catch (e) {
          debugPrint("Error fetching user reels for push notification: $e");
        }
      }

      // 3. If target reel still not found, fetch all reels from server
      if (targetIndex == -1) {
        try {
          final response = await http.get(Uri.parse('${ApiConfig.baseUrl}/user/reels')).timeout(const Duration(seconds: 4));
          if (response.statusCode == 200) {
            final List<dynamic> list = jsonDecode(response.body);
            final allReels = list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
            if (allReels.isNotEmpty) {
              if (reelId.isNotEmpty) {
                for (int i = 0; i < allReels.length; i++) {
                  final r = allReels[i];
                  final id1 = r['id']?.toString() ?? '';
                  final id2 = r['_id']?.toString() ?? '';
                  if (id1 == reelId || id2 == reelId || (id1.isNotEmpty && reelId.contains(id1)) || (id2.isNotEmpty && reelId.contains(id2))) {
                    targetIndex = i;
                    reelsList = allReels;
                    break;
                  }
                }
              }
              if (targetIndex == -1 && reelsList.isEmpty) {
                reelsList = allReels;
                targetIndex = 0;
              }
            }
          }
        } catch (e) {
          debugPrint("Error fetching all reels for push notification: $e");
        }
      }

      if (targetIndex == -1) targetIndex = 0;

      if (!mounted) return;
      Navigator.pop(context); // Close loading dialog

      if (reelsList.isNotEmpty) {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ProfileReelsPlayerScreen(
              reels: reelsList,
              initialIndex: targetIndex,
              autoOpenComments: type == 'comment' || type == 'reply',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) Navigator.pop(context);
    }
  }

  void _startChatNotificationPolling() {
    _chatNotificationTimer?.cancel();
    _pollChatAndNotificationsOnce();
    _chatNotificationTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      _pollChatAndNotificationsOnce();
    });
  }

  Future<void> _pollChatAndNotificationsOnce() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final myUsername = _profileName.isNotEmpty
          ? _profileName
          : (prefs.getString('userName') ?? prefs.getString('username') ?? prefs.getString('userEmail')?.split('@').first ?? '');

      if (myUsername.isEmpty) {
        if (mounted && !_isConversationsLoaded) {
          setState(() => _isConversationsLoaded = true);
        }
        return;
      }

      // Register FCM token with backend to ensure closed-app push notifications work
      NotificationService().registerTokenForUser(myUsername);

      final response = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/user/chat/conversations?username=${Uri.encodeComponent(myUsername)}'),
      ).timeout(const Duration(seconds: 5));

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
          final msgText = c['lastMessage']?.toString() ?? c['message']?.toString() ?? '';
          final msgType = c['type']?.toString() ?? c['messageType']?.toString() ?? '';
          final isNotif = msgType == 'like' ||
              msgType == 'comment' ||
              msgType == 'reply' ||
              msgType == 'follow' ||
              msgText.contains('Liked') ||
              msgText.contains('liked') ||
              msgText.contains('Commented') ||
              msgText.contains('commented') ||
              msgText.contains('following') ||
              msgText.contains('Replied') ||
              msgText.contains('❤️') ||
              msgText.contains('💬') ||
              msgText.contains('↩️') ||
              msgText.contains('👤');

          if (!isNotif && c['unread'] == true) {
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

          // Trigger In-App Notification Banner for genuine unread chat messages!
          if (newestUnreadConv != null) {
            final String timeKey = newestUnreadConv['createdAt']?.toString() ?? '';
            if (_lastNotifiedMessageTime != timeKey && timeKey.isNotEmpty) {
              _lastNotifiedMessageTime = timeKey;
              final sender = newestUnreadConv['username']?.toString() ?? 'Someone';
              final msgText = newestUnreadConv['lastMessage']?.toString() ?? '';

              NotificationService().showNotification(
                title: 'Message from $sender',
                body: msgText,
                payload: jsonEncode({'sender': sender}),
              );
            }
          }
        }
        await _refreshNotificationCount();
      } else {
        if (mounted && !_isConversationsLoaded) {
          setState(() => _isConversationsLoaded = true);
        }
      }

      // Poll activity notifications (getNotifications syncs from backend and triggers push banners internally)
      await NotificationStorage.getNotifications(myUsername);
      await _refreshNotificationCount();
      await _syncLiveReelSettings();
    } catch (e) {
      debugPrint('Chat & Notification polling error: $e');
      if (mounted && !_isConversationsLoaded) {
        setState(() => _isConversationsLoaded = true);
      }
    }
  }

  Future<void> _syncLiveReelSettings() async {
    if (!mounted) return;
    try {
      final res = await http
          .get(Uri.parse('${ApiConfig.baseUrl}/user/reels?limit=50&smartFeed=false'))
          .timeout(const Duration(seconds: 4));
      if (res.statusCode != 200 || !mounted) return;
      final decoded = jsonDecode(res.body);
      if (decoded is! List) return;

      bool anyChanged = false;
      bool toBool(dynamic v) => v == true || v == 1 || v == '1' || v == 'true';

      for (final raw in decoded) {
        if (raw is! Map) continue;
        final String sId = (raw['id'] ?? '').toString().trim();
        if (sId.isEmpty) continue;
        final bool cDis = toBool(raw['comments_disabled']);
        final bool lDis = toBool(raw['likes_disabled']);
        final bool sDis = toBool(raw['shares_disabled']);

        void syncInList(List<Map<String, dynamic>> list) {
          for (final item in list) {
            final itemId = item['id']?.toString().trim();
            final itemServerId = item['serverId']?.toString().trim();
            if (itemId == sId || itemServerId == sId) {
              if (toBool(item['comments_disabled']) != cDis) {
                item['comments_disabled'] = cDis;
                anyChanged = true;
                HomeScreen.globalPostSettingsNotifier.value = {
                  'id': sId,
                  'setting': 'comments',
                  'value': cDis,
                };
              }
              if (toBool(item['likes_disabled']) != lDis) {
                item['likes_disabled'] = lDis;
                anyChanged = true;
                HomeScreen.globalPostSettingsNotifier.value = {
                  'id': sId,
                  'setting': 'likes',
                  'value': lDis,
                };
              }
              if (toBool(item['shares_disabled']) != sDis) {
                item['shares_disabled'] = sDis;
                anyChanged = true;
                HomeScreen.globalPostSettingsNotifier.value = {
                  'id': sId,
                  'setting': 'shares',
                  'value': sDis,
                };
              }
            }
          }
        }

        syncInList(_homeFeedData);
        syncInList(_reelsData);
        syncInList(_profileReels);
        syncInList(_profilePosts);
      }

      if (anyChanged && mounted) {
        setState(() {});
        final prefs = await SharedPreferences.getInstance();
        prefs.setString('cached_reels_json', jsonEncode(_reelsData.take(50).map((e) => _cleanItemForJson(e)).toList()));
        prefs.setString('cached_home_feed_json', jsonEncode(_homeFeedData.take(50).map((e) => _cleanItemForJson(e)).toList()));
      }
    } catch (_) {}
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
      final newPostId = newPost['id']?.toString();
      final pendingFeedItemId = newPost['feedItemId']?.toString();
      final postMap = Map<String, dynamic>.from(newPost);
      postMap['isLocal'] = true;

      debugPrint("LOGCAT_DEBUG_UPLOAD: [HomeFinal] received newPost in HomeScreen");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [HomeFinal] completedPostId = $newPostId");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [HomeFinal] isFinalComposited = ${postMap['isFinalComposited']}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [HomeFinal] videoUrl = ${postMap['videoUrl']}");

      setState(() {
        void updatePostInList(List<Map<String, dynamic>> list) {
          final idx = list.indexWhere((item) => _isSamePost(item, postMap));
          if (idx != -1) {
            final existing = list[idx];
            final updated = Map<String, dynamic>.from(existing);
            updated.addAll(postMap);
            if (postMap['videoUrl'] != null && postMap['videoUrl'].toString().isNotEmpty) {
              updated['videoUrl'] = postMap['videoUrl'];
            }
            updated['isFinalComposited'] = postMap['isFinalComposited'] ?? existing['isFinalComposited'] ?? true;
            list.removeAt(idx);
            list.insert(0, updated);
          } else {
            list.insert(0, postMap);
          }
        }

        updatePostInList(_reelsData);
        updatePostInList(_homeFeedData);
        if (postMap['type'] == 'POST') {
          updatePostInList(_profilePosts);
        } else {
          updatePostInList(_profileReels);
        }
        _focusedReelIndex = 0;
      });
      if (_feedPageController.hasClients) {
        _feedPageController.jumpToPage(0);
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
        final List<Map<String, dynamic>> localItems = [postMap];

        for (final s in savedReels) {
          try {
            final map = Map<String, dynamic>.from(jsonDecode(s));
            if (!_isSamePost(map, postMap)) {
              localItems.add(map);
            }
          } catch (_) {}
        }
        await prefs.setStringList('local_shared_reels', localItems.map((e) => jsonEncode(e)).toList());
        await prefs.setString('cached_reels_json', jsonEncode(_reelsData));
        await prefs.setString('cached_home_feed_json', jsonEncode(_homeFeedData));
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
      final userScope = ReelsRecommendationService.instance.activeUserKey;
      final reelsJson = prefs.getString('cached_reels_json_$userScope') ??
          (userScope == 'default_user' ? prefs.getString('cached_reels_json') : null);
      final feedJson = prefs.getString('cached_home_feed_json_$userScope') ??
          (userScope == 'default_user' ? prefs.getString('cached_home_feed_json') : null);
      final followingJson = prefs.getString('cached_following_restaurants_$userScope') ??
          (userScope == 'default_user' ? prefs.getString('cached_following_restaurants') : null);
      final rawDeletedIds = prefs.getStringList('deleted_reel_ids') ?? [];
      final deletedIds = rawDeletedIds.where((k) => !k.startsWith('http') && !k.startsWith('/') && !k.startsWith('file:') && !k.contains('\\') && !k.contains('/') && !isGenericMediaUrl(k)).toSet();
      if (rawDeletedIds.length != deletedIds.length) {
        prefs.setStringList('deleted_reel_ids', deletedIds.toList());
      }

      bool isDeletedItem(Map<String, dynamic> item) {
        final id = item['id']?.toString().trim();
        if (id != null && id.isNotEmpty && deletedIds.contains(id)) return true;
        final serverId = item['serverId']?.toString().trim();
        if (serverId != null && serverId.isNotEmpty && deletedIds.contains(serverId)) return true;
        final feedItemId = item['feedItemId']?.toString().trim();
        if (feedItemId != null && feedItemId.isNotEmpty && deletedIds.contains(feedItemId)) return true;
        return false;
      }

      final localReelsStrings = prefs.getStringList('local_shared_reels') ?? [];
      final List<Map<String, dynamic>> localReels = [];
      final Set<String> seenLocalIds = {};
      bool dirtyLocalCache = false;
      for (final str in localReelsStrings) {
        try {
          final map = Map<String, dynamic>.from(jsonDecode(str));
          final cleanMap = _cleanItemForJson(map);
          if (str.contains('thumbnailBytes') || str.contains('rawBytes') || str.contains('bytes')) {
            dirtyLocalCache = true;
          }
          final idStr = cleanMap['id']?.toString();
          if (!isDeletedItem(cleanMap)) {
            if (idStr != null) seenLocalIds.add(idStr);
            localReels.add(cleanMap);
          }
        } catch (_) {}
      }
      if (dirtyLocalCache) {
        prefs.setStringList('local_shared_reels', localReels.take(30).map((e) => jsonEncode(_cleanItemForJson(e))).toList());
      }

      final currentRole = (_userRole.isNotEmpty ? _userRole : (prefs.getString('userRole') ?? 'shopowner')).trim().toLowerCase();
      final isShop = currentRole == 'shopowner' || currentRole == 'shop' || currentRole == 'vendor';
      final myShopName = _profileName.isNotEmpty
          ? _profileName
          : (prefs.getString('userName') ?? prefs.getString('username') ?? prefs.getString('userEmail')?.split('@').first ?? '');
      final myShopEmail = _profileEmail.isNotEmpty
          ? _profileEmail
          : (prefs.getString('userEmail') ?? '');

      bool matchesShop(Map<String, dynamic> item) {
        if (item['isLocal'] == true) {
          final lName = (item['username'] ?? item['userName'] ?? '').toString().trim().toLowerCase();
          if (lName.isNotEmpty && myShopName.isNotEmpty && lName != myShopName.toLowerCase()) {
            return false;
          }
          return true;
        }
        final uname = (item['username'] ?? item['userName'] ?? item['productAgentName'] ?? item['name'] ?? '').toString().trim().toLowerCase();
        final uemail = (item['email'] ?? item['userEmail'] ?? '').toString().trim().toLowerCase();
        final uagent = (item['productAgentName'] ?? '').toString().trim().toLowerCase();
        final uid = (item['uid'] ?? item['userId'] ?? item['user_id'] ?? '').toString().trim().toLowerCase();
        final myUid = (FirebaseAuth.instance.currentUser?.uid ?? prefs.getString('auth_token') ?? '').trim().toLowerCase();

        if (myShopName.isEmpty && myShopEmail.isEmpty) return false;

        final nameMatch = myShopName.isNotEmpty && (
            uname == myShopName.toLowerCase() ||
            uagent == myShopName.toLowerCase() ||
            uname.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '') == myShopName.toLowerCase().replaceAll(RegExp(r'[^a-zA-Z0-9]'), '')
        );
        final emailMatch = myShopEmail.isNotEmpty && (
            uemail == myShopEmail.toLowerCase() ||
            uname == myShopEmail.split('@').first.toLowerCase()
        );
        final uidMatch = uid.isNotEmpty && myUid.isNotEmpty && (uid == myUid);

        return nameMatch || emailMatch || uidMatch;
      }

      if (followingJson != null && followingJson.isNotEmpty) {
        final List<dynamic> decoded = jsonDecode(followingJson);
        _followingRestaurants = List<dynamic>.from(decoded);
        ReelsRecommendationService.instance.syncFollowedShops(
          _getFollowedShopNamesSet(),
        );
      }

      if (reelsJson != null && reelsJson.isNotEmpty) {
        final List<dynamic> decoded = jsonDecode(reelsJson);
        final List<Map<String, dynamic>> reelsList = [];

        for (final d in decoded) {
          final item = Map<String, dynamic>.from(d);
          if (!isDeletedItem(item)) {
            if (!reelsList.any((r) => _isSamePost(r, item))) {
              reelsList.add(item);
            }
          }
        }
        for (final l in localReels) {
          final lSid = (l['serverId'] ?? '').toString().trim();
          final lId = (l['id'] ?? '').toString().trim();
          final lVid = (l['videoUrl'] ?? '').toString().trim();
          final bool isPending = l['isLocal'] == true &&
              !RegExp(r'^\d+$').hasMatch(lSid) &&
              !RegExp(r'^\d+$').hasMatch(lId) &&
              !lVid.startsWith('http://') &&
              !lVid.startsWith('https://');
          if (!isDeletedItem(l) && isPending) {
            if (!reelsList.any((r) => _isSamePost(r, l))) {
              reelsList.insert(0, l);
            }
          }
        }
        if (isShop) {
          reelsList.retainWhere((r) => matchesShop(r));
        }
        final dedupedCached = _deduplicateMediaList(reelsList);
        final initialCachedReels = isShop ? dedupedCached.take(10).toList() : dedupedCached;
        for (final item in initialCachedReels) {
          await ReelsCacheManager.checkCachedReelReady(item);
        }
        _reelsData.clear();
        if (isShop) {
          _reelsData.addAll(initialCachedReels);
        } else {
          final partitioned =
              ReelsRecommendationService.instance.partitionRankedReelsByReadiness(
            initialCachedReels,
            extraFollowedShops: _getFollowedShopNamesSet(),
            deletedIds: deletedIds,
            suspendedShopNames: _getSuspendedShopNamesSet(),
            excludeExpiredDealReels: true,
          );
          _reelsData.addAll(partitioned['ready']!);
          if (partitioned['pending']!.isNotEmpty) {
            unawaited(
              _preparePendingReelsInBackground(
                _feedFetchRequestToken,
                partitioned['pending'],
              ),
            );
          }
        }
      } else if (localReels.isNotEmpty) {
        final filteredLocal = localReels.where((r) => !isDeletedItem(r) && (!isShop || matchesShop(r))).toList();
        _reelsData.clear();
        _reelsData.addAll(_deduplicateMediaList(filteredLocal));
      }

      if (feedJson != null && feedJson.isNotEmpty) {
        final List<dynamic> decoded = jsonDecode(feedJson);
        final List<Map<String, dynamic>> feedList = [];

        for (final d in decoded) {
          final item = Map<String, dynamic>.from(d);
          if (!isDeletedItem(item)) {
            if (!feedList.any((r) => _isSamePost(r, item))) {
              feedList.add(item);
            }
          }
        }
        for (final l in localReels) {
          final lSid = (l['serverId'] ?? '').toString().trim();
          final lId = (l['id'] ?? '').toString().trim();
          final lVid = (l['videoUrl'] ?? '').toString().trim();
          final bool isPending = l['isLocal'] == true &&
              !RegExp(r'^\d+$').hasMatch(lSid) &&
              !RegExp(r'^\d+$').hasMatch(lId) &&
              !lVid.startsWith('http://') &&
              !lVid.startsWith('https://');
          if (!isDeletedItem(l) && isPending) {
            if (!feedList.any((r) => _isSamePost(r, l))) {
              feedList.insert(0, l);
            }
          }
        }
        if (isShop) {
          feedList.retainWhere((r) => matchesShop(r));
        }
        final dedupedFeedCached = _deduplicateMediaList(feedList);
        final initialCachedFeed = isShop ? dedupedFeedCached.take(10).toList() : dedupedFeedCached;
        for (final item in initialCachedFeed) {
          await ReelsCacheManager.checkCachedReelReady(item);
        }
        _homeFeedData.clear();
        if (isShop) {
          _homeFeedData.addAll(initialCachedFeed);
        } else {
          final partitionedFeed =
              ReelsRecommendationService.instance.partitionRankedReelsByReadiness(
            initialCachedFeed,
            extraFollowedShops: _getFollowedShopNamesSet(),
            deletedIds: deletedIds,
            suspendedShopNames: _getSuspendedShopNamesSet(),
            excludeExpiredDealReels: true,
          );
          _homeFeedData.addAll(partitionedFeed['ready']!);
        }
      } else if (localReels.isNotEmpty) {
        final filteredLocal = localReels.where((r) => !isDeletedItem(r) && (!isShop || matchesShop(r))).toList();
        _homeFeedData.clear();
        _homeFeedData.addAll(_deduplicateMediaList(filteredLocal));
      }

      final bool hasVisibleHomeItems = isShop
          ? _homeFeedData.any((r) => matchesShop(r))
          : _homeFeedData.isNotEmpty;
      if (hasVisibleHomeItems) {
        ReelsRecommendationService.instance.metrics.recordCachedFeedRendered();
        if (mounted) {
          setState(() {
            _isLoadingApi = false;
          });
        }
        // Only speculatively preload adjacent videos when actually viewing the Reels tab
        // and not on a slow network, avoiding decoder/bandwidth contention on Home scroll.
        if (_reelsData.isNotEmpty && _activeNavIndex == 1 && !FeedVideoManager.isSlowNetwork) {
          unawaited(FeedVideoManager.preloadAdjacentReels(_reelsData, _focusedReelIndex));
        }
      } else if (_followingRestaurants.isNotEmpty && mounted) {
        setState(() {});
      }
    } catch (e) {
      debugPrint("Error loading cached reels/feed: $e");
    }
  }

  void removePostFromFeed(String id, [Map<String, dynamic>? postMap]) {
    final cleanId = id.trim();
    final lPath = postMap?['localVideoPath']?.toString().trim() ?? '';
    final lImgPath = postMap?['localImagePath']?.toString().trim() ?? '';
    final vUrl = postMap?['videoUrl']?.toString().trim() ?? '';

    debugPrint("================ LOCAL REMOVE ================");
    debugPrint("[TARGET ID]        : $cleanId");
    debugPrint("[ALL IDS BEFORE]   : ${_reelsData.map((r) => r['id']).toList()}");

    bool isTarget(Map<String, dynamic> item) {
      if (postMap != null && _isSamePost(item, postMap)) return true;
      final itemId = item['id']?.toString().trim();
      if (cleanId.isNotEmpty && itemId != null && itemId == cleanId) return true;
      final sId = item['serverId']?.toString().trim();
      if (cleanId.isNotEmpty && sId != null && sId == cleanId) return true;
      final fId = item['feedItemId']?.toString().trim();
      if (cleanId.isNotEmpty && fId != null && fId == cleanId) return true;
      if (cleanId.isNotEmpty && item['videoUrl']?.toString().trim() == cleanId) return true;
      if (cleanId.isNotEmpty && item['imageUrl']?.toString().trim() == cleanId) return true;
      if (lPath.isNotEmpty && item['localVideoPath']?.toString().trim() == lPath) return true;
      if (lImgPath.isNotEmpty && item['localImagePath']?.toString().trim() == lImgPath) return true;
      if (vUrl.isNotEmpty && item['videoUrl']?.toString().trim() == vUrl) return true;
      return false;
    }

    setState(() {
      _reelsData.removeWhere(isTarget);
      _homeFeedData.removeWhere(isTarget);
      _savedReelsData.removeWhere(isTarget);
      _profileReels.removeWhere(isTarget);
      _profilePosts.removeWhere(isTarget);
      if (_focusedReelIndex >= _reelsData.length) {
        _focusedReelIndex = (_reelsData.length - 1).clamp(0, 999999);
      }
    });

    debugPrint("[ALL IDS AFTER]    : ${_reelsData.map((r) => r['id']).toList()}");
    debugPrint("[REMAINING REELS]  : ${_reelsData.length}");
    debugPrint("==============================================");

    try {
      SharedPreferences.getInstance().then((prefs) async {
        final rawDeleted = prefs.getStringList('deleted_reel_ids') ?? [];
        final deletedIds = rawDeleted.where((k) => !k.startsWith('http') && !k.startsWith('/') && !k.startsWith('file:') && !k.contains('\\') && !k.contains('/') && !isGenericMediaUrl(k)).toList();
        void addDeletedKey(String? k) {
          final s = k?.toString().trim() ?? '';
          if (s.isNotEmpty && !s.startsWith('http') && !s.startsWith('/') && !s.startsWith('file:') && !s.contains('\\') && !s.contains('/') && !isGenericMediaUrl(s) && !deletedIds.contains(s)) {
            deletedIds.add(s);
          }
        }
        addDeletedKey(cleanId);
        if (postMap != null) {
          addDeletedKey(postMap['id']?.toString());
          addDeletedKey(postMap['serverId']?.toString());
          addDeletedKey(postMap['feedItemId']?.toString());
        }
        await prefs.setStringList('deleted_reel_ids', deletedIds);

        await prefs.setString('cached_reels_json', jsonEncode(_reelsData.take(50).map((e) => _cleanItemForJson(e)).toList()));
        await prefs.setString('cached_home_feed_json', jsonEncode(_homeFeedData.take(50).map((e) => _cleanItemForJson(e)).toList()));
        if (_profileName.isNotEmpty) {
          await prefs.setString('cached_profile_reels_$_profileName', jsonEncode(_profileReels.take(50).map((e) => _cleanItemForJson(e)).toList()));
          await prefs.setString('cached_profile_posts_$_profileName', jsonEncode(_profilePosts.take(50).map((e) => _cleanItemForJson(e)).toList()));
        }

        // Clean local_shared_reels
        final localReelsStrings = prefs.getStringList('local_shared_reels') ?? [];
        final updatedLocal = localReelsStrings.where((str) {
          try {
            final decoded = jsonDecode(str);
            return !isTarget(decoded is Map ? Map<String, dynamic>.from(decoded) : {});
          } catch (_) {
            return true;
          }
        }).toList();
        await prefs.setStringList('local_shared_reels', updatedLocal);

        // Clean all cached brand and profile reels & posts
        final allKeys = prefs.getKeys();
        for (final k in allKeys) {
          if (k.startsWith('cached_brand_reels_') || k.startsWith('cached_brand_posts_') ||
              k.startsWith('cached_profile_reels_') || k.startsWith('cached_profile_posts_')) {
            final strVal = prefs.getString(k);
            if (strVal != null && strVal.isNotEmpty) {
              try {
                final List<dynamic> dec = jsonDecode(strVal);
                final fil = dec.where((item) => !isTarget(item is Map ? Map<String, dynamic>.from(item) : {})).toList();
                await prefs.setString(k, jsonEncode(fil));
              } catch (_) {}
            }
          }
        }
      });
    } catch (_) {}
  }

  void _navigateToReelInTab(Map<String, dynamic> post) {
    FocusManager.instance.primaryFocus?.unfocus();
    ReelAudioManager.stopAll();
    FeedVideoManager.stopAll();
    int targetIdx = _reelsData.indexWhere((r) => _isSamePost(r, post));
    if (targetIdx < 0) {
      _reelsData.insert(0, post);
      targetIdx = 0;
    }
    setState(() {
      if (_tabHistory.isEmpty) {
        _tabHistory.add(_activeNavIndex);
      } else if (_tabHistory.last != _activeNavIndex) {
        _tabHistory.add(_activeNavIndex);
      }
      if (_tabHistory.last != 1) {
        _tabHistory.add(1);
      }
      _activeNavIndex = 1;
      _focusedReelIndex = targetIdx;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_feedPageController.hasClients) {
        _feedPageController.jumpToPage(targetIdx);
      }
    });
  }

  Future<void> _fetchFeedFromApi({bool loadMore = false, bool isRefresh = false}) async {
    debugPrint("LOGCAT_DEBUG: [HomeScreen] Fetching feed from API. LoadMore: $loadMore, Refresh: $isRefresh, Offset: $_reelsOffset");
    int requestToken;
    if (loadMore) {
      if (!_hasMoreReels || _isFetchingMore) return;
      if (_lastLoadMoreFailAt != null &&
          DateTime.now().difference(_lastLoadMoreFailAt!).inMilliseconds < 3000) {
        return;
      }
      _isFetchingMore = true;
      _loadMoreFailed = false;
      requestToken = _feedFetchRequestToken;
      if (mounted) {
        setState(() {});
      }
    } else {
      // Cancel any stale in-flight feed or pagination requests
      requestToken = ++_feedFetchRequestToken;
      _isFetchingMore = false;
      _loadMoreFailed = false;
      _lastLoadMoreFailAt = null;
      _reelsOffset = 0;
      _nextFeedCursor = null;
      _hasMoreReels = true;
      if (isRefresh) {
        ReelsRecommendationService.instance.prepareForHomeRefresh(
          visibleTopReels: _homeFeedData.take(3),
        );
      }
      // Never block Home UI if cached or existing feed items are already available
      if (_reelsData.isEmpty && _homeFeedData.isEmpty && mounted) {
        setState(() {
          _isLoadingApi = true;
        });
      }
    }

    bool networkSucceeded = false;
    try {
      final prefs = await SharedPreferences.getInstance();
      final currentRole = (_userRole.isNotEmpty ? _userRole : (prefs.getString('userRole') ?? 'shopowner')).trim().toLowerCase();
      final isShop = currentRole == 'shopowner' || currentRole == 'shop' || currentRole == 'vendor';
      final myShopName = _profileName.isNotEmpty
          ? _profileName
          : (prefs.getString('userName') ?? prefs.getString('username') ?? prefs.getString('userEmail')?.split('@').first ?? '');
      final myEmail = _profileEmail.isNotEmpty
          ? _profileEmail
          : (prefs.getString('userEmail') ?? '');
      final myUid = _myUserId?.toString() ?? prefs.getInt('user_id')?.toString() ?? prefs.getString('userId');

      await ReelsRecommendationService.instance.setActiveUser(
        userId: myUid,
        username: myShopName,
        email: myEmail,
      );
      if (!mounted || requestToken != _feedFetchRequestToken) {
        _isFetchingMore = false;
        return;
      }

      // Fetch shared reels from the Node server endpoint (10 by 10 pagination)
      const int feedPageSize = 10;
      List<dynamic> backendReels = [];
      String? responseNextCursor;
      bool? responseHasMore;
      final int apiStartMs = DateTime.now().millisecondsSinceEpoch;
      try {
        if (isShop && myShopName.isNotEmpty) {
          final token = prefs.getString('jwtToken') ?? prefs.getString('auth_token') ?? prefs.getString('jwt_token');
          final shopUri = Uri.parse('${ApiConfig.baseUrl}/user/reels').replace(
            queryParameters: {
              'limit': '$feedPageSize',
              'offset': '$_reelsOffset',
              'username': myShopName,
              if (myUid != null && myUid.isNotEmpty) 'viewerId': myUid,
              if (myShopName.isNotEmpty) 'viewerUsername': myShopName,
            },
          );
          debugPrint("LOGCAT_DEBUG: [HomeScreen] GET shop specific reels (10-by-10): $shopUri");
          final shopResponse = await http.get(
            shopUri,
            headers: {
              if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
            },
          ).timeout(const Duration(seconds: 10));
          final int latencyMs = DateTime.now().millisecondsSinceEpoch - apiStartMs;
          ReelsRecommendationService.instance.metrics.recordApiLatency(latencyMs);
          FeedVideoManager.isSlowNetwork = latencyMs > 1200;
          if (shopResponse.statusCode == 200) {
            final decodedBody = jsonDecode(shopResponse.body);
            if (decodedBody is List) {
              backendReels = decodedBody;
            } else if (decodedBody is Map) {
              backendReels = (decodedBody['items'] ?? decodedBody['reels'] ?? []) as List<dynamic>;
              responseNextCursor = decodedBody['nextCursor']?.toString();
              if (decodedBody['hasMore'] is bool) {
                responseHasMore = decodedBody['hasMore'] as bool;
              }
            }
            responseNextCursor ??= shopResponse.headers['x-next-cursor'];
            final hdrHasMore = shopResponse.headers['x-has-more'];
            if (hdrHasMore != null) {
              responseHasMore ??= hdrHasMore.toLowerCase() == 'true';
            }
            networkSucceeded = true;
            debugPrint("LOGCAT_DEBUG: [HomeScreen] Fetched ${backendReels.length} shop reels from server (offset=$_reelsOffset, ${latencyMs}ms).");
          }
        } else {
          // Sync latest followed shops before building server-side recommendation query
          final followedNames = _getFollowedShopNamesSet();
          if (followedNames.isNotEmpty) {
            ReelsRecommendationService.instance.syncFollowedShops([
              ...ReelsRecommendationService.instance.followedShops,
              ...followedNames,
            ]);
          }
          final queryParams = ReelsRecommendationService.instance.buildFeedQueryParameters(
            limit: feedPageSize,
            offset: _reelsOffset,
            cursor: loadMore ? _nextFeedCursor : null,
            viewerId: myUid,
            viewerUsername: myShopName,
            viewerEmail: myEmail,
            isRefresh: isRefresh,
          );
          final globalUri = Uri.parse('${ApiConfig.baseUrl}/user/reels').replace(
            queryParameters: queryParams,
          );
          final token = prefs.getString('jwtToken') ?? prefs.getString('auth_token') ?? prefs.getString('jwt_token');
          final headers = <String, String>{
            if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
          };
          debugPrint("LOGCAT_DEBUG: [HomeScreen] GET smart feed request to: $globalUri");
          final globalResponse = await http.get(globalUri, headers: headers).timeout(const Duration(seconds: 10));
          final int latencyMs = DateTime.now().millisecondsSinceEpoch - apiStartMs;
          ReelsRecommendationService.instance.metrics.recordApiLatency(latencyMs);
          FeedVideoManager.isSlowNetwork = latencyMs > 1200;
          debugPrint("LOGCAT_DEBUG: [HomeScreen] API response code: ${globalResponse.statusCode} (${latencyMs}ms)");
          if (globalResponse.statusCode == 200) {
            final decodedBody = jsonDecode(globalResponse.body);
            if (decodedBody is List) {
              backendReels = decodedBody;
            } else if (decodedBody is Map) {
              backendReels = (decodedBody['items'] ?? decodedBody['reels'] ?? []) as List<dynamic>;
              responseNextCursor = decodedBody['nextCursor']?.toString();
              if (decodedBody['hasMore'] is bool) {
                responseHasMore = decodedBody['hasMore'] as bool;
              }
            }
            responseNextCursor ??= globalResponse.headers['x-next-cursor'];
            final hdrHasMore = globalResponse.headers['x-has-more'];
            if (hdrHasMore != null) {
              responseHasMore ??= hdrHasMore.toLowerCase() == 'true';
            }
            if (responseNextCursor == null && backendReels.isNotEmpty && backendReels.first is Map) {
              responseNextCursor = (backendReels.first as Map)['nextCursor']?.toString();
            }
            networkSucceeded = true;
            debugPrint("LOGCAT_DEBUG: [HomeScreen] Fetched ${backendReels.length} smart-ranked reels from server.");
          }
        }
      } catch (err) {
        debugPrint("LOGCAT_DEBUG: [HomeScreen] Connection/Parsing error (offline/timeout): $err");
      }

      // Discard stale responses if another refresh/switch occurred while waiting
      if (!mounted || requestToken != _feedFetchRequestToken) {
        _isFetchingMore = false;
        return;
      }

      // Offline / API error / empty response handling: retain existing feed safely
      if (!networkSucceeded || (backendReels.isEmpty && (_reelsData.isNotEmpty || _homeFeedData.isNotEmpty))) {
        if (networkSucceeded && backendReels.isEmpty) {
          _hasMoreReels = false;
          _loadMoreFailed = false;
          _lastLoadMoreFailAt = null;
          ReelsRecommendationService.instance.updatePaginationCursor(
            nextCursor: '',
            hasMore: false,
          );
        } else if (!networkSucceeded && loadMore) {
          FeedVideoManager.isSlowNetwork = true;
          _lastLoadMoreFailAt = DateTime.now();
          _loadMoreFailed = true;
        }
        if (mounted) {
          setState(() {
            _isLoadingApi = false;
            _isFetchingMore = false;
          });
        }
        return;
      }

      _lastLoadMoreFailAt = null;
      _loadMoreFailed = false;
      _nextFeedCursor = (responseNextCursor != null && responseNextCursor.isNotEmpty)
          ? responseNextCursor
          : null;
      if (responseHasMore != null) {
        _hasMoreReels = responseHasMore;
      } else if (backendReels.length < feedPageSize) {
        _hasMoreReels = false;
      }
      ReelsRecommendationService.instance.updatePaginationCursor(
        nextCursor: _nextFeedCursor ?? '',
        hasMore: _hasMoreReels,
      );

      final sampleJsonData = {
        "response": {
          "feedList": backendReels
        },
        "status": true
      };

      await _parseBaltApiResponse(sampleJsonData, loadMore: loadMore);
      _reelsOffset += backendReels.length;
    } catch (e) {
      debugPrint('Error parsing API feed: $e');
      if (loadMore) {
        _lastLoadMoreFailAt = DateTime.now();
        _loadMoreFailed = true;
      }
    }

    if (mounted && requestToken == _feedFetchRequestToken) {
      final bool waitingForFirstPlayableReel = _reelsData.isEmpty &&
          _homeFeedData.isEmpty &&
          ReelsRecommendationService.instance.pendingRankedReels.isNotEmpty;
      setState(() {
        if (!waitingForFirstPlayableReel) {
          _isLoadingApi = false;
        }
        _isFetchingMore = false;
      });
    }
    if (!loadMore) {
      _fetchFollowingRestaurants();
    }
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
      final rawDeleted = prefs.getStringList('deleted_reel_ids') ?? [];
      final deletedIds = rawDeleted.where((k) => !k.startsWith('http') && !k.startsWith('/') && !k.startsWith('file:') && !k.contains('\\') && !k.contains('/') && !isGenericMediaUrl(k)).toSet();

      bool isDeletedItem(Map<String, dynamic> item) {
        final id = item['id']?.toString().trim();
        if (id != null && id.isNotEmpty && deletedIds.contains(id)) return true;
        final serverId = item['serverId']?.toString().trim();
        if (serverId != null && serverId.isNotEmpty && deletedIds.contains(serverId)) return true;
        final feedItemId = item['feedItemId']?.toString().trim();
        if (feedItemId != null && feedItemId.isNotEmpty && deletedIds.contains(feedItemId)) return true;
        return false;
      }

      final List<Map<String, dynamic>> apiItems = [];
      for (final item in rawFeed) {
        final itemId = item['id']?.toString().trim();
        final videoUrl = item['videoUrl'] ?? item['dealVideo'] ?? item['mediaUrl'];
        final imageUrl = item['imageUrl'] ?? item['productImage'] ?? item['dealImage'];

        if (itemId != null && itemId.isNotEmpty && deletedIds.contains(itemId)) continue;

        final rawType = (item['type'] ?? item['productType'] ?? 'REEL').toString().toUpperCase();
        final rawVideo = (videoUrl ?? '').toString().trim();
        final bool hasValidVideo = rawVideo.isNotEmpty && (rawVideo.startsWith('http') || (item['isLocal'] == true && File(rawVideo).existsSync()));
        final isPost = rawType == 'POST' || rawType == 'POSE' || rawType == 'PHOTO';
        final isLocallyLiked = itemId != null && prefs.getBool('liked_reel_$itemId') == true;

        final audioUrl = item['audioUrl'] ?? item['audioPath'] ?? item['audio'] ?? item['musicUrl'];
        final audioPath = item['audioPath'] ?? item['audioUrl'] ?? item['audio'] ?? item['musicUrl'];
        final audioClips = item['audioClips'];
        final musicName = item['musicName'] ?? item['audioTitle'];
        final localImagePath = item['localImagePath'];
        final bool hasAudio = (audioUrl != null && audioUrl.toString().trim().isNotEmpty) ||
            (audioPath != null && audioPath.toString().trim().isNotEmpty) ||
            (audioClips != null && audioClips.isNotEmpty);

        final String? effectiveMusicName = isPost
            ? (hasAudio ? (musicName ?? 'Original Audio') : null)
            : (musicName ?? (hasAudio ? 'Original Audio' : 'Original Sound - ${item['userName'] ?? item['username'] ?? 'Balt'}'));

        apiItems.add({
          'id': itemId,
          'type': isPost ? 'POST' : 'REEL',
          'videoUrl': isPost
              ? null
              : optimizeMediaUrlForCdn(
                  (videoUrl ?? 'https://vjs.zencdn.net/v/oceans.mp4').toString(),
                  isVideo: true,
                ),
          'imageUrl': optimizeMediaUrlForCdn(
            (imageUrl ?? 'https://res.cloudinary.com/ddpoints/f_auto,q_auto,w_200/product/8e84d22af5a169fc.png').toString(),
            isVideo: false,
          ),
          'thumbnailUrl': optimizeMediaUrlForCdn(
            (item['thumbnailUrl'] ?? imageUrl ?? '').toString(),
            isVideo: false,
          ),
          'nextCursor': item['nextCursor'],
          'localImagePath': localImagePath,
          'localVideoPath': item['localVideoPath'],
          'username': item['userName'] ?? item['username'] ?? item['productAgentName'] ?? 'balt.user',
          'userName': item['userName'] ?? item['username'] ?? item['productAgentName'] ?? 'balt.user',
          'email': item['email'] ?? item['userEmail'] ?? '',
          'userEmail': item['userEmail'] ?? item['email'] ?? '',
          'productAgentName': item['productAgentName'] ?? item['username'] ?? item['userName'] ?? '',
          'uid': item['uid'] ?? item['userId'] ?? item['user_id'] ?? '',
          'userId': item['userId'] ?? item['user_id'] ?? item['uid'] ?? '',
          'caption': item['caption'] ?? item['productName'] ?? '',
          'musicName': effectiveMusicName,
          'audioUrl': audioUrl,
          'audioPath': audioPath,
          'audioClips': audioClips,
          'textClips': item['textClips'],
          'videoClips': item['videoClips'],
          'stickers': item['stickers'],
          'filterName': item['filterName'],
          'isMuted': item['isMuted'] == true,
          'videoVolume': item['videoVolume'],
          'musicVolume': item['musicVolume'],
          'imageDurationMs': item['imageDurationMs'],
          'isFinalComposited': item['isFinalComposited'],
          'hasBurnedInText': item['hasBurnedInText'],
          'trimStartMs': item['trimStartMs'],
          'trimEndMs': item['trimEndMs'],
          'likes': item['likesCount'] ?? item['likes'] ?? '0',
          'comments': item['commentsCount'] ?? item['comments'] ?? '0',
          'shares': item['sharesCount'] ?? item['shares'] ?? '0',
          'views': item['viewsCount'] ?? item['views'] ?? '0',
          'swipes': item['swipesCount'] ?? item['swipes_count'] ?? item['swipes'] ?? '0',
          'swipeCount': int.tryParse((item['swipesCount'] ?? item['swipes_count'] ?? item['swipes'] ?? '0').toString()) ?? 0,
          'isLiked': item['isLiked'] == true || item['productFavourite'] == 1 || isLocallyLiked,
          'userPhoto': item['userPhoto'] ?? item['productAgentImage'],
          'location': item['location'],
          'dealTitle': item['dealTitle'],
          'dealDescription': item['dealDescription'],
          'dealPrice': item['dealPrice'],
          'dealExpiry': item['dealExpiry'],
          'buyProduct': item['buyProduct'],
          'getProduct': item['getProduct'],
          'comments_disabled': item['comments_disabled'] == true || item['comments_disabled'] == 1 || item['comments_disabled'] == '1' || item['comments_disabled'] == 'true',
          'likes_disabled': item['likes_disabled'] == true || item['likes_disabled'] == 1 || item['likes_disabled'] == '1' || item['likes_disabled'] == 'true',
          'shares_disabled': item['shares_disabled'] == true || item['shares_disabled'] == 1 || item['shares_disabled'] == '1' || item['shares_disabled'] == 'true',
          'createdAt': item['created_at'] ?? item['createdAt'] ?? item['timestamp'] ?? item['time'],
          'created_at': item['created_at'] ?? item['createdAt'] ?? item['timestamp'] ?? item['time'],
          'category': item['category'] ?? item['dealCategory'],
          'shopLocation': item['shopLocation'] ?? item['location'],
          'shopLatitude': item['shopLatitude'] ?? item['latitude'],
          'shopLongitude': item['shopLongitude'] ?? item['longitude'],
          'status': item['status'],
          'shopStatus': item['shopStatus'] ?? item['userStatus'],
          'isPublished': item['isPublished'],
          'adminPublished': item['adminPublished'],
          'shopPublished': item['shopPublished'],
          'recommendationTier': item['recommendationTier'],
          'recommendationCategory': item['recommendationCategory'],
          'recommendationScore': item['recommendationScore'],
          'distanceKm': item['distanceKm'],
          'isFollowedShop': item['isFollowedShop'],
          'isNearbyShop': item['isNearbyShop'],
          'isNewShop': item['isNewShop'],
        });
        SwipeTrackerService.syncServerItemSwipe(apiItems.last);
      }

      final localReelsStrings = prefs.getStringList('local_shared_reels') ?? [];
      final List<Map<String, dynamic>> localReels = [];
      final Set<String> seenLocalIds = {};
      for (final str in localReelsStrings) {
        try {
          final map = Map<String, dynamic>.from(jsonDecode(str));
          final idStr = map['id']?.toString();
          if (!isDeletedItem(map)) {
            if (idStr != null) seenLocalIds.add(idStr);
            localReels.add(map);
          }
        } catch (_) {}
      }

      // Sync local editing metadata (textClips, videoClips, stickers, interaction settings) into apiItems if backend didn't return them
      for (final a in apiItems) {
        for (final l in localReels) {
          if (_isSamePost(l, a)) {
            if (a['textClips'] == null && l['textClips'] != null) a['textClips'] = l['textClips'];
            if (a['videoClips'] == null && l['videoClips'] != null) a['videoClips'] = l['videoClips'];
            if (a['stickers'] == null && l['stickers'] != null) a['stickers'] = l['stickers'];
            if (a['localVideoPath'] == null && l['localVideoPath'] != null) a['localVideoPath'] = l['localVideoPath'];
            if (a['localImagePath'] == null && l['localImagePath'] != null) a['localImagePath'] = l['localImagePath'];
            if (l['isLocal'] == true) {
              if (l['comments_disabled'] != null) a['comments_disabled'] = l['comments_disabled'];
              if (l['likes_disabled'] != null) a['likes_disabled'] = l['likes_disabled'];
              if (l['shares_disabled'] != null) a['shares_disabled'] = l['shares_disabled'];
            }
            break;
          }
        }
      }

      if (apiItems.isNotEmpty) {
        // Check which incoming reels already have a verified cached video on disk
        for (final item in apiItems) {
          await ReelsCacheManager.checkCachedReelReady(item);
        }
      }

      List<Map<String, dynamic>> pendingBackgroundReels = <Map<String, dynamic>>[];

      if (apiItems.isNotEmpty || localReels.isNotEmpty) {
        setState(() {
          final roleLower = (_userRole.isNotEmpty ? _userRole : (prefs.getString('userRole') ?? 'shopowner')).trim().toLowerCase();
          final isShop = roleLower == 'shopowner' || roleLower == 'shop' || roleLower == 'vendor';
          final myShopName = _profileName.isNotEmpty
              ? _profileName
              : (prefs.getString('userName') ?? prefs.getString('username') ?? prefs.getString('userEmail')?.split('@').first ?? '');
          final myShopEmail = _profileEmail.isNotEmpty
              ? _profileEmail
              : (prefs.getString('userEmail') ?? '');

          bool matchesShop(Map<String, dynamic> item) {
            if (item['isLocal'] == true) {
              final lName = (item['username'] ?? item['userName'] ?? '').toString().trim().toLowerCase();
              if (lName.isNotEmpty && myShopName.isNotEmpty && lName != myShopName.toLowerCase()) {
                return false;
              }
              return true;
            }
            final uname = (item['username'] ?? item['userName'] ?? item['productAgentName'] ?? '').toString().trim().toLowerCase();
            final uemail = (item['email'] ?? item['userEmail'] ?? '').toString().trim().toLowerCase();
            final uagent = (item['productAgentName'] ?? '').toString().trim().toLowerCase();
            final uid = (item['uid'] ?? item['userId'] ?? item['user_id'] ?? '').toString().trim().toLowerCase();
            final myUid = (FirebaseAuth.instance.currentUser?.uid ?? prefs.getString('auth_token') ?? '').trim().toLowerCase();

            if (myShopName.isEmpty && myShopEmail.isEmpty) return false;

            final nameMatch = myShopName.isNotEmpty && (
                uname == myShopName.toLowerCase() ||
                uagent == myShopName.toLowerCase() ||
                uname.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '') == myShopName.toLowerCase().replaceAll(RegExp(r'[^a-zA-Z0-9]'), '')
            );
            final emailMatch = myShopEmail.isNotEmpty && (
                uemail == myShopEmail.toLowerCase() ||
                uname == myShopEmail.split('@').first.toLowerCase()
            );
            final uidMatch = uid.isNotEmpty && myUid.isNotEmpty && (uid == myUid);

            return nameMatch || emailMatch || uidMatch;
          }

          if (loadMore) {
            final Set<String> existingIds = {
              ..._reelsData.map((e) => e['id']?.toString() ?? ''),
              ..._homeFeedData.map((e) => e['id']?.toString() ?? ''),
            };
            final List<Map<String, dynamic>> newReelsBatch = [];
            for (final item in apiItems) {
              if (isShop && !matchesShop(item)) continue;
              final id = item['id']?.toString();
              if (id != null && !existingIds.contains(id)) {
                existingIds.add(id);
                newReelsBatch.add(item);
              } else {
                final existing = _homeFeedData.firstWhere((e) => _isSamePost(e, item), orElse: () => {});
                if (existing.isNotEmpty) {
                  existing['likes'] = item['likes'] ?? existing['likes'];
                  existing['comments'] = item['comments'] ?? existing['comments'];
                  existing['views'] = item['views'] ?? existing['views'];
                  existing['shares'] = item['shares'] ?? existing['shares'];
                  existing['swipes'] = item['swipes'] ?? existing['swipes'];
                  if (item['comments_disabled'] != null) existing['comments_disabled'] = item['comments_disabled'];
                  if (item['likes_disabled'] != null) existing['likes_disabled'] = item['likes_disabled'];
                  if (item['shares_disabled'] != null) existing['shares_disabled'] = item['shares_disabled'];
                  if (item['isLiked'] == true) existing['isLiked'] = true;
                }
              }
            }
            if (newReelsBatch.isNotEmpty) {
              if (isShop) {
                _reelsData.addAll(newReelsBatch);
                _homeFeedData.addAll(newReelsBatch);
              } else {
                final partitionedBatch = ReelsRecommendationService.instance
                    .partitionRankedReelsByReadiness(
                  newReelsBatch,
                  extraFollowedShops: _getFollowedShopNamesSet(),
                  deletedIds: deletedIds,
                  suspendedShopNames: _getSuspendedShopNamesSet(),
                  excludeExpiredDealReels: true,
                );
                final readyBatch = partitionedBatch['ready']!;
                pendingBackgroundReels = partitionedBatch['pending']!;
                if (readyBatch.isNotEmpty) {
                  _reelsData.addAll(readyBatch);
                  _homeFeedData.addAll(readyBatch);
                }
              }
            }
          } else {
            final List<Map<String, dynamic>> activeLocalUploads = [];
            final List<Map<String, dynamic>> publishedList = [];

            // 1. Sync localReels with API items (clear isLocal if already on server, update likes & comments)
            bool localReelsChanged = false;
            for (final l in localReels) {
              final matchingApi = apiItems.firstWhere(
                (a) => _isSamePost(a, l),
                orElse: () => {},
              );
              if (matchingApi.isNotEmpty) {
                l['isLocal'] = false;
                if (matchingApi['id'] != null) l['serverId'] = matchingApi['id'].toString();
                l['likes'] = matchingApi['likes'] ?? l['likes'] ?? '0';
                l['comments'] = matchingApi['comments'] ?? l['comments'] ?? '0';
                l['views'] = matchingApi['views'] ?? l['views'] ?? '0';
                l['shares'] = matchingApi['shares'] ?? l['shares'] ?? '0';
                l['swipes'] = matchingApi['swipes'] ?? l['swipes'] ?? '0';
                if (matchingApi['comments_disabled'] != null) l['comments_disabled'] = matchingApi['comments_disabled'];
                if (matchingApi['likes_disabled'] != null) l['likes_disabled'] = matchingApi['likes_disabled'];
                if (matchingApi['shares_disabled'] != null) l['shares_disabled'] = matchingApi['shares_disabled'];
                if (matchingApi['isLiked'] == true) l['isLiked'] = true;
                localReelsChanged = true;
              }
            }
            if (localReelsChanged) {
              prefs.setStringList('local_shared_reels', localReels.map((e) => jsonEncode(_cleanItemForJson(e))).toList());
            }

            bool isPendingLocalUpload(Map<dynamic, dynamic> m) {
              if (m['isLocal'] != true) return false;
              final sid = (m['serverId'] ?? '').toString().trim();
              final id = (m['id'] ?? '').toString().trim();
              if (RegExp(r'^\d+$').hasMatch(sid) || RegExp(r'^\d+$').hasMatch(id)) return false;
              final vid = (m['videoUrl'] ?? '').toString().trim();
              if (vid.startsWith('http://') || vid.startsWith('https://')) return false;
              return true;
            }

            // 2. Gather ONLY genuinely pending in-flight local uploads (NEVER resurrect unpublished/deleted server items)
            for (final cur in _homeFeedData) {
              if (isPendingLocalUpload(cur) && !apiItems.any((a) => _isSamePost(a, cur))) {
                if (!isShop || matchesShop(cur)) {
                  if (!activeLocalUploads.any((r) => _isSamePost(r, cur))) {
                    activeLocalUploads.add(cur);
                  }
                }
              }
            }
            final List<Map<String, dynamic>> survivingLocalReels = [];
            bool prunedStaleLocal = false;
            for (final l in localReels) {
              final bool onServer = apiItems.any((a) => _isSamePost(a, l));
              final bool isPending = isPendingLocalUpload(l);
              if (apiItems.isNotEmpty && (!isShop || matchesShop(l)) && !onServer && !isPending) {
                prunedStaleLocal = true;
                continue;
              }
              survivingLocalReels.add(l);
              if (!isShop || matchesShop(l)) {
                if (isPending && !onServer) {
                  if (!activeLocalUploads.any((r) => _isSamePost(r, l))) {
                    activeLocalUploads.add(l);
                  }
                }
              }
            }
            if (prunedStaleLocal) {
              prefs.setStringList(
                'local_shared_reels',
                survivingLocalReels.map((e) => jsonEncode(_cleanItemForJson(e))).toList(),
              );
            }

            // 3. Merge API items into published list (taking real-time server engagement stats)
            for (final a in apiItems) {
              if (isShop && !matchesShop(a)) continue;
              final idx = publishedList.indexWhere((r) => _isSamePost(r, a));
              if (idx == -1) {
                publishedList.add(a);
              } else {
                final localItem = publishedList[idx];
                if (a['id'] != null) {
                  localItem['serverId'] = a['id'].toString();
                  localItem['id'] = a['id'].toString();
                }
                if (a['videoUrl'] != null && a['videoUrl'].toString().startsWith('http')) {
                  localItem['videoUrl'] = a['videoUrl'];
                }
                if (a['imageUrl'] != null && a['imageUrl'].toString().startsWith('http')) {
                  localItem['imageUrl'] = a['imageUrl'];
                }
                localItem['likes'] = a['likes'] ?? localItem['likes'] ?? '0';
                localItem['views'] = a['views'] ?? localItem['views'] ?? '0';
                localItem['comments'] = a['comments'] ?? localItem['comments'] ?? '0';
                localItem['shares'] = a['shares'] ?? localItem['shares'] ?? '0';
                localItem['swipes'] = a['swipes'] ?? localItem['swipes'] ?? '0';
                if (a['comments_disabled'] != null) localItem['comments_disabled'] = a['comments_disabled'];
                if (a['likes_disabled'] != null) localItem['likes_disabled'] = a['likes_disabled'];
                if (a['shares_disabled'] != null) localItem['shares_disabled'] = a['shares_disabled'];
                if (a['isLiked'] == true) localItem['isLiked'] = true;
                localItem['isLocal'] = false;
                if (a['textClips'] != null && (a['textClips'] as List).isNotEmpty) {
                  localItem['textClips'] = a['textClips'];
                } else if (localItem['textClips'] != null) {
                  a['textClips'] = localItem['textClips'];
                }
                if (a['videoClips'] != null && (a['videoClips'] as List).isNotEmpty) {
                  localItem['videoClips'] = a['videoClips'];
                } else if (localItem['videoClips'] != null) {
                  a['videoClips'] = localItem['videoClips'];
                }
              }
            }

            // 4. For shop owners, sort published items by newest ID / createdAt descending.
            // For regular users, preserve server ranking before client-side personalized ranking.
            if (isShop) {
              publishedList.sort((a, b) {
                final idA = int.tryParse(a['id']?.toString() ?? a['serverId']?.toString() ?? '0') ?? 0;
                final idB = int.tryParse(b['id']?.toString() ?? b['serverId']?.toString() ?? '0') ?? 0;
                if (idA != 0 && idB != 0) return idB.compareTo(idA);
                final timeA = (a['createdAt'] ?? a['created_at'] ?? '').toString();
                final timeB = (b['createdAt'] ?? b['created_at'] ?? '').toString();
                return timeB.compareTo(timeA);
              });
            }

            // 5. Combine active local uploads (at top) followed by published items
            final List<Map<String, dynamic>> mergedReels = [
              ...activeLocalUploads,
              ...publishedList.where((p) => !activeLocalUploads.any((a) => _isSamePost(a, p))),
            ];

            if (isShop) {
              mergedReels.retainWhere((item) => matchesShop(item));
            }

            final candidateReels = List<Map<String, dynamic>>.from(mergedReels);
            List<Map<String, dynamic>> readyRankedReels;
            if (isShop) {
              readyRankedReels = candidateReels;
            } else {
              final partitioned = ReelsRecommendationService.instance
                  .partitionRankedReelsByReadiness(
                candidateReels
                    .where((p) => !activeLocalUploads.any((a) => _isSamePost(a, p)))
                    .toList(),
                extraFollowedShops: _getFollowedShopNamesSet(),
                deletedIds: deletedIds,
                suspendedShopNames: _getSuspendedShopNamesSet(),
                excludeExpiredDealReels: true,
              );
              readyRankedReels = [
                ...activeLocalUploads,
                ...partitioned['ready']!,
              ];
              pendingBackgroundReels = partitioned['pending']!;
            }

            if (isShop) {
              // Replace cleanly with the fresh 10-item page 1 while updating matching
              // existing map instances in-place to avoid unnecessary widget resets.
              List<Map<String, dynamic>> buildFreshShopPage(List<Map<String, dynamic>> existing) {
                final existingById = <String, Map<String, dynamic>>{};
                for (final e in existing) {
                  final id = (e['id'] ?? e['serverId'] ?? '').toString().trim();
                  if (id.isNotEmpty) existingById[id] = e;
                }
                final fresh = <Map<String, dynamic>>[];
                final seen = <String>{};
                for (final item in readyRankedReels) {
                  final id = (item['id'] ?? item['serverId'] ?? '').toString().trim();
                  if (id.isNotEmpty) {
                    if (seen.contains(id)) continue;
                    seen.add(id);
                    if (existingById.containsKey(id)) {
                      final existingMap = existingById[id]!;
                      existingMap.addAll(item);
                      fresh.add(existingMap);
                      continue;
                    }
                  }
                  fresh.add(item);
                }
                return fresh;
              }

              final freshReels = buildFreshShopPage(_reelsData);
              final freshHome = buildFreshShopPage(_homeFeedData);
              _reelsData
                ..clear()
                ..addAll(freshReels);
              _homeFeedData
                ..clear()
                ..addAll(freshHome);
            } else {
              // Merge ready ranked results with existing results without duplicate IDs or unnecessary playback resets
              final String? activeReelId = (_activeNavIndex == 1 &&
                      _focusedReelIndex >= 0 &&
                      _focusedReelIndex < _reelsData.length)
                  ? (_reelsData[_focusedReelIndex]['id'] ?? _reelsData[_focusedReelIndex]['serverId'])?.toString()
                  : null;

              final mergedReelsFeed = ReelsRecommendationService.instance.mergeAndDeduplicateFeeds(
                existingFeed: _reelsData,
                incomingReels: readyRankedReels,
                activePlayingReelId: activeReelId,
                isLoadMore: false,
              );
              final mergedHomeFeed = ReelsRecommendationService.instance.mergeAndDeduplicateFeeds(
                existingFeed: _homeFeedData,
                incomingReels: readyRankedReels,
                isLoadMore: false,
              );

              _reelsData
                ..clear()
                ..addAll(mergedReelsFeed);
              _homeFeedData
                ..clear()
                ..addAll(mergedHomeFeed);
            }
          }
        });

        // Only speculatively preload adjacent videos when actually viewing the Reels tab
        // and not on a slow network, avoiding decoder/bandwidth contention on Home scroll.
        if (_reelsData.isNotEmpty && _activeNavIndex == 1 && !FeedVideoManager.isSlowNetwork) {
          unawaited(FeedVideoManager.preloadAdjacentReels(_reelsData, _focusedReelIndex));
        }

        if (pendingBackgroundReels.isNotEmpty && !FeedVideoManager.isSlowNetwork) {
          unawaited(
            _preparePendingReelsInBackground(
              _feedFetchRequestToken,
              pendingBackgroundReels,
            ),
          );
        }

        // Save first-page snapshot to SharedPreferences without blocking scroll pagination
        if (!loadMore) {
          try {
            final userScope = ReelsRecommendationService.instance.activeUserKey;
            final int snapshotLimit = _isShopUser() ? 10 : 30;
            final cleanReels = jsonEncode(_reelsData.take(snapshotLimit).map((e) => _cleanItemForJson(e)).toList());
            final cleanHomeFeed = jsonEncode(_homeFeedData.take(snapshotLimit).map((e) => _cleanItemForJson(e)).toList());
            final nowMs = DateTime.now().millisecondsSinceEpoch;
            prefs.setString('cached_reels_json_$userScope', cleanReels);
            prefs.setString('cached_home_feed_json_$userScope', cleanHomeFeed);
            prefs.setInt('cached_feed_ts_$userScope', nowMs);
            prefs.setString('cached_reels_json', cleanReels);
            prefs.setString('cached_home_feed_json', cleanHomeFeed);
          } catch (e) {
            debugPrint("Error saving reels cache: $e");
          }
        }
      }
      // Note: If no new content is available (apiItems is empty), we retain the existing feed!
    }
  }

  /// Downloads, caches, and verifies higher-ranked pending reels in the
  /// background in rank order, inserting each ready reel into the feed at its
  /// appropriate rank position without interrupting the currently playing reel.
  Future<void> _preparePendingReelsInBackground(
    int requestToken, [
    List<Map<String, dynamic>>? pendingItems,
  ]) async {
    final service = ReelsRecommendationService.instance;
    final queue = List<Map<String, dynamic>>.from(
      pendingItems ?? service.pendingRankedReels,
    );
    if (queue.isEmpty) return;

    queue.sort((a, b) {
      final rA = (a['rankOrder'] as num?)?.toInt() ?? 999999;
      final rB = (b['rankOrder'] as num?)?.toInt() ?? 999999;
      return rA.compareTo(rB);
    });

    final prefs = await SharedPreferences.getInstance();
    final rawDeleted = prefs.getStringList('deleted_reel_ids') ?? [];
    final deletedIds = rawDeleted
        .where(
          (k) =>
              !k.startsWith('http') &&
              !k.startsWith('/') &&
              !k.startsWith('file:') &&
              !k.contains('\\') &&
              !k.contains('/') &&
              !isGenericMediaUrl(k),
        )
        .toSet();

    for (final item in queue) {
      if (!mounted || requestToken != _feedFetchRequestToken) return;

      final protectedIds = <String>{
        for (final r in _reelsData.take(4))
          if ((r['id'] ?? r['serverId']) != null)
            (r['id'] ?? r['serverId']).toString().trim(),
        if (_focusedReelIndex >= 0 && _focusedReelIndex < _reelsData.length)
          (_reelsData[_focusedReelIndex]['id'] ??
                  _reelsData[_focusedReelIndex]['serverId'] ??
                  '')
              .toString()
              .trim(),
      }..removeWhere((s) => s.isEmpty);

      final bool isReady = await ReelsCacheManager.downloadAndVerifyReel(
        item,
        protectedReelIds: protectedIds,
      );
      if (!mounted || requestToken != _feedFetchRequestToken) return;
      if (!isReady) continue;

      final int activeReelsIdx = _reelsData.isEmpty
          ? 0
          : _focusedReelIndex.clamp(0, _reelsData.length - 1);
      final String? activeReelId = _reelsData.isNotEmpty
          ? (_reelsData[activeReelsIdx]['id'] ??
                  _reelsData[activeReelsIdx]['serverId'])
              ?.toString()
          : null;

      int activeHomeIdx = 0;
      final activeKey = FeedVideoManager.activeVideoKey;
      if (activeKey != null && activeKey.isNotEmpty && _homeFeedData.isNotEmpty) {
        final foundIdx = _homeFeedData.indexWhere(
          (r) =>
              r['videoUrl']?.toString() == activeKey ||
              r['localVideoPath']?.toString() == activeKey,
        );
        if (foundIdx >= 0) {
          activeHomeIdx = foundIdx;
        }
      }

      final updatedReels = service.insertReadyReelIntoFeed(
        currentFeed: _reelsData,
        readyReel: item,
        activePlayingIndex: activeReelsIdx,
        activePlayingReelId: activeReelId,
        deletedIds: deletedIds,
        suspendedShopNames: _getSuspendedShopNamesSet(),
      );
      final updatedHome = service.insertReadyReelIntoFeed(
        currentFeed: _homeFeedData,
        readyReel: item,
        activePlayingIndex: activeHomeIdx,
        deletedIds: deletedIds,
        suspendedShopNames: _getSuspendedShopNamesSet(),
      );

      if (!mounted || requestToken != _feedFetchRequestToken) return;
      setState(() {
        _reelsData
          ..clear()
          ..addAll(updatedReels);
        _homeFeedData
          ..clear()
          ..addAll(updatedHome);
        _isLoadingApi = false;
      });

      if (_reelsData.isNotEmpty) {
        unawaited(
          FeedVideoManager.preloadAdjacentReels(_reelsData, _focusedReelIndex),
        );
      }

      try {
        final userScope = service.activeUserKey;
        final cleanReels = jsonEncode(
          _reelsData.take(100).map((e) => _cleanItemForJson(e)).toList(),
        );
        final cleanHomeFeed = jsonEncode(
          _homeFeedData.take(100).map((e) => _cleanItemForJson(e)).toList(),
        );
        prefs.setString('cached_reels_json_$userScope', cleanReels);
        prefs.setString('cached_home_feed_json_$userScope', cleanHomeFeed);
        prefs.setString('cached_reels_json', cleanReels);
        prefs.setString('cached_home_feed_json', cleanHomeFeed);
      } catch (_) {}
    }

    if (mounted && requestToken == _feedFetchRequestToken && _isLoadingApi) {
      setState(() {
        _isLoadingApi = false;
      });
    }
  }

  void _showNotificationsModal() {
    final username = _profileName.isNotEmpty ? _profileName : 'balt.user';
    debugPrint("LOGCAT_DEBUG: [_showNotificationsModal] Opening NotificationScreen with currentUsername='$username'");
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => NotificationScreen(
          currentUsername: username,
          currentUserPhoto: _profilePhotoUrl,
          homeFeedData: _homeFeedData,
        ),
      ),
    ).then((_) {
      _refreshNotificationCount();
    });
  }

  Future<void> _refreshNotificationCount() async {
    final username = _profileName.isNotEmpty ? _profileName : 'balt.user';
    debugPrint("LOGCAT_DEBUG: [_refreshNotificationCount] Checking unread for username='$username'");
    final count = await NotificationStorage.getUnreadCount(username);
    debugPrint("LOGCAT_DEBUG: [_refreshNotificationCount] Unread count=$count");
    if (mounted) {
      setState(() {
        _unreadNotificationCount = count;
      });
    }
  }

  bool _isShopUser() {
    return true;
  }

  bool _matchesCurrentShop(Map<String, dynamic> item) {
    final myName = _profileName.trim().toLowerCase();
    final myEmail = _profileEmail.trim().toLowerCase();

    if (myName.isEmpty && myEmail.isEmpty) return false;

    final itemUsername = (item['username'] ?? item['userName'] ?? item['productAgentName'] ?? item['name'] ?? '').toString().trim().toLowerCase();
    final itemEmail = (item['email'] ?? item['userEmail'] ?? '').toString().trim().toLowerCase();
    final itemAgent = (item['productAgentName'] ?? '').toString().trim().toLowerCase();

    if (item['isLocal'] == true) {
      if (itemUsername.isNotEmpty && myName.isNotEmpty && itemUsername != myName) {
        return false;
      }
      if (itemEmail.isNotEmpty && myEmail.isNotEmpty && itemEmail != myEmail) {
        return false;
      }
      return true;
    }

    if (myName.isNotEmpty) {
      if (itemUsername == myName || itemAgent == myName) return true;
      final cleanItem = itemUsername.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '');
      final cleanMy = myName.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '');
      if (cleanItem.isNotEmpty && cleanMy.isNotEmpty && cleanItem == cleanMy) return true;
    }

    if (myEmail.isNotEmpty) {
      if (itemEmail == myEmail) return true;
      final emailPrefix = myEmail.split('@').first;
      if (emailPrefix.isNotEmpty && (itemUsername == emailPrefix || itemEmail.startsWith(emailPrefix))) return true;
    }

    return false;
  }

  Widget _buildHomeFeedTab() {
    final effectiveFeed = _isShopUser()
        ? _homeFeedData.where((post) => _matchesCurrentShop(post)).toList()
        : _homeFeedData;

    return SafeArea(
      child: RefreshIndicator(
        onRefresh: () async {
          if (_showInlineDeals) {
            await Future.wait([
              _inlineDealsController.loadDeals(),
              if (_inlineDealsController.selectedTab == 'all')
                _fetchFeedFromApi(loadMore: false, isRefresh: true),
            ]);
          } else {
            if (mounted) {
              setState(() {
                _isRefreshingHomeFeed = true;
              });
            }
            try {
              await _fetchFeedFromApi(loadMore: false, isRefresh: true);
            } finally {
              if (mounted) {
                setState(() {
                  _isRefreshingHomeFeed = false;
                });
              }
            }
          }
        },
        child: NotificationListener<ScrollNotification>(
          onNotification: (ScrollNotification notification) {
            if (notification.metrics.axis != Axis.vertical) {
              return false;
            }
            if (notification is ScrollStartNotification || notification is ScrollUpdateNotification) {
              FeedVideoManager.setHomeScrolling(true);
            } else if (notification is ScrollEndNotification) {
              FeedVideoManager.setHomeScrolling(false);
            }
            if (!_isFetchingMore &&
                _hasMoreReels &&
                notification.metrics.maxScrollExtent > 0 &&
                notification.metrics.pixels >=
                    notification.metrics.maxScrollExtent - 350) {
              _fetchFeedFromApi(loadMore: true);
            }
            return false;
          },
          child: ListenableBuilder(
            listenable: _inlineDealsController,
            builder: (context, _) {
              final visibleDeals = _inlineDealsController.visibleDeals;
              final showReelsBelowDeals = _showInlineDeals &&
                  !_inlineDealsController.isLoading &&
                  _inlineDealsController.selectedTab == 'all' &&
                  effectiveFeed.isNotEmpty;

              return CustomScrollView(
                key: const PageStorageKey<String>('home_feed_scroll_key'),
                controller: _homeFeedScrollController,
                cacheExtent: 250,
                physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                slivers: [
                  // 1. Header Row (My Deals Pill, IG Sync & Modern Notification Button)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16.0, 6.0, 16.0, 8.0),
                      child: Row(
                        children: [
                          Expanded(
                            child: Builder(
                              builder: (_) {
                                final rawShopName = _profileName.trim();
                                final displayShopName = rawShopName.length > 15
                                    ? '${rawShopName.substring(0, 15).trimRight()}...'
                                    : rawShopName;
                                return Text(
                                  displayShopName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Color(0xFF111827),
                                    fontSize: 19,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.3,
                                  ),
                                );
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          if (_userRole != 'shopowner')
                            GestureDetector(
                              onTap: () {
                                setState(() {
                                  _showInlineDeals = !_showInlineDeals;
                                });
                                if (_showInlineDeals) {
                                  _inlineDealsController.ensureLoaded();
                                }
                              },
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 180),
                                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                                margin: const EdgeInsets.only(right: 10),
                                decoration: BoxDecoration(
                                  color: _showInlineDeals ? const Color(0xFFEF0028) : const Color(0xFFFFF0F2),
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(
                                    color: _showInlineDeals
                                        ? const Color(0xFFEF0028)
                                        : const Color(0xFFEF0028).withValues(alpha: 0.35),
                                    width: 1.2,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.local_offer_rounded,
                                      color: _showInlineDeals ? Colors.white : const Color(0xFFEF0028),
                                      size: 16,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      'My Deals',
                                      style: TextStyle(
                                        color: _showInlineDeals ? Colors.white : const Color(0xFFEF0028),
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    if (_showInlineDeals) ...[
                                      const SizedBox(width: 4),
                                      const Icon(Icons.close_rounded, color: Colors.white, size: 14),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          // Instagram Sync quick pill (Shop Admin)
                          ValueListenableBuilder<int>(
                            valueListenable: InstagramSyncService.instance.pendingCountNotifier,
                            builder: (context, igPendingCount, _) {
                              return GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () {
                                  showDialog<void>(
                                    context: context,
                                    builder: (ctx) => AlertDialog(
                                      backgroundColor: Colors.white,
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                                      contentPadding: const EdgeInsets.fromLTRB(24, 24, 24, 18),
                                      content: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Container(
                                            width: 56,
                                            height: 56,
                                            decoration: const BoxDecoration(
                                              shape: BoxShape.circle,
                                              gradient: LinearGradient(
                                                colors: [Color(0xFF833AB4), Color(0xFFFD1D1D), Color(0xFFFCB045)],
                                              ),
                                            ),
                                            child: const Icon(Icons.camera_alt_rounded, color: Colors.white, size: 28),
                                          ),
                                          const SizedBox(height: 16),
                                          const Text(
                                            'Instagram Sync — Coming Soon',
                                            textAlign: TextAlign.center,
                                            style: TextStyle(
                                              color: Color(0xFF0F172A),
                                              fontSize: 18,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                          const SizedBox(height: 8),
                                          const Text(
                                            'Instagram Sync will be released in the next version. Stay tuned!',
                                            textAlign: TextAlign.center,
                                            style: TextStyle(
                                              color: Color(0xFF475569),
                                              fontSize: 14,
                                              height: 1.4,
                                            ),
                                          ),
                                          const SizedBox(height: 20),
                                          SizedBox(
                                            width: double.infinity,
                                            height: 44,
                                            child: ElevatedButton(
                                              onPressed: () => Navigator.of(ctx).pop(),
                                              style: ElevatedButton.styleFrom(
                                                backgroundColor: const Color(0xFF0F172A),
                                                foregroundColor: Colors.white,
                                                elevation: 0,
                                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                              ),
                                              child: const Text('OK', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                                child: Container(
                                  margin: const EdgeInsets.only(right: 10),
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                  decoration: BoxDecoration(
                                    gradient: const LinearGradient(
                                      colors: [Color(0xFF833AB4), Color(0xFFFD1D1D), Color(0xFFFCB045)],
                                    ),
                                    borderRadius: BorderRadius.circular(18),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Icons.camera_alt_rounded, color: Colors.white, size: 15),
                                      const SizedBox(width: 5),
                                      Text(
                                        igPendingCount > 0 ? 'IG ($igPendingCount)' : 'IG Sync',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                          // Clean gray rounded outline notification bell (no background)
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: _showNotificationsModal,
                            child: Padding(
                              padding: const EdgeInsets.all(6),
                              child: Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  SvgPicture.string(
                                    '''
<svg viewBox="0 0 24 24" fill="none" stroke="#6B7280" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round">
  <path d="M10 4.2a2 2 0 0 1 4 0"/>
  <path d="M18 10a6 6 0 0 0-12 0c0 4.5-1.7 6.3-2.5 7.1A1 1 0 0 0 4.2 18.8h15.6a1 1 0 0 0 .7-1.7C19.7 16.3 18 14.5 18 10Z"/>
  <path d="M9.5 18.8a2.5 2.5 0 0 0 5 0"/>
</svg>
''',
                                    width: 24,
                                    height: 24,
                                  ),
                                  if (_unreadNotificationCount > 0)
                                    Positioned(
                                      right: -4,
                                      top: -4,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 4.5, vertical: 1.5),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFEF0028),
                                          borderRadius: BorderRadius.circular(10),
                                          border: Border.all(color: Colors.white, width: 1.4),
                                        ),
                                        constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                                        child: Text(
                                          _unreadNotificationCount > 99
                                              ? '99+'
                                              : _unreadNotificationCount.toString(),
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 9,
                                            fontWeight: FontWeight.w800,
                                          ),
                                          textAlign: TextAlign.center,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // 2. Brand Horizontal List (Stories) - Hide for Shop Owners
                  if (_userRole != 'shopowner')
                    SliverToBoxAdapter(
                      child: _isLoadingApi && _followingRestaurants.isEmpty
                          ? const HomeStoriesShimmer()
                          : SizedBox(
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
                                  final name = (rest['username'] ?? rest['name'] ?? 'Restaurant').toString().trim();
                                  final bio = (rest['bio'] ?? rest['description'] ?? '').toString();
                                  final category = (rest['category'] ?? rest['type'] ?? '').toString();
                                  final phone = (rest['phoneNumber'] ?? rest['phone'] ?? '').toString();
                                  final website = (rest['website'] ?? '').toString();
                                  final email = (rest['email'] ?? '').toString();
                                  String logo = (rest['userPhoto'] ?? rest['logo'] ?? '').toString().trim();

                                  if (logo.isEmpty || !logo.startsWith('http') || logo.contains('photo-1568901346375')) {
                                    for (final r in _registeredRestaurants) {
                                      final rName = (r['username'] ?? r['name'] ?? r['restaurantName'] ?? '').toString().trim().toLowerCase();
                                      if (rName.isNotEmpty && (rName == name.toLowerCase() || rName.contains(name.toLowerCase()) || name.toLowerCase().contains(rName))) {
                                        final p = (r['userPhoto'] ?? r['logo'] ?? '').toString().trim();
                                        if (p.isNotEmpty && p.startsWith('http') && !p.contains('photo-1568901346375')) {
                                          logo = p;
                                          rest['userPhoto'] = p;
                                          rest['logo'] = p;
                                          break;
                                        }
                                      }
                                    }
                                  }

                                  final restCover = (rest['coverImage'] ?? rest['cover'] ?? '').toString();
                                  final restId = rest['id'] is int ? rest['id'] as int : int.tryParse(rest['id']?.toString() ?? '');
                                  final restShopId = rest['shopId']?.toString();
                                  final restRewardEnabled = rest['isRewardEnabled'] != false && rest['isRewardEnabled'] != 0;
                                  return _buildBrandStory(
                                    name,
                                    logo,
                                    bio,
                                    category,
                                    phone,
                                    website,
                                    email,
                                    coverImage: restCover,
                                    targetUserId: restId,
                                    shopId: restShopId,
                                    isRewardEnabled: restRewardEnabled,
                                  );
                                },
                              ),
                      ),
                    ),

                  // 2.25. Instagram-style Reel Upload Progress Banner
                  const SliverToBoxAdapter(
                    child: ReelUploadProgressBanner(),
                  ),

                  // 2.3. Pending Instagram Reels Banner (opens InstagramSyncScreen -> PublishReelScreen)
                  SliverToBoxAdapter(
                    child: ValueListenableBuilder<int>(
                      valueListenable: InstagramSyncService.instance.pendingCountNotifier,
                      builder: (context, pendingCount, _) {
                        if (pendingCount <= 0) return const SizedBox.shrink();
                        return GestureDetector(
                          onTap: () async {
                            await InstagramSyncService.instance.openLatestOrSyncScreen(context);
                            InstagramSyncService.instance.fetchStatus();
                          },
                          child: Container(
                            margin: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [Color(0xFF833AB4), Color(0xFFEF0028)],
                              ),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.camera_alt_rounded, color: Colors.white, size: 20),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    '$pendingCount Instagram ${pendingCount == 1 ? 'reel is' : 'reels are'} ready to publish',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: const Text(
                                    'Review',
                                    style: TextStyle(
                                      color: Color(0xFFEF0028),
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),

                  // 2.5. Inline SPAR Deals Mode (lazy SliverList.builder virtualization)
                  if (_showInlineDeals) ...[
                    SliverToBoxAdapter(
                      child: InlineSparDealsTabBar(
                        controller: _inlineDealsController,
                        reelsCount: effectiveFeed.length,
                        onClose: () => setState(() => _showInlineDeals = false),
                      ),
                    ),
                    if (_inlineDealsController.isLoading)
                      const SliverToBoxAdapter(
                        child: HomeFeedCardShimmer(count: 2),
                      )
                    else ...[
                      if (visibleDeals.isNotEmpty)
                        SliverList.builder(
                          itemCount: visibleDeals.length,
                          addAutomaticKeepAlives: false,
                          itemBuilder: (context, index) {
                            final deal = visibleDeals[index];
                            return SparDealReelCard(
                              key: ValueKey('spar_deal_${_inlineDealsController.dealKey(deal)}'),
                              deal: deal,
                              controller: _inlineDealsController,
                            );
                          },
                        ),
                      if (showReelsBelowDeals)
                        SliverList.builder(
                          itemCount: effectiveFeed.length,
                          addAutomaticKeepAlives: false,
                          itemBuilder: (context, index) {
                            final item = effectiveFeed[index];
                            final itemKey = (item['id'] ?? item['serverId'] ?? index).toString();
                            return RepaintBoundary(
                              key: ValueKey('home_deals_feed_card_$itemKey'),
                              child: _buildDynamicFeedPost(item),
                            );
                          },
                        )
                      else if (visibleDeals.isEmpty)
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 56, horizontal: 24),
                            child: Column(
                              children: [
                                Icon(
                                  _inlineDealsController.selectedTab == 'favourite'
                                      ? Icons.favorite_border_rounded
                                      : Icons.local_offer_outlined,
                                  size: 48,
                                  color: Colors.grey[400],
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  _inlineDealsController.selectedTab == 'favourite'
                                      ? 'No favourite deals yet'
                                      : 'No deals available right now',
                                  style: const TextStyle(
                                    color: Colors.black87,
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  _inlineDealsController.selectedTab == 'favourite'
                                      ? 'Tap the heart on any deal card to save it here.'
                                      : 'Pull down to refresh live deals.',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(color: Colors.black45, fontSize: 13),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ] else if (_isRefreshingHomeFeed || (_isLoadingApi && effectiveFeed.isEmpty))
                    const SliverToBoxAdapter(
                      child: HomeFeedCardShimmer(count: 2),
                    )
                  else if (effectiveFeed.isNotEmpty)
                    SliverList.builder(
                      itemCount: effectiveFeed.length,
                      addAutomaticKeepAlives: false,
                      itemBuilder: (context, index) {
                        final item = effectiveFeed[index];
                        final itemKey = (item['id'] ?? item['serverId'] ?? index).toString();
                        return RepaintBoundary(
                          key: ValueKey('home_feed_card_$itemKey'),
                          child: _buildDynamicFeedPost(item),
                        );
                      },
                    )
                  else
                    SliverToBoxAdapter(
                      child: Container(
                        height: 320,
                        alignment: Alignment.center,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.video_library_outlined, size: 64, color: Colors.grey[400]),
                            const SizedBox(height: 16),
                            Text(
                              _userRole == 'shopowner' ? 'No Posts or Reels Yet' : 'No posts available yet.',
                              style: const TextStyle(color: Colors.black54, fontSize: 16, fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              _userRole == 'shopowner'
                                  ? 'Posts & Reels you create will appear here.'
                                  : 'Be the first to share a post!',
                              style: const TextStyle(color: Colors.black38, fontSize: 13),
                            ),
                          ],
                        ),
                      ),
                    ),

                  // Shimmer skeleton card at the bottom of the Home feed while loading next 10 items
                  if (_isFetchingMore && !_isRefreshingHomeFeed && effectiveFeed.isNotEmpty)
                    const SliverToBoxAdapter(
                      child: HomeFeedCardShimmer(count: 1),
                    )
                  else if (_loadMoreFailed && _hasMoreReels && effectiveFeed.isNotEmpty)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        child: Center(
                          child: TextButton.icon(
                            onPressed: () {
                              _lastLoadMoreFailAt = null;
                              _fetchFeedFromApi(loadMore: true);
                            },
                            icon: const Icon(Icons.refresh_rounded, size: 18, color: Color(0xFF8E8E93)),
                            label: const Text(
                              'Slow connection · Tap to load more',
                              style: TextStyle(
                                color: Color(0xFF8E8E93),
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),

                  const SliverToBoxAdapter(child: SizedBox(height: 24)),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
