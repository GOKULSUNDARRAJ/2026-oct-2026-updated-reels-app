import 'dart:io';
import 'dart:ui' show lerpDouble;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

/// WhatsApp / Telegram-style collapsing sliver header for the customer profile.
/// As the user scrolls up, the centered circular avatar glides diagonally up-left
/// next to the back arrow while the name & phone number smoothly shrink and align
/// directly to the right of the collapsed avatar.
class CollapsingProfileHeaderDelegate extends SliverPersistentHeaderDelegate {
  CollapsingProfileHeaderDelegate({
    required this.name,
    required this.displayPhone,
    required this.bio,
    required this.photoUrl,
    required this.onBack,
    required this.onQrTap,
  });

  final String name;
  final String displayPhone;
  final String bio;
  final String photoUrl;
  final VoidCallback onBack;
  final VoidCallback onQrTap;

  bool get _hasBio => bio.trim().isNotEmpty;

  @override
  double get minExtent => 64.0;

  @override
  double get maxExtent => _hasBio ? 258.0 : 234.0;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    final double delta = (maxExtent - minExtent).clamp(1.0, double.infinity);
    final double t = (shrinkOffset / delta).clamp(0.0, 1.0);
    final double glideT = Curves.easeOutCubic.transform(t);
    final double dividerAlpha = ((t - 0.72) / 0.28).clamp(0.0, 1.0);

    return LayoutBuilder(
      builder: (context, constraints) {
        final double width = constraints.maxWidth;

        // Avatar geometry: 110px centered -> 38px right beside the back arrow
        final double avatarSize = lerpDouble(110.0, 38.0, glideT)!;
        final double expandedAvatarLeft = (width - 110.0) / 2.0;
        const double collapsedAvatarLeft = 54.0;
        final double avatarLeft =
            lerpDouble(expandedAvatarLeft, collapsedAvatarLeft, glideT)!;
        final double avatarTop = lerpDouble(44.0, 13.0, glideT)!;

        // Name & phone horizontal box: centered full width -> right of avatar
        const double expandedTextLeft = 16.0;
        const double collapsedTextLeft = 102.0;
        final double expandedTextWidth = (width - 32.0).clamp(120.0, width);
        final double collapsedTextWidth = (width - 158.0).clamp(100.0, width);
        final double textLeft =
            lerpDouble(expandedTextLeft, collapsedTextLeft, glideT)!;
        final double textWidth =
            lerpDouble(expandedTextWidth, collapsedTextWidth, glideT)!;
        final Alignment textAlignment = Alignment.lerp(
          Alignment.center,
          Alignment.centerLeft,
          glideT,
        )!;

        // Vertical positions & font sizes
        final double nameTop = lerpDouble(166.0, 12.0, glideT)!;
        final double nameFontSize = lerpDouble(22.0, 16.5, glideT)!;

        final double phoneTop = lerpDouble(196.0, 33.0, glideT)!;
        final double phoneFontSize = lerpDouble(14.0, 12.0, glideT)!;
        final Color phoneColor = Color.lerp(
          const Color(0xFF94A3B8),
          const Color(0xFF64748B),
          glideT,
        )!;

        // Optional bio fades out cleanly during the first half of the collapse
        final double bioOpacity = (1.0 - t * 2.4).clamp(0.0, 1.0);
        final double bioTop = lerpDouble(222.0, 186.0, t)!;

        return Container(
          decoration: BoxDecoration(
            color: Colors.white,
            boxShadow: dividerAlpha > 0.01
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.05 * dividerAlpha),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
            border: dividerAlpha > 0.01
                ? Border(
                    bottom: BorderSide(
                      color: const Color(0xFFE2E8F0)
                          .withValues(alpha: dividerAlpha),
                      width: 0.8,
                    ),
                  )
                : null,
          ),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // Pinned Back Arrow (top-left)
              Positioned(
                left: 6,
                top: 8,
                width: 48,
                height: 48,
                child: IconButton(
                  icon: const Icon(
                    Icons.arrow_back,
                    color: Colors.black,
                    size: 26,
                  ),
                  onPressed: onBack,
                ),
              ),

              // Pinned QR Icon (top-right)
              Positioned(
                right: 6,
                top: 8,
                width: 48,
                height: 48,
                child: IconButton(
                  icon: const Icon(
                    Icons.qr_code_2_rounded,
                    color: Colors.black87,
                    size: 26,
                  ),
                  tooltip: 'Your QR Code',
                  onPressed: onQrTap,
                ),
              ),

              // Animated Avatar (glides from center -> beside back arrow)
              Positioned(
                left: avatarLeft,
                top: avatarTop,
                width: avatarSize,
                height: avatarSize,
                child: _buildAvatar(avatarSize),
              ),

              // Animated User Name (glides from under avatar -> right of avatar)
              Positioned(
                left: textLeft,
                top: nameTop,
                width: textWidth,
                child: Align(
                  alignment: textAlignment,
                  child: Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: const Color(0xFF0F172A),
                      fontSize: nameFontSize,
                      fontWeight: FontWeight.bold,
                      height: 1.15,
                    ),
                  ),
                ),
              ),

