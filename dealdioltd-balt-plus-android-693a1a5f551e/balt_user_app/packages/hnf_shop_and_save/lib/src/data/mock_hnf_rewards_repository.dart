import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/app_config.dart';
import '../models/brand_models.dart';
import '../models/checkout_models.dart';
import '../models/voucher_models.dart';
import '../models/wallet_models.dart';
import 'app_presets.dart';
import 'hnf_rewards_repository.dart';

/// Offline sandbox repository backed by the extracted 334-row Tillo GBP baseline
/// and the curated featured/local merchants matching the visual reference UI.
///
/// All rates, balances, locations, and codes are illustrative demo values.
class MockHnfRewardsRepository implements HnfRewardsRepository {
  MockHnfRewardsRepository({this.simulatedConnectDelay = Duration.zero});

  final Duration simulatedConnectDelay;
  List<Map<String, dynamic>>? _cachedTilloSeed;

  static const List<HnfCategory> categories = [
    HnfCategory(id: 'all', label: 'All', icon: Icons.grid_view_rounded),
    HnfCategory(
      id: 'groceries',
      label: 'Groceries',
      icon: Icons.shopping_cart_outlined,
      matchedHnfCategories: ['Supermarkets & Grocery'],
    ),
    HnfCategory(
      id: 'dining',
      label: 'Dining',
      icon: Icons.restaurant_rounded,
      matchedHnfCategories: ['Food & Drink'],
    ),
    HnfCategory(
      id: 'fashion',
      label: 'Fashion',
      icon: Icons.shopping_bag_outlined,
      matchedHnfCategories: ['Fashion & Accessories', 'Sports & Fitness'],
    ),
    HnfCategory(
      id: 'travel',
      label: 'Travel',
      icon: Icons.flight_outlined,
      matchedHnfCategories: ['Travel & Transport'],
    ),
    HnfCategory(
      id: 'beauty',
      label: 'Beauty',
      icon: Icons.spa_outlined,
      matchedHnfCategories: ['Health & Beauty'],
    ),
    HnfCategory(
      id: 'home',
      label: 'Home',
      icon: Icons.chair_outlined,
      matchedHnfCategories: ['Home & Garden', 'Electronics & Gaming'],
    ),
    HnfCategory(
      id: 'online',
      label: 'Online',
      icon: Icons.language_rounded,
      matchedHnfCategories: ['Digital Services', 'General Retail & Multi-brand'],
    ),
  ];

  @override
  Future<HnfAppConfig> connectAndLoadConfig({
    required HnfAppKey appKey,
    required HnfHostSession session,
  }) async {
    if (simulatedConnectDelay > Duration.zero) {
      await Future<void>.delayed(simulatedConnectDelay);
    }
    return HnfAppPresets.forApp(appKey);
  }

  double _applyAppRate(double base, HnfAppConfig config) {
    final adjusted = (base + config.cashbackBonusDeltaPct).clamp(0.5, 15.0);
    return (adjusted * 2).round() / 2;
  }

