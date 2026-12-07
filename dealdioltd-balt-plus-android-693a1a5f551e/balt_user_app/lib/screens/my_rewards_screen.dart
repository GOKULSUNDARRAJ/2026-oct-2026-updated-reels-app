import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../mydd_auth_service.dart';
import '../widgets/my_wallet_bottom_sheet.dart';
import 'product_detail_screen.dart';

/// Opens the Balt / MyDD Points "My Rewards" experience in our own signature purple & mint UI
void showMyRewardsBottomSheet(BuildContext context) {
  showModalBottomSheet(
    context: context,
    backgroundColor: const Color(0xFFF7F6FB),
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => const FractionallySizedBox(
      heightFactor: 0.94,
      child: MyRewardsBottomSheet(),
    ),
  );
}

class _RewardVoucherEntry {
  final String voucherId;
  final String voucherUuid;
  final String voucherText;
  final String voucherPrice;
  final String currency;
  final bool redeemEnabled;
  final String redeemedText;
  final String expiredDate;

  _RewardVoucherEntry({
    required this.voucherId,
    required this.voucherUuid,
    required this.voucherText,
    required this.voucherPrice,
    required this.currency,
    required this.redeemEnabled,
    required this.redeemedText,
    required this.expiredDate,
  });

  factory _RewardVoucherEntry.fromJson(Map<String, dynamic> json, String fallbackCurrency) {
    final rawCurr = (json['currency'] ?? json['voucherCurrency'] ?? fallbackCurrency).toString().trim();
    final curr = _normalizeCurrency(rawCurr);
    final redeemFlag = json['voucherRedeemEnabled'];
    final isEnabled = redeemFlag == 1 ||
        redeemFlag == true ||
        redeemFlag?.toString() == '1' ||
        redeemFlag?.toString().toLowerCase() == 'true';
    final redeemedTxt = (json['voucherRedeemedText'] ?? '').toString().trim();
    final expDate = (json['voucherExpiredDate'] ?? json['expireDate'] ?? '').toString().trim();
    return _RewardVoucherEntry(
      voucherId: (json['voucherId'] ?? '').toString().trim(),
      voucherUuid: (json['voucherUUID'] ?? json['voucherNumber'] ?? json['voucherId'] ?? '').toString().trim(),
      voucherText: (json['voucherText'] ?? json['voucherTitle'] ?? 'Available Balance').toString().trim(),
      voucherPrice: (json['voucherPrice'] ?? '0').toString().trim(),
      currency: curr,
      redeemEnabled: isEnabled && redeemedTxt.isEmpty,
      redeemedText: redeemedTxt,
      expiredDate: expDate,
    );
  }
}

class _RewardStoreEntry {
  final String agentId;
  final String agentName;
  final String agentAddress;
  final String agentImage;
  final String distance;
  final List<_RewardVoucherEntry> vouchers;

  _RewardStoreEntry({
    required this.agentId,
    required this.agentName,
    required this.agentAddress,
    required this.agentImage,
    required this.distance,
    required this.vouchers,
  });

  factory _RewardStoreEntry.fromJson(Map<String, dynamic> json) {
    final rawCurr = (json['currency'] ?? '₹').toString().trim();
    final fallbackCurr = _normalizeCurrency(rawCurr);
    final rawVouchers = json['voucherList'];
    final vouchers = <_RewardVoucherEntry>[];
    if (rawVouchers is List) {
      for (final v in rawVouchers) {
        if (v is Map) {
          vouchers.add(_RewardVoucherEntry.fromJson(Map<String, dynamic>.from(v), fallbackCurr));
        }
      }
    }
    String img = (json['agentImage'] ?? '').toString().trim();
    if (img.startsWith('http://')) img = img.replaceFirst('http://', 'https://');
    if (img.toLowerCase() == 'null' || img.contains('empty_agent')) img = '';

    return _RewardStoreEntry(
      agentId: (json['agentId'] ?? '').toString().trim(),
      agentName: (json['agentCompanyName'] ?? json['agentName'] ?? 'Partner Store').toString().trim(),
      agentAddress: (json['agentAddress'] ?? '').toString().trim(),
      agentImage: img,
      distance: (json['distance'] ?? json['agentDistance'] ?? '').toString().trim(),
      vouchers: vouchers,
    );
  }
}

