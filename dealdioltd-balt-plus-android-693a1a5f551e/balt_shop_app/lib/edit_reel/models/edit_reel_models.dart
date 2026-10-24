import 'dart:typed_data';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:audioplayers/audioplayers.dart';

enum TransitionType {
  none,
  warp,
  spin,
  zoom,
  blur,
  fade,
  slide,
  wipe,
  glitch,
  dissolve,
  crossFade,
  fadeToBlack,
  fadeToWhite,
  slideLeft,
  slideRight,
  slideUp,
  slideDown,
  push,
  zoomIn,
  zoomOut,
  flash,
  circleReveal,
}

class TransitionEffectMeta {
  final TransitionType type;
  final String name;
  final IconData icon;
  final List<Color> gradientColors;
  const TransitionEffectMeta({
    required this.type,
    required this.name,
    required this.icon,
    required this.gradientColors,
  });
}

const List<TransitionEffectMeta> kAvailableTransitions = [
  TransitionEffectMeta(
    type: TransitionType.zoom,
    name: 'Zoom',
    icon: Icons.all_out_rounded,
    gradientColors: [Color(0xFF8E2DE2), Color(0xFF4A00E0)],
  ),
  TransitionEffectMeta(
    type: TransitionType.blur,
    name: 'Blur',
    icon: Icons.blur_on_rounded,
    gradientColors: [Color(0xFF80D8FF), Color(0xFF7C4DFF)],
  ),
  TransitionEffectMeta(
    type: TransitionType.warp,
    name: 'Warp',
    icon: Icons.arrow_forward_rounded,
    gradientColors: [Color(0xFF6A11CB), Color(0xFF2575FC)],
  ),
  TransitionEffectMeta(
    type: TransitionType.flash,
    name: 'Flare',
    icon: Icons.auto_awesome,
    gradientColors: [Color(0xFF00C6FF), Color(0xFF7C4DFF)],
  ),
  TransitionEffectMeta(
    type: TransitionType.spin,
    name: 'Spin',
    icon: Icons.sync_rounded,
    gradientColors: [Color(0xFF37ECBA), Color(0xFF72AFD3)],
  ),
  TransitionEffectMeta(
    type: TransitionType.glitch,
    name: 'Glitch',
    icon: Icons.electric_bolt_rounded,
    gradientColors: [Color(0xFFFF007F), Color(0xFF00F0FF)],
  ),
  TransitionEffectMeta(
    type: TransitionType.dissolve,
    name: 'Dissolve',
    icon: Icons.auto_awesome_rounded,
    gradientColors: [Color(0xFFFA709A), Color(0xFFFEE140)],
  ),
  TransitionEffectMeta(
    type: TransitionType.fade,
    name: 'Fade',
    icon: Icons.opacity_rounded,
    gradientColors: [Color(0xFF555555), Color(0xFF222222)],
  ),
  TransitionEffectMeta(
    type: TransitionType.slide,
    name: 'Slide',
    icon: Icons.swap_horiz_rounded,
    gradientColors: [Color(0xFF11998E), Color(0xFF38EF7D)],
  ),
  TransitionEffectMeta(
    type: TransitionType.wipe,
    name: 'Wipe',
    icon: Icons.cleaning_services_rounded,
    gradientColors: [Color(0xFFFC466B), Color(0xFF3F5EFB)],
  ),
];

class TransitionInfo {
  TransitionType type;
  double durationSec; // 0.25, 0.5, 1.0, 2.0
  TransitionInfo({required this.type, this.durationSec = 0.5});
}

class RadialSweepClipper extends CustomClipper<Path> {
  final double progress;
  const RadialSweepClipper(this.progress);

  @override
  Path getClip(Size size) {
    final path = Path();
    final p = progress.clamp(0.0, 1.0);
    if (p <= 0.0) return path;
    if (p >= 1.0) {
      path.addRect(Rect.fromLTWH(0, 0, size.width, size.height));
      return path;
    }
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.sqrt(size.width * size.width + size.height * size.height);
    final sweepAngle = p * 2.0 * math.pi;

    path.moveTo(center.dx, center.dy);
    path.arcTo(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      sweepAngle,
      false,
    );
    path.close();
    return path;
  }

