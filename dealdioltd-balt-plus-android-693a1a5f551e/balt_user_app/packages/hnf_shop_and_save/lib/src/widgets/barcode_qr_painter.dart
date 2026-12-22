import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

/// Deterministic illustrative 1D barcode painter for national gift card codes.
class HnfDemoBarcode extends StatelessWidget {
  const HnfDemoBarcode({super.key, required this.seed, this.height = 68});

  final String seed;
  final double height;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: height,
      child: CustomPaint(painter: _BarcodePainter(seed)),
    );
  }
}

class _BarcodePainter extends CustomPainter {
  const _BarcodePainter(this.seed);
  final String seed;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = const Color(0xFF111827);
    final weights = <int>[2, 1, 2];
    var h = 2166136261;
    for (final unit in seed.codeUnits) {
      h ^= unit;
      h = (h * 16777619) & 0x7fffffff;
    }
    for (var i = 0; i < 42; i++) {
      h = (h * 1103515245 + 12345) & 0x7fffffff;
      weights.add((h % 3) + 1);
    }
    weights.addAll([2, 1, 2]);
    final total = weights.fold<int>(0, (a, b) => a + b);
    final unitW = size.width / total;
    var x = 0.0;
    for (var i = 0; i < weights.length; i++) {
      final w = weights[i] * unitW;
      if (i.isEven) {
        canvas.drawRect(Rect.fromLTWH(x, 0, w, size.height), paint);
      }
      x += w;
    }
  }

  @override
  bool shouldRepaint(covariant _BarcodePainter oldDelegate) =>
      oldDelegate.seed != seed;
}

/// Real scannable ISO/IEC 18004 QR code (rendered with `qr_flutter`) used to
/// display short-lived signed `RDM.` redemption tokens for Merchant Connect / DigiPOS.
class HnfDemoQrCode extends StatelessWidget {
  const HnfDemoQrCode({super.key, required this.seed, this.size = 188});

  final String seed;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size + 24,
      height: size + 24,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      child: QrImageView(
        data: seed,
        version: QrVersions.auto,
        size: size,
        backgroundColor: Colors.white,
        eyeStyle: const QrEyeStyle(
          eyeShape: QrEyeShape.square,
          color: Color(0xFF111827),
        ),
        dataModuleStyle: const QrDataModuleStyle(
          dataModuleShape: QrDataModuleShape.square,
          color: Color(0xFF111827),
        ),
      ),
    );
  }
}
