import 'dart:io';
import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player/video_player.dart';
import 'package:image_picker/image_picker.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:http/http.dart' as http;
import 'edit_reel_screen.dart'; // Import VideoClip & TextClip
import 'package:photo_manager/photo_manager.dart';
import 'package:permission_handler/permission_handler.dart';

class AIChatEditorScreen extends StatefulWidget {
  final List<VideoClip> videoClips;
  final List<TextClip> textClips;
  final List<String> selectedStickers;
  final List<Offset> stickerPositions;
  final List<Duration> stickerStartTimes;
  final List<Duration> stickerDurations;
  final List<double> stickerScales;
  final String? initialAudioName;
  final String? initialAudioArtist;
  final String? initialAudioImageUrl;
  final String? initialAudioUrl;
  final double? initialAudioTrimStart;
  final double? initialAudioVideoStart;
  final double? initialAudioTrimDuration;
  final double? initialChatAudioDurationMs;

  const AIChatEditorScreen({
    Key? key,
    required this.videoClips,
    required this.textClips,
    required this.selectedStickers,
    required this.stickerPositions,
    required this.stickerStartTimes,
    required this.stickerDurations,
    required this.stickerScales,
    this.initialAudioName,
    this.initialAudioArtist,
    this.initialAudioImageUrl,
    this.initialAudioUrl,
    this.initialAudioTrimStart,
    this.initialAudioVideoStart,
    this.initialAudioTrimDuration,
    this.initialChatAudioDurationMs,
  }) : super(key: key);

  @override
  State<AIChatEditorScreen> createState() => _AIChatEditorScreenState();
}

class _AIChatEditorScreenState extends State<AIChatEditorScreen> {
  static const Map<String, Map<String, dynamic>> _filterDefinitions = {
    'delicious': {
      'name': 'AI Delicious 🍔',
      'matrix': <double>[1.25, 0.0, 0.0, 0.0, 10.0, 0.0, 1.15, 0.0, 0.0, 5.0, 0.0, 0.0, 0.90, 0.0, -10.0, 0.0, 0.0, 0.0, 1.0, 0.0]
    },
    'sunset': {
      'name': 'Warm Sunset 🌅',
      'matrix': <double>[1.2, 0.0, 0.0, 0.0, 15.0, 0.0, 1.0, 0.0, 0.0, 5.0, 0.0, 0.0, 0.8, 0.0, -10.0, 0.0, 0.0, 0.0, 1.0, 0.0]
    },
    'mint': {
      'name': 'Cool Mint 🌿',
      'matrix': <double>[0.9, 0.0, 0.0, 0.0, -5.0, 0.0, 1.2, 0.0, 0.0, 10.0, 0.0, 0.0, 1.2, 0.0, 10.0, 0.0, 0.0, 0.0, 1.0, 0.0]
    },
    'gold': {
      'name': 'Vibrant Gold ✨',
      'matrix': <double>[1.3, 0.0, 0.0, 0.0, 10.0, 0.0, 1.2, 0.0, 0.0, 10.0, 0.0, 0.0, 1.0, 0.0, -5.0, 0.0, 0.0, 0.0, 1.0, 0.0]
    },
    'noir': {
      'name': 'B&W Noir 🎬',
      'matrix': <double>[0.2126, 0.7152, 0.0722, 0.0, 0.0, 0.2126, 0.7152, 0.0722, 0.0, 0.0, 0.2126, 0.7152, 0.0722, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0]
    },
    'retro': {
      'name': 'Retro Film 🎞️',
      'matrix': <double>[1.10, 0.0, 0.0, 0.0, 8.0, 0.0, 1.05, 0.0, 0.0, 4.0, 0.0, 0.0, 0.90, 0.0, -2.0, 0.0, 0.0, 0.0, 1.0, 0.0]
    },
    'ocean': {
      'name': 'Ocean Wave 🌊',
      'matrix': <double>[0.80, 0.0, 0.0, 0.0, -10.0, 0.0, 1.00, 0.0, 0.0, 5.0, 0.0, 0.0, 1.30, 0.0, 20.0, 0.0, 0.0, 0.0, 1.0, 0.0]
    },
    'forest': {
      'name': 'Forest Glade 🌲',
      'matrix': <double>[0.85, 0.0, 0.0, 0.0, -5.0, 0.0, 1.25, 0.0, 0.0, 15.0, 0.0, 0.0, 0.90, 0.0, -5.0, 0.0, 0.0, 0.0, 1.0, 0.0]
    },
    'candy': {
      'name': 'Sweet Candy 🍭',
      'matrix': <double>[1.25, 0.0, 0.0, 0.0, 20.0, 0.0, 0.95, 0.0, 0.0, -5.0, 0.0, 0.0, 1.15, 0.0, 15.0, 0.0, 0.0, 0.0, 1.0, 0.0]
    },
    'cyber': {
      'name': 'Neon Cyber 🌆',
      'matrix': <double>[1.10, 0.0, 0.0, 0.0, 15.0, 0.0, 0.85, 0.0, 0.0, -10.0, 0.0, 0.0, 1.30, 0.0, 25.0, 0.0, 0.0, 0.0, 1.0, 0.0]
    },
    'sepia': {
      'name': 'Cozy Sepia 🍂',
      'matrix': <double>[0.393, 0.769, 0.189, 0.0, 0.0, 0.349, 0.686, 0.168, 0.0, 0.0, 0.272, 0.534, 0.131, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0]
    },
    'gray': {
      'name': 'Monochrome Gray 🌪️',
      'matrix': <double>[0.33, 0.33, 0.33, 0.0, 0.0, 0.33, 0.33, 0.33, 0.0, 0.0, 0.33, 0.33, 0.33, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0]
    },
    'breeze': {
      'name': 'Summer Breeze ☀️',
      'matrix': <double>[1.15, 0.0, 0.0, 0.0, 10.0, 0.0, 1.15, 0.0, 0.0, 10.0, 0.0, 0.0, 1.00, 0.0, 5.0, 0.0, 0.0, 0.0, 1.0, 0.0]
    },
    'cabin': {
      'name': 'Cozy Cabin 🪵',
      'matrix': <double>[1.10, 0.0, 0.0, 0.0, 5.0, 0.0, 0.95, 0.0, 0.0, -2.0, 0.0, 0.0, 0.80, 0.0, -15.0, 0.0, 0.0, 0.0, 1.0, 0.0]
    },
    'lavender': {
      'name': 'Lavender Field 🪻',
      'matrix': <double>[1.00, 0.0, 0.0, 0.0, 5.0, 0.0, 0.90, 0.0, 0.0, -5.0, 0.0, 0.0, 1.20, 0.0, 20.0, 0.0, 0.0, 0.0, 1.0, 0.0]
    },
    'rose': {
      'name': 'Rose Petal 🌹',
      'matrix': <double>[1.25, 0.0, 0.0, 0.0, 15.0, 0.0, 0.90, 0.0, 0.0, -5.0, 0.0, 0.0, 0.95, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0]
    },
    'citrus': {
      'name': 'Citrus Punch 🍋',
      'matrix': <double>[1.20, 0.0, 0.0, 0.0, 10.0, 0.0, 1.15, 0.0, 0.0, 8.0, 0.0, 0.0, 0.75, 0.0, -20.0, 0.0, 0.0, 0.0, 1.0, 0.0]
    },
    'emerald': {
      'name': 'Emerald City 💚',
      'matrix': <double>[0.85, 0.0, 0.0, 0.0, -10.0, 0.0, 1.30, 0.0, 0.0, 20.0, 0.0, 0.0, 0.95, 0.0, -5.0, 0.0, 0.0, 0.0, 1.0, 0.0]
    },
    'midnight': {
      'name': 'Midnight Blue 🌌',
      'matrix': <double>[0.75, 0.0, 0.0, 0.0, -15.0, 0.0, 0.80, 0.0, 0.0, -10.0, 0.0, 0.0, 1.25, 0.0, 15.0, 0.0, 0.0, 0.0, 1.0, 0.0]
    },
    'ice': {
      'name': 'Cold Ice ❄️',
      'matrix': <double>[0.80, 0.0, 0.0, 0.0, -10.0, 0.0, 1.10, 0.0, 0.0, 5.0, 0.0, 0.0, 1.35, 0.0, 25.0, 0.0, 0.0, 0.0, 1.0, 0.0]
    }
  };

    final ScrollController _timelineScrollController = ScrollController();
  static const double _pixelsPerSecond = 20.0;
  Duration _playheadTime = Duration.zero;
  String? _selectedVideoClipId;
  String? _selectedAudioClipId;
  String? _selectedTextClipId;
  bool _isScrubbing = false;
  bool _isProgrammaticScroll = false;

  late List<VideoClip> _clips;
  late List<TextClip> _texts;
  late List<String> _stickers;
  late List<Offset> _positions;
  late List<Duration> _stickerStartTimes;
  late List<Duration> _stickerDurations;
  late List<double> _stickerScales;

  VideoPlayerController? _videoController;
  bool _isPlayerInitialized = false;
  late DraggableScrollableController _sheetController;
  double _currentSheetSize = 0.58;
  int? _pendingTrimNumber;
  double _playbackProgress = 0.0;
  bool _showingFilterOptions = false;
  bool _filterSelectedConfirmation = false;
  String? _tempSelectedFilterName;
  bool _waitingForInsertLocation = false;
  bool _waitingForCustomTime = false;
  int? _pendingInsertIndex;
  double? _insertCustomTimeSeconds;
  int _currentPlayingClipIndex = 0;
  Timer? _photoPlaybackTimer;
  Timer? _transitionSmoothTimer;
  bool _waitingForTrimClipChoice = false;
  int? _pendingTrimClipIndex;
  bool _waitingForTrimStartTime = false;
  bool _waitingForTrimEndTime = false;
  double? _tempTrimStartTime;
  bool _waitingForFilterClipChoice = false;
  int? _pendingFilterClipIndex;
  String? _pendingFilterKey;
  bool _waitingForTextInput = false;
  bool _waitingForStyleChoice = false;
  bool _waitingForTextActionChoice = false;
  bool _waitingForTextChoice = false;
  String? _pendingTextActionType;
  bool _waitingForTextDurationType = false;
  bool _waitingForTextDurationNumber = false;
  double? _tempTextDurationValue;
  bool _waitingForTextStartTime = false;
  bool _waitingForTextEndTime = false;
  double? _tempTextStartTime;
  bool _isStylingActiveText = false;
  bool _waitingForStickerDurationType = false;
  bool _waitingForStickerStartTime = false;
  bool _waitingForStickerEndTime = false;
  double? _tempStickerStartTime;
  bool _waitingForAlignmentItemChoice = false;
  String? _aligningItemType;
  int? _aligningItemIndex;
  bool _showAlignmentGrid = false;
  bool _waitingForSizeItemChoice = false;
  String? _resizingItemType;
  int? _resizingItemIndex;
  bool _showSizeGrid = false;
  double _hue = 0.0;
  double _saturation = 1.0;
  double _brightness = 1.0;

  final List<Map<String, String>> _messages = [
    {
      'sender': 'ai',
      'text': 'Hello! I am your AI Food Editor. You can ask me to "trim the video to 5s", "apply AI Delicious filter", or "add sticker 🤤"!'
    }
  ];

  final TextEditingController _inputController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  ScrollController? _activeScrollController;

  AudioPlayer? _chatAudioPlayer;
  bool _isChatAudioPlaying = false;
  double _chatAudioCurrentPosMs = 0.0;
  double _chatAudioDurationMs = 30000.0;

  String? _selectedAudioName;
  String? _selectedAudioArtist;
  String? _selectedAudioImageUrl;
  String? _selectedAudioUrl;
  double _audioTrimStart = 0.0;
  double _audioVideoStart = 0.0;
  bool _isVideoMuted = false;

  bool _waitingForMusicTrimChoice = false;
  bool _waitingForMusicVideoStartChoice = false;
  double _musicTrimLengthSec = 15.0;
  bool _waitingForMusicTrimLength = false;

