import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../mydd_auth_service.dart';
import '../screens/invite_friends_screen.dart';
import 'my_wallet_bottom_sheet.dart';

/// Represents a single dynamic wallet program for a shop
/// (supports Points wallets, Visit-stamp wallets, Voucher wallets, and Gift Cards).
class _ShopWalletModel {
  final String walletId;
  final String walletLabel; // e.g. "Points Wallet", "Visit Rewards", "Voucher Wallet"
  final int walletType; // 1 = Points, 2 = Visit Stamps, 3 = Voucher/Credit
  final String agentId;
  final String storeName;
  final String address;
  final String distance;
  final int earnedPoints;
  final int targetPoints;
  final String currency;
  final String conversionRule; // e.g. "1000 points = INR100"
  final String earningRule; // e.g. "Earn 10 points for every INR100 spend"
  final String minimumSpend;
  final String termsText;
  final String faqText;
  final String recommendText;
  final int visitCount;
  final int targetVisitCount;
  final String freeVisitDealName;
  final List<WalletVoucherItem> vouchers;
  final List<WalletGiftCardItem> giftCards;

  const _ShopWalletModel({
    required this.walletId,
    required this.walletLabel,
    this.walletType = 1,
    required this.agentId,
    required this.storeName,
    required this.address,
    required this.distance,
    required this.earnedPoints,
    required this.targetPoints,
    required this.currency,
    required this.conversionRule,
    required this.earningRule,
    this.minimumSpend = '',
    this.termsText = '',
    this.faqText = '',
    this.recommendText = '',
    this.visitCount = 0,
    this.targetVisitCount = 0,
    this.freeVisitDealName = '',
    this.vouchers = const [],
    this.giftCards = const [],
  });

  String get totalVoucherFormatted {
    if (vouchers.isEmpty) return '${currency}0';
    double sum = 0;
    for (final v in vouchers) {
      sum += double.tryParse(v.voucherPrice.replaceAll(',', '').trim()) ?? 0;
    }
    final formatted = sum == sum.roundToDouble() ? sum.toInt().toString() : sum.toStringAsFixed(2);
    return '$currency$formatted';
  }

  Map<String, dynamic> toJson() => {
        'walletId': walletId,
        'walletLabel': walletLabel,
        'walletType': walletType,
        'agentId': agentId,
        'storeName': storeName,
        'address': address,
        'distance': distance,
        'earnedPoints': earnedPoints,
        'targetPoints': targetPoints,
        'currency': currency,
        'conversionRule': conversionRule,
        'earningRule': earningRule,
        'minimumSpend': minimumSpend,
        'termsText': termsText,
        'faqText': faqText,
        'recommendText': recommendText,
        'visitCount': visitCount,
        'targetVisitCount': targetVisitCount,
        'freeVisitDealName': freeVisitDealName,
        'vouchers': vouchers
            .map((v) => {
                  'voucherId': v.voucherId,
                  'voucherUUID': v.voucherUUID,
                  'voucherPrice': v.voucherPrice,
                  'currency': v.currency,
                  'voucherText': v.voucherText,
                  'voucherRedeemedText': v.voucherRedeemedText,
                  'voucherColorCode': v.voucherColorCode,
                  'voucherRedeemEnabled': v.redeemEnabled ? '1' : '0',
                })
            .toList(),
        'giftCards': giftCards
            .map((g) => {
                  'giftId': g.giftId,
                  'giftVoucherId': g.giftVoucherId,
                  'giftStatus': g.giftStatus,
                  'giftPrice': g.giftPrice,
                  'giftSellingPrice': g.giftSellingPrice,
                  'currency': g.currency,
                  'discountValue': g.discountValue,
                  'giftExpireDate': g.giftExpireDate,
                  'giftText': g.giftText,
                  'giftTextRemark': g.giftTextRemark,
                  'borderColor': g.borderColor,
                  'agentName': g.agentName,
                  'agentImage': g.agentImage,
                  'giftBackgroundImage': g.giftBackgroundImage,
                  'giftCardUUID': g.giftCardUUID,
                })
            .toList(),
      };

  factory _ShopWalletModel.fromJson(Map<String, dynamic> json) {
    final curr = (json['currency'] ?? '£').toString();
    final name = (json['storeName'] ?? '').toString();
    final rawV = json['vouchers'];
    final rawG = json['giftCards'];
    return _ShopWalletModel(
      walletId: (json['walletId'] ?? '').toString(),
      walletLabel: (json['walletLabel'] ?? 'Points Wallet').toString(),
      walletType: (json['walletType'] as num?)?.toInt() ?? 1,
      agentId: (json['agentId'] ?? '').toString(),
      storeName: name,
      address: (json['address'] ?? '').toString(),
      distance: (json['distance'] ?? '').toString(),
      earnedPoints: (json['earnedPoints'] as num?)?.toInt() ?? 0,
      targetPoints: (json['targetPoints'] as num?)?.toInt() ?? 1000,
      currency: curr,
      conversionRule: (json['conversionRule'] ?? '').toString(),
      earningRule: (json['earningRule'] ?? '').toString(),
      minimumSpend: (json['minimumSpend'] ?? '').toString(),
      termsText: (json['termsText'] ?? '').toString(),
      faqText: (json['faqText'] ?? '').toString(),
      recommendText: (json['recommendText'] ?? '').toString(),
      visitCount: (json['visitCount'] as num?)?.toInt() ?? 0,
      targetVisitCount: (json['targetVisitCount'] as num?)?.toInt() ?? 0,
      freeVisitDealName: (json['freeVisitDealName'] ?? '').toString(),
      vouchers: rawV is List
          ? rawV
              .whereType<Map>()
              .map((e) => WalletVoucherItem.fromJson(Map<String, dynamic>.from(e), defaultCurrency: curr))
              .toList()
          : const [],
      giftCards: rawG is List
          ? rawG
              .whereType<Map>()
              .map((e) => WalletGiftCardItem.fromJson(
                    Map<String, dynamic>.from(e),
                    defaultAgentName: name,
                    defaultCurrency: curr,
                  ))
              .toList()
          : const [],
    );
  }
}

/// Dynamic User Wallet tab embedded directly inside BrandProfileScreen.
/// Preloads and caches live per-shop wallet data via MyDD `getAgentDetailsV4`
/// (+ `getMyPointListV3` enrichment) so opening the tab is instantaneous and
/// dynamically supports shops with one or multiple wallets and vouchers.
class ShopWalletTabView extends StatefulWidget {
  final String shopId;
  final String brandName;
  final String brandAddress;
  final String brandLogo;
  final bool embeddedInScrollView;

  const ShopWalletTabView({
    super.key,
    required this.shopId,
    required this.brandName,
    this.brandAddress = '',
    this.brandLogo = '',
    this.embeddedInScrollView = false,
  });