String _normalizeCurrency(String raw) {
  final c = raw.trim();
  if (c.isEmpty || c.toLowerCase() == 'null') return '₹';
  final upper = c.toUpperCase();
  if (upper == 'INR') return '₹';
  if (upper == 'GBP') return '£';
  if (upper == 'USD') return '\$';
  return c;
}

Color _parseHexColor(String? raw, Color fallback) {
  if (raw == null || raw.trim().isEmpty) return fallback;
  try {
    final hex = raw.replaceAll('#', '').trim();
    if (hex.length == 6) return Color(int.parse('FF$hex', radix: 16));
    if (hex.length == 8) return Color(int.parse(hex, radix: 16));
  } catch (_) {}
  return fallback;
}

class MyRewardsBottomSheet extends StatefulWidget {
  const MyRewardsBottomSheet({super.key});

  @override
  State<MyRewardsBottomSheet> createState() => _MyRewardsBottomSheetState();
}

class _MyRewardsBottomSheetState extends State<MyRewardsBottomSheet> {
  String _activeTab = 'voucher'; // 'voucher' or 'visit'
  bool _isLoading = true;
  String? _effectiveToken;

  List<_RewardStoreEntry> _voucherStores = [];
  List<Map<String, dynamic>> _visitDeals = [];

  @override
  void initState() {
    super.initState();
    _loadRewards();
  }

  Future<void> _loadRewards() async {
    if (mounted) setState(() => _isLoading = true);

    final prefs = await SharedPreferences.getInstance();
    final savedLat = prefs.getDouble('smart_reels_user_lat');
    final savedLng = prefs.getDouble('smart_reels_user_lng');
    final latStr = (savedLat != null && savedLat != 0) ? savedLat.toString() : '13.0827';
    final lngStr = (savedLng != null && savedLng != 0) ? savedLng.toString() : '80.2707';

    final token = await MyDDAuthService.ensureValidAccessToken();
    _effectiveToken = token;

    final stores = <_RewardStoreEntry>[];
    var visits = <Map<String, dynamic>>[];

    if (token != null && token.isNotEmpty) {
      final results = await Future.wait([
        MyDDAuthService.fetchWalletStorePoints(
          accessToken: token,
          latitude: latStr,
          longitude: lngStr,
          count: 30,
          type: '2', // My Rewards -> My Voucher (MyVouchersFragment.kt)
        ).catchError((_) => null),
        MyDDAuthService.fetchVisitDeals(
          accessToken: token,
          latitude: latStr,
          longitude: lngStr,
          count: 30,
        ).catchError((_) => <Map<String, dynamic>>[]),
      ]);

      final voucherRes = results[0] as Map<String, dynamic>?;
      if (voucherRes != null && voucherRes['agentList'] is List) {
        for (final raw in (voucherRes['agentList'] as List)) {
          if (raw is Map) {
            final entry = _RewardStoreEntry.fromJson(Map<String, dynamic>.from(raw));
            if (entry.vouchers.isNotEmpty) {
              stores.add(entry);
            }
          }
        }
      }

      visits = results[1] as List<Map<String, dynamic>>;
    }

    if (!mounted) return;
    setState(() {
      _voucherStores = stores;
      _visitDeals = visits;
      _isLoading = false;
    });
  }

  int get _totalVoucherCount =>
      _voucherStores.fold<int>(0, (sum, s) => sum + s.vouchers.length);

