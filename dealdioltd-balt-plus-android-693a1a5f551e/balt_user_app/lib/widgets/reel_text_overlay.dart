import 'dart:async';
import 'package:flutter/material.dart';

List<Shadow> getTextShadows(String effect, Color textColor) {
  switch (effect) {
    case 'Hard Shadow':
      return [
        Shadow(
          offset: const Offset(3.0, 3.0),
          blurRadius: 0.0,
          color: textColor == Colors.black ? Colors.white54 : Colors.black87,
        ),
      ];
    case 'Block Offset':
      return [
        Shadow(offset: const Offset(-2.0, -2.0), color: textColor == Colors.black ? Colors.white : Colors.black),
        Shadow(offset: const Offset(2.0, -2.0), color: textColor == Colors.black ? Colors.white : Colors.black),
        Shadow(offset: const Offset(2.0, 2.0), color: textColor == Colors.black ? Colors.white : Colors.black),
        Shadow(offset: const Offset(-2.0, 2.0), color: textColor == Colors.black ? Colors.white : Colors.black),
      ];
    case 'Neon':
      return [
        Shadow(
          offset: Offset.zero,
          blurRadius: 15.0,
          color: textColor == Colors.white ? Colors.cyanAccent : textColor.withOpacity(0.8),
        ),
        Shadow(
          offset: Offset.zero,
          blurRadius: 8.0,
          color: textColor == Colors.white ? Colors.cyan : textColor,
        ),
      ];
    case 'Halo':
      return [
        Shadow(
          offset: Offset.zero,
          blurRadius: 20.0,
          color: textColor.withOpacity(0.9),
        ),
        Shadow(
          offset: Offset.zero,
          blurRadius: 10.0,
          color: Colors.white.withOpacity(0.8),
        ),
      ];
    case 'Shimmer':
      return [
        Shadow(
          offset: const Offset(-1.5, 1.5),
          blurRadius: 6.0,
          color: Colors.purple.withOpacity(0.8),
        ),
        Shadow(
          offset: const Offset(1.5, -1.5),
          blurRadius: 6.0,
          color: Colors.cyan.withOpacity(0.8),
        ),
      ];
    case 'Digital':
      return [
        Shadow(
          offset: const Offset(2.0, 0),
          blurRadius: 2.0,
          color: Colors.red.withOpacity(0.8),
        ),
        Shadow(
          offset: const Offset(-2.0, 0),
          blurRadius: 2.0,
          color: Colors.cyan.withOpacity(0.8),
        ),
      ];
    case 'Dreamy':
      return [
        Shadow(
          offset: Offset.zero,
          blurRadius: 25.0,
          color: textColor.withOpacity(0.6),
        ),
        Shadow(
          offset: Offset.zero,
          blurRadius: 12.0,
          color: Colors.white.withOpacity(0.5),
        ),
      ];
    case 'None':
    default:
      return [];
  }
}