  // In-memory cache + deduplicated in-flight preloaders across shops
  static final Map<String, List<_ShopWalletModel>> _memoryCache = {};
  static final Map<String, DateTime> _memoryCacheTime = {};
  static final Map<String, Future<List<_ShopWalletModel>>> _inFlightFetches = {};
  static final ValueNotifier<int> cacheVersion = ValueNotifier<int>(0);
  static Map<String, dynamic>? _cachedPointListType1;
  static Map<String, dynamic>? _cachedPointListType2;
  static DateTime? _pointListCacheTime;
  static Future<void>? _globalWarmFuture;
  static String? _cachedEffectiveToken;

  static String _cacheKey(String shopId) => 'shop_wallet_cache_v2_${shopId.trim()}';
  static const String _globalPt1Key = 'cached_mydd_point_list_t1_v1';
  static const String _globalPt2Key = 'cached_mydd_point_list_t2_v1';

  /// Returns true if the user currently has at least one real wallet (points,
  /// visit rewards, voucher, or gift card) at [shopId] based on memory cache or
  /// the pre-warmed global `getMyPointListV3` cache.
  static bool hasShopWallet(String? shopId) {
    final cleanId = shopId?.trim() ?? '';
    if (cleanId.isEmpty) return false;
    final mem = _memoryCache[cleanId];
    if (mem != null) return mem.isNotEmpty;
    if (_cachedPointListType1 != null || _cachedPointListType2 != null) {
      final matched = _buildWalletsFromResponses(
        cleanShopId: cleanId,
        fallbackBrandName: '',
        fallbackBrandAddress: '',
        v4Agent: null,
        pointsResType1: _cachedPointListType1,
        pointsResType2: _cachedPointListType2,
      );
      return matched.isNotEmpty;
    }
    return false;
  }

  /// Pre-warms the user's global MyDD wallet list (`getMyPointListV3` type 1 & 2)
  /// once at app startup (HomeScreen) and hydrates from SharedPreferences in ~2ms,
  /// so opening ANY shop's Wallet tab renders live points & vouchers at 0ms.
  static Future<void> warmGlobalWalletsCache({bool forceRefresh = false}) {
    if (!forceRefresh && _globalWarmFuture != null) return _globalWarmFuture!;
    if (!forceRefresh &&
        _pointListCacheTime != null &&
        DateTime.now().difference(_pointListCacheTime!).inSeconds < 90 &&
        (_cachedPointListType1 != null || _cachedPointListType2 != null)) {
      return Future.value();
    }

    final future = () async {
      try {
        final prefs = await SharedPreferences.getInstance();
        // 1. Hydrate disk-cached point lists immediately (~2ms)
        if (_cachedPointListType1 == null) {
          final raw1 = prefs.getString(_globalPt1Key);
          if (raw1 != null && raw1.isNotEmpty) {
            final decoded = jsonDecode(raw1);
            if (decoded is Map) {
              _cachedPointListType1 = Map<String, dynamic>.from(decoded);
            }
          }
        }
        if (_cachedPointListType2 == null) {
          final raw2 = prefs.getString(_globalPt2Key);
          if (raw2 != null && raw2.isNotEmpty) {
            final decoded = jsonDecode(raw2);
            if (decoded is Map) {
              _cachedPointListType2 = Map<String, dynamic>.from(decoded);
            }
          }
        }
        if (_cachedPointListType1 != null || _cachedPointListType2 != null) {
          cacheVersion.value++;
        }

        // 2. Refresh live from getMyPointListV3 (type 1 & 2) in parallel
        final token = await MyDDAuthService.ensureValidAccessToken();
        _cachedEffectiveToken = token;
        if (token == null || token.isEmpty) return;

        final savedLat = prefs.getDouble('smart_reels_user_lat');
        final savedLng = prefs.getDouble('smart_reels_user_lng');
        final latStr = (savedLat != null && savedLat != 0) ? savedLat.toString() : '13.0827';
        final lngStr = (savedLng != null && savedLng != 0) ? savedLng.toString() : '80.2707';

        final results = await Future.wait<Map<String, dynamic>?>([
          MyDDAuthService.fetchWalletStorePoints(
            accessToken: token,
            latitude: latStr,
            longitude: lngStr,
            offset: 0,
            count: 50,
            type: '1',
          ),
          MyDDAuthService.fetchWalletStorePoints(
            accessToken: token,
            latitude: latStr,
            longitude: lngStr,
            offset: 0,
            count: 50,
            type: '2',
          ),
        ]);

        if (results[0] != null || results[1] != null) {
          _cachedPointListType1 = results[0] ?? _cachedPointListType1;
          _cachedPointListType2 = results[1] ?? _cachedPointListType2;
          _pointListCacheTime = DateTime.now();
          try {
            if (_cachedPointListType1 != null) {
              await prefs.setString(_globalPt1Key, jsonEncode(_cachedPointListType1));
            }
            if (_cachedPointListType2 != null) {
              await prefs.setString(_globalPt2Key, jsonEncode(_cachedPointListType2));
            }
          } catch (_) {}
          cacheVersion.value++;
        }
      } catch (e) {
        debugPrint('[ShopWalletTabView] warmGlobalWalletsCache error: $e');
      }
    }();

    _globalWarmFuture = future;
    future.whenComplete(() {
      if (_globalWarmFuture == future) {
        _globalWarmFuture = null;
      }
    });
    return future;
  }

  static List<_ShopWalletModel> _buildInstantInitialWallets({
    required String cleanShopId,
    required String brandName,
    required String brandAddress,
  }) {
    final memCached = _memoryCache[cleanShopId];
    if (memCached != null) {
      return List<_ShopWalletModel>.from(memCached);
    }
    // Check pre-warmed global getMyPointListV3 cache synchronously for 0ms match
    if (_cachedPointListType1 != null || _cachedPointListType2 != null) {
      final fromPoints = _buildWalletsFromResponses(
        cleanShopId: cleanShopId,
        fallbackBrandName: brandName,
        fallbackBrandAddress: brandAddress,
        v4Agent: null,
        pointsResType1: _cachedPointListType1,
        pointsResType2: _cachedPointListType2,
      );
      if (fromPoints.isNotEmpty) {
        return fromPoints;
      }
    }
    // Never fabricate a fake 0/1000 wallet when this shop has no wallet for the user
    return const [];
  }

  static String _stripHtmlStatic(String raw) {
    return raw
        .replaceAll(RegExp(r'<[^>]*>'), '')
        .replaceAll('&amp;', '&')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&pound;', '£')
        .replaceAll('&nbsp;', ' ')
        .trim();
  }

  static int _parseIntSafeStatic(dynamic raw, {int fallback = 0}) {
    if (raw == null) return fallback;
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    final cleaned = raw.toString().replaceAll(',', '').trim();
    return int.tryParse(cleaned) ?? double.tryParse(cleaned)?.toInt() ?? fallback;
  }