  void _openRedeemDialog(_RewardVoucherEntry voucher, _RewardStoreEntry store) {
    final qrPayload = voucher.voucherUuid.isNotEmpty ? voucher.voucherUuid : voucher.voucherId;
    bool isRedeeming = false;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 14, 22, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 38,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 18),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE2E8F0),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Text(
                  store.agentName,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Color(0xFF1E1035),
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  decoration: BoxDecoration(
                    color: const Color(0xFFECFDF5),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0xFFA7F3D0)),
                  ),
                  child: Text(
                    '${voucher.voucherText} · ${voucher.currency}${voucher.voucherPrice}',
                    style: const TextStyle(
                      color: Color(0xFF047857),
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                if (qrPayload.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF9F7FE),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: const Color(0xFFE4DCF5)),
                    ),
                    child: QrImageView(
                      data: qrPayload,
                      version: QrVersions.auto,
                      size: 185,
                      backgroundColor: Colors.white,
                      eyeStyle: const QrEyeStyle(
                        eyeShape: QrEyeShape.square,
                        color: Color(0xFF1E1035),
                      ),
                      dataModuleStyle: const QrDataModuleStyle(
                        dataModuleShape: QrDataModuleShape.square,
                        color: Color(0xFF1E1035),
                      ),
                    ),
                  ),
                const SizedBox(height: 12),
                const Text(
                  'Show this voucher QR code at the counter to redeem your reward.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Color(0xFF64748B), fontSize: 12.5, height: 1.4),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(ctx),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF1E1035),
                          side: const BorderSide(color: Color(0xFFE2E8F0)),
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        child: const Text('Close', style: TextStyle(fontWeight: FontWeight.w700)),
                      ),
                    ),
                    if (voucher.redeemEnabled && _effectiveToken != null) ...[
                      const SizedBox(width: 10),
                      Expanded(
                        child: ElevatedButton(
                          onPressed: isRedeeming
                              ? null
                              : () async {
                                  setModalState(() => isRedeeming = true);
                                  final res = await MyDDAuthService.redeemStoreVoucher(
                                    accessToken: _effectiveToken!,
                                    voucherId: voucher.voucherId,
                                    agentId: store.agentId,
                                    voucherPrice: voucher.voucherPrice,
                                  );
                                  if (!ctx.mounted) return;
                                  setModalState(() => isRedeeming = false);
                                  Navigator.pop(ctx);
                                  if (mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          res != null
                                              ? 'Voucher redemption request submitted!'
                                              : 'Show QR at store counter to complete redemption.',
                                        ),
                                        backgroundColor: const Color(0xFF3B1178),
                                        behavior: SnackBarBehavior.floating,
                                      ),
                                    );
                                    if (res != null) _loadRewards();
                                  }
                                },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF3B1178),
                            foregroundColor: Colors.white,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          child: isRedeeming
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                                )
                              : const Text('Redeem Now', style: TextStyle(fontWeight: FontWeight.w700)),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openVisitDeal(Map<String, dynamic> deal) {
    final prodId = (deal['productId'] ?? deal['dealId'] ?? '').toString().trim();
    final agentId = (deal['productAgentId'] ?? deal['agentId'] ?? '').toString().trim();
    final shopName = (deal['productAgentName'] ?? deal['agentName'] ?? '').toString().trim();
    final shopLogo = (deal['productAgentImage'] ?? deal['agentImage'] ?? '').toString().trim();
    final img = (deal['dealImage'] ?? deal['productImage'] ?? '').toString().trim();

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ProductDetailScreen(
          deal: {
            ...deal,
            'productId': prodId,
            'dealId': prodId,
            'dealName': (deal['productName'] ?? deal['dealName'] ?? '').toString(),
            'dealImage': img,
            'productImage': img,
            'agentId': agentId,
            'agentName': shopName,
          },
          shopName: shopName,
          shopLogo: shopLogo,
          shopId: agentId,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Column(
        children: [
          // Drag handle
          Center(
            child: Container(
              width: 38,
              height: 4,
              margin: const EdgeInsets.only(top: 10, bottom: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFE2E8F0),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),

          // Header: Back + My Rewards + History Pill
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 2, 18, 12),
            child: Row(
              children: [
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 19, color: Color(0xFF1E1035)),
                ),
                const Text(
                  'My Rewards',
                  style: TextStyle(
                    color: Color(0xFF1E1035),
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.3,
                  ),
                ),
                const Spacer(),
                GestureDetector(
                  onTap: () => showPointsHistoryBottomSheet(context, effectiveToken: _effectiveToken),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.03),
                          blurRadius: 4,
                          offset: const Offset(0, 1),
                        ),
                      ],
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.history_rounded, size: 16, color: Color(0xFF3B1178)),
                        SizedBox(width: 5),
                        Text(
                          'History',
                          style: TextStyle(
                            color: Color(0xFF1E1035),
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Compact Summary Bento Cards (Purple + Mint matching our Wallet/History UI)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _activeTab = 'voucher'),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 13),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF1E0E3E), Color(0xFF38166D)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: _activeTab == 'voucher' ? const Color(0xFFC4B5FD) : Colors.transparent,
                          width: 2,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF290E52).withValues(alpha: 0.22),
                            blurRadius: 10,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 34,
                            height: 34,
                            decoration: const BoxDecoration(
                              color: Color(0xFF4C1D95),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.confirmation_number_outlined, color: Colors.white, size: 18),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'My Vouchers',
                                  style: TextStyle(
                                    color: Color(0xFFD8B4FE),
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    '$_totalVoucherCount active',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 16,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _activeTab = 'visit'),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 13),
                      decoration: BoxDecoration(
                        color: const Color(0xFFECFDF5),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: _activeTab == 'visit' ? const Color(0xFF059669) : const Color(0xFFA7F3D0),
                          width: _activeTab == 'visit' ? 2 : 1,
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 34,
                            height: 34,
                            decoration: const BoxDecoration(
                              color: Color(0xFFD1FAE5),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.local_offer_outlined, color: Color(0xFF059669), size: 18),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Visit Deals',
                                  style: TextStyle(
                                    color: Color(0xFF475569),
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    '${_visitDeals.length} rewards',
                                    style: const TextStyle(
                                      color: Color(0xFF1E1035),
                                      fontSize: 16,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),

          // Signature Segmented Tab Switcher (My Voucher | Visit Deals)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: const Color(0xFFEDE9F7),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      onTap: () => setState(() => _activeTab = 'voucher'),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          color: _activeTab == 'voucher' ? Colors.white : Colors.transparent,
                          borderRadius: BorderRadius.circular(10),
                          boxShadow: _activeTab == 'voucher'
                              ? [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.06),
                                    blurRadius: 6,
                                    offset: const Offset(0, 2),
                                  ),
                                ]
                              : null,
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.confirmation_number_outlined,
                              size: 16,
                              color: _activeTab == 'voucher'
                                  ? const Color(0xFF3B1178)
                                  : const Color(0xFF64748B),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'My Voucher',
                              style: TextStyle(
                                color: _activeTab == 'voucher'
                                    ? const Color(0xFF1E0E3E)
                                    : const Color(0xFF64748B),
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: GestureDetector(
                      onTap: () => setState(() => _activeTab = 'visit'),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          color: _activeTab == 'visit' ? Colors.white : Colors.transparent,
                          borderRadius: BorderRadius.circular(10),
                          boxShadow: _activeTab == 'visit'
                              ? [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.06),
                                    blurRadius: 6,
                                    offset: const Offset(0, 2),
                                  ),
                                ]
                              : null,
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.local_offer_outlined,
                              size: 16,
                              color: _activeTab == 'visit'
                                  ? const Color(0xFF047857)
                                  : const Color(0xFF64748B),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Visit Deals',
                              style: TextStyle(
                                color: _activeTab == 'visit'
                                    ? const Color(0xFF047857)
                                    : const Color(0xFF64748B),
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 12),

          // Content Area
          Expanded(
            child: RefreshIndicator(
              onRefresh: _loadRewards,
              color: const Color(0xFF3B1178),
              child: _isLoading
                  ? _buildLoadingSkeleton()
                  : (_activeTab == 'voucher' ? _buildMyVouchersList() : _buildVisitDealsList()),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLoadingSkeleton() {
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 24),
      itemCount: 3,
      separatorBuilder: (_, __) => const SizedBox(height: 14),
      itemBuilder: (_, __) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFFECEAF5)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: const BoxDecoration(color: Color(0xFFEDEAF6), shape: BoxShape.circle),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 150,
                        height: 13,
                        decoration: BoxDecoration(
                          color: const Color(0xFFEDEAF6),
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        width: 210,
                        height: 10,
                        decoration: BoxDecoration(
                          color: const Color(0xFFF3F1FA),
                          borderRadius: BorderRadius.circular(5),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Container(
              height: 82,
              decoration: BoxDecoration(
                color: const Color(0xFFF3F1FA),
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMyVouchersList() {
    if (_voucherStores.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 64, horizontal: 28),
            child: Column(
              children: [
                Container(
                  width: 68,
                  height: 68,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    border: Border.all(color: const Color(0xFFE4DCF5)),
                  ),
                  child: const Icon(Icons.confirmation_number_outlined, size: 32, color: Color(0xFF6D28D9)),
                ),
                const SizedBox(height: 16),
                const Text(
                  'No earned vouchers yet',
                  style: TextStyle(
                    color: Color(0xFF1E1035),
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Keep visiting partner stores and collecting points to unlock reward vouchers.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Color(0xFF64748B), fontSize: 13, height: 1.4),
                ),
              ],
            ),
          ),
        ],
      );
    }

    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 28),
      itemCount: _voucherStores.length,
      separatorBuilder: (_, __) => const SizedBox(height: 14),
      itemBuilder: (context, index) {
        final store = _voucherStores[index];
        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFFECEAF5)),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF1E1035).withValues(alpha: 0.04),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Store Header Row
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: const Color(0xFF2E1065),
                      borderRadius: BorderRadius.circular(13),
                      border: Border.all(color: const Color(0xFFEDE9FE)),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: store.agentImage.isNotEmpty
                        ? CachedNetworkImage(
                            imageUrl: store.agentImage,
                            fit: BoxFit.cover,
                            errorWidget: (_, __, ___) => Center(
                              child: Text(
                                store.agentName.isNotEmpty ? store.agentName[0].toUpperCase() : 'S',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          )
                        : Center(
                            child: Text(
                              store.agentName.isNotEmpty ? store.agentName[0].toUpperCase() : 'S',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          store.agentName,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xFF1E1035),
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            height: 1.2,
                          ),
                        ),
                        if (store.agentAddress.isNotEmpty || store.distance.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Row(
                            children: [
                              const Icon(Icons.location_on_outlined, size: 13, color: Color(0xFF8B7EB8)),
                              const SizedBox(width: 3),
                              Expanded(
                                child: Text(
                                  [
                                    if (store.agentAddress.isNotEmpty) store.agentAddress,
                                    if (store.distance.isNotEmpty) store.distance,
                                  ].join(' · '),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Color(0xFF64748B),
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 14),

              // Horizontal Ticket-Stub Vouchers (in our own Mint & Deep Purple aesthetic)
              SizedBox(
                height: 92,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  itemCount: store.vouchers.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 10),
                  itemBuilder: (context, vIdx) {
                    final v = store.vouchers[vIdx];
                    return _buildVoucherTicketCard(v, store);
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildVoucherTicketCard(_RewardVoucherEntry voucher, _RewardStoreEntry store) {
    final isActive = voucher.redeemEnabled;
    final bgColor = isActive ? const Color(0xFFECFDF5) : const Color(0xFFFEF2F2);
    final borderColor = isActive ? const Color(0xFFA7F3D0) : const Color(0xFFFECACA);
    final accentBar = isActive ? const Color(0xFF3B1178) : const Color(0xFFDC2626);
    final badgeBg = isActive ? const Color(0xFFD1FAE5) : const Color(0xFFFEE2E2);
    final iconColor = isActive ? const Color(0xFF047857) : const Color(0xFFDC2626);

    return GestureDetector(
      onTap: () => _openRedeemDialog(voucher, store),
      child: Container(
        width: 276,
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: borderColor, width: 1.2),
        ),
        clipBehavior: Clip.antiAlias,
        child: Row(
          children: [
            Container(width: 5, color: accentBar),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(color: badgeBg, shape: BoxShape.circle),
                      child: Icon(Icons.confirmation_number_outlined, color: iconColor, size: 19),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            voucher.voucherText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Color(0xFF475569),
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 2),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              '${voucher.currency}${voucher.voucherPrice}',
                              style: const TextStyle(
                                color: Color(0xFF1E1035),
                                fontSize: 20,
                                fontWeight: FontWeight.w900,
                                letterSpacing: -0.3,
                              ),
                            ),
                          ),
                          if (voucher.expiredDate.isNotEmpty)
                            Text(
                              voucher.expiredDate,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Color(0xFF64748B),
                                fontSize: 10,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: isActive ? const Color(0xFF3B1178) : const Color(0xFFDC2626),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            isActive
                                ? 'Redeem'
                                : (voucher.redeemedText.isNotEmpty ? voucher.redeemedText : 'View'),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (isActive) ...[
                            const SizedBox(width: 3),
                            const Icon(Icons.arrow_forward_rounded, color: Colors.white, size: 13),
                          ],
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
    );
  }

  Widget _buildVisitDealsList() {
    if (_visitDeals.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 64, horizontal: 28),
            child: Column(
              children: [
                Container(
                  width: 68,
                  height: 68,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    border: Border.all(color: const Color(0xFFE4DCF5)),
                  ),
                  child: const Icon(Icons.local_offer_outlined, size: 32, color: Color(0xFF059669)),
                ),
                const SizedBox(height: 16),
                const Text(
                  'No visit deals available',
                  style: TextStyle(
                    color: Color(0xFF1E1035),
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Visit participating stores to unlock exclusive visit rewards and free deals.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Color(0xFF64748B), fontSize: 13, height: 1.4),
                ),
              ],
            ),
          ),
        ],
      );
    }

    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 28),
      itemCount: _visitDeals.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final deal = _visitDeals[index];
        final title = (deal['productName'] ?? deal['dealName'] ?? 'Visit Reward').toString().trim();
        final store = (deal['productAgentName'] ?? deal['agentName'] ?? 'Partner Store').toString().trim();
        final dist = (deal['productDistance'] ?? '').toString().trim();
        final expiry = (deal['dealExpiredDate'] ?? '').toString().trim();
        final badge = (deal['productType'] ?? 'REWARD').toString().trim();
        final badgeColor = _parseHexColor(deal['productTypeColor']?.toString(), const Color(0xFF6D28D9));
        final redeemedText = (deal['redeemedText'] ?? '').toString().trim();
        String img = (deal['dealImage'] ?? deal['productImage'] ?? '').toString().trim();
        if (img.startsWith('http://')) img = img.replaceFirst('http://', 'https://');
        String storeImg = (deal['productAgentImage'] ?? deal['agentImage'] ?? '').toString().trim();
        if (storeImg.startsWith('http://')) storeImg = storeImg.replaceFirst('http://', 'https://');

        return GestureDetector(
          onTap: () => _openVisitDeal(deal),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0xFFECEAF5)),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF1E1035).withValues(alpha: 0.035),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Column(
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 82,
                      height: 82,
                      decoration: BoxDecoration(
                        color: const Color(0xFFF6F4FC),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFECE7F8)),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: img.isNotEmpty
                          ? CachedNetworkImage(
                              imageUrl: img,
                              fit: BoxFit.cover,
                              errorWidget: (_, __, ___) => const Icon(
                                Icons.card_giftcard_rounded,
                                color: Color(0xFF6D28D9),
                                size: 30,
                              ),
                            )
                          : const Icon(
                              Icons.card_giftcard_rounded,
                              color: Color(0xFF6D28D9),
                              size: 30,
                            ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
                                decoration: BoxDecoration(
                                  color: badgeColor.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  badge.toUpperCase(),
                                  style: TextStyle(
                                    color: badgeColor,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              if (redeemedText.isNotEmpty) ...[
                                const SizedBox(width: 6),
                                Text(
                                  redeemedText,
                                  style: const TextStyle(
                                    color: Color(0xFF059669),
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                              const Spacer(),
                              if (expiry.isNotEmpty)
                                Text(
                                  expiry,
                                  style: const TextStyle(
                                    color: Color(0xFF94A3B8),
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Color(0xFF1E1035),
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              height: 1.25,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                const Divider(height: 1, color: Color(0xFFF1F5F9)),
                const SizedBox(height: 9),
                Row(
                  children: [
                    Container(
                      width: 24,
                      height: 24,
                      decoration: const BoxDecoration(
                        color: Color(0xFFEDE9FE),
                        shape: BoxShape.circle,
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: storeImg.isNotEmpty
                          ? CachedNetworkImage(
                              imageUrl: storeImg,
                              fit: BoxFit.cover,
                              errorWidget: (_, __, ___) => const Icon(
                                Icons.storefront_rounded,
                                size: 13,
                                color: Color(0xFF5B21B6),
                              ),
                            )
                          : const Icon(
                              Icons.storefront_rounded,
                              size: 13,
                              color: Color(0xFF5B21B6),
                            ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        store,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xFF334155),
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (dist.isNotEmpty) ...[
                      const SizedBox(width: 6),
                      const Icon(Icons.near_me_outlined, size: 13, color: Color(0xFF6D28D9)),
                      const SizedBox(width: 3),
                      Text(
                        dist,
                        style: const TextStyle(
                          color: Color(0xFF64748B),
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