  @override
  bool shouldReclip(RadialSweepClipper oldClipper) => oldClipper.progress != progress;
}

class WipeHorizontalClipper extends CustomClipper<Rect> {
  final double progress;
  const WipeHorizontalClipper(this.progress);

  @override
  Rect getClip(Size size) {
    return Rect.fromLTRB(0, 0, size.width * progress.clamp(0.0, 1.0), size.height);
  }

  @override
  bool shouldReclip(WipeHorizontalClipper oldClipper) => oldClipper.progress != progress;
}

typedef _RadialSweepClipper = RadialSweepClipper;
typedef _WipeHorizontalClipper = WipeHorizontalClipper;

class VideoClip {
  final String id;
  String? mediaPath;
  String? mockUrl;
  Uint8List? thumbnailBytes;
  final bool isVideo;

  Duration sourceDuration;
  Duration trimStart;
  Duration trimEnd;
  double speed;
  bool isFitMode;
  double volume;
  Offset offset;
  double scale;
  double rotation;
  String? filterName;
  ColorFilter? colorFilter;
  TransitionInfo? transition; // Transition from previous clip to this clip

  VideoClip({
    required this.id,
    this.mediaPath,
    this.mockUrl,
    this.thumbnailBytes,
    required this.sourceDuration,
    required this.trimStart,
    required this.trimEnd,
    this.speed = 1.0,
    this.isFitMode = true,
    this.volume = 1.0,
    this.offset = Offset.zero,
    this.scale = 1.0,
    this.rotation = 0.0,
    this.filterName,
    this.colorFilter,
    this.transition,
    this.isVideo = true,
  });

  Duration get timelineDuration => Duration(
    milliseconds: ((trimEnd.inMilliseconds - trimStart.inMilliseconds) / speed).round(),
  );
}

class AudioClip {
  final String id;
  final String audioName;
  final String artistName;
  final String? imageUrl;
  final String audioUrl;
  String? localPath;

  Duration startTime;
  Duration sourceDuration;
  Duration trimStart;
  Duration duration;
  double volume;

  final AudioPlayer audioPlayer;
  bool isPlaying = false;
  bool isDownloading = false;
  bool isSourceSet = false;
  bool isPlayerLoading = false;
  bool isVoiceover;

  AudioClip({
    required this.id,
    required this.audioName,
    required this.artistName,
    this.imageUrl,
    required this.audioUrl,
    this.localPath,
    required this.startTime,
    required this.sourceDuration,
    required this.trimStart,
    required this.duration,
    this.volume = 1.0,
    required this.audioPlayer,
    this.isVoiceover = false,
  });
}

class StyledTextRange {
  int start;
  int end;
  Color? color;
  String? fontFamily;
  double? fontSize;
  FontWeight? fontWeight;
  FontStyle? fontStyle;
  TextDecoration? decoration;
  bool? hasBackground;

  StyledTextRange({
    required this.start,
    required this.end,
    this.color,
    this.fontFamily,
    this.fontSize,
    this.fontWeight,
    this.fontStyle,
    this.decoration,
    this.hasBackground,
  });
}

class TextClip {
  final String id;
  String text;
  Duration startTime;
  Duration duration;
  Color color;
  double fontSize;
  String fontFamily;
  Offset position;
  TextAlign alignment;
  bool hasBackground;
  String effect;
  String animation;
  double rotation;
  double scale;
  List<StyledTextRange> styledRanges;

  TextClip({
    required this.id,
    required this.text,
    required this.startTime,
    required this.duration,
    this.color = Colors.white,
    this.fontSize = 28.0,
    this.fontFamily = 'Roboto',
    this.position = const Offset(0.33, 0.47),
    this.alignment = TextAlign.center,
    this.hasBackground = false,
    this.effect = 'None',
    this.animation = 'None',
    this.rotation = 0.0,
    this.scale = 1.0,
    List<StyledTextRange>? styledRanges,
  }) : styledRanges = styledRanges ?? [];
}

