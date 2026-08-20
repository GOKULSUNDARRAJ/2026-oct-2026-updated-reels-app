import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Reusable Instagram/TikTok style Audio Waveform Selector.
/// Features a seekbar-style selection window:
/// - As audio plays, the colorful gradient (Yellow -> Orange -> Pink) fills from left to right.
/// - Played portion: gradient background with bright white bars.
/// - Unplayed portion: white background with gray bars.
/// - Outside selection box: dim gray bars.
class WaveformSelector extends StatefulWidget {
  /// Optional list of normalized amplitude values between 0.0 and 1.0.
  final List<double>? waveformData;

  /// Selected start position as a normalized fraction between 0.0 and 1.0.
  final double selectedStart;

  /// Playback progress inside the selected clip [0.0 - 1.0].
  final double playbackProgress;

  /// Width of the fixed selection box in logical pixels (default: 170.0).
  final double selectedWidth;

  /// Height of the fixed selection box in logical pixels (default: 58.0).
  final double selectedHeight;

  /// Total height of the waveform container (default: 65.0).
  final double waveformHeight;

  /// Width of each vertical waveform bar (default: 3.0).
  final double barWidth;

  /// Spacing between adjacent bars (default: 4.0).
  final double barSpacing;

  /// Corner radius of the gradient selection box (default: 10.0).
  final double borderRadius;

  /// Background color behind the waveform.
  final Color backgroundColor;

  /// Callback continuously invoked when the waveform is scrolled.
  /// Returns the updated normalized start fraction [0.0, 1.0].
  final ValueChanged<double> onSelectionChanged;

  /// Optional callback invoked when the user finishes scrolling.
  final ValueChanged<double>? onSelectionEnd;

  const WaveformSelector({
    super.key,
    this.waveformData,
    required this.selectedStart,
    this.playbackProgress = 0.0,
    this.selectedWidth = 170.0,
    this.selectedHeight = 58.0,
    this.waveformHeight = 65.0,
    this.barWidth = 3.0,
    this.barSpacing = 4.0,
    this.borderRadius = 10.0,
    this.backgroundColor = Colors.transparent,
    required this.onSelectionChanged,
    this.onSelectionEnd,
  });

  @override
  State<WaveformSelector> createState() => _WaveformSelectorState();
}

class _WaveformSelectorState extends State<WaveformSelector> {
  late List<double> _waveformAmplitudes;
  double _scrollOffset = 0.0;
  bool _isDragging = false;

  @override
  void initState() {
    super.initState();
    _initWaveformData();
  }

