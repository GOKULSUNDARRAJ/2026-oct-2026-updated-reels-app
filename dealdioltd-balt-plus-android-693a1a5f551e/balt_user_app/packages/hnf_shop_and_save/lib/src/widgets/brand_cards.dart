import 'package:flutter/material.dart';

import '../data/app_presets.dart';
import '../models/brand_models.dart';
import '../theme/hnf_rewards_theme.dart';
import 'brand_logo_view.dart';
import 'common_widgets.dart';

/// "Popular Brands Near You" card matching the uploaded reference UI.
class HnfNationalBrandCard extends StatelessWidget {
  const HnfNationalBrandCard({
    super.key,
    required this.brand,
    required this.isFavourite,
    required this.onTap,
    required this.onToggleFavourite,
    this.width = 124,
    this.distanceLabelOverride,
  });

  final HnfBrand brand;
  final bool isFavourite;
  final VoidCallback onTap;
  final VoidCallback onToggleFavourite;
  final double? width;
  final String? distanceLabelOverride;

  @override
  Widget build(BuildContext context) {
    final c = HnfRewardsColors.of(context);
    return SizedBox(
      width: width,
      child: Material(
        color: c.surface,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.fromLTRB(9, 9, 9, 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: c.border),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.025),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: brand.isTilloLive
                          ? const HnfMintPill(
                              label: 'Tillo Live',
                              fontSize: 9.0,
                              padding: EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2.5,
                              ),
                            )
                          : brand.isOnlineOnly
                              ? HnfStatusBadge(
                                  label: 'Online',
                                  foreground: c.inkSecondary,
                                  background: c.surfaceMuted,
                                )
                              : HnfMintPill(
                                  label:
                                      brand.isOpenNow ? 'Open Now' : 'Closed',
                                  fontSize: 9.2,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2.5,
                                  ),
                                ),
                    ),
                    const SizedBox(width: 4),
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: onToggleFavourite,
                      child: Padding(
                        padding: const EdgeInsets.all(2),
                        child: Icon(
                          isFavourite
                              ? Icons.favorite_rounded
                              : Icons.favorite_border_rounded,
                          size: 17,
                          color: isFavourite ? c.primary : const Color(0xFFB0B7C3),
                        ),
                      ),
                    ),
                  ],
                ),
                Expanded(
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: HnfBrandLogoView(
                        name: brand.name,
                        logoKey: brand.logoKey,
                        imageUrl: brand.networkLogoUrl,
                        maxWidth: 92,
                      ),
                    ),
                  ),
                ),
                if (brand.networkLogoUrl != null &&
                    brand.networkLogoUrl!.isNotEmpty) ...[
                  Text(
                    brand.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: c.ink,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 1),
                ],
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    brand.cashbackRateText,
                    maxLines: 1,
                    style: TextStyle(
                      color: c.cashbackGreen,
                      fontSize: 10.6,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.2,
                    ),
                  ),
                ),
                const SizedBox(height: 5),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      brand.isOnlineOnly ||
                              (brand.distanceMiles == null &&
                                  !brand.hasCoordinates &&
                                  (distanceLabelOverride == null ||
                                      !distanceLabelOverride!.contains('km')))
                          ? Icons.language_rounded
                          : Icons.location_on_rounded,
                      size: 12,
                      color: c.inkSecondary,
                    ),
                    const SizedBox(width: 2.5),
                    Flexible(
                      child: Text(
                        distanceLabelOverride ?? brand.distanceLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: c.inkMuted,
                          fontSize: 10,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "Local Businesses Near You" photo card matching the uploaded reference UI.
class HnfLocalBusinessCard extends StatelessWidget {
  const HnfLocalBusinessCard({
    super.key,
    required this.brand,
    required this.isFavourite,
    required this.onTap,
    required this.onToggleFavourite,
    this.width = 132,
    this.distanceLabelOverride,
  });

  final HnfBrand brand;
  final bool isFavourite;
  final VoidCallback onTap;
  final VoidCallback onToggleFavourite;
  final double? width;
  final String? distanceLabelOverride;

  @override
  Widget build(BuildContext context) {
    final c = HnfRewardsColors.of(context);
    return SizedBox(
      width: width,
      child: Material(
        color: c.surface,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: c.border),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.03),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(15),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    height: 80,
                    width: double.infinity,
                    child: Stack(
                      clipBehavior: Clip.none,
                      fit: StackFit.expand,
                      children: [
                        HnfLocalCoverImage(brand: brand),
                        // Top-right white circular heart button.
                        Positioned(
                          right: 6,
                          top: 6,
                          child: GestureDetector(
                            onTap: onToggleFavourite,
                            child: Container(
                              width: 24,
                              height: 24,
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.95),
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.14),
                                    blurRadius: 4,
                                  ),
                                ],
                              ),
                              child: Icon(
                                isFavourite
                                    ? Icons.favorite_rounded
                                    : Icons.favorite_border_rounded,
                                size: 14,
                                color: isFavourite ? c.primary : c.ink,
                              ),
                            ),
                          ),
                        ),
                        // Bottom-left circular merchant emblem badge.
                        Positioned(
                          left: 8,
                          bottom: 6,
                          child: HnfMerchantCircleBadge(
                            brand: brand,
                            size: 38,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(9, 7, 9, 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            brand.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: c.ink,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.2,
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            brand.categorySubtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: c.inkMuted,
                              fontSize: 10.2,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 4),
                          if (brand.rating != null)
                            Row(
                              children: [
                                Icon(
                                  Icons.star_rounded,
                                  size: 13,
                                  color: c.ratingAmber,
                                ),
                                const SizedBox(width: 2),
                                Text(
                                  brand.rating!.toStringAsFixed(1),
                                  style: TextStyle(
                                    color: c.ink,
                                    fontSize: 10.8,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                if (brand.reviewCount != null) ...[
                                  const SizedBox(width: 2),
                                  Flexible(
                                    child: Text(
                                      '(${brand.reviewCount})',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: c.inkMuted,
                                        fontSize: 10,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              Icon(
                                Icons.location_on_rounded,
                                size: 11.5,
                                color: c.inkMuted,
                              ),
                              const SizedBox(width: 2),
                              Flexible(
                                child: Text(
                                  distanceLabelOverride ?? brand.distanceLabel,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: c.inkMuted,
                                    fontSize: 9.8,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const Spacer(),
                          HnfMintPill(
                            label: brand.cashbackRateText,
                            fontSize: 10.5,
                            padding: const EdgeInsets.symmetric(vertical: 4.5),
                            borderRadius: 8,
                            expand: true,
                          ),
                        ],
                      ),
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
}

class HnfLocalCoverImage extends StatelessWidget {
  const HnfLocalCoverImage({super.key, required this.brand});

  final HnfBrand brand;

  @override
  Widget build(BuildContext context) {
    final accent = brand.badgeAccent ?? const Color(0xFF7C2D12);
    final netUrl = brand.networkCoverUrl?.trim();
    if (netUrl != null && netUrl.isNotEmpty) {
      return Image.network(
        netUrl,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _fallback(accent),
      );
    }
    if (brand.coverAsset != null) {
      return Image.asset(
        brand.coverAsset!,
        package: HnfAppPresets.packageName,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _fallback(accent),
      );
    }
    return _fallback(accent);
  }

  Widget _fallback(Color accent) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [accent.withValues(alpha: 0.85), const Color(0xFF1F2937)],
        ),
      ),
      alignment: Alignment.center,
      child: Icon(
        Icons.storefront_rounded,
        color: Colors.white.withValues(alpha: 0.7),
        size: 32,
      ),
    );
  }
}

class HnfMerchantCircleBadge extends StatelessWidget {
  const HnfMerchantCircleBadge({
    super.key,
    required this.brand,
    this.size = 40,
  });

  final HnfBrand brand;
  final double size;

  @override
  Widget build(BuildContext context) {
    final accent = brand.badgeAccent ?? const Color(0xFF1F2937);
    final top = brand.badgeShortTop ?? brand.name.split(' ').first;
    final bottom = brand.badgeShortBottom ??
        (brand.name.contains(' ') ? brand.name.split(' ').last : '');

    final netLogo = brand.networkLogoUrl?.trim();
    if (netLogo != null && netLogo.isNotEmpty) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 1.5),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.2),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: ClipOval(
          child: Image.network(
            netLogo,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => _buildInitials(accent, top, bottom),
          ),
        ),
      );
    }

    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.2),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: _buildInitials(accent, top, bottom),
    );
  }

  Widget _buildInitials(Color accent, String top, String bottom) {
    return FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (brand.id == 'loc-lotus-beauty')
              Icon(Icons.spa_rounded, size: 11, color: accent),
            Text(
              top,
              style: TextStyle(
                color: accent,
                fontSize: 9.5,
                fontWeight: FontWeight.w700,
                height: 0.95,
              ),
            ),
            if (bottom.isNotEmpty)
              Text(
                bottom,
                style: const TextStyle(
                  color: Color(0xFF1F2937),
                  fontSize: 8.5,
                  fontWeight: FontWeight.w700,
                  height: 0.95,
                ),
              ),
          ],
        ),
      );
  }
}
