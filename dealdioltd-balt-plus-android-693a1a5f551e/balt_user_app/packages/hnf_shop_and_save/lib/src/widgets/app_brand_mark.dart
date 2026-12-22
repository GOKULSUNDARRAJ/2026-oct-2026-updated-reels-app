import 'package:flutter/material.dart';

import '../theme/hnf_rewards_theme.dart';

/// Custom shopping-bag mark with an embedded play/app glyph — mirrors the
/// Saalai TV Shop & Save logo badge and the active Rewards nav tab icon.
class HnfRewardBagMark extends StatelessWidget {
  const HnfRewardBagMark({
    super.key,
    this.size = 38,
    this.color,
    this.glyph = Icons.play_arrow_rounded,
    this.glyphColor = Colors.white,
    this.outlined = false,
  });

  final double size;
  final Color? color;
  final IconData glyph;
  final Color glyphColor;
  final bool outlined;

  @override
  Widget build(BuildContext context) {
    final c = HnfRewardsColors.of(context);
    final fill = color ?? c.primary;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: Size.square(size),
            painter: _BagSilhouettePainter(color: fill, outlined: outlined),
          ),
          Padding(
            padding: EdgeInsets.only(top: size * 0.22),
            child: Icon(
              glyph,
              size: size * (glyph == Icons.play_arrow_rounded ? 0.44 : 0.34),
              color: outlined ? fill : glyphColor,
            ),
          ),
        ],
      ),
    );
  }
}

class _BagSilhouettePainter extends CustomPainter {
  const _BagSilhouettePainter({required this.color, required this.outlined});

  final Color color;
  final bool outlined;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final handlePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = (w * 0.085).clamp(1.6, 4.0)
      ..strokeCap = StrokeCap.round;

    final handleRect = Rect.fromLTWH(w * 0.31, h * 0.06, w * 0.38, h * 0.36);
    canvas.drawArc(handleRect, 3.14159, 3.14159, false, handlePaint);

    final bodyPath = Path()
      ..moveTo(w * 0.16, h * 0.26)
      ..lineTo(w * 0.84, h * 0.26)
      ..quadraticBezierTo(w * 0.90, h * 0.26, w * 0.91, h * 0.33)
      ..lineTo(w * 0.95, h * 0.84)
      ..quadraticBezierTo(w * 0.96, h * 0.94, w * 0.85, h * 0.94)
      ..lineTo(w * 0.15, h * 0.94)
      ..quadraticBezierTo(w * 0.04, h * 0.94, w * 0.05, h * 0.84)
      ..lineTo(w * 0.09, h * 0.33)
      ..quadraticBezierTo(w * 0.10, h * 0.26, w * 0.16, h * 0.26)
      ..close();

    if (outlined) {
      canvas.drawPath(
        bodyPath,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = (w * 0.075).clamp(1.5, 3.2),
      );
    } else {
      canvas.drawPath(bodyPath, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(covariant _BagSilhouettePainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.outlined != outlined;
}

/// Circular soft-grey header icon button with optional red notification counter.
class HnfHeaderIconButton extends StatelessWidget {
  const HnfHeaderIconButton({
    super.key,
    required this.icon,
    required this.onTap,
    required this.tooltip,
    this.badgeCount = 0,
    this.size = 38,
  });

  final IconData icon;
  final VoidCallback onTap;
  final String tooltip;
  final int badgeCount;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = HnfRewardsColors.of(context);
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: badgeCount > 0 ? '$tooltip ($badgeCount)' : tooltip,
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: size + 4,
            height: size + 4,
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                Container(
                  width: size,
                  height: size,
                  decoration: BoxDecoration(
                    color: c.surfaceMuted,
                    shape: BoxShape.circle,
                    border: Border.all(color: c.border),
                  ),
                  child: Icon(icon, size: 20, color: c.ink),
                ),
                if (badgeCount > 0)
                  Positioned(
                    right: 0,
                    top: 0,
                    child: Container(
                      constraints: const BoxConstraints(
                        minWidth: 17,
                        minHeight: 17,
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: c.primary,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 1.5),
                      ),
                      child: Text(
                        badgeCount > 99 ? '99+' : '$badgeCount',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                          height: 1.0,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
