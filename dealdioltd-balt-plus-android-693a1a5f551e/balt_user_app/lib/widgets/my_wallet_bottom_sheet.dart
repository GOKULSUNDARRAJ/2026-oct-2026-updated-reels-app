import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../mydd_auth_service.dart';
import '../screens/invite_friends_screen.dart';
import '../screens/location_picker_screen.dart';
import '../screens/my_deals_screen.dart';
import '../screens/product_detail_screen.dart';
import 'my_dd_qr_bottom_sheet.dart';

part 'my_wallet_components_part.dart';

/// Opens the MyDD Points styled My Wallet details in a clean, modern bottom sheet
void showMyWalletBottomSheet(BuildContext context) {
  showModalBottomSheet(
    context: context,
    backgroundColor: const Color(0xFFF7F6FB),
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => FractionallySizedBox(
      heightFactor: 0.94,
      child: const MyWalletBottomSheet(),
    ),
  );
}

/// Opens the SPAR Points & Voucher History bottom sheet directly (e.g. from Profile menu)
void showPointsHistoryBottomSheet(BuildContext context, {String? effectiveToken}) {
  showModalBottomSheet(
    context: context,
    backgroundColor: const Color(0xFFF7F6FB),
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => FractionallySizedBox(
      heightFactor: 0.94,
      child: PointsHistorySheet(effectiveToken: effectiveToken),
    ),
  );
}

/// Model representing product deals / offers matching DD Point app
class WalletDealItem {
  final String dealId;
  final String productId;
  final String dealName;
  final String dealImage;
  final String dealDescription;
  final String productPrice;
  final String productFinalPrice;
  final String productDiscountPercentage;
  final String productCurrency;
  final String dealExpiredDate;
  final String agentId;
  final String agentName;
  bool isFavourite;
  final String badgeText;

  WalletDealItem({
    required this.dealId,
    this.productId = '',
    required this.dealName,
    required this.dealImage,
    this.dealDescription = '',
    required this.productPrice,
    required this.productFinalPrice,
    this.productDiscountPercentage = '',
    this.productCurrency = '£',
    this.dealExpiredDate = '',
    this.agentId = '',
    this.agentName = '',
    this.isFavourite = false,
    this.badgeText = '',
  });

  Map<String, dynamic> toMap([WalletStoreItem? store]) {
    return {
      'dealId': dealId,
      'productId': productId.isNotEmpty ? productId : dealId,
      'id': dealId,
      'dealName': dealName,
      'productName': dealName,
      'title': dealName,
      'dealImage': dealImage,
      'productImage': dealImage,
      'image': dealImage,
      'dealDescription': dealDescription,
      'productDescription': dealDescription,
      'description': dealDescription,
      'productPrice': productPrice,
      'dealPrice': productPrice,
      'price': productPrice,
      'productFinalPrice': productFinalPrice,
      'dealFinalPrice': productFinalPrice,
      'finalPrice': productFinalPrice,
      'productDiscountPercentage': productDiscountPercentage,
      'discount': productDiscountPercentage,
      'productCurrency': productCurrency,
      'currency': productCurrency,
      'dealExpiredDate': dealExpiredDate,
      'expireDate': dealExpiredDate,
      'agentId': agentId.isNotEmpty ? agentId : (store?.agentId ?? ''),
      'productAgentId': agentId.isNotEmpty ? agentId : (store?.agentId ?? ''),
      'agentName': agentName.isNotEmpty ? agentName : (store?.agentCompanyName ?? ''),
      'productAgentName': agentName.isNotEmpty ? agentName : (store?.agentCompanyName ?? ''),
      'agentAddress': store?.agentAddress ?? '',
      'productAddress': store?.agentAddress ?? '',
      'agentDistance': store?.distance ?? '',
      'productDistance': store?.distance ?? '',
      'isFavourite': isFavourite,
      'badgeText': badgeText,
    };
  }

  factory WalletDealItem.fromJson(Map<String, dynamic> json) {
    String cleanHtml(String text) {
      return text
          .replaceAll('&amp;', '&')
          .replaceAll('&quot;', '"')
          .replaceAll('&#39;', "'")
          .replaceAll('&lt;', '<')
          .replaceAll('&gt;', '>')
          .trim();
    }

    final rawName = json['productName']?.toString() ??
        json['dealName']?.toString() ??
        json['name']?.toString() ??
        'Special Deal';
    final name = cleanHtml(rawName);

    final rawDesc = json['dealDescription']?.toString() ??
        json['productDescription']?.toString() ??
        json['description']?.toString() ??
        '';
    final desc = cleanHtml(rawDesc);

    final finalPrice = json['productFinalPrice']?.toString() ??
        json['finalPrice']?.toString() ??
        json['productPrice']?.toString() ??
        '0.00';
    final origPrice = json['productPrice']?.toString() ??
        json['price']?.toString() ??
        finalPrice;
    final curr = json['productCurrency']?.toString() ?? json['currency']?.toString() ?? '£';

    var discount = json['productDiscountPercentage']?.toString() ??
        json['discountPercentage']?.toString() ??
        '';
    discount = discount.replaceAll('%', '').trim();

    String badge = '';
    if (json['badgeText'] != null && json['badgeText'].toString().isNotEmpty) {
      badge = json['badgeText'].toString();
    } else if (discount.isNotEmpty && discount != '0') {
      badge = '$discount% OFF';
    } else if (finalPrice.isNotEmpty && finalPrice != '0.00') {
      badge = '$curr$finalPrice each';
    }

    String imgUrl = json['productImage']?.toString() ??
        json['dealImage']?.toString() ??
        json['image']?.toString() ??
        '';
    if (imgUrl.startsWith('http://')) {
      imgUrl = imgUrl.replaceFirst('http://', 'https://');
    }

    return WalletDealItem(
      dealId: json['dealId']?.toString() ?? json['productId']?.toString() ?? json['id']?.toString() ?? '',
      productId: json['productId']?.toString() ?? '',
      dealName: name,
      dealImage: imgUrl,
      dealDescription: desc,
      productPrice: origPrice,
      productFinalPrice: finalPrice,
      productDiscountPercentage: discount,
      productCurrency: curr,
      dealExpiredDate: json['dealExpiredDate']?.toString() ?? json['expireDate']?.toString() ?? 'Limited Period',
      agentId: json['productAgentId']?.toString() ?? json['agentId']?.toString() ?? '',
      agentName: json['productAgentName']?.toString() ?? json['agentName']?.toString() ?? '',
      isFavourite: json['productFavourite'] == 1 ||
          json['productFavourite']?.toString() == '1' ||
          json['dealFavourite']?.toString() == '1' ||
          json['isFavourite'] == true,
      badgeText: badge,
    );
  }
}

/// Model representing store gift cards matching native DD Point app
class WalletGiftCardItem {
  final int giftId;
  final int giftVoucherId;
  final int giftStatus; // 1 = buy / discount voucher, 2 = active gift card
  final String giftPrice; // e.g. "0.50" or "50"
  final String giftSellingPrice; // e.g. "40"
  final String currency; // "£" or "₹"
  final String discountValue; // "20 OFF"
  final String giftExpireDate; // "11 Nov 2025"
  final String giftText; // "ACTIVE" or "BUY"
  final String giftTextRemark; // "If you buy today only need to pay £40"
  final String borderColor; // "#E9610B"
  final String agentName; // "picknsave"
  final String agentImage;
  final String giftBackgroundImage;
  final String giftCardUUID;

  WalletGiftCardItem({
    required this.giftId,
    this.giftVoucherId = 0,
    this.giftStatus = 2,
    required this.giftPrice,
    this.giftSellingPrice = '',
    this.currency = '£',
    this.discountValue = '',
    this.giftExpireDate = '11 Nov 2025',
    this.giftText = 'ACTIVE',
    this.giftTextRemark = '',
    this.borderColor = '#E9610B',
    this.agentName = 'picknsave',
    this.agentImage = '',
    this.giftBackgroundImage = '',
    this.giftCardUUID = '',
  });

  factory WalletGiftCardItem.fromJson(Map<String, dynamic> json, {String? defaultAgentName, String? defaultCurrency}) {
    final status = int.tryParse(json['giftStatus']?.toString() ?? '2') ?? 2;
    final curr = json['currency']?.toString().isNotEmpty == true ? json['currency'].toString() : (defaultCurrency ?? '£');
    final price = json['giftPrice']?.toString() ?? '0.50';
    final text = json['giftText']?.toString() ?? (status == 2 ? 'ACTIVE' : 'BUY');

    return WalletGiftCardItem(
      giftId: int.tryParse(json['giftId']?.toString() ?? '1') ?? 1,
      giftVoucherId: int.tryParse(json['giftVoucherId']?.toString() ?? '0') ?? 0,
      giftStatus: status,
      giftPrice: price,
      giftSellingPrice: json['giftSellingPrice']?.toString() ?? '',
      currency: curr,
      discountValue: json['discountValue']?.toString() ?? '',
      giftExpireDate: json['giftExpireDate']?.toString() ?? '11 Nov 2025',
      giftText: text,
      giftTextRemark: json['giftTextRemark']?.toString() ?? '',
      borderColor: json['borderColor']?.toString() ?? '#E9610B',
      agentName: json['agentName']?.toString() ?? defaultAgentName ?? 'picknsave',
      agentImage: json['agentImage']?.toString() ?? '',
      giftBackgroundImage: json['giftBackgroundImage']?.toString() ?? '',
      giftCardUUID: json['giftCardUUID']?.toString() ?? 'DD_GC_${DateTime.now().millisecondsSinceEpoch}',
    );
  }
}