class EditorVideoClipSnapshot {
  final String id;
  final String? mediaPath;
  final String? mockUrl;
  final Uint8List? thumbnailBytes;
  final bool isVideo;
  final Duration sourceDuration;
  final Duration trimStart;
  final Duration trimEnd;
  final double speed;
  final bool isFitMode;
  final double volume;
  final Offset offset;
  final double scale;
  final double rotation;
  final String? filterName;
  final ColorFilter? colorFilter;
  final TransitionType? transitionType;
  final double transitionDuration;

  EditorVideoClipSnapshot({
    required this.id,
    this.mediaPath,
    this.mockUrl,
    this.thumbnailBytes,
    required this.isVideo,
    required this.sourceDuration,
    required this.trimStart,
    required this.trimEnd,
    required this.speed,
    required this.isFitMode,
    required this.volume,
    required this.offset,
    required this.scale,
    required this.rotation,
    this.filterName,
    this.colorFilter,
    this.transitionType,
    this.transitionDuration = 0.5,
  });

  VideoClip toVideoClip() {
    return VideoClip(
      id: id,
      mediaPath: mediaPath,
      mockUrl: mockUrl,
      thumbnailBytes: thumbnailBytes,
      sourceDuration: sourceDuration,
      trimStart: trimStart,
      trimEnd: trimEnd,
      speed: speed,
      isFitMode: isFitMode,
      volume: volume,
      offset: offset,
      scale: scale,
      rotation: rotation,
      filterName: filterName,
      colorFilter: colorFilter,
      isVideo: isVideo,
      transition: transitionType != null
          ? TransitionInfo(type: transitionType!, durationSec: transitionDuration)
          : null,
    );
  }

  factory EditorVideoClipSnapshot.fromVideoClip(VideoClip c) {
    return EditorVideoClipSnapshot(
      id: c.id,
      mediaPath: c.mediaPath,
      mockUrl: c.mockUrl,
      thumbnailBytes: c.thumbnailBytes,
      isVideo: c.isVideo,
      sourceDuration: c.sourceDuration,
      trimStart: c.trimStart,
      trimEnd: c.trimEnd,
      speed: c.speed,
      isFitMode: c.isFitMode,
      volume: c.volume,
      offset: c.offset,
      scale: c.scale,
      rotation: c.rotation,
      filterName: c.filterName,
      colorFilter: c.colorFilter,
      transitionType: c.transition?.type,
      transitionDuration: c.transition?.durationSec ?? 0.5,
    );
  }
}

class EditorAudioClipSnapshot {
  final String id;
  final String audioName;
  final String artistName;
  final String? imageUrl;
  final String audioUrl;
  final String? localPath;
  final Duration startTime;
  final Duration sourceDuration;
  final Duration trimStart;
  final Duration duration;
  final double volume;
  final bool isVoiceover;

  EditorAudioClipSnapshot({
    required this.id,
    required this.audioName,
    required this.artistName,
    this.imageUrl,
    required this.audioUrl,
    this.localPath,
    required this.startTime,
    required this.sourceDuration,
    required this.trimStart,
    required this.duration,
    required this.volume,
    required this.isVoiceover,
  });

  factory EditorAudioClipSnapshot.fromAudioClip(AudioClip c) {
    return EditorAudioClipSnapshot(
      id: c.id,
      audioName: c.audioName,
      artistName: c.artistName,
      imageUrl: c.imageUrl,
      audioUrl: c.audioUrl,
      localPath: c.localPath,
      startTime: c.startTime,
      sourceDuration: c.sourceDuration,
      trimStart: c.trimStart,
      duration: c.duration,
      volume: c.volume,
      isVoiceover: c.isVoiceover,
    );
  }
}

