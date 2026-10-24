import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:cached_network_image/cached_network_image.dart';

/// Full-screen Instagram-style Music Selection Screen.
/// The selection box acts as a seekbar window:
/// - As the audio plays, the colorful gradient (Yellow -> Orange -> Pink) fills from left to right.
/// - The played portion displays the gradient with bright white bars.
/// - The unplayed portion displays a white background with gray bars.
/// - The entire selection box has a crisp white rounded border.
/// - The background waveform outside the selection box remains in dim gray.
class MusicSelectionScreen extends StatefulWidget {
  final String songTitle;
  final String subtitle;
  final String? imageUrl;
  final String? audioUrl;
  final double totalDuration;
  final double selectionDuration;
  final double initialStartTime;
  final List<double>? customWaveformData;
  final void Function(double startTime, double duration)? onDone;

  const MusicSelectionScreen({
    super.key,
    this.songTitle = 'En-Jeevan',
    this.subtitle = 'Single Track',
    this.imageUrl,
    this.audioUrl,
    this.totalDuration = 30.0,
    this.selectionDuration = 15.0,
    this.initialStartTime = 0.0,
    this.customWaveformData,
    this.onDone,
  });

  @override
  State<MusicSelectionScreen> createState() => _MusicSelectionScreenState();
}

class _MusicSelectionScreenState extends State<MusicSelectionScreen> with SingleTickerProviderStateMixin {
  late double _selectedStartTime;
  bool _isPlaying = true;
  AudioPlayer? _audioPlayer;
  late List<double> _waveformData;
  late AnimationController _playbackController;