/// Model representing each voucher returned in getMyPointListV3 -> voucherList
class WalletVoucherItem {
  final String voucherId;
  final String voucherUUID;
  final String voucherPrice;
  final String currency;
  final String voucherText; // e.g. "Credit Balance", "Voucher"
  final String voucherRedeemedText; // e.g. "Expire on 23:59 21 Jul 27"
  final String voucherColorCode; // e.g. "#1fb56f", "#e82528"
  final bool redeemEnabled;

  const WalletVoucherItem({
    required this.voucherId,
    this.voucherUUID = '',
    required this.voucherPrice,
    this.currency = 'Rs',
    this.voucherText = 'Credit Balance',
    this.voucherRedeemedText = '',
    this.voucherColorCode = '#1fb56f',
    this.redeemEnabled = true,
  });

  String get formattedAmount => '$currency$voucherPrice';

  factory WalletVoucherItem.fromJson(Map<String, dynamic> json, {String defaultCurrency = 'Rs'}) {
    final curr = (json['currency']?.toString().trim().isNotEmpty ?? false)
        ? json['currency'].toString().trim()
        : defaultCurrency;
    return WalletVoucherItem(
      voucherId: json['voucherId']?.toString() ?? '',
      voucherUUID: json['voucherUUID']?.toString() ?? '',
      voucherPrice: json['voucherPrice']?.toString().trim() ?? '0',
      currency: curr,
      voucherText: (json['voucherText']?.toString().trim().isNotEmpty ?? false)
          ? json['voucherText'].toString().trim()
          : 'Credit Balance',
      voucherRedeemedText: json['voucherRedeemedText']?.toString().trim() ?? '',
      voucherColorCode: (json['voucherColorCode']?.toString().trim().isNotEmpty ?? false)
          ? json['voucherColorCode'].toString().trim()
          : '#1fb56f',
      redeemEnabled: json['voucherRedeemEnabled']?.toString() == '1',
    );
  }
}

/// Model representing each store's wallet & points card matching SPAR / MyDD Point getMyPointListV3
class WalletStoreItem {
  final String agentId;
  final String agentCompanyName;
  final String agentAddress;
  final String distance;
  final int userEarnedPoints;
  final int targetPoints;
  final String conversionRule; // e.g. "1000 points = Rs100"
  final String earningRule; // e.g. "Spend Rs100 - Earn 4 Points = Rs0.4"
  final String minimumSpend; // e.g. "Minimum Spend Rs0"
  final String statusTag; // "Standard Points", "Double Points", etc.
  final String availableBalance; // e.g. "Rs100"
  final String currency;
  final String? voucherId;
  final String? voucherUUID;
  final bool redeemEnabled;
  final int notificationCount;
  final String charityName;
  final bool charityEnabled;
  final String recommendFriendText; // "Recommend a friend get £0.5 voucher"
  final bool recommendEnabled;
  final List<WalletVoucherItem> vouchers;
  final List<WalletDealItem> deals;
  final List<WalletGiftCardItem> giftCards;

  WalletStoreItem({
    required this.agentId,
    required this.agentCompanyName,
    required this.agentAddress,
    required this.distance,
    required this.userEarnedPoints,
    required this.targetPoints,
    required this.conversionRule,
    required this.earningRule,
    this.minimumSpend = '',
    this.statusTag = 'Standard Points',
    required this.availableBalance,
    this.currency = 'Rs',
    this.voucherId,
    this.voucherUUID,
    this.redeemEnabled = true,
    this.notificationCount = 0,
    this.charityName = '',
    this.charityEnabled = false,
    this.recommendFriendText = '',
    this.recommendEnabled = true,
    this.vouchers = const [],
    this.deals = const [],
    this.giftCards = const [],
  });

  factory WalletStoreItem.fromJson(
    Map<String, dynamic> json, {
    String? userMobile,
    List<WalletDealItem>? categoryDeals,
  }) {
    final agentId = json['agentId']?.toString() ?? '';
    final agentCompanyName = json['agentCompanyName']?.toString().trim() ??
        json['name']?.toString().trim() ??
        'Participating Store';
    final agentAddress = (json['agentAddress']?.toString() ?? '').trim().replaceAll(RegExp(r',\s*$'), '');
    final rawDist = (json['distance'] ?? json['agentDistance'] ?? '').toString().trim();
    final distance = rawDist.isNotEmpty
        ? (rawDist.toLowerCase().contains('km') || rawDist.toLowerCase().contains('mi')
            ? rawDist
            : '$rawDist km')
        : 'Nearby';

    final earned = int.tryParse((json['userEarnedPoints'] ?? '0').toString().replaceAll(',', '').trim()) ?? 0;
    final target = int.tryParse((json['targetPoints'] ?? '1000').toString().replaceAll(',', '').trim()) ?? 1000;

    final country = json['agentCountry']?.toString() ?? '';
    final countryCode = json['agentCountryCode']?.toString() ?? '';
    final redeemRem = json['redeemRemarks']?.toString() ?? '';
    final pointRem = json['pointRemarks']?.toString() ?? '';
    final minSpend = json['minimumSpend']?.toString().trim() ?? '';

    // Detect real currency from voucherList, dealsList, remarks, or country
    String? detectedCurrency;
    final rawVoucherList = json['voucherList'] ?? json['vouchersList'] ?? json['mList'];
    if (rawVoucherList is List && rawVoucherList.isNotEmpty && rawVoucherList[0] is Map) {
      final vc = rawVoucherList[0]['currency']?.toString().trim();
      if (vc != null && vc.isNotEmpty) detectedCurrency = vc;
    }
    final rawDealsCheck = json['dealsList'] ?? json['deals'];
    if (detectedCurrency == null && rawDealsCheck is List && rawDealsCheck.isNotEmpty && rawDealsCheck[0] is Map) {
      final dc = rawDealsCheck[0]['productCurrency']?.toString().trim();
      if (dc != null && dc.isNotEmpty) detectedCurrency = dc;
    }

    final isSriLanka = detectedCurrency == 'Rs' ||
        country == '203' ||
        countryCode == '94' ||
        json['currency']?.toString() == 'Rs' ||
        json['currency']?.toString() == 'LKR' ||
        redeemRem.contains('Rs') ||
        pointRem.contains('Rs');
    final isIndia = !isSriLanka &&
        (detectedCurrency == '₹' ||
            country == '97' ||
            countryCode == '91' ||
            json['currency']?.toString() == '₹' ||
            json['currency']?.toString() == 'INR');
    final curr = detectedCurrency ?? (isSriLanka ? 'Rs' : (isIndia ? '₹' : '£'));

    final conversion = redeemRem.isNotEmpty
        ? redeemRem
        : isSriLanka
            ? '1000 points = Rs100'
            : isIndia
                ? '1,000 points = ₹100'
                : '1,000 points = £10.00';

    final earning = pointRem.isNotEmpty
        ? pointRem
        : isSriLanka
            ? 'Spend Rs100 - Earn 4 Points'
            : isIndia
                ? 'Earn 10 points for every ₹100 spend'
                : 'Earn 20 points for every £1 spend';

    String status = 'Standard Points';
    if (json['agentDoublePointStatus']?.toString() == '1') {
      status = 'Double Points';
    } else if (json['agentBonusPointStatus']?.toString() == '1') {
      status = 'Bonus Points ${json['agentBonusPoint'] ?? ''}'.trim();
    }

    // Parse ALL real vouchers returned by getMyPointListV3 -> voucherList
    final List<WalletVoucherItem> parsedVouchers = [];
    if (rawVoucherList is List && rawVoucherList.isNotEmpty) {
      for (final v in rawVoucherList) {
        if (v is Map) {
          parsedVouchers.add(
            WalletVoucherItem.fromJson(Map<String, dynamic>.from(v), defaultCurrency: curr),
          );
        }
      }
    }

    String balance = '${curr}0';
    String? vId;
    String? vUUID;
    bool canRedeem = false;
    if (parsedVouchers.isNotEmpty) {
      final first = parsedVouchers.first;
      balance = first.formattedAmount;
      vId = first.voucherId;
      vUUID = first.voucherUUID;
      canRedeem = first.redeemEnabled;
    }

    final notiCount = int.tryParse(json['agentNotificationCount']?.toString() ?? '0') ?? 0;
    final charityEn = json['charityEnabled']?.toString() == '1';
    final charityNm = json['charityName']?.toString() ?? '';

    final recTextRaw = (json['agentRecommendText']?.toString() ?? '')
        .replaceAll(RegExp(r'<[^>]*>'), '')
        .replaceAll('&amp;', '&')
        .replaceAll('&pound;', '£')
        .replaceAll('&nbsp;', ' ')
        .trim();
    final recEnabled = json['agentRecommendEnabled']?.toString() == '1';
    final recText = recTextRaw.isNotEmpty
        ? recTextRaw
        : isSriLanka
            ? 'Invite friends & earn rewards'
            : isIndia
                ? 'Recommend a friend get ₹50 voucher'
                : 'Recommend a friend get £0.5 voucher';

    // Parse real deals for this store (from getMyPointListV3 -> dealsList)
    final List<WalletDealItem> storeDeals = [];
    final rawDeals = json['dealsList'] ?? json['deals'];
    if (rawDeals is List && rawDeals.isNotEmpty) {
      for (final d in rawDeals) {
        if (d is Map) {
          storeDeals.add(WalletDealItem.fromJson(Map<String, dynamic>.from(d)));
        }
      }
    }
    if (storeDeals.isEmpty && categoryDeals != null && categoryDeals.isNotEmpty) {
      storeDeals.addAll(categoryDeals);
    }

    // Parse ONLY real gift cards from API (never fabricate fake gift cards when giftCardList is empty!)
    final List<WalletGiftCardItem> storeGifts = [];
    final rawGifts = json['giftCardList'] ?? json['giftCards'];
    if (rawGifts is List && rawGifts.isNotEmpty) {
      for (final g in rawGifts) {
        if (g is Map) {
          storeGifts.add(WalletGiftCardItem.fromJson(
            Map<String, dynamic>.from(g),
            defaultAgentName: agentCompanyName,
            defaultCurrency: curr,
          ));
        }
      }
    }

    return WalletStoreItem(
      agentId: agentId,
      agentCompanyName: agentCompanyName,
      agentAddress: agentAddress,
      distance: distance,
      userEarnedPoints: earned,
      targetPoints: target > 0 ? target : 1000,
      conversionRule: conversion,
      earningRule: earning,
      minimumSpend: minSpend,
      statusTag: status,
      availableBalance: balance,
      currency: curr,
      voucherId: vId,
      voucherUUID: vUUID,
      redeemEnabled: canRedeem,
      notificationCount: notiCount,
      charityName: charityNm,
      charityEnabled: charityEn,
      recommendFriendText: recText,
      recommendEnabled: recEnabled,
      vouchers: parsedVouchers,
      deals: storeDeals,
      giftCards: storeGifts,
    );
  }
}