class EditorTextClipSnapshot {
  final String id;
  final String text;
  final Duration startTime;
  final Duration duration;
  final Color color;
  final double fontSize;
  final String fontFamily;
  final Offset position;
  final TextAlign alignment;
  final bool hasBackground;
  final String effect;
  final String animation;
  final double rotation;
  final double scale;
  final List<StyledTextRange> styledRanges;

  EditorTextClipSnapshot({
    required this.id,
    required this.text,
    required this.startTime,
    required this.duration,
    required this.color,
    required this.fontSize,
    required this.fontFamily,
    required this.position,
    required this.alignment,
    required this.hasBackground,
    required this.effect,
    required this.animation,
    required this.rotation,
    required this.scale,
    required this.styledRanges,
  });

  TextClip toTextClip() {
    return TextClip(
      id: id,
      text: text,
      startTime: startTime,
      duration: duration,
      color: color,
      fontSize: fontSize,
      fontFamily: fontFamily,
      position: position,
      alignment: alignment,
      hasBackground: hasBackground,
      effect: effect,
      animation: animation,
      rotation: rotation,
      scale: scale,
      styledRanges: styledRanges.map((r) => StyledTextRange(
        start: r.start,
        end: r.end,
        color: r.color,
        fontFamily: r.fontFamily,
        fontSize: r.fontSize,
        fontWeight: r.fontWeight,
        fontStyle: r.fontStyle,
        decoration: r.decoration,
        hasBackground: r.hasBackground,
      )).toList(),
    );
  }

  factory EditorTextClipSnapshot.fromTextClip(TextClip c) {
    return EditorTextClipSnapshot(
      id: c.id,
      text: c.text,
      startTime: c.startTime,
      duration: c.duration,
      color: c.color,
      fontSize: c.fontSize,
      fontFamily: c.fontFamily,
      position: c.position,
      alignment: c.alignment,
      hasBackground: c.hasBackground,
      effect: c.effect,
      animation: c.animation,
      rotation: c.rotation,
      scale: c.scale,
      styledRanges: c.styledRanges.map((r) => StyledTextRange(
        start: r.start,
        end: r.end,
        color: r.color,
        fontFamily: r.fontFamily,
        fontSize: r.fontSize,
        fontWeight: r.fontWeight,
        fontStyle: r.fontStyle,
        decoration: r.decoration,
        hasBackground: r.hasBackground,
      )).toList(),
    );
  }
}

class EditorHistoryState {
  final List<EditorVideoClipSnapshot> videoClips;
  final List<EditorAudioClipSnapshot> audioClips;
  final List<EditorTextClipSnapshot> textClips;
  final List<String> selectedStickers;
  final List<Offset> stickerPositions;
  final List<double> stickerScales;
  final List<double> stickerRotations;
  final bool isMuted;
  final String? selectedFilterName;
  final ColorFilter? activeColorFilter;
  final bool isFitMode;
  final double videoScale;
  final double videoRotation;
  final Offset videoOffset;
  final String? selectedVideoClipId;
  final String? selectedAudioClipId;
  final String? selectedTextClipId;
  final Duration playheadTime;

  EditorHistoryState({
    required this.videoClips,
    required this.audioClips,
    required this.textClips,
    required this.selectedStickers,
    required this.stickerPositions,
    required this.stickerScales,
    required this.stickerRotations,
    required this.isMuted,
    this.selectedFilterName,
    this.activeColorFilter,
    required this.isFitMode,
    required this.videoScale,
    required this.videoRotation,
    required this.videoOffset,
    this.selectedVideoClipId,
    this.selectedAudioClipId,
    this.selectedTextClipId,
    required this.playheadTime,
  });
}

// Aliases for private backwards compatibility
typedef _VideoClipSnapshot = EditorVideoClipSnapshot;
typedef _AudioClipSnapshot = EditorAudioClipSnapshot;
typedef _TextClipSnapshot = EditorTextClipSnapshot;
typedef _EditorHistoryState = EditorHistoryState;

final ValueNotifier<String?> backgroundExportNotifier = ValueNotifier<String?>(null);