              // Animated Phone Number (glides under name -> right of avatar)
              Positioned(
                left: textLeft,
                top: phoneTop,
                width: textWidth,
                child: Align(
                  alignment: textAlignment,
                  child: Text(
                    displayPhone,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: phoneColor,
                      fontSize: phoneFontSize,
                      letterSpacing: 0.25,
                      height: 1.2,
                    ),
                  ),
                ),
              ),

              // Optional Bio (fades out gracefully while collapsing)
              if (_hasBio && bioOpacity > 0.01)
                Positioned(
                  left: 24,
                  right: 24,
                  top: bioTop,
                  child: Opacity(
                    opacity: bioOpacity,
                    child: Text(
                      bio,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Color(0xFF64748B),
                        fontSize: 13,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildAvatar(double size) {
    final bool isNetworkPhoto = photoUrl.isNotEmpty &&
        photoUrl.startsWith('http') &&
        !photoUrl.contains('photo-1494790108377') &&
        !photoUrl.contains('photo-1568901346375');
    final bool isLocalPhoto =
        !isNetworkPhoto && photoUrl.isNotEmpty && File(photoUrl).existsSync();

    return Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        color: Color(0xFFE2E8F0),
      ),
      child: ClipOval(
        child: isNetworkPhoto
            ? CachedNetworkImage(
                imageUrl: photoUrl,
                cacheKey: photoUrl,
                width: size,
                height: size,
                memCacheWidth: 330,
                fit: BoxFit.cover,
                fadeInDuration: Duration.zero,
                fadeOutDuration: Duration.zero,
                placeholderFadeInDuration: Duration.zero,
                useOldImageOnUrlChange: true,
                placeholder: (context, url) =>
                    const ColoredBox(color: Color(0xFFE2E8F0)),
                errorWidget: (context, url, error) => Center(
                  child: Icon(
                    Icons.person,
                    size: size * 0.63,
                    color: const Color(0xFFCBD5E1),
                  ),
                ),
              )
            : isLocalPhoto
                ? Image.file(
                    File(photoUrl),
                    width: size,
                    height: size,
                    fit: BoxFit.cover,
                  )
                : Center(
                    child: Icon(
                      Icons.person,
                      size: size * 0.63,
                      color: const Color(0xFFCBD5E1),
                    ),
                  ),
      ),
    );
  }

  @override
  bool shouldRebuild(covariant CollapsingProfileHeaderDelegate oldDelegate) {
    return oldDelegate.name != name ||
        oldDelegate.displayPhone != displayPhone ||
        oldDelegate.bio != bio ||
        oldDelegate.photoUrl != photoUrl;
  }
}
