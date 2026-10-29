import 'package:flutter/material.dart';

class CropGridPainter extends CustomPainter {
  final double opacity;
  final Color gridColor;

  const CropGridPainter({
    this.opacity = 1.0,
    this.gridColor = const Color(0xFF1E293B),
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (opacity <= 0.01) return;

    final shadowPaint = Paint()
      ..color = Colors.black.withOpacity(0.35 * opacity)
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke;

    final linePaint = Paint()
      ..color = gridColor.withOpacity(0.85 * opacity)
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke;

    final whiteAccentPaint = Paint()
      ..color = Colors.white.withOpacity(0.4 * opacity)
      ..strokeWidth = 0.8
      ..style = PaintingStyle.stroke;

    final rect = Rect.fromLTWH(0, 0, size.width, size.height);

    // Draw outer boundary
    canvas.drawRect(rect, shadowPaint);
    canvas.drawRect(rect, linePaint);
    canvas.drawRect(rect, whiteAccentPaint);

    final double oneThirdW = size.width / 3.0;
    final double twoThirdW = (size.width * 2.0) / 3.0;
    final double oneThirdH = size.height / 3.0;
    final double twoThirdH = (size.height * 2.0) / 3.0;

    void drawGridLine(Offset p1, Offset p2) {
      canvas.drawLine(p1, p2, shadowPaint);
      canvas.drawLine(p1, p2, linePaint);
      canvas.drawLine(p1, p2, whiteAccentPaint);
    }

    // Two vertical 3x3 lines
    drawGridLine(Offset(oneThirdW, 0), Offset(oneThirdW, size.height));
    drawGridLine(Offset(twoThirdW, 0), Offset(twoThirdW, size.height));

    // Two horizontal 3x3 lines
    drawGridLine(Offset(0, oneThirdH), Offset(size.width, oneThirdH));
    drawGridLine(Offset(0, twoThirdH), Offset(size.width, twoThirdH));
  }

  @override
  bool shouldRepaint(covariant CropGridPainter oldDelegate) {
    return oldDelegate.opacity != opacity || oldDelegate.gridColor != gridColor;
  }
}
