import 'package:flutter/material.dart';
import '../models/edit_reel_models.dart';

const List<String> textAnimationsList = [
  'None',
  'Typewriter',
  'Pulse',
  'Wiggle',
  'Bounce',
  'Blink',
  'Step By Step',
  'Slide',
  'Fade',
  'Zoom',
];

const List<String> textEffectsList = [
  'None',
  'Hard Shadow',
  'Block Offset',
  'Neon',
  'Halo',
  'Shimmer',
  'Digital',
  'Dreamy',
];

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

TextStyle getTextStyle(String fontStyle, double size, Color color, {String effect = 'None'}) {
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

TextSpan buildRichTextSpan({
  required String text,
  required TextStyle baseStyle,
  required List<StyledTextRange> styledRanges,
  String baseFontFamily = 'Modern',
  String globalEffect = 'None',
}) {
  if (text.isEmpty) return TextSpan(text: '', style: baseStyle);
  if (styledRanges.isEmpty) return TextSpan(text: text, style: baseStyle);

  final validRanges = styledRanges.where((r) => r.start < text.length && r.end > r.start).toList();
  if (validRanges.isEmpty) return TextSpan(text: text, style: baseStyle);

  final Set<int> points = {0, text.length};
  for (final r in validRanges) {
    points.add(r.start.clamp(0, text.length));
    points.add(r.end.clamp(0, text.length));
  }
  final sortedPoints = points.toList()..sort();

  final List<InlineSpan> spans = [];

  for (int i = 0; i < sortedPoints.length - 1; i++) {
    final int start = sortedPoints[i];
    final int end = sortedPoints[i + 1];
    if (start >= end) continue;

    final String slice = text.substring(start, end);

    Color? sliceColor;
    String? sliceFontFamily;
    double? sliceFontSize;
    FontWeight? sliceFontWeight;
    FontStyle? sliceFontStyle;
    bool? sliceHasBg;

    for (final r in validRanges) {
      if (r.start <= start && r.end >= end) {
        if (r.color != null) sliceColor = r.color;
        if (r.fontFamily != null) sliceFontFamily = r.fontFamily;
        if (r.fontSize != null) sliceFontSize = r.fontSize;
        if (r.fontWeight != null) sliceFontWeight = r.fontWeight;
        if (r.fontStyle != null) sliceFontStyle = r.fontStyle;
        if (r.hasBackground != null) sliceHasBg = r.hasBackground;
      }
    }

    TextStyle sliceStyle = getTextStyle(
      sliceFontFamily ?? baseFontFamily,
      sliceFontSize ?? baseStyle.fontSize ?? 28.0,
      sliceColor ?? baseStyle.color ?? Colors.white,
      effect: globalEffect,
    );
    if (sliceFontWeight != null) sliceStyle = sliceStyle.copyWith(fontWeight: sliceFontWeight);
    if (sliceFontStyle != null) sliceStyle = sliceStyle.copyWith(fontStyle: sliceFontStyle);

    spans.add(TextSpan(text: slice, style: sliceStyle));
  }

  return TextSpan(children: spans);
}

// Aliases
const List<String> _textAnimations = textAnimationsList;
const List<String> _textEffects = textEffectsList;
TextStyle _getTextStyle(String fontStyle, double size, Color color, {String effect = 'None'}) =>
    getTextStyle(fontStyle, size, color, effect: effect);
List<Shadow> _getTextShadows(String effect, Color textColor) => getTextShadows(effect, textColor);
TextSpan _buildRichTextSpan({
  required String text,
  required TextStyle baseStyle,
  required List<StyledTextRange> styledRanges,
  String baseFontFamily = 'Modern',
  String globalEffect = 'None',
}) => buildRichTextSpan(
  text: text,
  baseStyle: baseStyle,
  styledRanges: styledRanges,
  baseFontFamily: baseFontFamily,
  globalEffect: globalEffect,
);