  @override
  Future<List<HnfBrand>> fetchCatalogue(HnfAppConfig config) async {
    final featured = _featuredNationalBrands(config);
    final locals = _localBusinesses(config);
    final featuredNames =
        featured.map((b) => b.name.toLowerCase().trim()).toSet();

    final extra = <HnfBrand>[];
    final rows = await _loadTilloSeed();
    for (var i = 0; i < rows.length; i++) {
      final r = rows[i];
      final name = (r['name'] as String? ?? '').trim();
      if (name.isEmpty || featuredNames.contains(name.toLowerCase())) continue;
      final supplierPct = (r['supplierDiscountPct'] as num? ?? 0).toDouble();
      if (supplierPct <= 0) continue;
      // Illustrative customer share ~50% of supplier discount (always < supplier rate).
      final buyerBase =
          ((supplierPct * 0.5).clamp(0.5, 12.0) * 2).floor() / 2.0;
      final online = r['online'] == true;
      final instore = r['instore'] == true;
      final hnfCat = r['hnfCategory'] as String? ?? 'General Retail & Multi-brand';
      final subCat = r['hnfSubcategory'] as String? ?? 'Gift card';
      final minP = ((r['minPence'] as num?)?.toInt() ?? 500).clamp(100, 50000);
      final maxP = ((r['maxPence'] as num?)?.toInt() ?? 50000).clamp(minP, 500000);
      final fixed = r['fixedDenominations'] == true
          ? [1000, 2500, 5000, 10000]
              .where((v) => v >= minP && v <= maxP)
              .toList()
          : const <int>[];
      final dist = instore ? (1.8 + (i % 19) * 0.35) : null;
      extra.add(
        HnfBrand(
          id: r['id'] as String? ?? 'tillo-$i',
          name: name,
          kind: HnfBrandKind.national,
          categoryId: _mapCategoryId(hnfCat, online: online, instore: instore),
          categorySubtitle: subCat,
          hnfCategory: hnfCat,
          cashbackPct: _applyAppRate(buyerBase, config),
          isUpToRate: true,
          minPence: minP,
          maxPence: maxP,
          fixedDenominationsPence: fixed,
          onlineRedemption: online,
          instoreRedemption: instore,
          isOpenNow: instore ? (i % 5 != 0) : true,
          distanceMiles: dist,
          travelMinutes: dist != null ? (dist * 5).round().clamp(4, 35) : null,
          vatType: r['vatType'] as String? ?? 'MPV',
          approvalRequired: r['approvalRequired'] == true,
          cancelDigitalSupported: r['cancelDigital'] == true,
          tagline: 'Shop $name and earn cashback',
          description:
              'Digital gift card from the imported GBP supplier baseline (illustrative demo data). Redeem according to $name terms.',
          terms:
              'VAT type: ${r['vatType'] ?? 'MPV'}. Brand approval required: ${r['approvalRequired'] == true ? 'Yes' : 'No'}. '
              'Live supplier rate, denominations, and distribution rights are confirmed before production activation.',
          branches: instore && dist != null
              ? [
                  HnfStoreBranch(
                    name: '$name · Uxbridge',
                    address: 'High Street, Uxbridge UB8 1JR',
                    distanceMiles: dist,
                    travelMinutes: (dist * 5).round().clamp(4, 35),
                    isOpenNow: i % 5 != 0,
                    hoursToday: '09:00 – 20:00',
                  ),
                ]
              : const [],
        ),
      );
    }

    return [...featured, ...locals, ...extra];
  }

  Future<List<Map<String, dynamic>>> _loadTilloSeed() async {
    if (_cachedTilloSeed != null) return _cachedTilloSeed!;
    try {
      final raw = await rootBundle.loadString(
        'packages/${HnfAppPresets.packageName}/assets/data/tillo_catalogue_seed.json',
      );
      final decoded = jsonDecode(raw) as List<dynamic>;
      _cachedTilloSeed = decoded.cast<Map<String, dynamic>>();
    } catch (_) {
      _cachedTilloSeed = const [];
    }
    return _cachedTilloSeed!;
  }

  String _mapCategoryId(
    String hnfCategory, {
    required bool online,
    required bool instore,
  }) {
    if (online && !instore && hnfCategory == 'Digital Services') {
      return 'online';
    }
    for (final c in categories) {
      if (c.matchedHnfCategories.contains(hnfCategory)) return c.id;
    }
    return online && !instore ? 'online' : 'home';
  }