class MyWalletBottomSheet extends StatefulWidget {
  final bool isEmbeddedInline;
  final String? currentCity;
  final ValueChanged<String>? onLocationChanged;

  const MyWalletBottomSheet({
    super.key,
    this.isEmbeddedInline = false,
    this.currentCity,
    this.onLocationChanged,
  });

  static List<WalletStoreItem> _cachedStores = [];
  static String _cachedCity = 'Chennai';
  static String? _cachedToken;
  static String _cachedQrData = '';
  static Future<void>? _inFlightWarm;

  /// Clears in-memory cached wallet cards & QR data when switching accounts or logging out.
  static void clearSessionCache() {
    _cachedStores = [];
    _cachedToken = null;
    _cachedQrData = '';
    _inFlightWarm = null;
  }

  static String _resolveQrFromPrefs(SharedPreferences prefs) {
    final storedUuid = prefs.getString('mydd_user_uuid') ?? '';
    if (storedUuid.isNotEmpty) return storedUuid;
    final storedQrCode = prefs.getString('mydd_qrcode') ?? '';
    if (storedQrCode.isNotEmpty) return storedQrCode;
    final storedMobile =
        prefs.getString('userMobile') ?? prefs.getString('userPhone') ?? '';
    if (storedMobile.isNotEmpty) return storedMobile;
    final storedUserId =
        prefs.getString('mydd_user_id') ?? prefs.getString('user_id') ?? '';
    if (storedUserId.isNotEmpty) return 'MYDD-$storedUserId';
    return 'MYDD_USER';
  }

  /// Pre-warms the user's wallet cards in memory so flipping open the inline
  /// Wallet page on Home renders immediately without a loading spinner delay.
  static Future<void> warmCache({bool forceRefresh = false}) {
    if (!forceRefresh && _cachedStores.isNotEmpty && _cachedQrData.isNotEmpty) {
      return Future.value();
    }
    if (_inFlightWarm != null) return _inFlightWarm!;

    _inFlightWarm = () async {
      try {
        final prefs = await SharedPreferences.getInstance();
        _cachedQrData = _resolveQrFromPrefs(prefs);
        final storedPhone =
            prefs.getString('userMobile') ?? prefs.getString('userPhone') ?? '';
        _cachedCity = prefs.getString('user_selected_city') ??
            prefs.getString('smart_reels_user_city') ??
            _cachedCity;
        final userLat = prefs.getDouble('smart_reels_user_lat');
        final userLng = prefs.getDouble('smart_reels_user_lng');
        final latStr =
            (userLat != null && userLat != 0) ? userLat.toString() : '13.0827';
        final lngStr =
            (userLng != null && userLng != 0) ? userLng.toString() : '80.2707';

        final token = await MyDDAuthService.ensureValidAccessToken();
        if (token == null || token.isEmpty) return;
        _cachedToken = token;

        final pointListRes = await MyDDAuthService.fetchWalletStorePoints(
          accessToken: token,
          latitude: latStr,
          longitude: lngStr,
        );
        final enrolledAgents = pointListRes?['agentList'];
        if (enrolledAgents is List && enrolledAgents.isNotEmpty) {
          final loaded = <WalletStoreItem>[];
          for (final agent in enrolledAgents) {
            if (agent is Map) {
              loaded.add(WalletStoreItem.fromJson(
                Map<String, dynamic>.from(agent),
                userMobile: storedPhone,
              ));
            }
          }
          if (loaded.isNotEmpty) {
            _cachedStores = loaded;
          }
        }
      } catch (e) {
        debugPrint('[MyWallet] warmCache error: $e');
      } finally {
        _inFlightWarm = null;
      }
    }();
    return _inFlightWarm!;
  }

  @override
  State<MyWalletBottomSheet> createState() => MyWalletBottomSheetState();
}

class MyWalletBottomSheetState extends State<MyWalletBottomSheet> {
  Future<void> refreshWallet() => _loadWalletData();
  String _storePoints = '0';
  String _bonusPoints = '0';
  String _vouchers = '0';
  String _currency = 'Rs';
  String _selectedLocation = 'All Stores';
  String _userCity = 'Chennai';
  String _userQrData = '';
  int _selectedStoreIndex = -1; // -1 means All Stores (displays the full list from API)
  bool _isLoading = true;
  String? _loadError;

  List<WalletStoreItem> _storeItems = [];
  String? _effectiveToken;

  @override
  void initState() {
    super.initState();
    _userQrData = MyWalletBottomSheet._cachedQrData;
    if (widget.currentCity != null && widget.currentCity!.trim().isNotEmpty) {
      _userCity = widget.currentCity!.trim();
      MyWalletBottomSheet._cachedCity = _userCity;
    }
    if (MyWalletBottomSheet._cachedStores.isNotEmpty) {
      _storeItems = List<WalletStoreItem>.from(MyWalletBottomSheet._cachedStores);
      if (widget.currentCity == null || widget.currentCity!.trim().isEmpty) {
        _userCity = MyWalletBottomSheet._cachedCity;
      }
      _effectiveToken = MyWalletBottomSheet._cachedToken;
      _isLoading = false;
    }
    _loadWalletData(silent: _storeItems.isNotEmpty);
  }

  @override
  void didUpdateWidget(covariant MyWalletBottomSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextCity = widget.currentCity?.trim() ?? '';
    if (nextCity.isNotEmpty && nextCity != oldWidget.currentCity?.trim() && nextCity != _userCity) {
      setState(() {
        _userCity = nextCity;
        MyWalletBottomSheet._cachedCity = nextCity;
      });
    }
  }

  String _formatLocationChipLabel(String raw, {int maxChars = 14}) {
    final clean = raw.trim();
    if (clean.isEmpty) return 'Location';
    if (clean.length <= maxChars) return clean;
    return '${clean.substring(0, maxChars).trimRight()}...';
  }

