import 'dart:convert';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../api_config.dart';
import '../brand_profile_screen.dart';
import '../deal_claim_bottom_sheet.dart';
import '../services/saved_reels_service.dart';
import 'home_feed_utils.dart';

/// Fetches and merges the user's swiped/claimed reel & post deals from both
/// local device storage and the live backend (`/api/user/swiped-deals`).
class SwipedReelsDealsService {
  SwipedReelsDealsService._();

  static List<Map<String, dynamic>> _cachedDeals = <Map<String, dynamic>>[];
  static bool _hasPrefetched = false;
  static String _cachedUserKey = '';

  static List<Map<String, dynamic>> get cachedDeals => _cachedDeals;

  /// Clears all in-memory swiped deals state (MUST be called on Logout & Account Switch).
  static void clearSessionCache() {
    _cachedDeals = <Map<String, dynamic>>[];
    _hasPrefetched = false;
    _cachedUserKey = '';
  }

  static Map<String, dynamic> _normalizeDeal(Map<String, dynamic> raw) {
    final map = Map<String, dynamic>.from(raw);
    final caption = (map['caption'] ?? '').toString();
    final embedded = extractDealDataFromCaption(caption);

    String pick(String key, [List<String> alts = const []]) {
      final direct = map[key]?.toString().trim() ?? '';
      if (direct.isNotEmpty && direct != 'null') return direct;
      for (final a in alts) {
        final v = map[a]?.toString().trim() ?? '';
        if (v.isNotEmpty && v != 'null') return v;
      }
      final emb = embedded[key]?.toString().trim() ?? '';
      if (emb.isNotEmpty && emb != 'null') return emb;
      for (final a in alts) {
        final v = embedded[a]?.toString().trim() ?? '';
        if (v.isNotEmpty && v != 'null') return v;
      }
      return '';
    }

    final dealTitle = pick('dealTitle', ['title', 'offerTitle']);
    final dealDescription = pick('dealDescription', ['description', 'offerDescription']);
    final dealType = pick('dealType', ['offerType']);
    final dealCode = pick('dealCode', ['promoCode', 'code']);
    final dealExpiry = pick('dealExpiry', ['expiryDate', 'expiresAt']);
    final shopName = pick('shopName', ['username', 'userName', 'brandName']);

    map['dealTitle'] = dealTitle.isNotEmpty ? dealTitle : 'Exclusive Reel Deal';
    if (dealDescription.isNotEmpty) map['dealDescription'] = dealDescription;
    if (dealType.isNotEmpty) map['dealType'] = dealType;
    if (dealCode.isNotEmpty) map['dealCode'] = dealCode;
    if (dealExpiry.isNotEmpty) map['dealExpiry'] = dealExpiry;
    map['username'] = shopName.isNotEmpty ? shopName : 'Shop';
    map['shopName'] = map['username'];
    map['hasDeal'] = true;
    return map;
  }

  static Future<void> prefetchCount() async {
    try {
      final identity = await UserAccountIdentity.resolve();
      if (identity.isGuest) {
        clearSessionCache();
        DealClaimStateTracker.updateSyncedSwipedDealsCount(0);
        return;
      }
      if (_hasPrefetched && _cachedUserKey == identity.userKey) return;
      _hasPrefetched = true;
      await fetchSwipedDeals();
    } catch (_) {}
  }