  List<HnfBrand> _featuredNationalBrands(HnfAppConfig config) {
    return [
      HnfBrand(
        id: 'nat-tesco',
        name: 'Tesco',
        logoKey: 'tesco',
        kind: HnfBrandKind.national,
        categoryId: 'groceries',
        categorySubtitle: 'Supermarkets',
        hnfCategory: 'Supermarkets & Grocery',
        cashbackPct: _applyAppRate(3.0, config),
        isUpToRate: true,
        minPence: 500,
        maxPence: 50000,
        fixedDenominationsPence: const [],
        onlineRedemption: true,
        instoreRedemption: true,
        isOpenNow: true,
        distanceMiles: 0.6,
        travelMinutes: 4,
        vatType: 'MPV',
        approvalRequired: false,
        cancelDigitalSupported: false,
        isFeatured: true,
        tagline: 'Shop for everyday essentials',
        description:
            'Buy a Tesco digital gift card for your exact supermarket basket and scan the barcode at the till.',
        terms:
            'Illustrative rate. Redeemable in participating UK Tesco stores and eligible online checkouts. Excludes third-party gift cards and lottery.',
        mapX: 0.34,
        mapY: 0.38,
        branches: const [
          HnfStoreBranch(
            name: 'Tesco Express · High Street',
            address: '154 High Street, Uxbridge UB8 1JY',
            distanceMiles: 0.6,
            travelMinutes: 4,
            isOpenNow: true,
            hoursToday: '06:00 – 23:00',
          ),
          HnfStoreBranch(
            name: 'Tesco Extra · Hayes',
            address: 'Bulls Bridge, Hayes UB2 5LN',
            distanceMiles: 3.4,
            travelMinutes: 12,
            isOpenNow: true,
            hoursToday: '06:00 – 00:00',
          ),
        ],
      ),
      HnfBrand(
        id: 'nat-sainsburys',
        name: "Sainsbury's",
        logoKey: 'sainsburys',
        kind: HnfBrandKind.national,
        categoryId: 'groceries',
        categorySubtitle: 'Supermarkets',
        hnfCategory: 'Supermarkets & Grocery',
        cashbackPct: _applyAppRate(2.0, config),
        isUpToRate: true,
        minPence: 500,
        maxPence: 50000,
        fixedDenominationsPence: const [],
        onlineRedemption: false,
        instoreRedemption: true,
        isOpenNow: true,
        distanceMiles: 1.2,
        travelMinutes: 6,
        vatType: 'MPV',
        approvalRequired: false,
        cancelDigitalSupported: false,
        isFeatured: true,
        tagline: 'Quality groceries & everyday value',
        description:
            'Instant Sainsbury’s digital gift card. Present at checkout in-store and earn cashback once confirmed.',
        terms:
            'Illustrative rate. Valid in participating UK Sainsbury’s stores. Cannot be used for fuel pay-at-pump or lottery.',
        mapX: 0.66,
        mapY: 0.30,
        branches: const [
          HnfStoreBranch(
            name: "Sainsbury's · The Chimes",
            address: '216 High Street, Uxbridge UB8 1LB',
            distanceMiles: 1.2,
            travelMinutes: 6,
            isOpenNow: true,
            hoursToday: '07:00 – 22:00',
          ),
        ],
      ),
      HnfBrand(
        id: 'nat-costa',
        name: 'Costa Coffee',
        logoKey: 'costa',
        kind: HnfBrandKind.national,
        categoryId: 'dining',
        categorySubtitle: 'Cafes & takeaway',
        hnfCategory: 'Food & Drink',
        cashbackPct: _applyAppRate(5.0, config),
        isUpToRate: true,
        minPence: 100,
        maxPence: 15000,
        fixedDenominationsPence: const [],
        onlineRedemption: true,
        instoreRedemption: true,
        isOpenNow: true,
        distanceMiles: 0.8,
        travelMinutes: 5,
        vatType: 'MPV',
        approvalRequired: false,
        cancelDigitalSupported: true,
        isFeatured: true,
        tagline: 'Handcrafted coffee & pastries',
        description:
            'Grab your daily coffee or add a Costa gift card directly in-store. Remaining value stays on the card.',
        terms:
            'Illustrative rate. Valid at participating UK Costa Coffee stores. Excludes Costa Express machines.',
        mapX: 0.52,
        mapY: 0.52,
        branches: const [
          HnfStoreBranch(
            name: 'Costa Coffee · Uxbridge Station',
            address: 'High Street Piazza, Uxbridge UB8 1JZ',
            distanceMiles: 0.8,
            travelMinutes: 5,
            isOpenNow: true,
            hoursToday: '06:30 – 19:30',
          ),
        ],
      ),
      HnfBrand(
        id: 'nat-nike',
        name: 'Nike',
        logoKey: 'nike',
        kind: HnfBrandKind.national,
        categoryId: 'fashion',
        categorySubtitle: 'Sportswear & footwear',
        hnfCategory: 'Sports & Fitness',
        cashbackPct: _applyAppRate(7.0, config),
        isUpToRate: true,
        minPence: 500,
        maxPence: 40000,
        fixedDenominationsPence: const [],
        onlineRedemption: true,
        instoreRedemption: true,
        isOpenNow: true,
        distanceMiles: 1.5,
        travelMinutes: 7,
        vatType: 'MPV',
        approvalRequired: true,
        cancelDigitalSupported: false,
        isFeatured: true,
        tagline: 'Footwear, apparel & sportswear',
        description:
            'Redeem Nike digital gift cards on Nike.com, the Nike App, and participating UK Nike-owned stores.',
        terms:
            'Illustrative rate. Subject to brand approval before live production launch. Standard Nike gift card terms apply.',
        mapX: 0.25,
        mapY: 0.62,
        branches: const [
          HnfStoreBranch(
            name: 'Nike Store · Westfield London',
            address: 'Ariel Way, London W12 7GF',
            distanceMiles: 1.5,
            travelMinutes: 7,
            isOpenNow: true,
            hoursToday: '10:00 – 21:00',
          ),
        ],
      ),
      HnfBrand(
        id: 'nat-adidas',
        name: 'adidas',
        logoKey: 'adidas',
        kind: HnfBrandKind.national,
        categoryId: 'fashion',
        categorySubtitle: 'Sportswear & equipment',
        hnfCategory: 'Sports & Fitness',
        cashbackPct: _applyAppRate(7.0, config),
        isUpToRate: true,
        minPence: 500,
        maxPence: 50000,
        fixedDenominationsPence: const [],
        onlineRedemption: true,
        instoreRedemption: true,
        isOpenNow: true,
        distanceMiles: 3.1,
        travelMinutes: 11,
        vatType: 'MPV',
        approvalRequired: false,
        cancelDigitalSupported: true,
        isFeatured: true,
        tagline: 'Originals, running & training',
        description:
            'Spend at adidas.co.uk and participating adidas retail stores across the UK.',
        terms:
            'Illustrative rate (from V3.3 specification example: £100 voucher → £7.00 cashback).',
        mapX: 0.78,
        mapY: 0.60,
        branches: const [
          HnfStoreBranch(
            name: 'adidas · High Street Partner',
            address: 'The Chimes Shopping Centre, Uxbridge UB8 1GD',
            distanceMiles: 3.1,
            travelMinutes: 11,
            isOpenNow: true,
            hoursToday: '09:00 – 19:00',
          ),
        ],
      ),
      HnfBrand(
        id: 'nat-argos',
        name: 'Argos',
        logoKey: 'argos',
        kind: HnfBrandKind.national,
        categoryId: 'home',
        categorySubtitle: 'Home & electronics',
        hnfCategory: 'General Retail & Multi-brand',
        cashbackPct: _applyAppRate(3.0, config),
        isUpToRate: true,
        minPence: 100,
        maxPence: 50000,
        fixedDenominationsPence: const [],
        onlineRedemption: true,
        instoreRedemption: true,
        isOpenNow: true,
        distanceMiles: 1.2,
        travelMinutes: 6,
        vatType: 'MPV',
        approvalRequired: false,
        cancelDigitalSupported: false,
        isFeatured: true,
        tagline: 'Tech, homeware, toys & garden',
        description:
            'Buy an Argos eGift card for instant use online at argos.co.uk or inside Sainsbury’s collection points.',
        terms: 'Illustrative rate. Valid for 24 months from purchase.',
        mapX: 0.62,
        mapY: 0.44,
        branches: const [
          HnfStoreBranch(
            name: 'Argos Uxbridge',
            address: '216 High Street, Uxbridge UB8 1LB',
            distanceMiles: 1.2,
            travelMinutes: 6,
            isOpenNow: true,
            hoursToday: '08:00 – 20:00',
          ),
        ],
      ),
      HnfBrand(
        id: 'nat-uber',
        name: 'Uber',
        logoKey: 'uber',
        kind: HnfBrandKind.national,
        categoryId: 'travel',
        categorySubtitle: 'Rides & transport',
        hnfCategory: 'Travel & Transport',
        cashbackPct: _applyAppRate(2.5, config),
        isUpToRate: true,
        minPence: 1500,
        maxPence: 15000,
        fixedDenominationsPence: const [1500, 2500, 5000, 10000],
        onlineRedemption: true,
        instoreRedemption: false,
        isOpenNow: true,
        distanceMiles: null,
        travelMinutes: null,
        vatType: 'MPV',
        approvalRequired: false,
        cancelDigitalSupported: false,
        isFeatured: true,
        tagline: 'Rides, trains & Uber Eats',
        description:
            'Add Uber gift card credit straight into your Uber wallet for rides and deliveries across the UK.',
        terms: 'Illustrative rate. Online redemption only. Fixed denominations.',
      ),
      HnfBrand(
        id: 'nat-amazon',
        name: 'Amazon',
        logoKey: 'amazon',
        kind: HnfBrandKind.national,
        categoryId: 'online',
        categorySubtitle: 'Online marketplace',
        hnfCategory: 'General Retail & Multi-brand',
        cashbackPct: _applyAppRate(1.0, config),
        isUpToRate: true,
        minPence: 500,
        maxPence: 50000,
        fixedDenominationsPence: const [],
        onlineRedemption: true,
        instoreRedemption: false,
        isOpenNow: true,
        distanceMiles: null,
        travelMinutes: null,
        vatType: 'MPV',
        approvalRequired: true,
        cancelDigitalSupported: false,
        isFeatured: true,
        tagline: 'Millions of items delivered fast',
        description:
            'Apply an Amazon.co.uk gift card claim code directly to your Amazon account balance.',
        terms:
            'Illustrative rate. Online only. Subject to supplier brand approval prior to live release.',
      ),
    ];
  }

