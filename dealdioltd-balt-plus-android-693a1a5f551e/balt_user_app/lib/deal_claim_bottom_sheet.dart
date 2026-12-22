import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:math';
import 'dart:ui';
import 'brand_profile_screen.dart';
import 'services/deal_subscription_service.dart';
import 'services/saved_reels_service.dart';
import 'widgets/deal_subscription_bottom_sheet.dart';
import 'widgets/home_feed_utils.dart';
import 'widgets/home_feed_widgets.dart';

/// Reactive in-memory + SharedPreferences tracker for deals the current user has already claimed.
/// Keeps Home Feed banners, Reels Claim pills, and DealClaimBottomSheet instantaneously in sync.
class DealClaimStateTracker {
  DealClaimStateTracker._();

  static final ValueNotifier<int> versionNotifier = ValueNotifier<int>(0);
  static String _loadedUser = '';
  static final Set<String> _claimedKeys = <String>{};
  static final Map<String, int> _usedSwipesByKey = <String, int>{};
  static int _syncedSwipedDealsCount = 0;

  static int get swipedDealsCountSync {
    final localCount = _claimedKeys.length > _usedSwipesByKey.length
        ? _claimedKeys.length
        : _usedSwipesByKey.length;
    return _syncedSwipedDealsCount > localCount ? _syncedSwipedDealsCount : localCount;
  }

  /// Clears all in-memory claim state (MUST be called on Logout & Account Switch).
  static void clearSessionCache() {
    _loadedUser = '';
    _claimedKeys.clear();
    _usedSwipesByKey.clear();
    _syncedSwipedDealsCount = 0;
    versionNotifier.value++;
  }

  static void updateSyncedSwipedDealsCount(int count) {
    if (count != _syncedSwipedDealsCount) {
      _syncedSwipedDealsCount = count;
      versionNotifier.value++;
    }
  }

  static Future<String> resolveCurrentUserKey([SharedPreferences? prefs]) async {
    final identity = await UserAccountIdentity.resolve(prefs);
    return identity.userKey;
  }