TextStyle getReelTextStyle(String fontStyle, double size, Color color, {String effect = 'None'}) {
  final List<Shadow> shadows = getTextShadows(effect, color);
  switch (fontStyle) {
    case 'Modern':
      return TextStyle(
        fontFamily: 'Roboto',
        fontSize: size,
        color: color,
        fontWeight: FontWeight.normal,
        decoration: TextDecoration.none,
        shadows: shadows,
      );
    case 'Modern Bold':
      return TextStyle(
        fontFamily: 'Roboto',
        fontSize: size,
        color: color,
        fontWeight: FontWeight.w900,
        decoration: TextDecoration.none,
        shadows: shadows,
      );
    case 'Classic':
    case 'Georgia':
      return TextStyle(
        fontFamily: 'Georgia',
        fontSize: size,
        color: color,
        fontWeight: FontWeight.normal,
        decoration: TextDecoration.none,
        shadows: shadows,
      );
    case 'Classic Light':
      return TextStyle(
        fontFamily: 'Georgia',
        fontSize: size,
        color: color,
        fontWeight: FontWeight.w300,
        decoration: TextDecoration.none,
        shadows: shadows,
      );
    case 'Signature':
    case 'Courier':
      return TextStyle(
        fontFamily: 'Courier',
        fontSize: size,
        color: color,
        fontStyle: FontStyle.italic,
        fontWeight: FontWeight.bold,
        decoration: TextDecoration.none,
        shadows: shadows,
      );
    case 'Editor':
    case 'monospace':
      return TextStyle(
        fontFamily: 'monospace',
        fontSize: size,
        color: color,
        fontWeight: FontWeight.bold,
        decoration: TextDecoration.none,
        shadows: shadows,
      );
    case 'Poster':
    case 'sans-serif':
      return TextStyle(
        fontFamily: 'sans-serif',
        fontSize: size,
        color: color,
        fontWeight: FontWeight.w900,
        letterSpacing: -1.0,
        decoration: TextDecoration.none,
        shadows: shadows,
      );
    case 'Bubble':
    case 'sans-serif-condensed':
      return TextStyle(
        fontFamily: 'sans-serif-condensed',
        fontSize: size,
        color: color,
        fontWeight: FontWeight.bold,
        decoration: TextDecoration.none,
        shadows: shadows,
      );
    default:
      return TextStyle(
        fontFamily: fontStyle.isNotEmpty ? fontStyle : 'Roboto',
        fontSize: size,
        color: color,
        fontWeight: FontWeight.bold,
        decoration: TextDecoration.none,
        shadows: shadows,
      );
  }
}

List<Map<String, dynamic>> getActiveTextClipsFromList(
  List<dynamic>? textClips,
  Duration currentPosition, {
  String screen = 'UNKNOWN',
  String mode = 'DEFAULT',
  bool enableLogging = true,
}) {
  if (textClips == null || textClips.isEmpty) return const [];
  final posMs = currentPosition.inMilliseconds;
  final List<Map<String, dynamic>> active = [];

  for (final raw in textClips) {
    if (raw is! Map) continue;
    final tc = Map<String, dynamic>.from(raw);
    final startMs = (tc['startTimeMs'] as num?)?.toInt() ?? 0;
    final durMs = (tc['durationMs'] as num?)?.toInt() ?? 4000;
    final endMs = startMs + durMs;
    final isVisible = posMs >= startMs && posMs < endMs;

    if (isVisible) {
      active.add(tc);
      if (enableLogging) {
        debugPrint('[TextSync] fontFamily = ${tc['fontFamily'] ?? 'Roboto'}');
        debugPrint('[TextSync] fontSize = ${tc['fontSize'] ?? 28.0}');
        debugPrint('[TextSync] textColor = ${tc['color'] ?? tc['colorValue'] ?? 0xFFFFFFFF}');
        debugPrint('[TextSync] style = ${tc['fontFamily'] ?? 'Roboto'}');
        debugPrint('[TextSync] effect = ${tc['effect'] ?? 'None'}');
        debugPrint('[TextSync] animation = ${tc['animation'] ?? 'None'}');
        debugPrint('[TextSync] position = (${tc['positionDx'] ?? tc['positionX'] ?? tc['dx'] ?? 0.33}, ${tc['positionDy'] ?? tc['positionY'] ?? tc['dy'] ?? 0.47})');
        debugPrint('[TextSync] scale = ${tc['scale'] ?? 1.0}');
        debugPrint('[TextSync] rotation = ${tc['rotation'] ?? 0.0}');
      }
    }
  }

  if (enableLogging) {
    debugPrint('[TextLifecycle] SCREEN = $screen');
    if (mode.isNotEmpty && mode != 'DEFAULT') {
      debugPrint('[TextLifecycle] MODE = $mode');
    }
    debugPrint('[TextLifecycle] textClipCount = ${textClips.length}');
    debugPrint('[TextLifecycle] activeTextClips = ${active.length}');
  }

  return active;
}