  List<HnfBrand> _localBusinesses(HnfAppConfig config) {
    return [
      HnfBrand(
        id: 'loc-spice-kitchen',
        name: 'Spice Kitchen',
        kind: HnfBrandKind.local,
        categoryId: 'dining',
        categorySubtitle: 'Indian Restaurant',
        hnfCategory: 'Food & Drink',
        cashbackPct: _applyAppRate(8.0, config),
        isUpToRate: false,
        minPence: 1000,
        maxPence: 25000,
        fixedDenominationsPence: const [],
        onlineRedemption: false,
        instoreRedemption: true,
        isOpenNow: true,
        distanceMiles: 0.4,
        travelMinutes: 2,
        vatType: 'SPV',
        approvalRequired: false,
        cancelDigitalSupported: false,
        isFeatured: true,
        coverAsset: 'assets/images/local_spice_kitchen.jpg',
        badgeAccent: const Color(0xFFB91C1C),
        badgeShortTop: 'Spice',
        badgeShortBottom: 'Kitchen',
        rating: 4.8,
        reviewCount: 120,
        address: '42 Windsor Street, Uxbridge UB8 1AB',
        openingHours: 'Mon–Sun · 12:00 – 23:00',
        tagline: 'Authentic regional Indian dining',
        description:
            'Family-run Indian restaurant serving slow-cooked curries, tandoori grills, and freshly baked naan. Pay easily at the table with your Spice Kitchen voucher via Merchant Connect.',
        terms:
            'Redeemable in-store at Spice Kitchen Uxbridge. Partial redemption supported; any remaining voucher balance stays restricted to Spice Kitchen and cannot be cashed out. Cashback is credited once on purchase.',
        mapX: 0.44,
        mapY: 0.46,
        branches: const [
          HnfStoreBranch(
            name: 'Spice Kitchen · Windsor St',
            address: '42 Windsor Street, Uxbridge UB8 1AB',
            distanceMiles: 0.4,
            travelMinutes: 2,
            isOpenNow: true,
            hoursToday: '12:00 – 23:00',
          ),
        ],
      ),
      HnfBrand(
        id: 'loc-jaffna-taste',
        name: 'Jaffna Taste',
        kind: HnfBrandKind.local,
        categoryId: 'dining',
        categorySubtitle: 'Sri Lankan Food',
        hnfCategory: 'Food & Drink',
        cashbackPct: _applyAppRate(6.0, config),
        isUpToRate: false,
        minPence: 1000,
        maxPence: 20000,
        fixedDenominationsPence: const [],
        onlineRedemption: false,
        instoreRedemption: true,
        isOpenNow: true,
        distanceMiles: 0.9,
        travelMinutes: 5,
        vatType: 'SPV',
        approvalRequired: false,
        cancelDigitalSupported: false,
        isFeatured: true,
        coverAsset: 'assets/images/local_jaffna_taste.jpg',
        badgeAccent: const Color(0xFF1F2937),
        badgeShortTop: 'Jaffna',
        badgeShortBottom: 'Taste',
        rating: 4.7,
        reviewCount: 98,
        address: '118 Uxbridge Road, Hillingdon UB10 0LQ',
        openingHours: 'Tue–Sun · 11:30 – 22:30',
        tagline: 'Sri Lankan street food & grill',
        description:
            'Vibrant Sri Lankan kitchen known for freshly made kothu, spiced grill burgers, short eats, and signature flavours. Instant digital voucher redemption accepted via DigiPOS.',
        terms:
            'Valid for dine-in and takeaway. Remaining value stays restricted to Jaffna Taste.',
        mapX: 0.58,
        mapY: 0.68,
        branches: const [
          HnfStoreBranch(
            name: 'Jaffna Taste · Hillingdon',
            address: '118 Uxbridge Road, Hillingdon UB10 0LQ',
            distanceMiles: 0.9,
            travelMinutes: 5,
            isOpenNow: true,
            hoursToday: '11:30 – 22:30',
          ),
        ],
      ),
      HnfBrand(
        id: 'loc-lotus-beauty',
        name: 'Lotus Beauty',
        kind: HnfBrandKind.local,
        categoryId: 'beauty',
        categorySubtitle: 'Salon & Spa',
        hnfCategory: 'Health & Beauty',
        cashbackPct: _applyAppRate(10.0, config),
        isUpToRate: false,
        minPence: 1500,
        maxPence: 30000,
        fixedDenominationsPence: const [],
        onlineRedemption: false,
        instoreRedemption: true,
        isOpenNow: true,
        distanceMiles: 1.6,
        travelMinutes: 7,
        vatType: 'SPV',
        approvalRequired: false,
        cancelDigitalSupported: false,
        isFeatured: true,
        coverAsset: 'assets/images/local_lotus_beauty.jpg',
        badgeAccent: const Color(0xFF9333EA),
        badgeShortTop: 'Lotus',
        badgeShortBottom: 'Beauty',
        rating: 4.9,
        reviewCount: 76,
        address: '19 Bakers Road, Uxbridge UB8 1RG',
        openingHours: 'Mon–Sat · 09:30 – 19:30',
        tagline: 'Holistic beauty salon & day spa',
        description:
            'Relaxing boutique salon & spa offering facials, styling, nails, and aromatherapy treatments. Show your signed QR voucher at reception to pay in seconds.',
        terms:
            'Valid on all treatments and salon products. Remaining voucher balance stays restricted to Lotus Beauty.',
        mapX: 0.72,
        mapY: 0.42,
        branches: const [
          HnfStoreBranch(
            name: 'Lotus Beauty · Bakers Rd',
            address: '19 Bakers Road, Uxbridge UB8 1RG',
            distanceMiles: 1.6,
            travelMinutes: 7,
            isOpenNow: true,
            hoursToday: '09:30 – 19:30',
          ),
        ],
      ),
      HnfBrand(
        id: 'loc-bean-brew',
        name: 'Bean & Brew',
        kind: HnfBrandKind.local,
        categoryId: 'dining',
        categorySubtitle: 'Artisan Cafe',
        hnfCategory: 'Food & Drink',
        cashbackPct: _applyAppRate(6.0, config),
        isUpToRate: false,
        minPence: 500,
        maxPence: 10000,
        fixedDenominationsPence: const [],
        onlineRedemption: false,
        instoreRedemption: true,
        isOpenNow: true,
        distanceMiles: 0.7,
        travelMinutes: 3,
        vatType: 'SPV',
        approvalRequired: false,
        cancelDigitalSupported: false,
        isFeatured: true,
        coverAsset: 'assets/images/local_bean_brew.jpg',
        badgeAccent: const Color(0xFF78350F),
        badgeShortTop: 'Bean &',
        badgeShortBottom: 'Brew',
        rating: 4.8,
        reviewCount: 154,
        address: '7 Belmont Road, Uxbridge UB8 1QS',
        openingHours: 'Mon–Sun · 07:30 – 18:00',
        tagline: 'Specialty coffee & warm pastries',
        description:
            'Independent neighbourhood roastery pouring single-origin espresso with freshly baked croissants every morning.',
        terms: 'Valid in-store. Remaining value stays on your Bean & Brew card.',
        mapX: 0.30,
        mapY: 0.50,
        branches: const [
          HnfStoreBranch(
            name: 'Bean & Brew · Belmont Rd',
            address: '7 Belmont Road, Uxbridge UB8 1QS',
            distanceMiles: 0.7,
            travelMinutes: 3,
            isOpenNow: true,
            hoursToday: '07:30 – 18:00',
          ),
        ],
      ),
    ];
  }

