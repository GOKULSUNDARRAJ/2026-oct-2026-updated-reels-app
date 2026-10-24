import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'waveform_cache_manager.dart';
import 'crop_perf_logger.dart';

/// Reusable Instagram/TikTok style Audio Waveform Selector.
/// Features a seekbar-style selection window matching reference UI:
/// - Immediate first-frame rendering with deterministic placeholder amplitudes (never blank).
/// - Asynchronous real waveform loading and in-memory caching.
/// - Vibrant Instagram gradient border (Yellow -> Orange -> Pink -> Purple).
/// - Left trim handle notch indicator.
/// - Active played portion: vibrant gradient background with bright white bars.
/// - Unplayed portion: clean white background with gray bars.
/// - Outside selection window: dim gray bars on black background.
/// - Full [CropPerf] lifecycle instrumentation.
class WaveformSelector extends StatefulWidget {
  /// Optional audio URL to load/extract real waveform asynchronously.
  final String? audioUrl;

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
    this.audioUrl,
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
  CropPerfSession? _session;
  String? _loadedUrl;

  @override
  void initState() {
    super.initState();
    _session = CropPerf.current;
    _session?.log('waveform_selector_initState', details: {
      'url': CropPerf.sanitizeUrl(widget.audioUrl ?? ''),
      'hasInitialCustomData': widget.waveformData != null && widget.waveformData!.isNotEmpty,
    });

    _initWaveformData();
    _loadAsyncWaveform();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _session?.onFirstFrame();
      final bool hasBars = _waveformAmplitudes.isNotEmpty;
      _session?.log('placeholder_waveform_rendered', details: {
        'barsCount': _waveformAmplitudes.length,
        'hasBars': hasBars,
      });
      if (!hasBars) {
        _session?.log('placeholder_missing_on_first_frame', isWarning: true);
      }
    });
  }

  @override
  void didUpdateWidget(covariant WaveformSelector oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.waveformData != oldWidget.waveformData || widget.audioUrl != oldWidget.audioUrl) {
      _session?.log('waveform_selector_widget_updated', details: {
        'oldUrl': CropPerf.sanitizeUrl(oldWidget.audioUrl ?? ''),
        'newUrl': CropPerf.sanitizeUrl(widget.audioUrl ?? ''),
      });
      _initWaveformData();
      _loadAsyncWaveform();
    }
  }

  void _initWaveformData() {
    final sw = Stopwatch()..start();
    _loadedUrl = widget.audioUrl;

    if (widget.waveformData != null && widget.waveformData!.isNotEmpty) {
      _waveformAmplitudes = widget.waveformData!;
      _session?.log('waveform_using_provided_data', details: {
        'count': _waveformAmplitudes.length,
        'durationMs': sw.elapsedMilliseconds,
      });
    } else {
      // 0ms synchronous check in memory cache
      final cached = widget.audioUrl != null ? WaveformCacheManager.getCached(widget.audioUrl!) : null;
      if (cached != null && cached.isNotEmpty) {
        _waveformAmplitudes = cached;
        _session?.log('waveform_initialized_from_memory_cache', details: {
          'count': cached.length,
          'durationMs': sw.elapsedMilliseconds,
        });
        _session?.onWaveformReady('cache');
      } else {
        // Instant deterministic placeholder amplitude bars rendered immediately on frame 1
        _waveformAmplitudes = WaveformCacheManager.generateDeterministicAmplitudes(
          widget.audioUrl ?? 'audio_waveform_track',
          count: 140,
        );
        _session?.log('waveform_initialized_from_deterministic_placeholder', details: {
          'count': _waveformAmplitudes.length,
          'durationMs': sw.elapsedMilliseconds,
        });
      }
    }
  }

  void _loadAsyncWaveform() async {
    final url = widget.audioUrl;
    if (url == null || url.isEmpty || (widget.waveformData != null && widget.waveformData!.isNotEmpty)) {
      return;
    }

    final asyncSw = Stopwatch()..start();
    _session?.log('async_waveform_load_initiated', details: {
      'url': CropPerf.sanitizeUrl(url),
    });

    try {
      final realBars = await WaveformCacheManager.getOrExtractWaveformData(url);
      
      // Guard against disposed widget
      if (!mounted) {
        _session?.log('async_waveform_discarded_widget_disposed', details: {
          'url': CropPerf.sanitizeUrl(url),
        }, isWarning: true);
        return;
      }

      // Guard against stale requests if the user picked a different song
      if (url != _loadedUrl) {
        _session?.log('async_waveform_discarded_stale_url', details: {
          'staleUrl': CropPerf.sanitizeUrl(url),
          'currentUrl': CropPerf.sanitizeUrl(_loadedUrl ?? ''),
        }, isWarning: true);
        return;
      }

      if (realBars.isNotEmpty) {
        setState(() {
          _waveformAmplitudes = realBars;
        });
        _session?.onWaveformReady('isolate_extraction');
        _session?.log('async_waveform_updated_in_place', details: {
          'barsCount': realBars.length,
          'totalAsyncDurationMs': asyncSw.elapsedMilliseconds,
        });
      }
    } catch (e, stack) {
      _session?.log('async_waveform_error', details: {
        'error': e.toString(),
        'stack': stack.toString().split('\n').take(2).join(' '),
      }, isWarning: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    _session?.onBuild('WaveformSelector');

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
              _session?.log('trim_drag_start', details: {'startFraction': widget.selectedStart});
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
              _session?.log('trim_drag_end', details: {'finalFraction': progress});
              widget.onSelectionEnd?.call(progress);
            },
            child: CustomPaint(
              size: Size(screenWidth, widget.waveformHeight),
              painter: _SeekbarWaveformPainter(
                amplitudes: _waveformAmplitudes,
                barWidth: widget.barWidth,
                barSpacing: widget.barSpacing,
                borderRadius: widget.borderRadius,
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

  @override
  void dispose() {
    _session?.log('waveform_selector_dispose');
    super.dispose();
  }
}

class _SeekbarWaveformPainter extends CustomPainter {
  final List<double> amplitudes;
  final double barWidth;
  final double barSpacing;
  final double borderRadius;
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
    required this.borderRadius,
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
    final RRect selectionRRect = RRect.fromRectAndRadius(selectionRect, Radius.circular(borderRadius));

    // ── 1. Draw Selection Window Surface (White background with played Instagram gradient) ──
    canvas.save();
    canvas.clipRRect(selectionRRect);

    // Unplayed portion background: crisp pure white
    final Paint whiteBackgroundPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;
    canvas.drawRect(selectionRect, whiteBackgroundPaint);

    // Played portion: Instagram gradient (Yellow -> Orange -> Pink -> Magenta)
    final double playedWidth = selectionWidth * playbackProgress.clamp(0.0, 1.0);
    final double playheadX = selectionLeft + playedWidth;

    if (playedWidth > 0) {
      final Paint gradientPaint = Paint()
        ..shader = const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [
            Color(0xFFFFB000), // Yellow
            Color(0xFFFF5200), // Orange
            Color(0xFFFF007A), // Pink
            Color(0xFFE5008F), // Magenta
          ],
          stops: [0.0, 0.35, 0.70, 1.0],
        ).createShader(selectionRect)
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
    }
    canvas.restore();

    // ── 2. Draw Vibrant Instagram Gradient Border (Yellow -> Orange -> Pink -> Purple) ──
    final Paint borderPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: [
          Color(0xFFFFB000), // Yellow on the left
          Color(0xFFFF5200), // Orange
          Color(0xFFFF007A), // Pink / Magenta
          Color(0xFF9C27B0), // Purple on the right
        ],
        stops: [0.0, 0.35, 0.70, 1.0],
      ).createShader(selectionRect)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5;
    canvas.drawRRect(selectionRRect, borderPaint);

    // ── 3. Draw Left Trim Handle Notch Indicator with Gradient Glow ──
    final double handleWidth = 4.0;
    final double handleHeight = 16.0;
    final Rect handleRect = Rect.fromCenter(
      center: Offset(selectionLeft, size.height / 2),
      width: handleWidth,
      height: handleHeight,
    );
    final Paint handlePaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFFFF007A), Color(0xFF9C27B0)],
      ).createShader(handleRect)
      ..style = PaintingStyle.fill;
    canvas.drawRRect(RRect.fromRectAndRadius(handleRect, const Radius.circular(2.0)), handlePaint);

    // ── 4. Draw All Continuous Waveform Bars ──
    final Paint playedBarPaint = Paint()
      ..color = Colors.white // Bright white inside played gradient portion
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    final Paint unplayedBarPaint = Paint()
      ..color = const Color(0xFFB0B0B0) // Light/Medium gray inside unplayed white portion
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    final Paint outsideDimPaint = Paint()
      ..color = const Color(0x66888888) // Dim gray outside selection window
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
        oldDelegate.barSpacing != barSpacing ||
        oldDelegate.borderRadius != borderRadius;
  }
}
