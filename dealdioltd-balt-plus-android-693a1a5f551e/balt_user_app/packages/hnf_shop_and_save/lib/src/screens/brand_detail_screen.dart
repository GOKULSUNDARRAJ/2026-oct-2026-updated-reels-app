import 'package:flutter/material.dart';

import '../models/brand_models.dart';
import '../state/hnf_rewards_controller.dart';
import '../theme/hnf_rewards_theme.dart';
import '../widgets/brand_cards.dart';
import '../widgets/brand_logo_view.dart';
import '../widgets/common_widgets.dart';

/// Screens 08 (National brand details), 09 (Local business details),
/// and 33 (Store locations).
class HnfBrandDetailScreen extends StatelessWidget {
  const HnfBrandDetailScreen({
    super.key,
    required this.controller,
    required this.brand,
    required this.onBuyGiftCard,
  });

  final HnfRewardsController controller;
  final HnfBrand brand;
  final VoidCallback onBuyGiftCard;

  @override
  Widget build(BuildContext context) {
    final c = HnfRewardsColors.of(context);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final isFav = controller.isFavourite(brand.id);
        return Scaffold(
          appBar: AppBar(
            title: Text(brand.isLocal ? 'Local Business' : 'Brand Details'),
            actions: [
              IconButton(
                tooltip: isFav ? 'Remove favourite' : 'Save favourite',
                icon: Icon(
                  isFav
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  color: isFav ? c.primary : c.ink,
                ),
                onPressed: () => controller.toggleFavourite(brand.id),
              ),
            ],
          ),
          bottomNavigationBar: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: FilledButton(
                onPressed: onBuyGiftCard,
                child: Text(
                  brand.isLocal ? 'Buy local voucher' : 'Buy gift card',
                ),
              ),
            ),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
            children: [
              if (brand.isLocal) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: SizedBox(
                    height: 196,
                    width: double.infinity,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        HnfLocalCoverImage(brand: brand),
                        Positioned(
                          left: 14,
                          bottom: 14,
                          child: HnfMerchantCircleBadge(brand: brand, size: 58),
                        ),
                        Positioned(
                          right: 12,
                          top: 12,
                          child: HnfMintPill(
                            label: brand.isOpenNow ? 'Open Now' : 'Closed',
                            fontSize: 11.5,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            borderRadius: 20,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            brand.name,
                            style: TextStyle(
                              color: c.ink,
                              fontSize: 22,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.3,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${brand.categorySubtitle} · ${controller.distanceLabelForBrand(brand)}',
                            style: TextStyle(color: c.inkMuted, fontSize: 13.5),
                          ),
                        ],
                      ),
                    ),
                    HnfMintPill(
                      label: brand.cashbackRateText,
                      fontSize: 13,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 7,
                      ),
                      borderRadius: 10,
                    ),
                  ],
                ),
                if (brand.rating != null) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Icon(Icons.star_rounded, color: c.ratingAmber, size: 18),
                      const SizedBox(width: 4),
                      Text(
                        brand.rating!.toStringAsFixed(1),
                        style: TextStyle(
                          color: c.ink,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (brand.reviewCount != null)
                        Text(
                          ' (${brand.reviewCount} reviews)',
                          style: TextStyle(color: c.inkMuted, fontSize: 13),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 14),
                HnfSurfaceCard(
                  child: Column(
                    children: [
                      if (brand.address != null)
                        _InfoTile(
                          icon: Icons.location_on_outlined,
                          title: 'Address',
                          subtitle: brand.address!,
                        ),
                      if (brand.openingHours != null) ...[
                        const Divider(height: 18),
                        _InfoTile(
                          icon: Icons.schedule_rounded,
                          title: 'Opening hours',
                          subtitle: brand.openingHours!,
                        ),
                      ],
                    ],
                  ),
                ),
              ] else ...[
                HnfSurfaceCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 26,
                  ),
                  child: Column(
                    children: [
                      HnfBrandLogoView(
                        name: brand.name,
                        logoKey: brand.logoKey,
                        imageUrl: brand.networkCardUrl ?? brand.networkLogoUrl,
                        scale: 1.45,
                        maxWidth: 160,
                      ),
                      if (brand.isTilloLive) ...[
                        const SizedBox(height: 10),
                        Text(
                          brand.name,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: c.ink,
                            fontSize: 19,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                      const SizedBox(height: 14),
                      HnfMintPill(
                        label: 'Earn ${brand.cashbackRateText}',
                        fontSize: 14,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 7,
                        ),
                        borderRadius: 20,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        brand.tagline,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: c.inkMuted, fontSize: 13.5),
                      ),
                      const SizedBox(height: 14),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        alignment: WrapAlignment.center,
                        children: [
                          if (brand.isTilloLive)
                            HnfStatusBadge(
                              label:
                                  'Tillo Live${brand.tilloSlug != null ? ' · ${brand.tilloSlug}' : ''}',
                              foreground: c.cashbackGreen,
                              background: const Color(0xFFEAF7EF),
                            ),
                          HnfStatusBadge(
                            label: brand.redemptionLabel,
                            foreground: c.inkSecondary,
                            background: c.surfaceMuted,
                          ),
                          if (controller.distanceKmForBrand(brand) != null)
                            HnfStatusBadge(
                              label: controller.distanceLabelForBrand(brand),
                              foreground: c.inkSecondary,
                              background: c.surfaceMuted,
                            ),
                          HnfStatusBadge(
                            label:
                                '${HnfMoney.formatWholeOrExact(brand.minPence)}–${HnfMoney.formatWholeOrExact(brand.maxPence)}',
                            foreground: c.inkSecondary,
                            background: c.surfaceMuted,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
              if (brand.approvalRequired) ...[
                const SizedBox(height: 12),
                const HnfDemoNoticeBanner(
                  text:
                      'Brand distribution approval required with supplier before enabling in live production.',
                ),
              ],
              const SizedBox(height: 14),
              HnfSurfaceCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'How it works',
                      style: TextStyle(
                        color: c.ink,
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      brand.description,
                      style: TextStyle(
                        color: c.inkSecondary,
                        fontSize: 13.5,
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 12),
                    const _StepLine(
                      num: '1',
                      text: 'Choose your exact gift card amount and pay securely.',
                    ),
                    const SizedBox(height: 6),
                    _StepLine(
                      num: '2',
                      text: brand.isLocal
                          ? 'Present your short-lived QR code at the merchant and confirm.'
                          : 'Redeem your digital barcode or code online or in-store.',
                    ),
                    const SizedBox(height: 6),
                    _StepLine(
                      num: '3',
                      text:
                          'Cashback is credited once into your ${controller.config!.appKey.displayName} wallet.',
                    ),
                  ],
                ),
              ),
              if (brand.branches.isNotEmpty) ...[
                const SizedBox(height: 14),
                HnfSurfaceCard(
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => _StoreLocationsScreen(
                        brand: brand,
                        onBuy: onBuyGiftCard,
                      ),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.store_mall_directory_outlined, color: c.primary),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Nearest participating stores',
                              style: TextStyle(
                                color: c.ink,
                                fontWeight: FontWeight.w700,
                                fontSize: 14,
                              ),
                            ),
                            Text(
                              '${brand.branches.first.name} · ${brand.branches.first.distanceKm.toStringAsFixed(1)} km',
                              style: TextStyle(color: c.inkMuted, fontSize: 12.5),
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.chevron_right_rounded),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 14),
              HnfSurfaceCard(
                padding: EdgeInsets.zero,
                child: ExpansionTile(
                  shape: const Border(),
                  title: Text(
                    'Terms and exclusions',
                    style: TextStyle(
                      color: c.ink,
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                  childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                  children: [
                    Text(
                      '${brand.terms}\n\nVAT classification: ${brand.vatType} · Digital cancellation supported: ${brand.cancelDigitalSupported ? 'Yes' : 'No'}.',
                      style: TextStyle(
                        color: c.inkMuted,
                        fontSize: 12.5,
                        height: 1.45,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _InfoTile extends StatelessWidget {
  const _InfoTile({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final c = HnfRewardsColors.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: c.primary, size: 20),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  color: c.inkMuted,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                subtitle,
                style: TextStyle(
                  color: c.ink,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _StepLine extends StatelessWidget {
  const _StepLine({required this.num, required this.text});

  final String num;
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = HnfRewardsColors.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 20,
          height: 20,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: c.primaryTint, shape: BoxShape.circle),
          child: Text(
            num,
            style: TextStyle(
              color: c.primary,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: TextStyle(color: c.inkSecondary, fontSize: 13),
          ),
        ),
      ],
    );
  }
}

class _StoreLocationsScreen extends StatelessWidget {
  const _StoreLocationsScreen({required this.brand, required this.onBuy});

  final HnfBrand brand;
  final VoidCallback onBuy;

  @override
  Widget build(BuildContext context) {
    final c = HnfRewardsColors.of(context);
    return Scaffold(
      appBar: AppBar(title: Text('${brand.name} stores')),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton(
            onPressed: onBuy,
            child: const Text('Buy gift card'),
          ),
        ),
      ),
      body: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: brand.branches.length + 1,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, i) {
          if (i == brand.branches.length) {
            return Text(
              'Illustrative nearby branch locations. Confirm live store eligibility via the location provider.',
              style: TextStyle(color: c.inkMuted, fontSize: 12),
            );
          }
          final b = brand.branches[i];
          return HnfSurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        b.name,
                        style: TextStyle(
                          color: c.ink,
                          fontWeight: FontWeight.w700,
                          fontSize: 14.5,
                        ),
                      ),
                    ),
                    HnfMintPill(label: b.isOpenNow ? 'Open Now' : 'Closed'),
                  ],
                ),
                const SizedBox(height: 4),
                Text(b.address, style: TextStyle(color: c.inkMuted, fontSize: 13)),
                const SizedBox(height: 6),
                Text(
                  '${b.distanceKm.toStringAsFixed(1)} km · ${b.travelMinutes} min · Today ${b.hoursToday}',
                  style: TextStyle(
                    color: c.inkSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