  @override
  List<HnfPaymentMethod> getPaymentMethods(HnfAppConfig config) {
    return HnfAppPresets.allPaymentMethods
        .where((m) => config.enabledPaymentMethodIds.contains(m.id))
        .toList();
  }

  @override
  Set<String> initialFavouriteIds(HnfAppKey appKey) {
    // Seed 8 favourites by default (matches reference header badge count "8").
    return {
      'nat-tesco',
      'nat-costa',
      'nat-adidas',
      'loc-spice-kitchen',
      'nat-nike',
      'nat-argos',
      'nat-uber',
      'loc-bean-brew',
    };
  }

  @override
  HnfWalletSummary initialWallet(HnfAppKey appKey) {
    final cards = initialGiftCards(appKey);
    final restricted =
        cards.fold<int>(0, (sum, c) => sum + c.remainingBalancePence);
    final baseCashback = switch (appKey) {
      HnfAppKey.saalaiTv => 6950,
      HnfAppKey.thirai => 4200,
      HnfAppKey.hillingdonRewards => 8450,
      HnfAppKey.redCherry => 5320,
      HnfAppKey.ddPoints => 3100,
      HnfAppKey.honeyAndGhee => 1850,
      HnfAppKey.charityRewards => 4600,
    };
    return HnfWalletSummary(
      availableCashbackPence: baseCashback,
      pendingCashbackPence: 400,
      customerFundedPence: 2000,
      reservedPence: 0,
      restrictedGiftCardPence: restricted,
    );
  }

