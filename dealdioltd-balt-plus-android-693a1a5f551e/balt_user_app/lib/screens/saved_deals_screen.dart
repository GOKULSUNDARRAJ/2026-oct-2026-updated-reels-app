import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../mydd_auth_service.dart';
import '../services/saved_deals_service.dart';
import '../theme/app_theme.dart';
import 'product_detail_screen.dart';

class SavedDealsScreen extends StatefulWidget {
  const SavedDealsScreen({super.key});

  @override
  State<SavedDealsScreen> createState() => _SavedDealsScreenState();
}

class _SavedDealsScreenState extends State<SavedDealsScreen> {
  List<Map<String, dynamic>> _deals = [];
  bool _isLoading = true;
  final Set<String> _removingIds = {};

  @override
  void initState() {
    super.initState();
    _loadDeals(initial: true);
    SavedDealsService.versionNotifier.addListener(_onSavedDealsChanged);
  }

  @override
  void dispose() {
    SavedDealsService.versionNotifier.removeListener(_onSavedDealsChanged);
    super.dispose();
  }

  void _onSavedDealsChanged() {
    if (!mounted) return;
    _loadDeals(initial: false, syncRemote: false);
  }

  Future<void> _loadDeals({bool initial = false, bool syncRemote = true}) async {
    if (initial && mounted) {
      // Paint local saved deals immediately if cached
      final localFirst = await SavedDealsService.loadSavedDeals(syncWithMyddApi: false);
      if (mounted && localFirst.isNotEmpty) {
        setState(() {
          _deals = localFirst;
          _isLoading = false;
        });
      }
    }

    final synced = await SavedDealsService.loadSavedDeals(syncWithMyddApi: syncRemote);
    if (!mounted) return;
    setState(() {
      _deals = synced;
      _isLoading = false;
    });
  }

