import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../theme/app_theme.dart';
import '../theme/responsive_layout.dart';
import 'home_feed_utils.dart';

/// Instagram-style sleek floating white pill bottom navigation bar with a
/// monochrome black-and-white circular "Rewards" badge + crown in the center
/// (and a clean full-width docked dark bar on Reels).
class CurvedRewardsBottomBar extends StatelessWidget {
  const CurvedRewardsBottomBar({
    super.key,
    required this.activeIndex,
    required this.isShopOwner,
    required this.profilePhotoUrl,
    required this.onSelectTab,
    required this.onTapRewards,
    this.onTapSearch,
    this.onTapCreate,
    this.rewardsEnabled = true,
    this.isDockedDark = false,
  });

  final int activeIndex;
  final bool isShopOwner;
  final String profilePhotoUrl;
  final ValueChanged<int> onSelectTab;
  final VoidCallback onTapRewards;
  final VoidCallback? onTapSearch;
  final VoidCallback? onTapCreate;
  final bool rewardsEnabled;
  final bool isDockedDark;

  static const Color _dockedBg = Color(0xFF0B0C0E);
  static const Color _darkActiveOval = Color(0xFF2A2D34);

  static const double _pillHeight = 60.0;
  static const double _topAirForCrown = 22.0; // space above pill for crown + top arc
  static const double _circleDiameter = 64.0;