  static Future<List<Map<String, dynamic>>> fetchSwipedDeals() async {
    final prefs = await SharedPreferences.getInstance();
    final identity = await UserAccountIdentity.resolve(prefs);

    if (identity.isGuest) {
      clearSessionCache();
      DealClaimStateTracker.updateSyncedSwipedDealsCount(0);
      return <Map<String, dynamic>>[];
    }

    if (_cachedUserKey != identity.userKey) {
      _cachedDeals = <Map<String, dynamic>>[];
      _cachedUserKey = identity.userKey;
      await DealClaimStateTracker.init(force: true);
    }

    final Map<String, Map<String, dynamic>> merged = {};
    final List<String> order = [];

    void addItem(Map<String, dynamic> raw) {
      final norm = _normalizeDeal(raw);
      final key = DealClaimStateTracker.resolveDealKey(norm);
      if (!merged.containsKey(key)) {
        merged[key] = norm;
        order.add(key);
      } else {
        // Prefer richer metadata (e.g., server photo/videoUrl + latest timestamp)
        final existing = merged[key]!;
        for (final entry in norm.entries) {
          final v = entry.value;
          final existingVal = existing[entry.key];
          if ((existingVal == null || existingVal.toString().trim().isEmpty) &&
              v != null &&
              v.toString().trim().isNotEmpty) {
            existing[entry.key] = v;
          }
        }
      }
    }

    // 1. Load locally stored swiped deals strictly for THIS account
    final localDeals = await DealClaimStateTracker.loadLocalSwipedDeals();
    for (final d in localDeals) {
      addItem(d);
    }

    // 2. Fetch authoritative server history strictly for THIS account
    try {
      final queryParams = identity.toQueryParams();

      if (queryParams.isNotEmpty) {
        final uri = Uri.parse('${ApiConfig.baseUrl}/user/swiped-deals')
            .replace(queryParameters: queryParams);
        final res = await http.get(uri).timeout(const Duration(seconds: 8));
        if (res.statusCode == 200) {
          // Guard against account switch mid-flight
          final latestIdentity = await UserAccountIdentity.resolve(prefs);
          if (latestIdentity.userKey != identity.userKey) {
            return _cachedDeals;
          }
          final decoded = jsonDecode(res.body);
          final rawList = (decoded is Map && decoded['deals'] is List)
              ? decoded['deals'] as List
              : const [];
          for (final entry in rawList) {
            if (entry is Map) {
              final map = Map<String, dynamic>.from(entry);
              addItem(map);
              final key = DealClaimStateTracker.resolveDealKey(map);
              final maxSwipes = DealClaimStateTracker.resolveMaxSwipes(map);
              final used = (int.tryParse((map['dealSwipeCount'] ?? '1').toString()) ?? 1)
                  .clamp(1, maxSwipes);
              DealClaimStateTracker.markClaimProgress(key, used, maxSwipes);
            }
          }
        }
      }
    } catch (e) {
      debugPrint('[SwipedReelsDealsService] fetchSwipedDeals error: $e');
    }

    final result = order.map((k) => merged[k]!).toList();
    // Sort newest swipedAt first
    result.sort((a, b) {
      final da = DateTime.tryParse((a['swipedAt'] ?? '').toString());
      final db = DateTime.tryParse((b['swipedAt'] ?? '').toString());
      if (da == null && db == null) return 0;
      if (da == null) return 1;
      if (db == null) return -1;
      return db.compareTo(da);
    });

    _cachedDeals = result;
    _cachedUserKey = identity.userKey;
    _hasPrefetched = true;
    DealClaimStateTracker.updateSyncedSwipedDealsCount(result.length);
    return result;
  }
}

void showSwipedReelsDealsBottomSheet(BuildContext context) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => const _SwipedReelsDealsBottomSheet(),
  );
}

class _SwipedReelsDealsBottomSheet extends StatefulWidget {
  const _SwipedReelsDealsBottomSheet();

  @override
  State<_SwipedReelsDealsBottomSheet> createState() => _SwipedReelsDealsBottomSheetState();
}

class _SwipedReelsDealsBottomSheetState extends State<_SwipedReelsDealsBottomSheet> {
  List<Map<String, dynamic>> _deals = [];
  bool _isLoading = true;
  int _selectedTabIndex = 0; // 0 = All, 1 = Balance Left, 2 = Fully Claimed

  @override
  void initState() {
    super.initState();
    _deals = List<Map<String, dynamic>>.from(SwipedReelsDealsService.cachedDeals);
    _loadDeals();
  }