  @override
  void initState() {
    super.initState();
    _selectedStartTime = widget.initialStartTime.clamp(
      0.0,
      math.max(0.0, widget.totalDuration - widget.selectionDuration),
    );

    final durationMs = (widget.selectionDuration * 1000).round();
    _playbackController = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: durationMs > 0 ? durationMs : 15000),
    );

    _playbackController.addStatusListener((status) {
      if (status == AnimationStatus.completed && _isPlaying) {
        _playbackController.forward(from: 0.0);
        if (_audioPlayer != null) {
          _audioPlayer!.seek(Duration(milliseconds: (_selectedStartTime * 1000).round()));
        }
      }
    });

    _initWaveformData();
    _initAudioPlayer();

    if (_isPlaying) {
      _playbackController.forward(from: 0.0);
    }
  }

  void _initWaveformData() {
    if (widget.customWaveformData != null && widget.customWaveformData!.isNotEmpty) {
      _waveformData = widget.customWaveformData!;
    } else {
      // Generate realistic audio waveform amplitudes with organic musical beats
      final List<double> generated = [];
      const int count = 120;
      for (int i = 0; i < count; i++) {
        final double t = i / count;
        final double w1 = math.sin(t * math.pi * 6).abs() * 0.45;
        final double w2 = math.sin(t * math.pi * 14 + 0.4).abs() * 0.35;
        final double w3 = math.cos(t * math.pi * 28).abs() * 0.20;
        final double noise = (((i * 19 + 7) % 23) / 23.0) * 0.35;
        final double val = (w1 + w2 + w3 + noise).clamp(0.15, 1.0);
        generated.add(val);
      }
      _waveformData = generated;
    }
  }

  void _initAudioPlayer() async {
    if (widget.audioUrl != null && widget.audioUrl!.isNotEmpty) {
      try {
        _audioPlayer = AudioPlayer();
        await _audioPlayer!.setSourceUrl(widget.audioUrl!);
        await _audioPlayer!.seek(Duration(milliseconds: (_selectedStartTime * 1000).round()));
        await _audioPlayer!.resume();
        setState(() {
          _isPlaying = true;
        });
        _playbackController.forward(from: 0.0);

        _audioPlayer!.onPositionChanged.listen((position) {
          if (!mounted) return;
          final double currentSec = position.inMilliseconds / 1000.0;
          final double elapsed = currentSec - _selectedStartTime;
          if (elapsed >= 0 && widget.selectionDuration > 0) {
            final double fraction = (elapsed / widget.selectionDuration).clamp(0.0, 1.0);
            _playbackController.value = fraction;
            if (elapsed >= widget.selectionDuration && _isPlaying) {
              _audioPlayer!.seek(Duration(milliseconds: (_selectedStartTime * 1000).round()));
              _playbackController.forward(from: 0.0);
            }
          }
        });

        _audioPlayer!.onPlayerComplete.listen((_) {
          if (mounted && _isPlaying) {
            _audioPlayer!.seek(Duration(milliseconds: (_selectedStartTime * 1000).round()));
            _audioPlayer!.resume();
            _playbackController.forward(from: 0.0);
          }
        });
      } catch (e) {
        debugPrint("Error initializing audio: $e");
      }
    }
  }

  void _togglePlayPause() async {
    if (_audioPlayer != null) {
      if (_isPlaying) {
        await _audioPlayer!.pause();
        _playbackController.stop();
        setState(() => _isPlaying = false);
      } else {
        await _audioPlayer!.seek(Duration(milliseconds: (_selectedStartTime * 1000).round()));
        await _audioPlayer!.resume();
        _playbackController.forward(from: 0.0);
        setState(() => _isPlaying = true);
      }
    } else {
      if (_isPlaying) {
        _playbackController.stop();
        setState(() => _isPlaying = false);
      } else {
        _playbackController.forward(from: 0.0);
        setState(() => _isPlaying = true);
      }
    }
  }

  void _onSelectionChanged(double newStart) {
    setState(() {
      _selectedStartTime = newStart;
    });
    _playbackController.reset();
  }

  void _onSelectionEnd(double finalStart) {
    if (_audioPlayer != null && _isPlaying) {
      _audioPlayer!.seek(Duration(milliseconds: (finalStart * 1000).round()));
      _audioPlayer!.resume();
    }
    if (_isPlaying) {
      _playbackController.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _playbackController.dispose();
    _audioPlayer?.stop();
    _audioPlayer?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            // ── Top Bar: Back Arrow & Done Button ──
            Positioned(
              top: 16,
              left: 16,
              right: 16,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // Back Arrow Button
                  GestureDetector(
                    onTap: () => Navigator.of(context).pop(),
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: const BoxDecoration(
                        color: Colors.white10,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.arrow_back_rounded,
                        color: Colors.white,
                        size: 22,
                      ),
                    ),
                  ),

                  // Done Button
                  GestureDetector(
                    onTap: () {
                      widget.onDone?.call(_selectedStartTime, widget.selectionDuration);
                      Navigator.of(context).pop({
                        'startTime': _selectedStartTime,
                        'duration': widget.selectionDuration,
                      });
                    },
                    child: const Text(
                      'Done',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 17,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // ── Center Section: Album Art & Song Information ──
            Align(
              alignment: const Alignment(0, -0.35),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32.0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Rounded Square Album Art
                    Container(
                      width: 145,
                      height: 145,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.65),
                            blurRadius: 25,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: widget.imageUrl != null && widget.imageUrl!.isNotEmpty
                            ? CachedNetworkImage(
                                imageUrl: widget.imageUrl!,
                                fit: BoxFit.cover,
                                progressIndicatorBuilder: (context, url, downloadProgress) => Container(
                                  color: const Color(0xFF1C1C1E),
                                  child: Center(
                                    child: SizedBox(
                                      width: 28,
                                      height: 28,
                                      child: CircularProgressIndicator(
                                        value: downloadProgress.progress,
                                        strokeWidth: 2.5,
                                        valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFFFFD60A)),
                                      ),
                                    ),
                                  ),
                                ),
                                errorWidget: (_, __, ___) => _buildArtworkFallback(),
                              )
                            : _buildArtworkFallback(),
                      ),
                    ),
                    const SizedBox(height: 22),

                    // Song Title
                    Text(
                      widget.songTitle,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 22,
                        letterSpacing: -0.2,
                      ),
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 6),

                    // Subtitle / Single Track
                    Text(
                      widget.subtitle,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontWeight: FontWeight.w500,
                        fontSize: 15,
                      ),
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ),

            // ── Bottom Music Selection Area ──
            Positioned(
              bottom: 42,
              left: 0,
              right: 0,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Sub-heading instruction text
                  const Text(
                    'Choose the part you want for your reel.',
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      letterSpacing: 0.1,
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Animated Play/Pause Button and Waveform Selector with Synchronized Progress Ring
                  AnimatedBuilder(
                    animation: _playbackController,
                    builder: (context, _) {
                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          PlayPauseButton(
                            isPlaying: _isPlaying,
                            progress: _playbackController.value,
                            onTap: _togglePlayPause,
                          ),
                          const SizedBox(height: 16),
                          WaveformWidget(
                            waveformData: _waveformData,
                            totalDuration: widget.totalDuration,
                            selectionDuration: widget.selectionDuration,
                            selectedStartTime: _selectedStartTime,
                            playbackProgress: _playbackController.value,
                            selectionWidth: 170.0,
                            selectionHeight: 58.0,
                            waveformHeight: 65.0,
                            onSelectionChanged: _onSelectionChanged,
                            onSelectionEnd: _onSelectionEnd,
                          ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildArtworkFallback() {
    return Container(
      color: const Color(0xFF1E2024),
      child: const Center(
        child: Icon(
          Icons.music_note_rounded,
          color: Colors.white54,
          size: 56,
        ),
      ),
    );
  }
}

/// Circular Play / Pause button widget with circular progress ring.
class PlayPauseButton extends StatelessWidget {
  final bool isPlaying;
  final double progress;
  final VoidCallback onTap;

  const PlayPauseButton({
    super.key,
    required this.isPlaying,
    this.progress = 0.0,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: 52,
        height: 52,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: Colors.black.withOpacity(0.55),
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.4),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
            ),
            Positioned.fill(
              child: CircularProgressIndicator(
                value: progress > 0 ? progress : null,
                backgroundColor: Colors.white24,
                color: Colors.white,
                strokeWidth: 2.5,
              ),
            ),
            Icon(
              isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
              color: Colors.white,
              size: 28,
            ),
          ],
        ),
      ),
    );
  }
}