  @override
  Widget build(BuildContext context) {
    final HnfAppColors hnf = HnfAppColors.of(context);
    final bool isDarkApp = Theme.of(context).brightness == Brightness.dark;
    final bool isRewardsActive = activeIndex == 5;
    final bool isDarkSurface = isDockedDark;
    final Color primaryBrand = hnf.primary;
    final Color activeIconColor = isDarkSurface ? Colors.white : primaryBrand;
    final Color inactiveIconColor = isDarkSurface
        ? Colors.white
        : (isDarkApp ? hnf.inkSecondary : hnf.inkSecondary);
    final Color activeOvalColor = isDarkSurface
        ? _darkActiveOval
        : primaryBrand.withValues(alpha: isDarkApp ? 0.22 : 0.14);

    final Widget homeSlot = _buildIconSlot(
      isActive: activeIndex == 0,
      activeOvalColor: activeOvalColor,
      onTap: () => onSelectTab(0),
      child: Icon(
        activeIndex == 0 ? Icons.home_rounded : Icons.home_outlined,
        color: activeIndex == 0 ? activeIconColor : inactiveIconColor,
        size: 27,
      ),
    );
    final Widget reelsSlot = _buildIconSlot(
      isActive: activeIndex == 1,
      activeOvalColor: activeOvalColor,
      onTap: () => onSelectTab(1),
      child: ReelTabIcon(
        color: activeIndex == 1 ? activeIconColor : inactiveIconColor,
        size: 25,
      ),
    );
    final Widget searchSlot = _buildIconSlot(
      isActive: activeIndex == 2,
      activeOvalColor: activeOvalColor,
      onTap: onTapSearch ?? () => onSelectTab(2),
      child: Icon(
        Icons.search_rounded,
        color: activeIndex == 2 ? activeIconColor : inactiveIconColor,
        size: 27,
      ),
    );
    final Widget shopOrChatSlot = isShopOwner
        ? _buildIconSlot(
            isActive: activeIndex == 3,
            activeOvalColor: activeOvalColor,
            onTap: () => onSelectTab(3),
            child: SvgPicture.asset(
              'assets/icons/chat.svg',
              width: 24,
              height: 24,
              colorFilter: ColorFilter.mode(
                activeIndex == 3 ? activeIconColor : inactiveIconColor,
                BlendMode.srcIn,
              ),
            ),
          )
        : _buildIconSlot(
            isActive: activeIndex == 3,
            activeOvalColor: activeOvalColor,
            onTap: () => onSelectTab(3),
            child: Icon(
              activeIndex == 3
                  ? Icons.storefront_rounded
                  : Icons.storefront_outlined,
              color: activeIndex == 3 ? activeIconColor : inactiveIconColor,
              size: 26,
            ),
          );
    final Widget profileSlot = _buildIconSlot(
      isActive: activeIndex == 4,
      activeOvalColor: activeOvalColor,
      onTap: () => onSelectTab(4),
      child: _buildProfileAvatar(
        isActive: activeIndex == 4,
        isDarkSurface: isDarkSurface,
        activeColor: primaryBrand,
        inactiveColor: inactiveIconColor,
      ),
    );

    // Docked full-width dark bar on Reels (nothing protrudes over the video)
    if (isDockedDark) {
      return Container(
        decoration: BoxDecoration(
          color: _dockedBg,
          border: Border(
            top: BorderSide(
              color: Colors.white.withValues(alpha: 0.08),
              width: 0.5,
            ),
          ),
        ),
        child: SafeArea(
          top: false,
          child: Center(
            heightFactor: 1.0,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: ResponsiveLayout.isTablet(context)
                    ? 560.0
                    : double.infinity,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                child: SizedBox(
                  height: 48,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      homeSlot,
                      reelsSlot,
                      isShopOwner
                          ? _buildIconSlot(
                              isActive: false,
                              activeOvalColor: activeOvalColor,
                              onTap: onTapCreate ?? onTapRewards,
                              child: const Icon(
                                Icons.add_box_outlined,
                                color: Colors.white,
                                size: 26,
                              ),
                            )
                          : (rewardsEnabled
                              ? _buildIconSlot(
                                  isActive: isRewardsActive,
                                  activeOvalColor: activeOvalColor,
                                  onTap: onTapRewards,
                                  child: const CustomPaint(
                                    size: Size(25, 25),
                                    painter: _RewardsGiftBoxPainter(
                                      color: Colors.white,
                                    ),
                                  ),
                                )
                              : searchSlot),
                      shopOrChatSlot,
                      profileSlot,
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    // Floating frosted glass pill (responsive width on tablets, dynamically themed)
    final bool showElevatedRewardsBadge = !isShopOwner && rewardsEnabled;
    final double topAir = showElevatedRewardsBadge ? _topAirForCrown : 0.0;
    final double bottomInset = MediaQuery.of(context).padding.bottom;
    const double bottomGap = 8.0;
    final double totalHeight = topAir + _pillHeight + bottomGap + bottomInset;
    final double screenWidth = ResponsiveLayout.screenWidth(context);
    final double horizontalInset = ResponsiveLayout.isTablet(context)
        ? ((screenWidth - 500.0) / 2).clamp(24.0, 260.0)
        : (ResponsiveLayout.isCompactPhone(context) ? 10.0 : 14.0);

    final Color pillGlassBg = isDarkApp
        ? hnf.surfaceCard.withValues(alpha: 0.84)
        : Colors.white.withValues(alpha: 0.72);
    final Color pillGlassBorder = isDarkApp
        ? Colors.white.withValues(alpha: 0.14)
        : Colors.white.withValues(alpha: 0.75);

    return ColoredBox(
      color: Colors.transparent,
      child: SizedBox(
        height: totalHeight,
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.topCenter,
          children: [
            // 1. Sleek frosted transparent glass pill capsule
            Positioned(
              left: horizontalInset,
              right: horizontalInset,
              top: topAir,
              height: _pillHeight,
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(30),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: isDarkApp ? 0.34 : 0.14),
                      blurRadius: 24,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(30),
                  child: BackdropFilter(
                    filter: ui.ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                    child: Container(
                      height: _pillHeight,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: pillGlassBg,
                        borderRadius: BorderRadius.circular(30),
                        border: Border.all(
                          color: pillGlassBorder,
                          width: 1.1,
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          homeSlot,
                          reelsSlot,
                          if (isShopOwner)
                            _buildIconSlot(
                              isActive: false,
                              activeOvalColor: activeOvalColor,
                              onTap: onTapCreate ?? onTapRewards,
                              child: Icon(
                                Icons.add_box_outlined,
                                color: hnf.ink,
                                size: 26,
                              ),
                            )
                          else if (rewardsEnabled)
                            const SizedBox(width: 70)
                          else
                            searchSlot,
                          shopOrChatSlot,
                          profileSlot,
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),

            // 2. Center dynamically-themed Rewards circular badge + crown (only when enabled)
            if (showElevatedRewardsBadge)
              Positioned(
                top: 0,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onTapRewards,
                  child: SizedBox(
                    width: _circleDiameter + 12,
                    height: _topAirForCrown + _pillHeight,
                    child: Stack(
                      clipBehavior: Clip.none,
                      alignment: Alignment.topCenter,
                      children: [
                        // Crown tinted dynamically with Super Admin primary color
                        Positioned(
                          top: 3,
                          child: CustomPaint(
                            size: const Size(21, 13),
                            painter: _MonochromeCrownPainter(
                              primaryColor: primaryBrand,
                            ),
                          ),
                        ),
                        // Circular Rewards badge seated cleanly on center
                        Positioned(
                          top: 18,
                          child: _buildRewardsCircle(
                            hnf: hnf,
                            diameter: _circleDiameter,
                            borderWidth: 2.2,
                            iconSize: 23,
                            fontSize: 10.5,
                            isActive: isRewardsActive,
                            showShadow: true,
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
    );
  }

  Widget _buildRewardsCircle({
    required HnfAppColors hnf,
    required double diameter,
    required double borderWidth,
    required double iconSize,
    required double fontSize,
    required bool isActive,
    required bool showShadow,
  }) {
    return AnimatedScale(
      scale: isActive ? 1.06 : 1.0,
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      child: Container(
        width: diameter,
        height: diameter,
        padding: const EdgeInsets.symmetric(horizontal: 5),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: hnf.heroGradient,
          border: Border.all(
            color: Colors.white,
            width: borderWidth,
          ),
          boxShadow: showShadow
              ? [
                  BoxShadow(
                    color: hnf.primary.withValues(
                      alpha: isActive ? 0.56 : 0.40,
                    ),
                    blurRadius: isActive ? 16 : 13,
                    spreadRadius: isActive ? 1.5 : 0.5,
                    offset: const Offset(0, 4),
                  ),
                ]
              : null,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CustomPaint(
              size: Size(iconSize, iconSize),
              painter: const _RewardsGiftBoxPainter(color: Colors.white),
            ),
            const SizedBox(height: 1.5),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                'Rewards',
                maxLines: 1,
                style: TextStyle(
                  fontFamily: kAppFontFamily,
                  color: Colors.white,
                  fontSize: fontSize,
                  fontWeight: FontWeight.w700,
                  height: 1.05,
                  letterSpacing: -0.1,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildIconSlot({
    required bool isActive,
    required Color activeOvalColor,
    required VoidCallback onTap,
    required Widget child,
  }) {
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Center(
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            width: 56,
            height: 46,
            decoration: BoxDecoration(
              color: isActive ? activeOvalColor : Colors.transparent,
              borderRadius: BorderRadius.circular(23),
            ),
            alignment: Alignment.center,
            child: child,
          ),
        ),
      ),
    );
  }

  Widget _buildProfileAvatar({
    required bool isActive,
    required bool isDarkSurface,
    required Color activeColor,
    required Color inactiveColor,
  }) {
    final Color iconColor = isDarkSurface
        ? Colors.white
        : (isActive ? activeColor : inactiveColor);
    final String photo = profilePhotoUrl.trim();
    if (photo.startsWith('http')) {
      return Container(
        width: 28,
        height: 28,
        padding: const EdgeInsets.all(1.4),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: isActive
                ? iconColor
                : iconColor.withValues(alpha: 0.30),
            width: isActive ? 1.6 : 1.0,
          ),
        ),
        child: ClipOval(
          child: CachedNetworkImage(
            imageUrl: photo,
            width: 24,
            height: 24,
            fit: BoxFit.cover,
            errorWidget: (_, __, ___) => Icon(
              isActive ? Icons.person_rounded : Icons.person_outline_rounded,
              color: iconColor,
              size: 25,
            ),
          ),
        ),
      );
    }
    return Icon(
      isActive ? Icons.person_rounded : Icons.person_outline_rounded,
      color: iconColor,
      size: 26,
    );
  }
}

/// Crisp 3-peak crown with thin white halo colored dynamically with the Super
/// Admin primary brand color.
class _MonochromeCrownPainter extends CustomPainter {
  const _MonochromeCrownPainter({
    this.primaryColor = const Color(0xFFEF0028),
  });

  final Color primaryColor;

  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width;
    final double h = size.height;

    final Path crown = Path()
      ..moveTo(w * 0.14, h * 0.94)
      ..lineTo(w * 0.04, h * 0.24)
      ..lineTo(w * 0.31, h * 0.56)
      ..lineTo(w * 0.50, h * 0.06)
      ..lineTo(w * 0.69, h * 0.56)
      ..lineTo(w * 0.96, h * 0.24)
      ..lineTo(w * 0.86, h * 0.94)
      ..quadraticBezierTo(w * 0.50, h * 0.84, w * 0.14, h * 0.94)
      ..close();

    final Paint haloPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.94)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(crown, haloPaint);

    final Paint fillPaint = Paint()..color = primaryColor;
    canvas.drawPath(crown, fillPaint);

    final Paint tipHalo = Paint()..color = Colors.white.withValues(alpha: 0.94);
    canvas.drawCircle(Offset(w * 0.04, h * 0.22), 1.9, tipHalo);
    canvas.drawCircle(Offset(w * 0.50, h * 0.06), 2.1, tipHalo);
    canvas.drawCircle(Offset(w * 0.96, h * 0.22), 1.9, tipHalo);

    final Paint tipPaint = Paint()..color = primaryColor;
    canvas.drawCircle(Offset(w * 0.04, h * 0.22), 1.25, tipPaint);
    canvas.drawCircle(Offset(w * 0.50, h * 0.06), 1.45, tipPaint);
    canvas.drawCircle(Offset(w * 0.96, h * 0.22), 1.25, tipPaint);
  }

  @override
  bool shouldRepaint(covariant _MonochromeCrownPainter oldDelegate) =>
      oldDelegate.primaryColor != primaryColor;
}

/// Crisp monochrome outlined gift box with bow and subtle top sparkles.
class _RewardsGiftBoxPainter extends CustomPainter {
  const _RewardsGiftBoxPainter({this.color = Colors.white});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width;
    final double h = size.height;

    final Paint stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.9
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final RRect baseRect = RRect.fromRectAndCorners(
      Rect.fromLTRB(w * 0.17, h * 0.50, w * 0.83, h * 0.94),
      bottomLeft: const Radius.circular(3),
      bottomRight: const Radius.circular(3),
    );
    canvas.drawRRect(baseRect, stroke);

    final RRect lidRect = RRect.fromRectAndRadius(
      Rect.fromLTRB(w * 0.11, h * 0.32, w * 0.89, h * 0.50),
      const Radius.circular(2.5),
    );
    canvas.drawRRect(lidRect, stroke);

    canvas.drawLine(
      Offset(w * 0.50, h * 0.32),
      Offset(w * 0.50, h * 0.94),
      stroke,
    );

    final Path leftBow = Path()
      ..moveTo(w * 0.50, h * 0.31)
      ..cubicTo(w * 0.36, h * 0.10, w * 0.18, h * 0.16, w * 0.26, h * 0.31);
    canvas.drawPath(leftBow, stroke);

    final Path rightBow = Path()
      ..moveTo(w * 0.50, h * 0.31)
      ..cubicTo(w * 0.64, h * 0.10, w * 0.82, h * 0.16, w * 0.74, h * 0.31);
    canvas.drawPath(rightBow, stroke);

    final Paint dotPaint = Paint()..color = color.withValues(alpha: 0.92);
    canvas.drawCircle(Offset(w * 0.50, h * 0.07), 1.05, dotPaint);
    canvas.drawCircle(Offset(w * 0.31, h * 0.10), 0.85, dotPaint);
    canvas.drawCircle(Offset(w * 0.69, h * 0.10), 0.85, dotPaint);
  }

  @override
  bool shouldRepaint(covariant _RewardsGiftBoxPainter oldDelegate) =>
      oldDelegate.color != color;
}
