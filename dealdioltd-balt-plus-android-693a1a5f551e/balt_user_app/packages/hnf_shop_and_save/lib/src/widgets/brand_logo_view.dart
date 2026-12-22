import 'package:flutter/material.dart';

/// Clean, crisp brand wordmark renderer for featured UK national brands, plus a
/// tasteful monogram/wordmark fallback for the 300+ imported Tillo GBP brands.
///
/// Replace with verified official SVG/PNG brand assets supplied under Tillo
/// brand permissions before production release.
class HnfBrandLogoView extends StatelessWidget {
  const HnfBrandLogoView({
    super.key,
    required this.name,
    this.logoKey,
    this.imageUrl,
    this.scale = 1.0,
    this.maxWidth = 104,
  });

  final String name;
  final String? logoKey;
  final String? imageUrl;
  final double scale;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final url = imageUrl?.trim();
    if (url != null && url.isNotEmpty) {
      return ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: maxWidth * scale,
          maxHeight: 54 * scale,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8 * scale.clamp(0.8, 1.4)),
          child: Image.network(
            url,
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) => FittedBox(
              fit: BoxFit.scaleDown,
              child: _buildMark(),
            ),
          ),
        ),
      );
    }
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth * scale),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: _buildMark(),
      ),
    );
  }

  Widget _buildMark() {
    switch (logoKey?.toLowerCase()) {
      case 'tesco':
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'TESCO',
              style: TextStyle(
                color: const Color(0xFFEE1C2E),
                fontSize: 22 * scale,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.4,
                height: 0.95,
              ),
            ),
            SizedBox(height: 3 * scale),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: List.generate(
                5,
                (_) => Container(
                  width: 11 * scale,
                  height: 3.2 * scale,
                  margin: EdgeInsets.symmetric(horizontal: 1.5 * scale),
                  decoration: BoxDecoration(
                    color: const Color(0xFF00539F),
                    borderRadius: BorderRadius.circular(1),
                  ),
                ),
              ),
            ),
          ],
        );

      case 'sainsburys':
        return Text(
          "Sainsbury's",
          style: TextStyle(
            color: const Color(0xFFF06C00),
            fontSize: 20 * scale,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.6,
          ),
        );

      case 'costa':
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'COSTA',
              style: TextStyle(
                color: const Color(0xFF6D1F37),
                fontSize: 22 * scale,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.6,
                height: 0.95,
              ),
            ),
            SizedBox(height: 2 * scale),
            Text(
              'C O F F E E',
              style: TextStyle(
                color: const Color(0xFF6D1F37),
                fontSize: 8.5 * scale,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.4,
              ),
            ),
          ],
        );

      case 'nike':
        return CustomPaint(
          size: Size(70 * scale, 26 * scale),
          painter: _NikeSwooshPainter(),
        );

      case 'adidas':
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CustomPaint(
              size: Size(36 * scale, 22 * scale),
              painter: _AdidasBarsPainter(),
            ),
            SizedBox(height: 2 * scale),
            Text(
              'adidas',
              style: TextStyle(
                color: const Color(0xFF111111),
                fontSize: 17 * scale,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.5,
                height: 0.95,
              ),
            ),
          ],
        );

      case 'argos':
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Argos',
              style: TextStyle(
                color: const Color(0xFFD42114),
                fontSize: 22 * scale,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.4,
                height: 0.95,
              ),
            ),
            CustomPaint(
              size: Size(52 * scale, 8 * scale),
              painter: _SmileArcPainter(const Color(0xFFD42114)),
            ),
          ],
        );

      case 'uber':
        return Text(
          'Uber',
          style: TextStyle(
            color: const Color(0xFF111111),
            fontSize: 24 * scale,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.8,
          ),
        );

      case 'amazon':
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'amazon',
              style: TextStyle(
                color: const Color(0xFF111827),
                fontSize: 21 * scale,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.7,
                height: 0.95,
              ),
            ),
            CustomPaint(
              size: Size(48 * scale, 8 * scale),
              painter: _SmileArcPainter(const Color(0xFFFF9900)),
            ),
          ],
        );

      default:
        final palette = const [
          Color(0xFF0F4C81),
          Color(0xFF6D28D9),
          Color(0xFF0F766E),
          Color(0xFFB45309),
          Color(0xFFBE123C),
          Color(0xFF1D4ED8),
          Color(0xFF1F2937),
          Color(0xFF047857),
        ];
        final color = palette[name.hashCode.abs() % palette.length];
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(
            name.length > 16 ? name.split(' - ').first : name,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: color,
              fontSize: (name.length > 12 ? 14.5 : 17.5) * scale,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.3,
              height: 1.08,
            ),
          ),
        );
    }
  }
}

class _NikeSwooshPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final path = Path()
      ..moveTo(w * 0.24, h * 0.08)
      ..cubicTo(w * 0.02, h * 0.56, w * 0.02, h * 0.98, w * 0.26, h * 0.92)
      ..cubicTo(w * 0.42, h * 0.88, w * 0.72, h * 0.56, w * 0.98, h * 0.26)
      ..cubicTo(w * 0.66, h * 0.52, w * 0.36, h * 0.68, w * 0.25, h * 0.60)
      ..cubicTo(w * 0.16, h * 0.52, w * 0.18, h * 0.28, w * 0.24, h * 0.08)
      ..close();
    canvas.drawPath(path, Paint()..color = const Color(0xFF111111));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _AdidasBarsPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = const Color(0xFF111111);
    final w = size.width;
    final h = size.height;
    void drawBar(double x, double topY) {
      final path = Path()
        ..moveTo(x, h)
        ..lineTo(x - (h - topY) * 0.42, topY)
        ..lineTo(x - (h - topY) * 0.42 + w * 0.19, topY - h * 0.10)
        ..lineTo(x + w * 0.21, h)
        ..close();
      canvas.drawPath(path, paint);
    }

    drawBar(w * 0.20, h * 0.62);
    drawBar(w * 0.48, h * 0.38);
    drawBar(w * 0.76, h * 0.12);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _SmileArcPainter extends CustomPainter {
  const _SmileArcPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round;
    final path = Path()
      ..moveTo(size.width * 0.08, size.height * 0.15)
      ..quadraticBezierTo(
        size.width * 0.5,
        size.height * 1.1,
        size.width * 0.92,
        size.height * 0.2,
      );
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _SmileArcPainter oldDelegate) =>
      oldDelegate.color != color;
}