  static List<WalletVoucherItem> _parseVouchersStatic(dynamic rawList, String defaultCurrency) {
    if (rawList == null) return [];
    final List<dynamic> items = rawList is List ? rawList : (rawList is Map ? [rawList] : []);
    final List<WalletVoucherItem> result = [];
    final Set<String> seenIds = {};
    for (final raw in items) {
      if (raw is! Map) continue;
      final map = Map<String, dynamic>.from(raw);
      final v = WalletVoucherItem.fromJson(map, defaultCurrency: defaultCurrency);
      final key = v.voucherId.isNotEmpty ? v.voucherId : '${v.voucherUUID}_${v.voucherPrice}';
      if (seenIds.contains(key)) continue;
      seenIds.add(key);
      result.add(v);
    }
    return result;
  }

  static List<WalletGiftCardItem> _parseGiftCardsStatic(
    dynamic rawList,
    String storeName,
    String defaultCurrency,
  ) {
    if (rawList == null) return [];
    final List<dynamic> items = rawList is List ? rawList : (rawList is Map ? [rawList] : []);
    return items
        .whereType<Map>()
        .map((e) => WalletGiftCardItem.fromJson(
              Map<String, dynamic>.from(e),
              defaultAgentName: storeName,
              defaultCurrency: defaultCurrency,
            ))
        .toList();
  }