  @override
  void didUpdateWidget(covariant WaveformSelector oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.waveformData != oldWidget.waveformData) {
      _initWaveformData();
    }
  }

  void _initWaveformData() {
    if (widget.waveformData != null && widget.waveformData!.isNotEmpty) {
      _waveformAmplitudes = widget.waveformData!;
    } else {
      final List<double> generated = [];
      const int count = 120;
      for (int i = 0; i < count; i++) {
        final double t = i / count;
        final double wave1 = math.sin(t * math.pi * 8);
        final double wave2 = math.sin(t * math.pi * 18 + 0.5) * 0.5;
        final double wave3 = math.cos(t * math.pi * 32) * 0.25;
        final double noise = ((((i * 13 + 7) % 19) / 19.0) - 0.5) * 0.35;
        final double raw = (wave1.abs() * 0.45 + wave2.abs() * 0.3 + wave3.abs() * 0.15 + noise.abs());
        generated.add(raw.clamp(0.15, 1.0));
      }
      _waveformAmplitudes = generated;
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final double screenWidth = constraints.maxWidth;
        final double windowWidth = widget.selectedWidth;
        final double windowHeight = widget.selectedHeight;
        final double selectionLeft = (screenWidth - windowWidth) / 2;
        final double selectionRight = selectionLeft + windowWidth;

        // Waveform track width spans multiple screen widths
        final double trackWidth = math.max(screenWidth * 2.5, windowWidth * 3.0);
        final double maxScrollOffset = math.max(0.0, trackWidth - windowWidth);

        if (!_isDragging && maxScrollOffset > 0) {
          _scrollOffset = widget.selectedStart.clamp(0.0, 1.0) * maxScrollOffset;
        }

        return Container(
          width: screenWidth,
          height: widget.waveformHeight,
          color: widget.backgroundColor,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragStart: (_) {
              _isDragging = true;
            },
            onHorizontalDragUpdate: (details) {
              if (maxScrollOffset <= 0) return;
              setState(() {
                _scrollOffset = (_scrollOffset - details.delta.dx).clamp(0.0, maxScrollOffset);
                final double progress = (_scrollOffset / maxScrollOffset).clamp(0.0, 1.0);
                widget.onSelectionChanged(progress);
              });
            },
            onHorizontalDragEnd: (_) {
              _isDragging = false;
              final double progress = maxScrollOffset > 0 ? (_scrollOffset / maxScrollOffset).clamp(0.0, 1.0) : 0.0;
              widget.onSelectionEnd?.call(progress);
            },
            child: CustomPaint(
              size: Size(screenWidth, widget.waveformHeight),
              painter: _SeekbarWaveformPainter(
                amplitudes: _waveformAmplitudes,
                barWidth: widget.barWidth,
                barSpacing: widget.barSpacing,
                trackWidth: trackWidth,
                scrollOffset: _scrollOffset,
                selectionLeft: selectionLeft,
                selectionRight: selectionRight,
                selectionWidth: windowWidth,
                selectionHeight: windowHeight,
                playbackProgress: widget.playbackProgress,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _SeekbarWaveformPainter extends CustomPainter {
  final List<double> amplitudes;
  final double barWidth;
  final double barSpacing;
  final double trackWidth;
  final double scrollOffset;
  final double selectionLeft;
  final double selectionRight;
  final double selectionWidth;
  final double selectionHeight;
  final double playbackProgress;

  _SeekbarWaveformPainter({
    required this.amplitudes,
    required this.barWidth,
    required this.barSpacing,
    required this.trackWidth,
    required this.scrollOffset,
    required this.selectionLeft,
    required this.selectionRight,
    required this.selectionWidth,
    required this.selectionHeight,
    required this.playbackProgress,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (amplitudes.isEmpty) return;

    final Rect selectionRect = Rect.fromLTWH(
      selectionLeft,
      (size.height - selectionHeight) / 2,
      selectionWidth,
      selectionHeight,
    );
    final RRect selectionRRect = RRect.fromRectAndRadius(selectionRect, const Radius.circular(10.0));

    // ── 1. Draw Selection Window White Background ──
    final Paint whiteBackgroundPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;
    canvas.drawRRect(selectionRRect, whiteBackgroundPaint);

    // ── 2. Draw Played Portion Gradient (Left to Current Playhead Progress) ──
    final double playedWidth = selectionWidth * playbackProgress.clamp(0.0, 1.0);
    final double playheadX = selectionLeft + playedWidth;

    if (playedWidth > 0) {
      canvas.save();
      canvas.clipRRect(selectionRRect);

      final Rect gradientRect = Rect.fromLTWH(
        selectionLeft,
        (size.height - selectionHeight) / 2,
        selectionWidth,
        selectionHeight,
      );

      final Paint gradientPaint = Paint()
        ..shader = const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [
            Color(0xFFFFB000), // #FFB000 Yellow
            Color(0xFFFF7200), // #FF7200 Orange
            Color(0xFFFF006A), // #FF006A Pink
            Color(0xFFE5008F), // #E5008F Magenta
          ],
          stops: [0.0, 0.35, 0.70, 1.0],
        ).createShader(gradientRect)
        ..style = PaintingStyle.fill;

      canvas.drawRect(
        Rect.fromLTWH(
          selectionLeft,
          (size.height - selectionHeight) / 2,
          playedWidth,
          selectionHeight,
        ),
        gradientPaint,
      );

      canvas.restore();
    }

    // ── 3. Draw Crisp White Outer Border of Selection Window ──
    final Paint borderPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5;
    canvas.drawRRect(selectionRRect, borderPaint);

    // ── 4. Draw All Continuous Waveform Bars ──
    final Paint playedBarPaint = Paint()
      ..color = Colors.white // Bright white inside played gradient portion
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    final Paint unplayedBarPaint = Paint()
      ..color = const Color(0xFFC7C7CC) // Medium gray inside unplayed white portion
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    final Paint outsideDimPaint = Paint()
      ..color = const Color(0x66777777) // Dim gray outside selection box
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    final double step = barWidth + barSpacing;
    final int count = (trackWidth / step).floor();
    final double actualStep = count > 1 ? (trackWidth - barWidth) / (count - 1) : step;

    final double maxBarHeight = size.height * 0.72;
    final double minBarHeight = 8.0;

    for (int i = 0; i < count; i++) {
      final double screenX = selectionLeft + (i * actualStep) - scrollOffset;

      if (screenX + barWidth < -20 || screenX > size.width + 20) continue;

      final double normalized = amplitudes[i % amplitudes.length].clamp(0.0, 1.0);
      final double barHeight = minBarHeight + (normalized * (maxBarHeight - minBarHeight));
      final double y = (size.height - barHeight) / 2;

      final Rect barRect = Rect.fromLTWH(screenX, y, barWidth, barHeight);
      final RRect barRRect = RRect.fromRectAndRadius(barRect, Radius.circular(barWidth / 2));

      final bool isInsideSelection = (screenX + barWidth >= selectionLeft) && (screenX <= selectionRight);

      if (isInsideSelection) {
        final bool isPlayed = (screenX + barWidth / 2) <= playheadX;
        canvas.drawRRect(barRRect, isPlayed ? playedBarPaint : unplayedBarPaint);
      } else {
        canvas.drawRRect(barRRect, outsideDimPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SeekbarWaveformPainter oldDelegate) {
    return oldDelegate.playbackProgress != playbackProgress ||
        oldDelegate.scrollOffset != scrollOffset ||
        oldDelegate.trackWidth != trackWidth ||
        oldDelegate.selectionLeft != selectionLeft ||
        oldDelegate.selectionRight != selectionRight ||
        oldDelegate.selectionWidth != selectionWidth ||
        oldDelegate.selectionHeight != selectionHeight ||
        oldDelegate.amplitudes != amplitudes ||
        oldDelegate.barWidth != barWidth ||
        oldDelegate.barSpacing != barSpacing;
  }
}