  static Future<List<Map<String, dynamic>>> loadLocalSwipedDeals() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final currentUser = await resolveCurrentUserKey(prefs);
      if (currentUser == 'guest') return <Map<String, dynamic>>[];
      final raw = prefs.getString('swiped_reel_deals_v2_$currentUser');
      if (raw == null || raw.isEmpty) return <Map<String, dynamic>>[];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return <Map<String, dynamic>>[];
      return decoded
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    } catch (_) {
      return <Map<String, dynamic>>[];
    }
  }

  static Future<void> saveLocalSwipedDeal(
    Map<String, dynamic> dealData,
    int usedSwipes,
    int maxSwipes,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final currentUser = await resolveCurrentUserKey(prefs);
      if (currentUser == 'guest') return;
      final key = 'swiped_reel_deals_v2_$currentUser';
      final existing = await loadLocalSwipedDeals();
      final dealKey = resolveDealKey(dealData);
      final sourceMap = dealData['sourceItem'] is Map
          ? Map<String, dynamic>.from(dealData['sourceItem'] as Map)
          : null;

      final entry = <String, dynamic>{
        'id': dealData['id'] ?? dealData['serverId'] ?? dealData['reelId'] ?? sourceMap?['id'],
        'serverId': dealData['serverId'] ?? dealData['id'] ?? sourceMap?['serverId'],
        'reelId': dealData['reelId'] ?? dealData['id'] ?? sourceMap?['id'],
        'type': (dealData['type'] ?? sourceMap?['type'] ?? 'REEL').toString(),
        'username': (dealData['username'] ?? dealData['shopName'] ?? sourceMap?['username'] ?? 'Shop').toString(),
        'shopName': (dealData['shopName'] ?? dealData['username'] ?? sourceMap?['username'] ?? 'Shop').toString(),
        'userPhoto': (dealData['userPhoto'] ?? dealData['profilePic'] ?? sourceMap?['userPhoto'] ?? '').toString(),
        'userId': dealData['userId'] ?? sourceMap?['userId'],
        'shopId': (dealData['shopId'] ?? sourceMap?['shopId'] ?? '').toString(),
        'imageUrl': (dealData['imageUrl'] ?? sourceMap?['imageUrl'] ?? '').toString(),
        'videoUrl': (dealData['videoUrl'] ?? sourceMap?['videoUrl'] ?? '').toString(),
        'thumbnailUrl': (dealData['thumbnailUrl'] ?? sourceMap?['thumbnailUrl'] ?? '').toString(),
        'caption': (dealData['caption'] ?? sourceMap?['caption'] ?? '').toString(),
        'dealTitle': (dealData['dealTitle'] ?? dealData['title'] ?? '').toString(),
        'dealDescription': (dealData['dealDescription'] ?? dealData['description'] ?? '').toString(),
        'dealType': (dealData['dealType'] ?? '').toString(),
        'dealCode': (dealData['dealCode'] ?? '').toString(),
        'dealExpiry': (dealData['dealExpiry'] ?? '').toString(),
        'dealSwipeLimit': maxSwipes,
        'dealSwipeCount': usedSwipes,
        'swipedAt': DateTime.now().toIso8601String(),
        'hasDeal': true,
      };

      existing.removeWhere((item) => resolveDealKey(item) == dealKey);
      existing.insert(0, entry);
      if (existing.length > 100) {
        existing.removeRange(100, existing.length);
      }
      await prefs.setString(key, jsonEncode(existing));
      if (existing.length > _syncedSwipedDealsCount) {
        _syncedSwipedDealsCount = existing.length;
      }
      versionNotifier.value++;
    } catch (_) {}
  }

  static int resolveMaxSwipes(Map<String, dynamic> dealData) {
    final embedded = extractDealDataFromCaption(dealData['caption']?.toString());
    final raw = dealData['dealSwipeLimit'] ??
        dealData['maxSwipes'] ??
        embedded['dealSwipeLimit'] ??
        embedded['maxSwipes'] ??
        1;
    final parsed = int.tryParse(raw.toString()) ?? 1;
    return parsed < 1 ? 1 : parsed;
  }

  static String resolveDealKey(Map<String, dynamic> dealData) {
    final id = (dealData['id'] ?? dealData['serverId'] ?? dealData['reelId'] ?? '')
        .toString()
        .trim();
    if (id.isNotEmpty && id != 'null') return 'deal_$id';
    final shop = (dealData['username'] ?? dealData['shopName'] ?? 'shop').toString();
    final title = (dealData['dealTitle'] ?? dealData['title'] ?? 'deal').toString();
    return 'deal_${shop}_$title';
  }

  static Future<void> init({bool force = false}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final currentUser = await resolveCurrentUserKey(prefs);
      if (!force && _loadedUser == currentUser && (_claimedKeys.isNotEmpty || _usedSwipesByKey.isNotEmpty)) {
        return;
      }
      final bool accountChanged = _loadedUser != currentUser;
      _loadedUser = currentUser;
      _claimedKeys.clear();
      _usedSwipesByKey.clear();
      if (accountChanged || force) {
        _syncedSwipedDealsCount = 0;
      }

      if (currentUser != 'guest') {
        final claimedList = prefs.getStringList('claimed_deals_v2_$currentUser') ?? [];
        _claimedKeys.addAll(claimedList);

        final countPrefix = 'claimed_count_v2_${currentUser}_';
        for (final key in prefs.getKeys()) {
          if (key.startsWith(countPrefix)) {
            final dealKey = key.substring(countPrefix.length);
            final count = prefs.getInt(key) ?? 0;
            if (count > 0) {
              _usedSwipesByKey[dealKey] = count;
            }
          }
        }
      }
      versionNotifier.value++;
    } catch (_) {}
  }

  static int getUsedSwipesSync(Map<String, dynamic> dealData) {
    final key = resolveDealKey(dealData);
    final maxSwipes = resolveMaxSwipes(dealData);
    final int stored = _usedSwipesByKey[key] ?? (_claimedKeys.contains(key) ? maxSwipes : 0);
    return stored > maxSwipes ? maxSwipes : stored;
  }

  static bool isDealClaimedSync(Map<String, dynamic> dealData) {
    final key = resolveDealKey(dealData);
    if (_claimedKeys.contains(key)) return true;
    final maxSwipes = resolveMaxSwipes(dealData);
    return (_usedSwipesByKey[key] ?? 0) >= maxSwipes;
  }

  static void markClaimProgress(String dealKey, int usedSwipes, int maxSwipes) {
    _usedSwipesByKey[dealKey] = usedSwipes;
    if (usedSwipes >= maxSwipes) {
      _claimedKeys.add(dealKey);
    }
    versionNotifier.value++;
  }
}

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
  double _dragPosition = 0.0;
  int _usedSwipes = 0;
  final double _buttonWidth = 70.0;
  final double _containerHeight = 58.0;

  int get _maxSwipes => DealClaimStateTracker.resolveMaxSwipes(widget.dealData);

  String get _dealUniqueKey => DealClaimStateTracker.resolveDealKey(widget.dealData);

  @override
  void initState() {
    super.initState();
    _usedSwipes = DealClaimStateTracker.getUsedSwipesSync(widget.dealData);
    _isClaimed = DealClaimStateTracker.isDealClaimedSync(widget.dealData);
    _checkAlreadyClaimed();
    DealSubscriptionService.instance.init(forceRemote: true);
  }

  Future<void> _checkAlreadyClaimed() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final currentUser = await DealClaimStateTracker.resolveCurrentUserKey(prefs);
      final claimedList = currentUser == 'guest'
          ? <String>[]
          : (prefs.getStringList('claimed_deals_v2_$currentUser') ?? []);
      final countKey = 'claimed_count_v2_${currentUser}_$_dealUniqueKey';
      int used = currentUser == 'guest'
          ? 0
          : (prefs.getInt(countKey) ?? (claimedList.contains(_dealUniqueKey) ? _maxSwipes : 0));
      if (used > _maxSwipes) used = _maxSwipes;
      DealClaimStateTracker.markClaimProgress(_dealUniqueKey, used, _maxSwipes);
      if (mounted) {
        setState(() {
          _usedSwipes = used;
          _isClaimed = _usedSwipes >= _maxSwipes;
        });
      }
    } catch (_) {}
  }

  Future<void> _markDealClaimed() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final currentUser = await DealClaimStateTracker.resolveCurrentUserKey(prefs);
      final countKey = 'claimed_count_v2_${currentUser}_$_dealUniqueKey';
      final nextUsed = (_usedSwipes + 1).clamp(1, _maxSwipes);
      if (currentUser != 'guest') {
        await prefs.setInt(countKey, nextUsed);
      }
      _usedSwipes = nextUsed;

      if (_usedSwipes >= _maxSwipes && currentUser != 'guest') {
        final key = 'claimed_deals_v2_$currentUser';
        final claimedList = List<String>.from(prefs.getStringList(key) ?? []);
        if (!claimedList.contains(_dealUniqueKey)) {
          claimedList.add(_dealUniqueKey);
          await prefs.setStringList(key, claimedList);
        }
      }
      DealClaimStateTracker.markClaimProgress(_dealUniqueKey, _usedSwipes, _maxSwipes);
      await DealClaimStateTracker.saveLocalSwipedDeal(widget.dealData, _usedSwipes, _maxSwipes);
      final sourceMap = widget.dealData['sourceItem'] is Map<String, dynamic>
          ? widget.dealData['sourceItem'] as Map<String, dynamic>
          : null;
      await SwipeTrackerService.recordCompletedSwipe(
        widget.dealData,
        isDealClaimSwipe: true,
        sourceItem: sourceMap,
      );
      await DealSubscriptionService.instance.recordDealSwipe();

      // Auto-follow the shop on first deal swipe if the user isn't already following it
      final shopName = (widget.dealData['username'] ??
              widget.dealData['userName'] ??
              widget.dealData['shopName'] ??
              sourceMap?['username'] ??
              sourceMap?['userName'] ??
              '')
          .toString()
          .trim();
      final userPhoto = (widget.dealData['userPhoto'] ??
              widget.dealData['user_photo'] ??
              widget.dealData['profilePic'] ??
              sourceMap?['userPhoto'] ??
              sourceMap?['user_photo'] ??
              '')
          .toString()
          .trim();
      final dynamic rawUid = widget.dealData['userId'] ??
          widget.dealData['user_id'] ??
          sourceMap?['userId'] ??
          sourceMap?['user_id'];
      final int? targetUid = rawUid is int
          ? rawUid
          : int.tryParse(rawUid?.toString() ?? '');
      final String shopId = (widget.dealData['shopId'] ??
              widget.dealData['shop_id'] ??
              sourceMap?['shopId'] ??
              sourceMap?['shop_id'] ??
              '')
          .toString()
          .trim();
      if (shopName.isNotEmpty) {
        FeedPostFollowButton.autoFollowShopOnDealSwipe(
          shopUsername: shopName,
          userPhoto: userPhoto,
          targetUserId: targetUid,
          shopId: shopId,
        );
      }
    } catch (_) {}
  }

  Future<void> _confirmAndClaimDeal(BuildContext context, double maxDrag, String shopName) async {
    HapticFeedback.mediumImpact();
    if (DealSubscriptionService.instance.isLocked) {
      if (mounted) {
        setState(() {
          _dragPosition = 0;
          _isDragging = false;
        });
      }
      await showDealSubscriptionBottomSheet(context, triggeredByLimit: true);
      return;
    }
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
        .trim()
        .replaceAll('£', '₹');
    final discount = (mergedDeal['discount'] ?? '')
        .toString()
        .trim()
        .replaceAll('£', '₹');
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

    return ValueListenableBuilder<DealSubscriptionStatus>(
      valueListenable: DealSubscriptionService.instance.statusNotifier,
      builder: (context, subStatus, _) {
        final bool isDealLocked = subStatus.isLocked && !_isClaimed;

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
                          if (isDealLocked)
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const SizedBox(height: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFAD055),
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.lock_rounded, color: Color(0xFF33060E), size: 12),
                                      SizedBox(width: 4),
                                      Text(
                                        'EXCLUSIVE DEAL · DETAILS LOCKED',
                                        style: TextStyle(
                                          color: Color(0xFF33060E),
                                          fontSize: 10,
                                          fontWeight: FontWeight.bold,
                                          letterSpacing: 0.4,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 14),
                                // Blurred placeholder bars representing hidden offer details
                                ImageFiltered(
                                  imageFilter: ImageFilter.blur(sigmaX: 5, sigmaY: 5),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Container(
                                        width: 210,
                                        height: 20,
                                        decoration: BoxDecoration(
                                          color: Colors.white.withOpacity(0.35),
                                          borderRadius: BorderRadius.circular(6),
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      Container(
                                        width: 140,
                                        height: 14,
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFF5C6CE).withOpacity(0.3),
                                          borderRadius: BorderRadius.circular(5),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 12),
                                const Text(
                                  'Subscribe (£2 / month) to view deal details & swipe unlimited deals',
                                  style: TextStyle(
                                    color: Color(0xFFFDE68A),
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    height: 1.3,
                                  ),
                                ),
                              ],
                            )
                          else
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
                                        'SWIPES: $_usedSwipes/$_maxSwipes',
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

                          if (isDealLocked) ...[
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFFF0F2),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: const Color(0xFFFFB3C0)),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Icon(
                                    Icons.workspace_premium_rounded,
                                    color: Color(0xFFEF0028),
                                    size: 22,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          subStatus.freeSwipesTrialEnabled
                                              ? '${subStatus.effectiveTrialLimit} Free Deal Swipes Completed'
                                              : 'Paid Mode · Subscription Required',
                                          style: const TextStyle(
                                            color: Color(0xFF99001A),
                                            fontSize: 13,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          subStatus.freeSwipesTrialEnabled
                                              ? 'You have used your first ${subStatus.effectiveTrialLimit} free deal swipes. Swipe below to subscribe for 1 month (£2) and unlock unlimited deal swipes & full offer details.'
                                              : 'Paid Mode is currently active. Swipe below to subscribe for 1 month (£2) and unlock unlimited deal swipes & full offer details.',
                                          style: const TextStyle(
                                            color: Color(0xFFC40020),
                                            fontSize: 12,
                                            height: 1.38,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ] else ...[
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
                                color: (_isClaimed || _usedSwipes > 0) ? const Color(0xFFECFDF5) : const Color(0xFFFFF0F2),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: (_isClaimed || _usedSwipes > 0) ? const Color(0xFFA7F3D0) : const Color(0xFFFFB3C0),
                                ),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(
                                    (_isClaimed || _usedSwipes > 0) ? Icons.verified_rounded : Icons.storefront_rounded,
                                    color: (_isClaimed || _usedSwipes > 0) ? const Color(0xFF059669) : const Color(0xFFEF0028),
                                    size: 20,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          _isClaimed
                                              ? 'Offer Redeemed ($_usedSwipes/$_maxSwipes Swipes Used)'
                                              : (_usedSwipes > 0
                                                  ? 'Swiped $_usedSwipes/$_maxSwipes · ${_maxSwipes - _usedSwipes} Swipe(s) Left'
                                                  : 'Claim in Front of Shop Only · ${_maxSwipes == 1 ? '1-Time Swipe' : '$_maxSwipes Swipes Allowed'}'),
                                          style: TextStyle(
                                            color: (_isClaimed || _usedSwipes > 0) ? const Color(0xFF065F46) : const Color(0xFF99001A),
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          _isClaimed
                                              ? 'Show this screen to the shop staff. All $_maxSwipes allowed swipe(s) for this deal have been used.'
                                              : (_usedSwipes > 0
                                                  ? 'Show this screen to the shop staff! You still have ${_maxSwipes - _usedSwipes} swipe(s) remaining on this deal.'
                                                  : 'Please swipe only in front of the shop staff at the counter. You can swipe to claim this offer up to $_maxSwipes time${_maxSwipes == 1 ? '' : 's'}!'),
                                          style: TextStyle(
                                            color: (_isClaimed || _usedSwipes > 0) ? const Color(0xFF047857) : const Color(0xFFC40020),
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
                child: (_isDragging && !_isClaimed && !isDealLocked)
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

              // Swipe to Claim Action Button
              _buildSwipeWidget(context, shopName, isDealLocked: isDealLocked),
            ],
          ),
        );
      },
    );
  }

  Widget _buildSwipeWidget(BuildContext context, String shopName, {bool isDealLocked = false}) {
    final int maxSwipes = _maxSwipes;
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

        return GestureDetector(
          onTap: isDealLocked
              ? () {
                  HapticFeedback.mediumImpact();
                  showDealSubscriptionBottomSheet(context, triggeredByLimit: true);
                }
              : null,
          child: Container(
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
                      isDealLocked
                          ? "Swipe to unlock deal (£2 / month)"
                          : (_isDragging
                              ? "Swipe in front of shop (${_usedSwipes + 1}/$maxSwipes)"
                              : (_usedSwipes > 0
                                  ? "Swipe again ($_usedSwipes/$maxSwipes used · $remaining left)"
                                  : (maxSwipes > 1
                                      ? "Swipe to claim deal ($maxSwipes swipes allowed)"
                                      : "Swipe to claim deal"))),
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
                      if (isDealLocked) {
                        final bool attemptedSwipe = _dragPosition > maxDrag * 0.25;
                        setState(() {
                          _dragPosition = 0;
                          _isDragging = false;
                        });
                        if (attemptedSwipe) {
                          HapticFeedback.mediumImpact();
                          showDealSubscriptionBottomSheet(context, triggeredByLimit: true);
                        }
                        return;
                      }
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
                      child: Center(
                        child: Icon(
                          isDealLocked ? Icons.lock_rounded : Icons.keyboard_double_arrow_right,
                          color: const Color(0xFFEF0028),
                          size: isDealLocked ? 24 : 32,
                        ),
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