  static List<_ShopWalletModel> _buildWalletsFromResponses({
    required String cleanShopId,
    required String fallbackBrandName,
    required String fallbackBrandAddress,
    required Map<String, dynamic>? v4Agent,
    required Map<String, dynamic>? pointsResType1,
    required Map<String, dynamic>? pointsResType2,
  }) {
    final List<Map<String, dynamic>> matchedPointEntries = [];
    final Set<String> seenEntryKeys = {};

    void collectFromRes(Map<String, dynamic>? res, String sourceType) {
      if (res == null) return;
      final rawAgents = res['agentList'] ?? res['myPointsList'] ?? res['storeList'];
      if (rawAgents is! List) return;
      for (final item in rawAgents) {
        if (item is! Map) continue;
        final map = Map<String, dynamic>.from(item);
        final aId = (map['agentId'] ?? '').toString().trim();
        if (aId != cleanShopId) continue;
        final wType = (map['agentWalletType'] ?? sourceType).toString();
        final wId = (map['walletId'] ?? '${aId}_t$wType').toString();
        if (seenEntryKeys.contains(wId)) {
          final idx = matchedPointEntries.indexWhere(
            (e) => (e['walletId'] ?? '${e['agentId']}_t${e['agentWalletType'] ?? '1'}').toString() == wId,
          );
          if (idx >= 0) {
            final existingVouchers = (matchedPointEntries[idx]['voucherList'] is List)
                ? List<dynamic>.from(matchedPointEntries[idx]['voucherList'] as List)
                : <dynamic>[];
            final newVouchers = (map['voucherList'] is List) ? (map['voucherList'] as List) : <dynamic>[];
            if (newVouchers.isNotEmpty) {
              matchedPointEntries[idx]['voucherList'] = [...existingVouchers, ...newVouchers];
            }
          }
          continue;
        }
        seenEntryKeys.add(wId);
        map['_resolvedWalletKey'] = wId;
        matchedPointEntries.add(map);
      }
    }

    collectFromRes(pointsResType1, '1');
    collectFromRes(pointsResType2, '2');

    final List<_ShopWalletModel> builtWallets = [];

    final String baseName = (v4Agent?['agentCompanyName'] ??
            v4Agent?['agentName'] ??
            (matchedPointEntries.isNotEmpty ? matchedPointEntries.first['agentCompanyName'] : null) ??
            fallbackBrandName)
        .toString()
        .trim();
    final String baseAddress = (v4Agent?['agentAddress'] ??
            (matchedPointEntries.isNotEmpty ? matchedPointEntries.first['agentAddress'] : null) ??
            fallbackBrandAddress)
        .toString()
        .trim()
        .replaceAll(RegExp(r',\s*$'), '');
    final String baseDistance = (v4Agent?['agentDistance'] ??
            (matchedPointEntries.isNotEmpty ? matchedPointEntries.first['distance'] : null) ??
            '')
        .toString()
        .trim();
    final String v4Currency = (v4Agent?['walletCurrency']?.toString().trim().isNotEmpty == true)
        ? v4Agent!['walletCurrency'].toString().trim()
        : '£';
    final int v4Points = _parseIntSafeStatic(v4Agent?['walletAvailablePoints'], fallback: 0);
    final List<WalletVoucherItem> v4Vouchers = _parseVouchersStatic(v4Agent?['walletVoucherList'], v4Currency);
    final List<WalletGiftCardItem> v4GiftCards = _parseGiftCardsStatic(v4Agent?['giftCardList'], baseName, v4Currency);

    // 1. If getAgentDetailsV4 returns an explicit `walletList` / `wallets` array
    final dynamic rawV4Wallets = v4Agent?['walletList'] ?? v4Agent?['wallets'];
    if (rawV4Wallets is List && rawV4Wallets.isNotEmpty) {
      for (int i = 0; i < rawV4Wallets.length; i++) {
        final rawW = rawV4Wallets[i];
        if (rawW is! Map) continue;
        final wMap = Map<String, dynamic>.from(rawW);
        final wCurr = (wMap['walletCurrency'] ?? wMap['currency'] ?? v4Currency).toString().trim();
        final wEarned = _parseIntSafeStatic(wMap['walletAvailablePoints'] ?? wMap['userEarnedPoints'], fallback: v4Points);
        final wTarget = _parseIntSafeStatic(wMap['targetPoints'] ?? wMap['walletTargetPoints'], fallback: 1000);
        final wType = _parseIntSafeStatic(wMap['walletType'] ?? wMap['agentWalletType'], fallback: 1);
        final wTitle = (wMap['walletName'] ?? wMap['walletTitle'] ?? (wType == 2 ? 'Visit Rewards' : 'Wallet ${i + 1}'))
            .toString()
            .trim();
        final wVouchers = _parseVouchersStatic(wMap['walletVoucherList'] ?? wMap['voucherList'], wCurr);
        final wGifts = _parseGiftCardsStatic(wMap['giftCardList'], baseName, wCurr);
        final defaultReward = wCurr == 'INR' || wCurr == '₹' || wCurr == 'Rs' ? '${wCurr}100' : '${wCurr}10';

        builtWallets.add(
          _ShopWalletModel(
            walletId: (wMap['walletId'] ?? 'v4_w_$i').toString(),
            walletLabel: wTitle,
            walletType: wType,
            agentId: cleanShopId,
            storeName: baseName,
            address: baseAddress,
            distance: baseDistance,
            earnedPoints: wEarned,
            targetPoints: wTarget > 0 ? wTarget : 1000,
            currency: wCurr,
            conversionRule: _stripHtmlStatic((wMap['redeemRemarks'] ?? '$wTarget points = $defaultReward').toString()),
            earningRule: _stripHtmlStatic((wMap['pointRemarks'] ?? 'Earn 10 points for every $defaultReward spend').toString()),
            minimumSpend: _stripHtmlStatic((wMap['minimumSpend'] ?? '').toString()),
            termsText: _stripHtmlStatic((wMap['termsAndConditions'] ?? '').toString()),
            faqText: _stripHtmlStatic((wMap['agentPointsFAQ'] ?? '').toString()),
            recommendText: _stripHtmlStatic((wMap['agentRecommendText'] ?? 'Recommend a friend get ${wCurr}0.5 voucher').toString()),
            visitCount: _parseIntSafeStatic(wMap['agentUserVisitCount'] ?? wMap['visitCount']),
            targetVisitCount: _parseIntSafeStatic(wMap['agentUserTargetVisitCount'] ?? wMap['targetVisitCount']),
            freeVisitDealName: (wMap['agentUserFreeDealName'] ?? '').toString().trim(),
            vouchers: wVouchers.isNotEmpty ? wVouchers : (i == 0 ? v4Vouchers : []),
            giftCards: wGifts.isNotEmpty ? wGifts : (i == 0 ? v4GiftCards : []),
          ),
        );
      }
    }

    // 2. Otherwise build from getMyPointListV3 matched entries (1 or multiple), enriched with V4 balances
    if (builtWallets.isEmpty && matchedPointEntries.isNotEmpty) {
      for (int i = 0; i < matchedPointEntries.length; i++) {
        final entry = matchedPointEntries[i];
        final wType = _parseIntSafeStatic(entry['agentWalletType'], fallback: 1);
        final entryVouchers = _parseVouchersStatic(entry['voucherList'] ?? entry['vouchersList'], v4Currency);
        final mergedVouchers = <WalletVoucherItem>[];
        final Set<String> seenVIds = {};
        if (i == 0) {
          for (final v in v4Vouchers) {
            final k = v.voucherId.isNotEmpty ? v.voucherId : '${v.voucherUUID}_${v.voucherPrice}';
            if (seenVIds.add(k)) mergedVouchers.add(v);
          }
        }
        for (final v in entryVouchers) {
          final k = v.voucherId.isNotEmpty ? v.voucherId : '${v.voucherUUID}_${v.voucherPrice}';
          if (seenVIds.add(k)) mergedVouchers.add(v);
        }

        final String resolvedCurr = (v4Agent?['walletCurrency']?.toString().trim().isNotEmpty == true)
            ? v4Currency
            : (mergedVouchers.isNotEmpty ? mergedVouchers.first.currency : '£');
        final int earned = (i == 0 && v4Agent != null && v4Agent.containsKey('walletAvailablePoints'))
            ? v4Points
            : _parseIntSafeStatic(entry['userEarnedPoints'], fallback: v4Points);
        final int target = _parseIntSafeStatic(entry['targetPoints'], fallback: 1000);
        final defaultReward = resolvedCurr == 'INR' || resolvedCurr == '₹' || resolvedCurr == 'Rs'
            ? '${resolvedCurr}100'
            : '${resolvedCurr}10';
        final rawConv = _stripHtmlStatic((entry['redeemRemarks'] ?? '').toString());
        final rawEarn = _stripHtmlStatic((entry['pointRemarks'] ?? '').toString());
        final rawRec = _stripHtmlStatic((entry['agentRecommendText'] ?? '').toString());
        final entryGifts = _parseGiftCardsStatic(entry['giftCardList'], baseName, resolvedCurr);

        final String label = matchedPointEntries.length == 1
            ? (wType == 2 ? 'Visit Rewards' : 'Points Wallet')
            : (wType == 2 ? 'Visit Wallet' : (i == 0 ? 'Points Wallet' : 'Wallet ${i + 1}'));

        builtWallets.add(
          _ShopWalletModel(
            walletId: (entry['_resolvedWalletKey'] ?? 'pt_w_$i').toString(),
            walletLabel: label,
            walletType: wType,
            agentId: cleanShopId,
            storeName: (entry['agentCompanyName']?.toString().trim().isNotEmpty == true)
                ? entry['agentCompanyName'].toString().trim()
                : baseName,
            address: (entry['agentAddress']?.toString().trim().isNotEmpty == true)
                ? entry['agentAddress'].toString().trim().replaceAll(RegExp(r',\s*$'), '')
                : baseAddress,
            distance: (entry['distance']?.toString().trim().isNotEmpty == true)
                ? entry['distance'].toString().trim()
                : baseDistance,
            earnedPoints: earned,
            targetPoints: target > 0 ? target : 1000,
            currency: resolvedCurr,
            conversionRule: rawConv.isNotEmpty ? rawConv : '$target points = $defaultReward',
            earningRule: rawEarn.isNotEmpty ? rawEarn : 'Earn 10 points for every $defaultReward spend',
            minimumSpend: _stripHtmlStatic((entry['minimumSpend'] ?? '').toString()),
            termsText: _stripHtmlStatic((entry['termsAndConditions'] ?? '').toString()),
            faqText: _stripHtmlStatic((entry['agentPointsFAQ'] ?? '').toString()),
            recommendText: rawRec.isNotEmpty
                ? rawRec
                : (resolvedCurr == 'Rs'
                    ? 'Invite friends & earn MyDD rewards'
                    : (resolvedCurr == 'INR' || resolvedCurr == '₹')
                        ? 'Recommend a friend get ₹50 voucher'
                        : 'Recommend a friend get £0.5 voucher'),
            visitCount: _parseIntSafeStatic(entry['agentUserVisitCount']),
            targetVisitCount: _parseIntSafeStatic(entry['agentUserTargetVisitCount']),
            freeVisitDealName: (entry['agentUserFreeDealName'] ?? '').toString().trim(),
            vouchers: mergedVouchers,
            giftCards: entryGifts.isNotEmpty ? entryGifts : (i == 0 ? v4GiftCards : []),
          ),
        );
      }
    }

    // 3. Only build directly from getAgentDetailsV4 when the user actually has
    // real points, vouchers, or gift cards at this shop (never fabricate an empty 0/1000 card).
    final bool hasRealV4Wallet = v4Agent != null &&
        (v4Points > 0 || v4Vouchers.isNotEmpty || v4GiftCards.isNotEmpty);
    if (builtWallets.isEmpty && hasRealV4Wallet) {
      final defaultReward = v4Currency == 'INR' || v4Currency == '₹' || v4Currency == 'Rs'
          ? '${v4Currency}100'
          : '${v4Currency}10';
      builtWallets.add(
        _ShopWalletModel(
          walletId: 'v4_primary_$cleanShopId',
          walletLabel: 'Points Wallet',
          walletType: 1,
          agentId: cleanShopId,
          storeName: baseName,
          address: baseAddress,
          distance: baseDistance,
          earnedPoints: v4Points,
          targetPoints: 1000,
          currency: v4Currency,
          conversionRule: '1000 points = $defaultReward',
          earningRule: 'Earn 10 points for every $defaultReward spend',
          recommendText: v4Currency == 'Rs'
              ? 'Invite friends & earn MyDD rewards'
              : (v4Currency == 'INR' || v4Currency == '₹')
                  ? 'Recommend a friend get ₹50 voucher'
                  : 'Recommend a friend get £0.5 voucher',
          vouchers: v4Vouchers,
          giftCards: v4GiftCards,
        ),
      );
    }

    // 4. If a single Points wallet ALSO has an active Visit-Stamp reward program, surface it as a 2nd wallet dynamically
    if (builtWallets.length == 1 && builtWallets.first.targetVisitCount > 0 && builtWallets.first.walletType != 2) {
      final primary = builtWallets.first;
      builtWallets.add(
        _ShopWalletModel(
          walletId: 'visit_${primary.agentId}',
          walletLabel: 'Visit Rewards',
          walletType: 2,
          agentId: primary.agentId,
          storeName: primary.storeName,
          address: primary.address,
          distance: primary.distance,
          earnedPoints: primary.earnedPoints,
          targetPoints: primary.targetPoints,
          currency: primary.currency,
          conversionRule: primary.conversionRule,
          earningRule: primary.freeVisitDealName.isNotEmpty
              ? 'Collect ${primary.targetVisitCount} visits to unlock ${primary.freeVisitDealName}'
              : 'Collect ${primary.targetVisitCount} store visits to unlock a free reward',
          recommendText: primary.recommendText,
          visitCount: primary.visitCount,
          targetVisitCount: primary.targetVisitCount,
          freeVisitDealName: primary.freeVisitDealName,
          vouchers: primary.vouchers,
          giftCards: primary.giftCards,
        ),
      );
    }

    return builtWallets;
  }

