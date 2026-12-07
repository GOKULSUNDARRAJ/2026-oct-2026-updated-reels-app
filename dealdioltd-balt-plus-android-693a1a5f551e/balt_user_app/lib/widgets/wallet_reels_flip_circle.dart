import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'home_feed_utils.dart';

/// Static round circle pinned to the left of the Home stories bar.
///
/// - Front face (`isShowingWallet == false`): displays **Wallet**.
/// - Back face (`isShowingWallet == true`): flips 180° in 3D around the Y-axis
///   to display **Reels**.
/// Tapping toggles smoothly between the inline Wallet view and the Home Reels feed.
class WalletReelsFlipCircle extends StatefulWidget {
  final bool isShowingWallet;
  final VoidCallback onTap;
  final bool isTutorialHighlighted;
  final GlobalKey? spotlightTargetKey;

  const WalletReelsFlipCircle({
    super.key,
    required this.isShowingWallet,
    required this.onTap,
    this.isTutorialHighlighted = false,
    this.spotlightTargetKey,
  });

  @override
  State<WalletReelsFlipCircle> createState() => _WalletReelsFlipCircleState();
}

class _WalletReelsFlipCircleState extends State<WalletReelsFlipCircle>
    with TickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _flipAnimation;
  late final AnimationController _bounceController;
  late final Animation<double> _bounceAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 440),
      value: widget.isShowingWallet ? 1.0 : 0.0,
    );
    _flipAnimation = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeInOutCubic,
    );
    _bounceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 850),
    );
    _bounceAnimation = CurvedAnimation(
      parent: _bounceController,
      curve: Curves.easeInOutSine,
    );
    if (widget.isTutorialHighlighted) {
      _bounceController.repeat(reverse: true);
    }
  }

  @override
  void didUpdateWidget(covariant WalletReelsFlipCircle oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isShowingWallet != widget.isShowingWallet) {
      if (widget.isShowingWallet) {
        _controller.forward();
      } else {
        _controller.reverse();
      }
    }
    if (oldWidget.isTutorialHighlighted != widget.isTutorialHighlighted) {
      if (widget.isTutorialHighlighted) {
        _bounceController.repeat(reverse: true);
      } else {
        _bounceController.stop();
        _bounceController.animateTo(
          0.0,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
        );
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _bounceController.dispose();
    super.dispose();
  }

  Widget _buildCircleFace({required bool showBackReels}) {
    final List<Color> gradientColors = showBackReels
        ? const [Color(0xFFFF7A1A), Color(0xFFE9610B)]
        : const [Color(0xFF5B3194), Color(0xFF2E1065)];

    final Color borderColor =
        showBackReels ? const Color(0xFFFED7AA) : const Color(0xFFDDD6FE);
    final Color shadowColor = showBackReels
        ? const Color(0xFFE9610B).withValues(alpha: 0.28)
        : const Color(0xFF2E1065).withValues(alpha: 0.28);
    final Color badgeIconColor =
        showBackReels ? const Color(0xFFE9610B) : const Color(0xFF4C2A7C);

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: 70,
          height: 70,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: gradientColors,
            ),
            border: Border.all(
              color: borderColor,
              width: 1.8,
            ),
            boxShadow: [
              BoxShadow(
                color: shadowColor,
                blurRadius: 8,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          alignment: Alignment.center,
          child: showBackReels
              ? const ReelTabIcon(
                  color: Colors.white,
                  size: 30,
                )
              : const Icon(
                  Icons.qr_code_2_rounded,
                  color: Colors.white,
                  size: 33,
                ),
        ),
        Positioned(
          bottom: 0,
          right: 0,
          child: Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              border: Border.all(color: const Color(0xFFE2E8F0), width: 1.0),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.08),
                  blurRadius: 3,
                  offset: const Offset(0, 1),
                ),
              ],
            ),
            alignment: Alignment.center,
            child: Icon(
              Icons.sync_rounded,
              color: badgeIconColor,
              size: 14,
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        HapticFeedback.selectionClick();
        widget.onTap();
      },
      child: Padding(
        padding: const EdgeInsets.only(left: 16.0, right: 8.0),
        child: KeyedSubtree(
          key: widget.spotlightTargetKey,
          child: AnimatedBuilder(
            animation: Listenable.merge([_flipAnimation, _bounceAnimation]),
            builder: (context, _) {
              final double progress = _flipAnimation.value;
              final double angle = progress * math.pi;
              final bool showBackReels = angle > (math.pi / 2);
              // Subtle tactile lift during flip + playful bounce when tutorial-highlighted
              final double bounceVal =
                  widget.isTutorialHighlighted ? _bounceAnimation.value : 0.0;
              final double scale = 1.0 +
                  (math.sin(progress * math.pi) * 0.07) +
                  (bounceVal * 0.06);
              final double bounceDy = -bounceVal * 3.5;

              Widget face = _buildCircleFace(showBackReels: showBackReels);
              if (showBackReels) {
                // Counter-rotate back face so icon & badge are never mirrored
                face = Transform(
                  alignment: Alignment.center,
                  transform: Matrix4.rotationY(math.pi),
                  child: face,
                );
              }

              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Transform.translate(
                    offset: Offset(0, bounceDy),
                    child: Transform(
                      alignment: Alignment.center,
                      transform: Matrix4.identity()
                        ..setEntry(3, 2, 0.0018)
                        ..multiply(Matrix4.diagonal3Values(scale, scale, 1.0))
                        ..rotateY(angle),
                      child: face,
                    ),
                  ),
                  const SizedBox(height: 6),
                  SizedBox(
                    width: 75,
                    child: Text(
                      showBackReels ? 'Reels' : 'My Wallet',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: showBackReels
                            ? const Color(0xFFE9610B)
                            : const Color(0xFF2E1065),
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