  final List<Map<String, dynamic>> _musicCatalog = [
    {
      'audioName': 'Darling (feat. Sapna Chaudhary)',
      'artistName': 'Amanraj Gill, Komal Chaudhary',
      'imageUrl': 'https://images.unsplash.com/photo-1514525253161-7a46d19cd819?w=300',
      'audioUrl': 'https://www.soundhelix.com/examples/mp3/SoundHelix-Song-1.mp3',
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

  double _transitionProgress = 0.0;
  TransitionType? _activeTransitionType;

  @override
  void initState() {
    super.initState();
    _timelineScrollController.addListener(_onTimelineScroll);
    _selectedAudioName = widget.initialAudioName;
    _selectedAudioArtist = widget.initialAudioArtist;
    _selectedAudioImageUrl = widget.initialAudioImageUrl;
    _selectedAudioUrl = widget.initialAudioUrl;
    _audioTrimStart = widget.initialAudioTrimStart ?? 0.0;
    _audioVideoStart = widget.initialAudioVideoStart ?? 0.0;
    _musicTrimLengthSec = widget.initialAudioTrimDuration ?? 15.0;
    _chatAudioDurationMs = widget.initialChatAudioDurationMs ?? 0.0;

    _sheetController = DraggableScrollableController();
    _sheetController.addListener(_onSheetSizeChanged);

    // Create deep copies to avoid polluting original state unless applied
    _clips = widget.videoClips.map((c) => VideoClip(
      id: c.id,
      mediaPath: c.mediaPath,
      mockUrl: c.mockUrl,
      thumbnailBytes: c.thumbnailBytes,
      sourceDuration: c.sourceDuration,
      trimStart: c.trimStart,
      trimEnd: c.trimEnd,
      speed: c.speed,
      isFitMode: c.isFitMode,
      volume: c.volume,
      filterName: c.filterName,
      colorFilter: c.colorFilter,
      transition: c.transition != null ? TransitionInfo(type: c.transition!.type, durationSec: c.transition!.durationSec) : null,
    )).toList();

    _texts = List<TextClip>.from(widget.textClips);
    _stickers = List<String>.from(widget.selectedStickers);
    _positions = List<Offset>.from(widget.stickerPositions);
    _stickerStartTimes = widget.stickerStartTimes.length == _stickers.length
        ? List<Duration>.from(widget.stickerStartTimes)
        : List.generate(_stickers.length, (_) => Duration.zero);
    _stickerDurations = widget.stickerDurations.length == _stickers.length
        ? List<Duration>.from(widget.stickerDurations)
        : List.generate(_stickers.length, (_) => const Duration(seconds: 4));
    _stickerScales = widget.stickerScales.length == _stickers.length
        ? List<double>.from(widget.stickerScales)
        : List.generate(_stickers.length, (_) => 1.0);

    _initializePreviewPlayer();
    _loadChatHistory();

    _chatAudioPlayer = AudioPlayer();
    _chatAudioPlayer!.setAudioContext(AudioContext(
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
    _chatAudioPlayer!.onDurationChanged.listen((dur) {
      if (mounted) {
        setState(() {
          _chatAudioDurationMs = dur.inMilliseconds.toDouble();
        });
      }
    });
    _chatAudioPlayer!.onPositionChanged.listen((pos) {
      if (mounted) {
        setState(() {
          _chatAudioCurrentPosMs = pos.inMilliseconds.toDouble();
        });

        // Loop within trimmed part during trimming workflow
        if (_chatAudioDurationMs > 0 && _isChatAudioPlaying) {
          final maxSeekableMs = _chatAudioDurationMs - (_musicTrimLengthSec * 1000);
          final startMs = (_audioTrimStart * (maxSeekableMs > 0 ? maxSeekableMs : 0)).round();
          final endMs = startMs + (_musicTrimLengthSec * 1000).round();
          if (pos.inMilliseconds >= endMs || pos.inMilliseconds < startMs - 200) {
            _chatAudioPlayer!.seek(Duration(milliseconds: startMs)).catchError((_) {});
          }
        }
      }
    });
    _chatAudioPlayer!.onPlayerStateChanged.listen((state) {
      if (mounted) {
        setState(() {
          _isChatAudioPlaying = state == PlayerState.playing;
        });
      }
    });
  }

  void _onSheetSizeChanged() {
    if (_sheetController.isAttached) {
      setState(() {
        _currentSheetSize = _sheetController.size;
      });
    }
  }

  void _initializePreviewPlayer() {
    _playClipAtIndex(0);
  }

  Future<void> _playClipAtIndex(int index, {Duration? seekTime, bool play = true}) async {
    if (_clips.isEmpty) return;
    final targetIndex = index % _clips.length;

    _photoPlaybackTimer?.cancel();

    final clip = _clips[targetIndex];
    final String pathStr = clip.mediaPath?.toLowerCase() ?? '';
    final bool isPhoto = pathStr.endsWith('.jpg') || pathStr.endsWith('.jpeg') || pathStr.endsWith('.png') || 
        pathStr.endsWith('.webp') || pathStr.endsWith('.gif') || pathStr.endsWith('.heic') || pathStr.endsWith('.heif');

    if (isPhoto) {
      if (_videoController != null) {
        _videoController!.removeListener(_onVideoProgressChanged);
        await _videoController!.dispose();
        _videoController = null;
      }

      setState(() {
        _currentPlayingClipIndex = targetIndex;
        _playbackProgress = seekTime != null ? (seekTime.inMilliseconds / clip.timelineDuration.inMilliseconds).clamp(0.0, 1.0) : 0.0;
        _playheadTime = _getCurrentPlayheadTime();
        _isPlayerInitialized = false;
      });

      final double photoDurationSec = clip.timelineDuration.inMilliseconds / 1000.0;
      double elapsed = seekTime != null ? seekTime.inMilliseconds / 1000.0 : 0.0;

      if (!play) {
        setState(() {
          _isPlayerInitialized = true;
          _playbackProgress = (elapsed / photoDurationSec).clamp(0.0, 1.0);
        });
        return;
      }

      _photoPlaybackTimer = Timer.periodic(const Duration(milliseconds: 33), (timer) {
        elapsed += 0.033;
        final double photoDurationSecVal = clip.timelineDuration.inMilliseconds / 1000.0;
        final double msRemaining = (photoDurationSecVal - elapsed) * 1000.0;

        bool isTransitionActive = false;
        TransitionType? tempTransType;
        if (_currentPlayingClipIndex < _clips.length - 1) {
          final nextClip = _clips[_currentPlayingClipIndex + 1];
          if (nextClip.transition != null && nextClip.transition!.type != TransitionType.none) {
            final double transDurMs = nextClip.transition!.durationSec * 1000.0;
            if (msRemaining <= transDurMs && msRemaining > 0) {
              tempTransType = nextClip.transition!.type;
              isTransitionActive = true;
              if (_transitionSmoothTimer == null || !_transitionSmoothTimer!.isActive) {
                final double initialProgress = 1.0 - (msRemaining / transDurMs).clamp(0.0, 1.0);
                _startTransitionSmoothTimer(tempTransType, initialProgress, msRemaining);
              }
            }
          }
        }

        if (!isTransitionActive) {
          _transitionSmoothTimer?.cancel();
          tempTransType = null;
        }

        if (elapsed >= photoDurationSecVal) {
          timer.cancel();
          _transitionSmoothTimer?.cancel();
          setState(() {
            _transitionProgress = 0.0;
            _activeTransitionType = null;
          });
          final nextIndex = (_currentPlayingClipIndex + 1) % _clips.length;
          _playClipAtIndex(nextIndex);
        } else {
          setState(() {
            _playbackProgress = (elapsed / photoDurationSecVal).clamp(0.0, 1.0);
            _playheadTime = _getCurrentPlayheadTime();
            if (!isTransitionActive) {
              _transitionProgress = 0.0;
              _activeTransitionType = tempTransType;
            } else {
              _activeTransitionType = tempTransType;
            }
          });
          if (_timelineScrollController.hasClients && !_isScrubbing) {
            final double seconds = _playheadTime.inMilliseconds / 1000.0;
            final double scrollPos = seconds * _pixelsPerSecond;
            _isProgrammaticScroll = true;
            _timelineScrollController.jumpTo(scrollPos.clamp(0.0, _timelineScrollController.position.maxScrollExtent));
            _isProgrammaticScroll = false;
          }
        }
      });
      return;
    }

    // Video clip handling
    final bool isSameSource = _videoController != null &&
        _videoController!.value.isInitialized &&
        _currentPlayingClipIndex < _clips.length &&
        ((clip.mediaPath != null && clip.mediaPath == _clips[_currentPlayingClipIndex].mediaPath) ||
         (clip.mockUrl != null && clip.mockUrl == _clips[_currentPlayingClipIndex].mockUrl));

    if (isSameSource) {
      _videoController!.removeListener(_onVideoProgressChanged);
      
      setState(() {
        _currentPlayingClipIndex = targetIndex;
        _playbackProgress = seekTime != null ? (seekTime.inMilliseconds / clip.timelineDuration.inMilliseconds).clamp(0.0, 1.0) : 0.0;
        _playheadTime = _getCurrentPlayheadTime();
        _isPlayerInitialized = true;
      });

      try {
        await _videoController!.setVolume(_isVideoMuted ? 0.0 : clip.volume);
        final start = clip.trimStart + (seekTime ?? Duration.zero);
        await _videoController!.seekTo(start);
        
        _videoController!.addListener(_onVideoProgressChanged);
        if (play) {
          _videoController!.play();
        } else {
          _videoController!.pause();
        }
      } catch (e) {
        print('Error seeking same source clip at index $targetIndex: $e');
        _videoController!.addListener(_onVideoProgressChanged);
      }
      return;
    }

    // Different source clip handling
    setState(() {
      _currentPlayingClipIndex = targetIndex;
      _playbackProgress = seekTime != null ? (seekTime.inMilliseconds / clip.timelineDuration.inMilliseconds).clamp(0.0, 1.0) : 0.0;
      _playheadTime = _getCurrentPlayheadTime();
      _isPlayerInitialized = false;
    });

    if (_videoController != null) {
      _videoController!.removeListener(_onVideoProgressChanged);
      await _videoController!.dispose();
      _videoController = null;
    }

    String? cleanedPath = clip.mediaPath;
    if (cleanedPath != null) {
      if (cleanedPath.startsWith('file:///')) cleanedPath = cleanedPath.replaceFirst('file://', '');
      if (cleanedPath.startsWith('file://')) cleanedPath = cleanedPath.replaceFirst('file://', '');
      _videoController = VideoPlayerController.file(File(cleanedPath));
    } else if (clip.mockUrl != null) {
      _videoController = VideoPlayerController.networkUrl(Uri.parse(clip.mockUrl!));
    }

    if (_videoController != null) {
      try {
        await _videoController!.initialize();
        await _videoController!.setVolume(_isVideoMuted ? 0.0 : clip.volume);
        _videoController!.setLooping(false);
        _videoController!.addListener(_onVideoProgressChanged);
        final start = clip.trimStart + (seekTime ?? Duration.zero);
        if (start > Duration.zero) {
          await _videoController!.seekTo(start);
        }
        setState(() {
          _isPlayerInitialized = true;
        });
        if (play) {
          _videoController!.play();
        }
      } catch (e) {
        print('Error playing clip at index $targetIndex: $e');
      }
    }
  }

  void _syncChatAudio() {
    if (_chatAudioPlayer == null || _selectedAudioUrl == null || _selectedAudioUrl!.isEmpty) return;

    final isPlayingVideo = _videoController != null && _videoController!.value.isPlaying;
    
    // Compute current playhead time on the video timeline
    double elapsedMs = 0.0;
    if (_clips.isNotEmpty && _currentPlayingClipIndex < _clips.length) {
      final activeClip = _clips[_currentPlayingClipIndex];
      final position = _videoController?.value.position ?? Duration.zero;
      final start = activeClip.trimStart;
      for (int i = 0; i < _currentPlayingClipIndex; i++) {
        elapsedMs += _clips[i].timelineDuration.inMilliseconds;
      }
      elapsedMs += (position - start).inMilliseconds;
    }

    final double audioStartMs = _audioVideoStart * 1000.0;
    final double audioEndMs = (_audioVideoStart + _musicTrimLengthSec) * 1000.0;
    final bool inRange = elapsedMs >= audioStartMs && elapsedMs <= audioEndMs;

    if (inRange && isPlayingVideo) {
      final double elapsedInAudio = elapsedMs - audioStartMs;
      final double maxSeekableMs = _chatAudioDurationMs - (_musicTrimLengthSec * 1000.0);
      final double calculatedTrimStartMs = _audioTrimStart * (maxSeekableMs > 0 ? maxSeekableMs : 0.0);
      final double targetPosMs = calculatedTrimStartMs + elapsedInAudio;

      if (!_isChatAudioPlaying) {
        _playChatAudio(_selectedAudioUrl!, position: Duration(milliseconds: targetPosMs.round()));
      } else {
        // Correct drift
        final drift = (_chatAudioCurrentPosMs - targetPosMs).abs();
        if (drift > 250) {
          _chatAudioPlayer?.seek(Duration(milliseconds: targetPosMs.round())).catchError((_) {});
        }
      }
    } else {
      if (_isChatAudioPlaying) {
        _chatAudioPlayer?.pause().catchError((_) {});
        setState(() {
          _isChatAudioPlaying = false;
        });
      }
    }
  }

  void _openTransitionSelectorSheet(int targetClipIndex) {
    if (targetClipIndex <= 0 || targetClipIndex >= _clips.length) return;
    final clip = _clips[targetClipIndex];
    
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

  void _onVideoProgressChanged() {
    if (_videoController != null && _videoController!.value.isInitialized) {
      if (_currentPlayingClipIndex < _clips.length) {
        final activeClip = _clips[_currentPlayingClipIndex];
        final position = _videoController!.value.position;
        final start = activeClip.trimStart;
        final end = activeClip.trimEnd;

        // Loop or transition to next clip when end is reached
        if (position >= end) {
          setState(() {
            _transitionProgress = 0.0;
            _activeTransitionType = null;
          });
          if (_clips.length == 1) {
            _videoController!.seekTo(start);
          } else {
            final nextIndex = (_currentPlayingClipIndex + 1) % _clips.length;
            _playClipAtIndex(nextIndex);
          }
          return;
        } else if (position < start) {
          _videoController!.seekTo(start);
        }

        double tempTransProgress = 0.0;
        TransitionType? tempTransType;
        bool isTransitionActive = false;
        
        if (_currentPlayingClipIndex < _clips.length - 1) {
          final nextClip = _clips[_currentPlayingClipIndex + 1];
          if (nextClip.transition != null && nextClip.transition!.type != TransitionType.none) {
            final double transDurMs = nextClip.transition!.durationSec * 1000.0;
            final double msRemaining = (end.inMilliseconds - position.inMilliseconds).toDouble();
            if (msRemaining <= transDurMs && msRemaining > 0) {
              tempTransType = nextClip.transition!.type;
              isTransitionActive = true;
              if (_transitionSmoothTimer == null || !_transitionSmoothTimer!.isActive) {
                final double initialProgress = 1.0 - (msRemaining / transDurMs).clamp(0.0, 1.0);
                _startTransitionSmoothTimer(tempTransType, initialProgress, msRemaining);
              }
            }
          }
        }

        if (!isTransitionActive) {
          _transitionSmoothTimer?.cancel();
          tempTransProgress = 0.0;
          tempTransType = null;
        }

        final double trimmedDuration = (end - start).inMilliseconds.toDouble();
        if (trimmedDuration > 0) {
          final double currentOffset = (position - start).inMilliseconds.toDouble();
          final double progress = (currentOffset / trimmedDuration).clamp(0.0, 1.0);
          setState(() {
            _playbackProgress = progress;
            _playheadTime = _getCurrentPlayheadTime();
            if (!isTransitionActive) {
              _transitionProgress = tempTransProgress;
              _activeTransitionType = tempTransType;
            } else {
              _activeTransitionType = tempTransType;
            }
          });
          if (_timelineScrollController.hasClients && !_isScrubbing) {
            final double seconds = _playheadTime.inMilliseconds / 1000.0;
            final double scrollPos = seconds * _pixelsPerSecond;
            _isProgrammaticScroll = true;
            _timelineScrollController.jumpTo(scrollPos.clamp(0.0, _timelineScrollController.position.maxScrollExtent));
            _isProgrammaticScroll = false;
          }
        }
        
        _syncChatAudio();
      }
    }
  }

  void _startTransitionSmoothTimer(TransitionType type, double initialProgress, double durationMs) {
    _transitionSmoothTimer?.cancel();
    _activeTransitionType = type;
    final startTime = DateTime.now();
    _transitionSmoothTimer = Timer.periodic(const Duration(milliseconds: 16), (timer) {
      final bool isVideoPlaying = _videoController != null && _videoController!.value.isPlaying;
      final bool isPhotoPlaying = _photoPlaybackTimer != null && _photoPlaybackTimer!.isActive;
      if ((!isVideoPlaying && !isPhotoPlaying) || _activeTransitionType == null) {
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

  void _togglePlayPause() {
    // For photos, we just cancel/re-create the timer
    final clip = _clips.isNotEmpty ? _clips[_currentPlayingClipIndex] : null;
    final String pathStr = clip?.mediaPath?.toLowerCase() ?? '';
    final bool isPhoto = pathStr.endsWith('.jpg') || pathStr.endsWith('.jpeg') || pathStr.endsWith('.png') || 
        pathStr.endsWith('.webp') || pathStr.endsWith('.gif') || pathStr.endsWith('.heic') || pathStr.endsWith('.heif');

    if (isPhoto) {
      setState(() {
        if (_photoPlaybackTimer != null && _photoPlaybackTimer!.isActive) {
          _photoPlaybackTimer!.cancel();
        } else {
          _playClipAtIndex(_currentPlayingClipIndex);
        }
      });
      return;
    }

    if (_videoController != null && _videoController!.value.isInitialized) {
      setState(() {
        if (_videoController!.value.isPlaying) {
          _videoController!.pause();
          _chatAudioPlayer?.pause().catchError((_) {});
          _isChatAudioPlaying = false;
        } else {
          _videoController!.play();
          _syncChatAudio();
        }
      });
    }
  }

  @override
  void dispose() {
    _timelineScrollController.removeListener(_onTimelineScroll);
    _timelineScrollController.dispose();
    _sheetController.removeListener(_onSheetSizeChanged);
    _sheetController.dispose();
    _photoPlaybackTimer?.cancel();
    _transitionSmoothTimer?.cancel();
    _videoController?.removeListener(_onVideoProgressChanged);
    _videoController?.dispose();
    _inputController.dispose();
    _scrollController.dispose();
    _chatAudioPlayer?.stop();
    _chatAudioPlayer?.dispose();
    super.dispose();
  }

  void _sendMessage(String text) {
    if (text.trim().isEmpty) return;

    setState(() {
      _messages.add({'sender': 'user', 'text': text});
    });
    _inputController.clear();
    _scrollToBottom();
    _saveChatHistory();

    // AI thinking effect
    Future.delayed(const Duration(milliseconds: 600), () {
      _processCommand(text);
    });
  }

  void _processCommand(String query) {
    var q = query.toLowerCase().trim();
    if (q == 'clear chat') {
      setState(() {
        _messages.clear();
        _messages.add({
          'sender': 'ai',
          'text': 'Hello! I am your AI Food Editor. You can ask me to "trim the video to 5s", "apply AI Delicious filter", or "add sticker 🤤"!'
        });
      });
      _saveChatHistory();
      return;
    }
    String response = "I'm not sure how to do that yet. Try asking me to: \n• 'trim the video to 5s'\n• 'apply AI Delicious filter'\n• 'add text \"Yummy\" in red size 35'\n• 'change font to Bold'\n• 'enable text background'\n• 'add sticker 🤤'\n• 'add music'\n• 'apply cross fade transition'";

    if (q.contains('transition') || q.contains('xfade')) {
      TransitionType? foundType;
      for (final type in TransitionType.values) {
        final name = type.toString().split('.').last.toLowerCase();
        final nameSpaced = name.replaceAll('to', ' to ').replaceAll('left', ' left ').replaceAll('right', ' right ').replaceAll('up', ' up ').replaceAll('down', ' down ').replaceAll('in', ' in ').replaceAll('out', ' out ').replaceAll('reveal', ' reveal ');
        if (q.contains(name) || q.contains(nameSpaced.replaceAll('  ', ' '))) {
          foundType = type;
          break;
        }
      }

      double duration = 0.5;
      if (q.contains('0.2s') || q.contains('0.2 second')) duration = 0.2;
      else if (q.contains('0.5s') || q.contains('0.5 second')) duration = 0.5;
      else if (q.contains('1s') || q.contains('1 second') || q.contains('1.0s')) duration = 1.0;
      else if (q.contains('2s') || q.contains('2 second') || q.contains('2.0s')) duration = 2.0;

      if (foundType != null) {
        if (_clips.length < 2) {
          setState(() {
            _messages.add({
              'sender': 'ai',
              'text': 'You need at least 2 video clips to apply transitions! Add another video clip first.',
            });
          });
        } else {
          setState(() {
            for (int i = 1; i < _clips.length; i++) {
              _clips[i].transition = TransitionInfo(type: foundType!, durationSec: duration);
            }
            final String nameStr = foundType.toString().split('.').last.replaceAll('slide', 'Slide ').replaceAll('zoom', 'Zoom ').replaceAll('circle', 'Circle ').replaceAll('fade', 'Fade ');
            _messages.add({
              'sender': 'ai',
              'text': 'Applied "$nameStr" transition (${duration}s) between all video clips! 🎬',
            });
          });
        }
        _scrollToBottom();
        return;
      } else if (q.contains('remove') || q.contains('delete') || q.contains('clear') || q.contains('none')) {
        setState(() {
          for (int i = 1; i < _clips.length; i++) {
            _clips[i].transition = null;
          }
          _messages.add({
            'sender': 'ai',
            'text': 'Removed all transitions from the clips.',
          });
        });
        _scrollToBottom();
        return;
      } else {
        setState(() {
          _messages.add({
            'sender': 'ai',
            'text': 'Which transition would you like to apply? Try asking me to:\n• "apply Cross Fade transition"\n• "apply Slide Left transition"\n• "apply Zoom In transition"\n• "remove transition"',
          });
        });
        _scrollToBottom();
        return;
      }
    }

    if (q == 'music' || q == 'add music' || q == 'open music') {
      _openMusicSelectorSheet();
      return;
    }

    if (_waitingForMusicTrimChoice) {
      if (q.contains('trim') || q.contains('cut')) {
        setState(() {
          _waitingForMusicTrimChoice = false;
          _waitingForMusicTrimLength = true;
          _messages.add({
            'sender': 'ai',
            'text': 'How many seconds do you want to trim/cut the song to? (e.g., 5, 10, 15)',
          });
        });
        _scrollToBottom();
      } else if (q.contains('keep') || q.contains('full') || q.contains('no')) {
        setState(() {
          _waitingForMusicTrimChoice = false;
          _waitingForMusicVideoStartChoice = true;
          _messages.add({
            'sender': 'ai',
            'text': 'Got it! In the video timeline, at which position/second do you want the background music to start playing?',
          });
        });
        _scrollToBottom();
      } else {
        setState(() {
          _messages.add({
            'sender': 'ai',
            'text': 'Please choose: Would you like to trim/cut the audio track, or keep the full song?',
          });
        });
        _scrollToBottom();
      }
      return;
    }

    if (_waitingForMusicTrimLength) {
      final double? seconds = double.tryParse(q.replaceAll(RegExp(r'[^\d\.]'), ''));
      if (seconds != null) {
        setState(() {
          _musicTrimLengthSec = seconds;
          _waitingForMusicTrimLength = false;
          _messages.add({
            'sender': 'ai',
            'text': 'Great! Please adjust the audio trim starting point:',
            'type': 'music_trimmer',
          });
        });
        _scrollToBottom();
      } else {
        setState(() {
          _messages.add({
            'sender': 'ai',
            'text': 'Please enter a valid number of seconds (e.g., 5, 10, 15).',
          });
        });
        _scrollToBottom();
      }
      return;
    }

    if (q == 'done cutting') {
      setState(() {
        _waitingForMusicVideoStartChoice = true;
        _messages.add({
          'sender': 'ai',
          'text': 'Got it, trimmer offset saved! In the video timeline, at which position/second do you want the background music to start playing?',
        });
      });
      _scrollToBottom();
      return;
    }

    if (_waitingForMusicVideoStartChoice) {
      final match = RegExp(r'(\d+)').firstMatch(q);
      if (match != null) {
        final double videoStartSec = double.parse(match.group(1)!);
        setState(() {
          _audioVideoStart = videoStartSec;
          _waitingForMusicVideoStartChoice = false;
          _messages.add({
            'sender': 'ai',
            'text': 'Done! Background music configured to start at ${videoStartSec.toInt()}s of the video, trimmed to start from ${(_audioTrimStart * 30).toInt()}s of the audio track. 🎵',
          });
        });
        _scrollToBottom();
      } else {
        setState(() {
          _messages.add({
            'sender': 'ai',
            'text': 'Please specify a valid start second for the video (e.g. Start at 0s, 2s, 5s).',
          });
        });
        _scrollToBottom();
      }
      return;
    }

    // --- NEW: Custom Sticker Duration & Timing Workflows ---
    if (_waitingForStickerDurationType) {
      if (q.contains('total') || q.contains('dur')) {
        Duration totalReelDuration = Duration.zero;
        for (final clip in _clips) {
          totalReelDuration += clip.timelineDuration;
        }
        if (totalReelDuration == Duration.zero) {
          totalReelDuration = const Duration(seconds: 15);
        }

        if (_stickers.isNotEmpty) {
          setState(() {
            _stickerStartTimes.last = Duration.zero;
            _stickerDurations.last = totalReelDuration;
            _waitingForStickerDurationType = false;
          });
          response = 'Done! Displaying sticker for the full duration of the video (from 0s to ${totalReelDuration.inSeconds}s). 🕒';
        } else {
          setState(() {
            _waitingForStickerDurationType = false;
          });
          response = 'No active sticker found to style.';
        }
      } else if (q.contains('start') || q.contains('end') || q.contains('times')) {
        setState(() {
          _waitingForStickerDurationType = false;
          _waitingForStickerStartTime = true;
        });
        response = 'Please enter the Start time (in seconds) for when the sticker should appear (e.g. 2):';
      } else {
        response = 'Would you like to customize the sticker display timing by specifying its Total Duration, or its exact Start & End times?';
      }
      setState(() {
        _messages.add({'sender': 'ai', 'text': response});
      });
      _scrollToBottom();
      return;
    }

    if (_waitingForStickerStartTime) {
      final match = RegExp(r'(\d+)').firstMatch(q);
      if (match != null) {
        final double value = double.parse(match.group(1)!);
        setState(() {
          _waitingForStickerStartTime = false;
          _tempStickerStartTime = value;
          _waitingForStickerEndTime = true;
        });
        response = 'Please enter the End time (in seconds) for when the sticker should disappear (e.g. 6):';
      } else {
        response = 'Please enter a valid start time number in seconds.';
      }
      setState(() {
        _messages.add({'sender': 'ai', 'text': response});
      });
      _scrollToBottom();
      return;
    }

    if (_waitingForStickerEndTime) {
      final match = RegExp(r'(\d+)').firstMatch(q);
      if (match != null) {
        final double endVal = double.parse(match.group(1)!);
        final startVal = _tempStickerStartTime ?? 0.0;
        if (endVal > startVal) {
          if (_stickers.isNotEmpty) {
            setState(() {
              _stickerStartTimes.last = Duration(milliseconds: (startVal * 1000).toInt());
              _stickerDurations.last = Duration(milliseconds: ((endVal - startVal) * 1000).toInt());
              _waitingForStickerEndTime = false;
              _tempStickerStartTime = null;
            });
            response = 'Done! The sticker will now appear from $startVal to $endVal seconds. 🕒';
          } else {
            response = 'No active sticker found to style.';
            setState(() {
              _waitingForStickerEndTime = false;
              _tempStickerStartTime = null;
            });
          }
        } else {
          response = 'End time must be greater than Start time ($startVal seconds). Please enter a valid End time:';
        }
      } else {
        response = 'Please enter a valid end time number in seconds.';
      }
      setState(() {
        _messages.add({'sender': 'ai', 'text': response});
      });
      _scrollToBottom();
      return;
    }

    // --- NEW: Custom Text Duration & Timing Workflows ---
    if (_waitingForTextDurationType) {
      if (q.contains('total') || q.contains('dur')) {
        Duration totalReelDuration = Duration.zero;
        for (final clip in _clips) {
          totalReelDuration += clip.timelineDuration;
        }
        if (totalReelDuration == Duration.zero) {
          totalReelDuration = const Duration(seconds: 15);
        }

        if (_texts.isNotEmpty) {
          final active = _texts.last;
          setState(() {
            active.startTime = Duration.zero;
            active.duration = totalReelDuration;
            _waitingForTextDurationType = false;
            _waitingForStyleChoice = true;
          });
          response = 'Done! Displaying text for the full duration of the video (from 0s to ${totalReelDuration.inSeconds}s). 🕒 What else would you like to customize?';
        } else {
          setState(() {
            _waitingForTextDurationType = false;
          });
          response = 'No active text clip found to style.';
        }
      } else if (q.contains('start') || q.contains('end') || q.contains('times')) {
        setState(() {
          _waitingForTextDurationType = false;
          _waitingForTextStartTime = true;
        });
        response = 'Please enter the Start time (in seconds) for when the text should appear (e.g. 2):';
      } else {
        response = 'Would you like to customize the text timing by specifying its Total Duration, or its exact Start & End times?';
      }
      setState(() {
        _messages.add({'sender': 'ai', 'text': response});
      });
      _scrollToBottom();
      return;
    }

    if (_waitingForTextDurationNumber) {
      final match = RegExp(r'(\d+)').firstMatch(q);
      if (match != null) {
        final double value = double.parse(match.group(1)!);
        setState(() {
          _waitingForTextDurationNumber = false;
          _tempTextDurationValue = value;
        });
        response = 'Did you mean $value seconds, $value minutes, or $value hours?';
      } else {
        response = 'Please enter a valid number for the duration.';
      }
      setState(() {
        _messages.add({'sender': 'ai', 'text': response});
      });
      _scrollToBottom();
      return;
    }

    if (_tempTextDurationValue != null) {
      bool handled = false;
      Duration? customDur;
      String unit = '';
      if (q.contains('second') || q.contains('sec') || q == 'seconds' || q == 's') {
        customDur = Duration(milliseconds: (_tempTextDurationValue! * 1000).toInt());
        unit = 'seconds';
        handled = true;
      } else if (q.contains('minute') || q.contains('min') || q == 'minutes' || q == 'm') {
        customDur = Duration(minutes: _tempTextDurationValue!.toInt());
        unit = 'minutes';
        handled = true;
      } else if (q.contains('hour') || q.contains('hr') || q == 'hours' || q == 'h') {
        customDur = Duration(hours: _tempTextDurationValue!.toInt());
        unit = 'hours';
        handled = true;
      }

      if (handled && customDur != null) {
        if (_texts.isNotEmpty) {
          final active = _texts.last;
          setState(() {
            active.duration = customDur!;
            _tempTextDurationValue = null;
            _waitingForStyleChoice = true;
          });
          response = 'Done! Set text duration to $_tempTextDurationValue $unit. What else would you like to customize?';
        } else {
          response = 'No active text clip found to style.';
          setState(() {
            _tempTextDurationValue = null;
          });
        }
      } else {
        response = 'Please clarify: Did you mean seconds, minutes, or hours?';
      }
      setState(() {
        _messages.add({'sender': 'ai', 'text': response});
      });
      _scrollToBottom();
      return;
    }

    if (_waitingForTextStartTime) {
      final match = RegExp(r'(\d+)').firstMatch(q);
      if (match != null) {
        final double value = double.parse(match.group(1)!);
        setState(() {
          _waitingForTextStartTime = false;
          _tempTextStartTime = value;
          _waitingForTextEndTime = true;
        });
        response = 'Please enter the End time (in seconds) for when the text should disappear (e.g. 6):';
      } else {
        response = 'Please enter a valid start time number in seconds.';
      }
      setState(() {
        _messages.add({'sender': 'ai', 'text': response});
      });
      _scrollToBottom();
      return;
    }

    if (_waitingForTextEndTime) {
      final match = RegExp(r'(\d+)').firstMatch(q);
      if (match != null) {
        final double endVal = double.parse(match.group(1)!);
        final startVal = _tempTextStartTime ?? 0.0;
        if (endVal > startVal) {
          if (_texts.isNotEmpty) {
            final active = _texts.last;
            setState(() {
              active.startTime = Duration(milliseconds: (startVal * 1000).toInt());
              active.duration = Duration(milliseconds: ((endVal - startVal) * 1000).toInt());
              _waitingForTextEndTime = false;
              _tempTextStartTime = null;
              _waitingForStyleChoice = true;
            });
            response = 'Done! The text will now appear from $startVal to $endVal seconds. 🕒 What else would you like to customize?';
          } else {
            response = 'No active text clip found to style.';
            setState(() {
              _waitingForTextEndTime = false;
              _tempTextStartTime = null;
            });
          }
        } else {
          response = 'End time must be greater than Start time ($startVal seconds). Please enter a valid End time:';
        }
      } else {
        response = 'Please enter a valid end time number in seconds.';
      }
      setState(() {
        _messages.add({'sender': 'ai', 'text': response});
      });
      _scrollToBottom();
      return;
    }

    // --- NEW: Custom Text Action & Input Selection Workflows ---
    if (_waitingForTextActionChoice) {
      if (q.contains('new') || q.contains('write')) {
        setState(() {
          _waitingForTextActionChoice = false;
          _waitingForTextInput = true;
        });
        response = 'What text would you like to write on the video?';
      } else if (q.contains('edit') || q.contains('existing')) {
        setState(() {
          _waitingForTextActionChoice = false;
        });
        if (_texts.length == 1) {
          setState(() {
            _waitingForStyleChoice = true;
            _inputController.text = _texts.last.text;
          });
          response = 'Editing existing text clip: "${_texts.last.text}". What would you like to customize?';
        } else {
          setState(() {
            _waitingForTextChoice = true;
          });
          response = 'Which text would you like to edit?';
        }
      } else {
        response = 'Please choose: Write New or Edit Existing.';
      }
      setState(() {
        _messages.add({'sender': 'ai', 'text': response});
      });
      _scrollToBottom();
      return;
    }

    if (_waitingForTextChoice) {
      int? parsedIdx;
      for (int i = 0; i < _texts.length; i++) {
        if (q.contains('text ${i + 1}') || q.contains('text${i + 1}') || q == '${i + 1}') {
          parsedIdx = i;
          break;
        }
      }

      if (parsedIdx != null && parsedIdx < _texts.length) {
        final chosenClip = _texts.removeAt(parsedIdx);
        setState(() {
          _texts.add(chosenClip);
          _waitingForTextChoice = false;
        });

        if (_pendingTextActionType != null) {
          final action = _pendingTextActionType!;
          setState(() {
            _pendingTextActionType = null;
          });
          if (action == 'bold') {
            setState(() {
              chosenClip.fontFamily = 'Bold';
              _waitingForStyleChoice = true;
              _inputController.text = chosenClip.text;
            });
            response = 'Done! Made text "${chosenClip.text}" Bold. 🔤 What else would you like to customize?';
          } else if (action == 'bg') {
            setState(() {
              chosenClip.hasBackground = true;
              _waitingForStyleChoice = true;
              _inputController.text = chosenClip.text;
            });
            response = 'Done! Added a background to text "${chosenClip.text}". 🔳 What else would you like to customize?';
          }
        } else {
          setState(() {
            _waitingForStyleChoice = true;
            _inputController.text = chosenClip.text;
          });
          response = 'Editing text clip: "${chosenClip.text}". What would you like to customize?';
        }
      } else {
        response = 'Please choose a valid text number to edit.';
      }
      setState(() {
        _messages.add({'sender': 'ai', 'text': response});
      });
      _scrollToBottom();
      return;
    }

    // --- NEW: Custom Text Input & Styling Workflows ---
    if (_waitingForTextInput) {
      final newText = TextClip(
        id: 'text_${DateTime.now().millisecondsSinceEpoch}',
        text: query,
        startTime: Duration.zero,
        duration: const Duration(seconds: 4),
        color: Colors.white,
        fontSize: 30.0,
        fontFamily: 'Modern',
        position: const Offset(0.3, 0.4),
      );
      setState(() {
        _texts.add(newText);
        _waitingForTextInput = false;
        _waitingForStyleChoice = true;
      });
      response = 'Added text "$query"! What would you like to customize?';
      setState(() {
        _messages.add({'sender': 'ai', 'text': response});
      });
      _scrollToBottom();
      return;
    }

    if (_waitingForStyleChoice) {
      bool isStyleValue = false;
      String rewrittenQuery = query;

      if (q == 'fade' || q == 'scale' || q == 'typewriter' || (q == 'none' && _texts.isNotEmpty)) {
        rewrittenQuery = 'change text animation to $q';
        isStyleValue = true;
      } else if (q == 'roboto' || q == 'classic' || q == 'bold' || q == 'handwritten' || q == 'modern') {
        rewrittenQuery = 'change text font to $q';
        isStyleValue = true;
      } else if (q == 'enable bg' || q == 'enable background' || q == 'enable') {
        rewrittenQuery = 'change text background enable';
        isStyleValue = true;
      } else if (q == 'disable bg' || q == 'disable background' || q == 'disable') {
        rewrittenQuery = 'change text background disable';
        isStyleValue = true;
      } else if (q == 'left' || q == 'center' || q == 'right') {
        rewrittenQuery = 'change text alignment to $q';
        isStyleValue = true;
      }

      if (isStyleValue) {
        setState(() {
          _waitingForStyleChoice = false;
          _isStylingActiveText = true;
        });
        query = rewrittenQuery;
        q = query.toLowerCase().trim();
      } else {
        bool handled = false;
        if (q.contains('color') || q == 'color') {
          setState(() {
            _waitingForStyleChoice = false;
            _messages.add({
              'sender': 'ai',
              'text': 'Color Picker',
              'type': 'color_picker'
            });
          });
          _scrollToBottom();
          return;
        } else if (q.contains('duration') || q.contains('time') || q.contains('timing') || q.contains('length')) {
          setState(() {
            _waitingForStyleChoice = false;
            _waitingForTextDurationType = true;
          });
          response = 'Would you like to customize the text timing by specifying its Total Duration, or its exact Start & End times?';
          handled = true;
        } else if (q.contains('anim')) {
          response = 'Which animation would you like to apply to your text? (Options: Fade, Scale, Typewriter, None)';
          handled = true;
        } else if (q.contains('font')) {
          response = 'Which font family would you like to apply? (Options: Roboto, Classic, Bold, Handwritten, Modern)';
          handled = true;
        } else if (q.contains('bg') || q.contains('background')) {
          response = 'Would you like to enable or disable the text background?';
          handled = true;
        } else if (q.contains('align')) {
          response = 'Which text alignment would you like to apply? (Options: Left, Center, Right)';
          handled = true;
        } else if (q == 'done') {
          setState(() {
            _waitingForStyleChoice = false;
          });
          response = 'Awesome! Saved text styles to your reel. 🪄';
          handled = true;
        }

        if (!handled && _texts.isNotEmpty) {
          final active = _texts.last;
          setState(() {
            active.text = query;
          });
          response = 'Done! Updated text to "$query". What else would you like to customize?';
          handled = true;
        }

        if (handled) {
          setState(() {
            _messages.add({'sender': 'ai', 'text': response});
          });
          _scrollToBottom();
          return;
        }
      }
    }

    if (q == 'done color') {
      setState(() {
        _waitingForStyleChoice = true;
      });
      response = 'Color applied successfully! What else would you like to customize?';
      setState(() {
        _messages.add({'sender': 'ai', 'text': response});
      });
      _scrollToBottom();
      return;
    }

    // --- NEW: Add Clip Location Workflow ---
    if (_waitingForInsertLocation) {
      if (q.contains('start')) {
        setState(() {
          _waitingForInsertLocation = false;
          _pendingInsertIndex = 0;
        });
        response = 'Would you like to add a video or a picture at the start?';
      } else if (q.contains('end')) {
        setState(() {
          _waitingForInsertLocation = false;
          _pendingInsertIndex = _clips.length;
        });
        response = 'Would you like to add a video or a picture at the end?';
      } else if (q.contains('middle') || q.contains('custom')) {
        setState(() {
          _waitingForInsertLocation = false;
          _waitingForCustomTime = true;
        });
        response = 'At what second of the video would you like to insert the new clip? (Please type a number, e.g. 5)';
      } else {
        response = 'Please select a valid location: Start, End, or Middle.';
      }
      setState(() {
        _messages.add({'sender': 'ai', 'text': response});
      });
      _scrollToBottom();
      return;
    }

    if (_waitingForCustomTime) {
      final numMatch = RegExp(r'(\d+)').firstMatch(q);
      if (numMatch != null) {
        final double seconds = double.parse(numMatch.group(1)!);
        int insertIndex = _clips.length;
        double cumulative = 0;
        for (int i = 0; i < _clips.length; i++) {
          double dur = _clips[i].timelineDuration.inMilliseconds / 1000.0;
          if (cumulative + dur > seconds) {
            insertIndex = i;
            break;
          }
          cumulative += dur;
        }

        setState(() {
          _waitingForCustomTime = false;
          _pendingInsertIndex = insertIndex;
          _insertCustomTimeSeconds = seconds;
        });
        response = 'Would you like to add a video or a picture at ${seconds.toInt()}s?';
      } else {
        response = 'Please enter a valid number of seconds (e.g. 5).';
      }
      setState(() {
        _messages.add({'sender': 'ai', 'text': response});
      });
      _scrollToBottom();
      return;
    }

    if (_pendingInsertIndex != null) {
      final isVideo = q.contains('video') || q.contains('vid') || q.contains('mov') || q.contains('mp4');
      final isPic = q.contains('picture') || q.contains('pic') || q.contains('photo') || q.contains('image') || q.contains('png') || q.contains('jpg');
      
      if (isVideo || isPic) {
        final targetIndex = _pendingInsertIndex!;
        setState(() {
          _pendingInsertIndex = null;
        });
        _pickAndInsertClip(targetIndex, isVideo);
        return;
      } else {
        response = 'Please choose: Video or Picture?';
        setState(() {
          _messages.add({'sender': 'ai', 'text': response});
        });
        _scrollToBottom();
        return;
      }
    }

    // Trigger commands
    if (q.contains('add clip') || q.contains('insert clip') || q.contains('add video') || q.contains('add pic') || q.contains('insert video') || q.contains('insert photo')) {
      setState(() {
        _waitingForInsertLocation = true;
      });
      response = 'Where would you like to insert the new clip?';
      setState(() {
        _messages.add({'sender': 'ai', 'text': response});
      });
      _scrollToBottom();
      return;
    }

    // --- NEW: Filter Clip Choice Workflow ---
    if (_waitingForFilterClipChoice) {
      int? parsedIdx;
      for (int i = 0; i < _clips.length; i++) {
        if (q.contains('clip ${i + 1}') || q.contains('clip${i + 1}') || q == '${i + 1}') {
          parsedIdx = i;
          break;
        }
      }
      
      if (parsedIdx != null) {
        setState(() {
          _waitingForFilterClipChoice = false;
          _pendingFilterClipIndex = parsedIdx;
        });
        if (_pendingFilterKey != null) {
          final matchedKey = _pendingFilterKey!;
          _pendingFilterKey = null;
          final filterVal = _filterDefinitions[matchedKey]!;
          final active = _clips[parsedIdx];
          setState(() {
            _filterSelectedConfirmation = true;
            _tempSelectedFilterName = filterVal['name'] as String;
            active.filterName = filterVal['name'] as String;
            active.colorFilter = ColorFilter.matrix(filterVal['matrix'] as List<double>);
          });
          _playClipAtIndex(parsedIdx);
          response = 'Applied the ${filterVal['name']} filter to Clip ${parsedIdx + 1}. Would you like to keep this filter (Done) or change it?';
        } else {
          setState(() {
            _showingFilterOptions = true;
          });
          response = 'Which AI Filter would you like to apply to Clip ${parsedIdx + 1}?';
        }
      } else {
        response = 'Please choose a valid clip number (e.g. Clip 1, Clip 2).';
      }
      setState(() {
        _messages.add({'sender': 'ai', 'text': response});
      });
      _scrollToBottom();
      return;
    }

    // --- NEW: Alignment Item Choice Workflow ---
    if (_waitingForAlignmentItemChoice) {
      String? matchedType;
      int? matchedIndex;

      for (int i = 0; i < _texts.length; i++) {
        final queryClean = q.toLowerCase();
        if (queryClean.contains('text ${i + 1}') || queryClean.contains('text${i + 1}') || queryClean == 'text ${i + 1}' || queryClean == '${i + 1}') {
          matchedType = 'text';
          matchedIndex = i;
          break;
        }
      }

      if (matchedIndex == null) {
        for (int i = 0; i < _stickers.length; i++) {
          final queryClean = q.toLowerCase();
          if (queryClean.contains('sticker ${i + 1}') || queryClean.contains('sticker${i + 1}') || queryClean == 'sticker ${i + 1}' || (queryClean == '${i + 1}' && _texts.isEmpty)) {
            matchedType = 'sticker';
            matchedIndex = i;
            break;
          }
        }
      }

      if (matchedIndex != null && matchedType != null) {
        setState(() {
          _waitingForAlignmentItemChoice = false;
          _aligningItemType = matchedType;
          _aligningItemIndex = matchedIndex;
          _showAlignmentGrid = true;
          _messages.add({
            'sender': 'ai',
            'text': 'Great! I have opened the alignment grid overlay for your selected ${matchedType}. Use the viewport pad below to drag it to your desired position on screen:',
            'type': 'alignment_pad',
          });
        });
        _scrollToBottom();
        return;
      } else {
        response = 'Please choose a valid item from the suggestions (e.g. Text 1, Sticker 1).';
        setState(() {
          _messages.add({'sender': 'ai', 'text': response});
        });
        _scrollToBottom();
        return;
      }
    }

    // --- NEW: Size Item Choice Workflow ---
    if (_waitingForSizeItemChoice) {
      String? matchedType;
      int? matchedIndex;

      for (int i = 0; i < _texts.length; i++) {
        final queryClean = q.toLowerCase();
        if (queryClean.contains('text ${i + 1}') || queryClean.contains('text${i + 1}') || queryClean == 'text ${i + 1}' || queryClean == '${i + 1}') {
          matchedType = 'text';
          matchedIndex = i;
          break;
        }
      }

      if (matchedIndex == null) {
        for (int i = 0; i < _stickers.length; i++) {
          final queryClean = q.toLowerCase();
          if (queryClean.contains('sticker ${i + 1}') || queryClean.contains('sticker${i + 1}') || queryClean == 'sticker ${i + 1}' || (queryClean == '${i + 1}' && _texts.isEmpty)) {
            matchedType = 'sticker';
            matchedIndex = i;
            break;
          }
        }
      }

      if (matchedIndex != null && matchedType != null) {
        setState(() {
          _waitingForSizeItemChoice = false;
          _resizingItemType = matchedType;
          _resizingItemIndex = matchedIndex;
          _showSizeGrid = true;
          _messages.add({
            'sender': 'ai',
            'text': 'Great! I have opened the sizing control overlay for your selected ${matchedType}. Use the slider below to adjust its scale:',
            'type': 'size_slider',
          });
        });
        _scrollToBottom();
        return;
      } else {
        response = 'Please choose a valid item from the suggestions (e.g. Text 1, Sticker 1).';
        setState(() {
          _messages.add({'sender': 'ai', 'text': response});
        });
        _scrollToBottom();
        return;
      }
    }

    // --- NEW: Trim Clip Choice Workflow ---
    if (_waitingForTrimClipChoice) {
      int? parsedIdx;
      for (int i = 0; i < _clips.length; i++) {
        if (q.contains('clip ${i + 1}') || q.contains('clip${i + 1}') || q == '${i + 1}') {
          parsedIdx = i;
          break;
        }
      }
      
      if (parsedIdx != null) {
        setState(() {
          _waitingForTrimClipChoice = false;
          _pendingTrimClipIndex = parsedIdx;
          _waitingForTrimStartTime = true;
        });
        response = 'Please enter the Start time (in seconds) for Clip ${parsedIdx + 1} (e.g. 2):';
      } else {
        response = 'Please choose a valid clip number (e.g. Clip 1, Clip 2).';
      }
      setState(() {
        _messages.add({'sender': 'ai', 'text': response});
      });
      _scrollToBottom();
      return;
    }

    // --- Trim Start Time Workflow ---
    if (_waitingForTrimStartTime) {
      final double? seconds = double.tryParse(q.replaceAll(RegExp(r'[^\d\.]'), ''));
      if (seconds != null) {
        setState(() {
          _tempTrimStartTime = seconds;
          _waitingForTrimStartTime = false;
          _waitingForTrimEndTime = true;
        });
        response = 'Please enter the End time (in seconds) for Clip ${(_pendingTrimClipIndex ?? 0) + 1} (e.g. 6):';
      } else {
        response = 'Please enter a valid start time in seconds (e.g. 2).';
      }
      setState(() {
        _messages.add({'sender': 'ai', 'text': response});
      });
      _scrollToBottom();
      return;
    }

    // --- Trim End Time Workflow ---
    if (_waitingForTrimEndTime) {
      final double? seconds = double.tryParse(q.replaceAll(RegExp(r'[^\d\.]'), ''));
      if (seconds != null) {
        final double startVal = _tempTrimStartTime ?? 0.0;
        if (seconds > startVal) {
          final int targetIndex = _pendingTrimClipIndex ?? 0;
          if (targetIndex < _clips.length) {
            final active = _clips[targetIndex];
            setState(() {
              active.trimStart = Duration(milliseconds: (startVal * 1000).round());
              active.trimEnd = Duration(milliseconds: (seconds * 1000).round());
              
              _waitingForTrimEndTime = false;
              _tempTrimStartTime = null;
              _pendingTrimClipIndex = null;
            });
            response = 'Done! I have successfully trimmed Clip ${targetIndex + 1} to run from ${startVal.toStringAsFixed(1)}s to ${seconds.toStringAsFixed(1)}s. ✂️';
          } else {
            response = 'No active clip found to trim.';
            setState(() {
              _waitingForTrimEndTime = false;
              _tempTrimStartTime = null;
              _pendingTrimClipIndex = null;
            });
          }
        } else {
          response = 'End time must be greater than start time (${startVal.toStringAsFixed(1)}s). Please enter the End time:';
        }
      } else {
        response = 'Please enter a valid end time in seconds (e.g. 6).';
      }
      setState(() {
        _messages.add({'sender': 'ai', 'text': response});
      });
      _scrollToBottom();
      return;
    }

    final pureNumberMatch = RegExp(r'^\s*(\d+)\s*$').firstMatch(q);

    // 1. Clarification reply for pending trim unit choice
    if (_pendingTrimNumber != null && pureNumberMatch == null) {
      bool handled = false;
      Duration? duration;
      String unitStr = '';

      if (q.contains('second') || q.contains('sec') || q.contains(' s ') || q == 'seconds' || q == 's') {
        duration = Duration(seconds: _pendingTrimNumber!);
        unitStr = 'seconds';
        handled = true;
      } else if (q.contains('minute') || q.contains('min') || q.contains('mint') || q.contains(' m ') || q == 'minutes' || q == 'm') {
        duration = Duration(minutes: _pendingTrimNumber!);
        unitStr = 'minutes';
        handled = true;
      } else if (q.contains('hour') || q.contains('hr') || q.contains(' h ') || q == 'hours' || q == 'h') {
        duration = Duration(hours: _pendingTrimNumber!);
        unitStr = 'hours';
        handled = true;
      }

      if (handled && duration != null) {
        final targetIndex = _pendingTrimClipIndex ?? 0;
        if (targetIndex < _clips.length) {
          final active = _clips[targetIndex];
          setState(() {
            active.trimEnd = active.trimStart + duration!;
            if (active.sourceDuration > Duration.zero && active.sourceDuration < active.trimEnd) {
              active.trimEnd = active.sourceDuration;
            }
            _pendingTrimClipIndex = null;
          });
          _playClipAtIndex(targetIndex);
          response = 'Done! I have successfully trimmed Clip ${targetIndex + 1} to a $_pendingTrimNumber-$unitStr highlight. ✂️';
        } else {
          response = 'No active clip found to trim.';
        }
        setState(() {
          _pendingTrimNumber = null;
        });
      } else {
        response = 'Please clarify for $_pendingTrimNumber: Did you mean seconds, minutes, or hours?';
      }
    }
    // 2. Pure number input (e.g. user typed "7" or "2")
    else if (pureNumberMatch != null) {
      final int num = int.parse(pureNumberMatch.group(1)!);
      setState(() {
        _pendingTrimNumber = num;
      });
      response = 'Did you mean $num seconds, $num minutes, or $num hours?';
    }
    // 3. Main command parsing
    else if (q.contains('trim') || RegExp(r'\d+(s|sec|second|seconds|m|min|mint|minute|minutes|h|hr|hour|hours)').hasMatch(q)) {
      // Extract target clip index if specified
      for (int i = 0; i < _clips.length; i++) {
        if (q.contains('clip ${i + 1}') || q.contains('clip${i + 1}')) {
          _pendingTrimClipIndex = i;
          break;
        }
      }

      // If no target clip is pending and we have multiple clips, ask which clip first
      if (_clips.length > 1 && _pendingTrimClipIndex == null) {
        setState(() {
          _waitingForTrimClipChoice = true;
        });
        response = 'Which clip would you like to trim?';
        setState(() {
          _messages.add({'sender': 'ai', 'text': response});
        });
        _scrollToBottom();
        return;
      }

      final targetIndex = _pendingTrimClipIndex ?? 0;
      if (targetIndex < _clips.length) {
        setState(() {
          _pendingTrimClipIndex = targetIndex;
          _waitingForTrimStartTime = true;
        });
        response = 'Please enter the Start time (in seconds) for Clip ${targetIndex + 1} (e.g. 2):';
      } else {
        response = 'No active clip found to trim.';
      }
    } else if (q == 'done' || q.contains('done filter')) {
      if (_filterSelectedConfirmation) {
        setState(() {
          _filterSelectedConfirmation = false;
          _showingFilterOptions = false;
        });
        response = 'Awesome! Saved the ${_tempSelectedFilterName ?? "selected"} filter to your video. 🪄';
      } else {
        response = 'No filter is currently pending approval.';
      }
    } else if (q == 'change' || q.contains('change filter')) {
      if (_filterSelectedConfirmation) {
        setState(() {
          _filterSelectedConfirmation = false;
          _showingFilterOptions = true;
        });
        response = 'Which filter would you like to try instead?';
      } else {
        response = 'No filter is currently pending approval.';
      }
    } else if (q == 'filters') {
      if (_clips.length > 1 && _pendingFilterClipIndex == null) {
        setState(() {
          _waitingForFilterClipChoice = true;
        });
        response = 'Which clip would you like to apply the filter to?';
      } else {
        setState(() {
          _showingFilterOptions = true;
        });
        response = 'Which AI Filter would you like to apply? Here are your options: \n' +
            _filterDefinitions.values.map((v) => '• ${v['name']}').join('\n');
      }
    } else if (q == 'back') {
      setState(() {
        _showingFilterOptions = false;
      });
      response = 'Switched back to the main editing tool menu. 🛠️';
    } else if (q.contains('filter')) {
      String? matchedKey;
      for (final key in _filterDefinitions.keys) {
        if (q.contains(key)) {
          matchedKey = key;
          break;
        }
      }

      if (matchedKey != null && _clips.isNotEmpty) {
        final filterVal = _filterDefinitions[matchedKey]!;
        
        for (int i = 0; i < _clips.length; i++) {
          if (q.contains('clip ${i + 1}') || q.contains('clip${i + 1}')) {
            _pendingFilterClipIndex = i;
            break;
          }
        }

        if (_clips.length > 1 && _pendingFilterClipIndex == null) {
          setState(() {
            _pendingFilterKey = matchedKey;
            _waitingForFilterClipChoice = true;
          });
          response = 'Which clip would you like to apply the ${filterVal['name']} filter to?';
        } else {
          final targetIdx = _pendingFilterClipIndex ?? 0;
          final active = _clips[targetIdx];
          setState(() {
            _filterSelectedConfirmation = true;
            _tempSelectedFilterName = filterVal['name'] as String;
            active.filterName = filterVal['name'] as String;
            active.colorFilter = ColorFilter.matrix(filterVal['matrix'] as List<double>);
            _pendingFilterClipIndex = null;
          });
          _playClipAtIndex(targetIdx);
          response = 'Applied the ${filterVal['name']} filter to Clip ${targetIdx + 1}. Would you like to keep this filter (Done) or change it?';
        }
      }
    } else if (q.contains('align') || q.contains('alignment') || q.contains('drag')) {
      if (_texts.isEmpty && _stickers.isEmpty) {
        response = 'You don\'t have any text or stickers on the screen to align. Try adding one first!';
      } else {
        setState(() {
          _waitingForAlignmentItemChoice = true;
        });
        response = 'Which item would you like to align on the screen?';
      }
    } else if (q.contains('size') || q.contains('resize') || q.contains('scale')) {
      if (_texts.isEmpty && _stickers.isEmpty) {
        response = 'You don\'t have any text or stickers on the screen to resize. Try adding one first!';
      } else {
        setState(() {
          _waitingForSizeItemChoice = true;
        });
        response = 'Which item would you like to resize on the screen?';
      }
    } else if (q.contains('sticker') || q.contains('emoji') || q.contains('add sticker')) {
      String? foundSticker;
      if (q.contains('🍔') || q.contains('burger')) foundSticker = '🍔';
      else if (q.contains('🍕') || q.contains('pizza')) foundSticker = '🍕';
      else if (q.contains('🍰') || q.contains('cake')) foundSticker = '🍰';
      else if (q.contains('🔥') || q.contains('fire')) foundSticker = '🔥';
      else if (q.contains('☕') || q.contains('coffee')) foundSticker = '☕';
      else if (q.contains('🧀') || q.contains('cheese')) foundSticker = '🧀';

      if (foundSticker != null) {
        setState(() {
          _stickers.add(foundSticker!);
          _positions.add(const Offset(150, 180));
          _stickerStartTimes.add(Duration.zero);
          _stickerDurations.add(const Duration(seconds: 4));
          _stickerScales.add(1.0);
        });
        response = 'Done! Added a yummy "$foundSticker" sticker overlay onto the timeline. ⭐';
      } else {
        setState(() {
          _messages.add({
            'sender': 'ai',
            'text': 'Sticker Picker',
            'type': 'sticker_picker'
          });
        });
        _scrollToBottom();
        return;
      }
    } else if (q.contains('add text') || q.contains('write text') || q.contains('insert text') || q.contains('create text') || q == 'write') {
      final match = RegExp("[\"']([^\"']+)[\"']").firstMatch(query);
      if (match == null && (q == 'add text' || q == 'write text' || q == 'insert text' || q == 'create text' || q == 'write')) {
        if (_texts.isNotEmpty) {
          setState(() {
            _waitingForTextActionChoice = true;
          });
          response = 'You already have text on your video. Would you like to write a new text or edit the existing one?';
        } else {
          setState(() {
            _waitingForTextInput = true;
          });
          response = 'What text would you like to write on the video?';
        }
        setState(() {
          _messages.add({'sender': 'ai', 'text': response});
        });
        _scrollToBottom();
        return;
      }

      String txt = 'New Text';
      if (match != null) {
        txt = match.group(1)!;
      } else {
        final idx = q.indexOf('text');
        if (idx != -1 && idx + 5 < query.length) {
          txt = query.substring(idx + 5).trim();
        }
      }

      Color color = Colors.white;
      if (q.contains('red')) color = Colors.red;
      else if (q.contains('blue')) color = Colors.blue;
      else if (q.contains('green')) color = Colors.green;
      else if (q.contains('yellow')) color = Colors.yellow;
      else if (q.contains('orange')) color = Colors.orange;
      else if (q.contains('pink')) color = Colors.pink;
      else if (q.contains('purple')) color = Colors.purple;

      double size = 30.0;
      final sizeMatch = RegExp(r'(?:size|font-size)\s*(\d+)').firstMatch(q);
      if (sizeMatch != null) {
        size = double.tryParse(sizeMatch.group(1)!) ?? 30.0;
      }

      String font = 'Modern';
      if (q.contains('classic')) font = 'Classic';
      else if (q.contains('bold')) font = 'Bold';
      else if (q.contains('handwritten')) font = 'Handwritten';

      final newClip = TextClip(
        id: 'text_${DateTime.now().millisecondsSinceEpoch}',
        text: txt,
        startTime: Duration.zero,
        duration: const Duration(seconds: 4),
        color: color,
        fontSize: size,
        fontFamily: font,
        position: const Offset(0.3, 0.4),
      );

      setState(() {
        _texts.add(newClip);
      });
      response = 'Done! Added text "$txt" with style (Color: ${color.toString()}, Size: $size, Font: $font). ✍️';
    } else if (q.contains('change text') || q.contains('set text') || q.contains('make text') || q.contains('font') || q.contains('bg') || q.contains('background') || q.contains('size') || q.contains('effect') || q.contains('anim') || q.contains('align') || q.contains('alignment')) {
      if (_texts.isEmpty) {
        response = 'No text clips found to style. Try adding text first with: "add text \'Hello\'".';
      } else {
        if (_texts.length > 1 && _pendingTextActionType == null && !_isStylingActiveText) {
          if (q.contains('bold')) {
            setState(() {
              _pendingTextActionType = 'bold';
              _waitingForTextChoice = true;
            });
            response = 'Which text would you like to make bold?';
            setState(() {
              _messages.add({'sender': 'ai', 'text': response});
            });
            _scrollToBottom();
            return;
          } else if (q.contains('bg') || q.contains('background')) {
            setState(() {
              _pendingTextActionType = 'bg';
              _waitingForTextChoice = true;
            });
            response = 'Which text would you like to add background to?';
            setState(() {
              _messages.add({'sender': 'ai', 'text': response});
            });
            _scrollToBottom();
            return;
          }
        }

        if (_texts.isEmpty) {
          response = "There is no text clip to style. Write a new text first!";
          setState(() {
            _messages.add({'sender': 'ai', 'text': response});
          });
          _scrollToBottom();
          return;
        }
        final active = _texts.last;
        bool updated = false;

        if (q.contains('red')) { active.color = Colors.red; updated = true; }
        else if (q.contains('blue')) { active.color = Colors.blue; updated = true; }
        else if (q.contains('green')) { active.color = Colors.green; updated = true; }
        else if (q.contains('yellow')) { active.color = Colors.yellow; updated = true; }
        else if (q.contains('orange')) { active.color = Colors.orange; updated = true; }
        else if (q.contains('pink')) { active.color = Colors.pink; updated = true; }
        else if (q.contains('purple')) { active.color = Colors.purple; updated = true; }
        else if (q.contains('white')) { active.color = Colors.white; updated = true; }
        else if (q.contains('black')) { active.color = Colors.black; updated = true; }

        if (q.contains('classic')) { active.fontFamily = 'Classic'; updated = true; }
        else if (q.contains('bold')) { active.fontFamily = 'Bold'; updated = true; }
        else if (q.contains('handwritten')) { active.fontFamily = 'Handwritten'; updated = true; }
        else if (q.contains('modern')) { active.fontFamily = 'Modern'; updated = true; }
        else if (q.contains('roboto')) { active.fontFamily = 'Roboto'; updated = true; }

        final sizeMatch = RegExp(r'(?:size|font-size)\s*(\d+)').firstMatch(q);
        if (sizeMatch != null) {
          active.fontSize = double.tryParse(sizeMatch.group(1)!) ?? active.fontSize;
          updated = true;
        } else if (q.contains('bigger') || q.contains('larger') || q.contains('increase')) {
          active.fontSize += 6;
          updated = true;
        } else if (q.contains('smaller') || q.contains('decrease')) {
          active.fontSize = (active.fontSize - 6).clamp(10.0, 100.0);
          updated = true;
        }

        if (q.contains('background') || q.contains('bg')) {
          if (q.contains('remove') || q.contains('disable') || q.contains('off') || q.contains('no')) {
            active.hasBackground = false;
          } else {
            active.hasBackground = true;
          }
          updated = true;
        }

        if (q.contains('left')) { active.alignment = TextAlign.left; updated = true; }
        else if (q.contains('center')) { active.alignment = TextAlign.center; updated = true; }
        else if (q.contains('right')) { active.alignment = TextAlign.right; updated = true; }

        if (q.contains('neon')) { active.effect = 'Neon'; updated = true; }
        else if (q.contains('outline')) { active.effect = 'Outline'; updated = true; }
        else if (q.contains('shadow')) { active.effect = 'Shadow'; updated = true; }
        else if (q.contains('none') && q.contains('effect')) { active.effect = 'None'; updated = true; }

        if (q.contains('fade')) { active.animation = 'Fade'; updated = true; }
        else if (q.contains('scale') && q.contains('anim')) { active.animation = 'Scale'; updated = true; }
        else if (q.contains('typewriter')) { active.animation = 'Typewriter'; updated = true; }
        else if (q.contains('none') && q.contains('anim')) { active.animation = 'None'; updated = true; }

        if (updated) {
          setState(() {
            _waitingForStyleChoice = true;
          });
          response = 'Done! Styled active text to: Font "${active.fontFamily}", Size ${active.fontSize}, Color ${active.color.toString()}, Background: ${active.hasBackground ? "Yes" : "No"}, Effect: "${active.effect}", Animation: "${active.animation}", Alignment: "${active.alignment.name}". What else would you like to customize?';
        } else {
          response = 'I found the text, but couldn\'t parse the styling instruction. Try: "make text red", "change font to bold", "make text bigger", or "enable text background".';
        }
      }
    } else if (q.contains('reset') || q.contains('undo') || q.contains('clear')) {
      setState(() {
        _texts.clear();
        _stickers.clear();
        _positions.clear();
        if (_clips.isNotEmpty) {
          _clips.first.filterName = null;
          _clips.first.colorFilter = null;
          _clips.first.trimEnd = _clips.first.sourceDuration;
        }
        _messages.clear();
        _messages.add({
          'sender': 'ai',
          'text': 'Hello! I am your AI Food Editor. You can ask me to "trim the video to 5s", "apply AI Delicious filter", or "add sticker 🤤"!'
        });
      });
      response = 'Done! I have reset all chatbot modifications on the active reel timeline.';
    }

    setState(() {
      _messages.add({'sender': 'ai', 'text': response});
      _isStylingActiveText = false;
    });
    _scrollToBottom();
    _saveChatHistory();
  }

  Future<void> _loadChatHistory() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final String? jsonStr = prefs.getString('ai_chat_history');
      if (jsonStr != null) {
        final List<dynamic> decoded = jsonDecode(jsonStr);
        final List<Map<String, String>> loaded = decoded.map((item) {
          return Map<String, String>.from(item as Map);
        }).toList();
        if (loaded.isNotEmpty) {
          setState(() {
            _messages.clear();
            _messages.addAll(loaded);
          });
          Future.delayed(const Duration(milliseconds: 200), () {
            _scrollToBottom();
          });
        }
      }
    } catch (e) {
      debugPrint('Error loading chat history: $e');
    }
  }

  Future<void> _saveChatHistory() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final String jsonStr = jsonEncode(_messages);
      await prefs.setString('ai_chat_history', jsonStr);
    } catch (e) {
      debugPrint('Error saving chat history: $e');
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final controller = _activeScrollController ?? _scrollController;
      if (controller.hasClients) {
        controller.animateTo(
          controller.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _handleBackAction() {
    _chatAudioPlayer?.stop();
    if (_sheetController.isAttached && _sheetController.size > 0.22) {
      _sheetController.animateTo(
        0.20,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    } else {
      Navigator.pop(context, {
        'clips': _clips,
        'texts': _texts,
        'stickers': _stickers,
        'positions': _positions,
        'stickerStartTimes': _stickerStartTimes,
        'stickerDurations': _stickerDurations,
        'stickerScales': _stickerScales,
        'selectedAudioName': _selectedAudioName,
        'selectedAudioArtist': _selectedAudioArtist,
        'selectedAudioImageUrl': _selectedAudioImageUrl,
        'selectedAudioUrl': _selectedAudioUrl,
        'audioTrimStart': _audioTrimStart,
        'audioVideoStart': _audioVideoStart,
        'audioTrimDuration': _musicTrimLengthSec,
        'chatAudioDurationMs': _chatAudioDurationMs,
      });
    }
  }

  Widget _buildTransitionTargetWidget(dynamic clip) {
    if (clip == null) return Container(color: Colors.black);
    final String? path = clip.mediaPath;
    final String? url = clip.mockUrl;
    if (path != null) {
      final String pathLower = path.toLowerCase();
      final bool isPhoto = pathLower.endsWith('.jpg') || pathLower.endsWith('.jpeg') || pathLower.endsWith('.png') || 
          pathLower.endsWith('.webp') || pathLower.endsWith('.gif') || pathLower.endsWith('.heic') || pathLower.endsWith('.heif');
      String cleanedPath = path;
      if (cleanedPath.startsWith('file:///')) cleanedPath = cleanedPath.replaceFirst('file://', '');
      if (cleanedPath.startsWith('file://')) cleanedPath = cleanedPath.replaceFirst('file://', '');
      
      if (isPhoto) {
        return Image.file(File(cleanedPath), fit: BoxFit.cover, width: double.infinity, height: double.infinity);
      } else {
        if (clip.thumbnailBytes != null) {
          return Image.memory(clip.thumbnailBytes!, fit: BoxFit.cover, width: double.infinity, height: double.infinity);
        } else {
          return Image.file(File(cleanedPath), fit: BoxFit.cover, width: double.infinity, height: double.infinity, errorBuilder: (_, __, ___) => Container(color: Colors.black));
        }
      }
    } else if (url != null) {
      return Image.network(url, fit: BoxFit.cover, width: double.infinity, height: double.infinity, errorBuilder: (_, __, ___) => Container(color: Colors.black));
    }
    return Container(color: Colors.black);
  }

  Widget _buildTransitionOverlayWidget(TransitionType type, double progress) {
    if (_clips.isEmpty || _currentPlayingClipIndex >= _clips.length - 1) {
      return const SizedBox.shrink();
    }
    final targetClip = _clips[_currentPlayingClipIndex + 1];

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

  @override
  Widget build(BuildContext context) {
    final activeClip = _clips.isNotEmpty ? _clips[_currentPlayingClipIndex] : null;
    final String activePath = activeClip?.mediaPath?.toLowerCase() ?? '';
    final bool isPhoto = activePath.endsWith('.jpg') || activePath.endsWith('.jpeg') || activePath.endsWith('.png') || 
        activePath.endsWith('.webp') || activePath.endsWith('.gif') || activePath.endsWith('.heic') || activePath.endsWith('.heif');
    final bool isVideoType = activeClip != null && !isPhoto && _videoController != null;
    final double statusBarHeight = MediaQuery.of(context).padding.top;

    // Header App Bar widget
    Widget headerAppBar = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      height: 56,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back_ios_new, color: Colors.white, size: 20),
            onPressed: _handleBackAction,
          ),
          const Text(
            'Reel AI Editor Bot',
            style: TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),
          TextButton(
            onPressed: () {
              _chatAudioPlayer?.stop();
              Navigator.pop(context, {
                'clips': _clips,
                'texts': _texts,
                'stickers': _stickers,
                'positions': _positions,
                'stickerStartTimes': _stickerStartTimes,
                'stickerDurations': _stickerDurations,
                'stickerScales': _stickerScales,
                'selectedAudioName': _selectedAudioName,
                'selectedAudioArtist': _selectedAudioArtist,
                'selectedAudioImageUrl': _selectedAudioImageUrl,
                'selectedAudioUrl': _selectedAudioUrl,
                'audioTrimStart': _audioTrimStart,
                'audioVideoStart': _audioVideoStart,
                'audioTrimDuration': _musicTrimLengthSec,
                'chatAudioDurationMs': _chatAudioDurationMs,
              });
            },
            child: const Text('Apply', style: TextStyle(color: Colors.greenAccent, fontWeight: FontWeight.bold, fontSize: 14)),
          ),
        ],
      ),
    );

    Widget previewContent = _buildPreviewContent(isVideoType);

    final double screenHeight = MediaQuery.of(context).size.height;
    final double activeSheetHeight = _currentSheetSize * screenHeight;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, dynamic result) {
        if (didPop) return;
        _handleBackAction();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        resizeToAvoidBottomInset: true,
        body: Stack(
        children: [
          // 1. Dynamic Video/Image Preview centered card (scales dynamically as sheet is dragged)
          Positioned(
            top: statusBarHeight + 56,
            left: 16,
            right: 16,
            bottom: activeSheetHeight + 8,
            child: Center(
              child: AspectRatio(
                aspectRatio: 9 / 16,
                child: GestureDetector(
                  onTap: _togglePlayPause,
                  child: Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFF0F0F10),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Colors.white10, width: 0.5),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: previewContent,
                  ),
                ),
              ),
            ),
          ),

          // 2. Transparent Floating App Bar on top
          Positioned(
            top: statusBarHeight,
            left: 0,
            right: 0,
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [Colors.black.withOpacity(0.6), Colors.transparent],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
              ),
              child: headerAppBar,
            ),
          ),

          // 3. Draggable Scrollable Chat Bottom Sheet
          Positioned.fill(
            child: DraggableScrollableSheet(
              controller: _sheetController,
              initialChildSize: 0.58,
              minChildSize: 0.20,
              maxChildSize: 0.58,
              snap: true,
              snapSizes: const [0.20, 0.58],
              expand: false,
              shouldCloseOnMinExtent: false,
              builder: (BuildContext context, ScrollController scrollController) {
                _activeScrollController = scrollController;
                return LayoutBuilder(
                  builder: (context, constraints) {
                    final double sheetHeight = constraints.maxHeight;
                    final bool showChatLogs = sheetHeight > 250;

                    return Container(
                      decoration: BoxDecoration(
                        color: const Color(0xFF141416).withOpacity(0.95),
                        borderRadius: const BorderRadius.only(
                          topLeft: Radius.circular(16),
                          topRight: Radius.circular(16),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.5),
                            blurRadius: 10,
                            offset: const Offset(0, -3),
                          )
                        ],
                      ),
                      child: Column(
                        children: [
                          // Chat logs scroll area (always active to keep scrollController connected)
                          Expanded(
                            child: ListView(
                              controller: scrollController,
                              physics: const ClampingScrollPhysics(),
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                              children: [
                                // Drag Handle (inside ListView so dragging it triggers sheet slide)
                                Center(
                                  child: Container(
                                    margin: const EdgeInsets.only(bottom: 12),
                                    width: 40,
                                    height: 4,
                                    decoration: BoxDecoration(
                                      color: Colors.white30,
                                      borderRadius: BorderRadius.circular(2),
                                    ),
                                  ),
                                ),

                                // Chat messages (rendered if expanded)
                                // Chat messages & Timeline Preview (rendered if expanded)
                                if (showChatLogs && _messages.isNotEmpty) ...[
                                  _buildChatMessage(_messages.first),
                                  _buildTimelinePreviewStrip(),
                                  ..._messages.skip(1).map((msg) => _buildChatMessage(msg)),
                                ],
                              ],
                            ),
                          ),

                          // Suggestion Chips (dynamically swaps to units selection when trim duration needs clarification)
                          Container(
                            color: const Color(0xFF1C1C1E),
                            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
                            child: SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: _buildSuggestionChipsList(),
                              ),
                            ),
                          ),

                          // Bottom Input Bar (uses safe padding bottom)
                          Container(
                            color: const Color(0xFF1C1C1E),
                            padding: EdgeInsets.only(
                              left: 16,
                              right: 16,
                              top: 8,
                              bottom: 8 + (MediaQuery.of(context).padding.bottom > 0 ? 6 : 0),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: _inputController,
                                    style: const TextStyle(color: Colors.white, fontSize: 14),
                                    maxLines: null,
                                    minLines: 1,
                                    keyboardType: TextInputType.multiline,
                                    textInputAction: TextInputAction.newline,
                                    decoration: InputDecoration(
                                      hintText: 'Ask AI Editor to trim, style text or add stickers...',
                                      hintStyle: const TextStyle(color: Colors.white30, fontSize: 13),
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(24),
                                        borderSide: BorderSide.none,
                                      ),
                                      fillColor: const Color(0xFF2C2C2E),
                                      filled: true,
                                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                IconButton(
                                  icon: const Icon(Icons.send_rounded, color: Color(0xFF007AFF)),
                                  onPressed: () => _sendMessage(_inputController.text),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    ),
    );
  }

  Widget _buildPreviewContent(bool isVideo) {
    if (_clips.isEmpty) {
      return const Center(child: CircularProgressIndicator(color: Colors.white38));
    }

    final activeClip = _clips[_currentPlayingClipIndex];
    Widget background;
    if (isVideo && _isPlayerInitialized && _videoController != null) {
      background = SizedBox.expand(
        child: FittedBox(
          fit: BoxFit.cover,
          child: SizedBox(
            width: _videoController!.value.size.width,
            height: _videoController!.value.size.height,
            child: VideoPlayer(_videoController!),
          ),
        ),
      );
    } else {
      if (activeClip.isVideo) {
        if (activeClip.thumbnailBytes != null) {
          background = Image.memory(activeClip.thumbnailBytes!, fit: BoxFit.cover);
        } else {
          background = const Center(child: CircularProgressIndicator(color: Colors.white38));
        }
      } else {
        if (activeClip.mediaPath != null) {
          background = Image.file(File(activeClip.mediaPath!), fit: BoxFit.cover);
        } else if (activeClip.mockUrl != null) {
          background = Image.network(activeClip.mockUrl!, fit: BoxFit.cover);
        } else {
          background = const Center(child: CircularProgressIndicator(color: Colors.white38));
        }
      }
    }

    if (activeClip.colorFilter != null) {
      background = ColorFiltered(
        colorFilter: activeClip.colorFilter!,
        child: background,
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final h = constraints.maxHeight;

        return Stack(
          fit: StackFit.expand,
          children: [
            background,
            if (_activeTransitionType != null && _transitionProgress > 0.0)
              Positioned.fill(
                child: IgnorePointer(
                  child: _buildTransitionOverlayWidget(_activeTransitionType!, _transitionProgress),
                ),
              ),
            if (((_showAlignmentGrid && _aligningItemIndex != null) || (_showSizeGrid && _resizingItemIndex != null))) () {
              Offset? pos;
              double factorX = 1.0;
              double factorY = 1.0;
              if (_showAlignmentGrid) {
                if (_aligningItemType == 'text' && _aligningItemIndex! < _texts.length) {
                  pos = _texts[_aligningItemIndex!].position;
                } else if (_aligningItemType == 'sticker' && _aligningItemIndex! < _positions.length) {
                  pos = _positions[_aligningItemIndex!];
                  factorX = 1.0 / 350.0;
                  factorY = 1.0 / 220.0;
                }
              } else if (_showSizeGrid) {
                if (_resizingItemType == 'text' && _resizingItemIndex! < _texts.length) {
                  pos = _texts[_resizingItemIndex!].position;
                } else if (_resizingItemType == 'sticker' && _resizingItemIndex! < _positions.length) {
                  pos = _positions[_resizingItemIndex!];
                  factorX = 1.0 / 350.0;
                  factorY = 1.0 / 220.0;
                }
              }
              if (pos != null) {
                final double lineX = (pos.dx * factorX * w).clamp(0.0, w);
                final double lineY = (pos.dy * factorY * h).clamp(0.0, h);
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onPanDown: (details) {
                    if (!_showAlignmentGrid) return;
                    final double dx = (details.localPosition.dx / w).clamp(0.0, 1.0);
                    final double dy = (details.localPosition.dy / h).clamp(0.0, 1.0);
                    setState(() {
                      if (_aligningItemType == 'text') {
                        _texts[_aligningItemIndex!].position = Offset(dx, dy);
                      } else if (_aligningItemType == 'sticker') {
                        _positions[_aligningItemIndex!] = Offset(dx * 350.0, dy * 220.0);
                      }
                    });
                  },
                  onPanUpdate: (details) {
                    if (!_showAlignmentGrid) return;
                    final double dx = (details.localPosition.dx / w).clamp(0.0, 1.0);
                    final double dy = (details.localPosition.dy / h).clamp(0.0, 1.0);
                    setState(() {
                      if (_aligningItemType == 'text') {
                        _texts[_aligningItemIndex!].position = Offset(dx, dy);
                      } else if (_aligningItemType == 'sticker') {
                        _positions[_aligningItemIndex!] = Offset(dx * 350.0, dy * 220.0);
                      }
                    });
                  },
                  child: Stack(
                    children: [
                      // Graph Rule of Thirds
                      Positioned(
                        left: w / 3,
                        top: 0,
                        bottom: 0,
                        width: 0.5,
                        child: Container(color: Colors.white24),
                      ),
                      Positioned(
                        left: 2 * w / 3,
                        top: 0,
                        bottom: 0,
                        width: 0.5,
                        child: Container(color: Colors.white24),
                      ),
                      Positioned(
                        left: 0,
                        right: 0,
                        top: h / 3,
                        height: 0.5,
                        child: Container(color: Colors.white24),
                      ),
                      Positioned(
                        left: 0,
                        right: 0,
                        top: 2 * h / 3,
                        height: 0.5,
                        child: Container(color: Colors.white24),
                      ),
                      // Active alignment crosshair indicators
                      Positioned(
                        left: lineX - 0.75,
                        top: 0,
                        bottom: 0,
                        width: 1.5,
                        child: Container(
                          color: const Color(0xFFFFD60A),
                        ),
                      ),
                      Positioned(
                        left: 0,
                        right: 0,
                        top: lineY - 0.75,
                        height: 1.5,
                        child: Container(
                          color: const Color(0xFFFFD60A),
                        ),
                      ),
                    ],
                  ),
                );
              }
              return const SizedBox.shrink();
            }(),
            if (isVideo && _videoController != null && !_videoController!.value.isPlaying)
              IgnorePointer(
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.5),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.play_arrow_rounded,
                      color: Colors.white,
                      size: 40,
                    ),
                  ),
                ),
              ),
            // Render Text Clips
            ..._texts.map((tc) {
              final double durationTotalMs = _getTotalReelDuration().inMilliseconds.toDouble();
              final double progressMs = _playbackProgress * durationTotalMs;
              final double startMs = tc.startTime.inMilliseconds.toDouble();
              final double endMs = startMs + tc.duration.inMilliseconds.toDouble();
              if (progressMs < startMs || progressMs > endMs) {
                return const SizedBox.shrink();
              }

              final double x = (tc.position.dx * w).clamp(0.0, w);
              final double y = (tc.position.dy * h).clamp(0.0, h);
              return Positioned(
                left: x,
                top: y,
                child: Container(
                  padding: tc.hasBackground ? const EdgeInsets.symmetric(horizontal: 6, vertical: 2) : EdgeInsets.zero,
                  decoration: tc.hasBackground 
                      ? BoxDecoration(
                          color: Colors.black.withOpacity(0.55),
                          borderRadius: BorderRadius.circular(4),
                        )
                      : null,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minWidth: 40, maxWidth: (w - x - 16).clamp(120.0, w)),
                    child: Text(
                      tc.text,
                      textAlign: tc.alignment,
                      style: TextStyle(
                        color: tc.color,
                        fontSize: (tc.fontSize * (h / 450.0)).clamp(8.0, 75.0),
                        fontFamily: tc.fontFamily,
                        fontWeight: tc.fontFamily == 'Bold' ? FontWeight.bold : FontWeight.normal,
                        shadows: tc.effect == 'Neon' 
                            ? [Shadow(color: tc.color.withOpacity(0.8), blurRadius: 10)]
                            : tc.effect == 'Shadow'
                                ? [const Shadow(color: Colors.black54, offset: Offset(2, 2), blurRadius: 4)]
                                : null,
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
            // Render Stickers
            ...List.generate(_stickers.length, (idx) {
              final sticker = _stickers[idx];
              final pos = _positions[idx];

              if (idx < _stickerStartTimes.length && idx < _stickerDurations.length) {
                final double durationTotalMs = _getTotalReelDuration().inMilliseconds.toDouble();
                final double progressMs = _playbackProgress * durationTotalMs;
                final startMs = _stickerStartTimes[idx].inMilliseconds;
                final endMs = startMs + _stickerDurations[idx].inMilliseconds;
                if (progressMs < startMs || progressMs > endMs) {
                  return const SizedBox.shrink();
                }
              }

              final double x = (pos.dx * (w / 350.0)).clamp(0.0, w);
              final double y = (pos.dy * (h / 220.0)).clamp(0.0, h);
              final double scaleVal = idx < _stickerScales.length ? _stickerScales[idx] : 1.0;
              final List<String> emojis = ['🔥', '✨', '😂', '👑', '😎', '🎉', '🌟', '💖', '🎬', '☕'];
              final bool isEmoji = emojis.contains(sticker);
              return Positioned(
                left: x,
                top: y,
                child: Transform.scale(
                  scale: scaleVal,
                  child: isEmoji
                      ? Text(
                          sticker,
                          style: const TextStyle(fontSize: 28),
                        )
                      : _buildPhysicalSticker(sticker),
                ),
              );
            }),
          ],
        );
      },
    );
  }

  Duration _getTotalReelDuration() {
    Duration total = Duration.zero;
    for (final clip in _clips) {
      total += clip.timelineDuration;
    }
    return total == Duration.zero ? const Duration(seconds: 15) : total;
  }

  Widget _buildChatMessage(Map<String, String> msg) {
    if (msg['type'] == 'color_picker') {
      return _buildColorPickerWidget();
    }
    if (msg['type'] == 'sticker_picker') {
      return _buildStickerPickerWidget();
    }
    if (msg['type'] == 'alignment_pad') {
      return _buildAlignmentPadWidget();
    }
    if (msg['type'] == 'size_slider') {
      return _buildSizeSliderWidget();
    }
    if (msg['type'] == 'music_trimmer') {
      return _buildMusicTrimmerWidget();
    }

    final isAi = msg['sender'] == 'ai';
    return Align(
      alignment: isAi ? Alignment.centerLeft : Alignment.centerRight,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: isAi ? const Color(0xFF2C2C2E) : const Color(0xFF007AFF),
          borderRadius: BorderRadius.circular(16).copyWith(
            topLeft: isAi ? const Radius.circular(0) : const Radius.circular(16),
            topRight: isAi ? const Radius.circular(16) : const Radius.circular(0),
          ),
        ),
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.75),
        child: Text(
          msg['text']!,
          style: const TextStyle(color: Colors.white, fontSize: 13, height: 1.4),
        ),
      ),
    );
  }

    Duration _getCurrentPlayheadTime() {
    Duration elapsed = Duration.zero;
    for (int i = 0; i < _currentPlayingClipIndex; i++) {
      if (i < _clips.length) {
        elapsed += _clips[i].timelineDuration;
      }
    }
    if (_videoController != null && _videoController!.value.isInitialized) {
      if (_currentPlayingClipIndex < _clips.length) {
        final clip = _clips[_currentPlayingClipIndex];
        final pos = _videoController!.value.position;
        if (pos > clip.trimStart) {
          elapsed += (pos - clip.trimStart);
        }
      }
    } else {
      if (_currentPlayingClipIndex < _clips.length) {
        final clip = _clips[_currentPlayingClipIndex];
        elapsed += Duration(milliseconds: (clip.timelineDuration.inMilliseconds * _playbackProgress).toInt());
      }
    }
    return elapsed;
  }

  void _onTimelineScroll() {
    if (!_timelineScrollController.hasClients || _isProgrammaticScroll) return;

    if (_isPlaying) {
      _togglePlayPause();
    }

    final double offset = _timelineScrollController.offset;
    final double targetSeconds = offset / _pixelsPerSecond;
    final int targetMs = (targetSeconds * 1000.0).round().clamp(0, _getTotalReelDuration().inMilliseconds);
    _seekTimeline(Duration(milliseconds: targetMs));
  }

  void _seekTimeline(Duration targetTime) {
    final Duration totalDuration = _getTotalReelDuration();
    if (targetTime >= totalDuration) {
      targetTime = Duration.zero;
      if (_timelineScrollController.hasClients) {
        _isProgrammaticScroll = true;
        _timelineScrollController.jumpTo(0.0);
        _isProgrammaticScroll = false;
      }
    }

    setState(() {
      final int ms = targetTime.inMilliseconds.clamp(0, totalDuration.inMilliseconds);
      _playheadTime = Duration(milliseconds: ms);
    });

    int clipIndex = 0;
    Duration accumulated = Duration.zero;
    for (int i = 0; i < _clips.length; i++) {
      final clip = _clips[i];
      if (targetTime >= accumulated && targetTime <= accumulated + clip.timelineDuration) {
        clipIndex = i;
        break;
      }
      accumulated += clip.timelineDuration;
    }

    final clip = _clips.isNotEmpty && clipIndex < _clips.length ? _clips[clipIndex] : null;
    if (clip != null) {
      final elapsedInClip = _playheadTime - accumulated;
      final bool isSameSource = _videoController != null && _currentPlayingClipIndex == clipIndex;

      if (_currentPlayingClipIndex != clipIndex) {
        setState(() {
          _currentPlayingClipIndex = clipIndex;
          _isPlayerInitialized = false;
        });
      }

      final String pathStr = clip.mediaPath?.toLowerCase() ?? '';
      final bool isPhoto = pathStr.endsWith('.jpg') || pathStr.endsWith('.jpeg') || pathStr.endsWith('.png') || 
          pathStr.endsWith('.webp') || pathStr.endsWith('.gif') || pathStr.endsWith('.heic') || pathStr.endsWith('.heif');

      if (!isPhoto) {
        final targetSourceMs = clip.trimStart.inMilliseconds + elapsedInClip.inMilliseconds;
        if (isSameSource && _videoController != null && _videoController!.value.isInitialized) {
          _videoController!.seekTo(Duration(milliseconds: targetSourceMs));
          setState(() {
            _playbackProgress = (targetSourceMs - clip.trimStart.inMilliseconds) / clip.timelineDuration.inMilliseconds;
          });
        } else {
          _playClipAtIndex(clipIndex, seekTime: elapsedInClip, play: false).then((_) {
            if (_videoController != null && _videoController!.value.isInitialized) {
              _videoController!.seekTo(Duration(milliseconds: targetSourceMs));
            }
          });
        }
      } else {
        if (_videoController != null) {
          _videoController!.pause();
          _videoController!.dispose();
          _videoController = null;
        }
        setState(() {
          _playbackProgress = (elapsedInClip.inMilliseconds / clip.timelineDuration.inMilliseconds).clamp(0.0, 1.0);
          _isPlayerInitialized = true;
        });
      }
    }

    if (_chatAudioPlayer != null && _selectedAudioUrl != null && _selectedAudioUrl!.isNotEmpty) {
      final double elapsedMs = _playheadTime.inMilliseconds.toDouble();
      final double audioStartMs = _audioVideoStart * 1000.0;
      final double audioEndMs = (_audioVideoStart + _musicTrimLengthSec) * 1000.0;
      final bool inRange = elapsedMs >= audioStartMs && elapsedMs <= audioEndMs;

      if (inRange) {
        final double elapsedInAudio = elapsedMs - audioStartMs;
        final double maxSeekableMs = _chatAudioDurationMs - (_musicTrimLengthSec * 1000.0);
        final double calculatedTrimStartMs = _audioTrimStart * (maxSeekableMs > 0 ? maxSeekableMs : 0.0);
        final double targetPosMs = calculatedTrimStartMs + elapsedInAudio;
        _chatAudioPlayer?.seek(Duration(milliseconds: targetPosMs.round())).catchError((_) {});
      } else {
        if (_isChatAudioPlaying) {
          _chatAudioPlayer?.pause().catchError((_) {});
          setState(() {
            _isChatAudioPlaying = false;
          });
        }
      }
    }
  }

  bool get _isPlaying => (_videoController != null && _videoController!.value.isPlaying) ||
                         (_photoPlaybackTimer != null && _photoPlaybackTimer!.isActive);

  String _formatDuration(Duration duration) {
    String minutes = duration.inMinutes.toString();
    String seconds = (duration.inSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  Widget _buildTimelinePreviewStrip() {
    if (_clips.isEmpty) return const SizedBox.shrink();

    // Create audioClips dynamically from single audio state
    final List<AudioClip> audioClips = [];
    if (_selectedAudioName != null && _selectedAudioName!.isNotEmpty) {
      audioClips.add(AudioClip(
        id: 'ai_audio',
        audioName: _selectedAudioName!,
        artistName: _selectedAudioArtist ?? '',
        imageUrl: _selectedAudioImageUrl,
        audioUrl: _selectedAudioUrl ?? '',
        startTime: Duration(milliseconds: (_audioVideoStart * 1000).toInt()),
        sourceDuration: const Duration(seconds: 300), // dummy
        trimStart: Duration(milliseconds: (_audioTrimStart * 1000).toInt()),
        duration: Duration(milliseconds: (_musicTrimLengthSec * 1000).toInt()),
        audioPlayer: _chatAudioPlayer ?? AudioPlayer(),
      ));
    }

    final double rulerHeight = 32.0; // 28 + 4
    final double videoHeight = 52.0; // 48 + 4
    final double textTracksHeight = _texts.isEmpty ? 36.0 : (_texts.length * 36.0);
    final double audioTracksHeight = audioClips.isEmpty ? 36.0 : (audioClips.length * 36.0);
    final double timelineHeight = rulerHeight + videoHeight + textTracksHeight + audioTracksHeight;

    return Container(
      margin: const EdgeInsets.only(bottom: 16, top: 4),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: const Color(0xFF1C1C1E),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white10, width: 0.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              'Active Timeline Highlight',
              style: TextStyle(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.bold),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            child: Row(
              children: [
                GestureDetector(
                  onTap: _togglePlayPause,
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
                      '${_formatDuration(_playheadTime)} / ${_formatDuration(_getTotalReelDuration())}',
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
          const SizedBox(height: 8),
          SizedBox(
            height: timelineHeight,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 50,
                  color: Colors.transparent,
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
                              _isVideoMuted = !_isVideoMuted;
                              _videoController?.setVolume(_isVideoMuted ? 0.0 : 1.0);
                            });
                          },
                          child: Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: const Color(0xFF202126),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(
                              _isVideoMuted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                              color: Colors.white,
                              size: 20,
                            ),
                          ),
                        ),
                      ),
                      if (_texts.isEmpty) ...[
                        Container(
                          height: 36,
                          alignment: Alignment.center,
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
                      ] else ...[
                        for (int i = 0; i < _texts.length; i++) ...[
                          Container(
                            height: 36,
                            alignment: Alignment.center,
                            child: GestureDetector(
                              onTap: () {
                                setState(() {
                                  _selectedTextClipId = _texts[i].id;
                                  _selectedVideoClipId = null;
                                  _selectedAudioClipId = null;
                                });
                              },
                              child: Container(
                                width: 38,
                                height: 28,
                                decoration: BoxDecoration(
                                  color: _selectedTextClipId == _texts[i].id ? const Color(0xFFFFD60A) : const Color(0xFF202126),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Icon(
                                  Icons.text_fields_rounded,
                                  color: _selectedTextClipId == _texts[i].id ? Colors.black : Colors.white,
                                  size: 16,
                                ),
                              ),
                            ),
                          ),
                        ]
                      ],
                      if (audioClips.isEmpty) ...[
                        Container(
                          height: 36,
                          alignment: Alignment.center,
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
                      ] else ...[
                        for (int i = 0; i < audioClips.length; i++) ...[
                          Container(
                            height: 36,
                            alignment: Alignment.center,
                            child: GestureDetector(
                              onTap: () {
                                setState(() {
                                  _selectedAudioClipId = audioClips[i].id;
                                  _selectedVideoClipId = null;
                                  _selectedTextClipId = null;
                                });
                              },
                              child: Container(
                                width: 38,
                                height: 28,
                                decoration: BoxDecoration(
                                  color: _selectedAudioClipId == audioClips[i].id ? const Color(0xFFFFD60A) : const Color(0xFF202126),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Icon(
                                  Icons.music_note_rounded,
                                  color: _selectedAudioClipId == audioClips[i].id ? Colors.black : Colors.white,
                                  size: 16,
                                ),
                              ),
                            ),
                          ),
                        ]
                      ],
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
                              if (_texts.isEmpty)
                                _buildAddTextPlaceholder()
                              else
                                ..._texts.asMap().entries.map((e) => Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _buildTextTrackLayer(e.value, e.key),
                                    const SizedBox(height: 4),
                                  ],
                                )),
                              if (audioClips.isEmpty)
                                _buildAddAudioPlaceholder()
                              else
                                ...audioClips.asMap().entries.map((e) => Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _buildAudioTrackLayer(e.value, e.key),
                                    const SizedBox(height: 4),
                                  ],
                                )),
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
        ],
      ),
    );
  }

  Widget _buildTimelineRuler() {
    final double durationSeconds = _getTotalReelDuration().inMilliseconds / 1000.0;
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

  Widget _buildVideoTrackRow() {
    final List<Widget> rowItems = [];
    rowItems.add(const SizedBox(width: 60.0));
    final int clipCount = _clips.length;
    double clipAccumulatedLeft = 60.0;
    double selectedClipLeft = 60.0;
    double selectedClipWidth = 0.0;
    VideoClip? selectedClip;
    double selectedClipHandleWidth = 16.0;

    final int selectedIndex = _clips.indexWhere((c) => c.id == _selectedVideoClipId);

    for (int i = 0; i < clipCount; i++) {
      final clip = _clips[i];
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
                  width: 48,
                  height: 48,
                  margin: const EdgeInsets.symmetric(horizontal: 0.5),
                  color: Colors.white.withOpacity(0.04),
                  child: clip.thumbnailBytes != null
                      ? (clip.colorFilter != null
                          ? ColorFiltered(
                              colorFilter: clip.colorFilter!,
                              child: Image.memory(clip.thumbnailBytes!, width: 48, height: 48, fit: BoxFit.cover),
                            )
                          : Image.memory(clip.thumbnailBytes!, width: 48, height: 48, fit: BoxFit.cover))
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
            setState(() {
              _selectedVideoClipId = clip.id;
              _selectedAudioClipId = null;
              _selectedTextClipId = null;
            });
            _playClipAtIndex(i);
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

    final List<Widget> overlayWidgets = [];
    final bool isPlayingVideo = _videoController != null && _videoController!.value.isPlaying;

    if (selectedClip != null && !isPlayingVideo) {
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
                Positioned(
                  left: 0,
                  top: 0,
                  bottom: 0,
                  width: selectedClipHandleWidth - 2.5,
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
                Positioned(
                  right: 0,
                  top: 0,
                  bottom: 0,
                  width: selectedClipHandleWidth - 2.5,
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

      if (shouldShow && !isPlayingVideo) {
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
        final clip = _clips[i];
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

  Widget _buildMidAddSeparator(int insertIndex) {
    if (insertIndex < 0 || insertIndex > _clips.length) {
      return const SizedBox(width: 8);
    }
    final bool isEndBoundary = insertIndex == _clips.length;
    final clip = isEndBoundary ? null : _clips[insertIndex];
    final transition = clip?.transition;
    final bool hasTransition = insertIndex > 0 && transition != null && transition.type != TransitionType.none;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        if (insertIndex > 0 && insertIndex < _clips.length) {
          _openTransitionSelectorSheet(insertIndex);
        }
      },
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

  Widget _buildAudioTrackLayer(AudioClip clip, int index) {
    final bool isSelected = _selectedAudioClipId == clip.id && !(_videoController != null && _videoController!.value.isPlaying);
    final double timelineWidth = (_getTotalReelDuration().inMilliseconds / 1000.0) * _pixelsPerSecond;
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
                setState(() {
                  _selectedAudioClipId = clip.id;
                  _selectedVideoClipId = null;
                  _selectedTextClipId = null;
                });
              },
              child: Container(
                decoration: BoxDecoration(
                  color: const Color(0xFFC000FF).withOpacity(isSelected ? 0.3 : 0.15),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: isSelected ? const Color(0xFFFFD60A) : const Color(0xFFC000FF).withOpacity(0.4),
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
                          const Icon(
                            Icons.music_note_rounded,
                            color: Color(0xFFE4A0FF),
                            size: 14,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              clip.audioName,
                              style: const TextStyle(color: Color(0xFFE4A0FF), fontSize: 9, fontWeight: FontWeight.bold, overflow: TextOverflow.ellipsis),
                            ),
                          ),
                        ],
                      ),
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
    final bool isSelected = _selectedTextClipId == clip.id && !(_videoController != null && _videoController!.value.isPlaying);
    final double timelineWidth = (_getTotalReelDuration().inMilliseconds / 1000.0) * _pixelsPerSecond;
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
                setState(() {
                  _selectedTextClipId = clip.id;
                  _selectedVideoClipId = null;
                  _selectedAudioClipId = null;
                });
              },
              child: Container(
                decoration: BoxDecoration(
                  color: const Color(0xFF007AFF).withOpacity(isSelected ? 0.3 : 0.15),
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

  Widget _buildAddTextPlaceholder() {
    final double timelineWidth = (_getTotalReelDuration().inMilliseconds / 1000.0) * _pixelsPerSecond;
    return Container(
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
    );
  }

  Widget _buildAddAudioPlaceholder() {
    final double timelineWidth = (_getTotalReelDuration().inMilliseconds / 1000.0) * _pixelsPerSecond;
    return Container(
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
    );
  }Future<void> _pickAndInsertClip(int index, bool isVideo) async {
    try {
      final picker = ImagePicker();
      String? path;
      Duration sourceDuration = const Duration(seconds: 3);

      if (isVideo) {
        final XFile? picked = await picker.pickVideo(
          source: ImageSource.gallery,
          maxDuration: const Duration(minutes: 5),
        );
        if (picked == null) {
          setState(() {
            _insertCustomTimeSeconds = null;
            _pendingInsertIndex = null;
            _messages.add({
              'sender': 'ai',
              'text': 'Selection canceled. Let me know what else you would like to edit!'
            });
          });
          _scrollToBottom();
          return;
        }
        path = picked.path;

        final probe = VideoPlayerController.file(File(path));
        try {
          await probe.initialize();
          sourceDuration = probe.value.duration;
        } catch (_) {}
        probe.dispose();
      } else {
        final XFile? picked = await picker.pickImage(
          source: ImageSource.gallery,
        );
        if (picked == null) {
          setState(() {
            _insertCustomTimeSeconds = null;
            _pendingInsertIndex = null;
            _messages.add({
              'sender': 'ai',
              'text': 'Selection canceled. Let me know what else you would like to edit!'
            });
          });
          _scrollToBottom();
          return;
        }
        path = picked.path;
      }

      if (path == null) return;

      final newClip = VideoClip(
        id: 'clip_${DateTime.now().millisecondsSinceEpoch}',
        mediaPath: path,
        sourceDuration: sourceDuration,
        trimStart: Duration.zero,
        trimEnd: sourceDuration,
        thumbnailBytes: null,
      );

      if (_insertCustomTimeSeconds != null && index < _clips.length) {
        final double seconds = _insertCustomTimeSeconds!;
        setState(() {
          _insertCustomTimeSeconds = null;
        });

        double cumulative = 0;
        for (int i = 0; i < index; i++) {
          cumulative += _clips[i].timelineDuration.inMilliseconds / 1000.0;
        }
        final double relativeOffset = seconds - cumulative;

        if (relativeOffset > 0 && relativeOffset < (_clips[index].timelineDuration.inMilliseconds / 1000.0)) {
          final firstHalf = _clips[index];
          final oldTrimEnd = firstHalf.trimEnd;
          final firstHalfNewEnd = firstHalf.trimStart + Duration(milliseconds: (relativeOffset * 1000).toInt());

          final secondHalf = VideoClip(
            id: 'clip_${DateTime.now().millisecondsSinceEpoch}_split',
            mediaPath: firstHalf.mediaPath,
            mockUrl: firstHalf.mockUrl,
            thumbnailBytes: firstHalf.thumbnailBytes,
            sourceDuration: firstHalf.sourceDuration,
            trimStart: firstHalf.trimStart + Duration(milliseconds: (relativeOffset * 1000).toInt()),
            trimEnd: oldTrimEnd,
            speed: firstHalf.speed,
            colorFilter: firstHalf.colorFilter,
            filterName: firstHalf.filterName,
          );

          setState(() {
            firstHalf.trimEnd = firstHalfNewEnd;
            _clips.insert(index + 1, newClip);
            _clips.insert(index + 2, secondHalf);
          });
        } else {
          setState(() {
            _clips.insert(index, newClip);
          });
        }
      } else {
        setState(() {
          final idx = index.clamp(0, _clips.length);
          _clips.insert(idx, newClip);
        });
      }

      setState(() {
        _messages.add({
          'sender': 'ai',
          'text': 'Done! Successfully added the new ${isVideo ? "video" : "image"} clip to your timeline. 🎬'
        });
      });
      _scrollToBottom();

      if (index == 0) {
        _initializePreviewPlayer();
      }
    } catch (e) {
      print('_pickAndInsertClip error: $e');
    }
  }

  Widget _buildSuggestionChip(String label, String command) {
    return ActionChip(
      backgroundColor: const Color(0xFF2C2C2E),
      label: Text(label, style: const TextStyle(color: Colors.white70, fontSize: 11)),
      onPressed: () => _sendMessage(command),
    );
  }

  Widget _buildColorPickerWidget() {
    final activeText = _texts.isNotEmpty ? _texts.last : null;
    if (activeText == null) return const SizedBox.shrink();

    Color currentColor = HSVColor.fromAHSV(1.0, _hue, _saturation, _brightness).toColor();

    final List<Color> presets = [
      Colors.white,
      Colors.black,
      Colors.red,
      Colors.orange,
      Colors.yellow,
      Colors.green,
      Colors.blue,
      Colors.purple,
    ];

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF1C1C1E),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white10, width: 0.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Customize Text Color',
            style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Icon(Icons.colorize_rounded, color: Colors.white54, size: 20),
              ...presets.map((color) {
                final isSelected = currentColor.value == color.value;
                return GestureDetector(
                  onTap: () {
                    final hsv = HSVColor.fromColor(color);
                    setState(() {
                      _hue = hsv.hue;
                      _saturation = hsv.saturation;
                      _brightness = hsv.value;
                      activeText.color = color;
                    });
                  },
                  child: Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: isSelected ? Colors.white : Colors.transparent,
                        width: 2.0,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.3),
                          blurRadius: 2,
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ],
          ),
          const SizedBox(height: 16),
          _buildColorSliderRow('H', _hue, 0.0, 360.0, (val) {
            setState(() {
              _hue = val;
              activeText.color = HSVColor.fromAHSV(1.0, _hue, _saturation, _brightness).toColor();
            });
          }, LinearGradient(
            colors: List.generate(360, (index) => HSVColor.fromAHSV(1.0, index.toDouble(), 1.0, 1.0).toColor()),
          )),
          const SizedBox(height: 12),
          _buildColorSliderRow('S', _saturation, 0.0, 1.0, (val) {
            setState(() {
              _saturation = val;
              activeText.color = HSVColor.fromAHSV(1.0, _hue, _saturation, _brightness).toColor();
            });
          }, LinearGradient(
            colors: [
              HSVColor.fromAHSV(1.0, _hue, 0.0, _brightness).toColor(),
              HSVColor.fromAHSV(1.0, _hue, 1.0, _brightness).toColor(),
            ],
          )),
          const SizedBox(height: 12),
          _buildColorSliderRow('B', _brightness, 0.0, 1.0, (val) {
            setState(() {
              _brightness = val;
              activeText.color = HSVColor.fromAHSV(1.0, _hue, _saturation, _brightness).toColor();
            });
          }, LinearGradient(
            colors: [
              Colors.black,
              HSVColor.fromAHSV(1.0, _hue, _saturation, 1.0).toColor(),
            ],
          )),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => _sendMessage('done color'),
              child: const Text('Apply Color ✅', style: TextStyle(color: Colors.greenAccent, fontWeight: FontWeight.bold, fontSize: 12)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildColorSliderRow(String label, double value, double min, double max, ValueChanged<double> onChanged, Gradient trackGradient) {
    return Row(
      children: [
        SizedBox(
          width: 16,
          child: Text(
            label,
            style: const TextStyle(color: Colors.white54, fontSize: 11, fontWeight: FontWeight.bold),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Container(
            height: 12,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(6),
              gradient: trackGradient,
            ),
            child: SliderTheme(
              data: SliderThemeData(
                trackHeight: 12,
                activeTrackColor: Colors.transparent,
                inactiveTrackColor: Colors.transparent,
                thumbColor: Colors.white,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
              ),
              child: Slider(
                value: value,
                min: min,
                max: max,
                onChanged: onChanged,
              ),
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _buildSuggestionChipsList() {
    if (_waitingForMusicTrimLength) {
      return [
        _buildSuggestionChip('5 Seconds ⏱️', '5'),
        const SizedBox(width: 8),
        _buildSuggestionChip('10 Seconds ⏱️', '10'),
        const SizedBox(width: 8),
        _buildSuggestionChip('15 Seconds ⏱️', '15'),
      ];
    }

    if (_waitingForMusicTrimChoice) {
      return [
        _buildSuggestionChip('Trim Audio ✂️', 'trim music'),
        const SizedBox(width: 8),
        _buildSuggestionChip('Keep Full Song ⏭️', 'keep full song'),
      ];
    }

    if (_waitingForMusicVideoStartChoice) {
      return [
        _buildSuggestionChip('Start at 0s ⏱️', '0'),
        const SizedBox(width: 8),
        _buildSuggestionChip('Start at 2s ⏱️', '2'),
        const SizedBox(width: 8),
        _buildSuggestionChip('Start at 5s ⏱️', '5'),
      ];
    }

    if (_waitingForStickerDurationType) {
      return [
        _buildSuggestionChip('Total Duration ⏳', 'total duration'),
        const SizedBox(width: 8),
        _buildSuggestionChip('Start & End Times 🕒', 'start end times'),
      ];
    }

    if (_waitingForStickerStartTime) {
      return [
        _buildSuggestionChip('Start at 0s ⏱️', '0'),
        const SizedBox(width: 8),
        _buildSuggestionChip('Start at 2s ⏱️', '2'),
        const SizedBox(width: 8),
        _buildSuggestionChip('Start at 5s ⏱️', '5'),
      ];
    }

    if (_waitingForStickerEndTime) {
      final defaultEnd = (_tempStickerStartTime ?? 0.0) + 5.0;
      return [
        _buildSuggestionChip('Show for 3s (End: ${(_tempStickerStartTime ?? 0.0) + 3}s) ⏱️', '${(_tempStickerStartTime ?? 0.0) + 3}'),
        const SizedBox(width: 8),
        _buildSuggestionChip('Show for 5s (End: ${defaultEnd}s) ⏱️', '$defaultEnd'),
      ];
    }

    if (_waitingForTextActionChoice) {
      return [
        _buildSuggestionChip('Write New ✍️', 'write new'),
        const SizedBox(width: 8),
        _buildSuggestionChip('Edit Existing ✏️', 'edit existing'),
      ];
    }

    if (_waitingForTextChoice) {
      if (_texts.isEmpty) return [];
      return [
        ...List.generate(_texts.length, (idx) => [
          _buildSuggestionChip('Text ${idx + 1}: "${_texts[idx].text}" ✏️', 'text ${idx + 1}'),
          const SizedBox(width: 8),
        ]).expand((x) => x).toList()..removeLast()
      ];
    }

    if (_waitingForAlignmentItemChoice) {
      final List<Widget> chips = [];
      for (int i = 0; i < _texts.length; i++) {
        chips.add(_buildSuggestionChip('Text ${i + 1}: "${_texts[i].text}" 💬', 'text ${i + 1}'));
        chips.add(const SizedBox(width: 8));
      }
      for (int i = 0; i < _stickers.length; i++) {
        chips.add(_buildSuggestionChip('Sticker ${i + 1}: ${_stickers[i]} 🤤', 'sticker ${i + 1}'));
        chips.add(const SizedBox(width: 8));
      }
      if (chips.isNotEmpty) {
        chips.removeLast();
      }
      return chips;
    }

    if (_waitingForSizeItemChoice) {
      final List<Widget> chips = [];
      for (int i = 0; i < _texts.length; i++) {
        chips.add(_buildSuggestionChip('Text ${i + 1}: "${_texts[i].text}" 💬', 'text ${i + 1}'));
        chips.add(const SizedBox(width: 8));
      }
      for (int i = 0; i < _stickers.length; i++) {
        chips.add(_buildSuggestionChip('Sticker ${i + 1}: ${_stickers[i]} 🤤', 'sticker ${i + 1}'));
        chips.add(const SizedBox(width: 8));
      }
      if (chips.isNotEmpty) {
        chips.removeLast();
      }
      return chips;
    }

    if (_waitingForTrimStartTime) {
      return [
        _buildSuggestionChip('Start at 0s ⏱️', '0'),
        const SizedBox(width: 8),
        _buildSuggestionChip('Start at 2s ⏱️', '2'),
        const SizedBox(width: 8),
        _buildSuggestionChip('Start at 5s ⏱️', '5'),
      ];
    }

    if (_waitingForTrimEndTime) {
      final double startVal = _tempTrimStartTime ?? 0.0;
      return [
        _buildSuggestionChip('End at ${startVal + 3}s (3s Trim) ⏱️', '${startVal + 3}'),
        const SizedBox(width: 8),
        _buildSuggestionChip('End at ${startVal + 5}s (5s Trim) ⏱️', '${startVal + 5}'),
        const SizedBox(width: 8),
        _buildSuggestionChip('End at ${startVal + 10}s (10s Trim) ⏱️', '${startVal + 10}'),
      ];
    }

    if (_waitingForTextDurationType) {
      return [
        _buildSuggestionChip('Total Duration ⏳', 'total duration'),
        const SizedBox(width: 8),
        _buildSuggestionChip('Start & End Times 🕒', 'start end times'),
      ];
    }

    if (_waitingForTextDurationNumber) {
      return [
        _buildSuggestionChip('3 Seconds ⏱️', '3'),
        const SizedBox(width: 8),
        _buildSuggestionChip('5 Seconds ⏱️', '5'),
        const SizedBox(width: 8),
        _buildSuggestionChip('10 Seconds ⏱️', '10'),
      ];
    }

    if (_tempTextDurationValue != null) {
      return [
        _buildSuggestionChip('Seconds ⏱️', 'duration seconds'),
        const SizedBox(width: 8),
        _buildSuggestionChip('Minutes ⏳', 'duration minutes'),
        const SizedBox(width: 8),
        _buildSuggestionChip('Hours ⏰', 'duration hours'),
      ];
    }

    if (_waitingForTextStartTime) {
      return [
        _buildSuggestionChip('Start at 0s ⏱️', '0'),
        const SizedBox(width: 8),
        _buildSuggestionChip('Start at 2s ⏱️', '2'),
        const SizedBox(width: 8),
        _buildSuggestionChip('Start at 5s ⏱️', '5'),
      ];
    }

    if (_waitingForTextEndTime) {
      final defaultEnd = (_tempTextStartTime ?? 0.0) + 5.0;
      return [
        _buildSuggestionChip('Show for 3s (End: ${(_tempTextStartTime ?? 0.0) + 3}s) ⏱️', '${(_tempTextStartTime ?? 0.0) + 3}'),
        const SizedBox(width: 8),
        _buildSuggestionChip('Show for 5s (End: ${defaultEnd}s) ⏱️', '$defaultEnd'),
      ];
    }

    if (_pendingTrimNumber != null) {
      return [
        _buildSuggestionChip('${_pendingTrimNumber} Seconds ⏱️', '${_pendingTrimNumber} seconds'),
        const SizedBox(width: 8),
        _buildSuggestionChip('${_pendingTrimNumber} Minutes ⏳', '${_pendingTrimNumber} minutes'),
        const SizedBox(width: 8),
        _buildSuggestionChip('${_pendingTrimNumber} Hours ⏰', '${_pendingTrimNumber} hours'),
      ];
    }

    if (_waitingForStyleChoice) {
      final lastMsg = _messages.isNotEmpty ? _messages.last['text'] ?? '' : '';
      if (lastMsg.contains('animation')) {
        return [
          _buildSuggestionChip('Fade 🌫️', 'fade'),
          const SizedBox(width: 8),
          _buildSuggestionChip('Scale 🔎', 'scale'),
          const SizedBox(width: 8),
          _buildSuggestionChip('Typewriter ⌨️', 'typewriter'),
          const SizedBox(width: 8),
          _buildSuggestionChip('None ❌', 'none'),
        ];
      } else if (lastMsg.contains('font family')) {
        return [
          _buildSuggestionChip('Roboto 📱', 'roboto'),
          const SizedBox(width: 8),
          _buildSuggestionChip('Classic 🏛️', 'classic'),
          const SizedBox(width: 8),
          _buildSuggestionChip('Bold 🔤', 'bold'),
          const SizedBox(width: 8),
          _buildSuggestionChip('Handwritten ✍️', 'handwritten'),
          const SizedBox(width: 8),
          _buildSuggestionChip('Modern 📱', 'modern'),
        ];
      } else if (lastMsg.contains('background')) {
        return [
          _buildSuggestionChip('Enable Bg 🔳', 'enable bg'),
          const SizedBox(width: 8),
          _buildSuggestionChip('Disable Bg ❌', 'disable bg'),
        ];
      } else if (lastMsg.contains('alignment')) {
        return [
          _buildSuggestionChip('Left ⬅️', 'left'),
          const SizedBox(width: 8),
          _buildSuggestionChip('Center ⏺️', 'center'),
          const SizedBox(width: 8),
          _buildSuggestionChip('Right ➡️', 'right'),
        ];
      } else {
        return [
          _buildSuggestionChip('Color 🎨', 'color'),
          const SizedBox(width: 8),
          _buildSuggestionChip('Duration/Timing ⏱️', 'duration'),
          const SizedBox(width: 8),
          _buildSuggestionChip('Animation 🎬', 'animation'),
          const SizedBox(width: 8),
          _buildSuggestionChip('Font 🔤', 'font'),
          const SizedBox(width: 8),
          _buildSuggestionChip('Background 🔳', 'background'),
          const SizedBox(width: 8),
          _buildSuggestionChip('Alignment ↕️', 'alignment'),
          const SizedBox(width: 8),
          _buildSuggestionChip('Size 📏', 'size'),
          const SizedBox(width: 8),
          _buildSuggestionChip('Done ✅', 'done'),
        ];
      }
    }

    if (_waitingForTrimClipChoice || _waitingForFilterClipChoice) {
      if (_clips.isEmpty) return [];
      return List.generate(_clips.length, (idx) => [
        _buildSuggestionChip('Clip ${idx + 1} 🎬', 'clip ${idx + 1}'),
        const SizedBox(width: 8),
      ]).expand((x) => x).toList()..removeLast();
    }

    if (_waitingForInsertLocation) {
      return [
        _buildSuggestionChip('Start of Video 🟥', 'start'),
        const SizedBox(width: 8),
        _buildSuggestionChip('End of Video 🟦', 'end'),
        const SizedBox(width: 8),
        _buildSuggestionChip('Middle / Custom Time 🟧', 'middle'),
      ];
    }

    if (_waitingForCustomTime) {
      return [
        _buildSuggestionChip('2 Seconds ⏱️', '2'),
        const SizedBox(width: 8),
        _buildSuggestionChip('5 Seconds ⏱️', '5'),
        const SizedBox(width: 8),
        _buildSuggestionChip('10 Seconds ⏱️', '10'),
      ];
    }

    if (_pendingInsertIndex != null) {
      return [
        _buildSuggestionChip('Video 🎥', 'video'),
        const SizedBox(width: 8),
        _buildSuggestionChip('Picture 📷', 'picture'),
      ];
    }

    if (_filterSelectedConfirmation) {
      return [
        _buildSuggestionChip('Done ✅', 'done'),
        const SizedBox(width: 8),
        _buildSuggestionChip('Change Filter 🔄', 'change'),
      ];
    }

    if (_showingFilterOptions) {
      return [
        ..._filterDefinitions.entries.expand((entry) => [
          _buildSuggestionChip(entry.value['name'] as String, 'apply ${entry.key} filter'),
          const SizedBox(width: 8),
        ]),
        _buildSuggestionChip('Back 🔙', 'back'),
      ];
    }

    return [
      _buildSuggestionChip('Trim ✂️', 'trim'),
      const SizedBox(width: 8),
      _buildSuggestionChip('AI Filters 🪄', 'filters'),
      const SizedBox(width: 8),
      _buildSuggestionChip('Add Clip ➕', 'add clip'),
      const SizedBox(width: 8),
      _buildSuggestionChip('Write Text ✍️', 'write'),
      const SizedBox(width: 8),
      _buildSuggestionChip('Make Bold 🔤', 'change font to Bold'),
      const SizedBox(width: 8),
      _buildSuggestionChip('Add Bg 🔳', 'enable text background'),
      const SizedBox(width: 8),
      _buildSuggestionChip('Add sticker 🤤', 'add sticker 🤤'),
      const SizedBox(width: 8),
      _buildSuggestionChip('Alignment 🎯', 'alignment'),
      const SizedBox(width: 8),
      _buildSuggestionChip('Size 📏', 'size'),
      const SizedBox(width: 8),
      _buildSuggestionChip('Music 🎵', 'music'),
      const SizedBox(width: 8),
      _buildSuggestionChip('Reset edits 🔄', 'reset edits'),
      const SizedBox(width: 8),
      _buildSuggestionChip('Clear chat 🗑️', 'clear chat'),
    ];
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

  Widget _buildStickerPickerWidget() {
    final List<String> stickers = [
      '🍔', '🍕', '🍟', '🌭', '🌮', 
      '🍣', '🍜', '🥟', '🥐', '🥞', 
      '🍩', '🍰', '🍦', '🍪', '🍿', 
      '🍓', '🍑', '🥑', '🧋', '🧀'
    ];

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF1C1C1E),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white10, width: 0.8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Select Animated Food Sticker 🤤',
                style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
              ),
              IconButton(
                icon: const Icon(Icons.close, color: Colors.white54, size: 18),
                onPressed: () {
                  setState(() {
                    _messages.removeWhere((m) => m['type'] == 'sticker_picker');
                  });
                },
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
              ),
            ],
          ),
          const SizedBox(height: 12),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: stickers.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 5,
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
              childAspectRatio: 1.0,
            ),
            itemBuilder: (context, idx) {
              final emoji = stickers[idx];
              return AnimatedStickerItem(
                emoji: emoji,
                onTap: () {
                  setState(() {
                    _stickers.add(emoji);
                    _positions.add(const Offset(150, 180));
                    _stickerStartTimes.add(Duration.zero);
                    _stickerDurations.add(const Duration(seconds: 4));
                    _stickerScales.add(1.0);
                    _messages.removeWhere((m) => m['type'] == 'sticker_picker');
                    _waitingForStickerDurationType = true;
                    _messages.add({
                      'sender': 'ai',
                      'text': 'Sticker added! Would you like to customize the sticker display timing by specifying its Total Duration, or its exact Start & End times?',
                    });
                  });
                  _scrollToBottom();
                  _saveChatHistory();
                },
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildAlignmentPadWidget() {
    if (_aligningItemIndex == null) {
      return const SizedBox.shrink();
    }

    double currentX = 0.5;
    double currentY = 0.5;
    String displaySymbol = '📍';

    if (_aligningItemType == 'text' && _aligningItemIndex! < _texts.length) {
      final pos = _texts[_aligningItemIndex!].position;
      currentX = pos.dx;
      currentY = pos.dy;
      displaySymbol = '💬';
    } else if (_aligningItemType == 'sticker' && _aligningItemIndex! < _positions.length) {
      final pos = _positions[_aligningItemIndex!];
      currentX = pos.dx / 350.0;
      currentY = pos.dy / 220.0;
      displaySymbol = _stickers[_aligningItemIndex!];
    }

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF1C1C1E),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          const Text(
            'Alignment Control Pad',
            style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          const Text(
            'Drag the icon inside the 9:16 box to position on screen:',
            style: TextStyle(color: Colors.white54, fontSize: 10),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          GestureDetector(
            onPanUpdate: (details) {
              final double dx = (details.localPosition.dx / 135.0).clamp(0.0, 1.0);
              final double dy = (details.localPosition.dy / 240.0).clamp(0.0, 1.0);
              setState(() {
                if (_aligningItemType == 'text') {
                  _texts[_aligningItemIndex!].position = Offset(dx, dy);
                } else if (_aligningItemType == 'sticker') {
                  _positions[_aligningItemIndex!] = Offset(dx * 350.0, dy * 220.0);
                }
              });
            },
            onPanDown: (details) {
              final double dx = (details.localPosition.dx / 135.0).clamp(0.0, 1.0);
              final double dy = (details.localPosition.dy / 240.0).clamp(0.0, 1.0);
              setState(() {
                if (_aligningItemType == 'text') {
                  _texts[_aligningItemIndex!].position = Offset(dx, dy);
                } else if (_aligningItemType == 'sticker') {
                  _positions[_aligningItemIndex!] = Offset(dx * 350.0, dy * 220.0);
                }
              });
            },
            child: Container(
              width: 135,
              height: 240,
              decoration: BoxDecoration(
                color: Colors.black.withOpacity(0.4),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFFFD60A).withOpacity(0.5), width: 1.5),
              ),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Center(
                    child: Container(
                      width: 1,
                      color: Colors.white10,
                    ),
                  ),
                  Center(
                    child: Container(
                      height: 1,
                      color: Colors.white10,
                    ),
                  ),
                  Positioned(
                    left: currentX * 135.0 - 15.0,
                    top: currentY * 240.0 - 15.0,
                    child: Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFD60A),
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.5),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        displaySymbol,
                        style: const TextStyle(fontSize: 14),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          ElevatedButton(
            onPressed: () {
              setState(() {
                _showAlignmentGrid = false;
                _aligningItemIndex = null;
                _aligningItemType = null;
                _messages.add({
                  'sender': 'ai',
                  'text': 'Alignment complete! I have saved the item position. 🎯'
                });
              });
              _scrollToBottom();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFFFD60A),
              foregroundColor: Colors.black,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            ),
            child: const Text('Done Aligning 🎯', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Widget _buildSizeSliderWidget() {
    if (_resizingItemIndex == null || _resizingItemType == null) {
      return const SizedBox.shrink();
    }

    double currentValue = 1.0;
    double minVal = 0.4;
    double maxVal = 4.0;
    String displaySymbol = '📍';
    String itemName = '';

    if (_resizingItemType == 'text' && _resizingItemIndex! < _texts.length) {
      final tc = _texts[_resizingItemIndex!];
      currentValue = tc.fontSize;
      minVal = 8.0;
      maxVal = 80.0;
      displaySymbol = '💬';
      itemName = 'Text ${_resizingItemIndex! + 1}: "${tc.text}"';
    } else if (_resizingItemType == 'sticker' && _resizingItemIndex! < _stickerScales.length) {
      currentValue = _stickerScales[_resizingItemIndex!];
      minVal = 0.4;
      maxVal = 4.0;
      displaySymbol = _stickers[_resizingItemIndex!];
      itemName = 'Sticker ${_resizingItemIndex! + 1}: $displaySymbol';
    }

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF1C1C1E),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(
            'Size Adjustment: $displaySymbol',
            style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          Text(
            itemName,
            style: const TextStyle(color: Colors.white54, fontSize: 11),
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Small 🔎', style: TextStyle(color: Colors.white30, fontSize: 11)),
              Expanded(
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    activeTrackColor: const Color(0xFF007AFF),
                    inactiveTrackColor: Colors.white10,
                    thumbColor: Colors.white,
                    overlayColor: const Color(0xFF007AFF).withAlpha(32),
                    valueIndicatorColor: const Color(0xFF007AFF),
                    valueIndicatorTextStyle: const TextStyle(color: Colors.white, fontSize: 10),
                  ),
                  child: Slider(
                    value: currentValue.clamp(minVal, maxVal),
                    min: minVal,
                    max: maxVal,
                    divisions: 100,
                    label: _resizingItemType == 'text' 
                        ? '${currentValue.toStringAsFixed(0)} px' 
                        : '${currentValue.toStringAsFixed(1)}x',
                    onChanged: (val) {
                      setState(() {
                        if (_resizingItemType == 'text') {
                          _texts[_resizingItemIndex!].fontSize = val;
                        } else {
                          _stickerScales[_resizingItemIndex!] = val;
                        }
                      });
                    },
                  ),
                ),
              ),
              const Text('Big 📢', style: TextStyle(color: Colors.white30, fontSize: 11)),
            ],
          ),
          const SizedBox(height: 8),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF2C2C2E),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () {
              setState(() {
                _showSizeGrid = false;
                _resizingItemIndex = null;
                _resizingItemType = null;
                _messages.add({
                  'sender': 'ai',
                  'text': 'Done! Updated the item size successfully. 📏',
                });
              });
              _scrollToBottom();
              _saveChatHistory();
            },
            child: const Text('Done Sizing 📏', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Future<void> _playChatAudio(String url, {Duration? position}) async {
    if (url.isEmpty || _chatAudioPlayer == null) {
      debugPrint('LOGCAT_DEBUG_Music playChatAudio ignored: url is empty or player is null');
      return;
    }
    debugPrint('LOGCAT_DEBUG_Music playChatAudio requested. URL: $url, position: $position');
    setState(() {
      _isChatAudioPlaying = true;
    });

    final isLocalFile = !url.startsWith('http://') && !url.startsWith('https://');
    debugPrint('LOGCAT_DEBUG_Music isLocalFile: $isLocalFile');
    if (isLocalFile) {
      try {
        debugPrint('LOGCAT_DEBUG_Music Playing local file: $url');
        await _chatAudioPlayer!.play(DeviceFileSource(url), position: position).catchError((e) {
          debugPrint('LOGCAT_DEBUG_Music play local file error callback: $e');
        });
      } catch (e) {
        debugPrint('LOGCAT_DEBUG_Music Error playing local chat audio: $e');
      }
      return;
    }

    try {
      final tempDir = Directory.systemTemp.path;
      final fileName = 'audio_cache_${url.hashCode}.mp3';
      final file = File('$tempDir/$fileName');

      if (file.existsSync() && file.lengthSync() > 1000) {
        debugPrint('LOGCAT_DEBUG_Music Cache hit! Playing from cached file: ${file.path}');
        await _chatAudioPlayer!.play(DeviceFileSource(file.path), position: position).catchError((e) {
          debugPrint('LOGCAT_DEBUG_Music play cached file error callback: $e');
        });
      } else {
        debugPrint('LOGCAT_DEBUG_Music Cache miss! Playing directly from URL: $url');
        await _chatAudioPlayer!.play(UrlSource(url), position: position).catchError((e) {
          debugPrint('LOGCAT_DEBUG_Music play UrlSource error callback: $e');
        });
        
        debugPrint('LOGCAT_DEBUG_Music Starting background download to cache: $url');
        http.get(Uri.parse(url)).timeout(const Duration(seconds: 30)).then((response) async {
          if (response.statusCode == 200) {
            await file.writeAsBytes(response.bodyBytes);
            debugPrint('LOGCAT_DEBUG_Music Background download completed and saved. Path: ${file.path}, Size: ${file.lengthSync()} bytes');
          } else {
            debugPrint('LOGCAT_DEBUG_Music Background download failed. Status code: ${response.statusCode}');
          }
        }).catchError((e) {
          debugPrint('LOGCAT_DEBUG_Music Background download error: $e');
        });
      }
    } catch (e) {
      debugPrint('LOGCAT_DEBUG_Music Exception in playChatAudio: $e. Playing via UrlSource fallback');
      if (!mounted) return;
      await _chatAudioPlayer!.play(UrlSource(url), position: position).catchError((err) {
        debugPrint('LOGCAT_DEBUG_Music play UrlSource fallback error callback: $err');
      });
    }
  }

  void _openMusicSelectorSheet() {
    String searchQuery = '';
    List<Map<String, dynamic>> apiSongs = [];
    List<Map<String, dynamic>> localSongs = [];
    String sheetSourceMode = 'Online'; // 'Online' or 'Media'
    bool isLoading = false;
    bool isLoadingLocal = false;

    Future<void> fetchSongs(String query, StateSetter setModalState) async {
      setModalState(() {
        isLoading = true;
      });
      try {
        final term = query.trim().isEmpty ? 'anirudh' : query.trim();
        final url = Uri.parse('http://aruvi.thirai.net/api/search?q=${Uri.encodeComponent(term)}&page=1&limit=30');
        final response = await http.get(url).timeout(const Duration(seconds: 4));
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
                fetchedList.add({
                  'audioName': title,
                  'artistName': artist,
                  'imageUrl': imageUrl.isNotEmpty ? imageUrl : 'https://images.unsplash.com/photo-1514525253161-7a46d19cd819?w=300',
                  'audioUrl': audioUrl,
                });
              }
            }
            setModalState(() {
              apiSongs = fetchedList;
              isLoading = false;
            });
            return;
          }
        }
      } catch (e) {
        debugPrint('Error searching Aruvi music: $e');
      }
      setModalState(() {
        isLoading = false;
      });
    }

    Future<void> fetchLocalSongs(StateSetter setModalState) async {
      setModalState(() {
        isLoadingLocal = true;
      });
      final List<Map<String, dynamic>> tempLocalList = [];
      
      // Request proper storage permissions using permission_handler
      try {
        if (Platform.isAndroid) {
          final statusAudio = await Permission.audio.request();
          final statusStorage = await Permission.storage.request();
          debugPrint('Audio permission: $statusAudio, Storage permission: $statusStorage');
        }
      } catch (e) {
        debugPrint('Error requesting permissions: $e');
      }

      try {
        final PermissionState ps = await PhotoManager.requestPermissionExtend(
          requestOption: const PermissionRequestOption(
            androidPermission: AndroidPermission(
              type: RequestType.audio,
              mediaLocation: false,
            ),
          ),
        );
        if (ps.isAuth) {
          final List<AssetPathEntity> paths = await PhotoManager.getAssetPathList(
            type: RequestType.audio,
          );
          for (var path in paths) {
            try {
              final List<AssetEntity> list = await path.getAssetListRange(start: 0, end: 100);
              for (final asset in list) {
                final file = await asset.file;
                if (file != null) {
                  final title = (asset.title != null && asset.title!.isNotEmpty) ? asset.title! : 'Local Audio Track';
                  final minutes = (asset.duration / 60).floor();
                  final seconds = (asset.duration % 60).toString().padLeft(2, '0');
                  tempLocalList.add({
                    'audioName': title,
                    'artistName': 'Local Storage • $minutes:$seconds',
                    'imageUrl': '',
                    'audioUrl': file.path,
                  });
                }
              }
            } catch (e) {
              debugPrint('Error getting local audio: $e');
            }
          }
        }
      } catch (e) {
        debugPrint('Error fetching photo manager audio: $e');
      }

      // Direct directory scanning fallback for Android
      try {
        if (Platform.isAndroid) {
          final List<String> foldersToScan = [
            '/storage/emulated/0/Download',
            '/storage/emulated/0/Music',
            '/storage/emulated/0/Ringtones',
            '/storage/emulated/0/Android/media/com.whatsapp/WhatsApp/Media/WhatsApp Audio',
            '/storage/emulated/0/WhatsApp/Media/WhatsApp Audio',
          ];
          for (final folderPath in foldersToScan) {
            final dir = Directory(folderPath);
            if (dir.existsSync()) {
              try {
                final List<FileSystemEntity> entities = dir.listSync(recursive: true);
                for (final entity in entities) {
                  if (entity is File) {
                    final name = entity.path.split('/').last;
                    final ext = name.split('.').last.toLowerCase();
                    if (['mp3', 'm4a', 'wav', 'aac', 'ogg'].contains(ext)) {
                      // Avoid duplicates
                      if (!tempLocalList.any((s) => s['audioUrl'] == entity.path)) {
                        tempLocalList.add({
                          'audioName': name,
                          'artistName': 'Local File • ${folderPath.split('/').last}',
                          'imageUrl': '',
                          'audioUrl': entity.path,
                        });
                      }
                    }
                  }
                }
              } catch (e) {
                debugPrint('Error scanning folder $folderPath: $e');
              }
            }
          }
        }
      } catch (e) {
        debugPrint('Error during fallback file scan: $e');
      }

      setModalState(() {
        localSongs = tempLocalList;
        isLoadingLocal = false;
      });
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF141518),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (modalContext) {
        return StatefulBuilder(
          builder: (context, setModalState) {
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
                    'Background Music 🎵',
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
                          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
                          decoration: BoxDecoration(
                            color: sheetSourceMode == 'Online' ? const Color(0xFFFFD60A) : const Color(0xFF24252A),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.cloud_outlined, size: 16, color: sheetSourceMode == 'Online' ? Colors.black : Colors.white70),
                              const SizedBox(width: 6),
                              Text(
                                'Online',
                                style: TextStyle(
                                  color: sheetSourceMode == 'Online' ? Colors.black : Colors.white70,
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 16),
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
                          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
                          decoration: BoxDecoration(
                            color: sheetSourceMode == 'Media' ? const Color(0xFFFFD60A) : const Color(0xFF24252A),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.phone_android_outlined, size: 16, color: sheetSourceMode == 'Media' ? Colors.black : Colors.white70),
                              const SizedBox(width: 6),
                              Text(
                                'Media',
                                style: TextStyle(
                                  color: sheetSourceMode == 'Media' ? Colors.black : Colors.white70,
                                  fontSize: 13,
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
                        },
                        onSubmitted: (val) {
                          fetchSongs(val, setModalState);
                        },
                        decoration: InputDecoration(
                          hintText: 'Search songs on Aruvi API...',
                          hintStyle: const TextStyle(color: Colors.white38, fontSize: 14),
                          prefixIcon: const Icon(Icons.search, color: Colors.white54, size: 20),
                          suffixIcon: IconButton(
                            icon: const Icon(Icons.arrow_forward, color: Colors.white70, size: 18),
                            onPressed: () {
                              fetchSongs(searchQuery, setModalState);
                            },
                          ),
                          border: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(vertical: 10),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (isLoading)
                      const Expanded(
                        child: Center(
                          child: CircularProgressIndicator(color: Colors.white38),
                        ),
                      )
                    else
                      Expanded(
                        child: ListView.builder(
                          itemCount: displaySongs.length,
                          itemBuilder: (context, index) {
                            final song = displaySongs[index];
                            return ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: Image.network(
                                  song['imageUrl'] ?? '',
                                  width: 48,
                                  height: 48,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => Container(
                                    width: 48,
                                    height: 48,
                                    color: Colors.white12,
                                    child: const Icon(Icons.music_note, color: Colors.white54, size: 20),
                                  ),
                                ),
                              ),
                              title: Text(
                                song['audioName'] ?? '',
                                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 14),
                              ),
                              subtitle: Text(
                                song['artistName'] ?? '',
                                style: const TextStyle(color: Colors.white54, fontSize: 12),
                              ),
                              trailing: const Icon(Icons.add_circle_outline, color: Colors.white54),
                              onTap: () {
                                Navigator.pop(modalContext);
                                _selectMusicTrack(song);
                              },
                            );
                          },
                        ),
                      ),
                  ] else ...[
                    if (isLoadingLocal)
                      const Expanded(
                        child: Center(
                          child: CircularProgressIndicator(color: Colors.white38),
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
                                ),
                              )
                            ],
                          ),
                        ),
                      )
                    else
                      Expanded(
                        child: ListView.builder(
                          itemCount: localSongs.length,
                          itemBuilder: (context, index) {
                            final song = localSongs[index];
                            return ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: Container(
                                width: 48,
                                height: 48,
                                decoration: BoxDecoration(
                                  color: Colors.white12,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: const Icon(Icons.music_note, color: Colors.white70, size: 20),
                              ),
                              title: Text(
                                song['audioName'] ?? '',
                                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 14),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Text(
                                song['artistName'] ?? '',
                                style: const TextStyle(color: Colors.white54, fontSize: 12),
                              ),
                              trailing: const Icon(Icons.add_circle_outline, color: Colors.white54),
                              onTap: () {
                                Navigator.pop(modalContext);
                                _selectMusicTrack(song);
                              },
                            );
                          },
                        ),
                      ),
                  ],
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _selectMusicTrack(Map<String, dynamic> song) {
    setState(() {
      _selectedAudioName = song['audioName'];
      _selectedAudioArtist = song['artistName'];
      _selectedAudioImageUrl = song['imageUrl'];
      _selectedAudioUrl = song['audioUrl'];
      _audioTrimStart = 0.0;
      _audioVideoStart = 0.0;

      // Add user selection message
      _messages.add({
        'sender': 'user',
        'text': 'Selected track "${song['audioName']}" 🎵',
      });
      _waitingForMusicTrimChoice = true;
      _messages.add({
        'sender': 'ai',
        'text': 'Excellent track choice! 🎵 Would you like to trim/cut the audio track, or keep the full song?',
      });
    });
    _scrollToBottom();
    _saveChatHistory();
  }

  Widget _buildMusicTrimmerWidget() {
    if (_selectedAudioUrl == null) return const SizedBox.shrink();

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF1C1C1E),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.network(
                  _selectedAudioImageUrl ?? '',
                  width: 44,
                  height: 44,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => Container(
                    width: 44,
                    height: 44,
                    color: Colors.white12,
                    child: const Icon(Icons.music_note, color: Colors.white54, size: 20),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _selectedAudioName ?? '',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _selectedAudioArtist ?? '',
                      style: const TextStyle(color: Colors.white54, fontSize: 12),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: Icon(
                  _isChatAudioPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  color: Colors.white,
                ),
                onPressed: () {
                  if (_isChatAudioPlaying) {
                    _chatAudioPlayer?.pause();
                  } else {
                    final maxSeekableMs = _chatAudioDurationMs - (_musicTrimLengthSec * 1000);
                    final startMs = (_audioTrimStart * (maxSeekableMs > 0 ? maxSeekableMs : 0)).round();
                    _playChatAudio(_selectedAudioUrl!, position: Duration(milliseconds: startMs));
                  }
                },
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Text(
            'Audio Trim Start (Scroll/Slide to choose offset):',
            style: TextStyle(color: Colors.white70, fontSize: 12),
          ),
          const SizedBox(height: 12),
          // Custom crop trim window styled exactly like user screenshot
          LayoutBuilder(
            builder: (context, constraints) {
              return Container(
                height: 60,
                width: double.infinity,
                decoration: BoxDecoration(
                  color: Colors.black38,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.white10, width: 0.5),
                ),
                child: Stack(
                  children: [
                    // Simulated audio waveform bars
                    Positioned.fill(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: List.generate(35, (index) {
                            final heights = [15, 25, 35, 20, 10, 30, 45, 15, 25, 40, 20, 30, 10, 25, 35, 15, 20, 30, 45, 15, 25, 40, 20, 35, 10, 30, 25, 15, 40, 20, 30, 15, 25, 35, 20];
                            final h = heights[index % heights.length];
                            return Container(
                              width: 3,
                              height: h.toDouble(),
                              decoration: BoxDecoration(
                                color: Colors.white24,
                                borderRadius: BorderRadius.circular(1.5),
                              ),
                            );
                          }),
                        ),
                      ),
                    ),
                    // Draggable yellow selector frame & Playback see indicator
                    LayoutBuilder(
                      builder: (context, innerConstraints) {
                        final double trackWidth = innerConstraints.maxWidth;
                        final double totalAudioDurationSec = _chatAudioDurationMs > 0 ? _chatAudioDurationMs / 1000.0 : 30.0;
                        final double frameWidth = ((_musicTrimLengthSec / totalAudioDurationSec) * trackWidth).clamp(40.0, trackWidth);
                        
                        final double maxLeft = trackWidth - frameWidth;
                        final double currentLeft = _audioTrimStart * maxLeft;

                        final double currentPosSec = _chatAudioCurrentPosMs / 1000.0;
                        final double playPositionLeft = (currentPosSec / totalAudioDurationSec) * trackWidth;

                        return Stack(
                          children: [
                            // White playback see indicator vertical line
                            if (playPositionLeft >= 0 && playPositionLeft <= trackWidth)
                              Positioned(
                                left: playPositionLeft,
                                top: 0,
                                bottom: 0,
                                child: Container(
                                  width: 2,
                                  decoration: const BoxDecoration(
                                    color: Colors.white,
                                    boxShadow: [
                                      BoxShadow(color: Colors.white30, blurRadius: 4, spreadRadius: 1),
                                    ],
                                  ),
                                ),
                              ),
                            // Yellow trim crop frame
                            Positioned(
                              left: currentLeft,
                              top: 0,
                              bottom: 0,
                              width: frameWidth,
                              child: GestureDetector(
                                onHorizontalDragUpdate: (details) {
                                  setState(() {
                                    double newLeft = currentLeft + details.delta.dx;
                                    newLeft = newLeft.clamp(0.0, maxLeft);
                                    _audioTrimStart = maxLeft > 0 ? newLeft / maxLeft : 0.0;
                                    final maxSeekableMs = _chatAudioDurationMs - (_musicTrimLengthSec * 1000);
                                    final targetMs = (_audioTrimStart * (maxSeekableMs > 0 ? maxSeekableMs : 0)).round();
                                    _chatAudioPlayer?.seek(Duration(milliseconds: targetMs));
                                  });
                                },
                                child: Container(
                                  decoration: BoxDecoration(
                                    border: Border.symmetric(
                                      horizontal: BorderSide(color: const Color(0xFFFFD60A), width: 2.5),
                                    ),
                                    color: const Color(0xFFFFD60A).withOpacity(0.08),
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      // Left yellow thick vertical handle
                                      Container(
                                        width: 8,
                                        height: double.infinity,
                                        decoration: const BoxDecoration(
                                          color: Color(0xFFFFD60A),
                                          borderRadius: BorderRadius.only(
                                            topLeft: Radius.circular(4),
                                            bottomLeft: Radius.circular(4),
                                          ),
                                        ),
                                        child: const Center(
                                          child: Icon(Icons.drag_indicator, color: Colors.black, size: 10),
                                        ),
                                      ),
                                      // Right yellow thick vertical handle
                                      Container(
                                        width: 8,
                                        height: double.infinity,
                                        decoration: const BoxDecoration(
                                          color: Color(0xFFFFD60A),
                                          borderRadius: BorderRadius.only(
                                            topRight: Radius.circular(4),
                                            bottomRight: Radius.circular(4),
                                          ),
                                        ),
                                        child: const Center(
                                          child: Icon(Icons.drag_indicator, color: Colors.black, size: 10),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Start Offset: 0.0s', style: TextStyle(color: Colors.white30, fontSize: 10)),
              Text(
                'Trim Point: ${(_audioTrimStart * (_chatAudioDurationMs / 1000.0)).toStringAsFixed(1)}s',
                style: const TextStyle(color: Color(0xFFFFD60A), fontSize: 11, fontWeight: FontWeight.bold),
              ),
              Text(
                'End: ${((_audioTrimStart * (_chatAudioDurationMs - (_musicTrimLengthSec * 1000)) + (_musicTrimLengthSec * 1000)) / 1000.0).clamp(0.0, _chatAudioDurationMs / 1000.0).toStringAsFixed(1)}s',
                style: const TextStyle(color: Colors.white30, fontSize: 10),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Center(
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF34C759),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
              icon: const Icon(Icons.cut, size: 16),
              label: const Text('Done Cutting ✂️'),
              onPressed: () {
                _chatAudioPlayer?.pause();
                _sendMessage('done cutting');
              },
            ),
          ),
        ],
      ),
    );
  }
}

class AnimatedStickerItem extends StatefulWidget {
  final String emoji;
  final VoidCallback onTap;

  const AnimatedStickerItem({Key? key, required this.emoji, required this.onTap}) : super(key: key);

  @override
  State<AnimatedStickerItem> createState() => _AnimatedStickerItemState();
}

class _AnimatedStickerItemState extends State<AnimatedStickerItem> with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;
  late Animation<double> _rotationAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);

    _scaleAnimation = Tween<double>(begin: 0.93, end: 1.07).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );

    _rotationAnimation = Tween<double>(begin: -0.06, end: 0.06).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: widget.onTap,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          return Transform.scale(
            scale: _scaleAnimation.value,
            child: Transform.rotate(
              angle: _rotationAnimation.value,
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.06),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.white12, width: 0.8),
                ),
                alignment: Alignment.center,
                child: Text(
                  widget.emoji,
                  style: const TextStyle(fontSize: 28),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