  @override
  List<HnfGiftCard> initialGiftCards(HnfAppKey appKey) {
    final now = DateTime.now();
    return [
      HnfGiftCard(
        id: 'card-adidas-01',
        brandId: 'nat-adidas',
        brandName: 'adidas',
        logoKey: 'adidas',
        isLocal: false,
        originalValuePence: 10000,
        remainingBalancePence: 10000,
        maskedCode: '•••• •••• •••• 7492',
        demoCode: '6394-DEMO-8812-7492',
        demoPin: '4821',
        purchasedAt: now.subtract(const Duration(days: 2)),
        expiryLabel: 'Expires 15 Dec 2028',
        redemptionInstructions:
            'Present barcode at participating UK adidas store or enter code & PIN at adidas.co.uk checkout.',
        orderRef: 'HNF-10021',
      ),
      HnfGiftCard(
        id: 'card-tesco-02',
        brandId: 'nat-tesco',
        brandName: 'Tesco',
        logoKey: 'tesco',
        isLocal: false,
        originalValuePence: 5000,
        remainingBalancePence: 4000,
        maskedCode: '•••• •••• •••• 3108',
        demoCode: '5012-DEMO-9044-3108',
        demoPin: '1904',
        purchasedAt: now.subtract(const Duration(days: 6)),
        expiryLabel: 'Expires per Tesco terms (5 yrs)',
        redemptionInstructions:
            'Show barcode at any UK Tesco checkout. Balance is illustrative in demo mode.',
        orderRef: 'HNF-10018',
      ),
      HnfGiftCard(
        id: 'card-spice-03',
        brandId: 'loc-spice-kitchen',
        brandName: 'Spice Kitchen',
        isLocal: true,
        originalValuePence: 5000,
        remainingBalancePence: 5000,
        maskedCode: 'LOC-••••-9204',
        demoCode: 'LOC-SPICE-9204',
        demoPin: 'N/A (Signed QR)',
        purchasedAt: now.subtract(const Duration(days: 4)),
        expiryLabel: 'Expires 12 Dec 2027',
        redemptionInstructions:
            'Tap "Redeem at merchant" to generate a short-lived signed QR code for the cashier to scan via Merchant Connect or DigiPOS.',
        orderRef: 'HNF-10019',
      ),
      HnfGiftCard(
        id: 'card-costa-04',
        brandId: 'nat-costa',
        brandName: 'Costa Coffee',
        logoKey: 'costa',
        isLocal: false,
        originalValuePence: 1500,
        remainingBalancePence: 0,
        maskedCode: '•••• •••• •••• 1150',
        demoCode: '7741-DEMO-2201-1150',
        demoPin: '8820',
        purchasedAt: now.subtract(const Duration(days: 19)),
        expiryLabel: 'Used in full',
        redemptionInstructions: 'This gift card has been fully redeemed.',
        orderRef: 'HNF-10009',
      ),
    ];
  }