TextSpan buildRichTextSpanFromData({
  required String text,
  required TextStyle baseStyle,
  required List<dynamic>? rawRanges,
  double scaleFactor = 1.0,
  String effect = 'None',
}) {
  if (text.isEmpty) return TextSpan(text: '', style: baseStyle);
  if (rawRanges == null || rawRanges.isEmpty) return TextSpan(text: text, style: baseStyle);

  final List<Map<String, dynamic>> validRanges = [];
  for (final item in rawRanges) {
    if (item is Map) {
      final int start = (item['start'] as num?)?.toInt() ?? 0;
      final int end = (item['end'] as num?)?.toInt() ?? 0;
      if (start < text.length && end > start) {
        final int? cVal = (item['color'] as num?)?.toInt() ??
            (item['colorValue'] as num?)?.toInt();
        validRanges.add({
          'start': start.clamp(0, text.length),
          'end': end.clamp(0, text.length),
          'color': cVal != null ? Color(cVal) : null,
          'fontFamily': item['fontFamily']?.toString(),
          'fontSize': (item['fontSize'] as num?)?.toDouble(),
          'hasBackground': item['hasBackground'] == true,
        });
      }
    }
  }

  if (validRanges.isEmpty) return TextSpan(text: text, style: baseStyle);

  final Set<int> points = {0, text.length};
  for (final r in validRanges) {
    points.add(r['start'] as int);
    points.add(r['end'] as int);
  }
  final sortedPoints = points.toList()..sort();
  final List<InlineSpan> spans = [];

  for (int i = 0; i < sortedPoints.length - 1; i++) {
    final int segmentStart = sortedPoints[i];
    final int segmentEnd = sortedPoints[i + 1];
    if (segmentStart >= segmentEnd || segmentStart >= text.length) continue;
    final String chunk = text.substring(segmentStart, segmentEnd);

    Map<String, dynamic>? match;
    for (final r in validRanges) {
      if ((r['start'] as int) <= segmentStart && (r['end'] as int) >= segmentEnd) {
        match = r;
        break;
      }
    }

    if (match != null) {
      final Color? chunkColor = match['color'] as Color?;
      final String? chunkFont = match['fontFamily'] as String?;
      final double? chunkFontSize = match['fontSize'] as double?;
      final bool chunkHasBg = match['hasBackground'] == true;

      TextStyle chunkStyle = baseStyle;
      if (chunkFont != null && chunkFont.isNotEmpty) {
        chunkStyle = getReelTextStyle(
          chunkFont,
          chunkFontSize != null
              ? (chunkFontSize * scaleFactor).clamp(8.0, 60.0)
              : (baseStyle.fontSize ?? 28.0),
          chunkColor ?? baseStyle.color ?? Colors.white,
          effect: effect,
        );
      } else if (chunkColor != null) {
        chunkStyle = chunkStyle.copyWith(
          color: chunkColor,
          shadows: getTextShadows(effect, chunkColor),
        );
      }
      if (chunkHasBg) {
        chunkStyle = chunkStyle.copyWith(
          backgroundColor: chunkColor != null ? chunkColor.withOpacity(0.3) : Colors.black54,
        );
      }
      spans.add(TextSpan(text: chunk, style: chunkStyle));
    } else {
      spans.add(TextSpan(text: chunk, style: baseStyle));
    }
  }

  return TextSpan(children: spans);
}

class CanonicalAnimatedTextClip extends StatefulWidget {
  final String text;
  final String animation;
  final TextStyle style;
  final TextAlign textAlign;
  final List<dynamic>? styledRanges;
  final double scaleFactor;
  final String effect;

  const CanonicalAnimatedTextClip({
    Key? key,
    required this.text,
    required this.animation,
    required this.style,
    required this.textAlign,
    this.styledRanges,
    this.scaleFactor = 1.0,
    this.effect = 'None',
  }) : super(key: key);

  @override
  State<CanonicalAnimatedTextClip> createState() => _CanonicalAnimatedTextClipState();
}

