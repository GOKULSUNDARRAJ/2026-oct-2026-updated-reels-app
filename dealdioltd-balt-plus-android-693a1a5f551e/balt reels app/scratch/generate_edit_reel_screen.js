const fs = require('fs');
const path = require('path');

const targetPath = path.resolve('lib/edit_reel_screen.dart');

const code = `import 'dart:io';
import 'dart:convert';
import 'dart:async';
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

// Modular Part files
part 'edit_reel/parts/edit_reel_audio_part.dart';
part 'edit_reel/parts/edit_reel_dialogs_filters_part.dart';
part 'edit_reel/parts/edit_reel_export_part.dart';
part 'edit_reel/parts/edit_reel_text_editor_part.dart';
part 'edit_reel/parts/edit_reel_timeline_part.dart';

// Top-level constants, helper functions, and type aliases for parts
const double _pixelsPerSecond = 40.0;
typedef _VideoClipSnapshot = EditorVideoClipSnapshot;
typedef _AudioClipSnapshot = EditorAudioClipSnapshot;
typedef _TextClipSnapshot = EditorTextClipSnapshot;
typedef _EditorHistoryState = EditorHistoryState;
typedef _InstagramSliderTrackPainter = InstagramSliderTrackPainter;
typedef _VoiceoverProgressPainter = VoiceoverProgressPainter;
typedef _StickersBottomSheet = StickersBottomSheet;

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
  static const int _maxHistoryLength = 50;
  bool _isApplyingHistory = false;

  bool get _canUndo => _undoStack.isNotEmpty;
  bool get _canRedo => _redoStack.isNotEmpty;

  _EditorHistoryState _createHistorySnapshot() {
    return _EditorHistoryState(
      videoClips: _videoClips.map((c) => _VideoClipSnapshot.fromVideoClip(c)).toList(),
      audioClips: _audioClips.map((c) => _AudioClipSnapshot.fromAudioClip(c)).toList(),
      textClips: _textClips.map((c) => _TextClipSnapshot.fromTextClip(c)).toList(),
      selectedStickers: List<String>.from(_selectedStickers),
      stickerPositions: List<Offset>.from(_stickerPositions),
      stickerScales: List<double>.from(_stickerScales),
      stickerRotations: List<double>.from(_stickerRotations),
      isMuted: _isMuted,
      selectedFilterName: _selectedFilterName,
      activeColorFilter: _activeColorFilter,
      isFitMode: _isFitMode,
      videoScale: _videoScale,
      videoRotation: _videoRotation,
      videoOffset: _videoOffset,
      selectedVideoClipId: _selectedVideoClipId,
      selectedAudioClipId: _selectedAudioClipId,
      selectedTextClipId: _selectedTextClipId,
      playheadTime: _playheadTime,
    );
  }

  void _pushUndoState() {
    if (_isApplyingHistory) return;
    final snapshot = _createHistorySnapshot();
    _undoStack.add(snapshot);
    if (_undoStack.length > _maxHistoryLength) {
      _undoStack.removeAt(0);
    }
    _redoStack.clear();
    if (mounted) setState(() {});
  }

  Future<void> _restoreHistoryState(_EditorHistoryState snapshot) async {
    _isApplyingHistory = true;
    _pausePlayback();

    // 1. Restore Video Clips
    _videoClips.clear();
    for (final s in snapshot.videoClips) {
      _videoClips.add(s.toVideoClip());
    }

    // 2. Restore Audio Clips (re-use / configure AudioPlayer safely)
    final Set<String> targetAudioIds = snapshot.audioClips.map((a) => a.id).toSet();
    for (final existing in _audioClips) {
      if (!targetAudioIds.contains(existing.id)) {
        final p = existing.audioPlayer;
        p.stop().catchError((_) {}).then((_) => p.dispose().catchError((_) {}));
      }
    }

    final List<AudioClip> restoredAudioClips = [];
    for (final asnap in snapshot.audioClips) {
      AudioClip? match;
      for (final existing in _audioClips) {
        if (existing.id == asnap.id) {
          match = existing;
          break;
        }
      }

      final AudioPlayer player = match?.audioPlayer ?? AudioPlayer();
      if (match == null) {
        player.setAudioContext(AudioContext(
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
      }

      final restoredClip = AudioClip(
        id: asnap.id,
        audioName: asnap.audioName,
        artistName: asnap.artistName,
        imageUrl: asnap.imageUrl,
        audioUrl: asnap.audioUrl,
        localPath: asnap.localPath ?? match?.localPath,
        startTime: asnap.startTime,
        sourceDuration: asnap.sourceDuration,
        trimStart: asnap.trimStart,
        duration: asnap.duration,
        volume: asnap.volume,
        audioPlayer: player,
        isVoiceover: asnap.isVoiceover,
      );

      if (restoredClip.localPath == null || !File(restoredClip.localPath!).existsSync()) {
        _getOrCreateCachedAudio(restoredClip.audioUrl).then((p) {
          if (p != null && mounted) {
            setState(() => restoredClip.localPath = p);
          }
        }).catchError((_) {});
      }

      restoredAudioClips.add(restoredClip);
    }
    _audioClips.clear();
    _audioClips.addAll(restoredAudioClips);

    // 3. Restore Text Clips
    _textClips.clear();
    for (final ts in snapshot.textClips) {
      _textClips.add(ts.toTextClip());
    }

    // 4. Restore Stickers
    _selectedStickers.clear();
    _selectedStickers.addAll(snapshot.selectedStickers);
    _stickerPositions.clear();
    _stickerPositions.addAll(snapshot.stickerPositions);
    _stickerScales.clear();
    _stickerScales.addAll(snapshot.stickerScales);
    _stickerRotations.clear();
    _stickerRotations.addAll(snapshot.stickerRotations);

    // 5. Restore Global States
    _isMuted = snapshot.isMuted;
    _selectedFilterName = snapshot.selectedFilterName;
    _activeColorFilter = snapshot.activeColorFilter;
    _isFitMode = snapshot.isFitMode;
    _videoScale = snapshot.videoScale;
    _videoRotation = snapshot.videoRotation;
    _videoOffset = snapshot.videoOffset;
    _selectedVideoClipId = snapshot.selectedVideoClipId;
    _selectedAudioClipId = snapshot.selectedAudioClipId;
    _selectedTextClipId = snapshot.selectedTextClipId;
    _playheadTime = snapshot.playheadTime;
    if (_totalDuration > Duration.zero && _playheadTime > _totalDuration) {
      _playheadTime = _totalDuration;
    }
    _currentTime = _formatDuration(_playheadTime);
    _totalTime = _formatDuration(_totalDuration);

    if (_selectedVideoClipId != null && !_videoClips.any((c) => c.id == _selectedVideoClipId)) {
      _selectedVideoClipId = _videoClips.isNotEmpty ? _videoClips.first.id : null;
    }

    // 6. Reset Video Controller & Initialize Active Clip
    if (_videoController != null) {
      _videoController!.removeListener(_videoListener);
      _videoController!.pause();
      _videoController!.dispose();
      _videoController = null;
    }
    _preloadedVideoController?.dispose();
    _preloadedVideoController = null;
    _preloadedVideoClipId = null;
    _currentPlayingVideoClip = null;
    _isInitialized = true;
    _isVideoInitializing = false;

    // Generate thumbnails for any clips missing them
    for (final clip in _videoClips) {
      if (clip.isVideo && clip.thumbnailBytes == null && clip.mediaPath != null) {
        _generateThumbnail(clip.mediaPath!).then((bytes) {
          if (bytes != null && mounted) {
            setState(() => clip.thumbnailBytes = bytes);
          }
        });
      }
    }

    // 7. Find and initialize active clip at restored playhead
    final active = _getActiveClipAt(_playheadTime);
    final VideoClip? activeClip = active['clip'];
    if (activeClip != null) {
      _currentPlayingVideoClip = activeClip;
      _selectedVideoClipId = activeClip.id;
      _isFitMode = activeClip.isFitMode;
      _videoOffset = activeClip.offset;
      _videoScale = activeClip.scale;
      _videoRotation = activeClip.rotation;

      if (activeClip.isVideo) {
        await _playActiveVideoClip(forceInit: true);
      }
    }

    _seekTimeline(_playheadTime, syncScroll: true);
    _notifyRenderManager(immediate: true);

    if (mounted) {
      setState(() {
        _isApplyingHistory = false;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _syncTimelineScrollPosition();
      });
    }
  }

  void _performUndo() {
    if (_undoStack.isEmpty) return;
    final currentState = _createHistorySnapshot();
    _redoStack.add(currentState);
    final previousState = _undoStack.removeLast();
    _restoreHistoryState(previousState);
  }

  void _performRedo() {
    if (_redoStack.isEmpty) return;
    final currentState = _createHistorySnapshot();
    _undoStack.add(currentState);
    final nextState = _redoStack.removeLast();
    _restoreHistoryState(nextState);
  }

  void _preloadAudioClipSource(AudioClip clip) {
    if (clip.isSourceSet || clip.isPlayerLoading) return;
    final String url = clip.audioUrl;
    if (url.isEmpty) return;

    clip.isPlayerLoading = true;
    AudioCacheManager.instance.getCachedFilePath(url).then((cachedPath) {
      Source source;
      if (cachedPath != null && File(cachedPath).existsSync()) {
        source = DeviceFileSource(cachedPath);
        clip.localPath = cachedPath;
      } else if (url.startsWith('http')) {
        source = UrlSource(url);
      } else {
        source = DeviceFileSource(url);
      }

      clip.audioPlayer.setSource(source).then((_) {
        clip.isSourceSet = true;
        clip.isPlayerLoading = false;
        clip.audioPlayer.seek(clip.trimStart).catchError((_) {});
        clip.audioPlayer.setVolume(clip.volume * (_isAudioTrackMuted ? 0.0 : 1.0)).catchError((_) {});
      }).catchError((_) {
        clip.isPlayerLoading = false;
      });
    }).catchError((_) {
      clip.isPlayerLoading = false;
    });
  }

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
      if (!_isUserInteracting) {
        _pushUndoState();
      }
      setState(() {
        _isUserInteracting = true;
        _isDraggingOverlay = isOverlayDrag;
      });
    }
  }

  void _onInteractionEnd() {
    _hideControlsTimer?.cancel();
    _hideControlsTimer = Timer(const Duration(milliseconds: 1500), () {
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

  bool _isAdmin = false;

  Future<void> _checkAdminRole() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final email = (prefs.getString('userEmail') ?? '').trim().toLowerCase();
      final name = (prefs.getString('userName') ?? '').trim().toLowerCase();
      final role = (prefs.getString('userRole') ?? '').trim().toLowerCase();
      if (email == 'admin123@gmail.com' || email == 'admin123' || name == 'admin123' || role == 'admin' || email.startsWith('admin123@')) {
        if (mounted) {
          setState(() {
            _isAdmin = true;
          });
        }
      }
    } catch (_) {}
  }

  @override
  void initState() {
    super.initState();
    _checkAdminRole();
    _slideController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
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
          final bool isVid = c['isVideo'] ?? (path != null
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
            id: c['id'] ?? 'clip_\${DateTime.now().millisecondsSinceEpoch}',
            mediaPath: c['mediaPath'] ?? c['mockUrl'],
            mockUrl: c['mockUrl'] ?? c['mediaPath'],
            sourceDuration: Duration(milliseconds: (c['sourceDurationMs'] as num?)?.toInt() ?? 0),
            trimStart: Duration(milliseconds: (c['trimStartMs'] as num?)?.toInt() ?? 0),
            trimEnd: Duration(milliseconds: (c['trimEndMs'] as num?)?.toInt() ?? 0),
            speed: (c['speed'] as num?)?.toDouble() ?? 1.0,
            isFitMode: c['isFitMode'] ?? false,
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

          if (newClip.mediaPath != null && (newClip.mediaPath!.startsWith('http://') || newClip.mediaPath!.startsWith('https://'))) {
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
            if (clip.isVideo && clip.mediaPath != null && clip.thumbnailBytes == null && !clip.mediaPath!.startsWith('http')) {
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
              category: AVAudioSessionCategory.ambient,
              options: const {},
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
                if (mounted && path != null) {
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
      if (widget.initialFilterName != null && widget.initialFilterName != 'Normal' && widget.initialFilterName != 'No effect') {
        _selectedFilterName = widget.initialFilterName;
        _activeColorFilter = _getFilterByName(widget.initialFilterName);
      }

      if (widget.initialAudio != null) {
        final song = widget.initialAudio!;
        final double rawTrim = (song['trimStart'] != null) ? (song['trimStart'] as num).toDouble() : 0.0;
        final audioClip = AudioClip(
          id: 'audio_\${DateTime.now().millisecondsSinceEpoch}',
          audioName: song['audioName'] ?? song['title'] ?? song['name'] ?? 'Selected Audio',
          artistName: song['artistName'] ?? song['artist'] ?? 'Artist',
          imageUrl: song['imageUrl'] ?? song['image'],
          audioUrl: song['audioUrl'] ?? song['url'] ?? song['audio_url'] ?? 'https://www.soundhelix.com/examples/mp3/SoundHelix-Song-1.mp3',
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
            category: AVAudioSessionCategory.ambient,
            options: const {},
          ),
        )).catchError((_) {});

        _preloadAudioClipSource(audioClip);

        if (audioClip.audioUrl.isNotEmpty) {
          _getOrCreateCachedAudio(audioClip.audioUrl).then((path) {
            if (mounted && path != null) {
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

    if (!widget.isVideo) {
      if (widget.initialDraft == null) {
        final clip = VideoClip(
          id: 'clip_\${DateTime.now().millisecondsSinceEpoch}',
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
        fontSize: snap.fontSize,
        position: snap.position,
        rotation: snap.rotation,
        scale: snap.scale,
        hasBackground: snap.hasBackground,
        fontFamily: snap.fontFamily,
        alignment: TextAlign.values[(snap.alignment).clamp(0, TextAlign.values.length - 1)],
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
          fontSize: t.fontSize,
          position: t.position,
          rotation: t.rotation,
          scale: t.scale,
          hasBackground: t.hasBackground,
          fontFamily: t.fontFamily,
          alignment: t.alignment.index,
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
        projectId: 'reel_\${widget.mediaPath?.hashCode ?? DateTime.now().millisecondsSinceEpoch}',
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
      debugPrint('LOGCAT_DEBUG_FOR_EDIT: [EditReelScreen] Error notifying RenderManager: \$e');
    }
  }

  Future<String?> _getOrCreateCachedVideo(String url) async {
    if (url.isEmpty) return null;
    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      if (File(url).existsSync()) return url;
      return null;
    }
    try {
      final tempDir = await getTemporaryDirectory();
      final hash = url.hashCode.abs().toString();
      final ext = url.toLowerCase().contains('.jpg') || url.toLowerCase().contains('.jpeg')
          ? 'jpg'
          : (url.toLowerCase().contains('.png') ? 'png' : 'mp4');
      final cachedFile = File('\${tempDir.path}/cached_media_\$hash.\$ext');
      if (cachedFile.existsSync() && cachedFile.lengthSync() > 1000) {
        return cachedFile.path;
      }
      final response = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 30));
      if (response.statusCode == 200 && response.bodyBytes.isNotEmpty) {
        await cachedFile.writeAsBytes(response.bodyBytes);
        return cachedFile.path;
      }
    } catch (e) {
      debugPrint('Error caching media from URL: \$e');
    }
    return null;
  }

  VideoPlayerController? _createVideoController({String? mediaPath, String? mockUrl}) {
    final String? candidate = (mediaPath != null && mediaPath.isNotEmpty)
        ? mediaPath
        : (mockUrl != null && mockUrl.isNotEmpty ? mockUrl : null);

    if (candidate == null || candidate.isEmpty) return null;

    if (candidate.startsWith('http://') || candidate.startsWith('https://')) {
      return VideoPlayerController.networkUrl(Uri.parse(candidate));
    } else {
      final file = File(candidate);
      if (file.existsSync()) {
        return VideoPlayerController.file(file);
      } else if (mockUrl != null && (mockUrl.startsWith('http://') || mockUrl.startsWith('https://'))) {
        return VideoPlayerController.networkUrl(Uri.parse(mockUrl));
      } else {
        return VideoPlayerController.file(file);
      }
    }
  }

  Future<Uint8List?> _generateThumbnail(String videoPath) async {
    try {
      final tempDir = Directory.systemTemp.path;
      final outPath = '\$tempDir/thumb_\${DateTime.now().millisecondsSinceEpoch}.jpg';
      final cmd = '-y -i "\$videoPath" -ss 00:00:00 -vframes 1 -f image2 "\$outPath"';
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
      print('Error generating video thumbnail with FFmpeg: \$e');
    }
    return null;
  }

  Future<void> _initializeVideo() async {
    if (_isVideoInitializing) return;
    _isVideoInitializing = true;

    String? firstMediaPath = widget.mediaPath;
    String? firstMockUrl = widget.mockUrl;

    if (_videoClips.isNotEmpty) {
      firstMediaPath = _videoClips.first.mediaPath ?? firstMediaPath;
      firstMockUrl = _videoClips.first.mockUrl ?? firstMockUrl;
    }

    _videoController = _createVideoController(mediaPath: firstMediaPath, mockUrl: firstMockUrl);

    if (_videoController != null) {
      try {
        await _videoController!.initialize();
        _videoController!.setLooping(false);
        _videoController!.addListener(_videoListener);

        if (_videoClips.isEmpty) {
          final clip = VideoClip(
            id: 'clip_\${DateTime.now().millisecondsSinceEpoch}',
            mediaPath: firstMediaPath,
            mockUrl: firstMockUrl,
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

          if (clip.thumbnailBytes == null && clip.mediaPath != null && !clip.mediaPath!.startsWith('http')) {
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
          for (final clip in _videoClips) {
            if (clip.thumbnailBytes == null && clip.mediaPath != null) {
              if (clip.isVideo && !clip.mediaPath!.startsWith('http')) {
                _generateThumbnail(clip.mediaPath!).then((bytes) {
                  if (bytes != null && mounted) {
                    setState(() {
                      clip.thumbnailBytes = bytes;
                    });
                  }
                });
              } else if (File(clip.mediaPath!).existsSync()) {
                try {
                  clip.thumbnailBytes = File(clip.mediaPath!).readAsBytesSync();
                } catch (_) {}
              }
            }
          }
        }

        for (final ac in _audioClips) {
          if (ac.duration <= Duration.zero) {
            ac.duration = _totalDuration > Duration.zero ? _totalDuration : const Duration(seconds: 15);
          }
        }

        setState(() {
          _isInitialized = true;
          _totalTime = _formatDuration(_totalDuration);
          _clampAllTracksToReelDuration();
          _isPlaying = true;
        });
        await _videoController!.play();
        _syncAudioTracks();
        _notifyRenderManager(immediate: true);
      } catch (e) {
        print('Error initializing edit video: \$e');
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
      if (time >= accumulated && time < clipEnd) {
        return {'clip': clip, 'clipStart': accumulated};
      }
      accumulated = clipEnd;
    }
    return {'clip': _videoClips.last, 'clipStart': accumulated - _videoClips.last.timelineDuration};
  }

  void _clampAllTracksToReelDuration() {
    if (_totalDuration <= Duration.zero) return;
    for (final clip in _audioClips) {
      if (clip.startTime >= _totalDuration) {
        clip.startTime = Duration.zero;
      }
      final maxDur = _totalDuration - clip.startTime;
      if (clip.duration > maxDur && maxDur > Duration.zero) {
        clip.duration = maxDur;
      }
    }
    for (final clip in _textClips) {
      if (clip.startTime >= _totalDuration) {
        clip.startTime = Duration.zero;
      }
      final maxDur = _totalDuration - clip.startTime;
      if (clip.duration > maxDur && maxDur > Duration.zero) {
        clip.duration = maxDur;
      }
    }
  }

  void _videoListener() {
    if (_isDisposed || !_isPlaying || _videoController == null || !_videoController!.value.isInitialized || _isScrubbing || _isVideoInitializing || _isSeekingVideo) return;

    final active = _getActiveClipAt(_playheadTime);
    final VideoClip? clip = active['clip'];
    if (clip == null || !clip.isVideo) {
      if (_videoController!.value.isPlaying) {
        _videoController!.pause().catchError((_) {});
      }
      return;
    }

    final int currentSourceMs = _videoController!.value.position.inMilliseconds;
    final int trimEndMs = clip.trimEnd.inMilliseconds;

    if (currentSourceMs >= trimEndMs) {
      if (_videoClips.length == 1) {
        _videoController!.seekTo(clip.trimStart).catchError((_) {});
        _playheadTime = Duration.zero;
        _currentTime = _formatDuration(_playheadTime);
        _syncTimelineScrollPosition();
      }
    }

    if (_isPlaying && !_videoController!.value.isPlaying && currentSourceMs < trimEndMs - 100) {
      _videoController!.play().catchError((_) {});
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
    final double maxSec = _totalDuration.inMilliseconds / 1000.0;
    final double targetSec = (offset / _pixelsPerSecond).clamp(0.0, maxSec);
    final int targetMs = (targetSec * 1000.0).round();
    _seekTimeline(Duration(milliseconds: targetMs), syncScroll: false);
  }

  Future<void> _preloadNextVideoClip(VideoClip clip) async {
    if (_preloadedVideoClipId == clip.id || _isPreloadingNextVideo || _isDisposed) return;
    _isPreloadingNextVideo = true;
    _preloadedVideoClipId = clip.id;

    VideoPlayerController? controller = _createVideoController(mediaPath: clip.mediaPath, mockUrl: clip.mockUrl);

    if (controller != null) {
      try {
        await controller.initialize();
        await controller.seekTo(clip.trimStart);
        await controller.setVolume(clip.volume * (_isMuted ? 0.0 : 1.0));
        await controller.setPlaybackSpeed(clip.speed);
        await controller.pause();
        if (!_isDisposed && _preloadedVideoClipId == clip.id) {
          _preloadedVideoController = controller;
        } else {
          controller.dispose();
        }
      } catch (e) {
        debugPrint('[ClipTransition] Error preloading next video clip: \$e');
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
        _videoController!.pause().catchError((_) {});
      }
      return;
    }

    final String? currentDataSource = _videoController?.dataSource;
    final bool isSameSource = _videoController != null &&
        _videoController!.value.isInitialized &&
        ((clip.mediaPath != null && currentDataSource != null && (currentDataSource == clip.mediaPath || currentDataSource == 'file://\${clip.mediaPath}')) ||
         (clip.mockUrl != null && currentDataSource == clip.mockUrl));

    if (!isSameSource) {
      if (_preloadedVideoController != null && _preloadedVideoClipId == clip.id) {
        final preloaded = _preloadedVideoController!;
        if (_videoController != null) {
          _videoController!.removeListener(_videoListener);
          _videoController!.pause();
          _videoController!.dispose();
        }
        setState(() {
          _videoController = preloaded;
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
          if (clearTransition && _activeTransitionType != null) {
            _transitionProgress = 1.0;
            _isHoldingTransitionOverlay = true;
          }
        });
        _videoController!.addListener(_videoListener);
        if (_isPlaying && !_isDisposed) {
          _videoController!.play().catchError((_) {});
        }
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

      _videoController = _createVideoController(mediaPath: clip.mediaPath, mockUrl: clip.mockUrl);

      if (_videoController != null) {
        try {
          await _videoController!.initialize();
          _videoController!.setLooping(false);
          _videoController!.addListener(_videoListener);
          _videoController!.setVolume(clip.volume * (_isMuted ? 0.0 : 1.0));
          _videoController!.setPlaybackSpeed(clip.speed);

          final elapsedInClip = _playheadTime - clipStart;
          final targetSourceMs = clip.trimStart.inMilliseconds + (elapsedInClip.inMilliseconds * (clip.speed > 0 ? clip.speed : 1.0)).round();
          if (targetSourceMs > 0) {
            await _videoController!.seekTo(Duration(milliseconds: targetSourceMs.clamp(clip.trimStart.inMilliseconds, clip.trimEnd.inMilliseconds)));
          }

          if (mounted && !_isDisposed) {
            setState(() {
              _isFitMode = clip.isFitMode;
              _videoOffset = clip.offset;
              _videoScale = clip.scale;
              _videoRotation = clip.rotation;
              _isInitialized = true;
              _isVideoInitializing = false;
            });
          }

          if (_isPlaying && !_isDisposed) {
            await _videoController!.play();
          }
        } catch (e) {
          debugPrint('Error switching video clip: \$e');
        } finally {
          if (mounted && !_isDisposed) {
            setState(() {
              _isVideoInitializing = false;
              _isInitialized = true;
            });
          }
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
        _isInitialized = true;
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
            await _videoController!.seekTo(Duration(milliseconds: targetSourceMs.clamp(clip.trimStart.inMilliseconds, clip.trimEnd.inMilliseconds)));
          }
          if (_isPlaying && !_isDisposed) {
            await _videoController!.play();
          }
        } else {
          await _videoController!.seekTo(Duration(milliseconds: targetSourceMs.clamp(clip.trimStart.inMilliseconds, clip.trimEnd.inMilliseconds)));
        }
      } catch (e) {
        debugPrint('Error seeking during playActiveVideoClip: \$e');
      } finally {
        _isSeekingVideo = false;
      }
    }
  }

  void _seekTimeline(Duration targetTime, {bool syncScroll = true}) {
    setState(() {
      final int ms = targetTime.inMilliseconds.clamp(0, _totalDuration.inMilliseconds);
      _playheadTime = Duration(milliseconds: ms);
      _currentTime = _formatDuration(_playheadTime);
    });
    _logTextOverlayPreviewStatus(force: true);
    if (syncScroll) {
      _syncTimelineScrollPosition();
    }

    final active = _getActiveClipAt(_playheadTime);
    final VideoClip? clip = active['clip'];
    final Duration clipStart = active['clipStart'];

    if (clip != null) {
      final elapsedInClip = _playheadTime - clipStart;
      final targetSourceMs = clip.trimStart.inMilliseconds + (elapsedInClip.inMilliseconds * clip.speed).round();

      final String? currentDataSource = _videoController?.dataSource;
      final bool isSameSource = _videoController != null &&
          _videoController!.value.isInitialized &&
          ((clip.mediaPath != null && currentDataSource != null && (currentDataSource == clip.mediaPath || currentDataSource == 'file://\${clip.mediaPath}')) ||
           (clip.mockUrl != null && currentDataSource == clip.mockUrl));

      if (_selectedVideoClipId != clip.id) {
        setState(() {
          _selectedVideoClipId = clip.id;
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
          _videoController!.pause().catchError((_) {});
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
    return '\$minutes:\$seconds';
  }

  void _pausePlayback() {
    if (_isPlaying) {
      setState(() {
        _isPlaying = false;
      });
      _playbackTicker?.stop();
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

      if (activeIsVideo && clip != null && _videoController != null && _videoController!.value.isInitialized) {
        final currentPos = _videoController!.value.position;
        if (currentPos < clip.trimStart || currentPos >= clip.trimEnd) {
          _videoController!.seekTo(clip.trimStart).catchError((_) {});
        }
      }

      if (activeIsVideo) {
        _playActiveVideoClip(forceInit: true);
      }
      _startPlaybackTicker();
      _syncAudioTracks();
    }
    setState(() {});
  }

  void _startPlaybackTicker() {
    _playbackTicker?.stop();
    _playbackTicker?.dispose();
    _playbackTimer?.cancel();
    _lastTickerElapsed = Duration.zero;

    _playbackTicker = createTicker((elapsed) {
      if (_isDisposed || !_isPlaying) {
        _playbackTicker?.stop();
        return;
      }

      final Duration delta = _lastTickerElapsed == Duration.zero ? Duration.zero : (elapsed - _lastTickerElapsed);
      _lastTickerElapsed = elapsed;

      _playheadTime += delta;

      if (_playheadTime >= _totalDuration && _totalDuration > Duration.zero) {
        if (_isVoiceRecording) {
          _playheadTime = _totalDuration;
          _pausePlayback();
          return;
        } else {
          _playheadTime = Duration.zero;
          _currentTime = _formatDuration(_playheadTime);
          _syncTimelineScrollPosition();
          _playActiveVideoClip(clearTransition: true);
          _resetAudioTracksForLoop();
          _activeTransitionType = null;
          _transitionProgress = 0.0;
          return;
        }
      }

      final active = _getActiveClipAt(_playheadTime);
      final VideoClip? clip = active['clip'];
      final Duration clipStart = active['clipStart'];

      if (clip == null) return;

      if (clip.isVideo) {
        if (clip.id != _currentPlayingVideoClip?.id || _videoController == null) {
          _currentPlayingVideoClip = clip;
          _selectedVideoClipId = clip.id;
          _isFitMode = clip.isFitMode;
          _videoOffset = clip.offset;
          _videoScale = clip.scale;
          _videoRotation = clip.rotation;
          _playActiveVideoClip(clearTransition: true);
        } else if (_videoController != null && _videoController!.value.isInitialized && !_isVideoInitializing && !_isSeekingVideo) {
          if (_isPlaying && !_videoController!.value.isPlaying) {
            _videoController!.play().catchError((_) {});
          }

          final int currentSourceMs = _videoController!.value.position.inMilliseconds;
          final int trimEndMs = clip.trimEnd.inMilliseconds;

          if (currentSourceMs >= trimEndMs - 20) {
            final nextPlayhead = clipStart + clip.timelineDuration;
            if (nextPlayhead >= _totalDuration) {
              _playheadTime = Duration.zero;
              _currentTime = _formatDuration(_playheadTime);
              _syncTimelineScrollPosition();
              _playActiveVideoClip(clearTransition: true);
              _resetAudioTracksForLoop();
              _activeTransitionType = null;
              _transitionProgress = 0.0;
              return;
            } else {
              _playheadTime = nextPlayhead;
              _playActiveVideoClip(clearTransition: true);
              _syncAudioTracks();
              return;
            }
          }
        }
      } else {
        if (_videoController != null && _videoController!.value.isInitialized && _videoController!.value.isPlaying) {
          _videoController!.pause().catchError((_) {});
        }

        if (clip.id != _currentPlayingVideoClip?.id) {
          _currentPlayingVideoClip = clip;
          _selectedVideoClipId = clip.id;
          _isFitMode = clip.isFitMode;
          _videoOffset = clip.offset;
          _videoScale = clip.scale;
          _videoRotation = clip.rotation;
        }

        final nextActive = _getActiveClipAt(_playheadTime);
        final VideoClip? nextClipNow = nextActive['clip'];
        if (nextClipNow != null && nextClipNow.isVideo && nextClipNow.id != clip.id) {
          _playActiveVideoClip(clearTransition: true);
        }
      }

      final activeIndex = _videoClips.indexOf(clip);
      if (activeIndex != -1 && activeIndex < _videoClips.length - 1) {
        final nextClip = _videoClips[activeIndex + 1];
        final double elapsedInClipMs = (_playheadTime - clipStart).inMilliseconds.toDouble();
        final double msRemaining = clip.timelineDuration.inMilliseconds - elapsedInClipMs;

        if (nextClip.isVideo && msRemaining <= 1500 && msRemaining > 0) {
          _preloadNextVideoClip(nextClip);
        }

        if (nextClip.transition != null && nextClip.transition!.type != TransitionType.none) {
          final double transDurMs = nextClip.transition!.durationSec * 1000.0;
          if (msRemaining <= transDurMs && msRemaining > 0) {
            _activeTransitionType = nextClip.transition!.type;
            _transitionProgress = (1.0 - (msRemaining / transDurMs)).clamp(0.0, 1.0);
          } else if (msRemaining <= 0 && nextClip.isVideo) {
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

      _currentTime = _formatDuration(_playheadTime);
      _syncAudioTracks();
      _syncTimelineScrollPosition();
      _logTextOverlayPreviewStatus();
      setState(() {});
    });

    _playbackTicker!.start();
  }

  int _lastTextLogStep = -1;
  void _logTextOverlayPreviewStatus({bool force = false}) {
    if (_textClips.isEmpty) return;
    final int currentStep = (_playheadTime.inMilliseconds / 250).floor();
    if (force || currentStep != _lastTextLogStep) {
      _lastTextLogStep = currentStep;
      final double posSec = _playheadTime.inMilliseconds / 1000.0;
      for (int i = 0; i < _textClips.length; i++) {
        final textClip = _textClips[i];
        final double startSec = textClip.startTime.inMilliseconds / 1000.0;
        final double endSec = (textClip.startTime + textClip.duration).inMilliseconds / 1000.0;
        final bool isVisible = _playheadTime >= textClip.startTime && _playheadTime < (textClip.startTime + textClip.duration);
        final int lines = textClip.text.split('\\n').length;
        if (isVisible) {
          debugPrint('[TextOverlayPreview]\\nposition=\${posSec.toStringAsFixed(2)}s\\nid=\${textClip.id}\\nrange=\${startSec.toStringAsFixed(2)}s-\${endSec.toStringAsFixed(2)}s\\nvisible=true\\ntextLines=\$lines');
        } else {
          debugPrint('[TextOverlayPreview]\\nposition=\${posSec.toStringAsFixed(2)}s\\nid=\${textClip.id}\\nrange=\${startSec.toStringAsFixed(2)}s-\${endSec.toStringAsFixed(2)}s\\nvisible=false\\naction=HIDE');
        }
      }
    }
  }

  List<TextClip> getActiveTextClips(Duration position) {
    if (_textClips.isEmpty) return const [];
    final List<TextClip> active = [];
    for (final clip in _textClips) {
      if (position >= clip.startTime && position < (clip.startTime + clip.duration)) {
        active.add(clip);
      }
    }
    return active;
  }

  void _startPlaybackTimer() {
    _startPlaybackTicker();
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

  void _openTimelineMode() {
    if (_isTimelineMode) return;
    _slideController.animateTo(1.0, duration: const Duration(milliseconds: 260), curve: Curves.easeOutCubic).then((_) {
      if (mounted) {
        setState(() => _isTimelineMode = true);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _syncTimelineScrollPosition();
        });
      }
    });
  }

  void _closeTimelineMode() {
    if (!_isTimelineMode) return;
    _slideController.animateTo(0.0, duration: const Duration(milliseconds: 260), curve: Curves.easeOutCubic).then((_) {
      if (mounted) {
        setState(() {
          _isTimelineMode = false;
          _isVideoSelected = false;
          _selectedVideoClipId = null;
          _selectedAudioClipId = null;
          _selectedTextClipId = null;
        });
      }
    });
  }

  TextStyle _getTextStyle(String fontStyle, double size, Color color, {String effect = 'None'}) =>
      getTextStyle(fontStyle, size, color, effect: effect);

  @override
  void dispose() {
    _isDisposed = true;
    _musicSearchController.dispose();
    _slideController.dispose();
    _playbackTicker?.stop();
    _playbackTicker?.dispose();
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
    final active = _getActiveClipAt(_playheadTime);
    final VideoClip? currentClip = active['clip'] ?? _currentPlayingVideoClip;
    final bool isCurrentClipVideo = currentClip?.isVideo ?? widget.isVideo;

    if (isCurrentClipVideo) {
      if (_videoController != null && _videoController!.value.isInitialized) {
        final double ar = _videoController!.value.aspectRatio > 0 ? _videoController!.value.aspectRatio : (9 / 16);
        return FittedBox(
          fit: _isFitMode ? BoxFit.contain : BoxFit.contain,
          child: SizedBox(
            width: 1000,
            height: 1000 / ar,
            child: VideoPlayer(_videoController!),
          ),
        );
      } else if (_preloadedVideoController != null && _preloadedVideoController!.value.isInitialized) {
        final double ar = _preloadedVideoController!.value.aspectRatio > 0 ? _preloadedVideoController!.value.aspectRatio : (9 / 16);
        return FittedBox(
          fit: _isFitMode ? BoxFit.contain : BoxFit.contain,
          child: SizedBox(
            width: 1000,
            height: 1000 / ar,
            child: VideoPlayer(_preloadedVideoController!),
          ),
        );
      } else if (currentClip?.thumbnailBytes != null && currentClip!.thumbnailBytes!.isNotEmpty) {
        return Image.memory(
          currentClip.thumbnailBytes!,
          fit: _isFitMode ? BoxFit.contain : BoxFit.contain,
          width: double.infinity,
          height: double.infinity,
          errorBuilder: (_, err, __) => const Center(
            child: CircularProgressIndicator(valueColor: AlwaysStoppedAnimation<Color>(Colors.white38)),
          ),
        );
      } else if (_currentPlayingVideoClip?.thumbnailBytes != null && _currentPlayingVideoClip!.thumbnailBytes!.isNotEmpty) {
        return Image.memory(
          _currentPlayingVideoClip!.thumbnailBytes!,
          fit: _isFitMode ? BoxFit.contain : BoxFit.contain,
          width: double.infinity,
          height: double.infinity,
          errorBuilder: (_, err, __) => const Center(
            child: CircularProgressIndicator(valueColor: AlwaysStoppedAnimation<Color>(Colors.white38)),
          ),
        );
      } else {
        return const Center(
          child: CircularProgressIndicator(valueColor: AlwaysStoppedAnimation<Color>(Colors.white38)),
        );
      }
    } else {
      final String? imagePath = currentClip?.mediaPath ?? _currentPlayingVideoClip?.mediaPath ?? widget.mediaPath;
      final String? mockUrl = currentClip?.mockUrl ?? _currentPlayingVideoClip?.mockUrl ?? widget.mockUrl;

      if (imagePath != null && File(imagePath).existsSync()) {
        return Image.file(
          File(imagePath),
          fit: _isFitMode ? BoxFit.contain : BoxFit.contain,
          width: double.infinity,
          height: double.infinity,
          errorBuilder: (_, __, ___) => const Center(
            child: CircularProgressIndicator(valueColor: AlwaysStoppedAnimation<Color>(Colors.white38)),
          ),
        );
      } else if (mockUrl != null && mockUrl.isNotEmpty) {
        return Image.network(
          mockUrl,
          fit: _isFitMode ? BoxFit.contain : BoxFit.contain,
          width: double.infinity,
          height: double.infinity,
          errorBuilder: (_, __, ___) => const Center(
            child: CircularProgressIndicator(valueColor: AlwaysStoppedAnimation<Color>(Colors.white38)),
          ),
        );
      } else if (_currentPlayingVideoClip?.thumbnailBytes != null && _currentPlayingVideoClip!.thumbnailBytes!.isNotEmpty) {
        return Image.memory(
          _currentPlayingVideoClip!.thumbnailBytes!,
          fit: _isFitMode ? BoxFit.contain : BoxFit.contain,
          width: double.infinity,
          height: double.infinity,
          errorBuilder: (_, err, __) => const Center(
            child: CircularProgressIndicator(valueColor: AlwaysStoppedAnimation<Color>(Colors.white38)),
          ),
        );
      } else {
        return const Center(
          child: CircularProgressIndicator(valueColor: AlwaysStoppedAnimation<Color>(Colors.white38)),
        );
      }
    }
  }

  Widget _buildToolButton(IconData icon, String label, {Color color = Colors.white, VoidCallback? onTap}) {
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
            Icon(icon, color: color, size: 22),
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

  // ─────────────────────────────────────────────────────────────
  // Smooth Swipe-to-Open & Swipe-to-Close Gesture Handlers
  // ─────────────────────────────────────────────────────────────
  void _handleExternalVerticalDragStart(DragStartDetails details) {
    _slideDragStartValue = _slideController.value;
    _dragTotalDisplacement = 0.0;
  }

  void _handleExternalVerticalDragUpdate(DragUpdateDetails details) {
    const double dragThresholdDistance = 320.0;
    _dragTotalDisplacement += details.delta.dy;
    // Dragging UP (negative delta Y) pushes slideController towards 1.0 (open)
    final double newProgress = (_slideDragStartValue - (_dragTotalDisplacement / dragThresholdDistance)).clamp(0.0, 1.0);
    _slideController.value = newProgress;
  }

  void _handleExternalVerticalDragEnd(DragEndDetails details) {
    final double velocity = details.primaryVelocity ?? 0.0;
    // Upward fling: velocity < -400. Distance threshold: >= 35%
    if (velocity < -400.0 || _slideController.value >= 0.35) {
      _slideController.animateTo(1.0, duration: const Duration(milliseconds: 260), curve: Curves.easeOutCubic).then((_) {
        if (mounted) {
          setState(() {
            _isTimelineMode = true;
          });
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _syncTimelineScrollPosition();
          });
        }
      });
    } else {
      _slideController.animateTo(0.0, duration: const Duration(milliseconds: 260), curve: Curves.easeOutCubic).then((_) {
        if (mounted) {
          setState(() {
            _isTimelineMode = false;
            _isVideoSelected = false;
            _selectedVideoClipId = null;
            _selectedAudioClipId = null;
            _selectedTextClipId = null;
          });
        }
      });
    }
  }

  void _handleCloseDragUpdate(DragUpdateDetails details) {
    const double dragThresholdDistance = 320.0;
    _dragTotalDisplacement += details.delta.dy;
    // Dragging DOWN (positive delta Y) pulls slideController towards 0.0 (close)
    final double newProgress = (_slideDragStartValue - (_dragTotalDisplacement / dragThresholdDistance)).clamp(0.0, 1.0);
    _slideController.value = newProgress;
  }

  void _handleCloseDragEnd(DragEndDetails details) {
    final double velocity = details.primaryVelocity ?? 0.0;
    // Downward fling: velocity > 400. Distance threshold: <= 65%
    if (velocity > 400.0 || _slideController.value <= 0.65) {
      _slideController.animateTo(0.0, duration: const Duration(milliseconds: 260), curve: Curves.easeOutCubic).then((_) {
        if (mounted) {
          setState(() {
            _isTimelineMode = false;
            _isVideoSelected = false;
            _selectedVideoClipId = null;
            _selectedAudioClipId = null;
            _selectedTextClipId = null;
          });
        }
      });
    } else {
      _slideController.animateTo(1.0, duration: const Duration(milliseconds: 260), curve: Curves.easeOutCubic).then((_) {
        if (mounted) {
          setState(() {
            _isTimelineMode = true;
          });
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final double screenWidth = MediaQuery.of(context).size.width;
    final double screenHeight = MediaQuery.of(context).size.height;
    final double statusBarHeight = MediaQuery.of(context).padding.top;
    final double bottomPadding = MediaQuery.of(context).padding.bottom;
    final double safeAreaHeight = screenHeight - statusBarHeight - bottomPadding;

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
            // Video Preview with Smooth Continuous Swipe-to-Open Scaling & Translation
            Positioned.fill(
              child: AnimatedBuilder(
                animation: _slideController,
                builder: (context, child) {
                  final double animVal = _slideController.value;
                  final double currentScale = 1.0 - (animVal * 0.42); // 1.0 -> 0.58
                  final double currentBottomPadding = 90.0 * (1.0 - animVal);
                  final double currentTopPadding = statusBarHeight + 10.0 + (animVal * 10.0);

                  return Transform.scale(
                    scale: currentScale,
                    alignment: Alignment.topCenter,
                    child: Padding(
                      padding: EdgeInsets.only(
                        top: currentTopPadding,
                        bottom: currentBottomPadding,
                      ),
                      child: Align(
                        alignment: Alignment.topCenter,
                        child: child,
                      ),
                    ),
                  );
                },
                child: AspectRatio(
                  aspectRatio: 9 / 16,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onScaleStart: (details) {
                        _scaleStartFocalPoint = details.localFocalPoint;
                        _slideDragStartValue = _slideController.value;
                        _dragTotalDisplacement = 0.0;
                        if (details.pointerCount > 1) {
                          _onInteractionStart(isOverlayDrag: false);
                          _gestureStartOffset = _videoOffset;
                          _gestureBaseScale = _videoScale;
                          _gestureBaseRotation = _videoRotation;
                          _gestureStartFocalPoint = details.localFocalPoint;
                        }
                      },
                      onScaleUpdate: (details) {
                        if (details.pointerCount > 1) {
                          // Two-finger Pinch Zoom & Rotate
                          _onInteractionStart(isOverlayDrag: false);
                          setState(() {
                            final Offset translation = details.localFocalPoint - _gestureStartFocalPoint;
                            _videoOffset = _gestureStartOffset + translation;
                            final double maxOffsetLimitX = 250.0 * _videoScale;
                            final double maxOffsetLimitY = 400.0 * _videoScale;
                            _videoOffset = Offset(
                              _videoOffset.dx.clamp(-maxOffsetLimitX, maxOffsetLimitX),
                              _videoOffset.dy.clamp(-maxOffsetLimitY, maxOffsetLimitY),
                            );
                            _videoScale = (_gestureBaseScale * details.scale).clamp(0.5, 6.0);
                            _videoRotation = _gestureBaseRotation + details.rotation;
                            if (_currentPlayingVideoClip != null) {
                              _currentPlayingVideoClip!.offset = _videoOffset;
                              _currentPlayingVideoClip!.scale = _videoScale;
                              _currentPlayingVideoClip!.rotation = _videoRotation;
                            }
                          });
                        } else if (!_isDraggingOverlay && !_isTextEditingActive) {
                          // Single-finger Vertical Swipe-to-Open & Swipe-to-Close
                          const double dragThresholdDistance = 320.0;
                          _dragTotalDisplacement += details.focalPointDelta.dy;
                          final double newProgress = (_slideDragStartValue - (_dragTotalDisplacement / dragThresholdDistance)).clamp(0.0, 1.0);
                          _slideController.value = newProgress;
                        }
                      },
                      onScaleEnd: (details) {
                        if (details.pointerCount <= 1) {
                          _onInteractionEnd();
                          // If movement was minimal (< 10 px), treat as tap!
                          if (_dragTotalDisplacement.abs() < 10.0) {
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
                          } else {
                            // Evaluate swipe velocity and distance threshold
                            final double velocity = details.velocity.pixelsPerSecond.dy;
                            if (!_isTimelineMode) {
                              if (velocity < -400.0 || _slideController.value >= 0.35) {
                                _slideController.animateTo(1.0, duration: const Duration(milliseconds: 260), curve: Curves.easeOutCubic).then((_) {
                                  if (mounted) {
                                    setState(() => _isTimelineMode = true);
                                    WidgetsBinding.instance.addPostFrameCallback((_) {
                                      _syncTimelineScrollPosition();
                                    });
                                  }
                                });
                              } else {
                                _slideController.animateTo(0.0, duration: const Duration(milliseconds: 260), curve: Curves.easeOutCubic).then((_) {
                                  if (mounted) {
                                    setState(() {
                                      _isTimelineMode = false;
                                      _isVideoSelected = false;
                                    });
                                  }
                                });
                              }
                            } else {
                              if (velocity > 400.0 || _slideController.value <= 0.65) {
                                _slideController.animateTo(0.0, duration: const Duration(milliseconds: 260), curve: Curves.easeOutCubic).then((_) {
                                  if (mounted) {
                                    setState(() {
                                      _isTimelineMode = false;
                                      _isVideoSelected = false;
                                      _selectedVideoClipId = null;
                                      _selectedAudioClipId = null;
                                      _selectedTextClipId = null;
                                    });
                                  }
                                });
                              } else {
                                _slideController.animateTo(1.0, duration: const Duration(milliseconds: 260), curve: Curves.easeOutCubic).then((_) {
                                  if (mounted) {
                                    setState(() => _isTimelineMode = true);
                                  }
                                });
                              }
                            }
                          }
                        }
                      },
                      child: Stack(
                        key: _previewContainerKey,
                        fit: StackFit.expand,
                        children: [
                          Transform(
                            alignment: Alignment.center,
                            transform: Matrix4.identity()
                              ..translate(_videoOffset.dx, _videoOffset.dy)
                              ..scale(_videoScale)
                              ..rotateZ(_videoRotation),
                            child: _effectiveColorFilter != null
                                ? ColorFiltered(
                                    colorFilter: _effectiveColorFilter!,
                                    child: SizedBox.expand(child: _buildMediaContent()),
                                  )
                                : SizedBox.expand(child: _buildMediaContent()),
                          ),

                          if (_isTextEditingActive)
                            Positioned.fill(
                              child: Container(color: Colors.black.withOpacity(0.55)),
                            ),

                          if (_activeTransitionType != null && _transitionProgress > 0.0)
                            Positioned.fill(
                              child: IgnorePointer(
                                child: _buildTransitionOverlayWidget(_activeTransitionType!, _transitionProgress),
                              ),
                            ),

                          // Draggable Text Overlays
                          Positioned.fill(
                            child: LayoutBuilder(
                              builder: (context, constraints) {
                                final double parentWidth = constraints.maxWidth;
                                final double parentHeight = constraints.maxHeight;
                                return Stack(
                                  children: [
                                    for (final textClip in getActiveTextClips(_playheadTime))
                                      if (!_isTextEditingActive || _editingTextClip?.id != textClip.id)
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
                                                  border: Border.all(color: Colors.transparent, width: 1.5),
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

                          // Sticker overlays
                          for (int i = 0; i < _selectedStickers.length; i++)
                            Positioned(
                              left: _stickerPositions[i].dx,
                              top: _stickerPositions[i].dy,
                              child: GestureDetector(
                                onScaleStart: (details) {
                                  _onInteractionStart(isOverlayDrag: true);
                                  while (_stickerScales.length <= i) _stickerScales.add(1.0);
                                  while (_stickerRotations.length <= i) _stickerRotations.add(0.0);
                                  _gestureStartScale = _stickerScales[i];
                                  _gestureStartRotation = _stickerRotations[i];
                                },
                                onScaleUpdate: (details) {
                                  _onInteractionStart(isOverlayDrag: true);
                                  final RenderBox? renderBox = _previewContainerKey.currentContext?.findRenderObject() as RenderBox?;
                                  final double pW = renderBox?.size.width ?? 360.0;
                                  final double pH = renderBox?.size.height ?? 640.0;

                                  while (_stickerScales.length <= i) _stickerScales.add(1.0);
                                  while (_stickerRotations.length <= i) _stickerRotations.add(0.0);

                                  final bool hovering = _checkHoveringTrash(details.focalPoint);
                                  if (_isHoveringTrash != hovering) {
                                    setState(() {
                                      _isHoveringTrash = hovering;
                                    });
                                  }

                                  final double currentScale = (1.0 - (_slideController.value * 0.42)).clamp(0.1, 1.0);
                                  setState(() {
                                    double dx = _stickerPositions[i].dx + (details.focalPointDelta.dx / currentScale);
                                    double dy = _stickerPositions[i].dy + (details.focalPointDelta.dy / currentScale);
                                    _stickerPositions[i] = Offset(dx.clamp(0.0, pW - 40), dy.clamp(0.0, pH - 40));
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
                                    key: _clipKeys.putIfAbsent('sticker_\$i', () => GlobalKey()),
                                    child: _isEmojiSticker(_selectedStickers[i])
                                        ? Text(_selectedStickers[i], style: const TextStyle(fontSize: 48))
                                        : _buildPhysicalSticker(_selectedStickers[i]),
                                  ),
                                ),
                              ),
                            ),

                          // Top Navigation Bar (Only visible in landing / closed preview mode, smoothly fades on swipe)
                          if (!_isTextEditingActive && !_isTimelineMode && _slideController.value < 0.99)
                            Positioned(
                              top: 12,
                              left: 16,
                              right: 16,
                              child: AnimatedOpacity(
                                duration: const Duration(milliseconds: 200),
                                opacity: _isUserInteracting ? 0.0 : (1.0 - _slideController.value * 2.5).clamp(0.0, 1.0),
                                child: IgnorePointer(
                                  ignoring: _isUserInteracting || _slideController.value > 0.05,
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
                                      child: const Icon(Icons.arrow_back_rounded, color: Colors.white, size: 24),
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
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      GestureDetector(
                                        onTap: _canUndo ? _performUndo : null,
                                        child: Container(
                                          width: 38,
                                          height: 38,
                                          decoration: BoxDecoration(
                                            color: _canUndo ? const Color(0xFF202126) : Colors.black26,
                                            shape: BoxShape.circle,
                                          ),
                                          child: Icon(Icons.undo_rounded, color: _canUndo ? Colors.white : Colors.white24, size: 18),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      GestureDetector(
                                        onTap: _canRedo ? _performRedo : null,
                                        child: Container(
                                          width: 38,
                                          height: 38,
                                          decoration: BoxDecoration(
                                            color: _canRedo ? const Color(0xFF202126) : Colors.black26,
                                            shape: BoxShape.circle,
                                          ),
                                          child: Icon(Icons.redo_rounded, color: _canRedo ? Colors.white : Colors.white24, size: 18),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),

                          // Landing Mode Quick Tool Row
                          if (!_isTextEditingActive && !_isTimelineMode)
                            Positioned(
                              bottom: 20,
                              left: 0,
                              right: 0,
                              child: AnimatedOpacity(
                                duration: const Duration(milliseconds: 250),
                                opacity: _isUserInteracting ? 0.0 : (1.0 - _slideController.value * 2.0).clamp(0.0, 1.0),
                                child: IgnorePointer(
                                  ignoring: _isUserInteracting || _slideController.value > 0.1,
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
                                                _pushUndoState();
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

            // Instagram Trash Bin Overlay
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

            // Landing Mode Bottom Bar ("Edit video" & "Next") - supports dragging up to pull open timeline!
            if (!_isMusicOpen && !_isTextEditingActive)
              Positioned(
                bottom: 20,
                left: 16,
                right: 16,
                child: SafeArea(
                  child: AnimatedBuilder(
                    animation: _slideController,
                    builder: (context, child) {
                      final double animVal = _slideController.value;
                      final double opacity = (1.0 - animVal * 2.2).clamp(0.0, 1.0);
                      return Transform.translate(
                        offset: Offset(0, animVal * 50.0),
                        child: Opacity(
                          opacity: _isUserInteracting ? 0.0 : opacity,
                          child: IgnorePointer(
                            ignoring: _isUserInteracting || animVal > 0.1,
                            child: child,
                          ),
                        ),
                      );
                    },
                    child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onVerticalDragStart: _handleExternalVerticalDragStart,
                      onVerticalDragUpdate: _handleExternalVerticalDragUpdate,
                      onVerticalDragEnd: _handleExternalVerticalDragEnd,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          GestureDetector(
                            onTap: () {
                              _slideController.forward().then((_) {
                                if (mounted) {
                                  setState(() => _isTimelineMode = true);
                                  WidgetsBinding.instance.addPostFrameCallback((_) {
                                    _syncTimelineScrollPosition();
                                  });
                                }
                              });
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

            // Timeline Mode Top Header (Down Arrow & Next Arrow) - Fades in smoothly as swipe progresses
            if (!_isMusicOpen && !_isTextEditingActive)
              Positioned(
                top: MediaQuery.of(context).padding.top + 10,
                left: 16,
                right: 16,
                child: AnimatedBuilder(
                  animation: _slideController,
                  builder: (context, child) {
                    final double animVal = _slideController.value;
                    final double opacity = (animVal > 0.4 ? (animVal - 0.4) / 0.6 : 0.0).clamp(0.0, 1.0);
                    return Opacity(
                      opacity: opacity,
                      child: IgnorePointer(
                        ignoring: animVal < 0.9,
                        child: child,
                      ),
                    );
                  },
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      GestureDetector(
                        onTap: () {
                          _slideController.reverse().then((_) {
                            if (mounted) setState(() => _isTimelineMode = false);
                          });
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
              ),

            // Timeline Container - Slides up smoothly from bottom following finger drag continuously!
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
                  : AnimatedBuilder(
                      animation: _slideController,
                      builder: (context, child) {
                        final double animVal = _slideController.value;
                        final double panelHeight = screenHeight - (statusBarHeight + 20.0 + (safeAreaHeight - 100.0) * 0.58);
                        final double translateY = (1.0 - animVal) * panelHeight;

                        return Transform.translate(
                          offset: Offset(0, translateY),
                          child: Opacity(
                            opacity: animVal.clamp(0.0, 1.0),
                            child: IgnorePointer(
                              ignoring: animVal < 0.1,
                              child: child,
                            ),
                          ),
                        );
                      },
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final double timelineHeight = constraints.maxHeight;
                          final double startPadding = (MediaQuery.of(context).size.width - 50) / 2;
                          return SizedBox(
                            height: timelineHeight,
                            child: Column(
                              mainAxisSize: MainAxisSize.max,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Timeline Header Bar (Play/Pause, Counter, Undo/Redo) - swipe down to close!
                                GestureDetector(
                                  behavior: HitTestBehavior.translucent,
                                  onVerticalDragStart: _handleExternalVerticalDragStart,
                                  onVerticalDragUpdate: _handleCloseDragUpdate,
                                  onVerticalDragEnd: _handleCloseDragEnd,
                                  child: Padding(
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
                                              '\${_formatDuration(_playheadTime)} / \${_formatDuration(_totalDuration)}',
                                              style: const TextStyle(color: Colors.white70, fontSize: 14, fontWeight: FontWeight.w500),
                                            ),
                                          ),
                                        ),
                                        GestureDetector(
                                          onTap: _canUndo ? _performUndo : null,
                                          child: Container(
                                            width: 40,
                                            height: 40,
                                            decoration: BoxDecoration(
                                              color: _canUndo ? const Color(0xFF202126) : const Color(0xFF16171B),
                                              shape: BoxShape.circle,
                                            ),
                                            child: Icon(Icons.undo_rounded, color: _canUndo ? Colors.white : Colors.white24, size: 20),
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        GestureDetector(
                                          onTap: _canRedo ? _performRedo : null,
                                          child: Container(
                                            width: 40,
                                            height: 40,
                                            decoration: BoxDecoration(
                                              color: _canRedo ? const Color(0xFF202126) : const Color(0xFF16171B),
                                              shape: BoxShape.circle,
                                            ),
                                            child: Icon(Icons.redo_rounded, color: _canRedo ? Colors.white : Colors.white24, size: 20),
                                          ),
                                        ),
                                      ],
                                    ),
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
                                                      _pushUndoState();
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
                                            child: LayoutBuilder(
                                              builder: (context, constraints) {
                                                final double viewportWidth = constraints.maxWidth;
                                                final double halfViewport = viewportWidth / 2;
                                                return Stack(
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
                                                        physics: _isDraggingTrimHandle
                                                            ? const NeverScrollableScrollPhysics()
                                                            : const ClampingScrollPhysics(),
                                                        padding: EdgeInsets.only(
                                                          left: (halfViewport - 18.0).clamp(0.0, double.infinity),
                                                          right: halfViewport,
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
                                                      left: halfViewport - 1.0,
                                                      top: 0,
                                                      bottom: 0,
                                                      child: Container(width: 2, color: Colors.white),
                                                    ),
                                                  ],
                                                );
                                              },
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
            _slideController.reverse().then((_) {
              if (mounted) {
                setState(() {
                  _isTimelineMode = false;
                  _isVideoSelected = false;
                });
              }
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
}
`;

fs.writeFileSync(targetPath, code, 'utf8');
console.log('Successfully wrote updated edit_reel_screen.dart!');