  /// Preloads a shop's wallets in the background (call from BrandProfileScreen.initState / _fetchShopRewards)
  /// so tapping the Wallet tab opens immediately with zero shimmer.
  static Future<void> preloadShopWallets({
    required String shopId,
    required String brandName,
    String brandAddress = '',
    bool forceRefresh = false,
  }) async {
    await _preloadShopWalletsInternal(
      shopId: shopId,
      brandName: brandName,
      brandAddress: brandAddress,
      forceRefresh: forceRefresh,
    );
  }

  static Future<List<_ShopWalletModel>> _preloadShopWalletsInternal({
    required String shopId,
    required String brandName,
    String brandAddress = '',
    bool forceRefresh = false,
  }) {
    final cleanShopId = shopId.trim();
    if (cleanShopId.isEmpty) return Future.value(const []);

    if (!forceRefresh) {
      final existingInFlight = _inFlightFetches[cleanShopId];
      if (existingInFlight != null) return existingInFlight;

      final cached = _memoryCache[cleanShopId];
      final cachedAt = _memoryCacheTime[cleanShopId];
      if (cached != null &&
          cached.isNotEmpty &&
          cachedAt != null &&
          DateTime.now().difference(cachedAt).inSeconds < 45) {
        return Future.value(cached);
      }
    }

    final future = _fetchAndCacheShopWallets(
      cleanShopId: cleanShopId,
      brandName: brandName,
      brandAddress: brandAddress,
      forceRefresh: forceRefresh,
    );
    _inFlightFetches[cleanShopId] = future;
    future.whenComplete(() {
      if (_inFlightFetches[cleanShopId] == future) {
        _inFlightFetches.remove(cleanShopId);
      }
    });
    return future;
  }

  static Future<List<_ShopWalletModel>> _fetchAndCacheShopWallets({
    required String cleanShopId,
    required String brandName,
    required String brandAddress,
    required bool forceRefresh,
  }) async {
    try {
      final token = await MyDDAuthService.ensureValidAccessToken();
      _cachedEffectiveToken = token;

      final prefs = await SharedPreferences.getInstance();
      final savedLat = prefs.getDouble('smart_reels_user_lat');
      final savedLng = prefs.getDouble('smart_reels_user_lng');
      final latStr = (savedLat != null && savedLat != 0) ? savedLat.toString() : '13.0827';
      final lngStr = (savedLng != null && savedLng != 0) ? savedLng.toString() : '80.2707';

      final bool hasFreshPointList = !forceRefresh &&
          _pointListCacheTime != null &&
          DateTime.now().difference(_pointListCacheTime!).inSeconds < 90 &&
          (_cachedPointListType1 != null || _cachedPointListType2 != null);

      // Start getAgentDetailsV4 and (if needed) global point list refresh in parallel
      final v4Future = MyDDAuthService.fetchAgentDetails(
        agentId: cleanShopId,
        latitude: latStr,
        longitude: lngStr,
        accessToken: token,
      );

      final Future<void> warmPointsFuture = hasFreshPointList
          ? Future.value()
          : warmGlobalWalletsCache(forceRefresh: forceRefresh);

      // Stage 1: Publish authoritative getAgentDetailsV4 immediately without waiting for slow getMyPointListV3!
      final Map<String, dynamic>? v4Agent = await v4Future;
      final stage1Wallets = _buildWalletsFromResponses(
        cleanShopId: cleanShopId,
        fallbackBrandName: brandName,
        fallbackBrandAddress: brandAddress,
        v4Agent: v4Agent,
        pointsResType1: _cachedPointListType1,
        pointsResType2: _cachedPointListType2,
      );

      _memoryCache[cleanShopId] = stage1Wallets;
      _memoryCacheTime[cleanShopId] = DateTime.now();
      cacheVersion.value++;
      try {
        if (stage1Wallets.isNotEmpty) {
          await prefs.setString(
            _cacheKey(cleanShopId),
            jsonEncode(stage1Wallets.map((w) => w.toJson()).toList()),
          );
        } else {
          await prefs.remove(_cacheKey(cleanShopId));
        }
      } catch (_) {}

      // Stage 2: Enrich in background once global getMyPointListV3 completes (adds rules / multi-wallet entries)
      if (!hasFreshPointList) {
        warmPointsFuture.then((_) async {
          final enriched = _buildWalletsFromResponses(
            cleanShopId: cleanShopId,
            fallbackBrandName: brandName,
            fallbackBrandAddress: brandAddress,
            v4Agent: v4Agent,
            pointsResType1: _cachedPointListType1,
            pointsResType2: _cachedPointListType2,
          );
          _memoryCache[cleanShopId] = enriched;
          _memoryCacheTime[cleanShopId] = DateTime.now();
          cacheVersion.value++;
          try {
            if (enriched.isNotEmpty) {
              await prefs.setString(
                _cacheKey(cleanShopId),
                jsonEncode(enriched.map((w) => w.toJson()).toList()),
              );
            } else {
              await prefs.remove(_cacheKey(cleanShopId));
            }
          } catch (_) {}
        });
      }

      return stage1Wallets;
    } catch (e) {
      debugPrint('[ShopWalletTabView] Error preloading/fetching shop wallets: $e');
      return _memoryCache[cleanShopId] ?? const [];
    }
  }