  int _resolveUsedSwipes(Map<String, dynamic> deal, int maxSwipes) {
    final tracked = DealClaimStateTracker.getUsedSwipesSync(deal);
    if (tracked > 0) return tracked.clamp(1, maxSwipes);
    return (int.tryParse((deal['dealSwipeCount'] ?? '1').toString()) ?? 1).clamp(1, maxSwipes);
  }

  bool _hasBalanceLeft(Map<String, dynamic> deal) {
    if (isDealExpiredNow(deal)) return false;
    final maxSwipes = DealClaimStateTracker.resolveMaxSwipes(deal);
    final usedSwipes = _resolveUsedSwipes(deal, maxSwipes);
    return usedSwipes < maxSwipes;
  }

  List<Map<String, dynamic>> get _balanceLeftDeals =>
      _deals.where(_hasBalanceLeft).toList();

  List<Map<String, dynamic>> get _fullyClaimedDeals =>
      _deals.where((d) => !_hasBalanceLeft(d)).toList();

  List<Map<String, dynamic>> get _visibleDeals {
    if (_selectedTabIndex == 1) return _balanceLeftDeals;
    if (_selectedTabIndex == 2) return _fullyClaimedDeals;
    return _deals;
  }

  Widget _buildFilterTab({
    required int index,
    required String label,
    required int count,
  }) {
    final bool isSelected = _selectedTabIndex == index;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _selectedTabIndex = index),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
          decoration: BoxDecoration(
            color: isSelected ? const Color(0xFFEF0028) : const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(12),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: const Color(0xFFEF0028).withValues(alpha: 0.24),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: isSelected ? Colors.white : const Color(0xFF475569),
                  ),
                ),
              ),
              const SizedBox(width: 5),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                decoration: BoxDecoration(
                  color: isSelected
                      ? Colors.white.withValues(alpha: 0.24)
                      : Colors.white,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '$count',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: isSelected ? Colors.white : const Color(0xFF0F172A),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _loadDeals() async {
    if (mounted && _deals.isEmpty) {
      setState(() => _isLoading = true);
    }
    final loaded = await SwipedReelsDealsService.fetchSwipedDeals();
    if (mounted) {
      setState(() {
        _deals = loaded;
        _isLoading = false;
      });
    }
  }

  String _formatRelativeDate(String raw) {
    final dt = DateTime.tryParse(raw)?.toLocal();
    if (dt == null) return 'Swiped';
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${dt.day} ${months[dt.month - 1]}';
  }

  String _resolveThumbUrl(Map<String, dynamic> deal) {
    final candidates = [
      deal['imageUrl'],
      deal['thumbnailUrl'],
      deal['dealImage'],
      deal['userPhoto'],
    ];
    for (final c in candidates) {
      final s = (c ?? '').toString().trim();
      if (s.startsWith('http://') || s.startsWith('https://')) {
        return s;
      }
    }
    return '';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height,
      width: double.infinity,
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.max,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: const Color(0xFFCBD5E1),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 12, 12),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF0F2),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.local_offer_rounded,
                      color: Color(0xFFEF0028),
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Text(
                              'Swiped Reel Deals',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF0F172A),
                              ),
                            ),
                            if (_deals.isNotEmpty) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFEF0028),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  '${_deals.length}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 2),
                        const Text(
                          'Deals you claimed by swiping reels & posts',
                          style: TextStyle(
                            fontSize: 12,
                            color: Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.refresh_rounded, color: Color(0xFF64748B), size: 22),
                    onPressed: _loadDeals,
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, color: Color(0xFF64748B), size: 22),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: Color(0xFFF1F5F9)),
            if (_deals.isNotEmpty)
              ValueListenableBuilder<int>(
                valueListenable: DealClaimStateTracker.versionNotifier,
                builder: (context, _, __) {
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                    child: Row(
                      children: [
                        _buildFilterTab(
                          index: 0,
                          label: 'All',
                          count: _deals.length,
                        ),
                        const SizedBox(width: 8),
                        _buildFilterTab(
                          index: 1,
                          label: 'Balance Left',
                          count: _balanceLeftDeals.length,
                        ),
                        const SizedBox(width: 8),
                        _buildFilterTab(
                          index: 2,
                          label: 'Claimed',
                          count: _fullyClaimedDeals.length,
                        ),
                      ],
                    ),
                  );
                },
              ),
            if (_isLoading && _deals.isEmpty)
              const Expanded(
                child: Center(
                  child: CircularProgressIndicator(
                    color: Color(0xFFEF0028),
                    strokeWidth: 2.5,
                  ),
                ),
              )
            else if (_deals.isEmpty)
              Expanded(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 68,
                          height: 68,
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFF0F2),
                            shape: BoxShape.circle,
                            border: Border.all(color: const Color(0xFFFFB3C0)),
                          ),
                          child: const Icon(
                            Icons.swipe_rounded,
                            color: Color(0xFFEF0028),
                            size: 32,
                          ),
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          'No Swiped Reel Deals Yet',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Swipe deals on reels or posts to unlock vouchers from local shops and view them here anytime.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            color: Color(0xFF64748B),
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            else if (_visibleDeals.isEmpty)
              Expanded(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _selectedTabIndex == 1
                              ? Icons.check_circle_outline_rounded
                              : Icons.local_offer_outlined,
                          size: 40,
                          color: const Color(0xFF94A3B8),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          _selectedTabIndex == 1
                              ? 'No deals with remaining balance'
                              : 'No fully claimed deals yet',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            else
              Expanded(
                child: RefreshIndicator(
                  color: const Color(0xFFEF0028),
                  onRefresh: _loadDeals,
                  child: ValueListenableBuilder<int>(
                    valueListenable: DealClaimStateTracker.versionNotifier,
                    builder: (context, _, __) {
                      final items = _visibleDeals;
                      return ListView.separated(
                        physics: const AlwaysScrollableScrollPhysics(
                          parent: BouncingScrollPhysics(),
                        ),
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                        itemCount: items.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 12),
                        itemBuilder: (context, index) => _buildDealCard(items[index]),
                      );
                    },
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildDealCard(Map<String, dynamic> deal) {
    final String shopName = (deal['shopName'] ?? deal['username'] ?? 'Shop').toString().trim();
    final String shopPhoto = (deal['userPhoto'] ?? '').toString().trim();
    final String thumbUrl = _resolveThumbUrl(deal);
    final String dealTitle = (deal['dealTitle'] ?? 'Exclusive Reel Deal').toString().trim();
    final String dealDesc = (deal['dealDescription'] ?? '').toString().trim();
    final String dealCode = (deal['dealCode'] ?? '').toString().trim();
    final String typeLabel = (deal['type'] ?? 'REEL').toString().toUpperCase() == 'POST' ? 'POST' : 'REEL';
    final int maxSwipes = DealClaimStateTracker.resolveMaxSwipes(deal);
    final int usedSwipes = _resolveUsedSwipes(deal, maxSwipes);
    final int balanceLeft = (maxSwipes - usedSwipes).clamp(0, maxSwipes);
    final bool expired = isDealExpiredNow(deal);
    final String swipedWhen = _formatRelativeDate((deal['swipedAt'] ?? '').toString());
    final dynamic rawUid = deal['userId'];
    final int? shopUserId = rawUid is int ? rawUid : int.tryParse(rawUid?.toString() ?? '');
    final String shopId = (deal['shopId'] ?? '').toString().trim();

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () {
          if (expired) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('This deal offer has expired.'),
                behavior: SnackBarBehavior.floating,
              ),
            );
            return;
          }
          showDealClaimBottomSheet(context, Map<String, dynamic>.from(deal));
        },
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: expired ? const Color(0xFFF8FAFC) : Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: expired ? const Color(0xFFE2E8F0) : const Color(0xFFFFCCD5),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Thumbnail + Media Type Chip
              Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      width: 72,
                      height: 84,
                      color: const Color(0xFFFFF0F2),
                      child: thumbUrl.isNotEmpty
                          ? CachedNetworkImage(
                              imageUrl: thumbUrl,
                              fit: BoxFit.cover,
                              errorWidget: (_, __, ___) => const Icon(
                                Icons.local_offer_rounded,
                                color: Color(0xFFEF0028),
                                size: 28,
                              ),
                            )
                          : const Icon(
                              Icons.local_offer_rounded,
                              color: Color(0xFFEF0028),
                              size: 28,
                            ),
                    ),
                  ),
                  Positioned(
                    top: 5,
                    left: 5,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.72),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(
                        typeLabel,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 8.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 12),
              // Details
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: GestureDetector(
                            onTap: () {
                              Navigator.pop(context);
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => BrandProfileScreen(
                                    brandName: shopName,
                                    brandLogo: shopPhoto,
                                    targetUserId: shopUserId,
                                    shopId: shopId.isNotEmpty ? shopId : null,
                                  ),
                                ),
                              );
                            },
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                CircleAvatar(
                                  radius: 10,
                                  backgroundColor: const Color(0xFFF1F5F9),
                                  backgroundImage: shopPhoto.startsWith('http')
                                      ? CachedNetworkImageProvider(shopPhoto)
                                      : null,
                                  child: !shopPhoto.startsWith('http')
                                      ? const Icon(Icons.storefront_rounded, size: 11, color: Color(0xFF64748B))
                                      : null,
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    shopName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFF475569),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        Text(
                          swipedWhen,
                          style: const TextStyle(
                            fontSize: 11,
                            color: Color(0xFF94A3B8),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Text(
                      dealTitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: expired ? const Color(0xFF64748B) : const Color(0xFF0F172A),
                        height: 1.25,
                      ),
                    ),
                    if (dealDesc.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        dealDesc,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFF64748B),
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: expired
                                ? const Color(0xFFF1F5F9)
                                : const Color(0xFFECFDF5),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: expired
                                  ? const Color(0xFFCBD5E1)
                                  : const Color(0xFFA7F3D0),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                expired ? Icons.schedule_rounded : Icons.check_circle_rounded,
                                size: 12,
                                color: expired
                                    ? const Color(0xFF64748B)
                                    : const Color(0xFF059669),
                              ),
                              const SizedBox(width: 4),
                                Text(
                                  expired
                                      ? 'Expired'
                                      : (balanceLeft > 0
                                          ? 'Claimed $usedSwipes'
                                          : (maxSwipes > 1
                                              ? 'Claimed $usedSwipes/$maxSwipes'
                                              : 'Already Claimed')),
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: expired
                                        ? const Color(0xFF64748B)
                                        : const Color(0xFF047857),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (!expired && balanceLeft > 0)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFFF0F2),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: const Color(0xFFFFB3C0)),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.swipe_rounded,
                                    size: 12,
                                    color: Color(0xFFEF0028),
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    '$balanceLeft Balance Left',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      color: Color(0xFFEF0028),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        if (dealCode.isNotEmpty)
                          GestureDetector(
                            onTap: () {
                              Clipboard.setData(ClipboardData(text: dealCode));
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('Code "$dealCode" copied!'),
                                  behavior: SnackBarBehavior.floating,
                                  backgroundColor: const Color(0xFF0F172A),
                                ),
                              );
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFFF0F2),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: const Color(0xFFFFB3C0)),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    dealCode,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      color: Color(0xFFEF0028),
                                      letterSpacing: 0.4,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  const Icon(Icons.copy_rounded, size: 11, color: Color(0xFFEF0028)),
                                ],
                              ),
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
      ),
    );
  }
}
