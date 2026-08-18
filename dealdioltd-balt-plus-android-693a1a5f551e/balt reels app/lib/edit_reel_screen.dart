import 'dart:io';
import 'dart:convert';
import 'dart:async';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';
import 'package:http/http.dart' as http;
import 'package:audioplayers/audioplayers.dart';
import 'package:path_provider/path_provider.dart';
import 'package:image_picker/image_picker.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:permission_handler/permission_handler.dart';
import 'publish_reel_screen.dart';
import 'ai_chat_editor_screen.dart';
import 'ai_generation_screen.dart';
import 'audio_cache_manager.dart';
import 'services/render_manager.dart';
import 'services/render_cache.dart';
import 'services/render_job.dart';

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

enum TransitionType {
  none,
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
  blur,
  flash,
  spin,
  wipe,
  circleReveal
}

class TransitionInfo {
  TransitionType type;
  double durationSec; // 0.2, 0.5, 1.0, 2.0
  TransitionInfo({required this.type, this.durationSec = 0.5});
}

class VideoClip {
  final String id;
  final String? mediaPath;
  final String? mockUrl;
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

final ValueNotifier<String?> backgroundExportNotifier = ValueNotifier<String?>(null);

class EditReelScreen extends StatefulWidget {
  final bool isVideo;
  final String? mediaPath;
  final String? mockUrl;
  final Uint8List? thumbnailBytes;
  final String? audioPath;
  final String? audioName;
  final String? artistName;
  final String initialFilterName;
  final Map<String, dynamic>? initialAudio;
  final Map<String, dynamic>? initialDraft;

  const EditReelScreen({
    super.key,
    required this.isVideo,
    this.mediaPath,
    this.mockUrl,
    this.thumbnailBytes,
    this.audioPath,
    this.audioName,
    this.artistName,
    this.initialFilterName = 'Normal',
    this.initialAudio,
    this.initialDraft,
  });

  @override
  State<EditReelScreen> createState() => _EditReelScreenState();
}

class _EditReelScreenState extends State<EditReelScreen> with TickerProviderStateMixin {
  static const double _pixelsPerSecond = 40.0;
  final GlobalKey _previewContainerKey = GlobalKey();
  VideoPlayerController? _videoController;
  VideoClip? _currentPlayingVideoClip;
  bool _isVideoInitializing = false;
  bool _isSeekingVideo = false;
  VideoPlayerController? _preloadedVideoController;
  String? _preloadedVideoClipId;
  bool _isPreloadingNextVideo = false;
  bool _isHoldingTransitionOverlay = false;
  bool _isInitialized = false;
  bool _isPlaying = false;
  bool _isFitMode = true;
  bool _isTimelineMode = false;
  late AnimationController _slideController;
  bool _isVideoSelected = false;
  bool _isSeeking = false;

  // Text Editor Overlay state
  bool _isTextEditingActive = false;
  TextClip? _editingTextClip;
  final StyledTextEditingController _textEditingController = StyledTextEditingController();
  List<StyledTextRange> _currentStyledRanges = [];
  Color _selectedTextColor = Colors.white;
  double _selectedTextSize = 28.0;
  String _selectedFontFamily = 'Roboto';
  bool _selectedTextHasBg = false;
  bool _isFontSelectorOpen = false;
  String _activeTextPanel = 'keyboard'; // 'keyboard', 'font', 'color', 'animation', 'effect'
  TextAlign _selectedTextAlign = TextAlign.center;
  String _selectedTextEffect = 'None';
  String _selectedTextAnimation = 'None';
  final FocusNode _textFocusNode = FocusNode();
  double _gestureStartScale = 1.0;
  double _gestureStartRotation = 0.0;
  bool _wasInTimelineModeBeforeEditing = false;
  DateTime _lastSeekTime = DateTime.fromMillisecondsSinceEpoch(0);
  String _currentTime = '0:00';
  String _totalTime = '0:00';
  double _transitionProgress = 0.0;
  TransitionType? _activeTransitionType;
  Timer? _transitionSmoothTimer;

  // Multi-Track Collections & Selection State
  final List<VideoClip> _videoClips = [];
  final List<AudioClip> _audioClips = [];
  final List<TextClip> _textClips = [];

  String? _selectedVideoClipId;
  String? _selectedAudioClipId;
  String? _selectedTextClipId;

  Duration _playheadTime = Duration.zero;

  // Cached path map for downloads
  final Map<String, String> _cachedAudioPaths = {};
  bool _isAudioDownloading = false;

  String? _selectedFilterName;
  ColorFilter? _activeColorFilter;

  ColorFilter? get _effectiveColorFilter {
    if (_currentPlayingVideoClip != null) {
      return _currentPlayingVideoClip!.colorFilter ?? _activeColorFilter;
    }
    return _activeColorFilter;
  }

  ColorFilter? _getFilterByName(String? name) {
    if (name == null || name == 'Normal' || name == 'No effect') return null;
    for (final f in _filters) {
      if (f['name'] == name || name.contains(f['name'])) {
        return f['filter'] as ColorFilter?;
      }
    }
    if (name.contains('Aqua') || name.contains('Glitter')) {
      return const ColorFilter.mode(Color(0x4400BFFF), BlendMode.color);
    } else if (name.contains('Tiny') || name.contains('Army')) {
      return const ColorFilter.mode(Color(0x330000FF), BlendMode.color);
    } else if (name.contains('Fisheye')) {
      return const ColorFilter.mode(Color(0x3300E5FF), BlendMode.color);
    } else if (name.contains('Bloom')) {
      return const ColorFilter.mode(Color(0x44FF1493), BlendMode.color);
    } else if (name.contains('Black')) {
      return const ColorFilter.matrix(<double>[
        0.33, 0.59, 0.11, 0.0, 0.0,
        0.33, 0.59, 0.11, 0.0, 0.0,
        0.33, 0.59, 0.11, 0.0, 0.0,
        0.0,  0.0,  0.0,  1.0, 0.0,
      ]);
    } else if (name.contains('Dazzling')) {
      return const ColorFilter.mode(Color(0x33FFD700), BlendMode.color);
    } else if (name.contains('Summer')) {
      return const ColorFilter.mode(Color(0x33FFA500), BlendMode.color);
    } else if (name.contains('Twilight')) {
      return const ColorFilter.mode(Color(0x444B0082), BlendMode.color);
    } else if (name.contains('Idyllic')) {
      return const ColorFilter.mode(Color(0x33FFB6C1), BlendMode.color);
    } else if (name.contains('Flame') || name.contains('Fire')) {
      return const ColorFilter.mode(Color(0x33FF4500), BlendMode.color);
    } else if (name.contains('Vintage')) {
      return const ColorFilter.matrix(<double>[
        0.9, 0.0, 0.0, 0.0, 0.0,
        0.0, 0.8, 0.0, 0.0, 0.0,
        0.0, 0.0, 0.5, 0.0, 0.0,
        0.0, 0.0, 0.0, 1.0, 0.0,
      ]);
    } else if (name.contains('Neon')) {
      return const ColorFilter.mode(Color(0x3300FFFF), BlendMode.color);
    } else if (name.contains('Indonesia')) {
      return const ColorFilter.mode(Color(0x33FF0000), BlendMode.color);
    } else if (name.contains('Cyberpunk')) {
      return const ColorFilter.mode(Color(0x339400D3), BlendMode.color);
    } else if (name.contains('Golden')) {
      return const ColorFilter.mode(Color(0x33FF8C00), BlendMode.color);
    }
    return const ColorFilter.mode(Color(0x33FFB6C1), BlendMode.color);
  }

  String? _selectedAudioName;
  List<dynamic> _modalSongs = [];
  bool _isLoadingSongs = false;
  String _activeMusicTab = 'For you';
  int _featuredPageIndex = 0;

  List<Map<String, dynamic>> _apiSongs = [];
  Map<String, dynamic>? _pendingAudioMap;
  bool _isLoadingApiSongs = false;
  Timer? _searchDebounceTimer;
  bool _isAudioLoading = false;
  StateSetter? _musicSheetStateSetter;
  String? _previewingUrl;
  bool _isPreviewPlaying = false;

  final List<Map<String, dynamic>> _musicCatalog = [
    {
      'audioName': 'Darling (feat. Sapna Chaudhary)',
      'artistName': 'Amanraj Gill, Komal Chaudhary',
      'imageUrl': 'https://images.unsplash.com/photo-1514525253161-7a46d19cd819?w=300',
      'audioUrl': 'https://www.soundhelix.com/examples/mp3/SoundHelix-Song-1.mp3',
      'isFeatured': true,
    },
    {
      'audioName': 'Chella-Kutti',
      'artistName': 'Anirudh Ravichander',
      'imageUrl': 'https://images.unsplash.com/photo-1470225620780-dba8ba36b745?w=300',
      'audioUrl': 'https://www.soundhelix.com/examples/mp3/SoundHelix-Song-2.mp3',
    },
    {
      'audioName': 'Dub-Theri-Step',
      'artistName': 'G.V. Prakash Kumar',
      'imageUrl': 'https://images.unsplash.com/photo-1511671782779-c97d3d27a1d4?w=300',
      'audioUrl': 'https://www.soundhelix.com/examples/mp3/SoundHelix-Song-3.mp3',
    },
    {
      'audioName': 'Nee Yaaro',
      'artistName': 'Anirudh Ravichander',
      'imageUrl': 'https://images.unsplash.com/photo-1506157786151-b8491531f063?w=300',
      'audioUrl': 'https://www.soundhelix.com/examples/mp3/SoundHelix-Song-4.mp3',
    },
    {
      'audioName': 'Softly',
      'artistName': 'Karan Aujla',
      'imageUrl': 'https://images.unsplash.com/photo-1493225457124-a3eb161ffa5f?w=300',
      'audioUrl': 'https://www.soundhelix.com/examples/mp3/SoundHelix-Song-5.mp3',
    },
    {
      'audioName': 'Illuminati',
      'artistName': 'Sushin Shyam, Dabzee',
      'imageUrl': 'https://images.unsplash.com/photo-1459749411175-04bf5292ceea?w=300',
      'audioUrl': 'https://www.soundhelix.com/examples/mp3/SoundHelix-Song-6.mp3',
    },
    {
      'audioName': 'Tauba Tauba',
      'artistName': 'Karan Aujla',
      'imageUrl': 'https://images.unsplash.com/photo-1518609878373-06d740f60d8b?w=300',
      'audioUrl': 'https://www.soundhelix.com/examples/mp3/SoundHelix-Song-7.mp3',
    },
  ];
  final List<Map<String, dynamic>> _featuredSongs = [
    {
      'audioName': 'Darling (feat. Sapna Chaudhary)',
      'categoryName': 'Amanraj Gill, Komal Chaudhary',
      'imageUrl': 'https://images.unsplash.com/photo-1514525253161-7a46d19cd819?w=300',
      'audioUrl': 'https://www.soundhelix.com/examples/mp3/SoundHelix-Song-1.mp3',
    },
    {
      'audioName': 'Oru Pere Varalaaru',
      'categoryName': 'Vishal Mishra, Anirudh Ravichander',
      'imageUrl': 'https://images.unsplash.com/photo-1470225620780-dba8ba36b745?w=300',
      'audioUrl': 'https://www.soundhelix.com/examples/mp3/SoundHelix-Song-2.mp3',
    },
    {
      'audioName': 'Brasil (Sped up)',
      'categoryName': 'M4IA',
      'imageUrl': 'https://images.unsplash.com/photo-1511671782779-c97d3d27a1d4?w=300',
      'audioUrl': 'https://www.soundhelix.com/examples/mp3/SoundHelix-Song-3.mp3',
    },
    {
      'audioName': 'Nee Yaaro',
      'categoryName': 'Anirudh Ravichander',
      'imageUrl': 'https://images.unsplash.com/photo-1506157786151-b8491531f063?w=300',
      'audioUrl': 'https://www.soundhelix.com/examples/mp3/SoundHelix-Song-4.mp3',
    },
  ];
  bool _isMuted = false;
  bool _isMusicOpen = false;
  bool _isMusicExpanded = false;
  bool _isAudioTrackMuted = false;
  bool _isVoiceRecording = false;
  bool _captionsEnabled = false;

  // Audio catalog control (trimmer is no longer needed as we trim directly on timeline, but we keep the variables to avoid compiler issues)
  bool _isAudioTrimmerOpen = false;
  String? _selectedAudioArtist;
  String? _selectedAudioImageUrl;
  String? _selectedAudioUrl;
  String? _loadedCatalogAudioUrl;
  double _audioTrimStart = 0.0;
  bool _isMiniPlayerPlaying = false;
  Duration _audioDuration = Duration.zero;
  Duration _audioCurrentPosition = Duration.zero;
  bool _isDisposed = false;

  Duration get _totalDuration {
    if (_videoClips.isEmpty) return const Duration(seconds: 15);
    int totalMs = 0;
    for (final clip in _videoClips) {
      totalMs += clip.timelineDuration.inMilliseconds;
    }
    return Duration(milliseconds: totalMs);
  }

  final List<String> _selectedStickers = [];
  final List<Offset> _stickerPositions = [];
  final List<double> _stickerScales = [];
  final List<double> _stickerRotations = [];
  final Map<String, GlobalKey> _clipKeys = {};

  // Video transformation values (Instagram style)
  Offset _videoOffset = Offset.zero;
  double _videoScale = 1.0;
  double _videoRotation = 0.0;

  Offset _gestureStartOffset = Offset.zero;
  double _gestureBaseScale = 1.0;
  double _gestureBaseRotation = 0.0;
  Offset _gestureStartFocalPoint = Offset.zero;

  // Interaction & Drag to Delete controls
  bool _isUserInteracting = false;
  bool _isDraggingOverlay = false;
  bool _isHoveringTrash = false;
  Timer? _hideControlsTimer;

  void _onInteractionStart({bool isOverlayDrag = false}) {
    _hideControlsTimer?.cancel();
    if (!_isUserInteracting || _isDraggingOverlay != isOverlayDrag) {
      setState(() {
        _isUserInteracting = true;
        _isDraggingOverlay = isOverlayDrag;
      });
    }
  }

  void _onInteractionEnd() {
    _hideControlsTimer?.cancel();
    if (_currentPlayingVideoClip != null) {
      _currentPlayingVideoClip!.offset = _videoOffset;
      _currentPlayingVideoClip!.scale = _videoScale;
      _currentPlayingVideoClip!.rotation = _videoRotation;
    }
    _notifyRenderManager();
    _hideControlsTimer = Timer(const Duration(milliseconds: 600), () {
      if (mounted) {
        setState(() {
          _isUserInteracting = false;
          _isDraggingOverlay = false;
          _isHoveringTrash = false;
        });
      }
    });
  }

  bool _checkHoveringTrash(Offset globalPosition) {
    final double screenHeight = MediaQuery.of(context).size.height;
    final double screenWidth = MediaQuery.of(context).size.width;
    final bool isNearBottom = globalPosition.dy > screenHeight - 150;
    final bool isCentered = (globalPosition.dx - (screenWidth / 2)).abs() < 130;
    return isNearBottom && isCentered;
  }

  // Filter options list
  final List<Map<String, dynamic>> _filters = [
    {
      'name': 'Normal',
      'filter': null,
    },
    {
      'name': 'Vintage',
      'filter': const ColorFilter.matrix(<double>[
        0.9, 0.0, 0.0, 0.0, 0.0,
        0.0, 0.8, 0.0, 0.0, 0.0,
        0.0, 0.0, 0.5, 0.0, 0.0,
        0.0, 0.0, 0.0, 1.0, 0.0,
      ]),
    },
    {
      'name': 'Warm',
      'filter': const ColorFilter.matrix(<double>[
        1.1, 0.0, 0.0, 0.0, 0.0,
        0.0, 1.0, 0.0, 0.0, 0.0,
        0.0, 0.0, 0.8, 0.0, 0.0,
        0.0, 0.0, 0.0, 1.0, 0.0,
      ]),
    },
    {
      'name': 'Cool',
      'filter': const ColorFilter.matrix(<double>[
        0.8, 0.0, 0.0, 0.0, 0.0,
        0.0, 0.9, 0.0, 0.0, 0.0,
        0.0, 0.0, 1.2, 0.0, 0.0,
        0.0, 0.0, 0.0, 1.0, 0.0,
      ]),
    },
    {
      'name': 'Grayscale',
      'filter': const ColorFilter.matrix(<double>[
        0.2126, 0.7152, 0.0722, 0.0, 0.0,
        0.2126, 0.7152, 0.0722, 0.0, 0.0,
        0.2126, 0.7152, 0.0722, 0.0, 0.0,
        0.0, 0.0, 0.0, 1.0, 0.0,
      ]),
    },
    {
      'name': 'Sepia',
      'filter': const ColorFilter.matrix(<double>[
        0.393, 0.769, 0.189, 0.0, 0.0,
        0.349, 0.686, 0.168, 0.0, 0.0,
        0.272, 0.534, 0.131, 0.0, 0.0,
        0.0, 0.0, 0.0, 1.0, 0.0,
      ]),
    },
  ];

  late ScrollController _timelineScrollController;
  late ScrollController _trimScrollController;
  bool _isScrubbing = false;
  bool _isProgrammaticScroll = false;
  AudioPlayer? _catalogPlayer;
  bool _isSeekingCatalog = false;

  @override
  void initState() {
    super.initState();
    _slideController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    _timelineScrollController = ScrollController()..addListener(_onTimelineScroll);
    _trimScrollController = ScrollController();
    _textFocusNode.addListener(() {
      if (_isTextEditingActive && !_textFocusNode.hasFocus && !_isDisposed) {
        Future.microtask(() {
          if (_isTextEditingActive && mounted) {
            _textFocusNode.requestFocus();
          }
        });
      }
    });
    _catalogPlayer = AudioPlayer();
    _catalogPlayer!.setAudioContext(AudioContext(
      android: const AudioContextAndroid(
        contentType: AndroidContentType.music,
        usageType: AndroidUsageType.media,
        audioFocus: AndroidAudioFocus.none,
      ),
      iOS: AudioContextIOS(
        category: AVAudioSessionCategory.ambient,
        options: const {},
      ),
    )).catchError((_) {});

    _catalogPlayer!.onDurationChanged.listen((dur) {
      if (!_isDisposed) {
        setState(() {
          _audioDuration = dur;
        });
      }
    });

    _catalogPlayer!.onPositionChanged.listen((pos) {
      if (!_isDisposed) {
        setState(() {
          _audioCurrentPosition = pos;
        });

        // Loop audio within trimmer crop window
        if (_isAudioTrimmerOpen && _audioDuration > Duration.zero) {
          final durationLimitMs = _videoController?.value.duration.inMilliseconds ?? 15000;
          final int maxStartMs = (_audioDuration.inMilliseconds - durationLimitMs).clamp(0, _audioDuration.inMilliseconds);
          final int startMs = (_audioTrimStart * _audioDuration.inMilliseconds).round().clamp(0, maxStartMs);
          final endMs = startMs + durationLimitMs;
          
          if (!_isSeekingCatalog) {
            if (pos.inMilliseconds >= endMs || pos.inMilliseconds < startMs - 200) {
              debugPrint('LOGCAT_DEBUG_Music: Loop boundary hit! Seeking to startMs: $startMs ms');
              _isSeekingCatalog = true;
              
              final bool isInactive = _catalogPlayer!.state == PlayerState.completed || _catalogPlayer!.state == PlayerState.stopped;
              if (isInactive && _selectedAudioUrl != null) {
                // Player completed — must re-play source, seek() won't work
                debugPrint('LOGCAT_DEBUG_Music: Player inactive (${ _catalogPlayer!.state}). Re-playing from $startMs ms.');
                () async {
                  try {
                    final cachedPath = await AudioCacheManager.instance.getCachedFilePath(_selectedAudioUrl!);
                    if (cachedPath != null && File(cachedPath).existsSync()) {
                      await _catalogPlayer!.play(DeviceFileSource(cachedPath));
                    } else {
                      await _catalogPlayer!.play(UrlSource(_selectedAudioUrl!));
                    }
                    await Future.delayed(const Duration(milliseconds: 120));
                    await _catalogPlayer!.seek(Duration(milliseconds: startMs));
                  } catch (e) {
                    debugPrint('LOGCAT_DEBUG_Music: Loop re-play error: $e');
                  }
                  _isSeekingCatalog = false;
                }();
              } else {
                _catalogPlayer!.seek(Duration(milliseconds: startMs)).then((_) {
                  _isSeekingCatalog = false;
                }).catchError((e) {
                  _isSeekingCatalog = false;
                  debugPrint('LOGCAT_DEBUG_Music: Loop seek error: $e');
                });
              }
            }
          }
        }
      }
    });

    _catalogPlayer!.onPlayerStateChanged.listen((state) {
      if (!_isDisposed) {
        debugPrint('LOGCAT_DEBUG_Music: _catalogPlayer state changed to: $state');
        setState(() {
          _isMiniPlayerPlaying = state == PlayerState.playing;
          if (state == PlayerState.playing || state == PlayerState.paused || state == PlayerState.completed) {
            _isAudioLoading = false;
          }
        });
        if (_musicSheetStateSetter != null) {
          _musicSheetStateSetter!(() {});
        }

        // Auto-restart loop when song completes while trimmer is open
        if (state == PlayerState.completed && _isAudioTrimmerOpen && _selectedAudioUrl != null && !_isSeekingCatalog) {
          debugPrint('LOGCAT_DEBUG_Music: Song completed while trimmer open. Auto-restarting from trim start.');
          final startMs = (_audioTrimStart * _audioDuration.inMilliseconds).round();
          _isSeekingCatalog = true;
          () async {
            try {
              final cachedPath = await AudioCacheManager.instance.getCachedFilePath(_selectedAudioUrl!);
              if (cachedPath != null && File(cachedPath).existsSync()) {
                await _catalogPlayer!.play(DeviceFileSource(cachedPath));
              } else {
                await _catalogPlayer!.play(UrlSource(_selectedAudioUrl!));
              }
              await Future.delayed(const Duration(milliseconds: 120));
              await _catalogPlayer!.seek(Duration(milliseconds: startMs));
            } catch (e) {
              debugPrint('LOGCAT_DEBUG_Music: Auto-restart error: $e');
            }
            _isSeekingCatalog = false;
          }();
        }
      }
    });

    if (widget.initialDraft != null) {
      final draft = widget.initialDraft!;
      _selectedFilterName = draft['selectedFilterName'];
      _activeColorFilter = _getFilterByName(_selectedFilterName);
      _isMuted = draft['isMuted'] ?? false;
      
      // Load Video Clips
      if (draft['videoClips'] != null) {
        for (final c in draft['videoClips']) {
          final String? path = c['mediaPath'];
          final bool isVid = c['isVideo'] ?? (path != null
              ? !(path.toLowerCase().endsWith('.png') ||
                  path.toLowerCase().endsWith('.jpg') ||
                  path.toLowerCase().endsWith('.jpeg'))
              : true);
          
          TransitionInfo? trans;
          if (c['transitionType'] != null) {
            final int tIndex = c['transitionType'] as int;
            if (tIndex >= 0 && tIndex < TransitionType.values.length) {
              final tType = TransitionType.values[tIndex];
              if (tType != TransitionType.none) {
                final double tDur = (c['transitionDuration'] as num?)?.toDouble() ?? 0.5;
                trans = TransitionInfo(type: tType, durationSec: tDur);
              }
            }
          }

          _videoClips.add(VideoClip(
            id: c['id'],
            mediaPath: c['mediaPath'],
            mockUrl: c['mockUrl'],
            sourceDuration: Duration(milliseconds: c['sourceDurationMs'] ?? 0),
            trimStart: Duration(milliseconds: c['trimStartMs'] ?? 0),
            trimEnd: Duration(milliseconds: c['trimEndMs'] ?? 0),
            speed: c['speed'] ?? 1.0,
            isFitMode: c['isFitMode'] ?? false,
            volume: c['volume'] ?? 1.0,
            filterName: c['filterName'],
            colorFilter: _getFilterByName(c['filterName']),
            isVideo: isVid,
            transition: trans,
          ));
        }
      }
      
      // Load Audio Clips
      if (draft['audioClips'] != null) {
        for (final c in draft['audioClips']) {
          final ac = AudioClip(
            id: c['id'],
            audioName: c['audioName'] ?? '',
            artistName: c['artistName'] ?? '',
            imageUrl: c['imageUrl'],
            audioUrl: c['audioUrl'] ?? '',
            localPath: c['localPath'],
            startTime: Duration(milliseconds: c['startTimeMs'] ?? 0),
            sourceDuration: Duration(milliseconds: c['sourceDurationMs'] ?? 0),
            trimStart: Duration(milliseconds: c['trimStartMs'] ?? 0),
            duration: Duration(milliseconds: c['durationMs'] ?? 0),
            volume: c['volume'] ?? 1.0,
            audioPlayer: AudioPlayer(),
            isVoiceover: c['isVoiceover'] ?? false,
          );
          
          ac.audioPlayer.setAudioContext(AudioContext(
            android: const AudioContextAndroid(
              contentType: AndroidContentType.music,
              usageType: AndroidUsageType.media,
              audioFocus: AndroidAudioFocus.none,
            ),
            iOS: AudioContextIOS(
              category: AVAudioSessionCategory.ambient,
              options: const {},
            ),
          )).catchError((_) {});

          _audioClips.add(ac);
          if (_selectedAudioClipId == null) {
            _selectedAudioClipId = ac.id;
            _selectedAudioName = ac.audioName;
          }

          if (!ac.isVoiceover && ac.audioUrl.isNotEmpty) {
            final localFile = ac.localPath != null ? File(ac.localPath!) : null;
            if (localFile == null || !localFile.existsSync()) {
              ac.isDownloading = true;
              _getOrCreateCachedAudio(ac.audioUrl).then((path) {
                setState(() {
                  ac.localPath = path;
                  ac.isDownloading = false;
                });
                _syncAudioTracks();
              }).catchError((_) {
                setState(() {
                  ac.isDownloading = false;
                });
              });
            }
          }
        }
      }
      
      // Load Text Clips
      if (draft['textClips'] != null) {
        for (final c in draft['textClips']) {
          _textClips.add(TextClip(
            id: c['id'],
            text: c['text'] ?? '',
            startTime: Duration(milliseconds: c['startTimeMs'] ?? 0),
            duration: Duration(milliseconds: c['durationMs'] ?? 0),
            color: Color(c['colorValue'] ?? 0xFFFFFFFF),
            fontSize: c['fontSize'] ?? 28.0,
            fontFamily: c['fontFamily'] ?? 'Roboto',
            position: Offset(c['positionX'] ?? 0.33, c['positionY'] ?? 0.47),
            alignment: TextAlign.values[c['alignmentIndex'] ?? 2],
            hasBackground: c['hasBackground'] ?? false,
            effect: c['effect'] ?? 'None',
            animation: c['animation'] ?? 'None',
            rotation: c['rotation'] ?? 0.0,
            scale: c['scale'] ?? 1.0,
          ));
        }
      }
      
      // Load Stickers
      if (draft['stickers'] != null) {
        _selectedStickers.addAll(List<String>.from(draft['stickers']));
      }
      if (draft['stickerPositions'] != null) {
        for (final p in draft['stickerPositions']) {
          _stickerPositions.add(Offset(p['dx'] ?? 150.0, p['dy'] ?? 200.0));
        }
      }

      if (_videoClips.isNotEmpty) {
        _selectedVideoClipId = _videoClips.first.id;
      }
      _isInitialized = true;
      _totalTime = _formatDuration(_totalDuration);
    } else {
      if (widget.initialFilterName != null && widget.initialFilterName != 'Normal' && widget.initialFilterName != 'No effect') {
        _selectedFilterName = widget.initialFilterName;
        _activeColorFilter = _getFilterByName(widget.initialFilterName);
      }

      if (widget.initialAudio != null) {
        final song = widget.initialAudio!;
        final double rawTrim = (song['trimStart'] != null) ? (song['trimStart'] as num).toDouble() : 0.0;
        final audioClip = AudioClip(
          id: 'audio_${DateTime.now().millisecondsSinceEpoch}',
          audioName: song['audioName'] ?? song['title'] ?? song['name'] ?? 'Selected Audio',
          artistName: song['artistName'] ?? song['artist'] ?? 'Artist',
          imageUrl: song['imageUrl'] ?? song['image'],
          audioUrl: song['audioUrl'] ?? song['url'] ?? song['audio_url'] ?? 'https://www.soundhelix.com/examples/mp3/SoundHelix-Song-1.mp3',
          startTime: Duration.zero,
          sourceDuration: const Duration(seconds: 180),
          trimStart: Duration(milliseconds: (rawTrim * 1000).round()),
          duration: const Duration(seconds: 180),
          audioPlayer: AudioPlayer(),
        );

        audioClip.audioPlayer.setAudioContext(AudioContext(
          android: const AudioContextAndroid(
            contentType: AndroidContentType.music,
            usageType: AndroidUsageType.media,
            audioFocus: AndroidAudioFocus.none,
          ),
          iOS: AudioContextIOS(
            category: AVAudioSessionCategory.ambient,
            options: const {},
          ),
        )).catchError((_) {});

        if (audioClip.audioUrl.isNotEmpty) {
          audioClip.isDownloading = true;
          _getOrCreateCachedAudio(audioClip.audioUrl).then((path) {
            setState(() {
              audioClip.localPath = path;
              audioClip.isDownloading = false;
            });
            _syncAudioTracks();
          });
        }

        _audioClips.add(audioClip);
        _selectedAudioClipId = audioClip.id;
        _selectedAudioName = audioClip.audioName;
        _selectedAudioArtist = audioClip.artistName;
        _selectedAudioUrl = audioClip.audioUrl;
      }
    }

    if (!widget.isVideo) {
      if (widget.initialDraft == null) {
        final clip = VideoClip(
          id: 'clip_${DateTime.now().millisecondsSinceEpoch}',
          mediaPath: widget.mediaPath,
          mockUrl: widget.mockUrl,
          thumbnailBytes: widget.thumbnailBytes,
          sourceDuration: const Duration(seconds: 5),
          trimStart: Duration.zero,
          trimEnd: const Duration(seconds: 5),
          filterName: (widget.initialFilterName != 'Normal' && widget.initialFilterName != 'No effect') ? widget.initialFilterName : null,
          colorFilter: _getFilterByName(widget.initialFilterName),
          isVideo: false,
        );
        _videoClips.add(clip);
        _selectedVideoClipId = clip.id;
        _currentPlayingVideoClip = clip;
      }
      _isInitialized = true;
      _totalTime = _formatDuration(_totalDuration);
      _notifyRenderManager(immediate: true);
    } else {
      _initializeVideo();
    }

    _setupRenderManagerHooks();
  }

  void _setupRenderManagerHooks() {
    RenderManager.instance.rasterizeTextHook = (snap, w, h) {
      final clip = TextClip(
        id: snap.id,
        text: snap.text,
        startTime: snap.startTime,
        duration: snap.duration,
        color: Color(snap.colorValue),
        position: snap.position,
        rotation: snap.rotation,
        scale: snap.scale,
        hasBackground: snap.hasBackground,
        fontFamily: snap.fontFamily,
        animation: snap.animation,
        effect: snap.effect,
        styledRanges: (snap.styledRanges is List<StyledTextRange>) ? (snap.styledRanges as List<StyledTextRange>) : [],
      );
      return _rasterizeTextClipToPng(clip, w, h);
    };

    RenderManager.instance.rasterizeEmojiHook = (snap, idx, w, h) {
      double parentWidth = 360.0;
      double parentHeight = 640.0;
      final RenderBox? renderBox = _previewContainerKey.currentContext?.findRenderObject() as RenderBox?;
      if (renderBox != null) {
        parentWidth = renderBox.size.width;
        parentHeight = renderBox.size.height;
      }
      return _rasterizeEmojiToPng(
        emoji: snap.emoji,
        videoWidth: w,
        videoHeight: h,
        parentWidth: parentWidth,
        parentHeight: parentHeight,
        position: snap.position,
        scale: snap.scale,
        rotation: snap.rotation,
        index: idx,
      );
    };
  }

  void _notifyRenderManager({bool immediate = false}) {
    if (_isDisposed) return;
    try {
      final List<VideoClipSnapshot> videoSnapshots = _videoClips.map((c) {
        return VideoClipSnapshot(
          id: c.id,
          mediaPath: c.mediaPath ?? widget.mediaPath ?? '',
          trimStart: c.trimStart,
          trimEnd: c.trimEnd,
          sourceDuration: c.sourceDuration,
          speed: c.speed,
          volume: c.volume,
          isFitMode: c.isFitMode,
          isVideo: c.isVideo,
          scale: c.scale != 1.0 ? c.scale : _videoScale,
          rotation: c.rotation != 0.0 ? c.rotation : _videoRotation,
          offset: c.offset != Offset.zero ? c.offset : _videoOffset,
          filterName: c.filterName ?? _selectedFilterName,
          transitionType: c.transition?.type.index,
          transitionDuration: c.transition?.durationSec,
        );
      }).toList();

      final List<AudioClipSnapshot> audioSnapshots = _audioClips.map((a) {
        return AudioClipSnapshot(
          id: a.id,
          path: a.localPath ?? a.audioUrl,
          startTime: a.startTime,
          duration: a.duration,
          trimStart: a.trimStart,
          volume: a.volume,
          isVoiceover: a.isVoiceover,
        );
      }).toList();

      final List<TextClipSnapshot> textSnapshots = _textClips.map((t) {
        return TextClipSnapshot(
          id: t.id,
          text: t.text,
          startTime: t.startTime,
          duration: t.duration,
          colorValue: t.color.value,
          position: t.position,
          rotation: t.rotation,
          scale: t.scale,
          hasBackground: t.hasBackground,
          fontFamily: t.fontFamily,
          animation: t.animation,
          effect: t.effect,
          styledRanges: t.styledRanges,
        );
      }).toList();

      final List<StickerSnapshot> stickerSnapshots = [];
      for (int i = 0; i < _selectedStickers.length; i++) {
        final emoji = _selectedStickers[i];
        final pos = i < _stickerPositions.length ? _stickerPositions[i] : Offset.zero;
        final scale = i < _stickerScales.length ? _stickerScales[i] : 1.0;
        final rot = i < _stickerRotations.length ? _stickerRotations[i] : 0.0;
        stickerSnapshots.add(StickerSnapshot(
          emoji: emoji,
          position: pos,
          scale: scale,
          rotation: rot,
        ));
      }

      final snapshot = EditorProjectSnapshot(
        projectId: 'reel_${widget.mediaPath?.hashCode ?? DateTime.now().millisecondsSinceEpoch}',
        version: 0,
        videoClips: videoSnapshots,
        audioClips: audioSnapshots,
        textClips: textSnapshots,
        stickers: stickerSnapshots,
        isMuted: _isMuted,
        globalFilter: _selectedFilterName,
        globalScale: _videoScale,
        globalRotation: _videoRotation,
        globalOffset: _videoOffset,
      );

      RenderManager.instance.notifyProjectChanged(snapshot, immediate: immediate);
    } catch (e) {
      debugPrint('LOGCAT_DEBUG_FOR_EDIT: [EditReelScreen] Error notifying RenderManager: $e');
    }
  }

  Future<Uint8List?> _generateThumbnail(String videoPath) async {
    try {
      final tempDir = Directory.systemTemp.path;
      final outPath = '$tempDir/thumb_${DateTime.now().millisecondsSinceEpoch}.jpg';
      final cmd = '-y -i "$videoPath" -ss 00:00:00 -vframes 1 -f image2 "$outPath"';
      final session = await FFmpegKit.execute(cmd);
      final returnCode = await session.getReturnCode();
      if (returnCode != null && returnCode.isValueSuccess()) {
        final file = File(outPath);
        if (file.existsSync()) {
          final bytes = await file.readAsBytes();
          try { file.deleteSync(); } catch (_) {}
          return bytes;
        }
      }
    } catch (e) {
      print('Error generating video thumbnail with FFmpeg: $e');
    }
    return null;
  }

  Future<void> _initializeVideo() async {
    if (_isVideoInitializing) return;
    _isVideoInitializing = true;

    if (widget.mediaPath != null) {
      _videoController = VideoPlayerController.file(File(widget.mediaPath!));
    } else if (widget.mockUrl != null) {
      _videoController = VideoPlayerController.networkUrl(
        Uri.parse(widget.mockUrl!),
      );
    }

    if (_videoController != null) {
      try {
        await _videoController!.initialize();
        _videoController!.setLooping(false);
        _videoController!.addListener(_videoListener);

        if (_videoClips.isEmpty) {
          final clip = VideoClip(
            id: 'clip_${DateTime.now().millisecondsSinceEpoch}',
            mediaPath: widget.mediaPath,
            mockUrl: widget.mockUrl,
            thumbnailBytes: widget.thumbnailBytes,
            sourceDuration: _videoController!.value.duration,
            trimStart: Duration.zero,
            trimEnd: _videoController!.value.duration,
            filterName: (widget.initialFilterName != 'Normal' && widget.initialFilterName != 'No effect') ? widget.initialFilterName : null,
            colorFilter: _getFilterByName(widget.initialFilterName),
            isVideo: true,
          );
          _videoClips.add(clip);
          _selectedVideoClipId = clip.id;
          _currentPlayingVideoClip = clip;

          if (clip.thumbnailBytes == null && clip.mediaPath != null) {
            _generateThumbnail(clip.mediaPath!).then((bytes) {
              if (bytes != null) {
                setState(() {
                  clip.thumbnailBytes = bytes;
                });
              }
            });
          }
        } else {
          _currentPlayingVideoClip = _videoClips.first;
        }

        for (final ac in _audioClips) {
          ac.duration = _totalDuration > Duration.zero ? _totalDuration : const Duration(seconds: 15);
        }

        setState(() {
          _isInitialized = true;
          _totalTime = _formatDuration(_totalDuration);
          _isPlaying = true;
        });
        await _videoController!.play();
        _syncAudioTracks();
        _notifyRenderManager(immediate: true);
      } catch (e) {
        print('Error initializing edit video: $e');
      } finally {
        _isVideoInitializing = false;
      }
    } else {
      _isVideoInitializing = false;
    }
  }

  Map<String, dynamic> _getActiveClipAt(Duration time) {
    if (_videoClips.isEmpty) return {'clip': null, 'clipStart': Duration.zero};
    Duration accumulated = Duration.zero;
    for (final clip in _videoClips) {
      final clipEnd = accumulated + clip.timelineDuration;
      // Use strict < so the exact boundary belongs to the NEXT clip, not this one.
      // This prevents infinite seek loops when _playheadTime == clip1.end == clip2.start.
      if (time >= accumulated && time < clipEnd) {
        return {'clip': clip, 'clipStart': accumulated};
      }
      accumulated = clipEnd;
    }
    // If time >= totalDuration (or rounding error), clamp to last clip.
    return {'clip': _videoClips.last, 'clipStart': accumulated - _videoClips.last.timelineDuration};
  }

  void _videoListener() {
    if (_isDisposed || _videoController == null || !_videoController!.value.isInitialized || _isScrubbing || _isVideoInitializing || _isSeekingVideo) return;

    final active = _getActiveClipAt(_playheadTime);
    final VideoClip? clip = active['clip'];
    final Duration clipStart = active['clipStart'];
    if (clip == null) return;

    final int currentSourceMs = _videoController!.value.position.inMilliseconds;
    final int trimStartMs = clip.trimStart.inMilliseconds;
    final int trimEndMs = clip.trimEnd.inMilliseconds;

    // Detect audio focus loss: app wants to play but ExoPlayer was paused externally
    if (_isPlaying && !_videoController!.value.isPlaying && currentSourceMs < trimEndMs - 100) {
      // Video stopped mid-clip unexpectedly (e.g. audio focus loss -1). Force resume.
      _videoController!.play().catchError((_) {});
      return;
    }

    // Check if current clip has ended
    if (currentSourceMs >= trimEndMs - 10) {
      final nextPlayhead = clipStart + clip.timelineDuration;
      // Do NOT clear transition here — clear it atomically inside _playActiveVideoClip
      // to avoid a render frame with no overlay and no new controller (causing flash).
      if (nextPlayhead >= _totalDuration) {
        _playheadTime = Duration.zero;
        if (_isPlaying) {
          _playActiveVideoClip(clearTransition: true);
        } else {
          setState(() {
            _transitionProgress = 0.0;
            _activeTransitionType = null;
          });
          _seekTimeline(Duration.zero);
        }
      } else {
        _playheadTime = nextPlayhead;
        _playActiveVideoClip(clearTransition: true);
      }
    } else {
      final activeIndex = _videoClips.indexOf(clip);
      double tempTransProgress = 0.0;
      TransitionType? tempTransType;
      bool isTransitionActive = false;

      if (activeIndex != -1 && activeIndex < _videoClips.length - 1) {
        final nextClip = _videoClips[activeIndex + 1];
        if (nextClip.transition != null && nextClip.transition!.type != TransitionType.none) {
          final double transDurMs = nextClip.transition!.durationSec * 1000.0;
          final double msRemaining = (trimEndMs - currentSourceMs).toDouble();
          if (msRemaining <= transDurMs && msRemaining > 0) {
            tempTransType = nextClip.transition!.type;
            isTransitionActive = true;
            _activeTransitionType = tempTransType;
            if (nextClip.isVideo) {
              _preloadNextVideoClip(nextClip);
            }
            if (_transitionSmoothTimer == null || !_transitionSmoothTimer!.isActive) {
              final double initialProgress = 1.0 - (msRemaining / transDurMs).clamp(0.0, 1.0);
              _startTransitionSmoothTimer(tempTransType, initialProgress, msRemaining);
            }
          }
        }
      }

      if (!isTransitionActive) {
        _transitionSmoothTimer?.cancel();
      }

      final elapsedInClipMs = ((currentSourceMs - trimStartMs) / clip.speed).round();
      setState(() {
        _playheadTime = clipStart + Duration(milliseconds: elapsedInClipMs);
        _currentTime = _formatDuration(_playheadTime);
        if (!isTransitionActive) {
          _transitionProgress = 0.0;
          _activeTransitionType = null;
        } else {
          _activeTransitionType = tempTransType;
        }
      });
      _syncAudioTracks();
      _syncTimelineScrollPosition();
    }
  }

  void _syncTimelineScrollPosition() {
    if (!_isScrubbing && _timelineScrollController.hasClients) {
      final double targetOffset = (_playheadTime.inMilliseconds / 1000.0) * _pixelsPerSecond;
      _isProgrammaticScroll = true;
      _timelineScrollController.jumpTo(targetOffset);
      _isProgrammaticScroll = false;
    }
  }

  void _onTimelineScroll() {
    if (!_timelineScrollController.hasClients || _isProgrammaticScroll) return;

    if (_isPlaying) {
      _pausePlayback();
    }

    final double offset = _timelineScrollController.offset;
    final int targetMs = ((offset / _pixelsPerSecond) * 1000.0).round().clamp(0, _totalDuration.inMilliseconds);
    _seekTimeline(Duration(milliseconds: targetMs));
  }

  Future<void> _playAudioClip(AudioClip clip, int targetSourceMs) async {
    if (_isDisposed) {
      debugPrint('LOGCAT_DEBUG_Music _playAudioClip ignored: page disposed');
      return;
    }
    debugPrint('LOGCAT_DEBUG_Music _playAudioClip requested. Clip ID: ${clip.id}, audioUrl: ${clip.audioUrl}, targetSourceMs: $targetSourceMs');

    clip.audioPlayer.setAudioContext(AudioContext(
      android: const AudioContextAndroid(
        audioMode: AndroidAudioMode.normal,
        stayAwake: false,
        contentType: AndroidContentType.music,
        usageType: AndroidUsageType.media,
        audioFocus: AndroidAudioFocus.none,
      ),
      iOS: AudioContextIOS(
        category: AVAudioSessionCategory.ambient,
        options: const {},
      ),
    )).catchError((e) {
      debugPrint('LOGCAT_DEBUG_Music setAudioContext error callback: $e');
    });

    if (clip.isSourceSet) {
      if (!clip.isPlaying) {
        debugPrint('LOGCAT_DEBUG_Music Clip source already set. Resuming playback from: $targetSourceMs ms');
        clip.audioPlayer.setVolume(clip.volume * (_isAudioTrackMuted ? 0.0 : 1.0)).catchError((_) {});
        clip.audioPlayer.seek(Duration(milliseconds: targetSourceMs)).catchError((_) {});
        clip.audioPlayer.resume().then((_) {
          clip.isPlaying = true;
          debugPrint('LOGCAT_DEBUG_Music Resumed clip successfully');
        }).catchError((e) {
          debugPrint('LOGCAT_DEBUG_Music Resume clip error callback: $e');
        });
      } else {
        debugPrint('LOGCAT_DEBUG_Music Clip already playing. Seeking to: $targetSourceMs ms');
        clip.audioPlayer.seek(Duration(milliseconds: targetSourceMs)).catchError((e) {
          debugPrint('LOGCAT_DEBUG_Music Seek error callback: $e');
        });
      }
    } else {
      String urlOrPath = (clip.localPath != null && File(clip.localPath!).existsSync())
          ? clip.localPath!
          : (clip.audioUrl.isNotEmpty ? clip.audioUrl : 'https://www.soundhelix.com/examples/mp3/SoundHelix-Song-1.mp3');

      debugPrint('LOGCAT_DEBUG_Music Source path/url resolved to: $urlOrPath');
      Source source;
      if (urlOrPath.startsWith('http')) {
        final cachedPath = await AudioCacheManager.instance.getCachedFilePath(urlOrPath);
        final cachedFile = File(cachedPath ?? '');
        if (cachedPath != null && cachedFile.existsSync() && cachedFile.lengthSync() > 1000) {
          debugPrint('LOGCAT_DEBUG_Music Cache hit! Playing from cached file: $cachedPath');
          source = DeviceFileSource(cachedFile.path);
        } else {
          debugPrint('LOGCAT_DEBUG_Music Cache miss! Playing directly from URL source: $urlOrPath');
          source = UrlSource(urlOrPath);
          debugPrint('LOGCAT_DEBUG_Music Triggering AudioCacheManager to pre-cache timeline audio: $urlOrPath');
          AudioCacheManager.instance.preCacheTrack(urlOrPath).then((path) {
            if (path != null) {
              debugPrint('LOGCAT_DEBUG_Music Pre-caching completed by AudioCacheManager. Path: $path');
            }
          }).catchError((e) {
            debugPrint('LOGCAT_DEBUG_Music Pre-caching error: $e');
          });
        }
      } else {
        debugPrint('LOGCAT_DEBUG_Music Playing local file: $urlOrPath');
        source = DeviceFileSource(urlOrPath);
      }

      clip.isPlayerLoading = false;
      clip.isDownloading = false;
      clip.isSourceSet = true;
      clip.isPlaying = true;

      try {
        debugPrint('LOGCAT_DEBUG_Music Setting source on player...');
        await clip.audioPlayer.setSource(source);
        await clip.audioPlayer.setVolume(clip.volume * (_isAudioTrackMuted ? 0.0 : 1.0));
        if (targetSourceMs > 0) {
          debugPrint('LOGCAT_DEBUG_Music Seeking to targetSourceMs: $targetSourceMs ms');
          await clip.audioPlayer.seek(Duration(milliseconds: targetSourceMs));
        }
        debugPrint('LOGCAT_DEBUG_Music Playback starting...');
        await clip.audioPlayer.resume();
        debugPrint('LOGCAT_DEBUG_Music Playback started');
      } catch (e) {
        debugPrint('LOGCAT_DEBUG_Music Error setting source or starting playback: $e');
      }
    }
  }

  void _syncAudioTracks() {
    if (_isDisposed) return;

    for (final clip in _audioClips) {
      final clipEnd = clip.startTime + clip.duration;
      final bool inRange = _playheadTime >= clip.startTime && _playheadTime <= clipEnd;

      if (inRange && _isPlaying) {
        final elapsedInClip = _playheadTime - clip.startTime;
        final targetSourceMs = clip.trimStart.inMilliseconds + elapsedInClip.inMilliseconds;

        if (clip.isPlayerLoading) {
          if (clip.isPlaying) {
            clip.audioPlayer.pause().catchError((_) {});
            clip.isPlaying = false;
          }
          continue;
        }

        if (!clip.isPlaying) {
          _playAudioClip(clip, targetSourceMs);
        } else {
          // Check position drift
          clip.audioPlayer.getCurrentPosition().then((pos) {
            if (pos != null && !clip.isPlayerLoading) {
              final drift = (pos.inMilliseconds - targetSourceMs).abs();
              if (drift > 250 && !_isDisposed) {
                clip.audioPlayer.seek(Duration(milliseconds: targetSourceMs)).catchError((_) {});
              }
            }
          }).catchError((_) {});
        }
      } else {
        if (clip.isPlaying) {
          clip.audioPlayer.pause().catchError((_) {});
          clip.isPlaying = false;
        }
      }
    }
  }

  void _pauseAllAudioClips() {
    for (final clip in _audioClips) {
      if (clip.isPlaying) {
        clip.audioPlayer.pause().catchError((_) {});
        clip.isPlaying = false;
      }
    }
  }

  Future<void> _preloadNextVideoClip(VideoClip clip) async {
    if (_preloadedVideoClipId == clip.id || _isPreloadingNextVideo || _isDisposed) return;
    _isPreloadingNextVideo = true;
    _preloadedVideoClipId = clip.id;
    
    VideoPlayerController? controller;
    if (clip.mediaPath != null) {
      controller = VideoPlayerController.file(File(clip.mediaPath!));
    } else if (clip.mockUrl != null) {
      controller = VideoPlayerController.networkUrl(Uri.parse(clip.mockUrl!));
    }
    
    if (controller != null) {
      try {
        await controller.initialize();
        await controller.seekTo(clip.trimStart);
        await controller.setVolume(clip.volume * (_isMuted ? 0.0 : 1.0));
        await controller.setPlaybackSpeed(clip.speed);
        if (_isPlaying && !_isDisposed) {
          await controller.play();
        }
        if (!_isDisposed && _preloadedVideoClipId == clip.id) {
          _preloadedVideoController = controller;
        } else {
          controller.dispose();
        }
      } catch (e) {
        print('Error preloading next video clip: $e');
        controller.dispose();
      }
    }
    _isPreloadingNextVideo = false;
  }

  Future<void> _playActiveVideoClip({bool clearTransition = false, bool forceInit = false}) async {
    if (_isDisposed || _isVideoInitializing || _isSeekingVideo) return;
    if (!_isPlaying && !forceInit) return;

    final active = _getActiveClipAt(_playheadTime);
    final VideoClip? clip = active['clip'];
    final Duration clipStart = active['clipStart'];

    if (clip == null) return;

    if (!clip.isVideo) {
      _isVideoInitializing = false;
      setState(() {
        _selectedVideoClipId = clip.id;
        _currentPlayingVideoClip = clip;
        _isFitMode = clip.isFitMode;
        _videoOffset = clip.offset;
        _videoScale = clip.scale;
        _videoRotation = clip.rotation;
        if (clearTransition) {
          _transitionProgress = 0.0;
          _activeTransitionType = null;
        }
      });
      if (_videoController != null) {
        _videoController!.removeListener(_videoListener);
        await _videoController!.pause();
        await _videoController!.dispose();
        _videoController = null;
      }
      _startPlaybackTimer();
      return;
    }

    final bool isSameSource = _videoController != null &&
        _currentPlayingVideoClip != null &&
        _currentPlayingVideoClip!.isVideo &&
        ((clip.mediaPath != null && clip.mediaPath == _currentPlayingVideoClip!.mediaPath) ||
         (clip.mockUrl != null && clip.mockUrl == _currentPlayingVideoClip!.mockUrl));

    if (!isSameSource) {
      if (_preloadedVideoController != null && _preloadedVideoClipId == clip.id) {
        final preloaded = _preloadedVideoController!;
        if (_videoController != null) {
          _videoController!.removeListener(_videoListener);
          _videoController!.pause();
          _videoController!.dispose();
        }
        // Step 1: Swap the main controller but KEEP the transition overlay alive at
        // progress=1.0 so it covers the VideoPlayer while it warms up its first frame.
        // Point _preloadedVideoController at the SAME new controller so the overlay
        // widget still renders live video (not a thumbnail).
        setState(() {
          _videoController = preloaded;
          // Keep _preloadedVideoController = preloaded (same ref) so overlay shows live video
          _preloadedVideoController = preloaded;
          _preloadedVideoClipId = clip.id;
          _selectedVideoClipId = clip.id;
          _currentPlayingVideoClip = clip;
          _isFitMode = clip.isFitMode;
          _videoOffset = clip.offset;
          _videoScale = clip.scale;
          _videoRotation = clip.rotation;
          _isVideoInitializing = false;
          _isInitialized = true;
          // Keep _activeTransitionType and set progress=1.0 so overlay stays fully covering
          if (clearTransition && _activeTransitionType != null) {
            _transitionProgress = 1.0;
            _isHoldingTransitionOverlay = true;
          }
        });
        _videoController!.addListener(_videoListener);
        if (_isPlaying && !_isDisposed) {
          _videoController!.play().catchError((_) {});
        }
        // Step 2: After 2 render frames the VideoPlayer has painted real pixels.
        // Now we safely clear the overlay — no thumbnail flash.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!_isDisposed && mounted) {
              setState(() {
                _preloadedVideoController = null;
                _preloadedVideoClipId = null;
                _transitionProgress = 0.0;
                _activeTransitionType = null;
                _isHoldingTransitionOverlay = false;
              });
            }
          });
        });
        return;
      }

      setState(() {
        _selectedVideoClipId = clip.id;
        _currentPlayingVideoClip = clip;
        _isFitMode = clip.isFitMode;
        _videoOffset = clip.offset;
        _videoScale = clip.scale;
        _videoRotation = clip.rotation;
        _isVideoInitializing = true;
      });
      if (_videoController != null) {
        _videoController!.removeListener(_videoListener);
        _videoController!.pause();
        _videoController!.dispose();
        _videoController = null;
      }

      if (clip.mediaPath != null) {
        _videoController = VideoPlayerController.file(File(clip.mediaPath!));
      } else if (clip.mockUrl != null) {
        _videoController = VideoPlayerController.networkUrl(
          Uri.parse(clip.mockUrl!),
        );
      }

      if (_videoController != null) {
        try {
          await _videoController!.initialize();
          _videoController!.setLooping(false);
          _videoController!.addListener(_videoListener);
          _videoController!.setVolume(clip.volume * (_isMuted ? 0.0 : 1.0));
          _videoController!.setPlaybackSpeed(clip.speed);
          setState(() {
            _isFitMode = clip.isFitMode;
            _videoOffset = clip.offset;
            _videoScale = clip.scale;
            _videoRotation = clip.rotation;
          });
        } catch (e) {
          print('Error switching video clip: $e');
        } finally {
          setState(() {
            _isVideoInitializing = false;
          });
        }
      } else {
        setState(() {
          _isVideoInitializing = false;
        });
      }
    } else {
      setState(() {
        _selectedVideoClipId = clip.id;
        _currentPlayingVideoClip = clip;
        _isFitMode = clip.isFitMode;
        _videoOffset = clip.offset;
        _videoScale = clip.scale;
        _videoRotation = clip.rotation;
      });
      if (_videoController != null) {
        _videoController!.setVolume(clip.volume * (_isMuted ? 0.0 : 1.0));
        _videoController!.setPlaybackSpeed(clip.speed);
      }
    }

    if (_videoController != null && !_isDisposed && !_isVideoInitializing) {
      _isSeekingVideo = true;
      try {
        final elapsedInClip = _playheadTime - clipStart;
        final targetSourceMs = clip.trimStart.inMilliseconds + (elapsedInClip.inMilliseconds * clip.speed).round();

        if (_isPlaying) {
          final int currentSourceMs = _videoController!.value.position.inMilliseconds;
          if ((currentSourceMs - targetSourceMs).abs() > 250) {
            _videoController!.seekTo(Duration(milliseconds: targetSourceMs)).then((_) {
              if (_isPlaying && !_isDisposed) {
                _videoController!.play().catchError((_) {});
              }
            });
          } else {
            _videoController!.play().catchError((_) {});
          }
        } else {
          _videoController!.seekTo(Duration(milliseconds: targetSourceMs));
        }
      } catch (e) {
        print('Error seeking during playActiveVideoClip: $e');
      } finally {
        _isSeekingVideo = false;
      }
    }
  }

  void _seekTimeline(Duration targetTime) {
    setState(() {
      final int ms = targetTime.inMilliseconds.clamp(0, _totalDuration.inMilliseconds);
      _playheadTime = Duration(milliseconds: ms);
      _currentTime = _formatDuration(_playheadTime);
    });

    final active = _getActiveClipAt(_playheadTime);
    final VideoClip? clip = active['clip'];
    final Duration clipStart = active['clipStart'];

    if (clip != null) {
      final elapsedInClip = _playheadTime - clipStart;
      final targetSourceMs = clip.trimStart.inMilliseconds + (elapsedInClip.inMilliseconds * clip.speed).round();
      
      final bool isSameSource = _videoController != null &&
          _currentPlayingVideoClip != null &&
          _currentPlayingVideoClip!.isVideo &&
          ((clip.mediaPath != null && clip.mediaPath == _currentPlayingVideoClip!.mediaPath) ||
           (clip.mockUrl != null && clip.mockUrl == _currentPlayingVideoClip!.mockUrl));

      if (_currentPlayingVideoClip?.id != clip.id) {
        setState(() {
          _selectedVideoClipId = clip.id;
          _currentPlayingVideoClip = clip;
          _isFitMode = clip.isFitMode;
          _videoOffset = clip.offset;
          _videoScale = clip.scale;
          _videoRotation = clip.rotation;
        });
      }

      if (clip.isVideo) {
        if (isSameSource && !_isVideoInitializing) {
          if (_videoController != null) {
            _videoController!.seekTo(Duration(milliseconds: targetSourceMs));
          }
        } else if (!_isVideoInitializing) {
          _playActiveVideoClip(forceInit: true);
        }
      } else {
        if (_videoController != null) {
          _videoController!.removeListener(_videoListener);
          _videoController!.pause();
          _videoController!.dispose();
          _videoController = null;
        }
      }
    }

    for (final clip in _audioClips) {
      final clipEnd = clip.startTime + clip.duration;
      if (_playheadTime >= clip.startTime && _playheadTime <= clipEnd) {
        final elapsedInClip = _playheadTime - clip.startTime;
        final targetSourceMs = clip.trimStart.inMilliseconds + elapsedInClip.inMilliseconds;
        
        if (clip.isDownloading || clip.isPlayerLoading) {
          if (clip.isPlaying) {
            clip.audioPlayer.pause().catchError((_) {});
            clip.isPlaying = false;
          }
          continue;
        }

        if (_isPlaying) {
          _playAudioClip(clip, targetSourceMs);
        } else {
          if (clip.isSourceSet) {
            clip.audioPlayer.seek(Duration(milliseconds: targetSourceMs)).catchError((_) {});
          } else {
            final source = clip.localPath != null ? DeviceFileSource(clip.localPath!) : UrlSource(clip.audioUrl);
            clip.isPlayerLoading = true;
            clip.audioPlayer.setSource(source).then((_) {
              clip.isPlayerLoading = false;
              clip.isSourceSet = true;
              clip.audioPlayer.setVolume(clip.volume * (_isAudioTrackMuted ? 0.0 : 1.0)).catchError((_) {});
              clip.audioPlayer.seek(Duration(milliseconds: targetSourceMs)).catchError((_) {});
            }).catchError((_) {
              clip.isPlayerLoading = false;
            });
          }
        }
      } else {
        if (clip.isPlaying) {
          clip.audioPlayer.pause().catchError((_) {});
          clip.isPlaying = false;
        }
      }
    }
  }

  String _formatDuration(Duration duration) {
    String minutes = duration.inMinutes.toString();
    String seconds = (duration.inSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  void _pausePlayback() {
    if (_isPlaying) {
      setState(() {
        _isPlaying = false;
      });
      _playbackTimer?.cancel();
      _videoController?.pause();
      _pauseAllAudioClips();
    }
  }

  void _togglePlayback() {
    if (_videoClips.isEmpty) return;

    if (_isPlaying) {
      _pausePlayback();
    } else {
      _isPlaying = true;
      if (_playheadTime >= _totalDuration) {
        _playheadTime = Duration.zero;
      }
      
      final active = _getActiveClipAt(_playheadTime);
      final VideoClip? clip = active['clip'];
      final bool activeIsVideo = clip?.isVideo ?? widget.isVideo;

      if (activeIsVideo) {
        _playActiveVideoClip();
      } else {
        _startPlaybackTimer();
      }
      _syncAudioTracks();
    }
    setState(() {});
  }

  Timer? _playbackTimer;
  void _startPlaybackTimer() {
    _playbackTimer?.cancel();
    _playbackTimer = Timer.periodic(const Duration(milliseconds: 30), (timer) {
      if (_isDisposed || !_isPlaying) {
        timer.cancel();
        return;
      }
      
      final active = _getActiveClipAt(_playheadTime);
      final VideoClip? clip = active['clip'];
      final Duration clipStart = active['clipStart'];
      if (clip != null && clip.isVideo) {
        timer.cancel();
        // Pass clearTransition:true so _playActiveVideoClip keeps the overlay alive
        // for 2 render frames while the VideoPlayer warms up its surface.
        _playActiveVideoClip(clearTransition: true);
        return;
      }

      setState(() {
        _playheadTime += const Duration(milliseconds: 30);
        if (_playheadTime >= _totalDuration) {
          if (_isVoiceRecording) {
            _playheadTime = _totalDuration;
            _pausePlayback();
          } else {
            _playheadTime = Duration.zero;
            _pauseAllAudioClips();
            _activeTransitionType = null;
            _transitionProgress = 0.0;
          }
        }

        final currentActive = _getActiveClipAt(_playheadTime);
        final VideoClip? activeClipNow = currentActive['clip'];
        if (activeClipNow != null && activeClipNow.id != _currentPlayingVideoClip?.id) {
          _currentPlayingVideoClip = activeClipNow;
          _selectedVideoClipId = activeClipNow.id;
          _isFitMode = activeClipNow.isFitMode;
          _videoOffset = activeClipNow.offset;
          _videoScale = activeClipNow.scale;
          _videoRotation = activeClipNow.rotation;
        }

        if (clip != null) {
          final activeIndex = _videoClips.indexOf(clip);
          if (activeIndex != -1 && activeIndex < _videoClips.length - 1) {
            final nextClip = _videoClips[activeIndex + 1];
            if (nextClip.transition != null && nextClip.transition!.type != TransitionType.none) {
              final double transDurMs = nextClip.transition!.durationSec * 1000.0;
              final double elapsedInClipMs = (_playheadTime - clipStart).inMilliseconds.toDouble();
              final double msRemaining = clip.timelineDuration.inMilliseconds - elapsedInClipMs;
              if (msRemaining <= transDurMs && msRemaining > 0) {
                _activeTransitionType = nextClip.transition!.type;
                _transitionProgress = (1.0 - (msRemaining / transDurMs)).clamp(0.0, 1.0);
                if (nextClip.isVideo) {
                  _preloadNextVideoClip(nextClip);
                }
              } else if (msRemaining <= 0 && nextClip.isVideo) {
                // Image clip ended with a transition to a video.
                // Keep overlay fully opaque and retain the transition type.
                _activeTransitionType = nextClip.transition!.type;
                _transitionProgress = 1.0;
              } else {
                _activeTransitionType = null;
                _transitionProgress = 0.0;
              }
            } else {
              _activeTransitionType = null;
              _transitionProgress = 0.0;
            }
          } else {
            _activeTransitionType = null;
            _transitionProgress = 0.0;
          }
        }
        _currentTime = _formatDuration(_playheadTime);
      });
      _syncAudioTracks();
      _syncTimelineScrollPosition();
    });
  }

  void _startTransitionSmoothTimer(TransitionType type, double initialProgress, double durationMs) {
    _transitionSmoothTimer?.cancel();
    _activeTransitionType = type;
    final startTime = DateTime.now();
    _transitionSmoothTimer = Timer.periodic(const Duration(milliseconds: 16), (timer) {
      if (!_isPlaying || _activeTransitionType == null) {
        timer.cancel();
        return;
      }
      final elapsed = DateTime.now().difference(startTime).inMilliseconds;
      final progress = (initialProgress + (elapsed / durationMs)).clamp(0.0, 1.0);
      setState(() {
        _transitionProgress = progress;
      });
      if (progress >= 1.0) {
        timer.cancel();
      }
    });
  }

  void _openTextDialog({TextClip? clip}) {
    _slideController.reverse();
    setState(() {
      _wasInTimelineModeBeforeEditing = _isTimelineMode;
      _isTimelineMode = false;
      if (clip == null) {
        final newClip = TextClip(
          id: 'text_${DateTime.now().millisecondsSinceEpoch}',
          text: '',
          startTime: _playheadTime,
          duration: const Duration(seconds: 4),
          position: const Offset(0.22, 0.40),
          color: Colors.white,
          fontSize: 28.0,
          fontFamily: 'Modern',
          hasBackground: false,
          effect: 'None',
          animation: 'None',
          alignment: TextAlign.center,
        );
        _textClips.add(newClip);
        clip = newClip;
      }
      final targetClip = clip!;
      _editingTextClip = targetClip;
      _currentStyledRanges = targetClip.styledRanges.map((r) => StyledTextRange(
        start: r.start,
        end: r.end,
        color: r.color,
        fontFamily: r.fontFamily,
        fontSize: r.fontSize,
        fontWeight: r.fontWeight,
        fontStyle: r.fontStyle,
        hasBackground: r.hasBackground,
      )).toList();
      _textEditingController.styledRanges = List.from(_currentStyledRanges);
      _textEditingController.text = targetClip.text;
      _selectedTextColor = targetClip.color;
      _selectedTextSize = targetClip.fontSize;
      _selectedFontFamily = targetClip.fontFamily;
      _selectedTextHasBg = targetClip.hasBackground;
      _selectedTextAlign = targetClip.alignment;
      _selectedTextEffect = targetClip.effect;
      _selectedTextAnimation = targetClip.animation;
      _textEditingController.baseFontFamily = _selectedFontFamily;
      _textEditingController.globalEffect = _selectedTextEffect;
      _textEditingController.baseStyle = _getTextStyle(
        _selectedFontFamily,
        _selectedTextSize,
        _selectedTextHasBg
            ? (_selectedTextColor == Colors.white || _selectedTextColor == Colors.yellow
                ? Colors.black
                : Colors.white)
            : _selectedTextColor,
        effect: _selectedTextEffect,
      );
      _activeTextPanel = 'keyboard';
      _isTextEditingActive = true;
    });
    _textFocusNode.requestFocus();
  }

  void _cycleAlignment() {
    setState(() {
      if (_selectedTextAlign == TextAlign.center) {
        _selectedTextAlign = TextAlign.left;
      } else if (_selectedTextAlign == TextAlign.left) {
        _selectedTextAlign = TextAlign.right;
      } else {
        _selectedTextAlign = TextAlign.center;
      }
    });
  }

  Future<void> _addAudioClipToTimeline(String title, String artist, String? imgUrl, String url) async {
    final clipId = 'audio_${DateTime.now().millisecondsSinceEpoch}';
    final newClip = AudioClip(
      id: clipId,
      audioName: title,
      artistName: artist,
      imageUrl: imgUrl,
      audioUrl: url,
      startTime: _playheadTime,
      sourceDuration: const Duration(seconds: 30),
      trimStart: Duration.zero,
      duration: const Duration(seconds: 15),
      audioPlayer: AudioPlayer(),
    );

    newClip.audioPlayer.setAudioContext(AudioContext(
      android: const AudioContextAndroid(
        contentType: AndroidContentType.music,
        usageType: AndroidUsageType.media,
        audioFocus: AndroidAudioFocus.none,
      ),
      iOS: AudioContextIOS(
        category: AVAudioSessionCategory.ambient,
        options: const {},
      ),
    )).catchError((_) {});

    setState(() {
      newClip.isDownloading = true;
      _audioClips.add(newClip);
      _selectedAudioClipId = clipId;
      _isMusicOpen = false;
      if (!_isTimelineMode) _slideController.reverse();
    });

    try {
      final localPath = await _getOrCreateCachedAudio(url);
      setState(() {
        newClip.localPath = localPath;
        newClip.isDownloading = false;
      });
      _syncAudioTracks();
    } catch (e) {
      setState(() {
        newClip.isDownloading = false;
      });
      _syncAudioTracks();
    }
  }

  void _deleteSelectedItem() {
    setState(() {
      if (_selectedVideoClipId != null && _videoClips.length > 1) {
        _videoClips.removeWhere((c) => c.id == _selectedVideoClipId);
        _selectedVideoClipId = _videoClips.first.id;
        _playActiveVideoClip();
      } else if (_selectedAudioClipId != null) {
        final clip = _audioClips.firstWhere((c) => c.id == _selectedAudioClipId);
        final p = clip.audioPlayer;
        p.stop().catchError((_) {}).then((_) => p.dispose().catchError((_) {}));
        _audioClips.removeWhere((c) => c.id == _selectedAudioClipId);
        _selectedAudioClipId = null;
      } else if (_selectedTextClipId != null) {
        _textClips.removeWhere((c) => c.id == _selectedTextClipId);
        _selectedTextClipId = null;
      }
      _totalTime = _formatDuration(_totalDuration);
    });
    _notifyRenderManager(immediate: true);
  }

  void _cutSelectedItem() {
    if (_selectedVideoClipId != null) {
      final clipIndex = _videoClips.indexWhere((c) => c.id == _selectedVideoClipId);
      if (clipIndex != -1) {
        final clip = _videoClips[clipIndex];
        final int clipDurationMs = clip.timelineDuration.inMilliseconds;
        const int minGuardMs = 500;

        // Clip must be at least 2x guard (1 second) to be splittable
        if (clipDurationMs < minGuardMs * 2) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Clip is too short to split'),
              duration: Duration(seconds: 1),
            ),
          );
          return;
        }

        // Pause playback before splitting to avoid MediaCodec race conditions
        final bool wasPlaying = _isPlaying;
        if (_isPlaying) {
          _togglePlayback();
        }

        // Calculate the timeline start of the *selected* clip
        Duration clipStart = Duration.zero;
        for (int i = 0; i < clipIndex; i++) {
          clipStart += _videoClips[i].timelineDuration;
        }

        // Determine the split point
        final clipEndTime = clipStart + clip.timelineDuration;
        Duration splitPlayhead = _playheadTime;

        // If playhead is outside the selected clip, use the midpoint
        if (splitPlayhead < clipStart || splitPlayhead >= clipEndTime) {
          splitPlayhead = clipStart + Duration(milliseconds: clipDurationMs ~/ 2);
        }

        // Clamp the split point to stay within the safe zone (500ms from each edge)
        int elapsedMs = (splitPlayhead - clipStart).inMilliseconds;
        elapsedMs = elapsedMs.clamp(minGuardMs, clipDurationMs - minGuardMs);

        final splitSourceMs = clip.trimStart.inMilliseconds + (elapsedMs * clip.speed).round();
        
        final leftClip = VideoClip(
          id: 'clip_split_L_${DateTime.now().millisecondsSinceEpoch}',
          mediaPath: clip.mediaPath,
          mockUrl: clip.mockUrl,
          thumbnailBytes: clip.thumbnailBytes,
          sourceDuration: clip.sourceDuration,
          trimStart: clip.trimStart,
          trimEnd: Duration(milliseconds: splitSourceMs),
          speed: clip.speed,
          isFitMode: clip.isFitMode,
          volume: clip.volume,
          filterName: clip.filterName,
          colorFilter: clip.colorFilter,
          isVideo: clip.isVideo,
        );

        final rightClip = VideoClip(
          id: 'clip_split_R_${DateTime.now().millisecondsSinceEpoch}',
          mediaPath: clip.mediaPath,
          mockUrl: clip.mockUrl,
          thumbnailBytes: clip.thumbnailBytes,
          sourceDuration: clip.sourceDuration,
          trimStart: Duration(milliseconds: splitSourceMs),
          trimEnd: clip.trimEnd,
          speed: clip.speed,
          isFitMode: clip.isFitMode,
          volume: clip.volume,
          filterName: clip.filterName,
          colorFilter: clip.colorFilter,
          isVideo: clip.isVideo,
        );

        setState(() {
          _videoClips.removeAt(clipIndex);
          _videoClips.insert(clipIndex, leftClip);
          _videoClips.insert(clipIndex + 1, rightClip);
          _selectedVideoClipId = rightClip.id;
          _totalTime = _formatDuration(_totalDuration);
        });
        _playActiveVideoClip();
      }
    } else if (_selectedAudioClipId != null) {
      final clipIndex = _audioClips.indexWhere((c) => c.id == _selectedAudioClipId);
      if (clipIndex != -1) {
        final clip = _audioClips[clipIndex];
        final int clipDurationMs = clip.duration.inMilliseconds;
        const int minGuardMs = 500;

        // Clip must be at least 2x guard (1 second) to be splittable
        if (clipDurationMs < minGuardMs * 2) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Audio clip is too short to split'),
              duration: Duration(seconds: 1),
            ),
          );
          return;
        }

        // If the playhead is outside the selected audio clip, use the midpoint
        final clipEndTime = clip.startTime + clip.duration;
        Duration splitPlayhead = _playheadTime;
        if (splitPlayhead < clip.startTime || splitPlayhead >= clipEndTime) {
          splitPlayhead = clip.startTime + Duration(milliseconds: clipDurationMs ~/ 2);
        }

        // Clamp the split point to stay within the safe zone
        int elapsedMs = (splitPlayhead - clip.startTime).inMilliseconds;
        elapsedMs = elapsedMs.clamp(minGuardMs, clipDurationMs - minGuardMs);

        {
          final leftClip = AudioClip(
            id: 'audio_split_L_${DateTime.now().millisecondsSinceEpoch}',
            audioName: '${clip.audioName} (Part 1)',
            artistName: clip.artistName,
            imageUrl: clip.imageUrl,
            audioUrl: clip.audioUrl,
            localPath: clip.localPath,
            startTime: clip.startTime,
            sourceDuration: clip.sourceDuration,
            trimStart: clip.trimStart,
            duration: Duration(milliseconds: elapsedMs),
            volume: clip.volume,
            audioPlayer: AudioPlayer(),
          );
          leftClip.audioPlayer.setAudioContext(AudioContext(
            android: const AudioContextAndroid(
              contentType: AndroidContentType.music,
              usageType: AndroidUsageType.media,
              audioFocus: AndroidAudioFocus.none,
            ),
            iOS: AudioContextIOS(
              category: AVAudioSessionCategory.ambient,
              options: const {},
            ),
          )).catchError((_) {});

          final rightClip = AudioClip(
            id: 'audio_split_R_${DateTime.now().millisecondsSinceEpoch}',
            audioName: '${clip.audioName} (Part 2)',
            artistName: clip.artistName,
            imageUrl: clip.imageUrl,
            audioUrl: clip.audioUrl,
            localPath: clip.localPath,
            startTime: clip.startTime + Duration(milliseconds: elapsedMs),
            sourceDuration: clip.sourceDuration,
            trimStart: clip.trimStart + Duration(milliseconds: elapsedMs),
            duration: clip.duration - Duration(milliseconds: elapsedMs),
            volume: clip.volume,
            audioPlayer: AudioPlayer(),
          );
          rightClip.audioPlayer.setAudioContext(AudioContext(
            android: const AudioContextAndroid(
              contentType: AndroidContentType.music,
              usageType: AndroidUsageType.media,
              audioFocus: AndroidAudioFocus.none,
            ),
            iOS: AudioContextIOS(
              category: AVAudioSessionCategory.ambient,
              options: const {},
            ),
          )).catchError((_) {});

          setState(() {
            final p = clip.audioPlayer;
            p.stop().catchError((_) {}).then((_) => p.dispose().catchError((_) {}));
            _audioClips.removeAt(clipIndex);
            _audioClips.insert(clipIndex, leftClip);
            _audioClips.insert(clipIndex + 1, rightClip);
            _selectedAudioClipId = rightClip.id;
          });
          _syncAudioTracks();
        }
      }
    } else if (_selectedTextClipId != null) {
      final clipIndex = _textClips.indexWhere((c) => c.id == _selectedTextClipId);
      if (clipIndex != -1) {
        final clip = _textClips[clipIndex];
        final int clipDurationMs = clip.duration.inMilliseconds;
        const int minGuardMs = 500;

        // Clip must be at least 2x guard (1 second) to be splittable
        if (clipDurationMs < minGuardMs * 2) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Text clip is too short to split'),
              duration: Duration(seconds: 1),
            ),
          );
          return;
        }

        // If the playhead is outside the selected text clip, use the midpoint
        final clipEndTime = clip.startTime + clip.duration;
        Duration splitPlayhead = _playheadTime;
        if (splitPlayhead < clip.startTime || splitPlayhead >= clipEndTime) {
          splitPlayhead = clip.startTime + Duration(milliseconds: clipDurationMs ~/ 2);
        }

        // Clamp the split point to stay within the safe zone
        int elapsedMs = (splitPlayhead - clip.startTime).inMilliseconds;
        elapsedMs = elapsedMs.clamp(minGuardMs, clipDurationMs - minGuardMs);

        final leftClip = TextClip(
          id: 'text_split_L_${DateTime.now().millisecondsSinceEpoch}',
          text: clip.text,
          startTime: clip.startTime,
          duration: Duration(milliseconds: elapsedMs),
          color: clip.color,
          fontSize: clip.fontSize,
          fontFamily: clip.fontFamily,
          position: clip.position,
          alignment: clip.alignment,
          hasBackground: clip.hasBackground,
          effect: clip.effect,
          animation: clip.animation,
          rotation: clip.rotation,
          scale: clip.scale,
        );

        final rightClip = TextClip(
          id: 'text_split_R_${DateTime.now().millisecondsSinceEpoch}',
          text: clip.text,
          startTime: clip.startTime + Duration(milliseconds: elapsedMs),
          duration: clip.duration - Duration(milliseconds: elapsedMs),
          color: clip.color,
          fontSize: clip.fontSize,
          fontFamily: clip.fontFamily,
          position: clip.position,
          alignment: clip.alignment,
          hasBackground: clip.hasBackground,
          effect: clip.effect,
          animation: clip.animation,
          rotation: clip.rotation,
          scale: clip.scale,
        );

        setState(() {
          _textClips.removeAt(clipIndex);
          _textClips.insert(clipIndex, leftClip);
          _textClips.insert(clipIndex + 1, rightClip);
          _selectedTextClipId = rightClip.id;
        });
      }
    }
    _notifyRenderManager(immediate: true);
  }

  void _showVolumeSlider() {
    double currentVol = 1.0;
    if (_selectedVideoClipId != null) {
      final clip = _videoClips.firstWhere((c) => c.id == _selectedVideoClipId);
      currentVol = clip.volume;
    } else if (_selectedAudioClipId != null) {
      final clip = _audioClips.firstWhere((c) => c.id == _selectedAudioClipId);
      currentVol = clip.volume;
    }

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1C1C1E),
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) => Container(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Adjust Volume', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
              const SizedBox(height: 16),
              Slider(
                value: currentVol,
                onChangeEnd: (_) {
                  _notifyRenderManager();
                },
                onChanged: (val) {
                  setModalState(() {
                    currentVol = val;
                  });
                  setState(() {
                    if (_selectedVideoClipId != null) {
                      final clip = _videoClips.firstWhere((c) => c.id == _selectedVideoClipId);
                      clip.volume = val;
                      _videoController?.setVolume(val * (_isMuted ? 0.0 : 1.0));
                    } else if (_selectedAudioClipId != null) {
                      final clip = _audioClips.firstWhere((c) => c.id == _selectedAudioClipId);
                      clip.volume = val;
                      clip.audioPlayer.setVolume(val * (_isAudioTrackMuted ? 0.0 : 1.0));
                    }
                  });
                },
              ),
              Text('${(currentVol * 100).round()}%', style: const TextStyle(color: Colors.white70)),
            ],
          ),
        ),
      ),
    );
  }

  void _showSpeedSlider() {
    if (_selectedVideoClipId == null) return;
    final clip = _videoClips.firstWhere((c) => c.id == _selectedVideoClipId);
    double currentSpeed = clip.speed;

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1C1C1E),
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) => Container(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Adjust Playback Speed', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [0.5, 1.0, 1.5, 2.0].map((s) {
                  final isSel = currentSpeed == s;
                  return ElevatedButton(
                    onPressed: () {
                      setModalState(() {
                        currentSpeed = s;
                      });
                      setState(() {
                        clip.speed = s;
                        _totalTime = _formatDuration(_totalDuration);
                      });
                      if (_selectedVideoClipId == clip.id) {
                        _videoController?.setPlaybackSpeed(s);
                      }
                      _notifyRenderManager(immediate: true);
                      Navigator.pop(context);
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: isSel ? Colors.white : Colors.white12,
                      foregroundColor: isSel ? Colors.black : Colors.white,
                    ),
                    child: Text('${s}x'),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _addVideoClip() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1C1C1E),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (context) => Container(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Add Video Clip',
              style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            ListTile(
              leading: const Icon(Icons.video_collection_rounded, color: Colors.blue),
              title: const Text('Oceans (Mock Clip)', style: TextStyle(color: Colors.white)),
              subtitle: const Text('5 seconds duration', style: TextStyle(color: Colors.white54)),
              onTap: () {
                _appendMockVideoClip('https://vjs.zencdn.net/v/oceans.mp4', const Duration(seconds: 5));
                Navigator.pop(context);
              },
            ),
            ListTile(
              leading: const Icon(Icons.video_library_rounded, color: Colors.green),
              title: const Text('Forest Stream (Mock Clip)', style: TextStyle(color: Colors.white)),
              subtitle: const Text('8 seconds duration', style: TextStyle(color: Colors.white54)),
              onTap: () {
                _appendMockVideoClip('https://assets.mixkit.co/videos/preview/mixkit-forest-stream-in-the-sunlight-529-large.mp4', const Duration(seconds: 8));
                Navigator.pop(context);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _appendMockVideoClip(String url, Duration duration) {
    setState(() {
      final clip = VideoClip(
        id: 'clip_${DateTime.now().millisecondsSinceEpoch}',
        mockUrl: url,
        sourceDuration: duration,
        trimStart: Duration.zero,
        trimEnd: duration,
      );
      _videoClips.add(clip);
      _selectedVideoClipId = clip.id;
      _totalTime = _formatDuration(_totalDuration);
    });
    _playActiveVideoClip();
  }

  /// Opens the system gallery, picks a video, and inserts it at [insertIndex]
  /// in _videoClips. Pass 0 to prepend, _videoClips.length to append,
  /// or any index in between to insert between two existing clips.
  Future<void> _insertVideoClipAt(int insertIndex) async {
    final wasPaused = !_isPlaying;
    if (_isPlaying) {
      setState(() => _isPlaying = false);
      await _videoController?.pause();
    }

    try {
      final picker = ImagePicker();
      final XFile? picked = await picker.pickVideo(
        source: ImageSource.gallery,
        maxDuration: const Duration(minutes: 5),
      );
      if (picked == null || _isDisposed) return;

      final file = File(picked.path);

      // Probe duration using a temporary VideoPlayerController
      final probe = VideoPlayerController.file(file);
      try {
        await probe.initialize();
      } catch (_) {
        probe.dispose();
        if (!_isDisposed && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Could not read video file.')),
          );
        }
        return;
      }
      final Duration sourceDuration = probe.value.duration;
      probe.dispose();

      if (sourceDuration <= Duration.zero || _isDisposed) return;

      final newClip = VideoClip(
        id: 'clip_${DateTime.now().millisecondsSinceEpoch}',
        mediaPath: picked.path,
        sourceDuration: sourceDuration,
        trimStart: Duration.zero,
        trimEnd: sourceDuration,
        thumbnailBytes: null,
      );

      setState(() {
        final idx = insertIndex.clamp(0, _videoClips.length);
        _videoClips.insert(idx, newClip);
        _selectedVideoClipId = newClip.id;
        _totalTime = _formatDuration(_totalDuration);
      });

      _generateThumbnail(newClip.mediaPath!).then((bytes) {
        if (bytes != null && !_isDisposed) {
          setState(() {
            newClip.thumbnailBytes = bytes;
          });
        }
      });

      // Seek playhead to the start of the newly inserted clip so it
      // immediately becomes the active clip.
      Duration insertedStart = Duration.zero;
      for (int i = 0; i < _videoClips.indexOf(newClip); i++) {
        insertedStart += _videoClips[i].timelineDuration;
      }
      setState(() {
        _playheadTime = insertedStart;
        _isPlaying = !wasPaused;
      });
      _playActiveVideoClip();
      _notifyRenderManager(immediate: true);
    } catch (e) {
      debugPrint('_insertVideoClipAt error: $e');
    }
  }

  Future<void> _insertImageClipAt(int insertIndex) async {
    final wasPaused = !_isPlaying;
    if (_isPlaying) {
      setState(() => _isPlaying = false);
      await _videoController?.pause();
    }

    try {
      final picker = ImagePicker();
      final XFile? picked = await picker.pickImage(
        source: ImageSource.gallery,
      );
      if (picked == null || _isDisposed) return;

      final newClip = VideoClip(
        id: 'clip_${DateTime.now().millisecondsSinceEpoch}',
        mediaPath: picked.path,
        sourceDuration: const Duration(seconds: 5),
        trimStart: Duration.zero,
        trimEnd: const Duration(seconds: 5),
        isVideo: false,
      );

      setState(() {
        final idx = insertIndex.clamp(0, _videoClips.length);
        _videoClips.insert(idx, newClip);
        _selectedVideoClipId = newClip.id;
        _totalTime = _formatDuration(_totalDuration);
      });

      Duration insertedStart = Duration.zero;
      for (int i = 0; i < _videoClips.indexOf(newClip); i++) {
        insertedStart += _videoClips[i].timelineDuration;
      }
      setState(() {
        _playheadTime = insertedStart;
        _isPlaying = !wasPaused;
      });
      _playActiveVideoClip();
      _notifyRenderManager(immediate: true);
    } catch (e) {
      debugPrint('_insertImageClipAt error: $e');
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    RenderManager.instance.dispose();
    _slideController.dispose();
    _playbackTimer?.cancel();
    _transitionSmoothTimer?.cancel();
    _timelineScrollController.dispose();
    _trimScrollController.dispose();
    final cp = _catalogPlayer;
    _catalogPlayer = null;
    if (cp != null) {
      cp.stop().catchError((_) {}).then((_) => cp.dispose().catchError((_) {}));
    }
    if (_videoController != null) {
      _videoController!.removeListener(_videoListener);
      _videoController!.dispose();
    }
    for (final clip in _audioClips) {
      final p = clip.audioPlayer;
      p.stop().catchError((_) {}).then((_) => p.dispose().catchError((_) {}));
    }
    super.dispose();
  }

  Future<String> _getOrCreateCachedAudio(String url) async {
    if (_cachedAudioPaths.containsKey(url)) {
      final localPath = _cachedAudioPaths[url]!;
      if (await File(localPath).exists()) {
        return localPath;
      }
    }

    final tempDir = await getTemporaryDirectory();
    final fileName = 'cached_audio_${url.hashCode}.mp3';
    final file = File('${tempDir.path}/$fileName');

    if (await file.exists()) {
      _cachedAudioPaths[url] = file.path;
      return file.path;
    }

    final response = await http.get(
      Uri.parse(url),
      headers: const {
        'User-Agent': 'Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Mobile Safari/537.36',
      },
    );
    if (response.statusCode == 200) {
      await file.writeAsBytes(response.bodyBytes);
      _cachedAudioPaths[url] = file.path;
      return file.path;
    }

    throw Exception('Failed to download audio');
  }

  Future<void> _fetchSongs(String query) async {
    setState(() {
      _isLoadingSongs = true;
    });
    try {
      final response = await http.get(Uri.parse('http://aruvi.thirai.net/api/search?q=${Uri.encodeComponent(query)}&page=1&limit=20')).timeout(const Duration(seconds: 8));
      if (response.statusCode == 200) {
        final decoded = json.decode(response.body);
        if (decoded['status'] == true && decoded['songs'] != null && (decoded['songs'] as List).isNotEmpty) {
          setState(() {
            _modalSongs = decoded['songs'];
          });
          for (final song in decoded['songs']) {
            final audioUrl = song['audioUrl'] ?? song['url'] ?? song['mp3'] ?? '';
            if (audioUrl.toString().isNotEmpty) {
              final tempDir = Directory.systemTemp.path;
              final fileName = 'audio_cache_${audioUrl.hashCode}.mp3';
              final file = File('$tempDir/$fileName');
              if (!file.existsSync() || file.lengthSync() <= 1000) {
                http.get(Uri.parse(audioUrl.toString())).then((res) {
                  if (res.statusCode == 200) {
                    file.writeAsBytesSync(res.bodyBytes);
                  }
                }).catchError((_) {});
              }
            }
          }
          setState(() {
            _isLoadingSongs = false;
          });
          return;
        }
      }
    } catch (e) {
      print('Error fetching music: $e');
    }

    // Fallback if API fails or returns no results
    setState(() {
      _modalSongs = List.from(_musicCatalog);
      _isLoadingSongs = false;
    });
  }

  Future<void> _playCatalogAudio(String url, {Duration? seekTo}) async {
    if (_isDisposed || url.isEmpty) {
      debugPrint('LOGCAT_DEBUG_Music: _playCatalogAudio ignored: page disposed or url empty');
      return;
    }
    debugPrint('LOGCAT_DEBUG_Music: _playCatalogAudio requested. URL: $url, seekTo: $seekTo');

    if (url == _selectedAudioUrl && _selectedAudioName != null) {
      AudioCacheManager.instance.saveSongMetadata(
        audioUrl: url,
        audioName: _selectedAudioName!,
        artistName: _selectedAudioArtist ?? 'Original Audio',
        imageUrl: _selectedAudioImageUrl ?? '',
      ).catchError((_) {});
    } else if (_pendingAudioMap != null && (_pendingAudioMap!['audioUrl'] ?? '') == url) {
      AudioCacheManager.instance.saveSongMetadata(
        audioUrl: url,
        audioName: _pendingAudioMap!['audioName'] ?? 'Unknown Track',
        artistName: _pendingAudioMap!['artistName'] ?? 'Original Audio',
        imageUrl: _pendingAudioMap!['imageUrl'] ?? '',
      ).catchError((_) {});
    }

    if (_isPlaying) {
      _pausePlayback();
    }

    if (url == _loadedCatalogAudioUrl && _catalogPlayer != null) {
      try {
        final bool isInactive = _catalogPlayer!.state == PlayerState.completed || _catalogPlayer!.state == PlayerState.stopped;
        debugPrint('LOGCAT_DEBUG_Music: Catalog audio already loaded. isInactive: $isInactive, State: 	${_catalogPlayer!.state}');
        
        if (isInactive) {
          final cachedPath = await AudioCacheManager.instance.getCachedFilePath(url);
          if (cachedPath != null && File(cachedPath).existsSync()) {
            await _catalogPlayer!.play(DeviceFileSource(cachedPath)).catchError((_) {});
          } else {
            await _catalogPlayer!.play(UrlSource(url)).catchError((_) {});
          }
        } else {
          if (!_isAudioTrimmerOpen) {
            debugPrint('LOGCAT_DEBUG_Music: Not in trimmer. Seeking to 0 ms before resuming.');
            await _catalogPlayer!.seek(Duration.zero).catchError((_) {});
          }
          await _catalogPlayer!.resume().catchError((e) {
            debugPrint('LOGCAT_DEBUG_Music: Resume catalog player error callback: $e');
          });
        }

        if (seekTo != null) {
          _isSeekingCatalog = true;
          await Future.delayed(const Duration(milliseconds: 120));
          debugPrint('LOGCAT_DEBUG_Music: Invoking seek to: ${seekTo.inMilliseconds} ms');
          _catalogPlayer!.seek(seekTo).then((_) {
            debugPrint('LOGCAT_DEBUG_Music: Seek completed successfully to ${seekTo.inMilliseconds} ms');
            _isSeekingCatalog = false;
          }).catchError((e) {
            _isSeekingCatalog = false;
            debugPrint('LOGCAT_DEBUG_Music: Seek catalog player error callback: $e');
          });
        }
        setState(() {
          _isMiniPlayerPlaying = true;
          _isAudioDownloading = false;
          _isAudioLoading = false;
        });
        if (_musicSheetStateSetter != null) {
          _musicSheetStateSetter!(() {});
        }
      } catch (e) {
        debugPrint('LOGCAT_DEBUG_Music: Error resuming catalog audio: $e');
      }
      return;
    }

    setState(() {
      _isMiniPlayerPlaying = true;
      _isAudioDownloading = false;
      _isAudioLoading = true;
    });
    if (_musicSheetStateSetter != null) {
      _musicSheetStateSetter!(() {});
    }

    try {
      final cachedPath = await AudioCacheManager.instance.getCachedFilePath(url);
      if (cachedPath != null && File(cachedPath).existsSync()) {
        debugPrint('LOGCAT_DEBUG_Music: Cache hit! Playing catalog audio from cached file: $cachedPath');
        await _catalogPlayer!.stop().catchError((_) {});
        await _catalogPlayer!.play(DeviceFileSource(cachedPath)).catchError((e) {
          debugPrint('LOGCAT_DEBUG_Music: Play cached file error callback: $e');
        });
        _loadedCatalogAudioUrl = url;
        if (seekTo != null) {
          _isSeekingCatalog = true;
          await Future.delayed(const Duration(milliseconds: 120));
          _catalogPlayer!.seek(seekTo).then((_) {
            _isSeekingCatalog = false;
          }).catchError((e) {
            _isSeekingCatalog = false;
            debugPrint('LOGCAT_DEBUG_Music: Seek cached player error callback: $e');
          });
        }
      } else {
        debugPrint('LOGCAT_DEBUG_Music: Cache miss! Playing catalog audio directly from URL source: $url');
        await _catalogPlayer!.stop().catchError((_) {});
        await _catalogPlayer!.play(UrlSource(url)).catchError((e) {
          debugPrint('LOGCAT_DEBUG_Music: Play UrlSource error callback: $e');
        });
        _loadedCatalogAudioUrl = url;
        if (seekTo != null) {
          _isSeekingCatalog = true;
          await Future.delayed(const Duration(milliseconds: 150));
          _catalogPlayer!.seek(seekTo).then((_) {
            _isSeekingCatalog = false;
          }).catchError((e) {
            _isSeekingCatalog = false;
            debugPrint('LOGCAT_DEBUG_Music: Seek UrlSource error callback: $e');
          });
        }
      }
    } catch (e) {
      debugPrint('LOGCAT_DEBUG_Music: Error playing catalog audio: $e. Trying fallback');
      await _catalogPlayer!.stop().catchError((_) {});
      await _catalogPlayer!.play(UrlSource(url), position: seekTo).catchError((err) {
        debugPrint('LOGCAT_DEBUG_Music: Fallback play UrlSource error callback: $err');
      });
      _loadedCatalogAudioUrl = url;
    }
  }

  void _preCacheAudio(String url) {
    if (url.isEmpty) return;
    try {
      final tempDir = Directory.systemTemp.path;
      final fileName = 'audio_cache_${url.hashCode}.mp3';
      final file = File('$tempDir/$fileName');
      if (!file.existsSync() || file.lengthSync() <= 1000) {
        http.get(Uri.parse(url)).then((res) {
          if (res.statusCode == 200) {
            file.writeAsBytesSync(res.bodyBytes);
          }
        }).catchError((_) {});
      }
    } catch (_) {}
  }

  Future<String?> _getCachedAudioPath(String url) async {
    if (url.isEmpty) return null;
    try {
      final tempDir = Directory.systemTemp.path;
      final fileName = 'audio_cache_${url.hashCode}.mp3';
      final file = File('$tempDir/$fileName');
      if (file.existsSync() && file.lengthSync() > 1000) {
        return file.path;
      }
    } catch (_) {}
    return null;
  }

  Future<void> _fetchSongsFromApi(String query, String category, StateSetter setModalState) async {
    if (query.trim().isNotEmpty) {
      setModalState(() {
        _isLoadingApiSongs = true;
      });
    }

    try {
      String searchTerm = query.trim();
      if (searchTerm.isEmpty) {
        if (category == 'Trending') {
          searchTerm = 'anirudh';
        } else if (category == 'Saved') {
          searchTerm = 'vijay';
        } else if (category == 'Original audio') {
          searchTerm = 'thiraitv';
        } else {
          searchTerm = 'anirudh';
        }
      }

      final url = Uri.parse('http://aruvi.thirai.net/api/search?q=${Uri.encodeComponent(searchTerm)}&page=1&limit=30');
      final response = await http.get(url).timeout(const Duration(seconds: 8));

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        if (decoded['status'] == true && decoded['songs'] != null) {
          final List<dynamic> rawSongs = decoded['songs'];
          final List<Map<String, dynamic>> fetchedList = [];
          for (final item in rawSongs) {
            final title = item['audioName'] ?? item['name'] ?? item['title'] ?? 'Unknown Track';
            final artist = item['categoryName'] ?? item['artist'] ?? item['artistName'] ?? 'Original Audio';
            final imageUrl = item['imageUrl'] ?? item['image'] ?? item['cover'] ?? '';
            final audioUrl = item['audioUrl'] ?? item['url'] ?? item['mp3'] ?? '';

            if (audioUrl.toString().isNotEmpty) {
              final songMap = {
                'audioName': title,
                'artistName': artist,
                'imageUrl': imageUrl.isNotEmpty
                    ? imageUrl
                    : 'https://images.unsplash.com/photo-1514525253161-7a46d19cd819?w=300',
                'audioUrl': audioUrl,
              };
              fetchedList.add(songMap);
              _preCacheAudio(audioUrl.toString());
            }
          }

          if (fetchedList.isNotEmpty) {
            setModalState(() {
              _apiSongs = fetchedList;
              _isLoadingApiSongs = false;
            });
            return;
          }
        }
      }
    } catch (e) {
      print('Error fetching songs from primary API: $e');
    }

    setModalState(() {
      _isLoadingApiSongs = false;
    });
  }

  void _openMusicPickerSheet(BuildContext context) {
    final ScrollController onlineScrollController = ScrollController();
    StateSetter? modalStateSetter;
    Timer? searchDebounce;
    String searchQuery = '';
    List<Map<String, dynamic>> apiSongs = [];
    List<Map<String, dynamic>> localSongs = [];
    List<Map<String, dynamic>> downloadedSongs = [];
    String sheetSourceMode = 'Online'; // 'Online', 'Media', or 'Downloads'
    bool isLoading = false;
    bool isMoreLoading = false;
    int currentOnlinePage = 1;
    bool hasMoreOnline = false;
    bool isLoadingLocal = false;
    bool isLoadingDownloads = false;
    bool initialFetchDone = false;

    List<Map<String, dynamic>> _parseApiSongs(dynamic decoded) {
      final List<Map<String, dynamic>> result = [];
      if (decoded['status'] == true && decoded['songs'] != null) {
        final List<dynamic> rawSongs = decoded['songs'];
        for (final item in rawSongs) {
          final title = item['audioName'] ?? item['name'] ?? item['title'] ?? 'Unknown Track';
          final artist = item['categoryName'] ?? item['artist'] ?? item['artistName'] ?? 'Original Audio';
          final imageUrl = item['imageUrl'] ?? item['image'] ?? item['cover'] ?? '';
          final audioUrl = item['audioUrl'] ?? item['url'] ?? item['mp3'] ?? '';
          if (audioUrl.toString().isNotEmpty) {
            final songMap = {
              'audioName': title,
              'artistName': artist,
              'imageUrl': imageUrl.isNotEmpty ? imageUrl : 'https://images.unsplash.com/photo-1514525253161-7a46d19cd819?w=300',
              'audioUrl': audioUrl,
            };
            result.add(songMap);
            AudioCacheManager.instance.saveSongMetadata(
              audioUrl: audioUrl,
              audioName: title,
              artistName: artist,
              imageUrl: imageUrl.isNotEmpty ? imageUrl : 'https://images.unsplash.com/photo-1514525253161-7a46d19cd819?w=300',
            );
          }
        }
      }
      return result;
    }

    Future<void> performSearch(String query, StateSetter setModalState) async {
      final term = query.trim().isEmpty ? 'anirudh' : query.trim();
      final cacheKey = 'search_${term.toLowerCase()}_page_1';

      // 1. Instant Cache-First Display (0ms load time)
      final cachedJson = await AudioCacheManager.instance.getApiCache(cacheKey);
      if (cachedJson != null && cachedJson.isNotEmpty) {
        try {
          final decoded = jsonDecode(cachedJson);
          final cachedList = _parseApiSongs(decoded);
          if (cachedList.isNotEmpty) {
            final bool apiHasMore = decoded['hasMore'] == true || cachedList.length >= 20;
            setModalState(() {
              apiSongs = cachedList;
              hasMoreOnline = apiHasMore;
              isLoading = false;
              currentOnlinePage = 1;
            });
          }
        } catch (_) {}
      } else {
        setModalState(() {
          isLoading = true;
          currentOnlinePage = 1;
          apiSongs = [];
          hasMoreOnline = false;
        });
      }

      // 2. Fetch latest from Network & update cache
      try {
        final response = await http.get(
          Uri.parse('http://aruvi.thirai.net/api/search?q=${Uri.encodeComponent(term)}&page=1&limit=20'),
        ).timeout(const Duration(seconds: 8));
        if (response.statusCode == 200) {
          final decoded = jsonDecode(response.body);
          final fetchedList = _parseApiSongs(decoded);
          final bool apiHasMore = decoded['hasMore'] == true || fetchedList.length >= 20;
          await AudioCacheManager.instance.saveApiCache(cacheKey, response.body);
          setModalState(() {
            apiSongs = fetchedList;
            hasMoreOnline = apiHasMore;
            isLoading = false;
          });
          return;
        }
      } catch (e) {
        print('Error fetching online songs: $e');
      }
      setModalState(() {
        isLoading = false;
      });
    }

    Future<void> loadMore(StateSetter setModalState) async {
      if (isMoreLoading || !hasMoreOnline) return;
      setModalState(() {
        isMoreLoading = true;
        currentOnlinePage++;
      });
      try {
        final term = searchQuery.trim().isEmpty ? 'anirudh' : searchQuery.trim();
        final cacheKey = 'search_${term.toLowerCase()}_page_$currentOnlinePage';
        
        final response = await http.get(
          Uri.parse('http://aruvi.thirai.net/api/search?q=${Uri.encodeComponent(term)}&page=$currentOnlinePage&limit=20'),
        ).timeout(const Duration(seconds: 8));
        if (response.statusCode == 200) {
          final decoded = jsonDecode(response.body);
          final fetchedList = _parseApiSongs(decoded);
          final bool apiHasMore = decoded['hasMore'] == true || fetchedList.length >= 20;
          await AudioCacheManager.instance.saveApiCache(cacheKey, response.body);
          setModalState(() {
            apiSongs.addAll(fetchedList);
            hasMoreOnline = apiHasMore;
            isMoreLoading = false;
          });
          return;
        }
      } catch (e) {
        print('Error loading more online songs: $e');
      }
      setModalState(() {
        isMoreLoading = false;
      });
    }

    onlineScrollController.addListener(() {
      if (onlineScrollController.position.pixels >= onlineScrollController.position.maxScrollExtent - 200) {
        if (!isLoading && !isMoreLoading && hasMoreOnline && modalStateSetter != null) {
          loadMore(modalStateSetter!);
        }
      }
    });

    Future<void> fetchLocalSongs(StateSetter setModalState) async {
      setModalState(() {
        isLoadingLocal = true;
      });
      try {
        final bool permissionGranted = await Permission.storage.request().isGranted ||
            await Permission.audio.request().isGranted;
        if (!permissionGranted) {
          setModalState(() {
            isLoadingLocal = false;
          });
          return;
        }

        final List<AssetPathEntity> paths = await PhotoManager.getAssetPathList(type: RequestType.audio);
        if (paths.isEmpty) {
          setModalState(() {
            isLoadingLocal = false;
          });
          return;
        }

        final List<AssetEntity> assets = await paths.first.getAssetListRange(start: 0, end: 100);
        final List<Map<String, dynamic>> tempLocalList = [];
        for (final asset in assets) {
          final file = await asset.file;
          if (file != null) {
            tempLocalList.add({
              'audioName': (asset.title ?? '').replaceAll(RegExp(r'\.[^.]+$'), ''),
              'artistName': 'Local File',
              'imageUrl': '',
              'audioUrl': file.path,
            });
          }
        }
        setModalState(() {
          localSongs = tempLocalList;
          isLoadingLocal = false;
        });
      } catch (e) {
        print('Error fetching local files: $e');
        setModalState(() {
          isLoadingLocal = false;
        });
      }
    }

    Future<void> fetchDownloadedSongs(StateSetter setModalState) async {
      setModalState(() {
        isLoadingDownloads = true;
      });
      try {
        final list = await AudioCacheManager.instance.getDownloadedSongs();
        setModalState(() {
          downloadedSongs = list;
          isLoadingDownloads = false;
        });
      } catch (e) {
        debugPrint('Error fetching downloaded songs: $e');
        setModalState(() {
          isLoadingDownloads = false;
        });
      }
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF141518),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (modalContext) {
        bool isTrimmerDownloading = false;
        return StatefulBuilder(
          builder: (context, setModalState) {
            modalStateSetter = setModalState;
            _musicSheetStateSetter = setModalState;
            if (!initialFetchDone) {
              initialFetchDone = true;
              performSearch(searchQuery, setModalState);
            }

            final displaySongs = apiSongs;

            return Container(
              padding: EdgeInsets.only(
                top: 16,
                left: 16,
                right: 16,
                bottom: MediaQuery.of(context).viewInsets.bottom + 16,
              ),
              height: MediaQuery.of(context).size.height * 0.75,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 38,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.white24,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Background Music ðŸŽµ',
                    style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 16),

                  // Source Toggles Row
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      GestureDetector(
                        onTap: () {
                          setModalState(() {
                            sheetSourceMode = 'Online';
                          });
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 7),
                          decoration: BoxDecoration(
                            color: sheetSourceMode == 'Online' ? const Color(0xFFFFD60A) : const Color(0xFF24252A),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.cloud_outlined, size: 14, color: sheetSourceMode == 'Online' ? Colors.black : Colors.white70),
                              const SizedBox(width: 5),
                              Text(
                                'Online',
                                style: TextStyle(
                                  color: sheetSourceMode == 'Online' ? Colors.black : Colors.white70,
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      GestureDetector(
                        onTap: () {
                          setModalState(() {
                            sheetSourceMode = 'Media';
                          });
                          if (localSongs.isEmpty) {
                            fetchLocalSongs(setModalState);
                          }
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 7),
                          decoration: BoxDecoration(
                            color: sheetSourceMode == 'Media' ? const Color(0xFFFFD60A) : const Color(0xFF24252A),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.phone_android_outlined, size: 14, color: sheetSourceMode == 'Media' ? Colors.black : Colors.white70),
                              const SizedBox(width: 5),
                              Text(
                                  'Media',
                                  style: TextStyle(
                                    color: sheetSourceMode == 'Media' ? Colors.black : Colors.white70,
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      GestureDetector(
                        onTap: () {
                          setModalState(() {
                            sheetSourceMode = 'Downloads';
                          });
                          fetchDownloadedSongs(setModalState);
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 7),
                          decoration: BoxDecoration(
                            color: sheetSourceMode == 'Downloads' ? const Color(0xFFFFD60A) : const Color(0xFF24252A),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.download_done_rounded, size: 14, color: sheetSourceMode == 'Downloads' ? Colors.black : Colors.white70),
                              const SizedBox(width: 5),
                              Text(
                                  'Downloads',
                                  style: TextStyle(
                                    color: sheetSourceMode == 'Downloads' ? Colors.black : Colors.white70,
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  if (sheetSourceMode == 'Online') ...[
                    Container(
                      height: 44,
                      decoration: BoxDecoration(
                        color: const Color(0xFF24252A),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: TextField(
                        style: const TextStyle(color: Colors.white, fontSize: 14),
                        onChanged: (val) {
                          searchQuery = val;
                          if (searchDebounce?.isActive ?? false) searchDebounce!.cancel();
                          searchDebounce = Timer(const Duration(milliseconds: 500), () {
                            performSearch(val, setModalState);
                          });
                        },
                        onSubmitted: (val) {
                          if (searchDebounce?.isActive ?? false) searchDebounce!.cancel();
                          performSearch(val, setModalState);
                        },
                        decoration: InputDecoration(
                          hintText: 'Search songs...',
                          hintStyle: const TextStyle(color: Colors.white38, fontSize: 14),
                          prefixIcon: const Icon(Icons.search, color: Colors.white54, size: 20),
                          suffixIcon: IconButton(
                            icon: const Icon(Icons.arrow_forward, color: Colors.white70, size: 18),
                            onPressed: () {
                              if (searchDebounce?.isActive ?? false) searchDebounce!.cancel();
                              performSearch(searchQuery, setModalState);
                            },
                          ),
                          border: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (isLoading)
                      const Expanded(
                        child: Center(
                          child: CircularProgressIndicator(color: Colors.white),
                        ),
                      )
                    else if (displaySongs.isEmpty)
                      const Expanded(
                        child: Center(
                          child: Text(
                            'No songs found',
                            style: TextStyle(color: Colors.white54, fontSize: 15),
                          ),
                        ),
                      )
                    else
                      Expanded(
                        child: ListView.builder(
                          controller: onlineScrollController,
                          padding: const EdgeInsets.only(left: 16, right: 16, bottom: 100),
                          itemCount: displaySongs.length + (hasMoreOnline ? 1 : 0),
                          itemBuilder: (context, index) {
                            if (index == displaySongs.length) {
                              return const Padding(
                                padding: EdgeInsets.all(16.0),
                                child: Center(
                                  child: CircularProgressIndicator(color: Color(0xFFFFD60A), strokeWidth: 2),
                                ),
                              );
                            }
                            final song = displaySongs[index];
                            final isSelected = _pendingAudioMap != null
                                ? (_pendingAudioMap?['audioUrl'] == song['audioUrl'])
                                : (_selectedAudioName == song['audioName']);

                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: InkWell(
                                onTap: () async {
                                  setModalState(() {
                                    _pendingAudioMap = song;
                                    _previewingUrl = song['audioUrl'];
                                    _isPreviewPlaying = true;
                                    _isAudioLoading = true;
                                  });
                                  setState(() {
                                    _isAudioLoading = true;
                                  });
                                  if (song['audioUrl'] != null) {
                                    _playCatalogAudio(song['audioUrl']);
                                  }
                                },
                                child: Row(
                                  children: [
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(10),
                                      child: song['imageUrl'] != null && song['imageUrl'].toString().isNotEmpty
                                          ? Image.network(
                                              song['imageUrl'],
                                              width: 48,
                                              height: 48,
                                              fit: BoxFit.cover,
                                              errorBuilder: (context, error, stackTrace) => Container(
                                                width: 48,
                                                height: 48,
                                                color: Colors.white12,
                                                child: const Icon(Icons.music_note, color: Colors.white54, size: 20),
                                              ),
                                            )
                                          : Container(
                                              width: 48,
                                              height: 48,
                                              color: Colors.white12,
                                              child: const Icon(Icons.music_note, color: Colors.white54, size: 20),
                                            ),
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            song['audioName'] ?? '',
                                            style: TextStyle(
                                              color: isSelected ? const Color(0xFFFFD60A) : Colors.white,
                                              fontSize: 15,
                                              fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            song['artistName'] ?? '',
                                            style: const TextStyle(
                                              color: Colors.white54,
                                              fontSize: 13,
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ],
                                      ),
                                    ),
                                    (_isAudioLoading && _pendingAudioMap?['audioName'] == song['audioName'])
                                        ? const SizedBox(
                                            width: 22,
                                            height: 22,
                                            child: CircularProgressIndicator(
                                              color: Color(0xFFFFD60A),
                                              strokeWidth: 2,
                                            ),
                                          )
                                        : (isSelected
                                            ? const Icon(
                                                Icons.check_circle,
                                                color: Color(0xFF34C759),
                                                size: 22,
                                              )
                                            : DownloadProgressButton(
                                                key: ValueKey('online_${song['audioUrl']}'),
                                                url: song['audioUrl'] ?? '',
                                                song: song,
                                                onStatusChanged: () {
                                                  setModalState(() {});
                                                },
                                              )),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                  ] else if (sheetSourceMode == 'Media') ...[
                    if (isLoadingLocal)
                      const Expanded(
                        child: Center(
                          child: CircularProgressIndicator(color: Colors.white),
                        ),
                      )
                    else if (localSongs.isEmpty)
                      Expanded(
                        child: Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(Icons.music_off_outlined, color: Colors.white38, size: 40),
                              const SizedBox(height: 12),
                              const Text(
                                'No local audio files found',
                                style: TextStyle(color: Colors.white54, fontSize: 14),
                              ),
                              const SizedBox(height: 12),
                              ElevatedButton.icon(
                                onPressed: () => fetchLocalSongs(setModalState),
                                icon: const Icon(Icons.refresh, size: 16),
                                label: const Text('Scan Storage'),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFFFFD60A),
                                  foregroundColor: Colors.black,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    else
                      Expanded(
                        child: ListView.builder(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          itemCount: localSongs.length,
                          itemBuilder: (context, index) {
                            final song = localSongs[index];
                            final isSelected = _pendingAudioMap != null
                                ? (_pendingAudioMap?['audioUrl'] == song['audioUrl'])
                                : (_selectedAudioName == song['audioName']);

                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: InkWell(
                                onTap: () async {
                                  setModalState(() {
                                    _pendingAudioMap = song;
                                    _previewingUrl = song['audioUrl'];
                                    _isPreviewPlaying = true;
                                    _isAudioLoading = true;
                                  });
                                  setState(() {
                                    _isAudioLoading = true;
                                  });
                                  if (song['audioUrl'] != null) {
                                    _playCatalogAudio(song['audioUrl']);
                                  }
                                },
                                child: Row(
                                  children: [
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(10),
                                      child: Container(
                                        width: 48,
                                        height: 48,
                                        decoration: BoxDecoration(
                                          color: Colors.white12,
                                          borderRadius: BorderRadius.circular(10),
                                        ),
                                        child: const Icon(Icons.music_note, color: Colors.white70, size: 20),
                                      ),
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            song['audioName'] ?? '',
                                            style: TextStyle(
                                              color: isSelected ? const Color(0xFFFFD60A) : Colors.white,
                                              fontSize: 15,
                                              fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            song['artistName'] ?? '',
                                            style: const TextStyle(
                                              color: Colors.white54,
                                              fontSize: 13,
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ],
                                      ),
                                    ),
                                    (_isAudioLoading && _pendingAudioMap?['audioName'] == song['audioName'])
                                        ? const SizedBox(
                                            width: 22,
                                            height: 22,
                                            child: CircularProgressIndicator(
                                              color: Color(0xFFFFD60A),
                                              strokeWidth: 2,
                                            ),
                                          )
                                        : (isSelected
                                            ? const Icon(
                                                Icons.check_circle,
                                                color: Color(0xFF34C759),
                                                size: 22,
                                              )
                                            : DownloadProgressButton(
                                                key: ValueKey('media_${song['audioUrl']}'),
                                                url: song['audioUrl'] ?? '',
                                                song: song,
                                                onStatusChanged: () {
                                                  setModalState(() {});
                                                },
                                              )),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                  ] else if (sheetSourceMode == 'Downloads') ...[
                    if (isLoadingDownloads)
                      const Expanded(
                        child: Center(
                          child: CircularProgressIndicator(color: Colors.white),
                        ),
                      )
                    else if (downloadedSongs.isEmpty)
                      const Expanded(
                        child: Center(
                          child: Text(
                            'No downloaded songs found.',
                            style: TextStyle(color: Colors.white54, fontSize: 14),
                          ),
                        ),
                      )
                    else
                      Expanded(
                        child: ListView.builder(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          itemCount: downloadedSongs.length,
                          itemBuilder: (context, index) {
                            final song = downloadedSongs[index];
                            final isSelected = _pendingAudioMap != null
                                ? (_pendingAudioMap?['audioUrl'] == song['audioUrl'])
                                : (_selectedAudioName == song['audioName']);
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: InkWell(
                                onTap: () async {
                                  setModalState(() {
                                    _pendingAudioMap = song;
                                    _previewingUrl = song['audioUrl'];
                                    _isPreviewPlaying = true;
                                    _isAudioLoading = true;
                                  });
                                  setState(() {
                                    _isAudioLoading = true;
                                  });
                                  if (song['audioUrl'] != null) {
                                    _playCatalogAudio(song['audioUrl']);
                                  }
                                },
                                child: Row(
                                  children: [
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(8),
                                      child: Image.network(
                                        song['imageUrl'] ?? '',
                                        width: 50,
                                        height: 50,
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, __, ___) => Container(
                                          width: 50,
                                          height: 50,
                                          color: Colors.white10,
                                          child: const Icon(Icons.music_note, color: Colors.white54),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            song['audioName'] ?? '',
                                            style: TextStyle(
                                              color: isSelected ? const Color(0xFFFFD60A) : Colors.white,
                                              fontSize: 15,
                                              fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            song['artistName'] ?? '',
                                            style: const TextStyle(
                                              color: Colors.white54,
                                              fontSize: 13,
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ],
                                      ),
                                    ),
                                    (_isAudioLoading && _pendingAudioMap?['audioName'] == song['audioName'])
                                        ? const SizedBox(
                                            width: 22,
                                            height: 22,
                                            child: CircularProgressIndicator(
                                              color: Color(0xFFFFD60A),
                                              strokeWidth: 2,
                                            ),
                                          )
                                        : (isSelected
                                            ? const Icon(
                                                Icons.check_circle,
                                                color: Color(0xFF34C759),
                                                size: 22,
                                              )
                                            : DownloadProgressButton(
                                                key: ValueKey('downloads_${song['audioUrl']}'),
                                                url: song['audioUrl'] ?? '',
                                                song: song,
                                                initialCached: true,
                                                onStatusChanged: () {
                                                  fetchDownloadedSongs(setModalState);
                                                },
                                              )),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                  ],

                  if (_pendingAudioMap != null) ...[
                    // Floating Mini Player Card (matching the requested mock design)
                    Builder(
                      builder: (_) {
                        final effectiveDur = _audioDuration > Duration.zero ? _audioDuration : const Duration(seconds: 30);
                        final currentMs = _audioCurrentPosition.inMilliseconds.clamp(0, effectiveDur.inMilliseconds).toDouble();
                        final maxMs = effectiveDur.inMilliseconds.toDouble();
                        return Container(
                          margin: const EdgeInsets.only(left: 12, right: 12, bottom: 12, top: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFFC2BA99),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Stack(
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(top: 8, bottom: 11, left: 10, right: 12),
                                child: Row(
                                  children: [
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(8),
                                      child: _pendingAudioMap!['imageUrl'] != null && _pendingAudioMap!['imageUrl'].toString().isNotEmpty
                                          ? Image.network(
                                              _pendingAudioMap!['imageUrl'],
                                              width: 42,
                                              height: 42,
                                              fit: BoxFit.cover,
                                              errorBuilder: (_, __, ___) => Container(
                                                width: 42, height: 42, color: Colors.white12,
                                                child: const Icon(Icons.music_note, color: Colors.white54, size: 20),
                                              ),
                                            )
                                          : Container(
                                              width: 42, height: 42, color: Colors.white12,
                                              child: const Icon(Icons.music_note, color: Colors.white54, size: 20),
                                            ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            _pendingAudioMap!['audioName'] ?? '',
                                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            _pendingAudioMap!['artistName'] ?? '',
                                            style: const TextStyle(color: Colors.white54, fontSize: 12),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ],
                                      ),
                                    ),
                                    GestureDetector(
                                      onTap: () async {
                                        if (_isAudioLoading) return;
                                        if (_isPreviewPlaying) {
                                          await _catalogPlayer?.pause();
                                          setModalState(() { _isPreviewPlaying = false; });
                                        } else {
                                          if (_pendingAudioMap!['audioUrl'] != null) {
                                            _playCatalogAudio(_pendingAudioMap!['audioUrl']);
                                            setModalState(() { _isPreviewPlaying = true; });
                                          }
                                        }
                                      },
                                      child: Container(
                                        padding: const EdgeInsets.all(8),
                                        decoration: const BoxDecoration(color: Colors.white12, shape: BoxShape.circle),
                                        child: _isAudioLoading
                                            ? const SizedBox(
                                                width: 22,
                                                height: 22,
                                                child: CircularProgressIndicator(color: Colors.white, strokeWidth: 1.5),
                                              )
                                            : Icon(
                                                _isPreviewPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                                                color: Colors.white,
                                                size: 22,
                                              ),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    GestureDetector(
                                      onTap: () async {
                                              final String songUrl = _pendingAudioMap?['audioUrl'] ?? '';
                                              if (songUrl.isEmpty) return;
                                              
                                              Navigator.pop(modalContext);
                                              setState(() {
                                                _selectedAudioName = _pendingAudioMap?['audioName'];
                                                _selectedAudioArtist = _pendingAudioMap?['artistName'];
                                                _selectedAudioImageUrl = _pendingAudioMap?['imageUrl'];
                                                _selectedAudioUrl = songUrl;
                                                _audioTrimStart = 0.0;
                                                _isAudioTrimmerOpen = true;
                                              });
                                              _playCatalogAudio(songUrl);
                                            },
                                      child: Container(
                                        width: 36,
                                        height: 36,
                                        decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                                        child: const Icon(Icons.arrow_forward_rounded, color: Colors.black, size: 20),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Positioned(
                                bottom: 0,
                                left: 10,
                                right: 12,
                                child: Container(
                                  height: 2.5,
                                  decoration: BoxDecoration(
                                    color: Colors.white12,
                                    borderRadius: BorderRadius.circular(1.25),
                                  ),
                                  child: Align(
                                    alignment: Alignment.centerLeft,
                                    child: FractionallySizedBox(
                                      widthFactor: maxMs > 0 ? (currentMs / maxMs) : 0.0,
                                      child: Container(
                                        decoration: BoxDecoration(
                                          color: Colors.white,
                                          borderRadius: BorderRadius.circular(1.25),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ],
                ],
              ),
            );
          },
        );
      },
    ).whenComplete(() {
      _musicSheetStateSetter = null;
      searchDebounce?.cancel();
      onlineScrollController.dispose();
    });
  }  void _openAudioDialog() {
    _openMusicPickerSheet(context);
  }

  Widget _buildTabButton(String label) {
    return Container();
  }

  Widget _buildFeaturedCarousel() {
    return Container();
  }

  Widget _buildMusicPanelWidget() {
    final bool showFeatured = _activeMusicTab == 'For you' && !_isLoadingSongs && _modalSongs.isNotEmpty;
    
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        children: [
          // Drag Handle / Slide indicator (Slide UP for full bottom sheet, Slide DOWN to shrink/close)
          GestureDetector(
            onVerticalDragUpdate: (details) {
              if (details.primaryDelta! < -4) {
                // Sliding UP -> Expand to full bottom sheet
                if (!_isMusicExpanded) {
                  setState(() {
                    _isMusicExpanded = true;
                  });
                }
              } else if (details.primaryDelta! > 4) {
                // Sliding DOWN -> Shrink to half height or close
                if (_isMusicExpanded) {
                  setState(() {
                    _isMusicExpanded = false;
                  });
                } else {
                  setState(() {
                    _isMusicOpen = false;
                    _isMusicExpanded = false;
                    if (!_isTimelineMode) _slideController.reverse();
                  });
                }
              }
            },
            onTap: () {
              setState(() {
                if (!_isMusicExpanded) {
                  _isMusicExpanded = true;
                } else {
                  _isMusicExpanded = false;
                }
              });
            },
            child: Container(
              width: double.infinity,
              color: Colors.transparent,
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Center(
                child: Container(
                  width: 44,
                  height: 5,
                  decoration: BoxDecoration(
                    color: Colors.white38,
                    borderRadius: BorderRadius.circular(2.5),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Search & Import row
          Row(
            children: [
              Expanded(
                child: Container(
                  height: 40,
                  decoration: BoxDecoration(
                    color: const Color(0xFF2C2C2E),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: TextField(
                    style: const TextStyle(color: Colors.white),
                    textInputAction: TextInputAction.search,
                    onSubmitted: (val) {
                      _fetchSongs(val);
                    },
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search, color: Colors.white30, size: 18),
                      hintText: 'Search...',
                      hintStyle: TextStyle(color: Colors.white30, fontSize: 14),
                      border: InputBorder.none,
                      contentPadding: EdgeInsets.symmetric(vertical: 10),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              GestureDetector(
                onTap: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Importing custom track...')),
                  );
                },
                child: Container(
                  height: 40,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: const Color(0xFF2C2C2E),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.library_music_outlined, color: Colors.white, size: 16),
                      SizedBox(width: 6),
                      Text(
                        'Import',
                        style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Tabs
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _buildTabButton('For you'),
                _buildTabButton('Trending'),
                _buildTabButton('Saved'),
                _buildTabButton('Original audio'),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // List
          Expanded(
            child: _isLoadingSongs
                ? const Center(
                    child: CircularProgressIndicator(
                      valueColor: AlwaysStoppedAnimation<Color>(Colors.white38),
                    ),
                  )
                : _modalSongs.isEmpty
                    ? const Center(
                        child: Text(
                          'No songs found',
                          style: TextStyle(color: Colors.white38),
                        ),
                      )
                    : ListView.builder(
                        itemCount: _modalSongs.length + (showFeatured ? 1 : 0),
                        itemBuilder: (context, index) {
                          if (showFeatured && index == 0) {
                            return _buildFeaturedCarousel();
                          }
                          final song = _modalSongs[showFeatured ? index - 1 : index];
                          final title = song['audioName'] ?? 'Unknown';
                          final artist = song['categoryName'] ?? 'Original Audio';
                          final imgUrl = song['imageUrl'] ?? '';
                          final audioUrl = song['audioUrl'] ?? '';
                          final isSelected = _selectedAudioName == title;

                          return ListTile(
                            contentPadding: const EdgeInsets.symmetric(vertical: 4),
                            leading: ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: imgUrl.isNotEmpty
                                  ? Image.network(
                                      imgUrl,
                                      width: 52,
                                      height: 52,
                                      fit: BoxFit.cover,
                                      errorBuilder: (context, error, stackTrace) => Container(
                                        width: 52,
                                        height: 52,
                                        color: Colors.white12,
                                        child: const Icon(Icons.music_note, color: Colors.white30),
                                      ),
                                    )
                                  : Container(
                                      width: 52,
                                      height: 52,
                                      color: Colors.white12,
                                      child: const Icon(Icons.music_note, color: Colors.white30),
                                    ),
                            ),
                            title: Text(
                              title,
                              style: TextStyle(
                                color: isSelected ? const Color(0xFFFFD60A) : Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                            ),
                            subtitle: Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(
                                artist,
                                style: const TextStyle(color: Colors.white38, fontSize: 11),
                              ),
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (isSelected)
                                  const Icon(Icons.check_circle_rounded, color: Colors.green, size: 20)
                                else
                                  IconButton(
                                    icon: const Icon(Icons.bookmark_border_rounded, color: Colors.white54, size: 20),
                                    onPressed: () {},
                                  ),
                              ],
                            ),
                             onTap: () {
                               if (audioUrl.isNotEmpty) {
                                 setState(() {
                                   _selectedAudioName = title;
                                   _selectedAudioArtist = artist;
                                   _selectedAudioImageUrl = imgUrl;
                                   _selectedAudioUrl = audioUrl;
                                   _audioTrimStart = 0.0;
                                 });
                                 _playCatalogAudio(audioUrl);
                               }
                             },
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildAddTextPlaceholderRow() {
    final double timelineWidth = (_totalDuration.inMilliseconds / 1000.0) * _pixelsPerSecond;
    return GestureDetector(
      onTap: () => _openTextDialog(),
      child: Container(
        height: 32,
        width: timelineWidth.clamp(120.0, double.infinity),
        alignment: Alignment.centerLeft,
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.04),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: Colors.white.withOpacity(0.08),
            width: 1.0,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: const [
            SizedBox(width: 8),
            Icon(Icons.add, color: Colors.white70, size: 14),
            SizedBox(width: 6),
            Text(
              'Add text',
              style: TextStyle(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.bold),
            ),
          ],
        ),
      ),
    );
  }

  void _enterAudioTrimmer() {
    setState(() {
      _isAudioTrimmerOpen = true;
      _isMusicOpen = false;
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_trimScrollController.hasClients) {
        _trimScrollController.addListener(_trimScrollListener);
        final double maxScroll = _trimScrollController.position.maxScrollExtent;
        _trimScrollController.jumpTo(_audioTrimStart * maxScroll);
      }
    });

    if (_selectedAudioUrl != null) {
      _playCatalogAudio(_selectedAudioUrl!, seekTo: Duration(milliseconds: (_audioTrimStart * _audioDuration.inMilliseconds).round()));
    }
  }

  void _trimScrollListener() {
    if (_trimScrollController.hasClients) {
      final double maxScroll = _trimScrollController.position.maxScrollExtent;
      if (maxScroll > 0) {
        setState(() {
          _audioTrimStart = (_trimScrollController.offset / maxScroll).clamp(0.0, 1.0);
        });
      }
    }
  }

  Widget _buildMiniPlayerBar() {
    return GestureDetector(
      onTap: _enterAudioTrimmer,
      child: Container(
        height: 64,
        decoration: const BoxDecoration(
          color: Color(0xFF1E1E20),
          border: Border(top: BorderSide(color: Colors.white10, width: 0.5)),
        ),
        child: Row(
          children: [
            const SizedBox(width: 12),
            // Album art
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: _selectedAudioImageUrl != null && _selectedAudioImageUrl!.isNotEmpty
                  ? Image.network(
                      _selectedAudioImageUrl!,
                      width: 42,
                      height: 42,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Container(
                        width: 42,
                        height: 42,
                        color: Colors.white12,
                        child: const Icon(Icons.music_note, color: Colors.white54, size: 20),
                      ),
                    )
                  : Container(
                      width: 42,
                      height: 42,
                      color: Colors.white12,
                      child: const Icon(Icons.music_note, color: Colors.white54, size: 20),
                    ),
            ),
            const SizedBox(width: 12),
            // Song info
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _selectedAudioName ?? '',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (_selectedAudioArtist != null)
                    Text(
                      _selectedAudioArtist!,
                      style: const TextStyle(color: Colors.white60, fontSize: 11),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
            // Pause/Play / Loading spinner
            GestureDetector(
              onTap: () {
                if (_isAudioDownloading) return;
                if (_isMiniPlayerPlaying) {
                  _catalogPlayer?.pause().catchError((_) {});
                } else {
                  if (_selectedAudioUrl != null) {
                    _playCatalogAudio(_selectedAudioUrl!);
                  }
                }
              },
              child: Container(
                width: 40,
                height: 40,
                margin: const EdgeInsets.only(right: 8),
                decoration: const BoxDecoration(
                  color: Colors.white10,
                  shape: BoxShape.circle,
                ),
                child: _isAudioDownloading
                    ? const Center(
                        child: SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2.0,
                          ),
                        ),
                      )
                    : Icon(
                        _isMiniPlayerPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                        color: Colors.white,
                        size: 22,
                      ),
              ),
            ),
            // Next / Use audio button
            GestureDetector(
              onTap: _enterAudioTrimmer,
              child: Container(
                width: 40,
                height: 40,
                margin: const EdgeInsets.only(right: 16),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.arrow_forward_rounded,
                  color: Colors.black,
                  size: 22,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAudioTrimmerScreen() {
    const double waveformHeight = 72.0;

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            // ── Full-screen black background ──
            Positioned.fill(
              child: Container(color: Colors.black),
            ),

            // ── Dark scrim at top and bottom ──
            Positioned(
              top: 0, left: 0, right: 0,
              height: 140,
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black87,
                      Colors.black.withOpacity(0.0),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: 0, left: 0, right: 0,
              height: 240,
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [
                      Colors.black87,
                      Colors.black.withOpacity(0.0),
                    ],
                  ),
                ),
              ),
            ),

            // ── Top: Close & Song info ──
            Positioned(
              top: 16, left: 16, right: 16,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // Left Close Button
                  Positioned(
                    left: 0,
                    top: 10,
                    child: GestureDetector(
                      onTap: () {
                        _catalogPlayer?.pause().catchError((_) {});
                        _trimScrollController.removeListener(_trimScrollListener);
                        setState(() {
                          _isAudioTrimmerOpen = false;
                          _isMusicOpen = false;
                        });
                        _openMusicPickerSheet(context);
                      },
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: const BoxDecoration(
                          color: Colors.black26,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.arrow_back_rounded, color: Colors.white, size: 20),
                      ),
                    ),
                  ),

                  // Album Art + Name column
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        decoration: BoxDecoration(
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.5),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            )
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: _selectedAudioImageUrl != null && _selectedAudioImageUrl!.isNotEmpty
                              ? Image.network(
                                  _selectedAudioImageUrl!,
                                  width: 54,
                                  height: 54,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => Container(
                                    width: 54,
                                    height: 54,
                                    color: Colors.white12,
                                    child: const Icon(Icons.music_note, color: Colors.white54, size: 28),
                                  ),
                                )
                              : Container(
                                  width: 54,
                                  height: 54,
                                  color: Colors.white12,
                                  child: const Icon(Icons.music_note, color: Colors.white54, size: 28),
                                ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        _selectedAudioName ?? '',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                          fontSize: 16,
                          letterSpacing: 0.1,
                          shadows: [
                            Shadow(color: Colors.black54, blurRadius: 4, offset: Offset(0, 1.5)),
                          ],
                        ),
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      if (_selectedAudioArtist != null)
                        Text(
                          _selectedAudioArtist!,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontWeight: FontWeight.w500,
                            fontSize: 12,
                            shadows: [
                              Shadow(color: Colors.black54, blurRadius: 4, offset: Offset(0, 1)),
                            ],
                          ),
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                    ],
                  ),

                  // Top Right Done button
                  Positioned(
                    right: 0,
                    top: 10,
                    child: GestureDetector(
                      onTap: () {
                        _catalogPlayer?.pause().catchError((_) {});
                        _trimScrollController.removeListener(_trimScrollListener);
                        
                        final double songDurationSeconds = _audioDuration == Duration.zero
                            ? 30.0
                            : _audioDuration.inMilliseconds / 1000.0;
                        final double cropStartSec = _audioTrimStart * songDurationSeconds;
                        final double cropDurationSec = _videoController?.value.duration.inSeconds.toDouble() ?? 15.0;

                        final clipId = 'audio_${DateTime.now().millisecondsSinceEpoch}';
                        final newClip = AudioClip(
                          id: clipId,
                          audioName: _selectedAudioName ?? 'Trimmed Audio',
                          artistName: _selectedAudioArtist ?? 'Unknown Artist',
                          imageUrl: _selectedAudioImageUrl,
                          audioUrl: _selectedAudioUrl!,
                          startTime: _playheadTime,
                          sourceDuration: _audioDuration == Duration.zero ? const Duration(seconds: 30) : _audioDuration,
                          trimStart: Duration(milliseconds: (cropStartSec * 1000).round()),
                          duration: Duration(milliseconds: (cropDurationSec * 1000).round()),
                          audioPlayer: AudioPlayer(),
                        );

                        newClip.audioPlayer.setAudioContext(AudioContext(
                          android: const AudioContextAndroid(
                            contentType: AndroidContentType.music,
                            usageType: AndroidUsageType.media,
                            audioFocus: AndroidAudioFocus.none,
                          ),
                          iOS: AudioContextIOS(
                            category: AVAudioSessionCategory.ambient,
                            options: const {},
                          ),
                        )).catchError((_) {});

                        setState(() {
                          newClip.isDownloading = false;
                          _audioClips.add(newClip);
                          _selectedAudioClipId = clipId;
                          _isAudioTrimmerOpen = false;
                          _isMusicOpen = false;
                          if (!_isTimelineMode) _slideController.reverse();
                        });

                        _syncAudioTracks();

                        _getOrCreateCachedAudio(_selectedAudioUrl!).then((localPath) {
                          if (mounted) {
                            setState(() {
                              newClip.localPath = localPath;
                            });
                            _syncAudioTracks();
                          }
                        }).catchError((e) {
                          _syncAudioTracks();
                        });
                      },
                      child: const Text(
                        'Done',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 17,
                          shadows: [
                            Shadow(color: Colors.black54, blurRadius: 4, offset: Offset(0, 1)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // ── Bottom: Hint + Waveform Scrubber ──
            Positioned(
              bottom: 40, left: 0, right: 0,
              child: Column(
                children: [
                  const Text(
                    'Choose the part you want for your reel.',
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 8),

                  // Play/Pause Control Button / Loading spinner
                  GestureDetector(
                    onTap: () {
                      if (_isAudioDownloading) return;
                      if (_isMiniPlayerPlaying) {
                        _catalogPlayer?.pause().catchError((_) {});
                      } else {
                        final startMs = (_audioTrimStart * _audioDuration.inMilliseconds).round();
                        _playCatalogAudio(_selectedAudioUrl!, seekTo: Duration(milliseconds: startMs));
                      }
                    },
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.black45,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white24, width: 1.5),
                      ),
                      child: _isAudioDownloading
                          ? const SizedBox(
                              width: 24,
                              height: 24,
                              child: CircularProgressIndicator(
                                color: Colors.white,
                                strokeWidth: 2.0,
                              ),
                            )
                          : Icon(
                              _isMiniPlayerPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                              color: Colors.white,
                              size: 24,
                            ),
                    ),
                  ),
                  const SizedBox(height: 8),



                  // Waveform scrubber (Fixed center selection box + scrollable lines)
                  SizedBox(
                    width: double.infinity,
                    height: waveformHeight + 12,
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final double screenWidth = constraints.maxWidth;
                        final double cropWindowWidth = screenWidth * 0.35;

                        final double songDurationSeconds = _audioDuration == Duration.zero
                            ? 30.0
                            : _audioDuration.inMilliseconds / 1000.0;
                        final double videoDurationSeconds = _videoController?.value.duration.inSeconds.toDouble() ?? 15.0;

                        final double durationRatio = videoDurationSeconds > 0
                            ? (songDurationSeconds / videoDurationSeconds)
                            : 2.0;
                        final double trackWidth = (cropWindowWidth * durationRatio).clamp(screenWidth * 2.0, screenWidth * 8.0);
                        final double horizontalPadding = (screenWidth - cropWindowWidth) / 2;

                        const double barWidth = 3.0;
                        const double barSpacing = 5.0;
                        const double step = barWidth + barSpacing;
                        final int barCount = (trackWidth / step).floor();
                        final double actualStep = trackWidth / (barCount - 1);

                        final double maxScroll = trackWidth - cropWindowWidth;
                        final double scrollOffset = _trimScrollController.hasClients
                            ? _trimScrollController.offset
                            : _audioTrimStart * maxScroll;

                        return Stack(
                          alignment: Alignment.center,
                          children: [
                            Positioned.fill(
                              child: NotificationListener<ScrollNotification>(
                                onNotification: (ScrollNotification notification) {
                                  if (notification is ScrollStartNotification) {
                                    debugPrint('LOGCAT_DEBUG_Music: Scrubber scroll started. Pausing catalog player.');
                                    _catalogPlayer?.pause().catchError((_) {});
                                  } else if (notification is ScrollUpdateNotification) {
                                    final double offset = notification.metrics.pixels;
                                    final double maxScroll = notification.metrics.maxScrollExtent;
                                    if (maxScroll > 0) {
                                      final double videoDurMs = (_videoController?.value.duration.inMilliseconds ?? 15000).toDouble();
                                      final double songDurMs = _audioDuration.inMilliseconds > 0 ? _audioDuration.inMilliseconds.toDouble() : 30000.0;
                                      final double maxTrimStart = ((songDurMs - videoDurMs) / songDurMs).clamp(0.0, 1.0);
                                      setState(() {
                                        _audioTrimStart = (offset / maxScroll).clamp(0.0, maxTrimStart);
                                      });
                                    }
                                  } else if (notification is ScrollEndNotification) {
                                    Future.microtask(() async {
                                      final double offset = notification.metrics.pixels;
                                      final double maxScroll = notification.metrics.maxScrollExtent;
                                      
                                      var dur = _audioDuration;
                                      if (dur == Duration.zero && _catalogPlayer != null) {
                                        final fetched = await _catalogPlayer!.getDuration().catchError((_) => null);
                                        if (fetched != null && fetched > Duration.zero) {
                                          dur = fetched;
                                          setState(() {
                                            _audioDuration = fetched;
                                          });
                                        }
                                      }
                                      if (dur == Duration.zero) {
                                        dur = const Duration(seconds: 30);
                                      }

                                      final double videoDurMs = (_videoController?.value.duration.inMilliseconds ?? 15000).toDouble();
                                      final double songDurMs = dur.inMilliseconds.toDouble();
                                      final double maxTrimStart = ((songDurMs - videoDurMs) / songDurMs).clamp(0.0, 1.0);

                                      if (maxScroll > 0) {
                                        setState(() {
                                          _audioTrimStart = (offset / maxScroll).clamp(0.0, maxTrimStart);
                                        });
                                      }

                                      final int startMs = (_audioTrimStart * dur.inMilliseconds).round().clamp(0, (dur.inMilliseconds - videoDurMs.round()).clamp(0, dur.inMilliseconds));
                                      debugPrint('LOGCAT_DEBUG_Music: Scrubber scroll ended. startMs: $startMs ms, trimStart: $_audioTrimStart, maxTrimStart: $maxTrimStart, duration: ${dur.inMilliseconds} ms');
                                      if (_selectedAudioUrl != null && _selectedAudioUrl!.isNotEmpty) {
                                        _playCatalogAudio(_selectedAudioUrl!, seekTo: Duration(milliseconds: startMs));
                                      }
                                    });
                                  }
                                  return false;
                                },
                                child: SingleChildScrollView(
                                  controller: _trimScrollController,
                                  scrollDirection: Axis.horizontal,
                                  physics: const ClampingScrollPhysics(),
                                child: Padding(
                                  padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
                                  child: Container(
                                    width: trackWidth,
                                    height: waveformHeight,
                                    alignment: Alignment.center,
                                    child: Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      crossAxisAlignment: CrossAxisAlignment.center,
                                      children: List.generate(barCount, (i) {
                                        final double barPos = i * actualStep;
                                        final bool inHighlight = barPos >= scrollOffset - 1.0 && barPos <= scrollOffset + cropWindowWidth + 1.0;
                                        final double h = 12.0 + 16.0 * ((((i * 7 + 13) % 17) / 17.0));
                                        return Container(
                                          width: barWidth,
                                          height: h,
                                          decoration: BoxDecoration(
                                            borderRadius: BorderRadius.circular(1.5),
                                            color: inHighlight
                                                ? Colors.white
                                                : Colors.white.withOpacity(0.38),
                                          ),
                                        );
                                      }),
                                    ),
                                  ),
                                ),
                              ),
                            )),

                            IgnorePointer(
                              child: SizedBox(
                                width: cropWindowWidth,
                                height: waveformHeight + 8,
                                child: Stack(
                                  children: [
                                    Container(
                                      decoration: BoxDecoration(
                                        color: Colors.white.withOpacity(0.06),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                    ),
                                    Container(
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(color: Colors.white, width: 2.5),
                                      ),
                                    ),

                                    // Playhead progress line within crop window
                                    Builder(
                                      builder: (context) {
                                        if (_audioDuration == Duration.zero || !_isMiniPlayerPlaying) {
                                          return const SizedBox.shrink();
                                        }
                                        final startMs = (_audioTrimStart * _audioDuration.inMilliseconds).round();
                                        final videoDurationMs = _videoController?.value.duration.inMilliseconds ?? 15000;
                                        final currentMs = _audioCurrentPosition.inMilliseconds;
                                        if (currentMs < startMs || currentMs > startMs + videoDurationMs) {
                                          return const SizedBox.shrink();
                                        }
                                        final double ratio = (currentMs - startMs) / videoDurationMs;
                                        return Positioned(
                                          left: ratio * (cropWindowWidth - 24) + 12,
                                          top: 4,
                                          bottom: 4,
                                          child: Container(
                                            width: 2.5,
                                            decoration: BoxDecoration(
                                              color: Colors.white,
                                              borderRadius: BorderRadius.circular(1),
                                              boxShadow: [
                                                BoxShadow(
                                                  color: Colors.black.withOpacity(0.5),
                                                  blurRadius: 2,
                                                )
                                              ],
                                            ),
                                          ),
                                        );
                                      }
                                    ),

                                    Positioned(
                                      left: 0, top: 0, bottom: 0,
                                      child: Container(
                                        width: 12,
                                        decoration: const BoxDecoration(
                                          color: Color(0xFFFFB900),
                                          borderRadius: BorderRadius.only(
                                            topLeft: Radius.circular(8),
                                            bottomLeft: Radius.circular(8),
                                          ),
                                        ),
                                      ),
                                    ),
                                    Positioned(
                                      right: 0, top: 0, bottom: 0,
                                      child: Container(
                                        width: 12,
                                        decoration: const BoxDecoration(
                                          color: Color(0xFFFF2D55),
                                          borderRadius: BorderRadius.only(
                                            topRight: Radius.circular(8),
                                            bottomRight: Radius.circular(8),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _openFiltersDialog() {
    VideoClip? selectedClip;
    if (_selectedVideoClipId != null) {
      final idx = _videoClips.indexWhere((c) => c.id == _selectedVideoClipId);
      if (idx != -1) selectedClip = _videoClips[idx];
    }
    final activeName = selectedClip != null ? selectedClip.filterName : _selectedFilterName;

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1C1C1E),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (context) => Container(
        padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Select Filter',
              style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 20),
            SizedBox(
              height: 100,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                itemCount: _filters.length,
                itemBuilder: (context, index) {
                  final f = _filters[index];
                  final isSelected = activeName == f['name'] || (activeName == null && f['name'] == 'Normal');
                  return GestureDetector(
                    onTap: () {
                      setState(() {
                        if (selectedClip != null) {
                          selectedClip.filterName = f['name'];
                          selectedClip.colorFilter = f['filter'];
                        } else {
                          _selectedFilterName = f['name'];
                          _activeColorFilter = f['filter'];
                          if (_videoClips.isNotEmpty) {
                            _videoClips.first.filterName = f['name'];
                            _videoClips.first.colorFilter = f['filter'];
                          }
                        }
                      });
                      _notifyRenderManager();
                      Navigator.pop(context);
                    },
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 8),
                      width: 80,
                      decoration: BoxDecoration(
                        color: isSelected ? Colors.white12 : Colors.transparent,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: isSelected ? Colors.white : Colors.white10),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.filter_vintage_outlined, color: isSelected ? Colors.white : Colors.white60),
                          const SizedBox(height: 6),
                          Text(f['name'], style: TextStyle(color: isSelected ? Colors.white : Colors.white60, fontSize: 12)),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Map<String, String> _parseStickerText(String text) {
    String topHeader = "SPECIAL OFFER";
    String mainText = text;
    String footer = "LIMITED TIME OFFER";

    final upper = text.toUpperCase();

    if (upper.startsWith("BUY ") && upper.contains(" GET ") && upper.endsWith(" FREE")) {
      topHeader = upper.substring(0, upper.lastIndexOf(" FREE"));
      mainText = "FREE";
    } else if (upper.startsWith("BUY ")) {
      topHeader = "BUY & SAVE";
      mainText = upper;
    } else if (upper.contains("MEAL DEAL") || upper.contains("COMBO") || upper.contains("FEAST") || upper.contains("PACK") || upper.contains("BUCKET") || upper.contains("COMBO")) {
      topHeader = "COMBO DEAL";
      mainText = upper;
    } else if (upper.contains("OFF")) {
      topHeader = "DISCOUNT";
      mainText = upper;
    } else if (upper.contains("HAPPY HOUR")) {
      topHeader = "HAPPY HOUR";
      mainText = upper;
    } else if (upper.contains("LATE NIGHT")) {
      topHeader = "LATE NIGHT";
      mainText = upper;
    } else if (upper.contains("£") || upper.contains("\$") || upper.contains("FOR £") || upper.contains("FOR \$") || upper.contains("FROM ")) {
      topHeader = "BEST PRICE";
      mainText = upper;
    } else if (upper.startsWith("FREE ")) {
      topHeader = "FREE OFFER";
      mainText = upper.substring(5);
    }

    return {
      'header': topHeader,
      'main': mainText,
      'footer': footer,
    };
  }

  Widget _buildPhysicalSticker(String stickerText) {
    final parts = _parseStickerText(stickerText);
    final topHeader = parts['header']!;
    final mainText = parts['main']!;
    final footer = parts['footer']!;

    return Container(
      padding: const EdgeInsets.all(4.0),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.35),
            blurRadius: 10,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: const Color(0xFFFFC72C),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFDAA520), width: 1.5),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(
                color: const Color(0xFFD12920),
                borderRadius: BorderRadius.circular(4),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.15),
                    blurRadius: 2,
                    offset: const Offset(0, 1),
                  ),
                ],
              ),
              child: Text(
                topHeader.toUpperCase(),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 10,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.2,
                  decoration: TextDecoration.none,
                ),
              ),
            ),
            const SizedBox(height: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 220),
              child: Text(
                mainText.toUpperCase(),
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: const Color(0xFF1E1E1E),
                  fontSize: (mainText.length > 15 ? 12.0 : 16.0),
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.5,
                  decoration: TextDecoration.none,
                  shadows: const [
                    Shadow(
                      color: Colors.white70,
                      offset: Offset(1, 1),
                      blurRadius: 0,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: const Color(0xFF6B1D0E),
                borderRadius: BorderRadius.circular(4),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.15),
                    blurRadius: 2,
                    offset: const Offset(0, 1),
                  ),
                ],
              ),
              child: Text(
                footer.toUpperCase(),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 8,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.0,
                  decoration: TextDecoration.none,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  bool _isEmojiSticker(String sticker) {
    final List<String> emojis = ['🔥', '✨', '😂', '👑', '😎', '🎉', '🌟', '💖', '🎬', '☕'];
    return emojis.contains(sticker);
  }

  void _openStickersDialog() {
    final Map<String, List<String>> stickerCategories = {
      'Emojis': ['🔥', '✨', '😂', '👑', '😎', '🎉', '🌟', '💖', '🎬', '☕'],
      'Buy X Get Y': [
        'Buy 1 Get 1 Free',
        'Buy 1 Get 2 Free',
        'Buy 2 Get 1 Free',
        'Buy 2 Get 2 Free',
        'Buy 3 Get 1 Free',
        'Buy 4 Get 2 Free',
        'Buy Any 2, Get 1 at 50% Off',
      ],
      'Combos': [
        'Meal Deal – Burger + Fries + Drink',
        'Family Feast (Serves 4)',
        'Friends Combo (Serves 2)',
        'Party Pack',
        'Chicken Bucket Deal',
        'Pizza & Wings Combo',
        'Wrap Meal Deal',
        'Kids Meal Deal',
      ],
      'Discounts': [
        '10% Off',
        '15% Off',
        '20% Off',
        '25% Off',
        '30% Off',
        '40% Off',
        'Flat 50% Off on Selected Items',
        'Happy Hour 3 PM – 6 PM',
        'Buy 1 Drink, Get 1 Free',
        '20% Off During Happy Hours',
      ],
      'Fixed Price': [
        'Any Pizza for £9.99',
        'Any 2 Burgers for £12.99',
        'Lunch from £5.99',
        'Family Meal for £24.99',
        'Mix & Match – Any 3 Items for £15',
      ],
      'Free Items': [
        'Free Fries with Any Burger',
        'Free Garlic Bread with Pizza',
        'Free Soft Drink with Wrap',
        'Free Dessert on Orders Over £25',
        'Free Dipping Sauce',
      ],
      'Spend Offers': [
        'Spend £20 – Get Free Fries',
        'Spend £30 – Get Free Pizza',
        'Spend £40 – Get 10% Off',
        'Spend £50 – Free Delivery',
      ],
      'Specials': [
        'Student Discount – 15% Off',
        'NHS Discount',
        'Blue Light Discount',
        'Teacher Discount',
        'Buy 9 Coffees, Get 1 Free',
        'Earn Points Every Order',
        'Double Points Tuesday',
        'Birthday Free Meal',
      ],
      'Weekly Deals': [
        'Monday Burger Deal',
        'Tuesday Taco Deal',
        'Wednesday Wing Night',
        'Thursday Pizza Night',
        'Friday Family Feast',
        'Saturday Grill Special',
        'Sunday Roast Deal',
      ],
      'Seasonal': [
        'Summer Specials',
        'Christmas Meal Deals',
        'Valentine\'s Dinner',
        'Easter Offers',
        'Ramadan Specials',
        'Back to School Deals',
      ],
      'Flash Sales': [
        'Today Only – 30% Off',
        'Weekend Special',
        '24-Hour Flash Deal',
        'Limited Time Offer',
        'First 100 Customers Only',
        'Order via App & Save 20%',
        'First Online Order – 25% Off',
        'App Exclusive Combo',
        'Exclusive Coupon Code',
      ],
      'Popular': [
        'Kids Eat Free',
        'All You Can Eat',
        'Unlimited Wings',
        'Bottomless Soft Drinks',
        'Buy Any Pizza, Get the Second Half Price',
        'Any 3 Sides for £9.99',
        'Mix & Match Box',
        'Chef\'s Special Combo',
        'Early Bird Special',
        'Date Night Meal for Two',
      ]
    };

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => _StickersBottomSheet(
        categories: stickerCategories,
        onStickerSelected: (sticker) {
          setState(() {
            _selectedStickers.add(sticker);
            _stickerPositions.add(const Offset(150, 200));
          });
          _notifyRenderManager();
          Navigator.pop(context);
        },
      ),
    );
  }

  void _toggleVoiceover() {
    _openVoiceoverSheet();
  }

  void _openVoiceoverSheet() {
    if (!_isTimelineMode) {
      setState(() {
        _isTimelineMode = true;
      });
      _slideController.forward();
    }

    int voiceoverCount = _audioClips.where((c) => c.isVoiceover || c.audioName.startsWith('Voiceover')).length + 1;
    bool isRecording = false;
    AudioClip? activeVoiceoverClip;
    Duration recordingStart = Duration.zero;
    Timer? recordTimer;

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1C1C1E),
      isDismissible: false,
      enableDrag: false,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            void stopRecordingInternal() {
              if (isRecording) {
                isRecording = false;
                recordTimer?.cancel();
                recordTimer = null;
                _pausePlayback();
                _isVoiceRecording = false;
                if (mounted) setState(() {});
              }
            }

            void startRecordingInternal() {
              isRecording = true;
              _isVoiceRecording = true;
              recordingStart = _playheadTime;
              final clipId = 'voiceover_${DateTime.now().millisecondsSinceEpoch}';
              final newClip = AudioClip(
                id: clipId,
                audioName: 'Voiceover $voiceoverCount',
                artistName: 'Voiceover',
                audioUrl: 'https://www.soundhelix.com/examples/mp3/SoundHelix-Song-8.mp3',
                startTime: recordingStart,
                sourceDuration: const Duration(minutes: 5),
                trimStart: Duration.zero,
                duration: const Duration(milliseconds: 200),
                volume: 1.0,
                audioPlayer: AudioPlayer(),
                isVoiceover: true,
              );

              setState(() {
                _audioClips.add(newClip);
                activeVoiceoverClip = newClip;
              });
              setSheetState(() {});

              _togglePlayback(); // play video while recording

              recordTimer = Timer.periodic(const Duration(milliseconds: 30), (timer) {
                if (!isRecording) {
                  timer.cancel();
                  return;
                }
                final elapsed = _playheadTime - recordingStart;
                final maxAllowedMs = _totalDuration.inMilliseconds - recordingStart.inMilliseconds;
                if (elapsed.inMilliseconds > 100) {
                  setState(() {
                    activeVoiceoverClip?.duration = Duration(milliseconds: elapsed.inMilliseconds.clamp(0, maxAllowedMs));
                  });
                }
                setSheetState(() {});
                if (_playheadTime >= _totalDuration || !_isPlaying) {
                  setState(() {
                    activeVoiceoverClip?.duration = Duration(milliseconds: maxAllowedMs > 0 ? maxAllowedMs : 200);
                  });
                  stopRecordingInternal();
                  setSheetState(() {});
                }
              });
            }

            final double maxMs = _totalDuration.inMilliseconds > 0 ? _totalDuration.inMilliseconds.toDouble() : 15000.0;
            final double elapsedMs = activeVoiceoverClip != null ? activeVoiceoverClip!.duration.inMilliseconds.toDouble() : 0.0;
            final double recordingProgress = (elapsedMs / maxMs).clamp(0.0, 1.0);

            return Container(
              height: 220,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Column(
                children: [
                  // Top Drag Handle
                  Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white30,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const Spacer(),
                  // Center Record / Stop Button with Progress Ring
                  GestureDetector(
                    onTap: () {
                      if (isRecording) {
                        stopRecordingInternal();
                        setSheetState(() {});
                      } else {
                        startRecordingInternal();
                      }
                    },
                    child: SizedBox(
                      width: 80,
                      height: 80,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          if (isRecording)
                            CustomPaint(
                              size: const Size(80, 80),
                              painter: VoiceoverProgressPainter(
                                progress: recordingProgress,
                                trackColor: const Color(0xFF444444),
                                progressColor: const Color(0xFFE000C9),
                                strokeWidth: 6.0,
                              ),
                            )
                          else
                            Container(
                              width: 80,
                              height: 80,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(color: Colors.white, width: 4),
                              ),
                            ),
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 150),
                            width: isRecording ? 28 : 58,
                            height: isRecording ? 28 : 58,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(isRecording ? 6 : 29),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const Spacer(),
                  // Bottom Row: Cancel | Voiceover | Done
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      GestureDetector(
                        onTap: () {
                          if (isRecording) {
                            stopRecordingInternal();
                            if (activeVoiceoverClip != null) {
                              setState(() {
                                _audioClips.removeWhere((c) => c.id == activeVoiceoverClip!.id);
                              });
                            }
                          }
                          Navigator.pop(sheetContext);
                        },
                        child: const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                          child: Text(
                            'Cancel',
                            style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w500),
                          ),
                        ),
                      ),
                      const Text(
                        'Voiceover',
                        style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                      GestureDetector(
                        onTap: () {
                          if (isRecording) {
                            stopRecordingInternal();
                          }
                          Navigator.pop(sheetContext);
                        },
                        child: const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                          child: Text(
                            'Done',
                            style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    ).then((_) {
      if (isRecording) {
        isRecording = false;
        recordTimer?.cancel();
        recordTimer = null;
        _pausePlayback();
        _isVoiceRecording = false;
        if (mounted) setState(() {});
      }
    });
  }

  Future<File> _rasterizeTextClipToPng(TextClip clip, double videoWidth, double videoHeight) async {
    final double scaleFactor = videoHeight / 640.0;
    final double paddingX = 8.0 * scaleFactor;
    final double paddingY = 4.0 * scaleFactor;

    // Layout the text matching the editor constraints scaled to video resolution
    final double maxTextWidth = (360.0 - 32.0) * scaleFactor; // matching parentWidth - 32 in UI
    final textColor = clip.hasBackground
        ? (clip.color == Colors.white || clip.color == Colors.yellow ? Colors.black : Colors.white)
        : clip.color;

    final baseStyle = _getTextStyle(
      clip.fontFamily,
      clip.fontSize * scaleFactor,
      textColor,
      effect: clip.effect,
    );

    final TextSpan span = clip.styledRanges.isNotEmpty
        ? _buildRichTextSpan(
            text: clip.text,
            baseStyle: baseStyle,
            styledRanges: clip.styledRanges,
            baseFontFamily: clip.fontFamily,
            globalEffect: clip.effect,
          )
        : TextSpan(
            text: clip.text,
            style: baseStyle,
          );

    final painter = TextPainter(
      text: span,
      textDirection: TextDirection.ltr,
      textAlign: clip.alignment,
    );
    painter.layout(maxWidth: maxTextWidth);

    final double boxWidth = painter.width + (paddingX * 2);
    final double boxHeight = painter.height + (paddingY * 2);

    final double posX = clip.position.dx * videoWidth;
    final double posY = clip.position.dy * videoHeight;

    final double centerX = posX + (boxWidth / 2);
    final double centerY = posY + (boxHeight / 2);

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);

    canvas.save();
    canvas.translate(centerX, centerY);
    if (clip.rotation != 0.0) {
      canvas.rotate(clip.rotation);
    }
    if (clip.scale != 1.0) {
      canvas.scale(clip.scale);
    }
    canvas.translate(-boxWidth / 2, -boxHeight / 2);

    if (clip.hasBackground) {
      final bgPaint = Paint()
        ..color = clip.color == Colors.white || clip.color == Colors.yellow
            ? Colors.black.withOpacity(0.7)
            : clip.color
        ..style = PaintingStyle.fill;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(0, 0, boxWidth, boxHeight),
          Radius.circular(6.0 * scaleFactor),
        ),
        bgPaint,
      );
    }

    painter.paint(canvas, Offset(paddingX, paddingY));
    canvas.restore();

    final picture = recorder.endRecording();
    final img = await picture.toImage(videoWidth.round(), videoHeight.round());
    final byteData = await img.toByteData(format: ui.ImageByteFormat.png);
    final buffer = byteData!.buffer.asUint8List();

    final tempDir = await getTemporaryDirectory();
    final file = File('${tempDir.path}/text_${clip.id}.png');
    await file.writeAsBytes(buffer);

    return file;
  }

  Future<File> _rasterizeEmojiToPng({
    required String emoji,
    required double videoWidth,
    required double videoHeight,
    required double parentWidth,
    required double parentHeight,
    required Offset position,
    required double scale,
    required double rotation,
    required int index,
  }) async {
    final double posX = (position.dx / parentWidth) * videoWidth;
    final double posY = (position.dy / parentHeight) * videoHeight;
    final double scaleFactor = videoHeight / parentHeight;

    final List<String> emojisList = ['🔥', '✨', '😂', '👑', '😎', '🎉', '🌟', '💖', '🎬', '☕'];
    final bool isEmoji = emojisList.contains(emoji);

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);

    if (isEmoji) {
      final double emojiSize = videoHeight * 0.08;
      final textPainter = TextPainter(
        text: TextSpan(
          text: emoji,
          style: TextStyle(
            fontSize: emojiSize,
            fontFamily: 'Noto Color Emoji',
          ),
        ),
        textDirection: TextDirection.ltr,
      );
      textPainter.layout();

      final double boxWidth = textPainter.width;
      final double boxHeight = textPainter.height;
      final double centerX = posX + (boxWidth / 2);
      final double centerY = posY + (boxHeight / 2);

      canvas.save();
      canvas.translate(centerX, centerY);
      if (rotation != 0.0) {
        canvas.rotate(rotation);
      }
      if (scale != 1.0) {
        canvas.scale(scale);
      }
      canvas.translate(-boxWidth / 2, -boxHeight / 2);
      textPainter.paint(canvas, Offset.zero);
      canvas.restore();
    } else {
      final double paddingOuter = 4.0 * scaleFactor;
      final double paddingInnerX = 14.0 * scaleFactor;
      final double paddingInnerY = 10.0 * scaleFactor;
      final double borderRadiusOuter = 16.0 * scaleFactor;
      final double borderRadiusInner = 12.0 * scaleFactor;

      String topHeader = "SPECIAL OFFER";
      String mainText = emoji;
      String footer = "LIMITED TIME OFFER";

      final upperText = emoji.toUpperCase();
      if (upperText.startsWith("BUY ") && upperText.contains(" GET ") && upperText.endsWith(" FREE")) {
        topHeader = upperText.substring(0, upperText.lastIndexOf(" FREE"));
        mainText = "FREE";
      } else if (upperText.startsWith("BUY ")) {
        topHeader = "BUY & SAVE";
        mainText = upperText;
      } else if (upperText.contains("MEAL DEAL") || upperText.contains("COMBO") || upperText.contains("FEAST") || upperText.contains("PACK") || upperText.contains("BUCKET") || upperText.contains("COMBO")) {
        topHeader = "COMBO DEAL";
        mainText = upperText;
      } else if (upperText.contains("OFF")) {
        topHeader = "DISCOUNT";
        mainText = upperText;
      } else if (upperText.contains("HAPPY HOUR")) {
        topHeader = "HAPPY HOUR";
        mainText = upperText;
      } else if (upperText.contains("LATE NIGHT")) {
        topHeader = "LATE NIGHT";
        mainText = upperText;
      } else if (upperText.contains("£") || upperText.contains("\$") || upperText.contains("FOR £") || upperText.contains("FOR \$") || upperText.contains("FROM ")) {
        topHeader = "BEST PRICE";
        mainText = upperText;
      } else if (upperText.startsWith("FREE ")) {
        topHeader = "FREE OFFER";
        mainText = upperText.substring(5);
      }

      final headerPainter = TextPainter(
        text: TextSpan(
          text: topHeader.toUpperCase(),
          style: TextStyle(
            color: Colors.white,
            fontSize: 10.0 * scaleFactor,
            fontWeight: FontWeight.w900,
            letterSpacing: 1.2 * scaleFactor,
          ),
        ),
        textDirection: TextDirection.ltr,
      );
      headerPainter.layout();

      final mainPainter = TextPainter(
        text: TextSpan(
          text: mainText.toUpperCase(),
          style: TextStyle(
            color: const Color(0xFF1E1E1E),
            fontSize: (mainText.length > 15 ? 12.0 : 16.0) * scaleFactor,
            fontWeight: FontWeight.w900,
            letterSpacing: 0.5 * scaleFactor,
          ),
        ),
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.center,
      );
      mainPainter.layout(maxWidth: 220.0 * scaleFactor);

      final footerPainter = TextPainter(
        text: TextSpan(
          text: footer.toUpperCase(),
          style: TextStyle(
            color: Colors.white,
            fontSize: 8.0 * scaleFactor,
            fontWeight: FontWeight.w900,
            letterSpacing: 1.0 * scaleFactor,
          ),
        ),
        textDirection: TextDirection.ltr,
      );
      footerPainter.layout();

      final double headerW = headerPainter.width + (16.0 * scaleFactor);
      final double headerH = headerPainter.height + (6.0 * scaleFactor);

      final double footerW = footerPainter.width + (16.0 * scaleFactor);
      final double footerH = footerPainter.height + (4.0 * scaleFactor);

      final double contentWidth = [headerW, mainPainter.width, footerW].reduce((a, b) => a > b ? a : b);
      final double innerBoxWidth = contentWidth + (paddingInnerX * 2);

      final double innerBoxHeight = paddingInnerY * 2 + headerH + (6.0 * scaleFactor) + mainPainter.height + (6.0 * scaleFactor) + footerH;

      final double boxWidth = innerBoxWidth + (paddingOuter * 2);
      final double boxHeight = innerBoxHeight + (paddingOuter * 2);

      final double centerX = posX + (boxWidth / 2);
      final double centerY = posY + (boxHeight / 2);

      canvas.save();
      canvas.translate(centerX, centerY);
      if (rotation != 0.0) {
        canvas.rotate(rotation);
      }
      if (scale != 1.0) {
        canvas.scale(scale);
      }
      canvas.translate(-boxWidth / 2, -boxHeight / 2);

      final whitePaint = Paint()
        ..color = Colors.white
        ..style = PaintingStyle.fill;
      final RRect outerRRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(0, 0, boxWidth, boxHeight),
        Radius.circular(borderRadiusOuter),
      );
      canvas.drawRRect(outerRRect, whitePaint);

      final shadowPaint = Paint()
        ..color = Colors.black.withOpacity(0.2)
        ..style = PaintingStyle.fill;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(0, 4.0 * scaleFactor, boxWidth, boxHeight),
          Radius.circular(borderRadiusOuter),
        ),
        shadowPaint,
      );
      canvas.drawRRect(outerRRect, whitePaint);

      final yellowPaint = Paint()
        ..color = const Color(0xFFFFC72C)
        ..style = PaintingStyle.fill;
      final borderPaint = Paint()
        ..color = const Color(0xFFDAA520)
        ..strokeWidth = 1.5 * scaleFactor
        ..style = PaintingStyle.stroke;

      final RRect innerRRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(paddingOuter, paddingOuter, innerBoxWidth, innerBoxHeight),
        Radius.circular(borderRadiusInner),
      );
      canvas.drawRRect(innerRRect, yellowPaint);
      canvas.drawRRect(innerRRect, borderPaint);

      final double headerLeft = paddingOuter + (innerBoxWidth - headerW) / 2;
      final double headerTop = paddingOuter + paddingInnerY;

      final redPaint = Paint()
        ..color = const Color(0xFFD12920)
        ..style = PaintingStyle.fill;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(headerLeft, headerTop, headerW, headerH),
          Radius.circular(4.0 * scaleFactor),
        ),
        redPaint,
      );
      headerPainter.paint(
        canvas,
        Offset(headerLeft + (8.0 * scaleFactor), headerTop + (3.0 * scaleFactor)),
      );

      final double mainLeft = paddingOuter + (innerBoxWidth - mainPainter.width) / 2;
      final double mainTop = headerTop + headerH + (6.0 * scaleFactor);

      final shadowPainter = TextPainter(
        text: TextSpan(
          text: mainText.toUpperCase(),
          style: TextStyle(
            color: Colors.white70,
            fontSize: (mainText.length > 15 ? 12.0 : 16.0) * scaleFactor,
            fontWeight: FontWeight.w900,
            letterSpacing: 0.5 * scaleFactor,
          ),
        ),
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.center,
      );
      shadowPainter.layout(maxWidth: 220.0 * scaleFactor);
      shadowPainter.paint(canvas, Offset(mainLeft + 1.0 * scaleFactor, mainTop + 1.0 * scaleFactor));
      mainPainter.paint(canvas, Offset(mainLeft, mainTop));

      final double footerLeft = paddingOuter + (innerBoxWidth - footerW) / 2;
      final double footerTop = mainTop + mainPainter.height + (6.0 * scaleFactor);

      final maroonPaint = Paint()
        ..color = const Color(0xFF6B1D0E)
        ..style = PaintingStyle.fill;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(footerLeft, footerTop, footerW, footerH),
          Radius.circular(4.0 * scaleFactor),
        ),
        maroonPaint,
      );
      footerPainter.paint(
        canvas,
        Offset(footerLeft + (8.0 * scaleFactor), footerTop + (2.0 * scaleFactor)),
      );

      canvas.restore();
    }

    final picture = recorder.endRecording();
    final img = await picture.toImage(videoWidth.round(), videoHeight.round());
    final byteData = await img.toByteData(format: ui.ImageByteFormat.png);
    final buffer = byteData!.buffer.asUint8List();

    final tempDir = await getTemporaryDirectory();
    final file = File('${tempDir.path}/emoji_$index.png');
    await file.writeAsBytes(buffer);
    print('Sticker PNG generated programmatically: ${file.path}, size: ${file.lengthSync()} bytes');
    return file;
  }

  Future<File?> _captureTextClipToPng(TextClip clip, double videoWidth, double videoHeight) async {
    try {
      final key = _clipKeys['capture_${clip.id}'];
      if (key == null) {
        print('Error: Capture key for text clip ${clip.id} is null');
        return null;
      }
      final boundary = key.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) {
        print('Error: RepaintBoundary context is null for text clip ${clip.id}');
        return null;
      }
      
      final double pixelRatio = videoWidth / boundary.size.width;
      final img = await boundary.toImage(pixelRatio: pixelRatio);
      final byteData = await img.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) return null;
      final bytes = byteData.buffer.asUint8List();
      
      final tempDir = await getTemporaryDirectory();
      final file = File('${tempDir.path}/text_clip_${clip.id}.png');
      await file.writeAsBytes(bytes);
      print('Text clip ${clip.id} captured successfully: ${file.path}, size: ${file.lengthSync()} bytes');
      return file;
    } catch (e) {
      print('Error capturing text clip ${clip.id}: $e');
      return null;
    }
  }

  Future<void> _saveToDraft() async {
    try {
      final directory = await getApplicationDocumentsDirectory();
      final file = File('${directory.path}/drafts.json');
      
      List<dynamic> drafts = [];
      if (file.existsSync()) {
        final content = file.readAsStringSync();
        if (content.isNotEmpty) {
          drafts = json.decode(content);
        }
      }
      
      final draftMap = {
        'id': 'draft_${DateTime.now().millisecondsSinceEpoch}',
        'isVideo': widget.isVideo,
        'mediaPath': widget.mediaPath,
        'mockUrl': widget.mockUrl,
        'selectedFilterName': _selectedFilterName,
        'isMuted': _isMuted,
        'videoClips': _videoClips.map((c) => {
          'id': c.id,
          'mediaPath': c.mediaPath,
          'mockUrl': c.mockUrl,
          'sourceDurationMs': c.sourceDuration.inMilliseconds,
          'trimStartMs': c.trimStart.inMilliseconds,
          'trimEndMs': c.trimEnd.inMilliseconds,
          'speed': c.speed,
          'isFitMode': c.isFitMode,
          'volume': c.volume,
          'filterName': c.filterName,
          'isVideo': c.isVideo,
          'transitionType': c.transition?.type.index,
          'transitionDuration': c.transition?.durationSec,
        }).toList(),
        'audioClips': _audioClips.map((c) => {
          'id': c.id,
          'audioName': c.audioName,
          'artistName': c.artistName,
          'imageUrl': c.imageUrl,
          'audioUrl': c.audioUrl,
          'localPath': c.localPath,
          'startTimeMs': c.startTime.inMilliseconds,
          'sourceDurationMs': c.sourceDuration.inMilliseconds,
          'trimStartMs': c.trimStart.inMilliseconds,
          'durationMs': c.duration.inMilliseconds,
          'volume': c.volume,
          'isVoiceover': c.isVoiceover,
        }).toList(),
        'textClips': _textClips.map((c) => {
          'id': c.id,
          'text': c.text,
          'startTimeMs': c.startTime.inMilliseconds,
          'durationMs': c.duration.inMilliseconds,
          'colorValue': c.color.value,
          'fontSize': c.fontSize,
          'fontFamily': c.fontFamily,
          'positionX': c.position.dx,
          'positionY': c.position.dy,
          'alignmentIndex': c.alignment.index,
          'hasBackground': c.hasBackground,
          'effect': c.effect,
          'animation': c.animation,
          'rotation': c.rotation,
          'scale': c.scale,
        }).toList(),
        'stickers': _selectedStickers,
        'stickerPositions': _stickerPositions.map((p) => {'dx': p.dx, 'dy': p.dy}).toList(),
        'dateCreated': DateTime.now().toIso8601String(),
      };
      
      drafts.insert(0, draftMap);
      await file.writeAsString(json.encode(drafts));
      print('Draft saved successfully to drafts.json!');
    } catch (e) {
      print('Error saving draft: $e');
    }
  }

  Future<bool> _handleExit() async {
    final result = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        decoration: const BoxDecoration(
          color: Color(0xFF212124),
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        padding: EdgeInsets.fromLTRB(20, 12, 20, 24 + MediaQuery.of(context).padding.bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top Center Drag Handle
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 18),

            // Title
            const Text(
              'Save draft?',
              style: TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 6),

            // Subtitle
            const Text(
              'If you go back now, you will lose this draft.',
              style: TextStyle(
                color: Colors.white70,
                fontSize: 13.5,
              ),
            ),
            const SizedBox(height: 16),

            // Option 1: Start over (Discard)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.pop(context, 'discard'),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: const Text(
                  'Start over',
                  style: TextStyle(
                    color: Color(0xFFED4956),
                    fontSize: 15.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),

            // Option 2: Save draft
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.pop(context, 'save'),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: const Text(
                  'Save draft',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),

            // Option 3: Keep editing
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.pop(context, 'cancel'),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: const Text(
                  'Keep editing',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );

    if (result == 'save') {
      await _saveToDraft();
      if (mounted) Navigator.of(context).pop();
      return true;
    } else if (result == 'discard') {
      if (mounted) Navigator.of(context).pop();
      return true;
    }
    return false;
  }

  bool _isExportingVideo = false;
  double _exportProgress = 0.0;

  void _finishEditing() async {
    _pausePlayback();

    // Serialize audio clips
    String? audioTitle;
    String? audioUrl;
    String? audioPath;
    int trimStartMs = 0;
    int trimEndMs = 0;

    final List<Map<String, dynamic>> serializedAudioClips = _audioClips.map((ac) {
      return {
        'id': ac.id,
        'audioName': ac.audioName,
        'artistName': ac.artistName,
        'audioUrl': ac.audioUrl,
        'localPath': ac.localPath,
        'imageUrl': ac.imageUrl,
        'startTimeMs': ac.startTime.inMilliseconds,
        'durationMs': ac.duration.inMilliseconds,
        'trimStartMs': ac.trimStart.inMilliseconds,
        'volume': ac.volume,
        'isVoiceover': ac.isVoiceover,
      };
    }).toList();

    if (_audioClips.isNotEmpty) {
      final firstAudio = _audioClips.first;
      audioTitle = firstAudio.artistName.isNotEmpty
          ? "${firstAudio.audioName} • ${firstAudio.artistName}"
          : firstAudio.audioName;
      audioUrl = firstAudio.audioUrl;
      audioPath = firstAudio.localPath;
      trimStartMs = firstAudio.trimStart.inMilliseconds;
      trimEndMs = (firstAudio.trimStart + firstAudio.duration).inMilliseconds;
    }

    void navigateToPublish(String finalOutputPath) {
      if (!mounted) return;
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (context) => PublishReelScreen(
            mediaPath: finalOutputPath,
            isVideo: true,
            isMuted: _isMuted,
            filterName: _selectedFilterName,
            audioTitle: audioTitle,
            audioUrl: audioUrl,
            audioPath: audioPath,
            videoClips: _videoClips.map((c) => {
              'id': c.id,
              'mediaPath': c.mediaPath,
              'mockUrl': c.mockUrl,
              'sourceDurationMs': c.sourceDuration.inMilliseconds,
              'trimStartMs': c.trimStart.inMilliseconds,
              'trimEndMs': c.trimEnd.inMilliseconds,
              'speed': c.speed,
              'isFitMode': c.isFitMode,
              'volume': c.volume,
              'scale': c.scale != 1.0 ? c.scale : _videoScale,
              'rotation': c.rotation != 0.0 ? c.rotation : _videoRotation,
              'offsetX': c.offset != Offset.zero ? c.offset.dx : _videoOffset.dx,
              'offsetY': c.offset != Offset.zero ? c.offset.dy : _videoOffset.dy,
              'filterName': c.filterName,
              'isVideo': c.isVideo,
              'transitionType': c.transition?.type.index,
              'transitionDuration': c.transition?.durationSec,
            }).toList(),
            textClips: _textClips.map((c) => {
              'id': c.id,
              'text': c.text,
              'startTimeMs': c.startTime.inMilliseconds,
              'durationMs': c.duration.inMilliseconds,
              'color': c.color.value,
              'positionDx': c.position.dx,
              'positionDy': c.position.dy,
              'hasBackground': c.hasBackground,
            }).toList(),
            stickers: _selectedStickers,
            audioClips: serializedAudioClips.isNotEmpty ? serializedAudioClips : null,
            trimStartMs: trimStartMs,
            trimEndMs: trimEndMs,
          ),
        ),
      );
    }

    // 1. FAST PATH A: Master video completely rendered in background (< 50ms)
    if (RenderManager.instance.isFinalReady) {
      final preparedPath = RenderManager.instance.preparedFinalPath!;
      debugPrint('LOGCAT_DEBUG_FOR_EDIT: [Next] 🚀 Master video is fully ready. Instant Next: $preparedPath');
      navigateToPublish(preparedPath);
      return;
    }

    // 2. FAST PATH B: Progressive Playback! First segment already ready (< 50ms)
    final readySegments = RenderManager.instance.readySegments;
    if (readySegments.isNotEmpty && File(readySegments.first).existsSync()) {
      final firstSeg = readySegments.first;
      debugPrint('LOGCAT_DEBUG_FOR_EDIT: [Next] 🚀 Progressive Instant Next: First segment ready (${readySegments.length}/${_videoClips.length}). Playing immediately: $firstSeg');
      navigateToPublish(firstSeg);
      return;
    }

    // 3. MINIMAL AWAIT PATH: User tapped Next in the first fraction of a second
    // Wait ONLY for the first playable segment (~0.3s - 0.5s), NOT the whole video!
    bool dialogDismissed = false;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) => PopScope(
        canPop: false,
        child: Dialog(
          backgroundColor: const Color(0xFF1A1A1A),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
            child: ValueListenableBuilder<RenderStatus>(
              valueListenable: RenderManager.instance.statusNotifier,
              builder: (context, status, _) {
                return const Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 44,
                      height: 44,
                      child: CircularProgressIndicator(
                        valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF0095F6)),
                        strokeWidth: 3,
                      ),
                    ),
                    SizedBox(height: 20),
                    Text(
                      'Starting Reel Preview...',
                      style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                    SizedBox(height: 8),
                    Text(
                      'Preparing first segment...',
                      style: TextStyle(color: Colors.white70, fontSize: 13),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    ).then((_) {
      dialogDismissed = true;
    });

    final firstPlayablePath = await RenderManager.instance.getOrAwaitFirstSegment();
    if (mounted && !dialogDismissed) {
      Navigator.of(context, rootNavigator: true).pop();
    }

    final String pathToUse = (firstPlayablePath != null && File(firstPlayablePath).existsSync())
        ? firstPlayablePath
        : (_videoClips.isNotEmpty ? (_videoClips.first.mediaPath ?? widget.mediaPath ?? '') : (widget.mediaPath ?? ''));

    debugPrint('LOGCAT_DEBUG_FOR_EDIT: [Next] Progressive preview starting with: $pathToUse');

    if (pathToUse.isNotEmpty && (File(pathToUse).existsSync() || pathToUse.startsWith('http'))) {
      navigateToPublish(pathToUse);
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Failed to prepare reel. Please try again.'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    }
  }

  void _showLogDialog(BuildContext context, String logText) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1E1E1E),
        title: const Text('Export Diagnostic Log', style: TextStyle(color: Colors.white, fontSize: 16)),
        content: SizedBox(
          width: double.maxFinite,
          height: 350,
          child: SingleChildScrollView(
            child: SelectableText(
              logText,
              style: const TextStyle(color: Colors.white70, fontFamily: 'monospace', fontSize: 11),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: logText));
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Log copied to clipboard!')),
              );
            },
            child: const Text('Copy Log', style: TextStyle(color: Colors.blue)),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  Future<void> _renderVideoWithFFmpeg({String? targetOutputPath}) async {
    final StringBuffer renderLog = StringBuffer();
    renderLog.writeln('=== REEL EXPORT DIAGNOSTIC LOG ===');
    renderLog.writeln('Timestamp: ${DateTime.now().toIso8601String()}');
    renderLog.writeln('IsMuted: $_isMuted');
    renderLog.writeln('Video Clips Count: ${_videoClips.length}');
    renderLog.writeln('Text Clips Count: ${_textClips.length}');
    renderLog.writeln('Stickers Count: ${_selectedStickers.length}');
    renderLog.writeln('Audio Clips Count: ${_audioClips.length}');
    renderLog.writeln('-----------------------------------');

    for (int i = 0; i < _textClips.length; i++) {
      final c = _textClips[i];
      renderLog.writeln('TextClip #$i [ID: ${c.id}]:');
      renderLog.writeln('  Text: "${c.text}"');
      renderLog.writeln('  Start: ${c.startTime.inMilliseconds}ms, Duration: ${c.duration.inMilliseconds}ms');
      renderLog.writeln('  Position: dx=${c.position.dx}, dy=${c.position.dy}');
      renderLog.writeln('  Rotation: ${c.rotation}, Scale: ${c.scale}');
      renderLog.writeln('  Color: ${c.color}, HasBg: ${c.hasBackground}, Font: ${c.fontFamily}');
    }
    renderLog.writeln('-----------------------------------');

    debugPrint('LOGCAT_DEBUG: ========================================');
    debugPrint('LOGCAT_DEBUG: --- EDIT REEL RENDER PIPELINE START ---');
    debugPrint('LOGCAT_DEBUG: ========================================');
    debugPrint('LOGCAT_DEBUG: Global Mute Voice State: $_isMuted');
    debugPrint('LOGCAT_DEBUG: Total Video Clips to Process: ${_videoClips.length}');
    for (int i = 0; i < _videoClips.length; i++) {
      final clip = _videoClips[i];
      debugPrint('LOGCAT_DEBUG:   -> Video Clip #$i [ID: ${clip.id}]:');
      debugPrint('LOGCAT_DEBUG:      - Media Path: ${clip.mediaPath ?? widget.mediaPath}');
      debugPrint('LOGCAT_DEBUG:      - Trim Start: ${clip.trimStart}');
      debugPrint('LOGCAT_DEBUG:      - Timeline Duration: ${clip.timelineDuration}');
      debugPrint('LOGCAT_DEBUG:      - Speed Multiplier: ${clip.speed}x');
      debugPrint('LOGCAT_DEBUG:      - Original Volume: ${clip.volume}');
      debugPrint('LOGCAT_DEBUG:      - Applied Filter: ${clip.filterName}');
    }
    print('Total Background Audio Clips: ${_audioClips.length}');
    for (int i = 0; i < _audioClips.length; i++) {
      final clip = _audioClips[i];
      print('  -> Audio Clip #$i [ID: ${clip.id}]:');
      print('     - Source Path/URL: ${clip.localPath ?? clip.audioUrl}');
      print('     - Trim Start: ${clip.trimStart}');
      print('     - Duration: ${clip.duration}');
      print('     - Volume Level: ${clip.volume}');
    }
    print('Total On-screen Text overlays: ${_textClips.length}');
    for (int i = 0; i < _textClips.length; i++) {
      final clip = _textClips[i];
      print('  -> Text Overlay #$i [ID: ${clip.id}]:');
      print('     - Content: "${clip.text}"');
      print('     - Position: X=${clip.position.dx.toStringAsFixed(2)}, Y=${clip.position.dy.toStringAsFixed(2)}');
      print('     - Font Family: ${clip.fontFamily}');
      print('     - Color: ${clip.color}');
      print('     - Animation Effect: ${clip.animation}');
    }
    print('----------------------------------------');

    setState(() {
      _isExportingVideo = false;
      _exportProgress = 0.0;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Making video in background...'),
        backgroundColor: Color(0xFF007AFF),
        duration: Duration(seconds: 2),
      ),
    );

    try {
      final baseTemp = Directory.systemTemp;
      final privateDir = Directory('${baseTemp.path}/.balt_private_reels');
      if (!privateDir.existsSync()) {
        privateDir.createSync(recursive: true);
        File('${privateDir.path}/.nomedia').createSync();
      }
      final tempDir = privateDir;
      final List<String> processedClipPaths = [];
      final List<double> processedClipDurations = [];

      // 1. Process each video clip (trim, speed, volume, filters)
      for (int i = 0; i < _videoClips.length; i++) {
        final clip = _videoClips[i];
        final inputPath = clip.mediaPath ?? widget.mediaPath ?? '';
        if (inputPath.isEmpty) continue;

        final outputPath = '${tempDir.path}/processed_clip_$i.mp4';
        final outputFile = File(outputPath);
        if (outputFile.existsSync()) {
          outputFile.deleteSync();
        }

        final double startSec = clip.trimStart.inMilliseconds / 1000.0;
        double durationSec = (clip.timelineDuration.inMilliseconds / 1000.0) / (clip.speed > 0 ? clip.speed : 1.0);
        if (!clip.isVideo && _audioClips.isNotEmpty && _videoClips.length == 1) {
          final maxAudioEnd = _audioClips.map((a) => (a.startTime + a.duration).inMilliseconds / 1000.0).fold<double>(0.0, (prev, elem) => elem > prev ? elem : prev);
          if (maxAudioEnd > 0) {
            durationSec = maxAudioEnd.clamp(5.0, 30.0);
          }
        }

        // Speed multiplier
        final double ptsMultiplier = 1.0 / clip.speed;
        final double atempo = clip.speed;

        final bool isImageClip = !clip.isVideo ||
            inputPath.toLowerCase().endsWith('.jpg') ||
            inputPath.toLowerCase().endsWith('.jpeg') ||
            inputPath.toLowerCase().endsWith('.png') ||
            inputPath.toLowerCase().endsWith('.webp');

        final double clipRot = clip.rotation != 0.0 ? clip.rotation : (i == 0 ? _videoRotation : 0.0);
        final double clipSc = clip.scale != 1.0 ? clip.scale : (i == 0 ? _videoScale : 1.0);
        final Offset clipOff = clip.offset != Offset.zero ? clip.offset : (i == 0 ? _videoOffset : Offset.zero);
        final double exportDx = clipOff.dx * 2.0;
        final double exportDy = clipOff.dy * 2.0;

        // Build simple, robust video filter with fixed fps & timebase so xfade concat transitions work perfectly
        String videoFilter = '';
        if (!isImageClip) {
          videoFilter = 'setpts=${ptsMultiplier}*PTS,';
        }

        if (clipRot != 0.0 || clipSc != 1.0 || clipOff != Offset.zero) {
          videoFilter += 'scale=720:1280:force_original_aspect_ratio=decrease';
          if (clipSc != 1.0) {
            videoFilter += ',scale=w=trunc(iw*${clipSc.toStringAsFixed(3)}/2)*2:h=trunc(ih*${clipSc.toStringAsFixed(3)}/2)*2';
          }
          if (clipRot != 0.0) {
            videoFilter += ',rotate=${clipRot.toStringAsFixed(4)}:ow=\'rotw(${clipRot.toStringAsFixed(4)})\':oh=\'roth(${clipRot.toStringAsFixed(4)})\':fillcolor=black';
          }
          videoFilter += ',pad=720:1280:\'max(0,min(720-iw,(720-iw)/2+${exportDx.round()}))\':\'max(0,min(1280-ih,(1280-ih)/2+${exportDy.round()}))\':color=black,fps=30,settb=AVTB,format=yuv420p';
        } else {
          videoFilter += 'scale=720:1280:force_original_aspect_ratio=decrease,pad=720:1280:(720-iw)/2:(1280-ih)/2:color=black,fps=30,settb=AVTB,format=yuv420p';
        }

        // Apply color filter if set
        if (clip.filterName != null && clip.filterName != 'Normal' && clip.filterName != 'No effect') {
          final n = clip.filterName!.toLowerCase();
          if (n.contains('grayscale') || n.contains('gray') || n.contains('black') || n.contains('mono') || n.contains('bw')) {
            videoFilter += ',hue=s=0';
          } else if (n.contains('sepia')) {
            videoFilter += ',colorchannelmixer=.393:.769:.189:0:.349:.686:.168:0:.272:.534:.131';
          } else if (n.contains('warm') || n.contains('dazzling') || n.contains('gold')) {
            videoFilter += ',eq=saturation=1.3:gamma_r=1.1';
          } else if (n.contains('cool') || n.contains('aqua')) {
            videoFilter += ',eq=saturation=1.2:gamma_b=1.2';
          } else if (n.contains('vintage')) {
            videoFilter += ',eq=saturation=0.8:contrast=1.1';
          }
        }

        final double clipVol = _isMuted ? 0.0 : clip.volume;
        String audioFilter = 'volume=$clipVol';
        if (atempo != 1.0) {
          if (atempo >= 0.5 && atempo <= 2.0) {
            audioFilter += ',atempo=$atempo';
          } else if (atempo < 0.5) {
            audioFilter += ',atempo=0.5';
          } else {
            audioFilter += ',atempo=2.0';
          }
        }

        renderLog.writeln('Step 1 Clip #$i: isImage=$isImageClip, inputPath=$inputPath, duration=$durationSec');
        // Log input file info
        final inputFile = File(inputPath);
        if (inputFile.existsSync()) {
          renderLog.writeln('  Input file exists, size: ${inputFile.lengthSync()} bytes');
          debugPrint('LOGCAT_DEBUG: [Clip#$i] Input: $inputPath (${inputFile.lengthSync()} bytes, isImage=$isImageClip)');
        } else {
          renderLog.writeln('  WARNING: Input file does NOT exist!');
          debugPrint('LOGCAT_DEBUG: [Clip#$i] WARNING: Input file MISSING: $inputPath');
        }
        debugPrint('LOGCAT_DEBUG: [Clip#$i] videoFilter: $videoFilter');
        debugPrint('LOGCAT_DEBUG: [Clip#$i] audioFilter: $audioFilter');

        final String cmd;
        if (isImageClip) {
          // Simple image-to-video: 30fps, scale to 720x1280, generate silent audio
          cmd = '-loop 1 -framerate 30 -t $durationSec -i "$inputPath" -f lavfi -t $durationSec -i anullsrc=r=44100:cl=stereo -vf "$videoFilter" -c:v libx264 -c:a aac -ar 44100 -ac 2 -pix_fmt yuv420p -shortest -preset superfast -y "$outputPath"';
        } else {
          // Simple video processing: 30fps, scale to 720x1280, keep or process audio
          cmd = '-ss $startSec -t $durationSec -i "$inputPath" -vf "$videoFilter" -af "$audioFilter" -c:v libx264 -c:a aac -ar 44100 -ac 2 -pix_fmt yuv420p -preset superfast -y "$outputPath"';
        }

        renderLog.writeln('Step 1 Clip #$i Primary Command: $cmd');
        debugPrint('LOGCAT_DEBUG: Executing FFmpeg command for Clip #$i (IsImage: $isImageClip):');
        debugPrint('LOGCAT_DEBUG:   Command: $cmd');
        final session = await FFmpegKit.execute(cmd);
        final returnCode = await session.getReturnCode();
        final logs = await session.getOutput();
        renderLog.writeln('Step 1 Clip #$i Primary Return Code: $returnCode');
        debugPrint('LOGCAT_DEBUG:   Return Code: $returnCode | Logs: $logs');
 
        if (ReturnCode.isSuccess(returnCode)) {
          final outFile = File(outputPath);
          final outSize = outFile.existsSync() ? outFile.lengthSync() : 0;
          renderLog.writeln('Step 1 Clip #$i Primary Success: $outputPath ($outSize bytes)');
          debugPrint('LOGCAT_DEBUG:   Clip #$i SUCCESS. Output: $outSize bytes');
          processedClipPaths.add(outputPath);
          processedClipDurations.add(durationSec);
        } else {
          renderLog.writeln('Step 1 Clip #$i Primary Failed. Trying simple fallback...');
          debugPrint('LOGCAT_DEBUG:   Primary failed. Trying simple fallback...');
          // Simplest possible fallback - just scale, no audio processing
          final String fallbackCmd;
          if (isImageClip) {
            fallbackCmd = '-loop 1 -t $durationSec -i "$inputPath" -vf "scale=720:1280,format=yuv420p" -c:v libx264 -an -pix_fmt yuv420p -preset superfast -y "$outputPath"';
          } else {
            fallbackCmd = '-ss $startSec -t $durationSec -i "$inputPath" -vf "scale=720:1280,format=yuv420p" -c:v libx264 -an -pix_fmt yuv420p -preset superfast -y "$outputPath"';
          }
          renderLog.writeln('Step 1 Clip #$i Fallback Command: $fallbackCmd');
          final fallbackSession = await FFmpegKit.execute(fallbackCmd);
          final fallbackCode = await fallbackSession.getReturnCode();
          final fallbackLogs = await fallbackSession.getOutput();
          renderLog.writeln('Step 1 Clip #$i Fallback Return Code: $fallbackCode | Logs: $fallbackLogs');

          if (ReturnCode.isSuccess(fallbackCode)) {
            renderLog.writeln('Step 1 Clip #$i Fallback Success: $outputPath');
            processedClipPaths.add(outputPath);
            processedClipDurations.add(durationSec);
          } else {
            renderLog.writeln('Step 1 Clip #$i FAILED ALL COMMANDS!');
            debugPrint('LOGCAT_DEBUG:   Clip #$i FAILED ALL COMMANDS. Logs: $fallbackLogs');
          }
        }

        if (mounted) {
          setState(() {
            _exportProgress = (i + 1) / (_videoClips.length + 2) * 0.7;
          });
        }
      }

      if (processedClipPaths.isEmpty) {
        throw Exception('Failed to process video clips.');
      }

      // 2. Concatenate video clips with XFADE transitions if applied
      print('Concatenating processed clips...');
      final concatVideoPath = '${tempDir.path}/concat_video.mp4';
      final concatFile = File(concatVideoPath);
      if (concatFile.existsSync()) {
        concatFile.deleteSync();
      }

      if (processedClipPaths.length == 1) {
        print('Only 1 clip processed. Copying directly to concat path.');
        await File(processedClipPaths.first).copy(concatVideoPath);
      } else {
        bool hasTransitions = false;
        for (int i = 1; i < _videoClips.length; i++) {
          if (_videoClips[i].transition != null && _videoClips[i].transition!.type != TransitionType.none) {
            hasTransitions = true;
            break;
          }
        }

        bool xfadeSucceeded = false;
        if (hasTransitions && processedClipPaths.length == _videoClips.length && processedClipDurations.length == _videoClips.length) {
          try {
            String _getFFmpegTransitionName(TransitionType type) {
              switch (type) {
                case TransitionType.crossFade:
                  return 'fade';
                case TransitionType.fadeToBlack:
                  return 'fadeblack';
                case TransitionType.fadeToWhite:
                case TransitionType.flash:
                  return 'fadewhite';
                case TransitionType.slideLeft:
                  return 'slideleft';
                case TransitionType.slideRight:
                  return 'slideright';
                case TransitionType.slideUp:
                  return 'slideup';
                case TransitionType.slideDown:
                  return 'slidedown';
                case TransitionType.push:
                  return 'smoothleft';
                case TransitionType.zoomIn:
                  return 'zoomin';
                case TransitionType.zoomOut:
                  return 'zoomout';
                case TransitionType.blur:
                  return 'hblur';
                case TransitionType.spin:
                  return 'radial';
                case TransitionType.wipe:
                  return 'wipeleft';
                case TransitionType.circleReveal:
                  return 'circleopen';
                case TransitionType.none:
                default:
                  return 'fade';
              }
            }

            String inputArgs = '';
            for (int i = 0; i < processedClipPaths.length; i++) {
              inputArgs += ' -i "${processedClipPaths[i]}"';
            }

            String filterComplex = '';
            String lastV = '[0:v]';
            String lastA = '[0:a]';
            double currentCumDur = processedClipDurations[0];

            for (int i = 1; i < processedClipPaths.length; i++) {
              final clip = _videoClips[i];
              final trans = clip.transition;
              final bool isTrans = trans != null && trans.type != TransitionType.none;
              final double transDur = isTrans
                  ? trans.durationSec.clamp(0.1, (processedClipDurations[i - 1] * 0.5).clamp(0.1, 2.0))
                  : 0.001;
              final String transName = isTrans ? _getFFmpegTransitionName(trans.type) : 'fade';

              double offset = currentCumDur - transDur;
              if (offset < 0) offset = 0;

              final String nextV = (i == processedClipPaths.length - 1) ? '[v_concat]' : '[v$i]';
              final String nextA = (i == processedClipPaths.length - 1) ? '[a_concat]' : '[a$i]';

              filterComplex += '$lastV[$i:v]xfade=transition=$transName:duration=${transDur.toStringAsFixed(3)}:offset=${offset.toStringAsFixed(3)},format=yuv420p$nextV;';
              filterComplex += '$lastA[$i:a]acrossfade=d=${transDur.toStringAsFixed(3)}$nextA;';

              lastV = nextV;
              lastA = nextA;
              currentCumDur = offset + processedClipDurations[i];
            }
            // Remove trailing semicolon - FFmpeg filter_complex must NOT end with ;
            if (filterComplex.endsWith(';')) {
              filterComplex = filterComplex.substring(0, filterComplex.length - 1);
            }

            final xfadeCmd = '$inputArgs -filter_complex "$filterComplex" -map "[v_concat]" -map "[a_concat]" -c:v libx264 -pix_fmt yuv420p -preset superfast -y "$concatVideoPath"';
            renderLog.writeln('XFADE Concat Command: $xfadeCmd');
            debugPrint('LOGCAT_DEBUG: Executing XFADE Concat Command:\n$xfadeCmd');

            final xfadeSession = await FFmpegKit.execute(xfadeCmd);
            final xfadeReturnCode = await xfadeSession.getReturnCode();
            final xfadeLogs = await xfadeSession.getOutput();
            renderLog.writeln('XFADE Concat Return Code: $xfadeReturnCode');
            debugPrint('LOGCAT_DEBUG: XFADE Concat Return Code: $xfadeReturnCode | Logs: $xfadeLogs');

            if (ReturnCode.isSuccess(xfadeReturnCode)) {
              xfadeSucceeded = true;
              renderLog.writeln('XFADE Concat Successful!');
              debugPrint('LOGCAT_DEBUG: XFADE Concat Successful!');
            } else {
              renderLog.writeln('XFADE Concat failed ($xfadeReturnCode). Falling back to normal concat.');
              debugPrint('LOGCAT_DEBUG: XFADE Concat failed ($xfadeReturnCode). Falling back to normal concat.');
            }
          } catch (e) {
            renderLog.writeln('XFADE exception: $e');
            debugPrint('LOGCAT_DEBUG: XFADE exception: $e');
          }
        }

        if (!xfadeSucceeded) {
          print('Running robust transcoding concatenation...');
          String inputs = '';
          String maps = '';
          for (int i = 0; i < processedClipPaths.length; i++) {
            inputs += ' -i "${processedClipPaths[i]}"';
            maps += '[$i:v][$i:a]';
          }
          final fallbackConcatCmd = '$inputs -filter_complex "${maps}concat=n=${processedClipPaths.length}:v=1:a=1[v][a]" -map "[v]" -map "[a]" -c:v libx264 -pix_fmt yuv420p -preset superfast -y "$concatVideoPath"';
          print('  Fallback Concat Command: $fallbackConcatCmd');
          final fallbackConcatSession = await FFmpegKit.execute(fallbackConcatCmd);
          final fallbackConcatCode = await fallbackConcatSession.getReturnCode();
          print('  Fallback Concat Return Code: $fallbackConcatCode');
          
          if (!ReturnCode.isSuccess(fallbackConcatCode)) {
            final listFile = File('${tempDir.path}/clips_list.txt');
            final contents = processedClipPaths.map((p) => "file '$p'").join('\n');
            await listFile.writeAsString(contents);
            final copyConcatCmd = '-f concat -safe 0 -i "${listFile.path}" -c copy -y "$concatVideoPath"';
            await FFmpegKit.execute(copyConcatCmd);
          }
        }
      }

      // 2.5. Burn Text Overlays & Emojis/Stickers via Native Drawtext with file-based inputs
      String _getSystemFont() {
        final paths = [
          '/system/fonts/Roboto-Regular.ttf',
          '/system/fonts/NotoSans-Regular.ttf',
          '/system/fonts/DroidSans.ttf',
        ];
        for (final path in paths) {
          if (File(path).existsSync()) return path;
        }
        // Fallback: Dynamically search /system/fonts/ for ANY ttf/ttc file
        try {
          final dir = Directory('/system/fonts');
          if (dir.existsSync()) {
            final files = dir.listSync();
            for (final file in files) {
              if (file.path.endsWith('.ttf') || file.path.endsWith('.ttc')) {
                return file.path;
              }
            }
          }
        } catch (e) {
          print('Error listing system fonts: $e');
        }
        return '';
      }

      String _getEmojiFont() {
        final paths = [
          '/system/fonts/NotoColorEmoji.ttf',
          '/system/fonts/NotoColorEmojiLegacy.ttf',
          '/system/fonts/DroidSansFallback.ttf',
        ];
        for (final path in paths) {
          if (File(path).existsSync()) return path;
        }
        return _getSystemFont();
      }

      final String fontPath = _getSystemFont();
      final double videoHeight = 1280.0;

      // STAGE A: Burn Text Clips using canvas-rasterized PNG overlays (preserves wrapping, scale, rotation and background flawlessly)
      if (_textClips.isNotEmpty) {
        String overlayInputs = '';
        String filterGraph = '';
        String currentStream = '[0:v]';

        for (int idx = 0; idx < _textClips.length; idx++) {
          final clip = _textClips[idx];
          final startSec = clip.startTime.inMilliseconds / 1000.0;
          final endSec = (clip.startTime + clip.duration).inMilliseconds / 1000.0;
          
          try {
            final file = await _rasterizeTextClipToPng(clip, 720.0, 1280.0);
            final exists = file.existsSync();
            final bytes = exists ? file.lengthSync() : 0;
            renderLog.writeln('STAGE A Rasterize TextClip #$idx: path=${file.path}, exists=$exists, bytes=$bytes');

            overlayInputs += ' -i "${file.path}"';
            final inputIdx = idx + 1;
            final nextStream = '[v$inputIdx]';

            if (filterGraph.isNotEmpty) {
              filterGraph += '; ';
            }

            final anim = clip.animation;
            String streamToOverlay = '[$inputIdx:v]';

            if (anim == 'Typewriter') {
              final prepStream = '[tw$inputIdx]';
              filterGraph += '[$inputIdx:v]crop=w=\'min(iw, max(1, iw*(t-$startSec)/1.5))\':h=ih$prepStream; ';
              streamToOverlay = prepStream;
            } else if (anim == 'Step By Step') {
              final prepStream = '[step$inputIdx]';
              filterGraph += '[$inputIdx:v]crop=w=\'min(iw, max(1, iw*(t-$startSec)/2.5))\':h=ih$prepStream; ';
              streamToOverlay = prepStream;
            } else if (anim == 'Fade') {
              final prepStream = '[fade$inputIdx]';
              filterGraph += '[$inputIdx:v]format=rgba,colorchannelmixer=aa=\'min(1, (t-$startSec)*2.0)\'$prepStream; ';
              streamToOverlay = prepStream;
            }

            String overlayPos = 'x=0:y=0';
            if (anim == 'Jump') {
              overlayPos = "x=0:y='-abs(sin((t-$startSec)*6.0))*35'";
            } else if (anim == 'Slide') {
              overlayPos = "x='min(0, -250 + (t-$startSec)*750)':y=0";
            } else if (anim == 'Pop') {
              overlayPos = "x='sin((t-$startSec)*10.0)*12':y='cos((t-$startSec)*10.0)*12'";
            } else if (anim == 'Zoom') {
              overlayPos = "x='-abs(sin((t-$startSec)*3.0))*25':y='-abs(sin((t-$startSec)*3.0))*25'";
            }

            filterGraph += '${currentStream}${streamToOverlay}overlay=$overlayPos:eof_action=repeat:enable=\'between(t,$startSec,$endSec)\'$nextStream';
            currentStream = nextStream;
          } catch (e, s) {
            renderLog.writeln('STAGE A ERROR rasterizing TextClip #$idx: $e\n$s');
            print('Error rasterizing text clip #$idx: $e');
            print(s);
          }
        }

        if (filterGraph.isNotEmpty) {
          final mapOut = currentStream;
          
          print('Applying canvas text overlays: $filterGraph');
          final textOutPath = '${tempDir.path}/text_video.mp4';
          final textOutFile = File(textOutPath);
          if (textOutFile.existsSync()) {
            textOutFile.deleteSync();
          }

          final textCmd = '-i "$concatVideoPath" $overlayInputs -filter_complex "$filterGraph" -map "$mapOut" -map 0:a? -c:a copy -preset superfast -y "$textOutPath"';
          renderLog.writeln('STAGE A FFmpeg Command: $textCmd');
          print('Executing Text Overlay Command: $textCmd');
          final session = await FFmpegKit.execute(textCmd);
          final code = await session.getReturnCode();
          final logs = await session.getOutput();
          renderLog.writeln('STAGE A Return Code: $code');
          renderLog.writeln('STAGE A FFmpeg Output Logs:\n$logs');
          print('Text Overlay Return Code: $code');
          print('Text Overlay Logs:\n$logs');
          if (ReturnCode.isSuccess(code)) {
            renderLog.writeln('STAGE A Success: text_video.mp4 generated');
            print('Text overlays burned successfully.');
            await File(textOutPath).copy(concatVideoPath);
          } else {
            renderLog.writeln('STAGE A FAILED: Return code is not success ($code)');
            print('ERROR: Failed to burn text overlays.');
          }
        }
      }

      // STAGE B: Burn Emojis/Stickers using rasterized PNGs and FFmpeg overlay filter
      if (_selectedStickers.isNotEmpty) {
        String overlayInputs = '';
        String filterGraph = '';
        String currentStream = '[0:v]';

        for (int idx = 0; idx < _selectedStickers.length; idx++) {
          final emoji = _selectedStickers[idx];
          final pos = _stickerPositions[idx];
          double parentWidth = 360.0;
          double parentHeight = 640.0;
          final RenderBox? renderBox = _previewContainerKey.currentContext?.findRenderObject() as RenderBox?;
          if (renderBox != null) {
            parentWidth = renderBox.size.width;
            parentHeight = renderBox.size.height;
          }
          final scale = idx < _stickerScales.length ? _stickerScales[idx] : 1.0;
          final rotation = idx < _stickerRotations.length ? _stickerRotations[idx] : 0.0;
          
          try {
            final file = await _rasterizeEmojiToPng(
              emoji: emoji,
              videoWidth: 720.0,
              videoHeight: 1280.0,
              parentWidth: parentWidth,
              parentHeight: parentHeight,
              position: pos,
              scale: scale,
              rotation: rotation,
              index: idx,
            );
            overlayInputs += ' -i "${file.path}"';
            final inputIdx = idx + 1;
            final nextStream = '[v$inputIdx]';

            if (filterGraph.isNotEmpty) {
              filterGraph += ';';
            }
            filterGraph += '${currentStream}[$inputIdx:v]overlay=x=0:y=0$nextStream';
            currentStream = nextStream;
          } catch (e, s) {
            print('Error rasterizing emoji #$idx: $e');
            print(s);
          }
        }

        if (filterGraph.isNotEmpty) {
          final mapOut = currentStream;
          
          print('Applying emoji PNG overlays: $filterGraph');
          final emojiOutPath = '${tempDir.path}/emoji_video.mp4';
          final emojiOutFile = File(emojiOutPath);
          if (emojiOutFile.existsSync()) {
            emojiOutFile.deleteSync();
          }

          final emojiCmd = '-i "$concatVideoPath" $overlayInputs -filter_complex "$filterGraph" -map "$mapOut" -map 0:a? -c:a copy -preset superfast -y "$emojiOutPath"';
          print('Executing Emoji Overlay Command: $emojiCmd');
          final session = await FFmpegKit.execute(emojiCmd);
          final code = await session.getReturnCode();
          final logs = await session.getOutput();
          print('Emoji Overlay Return Code: $code');
          print('Emoji Overlay Logs:\n$logs');
          if (ReturnCode.isSuccess(code)) {
            print('Emoji overlays burned successfully.');
            await File(emojiOutPath).copy(concatVideoPath);
          } else {
            print('ERROR: Failed to burn emoji overlays.');
          }
        }
      }

      if (mounted) {
        setState(() {
          _exportProgress = 0.8;
        });
      }

      // 3. Mix background music tracks onto the concat video
      print('Mixing background music...');
      final finalOutputPath = targetOutputPath ?? '${tempDir.path}/final_output_${DateTime.now().millisecondsSinceEpoch}.mp4';
      final finalOutputFile = File(finalOutputPath);
      if (finalOutputFile.existsSync()) {
        finalOutputFile.deleteSync();
      }

      if (_audioClips.isEmpty) {
        print('No background music clips found. Copying concat video to final output.');
        await File(concatVideoPath).copy(finalOutputPath);
      } else {
        // Build inputs and filter graph for mixing multiple audio tracks dynamically
        String inputs = '-i "$concatVideoPath"';
        String filterGraph = '';
        String mixInputs = '';
        int totalMixInputs = 0;

        final bool hasOriginalAudio = !_isMuted && _videoClips.any((c) => c.isVideo && c.volume > 0.0);
        if (hasOriginalAudio) {
          filterGraph = '[0:a]volume=1.0[a0]';
          mixInputs = '[a0]';
          totalMixInputs = 1;
        }

        int validTrackCount = 0;
        for (int i = 0; i < _audioClips.length; i++) {
          final clip = _audioClips[i];
          final path = clip.localPath ?? clip.audioUrl;
          if (path.isEmpty) continue;

          final double trimStartSec = clip.trimStart.inMilliseconds / 1000.0;
          final double durationSec = clip.duration.inMilliseconds / 1000.0;
          final double vol = clip.volume;
          final int delayMs = clip.startTime.inMilliseconds;

          inputs += ' -ss $trimStartSec -t $durationSec -i "$path"';
          
          final int inputIdx = validTrackCount + 1;
          final String delayFilter = delayMs > 0 ? 'adelay=$delayMs|$delayMs,' : '';
          
          if (filterGraph.isNotEmpty) {
            filterGraph += ';';
          }
          filterGraph += '[$inputIdx:a]${delayFilter}volume=$vol[a$inputIdx]';
          mixInputs += '[a$inputIdx]';
          validTrackCount++;
          totalMixInputs++;
        }

        if (validTrackCount > 0) {
          final String finalFilterGraph;
          if (!hasOriginalAudio && validTrackCount == 1) {
            final clip = _audioClips.firstWhere((c) => (c.localPath ?? c.audioUrl).isNotEmpty);
            final double vol = clip.volume;
            final int delayMs = clip.startTime.inMilliseconds;
            final String delayFilter = delayMs > 0 ? 'adelay=$delayMs|$delayMs,' : '';
            finalFilterGraph = '[1:a]${delayFilter}volume=$vol,aformat=sample_fmts=fltp:sample_rates=44100:channel_layouts=stereo[a]';
          } else {
            finalFilterGraph = '$filterGraph;$mixInputs amix=inputs=$totalMixInputs:duration=first[a]';
          }

          final mixCmd = '$inputs -filter_complex "$finalFilterGraph" -map 0:v -map "[a]" -preset superfast -y "$finalOutputPath"';
          
          print('Executing Multi-Audio Mix Command:');
          print('  Command: $mixCmd');
          final mixSession = await FFmpegKit.execute(mixCmd);
          final mixReturnCode = await mixSession.getReturnCode();
          print('  Mix Return Code: $mixReturnCode');
          
          if (!ReturnCode.isSuccess(mixReturnCode)) {
            print('  Mix command failed. Trying fallback multi-audio mixing...');
            String fallbackFilterGraph = '';
            String fallbackMixInputs = '';
            for (int i = 0; i < validTrackCount; i++) {
              final clip = _audioClips[i];
              final double vol = clip.volume;
              final int delayMs = clip.startTime.inMilliseconds;
              final int inputIdx = i + 1;
              final String delayFilter = delayMs > 0 ? 'adelay=$delayMs|$delayMs,' : '';
              
              if (fallbackFilterGraph.isNotEmpty) {
                fallbackFilterGraph += ';';
              }
              fallbackFilterGraph += '[$inputIdx:a]${delayFilter}volume=$vol[a$inputIdx]';
              fallbackMixInputs += '[a$inputIdx]';
            }
            final String finalFallbackFilter = validTrackCount > 1
                ? '$fallbackFilterGraph;$fallbackMixInputs amix=inputs=$validTrackCount:duration=longest[a]'
                : '[1:a]aformat=sample_fmts=fltp:sample_rates=44100:channel_layouts=stereo[a]';
            final fallbackMixCmd = '$inputs -filter_complex "$finalFallbackFilter" -map 0:v -map "[a]" -preset superfast -y "$finalOutputPath"';
            
            print('  Fallback Mix Command: $fallbackMixCmd');
            final fallbackMixSession = await FFmpegKit.execute(fallbackMixCmd);
            final fallbackMixCode = await fallbackMixSession.getReturnCode();
            print('  Fallback Mix Return Code: $fallbackMixCode');
          }
        }

        if (!File(finalOutputPath).existsSync()) {
          print('Mixed file missing, copying concat video to final output as fallback.');
          await File(concatVideoPath).copy(finalOutputPath);
        }
      }

      if (mounted) {
        setState(() {
          _exportProgress = 1.0;
          _isExportingVideo = false;
        });
      }

      // 4. Video is kept only in private temp storage (invisible to Gallery)
      final finalFile = File(finalOutputPath);
      final finalExists = finalFile.existsSync();
      final finalSize = finalExists ? finalFile.lengthSync() : 0;
      debugPrint("LOGCAT_DEBUG: ===== RENDER COMPLETE =====");
      debugPrint("LOGCAT_DEBUG: Final video: $finalOutputPath");
      debugPrint("LOGCAT_DEBUG: Final file exists: $finalExists, size: $finalSize bytes");
      renderLog.writeln('===== RENDER COMPLETE =====');
      renderLog.writeln('Final video: $finalOutputPath');
      renderLog.writeln('Final file exists: $finalExists, size: $finalSize bytes');

      // Write diagnostic logs to multiple locations for easy access
      try {
        final String fullLog = renderLog.toString();
        
        // Save to app documents
        final docDir = await getApplicationDocumentsDirectory();
        final logsFile = File('${docDir.path}/ffmpeg_logs.txt');
        await logsFile.writeAsString(fullLog);
        debugPrint('LOGCAT_DEBUG: Saved logs to: ${logsFile.path}');
        
        // Also save to external storage for easy access
        try {
          final extDir = Directory('/storage/emulated/0/Download');
          if (extDir.existsSync()) {
            final extLogFile = File('${extDir.path}/balt_ffmpeg_logs.txt');
            await extLogFile.writeAsString(fullLog);
            debugPrint('LOGCAT_DEBUG: Saved logs to Download folder: ${extLogFile.path}');
          }
        } catch (e2) {
          debugPrint('LOGCAT_DEBUG: Could not save to Downloads: $e2');
        }
        
        // Print full log to logcat for debugging
        debugPrint('LOGCAT_DEBUG: ===== FULL RENDER LOG START =====');
        final logLines = fullLog.split('\n');
        for (final line in logLines) {
          debugPrint('LOGCAT_DEBUG: LOG> $line');
        }
        debugPrint('LOGCAT_DEBUG: ===== FULL RENDER LOG END =====');
      } catch (e) {
        debugPrint('LOGCAT_DEBUG: Could not write log file: $e');
      }

      debugPrint("LOGCAT_DEBUG: [FFmpeg] Export successfully completed! Path: $finalOutputPath");
      backgroundExportNotifier.value = finalOutputPath;

    } catch (e) {
      debugPrint("LOGCAT_DEBUG: [FFmpeg] Rendering exception occurred: $e");
      // Even if an exception occurred, if finalOutputPath exists, set it so PublishScreen unblocks
      final fallbackFile = File(targetOutputPath ?? '${Directory.systemTemp.path}/final_output.mp4');
      if (fallbackFile.existsSync()) {
        backgroundExportNotifier.value = fallbackFile.path;
      }
      setState(() {
        _isExportingVideo = false;
      });
    }
  }

  Widget _buildExportingOverlay() {
    return Container(
      color: Colors.black.withOpacity(0.85),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 28),
          decoration: BoxDecoration(
            color: const Color(0xFF1C1C1E),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white12),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.5),
                blurRadius: 20,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(
                width: 48,
                height: 48,
                child: CircularProgressIndicator(
                  valueColor: AlwaysStoppedAnimation<Color>(Color(0xFFFFD60A)),
                  strokeWidth: 3.5,
                ),
              ),
              const SizedBox(height: 20),
              const Text(
                'Making video...',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Applying cuts, audio & effects (${(_exportProgress * 100).round()}%)',
                style: const TextStyle(
                  color: Colors.white60,
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: 180,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: _exportProgress,
                    backgroundColor: Colors.white10,
                    valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFFFFD60A)),
                    minHeight: 4,
                  ),
                ),
              ),
              const SizedBox(height: 20),
              GestureDetector(
                onTap: () {
                  setState(() {
                    _isExportingVideo = false;
                  });
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Video processing in background...'),
                      backgroundColor: Colors.blueAccent,
                      duration: Duration(seconds: 3),
                    ),
                  );
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    border: Border.all(color: Colors.white24),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: const Text(
                    'Run in background',
                    style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDummyOptionInline(IconData icon, String title) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.05),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(icon, color: Colors.white, size: 24),
          const SizedBox(width: 16),
          Text(title, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w500)),
          const Spacer(),
          const Icon(Icons.chevron_right, color: Colors.white54, size: 20),
        ],
      ),
    );
  }

  Widget _buildMediaContent() {
    final bool isCurrentClipVideo = _currentPlayingVideoClip?.isVideo ?? widget.isVideo;

    if (isCurrentClipVideo) {
      if (_isInitialized && _videoController != null && !_isVideoInitializing) {
        return FittedBox(
          fit: _isFitMode ? BoxFit.contain : BoxFit.contain,
          child: SizedBox(
            width: 1000,
            height: 1000 / _videoController!.value.aspectRatio,
            child: VideoPlayer(_videoController!),
          ),
        );
      } else if (_preloadedVideoController != null) {
        return FittedBox(
          fit: _isFitMode ? BoxFit.contain : BoxFit.contain,
          child: SizedBox(
            width: 1000,
            height: 1000 / _preloadedVideoController!.value.aspectRatio,
            child: VideoPlayer(_preloadedVideoController!),
          ),
        );
      } else if (_currentPlayingVideoClip?.thumbnailBytes != null) {
        return Image.memory(
          _currentPlayingVideoClip!.thumbnailBytes!,
          fit: _isFitMode ? BoxFit.contain : BoxFit.contain,
          width: double.infinity,
          height: double.infinity,
        );
      } else {
        return const Center(
          child: CircularProgressIndicator(
            valueColor: AlwaysStoppedAnimation<Color>(Colors.white38),
          ),
        );
      }
    } else {
      // Image clip rendering
      final String? imagePath = _currentPlayingVideoClip?.mediaPath ?? widget.mediaPath;
      final String? mockUrl = _currentPlayingVideoClip?.mockUrl ?? widget.mockUrl;

      if (imagePath != null && File(imagePath).existsSync()) {
        return Image.file(
          File(imagePath),
          fit: _isFitMode ? BoxFit.contain : BoxFit.contain,
          width: double.infinity,
          height: double.infinity,
          errorBuilder: (_, __, ___) => const Center(
            child: CircularProgressIndicator(
              valueColor: AlwaysStoppedAnimation<Color>(Colors.white38),
            ),
          ),
        );
      } else if (mockUrl != null && mockUrl.isNotEmpty) {
        return Image.network(
          mockUrl,
          fit: _isFitMode ? BoxFit.contain : BoxFit.contain,
          width: double.infinity,
          height: double.infinity,
          errorBuilder: (_, __, ___) => const Center(
            child: CircularProgressIndicator(
              valueColor: AlwaysStoppedAnimation<Color>(Colors.white38),
            ),
          ),
        );
      } else if (_currentPlayingVideoClip?.thumbnailBytes != null) {
        return Image.memory(
          _currentPlayingVideoClip!.thumbnailBytes!,
          fit: _isFitMode ? BoxFit.contain : BoxFit.contain,
          width: double.infinity,
          height: double.infinity,
        );
      } else {
        return const Center(
          child: CircularProgressIndicator(
            valueColor: AlwaysStoppedAnimation<Color>(Colors.white38),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final double screenWidth = MediaQuery.of(context).size.width;
    final double screenHeight = MediaQuery.of(context).size.height;
    final double statusBarHeight = MediaQuery.of(context).padding.top;
    final double bottomPadding = MediaQuery.of(context).padding.bottom;
    final double safeAreaHeight = screenHeight - statusBarHeight - bottomPadding;

    // Calculate dynamic timeline height
    final double textTracksHeight = _textClips.isEmpty ? 24.0 : (_textClips.length * 32.0);
    final double audioTracksHeight = _audioClips.isEmpty ? 24.0 : (_audioClips.length * 32.0);
    final double tracksContentHeight = 54.0 + 8.0 + textTracksHeight + audioTracksHeight;
    final double calculatedTimelineHeight = 52.0 + 6.0 + tracksContentHeight + 50.0 + bottomPadding;
    final double maxTimelineHeight = safeAreaHeight * 0.5;
    final double timelineHeight = calculatedTimelineHeight.clamp(120.0, maxTimelineHeight);

    final Widget childWidget;

    // ── Audio Clip Trimmer Screen ──
    if (_isAudioTrimmerOpen) {
      childWidget = _buildAudioTrimmerScreen();
    } else {
      childWidget = Scaffold(
        backgroundColor: Colors.black,
        resizeToAvoidBottomInset: false,
        body: Stack(
            children: [
              // Landing Mode (Background)
              Positioned.fill(
                child: AnimatedBuilder(
                  animation: _slideController,
                  builder: (context, child) {
                    // Interpolated bottom padding and scale
                    final double currentBottomPadding = 90.0;
                    final double currentScale = 1.0 - (_slideController.value * 0.42); // scales down to 0.58

                    return Transform.translate(
                      offset: Offset(0, 0),
                      child: Transform.scale(
                        scale: currentScale,
                        alignment: Alignment.topCenter,
                        child: Padding(
                          padding: EdgeInsets.only(
                            bottom: currentBottomPadding,
                            top: _slideController.value > 0.0 ? statusBarHeight + 20.0 : statusBarHeight + 10.0,
                          ),
                          child: Align(
                            alignment: _slideController.value > 0.0 ? Alignment.topCenter : Alignment.center,
                            child: child,
                          ),
                        ),
                      ),
                    );
                  },
                child: Padding(
                  padding: EdgeInsets.zero,
                  child: Align(
                    alignment: Alignment.center,
                    child: AspectRatio(
                      aspectRatio: 9 / 16,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: GestureDetector(
                                onTap: () {
                                  if (_isTimelineMode) {
                                    _slideController.reverse();
                                    setState(() {
                                      _isTimelineMode = false;
                                      _isVideoSelected = false;
                                      _selectedVideoClipId = null;
                                      _selectedAudioClipId = null;
                                      _selectedTextClipId = null;
                                    });
                                  } else {
                                    _togglePlayback();
                                  }
                                },
                                child: Stack(
                                  key: _previewContainerKey,
                                  fit: StackFit.expand,
                                  children: [
                                    // WYSIWYG text capture stack (rendered behind video)
                                    IgnorePointer(
                                      child: Positioned.fill(
                                        child: LayoutBuilder(
                                          builder: (context, constraints) {
                                            final double parentWidth = constraints.maxWidth;
                                            final double parentHeight = constraints.maxHeight;
                                            return Stack(
                                              children: [
                                                for (final textClip in _textClips)
                                                  RepaintBoundary(
                                                    key: _clipKeys.putIfAbsent('capture_${textClip.id}', () => GlobalKey()),
                                                    child: Container(
                                                      width: parentWidth,
                                                      height: parentHeight,
                                                      color: Colors.transparent,
                                                      child: Stack(
                                                        children: [
                                                          Positioned(
                                                            left: textClip.position.dx * parentWidth,
                                                            top: textClip.position.dy * parentHeight,
                                                            child: Transform(
                                                              alignment: Alignment.center,
                                                              transform: Matrix4.identity()
                                                                ..rotateZ(textClip.rotation)
                                                                ..scale(textClip.scale),
                                                              child: Container(
                                                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                                                decoration: BoxDecoration(
                                                                  color: textClip.hasBackground ? textClip.color : Colors.transparent,
                                                                  borderRadius: BorderRadius.circular(6),
                                                                  border: Border.all(
                                                                    color: Colors.transparent,
                                                                    width: 1.5,
                                                                  ),
                                                                ),
                                                                child: ConstrainedBox(
                                                                  constraints: BoxConstraints(minWidth: 60, maxWidth: parentWidth - 32),
                                                                  child: AnimatedTextClip(
                                                                    text: textClip.text,
                                                                    animation: textClip.animation,
                                                                    textAlign: textClip.alignment,
                                                                    styledRanges: textClip.styledRanges,
                                                                    globalEffect: textClip.effect,
                                                                    style: _getTextStyle(
                                                                      textClip.fontFamily,
                                                                      textClip.fontSize,
                                                                      textClip.hasBackground
                                                                          ? (textClip.color == Colors.white || textClip.color == Colors.yellow
                                                                              ? Colors.black
                                                                              : Colors.white)
                                                                          : textClip.color,
                                                                      effect: textClip.effect,
                                                                    ),
                                                                  ),
                                                                ),
                                                              ),
                                                            ),
                                                          ),
                                                        ],
                                                      ),
                                                    ),
                                                  ),
                                              ],
                                            );
                                          }
                                        ),
                                      ),
                                    ),
                                    // Interactive Video frame (Instagram Pan / Pinch Zoom & Rotate)
                                    GestureDetector(
                                      onScaleStart: (details) {
                                        _onInteractionStart(isOverlayDrag: false);
                                        _gestureStartOffset = _videoOffset;
                                        _gestureBaseScale = _videoScale;
                                        _gestureBaseRotation = _videoRotation;
                                        _gestureStartFocalPoint = details.localFocalPoint;
                                      },
                                      onScaleUpdate: (details) {
                                        if (details.pointerCount > 1) {
                                          _onInteractionStart(isOverlayDrag: false);
                                          setState(() {
                                            // 1. Smooth Translation relative to starting focal point
                                            final Offset translation = details.localFocalPoint - _gestureStartFocalPoint;
                                            _videoOffset = _gestureStartOffset + translation;
                                            
                                            // Clamp movement bounds to prevent moving completely out of view
                                            final double maxOffsetLimitX = 250.0 * _videoScale;
                                            final double maxOffsetLimitY = 400.0 * _videoScale;
                                            _videoOffset = Offset(
                                              _videoOffset.dx.clamp(-maxOffsetLimitX, maxOffsetLimitX),
                                              _videoOffset.dy.clamp(-maxOffsetLimitY, maxOffsetLimitY),
                                            );

                                            // 2. Pinch Zoom and Rotate
                                            _videoScale = (_gestureBaseScale * details.scale).clamp(0.5, 6.0);
                                            _videoRotation = _gestureBaseRotation + details.rotation;
                                            if (_currentPlayingVideoClip != null) {
                                              _currentPlayingVideoClip!.offset = _videoOffset;
                                              _currentPlayingVideoClip!.scale = _videoScale;
                                              _currentPlayingVideoClip!.rotation = _videoRotation;
                                            }
                                          });
                                        }
                                      },
                                      onScaleEnd: (details) {
                                        _onInteractionEnd();
                                      },
                                      child: Transform(
                                        alignment: Alignment.center,
                                        transform: Matrix4.identity()
                                          ..translate(_videoOffset.dx, _videoOffset.dy)
                                          ..scale(_videoScale)
                                          ..rotateZ(_videoRotation),
                                        child: _effectiveColorFilter != null
                                            ? ColorFiltered(
                                                colorFilter: _effectiveColorFilter!,
                                                child: SizedBox.expand(
                                                  child: _buildMediaContent(),
                                                ),
                                              )
                                            : SizedBox.expand(
                                                child: _buildMediaContent(),
                                              ),
                                      ),
                                    ),

                            if (_isTextEditingActive)
                              Positioned.fill(
                                child: Container(
                                  color: Colors.black.withOpacity(0.55),
                                ),
                              ),

                            // Transition Overlay
                            if (_activeTransitionType != null && _transitionProgress > 0.0)
                              Positioned.fill(
                                child: IgnorePointer(
                                  child: _buildTransitionOverlayWidget(_activeTransitionType!, _transitionProgress),
                                ),
                              ),

                            // Draggable Text Overlays!
                            Positioned.fill(
                              child: LayoutBuilder(
                                builder: (context, constraints) {
                                  final double parentWidth = constraints.maxWidth;
                                  final double parentHeight = constraints.maxHeight;
                                  return Stack(
                                    children: [
                                      for (final textClip in _textClips)
                                        if (_playheadTime >= textClip.startTime &&
                                            _playheadTime <= textClip.startTime + textClip.duration &&
                                            (!_isTextEditingActive || _editingTextClip?.id != textClip.id))
                                          Positioned(
                                            left: textClip.position.dx * parentWidth,
                                            top: textClip.position.dy * parentHeight,
                                            child: GestureDetector(
                                              onTap: () {
                                                setState(() {
                                                  _selectedTextClipId = textClip.id;
                                                  _selectedVideoClipId = null;
                                                  _selectedAudioClipId = null;
                                                  _isVideoSelected = false;
                                                });
                                                _openTextDialog(clip: textClip);
                                              },
                                              onScaleStart: (details) {
                                                _onInteractionStart(isOverlayDrag: true);
                                                _gestureStartScale = textClip.scale;
                                                _gestureStartRotation = textClip.rotation;
                                              },
                                              onScaleUpdate: (details) {
                                                _onInteractionStart(isOverlayDrag: true);
                                                final bool hovering = _checkHoveringTrash(details.focalPoint);
                                                if (_isHoveringTrash != hovering) {
                                                  setState(() {
                                                    _isHoveringTrash = hovering;
                                                  });
                                                }
                                                final double currentScale = (1.0 - (_slideController.value * 0.42)).clamp(0.1, 1.0);
                                                setState(() {
                                                  double dx = textClip.position.dx + (details.focalPointDelta.dx / currentScale) / parentWidth;
                                                  double dy = textClip.position.dy + (details.focalPointDelta.dy / currentScale) / parentHeight;
                                                  textClip.position = Offset(dx.clamp(0.0, 0.9), dy.clamp(0.0, 0.9));
                                                  if (details.pointerCount > 1) {
                                                    textClip.scale = (_gestureStartScale * details.scale).clamp(0.5, 4.0);
                                                    textClip.rotation = _gestureStartRotation + details.rotation;
                                                  }
                                                });
                                              },
                                              onScaleEnd: (details) {
                                                if (_isHoveringTrash) {
                                                  setState(() {
                                                    _textClips.removeWhere((c) => c.id == textClip.id);
                                                    if (_selectedTextClipId == textClip.id) {
                                                      _selectedTextClipId = null;
                                                    }
                                                  });
                                                }
                                                _onInteractionEnd();
                                              },
                                              child: Transform(
                                                alignment: Alignment.center,
                                                transform: Matrix4.identity()
                                                  ..rotateZ(textClip.rotation)
                                                  ..scale(textClip.scale),
                                                child: Container(
                                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                                  decoration: BoxDecoration(
                                                    color: textClip.hasBackground ? textClip.color : Colors.transparent,
                                                    borderRadius: BorderRadius.circular(6),
                                                    border: Border.all(
                                                      color: Colors.transparent,
                                                      width: 1.5,
                                                    ),
                                                  ),
                                                  child: ConstrainedBox(
                                                    constraints: BoxConstraints(minWidth: 60, maxWidth: parentWidth - 32),
                                                    child: AnimatedTextClip(
                                                      text: textClip.text,
                                                      animation: textClip.animation,
                                                      textAlign: textClip.alignment,
                                                      styledRanges: textClip.styledRanges,
                                                      globalEffect: textClip.effect,
                                                      style: _getTextStyle(
                                                        textClip.fontFamily,
                                                        textClip.fontSize,
                                                        textClip.hasBackground
                                                            ? (textClip.color == Colors.white || textClip.color == Colors.yellow
                                                                ? Colors.black
                                                                : Colors.white)
                                                            : textClip.color,
                                                        effect: textClip.effect,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                    ],
                                  );
                                },
                              ),
                            ),

                            // Sticker overlays (1-finger Move, 2-finger Resize + Rotate!)
                            for (int i = 0; i < _selectedStickers.length; i++)
                              Positioned(
                                left: _stickerPositions[i].dx,
                                top: _stickerPositions[i].dy,
                                child: GestureDetector(
                                  onScaleStart: (details) {
                                    _onInteractionStart(isOverlayDrag: true);
                                    while (_stickerScales.length <= i) {
                                      _stickerScales.add(1.0);
                                    }
                                    while (_stickerRotations.length <= i) {
                                      _stickerRotations.add(0.0);
                                    }
                                    _gestureStartScale = _stickerScales[i];
                                    _gestureStartRotation = _stickerRotations[i];
                                  },
                                  onScaleUpdate: (details) {
                                    _onInteractionStart(isOverlayDrag: true);
                                    final RenderBox? renderBox = _previewContainerKey.currentContext?.findRenderObject() as RenderBox?;
                                    final double pW = renderBox?.size.width ?? 360.0;
                                    final double pH = renderBox?.size.height ?? 640.0;

                                    while (_stickerScales.length <= i) {
                                      _stickerScales.add(1.0);
                                    }
                                    while (_stickerRotations.length <= i) {
                                      _stickerRotations.add(0.0);
                                    }

                                    final bool hovering = _checkHoveringTrash(details.focalPoint);
                                    if (_isHoveringTrash != hovering) {
                                      setState(() {
                                        _isHoveringTrash = hovering;
                                      });
                                    }

                                    final double currentScale = (1.0 - (_slideController.value * 0.42)).clamp(0.1, 1.0);
                                    setState(() {
                                      // 1 Finger: Move
                                      double dx = _stickerPositions[i].dx + (details.focalPointDelta.dx / currentScale);
                                      double dy = _stickerPositions[i].dy + (details.focalPointDelta.dy / currentScale);
                                      _stickerPositions[i] = Offset(
                                        dx.clamp(0.0, pW - 40),
                                        dy.clamp(0.0, pH - 40),
                                      );

                                      // 2 Fingers: Resize + Rotate + Move
                                      if (details.pointerCount > 1) {
                                        _stickerScales[i] = (_gestureStartScale * details.scale).clamp(0.4, 5.0);
                                        _stickerRotations[i] = _gestureStartRotation + details.rotation;
                                      }
                                    });
                                  },
                                  onScaleEnd: (details) {
                                    if (_isHoveringTrash) {
                                      setState(() {
                                        if (i < _selectedStickers.length) {
                                          _selectedStickers.removeAt(i);
                                          _stickerPositions.removeAt(i);
                                          if (i < _stickerScales.length) _stickerScales.removeAt(i);
                                          if (i < _stickerRotations.length) _stickerRotations.removeAt(i);
                                        }
                                      });
                                    }
                                    _onInteractionEnd();
                                  },
                                  child: Transform(
                                    alignment: Alignment.center,
                                    transform: Matrix4.identity()
                                      ..rotateZ(i < _stickerRotations.length ? _stickerRotations[i] : 0.0)
                                      ..scale(i < _stickerScales.length ? _stickerScales[i] : 1.0),
                                    child: RepaintBoundary(
                                      key: _clipKeys.putIfAbsent('sticker_$i', () => GlobalKey()),
                                      child: _isEmojiSticker(_selectedStickers[i])
                                          ? Text(_selectedStickers[i], style: const TextStyle(fontSize: 48))
                                          : _buildPhysicalSticker(_selectedStickers[i]),
                                    ),
                                  ),
                                ),
                              ),
                              
                            // OVERLAY: Top Navigation Bar
                            if (!_isTextEditingActive)
                              Positioned(
                                top: 12,
                                left: 16,
                                right: 16,
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    GestureDetector(
                                      onTap: _handleExit,
                                      child: Container(
                                        padding: const EdgeInsets.all(10),
                                        decoration: const BoxDecoration(
                                          color: Color(0xFF202126),
                                          shape: BoxShape.circle,
                                        ),
                                        child: const Icon(Icons.keyboard_arrow_down_rounded, color: Colors.white, size: 24),
                                      ),
                                    ),
                                    GestureDetector(
                                      onTap: _openAudioDialog,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                        decoration: BoxDecoration(
                                          color: Colors.black.withOpacity(0.55),
                                          borderRadius: BorderRadius.circular(20),
                                          border: Border.all(color: Colors.white12),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            ClipRRect(
                                              borderRadius: BorderRadius.circular(4),
                                              child: _modalSongs.isNotEmpty && _modalSongs[0]['imageUrl'] != null
                                                  ? Image.network(
                                                      _modalSongs[0]['imageUrl'],
                                                      width: 24,
                                                      height: 24,
                                                      fit: BoxFit.cover,
                                                    )
                                                  : Container(
                                                      width: 24,
                                                      height: 24,
                                                      color: Colors.white10,
                                                      child: const Icon(Icons.music_note, color: Colors.white70, size: 12),
                                                    ),
                                            ),
                                            const SizedBox(width: 8),
                                            const Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Text('Explore audio', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                                                Text('Tap to browse', style: TextStyle(color: Colors.white70, fontSize: 8)),
                                              ],
                                            ),
                                            const SizedBox(width: 6),
                                            const Icon(Icons.chevron_right_rounded, color: Colors.white70, size: 14),
                                          ],
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 38), // Balancing spacing
                                  ],
                                ),
                              ),

                            // OVERLAY: Bottom Tools & Swipe Up
                            if (!_isTextEditingActive && !_isTimelineMode)
                              Positioned(
                                bottom: 20,
                                left: 0,
                                right: 0,
                                child: AnimatedOpacity(
                                  duration: const Duration(milliseconds: 250),
                                  opacity: _isUserInteracting ? 0.0 : 1.0,
                                  child: IgnorePointer(
                                    ignoring: _isUserInteracting,
                                    child: SingleChildScrollView(
                                      scrollDirection: Axis.horizontal,
                                      padding: const EdgeInsets.symmetric(horizontal: 16),
                                      child: Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                                        children: widget.isVideo
                                            ? [
                                                _buildToolButton(Icons.music_note_rounded, 'Audio', onTap: _openAudioDialog),
                                                const SizedBox(width: 24),
                                                _buildToolButton(Icons.text_fields_rounded, 'Text', onTap: _openTextDialog),
                                                const SizedBox(width: 24),
                                                _buildToolButton(
                                                  _isVoiceRecording ? Icons.mic : Icons.mic_none_rounded,
                                                  'Voice',
                                                  color: _isVoiceRecording ? Colors.red : Colors.white,
                                                  onTap: _toggleVoiceover,
                                                ),
                                                const SizedBox(width: 24),
                                                _buildToolButton(
                                                  _captionsEnabled ? Icons.closed_caption : Icons.closed_caption_outlined,
                                                  'Captions',
                                                  color: _captionsEnabled ? Colors.green : Colors.white,
                                                  onTap: () {
                                                    setState(() {
                                                      _captionsEnabled = !_captionsEnabled;
                                                    });
                                                  },
                                                ),
                                                const SizedBox(width: 24),
                                                _buildToolButton(Icons.emoji_emotions_outlined, 'Stickers', onTap: _openStickersDialog),
                                              ]
                                            : [
                                                _buildToolButton(Icons.music_note_rounded, 'Audio', onTap: _openAudioDialog),
                                                const SizedBox(width: 24),
                                                _buildToolButton(Icons.text_fields_rounded, 'Text', onTap: _openTextDialog),
                                                const SizedBox(width: 24),
                                                _buildToolButton(Icons.color_lens_outlined, 'Filter', onTap: _openFiltersDialog),
                                                const SizedBox(width: 24),
                                                _buildToolButton(Icons.crop_rotate_rounded, 'Fit', onTap: () {
                                                  setState(() {
                                                    _isFitMode = !_isFitMode;
                                                  });
                                                }),
                                                const SizedBox(width: 24),
                                                _buildToolButton(Icons.emoji_emotions_outlined, 'Stickers', onTap: _openStickersDialog),
                                              ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
                // Instagram "Drag to Delete" Trash Bin Overlay
                if (_isDraggingOverlay)
                  Positioned(
                    bottom: 30,
                    left: 0,
                    right: 0,
                    child: IgnorePointer(
                      child: Center(
                        child: AnimatedOpacity(
                          duration: const Duration(milliseconds: 200),
                          opacity: _isDraggingOverlay ? 1.0 : 0.0,
                          child: AnimatedScale(
                            duration: const Duration(milliseconds: 200),
                            scale: _isHoveringTrash ? 1.15 : 1.0,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                              decoration: BoxDecoration(
                                color: _isHoveringTrash ? Colors.red.shade700 : Colors.black.withOpacity(0.8),
                                borderRadius: BorderRadius.circular(30),
                                border: Border.all(
                                  color: _isHoveringTrash ? Colors.redAccent : Colors.white24,
                                  width: 1.5,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: _isHoveringTrash ? Colors.red.withOpacity(0.6) : Colors.black45,
                                    blurRadius: 12,
                                    spreadRadius: 2,
                                  ),
                                ],
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    _isHoveringTrash ? Icons.delete_forever_rounded : Icons.delete_outline_rounded,
                                    color: Colors.white,
                                    size: 22,
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    _isHoveringTrash ? 'Release to delete' : 'Drag to delete',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 13,
                                      fontWeight: _isHoveringTrash ? FontWeight.bold : FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),

                if (!_isTimelineMode && !_isMusicOpen && !_isTextEditingActive)
                  Positioned(
                    bottom: 20,
                    left: 16,
                    right: 16,
                    child: SafeArea(
                      child: AnimatedOpacity(
                        duration: const Duration(milliseconds: 250),
                        opacity: _isUserInteracting ? 0.0 : 1.0,
                        child: IgnorePointer(
                          ignoring: _isUserInteracting,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              GestureDetector(
                                onTap: () {
                                  _slideController.forward();
                                  setState(() => _isTimelineMode = true);
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF1C1C1E),
                                    borderRadius: BorderRadius.circular(24),
                                  ),
                                  child: const Text(
                                    'Edit video',
                                    style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
                                  ),
                                ),
                              ),
                              GestureDetector(
                                onTap: _finishEditing,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF007AFF),
                                    borderRadius: BorderRadius.circular(24),
                                  ),
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        'Next',
                                        style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
                                      ),
                                      SizedBox(width: 6),
                                      Icon(Icons.arrow_forward_rounded, color: Colors.white, size: 14),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                if (_isTimelineMode && !_isMusicOpen && !_isTextEditingActive)
                  Positioned(
                    top: MediaQuery.of(context).padding.top + 10,
                    left: 16,
                    right: 16,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        GestureDetector(
                          onTap: () {
                            _slideController.reverse();
                            setState(() => _isTimelineMode = false);
                          },
                          child: Container(
                            width: 44,
                            height: 44,
                            decoration: const BoxDecoration(
                              color: Color(0xFF202126),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.keyboard_arrow_down_rounded, color: Colors.white, size: 28),
                          ),
                        ),
                        GestureDetector(
                          onTap: _finishEditing,
                          child: Container(
                            width: 44,
                            height: 44,
                            decoration: const BoxDecoration(
                              color: Colors.white,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.arrow_forward_rounded, color: Colors.black, size: 24),
                          ),
                        ),
                      ],
                    ),
                  ),
                if (_isTimelineMode || _isMusicOpen)
                  Positioned(
                    bottom: 0,
                    left: 0,
                    right: 0,
                    top: _isMusicOpen ? null : statusBarHeight + 20.0 + (safeAreaHeight - 100.0) * 0.58,
                    height: _isMusicOpen
                        ? MediaQuery.of(context).size.height * (_isMusicExpanded ? 0.92 : 0.55)
                        : null,
                    child: _isMusicOpen
                        ? SafeArea(
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 250),
                              curve: Curves.easeOutCubic,
                              height: MediaQuery.of(context).size.height * (_isMusicExpanded ? 0.92 : 0.55),
                              color: Colors.black,
                              child: Column(
                                children: [
                                  Expanded(child: _buildMusicPanelWidget()),
                                  if (_selectedAudioName != null) _buildMiniPlayerBar(),
                                ],
                              ),
                            ),
                          )
                        : LayoutBuilder(
                              builder: (context, constraints) {
                                final double timelineHeight = constraints.maxHeight;
                                final double startPadding = (MediaQuery.of(context).size.width - 50) / 2;
                                return SizedBox(
                                  height: timelineHeight,
                                  child: Column(
                                    mainAxisSize: MainAxisSize.max,
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                    Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 4),
                                      child: Row(
                                        children: [
                                          GestureDetector(
                                            onTap: _togglePlayback,
                                            child: Container(
                                              width: 44,
                                              height: 44,
                                              decoration: const BoxDecoration(
                                                color: Color(0xFF202126),
                                                shape: BoxShape.circle,
                                              ),
                                              child: Icon(
                                                _isPlaying ? Icons.pause : Icons.play_arrow,
                                                color: Colors.white,
                                                size: 28,
                                              ),
                                            ),
                                          ),
                                          Expanded(
                                            child: Center(
                                              child: Text(
                                                '${_formatDuration(_playheadTime)} / ${_formatDuration(_totalDuration)}',
                                                style: const TextStyle(color: Colors.white70, fontSize: 14, fontWeight: FontWeight.w500),
                                              ),
                                            ),
                                          ),
                                          GestureDetector(
                                            onTap: () {},
                                            child: Container(
                                              width: 40,
                                              height: 40,
                                              decoration: const BoxDecoration(
                                                color: Color(0xFF202126),
                                                shape: BoxShape.circle,
                                              ),
                                              child: const Icon(Icons.undo_rounded, color: Colors.white, size: 20),
                                            ),
                                          ),
                                          const SizedBox(width: 10),
                                          GestureDetector(
                                            onTap: () {},
                                            child: Container(
                                              width: 40,
                                              height: 40,
                                              decoration: const BoxDecoration(
                                                color: Color(0xFF202126),
                                                shape: BoxShape.circle,
                                              ),
                                              child: const Icon(Icons.redo_rounded, color: Colors.white, size: 20),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Expanded(
                                      child: Container(
                                        color: Colors.black,
                                        child: SingleChildScrollView(
                                          scrollDirection: Axis.vertical,
                                          child: Row(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                                Container(
                                                  width: 50,
                                                  color: Colors.black,
                                                  child: Column(
                                                    crossAxisAlignment: CrossAxisAlignment.center,
                                                    children: [
                                                      const SizedBox(height: 32),
                                                      Container(
                                                        height: 52,
                                                        alignment: Alignment.center,
                                                        child: GestureDetector(
                                                          onTap: () {
                                                            setState(() {
                                                              _isMuted = !_isMuted;
                                                              _videoController?.setVolume(_isMuted ? 0.0 : 1.0);
                                                            });
                                                            _notifyRenderManager();
                                                          },
                                                          child: Container(
                                                            width: 38,
                                                            height: 38,
                                                            decoration: BoxDecoration(
                                                              color: const Color(0xFF202126),
                                                              borderRadius: BorderRadius.circular(10),
                                                            ),
                                                            child: Icon(
                                                              _isMuted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                                                              color: Colors.white,
                                                              size: 20,
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                      if (_textClips.isEmpty) ...[
                                                        Container(
                                                          height: 36,
                                                          alignment: Alignment.center,
                                                          child: GestureDetector(
                                                            onTap: () => _openTextDialog(),
                                                            child: Container(
                                                              width: 38,
                                                              height: 28,
                                                              decoration: BoxDecoration(
                                                                color: const Color(0xFF202126),
                                                                borderRadius: BorderRadius.circular(8),
                                                              ),
                                                              child: const Icon(Icons.text_fields_rounded, color: Colors.white, size: 16),
                                                            ),
                                                          ),
                                                        ),
                                                      ] else ...[
                                                        for (int i = 0; i < _textClips.length; i++) ...[
                                                          Container(
                                                            height: 36,
                                                            alignment: Alignment.center,
                                                            child: GestureDetector(
                                                              onTap: () {
                                                                if (_isPlaying) _pausePlayback();
                                                                setState(() {
                                                                  _selectedTextClipId = _textClips[i].id;
                                                                  _selectedVideoClipId = null;
                                                                  _selectedAudioClipId = null;
                                                                  _isVideoSelected = false;
                                                                });
                                                              },
                                                              child: Container(
                                                                width: 38,
                                                                height: 28,
                                                                decoration: BoxDecoration(
                                                                  color: _selectedTextClipId == _textClips[i].id ? const Color(0xFFFFD60A) : const Color(0xFF202126),
                                                                  borderRadius: BorderRadius.circular(8),
                                                                ),
                                                                child: Icon(
                                                                  Icons.text_fields_rounded,
                                                                  color: _selectedTextClipId == _textClips[i].id ? Colors.black : Colors.white,
                                                                  size: 16,
                                                                ),
                                                              ),
                                                            ),
                                                          ),
                                                        ]
                                                      ],
                                                      if (_audioClips.isEmpty) ...[
                                                        Container(
                                                          height: 36,
                                                          alignment: Alignment.center,
                                                          child: GestureDetector(
                                                            onTap: _openAudioDialog,
                                                            child: Container(
                                                              width: 38,
                                                              height: 28,
                                                              decoration: BoxDecoration(
                                                                color: const Color(0xFF202126),
                                                                borderRadius: BorderRadius.circular(8),
                                                              ),
                                                              child: const Icon(Icons.music_note_rounded, color: Colors.white, size: 16),
                                                            ),
                                                          ),
                                                        ),
                                                      ] else ...[
                                                        for (int i = 0; i < _audioClips.length; i++) ...[
                                                          Container(
                                                            height: 36,
                                                            alignment: Alignment.center,
                                                            child: GestureDetector(
                                                              onTap: () {
                                                                if (_isPlaying) _pausePlayback();
                                                                setState(() {
                                                                  _selectedAudioClipId = _audioClips[i].id;
                                                                  _selectedVideoClipId = null;
                                                                  _selectedTextClipId = null;
                                                                  _isVideoSelected = false;
                                                                });
                                                              },
                                                              child: Container(
                                                                width: 38,
                                                                height: 28,
                                                                decoration: BoxDecoration(
                                                                  color: _selectedAudioClipId == _audioClips[i].id ? const Color(0xFFFFD60A) : const Color(0xFF202126),
                                                                  borderRadius: BorderRadius.circular(8),
                                                                ),
                                                                child: Icon(
                                                                  Icons.music_note_rounded,
                                                                  color: _selectedAudioClipId == _audioClips[i].id ? Colors.black : Colors.white,
                                                                  size: 16,
                                                                ),
                                                              ),
                                                            ),
                                                          ),
                                                          if (i < _audioClips.length - 1) const SizedBox(height: 4),
                                                        ]
                                                      ]
                                                    ],
                                                  ),
                                                ),
                                                Expanded(
                                                  child: Stack(
                                                    children: [
                                                      NotificationListener<ScrollNotification>(
                                                        onNotification: (ScrollNotification notification) {
                                                          if (notification is ScrollStartNotification) {
                                                            setState(() {
                                                              _isScrubbing = true;
                                                            });
                                                          } else if (notification is ScrollEndNotification) {
                                                            setState(() {
                                                              _isScrubbing = false;
                                                            });
                                                          }
                                                          return true;
                                                        },
                                                        child: SingleChildScrollView(
                                                          controller: _timelineScrollController,
                                                          scrollDirection: Axis.horizontal,
                                                          padding: EdgeInsets.only(
                                                            left: ((MediaQuery.of(context).size.width - 50) / 2) - 60.0,
                                                            right: (MediaQuery.of(context).size.width - 50) / 2,
                                                          ),
                                                          child: Column(
                                                            crossAxisAlignment: CrossAxisAlignment.start,
                                                            children: [
                                                              _buildTimelineRuler(),
                                                              const SizedBox(height: 4),
                                                              _buildVideoTrackRow(),
                                                              const SizedBox(height: 4),
                                                              if (_textClips.isEmpty)
                                                                _buildAddTextPlaceholder()
                                                              else
                                                                ..._textClips.asMap().entries.map((e) => _buildTextTrackLayer(e.value, e.key)),
                                                              const SizedBox(height: 4),
                                                              if (_audioClips.isEmpty)
                                                                _buildAddAudioPlaceholder()
                                                              else
                                                                ..._audioClips.asMap().entries.map((e) => _buildAudioTrackLayer(e.value, e.key)),
                                                            ],
                                                          ),
                                                        ),
                                                      ),
                                                      Positioned(
                                                        left: (MediaQuery.of(context).size.width - 50) / 2,
                                                        top: 0,
                                                        bottom: 0,
                                                        child: Container(width: 2, color: Colors.white),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    ),
                                    Container(
                                       color: Colors.black,
                                       padding: EdgeInsets.only(
                                         left: 8,
                                         right: 8,
                                         bottom: 8 + MediaQuery.of(context).padding.bottom,
                                         top: 4,
                                       ),
                                       child: SingleChildScrollView(
                                         scrollDirection: Axis.horizontal,
                                         child: Row(
                                           children: _buildTimelineContextTools().map((w) => Padding(
                                             padding: const EdgeInsets.symmetric(horizontal: 3.5),
                                             child: w,
                                           )).toList(),
                                         ),
                                       ),
                                     ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ),
            ],
          ),
        );
      }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, dynamic result) {
        if (didPop) return;
        if (_isTextEditingActive) {
          // Do not close text editing, keyboard or bottom sheet on back tap; user must tap Done!
          _textFocusNode.requestFocus();
          return;
        } else if (_isAudioTrimmerOpen) {
          setState(() {
            _isAudioTrimmerOpen = false;
          });
        } else if (_isMusicOpen) {
          setState(() {
            _isMusicOpen = false;
            if (!_isTimelineMode) _slideController.reverse();
          });
        } else if (_isTimelineMode) {
          if (_isVideoSelected || _selectedTextClipId != null || _selectedAudioClipId != null) {
            setState(() {
              _isVideoSelected = false;
              _selectedTextClipId = null;
              _selectedAudioClipId = null;
            });
          } else {
            _slideController.reverse();
            setState(() {
              _isTimelineMode = false;
              _isVideoSelected = false;
            });
          }
        } else {
          _handleExit();
        }
      },
      child: Stack(
        children: [
          childWidget,
          if (_isTextEditingActive) _buildTextEditingOverlay(),
          if (_isExportingVideo) _buildExportingOverlay(),
        ],
      ),
    );
  }

  Widget _buildToolButton(IconData icon, String label, {Color color = Colors.white, VoidCallback? onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 60,
        height: 48,
        color: Colors.transparent,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color, size: 24),
            const SizedBox(height: 6),
            Text(
              label,
              style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w500),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildTimelineContextTools() {
    if (_selectedVideoClipId != null) {
      return [
        GestureDetector(
          onTap: () {
            setState(() {
              _selectedVideoClipId = null;
              _isVideoSelected = false;
            });
          },
          child: Container(
            width: 40,
            height: 60,
            alignment: Alignment.center,
            color: Colors.transparent,
            child: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 20),
          ),
        ),
        _buildBottomTool(Icons.delete_outline_rounded, 'Delete', onTap: _deleteSelectedItem),
        _buildBottomTool(Icons.content_cut_rounded, 'Split', onTap: _cutSelectedItem),
        _buildBottomTool(Icons.volume_up_outlined, 'Volume', onTap: _showVolumeSlider),
        _buildBottomTool(Icons.speed_rounded, 'Speed', onTap: _showSpeedSlider),
        _buildBottomTool(Icons.crop_free_rounded, 'Fit/Fill', onTap: () {
          setState(() {
            _isFitMode = !_isFitMode;
            if (_selectedVideoClipId != null) {
              final clip = _videoClips.firstWhere((c) => c.id == _selectedVideoClipId);
              clip.isFitMode = _isFitMode;
            }
          });
        }),
        _buildBottomTool(Icons.palette_outlined, 'Filter', onTap: _openFiltersDialog),
      ];
    } else if (_selectedAudioClipId != null) {
      return [
        GestureDetector(
          onTap: () => setState(() => _selectedAudioClipId = null),
          child: Container(
            width: 40,
            height: 60,
            alignment: Alignment.center,
            color: Colors.transparent,
            child: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 20),
          ),
        ),
        _buildBottomTool(Icons.delete_outline_rounded, 'Delete', onTap: _deleteSelectedItem),
        _buildBottomTool(Icons.content_cut_rounded, 'Split', onTap: _cutSelectedItem),
        _buildBottomTool(Icons.volume_up_outlined, 'Volume', onTap: _showVolumeSlider),
      ];
    } else if (_selectedTextClipId != null) {
      return [
        GestureDetector(
          onTap: () => setState(() => _selectedTextClipId = null),
          child: Container(
            width: 40,
            height: 60,
            alignment: Alignment.center,
            color: Colors.transparent,
            child: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 20),
          ),
        ),
        _buildBottomTool(Icons.delete_outline_rounded, 'Delete', onTap: _deleteSelectedItem),
        _buildBottomTool(Icons.content_cut_rounded, 'Split', onTap: _cutSelectedItem),
        _buildBottomTool(Icons.edit_rounded, 'Edit', onTap: () {
          final clip = _textClips.firstWhere((c) => c.id == _selectedTextClipId);
          _openTextDialog(clip: clip);
        }),
      ];
    } else {
      return [
        _buildToolButton(Icons.music_note_rounded, 'Audio', onTap: _openAudioDialog),
        _buildToolButton(Icons.text_fields_rounded, 'Text', onTap: _openTextDialog),
        _buildToolButton(
          _isVoiceRecording ? Icons.mic : Icons.mic_none_rounded,
          'Voice',
          color: _isVoiceRecording ? Colors.red : Colors.white,
          onTap: _toggleVoiceover,
        ),
        _buildToolButton(
          _captionsEnabled ? Icons.closed_caption : Icons.closed_caption_outlined,
          'Captions',
          color: _captionsEnabled ? Colors.green : Colors.white,
          onTap: () {
            setState(() {
              _captionsEnabled = !_captionsEnabled;
            });
          },
        ),
        _buildToolButton(Icons.emoji_emotions_outlined, 'Stickers', onTap: _openStickersDialog),
        _buildToolButton(
          Icons.chat_bubble_outline_rounded,
          'AI Chat',
          onTap: _openAIChatEditor,
        ),
        _buildToolButton(
          Icons.auto_awesome,
          'AI Gen/Edit',
          onTap: _openAIGenerationScreen,
        ),
        _buildToolButton(Icons.color_lens_outlined, 'Filters', onTap: _openFiltersDialog),
      ];
    }
  }

  void _openAIChatEditor() async {
    // Pause playback before opening chat screen
    _pausePlayback();

    // Find active background music clip
    final activeBGM = _audioClips.firstWhere(
      (c) => !c.isVoiceover && !c.audioName.startsWith('Voiceover'),
      orElse: () => AudioClip(
        id: '',
        audioName: '',
        artistName: '',
        audioUrl: '',
        startTime: Duration.zero,
        sourceDuration: Duration.zero,
        trimStart: Duration.zero,
        duration: Duration.zero,
        audioPlayer: AudioPlayer(),
      ),
    );
    final bool hasBGM = activeBGM.id.isNotEmpty;
    final double trimStartRatio = hasBGM && activeBGM.sourceDuration.inMilliseconds > 0
        ? (activeBGM.trimStart.inMilliseconds / activeBGM.sourceDuration.inMilliseconds).clamp(0.0, 1.0)
        : 0.0;

    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => AIChatEditorScreen(
          videoClips: _videoClips,
          textClips: _textClips,
          selectedStickers: _selectedStickers,
          stickerPositions: _stickerPositions,
          stickerStartTimes: List.generate(_selectedStickers.length, (_) => Duration.zero),
          stickerDurations: List.generate(_selectedStickers.length, (_) => const Duration(seconds: 15)),
          stickerScales: _stickerScales,
          initialAudioName: hasBGM ? activeBGM.audioName : null,
          initialAudioArtist: hasBGM ? activeBGM.artistName : null,
          initialAudioImageUrl: hasBGM ? activeBGM.imageUrl : null,
          initialAudioUrl: hasBGM ? activeBGM.audioUrl : null,
          initialAudioTrimStart: trimStartRatio,
          initialAudioVideoStart: hasBGM ? (activeBGM.startTime.inMilliseconds / 1000.0) : 0.0,
          initialAudioTrimDuration: hasBGM ? (activeBGM.duration.inMilliseconds / 1000.0) : 15.0,
          initialChatAudioDurationMs: hasBGM ? activeBGM.sourceDuration.inMilliseconds.toDouble() : 0.0,
        ),
      ),
    );

    if (result != null && result is Map<String, dynamic>) {
      _pausePlayback();
      if (_videoController != null) {
        _videoController!.removeListener(_videoListener);
        _videoController!.dispose();
        _videoController = null;
      }
      _preloadedVideoController?.dispose();
      _preloadedVideoController = null;
      _preloadedVideoClipId = null;

      setState(() {
        _videoClips.clear();
        if (result['clips'] != null) {
          _videoClips.addAll(result['clips'] as List<VideoClip>);
        }

        _textClips.clear();
        if (result['texts'] != null) {
          _textClips.addAll(result['texts'] as List<TextClip>);
        }

        _selectedStickers.clear();
        if (result['stickers'] != null) {
          _selectedStickers.addAll(result['stickers'] as List<String>);
        }

        _stickerPositions.clear();
        if (result['positions'] != null) {
          _stickerPositions.addAll(result['positions'] as List<Offset>);
        }

        // Add or update background audio clip if returned
        if (result['selectedAudioUrl'] != null && (result['selectedAudioUrl'] as String).isNotEmpty) {
          final String title = result['selectedAudioName'] ?? 'Selected Audio';
          final String artist = result['selectedAudioArtist'] ?? 'Artist';
          final String? imgUrl = result['selectedAudioImageUrl'];
          final String url = result['selectedAudioUrl'];
          
          final double videoStartSec = result['audioVideoStart'] ?? 0.0;
          final double trimStartRatio = result['audioTrimStart'] ?? 0.0;
          final double trimDurationSec = result['audioTrimDuration'] ?? 15.0;
          final double chatAudioDurationMs = (result['chatAudioDurationMs'] ?? 0.0).toDouble();

          // Calculate exact trim start in milliseconds
          double maxSeekableMs = chatAudioDurationMs - (trimDurationSec * 1000.0);
          if (maxSeekableMs < 0) maxSeekableMs = 0;
          final double calculatedTrimStartMs = trimStartRatio * maxSeekableMs;

          // Remove any previous non-voiceover music clips to replace it
          _audioClips.removeWhere((c) => !c.isVoiceover && !c.audioName.startsWith('Voiceover'));

          final clipId = 'audio_${DateTime.now().millisecondsSinceEpoch}';
          final newClip = AudioClip(
            id: clipId,
            audioName: title,
            artistName: artist,
            imageUrl: imgUrl,
            audioUrl: url,
            startTime: Duration(milliseconds: (videoStartSec * 1000).round()),
            sourceDuration: Duration(milliseconds: chatAudioDurationMs.round() > 0 ? chatAudioDurationMs.round() : 300000),
            trimStart: Duration(milliseconds: calculatedTrimStartMs.round()),
            duration: Duration(milliseconds: (trimDurationSec * 1000).round()),
            audioPlayer: AudioPlayer(),
          );

          newClip.audioPlayer.setAudioContext(AudioContext(
            android: const AudioContextAndroid(
              contentType: AndroidContentType.music,
              usageType: AndroidUsageType.media,
              audioFocus: AndroidAudioFocus.none,
            ),
            iOS: AudioContextIOS(
              category: AVAudioSessionCategory.ambient,
              options: const {},
            ),
          )).catchError((_) {});

          newClip.isDownloading = true;
          _getOrCreateCachedAudio(newClip.audioUrl).then((path) {
            if (path != null) {
              setState(() {
                newClip.localPath = path;
                newClip.isDownloading = false;
              });
            }
          });

          _audioClips.add(newClip);
          _selectedAudioClipId = clipId;
          _selectedAudioName = title;
          _selectedAudioArtist = artist;
          _selectedAudioUrl = url;
        }

        _playheadTime = Duration.zero;
        _isVideoInitializing = false;
        _isInitialized = true;
        _isPlaying = false;
        _totalTime = _formatDuration(_totalDuration);
      });

      if (_videoClips.isNotEmpty) {
        await _initializeVideo();
      }
    }
  }

  void _openAIGenerationScreen() async {
    _pausePlayback();

    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => AIGenerationScreen(
          videoClips: _videoClips,
          textClips: _textClips,
          selectedStickers: _selectedStickers,
          stickerPositions: _stickerPositions,
        ),
      ),
    );

    if (result != null && result is Map<String, dynamic>) {
      setState(() {
        _videoClips.clear();
        if (result['clips'] != null) {
          _videoClips.addAll(result['clips'] as List<VideoClip>);
        }

        _textClips.clear();
        if (result['texts'] != null) {
          _textClips.addAll(result['texts'] as List<TextClip>);
        }

        _selectedStickers.clear();
        if (result['stickers'] != null) {
          _selectedStickers.addAll(result['stickers'] as List<String>);
        }

        _initializeVideo();
      });
    }
  }

  Widget _buildBottomTool(IconData icon, String label, {VoidCallback? onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 64,
        height: 60,
        decoration: BoxDecoration(
          color: const Color(0xFF1E1F24),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: Colors.white, size: 20),
            const SizedBox(height: 4),
            Text(
              label,
              style: const TextStyle(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.w500),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAddAudioPlaceholder() {
    final double timelineWidth = (_totalDuration.inMilliseconds / 1000.0) * _pixelsPerSecond;
    return GestureDetector(
      onTap: _openAudioDialog,
      child: Container(
        height: 32,
        width: timelineWidth + 116.0,
        padding: const EdgeInsets.only(left: 8.0),
        decoration: BoxDecoration(
          color: const Color(0xFF202126),
          borderRadius: BorderRadius.circular(6),
        ),
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.start,
          children: [
            SizedBox(width: 60.0),
            Icon(Icons.add, color: Colors.white54, size: 16),
            SizedBox(width: 4),
            Text('Add audio', style: TextStyle(color: Colors.white54, fontSize: 11)),
          ],
        ),
      ),
    );
  }

  Widget _buildAddTextPlaceholder() {
    final double timelineWidth = (_totalDuration.inMilliseconds / 1000.0) * _pixelsPerSecond;
    return GestureDetector(
      onTap: () => _openTextDialog(),
      child: Container(
        height: 32,
        width: timelineWidth + 116.0,
        padding: const EdgeInsets.only(left: 8.0),
        decoration: BoxDecoration(
          color: const Color(0xFF202126),
          borderRadius: BorderRadius.circular(6),
        ),
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.start,
          children: [
            SizedBox(width: 60.0),
            Icon(Icons.add, color: Colors.white54, size: 16),
            SizedBox(width: 4),
            Text('Add text', style: TextStyle(color: Colors.white54, fontSize: 11)),
          ],
        ),
      ),
    );
  }

  Widget _buildTimelineRuler() {
    final double durationSeconds = _totalDuration.inMilliseconds / 1000.0;
    final double trackWidth = durationSeconds * _pixelsPerSecond;
    return SizedBox(
      height: 28,
      width: trackWidth + 116.0,
      child: Stack(
        clipBehavior: Clip.none,
        children: List.generate(durationSeconds.ceil() + 1, (s) {
          return Positioned(
            left: (s * _pixelsPerSecond) + 60.0 - 20.0,
            width: 40,
            top: 0,
            bottom: 0,
            child: Container(
              alignment: Alignment.center,
              child: s % 2 != 0
                  ? Text(
                      '${s}s',
                      style: const TextStyle(color: Colors.white38, fontSize: 9, fontWeight: FontWeight.bold),
                    )
                  : Container(
                      width: 4,
                      height: 4,
                      decoration: const BoxDecoration(color: Colors.white38, shape: BoxShape.circle),
                    ),
            ),
          );
        }),
      ),
    );
  }



  void _openTransitionSelectorSheet(int targetClipIndex) {
    if (_videoClips.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Transitions require at least 2 clips. Use Split or Insert to add another clip.'),
          backgroundColor: Color(0xFF2C2C2E),
          duration: Duration(seconds: 3),
        ),
      );
      return;
    }
    
    int clipIndex = targetClipIndex;
    if (clipIndex <= 0) clipIndex = 1;
    if (clipIndex >= _videoClips.length) clipIndex = _videoClips.length - 1;

    final clip = _videoClips[clipIndex];
    
    // Initialize default transition state
    TransitionType selectedType = clip.transition?.type ?? TransitionType.none;
    double selectedDuration = clip.transition?.durationSec ?? 0.5;

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1C1C1E),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(16),
          topRight: Radius.circular(16),
        ),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Container(
              padding: const EdgeInsets.all(16),
              height: 380,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Select Transition',
                        style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, color: Colors.white70),
                        onPressed: () => Navigator.pop(context),
                      )
                    ],
                  ),
                  const SizedBox(height: 8),
                  // Duration Picker Row
                  Row(
                    children: [
                      const Text(
                        'Duration: ',
                        style: TextStyle(color: Colors.white70, fontSize: 12),
                      ),
                      const SizedBox(width: 8),
                      ...[0.2, 0.5, 1.0, 2.0].map((d) {
                        final isSel = selectedDuration == d;
                        return GestureDetector(
                          onTap: () {
                            setModalState(() {
                              selectedDuration = d;
                            });
                          },
                          child: Container(
                            margin: const EdgeInsets.only(right: 6),
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: isSel ? const Color(0xFFFFD60A) : Colors.white10,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              '${d}s',
                              style: TextStyle(
                                color: isSel ? Colors.black : Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ],
                  ),
                  const SizedBox(height: 16),
                  // Grid of transitions
                  Expanded(
                    child: GridView.builder(
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 4,
                        mainAxisSpacing: 8,
                        crossAxisSpacing: 8,
                        childAspectRatio: 1.3,
                      ),
                      itemCount: TransitionType.values.length,
                      itemBuilder: (context, index) {
                        final type = TransitionType.values[index];
                        final isSel = selectedType == type;
                        final String name = type.toString().split('.').last.replaceAll('slide', 'Slide ').replaceAll('zoom', 'Zoom ').replaceAll('circle', 'Circle ').replaceAll('fade', 'Fade ');
                        
                        return GestureDetector(
                          onTap: () {
                            setModalState(() {
                              selectedType = type;
                            });
                          },
                          child: Container(
                            decoration: BoxDecoration(
                              color: isSel ? const Color(0xFFFFD60A).withOpacity(0.15) : Colors.white.withOpacity(0.04),
                              border: Border.all(
                                color: isSel ? const Color(0xFFFFD60A) : Colors.white12,
                                width: isSel ? 2 : 1,
                              ),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  _getTransitionIcon(type),
                                  color: isSel ? const Color(0xFFFFD60A) : Colors.white70,
                                  size: 18,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  name.substring(0, name.length > 10 ? 10 : name.length),
                                  style: TextStyle(
                                    color: isSel ? const Color(0xFFFFD60A) : Colors.white70,
                                    fontSize: 8,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 12),
                  // Save Button
                  SizedBox(
                    width: double.infinity,
                    height: 44,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFFFD60A),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      onPressed: () {
                        setState(() {
                          if (selectedType == TransitionType.none) {
                            clip.transition = null;
                          } else {
                            clip.transition = TransitionInfo(type: selectedType, durationSec: selectedDuration);
                          }
                        });
                        Navigator.pop(context);
                      },
                      child: const Text(
                        'Apply Transition',
                        style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  IconData _getTransitionIcon(TransitionType type) {
    switch (type) {
      case TransitionType.none:
        return Icons.block;
      case TransitionType.crossFade:
        return Icons.blur_linear_rounded;
      case TransitionType.fadeToBlack:
        return Icons.brightness_3_rounded;
      case TransitionType.fadeToWhite:
        return Icons.wb_sunny_rounded;
      case TransitionType.slideLeft:
        return Icons.arrow_back_rounded;
      case TransitionType.slideRight:
        return Icons.arrow_forward_rounded;
      case TransitionType.slideUp:
        return Icons.arrow_upward_rounded;
      case TransitionType.slideDown:
        return Icons.arrow_downward_rounded;
      case TransitionType.push:
        return Icons.exit_to_app_rounded;
      case TransitionType.zoomIn:
        return Icons.zoom_in_rounded;
      case TransitionType.zoomOut:
        return Icons.zoom_out_rounded;
      case TransitionType.blur:
        return Icons.blur_on_rounded;
      case TransitionType.flash:
        return Icons.flash_on_rounded;
      case TransitionType.spin:
        return Icons.autorenew_rounded;
      case TransitionType.wipe:
        return Icons.border_vertical_rounded;
      case TransitionType.circleReveal:
        return Icons.motion_photos_on_rounded;
    }
  }

  void _openSeparatorActionSheet(int insertIndex) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1E1F20),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (context) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  'Timeline Intersection Options',
                  style: TextStyle(color: Colors.white70, fontSize: 14, fontWeight: FontWeight.bold),
                ),
              ),
              const Divider(color: Colors.white10, height: 1),
              ListTile(
                leading: const Icon(Icons.movie_creation_rounded, color: Color(0xFFFFD60A)),
                title: const Text('Insert local Video', style: TextStyle(color: Colors.white)),
                onTap: () {
                  Navigator.pop(context);
                  _insertVideoClipAt(insertIndex);
                },
              ),
              ListTile(
                leading: const Icon(Icons.image_rounded, color: Color(0xFFFFD60A)),
                title: const Text('Insert local Image', style: TextStyle(color: Colors.white)),
                onTap: () {
                  Navigator.pop(context);
                  _insertImageClipAt(insertIndex);
                },
              ),
              ListTile(
                leading: const Icon(Icons.transform_rounded, color: Colors.blueAccent),
                title: const Text('Apply Transition Effect', style: TextStyle(color: Colors.white)),
                onTap: () {
                  Navigator.pop(context);
                  _openTransitionSelectorSheet(insertIndex);
                },
              ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
  }

  Widget _buildMidAddSeparator(int insertIndex) {
    if (insertIndex < 0 || insertIndex > _videoClips.length) {
      return const SizedBox(width: 8);
    }
    final bool isEndBoundary = insertIndex == _videoClips.length;
    final clip = isEndBoundary ? null : _videoClips[insertIndex];
    final transition = clip?.transition;
    final bool hasTransition = insertIndex > 0 && transition != null && transition.type != TransitionType.none;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _openSeparatorActionSheet(insertIndex),
      child: Container(
        height: 48,
        width: 32,
        alignment: Alignment.center,
        child: Container(
          width: 22,
          height: 22,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Center(
            child: hasTransition
                ? Icon(
                    _getTransitionIcon(transition.type),
                    color: Colors.black,
                    size: 12,
                  )
                : Container(
                    width: 2,
                    height: 10,
                    decoration: BoxDecoration(
                      color: Colors.black,
                      borderRadius: BorderRadius.circular(1),
                    ),
                  ),
          ),
        ),
      ),
    );
  }

  Widget _buildVideoTrackRow() {
    final List<Widget> rowItems = [];
    rowItems.add(const SizedBox(width: 60.0));
    final int clipCount = _videoClips.length;
    double clipAccumulatedLeft = 60.0;
    double selectedClipLeft = 60.0;
    double selectedClipWidth = 0.0;
    VideoClip? selectedClip;
    double selectedClipHandleWidth = 16.0;

    // Find the index of the selected clip, if any
    final int selectedIndex = _videoClips.indexWhere((c) => c.id == _selectedVideoClipId);

    // 2. Add all video clips sequentially adjacent to each other
    for (int i = 0; i < clipCount; i++) {
      final clip = _videoClips[i];
      final bool isSelected = _selectedVideoClipId == clip.id;
      final double width = (clip.timelineDuration.inMilliseconds / 1000.0) * _pixelsPerSecond;
      final double handleWidth = (width / 2).clamp(10.0, 16.0);

      if (isSelected) {
        selectedClipLeft = clipAccumulatedLeft;
        selectedClipWidth = width;
        selectedClip = clip;
        selectedClipHandleWidth = handleWidth;
      }

      final Widget clipCard = Container(
        height: 48,
        width: width,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: Colors.white12,
            width: 1.5,
          ),
          color: Colors.white.withOpacity(0.06),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: OverflowBox(
            alignment: Alignment.centerLeft,
            maxWidth: double.infinity,
            child: Row(
              children: List.generate(((clip.timelineDuration.inMilliseconds / 1000.0) / 0.8).ceil(), (index) {
                return Container(
                  width: 60,
                  height: 48,
                  margin: const EdgeInsets.symmetric(horizontal: 0.5),
                  color: Colors.white.withOpacity(0.04),
                  child: clip.thumbnailBytes != null
                      ? (clip.colorFilter != null
                          ? ColorFiltered(
                              colorFilter: clip.colorFilter!,
                              child: Image.memory(clip.thumbnailBytes!, width: 60, height: 48, fit: BoxFit.cover),
                            )
                          : Image.memory(clip.thumbnailBytes!, width: 60, height: 48, fit: BoxFit.cover))
                      : const Icon(Icons.video_file_outlined, color: Colors.white24, size: 16),
                );
              }),
            ),
          ),
        ),
      );

      rowItems.add(
        GestureDetector(
          onTap: () {
            if (_isPlaying) _pausePlayback();
            setState(() {
              _selectedVideoClipId = clip.id;
              _selectedAudioClipId = null;
              _selectedTextClipId = null;
              _isVideoSelected = true;
              _isFitMode = clip.isFitMode;
            });
          },
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              clipCard,

              Positioned(
                left: 6.0,
                top: 4,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2.5),
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.55),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    '${(clip.timelineDuration.inMilliseconds / 1000.0).toStringAsFixed(1).replaceFirst(RegExp(r"\.0$"), "")}s',
                    style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
      clipAccumulatedLeft += width;
    }
    rowItems.add(const SizedBox(width: 56.0));



    // 5. Calculate positioned overlay transition/add buttons centered at boundaries
    final List<Widget> overlayWidgets = [];
    
    // Add unified yellow outline frame to overlayWidgets so it renders on top of all clips
    if (selectedClip != null && !_isPlaying) {
      overlayWidgets.add(
        Positioned(
          left: selectedClipLeft - selectedClipHandleWidth,
          width: selectedClipWidth + 2 * selectedClipHandleWidth,
          top: 0,
          bottom: 0,
          child: Container(
            decoration: BoxDecoration(
              border: Border.all(
                color: const Color(0xFFFFD60A),
                width: 2.5,
              ),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Stack(
              children: [
                // Left drag handle
                Positioned(
                  left: 0,
                  top: 0,
                  bottom: 0,
                  width: selectedClipHandleWidth - 2.5,
                  child: Listener(
                    onPointerMove: (details) {
                      setState(() {
                        final double deltaMs = (details.delta.dx / _pixelsPerSecond) * 1000.0 * selectedClip!.speed;
                        final newTrimStart = (selectedClip!.trimStart.inMilliseconds + deltaMs)
                            .clamp(0.0, selectedClip!.trimEnd.inMilliseconds - 500.0);
                        selectedClip!.trimStart = Duration(milliseconds: newTrimStart.round());
                      });
                      _seekTimeline(_playheadTime);
                    },
                    child: Container(
                      decoration: const BoxDecoration(
                        color: Color(0xFFFFD60A),
                        borderRadius: BorderRadius.only(
                          topLeft: Radius.circular(5.5),
                          bottomLeft: Radius.circular(5.5),
                        ),
                      ),
                      child: Center(
                        child: Container(
                          width: 2.5,
                          height: 16.0,
                          decoration: BoxDecoration(
                            color: Colors.black,
                            borderRadius: BorderRadius.circular(1),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                // Right drag handle
                Positioned(
                  right: 0,
                  top: 0,
                  bottom: 0,
                  width: selectedClipHandleWidth - 2.5,
                  child: Listener(
                    onPointerMove: (details) {
                      setState(() {
                        final double deltaMs = (details.delta.dx / _pixelsPerSecond) * 1000.0 * selectedClip!.speed;
                        final newTrimEnd = (selectedClip!.trimEnd.inMilliseconds + deltaMs)
                            .clamp(selectedClip!.trimStart.inMilliseconds + 500.0, selectedClip!.sourceDuration.inMilliseconds.toDouble());
                        selectedClip!.trimEnd = Duration(milliseconds: newTrimEnd.round());
                      });
                      _seekTimeline(_playheadTime);
                    },
                    child: Container(
                      decoration: const BoxDecoration(
                        color: Color(0xFFFFD60A),
                        borderRadius: BorderRadius.only(
                          topRight: Radius.circular(5.5),
                          bottomRight: Radius.circular(5.5),
                        ),
                      ),
                      child: const Center(
                        child: Icon(Icons.chevron_right_rounded, color: Colors.black, size: 16),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    
    double currentLeft = 60.0;
    for (int i = 0; i <= clipCount; i++) {
      bool shouldShow = true;
      double separatorLeft = currentLeft - 16.0;

      if (selectedIndex != -1) {
        if (i == selectedIndex || i == selectedIndex + 1) {
          shouldShow = false;
        }
      }

      if (shouldShow && !_isPlaying) {
        overlayWidgets.add(
          Positioned(
            left: separatorLeft,
            top: 0,
            bottom: 0,
            child: _buildMidAddSeparator(i),
          ),
        );
      }

      if (i < clipCount) {
        final clip = _videoClips[i];
        final double width = (clip.timelineDuration.inMilliseconds / 1000.0) * _pixelsPerSecond;
        currentLeft += width;
      }
    }

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Row(children: rowItems),
        ...overlayWidgets,
      ],
    );
  }

  Widget _buildAudioTrackLayer(AudioClip clip, int index) {
    final bool isSelected = _selectedAudioClipId == clip.id && !_isPlaying;
    final double timelineWidth = (_totalDuration.inMilliseconds / 1000.0) * _pixelsPerSecond;
    final double left = (clip.startTime.inMilliseconds / 1000.0) * _pixelsPerSecond;
    final double width = (clip.duration.inMilliseconds / 1000.0) * _pixelsPerSecond;

    return Container(
      height: 32,
      width: timelineWidth + 116.0,
      decoration: BoxDecoration(
        color: const Color(0xFF202126),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: left + 60.0,
            width: width,
            height: 32,
            child: GestureDetector(
              onTap: () {
                if (_isPlaying) _pausePlayback();
                setState(() {
                  _selectedAudioClipId = clip.id;
                  _selectedVideoClipId = null;
                  _selectedTextClipId = null;
                  _isVideoSelected = false;
                });
              },
              onHorizontalDragUpdate: (details) {
                setState(() {
                  final double deltaMs = (details.delta.dx / _pixelsPerSecond) * 1000.0;
                  final newStartMs = (clip.startTime.inMilliseconds + deltaMs)
                      .clamp(0.0, _totalDuration.inMilliseconds - clip.duration.inMilliseconds.toDouble());
                  clip.startTime = Duration(milliseconds: newStartMs.round());
                });
                _syncAudioTracks();
              },
              child: Container(
                decoration: BoxDecoration(
                  color: (clip.isVoiceover || clip.audioName.startsWith('Voiceover'))
                      ? const Color(0xFFD000C5)
                      : (isSelected ? const Color(0xFFC000FF).withOpacity(0.3) : const Color(0xFFC000FF).withOpacity(0.15)),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: isSelected ? const Color(0xFFFFD60A) : ((clip.isVoiceover || clip.audioName.startsWith('Voiceover')) ? const Color(0xFFE000C9) : const Color(0xFFC000FF).withOpacity(0.4)),
                    width: isSelected ? 2.0 : 1.0,
                  ),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(5),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Row(
                        children: [
                          const SizedBox(width: 8),
                          Icon(
                            clip.isDownloading ? Icons.cloud_download_outlined : Icons.music_note_rounded,
                            color: const Color(0xFFE4A0FF),
                            size: 14,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              clip.audioName,
                              style: const TextStyle(color: Color(0xFFE4A0FF), fontSize: 9, fontWeight: FontWeight.bold, overflow: TextOverflow.ellipsis),
                            ),
                          ),
                          const SizedBox(width: 14),
                        ],
                      ),

                      if (isSelected) ...[
                        Positioned(
                          left: 0,
                          top: 0,
                          bottom: 0,
                          child: Listener(
                            onPointerMove: (details) {
                              setState(() {
                                final double deltaMs = (details.delta.dx / _pixelsPerSecond) * 1000.0;
                                final newTrimStartMs = (clip.trimStart.inMilliseconds + deltaMs)
                                    .clamp(0.0, clip.sourceDuration.inMilliseconds - 1000.0);
                                final newDurationMs = (clip.duration.inMilliseconds - deltaMs)
                                    .clamp(1000.0, clip.sourceDuration.inMilliseconds - newTrimStartMs);
                                
                                clip.trimStart = Duration(milliseconds: newTrimStartMs.round());
                                clip.duration = Duration(milliseconds: newDurationMs.round());
                              });
                            },
                            child: Container(
                              width: 24,
                              color: const Color(0xFFFFD60A),
                              child: const Icon(Icons.chevron_left, color: Colors.black, size: 12),
                            ),
                          ),
                        ),
                        Positioned(
                          right: 0,
                          top: 0,
                          bottom: 0,
                          child: Listener(
                            onPointerMove: (details) {
                              setState(() {
                                final double deltaMs = (details.delta.dx / _pixelsPerSecond) * 1000.0;
                                final newDurationMs = (clip.duration.inMilliseconds + deltaMs)
                                    .clamp(1000.0, clip.sourceDuration.inMilliseconds - clip.trimStart.inMilliseconds.toDouble());
                                clip.duration = Duration(milliseconds: newDurationMs.round());
                              });
                            },
                            child: Container(
                              width: 24,
                              color: const Color(0xFFFFD60A),
                              child: const Icon(Icons.chevron_right, color: Colors.black, size: 12),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTextTrackLayer(TextClip clip, int index) {
    final bool isSelected = _selectedTextClipId == clip.id && !_isPlaying;
    final double timelineWidth = (_totalDuration.inMilliseconds / 1000.0) * _pixelsPerSecond;
    final double left = (clip.startTime.inMilliseconds / 1000.0) * _pixelsPerSecond;
    final double width = (clip.duration.inMilliseconds / 1000.0) * _pixelsPerSecond;

    return Container(
      height: 32,
      width: timelineWidth + 116.0,
      decoration: BoxDecoration(
        color: const Color(0xFF202126),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: left + 60.0,
            width: width,
            height: 32,
            child: GestureDetector(
              onTap: () {
                if (_isPlaying) _pausePlayback();
                setState(() {
                  _selectedTextClipId = clip.id;
                  _selectedVideoClipId = null;
                  _selectedAudioClipId = null;
                  _isVideoSelected = false;
                });
              },
              onHorizontalDragUpdate: (details) {
                setState(() {
                  final double deltaMs = (details.delta.dx / _pixelsPerSecond) * 1000.0;
                  final newStartMs = (clip.startTime.inMilliseconds + deltaMs)
                      .clamp(0.0, _totalDuration.inMilliseconds - clip.duration.inMilliseconds.toDouble());
                  clip.startTime = Duration(milliseconds: newStartMs.round());
                });
              },
              child: Container(
                decoration: BoxDecoration(
                  color: isSelected ? const Color(0xFF007AFF).withOpacity(0.3) : const Color(0xFF007AFF).withOpacity(0.15),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: isSelected ? const Color(0xFFFFD60A) : const Color(0xFF007AFF).withOpacity(0.4),
                    width: isSelected ? 2.0 : 1.0,
                  ),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(5),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Row(
                        children: [
                          const SizedBox(width: 8),
                          const Icon(Icons.text_fields_rounded, color: Color(0xFF90CAFF), size: 14),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Text: "${clip.text}"',
                              style: const TextStyle(color: Color(0xFF90CAFF), fontSize: 9, fontWeight: FontWeight.bold, overflow: TextOverflow.ellipsis),
                            ),
                          ),
                          const SizedBox(width: 14),
                        ],
                      ),

                      if (isSelected) ...[
                        Positioned(
                          left: 0,
                          top: 0,
                          bottom: 0,
                          child: Listener(
                            onPointerMove: (details) {
                              setState(() {
                                final double deltaMs = (details.delta.dx / _pixelsPerSecond) * 1000.0;
                                final newDurationMs = (clip.duration.inMilliseconds - deltaMs).clamp(500.0, 30000.0);
                                clip.startTime = Duration(milliseconds: (clip.startTime.inMilliseconds + deltaMs).round());
                                clip.duration = Duration(milliseconds: newDurationMs.round());
                              });
                            },
                            child: Container(
                              width: 24,
                              color: const Color(0xFFFFD60A),
                              child: const Icon(Icons.chevron_left, color: Colors.black, size: 12),
                            ),
                          ),
                        ),
                        Positioned(
                          right: 0,
                          top: 0,
                          bottom: 0,
                          child: Listener(
                            onPointerMove: (details) {
                              setState(() {
                                final double deltaMs = (details.delta.dx / _pixelsPerSecond) * 1000.0;
                                final newDurationMs = (clip.duration.inMilliseconds + deltaMs).clamp(500.0, 30000.0);
                                clip.duration = Duration(milliseconds: newDurationMs.round());
                              });
                            },
                            child: Container(
                              width: 24,
                              color: const Color(0xFFFFD60A),
                              child: const Icon(Icons.chevron_right, color: Colors.black, size: 12),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _applyPartialStyleToSelection({
    Color? color,
    String? fontFamily,
    double? fontSize,
    FontWeight? fontWeight,
    FontStyle? fontStyle,
    bool? hasBg,
  }) {
    final selection = _textEditingController.selection;
    if (selection.isValid && !selection.isCollapsed) {
      final int start = selection.start;
      final int end = selection.end;

      StyledTextRange? existing;
      for (final r in _currentStyledRanges) {
        if (r.start == start && r.end == end) {
          existing = r;
          break;
        }
      }

      if (existing != null) {
        if (color != null) existing.color = color;
        if (fontFamily != null) existing.fontFamily = fontFamily;
        if (fontSize != null) existing.fontSize = fontSize;
        if (fontWeight != null) existing.fontWeight = fontWeight;
        if (fontStyle != null) existing.fontStyle = fontStyle;
        if (hasBg != null) existing.hasBackground = hasBg;
      } else {
        _currentStyledRanges.add(StyledTextRange(
          start: start,
          end: end,
          color: color,
          fontFamily: fontFamily,
          fontSize: fontSize,
          fontWeight: fontWeight,
          fontStyle: fontStyle,
          hasBackground: hasBg,
        ));
      }

      setState(() {
        _textEditingController.styledRanges = List.from(_currentStyledRanges);
      });
    } else {
      setState(() {
        if (color != null) _selectedTextColor = color;
        if (fontFamily != null) _selectedFontFamily = fontFamily;
        if (fontSize != null) _selectedTextSize = fontSize;
        if (hasBg != null) _selectedTextHasBg = hasBg;
        _textEditingController.baseFontFamily = _selectedFontFamily;
        _textEditingController.baseStyle = _getTextStyle(
          _selectedFontFamily,
          _selectedTextSize,
          _selectedTextHasBg
              ? (_selectedTextColor == Colors.white || _selectedTextColor == Colors.yellow
                  ? Colors.black
                  : Colors.white)
              : _selectedTextColor,
          effect: _selectedTextEffect,
        );
      });
    }
  }

  void _saveTextEditing() {
    final text = _textEditingController.text.trim();
    if (text.isEmpty) {
      if (_editingTextClip != null) {
        setState(() {
          _textClips.removeWhere((c) => c.id == _editingTextClip!.id);
          _selectedTextClipId = null;
        });
      }
    } else {
      setState(() {
        if (_editingTextClip != null) {
          _editingTextClip!.text = text;
          _editingTextClip!.color = _selectedTextColor;
          _editingTextClip!.fontSize = _selectedTextSize;
          _editingTextClip!.fontFamily = _selectedFontFamily;
          _editingTextClip!.hasBackground = _selectedTextHasBg;
          _editingTextClip!.alignment = _selectedTextAlign;
          _editingTextClip!.effect = _selectedTextEffect;
          _editingTextClip!.animation = _selectedTextAnimation;
          _editingTextClip!.styledRanges = List.from(_currentStyledRanges);
        } else {
          final newClip = TextClip(
            id: 'text_${DateTime.now().millisecondsSinceEpoch}',
            text: text,
            startTime: _playheadTime,
            duration: const Duration(seconds: 4),
            position: const Offset(0.22, 0.40),
            color: _selectedTextColor,
            fontSize: _selectedTextSize,
            fontFamily: _selectedFontFamily,
            hasBackground: _selectedTextHasBg,
            alignment: _selectedTextAlign,
            effect: _selectedTextEffect,
            animation: _selectedTextAnimation,
            styledRanges: List.from(_currentStyledRanges),
          );
          _textClips.add(newClip);
          _selectedTextClipId = newClip.id;
        }
      });
    }
    setState(() {
      _isTextEditingActive = false;
      _isFontSelectorOpen = false;
      _editingTextClip = null;
      if (_wasInTimelineModeBeforeEditing) {
        _isTimelineMode = true;
        _slideController.forward();
        _wasInTimelineModeBeforeEditing = false;
      } else {
        _isTimelineMode = false;
        _slideController.reverse();
      }
      _isVideoSelected = false;
    });
    _notifyRenderManager();
  }

  Widget _buildInstagramVerticalTextSizeSlider() {
    const double minSize = 12.0;
    const double maxSize = 72.0;

    return Positioned(
      left: 16,
      top: 140,
      width: 40,
      height: 180,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final double trackHeight = constraints.maxHeight;
          final double normalizedValue = ((_selectedTextSize - minSize) / (maxSize - minSize)).clamp(0.0, 1.0);
          final double thumbY = (1.0 - normalizedValue) * (trackHeight - 22.0);

          void updateSizeFromLocalY(double localY) {
            final double clampedY = localY.clamp(11.0, trackHeight - 11.0);
            final double fraction = 1.0 - ((clampedY - 11.0) / (trackHeight - 22.0));
            final double newSize = minSize + (fraction * (maxSize - minSize));
            setState(() {
              _selectedTextSize = newSize.clamp(minSize, maxSize);
            });
          }

          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onVerticalDragDown: (details) => updateSizeFromLocalY(details.localPosition.dy),
            onVerticalDragUpdate: (details) => updateSizeFromLocalY(details.localPosition.dy),
            child: Stack(
              alignment: Alignment.topCenter,
              children: [
                // Compact Tapered Wedge Track
                Center(
                  child: CustomPaint(
                    size: Size(16, trackHeight),
                    painter: _InstagramSliderTrackPainter(),
                  ),
                ),

                // Solid White Circular Thumb
                Positioned(
                  top: thumbY,
                  child: Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.4),
                          blurRadius: 5,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildTextEditingOverlay() {
    final double screenWidth = MediaQuery.of(context).size.width;

    _textEditingController.baseStyle = _getTextStyle(
      _selectedFontFamily,
      _selectedTextSize,
      _selectedTextHasBg
          ? (_selectedTextColor == Colors.white || _selectedTextColor == Colors.yellow
              ? Colors.black
              : Colors.white)
          : _selectedTextColor,
      effect: _selectedTextEffect,
    );
    _textEditingController.baseFontFamily = _selectedFontFamily;
    _textEditingController.globalEffect = _selectedTextEffect;
    _textEditingController.styledRanges = List.from(_currentStyledRanges);

    return Material(
      color: Colors.transparent, // Let player Stack show through!
      child: SafeArea(
        child: Stack(
          children: [
            // Background tap keeps keyboard focus open only when in keyboard tab
            Positioned.fill(
              child: GestureDetector(
                onTap: () {
                  if (_activeTextPanel == 'keyboard') {
                    _textFocusNode.requestFocus();
                  } else {
                    _textFocusNode.unfocus();
                    FocusScope.of(context).unfocus();
                  }
                },
                child: Container(
                  color: Colors.transparent,
                ),
              ),
            ),

            // Top Center Active Editing Input Field (Instagram / TikTok Style)
            Positioned(
              top: 75,
              left: 16,
              right: 16,
              child: Center(
                child: LiveTextAnimationPreview(
                  animation: _selectedTextAnimation,
                  child: IntrinsicWidth(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minWidth: 80, maxWidth: screenWidth - 32),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: _selectedTextHasBg ? _selectedTextColor : Colors.transparent,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: TextField(
                          controller: _textEditingController,
                          focusNode: _textFocusNode,
                          autofocus: false,
                          readOnly: _activeTextPanel != 'keyboard',
                          enableInteractiveSelection: true,
                          showCursor: _activeTextPanel == 'keyboard',
                          textAlign: _selectedTextAlign,
                          maxLines: null,
                          keyboardType: TextInputType.multiline,
                          style: _getTextStyle(
                            _selectedFontFamily,
                            _selectedTextSize,
                            _selectedTextHasBg
                                ? (_selectedTextColor == Colors.white || _selectedTextColor == Colors.yellow
                                    ? Colors.black
                                    : Colors.white)
                                : _selectedTextColor,
                            effect: _selectedTextEffect,
                          ),
                          decoration: const InputDecoration(
                            border: InputBorder.none,
                            contentPadding: EdgeInsets.zero,
                            isDense: true,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),

            // Done button in top-right
            Positioned(
              top: 16,
              right: 16,
              child: GestureDetector(
                onTap: _saveTextEditing,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.3),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: const Text(
                    'Done',
                    style: TextStyle(
                      color: Colors.black,
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ),

            // Left Instagram-style vertical text size slider
            _buildInstagramVerticalTextSizeSlider(),

            // Bottom control panel (toolbar + selection row/grid - FIXED HEIGHT 460)
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: Container(
                height: 460,
                decoration: BoxDecoration(
                  color: const Color(0xFF1C1C1E),
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(16),
                    topRight: Radius.circular(16),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.4),
                      blurRadius: 10,
                      offset: const Offset(0, -2),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    // Handle line divider like Instagram bottom sheet
                    const SizedBox(height: 8),
                    Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.white24,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(height: 8),

                    // Toolbar Row
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          // Keyboard button
                          IconButton(
                            icon: Icon(
                              Icons.keyboard_rounded,
                              color: _activeTextPanel == 'keyboard' ? const Color(0xFFFFD60A) : Colors.white70,
                              size: 24,
                            ),
                            onPressed: () {
                              setState(() {
                                _activeTextPanel = 'keyboard';
                              });
                              _textFocusNode.requestFocus();
                              SystemChannels.textInput.invokeMethod('TextInput.show');
                            },
                          ),

                          // Aa Font selector button
                          GestureDetector(
                            onTap: () {
                              SystemChannels.textInput.invokeMethod('TextInput.hide');
                              _textFocusNode.unfocus();
                              FocusScope.of(context).unfocus();
                              setState(() {
                                _activeTextPanel = 'font';
                              });
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                              decoration: BoxDecoration(
                                color: _activeTextPanel == 'font' ? Colors.white24 : Colors.transparent,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: _activeTextPanel == 'font' ? const Color(0xFFFFD60A) : Colors.white30,
                                  width: _activeTextPanel == 'font' ? 1.5 : 1.0,
                                ),
                              ),
                              child: Text(
                                'Aa',
                                style: TextStyle(
                                  color: _activeTextPanel == 'font' ? Colors.white : Colors.white70,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15,
                                ),
                              ),
                            ),
                          ),

                          // Color Wheel
                          GestureDetector(
                            onTap: () {
                              SystemChannels.textInput.invokeMethod('TextInput.hide');
                              _textFocusNode.unfocus();
                              FocusScope.of(context).unfocus();
                              setState(() {
                                _activeTextPanel = 'color';
                              });
                            },
                            child: Container(
                              width: 28,
                              height: 28,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: const SweepGradient(
                                  colors: [Colors.red, Colors.yellow, Colors.green, Colors.blue, Colors.purple, Colors.red],
                                ),
                                border: Border.all(
                                  color: _activeTextPanel == 'color' ? const Color(0xFFFFD60A) : Colors.transparent,
                                  width: 2.0,
                                ),
                              ),
                            ),
                          ),

                          // Text Animation //A button
                          GestureDetector(
                            onTap: () {
                              SystemChannels.textInput.invokeMethod('TextInput.hide');
                              _textFocusNode.unfocus();
                              FocusScope.of(context).unfocus();
                              setState(() {
                                _activeTextPanel = 'animation';
                              });
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: _activeTextPanel == 'animation' ? Colors.white24 : Colors.transparent,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: _activeTextPanel == 'animation' ? const Color(0xFFFFD60A) : Colors.white30,
                                  width: _activeTextPanel == 'animation' ? 1.5 : 1.0,
                                ),
                              ),
                              child: Text(
                                '//A',
                                style: TextStyle(
                                  color: _activeTextPanel == 'animation' ? Colors.white : Colors.white70,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                ),
                              ),
                            ),
                          ),

                          // Text Effect Outline button
                          GestureDetector(
                            onTap: () {
                              SystemChannels.textInput.invokeMethod('TextInput.hide');
                              _textFocusNode.unfocus();
                              FocusScope.of(context).unfocus();
                              setState(() {
                                _activeTextPanel = 'effect';
                              });
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: _activeTextPanel == 'effect' ? Colors.white24 : Colors.transparent,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: _activeTextPanel == 'effect' ? const Color(0xFFFFD60A) : Colors.white30,
                                  width: _activeTextPanel == 'effect' ? 1.5 : 1.0,
                                ),
                              ),
                              child: Stack(
                                children: [
                                  Text(
                                    'A',
                                    style: TextStyle(
                                      color: _activeTextPanel == 'effect' ? Colors.white : Colors.white70,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14,
                                      shadows: [
                                        Shadow(
                                          blurRadius: 4.0,
                                          color: _activeTextPanel == 'effect' ? const Color(0xFFFFD60A) : Colors.black87,
                                          offset: const Offset(1.0, 1.0),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),

                          // Background Toggle
                          GestureDetector(
                            onTap: () {
                              setState(() {
                                _selectedTextHasBg = !_selectedTextHasBg;
                              });
                            },
                            child: Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: _selectedTextHasBg ? Colors.white : Colors.transparent,
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(color: Colors.white70, width: 1.5),
                              ),
                              child: Text(
                                'A',
                                style: TextStyle(
                                  color: _selectedTextHasBg ? Colors.black : Colors.white,
                                  fontWeight: FontWeight.w900,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ),

                          // Alignment Toggle
                          GestureDetector(
                            onTap: _cycleAlignment,
                            child: Padding(
                              padding: const EdgeInsets.all(4.0),
                              child: Icon(
                                _selectedTextAlign == TextAlign.left
                                    ? Icons.format_align_left_rounded
                                    : _selectedTextAlign == TextAlign.right
                                        ? Icons.format_align_right_rounded
                                        : Icons.format_align_center_rounded,
                                color: Colors.white70,
                                size: 24,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Divider(color: Colors.white10, height: 1),

                    // Selector Body based on activeTextPanel (Expanded inside 380px fixed height container)
                    Expanded(
                      child: Builder(
                        builder: (context) {
                          if (_activeTextPanel == 'font') {
                            return Padding(
                              padding: const EdgeInsets.all(12),
                              child: GridView.count(
                                crossAxisCount: 2,
                                childAspectRatio: 2.8,
                                crossAxisSpacing: 10,
                                mainAxisSpacing: 10,
                                children: _textFonts.map((fontStyle) {
                                  final bool isSelected = _selectedFontFamily == fontStyle;
                                  return GestureDetector(
                                    onTap: () {
                                      _applyPartialStyleToSelection(fontFamily: fontStyle);
                                    },
                                    child: Container(
                                      decoration: BoxDecoration(
                                        color: isSelected ? Colors.white12 : Colors.white.withOpacity(0.04),
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color: isSelected ? const Color(0xFFFFD60A) : Colors.transparent,
                                          width: 1.5,
                                        ),
                                      ),
                                      child: Center(
                                        child: Text(
                                          fontStyle,
                                          style: _getTextStyle(fontStyle, 15, Colors.white),
                                          textAlign: TextAlign.center,
                                        ),
                                      ),
                                    ),
                                  );
                                }).toList(),
                              ),
                            );
                          } else if (_activeTextPanel == 'color') {
                            final hsv = HSVColor.fromColor(_selectedTextColor);
                            return Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                                children: [
                                  // Solid colors row
                                  SizedBox(
                                    height: 40,
                                    child: ListView(
                                      scrollDirection: Axis.horizontal,
                                      children: [
                                        const Padding(
                                          padding: EdgeInsets.symmetric(horizontal: 6),
                                          child: Icon(Icons.colorize_rounded, color: Colors.white70, size: 20),
                                        ),
                                        ..._textColors.map((color) {
                                          final bool isSel = _selectedTextColor == color;
                                          return GestureDetector(
                                            onTap: () {
                                              _applyPartialStyleToSelection(color: color);
                                            },
                                            child: Container(
                                              margin: const EdgeInsets.symmetric(horizontal: 6),
                                              width: 28,
                                              height: 28,
                                              decoration: BoxDecoration(
                                                color: color,
                                                shape: BoxShape.circle,
                                                border: Border.all(
                                                  color: isSel ? Colors.white : Colors.white38,
                                                  width: isSel ? 2.5 : 1.0,
                                                ),
                                              ),
                                            ),
                                          );
                                        }),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  // Hue Slider row
                                  Row(
                                    children: [
                                      const SizedBox(
                                        width: 24,
                                        child: Text('H', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold, fontSize: 12)),
                                      ),
                                      Expanded(
                                        child: Stack(
                                          alignment: Alignment.center,
                                          children: [
                                            Container(
                                              height: 6,
                                              decoration: BoxDecoration(
                                                borderRadius: BorderRadius.circular(3),
                                                gradient: const LinearGradient(
                                                  colors: [
                                                    Colors.red,
                                                    Colors.yellow,
                                                    Colors.green,
                                                    Colors.cyan,
                                                    Colors.blue,
                                                    Colors.purple,
                                                    Colors.red,
                                                  ],
                                                ),
                                              ),
                                            ),
                                            SliderTheme(
                                              data: SliderTheme.of(context).copyWith(
                                                activeTrackColor: Colors.transparent,
                                                inactiveTrackColor: Colors.transparent,
                                                thumbColor: Colors.white,
                                                overlayShape: const RoundSliderOverlayShape(overlayRadius: 8),
                                              ),
                                              child: Slider(
                                                value: hsv.hue,
                                                min: 0.0,
                                                max: 360.0,
                                                onChanged: (val) {
                                                  setState(() {
                                                    _selectedTextColor = hsv.withHue(val).toColor();
                                                  });
                                                },
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  // Saturation Slider row
                                  Row(
                                    children: [
                                      const SizedBox(
                                        width: 24,
                                        child: Text('S', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold, fontSize: 12)),
                                      ),
                                      Expanded(
                                        child: Stack(
                                          alignment: Alignment.center,
                                          children: [
                                            Container(
                                              height: 6,
                                              decoration: BoxDecoration(
                                                borderRadius: BorderRadius.circular(3),
                                                gradient: LinearGradient(
                                                  colors: [
                                                    Colors.grey,
                                                    HSVColor.fromAHSV(1.0, hsv.hue, 1.0, 1.0).toColor(),
                                                  ],
                                                ),
                                              ),
                                            ),
                                            SliderTheme(
                                              data: SliderTheme.of(context).copyWith(
                                                activeTrackColor: Colors.transparent,
                                                inactiveTrackColor: Colors.transparent,
                                                thumbColor: Colors.white,
                                                overlayShape: const RoundSliderOverlayShape(overlayRadius: 8),
                                              ),
                                              child: Slider(
                                                value: hsv.saturation,
                                                min: 0.0,
                                                max: 1.0,
                                                onChanged: (val) {
                                                  setState(() {
                                                    _selectedTextColor = hsv.withSaturation(val).toColor();
                                                  });
                                                },
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  // Value/Brightness Slider row
                                  Row(
                                    children: [
                                      const SizedBox(
                                        width: 24,
                                        child: Text('B', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold, fontSize: 12)),
                                      ),
                                      Expanded(
                                        child: Stack(
                                          alignment: Alignment.center,
                                          children: [
                                            Container(
                                              height: 6,
                                              decoration: BoxDecoration(
                                                borderRadius: BorderRadius.circular(3),
                                                gradient: LinearGradient(
                                                  colors: [
                                                    Colors.black,
                                                    HSVColor.fromAHSV(1.0, hsv.hue, hsv.saturation, 1.0).toColor(),
                                                  ],
                                                ),
                                              ),
                                            ),
                                            SliderTheme(
                                              data: SliderTheme.of(context).copyWith(
                                                activeTrackColor: Colors.transparent,
                                                inactiveTrackColor: Colors.transparent,
                                                thumbColor: Colors.white,
                                                overlayShape: const RoundSliderOverlayShape(overlayRadius: 8),
                                              ),
                                              child: Slider(
                                                value: hsv.value,
                                                min: 0.0,
                                                max: 1.0,
                                                onChanged: (val) {
                                                  setState(() {
                                                    _selectedTextColor = hsv.withValue(val).toColor();
                                                  });
                                                },
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            );
                          } else if (_activeTextPanel == 'animation') {
                            return Padding(
                              padding: const EdgeInsets.all(12),
                              child: GridView.count(
                                crossAxisCount: 2,
                                childAspectRatio: 2.8,
                                crossAxisSpacing: 10,
                                mainAxisSpacing: 10,
                                children: _textAnimations.map((anim) {
                                  final bool isSelected = _selectedTextAnimation == anim;
                                  IconData animIcon = Icons.play_arrow_rounded;
                                  if (anim == 'None') animIcon = Icons.block_flipped;
                                  if (anim == 'Typewriter') animIcon = Icons.keyboard_alt_outlined;
                                  if (anim == 'Pop') animIcon = Icons.bolt_rounded;
                                  if (anim == 'Jump') animIcon = Icons.arrow_upward_rounded;
                                  if (anim == 'Step By Step') animIcon = Icons.format_list_numbered_rounded;
                                  if (anim == 'Slide') animIcon = Icons.swipe_left_rounded;
                                  if (anim == 'Fade') animIcon = Icons.blur_on_rounded;
                                  if (anim == 'Zoom') animIcon = Icons.zoom_in_rounded;

                                  return GestureDetector(
                                    onTap: () {
                                      setState(() {
                                        _selectedTextAnimation = anim;
                                      });
                                    },
                                    child: Container(
                                      decoration: BoxDecoration(
                                        color: isSelected ? Colors.white12 : Colors.white.withOpacity(0.04),
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color: isSelected ? const Color(0xFFFFD60A) : Colors.transparent,
                                          width: 1.5,
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          Icon(
                                            animIcon,
                                            color: isSelected ? const Color(0xFFFFD60A) : Colors.white70,
                                            size: 20,
                                          ),
                                          const SizedBox(width: 10),
                                          Text(
                                            anim,
                                            style: TextStyle(
                                              color: isSelected ? const Color(0xFFFFD60A) : Colors.white,
                                              fontSize: 14,
                                              fontWeight: FontWeight.w600,
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                }).toList(),
                              ),
                            );
                          } else if (_activeTextPanel == 'effect') {
                            return Padding(
                              padding: const EdgeInsets.all(12),
                              child: GridView.count(
                                crossAxisCount: 2,
                                childAspectRatio: 2.8,
                                crossAxisSpacing: 10,
                                mainAxisSpacing: 10,
                                children: _textEffects.map((eff) {
                                  final bool isSelected = _selectedTextEffect == eff;
                                  return GestureDetector(
                                    onTap: () {
                                      setState(() {
                                        _selectedTextEffect = eff;
                                        _textEditingController.globalEffect = eff;
                                        _textEditingController.baseStyle = _getTextStyle(
                                          _selectedFontFamily,
                                          _selectedTextSize,
                                          _selectedTextHasBg
                                              ? (_selectedTextColor == Colors.white || _selectedTextColor == Colors.yellow
                                                  ? Colors.black
                                                  : Colors.white)
                                              : _selectedTextColor,
                                          effect: eff,
                                        );
                                      });
                                    },
                                    child: Container(
                                      decoration: BoxDecoration(
                                        color: isSelected ? Colors.white12 : Colors.white.withOpacity(0.04),
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color: isSelected ? const Color(0xFFFFD60A) : Colors.transparent,
                                          width: 1.5,
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          Text(
                                            'Aa',
                                            style: _getTextStyle(
                                              'Modern Bold',
                                              20,
                                              isSelected ? const Color(0xFFFFD60A) : Colors.white,
                                              effect: eff,
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          Text(
                                            eff,
                                            style: TextStyle(
                                              color: isSelected ? const Color(0xFFFFD60A) : Colors.white,
                                              fontSize: 14,
                                              fontWeight: FontWeight.w600,
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                }).toList(),
                              ),
                            );
                          } else {
                            return const Center(
                              child: Text(
                                'Tap top buttons to edit font, color, animation or effect',
                                style: TextStyle(color: Colors.white38, fontSize: 12),
                              ),
                            );
                          }
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTransitionTargetWidget(VideoClip clip) {
    if (clip.mediaPath != null) {
      if (clip.isVideo) {
        // After the controller swap, _preloadedVideoController is kept pointing at the
        // same controller as _videoController for 2 frames so the overlay renders live video.
        if (_preloadedVideoController != null && _preloadedVideoClipId == clip.id) {
          return FittedBox(
            fit: _isFitMode ? BoxFit.contain : BoxFit.cover,
            child: SizedBox(
              width: 1000,
              height: 1000 / _preloadedVideoController!.value.aspectRatio,
              child: VideoPlayer(_preloadedVideoController!),
            ),
          );
        }
        // Fallback: if the main controller is already playing this clip, show it
        if (_videoController != null && _isInitialized && _currentPlayingVideoClip?.id == clip.id) {
          return FittedBox(
            fit: _isFitMode ? BoxFit.contain : BoxFit.cover,
            child: SizedBox(
              width: 1000,
              height: 1000 / _videoController!.value.aspectRatio,
              child: VideoPlayer(_videoController!),
            ),
          );
        }
        if (clip.thumbnailBytes != null) {
          return Image.memory(clip.thumbnailBytes!, fit: _isFitMode ? BoxFit.contain : BoxFit.cover, width: double.infinity, height: double.infinity);
        } else {
          return Container(color: Colors.black);
        }
      } else {
        return Image.file(File(clip.mediaPath!), fit: _isFitMode ? BoxFit.contain : BoxFit.cover, width: double.infinity, height: double.infinity);
      }
    } else if (clip.mockUrl != null) {
      return Image.network(clip.mockUrl!, fit: _isFitMode ? BoxFit.contain : BoxFit.cover, width: double.infinity, height: double.infinity);
    }
    return Container(color: Colors.black);
  }

  Widget _buildTransitionOverlayWidget(TransitionType type, double progress) {
    if (_currentPlayingVideoClip == null) return const SizedBox.shrink();
    
    // When we just swapped clips and are holding the overlay at progress=1.0 to mask the VideoPlayer warmup,
    // _currentPlayingVideoClip is ALREADY the target clip. In this case, we draw the target clip itself.
    // Otherwise, we draw the NEXT clip in the sequence.
    final targetClip = _isHoldingTransitionOverlay ? _currentPlayingVideoClip! : (() {
      final activeIndex = _videoClips.indexOf(_currentPlayingVideoClip!);
      if (activeIndex == -1 || activeIndex >= _videoClips.length - 1) {
        return null;
      }
      return _videoClips[activeIndex + 1];
    })();

    if (targetClip == null) return const SizedBox.shrink();

    switch (type) {
      case TransitionType.none:
        return const SizedBox.shrink();
      case TransitionType.crossFade:
        return Opacity(
          opacity: progress.clamp(0.0, 1.0),
          child: _buildTransitionTargetWidget(targetClip),
        );
      case TransitionType.fadeToBlack:
        final double opacity = progress < 0.5 ? (progress * 2.0) : ((1.0 - progress) * 2.0);
        return Container(
          color: Colors.black.withOpacity(opacity.clamp(0.0, 1.0)),
        );
      case TransitionType.fadeToWhite:
        final double opacity = progress < 0.5 ? (progress * 2.0) : ((1.0 - progress) * 2.0);
        return Container(
          color: Colors.white.withOpacity(opacity.clamp(0.0, 1.0)),
        );
      case TransitionType.slideLeft:
        return FractionalTranslation(
          translation: Offset(1.0 - progress, 0.0),
          child: _buildTransitionTargetWidget(targetClip),
        );
      case TransitionType.slideRight:
        return FractionalTranslation(
          translation: Offset(progress - 1.0, 0.0),
          child: _buildTransitionTargetWidget(targetClip),
        );
      case TransitionType.slideUp:
        return FractionalTranslation(
          translation: Offset(0.0, 1.0 - progress),
          child: _buildTransitionTargetWidget(targetClip),
        );
      case TransitionType.slideDown:
        return FractionalTranslation(
          translation: Offset(0.0, progress - 1.0),
          child: _buildTransitionTargetWidget(targetClip),
        );
      case TransitionType.push:
        return FractionalTranslation(
          translation: Offset(1.0 - progress, 0.0),
          child: _buildTransitionTargetWidget(targetClip),
        );
      case TransitionType.zoomIn:
        return Opacity(
          opacity: progress.clamp(0.0, 1.0),
          child: Transform.scale(
            scale: 0.8 + (progress * 0.2),
            child: _buildTransitionTargetWidget(targetClip),
          ),
        );
      case TransitionType.zoomOut:
        return Opacity(
          opacity: progress.clamp(0.0, 1.0),
          child: Transform.scale(
            scale: 1.2 - (progress * 0.2),
            child: _buildTransitionTargetWidget(targetClip),
          ),
        );
      case TransitionType.blur:
        return Opacity(
          opacity: progress.clamp(0.0, 1.0),
          child: ClipRect(
            child: BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: (1.0 - progress) * 15.0, sigmaY: (1.0 - progress) * 15.0),
              child: _buildTransitionTargetWidget(targetClip),
            ),
          ),
        );
      case TransitionType.flash:
        final double opacity = progress < 0.2 ? (progress * 5.0) : ((1.0 - progress) * 1.25);
        return Container(
          color: Colors.white.withOpacity(opacity.clamp(0.0, 1.0)),
        );
      case TransitionType.spin:
        return Transform.rotate(
          angle: progress * 2.0 * 3.14159,
          child: _buildTransitionTargetWidget(targetClip),
        );
      case TransitionType.wipe:
        return Align(
          alignment: Alignment.centerLeft,
          child: FractionallySizedBox(
            widthFactor: progress,
            child: _buildTransitionTargetWidget(targetClip),
          ),
        );
      case TransitionType.circleReveal:
        return ClipOval(
          child: Center(
            child: FractionallySizedBox(
              widthFactor: progress,
              heightFactor: progress,
              child: _buildTransitionTargetWidget(targetClip),
            ),
          ),
        );
    }
  }
}

const List<String> _textFonts = [
  'Modern',
  'Modern Bold',
  'Classic',
  'Classic Light',
  'Signature',
  'Editor',
  'Poster',
  'Bubble'
];

const List<Color> _textColors = [
  Colors.white,
  Colors.black,
  Colors.red,
  Colors.orange,
  Colors.yellow,
  Colors.green,
  Colors.blue,
  Colors.purple,
  Colors.pink,
];

const List<String> _textAnimations = [
  'None',
  'Typewriter',
  'Pop',
  'Jump',
  'Step By Step',
  'Slide',
  'Fade',
  'Zoom',
];

const List<String> _textEffects = [
  'None',
  'Hard Shadow',
  'Block Offset',
  'Neon',
  'Halo',
  'Shimmer',
  'Digital',
  'Dreamy',
];

TextStyle _getTextStyle(String fontStyle, double size, Color color, {String effect = 'None'}) {
  final List<Shadow> shadows = _getTextShadows(effect, color);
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
    case 'Modern':
    case 'Roboto':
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

List<Shadow> _getTextShadows(String effect, Color textColor) {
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

TextSpan _buildRichTextSpan({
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

    TextStyle sliceStyle = _getTextStyle(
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

class StyledTextEditingController extends TextEditingController {
  List<StyledTextRange> styledRanges = [];
  TextStyle baseStyle = const TextStyle();
  String baseFontFamily = 'Modern';
  String globalEffect = 'None';

  StyledTextEditingController({String? text}) : super(text: text);

  @override
  TextSpan buildTextSpan({required BuildContext context, TextStyle? style, required bool withComposing}) {
    final TextStyle effectiveStyle = style ?? baseStyle;
    if (styledRanges.isEmpty) {
      return TextSpan(text: text, style: effectiveStyle);
    }
    return _buildRichTextSpan(
      text: text,
      baseStyle: effectiveStyle,
      styledRanges: styledRanges,
      baseFontFamily: baseFontFamily,
      globalEffect: globalEffect,
    );
  }  }

class LiveTextAnimationPreview extends StatefulWidget {
  final Widget child;
  final String animation;

  const LiveTextAnimationPreview({
    Key? key,
    required this.child,
    required this.animation,
  }) : super(key: key);

  @override
  State<LiveTextAnimationPreview> createState() => _LiveTextAnimationPreviewState();
}

class _LiveTextAnimationPreviewState extends State<LiveTextAnimationPreview> with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );
    _updateAnimation();
  }

  @override
  void didUpdateWidget(LiveTextAnimationPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animation != widget.animation) {
      _updateAnimation();
    }
  }

  void _updateAnimation() {
    _controller.stop();
    _controller.reset();
    final anim = widget.animation;
    if (anim == 'Pop') {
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
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final anim = widget.animation;
    if (anim == 'Pop') {
      final scaleAnim = Tween<double>(begin: 1.0, end: 1.15).animate(
        CurvedAnimation(parent: _controller, curve: Curves.easeInOutBack),
      );
      return ScaleTransition(scale: scaleAnim, child: widget.child);
    }
    if (anim == 'Jump') {
      final offsetAnim = Tween<Offset>(
        begin: Offset.zero,
        end: const Offset(0.0, -0.20),
      ).animate(
        CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
      );
      return SlideTransition(position: offsetAnim, child: widget.child);
    }
    if (anim == 'Fade') {
      final opacityAnim = Tween<double>(begin: 0.35, end: 1.0).animate(
        CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
      );
      return FadeTransition(opacity: opacityAnim, child: widget.child);
    }
    if (anim == 'Zoom') {
      final scaleAnim = Tween<double>(begin: 0.85, end: 1.20).animate(
        CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
      );
      return ScaleTransition(scale: scaleAnim, child: widget.child);
    }
    if (anim == 'Slide') {
      final offsetAnim = Tween<Offset>(
        begin: const Offset(-0.15, 0.0),
        end: const Offset(0.15, 0.0),
      ).animate(
        CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
      );
      return SlideTransition(position: offsetAnim, child: widget.child);
    }

    return widget.child;
  }
}

class AnimatedTextClip extends StatefulWidget {
  final String text;
  final String animation;
  final TextStyle style;
  final TextAlign textAlign;
  final List<StyledTextRange>? styledRanges;
  final String? globalEffect;

  const AnimatedTextClip({
    Key? key,
    required this.text,
    required this.animation,
    required this.style,
    required this.textAlign,
    this.styledRanges,
    this.globalEffect,
  }) : super(key: key);

  @override
  State<AnimatedTextClip> createState() => _AnimatedTextClipState();
}

class _AnimatedTextClipState extends State<AnimatedTextClip> with SingleTickerProviderStateMixin {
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
  void didUpdateWidget(AnimatedTextClip oldWidget) {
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
        text: _buildRichTextSpan(
          text: visibleText,
          baseStyle: widget.style,
          styledRanges: widget.styledRanges!,
          globalEffect: widget.globalEffect ?? 'None',
        ),
      );
    }
    return Text(
      visibleText,
      style: widget.style,
      textAlign: widget.textAlign,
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

class _InstagramSliderTrackPainter extends CustomPainter {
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

class _StickersBottomSheet extends StatefulWidget {
  final Map<String, List<String>> categories;
  final Function(String) onStickerSelected;

  const _StickersBottomSheet({
    Key? key,
    required this.categories,
    required this.onStickerSelected,
  }) : super(key: key);

  @override
  State<_StickersBottomSheet> createState() => _StickersBottomSheetState();
}

class _StickersBottomSheetState extends State<_StickersBottomSheet> {
  late String _activeCategory;

  @override
  void initState() {
    super.initState();
    _activeCategory = widget.categories.keys.first;
  }

  @override
  Widget build(BuildContext context) {
    final List<String> currentStickers = widget.categories[_activeCategory] ?? [];
    final bool isEmoji = _activeCategory == 'Emojis';

    return Container(
      height: MediaQuery.of(context).size.height * 0.65,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      decoration: const BoxDecoration(
        color: Color(0xFF1C1C1E),
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Drag handle indicator
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 14),
          const Center(
            child: Text(
              'Add Sticker',
              style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
            ),
          ),
          const SizedBox(height: 16),
          // Category selector tabs (Horizontal list)
          SizedBox(
            height: 38,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              itemCount: widget.categories.keys.length,
              itemBuilder: (context, index) {
                final catName = widget.categories.keys.elementAt(index);
                final bool isSelected = catName == _activeCategory;
                return GestureDetector(
                  onTap: () {
                    setState(() {
                      _activeCategory = catName;
                    });
                  },
                  child: Container(
                    margin: const EdgeInsets.only(right: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    decoration: BoxDecoration(
                      color: isSelected ? const Color(0xFF007AFF) : const Color(0xFF2C2C2E),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Text(
                      catName,
                      style: TextStyle(
                        color: isSelected ? Colors.white : Colors.white70,
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 16),
          // Stickers grid/list
          Expanded(
            child: GridView.builder(
              padding: const EdgeInsets.only(bottom: 24),
              physics: const BouncingScrollPhysics(),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: isEmoji ? 5 : 2,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: isEmoji ? 1.0 : 2.5,
              ),
              itemCount: currentStickers.length,
              itemBuilder: (context, index) {
                final sticker = currentStickers[index];
                return GestureDetector(
                  onTap: () => widget.onStickerSelected(sticker),
                  child: Container(
                    decoration: isEmoji
                        ? null
                        : BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFFE9610B), Color(0xFFFF9E00)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.white, width: 1.5),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black26,
                                blurRadius: 4,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                    child: Center(
                      child: isEmoji
                          ? Text(
                              sticker,
                              style: const TextStyle(fontSize: 36),
                            )
                          : Padding(
                              padding: const EdgeInsets.all(6.0),
                              child: Text(
                                sticker.toUpperCase(),
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