/// Horizontal Waveform component with seekbar-style progress gradient filling.
class WaveformWidget extends StatefulWidget {
  final List<double> waveformData;
  final double totalDuration;
  final double selectionDuration;
  final double selectedStartTime;
  final double playbackProgress;
  final double selectionWidth;
  final double selectionHeight;
  final double waveformHeight;
  final double barWidth;
  final double barSpacing;
  final ValueChanged<double> onSelectionChanged;
  final ValueChanged<double>? onSelectionEnd;

  const WaveformWidget({
    super.key,
    required this.waveformData,
    required this.totalDuration,
    required this.selectionDuration,
    required this.selectedStartTime,
    this.playbackProgress = 0.0,
    this.selectionWidth = 170.0,
    this.selectionHeight = 58.0,
    this.waveformHeight = 65.0,
    this.barWidth = 3.0,
    this.barSpacing = 4.0,
    required this.onSelectionChanged,
    this.onSelectionEnd,
  });

  @override
  State<WaveformWidget> createState() => _WaveformWidgetState();
}

class _WaveformWidgetState extends State<WaveformWidget> {
  double _scrollOffset = 0.0;
  bool _isDragging = false;
  double _initialFraction = 0.0;

  @override
  void initState() {
    super.initState();
    _syncScrollFromStartTime(widget.selectedStartTime);
  }

  @override
  void didUpdateWidget(covariant WaveformWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_isDragging && widget.selectedStartTime != oldWidget.selectedStartTime) {
      _syncScrollFromStartTime(widget.selectedStartTime);
    }
  }

  void _syncScrollFromStartTime(double startTime) {
    final double maxSelectableTime = math.max(0.001, widget.totalDuration - widget.selectionDuration);
    final double fraction = (startTime / maxSelectableTime).clamp(0.0, 1.0);
    _initialFraction = fraction;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final double screenWidth = constraints.maxWidth;
        final double windowWidth = widget.selectionWidth;
        final double windowHeight = widget.selectionHeight;
        final double selectionLeft = (screenWidth - windowWidth) / 2;
        final double selectionRight = selectionLeft + windowWidth;

        final double durationRatio = widget.selectionDuration > 0
            ? (widget.totalDuration / widget.selectionDuration)
            : 2.0;

        // Total width of the continuous waveform
        final double trackWidth = math.max(screenWidth * 2.5, windowWidth * durationRatio);
        final double maxScrollOffset = math.max(0.0, trackWidth - windowWidth);
        final double maxSelectableTime = math.max(0.001, widget.totalDuration - widget.selectionDuration);

        if (!_isDragging && _scrollOffset == 0.0 && _initialFraction > 0) {
          _scrollOffset = _initialFraction * maxScrollOffset;
        }

        return SizedBox(
          width: screenWidth,
          height: widget.waveformHeight,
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
                final double newStartTime = progress * maxSelectableTime;
                widget.onSelectionChanged(newStartTime);
              });
            },
            onHorizontalDragEnd: (_) {
              _isDragging = false;
              final double progress = maxScrollOffset > 0 ? (_scrollOffset / maxScrollOffset).clamp(0.0, 1.0) : 0.0;
              final double finalStartTime = progress * maxSelectableTime;
              widget.onSelectionEnd?.call(finalStartTime);
            },
            child: CustomPaint(
              size: Size(screenWidth, widget.waveformHeight),
              painter: UnifiedWaveformPainter(
                amplitudes: widget.waveformData,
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

/// Unified CustomPainter that renders:
/// 1. White rounded selection box background with white border.
/// 2. Left-to-right Seekbar Gradient Fill (representing played portion).
/// 3. Continuous horizontal waveform:
///    - Bright white bars over the played gradient portion.
///    - Gray bars over the unplayed white portion.
///    - Dim gray bars outside the selection window.
class UnifiedWaveformPainter extends CustomPainter {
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

  UnifiedWaveformPainter({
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
            Color(0xFFFFB000), // #FFB000 Vibrant Yellow
            Color(0xFFFF7200), // #FF7200 Rich Orange
            Color(0xFFFF006A), // #FF006A Hot Pink
            Color(0xFFE5008F), // #E5008F Magenta
          ],
          stops: [0.0, 0.35, 0.70, 1.0],
        ).createShader(gradientRect)
        ..style = PaintingStyle.fill;

      // Fill from left edge up to playedWidth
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

    // ── 3. Draw Vibrant Instagram Gradient Border (Yellow -> Orange -> Pink -> Purple) ──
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

    // ── Left Trim Handle Notch Indicator with Gradient Glow ──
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
        // If bar is on the left of playhead, it's over the gradient -> Bright White
        // If bar is on the right of playhead, it's over the white background -> Gray
        final bool isPlayed = (screenX + barWidth / 2) <= playheadX;
        canvas.drawRRect(barRRect, isPlayed ? playedBarPaint : unplayedBarPaint);
      } else {
        // Outside selection window -> Dim gray
        canvas.drawRRect(barRRect, outsideDimPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant UnifiedWaveformPainter oldDelegate) {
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