  Future<void> _unsaveDeal(Map<String, dynamic> deal) async {
    final cleanId = SavedDealsService.extractDealId(deal);
    if (cleanId.isEmpty || _removingIds.contains(cleanId)) return;

    setState(() {
      _removingIds.add(cleanId);
      _deals.removeWhere((d) => SavedDealsService.extractDealId(d) == cleanId);
    });

    await SavedDealsService.removeDeal(cleanId);
    if (RegExp(r'^\d+$').hasMatch(cleanId)) {
      MyDDAuthService.toggleFavouriteDeal(dealId: cleanId).catchError((_) => false);
    }

    if (!mounted) return;
    setState(() => _removingIds.remove(cleanId));
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Removed from Saved Deals'),
        backgroundColor: Color(0xFF3B1366),
        behavior: SnackBarBehavior.floating,
        duration: Duration(seconds: 2),
      ),
    );
  }

  String _formatDaysLeft(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    if (trimmed.toLowerCase().contains('day') || trimmed.toLowerCase().contains('valid')) {
      return trimmed;
    }
    final parsed = DateTime.tryParse(trimmed);
    if (parsed != null) {
      final diff = parsed.difference(DateTime.now());
      if (diff.isNegative) return 'Expired';
      if (diff.inDays > 1) return '${diff.inDays} days left';
      if (diff.inDays == 1) return '1 day left';
      return 'Ends today';
    }
    return 'Ends $trimmed';
  }

  @override
  Widget build(BuildContext context) {
    final HnfAppColors hnf = HnfAppColors.of(context);
    final bool isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: hnf.surface,
      appBar: AppBar(
        backgroundColor: hnf.surface,
        surfaceTintColor: Colors.transparent,
        systemOverlayStyle:
            isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: hnf.ink),
          onPressed: () => Navigator.pop(context),
        ),
        title: Row(
          children: [
            Text(
              'Saved Deals',
              style: TextStyle(
                fontFamily: kAppFontFamily,
                color: hnf.ink,
                fontWeight: FontWeight.w700,
                fontSize: 20,
              ),
            ),
            if (_deals.isNotEmpty) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: hnf.primaryTint,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '${_deals.length}',
                  style: TextStyle(
                    fontFamily: kAppFontFamily,
                    color: hnf.primary,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ],
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: hnf.border),
        ),
      ),
      body: RefreshIndicator(
        color: hnf.primary,
        onRefresh: () => _loadDeals(initial: false, syncRemote: true),
        child: _isLoading && _deals.isEmpty
            ? Center(
                child: CircularProgressIndicator(
                  valueColor: AlwaysStoppedAnimation<Color>(hnf.primary),
                ),
              )
            : _deals.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 72),
                    children: [
                      Center(
                        child: Container(
                          width: 72,
                          height: 72,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: hnf.primaryTint,
                          ),
                          child: Icon(
                            Icons.bookmark_border_rounded,
                            size: 34,
                            color: hnf.primary,
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'No Saved Deals Yet',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: kAppFontFamily,
                          color: hnf.ink,
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Tap "Save deal" or the heart icon on any store offer and it will appear right here.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: kAppFontFamily,
                          color: hnf.inkMuted,
                          fontSize: 13.5,
                          height: 1.4,
                        ),
                      ),
                    ],
                  )
                : GridView.builder(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: EdgeInsets.fromLTRB(
                      16,
                      16,
                      16,
                      24 + MediaQuery.of(context).padding.bottom,
                    ),
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      childAspectRatio: 0.58,
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 12,
                    ),
                    itemCount: _deals.length,
                    itemBuilder: (context, index) => _buildSavedDealCard(_deals[index], hnf),
                  ),
      ),
    );
  }

  Widget _buildSavedDealCard(Map<String, dynamic> deal, HnfAppColors hnf) {
    final title = SavedDealsService.decodeHtml(
      (deal['dealName'] ?? deal['productName'] ?? deal['dealTitle'] ?? deal['title'] ?? 'SPECIAL OFFER')
          .toString(),
    ).toUpperCase();
    final image = (deal['dealImage'] ?? deal['productImage'] ?? deal['image'] ?? '').toString().trim();
    final shopName = SavedDealsService.decodeHtml(
      (deal['agentName'] ?? deal['productAgentName'] ?? deal['shopName'] ?? '').toString(),
    );
    final shopAddress = SavedDealsService.decodeHtml(
      (deal['agentAddress'] ?? deal['shopAddress'] ?? '').toString(),
    );
    final shopLogo = (deal['shopLogo'] ?? deal['agentImage'] ?? '').toString().trim();
    final shopId = (deal['agentId'] ?? deal['productAgentId'] ?? deal['shopId'] ?? '').toString().trim();

    String rawDiscount = (deal['productDiscountPercentage'] ?? deal['dealDiscount'] ?? deal['discount'] ?? '')
        .toString()
        .trim()
        .replaceAll('%', '')
        .replaceAll(RegExp(r'off', caseSensitive: false), '')
        .trim();
    final currency = SavedDealsService.decodeHtml(
      (deal['productCurrency'] ?? deal['currency'] ?? '£').toString(),
    );
    final curPrefix = currency.isNotEmpty ? (currency.length > 1 ? '$currency ' : currency) : '£';

    String finalPrice = (deal['productFinalPrice'] ?? deal['dealFinalPrice'] ?? deal['price'] ?? deal['offerPrice'] ?? '')
        .toString()
        .trim()
        .replaceAll(RegExp(r'^[£€$Rs\s]+'), '');
    String originalPrice = (deal['productPrice'] ?? deal['dealPrice'] ?? deal['originalPrice'] ?? '')
        .toString()
        .trim()
        .replaceAll(RegExp(r'^[£€$Rs\s]+'), '');

    final double? origVal = double.tryParse(originalPrice);
    final double? finalVal = double.tryParse(finalPrice);
    String badgeText = '';
    if (rawDiscount.isNotEmpty && rawDiscount != '0' && rawDiscount != '0.0') {
      badgeText = '$rawDiscount% off';
    } else if (origVal != null && finalVal != null && origVal > finalVal) {
      final savings = origVal - finalVal;
      badgeText = 'Save $curPrefix${savings.toStringAsFixed(savings.truncateToDouble() == savings ? 0 : 2)}';
    }

    final finalPriceText = finalPrice.isNotEmpty ? '$curPrefix$finalPrice' : '';
    final origPriceText = (originalPrice.isNotEmpty && originalPrice != finalPrice)
        ? '$curPrefix$originalPrice'
        : '';
    final expiryText = _formatDaysLeft(
      (deal['dealExpiredDate'] ?? deal['dealExpireFormatted'] ?? deal['dealExpiry'] ?? '').toString(),
    );

    return InkWell(
      onTap: () async {
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ProductDetailScreen(
              deal: deal,
              allDeals: _deals,
              shopName: shopName.isNotEmpty ? shopName : null,
              shopLogo: shopLogo.isNotEmpty ? shopLogo : null,
              shopAddress: shopAddress.isNotEmpty ? shopAddress : null,
              shopId: shopId.isNotEmpty ? shopId : null,
            ),
          ),
        );
        if (mounted) {
          _loadDeals(initial: false, syncRemote: true);
        }
      },
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: hnf.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: hnf.border, width: 1.1),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                Container(
                  height: 110,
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
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Color(0xFF00A859),
                                ),
                              ),
                            ),
                            errorWidget: (_, __, ___) => const Center(
                              child: Icon(Icons.local_offer_rounded, color: Color(0xFF9CA3AF), size: 34),
                            ),
                          )
                        : const Center(
                            child: Icon(Icons.local_offer_rounded, color: Color(0xFF9CA3AF), size: 34),
                          ),
                  ),
                ),
                Positioned(
                  top: 6,
                  right: 6,
                  child: Material(
                    color: Colors.white.withValues(alpha: 0.94),
                    shape: const CircleBorder(),
                    elevation: 1,
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => _unsaveDeal(deal),
                      child: const Padding(
                        padding: EdgeInsets.all(6),
                        child: Icon(
                          Icons.favorite_rounded,
                          size: 16,
                          color: Color(0xFFEF0028),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            if (badgeText.isNotEmpty)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                decoration: BoxDecoration(
                  color: const Color(0xFF00A859),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  badgeText,
                  style: const TextStyle(
                    fontFamily: kAppFontFamily,
                    color: Colors.white,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              )
            else
              const SizedBox(height: 19),
            const SizedBox(height: 6),
            Expanded(
              child: Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: kAppFontFamily,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: hnf.ink,
                  height: 1.25,
                ),
              ),
            ),
            if (shopName.isNotEmpty) ...[
              Row(
                children: [
                  Icon(Icons.storefront_outlined, size: 12, color: hnf.inkMuted),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      shopName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: kAppFontFamily,
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: hnf.inkMuted,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
            ],
            Row(
              children: [
                if (finalPriceText.isNotEmpty)
                  Text(
                    finalPriceText,
                    style: const TextStyle(
                      fontFamily: kAppFontFamily,
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF00A859),
                    ),
                  ),
                if (origPriceText.isNotEmpty) ...[
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      origPriceText,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: kAppFontFamily,
                        fontSize: 11.5,
                        color: Color(0xFF9CA3AF),
                        decoration: TextDecoration.lineThrough,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            if (expiryText.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                expiryText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: kAppFontFamily,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFFEF0028),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
