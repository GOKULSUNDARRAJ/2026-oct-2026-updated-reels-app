import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:math';
import 'brand_profile_screen.dart';
import 'widgets/home_feed_utils.dart';

void showDealClaimBottomSheet(BuildContext context, Map<String, dynamic> dealData) {
  if (isDealExpiredNow(dealData)) {
    stripExpiredDealFields(dealData);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('This deal offer has expired.'),
        behavior: SnackBarBehavior.floating,
      ),
    );
    return;
  }
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (context) => DealClaimBottomSheet(dealData: dealData),
  );
}

void _triggerPartyConfettiAnimation(BuildContext context) {
  try {
    OverlayEntry? overlayEntry;
    overlayEntry = OverlayEntry(
      builder: (context) => FullPartyConfettiOverlay(
        onFinished: () {
          overlayEntry?.remove();
        },
      ),
    );
    Overlay.of(context).insert(overlayEntry);
  } catch (e) {
    debugPrint('Confetti overlay error: $e');
  }
}

class DealClaimBottomSheet extends StatefulWidget {
  final Map<String, dynamic> dealData;

  const DealClaimBottomSheet({Key? key, required this.dealData}) : super(key: key);

  @override
  State<DealClaimBottomSheet> createState() => _DealClaimBottomSheetState();
}

class _DealClaimBottomSheetState extends State<DealClaimBottomSheet> {
  bool _isClaimed = false;
  bool _isDragging = false;
  bool _isOwnShopDeal = false;
  double _dragPosition = 0.0;
  int _usedSwipes = 0;
  final double _buttonWidth = 70.0;
  final double _containerHeight = 58.0;

  int get _maxSwipes {
    final embedded = extractDealDataFromCaption(widget.dealData['caption']?.toString());
    final raw = widget.dealData['dealSwipeLimit'] ??
        widget.dealData['maxSwipes'] ??
        embedded['dealSwipeLimit'] ??
        embedded['maxSwipes'] ??
        1;
    final parsed = int.tryParse(raw.toString()) ?? 1;
    return parsed < 1 ? 1 : parsed;
  }

  String get _dealUniqueKey {
    final id = widget.dealData['id']?.toString() ?? widget.dealData['reelId']?.toString() ?? '';
    final shop = widget.dealData['username']?.toString() ??
        widget.dealData['shopName']?.toString() ??
        'shop';
    final title = widget.dealData['dealTitle']?.toString() ??
        widget.dealData['title']?.toString() ??
        'deal';
    return id.isNotEmpty ? 'deal_$id' : 'deal_${shop}_$title';
  }

  @override
  void initState() {
    super.initState();
    _checkAlreadyClaimed();
  }

  Future<void> _checkAlreadyClaimed() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final currentUser = (prefs.getString('userName') ?? prefs.getString('username') ?? 'guest').trim();
      final currentUserId = prefs.getInt('userId')?.toString() ?? '';
      final currentRole = (prefs.getString('userRole') ?? '').trim().toLowerCase();
      final sourceItem = widget.dealData['sourceItem'] is Map<String, dynamic>
          ? widget.dealData['sourceItem'] as Map<String, dynamic>
          : null;
      final dealOwnerName = (widget.dealData['username'] ??
              widget.dealData['shopName'] ??
              widget.dealData['brandName'] ??
              sourceItem?['username'] ??
              '')
          .toString()
          .trim();
      final dealOwnerId = (widget.dealData['userId'] ?? sourceItem?['userId'] ?? '').toString().trim();

      final bool isOwner = (SwipeTrackerService.isShopAdminApp) ||
          currentRole == 'shopowner' ||
          currentRole == 'shop' ||
          currentRole == 'admin' ||
          (currentUserId.isNotEmpty && dealOwnerId.isNotEmpty && currentUserId == dealOwnerId) ||
          (currentUser.isNotEmpty &&
              dealOwnerName.isNotEmpty &&
              currentUser.toLowerCase() == dealOwnerName.toLowerCase());