  Future<void> _loadWalletData({bool silent = false}) async {
    if (mounted && !silent) {
      setState(() {
        _isLoading = true;
        _loadError = null;
      });
    }

    final prefs = await SharedPreferences.getInstance();
    final resolvedQr = MyWalletBottomSheet._resolveQrFromPrefs(prefs);
    MyWalletBottomSheet._cachedQrData = resolvedQr;

    final storedPhone = prefs.getString('userMobile') ?? prefs.getString('userPhone') ?? '';
    final storedStorePoints = prefs.getString('wallet_store_points') ?? '0';
    final storedBonusPoints = prefs.getString('wallet_bonus_points') ?? '0';
    final storedVouchers = prefs.getString('wallet_vouchers') ?? '0';
    final storedCurrency = prefs.getString('wallet_currency') ?? 'Rs';
    final storedCity = prefs.getString('user_selected_city') ?? prefs.getString('smart_reels_user_city') ?? 'Chennai';
    final userLat = prefs.getDouble('smart_reels_user_lat');
    final userLng = prefs.getDouble('smart_reels_user_lng');
    final latStr = (userLat != null && userLat != 0) ? userLat.toString() : '13.0827';
    final lngStr = (userLng != null && userLng != 0) ? userLng.toString() : '80.2707';

    if (mounted) {
      setState(() {
        _storePoints = storedStorePoints;
        _bonusPoints = storedBonusPoints;
        _vouchers = storedVouchers;
        _currency = storedCurrency;
        _userCity = storedCity;
        if (resolvedQr.isNotEmpty) _userQrData = resolvedQr;
      });
    }

    try {
      // 1. Obtain live SPAR / MyDD OAuth access token (never Balt JWT)
      final token = await MyDDAuthService.ensureValidAccessToken();
      _effectiveToken = token;

      final loaded = <WalletStoreItem>[];

      // 2. Fetch ONLY the user's actual wallet store card(s) via getMyPointListV3
      // Matches SPAR ActivityStorePoints.kt (returns only enrolled card(s), NOT all 13 branches!)
      if (token != null && token.isNotEmpty) {
        try {
          final pointListRes = await MyDDAuthService.fetchWalletStorePoints(
            accessToken: token,
            latitude: latStr,
            longitude: lngStr,
          );
          final enrolledAgents = pointListRes?['agentList'];
          if (enrolledAgents is List && enrolledAgents.isNotEmpty) {
            for (final agent in enrolledAgents) {
              if (agent is Map) {
                loaded.add(WalletStoreItem.fromJson(
                  Map<String, dynamic>.from(agent),
                  userMobile: storedPhone,
                ));
              }
            }
          }
        } catch (e) {
          debugPrint('[MyWallet] fetchWalletStorePoints error: $e');
        }
      }

      // 3. Persist real earned points & voucher count from SPAR API
      int maxEarned = 0;
      int totalVouchers = 0;
      for (final s in loaded) {
        if (s.userEarnedPoints > maxEarned) {
          maxEarned = s.userEarnedPoints;
        }
        totalVouchers += s.vouchers.length;
      }

      final effectiveStorePoints = loaded.isNotEmpty ? maxEarned.toString() : storedStorePoints;
      final effectiveVouchers = loaded.isNotEmpty ? totalVouchers.toString() : storedVouchers;

      await prefs.setString('wallet_store_points', effectiveStorePoints);
      await prefs.setString('wallet_vouchers', effectiveVouchers);

      if (loaded.isNotEmpty) {
        MyWalletBottomSheet._cachedStores = List<WalletStoreItem>.from(loaded);
        MyWalletBottomSheet._cachedCity = storedCity;
        MyWalletBottomSheet._cachedToken = token;
      }

      if (mounted) {
        setState(() {
          if (loaded.isNotEmpty || _storeItems.isEmpty) {
            _storeItems = loaded;
          }
          _storePoints = effectiveStorePoints;
          _vouchers = effectiveVouchers;
          _isLoading = false;
          if (_storeItems.isEmpty) {
            final authErr = MyDDAuthService.lastWalletAuthError;
            if (authErr == 'rate_limited' || MyDDAuthService.isRateLimited) {
              _loadError =
                  'Wallet server temporarily rate-limited requests. Please wait a minute and tap Retry.';
            } else if (authErr == 'token_revoked') {
              _loadError =
                  'DD server rejected the wallet session token (401 revoked). Please try again shortly.';
            } else {
              _loadError = 'No wallet cards found for your account.';
            }
          }
        });
      }

      // 4. Sync live SPAR favourite deals onto Offers for you cards + fetch live profile details
      if (token != null && token.isNotEmpty) {
        try {
          final favDeals = await MyDDAuthService.fetchMyFavouriteDeals(
            accessToken: token,
            latitude: latStr,
            longitude: lngStr,
          );
          if (favDeals.isNotEmpty && mounted) {
            final favIds = favDeals
                .map((d) => (d['productId'] ?? d['dealId'] ?? '').toString().trim())
                .where((id) => id.isNotEmpty)
                .toSet();
            setState(() {
              for (final s in _storeItems) {
                for (final d in s.deals) {
                  final pid = (d.productId.isNotEmpty ? d.productId : d.dealId).trim();
                  if (favIds.contains(pid)) {
                    d.isFavourite = true;
                  }
                }
              }
            });
          }
        } catch (_) {}

        final profile = await MyDDAuthService.fetchUserProfile(
          accessToken: token,
          latitude: latStr,
          longitude: lngStr,
        );
        if (profile != null) {
          final userDetails = profile['userDetails'];
          if (userDetails is List && userDetails.isNotEmpty) {
            final first = userDetails[0];
            if (first is Map<String, dynamic>) {
              final newUuid = first['userQRuuid']?.toString().trim() ?? '';
              final newQr = first['userQRCode']?.toString().trim() ?? '';
              if (newUuid.isNotEmpty) {
                await prefs.setString('mydd_user_uuid', newUuid);
                MyWalletBottomSheet._cachedQrData = newUuid;
              }
              if (newQr.isNotEmpty) {
                await prefs.setString('mydd_qrcode', newQr);
                if (newUuid.isEmpty) {
                  MyWalletBottomSheet._cachedQrData = newQr;
                }
              }
              if (mounted) {
                setState(() {
                  _storePoints = first['storeAvailablePoints']?.toString() ?? _storePoints;
                  _bonusPoints = first['bonusPoints']?.toString() ?? _bonusPoints;
                  _vouchers = first['storeVouchers']?.toString() ?? _vouchers;
                  _currency = first['currency']?.toString() ?? _currency;
                  if (newUuid.isNotEmpty) {
                    _userQrData = newUuid;
                  } else if (newQr.isNotEmpty && _userQrData.isEmpty) {
                    _userQrData = newQr;
                  }
                });
              }
            }
          }
        }
      }
    } catch (e) {
      debugPrint('[MyWallet] API sync error: $e');
      if (mounted) {
        setState(() {
          _isLoading = false;
          if (_storeItems.isEmpty) {
            _loadError = 'Could not load your wallet right now.';
          }
        });
      }
    }
  }

  List<WalletStoreItem> get _filteredStores {
    if (_selectedLocation == 'UK Stores' || _selectedLocation == 'London') {
      return _storeItems.where((s) => s.currency == '£').toList();
    } else if (_selectedLocation == 'India Stores' || _selectedLocation == 'Chennai') {
      return _storeItems
          .where((s) =>
              s.currency == '₹' ||
              s.conversionRule.contains('₹') ||
              s.conversionRule.contains('INR') ||
              s.agentAddress.toLowerCase().contains('india') ||
              s.agentAddress.toLowerCase().contains('chennai') ||
              s.agentCompanyName.toLowerCase().contains('india'))
          .toList();
    }
    return _storeItems;
  }

