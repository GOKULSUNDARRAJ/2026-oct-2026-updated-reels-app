import 'dart:io';
import 'dart:convert';
import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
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
import 'package:shared_preferences/shared_preferences.dart';
import 'publish_reel_screen.dart';
import 'ai_chat_editor_screen.dart';
import 'ai_generation_screen.dart';
import 'audio_cache_manager.dart';
import 'music_picker_bottom_sheet.dart';
import 'waveform_selector.dart';
import 'crop_perf_logger.dart';
import 'services/render_manager.dart';
import 'services/render_cache.dart';
import 'services/render_job.dart';
import 'services/template_service.dart';

// Modular Exports for other screens in app
export 'edit_reel/models/edit_reel_models.dart';
export 'edit_reel/painters/edit_reel_painters.dart';
export 'edit_reel/helpers/text_style_helpers.dart';
export 'edit_reel/widgets/stickers_bottom_sheet.dart';
export 'edit_reel/widgets/animated_text_clip.dart';

// Internal imports
import 'edit_reel/models/edit_reel_models.dart';
import 'edit_reel/painters/edit_reel_painters.dart';
import 'edit_reel/helpers/text_style_helpers.dart';
import 'edit_reel/widgets/stickers_bottom_sheet.dart';
import 'edit_reel/widgets/animated_text_clip.dart';

// Modular Part files (Cleanly separated file-by-file)
part 'edit_reel/parts/edit_reel_audio_part.dart';
part 'edit_reel/parts/edit_reel_dialogs_filters_part.dart';
part 'edit_reel/parts/edit_reel_export_part.dart';
part 'edit_reel/parts/edit_reel_history_part.dart';
part 'edit_reel/parts/edit_reel_playback_part.dart';
part 'edit_reel/parts/edit_reel_render_hooks_part.dart';
part 'edit_reel/parts/edit_reel_text_editor_part.dart';
part 'edit_reel/parts/edit_reel_timeline_part.dart';
part 'edit_reel/parts/edit_reel_transitions_part.dart';
part 'edit_reel/parts/edit_reel_ui_part.dart';

// Top-level constants, helper functions, and type aliases for parts
const double _pixelsPerSecond = 40.0;
typedef _VideoClipSnapshot = EditorVideoClipSnapshot;
typedef _AudioClipSnapshot = EditorAudioClipSnapshot;
typedef _TextClipSnapshot = EditorTextClipSnapshot;
typedef _EditorHistoryState = EditorHistoryState;

const List<String> _textAnimations = textAnimationsList;
const List<String> _textEffects = textEffectsList;
TextStyle _getTextStyle(String fontStyle, double size, Color color, {String effect = 'None'}) =>
    getTextStyle(fontStyle, size, color, effect: effect);