  @override
  List<HnfLedgerEntry> initialLedger(HnfAppKey appKey) {
    final now = DateTime.now();
    return [
      HnfLedgerEntry(
        id: 'led-1',
        journalRef: 'JRN-2026-8841',
        title: 'Cashback · adidas',
        subtitle: 'Order HNF-10021 · 7% confirmed',
        amountPence: 700,
        bucket: HnfLedgerBucket.availableCashback,
        status: 'Posted',
        createdAt: now.subtract(const Duration(days: 2)),
        orderRef: 'HNF-10021',
      ),
      HnfLedgerEntry(
        id: 'led-2',
        journalRef: 'JRN-2026-8839',
        title: 'Cashback · Spice Kitchen',
        subtitle: 'Order HNF-10019 · Pending clearance',
        amountPence: 400,
        bucket: HnfLedgerBucket.pendingCashback,
        status: 'Pending',
        createdAt: now.subtract(const Duration(days: 4)),
        orderRef: 'HNF-10019',
      ),
      HnfLedgerEntry(
        id: 'led-3',
        journalRef: 'JRN-2026-8834',
        title: 'Cashback · Tesco',
        subtitle: 'Order HNF-10018 · Confirmed',
        amountPence: 150,
        bucket: HnfLedgerBucket.availableCashback,
        status: 'Posted',
        createdAt: now.subtract(const Duration(days: 6)),
        orderRef: 'HNF-10018',
      ),
      HnfLedgerEntry(
        id: 'led-4',
        journalRef: 'JRN-2026-8820',
        title: 'Wallet top-up (demo)',
        subtitle: 'Approved customer-funded principal',
        amountPence: 2000,
        bucket: HnfLedgerBucket.customerFunded,
        status: 'Posted',
        createdAt: now.subtract(const Duration(days: 10)),
      ),
    ];
  }

