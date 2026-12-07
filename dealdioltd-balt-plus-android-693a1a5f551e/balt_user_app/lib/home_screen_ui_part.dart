part of 'home_screen.dart';

extension _HomeScreenUiPart on _HomeScreenState {
  Widget _buildBrandStory(
    String name, 
    String imageUrl, 
    String bio, 
    String category, 
    String phone, 
    String website,
    String email, {
    String coverImage = '',
    int? targetUserId,
    String? shopId,
    bool isRewardEnabled = true,
  }) {
    String resolvedPhoto = imageUrl.trim();
    bool hasValidImage = resolvedPhoto.isNotEmpty &&
        resolvedPhoto.startsWith('http') &&
        !resolvedPhoto.contains('photo-1568901346375');

    // 1. Search in registered restaurants
    if (!hasValidImage) {
      for (final rest in _registeredRestaurants) {
        final rName = (rest['username'] ?? rest['name'] ?? rest['restaurantName'] ?? '').toString().trim().toLowerCase();
        final targetName = name.trim().toLowerCase();
        if (rName.isNotEmpty && (rName == targetName || rName.contains(targetName) || targetName.contains(rName))) {
          final p = (rest['userPhoto'] ?? rest['logo'] ?? '').toString().trim();
          if (p.isNotEmpty && p.startsWith('http') && !p.contains('photo-1568901346375')) {
            resolvedPhoto = p;
            hasValidImage = true;
            break;
          }
        }
      }
    }

    // 2. Search in home feed data
    if (!hasValidImage) {
      for (final post in _homeFeedData) {
        final u = (post['username'] ?? '').toString().trim().toLowerCase();
        final p = (post['userPhoto'] ?? '').toString().trim();
        if (u.isNotEmpty && (u == name.trim().toLowerCase() || u.contains(name.trim().toLowerCase()) || name.trim().toLowerCase().contains(u)) &&
            p.isNotEmpty &&
            p.startsWith('http') &&
            !p.contains('photo-1568901346375')) {
          resolvedPhoto = p;
          hasValidImage = true;
          break;
        }
      }
    }

    // 3. Search in reels data
    if (!hasValidImage) {
      for (final reel in _reelsData) {
        final u = (reel['username'] ?? '').toString().trim().toLowerCase();
        final p = (reel['userPhoto'] ?? reel['profilePhoto'] ?? '').toString().trim();
        if (u.isNotEmpty && (u == name.trim().toLowerCase() || u.contains(name.trim().toLowerCase()) || name.trim().toLowerCase().contains(u)) &&
            p.isNotEmpty &&
            p.startsWith('http') &&
            !p.contains('photo-1568901346375')) {
          resolvedPhoto = p;
          hasValidImage = true;
          break;
        }
      }
    }

    String? resolvedShopId = (shopId != null && shopId.trim().isNotEmpty && shopId.trim().toLowerCase() != 'null')
        ? shopId.trim()
        : null;
    bool resolvedRewardEnabled = isRewardEnabled;

    for (final rest in _registeredRestaurants) {
      if (rest is Map) {
        final rName = (rest['username'] ?? rest['name'] ?? rest['restaurantName'] ?? '').toString().trim().toLowerCase();
        final targetName = name.trim().toLowerCase();
        if (rName.isNotEmpty && (rName == targetName || rName.contains(targetName) || targetName.contains(rName))) {
          final rShopId = (rest['shopId'] ?? '').toString().trim();
          if ((resolvedShopId == null || resolvedShopId.isEmpty) && rShopId.isNotEmpty && rShopId.toLowerCase() != 'null') {
            resolvedShopId = rShopId;
          }
          if (rest['isRewardEnabled'] != null) {
            resolvedRewardEnabled = rest['isRewardEnabled'] != false &&
                rest['isRewardEnabled'] != 0 &&
                rest['isRewardEnabled'].toString().toLowerCase() != 'false';
          }
          break;
        }
      }
    }

    final bool hasMyDdDeal = resolvedShopId != null && resolvedShopId.isNotEmpty && resolvedRewardEnabled;

    return GestureDetector(
      onTap: () async {
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => BrandProfileScreen(
              brandName: name,
              brandLogo: resolvedPhoto,
              coverImage: coverImage,
              bio: bio,
              category: category,
              phone: phone,
              website: website,
              email: email,
              targetUserId: targetUserId,
              shopId: resolvedShopId,
              isRewardEnabled: resolvedRewardEnabled,
            ),
          ),
        );
        if (mounted) {
          _fetchFollowingRestaurants();
        }
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8.0),
        child: Column(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 70,
                  height: 70,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: Color(0xFFF5F5F5),
                  ),
                  foregroundDecoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: const Color(0xFFE2E8F0),
                      width: 1.5,
                    ),
                  ),
                  child: ClipOval(
                    child: SizedBox(
                      width: 70,
                      height: 70,
                      child: hasValidImage
                          ? CachedNetworkImage(
                              imageUrl: resolvedPhoto,
                              width: 70,
                              height: 70,
                              fit: BoxFit.cover,
                              alignment: Alignment.center,
                              placeholder: (_, __) => Image.asset(
                                'assets/icons/avatar_placeholder.png',
                                width: 70,
                                height: 70,
                                fit: BoxFit.cover,
                              ),
                              errorWidget: (_, __, ___) => Image.asset(
                                'assets/icons/avatar_placeholder.png',
                                width: 70,
                                height: 70,
                                fit: BoxFit.cover,
                              ),
                            )
                          : Image.asset(
                              'assets/icons/avatar_placeholder.png',
                              width: 70,
                              height: 70,
                              fit: BoxFit.cover,
                            ),
                    ),
                  ),
                ),
                if (hasMyDdDeal)
                  Positioned(
                    bottom: 0,
                    right: 0,
                    child: Container(
                      key: ValueKey('mydd_deal_badge_$name'),
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                        border: Border.all(color: const Color(0xFFE2E8F0), width: 1.0),
                      ),
                      alignment: Alignment.center,
                      child: const Icon(
                        Icons.local_offer_rounded,
                        color: Color(0xFFE9610B),
                        size: 14,
                      ),
                    ),
                  ),
              ],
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

  bool _isDealExpired(Map<String, dynamic> dealData) {
    return isDealExpiredNow(dealData);
  }

  Widget _buildDynamicFeedPost(Map<String, dynamic> post, {bool isFirstFeedPost = false}) {
    // Automatically strip ONLY deal details, discount, and offer price if expired;
    // keep post/reel published and preserve original content, likes, comments, shares, and views.
    stripExpiredDealFields(post);

    final username = post['username'] ?? post['userName'] ?? post['name'] ?? 'balt.user';
    final userPhoto = post['userPhoto'] ?? post['user_photo'] ?? post['profilePic'] ?? '';
    final location = (post['location'] ?? post['city'] ?? '1.2 miles away').toString();
    String captionText = cleanCaptionWithoutDealData(post['caption']?.toString() ?? '');

    Map<String, dynamic> dealData = {
      'id': post['id'] ?? post['serverId'],
      'serverId': post['serverId'] ?? post['id'],
      'sourceItem': post,
      'type': post['type'],
      'dealTitle': post['dealTitle'],
      'dealDescription': post['dealDescription'],
      'dealPrice': post['offerPrice'] ?? post['dealPrice'],
      'offerPrice': post['offerPrice'] ?? post['dealPrice'],
      'originalPrice': post['originalPrice'],
      'discount': post['discount'] ?? post['dealDiscount'],
      'dealExpiry': post['dealExpiryDateTime'] ?? post['dealExpiry'] ?? post['expiryDate'],
      'dealExpiryDateTime': post['dealExpiryDateTime'] ?? post['dealExpiry'],
      'dealSwipeLimit': post['dealSwipeLimit'] ?? post['maxSwipes'],
      'maxSwipes': post['maxSwipes'] ?? post['dealSwipeLimit'],
      'caption': post['caption'],
      'buyProduct': post['buyProduct'],
      'getProduct': post['getProduct'],
      'username': username,
      'userPhoto': userPhoto,
      'location': location,
    };

    final bool isDealExpired = _isDealExpired(dealData) || isDealExpiredNow(post);
    if (isDealExpired) {
      dealData['dealTitle'] = null;
      dealData['dealDescription'] = null;
      dealData['dealPrice'] = null;
      dealData['offerPrice'] = null;
      dealData['originalPrice'] = null;
      dealData['discount'] = null;
    }
    final bool isFinal = checkIsFinalComposited(post);
    final String localVid = post['localVideoPath']?.toString() ?? '';
    final String rawVidUrl = post['videoUrl']?.toString() ?? post['dealVideo']?.toString() ?? post['mediaUrl']?.toString() ?? post['video_url']?.toString() ?? '';
    final String resolvedVid = resolveSourceVideo(post);
    final bool hasVerifiedLocal = localVid.isNotEmpty &&
        !localVid.startsWith('http') &&
        File(localVid).existsSync() &&
        File(localVid).lengthSync() >= 1024;
    final String videoUrl = hasVerifiedLocal
        ? localVid
        : ((isFinal && rawVidUrl.isNotEmpty && rawVidUrl.startsWith('http'))
            ? rawVidUrl
            : (resolvedVid.isNotEmpty ? resolvedVid : rawVidUrl));
    final imageUrl = post['imageUrl']?.toString() ?? post['thumbnailUrl']?.toString() ?? post['thumbnail']?.toString() ?? post['coverUrl']?.toString() ?? post['localImagePath']?.toString() ?? '';
    final displayUserPhoto = userPhoto.isNotEmpty ? userPhoto : 'https://res.cloudinary.com/ddpoints/f_auto,q_auto,w_100/empty_user.png';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
          child: Row(
            children: [
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    final postUserId = post['userId'] is int ? post['userId'] as int : int.tryParse(post['userId']?.toString() ?? post['user_id']?.toString() ?? '');
                    String? resolvedShopId = (post['shopId'] ?? post['shop_id'])?.toString().trim();
                    bool resolvedRewardEnabled = true;
                    if (resolvedShopId == null || resolvedShopId.isEmpty) {
                      for (final rest in _registeredRestaurants) {
                        if (rest is! Map) continue;
                        final rName = (rest['username'] ?? rest['name'] ?? '').toString().trim().toLowerCase();
                        final rId = rest['id'] is int ? rest['id'] as int : int.tryParse(rest['id']?.toString() ?? '');
                        if ((postUserId != null && rId == postUserId) || rName == username.trim().toLowerCase()) {
                          final sid = (rest['shopId'] ?? '').toString().trim();
                          if (sid.isNotEmpty) resolvedShopId = sid;
                          if (rest['isRewardEnabled'] != null) {
                            resolvedRewardEnabled = rest['isRewardEnabled'] != false &&
                                rest['isRewardEnabled'] != 0 &&
                                rest['isRewardEnabled'].toString().toLowerCase() != 'false';
                          }
                          break;
                        }
                      }
                    }
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => BrandProfileScreen(
                          brandName: username,
                          brandLogo: displayUserPhoto,
                          bio: 'Fresh deals & unique offers from $username.',
                          category: 'American- Fried Chicken',
                          phone: '',
                          website: 'www.${username.toLowerCase().replaceAll(' ', '')}.com',
                          email: '',
                          targetUserId: postUserId,
                          shopId: resolvedShopId,
                          isRewardEnabled: resolvedRewardEnabled,
                        ),
                      ),
                    );
                  },
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.grey[200],
                          image: (userPhoto.isNotEmpty &&
                                  userPhoto.startsWith('http') &&
                                  !userPhoto.contains('photo-1568901346375'))
                              ? DecorationImage(
                                  image: CachedNetworkImageProvider(userPhoto),
                                  fit: BoxFit.cover,
                                )
                              : const DecorationImage(
                                  image: AssetImage('assets/icons/placeholder.png'),
                                  fit: BoxFit.cover,
                                ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              username,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.black,
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                            const SizedBox(height: 2),
                            RotatingLocationTimeSubtitle(
                              location: location,
                              createdAt: post['createdAt'] ?? post['created_at'] ?? post['id'],
                              isDarkTheme: false,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              KeyedSubtree(
                key: isFirstFeedPost ? _tutorialFollowingTargetKey : null,
                child: FeedPostFollowButton(
                  targetUsername: username,
                  userPhoto: userPhoto,
                  onFollowTap: () {
                    if (_tutorialManager.isHighlightingFollowing) {
                      _tutorialManager.completeFollowingStep();
                    }
                  },
                ),
              ),
              _buildFeedPostMoreButton(post),
            ],
          ),
        ),
        Builder(
          builder: (context) {
            final bool isPostFeedItem = SwipeTrackerService.isPostItem(post) ||
                checkIsImageMedia(post, videoUrl: videoUrl);
            final Widget playerWidget = ClipRRect(
              child: FeedVideoPlayerCard(
                key: ValueKey('feed_player_${post['id']}_${checkIsFinalComposited(post, videoUrl: videoUrl) ? 'final' : 'pending'}_${rawVidUrl.isNotEmpty ? rawVidUrl : videoUrl}_${post['localImagePath'] ?? ''}_${post['imageUrl'] ?? ''}'),
                post: post,
                videoUrl: videoUrl,
                imageUrl: imageUrl,
                isTabActive: _activeNavIndex == 0 && !_showInlineWallet,
                onTapNavigateToReels: () {
                  _navigateToReelInTab(post);
                },
              ),
            );
            final Widget? musicChip = (post['musicName'] != null && post['musicName'].toString().isNotEmpty)
                ? Positioned(
                    left: 12,
                    bottom: 12,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.music_note, color: Colors.white, size: 14),
                          const SizedBox(width: 4),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 180),
                            child: Text(
                              post['musicName'].toString(),
                              style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : null;

            return Container(
              width: double.infinity,
              color: Colors.black,
              child: isPostFeedItem
                  ? Stack(
                      alignment: Alignment.center,
                      children: [
                        playerWidget,
                        if (musicChip != null) musicChip,
                      ],
                    )
                  : AspectRatio(
                      aspectRatio: 9 / 16,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Positioned.fill(child: playerWidget),
                          if (musicChip != null) musicChip,
                        ],
                      ),
                    ),
            );
          },
        ),
        if (!isDealExpired &&
            dealData['dealTitle'] != null &&
            dealData['dealTitle'].toString().trim().isNotEmpty)
          ListenableBuilder(
            listenable: Listenable.merge([
              DealSubscriptionService.instance.statusNotifier,
              DealClaimStateTracker.versionNotifier,
            ]),
            builder: (context, _) {
              final subStatus = DealSubscriptionService.instance.currentStatus;
              final bool isClaimed = DealClaimStateTracker.isDealClaimedSync(dealData);
              final bool isLocked = !isClaimed && subStatus.isLocked;
              return GestureDetector(
                onTap: () {
                  showDealClaimBottomSheet(context, dealData);
                },
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(
                    gradient: isClaimed
                        ? const LinearGradient(
                            colors: [Color(0xFF0B6638), Color(0xFF059669)],
                          )
                        : const LinearGradient(
                            colors: [Color(0xFFF05123), Color(0xFFFF6B00)],
                          ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        isClaimed
                            ? Icons.check_circle_rounded
                            : (isLocked ? Icons.lock_rounded : Icons.local_offer_rounded),
                        color: Colors.white,
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          isClaimed
                              ? (dealData['dealTitle'] ?? 'Deal Claimed').toString()
                              : (isLocked
                                  ? 'Exclusive Deal Available'
                                  : (dealData['dealTitle'] ?? 'Claim Offer').toString()),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14.5,
                            fontWeight: FontWeight.bold,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (!isClaimed && !isLocked && (dealData['discount'] ?? '').toString().trim().isNotEmpty) ...[
                        Container(
                          margin: const EdgeInsets.only(left: 6),
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.22),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            dealData['discount'].toString(),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                      if (!isClaimed && !isLocked && (dealData['offerPrice'] ?? dealData['dealPrice'] ?? '').toString().trim().isNotEmpty) ...[
                        const SizedBox(width: 8),
                        Text(
                          (dealData['offerPrice'] ?? dealData['dealPrice']).toString(),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ],
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          isClaimed
                              ? 'Already Claimed'
                              : (isLocked ? 'Unlock · £2/mo' : 'Claim Offer'),
                          style: TextStyle(
                            color: isClaimed ? const Color(0xFF0B6638) : const Color(0xFFF05123),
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
        Builder(
          builder: (context) {
            SwipeTrackerService.loadItemSwipeCount(post);
            return const SizedBox.shrink();
          },
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
          child: Row(
            children: [
              Builder(
                builder: (context) {
                  final bool likesDisabled = post['likes_disabled'] == true || post['likes_disabled'] == 1 || post['likes_disabled'] == 'true';
                  if (likesDisabled) return const SizedBox.shrink();
                  return Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      FeedPostLikeButton(post: post),
                      const SizedBox(width: 16),
                    ],
                  );
                },
              ),
              Builder(
                builder: (context) {
                  final bool commentsDisabled = post['comments_disabled'] == true || post['comments_disabled'] == 1 || post['comments_disabled'] == 'true';
                  if (commentsDisabled) return const SizedBox.shrink();
                  return Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      GestureDetector(
                        onTap: () async {
                          await showCommentsBottomSheet(context, post);
                          if (mounted) setState(() {});
                        },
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
                    ],
                  );
                },
              ),
              SvgPicture.asset('assets/icons/seen.svg', width: 24, height: 24, colorFilter: const ColorFilter.mode(Colors.black, BlendMode.srcIn)),
              const SizedBox(width: 6),
              Text(
                post['views']?.toString() ?? '1',
                style: const TextStyle(color: Colors.black, fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(width: 16),
              ValueListenableBuilder<int>(
                valueListenable: SwipeTrackerService.swipeUpdateNotifier,
                builder: (context, _, __) {
                  final int swipesCount = SwipeTrackerService.getItemSwipeCountSync(post);
                  return Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.swipe_rounded, size: 22, color: Colors.black87),
                      const SizedBox(width: 5),
                      Text(
                        swipesCount.toString(),
                        style: const TextStyle(color: Colors.black, fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                    ],
                  );
                },
              ),
              Builder(
                builder: (context) {
                  final bool sharesDisabled = post['shares_disabled'] == true || post['shares_disabled'] == 1 || post['shares_disabled'] == 'true';
                  if (sharesDisabled) return const SizedBox.shrink();
                  return Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox(width: 16),
                      GestureDetector(
                        onTap: () {
                          ReelsRecommendationService.instance.recordReelInteraction(
                            post,
                            isLiked: post['isLiked'] == true,
                            isShared: true,
                          );
                          showShareBottomSheet(context, post);
                        },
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
                    ],
                  );
                },
              ),
              const Spacer(),
              FeedPostSaveButton(post: post),
            ],
          ),
        ),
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
        const SizedBox(height: 12),
      ],
    );
  }

  Widget _buildReelsTab() {
    final effectiveReels = _isShopUser()
        ? _reelsData.where((reel) => _matchesCurrentShop(reel)).toList()
        : _reelsData;

    return ReelsTab(
      reels: effectiveReels,
      isLoading: _isLoadingApi,
      userRole: _userRole,
      pageController: _feedPageController,
      focusedIndex: _focusedReelIndex,
      isTabActive: _activeNavIndex == 1,
      isAddPageOpen: _isAddPageOpen,
      onRefresh: () => _fetchFeedFromApi(loadMore: false, isRefresh: true),
      onPageChanged: (index) {
        ReelsRecommendationService.instance.metrics.markSwipeStarted();
        FeedVideoManager.cancelInFlightPreloads();
        setState(() {
          _focusedReelIndex = index;
        });
        if (index >= 0 && index < effectiveReels.length) {
          ReelsRecommendationService.instance.recordReelWatch(effectiveReels[index]);
        }
        // Start fetching the next page when approaching the end of loaded content
        if (index >= effectiveReels.length - 3) {
          _fetchFeedFromApi(loadMore: true);
        }
        // Preload the next 1-2 videos according to network conditions, memory limits, and video size,
        // and dispose distant controllers safely.
        unawaited(FeedVideoManager.preloadAdjacentReels(effectiveReels, index));
      },
      onDelete: (reelItem) {
        final idStr = reelItem['id']?.toString().trim() ?? '';
        removePostFromFeed(idStr, reelItem);
        if (idStr.isNotEmpty) {
          HomeScreen.globalDeletedPostNotifier.value = idStr;
        }
        if (_focusedReelIndex >= effectiveReels.length) {
          _focusedReelIndex = (effectiveReels.length - 1).clamp(0, 999999);
        }
      },
      onBackPress: _handleBackPress,
    );
  }

  void _showLogoutConfirmationDialog() {
    bool showLoginDetails = false;
    String dialogShopName = _profileName.trim();
    String dialogEmail = _profileEmail.trim();
    String dialogPassword = _profilePassword.trim();
    bool fetchTriggered = false;

    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (BuildContext dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            if (!fetchTriggered) {
              fetchTriggered = true;
              SharedPreferences.getInstance().then((prefs) async {
                final pName = (prefs.getString('userName') ?? prefs.getString('username') ?? dialogShopName).trim();
                final pEmail = (prefs.getString('userEmail') ?? dialogEmail).trim();
                final pPass = (prefs.getString('userPassword') ?? dialogPassword).trim();
                if (dialogContext.mounted) {
                  setDialogState(() {
                    if (pName.isNotEmpty) dialogShopName = pName;
                    if (pEmail.isNotEmpty) dialogEmail = pEmail;
                    if (pPass.isNotEmpty) dialogPassword = pPass;
                  });
                }
                if ((dialogPassword.isEmpty || dialogEmail.isEmpty) && dialogShopName.isNotEmpty) {
                  try {
                    final res = await http.get(
                      Uri.parse('${ApiConfig.baseUrl}/auth/user-by-name/${Uri.encodeComponent(dialogShopName)}'),
                    );
                    if (res.statusCode == 200) {
                      final uData = jsonDecode(res.body);
                      final fEmail = (uData['email'] ?? '').toString().trim();
                      final fPass = (uData['password'] ?? '').toString().trim();
                      if (fEmail.isNotEmpty) {
                        _profileEmail = fEmail;
                        await prefs.setString('userEmail', fEmail);
                      }
                      if (fPass.isNotEmpty) {
                        _profilePassword = fPass;
                        await prefs.setString('userPassword', fPass);
                      }
                      if (dialogContext.mounted) {
                        setDialogState(() {
                          if (fEmail.isNotEmpty) dialogEmail = fEmail;
                          if (fPass.isNotEmpty) dialogPassword = fPass;
                        });
                      }
                    }
                  } catch (_) {}
                }
              });
            }

            return Dialog(
              backgroundColor: Colors.transparent,
              insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
              child: Container(
                padding: const EdgeInsets.fromLTRB(22, 24, 22, 22),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: const Color(0xFFE2E8F0), width: 1.2),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF0F172A).withOpacity(0.14),
                      blurRadius: 32,
                      offset: const Offset(0, 12),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 60,
                      height: 60,
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF2F2),
                        shape: BoxShape.circle,
                        border: Border.all(color: const Color(0xFFFECACA), width: 1.2),
                      ),
                      child: const Center(
                        child: Icon(
                          Icons.logout_rounded,
                          color: Color(0xFFEF4444),
                          size: 28,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Log Out',
                      style: TextStyle(
                        color: Color(0xFF0F172A),
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Are you sure you want to log out of your account?',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Color(0xFF64748B),
                        fontSize: 13.5,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 18),
                    // Smart Shop Login Details Card with Hide / Show Toggle
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFFE2E8F0), width: 1),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(6),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFFFF7ED),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(color: const Color(0xFFFED7AA)),
                                    ),
                                    child: const Icon(
                                      Icons.vpn_key_rounded,
                                      size: 14,
                                      color: Color(0xFFE95325),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  const Text(
                                    'Shop Login Details',
                                    style: TextStyle(
                                      color: Color(0xFF0F172A),
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                              GestureDetector(
                                onTap: () {
                                  setDialogState(() {
                                    showLoginDetails = !showLoginDetails;
                                  });
                                },
                                behavior: HitTestBehavior.opaque,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                  decoration: BoxDecoration(
                                    color: showLoginDetails
                                        ? const Color(0xFFFFF7ED)
                                        : Colors.white,
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(
                                      color: showLoginDetails
                                          ? const Color(0xFFFDBA74)
                                          : const Color(0xFFCBD5E1),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        showLoginDetails
                                            ? Icons.visibility_off_outlined
                                            : Icons.visibility_outlined,
                                        size: 14,
                                        color: showLoginDetails
                                            ? const Color(0xFFE95325)
                                            : const Color(0xFF475569),
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        showLoginDetails ? 'Hide' : 'Show',
                                        style: TextStyle(
                                          color: showLoginDetails
                                              ? const Color(0xFFE95325)
                                              : const Color(0xFF475569),
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Container(height: 1, color: const Color(0xFFE2E8F0)),
                          const SizedBox(height: 10),
                          if (dialogShopName.isNotEmpty) ...[
                            Row(
                              children: [
                                const Icon(Icons.storefront_rounded, size: 15, color: Color(0xFF64748B)),
                                const SizedBox(width: 8),
                                const SizedBox(
                                  width: 64,
                                  child: Text(
                                    'Shop',
                                    style: TextStyle(
                                      color: Color(0xFF64748B),
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: Text(
                                    dialogShopName,
                                    style: const TextStyle(
                                      color: Color(0xFF0F172A),
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                          ],
                          Row(
                            children: [
                              const Icon(Icons.email_outlined, size: 15, color: Color(0xFF64748B)),
                              const SizedBox(width: 8),
                              const SizedBox(
                                width: 64,
                                child: Text(
                                  'Email',
                                  style: TextStyle(
                                    color: Color(0xFF64748B),
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Text(
                                  showLoginDetails
                                      ? (dialogEmail.isNotEmpty ? dialogEmail : 'Not set')
                                      : (dialogEmail.isNotEmpty
                                          ? (dialogEmail.contains('@')
                                              ? '${dialogEmail.substring(0, dialogEmail.indexOf('@') > 2 ? 2 : 1)}••••@${dialogEmail.split('@').last}'
                                              : '••••••••')
                                          : '••••••••'),
                                  style: const TextStyle(
                                    color: Color(0xFF0F172A),
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              const Icon(Icons.lock_outline_rounded, size: 15, color: Color(0xFF64748B)),
                              const SizedBox(width: 8),
                              const SizedBox(
                                width: 64,
                                child: Text(
                                  'Password',
                                  style: TextStyle(
                                    color: Color(0xFF64748B),
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Text(
                                  showLoginDetails
                                      ? (dialogPassword.isNotEmpty ? dialogPassword : '••••••••')
                                      : '••••••••',
                                  style: TextStyle(
                                    color: const Color(0xFF0F172A),
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: showLoginDetails ? 0.3 : 2.0,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        Expanded(
                          child: GestureDetector(
                            onTap: () => Navigator.pop(dialogContext),
                            child: Container(
                              height: 46,
                              decoration: BoxDecoration(
                                color: const Color(0xFFF1F5F9),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: const Color(0xFFE2E8F0)),
                              ),
                              alignment: Alignment.center,
                              child: const Text(
                                'Cancel',
                                style: TextStyle(
                                  color: Color(0xFF334155),
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: GestureDetector(
                            onTap: () async {
                              Navigator.pop(dialogContext);
                              _feedFetchRequestToken++;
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
                              Navigator.pushAndRemoveUntil(
                                context,
                                MaterialPageRoute(builder: (_) => const LoginScreen(initialIsSignUp: false)),
                                (route) => false,
                              );
                            },
                            child: Container(
                              height: 46,
                              decoration: BoxDecoration(
                                color: const Color(0xFFEF4444),
                                borderRadius: BorderRadius.circular(14),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(0xFFEF4444).withOpacity(0.28),
                                    blurRadius: 10,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                              ),
                              alignment: Alignment.center,
                              child: const Text(
                                'Log Out',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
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

  Widget _buildRestaurantsTab() {
    return RestaurantsTab(
      registeredRestaurants: List<Map<String, dynamic>>.from(_registeredRestaurants.whereType<Map<String, dynamic>>()),
      homeFeedData: _homeFeedData,
      reelsData: _reelsData,
      currentCity: _currentCity,
      unreadNotificationCount: _unreadNotificationCount,
      unreadChatCount: _unreadChatCount,
      profilePhotoUrl: _profilePhotoUrl,
      onLocationTap: _showLocationSelectorBottomSheet,
      onNotificationTap: _showNotificationsModal,
      onChatIconTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => _buildChatListScreenWrapper()),
        );
      },
      onLogoutTap: _showLogoutConfirmationDialog,
      onRefresh: () => _fetchRestaurants(),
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

        final visibleProfileReels = _profileReels.where((r) => !isDeletedItem(r)).toList();
        final visibleProfilePosts = _profilePosts.where((p) => !isDeletedItem(p)).toList();

        if (role == 'shopowner') {
          String coverToUse = _shopCoverUrl;
          if (coverToUse.isEmpty) {
            coverToUse = prefs.getString('shopCoverImage') ??
                         prefs.getString('profile_cover_$name') ??
                         prefs.getString('profile_cover_$_profileName') ??
                         (_restaurantCovers[name.toLowerCase().trim()] ?? '');
          }
          if (coverToUse.isNotEmpty && !coverToUse.startsWith('http')) {
            coverToUse = 'https://firebasestorage.googleapis.com/v0/b/${ApiConfig.storageBucket}/o/profile_covers%2F$coverToUse';
          }

          return BrandProfileScreen(
            brandName: name,
            brandLogo: _profilePhotoUrl,
            bio: _shopownerBio,
            category: _shopownerCategory,
            phone: _shopownerPhone,
            website: _shopownerWebsite,
            email: email,
            coverImage: coverToUse,
            targetUserId: _myUserId,
            location: _shopownerLocation.isNotEmpty ? _shopownerLocation : (prefs.getString('userLocation') ?? prefs.getString('shopLocation') ?? prefs.getString('location') ?? ''),
            address: _shopownerAddress.isNotEmpty ? _shopownerAddress : (prefs.getString('userAddress') ?? prefs.getString('shopAddress') ?? prefs.getString('address') ?? ''),
            openingHours: _shopownerOpeningHours.isNotEmpty ? _shopownerOpeningHours : (prefs.getString('userOpeningHours') ?? prefs.getString('shopOpeningHours') ?? prefs.getString('openingHours') ?? ''),
            showBackButton: false,
            isOwner: true,
            shopId: prefs.getString('shopId'),
            isRewardEnabled: prefs.getBool('isRewardEnabled') ?? true,
            onLogout: _showLogoutConfirmationDialog,
            onEditProfile: () => _showEditProfileDialog(
              name,
              _shopownerBio,
              _shopownerPhone,
              _shopownerCategory,
              _shopownerWebsite,
              email,
            ),
            onCreateMedia: () async {
              ReelAudioManager.stopAll();
              setState(() {
                _isAddPageOpen = true;
              });
              await Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const NewMediaScreen()),
              );
              if (mounted) {
                setState(() {
                  _isAddPageOpen = false;
                });
              }
            },
          );
        } else {
          // --- Regular User/Customer Profile (Light Theme matching mockup) ---
          final String phone = prefs.getString('userPhone') ?? prefs.getString('phoneNumber') ?? '';
          final String displayPhone = phone.isNotEmpty ? phone : (email.contains('@') ? '044 23 445 5775' : email);
          final String currentBio = prefs.getString('userBio') ?? prefs.getString('bio') ?? '';
          final String photoToUse = _profilePhotoUrl.isNotEmpty
              ? _profilePhotoUrl
              : (prefs.getString('userPhoto') ?? prefs.getString('profilePhoto') ?? '');

          return SafeArea(
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.arrow_back, color: Colors.black, size: 26),
                          onPressed: () => _handleBackPress(),
                        ),
                        IconButton(
                          icon: const Icon(Icons.qr_code_2_rounded, color: Colors.black87, size: 26),
                          tooltip: 'Your QR Code',
                          onPressed: () => showMyDdQrBottomSheet(context),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    // Centered Large Circle Avatar
                    Center(
                      child: Container(
                        width: 110,
                        height: 110,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: Color(0xFFE2E8F0),
                        ),
                        child: ClipOval(
                          child: (photoToUse.isNotEmpty &&
                                  photoToUse.startsWith('http') &&
                                  !photoToUse.contains('photo-1494790108377') &&
                                  !photoToUse.contains('photo-1568901346375'))
                              ? CachedNetworkImage(
                                  imageUrl: photoToUse,
                                  width: 110,
                                  height: 110,
                                  fit: BoxFit.cover,
                                  placeholder: (context, url) => const Center(
                                    child: SizedBox(
                                      width: 24,
                                      height: 24,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.5,
                                        color: Color(0xFFE9610B),
                                      ),
                                    ),
                                  ),
                                  errorWidget: (context, url, error) => const Center(
                                    child: Icon(Icons.person, size: 70, color: Color(0xFFCBD5E1)),
                                  ),
                                )
                              : (photoToUse.isNotEmpty && File(photoToUse).existsSync())
                                  ? Image.file(
                                      File(photoToUse),
                                      width: 110,
                                      height: 110,
                                      fit: BoxFit.cover,
                                    )
                                  : const Center(
                                      child: Icon(Icons.person, size: 70, color: Color(0xFFCBD5E1)),
                                    ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    // Username
                    Center(
                      child: Text(
                        name,
                        style: const TextStyle(
                          color: Color(0xFF0F172A),
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    // Phone / Subtitle
                    Center(
                      child: Text(
                        displayPhone,
                        style: const TextStyle(
                          color: Color(0xFF94A3B8),
                          fontSize: 14,
                          letterSpacing: 0.3,
                        ),
                      ),
                    ),
                    if (currentBio.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Center(
                        child: Text(
                          currentBio,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Color(0xFF64748B),
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),

                    // Buttons Row: [Edit profile] [Share profile] [QR Code]
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8.0),
                      child: Row(
                        children: [
                          Expanded(
                            child: GestureDetector(
                              onTap: () => _showCustomerEditProfile(
                                name,
                                phone,
                                email,
                              ),
                              child: Container(
                                height: 38,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFEFEFEF),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                alignment: Alignment.center,
                                child: const Text(
                                  'Edit profile',
                                  style: TextStyle(
                                    color: Colors.black87,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 14,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: GestureDetector(
                              onTap: _shareUserProfile,
                              child: Container(
                                height: 38,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFEFEFEF),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                alignment: Alignment.center,
                                child: const Text(
                                  'Share profile',
                                  style: TextStyle(
                                    color: Colors.black87,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 14,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          GestureDetector(
                            onTap: () => showMyDdQrBottomSheet(context),
                            child: Container(
                              height: 38,
                              width: 44,
                              decoration: BoxDecoration(
                                color: const Color(0xFFEFEFEF),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              alignment: Alignment.center,
                              child: const Icon(
                                Icons.qr_code_2_rounded,
                                color: Colors.black87,
                                size: 22,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),

                    // Quick Actions Row: Profile | Search | Notification | Options
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8.0),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          _buildQuickActionItem(
                            icon: Icons.person_outline_rounded,
                            label: 'Profile',
                            onTap: () => _showCustomerEditProfile(
                              name,
                              phone,
                              email,
                            ),
                          ),
                          Container(height: 28, width: 1, color: const Color(0xFFF1F5F9)),
                          _buildQuickActionItem(
                            icon: Icons.search_rounded,
                            label: 'Search',
                            onTap: () => _switchTab(2),
                          ),
                          Container(height: 28, width: 1, color: const Color(0xFFF1F5F9)),
                          _buildQuickActionItem(
                            icon: Icons.notifications_none_rounded,
                            label: 'Notification',
                            onTap: _showNotificationsModal,
                          ),
                          Container(height: 28, width: 1, color: const Color(0xFFF1F5F9)),
                          _buildQuickActionItem(
                            icon: Icons.more_horiz_rounded,
                            label: 'Options',
                            onTap: _showProfileOptionsBottomSheet,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Divider(color: Color(0xFFF1F5F9), height: 1, thickness: 1),

                    // Vertical Menu List Items
                    ValueListenableBuilder<DealSubscriptionStatus>(
                      valueListenable: DealSubscriptionService.instance.statusNotifier,
                      builder: (context, subStatus, _) {
                        final bool isSub = subStatus.hasValidActiveSubscription;
                        final bool isLocked = subStatus.isLocked;
                        final String badgeText = isSub
                            ? 'Unlimited · ${subStatus.daysRemaining}d'
                            : (isLocked
                                ? '£2 / month'
                                : '${subStatus.remainingFreeSwipes}/${subStatus.freeLimit} Free');
                        final Color badgeBg = isSub
                            ? const Color(0xFFECFDF5)
                            : (isLocked ? const Color(0xFFFEF2F2) : const Color(0xFFFFF7ED));
                        final Color badgeFg = isSub
                            ? const Color(0xFF047857)
                            : (isLocked ? const Color(0xFFDC2626) : const Color(0xFFE9610B));

                        return _buildCustomerMenuItem(
                          Icons.workspace_premium_rounded,
                          'Deal Swipes Pass',
                          () => showDealSubscriptionBottomSheet(context),
                          trailing: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: badgeBg,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: badgeFg.withValues(alpha: 0.25)),
                            ),
                            child: Text(
                              badgeText,
                              style: TextStyle(
                                color: badgeFg,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                    _buildCustomerMenuItem(
                      Icons.account_balance_wallet_outlined,
                      'My Wallet',
                      () => showMyWalletBottomSheet(context),
                    ),
                    _buildCustomerMenuItem(
                      Icons.history_rounded,
                      'History',
                      () => showPointsHistoryBottomSheet(context),
                    ),
                    _buildCustomerMenuItem(
                      Icons.card_giftcard_rounded,
                      'My Rewards',
                      () => showMyRewardsBottomSheet(context),
                    ),
                    _buildCustomerMenuItem(
                      Icons.qr_code_rounded,
                      'Your QR Code',
                      () => showMyDdQrBottomSheet(context),
                    ),
                    _buildCustomerMenuItem(
                      Icons.bookmark_border_rounded,
                      'Saved',
                      () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => const SavedReelsScreen()),
                        );
                      },
                    ),
                    _buildCustomerMenuItem(
                      Icons.notifications_none_rounded,
                      'Notification settings',
                      _showNotificationSettingsBottomSheet,
                    ),
                    _buildCustomerMenuItem(
                      Icons.shield_outlined,
                      'Account privacy',
                      _showAccountPrivacyBottomSheet,
                    ),
                    _buildCustomerMenuItem(
                      Icons.people_outline_rounded,
                      'Following',
                      _showCustomerFollowingBottomSheet,
                    ),
                    _buildCustomerMenuItem(
                      Icons.favorite_border_rounded,
                      'Favourites',
                      () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => FavouritesScreen(
                              homeFeedData: _homeFeedData,
                              reelsData: _reelsData,
                            ),
                          ),
                        );
                      },
                    ),
                    _buildCustomerMenuItem(
                      Icons.logout_rounded,
                      'Logout',
                      _showLogoutConfirmationDialog,
                    ),
                  ],
                ),
              ),
            ),
          );
        }
      },
    );
  }

  Widget _buildQuickActionItem({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: const Color(0xFF162D4A), size: 26),
              const SizedBox(height: 6),
              Text(
                label,
                style: const TextStyle(
                  color: Color(0xFF64748B),
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCustomerMenuItem(IconData icon, String title, VoidCallback onTap, {Widget? trailing}) {
    return Column(
      children: [
        InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16.0, horizontal: 8.0),
            child: Row(
              children: [
                Icon(icon, color: const Color(0xFF162D4A), size: 24),
                const SizedBox(width: 18),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      color: Color(0xFF0F172A),
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (trailing != null) ...[
                  trailing,
                  const SizedBox(width: 6),
                ],
                const Icon(
                  Icons.chevron_right_rounded,
                  color: Color(0xFFCBD5E1),
                  size: 22,
                ),
              ],
            ),
          ),
        ),
        const Divider(color: Color(0xFFF1F5F9), height: 1, thickness: 1),
      ],
    );
  }

  void _showNicknameDialog(String currentName) {
    final controller = TextEditingController(text: currentName);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Edit Nickname', style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
        content: TextField(
          controller: controller,
          autofocus: true,
          style: const TextStyle(color: Colors.black87),
          decoration: const InputDecoration(
            hintText: 'Enter your nickname',
            hintStyle: TextStyle(color: Colors.grey),
            focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: Color(0xFFE9610B), width: 2)),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFE9610B),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () async {
              final newName = controller.text.trim();
              if (newName.isNotEmpty) {
                final prefs = await SharedPreferences.getInstance();
                await prefs.setString('userName', newName);
                if (mounted) {
                  setState(() {
                    _profileName = newName;
                  });
                }
              }
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Save', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  void _shareUserProfile() async {
    final prefs = await SharedPreferences.getInstance();
    final name = prefs.getString('userName') ?? prefs.getString('username') ?? _profileName;
    final shareText = 'Check out @$name on Insta Marketing!\nhttps://baltreels.app/profile/$name';
    try {
      await Share.share(shareText);
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: shareText));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Profile link copied to clipboard!'),
            backgroundColor: Color(0xFF1E232C),
            duration: Duration(seconds: 2),
          ),
        );
      }
    }
  }

  void _showCustomerFollowingBottomSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (BuildContext ctx) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return Container(
              height: MediaQuery.of(context).size.height * 0.75,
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
                      color: const Color(0xFFCBD5E1),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Following',
                          style: TextStyle(
                            color: Color(0xFF0F172A),
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            '${_followingRestaurants.length}',
                            style: const TextStyle(
                              color: Color(0xFF64748B),
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Divider(color: Color(0xFFF1F5F9), height: 1),
                  Expanded(
                    child: _followingRestaurants.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(32.0),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Container(
                                    width: 72,
                                    height: 72,
                                    decoration: const BoxDecoration(
                                      color: Color(0xFFF8FAFC),
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      Icons.person_add_outlined,
                                      size: 36,
                                      color: Color(0xFF94A3B8),
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  const Text(
                                    'Not following anyone yet',
                                    style: TextStyle(
                                      color: Color(0xFF0F172A),
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  const Text(
                                    'Follow restaurants and creators to see their deals and reels.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: Color(0xFF64748B),
                                      fontSize: 13,
                                    ),
                                  ),
                                  const SizedBox(height: 20),
                                  ElevatedButton(
                                    onPressed: () {
                                      Navigator.pop(ctx);
                                      _switchTab(3);
                                    },
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFFE9610B),
                                      foregroundColor: Colors.white,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                                    ),
                                    child: const Text('Explore Restaurants'),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : ListView.separated(
                            physics: const BouncingScrollPhysics(),
                            itemCount: _followingRestaurants.length,
                            separatorBuilder: (_, __) => const Divider(
                              color: Color(0xFFF1F5F9),
                              height: 1,
                              indent: 72,
                            ),
                            itemBuilder: (context, index) {
                              final item = _followingRestaurants[index];
                              final username = (item['username'] ?? item['name'] ?? item['restaurantName'] ?? 'Restaurant').toString();
                              final category = (item['category'] ?? item['type'] ?? item['bio'] ?? 'Restaurant').toString();
                              String photo = (item['userPhoto'] ?? item['logo'] ?? '').toString().trim();
                              if (photo.isEmpty || !photo.startsWith('http') || photo.contains('photo-1568901346375')) {
                                for (final r in _registeredRestaurants) {
                                  final rName = (r['username'] ?? r['name'] ?? r['restaurantName'] ?? '').toString().trim().toLowerCase();
                                  if (rName.isNotEmpty && (rName == username.trim().toLowerCase() || rName.contains(username.trim().toLowerCase()) || username.trim().toLowerCase().contains(rName))) {
                                    final p = (r['userPhoto'] ?? r['logo'] ?? '').toString().trim();
                                    if (p.isNotEmpty && p.startsWith('http') && !p.contains('photo-1568901346375')) {
                                      photo = p;
                                      break;
                                    }
                                  }
                                }
                              }
                              final bool hasValidPhoto = photo.isNotEmpty &&
                                  photo.startsWith('http') &&
                                  !photo.contains('photo-1568901346375');

                              return ListTile(
                                leading: CircleAvatar(
                                  radius: 22,
                                  backgroundColor: const Color(0xFFE9610B).withOpacity(0.1),
                                  backgroundImage: hasValidPhoto
                                      ? NetworkImage(photo) as ImageProvider
                                      : const AssetImage('assets/icons/avatar_placeholder.png'),
                                ),
                                title: Text(
                                  username,
                                  style: const TextStyle(
                                    color: Color(0xFF0F172A),
                                    fontWeight: FontWeight.bold,
                                    fontSize: 15,
                                  ),
                                ),
                                subtitle: Text(
                                  category,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Color(0xFF64748B),
                                    fontSize: 12,
                                  ),
                                ),
                                trailing: OutlinedButton(
                                  onPressed: () async {
                                    final prefs = await SharedPreferences.getInstance();
                                    await prefs.setBool('following_$username', false);
                                    FeedPostFollowButton.globalFollowNotifier.value = {
                                      'username': username,
                                      'isFollowing': false,
                                      'userPhoto': photo,
                                    };
                                    setState(() {
                                      _followingRestaurants.removeAt(index);
                                    });
                                    setSheetState(() {});
                                    await _saveFollowingRestaurantsCache(
                                      prefs,
                                      _followingRestaurants,
                                    );
                                  },
                                  style: OutlinedButton.styleFrom(
                                    side: const BorderSide(color: Color(0xFFE2E8F0)),
                                    backgroundColor: const Color(0xFFF8FAFC),
                                    foregroundColor: const Color(0xFF0F172A),
                                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                                    minimumSize: const Size(80, 32),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                  ),
                                  child: const Text(
                                    'Following',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                onTap: () {
                                  Navigator.pop(ctx);
                                  final targetId = item['id'] is int ? item['id'] as int : int.tryParse(item['id']?.toString() ?? '');
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => BrandProfileScreen(
                                        brandName: username,
                                        brandLogo: photo,
                                        bio: item['bio'] ?? '',
                                        category: category,
                                        phone: item['phoneNumber'] ?? '',
                                        website: item['website'] ?? '',
                                        email: item['email'] ?? '',
                                        targetUserId: targetId,
                                        shopId: item['shopId']?.toString(),
                                        isRewardEnabled: item['isRewardEnabled'] != false && item['isRewardEnabled'] != 0,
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
      },
    );
  }

  void _showAccountPrivacyBottomSheet() {
    bool isPrivate = false;
    bool activityStatus = true;
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 24.0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.grey[300],
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Account Privacy',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(height: 20),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    activeColor: const Color(0xFFE9610B),
                    title: const Text(
                      'Private account',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Color(0xFF0F172A)),
                    ),
                    subtitle: const Text(
                      'When your account is public, your profile and posts can be seen by anyone.',
                      style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                    ),
                    value: isPrivate,
                    onChanged: (val) {
                      setSheetState(() => isPrivate = val);
                    },
                  ),
                  const Divider(height: 24),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    activeColor: const Color(0xFFE9610B),
                    title: const Text(
                      'Activity status',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Color(0xFF0F172A)),
                    ),
                    subtitle: const Text(
                      'Allow accounts you follow and anyone you message to see when you were last active.',
                      style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                    ),
                    value: activityStatus,
                    onChanged: (val) {
                      setSheetState(() => activityStatus = val);
                    },
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _showNotificationSettingsBottomSheet() {
    bool pushEnabled = true;
    bool chatAlerts = true;
    bool promoAlerts = false;
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 24.0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.grey[300],
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Notification Settings',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(height: 20),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    activeColor: const Color(0xFFE9610B),
                    title: const Text('Push notifications', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Color(0xFF0F172A))),
                    subtitle: const Text('Receive notifications for deals and updates', style: TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                    value: pushEnabled,
                    onChanged: (v) => setSheetState(() => pushEnabled = v),
                  ),
                  const Divider(height: 20),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    activeColor: const Color(0xFFE9610B),
                    title: const Text('Chat messages', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Color(0xFF0F172A))),
                    subtitle: const Text('Get notified when a restaurant replies to you', style: TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                    value: chatAlerts,
                    onChanged: (v) => setSheetState(() => chatAlerts = v),
                  ),
                  const Divider(height: 20),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    activeColor: const Color(0xFFE9610B),
                    title: const Text('Promotional alerts', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Color(0xFF0F172A))),
                    subtitle: const Text('Offers, discounts, and trending reels in your city', style: TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                    value: promoAlerts,
                    onChanged: (v) => setSheetState(() => promoAlerts = v),
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _showProfileOptionsBottomSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 20.0, horizontal: 16.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(color: Colors.grey[300], borderRadius: BorderRadius.circular(2)),
              ),
            ),
            const SizedBox(height: 16),
            ListTile(
              leading: const Icon(Icons.help_outline, color: Color(0xFF162D4A)),
              title: const Text('Help & Support', style: TextStyle(fontWeight: FontWeight.w600, color: Color(0xFF0F172A))),
              onTap: () {
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Support email: support@dealdioltd.com')));
              },
            ),
            ListTile(
              leading: const Icon(Icons.info_outline, color: Color(0xFF162D4A)),
              title: const Text('About Balt App', style: TextStyle(fontWeight: FontWeight.w600, color: Color(0xFF0F172A))),
              subtitle: const Text('Version 1.0.0', style: TextStyle(fontSize: 12, color: Colors.grey)),
              onTap: () => Navigator.pop(ctx),
            ),
            ListTile(
              leading: const Icon(Icons.share_outlined, color: Color(0xFF162D4A)),
              title: const Text('Share Balt App', style: TextStyle(fontWeight: FontWeight.w600, color: Color(0xFF0F172A))),
              onTap: () {
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Sharing Balt App...')));
              },
            ),
          ],
        ),
      ),
    );
  }

  bool get _isAdminUser {
    final email = _profileEmail.trim().toLowerCase();
    final name = _profileName.trim().toLowerCase();
    final role = _userRole.trim().toLowerCase();
    return email == 'admin123@gmail.com' ||
        email == 'admin123' ||
        name == 'admin123' ||
        email.startsWith('admin123@') ||
        role == 'admin';
  }

}
