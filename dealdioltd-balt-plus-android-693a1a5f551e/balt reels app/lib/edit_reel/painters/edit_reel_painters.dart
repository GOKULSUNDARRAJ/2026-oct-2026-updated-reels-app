import 'package:flutter/material.dart';

class VoiceoverProgressPainter extends CustomPainter {
  final double progress;
  final Color trackColor;
  final Color progressColor;
  final double strokeWidth;

  VoiceoverProgressPainter({
    required this.progress,
    this.trackColor = Colors.white24,
    this.progressColor = const Color(0xFFE000C9),
    this.strokeWidth = 6.0,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width - strokeWidth) / 2;

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    canvas.drawCircle(center, radius, trackPaint);

    if (progress > 0.0) {
      final progressPaint = Paint()
        ..color = progressColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round;

      final sweepAngle = 2 * 3.141592653589793 * progress;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -3.141592653589793 / 2,
        sweepAngle,
        false,
        progressPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant VoiceoverProgressPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.progressColor != progressColor ||
        oldDelegate.trackColor != trackColor;
  }
}

class InstagramSliderTrackPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withOpacity(0.38)
      ..style = PaintingStyle.fill;

    final path = Path();
    const double topWidth = 14.0;
    const double bottomWidth = 5.0;
    final double centerX = size.width / 2;

    path.moveTo(centerX - topWidth / 2, 8);
    path.lineTo(centerX + topWidth / 2, 8);
    path.lineTo(centerX + bottomWidth / 2, size.height - 8);
    path.lineTo(centerX - bottomWidth / 2, size.height - 8);
    path.close();

    canvas.drawPath(path, paint);

    // Draw rounded end caps
    canvas.drawCircle(Offset(centerX, 8), topWidth / 2, paint);
    canvas.drawCircle(Offset(centerX, size.height - 8), bottomWidth / 2, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

typedef _InstagramSliderTrackPainter = InstagramSliderTrackPainter;

class ZoomRingsPainter extends CustomPainter {
  const ZoomRingsPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final maxR = (size.width / 2) - 3;

    final rings = [
      (0.35, const Color(0xFF00E5FF), 2.2),
      (0.60, const Color(0xFF2979FF), 2.0),
      (0.82, const Color(0xFF9C27B0), 2.0),
      (1.00, const Color(0xFFE040FB), 1.8),
    ];

    for (final ring in rings) {
      final p = Paint()
        ..color = ring.$2
        ..style = PaintingStyle.stroke
        ..strokeWidth = ring.$3;
      canvas.drawCircle(center, maxR * ring.$1, p);
    }

    final centerPaint = Paint()
      ..color = const Color(0xFF80D8FF)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, maxR * 0.18, centerPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class WarpStreaksPainter extends CustomPainter {
  const WarpStreaksPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final lines = [
      (0.18, 0.16, 0.72, 1.4, 0.5),
      (0.32, 0.10, 0.88, 1.8, 0.8),
      // Middle line 0.50 left clear for bold arrow icon
      (0.68, 0.10, 0.88, 1.8, 0.8),
      (0.82, 0.16, 0.72, 1.4, 0.5),
    ];

    for (final l in lines) {
      paint
        ..color = Colors.white.withOpacity(l.$5)
        ..strokeWidth = l.$4;
      canvas.drawLine(
        Offset(size.width * l.$2, size.height * l.$1),
        Offset(size.width * l.$3, size.height * l.$1),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class GlitchIconPainter extends CustomPainter {
  const GlitchIconPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..style = PaintingStyle.fill;

    // Cyan displacement slice
    paint.color = const Color(0xFF00F0FF).withOpacity(0.85);
    canvas.drawRect(
      Rect.fromLTWH(size.width * 0.15, size.height * 0.32, size.width * 0.65, size.height * 0.16),
      paint,
    );

    // Magenta displacement slice
    paint.color = const Color(0xFFFF007F).withOpacity(0.85);
    canvas.drawRect(
      Rect.fromLTWH(size.width * 0.22, size.height * 0.54, size.width * 0.62, size.height * 0.16),
      paint,
    );

    // White core notch
    paint.color = Colors.white.withOpacity(0.9);
    canvas.drawRect(
      Rect.fromLTWH(size.width * 0.35, size.height * 0.44, size.width * 0.35, size.height * 0.12),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class FlareStarPainter extends CustomPainter {
  const FlareStarPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final maxR = size.width / 2;

    // Soft radial glow behind star
    final glowPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          Colors.white,
          const Color(0xFF00E5FF).withOpacity(0.85),
          const Color(0xFF7C4DFF).withOpacity(0.0),
        ],
        stops: const [0.0, 0.45, 1.0],
      ).createShader(Rect.fromCircle(center: center, radius: maxR * 0.75));
    canvas.drawCircle(center, maxR * 0.75, glowPaint);

    // 4-point diamond star
    final starPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;

    final path = Path();
    final double rayLength = maxR * 0.58;

    path.moveTo(center.dx, center.dy - rayLength);
    path.quadraticBezierTo(center.dx, center.dy, center.dx + rayLength, center.dy);
    path.quadraticBezierTo(center.dx, center.dy, center.dx, center.dy + rayLength);
    path.quadraticBezierTo(center.dx, center.dy, center.dx - rayLength, center.dy);
    path.quadraticBezierTo(center.dx, center.dy, center.dx, center.dy - rayLength);
    canvas.drawPath(path, starPaint);

    // Center core dot
    final corePaint = Paint()..color = Colors.white;
    canvas.drawCircle(center, maxR * 0.09, corePaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class SpinVortexPainter extends CustomPainter {
  const SpinVortexPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final maxR = (size.width / 2) - 2;

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final arcs = [
      (0.42, const Color(0xFF00E5FF), 1.8, 0.4, 2.5),
      (0.68, const Color(0xFF38EF7D), 2.0, 1.8, 3.2),
      (0.90, const Color(0xFF7C4DFF), 2.2, 3.5, 4.0),
    ];

    for (final arc in arcs) {
      paint
        ..color = arc.$2.withOpacity(0.65)
        ..strokeWidth = arc.$3;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: maxR * arc.$1),
        arc.$4,
        arc.$5,
        false,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