  static Future<List<_ShopWalletModel>> _readDiskCache(String cleanShopId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_cacheKey(cleanShopId));
      if (raw == null || raw.isEmpty) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((e) => _ShopWalletModel.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  @override
  State<ShopWalletTabView> createState() => _ShopWalletTabViewState();
}

class _ShopWalletTabViewState extends State<ShopWalletTabView> with AutomaticKeepAliveClientMixin {
  String? _effectiveToken;
  late List<_ShopWalletModel> _wallets;
  int _selectedWalletIndex = 0;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _effectiveToken = ShopWalletTabView._cachedEffectiveToken;
    _wallets = ShopWalletTabView._buildInstantInitialWallets(
      cleanShopId: widget.shopId.trim(),
      brandName: widget.brandName,
      brandAddress: widget.brandAddress,
    );
    ShopWalletTabView.cacheVersion.addListener(_onGlobalCacheUpdated);
    _loadShopWallets();
  }

  @override
  void didUpdateWidget(covariant ShopWalletTabView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.shopId != widget.shopId) {
      _selectedWalletIndex = 0;
      _wallets = ShopWalletTabView._buildInstantInitialWallets(
        cleanShopId: widget.shopId.trim(),
        brandName: widget.brandName,
        brandAddress: widget.brandAddress,
      );
      _loadShopWallets();
    }
  }

  @override
  void dispose() {
    ShopWalletTabView.cacheVersion.removeListener(_onGlobalCacheUpdated);
    super.dispose();
  }

  void _onGlobalCacheUpdated() {
    if (!mounted) return;
    final cleanId = widget.shopId.trim();
    final updated = ShopWalletTabView._memoryCache[cleanId];
    if (updated != null) {
      setState(() {
        _wallets = List<_ShopWalletModel>.from(updated);
        _effectiveToken = ShopWalletTabView._cachedEffectiveToken;
        if (_wallets.isEmpty || _selectedWalletIndex >= _wallets.length) {
          _selectedWalletIndex = 0;
        }
      });
    }
  }

  Future<void> _loadShopWallets({bool forceRefresh = false}) async {
    if (!mounted) return;
    final cleanId = widget.shopId.trim();

    // 1. Hydrate disk cache immediately (~2ms) if this shop isn't in memory cache yet
    if (ShopWalletTabView._memoryCache[cleanId] == null && !forceRefresh) {
      final diskCached = await ShopWalletTabView._readDiskCache(cleanId);
      if (diskCached.isNotEmpty && mounted) {
        ShopWalletTabView._memoryCache[cleanId] ??= diskCached;
        setState(() {
          _wallets = diskCached;
          if (_selectedWalletIndex >= _wallets.length) {
            _selectedWalletIndex = 0;
          }
        });
      }
    }

    // 2. Fetch live getAgentDetailsV4 silently in the background
    try {
      final freshWallets = await ShopWalletTabView._preloadShopWalletsInternal(
        shopId: cleanId,
        brandName: widget.brandName,
        brandAddress: widget.brandAddress,
        forceRefresh: forceRefresh,
      );

      if (mounted) {
        setState(() {
          _wallets = freshWallets;
          _effectiveToken = ShopWalletTabView._cachedEffectiveToken;
          if (_wallets.isEmpty || _selectedWalletIndex >= _wallets.length) {
            _selectedWalletIndex = 0;
          }
        });
      }
    } catch (e) {
      debugPrint('[ShopWalletTabView] Error loading shop wallets: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);

    if (_wallets.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 44),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF4C2A7C).withValues(alpha: 0.08),
              ),
              child: const Icon(
                Icons.account_balance_wallet_outlined,
                color: Color(0xFF4C2A7C),
                size: 28,
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'No Wallet Available',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Color(0xFF1E1035),
                fontSize: 15.5,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'You do not have an active wallet with ${widget.brandName} yet.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.black54, fontSize: 12.5),
            ),
          ],
        ),
      );
    }

    final wallet = _wallets[_selectedWalletIndex];
    final hasMultipleWallets = _wallets.length > 1;

    final List<Widget> contentChildren = [
      // Dynamic Multi-Wallet Selector Pills (only shown when this shop has > 1 wallet)
      if (hasMultipleWallets) _buildWalletSwitcherPills(),

      // 1. Reward Journey Purple Hero Card + Mint Earning Rule Banner
      if (wallet.walletType == 2 && wallet.targetVisitCount > 0)
        _buildVisitJourneyCard(wallet)
      else
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18.0),
          child: StorePointsHorizonChart(
            earned: wallet.earnedPoints,
            target: wallet.targetPoints,
            conversionRule: wallet.conversionRule,
            earningRule: wallet.earningRule,
            onEarningRuleTap: () => _showTermsSheet(wallet),
          ),
        ),

      // 2. Your Vouchers Section (dynamically renders 1, 2, or N voucher tickets!)
      _buildVouchersSection(wallet),

      // 3. Store Gift Cards (if any returned by getAgentDetailsV4 / getMyPointListV3)
      if (wallet.giftCards.isNotEmpty) _buildGiftCardsSection(wallet),

      // 4. Invite Friends Card (exact design match -> navigates to InviteFriendsScreen)
      _buildInviteFriendsCard(wallet),
    ];

    if (widget.embeddedInScrollView) {
      return Container(
        color: const Color(0xFFF7F6FB),
        padding: EdgeInsets.only(
          top: 14,
          bottom: 24 + MediaQuery.of(context).padding.bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: contentChildren,
        ),
      );
    }

    return Container(
      color: const Color(0xFFF7F6FB),
      child: RefreshIndicator(
        color: const Color(0xFF38166D),
        onRefresh: () => _loadShopWallets(forceRefresh: true),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
          padding: const EdgeInsets.only(top: 14, bottom: 36),
          children: contentChildren,
        ),
      ),
    );
  }

  Widget _buildWalletSwitcherPills() {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      height: 38,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 18),
        itemCount: _wallets.length + (_wallets.length >= 3 ? 1 : 0),
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (ctx, i) {
          if (i == _wallets.length) {
            return GestureDetector(
              onTap: _showWalletPickerSheet,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'All (${_wallets.length})',
                      style: const TextStyle(
                        color: Color(0xFF2E1065),
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(width: 2),
                    const Icon(Icons.keyboard_arrow_down_rounded, size: 16, color: Color(0xFF2E1065)),
                  ],
                ),
              ),
            );
          }

          final w = _wallets[i];
          final selected = i == _selectedWalletIndex;
          return GestureDetector(
            onTap: () => setState(() => _selectedWalletIndex = i),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
              decoration: BoxDecoration(
                color: selected ? const Color(0xFF2E1065) : Colors.white,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: selected ? const Color(0xFF2E1065) : const Color(0xFFE2E8F0),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    w.walletType == 2 ? Icons.verified_outlined : Icons.account_balance_wallet_rounded,
                    size: 14,
                    color: selected ? const Color(0xFF6EE7B7) : const Color(0xFF6B21A8),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    w.walletLabel,
                    style: TextStyle(
                      color: selected ? Colors.white : const Color(0xFF1E1035),
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildVisitJourneyCard(_ShopWalletModel wallet) {
    final target = wallet.targetVisitCount > 0 ? wallet.targetVisitCount : 5;
    final earned = wallet.visitCount.clamp(0, target);
    final progress = (earned / target).clamp(0.0, 1.0);
    final percent = (progress * 100).toStringAsFixed(0);
    final remaining = math.max(0, target - earned);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18),
      child: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF1E0E3E), Color(0xFF38166D), Color(0xFF290E52)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF290E52).withValues(alpha: 0.35),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4.5),
                  decoration: BoxDecoration(
                    color: const Color(0xFFD1FAE5),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.loyalty_rounded, size: 13, color: Color(0xFF065F46)),
                      SizedBox(width: 6),
                      Text(
                        'VISIT REWARDS',
                        style: TextStyle(
                          color: Color(0xFF065F46),
                          fontSize: 11,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Your visit stamp journey',
                  style: TextStyle(color: Color(0xFFE9D5FF), fontSize: 14.5, fontWeight: FontWeight.w500),
                ),
                const SizedBox(height: 6),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      '$earned',
                      style: const TextStyle(color: Colors.white, fontSize: 36, fontWeight: FontWeight.w900, height: 1.0),
                    ),
                    Text(
                      ' / $target visits',
                      style: const TextStyle(color: Color(0xFFD8B4FE), fontSize: 15, fontWeight: FontWeight.w500),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: List.generate(target.clamp(1, 12), (idx) {
                    final filled = idx < earned;
                    return Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: filled ? const Color(0xFF6EE7B7) : const Color(0xFF4C2A7C),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: filled ? Colors.white : const Color(0xFF7C3AED),
                          width: 1.4,
                        ),
                      ),
                      child: Icon(
                        filled ? Icons.check_rounded : Icons.storefront_rounded,
                        size: 14,
                        color: filled ? const Color(0xFF065F46) : const Color(0xFFC4B5FD),
                      ),
                    );
                  }),
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('$percent% complete', style: const TextStyle(color: Color(0xFFC4B5FD), fontSize: 12)),
                    Text(
                      remaining > 0 ? '$remaining more visits to reward' : 'Reward unlocked!',
                      style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          GestureDetector(
            onTap: () => _showTermsSheet(wallet),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
              decoration: BoxDecoration(
                color: const Color(0xFFECFDF5),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFA7F3D0)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.auto_awesome_rounded, size: 17, color: Color(0xFF059669)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      wallet.earningRule,
                      style: const TextStyle(color: Color(0xFF065F46), fontSize: 12.5, fontWeight: FontWeight.w700),
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded, size: 18, color: Color(0xFF059669)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVouchersSection(_ShopWalletModel wallet) {
    final activeVouchers = wallet.vouchers
        .where((v) => (double.tryParse(v.voucherPrice.replaceAll(',', '').trim()) ?? 0) > 0)
        .toList();
    if (activeVouchers.isEmpty) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  activeVouchers.length > 1
                      ? 'Your vouchers (${activeVouchers.length})'
                      : 'Your vouchers',
                  style: const TextStyle(
                    color: Color(0xFF1E1035),
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.2,
                  ),
                ),
                if (activeVouchers.length > 1)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFFD1FAE5),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      'Total ${wallet.totalVoucherFormatted}',
                      style: const TextStyle(
                        color: Color(0xFF065F46),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          ...activeVouchers.map(
            (voucher) => Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
              child: _buildTicketCard(wallet: wallet, voucher: voucher),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTicketCard({
    required _ShopWalletModel wallet,
    required WalletVoucherItem voucher,
  }) {
    final isRed = voucher.voucherColorCode.toLowerCase().contains('e82528') ||
        voucher.voucherColorCode.toLowerCase().contains('e11') ||
        voucher.voucherColorCode.toLowerCase().contains('dc26');
    final bgColor = isRed ? const Color(0xFFFEF2F2) : const Color(0xFFF0FDF4);
    final borderColor = isRed ? const Color(0xFFFECACA) : const Color(0xFFA7F3D0);
    final circleBg = isRed ? const Color(0xFFFEE2E2) : const Color(0xFFD1FAE5);
    final accentColor = isRed ? const Color(0xFFDC2626) : const Color(0xFF059669);
    final dotColor = isRed ? const Color(0xFFFCA5A5) : const Color(0xFF6EE7B7);
    final buttonColor = isRed ? const Color(0xFFDC2626) : const Color(0xFF2E1065);

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          height: 88,
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: borderColor, width: 1.2),
            boxShadow: [
              BoxShadow(
                color: accentColor.withValues(alpha: 0.06),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14.8),
            child: Row(
              children: [
                Container(
                  width: 5,
                  color: buttonColor,
                ),
                const SizedBox(width: 12),
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: circleBg,
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: Icon(
                      Icons.confirmation_number_outlined,
                      color: accentColor,
                      size: 21,
                    ),
                  ),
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
                          color: Color(0xFF64748B),
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        voucher.formattedAmount,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xFF1E1035),
                          fontSize: 22,
                          fontWeight: FontWeight.w900,
                          letterSpacing: -0.4,
                        ),
                      ),
                      if (voucher.voucherRedeemedText.isNotEmpty)
                        Text(
                          voucher.voucherRedeemedText,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: accentColor,
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                    ],
                  ),
                ),
                SizedBox(
                  height: 52,
                  width: 1,
                  child: CustomPaint(
                    painter: _TicketDottedLinePainter(color: dotColor),
                  ),
                ),
                SizedBox(
                  width: 124,
                  child: Center(
                    child: ElevatedButton(
                      onPressed: voucher.redeemEnabled ? () => _showRedeemQrSheet(wallet, voucher) : null,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: buttonColor,
                        disabledBackgroundColor: const Color(0xFFCBD5E1),
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(22),
                        ),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Redeem',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          SizedBox(width: 4),
                          Icon(Icons.arrow_forward_rounded, size: 14, color: Colors.white),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Positioned(
          top: -1,
          right: 118,
          child: Container(
            width: 14,
            height: 7,
            decoration: BoxDecoration(
              color: const Color(0xFFF7F6FB),
              borderRadius: const BorderRadius.vertical(bottom: Radius.circular(7)),
              border: Border(
                bottom: BorderSide(color: borderColor, width: 1.2),
                left: BorderSide(color: borderColor, width: 1.2),
                right: BorderSide(color: borderColor, width: 1.2),
              ),
            ),
          ),
        ),
        Positioned(
          bottom: -1,
          right: 118,
          child: Container(
            width: 14,
            height: 7,
            decoration: BoxDecoration(
              color: const Color(0xFFF7F6FB),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(7)),
              border: Border(
                top: BorderSide(color: borderColor, width: 1.2),
                left: BorderSide(color: borderColor, width: 1.2),
                right: BorderSide(color: borderColor, width: 1.2),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildGiftCardsSection(_ShopWalletModel wallet) {
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(18, 6, 18, 10),
            child: Text(
              'Store Gift Cards',
              style: TextStyle(
                color: Color(0xFF1E1035),
                fontSize: 17,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          ...wallet.giftCards.map((gc) {
            return Container(
              margin: const EdgeInsets.fromLTRB(18, 0, 18, 10),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF38166D), Color(0xFF6B21A8)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  const Icon(Icons.card_giftcard_rounded, color: Color(0xFF6EE7B7), size: 30),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${gc.currency}${gc.giftPrice} Gift Card',
                          style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          gc.giftTextRemark.isNotEmpty ? gc.giftTextRemark : 'Expires ${gc.giftExpireDate}',
                          style: const TextStyle(color: Color(0xFFE9D5FF), fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: const Color(0xFF6EE7B7),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      gc.giftText,
                      style: const TextStyle(
                        color: Color(0xFF065F46),
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildInviteFriendsCard(_ShopWalletModel wallet) {
    return GestureDetector(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => InviteFriendsScreen(
              agentId: wallet.agentId,
              storeName: wallet.storeName,
              accessToken: _effectiveToken,
            ),
          ),
        );
      },
      child: Container(
        margin: const EdgeInsets.fromLTRB(18, 12, 18, 0),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFF1F0F7)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          children: [
            const Icon(Icons.people_outline_rounded, size: 24, color: Color(0xFF6B21A8)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Invite friends',
                    style: TextStyle(
                      color: Color(0xFF0F172A),
                      fontSize: 13.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    wallet.recommendText.isNotEmpty
                        ? wallet.recommendText
                        : 'Recommend a friend get £0.5 voucher',
                    style: const TextStyle(
                      color: Color(0xFF64748B),
                      fontSize: 11.5,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, size: 20, color: Color(0xFF94A3B8)),
          ],
        ),
      ),
    );
  }

  void _showWalletPickerSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE2E8F0),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Select Wallet (${_wallets.length})',
                style: const TextStyle(
                  color: Color(0xFF1E1035),
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 12),
              ...List.generate(_wallets.length, (i) {
                final w = _wallets[i];
                final isSelected = i == _selectedWalletIndex;
                return ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  tileColor: isSelected ? const Color(0xFFF3EEFF) : null,
                  leading: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: isSelected ? const Color(0xFF2E1065) : const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      w.walletType == 2 ? Icons.loyalty_rounded : Icons.account_balance_wallet_rounded,
                      color: isSelected ? const Color(0xFF6EE7B7) : const Color(0xFF6B21A8),
                      size: 20,
                    ),
                  ),
                  title: Text(
                    w.walletLabel,
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5, color: Color(0xFF1E1035)),
                  ),
                  subtitle: Text(
                    w.walletType == 2
                        ? '${w.visitCount} / ${w.targetVisitCount} visits'
                        : '${w.earnedPoints} / ${w.targetPoints} pts • ${w.vouchers.length} voucher${w.vouchers.length == 1 ? '' : 's'}',
                    style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                  ),
                  trailing: isSelected
                      ? const Icon(Icons.check_circle_rounded, color: Color(0xFF2E1065))
                      : const Icon(Icons.chevron_right_rounded, color: Color(0xFF94A3B8)),
                  onTap: () {
                    Navigator.pop(ctx);
                    setState(() => _selectedWalletIndex = i);
                  },
                );
              }),
            ],
          ),
        ),
      ),
    );
  }

  void _showRedeemQrSheet(_ShopWalletModel wallet, WalletVoucherItem voucher) {
    final voucherCode = voucher.voucherUUID.isNotEmpty
        ? voucher.voucherUUID
        : 'DD_REDEEM_${wallet.agentId}_${voucher.voucherId.isNotEmpty ? voucher.voucherId : DateTime.now().millisecondsSinceEpoch % 100000}';

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 16.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 38,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: const Color(0xFFE2E8F0),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Redeem Voucher',
                    style: TextStyle(color: Color(0xFF0F172A), fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  GestureDetector(
                    onTap: () => Navigator.pop(ctx),
                    child: const Icon(Icons.close_rounded, color: Color(0xFF64748B)),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Column(
                  children: [
                    Text(
                      wallet.storeName,
                      style: const TextStyle(color: Color(0xFF0F172A), fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${voucher.voucherText}: ${voucher.formattedAmount}',
                      style: const TextStyle(color: Color(0xFF2E1065), fontSize: 21, fontWeight: FontWeight.w900),
                    ),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 10),
                        ],
                      ),
                      child: QrImageView(
                        data: voucherCode,
                        version: QrVersions.auto,
                        size: 168.0,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      voucherCode,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Color(0xFF64748B),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Show this QR code at checkout to redeem your voucher.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Color(0xFF64748B), fontSize: 12.5),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(ctx),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF2E1065),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: const Text(
                    'Done',
                    style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showTermsSheet(_ShopWalletModel wallet) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(color: const Color(0xFFE2E8F0), borderRadius: BorderRadius.circular(2)),
                ),
              ),
              Text(
                '${wallet.storeName} Rewards',
                style: const TextStyle(color: Color(0xFF1E1035), fontSize: 17, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 12),
              Text(
                wallet.earningRule,
                style: const TextStyle(color: Color(0xFF065F46), fontSize: 14, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Text(
                wallet.conversionRule,
                style: const TextStyle(color: Color(0xFF475569), fontSize: 13.5),
              ),
              if (wallet.minimumSpend.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(wallet.minimumSpend, style: const TextStyle(color: Color(0xFF64748B), fontSize: 12.5)),
              ],
              if (wallet.termsText.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(wallet.termsText, style: const TextStyle(color: Color(0xFF64748B), fontSize: 12.5, height: 1.4)),
              ],
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(ctx),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF2E1065),
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: const Text('Got it', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TicketDottedLinePainter extends CustomPainter {
  final Color color;

  const _TicketDottedLinePainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round;
    double y = 0;
    while (y < size.height) {
      canvas.drawLine(Offset(0, y), Offset(0, math.min(y + 3, size.height)), paint);
      y += 6;
    }
  }

  @override
  bool shouldRepaint(covariant _TicketDottedLinePainter oldDelegate) => oldDelegate.color != color;
}
