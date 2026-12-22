import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:http/http.dart' as http;
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../api_config.dart';
import '../deal_claim_bottom_sheet.dart';
import '../mydd_auth_service.dart';
import '../services/saved_deals_service.dart';

class ProductDetailScreen extends StatefulWidget {
  final Map<String, dynamic> deal;
  final List<Map<String, dynamic>>? allDeals;
  final String? shopName;
  final String? shopLogo;
  final String? shopAddress;
  final String? shopId;

  const ProductDetailScreen({
    Key? key,
    required this.deal,
    this.allDeals,
    this.shopName,
    this.shopLogo,
    this.shopAddress,
    this.shopId,
  }) : super(key: key);

  @override
  State<ProductDetailScreen> createState() => _ProductDetailScreenState();
}

class _ProductDetailScreenState extends State<ProductDetailScreen> {
  static const String _prefsFavIdsKey = 'my_deals_favourite_ids_v1';

  late Map<String, dynamic> _deal;
  bool _isFavourite = false;
  bool _isSaved = false;
  bool _isTogglingFavourite = false;
  final ScrollController _scrollController = ScrollController();

  static const List<String> _shortMonths = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
  ];

  static const List<String> _longMonths = [
    'January', 'February', 'March', 'April', 'May', 'June',
    'July', 'August', 'September', 'October', 'November', 'December'
  ];

  String get _numericDealId {
    return (_deal['productId'] ?? _deal['dealId'] ?? _deal['id'] ?? '')
        .toString()
        .replaceFirst(RegExp(r'^(dd_|reel_|makkal_deal_)'), '')
        .trim();
  }

  @override
  void initState() {
    super.initState();
    _deal = Map<String, dynamic>.from(widget.deal);
    _isFavourite = _deal['isFavourite'] == true ||
        _deal['productFavourite']?.toString() == '1' ||
        _deal['dealFavourite']?.toString() == '1';
    _isSaved = _isFavourite;
    _hydrateLocalSavedState();
    _fetchLiveProductDetails();
  }

  Future<void> _hydrateLocalSavedState() async {
    final cleanId = _numericDealId;
    if (cleanId.isEmpty) return;
    final savedLocally = await SavedDealsService.isDealSaved(cleanId);
    if (savedLocally && mounted && !_isFavourite) {
      setState(() {
        _isFavourite = true;
        _isSaved = true;
        _deal['isFavourite'] = true;
        _deal['dealFavourite'] = 1;
        _deal['productFavourite'] = 1;
      });
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _fetchLiveProductDetails() async {
    final productId = (_deal['productId'] ?? _deal['dealId'] ?? _deal['id'] ?? '')
        .toString()
        .replaceFirst(RegExp(r'^(dd_|reel_|makkal_deal_)'), '')
        .trim();
    final agentId = (_deal['agentId'] ?? _deal['productAgentId'] ?? widget.shopId ?? '').toString().trim();

    if (productId.isEmpty) return;

    bool matchesClickedDeal(Map<String, dynamic> live) {
      final liveProdId = (live['productId'] ?? live['dealId'] ?? live['id'] ?? '')
          .toString()
          .replaceFirst(RegExp(r'^(dd_|reel_|makkal_deal_)'), '')
          .trim();
      if (liveProdId.isEmpty) return false;
      return liveProdId == productId;
    }

    // 1. Primary: Fetch live product details directly from SPAR / MyDD API (getProductDetailsV1)
    if (RegExp(r'^\d+$').hasMatch(productId)) {
      try {
        final sparRes = await MyDDAuthService.fetchProductDetails(
          productId: productId,
          agentId: agentId,
        );
        if (sparRes != null && sparRes['productDetails'] is Map) {
          final live = Map<String, dynamic>.from(sparRes['productDetails'] as Map);
          if (matchesClickedDeal(live) && mounted) {
            setState(() {
              // Merge non-empty live SPAR fields without wiping valid existing fields
              live.forEach((k, v) {
                if (v != null && v.toString().trim().isNotEmpty) {
                  _deal[k] = v;
                }
              });
              // Authoritatively sync live favourite status returned by SPAR getProductDetailsV1
              if (live.containsKey('dealFavourite') || live.containsKey('productFavourite')) {
                final liveFav = live['dealFavourite']?.toString() == '1' ||
                    live['productFavourite']?.toString() == '1';
                _isFavourite = liveFav;
                _isSaved = liveFav;
                _deal['isFavourite'] = liveFav;
                _deal['dealFavourite'] = liveFav ? 1 : 0;
                _deal['productFavourite'] = liveFav ? 1 : 0;
                if (liveFav) {
                  SavedDealsService.saveDeal(
                    _deal,
                    shopName: widget.shopName,
                    shopLogo: widget.shopLogo,
                    shopAddress: widget.shopAddress,
                    shopId: widget.shopId,
                  );
                }
              }
            });
            return;
          }
        }
      } catch (e) {
        debugPrint('[ProductDetail] SPAR getProductDetailsV1 error: $e');
      }
    }

    // 2. Fallback: Balt backend deal-details ONLY if the returned product ID actually matches!
    try {
      final queryParams = {
        'productId': productId,
        if (_deal['dealId'] != null) 'dealId': _deal['dealId'].toString(),
        if (agentId.isNotEmpty) 'agentId': agentId,
        if (widget.shopId != null) 'shopId': widget.shopId!,
      };
      final uri = Uri.parse('${ApiConfig.baseUrl}/auth/deal-details')
          .replace(queryParameters: queryParams);
      final res = await http.get(uri).timeout(const Duration(seconds: 4));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        if (data is Map<String, dynamic> && data['productDetails'] is Map) {
          final live = Map<String, dynamic>.from(data['productDetails']);
          if (matchesClickedDeal(live) && mounted) {
            setState(() {
              live.forEach((k, v) {
                if (v != null && v.toString().trim().isNotEmpty) {
                  _deal[k] = v;
                }
              });
            });
          }
        }
      }
    } catch (_) {}
  }

  void _shareDeal() {
    final title = (_deal['dealName'] ?? _deal['productName'] ?? _deal['title'] ?? 'Special Deal')
        .toString()
        .toUpperCase();
    final shop = (_deal['agentName'] ?? widget.shopName ?? 'BEST UK FRIED CHICKEN').toString();
    final price = (_deal['productFinalPrice'] ?? _deal['dealFinalPrice'] ?? _deal['productPrice'] ?? '4.49')
        .toString();
    final cur = (_deal['productCurrency'] ?? _deal['currency'] ?? '£').toString();
    final text = 'Check out $title at $shop for $cur$price on RedCherry!';
    Share.share(text);
  }

  Future<void> _toggleFavourite() async {
    if (_isTogglingFavourite) return;
    final cleanId = _numericDealId;
    final previousState = _isFavourite;
    final nextState = !previousState;

    setState(() {
      _isTogglingFavourite = true;
      _isFavourite = nextState;
      _isSaved = nextState;
      _deal['isFavourite'] = nextState;
      _deal['dealFavourite'] = nextState ? 1 : 0;
      _deal['productFavourite'] = nextState ? 1 : 0;
    });

    bool success = true;
    if (cleanId.isNotEmpty && RegExp(r'^\d+$').hasMatch(cleanId)) {
      success = await MyDDAuthService.toggleFavouriteDeal(dealId: cleanId);
    }

    if (!mounted) return;

    if (success) {
      try {
        if (nextState) {
          await SavedDealsService.saveDeal(
            _deal,
            shopName: widget.shopName,
            shopLogo: widget.shopLogo,
            shopAddress: widget.shopAddress,
            shopId: widget.shopId,
          );
        } else if (cleanId.isNotEmpty) {
          await SavedDealsService.removeDeal(cleanId);
        }
        final prefs = await SharedPreferences.getInstance();
        final favs = (prefs.getStringList(_prefsFavIdsKey) ?? []).toSet();
        if (cleanId.isNotEmpty) {
          if (nextState) {
            favs.add(cleanId);
          } else {
            favs.remove(cleanId);
          }
          await prefs.setStringList(_prefsFavIdsKey, favs.toList());
        }
      } catch (_) {}

      if (!mounted) return;
      setState(() => _isTogglingFavourite = false);
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            nextState
                ? 'Added to Saved Deals! Find it in Profile → Saved Deals.'
                : 'Removed from Saved Deals.',
          ),
          backgroundColor: const Color(0xFF3B1366),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
    } else {
      // Rollback UI if updateFavouriteDeal API failed
      setState(() {
        _isTogglingFavourite = false;
        _isFavourite = previousState;
        _isSaved = previousState;
        _deal['isFavourite'] = previousState;
        _deal['dealFavourite'] = previousState ? 1 : 0;
        _deal['productFavourite'] = previousState ? 1 : 0;
      });
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not update favourite. Please try again.'),
          backgroundColor: Color(0xFFDC2626),
          behavior: SnackBarBehavior.floating,
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _openDirections(String storeName, String locationCity) async {
    final query = Uri.encodeComponent('$storeName, $locationCity');
    final googleMapsUrl = Uri.parse('https://www.google.com/maps/search/?api=1&query=$query');
    try {
      final launched = await launchUrl(googleMapsUrl, mode: LaunchMode.externalApplication);
      if (!launched && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Directions to $storeName ($locationCity)'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Directions to $storeName ($locationCity)'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  void _saveDeal() {
    _toggleFavourite();
  }

  String _toTitleCase(String text) {
    if (text.trim().isEmpty) return text;
    return text.trim().split(RegExp(r'\s+')).map((word) {
      if (word.isEmpty) return word;
      // Keep pack weight tokens like 2KG, 500ML, 190G in lowercase (e.g. 2kg)
      if (RegExp(r'^\d').hasMatch(word)) {
        return word.toLowerCase();
      }
      if (word.length == 1) return word.toUpperCase();
      return '${word[0].toUpperCase()}${word.substring(1).toLowerCase()}';
    }).join(' ');
  }

  /// Parses raw expiry date into (shortFormat, longFormat)
  /// e.g. ('30 Nov 2026', '30 November 2026')
  (String, String) _parseExpiryDates(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isNotEmpty) {
      // 1. Try ISO format
      final parsedIso = DateTime.tryParse(trimmed);
      if (parsedIso != null) {
        final d = parsedIso.day;
        final mShort = _shortMonths[parsedIso.month - 1];
        final mLong = _longMonths[parsedIso.month - 1];
        final y = parsedIso.year;
        return ('$d $mShort $y', '$d $mLong $y');
      }

      // 2. Try "Nov 30, 2026" or "November 30, 2026"
      final mdyMatch = RegExp(r'^([A-Za-z]+)\s+(\d{1,2}),?\s+(\d{4})$').firstMatch(trimmed);
      if (mdyMatch != null) {
        final mName = mdyMatch.group(1)!.toLowerCase();
        final day = int.tryParse(mdyMatch.group(2)!) ?? 30;
        final year = mdyMatch.group(3)!;
        int mIdx = _shortMonths.indexWhere((m) => mName.startsWith(m.toLowerCase()));
        if (mIdx == -1) mIdx = 10; // Nov fallback
        return ('$day ${_shortMonths[mIdx]} $year', '$day ${_longMonths[mIdx]} $year');
      }

      // 3. Try "30 Nov 2026" or "30 November 2026"
      final dmyMatch = RegExp(r'^(\d{1,2})\s+([A-Za-z]+),?\s+(\d{4})$').firstMatch(trimmed);
      if (dmyMatch != null) {
        final day = int.tryParse(dmyMatch.group(1)!) ?? 30;
        final mName = dmyMatch.group(2)!.toLowerCase();
        final year = dmyMatch.group(3)!;
        int mIdx = _shortMonths.indexWhere((m) => mName.startsWith(m.toLowerCase()));
        if (mIdx == -1) mIdx = 10;
        return ('$day ${_shortMonths[mIdx]} $year', '$day ${_longMonths[mIdx]} $year');
      }
    }
    return ('30 Nov 2026', '30 November 2026');
  }

  @override
  Widget build(BuildContext context) {
    // 1. Title & Category Subtitle
    final rawTitle = (_deal['dealName'] ??
            _deal['productName'] ??
            _deal['title'] ??
            'MALLI URID GOTA 2KG')
        .toString()
        .trim();
    final title = rawTitle.toUpperCase();
    final categorySubtitle =
        (_deal['productCategoryName'] ?? _deal['category'] ?? _deal['dealCategory'] ?? 'Grocery offer')
            .toString()
            .trim();

    // 2. Product Image
    final image =
        (_deal['dealImage'] ?? _deal['productImage'] ?? _deal['image'] ?? '').toString().trim();

    // 3. Currency & Prices (preserve Rs / ₹ / £ / $ faithfully)
    String rawCurrency = (_deal['productCurrency'] ?? _deal['currency'] ?? 'Rs').toString().trim();
    if (rawCurrency.isEmpty) {
      rawCurrency = 'Rs';
    }
    final curPrefix = rawCurrency;

    String finalPriceClean = (_deal['productFinalPrice'] ??
            _deal['dealFinalPrice'] ??
            _deal['finalPrice'] ??
            _deal['productPrice'] ??
            '')
        .toString()
        .trim()
        .replaceAll(RegExp(r'^(Rs\.?|£|₹|\$)\s*', caseSensitive: false), '');
    String originalPriceClean =
        (_deal['productPrice'] ?? _deal['dealPrice'] ?? _deal['price'] ?? '')
            .toString()
            .trim()
            .replaceAll(RegExp(r'^(Rs\.?|£|₹|\$)\s*', caseSensitive: false), '');

    final double? finalVal = double.tryParse(finalPriceClean.replaceAll(',', ''));
    final double? origVal = double.tryParse(originalPriceClean.replaceAll(',', ''));

    final String finalPriceText = finalPriceClean.isNotEmpty ? '$curPrefix$finalPriceClean' : '';
    final String originalPriceText =
        (originalPriceClean.isNotEmpty && originalPriceClean != finalPriceClean)
            ? '$curPrefix$originalPriceClean'
            : '';

    // 4. Savings Calculation (e.g. "Save £0.50" & "£0.50")
    String savingsAmountText = '';
    if (origVal != null && finalVal != null && origVal > finalVal) {
      final diff = origVal - finalVal;
      final hasDecimals = finalPriceClean.contains('.') ||
          originalPriceClean.contains('.') ||
          (diff % 1 != 0);
      final diffFormatted = hasDecimals ? diff.toStringAsFixed(2) : diff.toStringAsFixed(0);
      savingsAmountText = '$curPrefix$diffFormatted';
    }
    final String savingsPillText =
        savingsAmountText.isNotEmpty ? 'Save $savingsAmountText' : '';

    // 5. Discount Badge (Top-Left of Hero Card, e.g. "10% OFF")
    String rawDiscount =
        (_deal['productDiscountPercentage'] ?? _deal['discount'] ?? '').toString().trim();
    rawDiscount =
        rawDiscount.replaceAll('%', '').replaceAll(RegExp(r'off', caseSensitive: false), '').trim();
    if (rawDiscount.isEmpty &&
        origVal != null &&
        finalVal != null &&
        origVal > finalVal &&
        origVal > 0) {
      rawDiscount = (((origVal - finalVal) / origVal) * 100).round().toString();
    }
    final String discountBadgeText = (rawDiscount.isNotEmpty && rawDiscount != '0')
        ? '$rawDiscount% OFF'
        : ((_deal['badgeText'] ?? '').toString().trim().isNotEmpty
            ? _deal['badgeText'].toString().trim().toUpperCase()
            : '10% OFF');

    // 6. Expiry Dates
    final rawExpiry =
        (_deal['dealExpiredDate'] ?? _deal['expireDate'] ?? 'Nov 30, 2026').toString();
    final (validUntilShort, offerEndsLong) = _parseExpiryDates(rawExpiry);

    // 7. About This Deal Text
    final rawDescription =
        (_deal['dealDescription'] ?? _deal['description'] ?? '').toString().trim();
    final titleCaseProduct = _toTitleCase(rawTitle);
    final String aboutDealText =
        (rawDescription.isNotEmpty && rawDescription.toLowerCase() != rawTitle.toLowerCase())
            ? rawDescription
            : (savingsAmountText.isNotEmpty
                ? 'Enjoy $savingsAmountText off $titleCaseProduct at the participating store.'
                : 'Enjoy $discountBadgeText on $titleCaseProduct at the participating store.');

    // 8. Store Details
    final String rawStoreName = (_deal['agentName'] ??
            _deal['productAgentName'] ??
            widget.shopName ??
            'SPAR Supermarket')
        .toString()
        .trim();
    // If SPAR returns multiple branches joined with " OR ", display primary branch cleanly
    final String primaryStoreName = rawStoreName.contains(' OR ')
        ? rawStoreName.split(' OR ').first.trim()
        : rawStoreName;
    final String storeName =
        primaryStoreName.isNotEmpty ? primaryStoreName.toUpperCase() : 'SPAR SUPERMARKET';
    final String storeInitial = storeName[0].toUpperCase();

    final String rawAddress =
        (_deal['agentAddress'] ?? _deal['productAddress'] ?? widget.shopAddress ?? '')
            .toString()
            .trim();
    final String locationCity =
        (rawAddress.isEmpty || rawAddress.toLowerCase() == 'participating store')
            ? 'Participating Store'
            : rawAddress;

    final String rawDistance =
        (_deal['agentDistance'] ?? _deal['productDistance'] ?? '').toString().trim();
    final String distanceText = rawDistance.isEmpty
        ? ''
        : (rawDistance.toLowerCase().contains('mi') || rawDistance.toLowerCase().contains('km')
            ? rawDistance
            : '${rawDistance}km');

    // 9. Pack Size for Offer Terms #1
    final packMatch =
        RegExp(r'\b(\d+(?:\.\d+)?\s*(?:kg|g|ml|l|oz|lb))\b', caseSensitive: false)
            .firstMatch(rawTitle);
    final String packTermText = packMatch != null
        ? '1. Valid on the featured ${packMatch.group(1)!.toLowerCase().replaceAll(' ', '')} pack only.'
        : '1. Valid on the featured pack only.';

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        Navigator.pop(context, {
          'dealId': _numericDealId,
          'isFavourite': _isFavourite,
        });
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: const Color(0xFFF6F5FA),
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              // Top Bar: Back Arrow + "Deal details" + Share & Heart Circular Buttons
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 16, 10),
                child: Row(
                  children: [
                    InkWell(
                      onTap: () => Navigator.pop(context, {
                        'dealId': _numericDealId,
                        'isFavourite': _isFavourite,
                      }),
                      borderRadius: BorderRadius.circular(20),
                      child: const Padding(
                        padding: EdgeInsets.all(6.0),
                        child: Icon(
                          Icons.arrow_back_rounded,
                          color: Color(0xFF231934),
                          size: 22,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    const Expanded(
                      child: Text(
                        'Deal details',
                        style: TextStyle(
                          fontSize: 19.5,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF231934),
                          letterSpacing: -0.3,
                        ),
                      ),
                    ),
                    _buildTopCircleIconButton(
                      icon: Icons.share_outlined,
                      iconColor: const Color(0xFF231934),
                      onTap: _shareDeal,
                    ),
                    const SizedBox(width: 8),
                    _buildTopCircleIconButton(
                      icon: _isFavourite
                          ? Icons.favorite_rounded
                          : Icons.favorite_border_rounded,
                      iconColor: _isFavourite
                          ? const Color(0xFFE11D48)
                          : const Color(0xFF231934),
                      onTap: _toggleFavourite,
                    ),
                  ],
                ),
              ),

              // Main Scrollable Content
              Expanded(
                child: SingleChildScrollView(
                  controller: _scrollController,
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 2, 16, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Hero Product Image Card
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: const Color(0xFFE9E5F2), width: 1),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF231934).withOpacity(0.03),
                              blurRadius: 10,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: Container(
                          height: 215,
                          width: double.infinity,
                          decoration: BoxDecoration(
                            color: const Color(0xFFF2EFFA),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Stack(
                            children: [
                              // Centered Product Image
                              Positioned.fill(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 20,
                                    vertical: 12,
                                  ),
                                  child: image.isNotEmpty && image.startsWith('http')
                                      ? CachedNetworkImage(
                                          imageUrl: image,
                                          fit: BoxFit.contain,
                                          placeholder: (_, __) => const Center(
                                            child: SizedBox(
                                              width: 26,
                                              height: 26,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2.2,
                                                color: Color(0xFF3B1366),
                                              ),
                                            ),
                                          ),
                                          errorWidget: (_, __, ___) => const Center(
                                            child: Icon(
                                              Icons.shopping_bag_outlined,
                                              color: Color(0xFF9E98AE),
                                              size: 56,
                                            ),
                                          ),
                                        )
                                      : const Center(
                                          child: Icon(
                                            Icons.shopping_bag_outlined,
                                            color: Color(0xFF9E98AE),
                                            size: 56,
                                          ),
                                        ),
                                ),
                              ),

                              // Top-left Mint Green Discount Pill ("10% OFF")
                              Positioned(
                                top: 10,
                                left: 10,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 11,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFD6F5E3),
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Text(
                                    discountBadgeText,
                                    style: const TextStyle(
                                      color: Color(0xFF14532D),
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.1,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                      const SizedBox(height: 14),

                      // Product Title (Uppercase Bold)
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 20.5,
                          fontWeight: FontWeight.w900,
                          color: Color(0xFF231934),
                          letterSpacing: -0.3,
                          height: 1.2,
                        ),
                      ),
                      const SizedBox(height: 3),

                      // Category Subtitle ("Grocery offer")
                      Text(
                        categorySubtitle,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: Color(0xFF7E7890),
                        ),
                      ),
                      const SizedBox(height: 8),

                      // Price Row: Final Price + Strikethrough Original Price + Mint "Save £0.50" Pill
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 10,
                        runSpacing: 6,
                        children: [
                          Text(
                            finalPriceText,
                            style: const TextStyle(
                              fontSize: 28,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFF231934),
                              letterSpacing: -0.6,
                              height: 1.1,
                            ),
                          ),
                          if (originalPriceText.isNotEmpty)
                            Text(
                              originalPriceText,
                              style: const TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF8E889E),
                                decoration: TextDecoration.lineThrough,
                              ),
                            ),
                          if (savingsPillText.isNotEmpty)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4.5,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFD6F5E3),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                savingsPillText,
                                style: const TextStyle(
                                  color: Color(0xFF14532D),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),

                      // Valid Until Row with Calendar Icon
                      Row(
                        children: [
                          const Icon(
                            Icons.calendar_today_outlined,
                            size: 14.5,
                            color: Color(0xFF7E7890),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Valid until $validUntilShort',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: Color(0xFF7E7890),
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 14),

                      // Card 1: About this deal
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: const Color(0xFFE9E5F2)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'About this deal',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF231934),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              aboutDealText,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                color: Color(0xFF6E6880),
                                height: 1.4,
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 10),

                      // Card 2: Available in store (Mint Green Banner Card)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEAFBF1),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: const Color(0xFFCCF2DC)),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.storefront_outlined,
                              color: Color(0xFF231934),
                              size: 27,
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: const [
                                  Text(
                                    'Available in store',
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w800,
                                      color: Color(0xFF231934),
                                    ),
                                  ),
                                  SizedBox(height: 2),
                                  Text(
                                    'Visit the store to enjoy this offer.',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w500,
                                      color: Color(0xFF5A6B60),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 10),

                      // Card 3: Available at (Store Info + Get directions button)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: const Color(0xFFE9E5F2)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Available at',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF231934),
                              ),
                            ),
                            const SizedBox(height: 10),
                            InkWell(
                              onTap: () => _openDirections(storeName, locationCity),
                              borderRadius: BorderRadius.circular(10),
                              child: Row(
                                children: [
                                  Container(
                                    width: 40,
                                    height: 40,
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF210F37),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    alignment: Alignment.center,
                                    child: Text(
                                      storeInitial,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 16,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          storeName,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w800,
                                            color: Color(0xFF231934),
                                          ),
                                        ),
                                        const SizedBox(height: 3),
                                        Row(
                                          children: [
                                            const Icon(
                                              Icons.location_on_outlined,
                                              size: 14,
                                              color: Color(0xFF7E7890),
                                            ),
                                            const SizedBox(width: 3),
                                            Expanded(
                                              child: Text(
                                                distanceText.isNotEmpty
                                                    ? '$locationCity · $distanceText'
                                                    : locationCity,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontSize: 12.5,
                                                  fontWeight: FontWeight.w500,
                                                  color: Color(0xFF7E7890),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                  const Icon(
                                    Icons.chevron_right_rounded,
                                    color: Color(0xFF4A4458),
                                    size: 22,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),
                            SizedBox(
                              width: double.infinity,
                              height: 40,
                              child: OutlinedButton.icon(
                                onPressed: () => _openDirections(storeName, locationCity),
                                style: OutlinedButton.styleFrom(
                                  side: const BorderSide(
                                    color: Color(0xFF8B5CF6),
                                    width: 1.1,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  backgroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(horizontal: 12),
                                ),
                                icon: const Icon(
                                  Icons.location_on_outlined,
                                  size: 17,
                                  color: Color(0xFF6D28D9),
                                ),
                                label: const Text(
                                  'Get directions',
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF6D28D9),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 10),

                      // Card 4: Offer terms
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: const Color(0xFFE9E5F2)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Offer terms',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF231934),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              packTermText,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w500,
                                color: Color(0xFF6E6880),
                                height: 1.45,
                              ),
                            ),
                            const SizedBox(height: 3),
                            const Text(
                              '2. Subject to availability.',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w500,
                                color: Color(0xFF6E6880),
                                height: 1.45,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              '3. Offer ends $offerEndsLong.',
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w500,
                                color: Color(0xFF6E6880),
                                height: 1.45,
                              ),
                            ),
                            const SizedBox(height: 10),
                            const Divider(
                              color: Color(0xFFF0EDF6),
                              height: 1,
                              thickness: 1,
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'Illustrative offer details.',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w500,
                                color: Color(0xFF9E98AE),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        bottomNavigationBar: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          decoration: const BoxDecoration(
            color: Color(0xFFF6F5FA),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: double.infinity,
                  height: 46,
                  child: ElevatedButton.icon(
                    onPressed: _saveDeal,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF3B1366),
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: Icon(
                      _isSaved ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
                      color: Colors.white,
                      size: 19,
                    ),
                    label: Text(
                      _isSaved ? 'Saved deal' : 'Save deal',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Find saved offers in your deals.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                    color: Color(0xFF7E7890),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      ),
    );
  }

  Widget _buildTopCircleIconButton({
    required IconData icon,
    required Color iconColor,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.white,
      shape: const CircleBorder(
        side: BorderSide(color: Color(0xFFE9E5F2), width: 1),
      ),
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: SizedBox(
          width: 38,
          height: 38,
          child: Icon(
            icon,
            color: iconColor,
            size: 18.5,
          ),
        ),
      ),
    );
  }
}