class _CanonicalAnimatedTextClipState extends State<CanonicalAnimatedTextClip> with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  int _charCount = 0;
  int _wordCount = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );
    _startAnimation();
  }

  @override
  void didUpdateWidget(CanonicalAnimatedTextClip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animation != widget.animation || oldWidget.text != widget.text) {
      _startAnimation();
    }
  }

  void _startAnimation() {
    _timer?.cancel();
    _controller.stop();
    _controller.reset();

    final anim = widget.animation;
    if (anim == 'Typewriter') {
      _charCount = 0;
      _timer = Timer.periodic(const Duration(milliseconds: 150), (timer) {
        if (!mounted) return;
        setState(() {
          if (_charCount < widget.text.length) {
            _charCount++;
          } else {
            _charCount = 0;
          }
        });
      });
    } else if (anim == 'Step By Step') {
      _wordCount = 0;
      final words = widget.text.split(' ');
      _timer = Timer.periodic(const Duration(milliseconds: 400), (timer) {
        if (!mounted) return;
        setState(() {
          if (_wordCount < words.length) {
            _wordCount++;
          } else {
            _wordCount = 0;
          }
        });
      });
    } else if (anim == 'Pop') {
      _controller.duration = const Duration(milliseconds: 800);
      _controller.repeat(reverse: true);
    } else if (anim == 'Jump') {
      _controller.duration = const Duration(milliseconds: 600);
      _controller.repeat(reverse: true);
    } else if (anim == 'Fade') {
      _controller.duration = const Duration(milliseconds: 1200);
      _controller.repeat(reverse: true);
    } else if (anim == 'Zoom') {
      _controller.duration = const Duration(milliseconds: 2500);
      _controller.repeat(reverse: true);
    } else if (anim == 'Slide') {
      _controller.duration = const Duration(milliseconds: 2000);
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  Widget _buildContent(String visibleText) {
    if (widget.styledRanges != null && widget.styledRanges!.isNotEmpty) {
      return RichText(
        textAlign: widget.textAlign,
        softWrap: true,
        text: buildRichTextSpanFromData(
          text: visibleText,
          baseStyle: widget.style,
          rawRanges: widget.styledRanges,
          scaleFactor: widget.scaleFactor,
          effect: widget.effect,
        ),
      );
    }
    return Text(
      visibleText,
      style: widget.style,
      textAlign: widget.textAlign,
      softWrap: true,
      maxLines: null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final anim = widget.animation;

    if (anim == 'Typewriter') {
      final visibleText = widget.text.substring(0, _charCount.clamp(0, widget.text.length));
      return _buildContent(visibleText);
    }

    if (anim == 'Step By Step') {
      final words = widget.text.split(' ');
      final visibleWords = words.take(_wordCount.clamp(0, words.length)).join(' ');
      return _buildContent(visibleWords);
    }

    if (anim == 'Pop') {
      final scaleAnimation = Tween<double>(begin: 1.0, end: 1.15).animate(
        CurvedAnimation(parent: _controller, curve: Curves.easeInOutBack),
      );
      return ScaleTransition(
        scale: scaleAnimation,
        child: _buildContent(widget.text),
      );
    }

    if (anim == 'Jump') {
      final offsetAnimation = Tween<Offset>(
        begin: Offset.zero,
        end: const Offset(0.0, -0.25),
      ).animate(
        CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
      );
      return SlideTransition(
        position: offsetAnimation,
        child: _buildContent(widget.text),
      );
    }

    if (anim == 'Fade') {
      final opacityAnimation = Tween<double>(begin: 0.25, end: 1.0).animate(
        CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
      );
      return FadeTransition(
        opacity: opacityAnimation,
        child: _buildContent(widget.text),
      );
    }

    if (anim == 'Zoom') {
      final scaleAnimation = Tween<double>(begin: 0.85, end: 1.25).animate(
        CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
      );
      return ScaleTransition(
        scale: scaleAnimation,
        child: _buildContent(widget.text),
      );
    }

    if (anim == 'Slide') {
      final offsetAnimation = Tween<Offset>(
        begin: const Offset(-0.15, 0.0),
        end: const Offset(0.15, 0.0),
      ).animate(
        CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
      );
      return SlideTransition(
        position: offsetAnimation,
        child: _buildContent(widget.text),
      );
    }

    return _buildContent(widget.text);
  }
}

class ReelTextOverlayWidget extends StatelessWidget {
  final Map<String, dynamic> clipData;
  final double parentWidth;
  final double parentHeight;

  const ReelTextOverlayWidget({
    Key? key,
    required this.clipData,
    required this.parentWidth,
    required this.parentHeight,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final text = clipData['text']?.toString() ?? '';
    final String fontFamily = clipData['fontFamily']?.toString() ?? 'Roboto';
    final String effect = clipData['effect']?.toString() ?? 'None';
    final String animation = clipData['animation']?.toString() ?? 'None';
    final bool hasBg = clipData['hasBackground'] == true;
    final List<dynamic>? styledRanges = clipData['styledRanges'] as List<dynamic>?;

    final int rawColor = (clipData['color'] as num?)?.toInt() ??
        (clipData['colorValue'] as num?)?.toInt() ??
        Colors.white.value;
    final Color textColor = Color(rawColor);

    final double baseFontSize = ((clipData['fontSize'] as num?)?.toDouble() ?? 28.0);
    final double scaleFactor = (parentHeight / 640.0).clamp(0.2, 2.5);
    final double effectiveFontSize = (baseFontSize * scaleFactor).clamp(8.0, 60.0);

    final double dx = (clipData['positionDx'] as num? ?? clipData['positionX'] as num? ?? clipData['dx'] as num? ?? 0.33).toDouble() * parentWidth;
    final double dy = (clipData['positionDy'] as num? ?? clipData['positionY'] as num? ?? clipData['dy'] as num? ?? 0.47).toDouble() * parentHeight;
    final double scale = (clipData['scale'] as num? ?? 1.0).toDouble();
    final double rotation = (clipData['rotation'] as num? ?? 0.0).toDouble();

    final int alignIdx = (clipData['alignment'] as num?)?.toInt() ??
        (clipData['alignmentIndex'] as num?)?.toInt() ??
        2; // center
    final TextAlign alignment = (alignIdx >= 0 && alignIdx < TextAlign.values.length)
        ? TextAlign.values[alignIdx]
        : TextAlign.center;

    final TextStyle effectiveStyle = getReelTextStyle(
      fontFamily,
      effectiveFontSize,
      hasBg
          ? (textColor == Colors.white || textColor == Colors.yellow ? Colors.white : Colors.black)
          : textColor,
      effect: effect,
    );

    final Color bgColor = hasBg
        ? (textColor == Colors.white || textColor == Colors.yellow ? Colors.black.withOpacity(0.75) : textColor)
        : Colors.transparent;

    return Positioned(
      left: dx,
      top: dy,
      child: Transform(
        alignment: Alignment.center,
        transform: Matrix4.identity()
          ..rotateZ(rotation)
          ..scale(scale),
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: 8.0 * scaleFactor.clamp(0.5, 1.5),
            vertical: 4.0 * scaleFactor.clamp(0.5, 1.5),
          ),
          constraints: BoxConstraints(
            minWidth: 40,
            maxWidth: (parentWidth - 32).clamp(80.0, parentWidth),
          ),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(6.0 * scaleFactor.clamp(0.5, 1.5)),
          ),
          child: animation != 'None' && animation.isNotEmpty
              ? CanonicalAnimatedTextClip(
                  text: text,
                  animation: animation,
                  style: effectiveStyle,
                  textAlign: alignment,
                  styledRanges: styledRanges,
                  scaleFactor: scaleFactor,
                  effect: effect,
                )
              : (styledRanges != null && styledRanges.isNotEmpty)
                  ? RichText(
                      softWrap: true,
                      textAlign: alignment,
                      text: buildRichTextSpanFromData(
                        text: text,
                        baseStyle: effectiveStyle,
                        rawRanges: styledRanges,
                        scaleFactor: scaleFactor,
                        effect: effect,
                      ),
                    )
                  : Text(
                      text,
                      softWrap: true,
                      maxLines: null,
                      textAlign: alignment,
                      style: effectiveStyle,
                    ),
        ),
      ),
    );
  }
}