  @override
  Widget build(BuildContext context) {
    final storesToRender = _filteredStores;

    final displayedStores = (_selectedStoreIndex >= 0 && _selectedStoreIndex < storesToRender.length)
        ? [storesToRender[_selectedStoreIndex]]
        : storesToRender;

    Widget buildStoreCardItem(int index) {
      final store = displayedStores[index];
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildStoreCard(store),
          if (index < displayedStores.length - 1)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18.0, vertical: 14.0),
              child: Row(
                children: [
                  const Expanded(
                    child: Divider(color: Color(0xFFE2E8F0), thickness: 1.2),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 10),
                    child: Text(
                      'MORE PARTICIPATING STORES',
                      style: TextStyle(
                        color: Color(0xFF94A3B8),
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.0,
                      ),
                    ),
                  ),
                  const Expanded(
                    child: Divider(color: Color(0xFFE2E8F0), thickness: 1.2),
                  ),
                ],
              ),
            ),
        ],
      );
    }

    final Widget emptyOrLoadingView = _isLoading && displayedStores.isEmpty
        ? Padding(
            padding: EdgeInsets.symmetric(vertical: widget.isEmbeddedInline ? 72 : 0),
            child: const Center(
              child: CircularProgressIndicator(color: Color(0xFF4C2A7C)),
            ),
          )
        : Center(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.account_balance_wallet_outlined, size: 48, color: Color(0xFF94A3B8)),
                  const SizedBox(height: 12),
                  Text(
                    _loadError ?? 'No wallet cards available yet.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Color(0xFF475569), fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 14),
                  ElevatedButton(
                    onPressed: () {
                      MyDDAuthService.clearRateLimitState();
                      _loadWalletData();
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF2E1065),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    child: const Text('Retry'),
                  ),
                ],
              ),
            ),
          );

    final Widget bodyContent = Column(
      mainAxisSize: widget.isEmbeddedInline ? MainAxisSize.min : MainAxisSize.max,
      children: [
        // Top drag handle (only shown when presented as a modal bottom sheet)
        if (!widget.isEmbeddedInline)
          Center(
            child: Container(
              width: 36,
              height: 4,
              margin: const EdgeInsets.only(top: 10, bottom: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFE2E8F0),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          )
        else
          const SizedBox(height: 8),

        // Header Bar: Title, Location/Store chip, History button
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18.0, vertical: 6.0),
            child: Row(
              children: [
                const Text(
                  'My Wallet',
                  style: TextStyle(
                    color: Color(0xFF1E1035),
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(width: 8),

                // Always-tappable Location / Store Filter Chip with length limit (never overlaps title or History)
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: GestureDetector(
                      onTap: _showLocationPicker,
                      child: Container(
                        constraints: const BoxConstraints(maxWidth: 145),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.03),
                              blurRadius: 4,
                              offset: const Offset(0, 1),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.location_on_outlined, size: 14, color: Color(0xFF4C2A7C)),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                _formatLocationChipLabel(
                                  _selectedLocation != 'All Stores'
                                      ? _selectedLocation
                                      : (storesToRender.length > 1 ? _selectedLocation : _userCity),
                                  maxChars: 14,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Color(0xFF1E1035),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const SizedBox(width: 2),
                            const Icon(Icons.arrow_drop_down_rounded, size: 18, color: Color(0xFF64748B)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

                const SizedBox(width: 8),

                // History Button
                GestureDetector(
                  onTap: _showHistorySheet,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.03),
                          blurRadius: 4,
                          offset: const Offset(0, 1),
                        ),
                      ],
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.history_rounded, size: 14, color: Color(0xFF4C2A7C)),
                        SizedBox(width: 4),
                        Text(
                          'History',
                          style: TextStyle(
                            color: Color(0xFF1E1035),
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Inline User QR Code Card (scannable right at top of Wallet to collect points)
          if (widget.isEmbeddedInline) _buildUserQrCard(),

          // Horizontal Store Selector Tabs (ONLY when API returns multiple enrolled cards)
          if (storesToRender.length > 1)
            Container(
              height: 38,
              margin: const EdgeInsets.only(top: 4, bottom: 8),
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 18),
                itemCount: storesToRender.length + 1,
                itemBuilder: (context, idx) {
                  final isAll = idx == 0;
                  final isSelected = isAll
                      ? _selectedStoreIndex == -1
                      : _selectedStoreIndex == (idx - 1);
                  final title = isAll
                      ? 'All (${storesToRender.length})'
                      : storesToRender[idx - 1].agentCompanyName;

                  return GestureDetector(
                    onTap: () {
                      setState(() {
                        _selectedStoreIndex = isAll ? -1 : (idx - 1);
                      });
                    },
                    child: Container(
                      margin: const EdgeInsets.only(right: 8),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                      decoration: BoxDecoration(
                        color: isSelected ? const Color(0xFF2E1065) : Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: isSelected ? const Color(0xFF2E1065) : const Color(0xFFE2E8F0),
                        ),
                        boxShadow: [
                          if (isSelected)
                            BoxShadow(
                              color: const Color(0xFF2E1065).withOpacity(0.2),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            ),
                        ],
                      ),
                      child: Center(
                        child: Text(
                          title,
                          style: TextStyle(
                            color: isSelected ? Colors.white : const Color(0xFF334155),
                            fontSize: 12,
                            fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            )
          else
            const SizedBox(height: 4),

          // Main Content: inline vertical flow inside parent CustomScrollView,
          // or Expanded scrollable list inside modal bottom sheet.
          if (widget.isEmbeddedInline)
            Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(context).padding.bottom + 120,
              ),
              child: displayedStores.isEmpty
                  ? emptyOrLoadingView
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (int index = 0; index < displayedStores.length; index++)
                          buildStoreCardItem(index),
                      ],
                    ),
            )
          else
            Expanded(
              child: displayedStores.isEmpty
                  ? emptyOrLoadingView
                  : RefreshIndicator(
                      color: const Color(0xFF4C2A7C),
                      onRefresh: _loadWalletData,
                      child: ListView.builder(
                        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                        padding: EdgeInsets.only(
                          bottom: MediaQuery.of(context).padding.bottom + 32,
                        ),
                        itemCount: displayedStores.length + 1,
                        itemBuilder: (context, index) => index == 0
                            ? _buildUserQrCard()
                            : buildStoreCardItem(index - 1),
                      ),
                    ),
            ),
        ],
      );

    if (widget.isEmbeddedInline) {
      return Container(
        decoration: const BoxDecoration(
          color: Color(0xFFF7F6FB),
          border: Border(
            top: BorderSide(color: Color(0xFFECEAF4), width: 1.0),
          ),
        ),
        child: bodyContent,
      );
    }

    return SafeArea(child: bodyContent);
  }

  /// Compact blue-to-purple gradient "Wallet / My QR Code" banner card at the
  /// top of My Wallet. Tapping expands the full-size QR bottom sheet.
  Widget _buildUserQrCard() {
    final String qrValue =
        _userQrData.isNotEmpty ? _userQrData : 'MYDD_USER';

    return GestureDetector(
      onTap: () => showMyDdQrBottomSheet(context, initialQrData: qrValue),
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.fromLTRB(18, 6, 18, 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFF005EEA),
              Color(0xFF3E2FD6),
              Color(0xFF7B3DF5),
            ],
            stops: [0.0, 0.52, 1.0],
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF3E2FD6).withValues(alpha: 0.26),
              blurRadius: 14,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: Stack(
            children: [
              // Subtle top-right radial purple glow + soft light accent on right edge
              Positioned(
                right: -34,
                top: -18,
                bottom: -18,
                child: Container(
                  width: 96,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withValues(alpha: 0.14),
                  ),
                ),
              ),
              Positioned(
                right: -52,
                top: -32,
                child: Container(
                  width: 130,
                  height: 130,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xFFB388FF).withValues(alpha: 0.22),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    // Left white rounded QR box framed with 4 purple scanner corner brackets
                    Container(
                      width: 90,
                      height: 90,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.16),
                            blurRadius: 8,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: CustomPaint(
                        painter: _QrCornerBracketsPainter(
                          color: const Color(0xFF5B21B6),
                          strokeWidth: 2.5,
                          bracketLength: 14,
                          cornerRadius: 6,
                          inset: 7,
                        ),
                        child: Center(
                          child: QrImageView(
                            data: qrValue,
                            version: QrVersions.auto,
                            size: 64.0,
                            backgroundColor: Colors.white,
                            padding: EdgeInsets.zero,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 15),
                    // Right copy: Wallet icon+title, My QR Code subtitle, helper caption
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.account_balance_wallet_outlined,
                                color: Colors.white,
                                size: 22,
                              ),
                              SizedBox(width: 7),
                              Text(
                                'Wallet',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.2,
                                  height: 1.1,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'My QR Code',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                              height: 1.2,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Scan this QR code to earn\nand redeem reward points',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.88),
                              fontSize: 11.8,
                              fontWeight: FontWeight.w400,
                              height: 1.3,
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
      ),
    );
  }

  /// Store Header Card
  Widget _buildStoreHeaderCard(WalletStoreItem store) {
    final hasMultiple = _storeItems.length > 1;
    final subtitleText = store.agentAddress.isNotEmpty
        ? '${store.agentAddress} (${store.distance})'
        : 'Participating store (${store.distance})';

    return GestureDetector(
      onTap: hasMultiple ? _showStorePicker : null,
      child: Container(
        margin: const EdgeInsets.fromLTRB(18, 6, 18, 12),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFF1F0F7)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          children: [
            // Store Avatar box
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: const Color(0xFF1E1035),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Center(
                child: Text(
                  store.agentCompanyName.isNotEmpty
                      ? store.agentCompanyName[0].toUpperCase()
                      : 'S',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 19,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          store.agentCompanyName.toUpperCase(),
                          style: const TextStyle(
                            color: Color(0xFF1E1035),
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.2,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 4),
                      const Icon(
                        Icons.verified_rounded,
                        size: 16,
                        color: Color(0xFF2563EB),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      const Icon(Icons.location_on_outlined, size: 13, color: Color(0xFF94A3B8)),
                      const SizedBox(width: 3),
                      Expanded(
                        child: Text(
                          subtitleText,
                          style: const TextStyle(
                            color: Color(0xFF64748B),
                            fontSize: 11.5,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (hasMultiple)
              const Icon(
                Icons.chevron_right_rounded,
                size: 22,
                color: Color(0xFF94A3B8),
              ),
          ],
        ),
      ),
    );
  }

  /// Store Page Content matching media_1792999655361_1f5cefac.png
  Widget _buildStoreCard(WalletStoreItem store) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 1. Store Header Card
        _buildStoreHeaderCard(store),

        // 2. VIP Loyalty Reward Journey Card & Earning Rule Banner
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18.0),
          child: StorePointsHorizonChart(
            earned: store.userEarnedPoints,
            target: store.targetPoints,
            conversionRule: store.conversionRule,
            earningRule: store.earningRule,
            onEarningRuleTap: () => _showTermsSheet(store),
          ),
        ),

        // 3. Your Vouchers Section (Ticket Voucher Card)
        _buildTicketVoucherCard(store),

        // 4. Store Gift Card Section (if store has gift cards)
        if (store.giftCards.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: const [
                Text(
                  'Store Gift Card',
                  style: TextStyle(
                    color: Color(0xFF1E1035),
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Row(
                  children: [
                    Icon(Icons.swipe_rounded, size: 14, color: Color(0xFF94A3B8)),
                    SizedBox(width: 4),
                    Text(
                      'Swipe Cards',
                      style: TextStyle(
                        color: Color(0xFF64748B),
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          WalletGiftCardStackedCarousel(
            giftCards: store.giftCards,
            cardBuilder: (context, card, isInteractive) =>
                _buildGiftCardItem(card, store, isInteractive: isInteractive),
          ),
        ],

        // 5. Offers for you Section
        _buildOffersSection(store),

        // 6. Invite friends Card
        _buildInviteFriendsCard(store),

        const SizedBox(height: 24),
      ],
    );
  }

  /// Offers for you horizontal list matching media_1792999655361_1f5cefac.png
  Widget _buildOffersSection(WalletStoreItem store) {
    if (store.deals.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 20, 18, 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Offers for you',
                style: TextStyle(
                  color: Color(0xFF1E1035),
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.2,
                ),
              ),
              GestureDetector(
                onTap: () {
                  final mappedDeals = store.deals.map((d) => d.toMap(store)).toList();
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => MyDealsScreen(
                        initialDeals: mappedDeals,
                      ),
                    ),
                  );
                },
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: const [
                    Text(
                      'View all',
                      style: TextStyle(
                        color: Color(0xFF6B21A8),
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    SizedBox(width: 4),
                    Icon(Icons.arrow_forward_rounded, size: 14, color: Color(0xFF6B21A8)),
                  ],
                ),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 245,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 18),
            itemCount: store.deals.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (ctx, i) => _buildOfferCard(store.deals[i], store),
          ),
        ),
      ],
    );
  }

  /// Invite friends card matching media_1792999655361_1f5cefac.png
  Widget _buildInviteFriendsCard(WalletStoreItem store) {
    return GestureDetector(
      onTap: () => _showRecommendSheet(store),
      child: Container(
        margin: const EdgeInsets.fromLTRB(18, 16, 18, 0),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFF1F0F7)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.03),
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
                    store.recommendFriendText.isNotEmpty ? store.recommendFriendText : 'Get a £0.50 voucher.',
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

  void _showAllDealsSheet(WalletStoreItem store) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => FractionallySizedBox(
        heightFactor: 0.85,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE2E8F0),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Offers (${store.deals.length})',
                      style: const TextStyle(
                        color: Color(0xFF1E1035),
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, size: 20),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: GridView.builder(
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      childAspectRatio: 0.72,
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 12,
                    ),
                    itemCount: store.deals.length,
                    itemBuilder: (context, i) => _buildOfferCard(store.deals[i], store),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Store Gift Card Widget matching media_1792839888774_cfcd8b36.png and reward_gift_card.xml
  Widget _buildGiftCardItem(WalletGiftCardItem card, WalletStoreItem store, {bool isInteractive = true}) {
    final isActive = card.giftStatus == 2;
    final isGreen = card.borderColor.toUpperCase().contains('059669') || card.discountValue.contains('25');

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: isInteractive ? () => _showGiftCardDetailSheet(card, store) : null,
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isActive
                ? const Color(0xFFEF0028).withOpacity(0.6)
                : isGreen
                    ? const Color(0xFF059669).withOpacity(0.6)
                    : const Color(0xFF8B5CF6).withOpacity(0.6),
            width: 1.5,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.06),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14.5),
          child: isActive
              ? _buildActiveGiftCardContent(card)
              : _buildBuyGiftCardContent(card),
        ),
      ),
    );
  }

  /// Active gift card content matching Card 1 in media_1792839888774_cfcd8b36.png
  Widget _buildActiveGiftCardContent(WalletGiftCardItem card) {
    return Row(
      children: [
        // Left orange border accent
        Container(
          width: 5,
          color: const Color(0xFFEF0028),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.all(10.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                // Top row: Brand logo on left & Price on top right
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildBrandLogo(card.agentName),
                    Text(
                      '${card.currency}${card.giftPrice}',
                      style: const TextStyle(
                        color: Color(0xFFEF0028),
                        fontSize: 19,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),

                // Middle: Gift box illustration with festive celebration confetti matching media_1792839888774_cfcd8b36.png
                Align(
                  alignment: Alignment.centerRight,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Stack(
                      alignment: Alignment.center,
                      clipBehavior: Clip.none,
                      children: [
                        // Confetti dots around the gift box
                        Positioned(
                          top: -3,
                          left: -6,
                          child: Container(
                            width: 5,
                            height: 5,
                            decoration: const BoxDecoration(
                              color: Color(0xFFFBBF24), // amber yellow
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                        Positioned(
                          top: 2,
                          right: -8,
                          child: Container(
                            width: 4,
                            height: 4,
                            decoration: const BoxDecoration(
                              color: Color(0xFF38BDF8), // sky blue
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                        Positioned(
                          bottom: 1,
                          left: -8,
                          child: Container(
                            width: 4.5,
                            height: 4.5,
                            decoration: const BoxDecoration(
                              color: Color(0xFFA855F7), // purple
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                        Positioned(
                          bottom: -2,
                          right: -5,
                          child: Container(
                            width: 3.5,
                            height: 3.5,
                            decoration: const BoxDecoration(
                              color: Color(0xFF34D399), // emerald green
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                        // Soft festive halo with gift box
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFF0F2),
                            shape: BoxShape.circle,
                            border: Border.all(color: const Color(0xFFFFE0E6), width: 1),
                          ),
                          child: const Center(
                            child: Icon(
                              Icons.card_giftcard_rounded,
                              size: 24,
                              color: Color(0xFFEF0028),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // Bottom row: Expiry date on left, ACTIVE badge on right
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Expiry Date',
                          style: TextStyle(
                            color: Color(0xFFDC2626),
                            fontSize: 9.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          card.giftExpireDate,
                          style: const TextStyle(
                            color: Color(0xFF0F172A),
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3.5),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEF0028),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Text(
                        'ACTIVE',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// Buy / Discount gift card content matching Card 2 & 3 in media_1792839888774_cfcd8b36.png
  Widget _buildBuyGiftCardContent(WalletGiftCardItem card) {
    final isGreen = card.borderColor.toUpperCase().contains('059669') || card.discountValue.contains('25');
    final gradientColors = isGreen
        ? [const Color(0xFF059669), const Color(0xFF047857)]
        : [const Color(0xFF8B5CF6), const Color(0xFF6D28D9)];
    final buttonColor = isGreen ? const Color(0xFF059669) : const Color(0xFF2563EB);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Top header gradient
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: gradientColors,
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                card.discountValue.isNotEmpty ? card.discountValue : '20 OFF',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                '${card.currency}${card.giftPrice}',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),

        // Brand logo & remark text
        Expanded(
          child: Padding(
            padding: const EdgeInsets.all(9.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _buildBrandLogo(card.agentName),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Text(
                        card.giftTextRemark.isNotEmpty
                            ? card.giftTextRemark
                            : 'If you buy today only\nneed to pay ${card.currency}${card.giftSellingPrice.isNotEmpty ? card.giftSellingPrice : "40"}',
                        style: const TextStyle(
                          color: Color(0xFF334155),
                          fontSize: 9.5,
                          fontWeight: FontWeight.w500,
                          height: 1.25,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3.5),
                      decoration: BoxDecoration(
                        color: buttonColor,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        card.giftText.toUpperCase(),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// Store Brand Logo matching screenshot (e.g. picknsave colorful logo)
  Widget _buildBrandLogo(String brandName) {
    if (brandName.toLowerCase().contains('pick') || brandName.toLowerCase().contains('save')) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: const [
          Icon(Icons.shopping_bag_outlined, size: 14, color: Color(0xFF0D9488)),
          SizedBox(width: 3),
          Text(
            'pick',
            style: TextStyle(
              color: Color(0xFF0F766E),
              fontSize: 12.5,
              fontWeight: FontWeight.bold,
            ),
          ),
          Text(
            'n',
            style: TextStyle(
              color: Color(0xFFEF0028),
              fontSize: 12.5,
              fontWeight: FontWeight.bold,
            ),
          ),
          Text(
            'save',
            style: TextStyle(
              color: Color(0xFF2563EB),
              fontSize: 12.5,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        brandName,
        style: const TextStyle(
          color: Color(0xFF1E293B),
          fontSize: 10.5,
          fontWeight: FontWeight.bold,
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }

  /// Real Vouchers Section rendering all vouchers returned by SPAR getMyPointListV3 -> voucherList
  Widget _buildTicketVoucherCard(WalletStoreItem store) {
    if (store.vouchers.isEmpty) return const SizedBox.shrink();

    Widget buildSingleTicket(WalletVoucherItem voucher, {double? width}) {
      final isRed = voucher.voucherColorCode.toLowerCase().contains('e82528') ||
          voucher.voucherColorCode.toLowerCase().contains('e11') ||
          voucher.voucherColorCode.toLowerCase().contains('dc26');
      final bgColor = isRed ? const Color(0xFFFEF2F2) : const Color(0xFFF0FDF4);
      final borderColor = isRed ? const Color(0xFFFECACA) : const Color(0xFFA7F3D0);
      final circleBg = isRed ? const Color(0xFFFEE2E2) : const Color(0xFFD1FAE5);
      final accentColor = isRed ? const Color(0xFFDC2626) : const Color(0xFF059669);
      final dotColor = isRed ? const Color(0xFFFCA5A5) : const Color(0xFF6EE7B7);
      final buttonColor = isRed ? const Color(0xFFDC2626) : const Color(0xFF2E1065);

      return SizedBox(
        width: width,
        child: Stack(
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
                    color: accentColor.withOpacity(0.06),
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
                      painter: _VerticalDottedLinePainter(
                        color: dotColor,
                        dashHeight: 3,
                        dashSpace: 3,
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 124,
                    child: Center(
                      child: ElevatedButton(
                        onPressed: voucher.redeemEnabled ? () => _showRedeemSheet(store) : null,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: buttonColor,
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
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 18),
            child: Text(
              'Your vouchers',
              style: TextStyle(
                color: Color(0xFF1E1035),
                fontSize: 18,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.2,
              ),
            ),
          ),
          const SizedBox(height: 10),
          if (store.vouchers.length == 1)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: buildSingleTicket(store.vouchers.first),
            )
          else
            SizedBox(
              height: 92,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 18),
                itemCount: store.vouchers.length,
                separatorBuilder: (_, __) => const SizedBox(width: 12),
                itemBuilder: (ctx, i) => buildSingleTicket(
                  store.vouchers[i],
                  width: MediaQuery.of(ctx).size.width - 52,
                ),
              ),
            ),
        ],
      ),
    );
  }


  /// Product Offer Card matching media_1792999655361_1f5cefac.png
  Widget _buildOfferCard(WalletDealItem deal, WalletStoreItem store) {
    return GestureDetector(
      onTap: () => _openProductDetail(deal, store),
      child: Container(
        width: 165,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFF1F0F7)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top Row: Discount Pill & Heart Icon
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3.5),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEDE9FE),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    deal.badgeText.isNotEmpty
                        ? deal.badgeText
                        : (deal.productDiscountPercentage.isNotEmpty
                            ? '${deal.productDiscountPercentage}% OFF'
                            : 'SPECIAL'),
                    style: const TextStyle(
                      color: Color(0xFF6D28D9),
                      fontSize: 10.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _toggleOfferFavourite(deal),
                  child: Padding(
                    padding: const EdgeInsets.all(2),
                    child: Icon(
                      deal.isFavourite ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                      color: deal.isFavourite ? const Color(0xFFEF4444) : const Color(0xFF94A3B8),
                      size: 18,
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 6),

            // Product Image
            SizedBox(
              height: 85,
              width: double.infinity,
              child: Center(
                child: deal.dealImage.isNotEmpty
                    ? Image.network(
                        deal.dealImage,
                        fit: BoxFit.contain,
                        loadingBuilder: (context, child, loadingProgress) {
                          if (loadingProgress == null) return child;
                          return Center(
                            child: SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                value: loadingProgress.expectedTotalBytes != null
                                    ? loadingProgress.cumulativeBytesLoaded /
                                        loadingProgress.expectedTotalBytes!
                                    : null,
                                color: const Color(0xFF7C3AED),
                              ),
                            ),
                          );
                        },
                        errorBuilder: (_, __, ___) => _buildOfferPlaceholder(deal.dealName),
                      )
                    : _buildOfferPlaceholder(deal.dealName),
              ),
            ),

            const SizedBox(height: 8),

            // Title
            Text(
              deal.dealName,
              style: const TextStyle(
                color: Color(0xFF0F172A),
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),

            const SizedBox(height: 3),

            // Price Row
            Row(
              children: [
                Text(
                  '${deal.productCurrency}${deal.productFinalPrice}',
                  style: const TextStyle(
                    color: Color(0xFF0F172A),
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (deal.productPrice.isNotEmpty && deal.productPrice != deal.productFinalPrice) ...[
                  const SizedBox(width: 6),
                  Text(
                    '${deal.productCurrency}${deal.productPrice}',
                    style: const TextStyle(
                      color: Color(0xFF94A3B8),
                      fontSize: 11,
                      decoration: TextDecoration.lineThrough,
                    ),
                  ),
                ],
              ],
            ),

            const SizedBox(height: 2),

            // Expiry
            Text(
              'Expire on ${deal.dealExpiredDate.isNotEmpty ? deal.dealExpiredDate : "Limited Period"}',
              style: const TextStyle(
                color: Color(0xFF64748B),
                fontSize: 10,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),

            const SizedBox(height: 8),

            // Action link: View deal ->
            Row(
              children: const [
                Text(
                  'View deal',
                  style: TextStyle(
                    color: Color(0xFF6B21A8),
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                SizedBox(width: 4),
                Icon(Icons.arrow_forward_rounded, size: 12, color: Color(0xFF6B21A8)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOfferPlaceholder(String name) {
    return Center(
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: const BoxDecoration(
          color: Color(0xFFEDE9FE),
          shape: BoxShape.circle,
        ),
        child: const Icon(Icons.shopping_bag_outlined, color: Color(0xFF7C3AED), size: 28),
      ),
    );
  }

  /// Detail sheet for Store Gift Card with Cashier QR Code
  void _showGiftCardDetailSheet(WalletGiftCardItem card, WalletStoreItem store) {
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
                    'Store Gift Card',
                    style: TextStyle(
                      color: Color(0xFF0F172A),
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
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
                    _buildBrandLogo(card.agentName),
                    const SizedBox(height: 8),
                    Text(
                      'Gift Card Value: ${card.currency}${card.giftPrice}',
                      style: const TextStyle(
                        color: Color(0xFFEF0028),
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Valid until ${card.giftExpireDate}',
                      style: const TextStyle(
                        color: Color(0xFF64748B),
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.06),
                            blurRadius: 10,
                          ),
                        ],
                      ),
                      child: QrImageView(
                        data: card.giftCardUUID,
                        version: QrVersions.auto,
                        size: 160.0,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Show this gift card QR code to the cashier at checkout to apply discount.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Color(0xFF64748B),
                  fontSize: 12.5,
                ),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Gift card applied for ${card.agentName}!'),
                        backgroundColor: const Color(0xFF0F172A),
                      ),
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFEF0028),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: const Text(
                    'Redeem Gift Card',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _toggleOfferFavourite(WalletDealItem deal) async {
    final prev = deal.isFavourite;
    final next = !prev;
    setState(() => deal.isFavourite = next);

    final rawId = (deal.productId.isNotEmpty ? deal.productId : deal.dealId)
        .replaceFirst(RegExp(r'^(dd_|reel_|makkal_deal_)'), '')
        .trim();

    bool ok = true;
    if (rawId.isNotEmpty && RegExp(r'^\d+$').hasMatch(rawId)) {
      ok = await MyDDAuthService.toggleFavouriteDeal(
        dealId: rawId,
        accessToken: _effectiveToken,
      );
    }

    if (!mounted) return;
    if (!ok) {
      setState(() => deal.isFavourite = prev);
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not update favourite on SPAR. Please try again.'),
          backgroundColor: Color(0xFFDC2626),
          behavior: SnackBarBehavior.floating,
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      final favs = (prefs.getStringList('my_deals_favourite_ids_v1') ?? []).toSet();
      if (rawId.isNotEmpty) {
        if (next) {
          favs.add(rawId);
        } else {
          favs.remove(rawId);
        }
        await prefs.setStringList('my_deals_favourite_ids_v1', favs.toList());
      }
    } catch (_) {}
  }

  /// Detail sheet for Product Offer
  Future<void> _openProductDetail(WalletDealItem deal, WalletStoreItem store) async {
    final allDealsMap = store.deals.map((d) => d.toMap(store)).toList();
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ProductDetailScreen(
          deal: deal.toMap(store),
          allDeals: allDealsMap,
          shopName: store.agentCompanyName.isNotEmpty ? store.agentCompanyName : deal.agentName,
          shopAddress: store.agentAddress,
          shopId: store.agentId.isNotEmpty ? store.agentId : deal.agentId,
        ),
      ),
    );
    if (!mounted) return;
    if (result is Map && result['isFavourite'] is bool) {
      setState(() {
        deal.isFavourite = result['isFavourite'] as bool;
      });
    }
  }

  void _showOfferDetailSheet(WalletDealItem deal, WalletStoreItem store) {
    _openProductDetail(deal, store);
    return;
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
                    'Offer Details',
                    style: TextStyle(
                      color: Color(0xFF0F172A),
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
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
                    if (deal.dealImage.isNotEmpty) ...[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.network(
                          deal.dealImage,
                          height: 120,
                          fit: BoxFit.contain,
                          errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    Text(
                      deal.dealName,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Color(0xFF0F172A),
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Deal Price: ${deal.productCurrency}${deal.productFinalPrice}',
                      style: const TextStyle(
                        color: Color(0xFFEF0028),
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (deal.dealDescription.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        deal.dealDescription,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Color(0xFF64748B),
                          fontSize: 12.5,
                          height: 1.35,
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.06),
                            blurRadius: 10,
                          ),
                        ],
                      ),
                      child: QrImageView(
                        data: 'DD_DEAL_${deal.dealId}_${store.agentId}',
                        version: QrVersions.auto,
                        size: 160.0,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Expire on ${deal.dealExpiredDate}',
                      style: const TextStyle(
                        color: Color(0xFF64748B),
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Deal redeemed: ${deal.dealName}!'),
                        backgroundColor: const Color(0xFF0F172A),
                      ),
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFEF0028),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: const Text(
                    'Redeem Deal',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Terms & Conditions Sheet
  void _showTermsSheet(WalletStoreItem store) {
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
                  decoration: BoxDecoration(
                    color: const Color(0xFFE2E8F0),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Terms & Conditions',
                    style: TextStyle(
                      color: Color(0xFF0F172A),
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  GestureDetector(
                    onTap: () => Navigator.pop(ctx),
                    child: const Icon(Icons.close_rounded, color: Color(0xFF64748B)),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                'Store: ${store.agentCompanyName}',
                style: const TextStyle(
                  color: Color(0xFF0F172A),
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '• Earning: ${store.earningRule}.\n'
                '• Conversion: ${store.conversionRule}.\n'
                '• Vouchers and gift cards are valid only at participating branches.\n'
                '• Points cannot be exchanged for physical cash.\n'
                '• One gift card redemption allowed per customer transaction.',
                style: const TextStyle(
                  color: Color(0xFF64748B),
                  fontSize: 13,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(ctx),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0F172A),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  child: const Text('Got It', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Opens the Redeem Voucher Sheet with Cashier QR Code
  void _showRedeemSheet(WalletStoreItem store) {
    final voucherCode = store.voucherUUID ?? 'DD_REDEEM_${store.agentId}_${DateTime.now().millisecondsSinceEpoch % 100000}';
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
                    style: TextStyle(
                      color: Color(0xFF0F172A),
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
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
                      store.agentCompanyName,
                      style: const TextStyle(
                        color: Color(0xFF0F172A),
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Voucher Value: ${store.availableBalance}',
                      style: const TextStyle(
                        color: Color(0xFFEF0028),
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.06),
                            blurRadius: 10,
                          ),
                        ],
                      ),
                      child: QrImageView(
                        data: voucherCode,
                        version: QrVersions.auto,
                        size: 160.0,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Show this QR code at checkout to claim your voucher discount.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Color(0xFF64748B),
                  fontSize: 12.5,
                ),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Voucher ready for ${store.agentCompanyName}!'),
                        backgroundColor: const Color(0xFF0F172A),
                      ),
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFEF0028),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: const Text(
                    'Done',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Opens the dynamic Points History Sheet matching media_1793010390501_040d65e9.png
  void _showHistorySheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFFF7F6FB),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => FractionallySizedBox(
        heightFactor: 0.94,
        child: PointsHistorySheet(effectiveToken: _effectiveToken),
      ),
    );
  }

  void _showRecommendSheet(WalletStoreItem store) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => InviteFriendsScreen(
          agentId: store.agentId,
          storeName: store.agentCompanyName,
          accessToken: _effectiveToken,
        ),
      ),
    );
  }

  Future<void> _openMapLocationPicker() async {
    final picked = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (_) => BaltMapLocationPickerScreen(initialCity: _userCity),
      ),
    );
    if (picked != null && picked.trim().isNotEmpty && mounted) {
      final clean = picked.trim();
      setState(() {
        _userCity = clean;
        _selectedLocation = 'All Stores';
        _selectedStoreIndex = -1;
        MyWalletBottomSheet._cachedCity = clean;
      });
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('user_selected_city', clean);
      widget.onLocationChanged?.call(clean);
      _loadWalletData(silent: true);
    }
  }

  void _showLocationPicker() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      isScrollControlled: true,
      useSafeArea: true,
      isDismissible: true,
      enableDrag: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(ctx).size.height * 0.75,
          ),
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
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: const Color(0xFFCBD5E1),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const Text(
                  'Select Store Location',
                  style: TextStyle(
                    color: Colors.black,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                // Direct Map Picker option so user can always change pinned location
                InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () {
                    Navigator.pop(ctx);
                    _openMapLocationPicker();
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF5F6),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFFFC5CE)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.map_outlined, color: Color(0xFFEF0028), size: 20),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Pick Location on Map',
                                style: TextStyle(
                                  color: Color(0xFFEF0028),
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              if (_userCity.trim().isNotEmpty)
                                Text(
                                  'Current: $_userCity',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Color(0xFF64748B),
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const Icon(Icons.chevron_right_rounded, color: Color(0xFFEF0028), size: 22),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    physics: const ClampingScrollPhysics(),
                    children: ['All Stores', 'UK Stores', 'India Stores', 'Chennai', 'London'].map((loc) {
                      final isSelected = _selectedLocation == loc;
                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        tileColor: isSelected ? const Color(0xFFFFF0F2) : Colors.transparent,
                        leading: Icon(
                          Icons.location_on_rounded,
                          color: isSelected ? const Color(0xFFEF0028) : const Color(0xFF94A3B8),
                        ),
                        title: Text(
                          loc,
                          style: TextStyle(
                            color: isSelected ? const Color(0xFFEF0028) : Colors.black,
                            fontSize: 15,
                            fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                          ),
                        ),
                        trailing: isSelected
                            ? const Icon(Icons.check_circle_rounded, color: Color(0xFFEF0028))
                            : null,
                        onTap: () {
                          setState(() {
                            _selectedLocation = loc;
                            _selectedStoreIndex = -1; // Reset to show all stores for this location
                          });
                          Navigator.pop(ctx);
                        },
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showStorePicker() {
    final stores = _filteredStores;
    if (stores.length <= 1) {
      _showLocationPicker();
      return;
    }
    final double initialSize = (0.28 + stores.length * 0.085).clamp(0.45, 0.72);
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      isScrollControlled: true,
      useSafeArea: true,
      isDismissible: true,
      enableDrag: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: initialSize,
        minChildSize: 0.25,
        maxChildSize: 0.9,
        snap: true,
        snapSizes: [initialSize],
        expand: false,
        shouldCloseOnMinExtent: true,
        builder: (sheetCtx, scrollController) => SafeArea(
          top: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 38,
                        height: 4,
                        margin: const EdgeInsets.only(bottom: 14),
                        decoration: BoxDecoration(
                          color: const Color(0xFFCBD5E1),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const Text(
                      'Select Participating Store',
                      style: TextStyle(
                        color: Colors.black,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  controller: scrollController,
                  physics: const ClampingScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                  children: [
                    // Option to view All Stores
                    ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      tileColor: _selectedStoreIndex == -1 ? const Color(0xFFF5F3FF) : Colors.transparent,
                      leading: Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: const Color(0xFF2E1065),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Center(
                          child: Icon(Icons.storefront_rounded, color: Colors.white, size: 20),
                        ),
                      ),
                      title: const Text(
                        'All Stores',
                        style: TextStyle(
                          color: Colors.black,
                          fontSize: 14.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      subtitle: Text(
                        'Show all ${stores.length} participating stores',
                        style: const TextStyle(
                          color: Colors.black,
                          fontSize: 13,
                        ),
                      ),
                      trailing: _selectedStoreIndex == -1
                          ? const Icon(Icons.check_circle_rounded, color: Color(0xFF6B21A8))
                          : null,
                      onTap: () {
                        setState(() {
                          _selectedStoreIndex = -1;
                        });
                        Navigator.pop(ctx);
                      },
                    ),

                    const Divider(height: 12, color: Color(0xFFE2E8F0)),

                    ...stores.asMap().entries.map((entry) {
                      final idx = entry.key;
                      final st = entry.value;
                      final isSelected = _selectedStoreIndex == idx;
                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        tileColor: isSelected ? const Color(0xFFF5F3FF) : Colors.transparent,
                        leading: Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: const Color(0xFF1E1035),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Center(
                            child: Text(
                              st.agentCompanyName.isNotEmpty ? st.agentCompanyName[0].toUpperCase() : 'S',
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ),
                        title: Text(
                          st.agentCompanyName,
                          style: TextStyle(
                            color: isSelected ? const Color(0xFF6B21A8) : Colors.black,
                            fontSize: 14.5,
                            fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          '${st.userEarnedPoints} points • ${st.distance}',
                          style: const TextStyle(
                            color: Colors.black,
                            fontSize: 13,
                          ),
                        ),
                        trailing: isSelected
                            ? const Icon(Icons.check_circle_rounded, color: Color(0xFF6B21A8))
                            : null,
                        onTap: () {
                          setState(() {
                            _selectedStoreIndex = idx;
                          });
                          Navigator.pop(ctx);
                        },
                      );
                    }),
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

/// Paints 4 rounded scanner-style corner brackets around the inline Wallet QR.
class _QrCornerBracketsPainter extends CustomPainter {
  final Color color;
  final double strokeWidth;
  final double bracketLength;
  final double cornerRadius;
  final double inset;

  const _QrCornerBracketsPainter({
    required this.color,
    this.strokeWidth = 2.5,
    this.bracketLength = 14,
    this.cornerRadius = 6,
    this.inset = 7,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final double l = inset;
    final double t = inset;
    final double r = size.width - inset;
    final double b = size.height - inset;
    final double rad = cornerRadius;
    final double len = bracketLength;

    // Top-left bracket
    final tl = Path()
      ..moveTo(l, t + len)
      ..lineTo(l, t + rad)
      ..quadraticBezierTo(l, t, l + rad, t)
      ..lineTo(l + len, t);

    // Top-right bracket
    final tr = Path()
      ..moveTo(r - len, t)
      ..lineTo(r - rad, t)
      ..quadraticBezierTo(r, t, r, t + rad)
      ..lineTo(r, t + len);

    // Bottom-left bracket
    final bl = Path()
      ..moveTo(l, b - len)
      ..lineTo(l, b - rad)
      ..quadraticBezierTo(l, b, l + rad, b)
      ..lineTo(l + len, b);

    // Bottom-right bracket
    final br = Path()
      ..moveTo(r - len, b)
      ..lineTo(r - rad, b)
      ..quadraticBezierTo(r, b, r, b - rad)
      ..lineTo(r, b - len);

    canvas.drawPath(tl, paint);
    canvas.drawPath(tr, paint);
    canvas.drawPath(bl, paint);
    canvas.drawPath(br, paint);
  }

  @override
  bool shouldRepaint(covariant _QrCornerBracketsPainter oldDelegate) {
    return oldDelegate.color != color ||
        oldDelegate.strokeWidth != strokeWidth ||
        oldDelegate.bracketLength != bracketLength ||
        oldDelegate.cornerRadius != cornerRadius ||
        oldDelegate.inset != inset;
  }
}