  @override
  List<HnfNotificationItem> initialNotifications(HnfAppKey appKey) {
    return [
      HnfNotificationItem(
        id: 'not-1',
        title: '£7.00 cashback credited',
        body:
            'Your adidas £100.00 gift card is confirmed and £7.00 has been added to ${appKey.displayName}.',
        timeAgo: '2h ago',
      ),
      const HnfNotificationItem(
        id: 'not-2',
        title: 'Spice Kitchen · 8% cashback nearby',
        body: 'Earn 8% cashback on local dining vouchers just 0.4 mi away.',
        timeAgo: 'Yesterday',
      ),
      const HnfNotificationItem(
        id: 'not-3',
        title: 'New Tillo GBP brands available',
        body: 'Explore over 330 UK retail and dining brands in Shop & Save.',
        timeAgo: '3d ago',
      ),
    ];
  }

  @override
  HnfCheckoutQuote createQuote({
    required HnfAppConfig config,
    required HnfBrand brand,
    required int faceValuePence,
    required HnfWalletSummary wallet,
    required int requestedWalletPence,
    required String paymentMethodId,
  }) {
    final cappedWallet = requestedWalletPence.clamp(
      0,
      wallet.totalSpendablePence < faceValuePence
          ? wallet.totalSpendablePence
          : faceValuePence,
    );
    // Spend customer-funded principal first, then available cashback (matches HTML proto).
    final fundedUsed = cappedWallet < wallet.customerFundedPence
        ? cappedWallet
        : wallet.customerFundedPence;
    final cashbackUsed = cappedWallet - fundedUsed;
    final shortfall = faceValuePence - cappedWallet;
    final cashbackBasis =
        config.features.cashbackOnFullFaceValue ? faceValuePence : shortfall;
    final estimatedCashback =
        (cashbackBasis * brand.cashbackPct / 100.0).round();

    return HnfCheckoutQuote(
      quoteId: 'QT-${DateTime.now().millisecondsSinceEpoch % 1000000}',
      brandId: brand.id,
      brandName: brand.name,
      faceValuePence: faceValuePence,
      walletFundedUsedPence: fundedUsed,
      walletCashbackUsedPence: cashbackUsed,
      externalShortfallPence: shortfall,
      estimatedCashbackPence: estimatedCashback,
      cashbackPct: brand.cashbackPct,
      cashbackDestinationLabel: config.rewardSummaryLabel,
      selectedMethodId: paymentMethodId,
      expiresAt: DateTime.now().add(const Duration(minutes: 5)),
    );
  }
}