      if (isOwner) {
        if (mounted) {
          setState(() {
            _isOwnShopDeal = true;
            _usedSwipes = 0;
            _isClaimed = false;
          });
        }
        return;
      }

      final claimedList = prefs.getStringList('claimed_deals_$currentUser') ?? [];
      final countKey = 'claimed_count_${currentUser}_$_dealUniqueKey';
      int used = prefs.getInt(countKey) ?? (claimedList.contains(_dealUniqueKey) ? _maxSwipes : 0);
      if (used > _maxSwipes) used = _maxSwipes;
      if (mounted) {
        setState(() {
          _isOwnShopDeal = false;
          _usedSwipes = used;
          _isClaimed = _usedSwipes >= _maxSwipes;
        });
      }
    } catch (_) {}
  }

  Future<void> _markDealClaimed() async {
    if (_isOwnShopDeal || SwipeTrackerService.isShopAdminApp) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final currentUser = prefs.getString('userName') ?? 'guest';
      final countKey = 'claimed_count_${currentUser}_$_dealUniqueKey';
      final nextUsed = (_usedSwipes + 1).clamp(1, _maxSwipes);
      await prefs.setInt(countKey, nextUsed);
      _usedSwipes = nextUsed;

      if (_usedSwipes >= _maxSwipes) {
        final key = 'claimed_deals_$currentUser';
        final claimedList = List<String>.from(prefs.getStringList(key) ?? []);
        if (!claimedList.contains(_dealUniqueKey)) {
          claimedList.add(_dealUniqueKey);
          await prefs.setStringList(key, claimedList);
        }
      }
      await SwipeTrackerService.recordCompletedSwipe(
        widget.dealData,
        isDealClaimSwipe: true,
        sourceItem: widget.dealData['sourceItem'] is Map<String, dynamic>
            ? widget.dealData['sourceItem'] as Map<String, dynamic>
            : null,
      );
    } catch (_) {}
  }

  Future<void> _confirmAndClaimDeal(BuildContext context, double maxDrag, String shopName) async {
    if (_isOwnShopDeal || SwipeTrackerService.isShopAdminApp) return;
    HapticFeedback.mediumImpact();
    final int maxSwipes = _maxSwipes;
    final int nextSwipeNum = (_usedSwipes + 1).clamp(1, maxSwipes);
    final int remainingAfterThis = (maxSwipes - nextSwipeNum).clamp(0, maxSwipes);

    final bool? confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return Dialog(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
            side: const BorderSide(color: Color(0xFFE2E8F0), width: 1),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 24, 22, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF0F2),
                    shape: BoxShape.circle,
                    border: Border.all(color: const Color(0xFFFFB3C0), width: 1.5),
                  ),
                  child: const Icon(
                    Icons.storefront_rounded,
                    color: Color(0xFFEF0028),
                    size: 28,
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Claim Offer in Front of Shop?',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Color(0xFF0F172A),
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  maxSwipes <= 1
                      ? 'Please swipe and claim this offer only in front of the $shopName staff at the counter.\n\nYou can only swipe and redeem this deal once!'
                      : 'Please swipe and claim this offer only in front of the $shopName staff at the counter.\n\nSwipe $nextSwipeNum of $maxSwipes ($remainingAfterThis swipe${remainingAfterThis == 1 ? '' : 's'} remaining after this).',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Color(0xFF475569),
                    fontSize: 13.5,
                    height: 1.45,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.of(dialogContext).pop(false),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF334155),
                          side: const BorderSide(color: Color(0xFFCBD5E1)),
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: const Text(
                          'Not Yet',
                          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () => Navigator.of(dialogContext).pop(true),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFEF0028),
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: const Text(
                          'Yes, Claim Deal',
                          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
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

    if (!mounted) return;
    if (confirmed == true) {
      await _markDealClaimed();
      if (!mounted) return;
      final bool fullyClaimed = _usedSwipes >= _maxSwipes;
      setState(() {
        _isClaimed = fullyClaimed;
        _dragPosition = fullyClaimed ? maxDrag : 0.0;
        _isDragging = false;
      });
      _triggerPartyConfettiAnimation(context);
    } else {
      setState(() {
        _dragPosition = 0;
        _isDragging = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final embedded = extractDealDataFromCaption(widget.dealData['caption']?.toString());
    final mergedDeal = <String, dynamic>{
      ...embedded,
      ...widget.dealData,
    };

    final offerType = (mergedDeal['offerType'] ?? 'Flat off').toString().trim();
    final offerBadge = (mergedDeal['offerBadge'] ??
            (offerType.isNotEmpty
                ? 'LIMITED TIME · ${offerType.toUpperCase()}'
                : 'LIMITED TIME'))
        .toString()
        .trim();
    final title = mergedDeal['dealTitle']?.toString() ??
        mergedDeal['title']?.toString() ??
        'Flat off · Chicken Tikka Masala';
    final product = mergedDeal['buyProduct']?.toString() ??
        mergedDeal['productName']?.toString() ??
        mergedDeal['buy_product']?.toString() ??
        'Chicken Tikka Masala';
    final price = (mergedDeal['offerPrice'] ??
            mergedDeal['dealPrice'] ??
            mergedDeal['price'] ??
            '₹17.00')
        .toString();
    final originalPrice = (mergedDeal['originalPrice'] ?? '')
        .toString()
        .trim();
    final discount = (mergedDeal['discount'] ?? '')
        .toString()
        .trim();
    final extraDetail = (mergedDeal['extraDetail'] ?? '').toString().trim();
    final availableThrough = (mergedDeal['availableThrough'] ?? '').toString().trim();
    final description = mergedDeal['dealDescription']?.toString() ??
        mergedDeal['description']?.toString() ??
        'A feast of favourites, made for sharing. $title on $product. Terms apply.';

    // Dynamic Shop Details
    final rawShop = mergedDeal['username']?.toString() ??
        mergedDeal['userName']?.toString() ??
        mergedDeal['name']?.toString() ??
        mergedDeal['shopName']?.toString();
    final shopName = (rawShop != null && rawShop.trim().isNotEmpty) ? rawShop.trim() : 'Balt Shop';

    final userPhoto = mergedDeal['userPhoto']?.toString() ??
        mergedDeal['user_photo']?.toString() ??
        mergedDeal['profilePic']?.toString() ??
        mergedDeal['user_image']?.toString() ??
        '';

    final rawLocation = mergedDeal['location']?.toString() ??
        mergedDeal['city']?.toString() ??
        '1.2 miles away';
    final locationSub = availableThrough.isNotEmpty
        ? '$rawLocation · $availableThrough'
        : (rawLocation.contains('Sponsored')
            ? rawLocation
            : '$rawLocation · Sponsored deal');

    final rawExpiry = (mergedDeal['dealExpiryDateTime'] ??
            mergedDeal['dealExpiry'] ??
            mergedDeal['expiryDate'] ??
            '')
        .toString()
        .trim();
    final parsedExpiryDt = parseDealExpiryDateTime(rawExpiry);
    final expiry = parsedExpiryDt != null ? formatDealExpiryDisplay(parsedExpiryDt) : rawExpiry;

    String formattedPrice = price.trim().replaceAll('£', '₹');
    if (formattedPrice.isNotEmpty &&
        !formattedPrice.startsWith('₹') &&
        !formattedPrice.startsWith(r'$') &&
        RegExp(r'^\d').hasMatch(formattedPrice)) {
      formattedPrice = '₹$formattedPrice';
    }
    if (formattedPrice.isEmpty) formattedPrice = '₹17.00';

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.only(topLeft: Radius.circular(24), topRight: Radius.circular(24)),
      ),
      padding: const EdgeInsets.all(18).copyWith(bottom: MediaQuery.of(context).padding.bottom + 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Top Drag Handle
          Center(
            child: Container(
              width: 44,
              height: 5,
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                color: Colors.grey[300],
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),

          // FULL Live Customer Preview Card with Dynamic Shop Details
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.grey[200]!),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.08),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Top Gradient Header
                Container(
                  padding: const EdgeInsets.only(top: 26, left: 18, right: 18, bottom: 20),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Color(0xFF5A0A18),
                        Color(0xFF2C040C),
                      ],
                    ),
                  ),
                  child: Stack(
                    children: [
                      // Sun Graphic Background Accent
                      Positioned(
                        right: -20,
                        top: -15,
                        child: Container(
                          width: 140,
                          height: 140,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: const Color(0xFFF1AE3E).withOpacity(0.35),
                            border: Border.all(color: const Color(0xFFC41634).withOpacity(0.4), width: 14),
                          ),
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFAD055),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  offerBadge,
                                  style: const TextStyle(
                                    color: Color(0xFF33060E),
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    letterSpacing: 0.4,
                                  ),
                                ),
                              ),
                              if (discount.isNotEmpty)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF10B981),
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Text(
                                    discount,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      letterSpacing: 0.3,
                                    ),
                                  ),
                                ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                decoration: BoxDecoration(
                                  color: Colors.white.withOpacity(0.18),
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(color: Colors.white30),
                                ),
                                child: Text(
                                  _isOwnShopDeal
                                      ? 'LIMIT: $_maxSwipes ${_maxSwipes == 1 ? 'SWIPE' : 'SWIPES'}'
                                      : 'SWIPES: $_usedSwipes/$_maxSwipes',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    letterSpacing: 0.3,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Text(
                            title,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                              height: 1.1,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  '$product · $formattedPrice',
                                  style: const TextStyle(
                                    color: Color(0xFFF5C6CE),
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (originalPrice.isNotEmpty) ...[
                                const SizedBox(width: 6),
                                Text(
                                  originalPrice,
                                  style: const TextStyle(
                                    color: Colors.white54,
                                    fontSize: 12,
                                    decoration: TextDecoration.lineThrough,
                                  ),
                                ),
                              ],
                            ],
                          ),
                          if (extraDetail.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              extraDetail,
                              style: const TextStyle(
                                color: Color(0xFFFDE68A),
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),

                // Card Body
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Shop Details Row (Avatar + Shop Name + Location Subtitle)
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => BrandProfileScreen(
                                brandName: shopName,
                                brandLogo: userPhoto,
                                bio: 'Fresh deals & unique offers from $shopName.',
                                category: 'American- Fried Chicken',
                                phone: '',
                                website: 'www.${shopName.toLowerCase().replaceAll(' ', '')}.com',
                                email: '',
                              ),
                            ),
                          );
                        },
                        child: Row(
                          children: [
                            userPhoto.isNotEmpty
                                ? Container(
                                    width: 38,
                                    height: 38,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: const Color(0xFFFFF5F7),
                                      border: Border.all(color: Colors.grey[200]!),
                                      image: DecorationImage(
                                        image: NetworkImage(userPhoto),
                                        fit: BoxFit.cover,
                                      ),
                                    ),
                                  )
                                : Container(
                                    width: 38,
                                    height: 38,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: const Color(0xFFFFF5F7),
                                      border: Border.all(color: Colors.grey[200]!),
                                    ),
                                    child: const Center(
                                      child: Icon(
                                        Icons.soup_kitchen_outlined,
                                        color: Color(0xFFB8122E),
                                        size: 20,
                                      ),
                                    ),
                                  ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    shopName,
                                    style: const TextStyle(
                                      color: Color(0xFF1F291F),
                                      fontSize: 14,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  Text(
                                    locationSub,
                                    style: const TextStyle(
                                      color: Color(0xFF7A8A7A),
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Description Text
                      Text(
                        description,
                        style: const TextStyle(
                          color: Color(0xFF3A4A3A),
                          fontSize: 13,
                          height: 1.4,
                        ),
                      ),
                      if (expiry.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          'Expiry on: $expiry',
                          style: const TextStyle(
                            color: Color(0xFFE53935),
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),

                      // In-Store Swipe Instruction Box
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                        decoration: BoxDecoration(
                          color: _isOwnShopDeal
                              ? const Color(0xFFEFF6FF)
                              : ((_isClaimed || _usedSwipes > 0) ? const Color(0xFFECFDF5) : const Color(0xFFFFF0F2)),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: _isOwnShopDeal
                                ? const Color(0xFFBFDBFE)
                                : ((_isClaimed || _usedSwipes > 0) ? const Color(0xFFA7F3D0) : const Color(0xFFFFB3C0)),
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              _isOwnShopDeal
                                  ? Icons.visibility_outlined
                                  : ((_isClaimed || _usedSwipes > 0) ? Icons.verified_rounded : Icons.storefront_rounded),
                              color: _isOwnShopDeal
                                  ? const Color(0xFF1D4ED8)
                                  : ((_isClaimed || _usedSwipes > 0) ? const Color(0xFF059669) : const Color(0xFFEF0028)),
                              size: 20,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _isOwnShopDeal
                                        ? 'Shop Deal Preview · ${_maxSwipes == 1 ? '1-Time Swipe' : '$_maxSwipes Swipes / User'}'
                                        : (_isClaimed
                                            ? 'Offer Redeemed ($_usedSwipes/$_maxSwipes Swipes Used)'
                                            : (_usedSwipes > 0
                                                ? 'Swiped $_usedSwipes/$_maxSwipes · ${_maxSwipes - _usedSwipes} Swipe(s) Left'
                                                : 'Claim in Front of Shop Only · ${_maxSwipes == 1 ? '1-Time Swipe' : '$_maxSwipes Swipes Allowed'}')),
                                    style: TextStyle(
                                      color: _isOwnShopDeal
                                          ? const Color(0xFF1E3A8A)
                                          : ((_isClaimed || _usedSwipes > 0) ? const Color(0xFF065F46) : const Color(0xFF99001A)),
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    _isOwnShopDeal
                                        ? 'Only customers using the RedCherry app can swipe & claim this deal. Self-swipes from the shop account are disabled and not counted in analytics.'
                                        : (_isClaimed
                                            ? 'Show this screen to the shop staff. All $_maxSwipes allowed swipe(s) for this deal have been used.'
                                            : (_usedSwipes > 0
                                                ? 'Show this screen to the shop staff! You still have ${_maxSwipes - _usedSwipes} swipe(s) remaining on this deal.'
                                                : 'Please swipe only in front of the shop staff at the counter. You can swipe to claim this offer up to $_maxSwipes time${_maxSwipes == 1 ? '' : 's'}!')),
                                    style: TextStyle(
                                      color: _isOwnShopDeal
                                          ? const Color(0xFF1D4ED8)
                                          : ((_isClaimed || _usedSwipes > 0) ? const Color(0xFF047857) : const Color(0xFFC40020)),
                                      fontSize: 11.5,
                                      height: 1.35,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Live Swipe Warning Banner when user starts dragging the swipe handle
          AnimatedSize(
            duration: const Duration(milliseconds: 180),
            child: (!_isOwnShopDeal && _isDragging && !_isClaimed)
                ? Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF2F2),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFFECACA)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.info_outline_rounded, color: Color(0xFFDC2626), size: 18),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _maxSwipes <= 1
                                ? 'Swipe only in front of the shop! You can only swipe this offer once.'
                                : 'Swipe only in front of the shop! (Swipe ${_usedSwipes + 1} of $_maxSwipes)',
                            style: const TextStyle(
                              color: Color(0xFFB91C1C),
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                : const SizedBox.shrink(),
          ),

          // Swipe to Claim Action Button (Preview Only for Shop Owners)
          _buildSwipeWidget(context, shopName),
        ],
      ),
    );
  }

  Widget _buildSwipeWidget(BuildContext context, String shopName) {
    final int maxSwipes = _maxSwipes;
    if (_isOwnShopDeal || SwipeTrackerService.isShopAdminApp) {
      return GestureDetector(
        onTap: () {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              backgroundColor: const Color(0xFF1E293B),
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              content: const Text(
                'Preview only — customers swipe & claim this deal in RedCherry.',
                style: TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
            ),
          );
        },
        child: Container(
          width: double.infinity,
          height: _containerHeight,
          decoration: BoxDecoration(
            color: const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFCBD5E1)),
          ),
          child: const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.storefront_rounded, color: Color(0xFF475569), size: 20),
              SizedBox(width: 8),
              Text(
                'Your Shop Deal · Preview Only',
                style: TextStyle(color: Color(0xFF334155), fontSize: 14.5, fontWeight: FontWeight.w800),
              ),
            ],
          ),
        ),
      );
    }
    if (_isClaimed) {
      return GestureDetector(
        onTap: () {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              backgroundColor: const Color(0xFF1E293B),
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              content: Text(
                'All $maxSwipes allowed swipe(s) for this deal have been used! Show this claimed screen at the shop counter.',
                style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
            ),
          );
        },
        child: Container(
          width: double.infinity,
          height: _containerHeight,
          decoration: BoxDecoration(
            color: const Color(0xFF0B6638),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.check_circle_outline, color: Colors.white, size: 24),
              const SizedBox(width: 8),
              Text(
                "Deal Claimed! 🎉 (Swiped $_usedSwipes/$maxSwipes)",
                style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ],
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxDrag = constraints.maxWidth - _buttonWidth - 4;
        final int remaining = (maxSwipes - _usedSwipes).clamp(1, maxSwipes);

        return Container(
          width: double.infinity,
          height: _containerHeight,
          decoration: BoxDecoration(
            color: const Color(0xFFEF0028),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Stack(
            children: [
              Center(
                child: Padding(
                  padding: const EdgeInsets.only(left: 56, right: 12),
                  child: Text(
                    _isDragging
                        ? "Swipe in front of shop (${_usedSwipes + 1}/$maxSwipes)"
                        : (_usedSwipes > 0
                            ? "Swipe again ($_usedSwipes/$maxSwipes used · $remaining left)"
                            : (maxSwipes > 1
                                ? "Swipe to claim deal ($maxSwipes swipes allowed)"
                                : "Swipe to claim deal")),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
              Positioned(
                left: _dragPosition + 2,
                top: 2,
                bottom: 2,
                child: GestureDetector(
                  onHorizontalDragStart: (_) {
                    setState(() {
                      _isDragging = true;
                    });
                  },
                  onHorizontalDragUpdate: (details) {
                    setState(() {
                      _isDragging = true;
                      _dragPosition += details.delta.dx;
                      if (_dragPosition < 0) _dragPosition = 0;
                      if (_dragPosition > maxDrag) _dragPosition = maxDrag;
                    });
                  },
                  onHorizontalDragEnd: (details) {
                    if (_dragPosition > maxDrag * 0.75) {
                      _confirmAndClaimDeal(context, maxDrag, shopName);
                    } else {
                      setState(() {
                        _dragPosition = 0;
                        _isDragging = false;
                      });
                    }
                  },
                  child: Container(
                    width: _buttonWidth,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Center(
                      child: Icon(Icons.keyboard_double_arrow_right, color: Color(0xFFEF0028), size: 32),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// FULL PARTY CONFETTI ANIMATION OVERLAY
class ConfettiParticle {
  double x;
  double y;
  double vx;
  double vy;
  double size;
  Color color;
  double rotation;
  double rotationSpeed;
  int shape;

  ConfettiParticle({
    required this.x,
    required this.y,
    required this.vx,
    required this.vy,
    required this.size,
    required this.color,
    required this.rotation,
    required this.rotationSpeed,
    required this.shape,
  });
}

class FullPartyConfettiOverlay extends StatefulWidget {
  final VoidCallback? onFinished;

  const FullPartyConfettiOverlay({Key? key, this.onFinished}) : super(key: key);

  @override
  State<FullPartyConfettiOverlay> createState() => _FullPartyConfettiOverlayState();
}

class _FullPartyConfettiOverlayState extends State<FullPartyConfettiOverlay>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  final List<ConfettiParticle> _particles = [];
  final Random _random = Random();

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 1500),
      vsync: this,
    );

    _spawnParticles();

    _controller.addListener(() {
      _updateParticles();
    });

    _controller.forward().then((_) {
      if (mounted && widget.onFinished != null) {
        widget.onFinished!();
      }
    });
  }

  void _spawnParticles() {
    final colors = [
      const Color(0xFFFFD700), // Gold
      const Color(0xFFFF4081), // Pink
      const Color(0xFF00E676), // Emerald Green
      const Color(0xFF00B0FF), // Sky Blue
      const Color(0xFFFF9100), // Orange
      const Color(0xFFD500F9), // Purple
      const Color(0xFFFF1744), // Bright Red
    ];

    // Spawn 120 festive confetti particles bursting upwards
    for (int i = 0; i < 120; i++) {
      final angle = _random.nextDouble() * pi * 0.9 + (pi * 0.05);
      final speed = _random.nextDouble() * 14 + 6;
      _particles.add(
        ConfettiParticle(
          x: 0.5 + (_random.nextDouble() * 0.4 - 0.2),
          y: 0.55,
          vx: cos(angle) * (speed * 0.015),
          vy: -sin(angle) * (speed * 0.024),
          size: _random.nextDouble() * 9 + 6,
          color: colors[_random.nextInt(colors.length)],
          rotation: _random.nextDouble() * pi * 2,
          rotationSpeed: (_random.nextDouble() - 0.5) * 0.25,
          shape: _random.nextInt(4),
        ),
      );
    }
  }

  void _updateParticles() {
    const dt = 0.016;
    const gravity = 0.012;

    setState(() {
      for (var p in _particles) {
        p.x += p.vx;
        p.y += p.vy;
        p.vy += gravity * dt;
        p.vx *= 0.98;
        p.rotation += p.rotationSpeed;
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: CustomPaint(
        size: Size.infinite,
        painter: ConfettiPainter(particles: _particles),
      ),
    );
  }
}

class ConfettiPainter extends CustomPainter {
  final List<ConfettiParticle> particles;

  ConfettiPainter({required this.particles});

  @override
  void paint(Canvas canvas, Size size) {
    for (var p in particles) {
      final px = p.x * size.width;
      final py = p.y * size.height;

      if (px < -20 || px > size.width + 20 || py > size.height + 50) continue;

      canvas.save();
      canvas.translate(px, py);
      canvas.rotate(p.rotation);

      final paint = Paint()
        ..color = p.color
        ..style = PaintingStyle.fill;

      if (p.shape == 0) {
        canvas.drawCircle(Offset.zero, p.size / 2, paint);
      } else if (p.shape == 1) {
        canvas.drawRect(
          Rect.fromCenter(center: Offset.zero, width: p.size, height: p.size * 0.5),
          paint,
        );
      } else if (p.shape == 2) {
        final path = Path();
        path.moveTo(0, -p.size / 2);
        path.lineTo(p.size / 3, 0);
        path.lineTo(0, p.size / 2);
        path.lineTo(-p.size / 3, 0);
        path.close();
        canvas.drawPath(path, paint);
      } else {
        canvas.drawOval(
          Rect.fromCenter(center: Offset.zero, width: p.size * 1.3, height: p.size * 0.4),
          paint,
        );
      }

      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant ConfettiPainter oldDelegate) => true;
}
