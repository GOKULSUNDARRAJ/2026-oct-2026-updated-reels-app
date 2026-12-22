import 'package:flutter/material.dart';

enum HnfBrandKind { national, local }

@immutable
class HnfCategory {
  const HnfCategory({
    required this.id,
    required this.label,
    required this.icon,
    this.matchedHnfCategories = const [],
  });

  final String id;
  final String label;
  final IconData icon;
  final List<String> matchedHnfCategories;
}

@immutable
class HnfStoreBranch {
  const HnfStoreBranch({
    required this.name,
    required this.address,
    required this.distanceMiles,
    required this.travelMinutes,
    required this.isOpenNow,
    required this.hoursToday,
  });

  final String name;
  final String address;
  final double distanceMiles;
  final int travelMinutes;
  final bool isOpenNow;
  final String hoursToday;

  double get distanceKm => distanceMiles * 1.60934;
}

/// Unified product card model for national (Tillo) and local (HNF Local) brands.
///
/// Keeps original supplier rate fields separate from the app-approved customer
/// cashback percentage (V3.3 §04–§05).
@immutable
class HnfBrand {
  const HnfBrand({
    required this.id,
    required this.name,
    required this.kind,
    required this.categoryId,
    required this.categorySubtitle,
    required this.hnfCategory,
    required this.cashbackPct,
    required this.isUpToRate,
    required this.minPence,
    required this.maxPence,
    required this.fixedDenominationsPence,
    required this.onlineRedemption,
    required this.instoreRedemption,
    required this.isOpenNow,
    required this.distanceMiles,
    required this.travelMinutes,
    required this.vatType,
    required this.approvalRequired,
    required this.cancelDigitalSupported,
    required this.tagline,
    required this.description,
    required this.terms,
    this.isFeatured = false,
    this.logoKey,
    this.networkLogoUrl,
    this.networkCardUrl,
    this.source = 'seeded',
    this.tilloSlug,
    this.coverAsset,
    this.networkCoverUrl,
    this.badgeAccent,
    this.badgeShortTop,
    this.badgeShortBottom,
    this.rating,
    this.reviewCount,
    this.address,
    this.openingHours,
    this.latitude,
    this.longitude,
    this.branches = const [],
    this.mapX = 0.5,
    this.mapY = 0.5,
  });

  final String id;
  final String name;
  final HnfBrandKind kind;
  final String categoryId;
  final String categorySubtitle;
  final String hnfCategory;
  final double cashbackPct;
  final bool isUpToRate;
  final int minPence;
  final int maxPence;
  final List<int> fixedDenominationsPence;
  final bool onlineRedemption;
  final bool instoreRedemption;
  final bool isOpenNow;
  final double? distanceMiles;
  final int? travelMinutes;
  final String vatType;
  final bool approvalRequired;
  final bool cancelDigitalSupported;
  final String tagline;
  final String description;
  final String terms;
  final bool isFeatured;
  final String? logoKey;
  final String? networkLogoUrl;
  final String? networkCardUrl;
  final String source;
  final String? tilloSlug;
  final String? coverAsset;
  final String? networkCoverUrl;
  final Color? badgeAccent;
  final String? badgeShortTop;
  final String? badgeShortBottom;
  final double? rating;
  final int? reviewCount;
  final String? address;
  final String? openingHours;
  final double? latitude;
  final double? longitude;
  final List<HnfStoreBranch> branches;
  final double mapX;
  final double mapY;

  bool get isLocal => kind == HnfBrandKind.local;
  bool get hasCoordinates => latitude != null && longitude != null;
  bool get isTilloLive => source == 'tillo_live';
  bool get isOnlineOnly => onlineRedemption && !instoreRedemption;
  bool get isFixedDenominationOnly => fixedDenominationsPence.isNotEmpty;

  String get redemptionLabel {
    if (onlineRedemption && instoreRedemption) return 'Online & in-store';
    if (instoreRedemption) return 'In-store redemption';
    return 'Online redemption';
  }

  String get cashbackRateText {
    final pct = cashbackPct == cashbackPct.roundToDouble()
        ? cashbackPct.toStringAsFixed(0)
        : cashbackPct.toStringAsFixed(1);
    return isUpToRate ? 'Up to $pct% Cashback' : '$pct% Cashback';
  }

  String get shortCashbackPct {
    return cashbackPct == cashbackPct.roundToDouble()
        ? '${cashbackPct.toStringAsFixed(0)}%'
        : '${cashbackPct.toStringAsFixed(1)}%';
  }

  double? get distanceKm =>
      distanceMiles == null ? null : distanceMiles! * 1.60934;

  String get distanceLabel {
    if (isOnlineOnly) return 'Online only';
    if (distanceMiles == null) {
      if (onlineRedemption && instoreRedemption) return 'Online & in-store';
      if (instoreRedemption) return 'In-store only';
      return 'Online only';
    }
    final km = distanceKm!;
    final mins = travelMinutes ?? (km * 3.8).round().clamp(2, 45);
    return '${km.toStringAsFixed(1)} km · $mins min';
  }

  List<int> get quickAmountOptionsPence {
    if (fixedDenominationsPence.isNotEmpty) {
      return fixedDenominationsPence.take(5).toList();
    }
    const defaults = [1000, 2500, 5000, 10000, 20000];
    final valid =
        defaults.where((v) => v >= minPence && v <= maxPence).toList();
    if (valid.length >= 2) return valid.take(4).toList();
    return {minPence, ((minPence + maxPence) ~/ 200) * 100, maxPence}.toList();
  }
}

enum HnfBrandSort { nearest, highestCashback, nameAZ }
