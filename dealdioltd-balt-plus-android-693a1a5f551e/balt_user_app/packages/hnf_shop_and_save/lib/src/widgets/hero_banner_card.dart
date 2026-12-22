import 'package:flutter/material.dart';

import '../data/app_presets.dart';
import '../models/app_config.dart';
import '../theme/hnf_rewards_theme.dart';
import 'app_brand_mark.dart';

/// Dynamic gradient promotional banner driven by `HnfAppConfig.heroBanner`.
///
/// Mirrors the Saalai TV reference hero: rich crimson (or tenant) gradient,
/// headline with gold-highlighted keyword, crisp subtitle, golden-yellow CTA
/// pill, and right-aligned artwork (generated image when supplied, or a clean
/// branded vector TV/coins/bag composition for other tenants).
class HnfHeroBannerCard extends StatelessWidget {
  const HnfHeroBannerCard({
    super.key,
    required this.config,
    required this.onCtaTap,
  });

  final HnfAppConfig config;
  final VoidCallback onCtaTap;

  @override
  Widget build(BuildContext context) {
    final c = HnfRewardsColors.of(context);
    final banner = config.heroBanner;
    final scale = hnfTextScale(context);
    final narrow = MediaQuery.sizeOf(context).width < 360;

    return Container(
      constraints: BoxConstraints(minHeight: 140 + (scale - 1.0) * 64),
      width: double.infinity,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: c.heroGradient,
        boxShadow: [
          BoxShadow(
            color: c.primary.withValues(alpha: 0.24),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Stack(
          children: [
            // Soft radial glow behind the right-side artwork.
            Positioned(
              right: -24,
              top: -28,
              child: Container(
                width: 190,
                height: 190,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      Colors.white.withValues(alpha: 0.22),
                      Colors.white.withValues(alpha: 0.0),
                    ],
                  ),
                ),
              ),
            ),
            // Artwork layer (live uploaded banner → local asset → vector fallback).
            Positioned.fill(
              child: banner.networkImageUrl != null
                  ? Image.network(
                      banner.networkImageUrl!,
                      fit: BoxFit.cover,
                      alignment: Alignment.centerRight,
                      errorBuilder: (_, _, _) => banner.assetImage != null
                          ? Image.asset(
                              banner.assetImage!,
                              package: HnfAppPresets.packageName,
                              fit: BoxFit.cover,
                              alignment: Alignment.centerRight,
                              errorBuilder: (_, _, _) =>
                                  _FallbackHeroArtwork(config: config),
                            )
                          : _FallbackHeroArtwork(config: config),
                    )
                  : banner.assetImage != null
                      ? Image.asset(
                          banner.assetImage!,
                          package: HnfAppPresets.packageName,
                          fit: BoxFit.cover,
                          alignment: Alignment.centerRight,
                          errorBuilder: (_, _, _) =>
                              _FallbackHeroArtwork(config: config),
                        )
                      : _FallbackHeroArtwork(config: config),
            ),

            // Left readability gradient scrim so text stays sharp on every width.
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: [
                      c.primaryDark.withValues(alpha: 0.94),
                      c.primaryDark.withValues(alpha: 0.78),
                      c.primary.withValues(alpha: 0.12),
                      Colors.transparent,
                    ],
                    stops: const [0.0, 0.44, 0.68, 1.0],
                  ),
                ),
              ),
            ),

            // Left text & gold CTA pill.
            Padding(
              padding: EdgeInsets.fromLTRB(
                16,
                13,
                (narrow || scale > 1.35) ? 72 : 118,
                13,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text.rich(
                    TextSpan(
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        height: 1.15,
                        letterSpacing: -0.3,
                      ),
                      children: [
                        TextSpan(text: banner.headlinePrefix),
                        TextSpan(
                          text: banner.headlineHighlight,
                          style: TextStyle(
                            color: c.ctaGoldHighlight,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    banner.subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.92),
                      fontSize: 11.5,
                      height: 1.28,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 11),
                  Material(
                    color: c.ctaGold,
                    borderRadius: BorderRadius.circular(20),
                    elevation: 2,
                    shadowColor: Colors.black.withValues(alpha: 0.25),
                    child: InkWell(
                      onTap: onCtaTap,
                      borderRadius: BorderRadius.circular(20),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 13,
                          vertical: 7,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                banner.ctaLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Color(0xFF1A1D21),
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.1,
                                ),
                              ),
                            ),
                            const SizedBox(width: 2),
                            const Icon(
                              Icons.chevron_right_rounded,
                              size: 16,
                              color: Color(0xFF1A1D21),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FallbackHeroArtwork extends StatelessWidget {
  const _FallbackHeroArtwork({required this.config});

  final HnfAppConfig config;

  @override
  Widget build(BuildContext context) {
    final c = HnfRewardsColors.of(context);
    return Align(
      alignment: Alignment.centerRight,
      child: Padding(
        padding: const EdgeInsets.only(right: 12),
        child: SizedBox(
          width: 142,
          height: 132,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // Sleek floating dark display card (TV / programme panel).
              Positioned(
                right: 16,
                top: 12,
                child: Transform(
                  alignment: Alignment.center,
                  transform: Matrix4.identity()
                    ..setEntry(3, 2, 0.002)
                    ..rotateY(0.18),
                  child: Container(
                    width: 114,
                    height: 80,
                    decoration: BoxDecoration(
                      color: const Color(0xFF14171C),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.2),
                        width: 1.2,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.35),
                          blurRadius: 14,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            color: c.primary,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Icon(
                            config.markGlyph,
                            color: Colors.white,
                            size: 19,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          config.appKey.headerTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 8.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              // TV stand bar.
              Positioned(
                right: 52,
                top: 94,
                child: Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              // Crisp white branded shopping bag.
              Positioned(
                right: -2,
                bottom: 0,
                child: Container(
                  width: 52,
                  height: 62,
                  decoration: BoxDecoration(
                    color: const Color(0xFFF9FAFB),
                    borderRadius: BorderRadius.circular(8),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.28),
                        blurRadius: 10,
                        offset: const Offset(-2, 4),
                      ),
                    ],
                  ),
                  alignment: Alignment.center,
                  child: HnfRewardBagMark(
                    size: 28,
                    color: c.primary,
                    glyph: config.markGlyph,
                  ),
                ),
              ),
              // Gleaming gold £ coin badge.
              Positioned(
                right: 40,
                bottom: 4,
                child: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFFFFE07A), Color(0xFFF59E0B)],
                    ),
                    border: Border.all(
                      color: const Color(0xFFFFF3C4),
                      width: 2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.3),
                        blurRadius: 8,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  alignment: Alignment.center,
                  child: const Text(
                    '£',
                    style: TextStyle(
                      color: Color(0xFF92400E),
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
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
}