TextSpan _buildRichTextSpan({
  required String text,
  required TextStyle baseStyle,
  required List<StyledTextRange> styledRanges,
  String baseFontFamily = 'Modern',
  String globalEffect = 'None',
}) =>
    buildRichTextSpan(
      text: text,
      baseStyle: baseStyle,
      styledRanges: styledRanges,
      baseFontFamily: baseFontFamily,
      globalEffect: globalEffect,
    );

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
  late AnimationController _musicPickerController;
  late Animation<double> _musicCurveAnimation;
  late AnimationController _musicExpansionController;
  late Animation<double> _musicExpansionAnimation;
  late AnimationController _transitionSplitController;
  bool _isVideoSelected = false;
  bool _isSeeking = false;
  bool _isDraggingTrimHandle = false;
  DateTime? _lastTrimSeekTime;

  // Swipe-to-Open & Swipe-to-Close gesture tracking
  double _slideDragStartValue = 0.0;
  double _dragTotalDisplacement = 0.0;
  Offset _scaleStartFocalPoint = Offset.zero;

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
  String _activeTextPanel = 'keyboard';
  TextAlign _selectedTextAlign = TextAlign.center;
  String _selectedTextEffect = 'None';
  String _selectedTextAnimation = 'None';
  final FocusNode _textFocusNode = FocusNode();
  double _gestureStartScale = 1.0;
  double _gestureStartRotation = 0.0;
  bool _wasInTimelineModeBeforeEditing = false;
  final TextEditingController _musicSearchController = TextEditingController();

  // Video Export progress
  bool _isExportingVideo = false;
  double _exportProgress = 0.0;

  DateTime _lastSeekTime = DateTime.fromMillisecondsSinceEpoch(0);
  String _currentTime = '0:00';
  String _totalTime = '0:00';
  double _transitionProgress = 0.0;
  TransitionType? _activeTransitionType;
  bool _isTransitionPanelOpen = false;
  int _activeTransitionClipIndex = -1;
  TransitionType _currentSelectedTransitionType = TransitionType.warp;
  double _currentSelectedTransitionDuration = 0.5;
  TransitionInfo? _initialTransitionBeforeEdit;
  Timer? _transitionPreviewLoopTimer;
  final ScrollController _transitionCarouselScrollController = ScrollController();
  PageController? _transitionPageController;
  int _transitionActivePageIndex = 0;
  Timer? _transitionSmoothTimer;
  Timer? _playbackTimer;
  Ticker? _playbackTicker;
  Duration _lastTickerElapsed = Duration.zero;

  // Multi-Track Collections & Selection State
  final List<VideoClip> _videoClips = [];
  final List<AudioClip> _audioClips = [];
  final List<TextClip> _textClips = [];

  String? _selectedVideoClipId;
  String? _selectedAudioClipId;
  String? _selectedTextClipId;

  Duration _playheadTime = Duration.zero;

  // Undo & Redo History Management
  final List<_EditorHistoryState> _undoStack = [];
  final List<_EditorHistoryState> _redoStack = [];
  final int _maxHistoryLength = 50;
  bool _isApplyingHistory = false;

  bool get _canUndo => _undoStack.isNotEmpty;
  bool get _canRedo => _redoStack.isNotEmpty;

  // Interaction & Drag to Delete controls
  bool _isUserInteracting = false;
  bool _isDraggingOverlay = false;
  bool _isHoveringTrash = false;
  Timer? _hideControlsTimer;

  // Text overlay dragging & logging state
  Offset _dragInitialPosition = Offset.zero;
  double _dragInitialScale = 1.0;
  double _dragInitialRotation = 0.0;
  Offset _dragInitialFocalPoint = Offset.zero;
  int _lastTextLogStep = -1;

  // Cached path map for downloads
  final Map<String, String> _cachedAudioPaths = {};
  bool _isAudioDownloading = false;

  String? _selectedFilterName;
  ColorFilter? _activeColorFilter;

  // Horizontal swipe-to-filter gesture & overlay state
  bool _isHorizontalSwipeGesture = false;
  bool _isVerticalDragGesture = false;
  double _horizontalSwipeDistance = 0.0;
  bool _hasSwitchedFilterInCurrentSwipe = false;
  bool _showSwipeFilterIndicator = false;
  Timer? _swipeFilterIndicatorTimer;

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
        0.0, 0.0, 0.0, 1.0, 0.0,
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

  bool _isAudioTrimmerOpen = false;
  String? _selectedAudioArtist;
  String? _selectedAudioImageUrl;
  String? _selectedAudioUrl;
  String? _loadedCatalogAudioUrl;
  double _audioTrimStart = 0.0;
  bool _isMiniPlayerPlaying = false;
  Duration _audioDuration = Duration.zero;
  Duration _audioCurrentPosition = Duration.zero;
  final ValueNotifier<Duration> _audioPositionNotifier = ValueNotifier<Duration>(Duration.zero);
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

  late ScrollController _timelineScrollController;
  late ScrollController _trimScrollController;
  bool _isScrubbing = false;
  bool _isProgrammaticScroll = false;
  AudioPlayer? _catalogPlayer;
  bool _isSeekingCatalog = false;

  bool _isAdmin = false;

  @override
  void initState() {
    super.initState();
    _checkAdminRole();
    _slideController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
    );
    _musicPickerController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    _musicCurveAnimation = CurvedAnimation(
      parent: _musicPickerController,
      curve: Curves.fastOutSlowIn,
      reverseCurve: Curves.easeInCubic,
    );
    _musicExpansionController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 250),
    );
    _musicExpansionAnimation = CurvedAnimation(
      parent: _musicExpansionController,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    _transitionSplitController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 320),
    );
    _timelineScrollController = ScrollController(initialScrollOffset: 0.0)..addListener(_onTimelineScroll);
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
    AudioPlayer.global.setAudioContext(AudioContext(
      android: const AudioContextAndroid(
        contentType: AndroidContentType.music,
        usageType: AndroidUsageType.media,
        audioFocus: AndroidAudioFocus.none,
      ),
      iOS: AudioContextIOS(
        category: AVAudioSessionCategory.playback,
        options: const {AVAudioSessionOptions.mixWithOthers},
      ),
    )).catchError((_) {});
    _setupCatalogPlayerListeners(_catalogPlayer!);

    if (widget.initialDraft != null) {
      final draft = widget.initialDraft!;
      _selectedFilterName = draft['selectedFilterName'];
      _activeColorFilter = _getFilterByName(_selectedFilterName);
      _isMuted = draft['isMuted'] ?? false;

      // Load Video Clips
      if (draft['videoClips'] != null) {
        for (final c in draft['videoClips']) {
          final String? path = c['mediaPath'] ?? c['mockUrl'] ?? c['mediaUrl'];
          final bool isVid = c['isVideo'] ??
              (path != null
                  ? !(path.toLowerCase().endsWith('.png') ||
                      path.toLowerCase().endsWith('.jpg') ||
                      path.toLowerCase().endsWith('.jpeg') ||
                      path.toLowerCase().endsWith('.webp'))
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

          final newClip = VideoClip(
            id: c['id'] ?? 'clip_${DateTime.now().millisecondsSinceEpoch}',
            mediaPath: c['mediaPath'] ?? c['mockUrl'],
            mockUrl: c['mockUrl'] ?? c['mediaPath'],
            sourceDuration: Duration(milliseconds: (c['sourceDurationMs'] as num?)?.toInt() ?? 0),
            trimStart: Duration(milliseconds: (c['trimStartMs'] as num?)?.toInt() ?? 0),
            trimEnd: Duration(milliseconds: (c['trimEndMs'] as num?)?.toInt() ?? 0),
            speed: (c['speed'] as num?)?.toDouble() ?? 1.0,
            isFitMode: c['isFitMode'] ?? true,
            volume: (c['volume'] as num?)?.toDouble() ?? 1.0,
            scale: (c['scale'] as num?)?.toDouble() ?? 1.0,
            rotation: (c['rotation'] as num?)?.toDouble() ?? 0.0,
            offset: (c['offsetX'] != null && c['offsetY'] != null)
                ? Offset((c['offsetX'] as num).toDouble(), (c['offsetY'] as num).toDouble())
                : Offset.zero,
            filterName: c['filterName'],
            colorFilter: _getFilterByName(c['filterName']),
            isVideo: isVid,
            transition: trans,
          );

          if (!isVid && newClip.mediaPath != null && File(newClip.mediaPath!).existsSync()) {
            try {
              newClip.thumbnailBytes = File(newClip.mediaPath!).readAsBytesSync();
            } catch (_) {}
          }

          if (newClip.mediaPath != null &&
              (newClip.mediaPath!.startsWith('http://') || newClip.mediaPath!.startsWith('https://'))) {
            _getOrCreateCachedVideo(newClip.mediaPath!).then((cachedPath) {
              if (cachedPath != null && mounted) {
                newClip.mediaPath = cachedPath;
                if (!isVid) {
                  try {
                    newClip.thumbnailBytes = File(cachedPath).readAsBytesSync();
                    setState(() {});
                  } catch (_) {}
                } else if (newClip.thumbnailBytes == null) {
                  _generateThumbnail(cachedPath).then((bytes) {
                    if (bytes != null && mounted) {
                      setState(() {
                        newClip.thumbnailBytes = bytes;
                      });
                    }
                  });
                }
              }
            });
          }

          _videoClips.add(newClip);
        }

        if (_videoClips.isNotEmpty) {
          _selectedVideoClipId = _videoClips.first.id;
          _currentPlayingVideoClip = _videoClips.first;
          for (final clip in _videoClips) {
            if (clip.isVideo &&
                clip.mediaPath != null &&
                clip.thumbnailBytes == null &&
                !clip.mediaPath!.startsWith('http')) {
              _generateThumbnail(clip.mediaPath!).then((bytes) {
                if (bytes != null && mounted) {
                  setState(() {
                    clip.thumbnailBytes = bytes;
                  });
                }
              });
            }
          }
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
              category: AVAudioSessionCategory.playback,
              options: const {AVAudioSessionOptions.mixWithOthers},
            ),
          )).catchError((_) {});

          _audioClips.add(ac);
          if (_selectedAudioClipId == null) {
            _selectedAudioClipId = ac.id;
            _selectedAudioName = ac.audioName;
          }

          _preloadAudioClipSource(ac);
          if (!ac.isVoiceover && ac.audioUrl.isNotEmpty) {
            final localFile = ac.localPath != null ? File(ac.localPath!) : null;
            if (localFile == null || !localFile.existsSync()) {
              _getOrCreateCachedAudio(ac.audioUrl).then((path) {
                if (mounted && path.isNotEmpty) {
                  ac.localPath = path;
                }
              }).catchError((_) {});
            }
          }
        }
      }

      // Load Text Clips
      if (draft['textClips'] != null) {
        for (final c in draft['textClips']) {
          List<StyledTextRange>? loadedRanges;
          if (c['styledRanges'] is List) {
            loadedRanges = (c['styledRanges'] as List).map((r) {
              final int start = (r['start'] as num?)?.toInt() ?? 0;
              final int end = (r['end'] as num?)?.toInt() ?? 0;
              final int? colorVal = (r['color'] as num?)?.toInt() ?? (r['colorValue'] as num?)?.toInt();
              return StyledTextRange(
                start: start,
                end: end,
                color: colorVal != null ? Color(colorVal) : null,
                fontFamily: r['fontFamily']?.toString(),
                fontSize: (r['fontSize'] as num?)?.toDouble(),
                hasBackground: r['hasBackground'] == true,
              );
            }).toList();
          }
          _textClips.add(TextClip(
            id: c['id'],
            text: c['text'] ?? '',
            startTime: Duration(milliseconds: c['startTimeMs'] ?? 0),
            duration: Duration(milliseconds: c['durationMs'] ?? 0),
            color: Color(c['colorValue'] ?? c['color'] ?? 0xFFFFFFFF),
            fontSize: (c['fontSize'] as num?)?.toDouble() ?? 28.0,
            fontFamily: c['fontFamily'] ?? 'Roboto',
            position: Offset(c['positionX'] ?? c['positionDx'] ?? 0.33, c['positionY'] ?? c['positionDy'] ?? 0.47),
            alignment: TextAlign.values[c['alignmentIndex'] ?? c['alignment'] ?? 2],
            hasBackground: c['hasBackground'] ?? false,
            effect: c['effect'] ?? 'None',
            animation: c['animation'] ?? 'None',
            rotation: (c['rotation'] as num?)?.toDouble() ?? 0.0,
            scale: (c['scale'] as num?)?.toDouble() ?? 1.0,
            styledRanges: loadedRanges,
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
      if (widget.initialFilterName != 'Normal' &&
          widget.initialFilterName != 'No effect') {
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
          audioUrl: song['audioUrl'] ??
              song['url'] ??
              song['audio_url'] ??
              'https://www.soundhelix.com/examples/mp3/SoundHelix-Song-1.mp3',
          startTime: Duration.zero,
          sourceDuration: const Duration(seconds: 180),
          trimStart: Duration(milliseconds: (rawTrim * 1000).round()),
          duration: _totalDuration > Duration.zero ? _totalDuration : const Duration(seconds: 15),
          audioPlayer: AudioPlayer(),
        );

        audioClip.audioPlayer.setAudioContext(AudioContext(
          android: const AudioContextAndroid(
            contentType: AndroidContentType.music,
            usageType: AndroidUsageType.media,
            audioFocus: AndroidAudioFocus.none,
          ),
          iOS: AudioContextIOS(
            category: AVAudioSessionCategory.playback,
            options: const {AVAudioSessionOptions.mixWithOthers},
          ),
        )).catchError((_) {});

        _preloadAudioClipSource(audioClip);

        if (audioClip.audioUrl.isNotEmpty) {
          _getOrCreateCachedAudio(audioClip.audioUrl).then((path) {
            if (mounted && path.isNotEmpty) {
              audioClip.localPath = path;
            }
          }).catchError((_) {});
        }

        _audioClips.add(audioClip);
        _selectedAudioClipId = audioClip.id;
        _selectedAudioName = audioClip.audioName;
        _selectedAudioArtist = audioClip.artistName;
        _selectedAudioUrl = audioClip.audioUrl;
      }
    }

    if (!widget.isVideo && widget.initialDraft == null) {
      final clip = VideoClip(
        id: 'clip_${DateTime.now().millisecondsSinceEpoch}',
        mediaPath: widget.mediaPath,
        mockUrl: widget.mockUrl,
        thumbnailBytes: widget.thumbnailBytes,
        sourceDuration: const Duration(seconds: 5),
        trimStart: Duration.zero,
        trimEnd: const Duration(seconds: 5),
        filterName: (widget.initialFilterName != 'Normal' && widget.initialFilterName != 'No effect')
            ? widget.initialFilterName
            : null,
        colorFilter: _getFilterByName(widget.initialFilterName),
        isVideo: false,
      );
      _videoClips.add(clip);
      _selectedVideoClipId = clip.id;
      _currentPlayingVideoClip = clip;
    }
    _initializeVideo();

    _setupRenderManagerHooks();
  }

  @override
  void dispose() {
    _isDisposed = true;
    _transitionPreviewLoopTimer?.cancel();
    _transitionCarouselScrollController.dispose();
    _transitionPageController?.dispose();
    _musicSearchController.dispose();
    _slideController.dispose();
    _musicPickerController.dispose();
    _musicExpansionController.dispose();
    _transitionSplitController.dispose();
    _playbackTicker?.stop();
    _playbackTicker?.dispose();
    _playbackTimer?.cancel();
    _transitionSmoothTimer?.cancel();
    _swipeFilterIndicatorTimer?.cancel();
    _timelineScrollController.dispose();
    _trimScrollController.dispose();
    _audioPositionNotifier.dispose();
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

  void _openMusicPickerSheet(BuildContext context) {
    FocusScope.of(context).unfocus();
    CropPerf.log('music_picker_animated_open_requested');
    _musicExpansionController.value = 0.0;
    _isMusicExpanded = false;
    setState(() {
      _isMusicOpen = true;
    });
    _musicPickerController.forward();
  }

  void _closeMusicPicker() {
    CropPerf.log('music_picker_animated_close_requested');
    _isMusicExpanded = false;
    _musicExpansionController.reverse();
    setState(() {
      _isMusicOpen = false;
      _isUserInteracting = false;
    });
    _musicPickerController.reverse();
  }

  void _expandMusicPicker() {
    if (!_isMusicExpanded) {
      setState(() {
        _isMusicExpanded = true;
      });
      _musicExpansionController.forward();
    }
  }

  void _collapseMusicPicker() {
    if (_isMusicExpanded) {
      setState(() {
        _isMusicExpanded = false;
      });
      _musicExpansionController.reverse();
    }
  }

  @override
  Widget build(BuildContext context) {
    final double screenHeight = MediaQuery.of(context).size.height;
    final double statusBarHeight = MediaQuery.of(context).padding.top;
    final double bottomPadding = MediaQuery.of(context).padding.bottom;
    final double safeAreaHeight = screenHeight - statusBarHeight - bottomPadding;

    final Widget childWidget = _isAudioTrimmerOpen
        ? _buildAudioTrimmerScreen()
        : Scaffold(
            backgroundColor: Colors.black,
            resizeToAvoidBottomInset: false,
            body: Stack(
              children: [
                _buildPreviewVideoArea(context, statusBarHeight, bottomPadding),
                if (_isDraggingOverlay) _buildTrashBinOverlay(),
                if (!_isTextEditingActive) ...[
                  _buildLandingBottomBar(),
                  _buildTimelineTopHeader(context),
                ],
                _buildTimelineSlidingPanel(context, statusBarHeight, safeAreaHeight),
                _buildMusicPickerTopHeader(context, statusBarHeight),
                _buildMusicPickerSlidingPanel(context),
              ],
            ),
          );

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, dynamic result) => _handleScreenPop(didPop),
      child: Stack(
        children: [
          childWidget,
          if (_isTextEditingActive) _buildTextEditingOverlay(),
          if (_isExportingVideo) _buildExportingOverlay(),
        ],
      ),
    );
  }
}
