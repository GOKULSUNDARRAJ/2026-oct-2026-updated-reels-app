import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:video_player/video_player.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'home_screen.dart';
import 'edit_reel_screen.dart';
import 'edit_reel/models/edit_reel_models.dart';
import 'api_config.dart';
import 'package:path_provider/path_provider.dart';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'notification_service.dart';
import 'services/segment_playback_manager.dart';
import 'services/render_manager.dart';
import 'services/reel_upload_manager.dart';
import 'services/instagram_sync_service.dart';
import 'widgets/reel_text_overlay.dart';
import 'widgets/deal_creation_bottom_sheet.dart';
import 'screens/location_picker_screen.dart';
import 'audio_cache_manager.dart';

part 'publish_reel_deal_modal_part.dart';
part 'publish_reel_preview_part.dart';

class PublishReelScreen extends StatefulWidget {
  final String mediaPath;
  final bool isVideo;
  final String? filterName;
  final String? audioTitle;
  final String? audioUrl;
  final String? audioPath;
  final List<Map<String, dynamic>>? videoClips;
  final List<Map<String, dynamic>>? textClips;
  final List<Map<String, dynamic>>? audioClips;
  final List<String>? stickers;
  final List<Map<String, double>>? stickerPositions;
  final List<double>? stickerScales;
  final List<double>? stickerRotations;
  final int trimStartMs;
  final int trimEndMs;
  final bool isMuted;
  final double videoVolume;
  final double musicVolume;
  final int imageDurationMs;
  final String? coverPath;
  final Uint8List? thumbnailBytes;
  final String? draftId;
  final String? initialCaption;
  final Map<String, dynamic>? initialDeal;
  final String? initialLocation;
  final bool? initialAlsoShareToFeed;
  final bool isPostMode;
  final int? instagramPendingId;

  const PublishReelScreen({
    super.key,
    required this.mediaPath,
    required this.isVideo,
    this.filterName,
    this.audioTitle,
    this.audioUrl,
    this.audioPath,
    this.videoClips,
    this.textClips,
    this.audioClips,
    this.stickers,
    this.stickerPositions,
    this.stickerScales,
    this.stickerRotations,
    this.trimStartMs = 0,
    this.trimEndMs = 0,
    this.isMuted = false,
    this.videoVolume = 1.0,
    this.musicVolume = 1.0,
    this.imageDurationMs = 7000,
    this.coverPath,
    this.thumbnailBytes,
    this.draftId,
    this.initialCaption,
    this.initialDeal,
    this.initialLocation,
    this.initialAlsoShareToFeed,
    this.isPostMode = false,
    this.instagramPendingId,
  });

  @override
  State<PublishReelScreen> createState() => _PublishReelScreenState();
}

class _PublishReelScreenState extends State<PublishReelScreen> {
  final TextEditingController _captionController = TextEditingController();
  String? _selectedLocation;
  Map<String, dynamic>? _selectedDeal;
  bool _isDealEnabled = false;
  bool _allowComments = true;
  bool _allowLikes = true;
  bool _allowSharing = true;
  bool _isPublishing = false;
  final SegmentPlaybackManager _segmentPlayer = SegmentPlaybackManager();
  VideoPlayerController? _videoPlayerController;
  AudioPlayer? _previewAudioPlayer;
  bool _isVideoInitialized = false;
  bool _isCompiledVideoLoaded = false; // Prevents raw clip loading after compiled video is ready
  bool _alsoShareToFeed = true;
  String? _customCoverPath;
  Uint8List? _thumbnailBytes;
  bool _isPreviewPlaying = false;
  Timer? _publishImageTimer;

  List<Map<String, dynamic>> _videoClipsData = [];
  int _currentClipIndex = 0;
  List<Map<String, dynamic>> _audioClipsData = [];
  List<AudioPlayer> _audioPlayersList = [];

  List<String> _suggestedLocations = <String>[];
  bool _isLoadingLocations = true;

  Map<String, List<Map<String, String>>> _dynamicTemplatesByCategory = {};
  List<String> _dynamicMenuItems = [];
  bool _isLoadingAdminData = false;
  bool _hasFetchedAdminTemplates = false;

  Future<void> _loadDynamicLocations() async {
    try {
      final list = await loadDynamicLocationSuggestions(
        currentSelected: _selectedLocation,
      );
      if (!mounted) return;
      setState(() {
        _suggestedLocations = list;
        _isLoadingLocations = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoadingLocations = false;
        });
      }
    }
  }

  Future<void> _openLocationMapPicker() async {
    final picked = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (_) => BaltMapLocationPickerScreen(
          initialCity: _selectedLocation ?? '',
        ),
      ),
    );
    if (!mounted) return;
    if (picked != null && picked.trim().isNotEmpty) {
      final clean = picked.trim();
      setState(() {
        _selectedLocation = clean;
        _suggestedLocations.removeWhere(
          (e) => e.toLowerCase() == clean.toLowerCase(),
        );
        _suggestedLocations.insert(0, clean);
      });
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('last_selected_publish_location', clean);
      } catch (_) {}
    }
  }

  @override
  void initState() {
    super.initState();
    if (widget.initialCaption != null && widget.initialCaption!.isNotEmpty) {
      _captionController.text = widget.initialCaption!;
    }
    if (widget.initialDeal != null) {
      _selectedDeal = widget.initialDeal;
      _isDealEnabled = true;
    }
    if (widget.initialLocation != null) {
      _selectedLocation = widget.initialLocation;
    }
    if (widget.initialAlsoShareToFeed != null) {
      _alsoShareToFeed = widget.initialAlsoShareToFeed!;
    }
    _customCoverPath = widget.coverPath;
    _thumbnailBytes = widget.thumbnailBytes;
    if (backgroundExportNotifier.value != widget.mediaPath) {
      backgroundExportNotifier.value = null;
    }
    final rawClips = widget.videoClips;
    if (rawClips != null && rawClips.isNotEmpty) {
      _videoClipsData = List<Map<String, dynamic>>.from(rawClips);
    }
    if (widget.textClips != null) {
      for (final tc in widget.textClips!) {
        final startSec = ((tc['startTimeMs'] as num? ?? 0) / 1000.0);
        final durSec = ((tc['durationMs'] as num? ?? 4000) / 1000.0);
        debugPrint('[TextTrace] PREVIEW_INIT\nid=${tc['id']}\ntext="${tc['text']}"\nstartTime=${startSec.toStringAsFixed(2)}s\nduration=${durSec.toStringAsFixed(2)}s\nendTime=${(startSec + durSec).toStringAsFixed(2)}s');
      }
    }
    final bool hasAudio = (widget.audioUrl != null && widget.audioUrl!.isNotEmpty) ||
        (widget.audioPath != null && widget.audioPath!.isNotEmpty) ||
        (widget.audioClips != null && widget.audioClips!.isNotEmpty);
    final String previewVidPath = widget.mediaPath;
    final bool previewVidExists = previewVidPath.isNotEmpty && File(previewVidPath).existsSync();

    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicTrace] PREVIEW_SOURCE");
    debugPrint("LOGCAT_DEBUG_UPLOAD: videoPath = $previewVidPath");
    debugPrint("LOGCAT_DEBUG_UPLOAD: exists = $previewVidExists");

    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicTrace]");
    debugPrint("LOGCAT_DEBUG_UPLOAD: STAGE = PREVIEW");
    debugPrint("LOGCAT_DEBUG_UPLOAD: postId = none");
    debugPrint("LOGCAT_DEBUG_UPLOAD: isVideo = ${widget.isVideo}");
    debugPrint("LOGCAT_DEBUG_UPLOAD: hasSelectedMusic = $hasAudio");
    debugPrint("LOGCAT_DEBUG_UPLOAD: videoPath = $previewVidPath");
    debugPrint("LOGCAT_DEBUG_UPLOAD: videoExists = $previewVidExists");
    debugPrint("LOGCAT_DEBUG_UPLOAD: videoUrl = none");
    debugPrint("LOGCAT_DEBUG_UPLOAD: audioUrl = ${widget.audioUrl}");
    debugPrint("LOGCAT_DEBUG_UPLOAD: audioPath = ${widget.audioPath}");
    debugPrint("LOGCAT_DEBUG_UPLOAD: audioExists = ${(widget.audioPath != null && File(widget.audioPath!).existsSync()) || (widget.audioUrl != null && widget.audioUrl!.isNotEmpty)}");
    debugPrint("LOGCAT_DEBUG_UPLOAD: trimStartMs = ${widget.trimStartMs}");
    debugPrint("LOGCAT_DEBUG_UPLOAD: trimDurationMs = ${(widget.trimEndMs > widget.trimStartMs) ? (widget.trimEndMs - widget.trimStartMs) : widget.imageDurationMs}");
    debugPrint("LOGCAT_DEBUG_UPLOAD: videoVolume = ${widget.videoVolume}");
    debugPrint("LOGCAT_DEBUG_UPLOAD: musicVolume = ${widget.musicVolume}");
    debugPrint("LOGCAT_DEBUG_UPLOAD: isFinalComposited = false");

    debugPrint("LOGCAT_DEBUG_UPLOAD: [PendingVideoAudio] PREVIEW_SOURCE");
    debugPrint("LOGCAT_DEBUG_UPLOAD: videoPath = ${widget.mediaPath}");
    debugPrint("LOGCAT_DEBUG_UPLOAD: exists = ${File(widget.mediaPath).existsSync()}");
    // Do NOT autoplay video or audio — keep static cover until user explicitly taps to preview!
    _fetchAdminTemplatesAndMenuData();
    _loadDynamicLocations();
  }

  Future<void> _fetchAdminTemplatesAndMenuData() async {
    // Menu items and deal templates are not fetched from the backend.
    _dynamicTemplatesByCategory = {};
    _dynamicMenuItems = [];
    _hasFetchedAdminTemplates = false;
    _isLoadingAdminData = false;
  }

  void _initPreviewAudio() {
    // Publish screen is a static cover form — do not play audio in the background!
  }

  Future<void> _initVideoThumbnail() async {
    debugPrint("LOGCAT_DEBUG_FOR_EDIT: [PublishScreen] Initializing progressive video preview. Path: ${widget.mediaPath}, IsVideo: ${widget.isVideo}");

    final totalClips = (_videoClipsData.isNotEmpty) ? _videoClipsData.length : 1;
    final readyList = RenderManager.instance.readySegments;
    final masterPath = RenderManager.instance.preparedFinalPath;

    final initialList = List<String?>.filled(totalClips, null);
    for (int i = 0; i < readyList.length && i < totalClips; i++) {
      initialList[i] = readyList[i];
    }
    if (initialList[0] == null && widget.mediaPath.isNotEmpty && File(widget.mediaPath).existsSync()) {
      initialList[0] = widget.mediaPath;
    }

    final bool hasMusic = (widget.audioUrl != null && widget.audioUrl!.isNotEmpty) ||
        (widget.audioPath != null && widget.audioPath!.isNotEmpty) ||
        (widget.audioClips != null && widget.audioClips!.isNotEmpty) ||
        (widget.audioTitle != null && widget.audioTitle!.isNotEmpty);

    await _segmentPlayer.initialize(
      initialSegments: initialList,
      totalExpectedSegments: totalClips,
      masterPath: masterPath,
      videoVolume: widget.videoVolume,
      isMuted: widget.isMuted,
      hasBackgroundAudio: hasMusic,
    );

    if (mounted) {
      setState(() {
        _isVideoInitialized = true;
      });
    }
  }

  void _onBackgroundExportComplete() {
    final exportedPath = backgroundExportNotifier.value;
    if (exportedPath != null && exportedPath.isNotEmpty) {
      debugPrint("LOGCAT_DEBUG: [PublishScreen] Background export completed! Path: $exportedPath (Expected: ${widget.mediaPath})");
      if (exportedPath == widget.mediaPath || File(exportedPath).existsSync()) {
        backgroundExportNotifier.removeListener(_onBackgroundExportComplete);
        _loadVideoFromUrlOrPath(exportedPath, null);
      }
    }
  }

  Future<void> _loadClipAtIndex(int index) async {
    if (index < 0 || index >= _videoClipsData.length) return;
    _publishImageTimer?.cancel();
    final clip = _videoClipsData[index];
    // Skip image files — VideoPlayer cannot decode them and shows garbled output
    final clipPath = (clip['mediaPath'] ?? clip['mockUrl'] ?? '').toString();
    final lowerPath = clipPath.toLowerCase();
    final bool isImg = lowerPath.endsWith('.jpg') || lowerPath.endsWith('.jpeg') || lowerPath.endsWith('.png') || lowerPath.endsWith('.webp') || (clip['isVideo'] == false);
    if (isImg) {
      debugPrint("LOGCAT_DEBUG: [PublishScreen] Image clip at index $index — scheduling advance");
      final durMs = (clip['sourceDurationMs'] as num?)?.toInt() ?? widget.imageDurationMs;
      _publishImageTimer = Timer(Duration(milliseconds: durMs > 0 ? durMs : 3000), () {
        if (!mounted) return;
        if (_videoClipsData.length > 1) {
          _currentClipIndex = (_currentClipIndex + 1) % _videoClipsData.length;
          _loadClipAtIndex(_currentClipIndex);
        }
      });
      return;
    }
    await _loadVideoFromUrlOrPath(clipPath, clip);
  }

  Future<void> _loadVideoFromUrlOrPath(String path, Map<String, dynamic>? clipData) async {
    if (path.isEmpty) return;
    _isCompiledVideoLoaded = (clipData == null);
    final oldController = _videoPlayerController;
    oldController?.removeListener(_videoListener);

    try {
      debugPrint("LOGCAT_DEBUG: [PublishScreen] Loading video in preview player: $path (isCompiled: $_isCompiledVideoLoaded)");
      if (path.startsWith('http')) {
        _videoPlayerController = VideoPlayerController.networkUrl(
          Uri.parse(path),
          videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
        );
      } else {
        _videoPlayerController = VideoPlayerController.file(
          File(path),
          videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
        );
      }

      await _videoPlayerController!.initialize();
      _videoPlayerController!.setLooping(true);
      _videoPlayerController!.addListener(_videoListener);
      debugPrint("LOGCAT_DEBUG: [PublishScreen] Preview VideoPlayer initialized successfully! Duration: ${_videoPlayerController!.value.duration}");

      // Speed
      final speed = (clipData?['speed'] as num?)?.toDouble() ?? 1.0;
      if (speed != 1.0 && speed > 0) {
        await _videoPlayerController!.setPlaybackSpeed(speed);
      }

      // Volume
      final bool isLocalRender = _isCompiledVideoLoaded || path.contains('final_output') || path.contains('code_cache');
      final isMuted = widget.isMuted;
      final vol = isLocalRender ? widget.videoVolume : (isMuted ? 0.0 : ((clipData?['volume'] as num?)?.toDouble() ?? widget.videoVolume));
      await _videoPlayerController!.setVolume(vol);

      // Trim start for VIDEO only (do not use music trimStartMs for video!)
      final videoTrimStartMs = (clipData?['trimStartMs'] as num?)?.toInt() ?? 0;
      if (videoTrimStartMs > 0 && !_isCompiledVideoLoaded) {
        await _videoPlayerController!.seekTo(Duration(milliseconds: videoTrimStartMs));
      } else {
        await _videoPlayerController!.seekTo(Duration.zero);
      }

      await _videoPlayerController!.play();

      if (mounted) {
        setState(() {
          _isVideoInitialized = true;
        });
      }

      oldController?.dispose();
    } catch (e, stack) {
      debugPrint("LOGCAT_DEBUG: [PublishScreen] ERROR initializing VideoPlayer in PublishScreen for $path: $e\n$stack");
    }
  }

  void _videoListener() {
    if (_videoPlayerController != null && _videoPlayerController!.value.isInitialized && mounted) {
      final int videoPosMs = _videoPlayerController!.value.position.inMilliseconds;
      if (!_videoPlayerController!.value.isPlaying) {
        for (final p in _audioPlayersList) {
          p.pause();
        }
        _previewAudioPlayer?.pause();
      } else {
        if (!_isCompiledVideoLoaded) {
          if (_audioPlayersList.isNotEmpty && _audioClipsData.isNotEmpty) {
            for (int i = 0; i < _audioClipsData.length && i < _audioPlayersList.length; i++) {
              final ac = _audioClipsData[i];
              final p = _audioPlayersList[i];
              final startMs = (ac['startTimeMs'] as num?)?.toInt() ?? 0;
              final durationMs = (ac['durationMs'] as num?)?.toInt() ?? 15000;
              final trimStartMs = (ac['trimStartMs'] as num?)?.toInt() ?? 0;

              final isWithinWindow = videoPosMs >= startMs && videoPosMs < (startMs + durationMs);

              if (isWithinWindow) {
                if (p.state != PlayerState.playing) {
                  final offsetMs = trimStartMs + (videoPosMs - startMs);
                  p.seek(Duration(milliseconds: offsetMs.clamp(0, 300000))).then((_) {
                    p.resume();
                  });
                }
              } else {
                if (p.state == PlayerState.playing) {
                  p.pause();
                }
              }
            }
          } else if (_previewAudioPlayer != null && _previewAudioPlayer!.state != PlayerState.playing) {
            _previewAudioPlayer!.resume();
          }
        }
      }

      if (_isCompiledVideoLoaded) {
        if (_videoPlayerController!.value.position >= _videoPlayerController!.value.duration) {
          _videoPlayerController!.seekTo(Duration.zero).then((_) {
            _videoPlayerController!.play();
          });
        }
        return;
      }

      final clipData = _videoClipsData.isNotEmpty ? _videoClipsData[_currentClipIndex] : null;
      final videoTrimStartMs = (clipData?['trimStartMs'] as num?)?.toInt() ?? 0;
      final videoTrimEndMs = (clipData?['trimEndMs'] as num?)?.toInt() ?? 0;

      final isAtEnd = (videoTrimEndMs > 0 && videoPosMs >= videoTrimEndMs) ||
          (_videoPlayerController!.value.position >= _videoPlayerController!.value.duration);

      if (isAtEnd) {
        final int musicStartMs = (widget.audioClips != null && widget.audioClips!.isNotEmpty && widget.audioClips!.first['trimStartMs'] != null)
            ? (widget.audioClips!.first['trimStartMs'] as num).toInt()
            : widget.trimStartMs;

        if (_videoClipsData.length > 1) {
          _currentClipIndex = (_currentClipIndex + 1) % _videoClipsData.length;
          if (_currentClipIndex == 0) {
            _previewAudioPlayer?.seek(Duration(milliseconds: musicStartMs)).then((_) {
              _previewAudioPlayer?.resume();
            });
            for (final p in _audioPlayersList) {
              p.seek(Duration(milliseconds: musicStartMs)).then((_) {
                p.resume();
              });
            }
          }
          _loadClipAtIndex(_currentClipIndex);
        } else {
          _videoPlayerController!.seekTo(Duration(milliseconds: videoTrimStartMs)).then((_) {
            _videoPlayerController!.play();
          });
          _previewAudioPlayer?.seek(Duration(milliseconds: musicStartMs)).then((_) {
            _previewAudioPlayer?.resume();
          });
          for (final p in _audioPlayersList) {
            p.seek(Duration(milliseconds: musicStartMs)).then((_) {
              p.resume();
            });
          }
        }
      }
    }
  }

  void _openVideoPreviewScreen() {
    _videoPlayerController?.pause();
    _previewAudioPlayer?.pause();
    for (final p in _audioPlayersList) {
      p.pause();
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ReelVideoPreviewScreen(
          mediaPath: widget.mediaPath,
          isVideo: widget.isVideo,
          filterName: widget.filterName,
          audioTitle: widget.audioTitle,
          audioUrl: widget.audioUrl,
          audioPath: widget.audioPath,
          videoClips: widget.videoClips,
          textClips: widget.textClips,
          audioClips: widget.audioClips,
          stickers: widget.stickers,
          stickerPositions: widget.stickerPositions,
          stickerScales: widget.stickerScales,
          stickerRotations: widget.stickerRotations,
          trimStartMs: widget.trimStartMs,
          trimEndMs: widget.trimEndMs,
          isMuted: widget.isMuted,
          videoVolume: widget.videoVolume,
          musicVolume: widget.musicVolume,
        ),
      ),
    ).then((_) {
      if (mounted) {
        if (_videoPlayerController != null && !_videoPlayerController!.value.isPlaying) {
          _videoPlayerController!.play();
        }
        _previewAudioPlayer?.resume();
      }
    });
  }

  @override
  void dispose() {
    _publishImageTimer?.cancel();
    backgroundExportNotifier.removeListener(_onBackgroundExportComplete);
    backgroundExportNotifier.value = null;
    _captionController.dispose();
    _videoPlayerController?.dispose();
    _videoPlayerController = null;
    _previewAudioPlayer?.stop();
    _previewAudioPlayer?.dispose();
    _previewAudioPlayer = null;
    for (final p in _audioPlayersList) {
      p.stop();
      p.dispose();
    }
    _audioPlayersList.clear();
    super.dispose();
  }

  void _onSharePressed() async {
    await _publishReel();
  }

  bool get _isActuallyVideo {
    if (widget.isPostMode) return false;
    final clips = widget.videoClips;
    if (clips != null && clips.length > 1) return true;
    if (clips != null && clips.isNotEmpty) {
      return clips.any((c) {
        final isVid = c['isVideo'] == true;
        final path = (c['mediaPath'] ?? c['mockUrl'] ?? '').toString().toLowerCase();
        final isImg = path.endsWith('.jpg') || path.endsWith('.jpeg') || path.endsWith('.png') || path.endsWith('.webp');
        return isVid || (!isImg && path.isNotEmpty && (path.endsWith('.mp4') || path.endsWith('.mov') || path.endsWith('.mkv')));
      });
    }
    if (!widget.isVideo) return false;
    final path = widget.mediaPath.toLowerCase();
    final isImg = path.endsWith('.jpg') || path.endsWith('.jpeg') || path.endsWith('.png') || path.endsWith('.webp');
    return !isImg && (path.endsWith('.mp4') || path.endsWith('.mov') || (path.isNotEmpty && !path.startsWith('http')));
  }

  void _handleSharePost() async {
    await _publishReel();
  }

  Future<void> _publishReel() async {
    final mediaPath = widget.mediaPath;
    final isVideo = _isActuallyVideo;
    final customCoverPath = _customCoverPath;
    final captionText = _captionController.text.trim();
    final isDealEnabled = _isDealEnabled;
    final selectedDeal = _selectedDeal;
    final audioTitle = widget.audioTitle;
    final audioUrl = widget.audioUrl;
    final audioPath = widget.audioPath;
    final filterName = widget.filterName;
    final videoClips = widget.videoClips;
    final cleanVideoClips = videoClips?.map((c) {
      final map = Map<String, dynamic>.from(c);
      map.remove('thumbnailBytes');
      map.remove('rawBytes');
      map.remove('bytes');
      return map;
    }).toList();
    final textClips = widget.textClips;
    final audioClips = widget.audioClips;
    final stickers = widget.stickers;
    final trimStartMs = widget.trimStartMs;
    final trimEndMs = widget.trimEndMs;
    final isMuted = widget.isMuted;
    final alsoShareToFeed = _alsoShareToFeed;
    final selectedLocation = _selectedLocation;
    final bool hasAudio = (audioUrl != null && audioUrl.isNotEmpty) ||
        (audioPath != null && audioPath.isNotEmpty) ||
        (audioClips != null && audioClips.isNotEmpty);
    final bool isMultiClip = cleanVideoClips != null && cleanVideoClips.length > 1;
    // Anything created in the Reels flow (`!widget.isPostMode`) MUST be published as a 9:16 REEL
    // (even if the source clip is a single photo), never downgraded to a POST.
    final bool effectiveIsReel = !widget.isPostMode;

    final String initialRenderedPath = effectiveIsReel
        ? (isMultiClip
            ? (RenderManager.instance.isFinalReady && RenderManager.instance.preparedFinalPath != null
                ? RenderManager.instance.preparedFinalPath!
                : '')
            : (RenderManager.instance.preparedFinalPath ??
                (RenderManager.instance.readySegments.whereType<String>().firstOrNull ?? (isVideo ? mediaPath : ''))))
        : mediaPath;

    final prefs = await SharedPreferences.getInstance();
    final currentShopName = prefs.getString('userName') ?? 'balt.user';
    final currentUserPhoto = prefs.getString('userPhoto') ?? '';

    String finalCaption = captionText.isNotEmpty
        ? captionText
        : (widget.isPostMode ? 'My new Post 📸 #balt' : 'My new Reel 🔥 #balt');

    if (isDealEnabled && selectedDeal != null) {
      final dealJsonStr = jsonEncode(selectedDeal);
      finalCaption += ' ||DEAL_DATA:$dealJsonStr||';
    }

    final String? effectiveMusicName = audioTitle ?? (hasAudio ? 'Original Audio' : 'Original Sound - $currentShopName');

    final int feedItemId = DateTime.now().millisecondsSinceEpoch;
    final String myShopEmail = prefs.getString('userEmail') ?? '';

    final bool isMediaStaticImage = mediaPath.toLowerCase().endsWith('.jpg') ||
        mediaPath.toLowerCase().endsWith('.jpeg') ||
        mediaPath.toLowerCase().endsWith('.png') ||
        mediaPath.toLowerCase().endsWith('.webp');

    final String resolvedLocalImage = (mediaPath.isNotEmpty && File(mediaPath).existsSync()
        ? mediaPath
        : (widget.coverPath != null && File(widget.coverPath!).existsSync()
            ? widget.coverPath!
            : ''));

    final bool hasInitialRenderedMp4 = initialRenderedPath.isNotEmpty &&
        (initialRenderedPath.toLowerCase().endsWith('.mp4') || initialRenderedPath.toLowerCase().endsWith('.mov'));

    final initialFeedItem = {
      'id': feedItemId,
      'isLocal': true,
      'type': widget.isPostMode ? 'POST' : 'REEL',
      'videoUrl': effectiveIsReel
          ? (hasInitialRenderedMp4 && initialRenderedPath.startsWith('http')
              ? initialRenderedPath
              : (isVideo && mediaPath.startsWith('http') ? mediaPath : null))
          : null,
      'localVideoPath': effectiveIsReel
          ? (hasInitialRenderedMp4 ? initialRenderedPath : (isVideo ? mediaPath : null))
          : null,
      'localImagePath': (effectiveIsReel && (isVideo || hasInitialRenderedMp4))
          ? null
          : (resolvedLocalImage.isNotEmpty ? resolvedLocalImage : mediaPath),
      'imageUrl': customCoverPath ?? (resolvedLocalImage.isNotEmpty ? resolvedLocalImage : (widget.coverPath ?? mediaPath)),
      'mediaPath': mediaPath,
      'coverPath': widget.coverPath,
      'username': currentShopName,
      'userName': currentShopName,
      'email': myShopEmail,
      'productAgentName': currentShopName,
      'caption': finalCaption,
      'musicName': effectiveMusicName,
      'audioUrl': audioUrl ?? audioPath,
      'audioPath': audioPath ?? audioUrl,
      'filterName': filterName,
      'videoClips': cleanVideoClips,
      'textClips': textClips,
      'audioClips': audioClips,
      'stickers': stickers,
      'trimStartMs': trimStartMs,
      'trimEndMs': trimEndMs,
      'imageDurationMs': widget.imageDurationMs,
      'trimDurationMs': (trimEndMs > trimStartMs) ? (trimEndMs - trimStartMs) : widget.imageDurationMs,
      'isMuted': isMuted,
      'videoVolume': widget.videoVolume,
      'musicVolume': widget.musicVolume,
      'alsoShareToFeed': alsoShareToFeed,
      'likes': '0',
      'comments': '0',
      'shares': '0',
      'isLiked': false,
      'comments_disabled': !_allowComments,
      'likes_disabled': !_allowLikes,
      'shares_disabled': !_allowSharing,
      'userPhoto': currentUserPhoto,
      'coverImage': prefs.getString('shopCoverImage') ?? '',
      'shopCoverImage': prefs.getString('shopCoverImage') ?? '',
      'location': selectedLocation,
      if (isDealEnabled && selectedDeal != null) 'dealTitle': selectedDeal['title'],
      if (isDealEnabled && selectedDeal != null) 'dealDescription': selectedDeal['description'],
      if (isDealEnabled && selectedDeal != null) 'dealPrice': selectedDeal['offerPrice'] ?? selectedDeal['price'],
      if (isDealEnabled && selectedDeal != null) 'offerPrice': selectedDeal['offerPrice'] ?? selectedDeal['price'],
      if (isDealEnabled && selectedDeal != null) 'originalPrice': selectedDeal['originalPrice'],
      if (isDealEnabled && selectedDeal != null) 'discount': selectedDeal['discount'],
      if (isDealEnabled && selectedDeal != null) 'dealExpiry': selectedDeal['dealExpiry'],
      if (isDealEnabled && selectedDeal != null) 'dealExpiryDateTime': selectedDeal['dealExpiryDateTime'] ?? selectedDeal['dealExpiry'],
      if (isDealEnabled && selectedDeal != null) 'dealSwipeLimit': selectedDeal['dealSwipeLimit'] ?? selectedDeal['maxSwipes'] ?? 1,
      if (isDealEnabled && selectedDeal != null) 'maxSwipes': selectedDeal['maxSwipes'] ?? selectedDeal['dealSwipeLimit'] ?? 1,
      if (isDealEnabled && selectedDeal != null) 'buyProduct': selectedDeal['buyProduct'],
      if (isDealEnabled && selectedDeal != null) 'getProduct': selectedDeal['getProduct'],
    };

    final bool isFinalComposited = checkIsFinalComposited(initialFeedItem);
    final String resolvedSource = resolveSourceVideo(initialFeedItem);
    final bool sourceExists = resolvedSource.isNotEmpty && (File(resolvedSource).existsSync() || resolvedSource.startsWith('http'));
    final int trimStart = trimStartMs;
    final int trimDur = (trimEndMs > trimStartMs) ? (trimEndMs - trimStartMs) : widget.imageDurationMs;
    final double videoVol = widget.videoVolume;
    final double musicVol = widget.musicVolume;

    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicTrace] PREVIEW_TO_SHARE");
    debugPrint("LOGCAT_DEBUG_UPLOAD: videoPath = $mediaPath");
    debugPrint("LOGCAT_DEBUG_UPLOAD: hasSelectedMusic = $hasAudio");
    debugPrint("LOGCAT_DEBUG_UPLOAD: audioUrl = $audioUrl");
    debugPrint("LOGCAT_DEBUG_UPLOAD: audioPath = $audioPath");
    debugPrint("LOGCAT_DEBUG_UPLOAD: trimStartMs = $trimStart");
    debugPrint("LOGCAT_DEBUG_UPLOAD: trimDurationMs = $trimDur");
    debugPrint("LOGCAT_DEBUG_UPLOAD: videoVolume = $videoVol");
    debugPrint("LOGCAT_DEBUG_UPLOAD: musicVolume = $musicVol");

    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicTrace] SHARE");
    debugPrint("LOGCAT_DEBUG_UPLOAD: pendingPostId = $feedItemId");

    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicTrace]");
    debugPrint("LOGCAT_DEBUG_UPLOAD: STAGE = SHARE");
    debugPrint("LOGCAT_DEBUG_UPLOAD: postId = $feedItemId");
    debugPrint("LOGCAT_DEBUG_UPLOAD: isVideo = $isVideo");
    debugPrint("LOGCAT_DEBUG_UPLOAD: hasSelectedMusic = $hasAudio");
    debugPrint("LOGCAT_DEBUG_UPLOAD: videoPath = $resolvedSource");
    debugPrint("LOGCAT_DEBUG_UPLOAD: videoExists = $sourceExists");
    debugPrint("LOGCAT_DEBUG_UPLOAD: videoUrl = ${initialFeedItem['videoUrl']}");
    debugPrint("LOGCAT_DEBUG_UPLOAD: audioUrl = $audioUrl");
    debugPrint("LOGCAT_DEBUG_UPLOAD: audioPath = $audioPath");
    debugPrint("LOGCAT_DEBUG_UPLOAD: audioExists = ${(audioPath != null && File(audioPath).existsSync()) || (audioUrl != null && audioUrl.isNotEmpty)}");
    debugPrint("LOGCAT_DEBUG_UPLOAD: trimStartMs = $trimStart");
    debugPrint("LOGCAT_DEBUG_UPLOAD: trimDurationMs = $trimDur");
    debugPrint("LOGCAT_DEBUG_UPLOAD: videoVolume = $videoVol");
    debugPrint("LOGCAT_DEBUG_UPLOAD: musicVolume = $musicVol");
    debugPrint("LOGCAT_DEBUG_UPLOAD: isFinalComposited = false");

    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicPost] SHARE_CREATED");
    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicPost] postId = $feedItemId");
    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicPost] mediaType = ${isVideo ? 'REEL' : 'POST'}");
    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicPost] isVideo = $isVideo");
    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicPost] hasSelectedMusic = $hasAudio");
    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicPost] isFinalComposited = $isFinalComposited");
    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicPost] videoUrl = ${initialFeedItem['videoUrl']}");
    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicPost] mediaPath = $mediaPath");
    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicPost] localVideoPath = ${initialFeedItem['localVideoPath']}");
    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicPost] videoClips = $cleanVideoClips");
    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicPost] audioUrl = $audioUrl");
    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicPost] audioPath = $audioPath");
    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicPost] audioClips = $audioClips");
    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicPost] trimStartMs = $trimStart");
    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicPost] trimDurationMs = $trimDur");
    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicPost] videoVolume = $videoVol");
    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicPost] musicVolume = $musicVol");

    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicState] SHARE");
    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicState] pendingPostId = $feedItemId");

    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicState]");
    debugPrint("LOGCAT_DEBUG_UPLOAD: --------------------------------");
    debugPrint("LOGCAT_DEBUG_UPLOAD: postId = $feedItemId");
    debugPrint("LOGCAT_DEBUG_UPLOAD: isVideo = $isVideo");
    debugPrint("LOGCAT_DEBUG_UPLOAD: hasSelectedMusic = $hasAudio");
    debugPrint("LOGCAT_DEBUG_UPLOAD: isFinalComposited = $isFinalComposited");
    debugPrint("LOGCAT_DEBUG_UPLOAD: sourcePath = $resolvedSource");
    debugPrint("LOGCAT_DEBUG_UPLOAD: sourceExists = $sourceExists");
    debugPrint("LOGCAT_DEBUG_UPLOAD: videoUrl = ${initialFeedItem['videoUrl']}");
    debugPrint("LOGCAT_DEBUG_UPLOAD: audioUrl = $audioUrl");
    debugPrint("LOGCAT_DEBUG_UPLOAD: trimStartMs = $trimStart");
    debugPrint("LOGCAT_DEBUG_UPLOAD: trimDurationMs = $trimDur");
    debugPrint("LOGCAT_DEBUG_UPLOAD: videoVolume = $videoVol");
    debugPrint("LOGCAT_DEBUG_UPLOAD: musicVolume = $musicVol");
    debugPrint("LOGCAT_DEBUG_UPLOAD: --------------------------------");

    // Pre-insert into local_shared_reels immediately so Home/Reels screen has it on arrival
    try {
      final savedReels = prefs.getStringList('local_shared_reels') ?? [];
      savedReels.insert(0, jsonEncode(initialFeedItem));
      await prefs.setStringList('local_shared_reels', savedReels);
    } catch (_) {}

    // Instantly notify HomeScreen to show newly published reel at top of Home & Reels feed
    HomeScreen.newPostNotifier.value = initialFeedItem;

    // Create and launch real-time background upload task
    final uploadTask = UploadTaskInfo(
      id: 'upload_${feedItemId}',
      feedItemId: feedItemId,
      mediaPath: mediaPath,
      isVideo: effectiveIsReel,
      isPostMode: widget.isPostMode,
      customCoverPath: customCoverPath,
      thumbnailBytes: _thumbnailBytes,
      captionText: captionText,
      isDealEnabled: isDealEnabled,
      selectedDeal: selectedDeal,
      audioTitle: audioTitle,
      audioUrl: audioUrl,
      audioPath: audioPath,
      filterName: filterName,
      videoClips: videoClips,
      textClips: textClips,
      audioClips: audioClips,
      stickers: stickers,
      trimStartMs: trimStartMs,
      trimEndMs: trimEndMs,
      imageDurationMs: widget.imageDurationMs,
      isMuted: isMuted,
      videoVolume: widget.videoVolume,
      musicVolume: widget.musicVolume,
      alsoShareToFeed: alsoShareToFeed,
      selectedLocation: selectedLocation,
      commentsDisabled: !_allowComments,
      likesDisabled: !_allowLikes,
      sharesDisabled: !_allowSharing,
    );
    ReelUploadManager.instance.startUpload(uploadTask);

    if (widget.instagramPendingId != null) {
      unawaited(InstagramSyncService.instance.markPublished(widget.instagramPendingId!));
    }

    // 1. Immediately return to Home Screen like Instagram silently!
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  static Future<void> _startBackgroundUploadAndCleanup({
    required int feedItemId,
    required String mediaPath,
    required bool isVideo,
    bool isPostMode = false,
    required String? customCoverPath,
    required String captionText,
    required bool isDealEnabled,
    required Map<String, dynamic>? selectedDeal,
    required String? audioTitle,
    required String? audioUrl,
    required String? audioPath,
    required String? filterName,
    required List<Map<String, dynamic>>? videoClips,
    required List<Map<String, dynamic>>? textClips,
    required List<Map<String, dynamic>>? audioClips,
    required List<String>? stickers,
    required int? trimStartMs,
    required int? trimEndMs,
    required bool? isMuted,
    required bool alsoShareToFeed,
    required String? selectedLocation,
    bool commentsDisabled = false,
    bool likesDisabled = false,
    bool sharesDisabled = false,
  }) async {
    const int notifId = 999;
    await NotificationService().showUploadProgressNotification(
      id: notifId,
      title: 'Uploading Reel...',
      progress: 5,
    );

    final prefs = await SharedPreferences.getInstance();
    final currentShopName = prefs.getString('userName') ?? 'balt.user';
    final currentUserPhoto = prefs.getString('userPhoto') ?? '';

    String actualPathToUpload = mediaPath;
    if (isVideo) {
      if (RenderManager.instance.isFinalReady) {
        actualPathToUpload = RenderManager.instance.preparedFinalPath!;
      } else {
        debugPrint('LOGCAT_DEBUG_FOR_EDIT: [PublishScreen] Awaiting final master video render for upload...');
        final master = await RenderManager.instance.getOrAwaitFinalRender();
        if (master != null && File(master).existsSync() && File(master).lengthSync() > 1000) {
          actualPathToUpload = master;
        } else {
          // Emergency Fallback: If RenderManager has ready segments, stitch them immediately
          final readySegs = RenderManager.instance.readySegments
              .whereType<String>()
              .where((s) => File(s).existsSync() && File(s).lengthSync() > 1000)
              .toList();
          if (readySegs.isNotEmpty) {
            final tempDir = await getTemporaryDirectory();
            final fallbackPath = '${tempDir.path}/stitched_full_${DateTime.now().millisecondsSinceEpoch}.mp4';
            if (readySegs.length == 1) {
              await File(readySegs.first).copy(fallbackPath);
            } else {
              final listFile = File('${fallbackPath}_list.txt');
              await listFile.writeAsString(readySegs.map((p) => "file '${p.replaceAll("'", "'\\''")}'").join('\n'));
              await FFmpegKit.execute('-f concat -safe 0 -i "${listFile.path}" -c copy -y "$fallbackPath"');
              try { if (listFile.existsSync()) listFile.deleteSync(); } catch (_) {}
            }
            if (File(fallbackPath).existsSync() && File(fallbackPath).lengthSync() > 1000) {
              actualPathToUpload = fallbackPath;
              debugPrint('LOGCAT_DEBUG_FOR_EDIT: [PublishScreen] Emergency stitched ${readySegs.length} segments into: $fallbackPath');
            }
          }
        }
      }
    }

    // Safety validation: Ensure file exists and is not empty
    if (actualPathToUpload.isEmpty || !File(actualPathToUpload).existsSync() || File(actualPathToUpload).lengthSync() <= 1000) {
      if (mediaPath.isNotEmpty && File(mediaPath).existsSync() && File(mediaPath).lengthSync() > 1000) {
        actualPathToUpload = mediaPath;
        debugPrint('LOGCAT_DEBUG_FOR_EDIT: [PublishScreen] Fallback to original mediaPath: $mediaPath');
      }
    }

    String uploadedMediaUrl = actualPathToUpload;
    String? thumbUrl;

    if (actualPathToUpload.isNotEmpty && File(actualPathToUpload).existsSync()) {
      try {
        final file = File(actualPathToUpload);
        final timestamp = DateTime.now().millisecondsSinceEpoch;
        final cleanShopName = currentShopName.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_');
        final originalName = actualPathToUpload.split('/').last;
        final uniqueFileName = "${cleanShopName}_${timestamp}_$originalName";

        final videoUploadFuture = () async {
          try {
            final uploadUri = Uri.parse('${ApiConfig.baseUrl}/user/upload-media');
            final bytes = await file.readAsBytes();
            final res = await http.post(
              uploadUri,
              headers: {
                'x-file-name': uniqueFileName,
                'Content-Type': 'application/octet-stream',
              },
              body: bytes,
            ).timeout(const Duration(seconds: 180));
            if (res.statusCode == 200) {
              final data = jsonDecode(res.body);
              if (data['url'] != null && data['url'].toString().isNotEmpty) {
                return data['url'].toString();
              }
            }
          } catch (e) {
            debugPrint("Direct server video upload error: $e");
          }
          return null;
        }();

        final thumbUploadFuture = () async {
          String? coverToUpload = customCoverPath;
          if ((coverToUpload == null || !File(coverToUpload).existsSync()) && isVideo && actualPathToUpload.isNotEmpty && File(actualPathToUpload).existsSync()) {
            try {
              final tempDir = await getTemporaryDirectory();
              final autoThumbPath = '${tempDir.path}/auto_thumb_${cleanShopName}_$timestamp.jpg';
              final ffmpegCmd = '-y -i "$actualPathToUpload" -ss 00:00:00.100 -vframes 1 -q:v 2 "$autoThumbPath"';
              await FFmpegKit.execute(ffmpegCmd);
              if (File(autoThumbPath).existsSync() && File(autoThumbPath).lengthSync() > 100) {
                coverToUpload = autoThumbPath;
                debugPrint("LOGCAT_DEBUG: [PublishScreen] Auto-extracted real reel cover thumbnail: $autoThumbPath");
              } else {
                // Fallback to frame 0
                final fallbackCmd = '-y -i "$actualPathToUpload" -vframes 1 -q:v 2 "$autoThumbPath"';
                await FFmpegKit.execute(fallbackCmd);
                if (File(autoThumbPath).existsSync() && File(autoThumbPath).lengthSync() > 100) {
                  coverToUpload = autoThumbPath;
                }
              }
            } catch (e) {
              debugPrint("LOGCAT_DEBUG: [PublishScreen] Auto thumbnail extraction error: $e");
            }
          }

          if (coverToUpload != null && File(coverToUpload).existsSync()) {
            final thumbFileName = "thumb_${cleanShopName}_$timestamp.jpg";
            try {
              final customFile = File(coverToUpload);
              final thumbBytes = await customFile.readAsBytes();
              final uploadUri = Uri.parse('${ApiConfig.baseUrl}/user/upload-media');
              final res = await http.post(
                uploadUri,
                headers: {
                  'x-file-name': thumbFileName,
                  'Content-Type': 'application/octet-stream',
                },
                body: thumbBytes,
              ).timeout(const Duration(seconds: 60));
              if (res.statusCode == 200) {
                final data = jsonDecode(res.body);
                if (data['url'] != null && data['url'].toString().isNotEmpty) {
                  return data['url'].toString();
                }
              }
            } catch (e) {
              debugPrint("Direct server thumb upload error: $e");
            }
          }
          return null;
        }();

        final results = await Future.wait([videoUploadFuture, thumbUploadFuture]);
        uploadedMediaUrl = results[0] ?? actualPathToUpload;
        thumbUrl = results[1];
      } catch (e) {
        debugPrint("Background upload exception: $e");
      }
    }

    await NotificationService().showUploadProgressNotification(
      id: notifId,
      title: 'Uploading Reel...',
      progress: 90,
    );

    String finalCaption = captionText.isNotEmpty
        ? captionText
        : (isVideo ? 'My new Reel 🔥 #balt' : 'My new Post 📸 #balt');

    if (isDealEnabled && selectedDeal != null) {
      final dealJsonStr = jsonEncode(selectedDeal);
      finalCaption += ' ||DEAL_DATA:$dealJsonStr||';
    }

    final bool hasAudio = (audioUrl != null && audioUrl.isNotEmpty) ||
        (audioPath != null && audioPath.isNotEmpty) ||
        (audioClips != null && audioClips.isNotEmpty);

    final String? effectiveMusicName = !isVideo
        ? (hasAudio ? (audioTitle ?? 'Original Audio') : null)
        : (audioTitle ?? (hasAudio ? 'Original Audio' : 'Original Sound - $currentShopName'));

    final String myShopEmail = prefs.getString('userEmail') ?? '';
    final bool isMultiClip = (videoClips != null && videoClips.length > 1) || (actualPathToUpload.isNotEmpty && actualPathToUpload.endsWith('.mp4'));
    final bool isActuallyVideo = isVideo || (actualPathToUpload.isNotEmpty && (actualPathToUpload.endsWith('.mp4') || actualPathToUpload.endsWith('.mov')));
    final newFeedItem = {
      'id': feedItemId,
      'type': isActuallyVideo ? 'REEL' : 'POST',
      'videoUrl': isActuallyVideo ? uploadedMediaUrl : null,
      'localVideoPath': isActuallyVideo ? (actualPathToUpload.isNotEmpty ? actualPathToUpload : uploadedMediaUrl) : null,
      'localImagePath': isActuallyVideo ? null : actualPathToUpload,
      'imageUrl': isActuallyVideo ? ((thumbUrl != null && thumbUrl.isNotEmpty) ? thumbUrl : (customCoverPath ?? '')) : uploadedMediaUrl,
      'username': currentShopName,
      'userName': currentShopName,
      'email': myShopEmail,
      'productAgentName': currentShopName,
      'caption': finalCaption,
      'musicName': effectiveMusicName,
      'audioUrl': audioUrl ?? audioPath,
      'audioPath': audioPath ?? audioUrl,
      'filterName': filterName,
      'videoClips': videoClips,
      'textClips': textClips,
      'audioClips': audioClips,
      'stickers': stickers,
      'trimStartMs': trimStartMs,
      'trimEndMs': trimEndMs,
      'isMuted': isMuted,
      'alsoShareToFeed': alsoShareToFeed,
      'likes': '0',
      'comments': '0',
      'shares': '0',
      'isLiked': false,
      'comments_disabled': commentsDisabled,
      'likes_disabled': likesDisabled,
      'shares_disabled': sharesDisabled,
      'userPhoto': currentUserPhoto,
      'coverImage': prefs.getString('shopCoverImage') ?? '',
      'shopCoverImage': prefs.getString('shopCoverImage') ?? '',
      'location': selectedLocation,
      if (isDealEnabled && selectedDeal != null) 'dealTitle': selectedDeal['title'],
      if (isDealEnabled && selectedDeal != null) 'dealDescription': selectedDeal['description'],
      if (isDealEnabled && selectedDeal != null) 'dealPrice': selectedDeal['offerPrice'] ?? selectedDeal['price'],
      if (isDealEnabled && selectedDeal != null) 'offerPrice': selectedDeal['offerPrice'] ?? selectedDeal['price'],
      if (isDealEnabled && selectedDeal != null) 'originalPrice': selectedDeal['originalPrice'],
      if (isDealEnabled && selectedDeal != null) 'discount': selectedDeal['discount'],
      if (isDealEnabled && selectedDeal != null) 'dealExpiry': selectedDeal['dealExpiry'],
      if (isDealEnabled && selectedDeal != null) 'dealExpiryDateTime': selectedDeal['dealExpiryDateTime'] ?? selectedDeal['dealExpiry'],
      if (isDealEnabled && selectedDeal != null) 'dealSwipeLimit': selectedDeal['dealSwipeLimit'] ?? selectedDeal['maxSwipes'] ?? 1,
      if (isDealEnabled && selectedDeal != null) 'maxSwipes': selectedDeal['maxSwipes'] ?? selectedDeal['dealSwipeLimit'] ?? 1,
      if (isDealEnabled && selectedDeal != null) 'buyProduct': selectedDeal['buyProduct'],
      if (isDealEnabled && selectedDeal != null) 'getProduct': selectedDeal['getProduct'],
    };

    // POST metadata to API server
    try {
      final shareUrl = '${ApiConfig.baseUrl}/user/share-reel';
      final response = await http.post(
        Uri.parse(shareUrl),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(newFeedItem),
      );
      if (response.statusCode == 200 || response.statusCode == 201) {
        try {
          final resData = jsonDecode(response.body);
          if (resData is Map) {
            final serverId = resData['id'] ?? resData['reel']?['id'] ?? resData['reelId'];
            if (serverId != null) {
              newFeedItem['id'] = serverId;
            }
          }
        } catch (_) {}
      }
    } catch (e) {
      debugPrint("API share error: $e");
    }

    // Save/update to SharedPreferences local persistence
    try {
      final savedReels = prefs.getStringList('local_shared_reels') ?? [];
      final List<String> updated = [];
      bool replaced = false;
      for (final s in savedReels) {
        try {
          final decoded = jsonDecode(s);
          if (decoded is Map && decoded['id'] == feedItemId) {
            updated.add(jsonEncode(newFeedItem));
            replaced = true;
          } else {
            updated.add(s);
          }
        } catch (_) {
          updated.add(s);
        }
      }
      if (!replaced) {
        updated.insert(0, jsonEncode(newFeedItem));
      }
      await prefs.setStringList('local_shared_reels', updated);
    } catch (_) {}

    // CLEANUP ALL LOCAL VIDEO FILES, CAMERA RECORDINGS & CLIPS AFTER PUBLISHING
    void safeDeleteFile(String? pathStr) {
      if (pathStr == null || pathStr.trim().isEmpty) return;
      final trimmed = pathStr.trim();
      if (trimmed.startsWith('http')) return;
      if (trimmed == actualPathToUpload || trimmed == mediaPath) return; // Never delete active upload media
      try {
        final f = File(trimmed);
        if (f.existsSync()) {
          f.deleteSync();
          debugPrint("LOGCAT_DEBUG: [Cleanup] Successfully deleted file: $trimmed");
        }
      } catch (e) {
        debugPrint("LOGCAT_DEBUG: [Cleanup] Error deleting file $trimmed: $e");
      }
    }

    try {
      // Keep compiled mediaPath intact for immediate local playback and gallery
      safeDeleteFile(customCoverPath);

      if (videoClips != null) {
        for (final clip in videoClips) {
          safeDeleteFile(clip['mediaPath']?.toString());
          safeDeleteFile(clip['localPath']?.toString());
          safeDeleteFile(clip['rawPath']?.toString());
          safeDeleteFile(clip['mockUrl']?.toString());
        }
      }

      if (audioClips != null) {
        for (final ac in audioClips) {
          safeDeleteFile(ac['localPath']?.toString());
          safeDeleteFile(ac['audioPath']?.toString());
        }
      }
      safeDeleteFile(audioPath);

      // Clean entire private reels cache directory
      try {
        final tempDir = await getTemporaryDirectory();
        final privateDir = Directory('${tempDir.path}/.balt_private_reels');
        if (privateDir.existsSync()) {
          final list = privateDir.listSync();
          for (final entity in list) {
            if (entity is File && !entity.path.endsWith('.nomedia')) {
              try {
                entity.deleteSync();
              } catch (_) {}
            }
          }
        }
      } catch (_) {}

      // Sweep public Movies & DCIM directories for any leftover raw camera clips
      try {
        final List<String> publicFolders = [
          '/storage/emulated/0/Movies',
          '/storage/emulated/0/DCIM/Camera',
          '/storage/emulated/0/DCIM',
        ];
        for (final folderPath in publicFolders) {
          final dir = Directory(folderPath);
          if (dir.existsSync()) {
            final entities = dir.listSync();
            for (final entity in entities) {
              if (entity is File && (entity.path.endsWith('.mp4') || entity.path.endsWith('.tmp') || entity.path.endsWith('.temp'))) {
                final stat = entity.statSync();
                if (DateTime.now().difference(stat.modified).inMinutes < 15) {
                  try {
                    entity.deleteSync();
                    debugPrint("LOGCAT_DEBUG: [Cleanup] Swept leftover public video file: ${entity.path}");
                  } catch (_) {}
                }
              }
            }
          }
        }
      } catch (_) {}
      final checkFile = File(mediaPath);
      debugPrint("LOGCAT_DEBUG: [Cleanup Verification] Does video file exist after publish? ${checkFile.existsSync()} (Path: $mediaPath)");
    } catch (e) {
      debugPrint("LOGCAT_DEBUG: [Cleanup] Error in post-publish deletion: $e");
    }

    // Show Instagram-style complete push notification
    await NotificationService().showUploadCompleteNotification(
      id: notifId,
      title: 'Upload Complete! 🎉',
      body: isPostMode ? 'Your post is now live on Balt.' : 'Your reel is now live on Balt.',
      thumbnailPath: customCoverPath,
    );

    // Notify HomeScreen to show newly published reel
    HomeScreen.newPostNotifier.value = newFeedItem;
  }

  Future<void> _onSaveDraftPressed() async {
    try {
      final directory = await getApplicationDocumentsDirectory();
      final file = File('${directory.path}/drafts.json');

      List<dynamic> drafts = [];
      if (file.existsSync()) {
        final content = file.readAsStringSync();
        if (content.isNotEmpty) {
          try {
            drafts = json.decode(content);
          } catch (_) {
            drafts = [];
          }
        }
      }

      final List<Map<String, dynamic>> cleanVideoClips = (widget.videoClips ?? []).map((c) {
        final map = Map<String, dynamic>.from(c);
        map.remove('thumbnailBytes'); // Strip raw Uint8List so json.encode succeeds
        return map;
      }).toList();

      final currentDraftId = widget.draftId ?? 'draft_${DateTime.now().millisecondsSinceEpoch}';

      final draftMap = {
        'id': currentDraftId,
        'isVideo': widget.isVideo,
        'mediaPath': widget.mediaPath,
        'customCoverPath': _customCoverPath,
        'coverImagePath': _customCoverPath,
        'caption': _captionController.text,
        'selectedFilterName': widget.filterName,
        'isMuted': widget.isMuted,
        'videoVolume': widget.videoVolume,
        'musicVolume': widget.musicVolume,
        'imageDurationMs': widget.imageDurationMs,
        'audioTitle': widget.audioTitle,
        'audioUrl': widget.audioUrl,
        'audioPath': widget.audioPath,
        'trimStartMs': widget.trimStartMs,
        'trimEndMs': widget.trimEndMs,
        'videoClips': cleanVideoClips,
        'audioClips': widget.audioClips ?? [],
        'textClips': widget.textClips ?? [],
        'stickers': widget.stickers ?? [],
        'selectedDeal': _selectedDeal,
        'isDealEnabled': _isDealEnabled,
        'selectedLocation': _selectedLocation,
        'alsoShareToFeed': _alsoShareToFeed,
        'dateCreated': DateTime.now().toIso8601String(),
      };

      final existingIdx = drafts.indexWhere((d) => d['id'] == currentDraftId);
      if (existingIdx >= 0) {
        drafts[existingIdx] = draftMap;
      } else {
        drafts.insert(0, draftMap);
      }
      await file.writeAsString(json.encode(drafts));
      debugPrint("Draft successfully saved to drafts.json from PublishReelScreen!");

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Saved to drafts'),
            backgroundColor: Color(0xFF2C2C2E),
            duration: Duration(seconds: 2),
          ),
        );
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    } catch (e, stack) {
      debugPrint("Error saving draft in PublishReelScreen: $e\n$stack");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to save draft: $e'),
            backgroundColor: const Color(0xFFED4956),
          ),
        );
      }
    }
  }

  Widget _buildFallbackThumbnail() {
    final clipData = _videoClipsData.isNotEmpty ? _videoClipsData[_currentClipIndex] : null;
    final bool isFitMode = clipData != null ? (clipData['isFitMode'] != false) : true;
    final BoxFit fitMode = isFitMode ? BoxFit.contain : BoxFit.cover;

    if (_customCoverPath != null && _customCoverPath!.isNotEmpty) {
      return _customCoverPath!.startsWith('http')
          ? Image.network(_customCoverPath!, fit: fitMode)
          : Image.file(File(_customCoverPath!), fit: fitMode);
    }
    if (_thumbnailBytes != null && _thumbnailBytes!.isNotEmpty) {
      return Image.memory(
        _thumbnailBytes!,
        fit: fitMode,
        errorBuilder: (_, err, __) {
          debugPrint('[TextRasterTrace] _thumbnailBytes decode failed: $err');
          return Container(color: Colors.black);
        },
      );
    }
    if (_videoClipsData.isNotEmpty && _videoClipsData.first['thumbnailBytes'] != null) {
      final tb = _videoClipsData.first['thumbnailBytes'];
      if (tb is Uint8List && tb.isNotEmpty) {
        return Image.memory(
          tb,
          fit: fitMode,
          errorBuilder: (_, err, __) {
            debugPrint('[TextRasterTrace] _videoClipsData thumbnailBytes decode failed: $err');
            return Container(color: Colors.black);
          },
        );
      }
    }
    String? firstClipPath;
    if (_videoClipsData.isNotEmpty) {
      firstClipPath = _videoClipsData.first['mediaPath']?.toString() ?? _videoClipsData.first['mockUrl']?.toString();
    }
    if (firstClipPath == null || firstClipPath.isEmpty) {
      firstClipPath = widget.mediaPath;
    }

    final bool isFile = firstClipPath.isNotEmpty && File(firstClipPath).existsSync();
    final bool hasImage = isFile &&
        (firstClipPath.endsWith('.jpg') || firstClipPath.endsWith('.jpeg') || firstClipPath.endsWith('.png') || firstClipPath.endsWith('.webp'));

    if (hasImage) {
      return Image.file(File(firstClipPath), fit: fitMode);
    }
    if (firstClipPath.startsWith('http')) {
      return Image.network(firstClipPath, fit: fitMode, errorBuilder: (_, __, ___) => Container(color: Colors.black));
    }

    return Container(
      color: const Color(0xFF1E1E1E),
      child: const Center(
        child: Icon(Icons.video_library_rounded, color: Colors.white24, size: 48),
      ),
    );
  }

  ColorFilter? _getFilterByName(String? name) {
    if (name == null || name == 'Normal' || name == 'No effect') return null;
    final n = name.toLowerCase();
    if (n.contains('aqua') || n.contains('glitter')) {
      return const ColorFilter.mode(Color(0x4400BFFF), BlendMode.color);
    } else if (n.contains('tiny') || n.contains('army')) {
      return const ColorFilter.mode(Color(0x330000FF), BlendMode.color);
    } else if (n.contains('fisheye')) {
      return const ColorFilter.mode(Color(0x3300E5FF), BlendMode.color);
    } else if (n.contains('bloom')) {
      return const ColorFilter.mode(Color(0x44FF1493), BlendMode.color);
    } else if (n.contains('black') || n.contains('mono') || n.contains('bw')) {
      return const ColorFilter.matrix(<double>[
        0.33, 0.59, 0.11, 0.0, 0.0,
        0.33, 0.59, 0.11, 0.0, 0.0,
        0.33, 0.59, 0.11, 0.0, 0.0,
        0.0,  0.0,  0.0,  1.0, 0.0,
      ]);
    } else if (n.contains('dazzling') || n.contains('sepia') || n.contains('warm') || n.contains('classic')) {
      return const ColorFilter.matrix(<double>[
        0.393, 0.769, 0.189, 0.0, 0.0,
        0.349, 0.686, 0.168, 0.0, 0.0,
        0.272, 0.534, 0.131, 0.0, 0.0,
        0.0,   0.0,   0.0,   1.0, 0.0,
      ]);
    } else if (n.contains('summer') || n.contains('sun')) {
      return const ColorFilter.mode(Color(0x33FFA500), BlendMode.color);
    } else if (n.contains('twilight')) {
      return const ColorFilter.mode(Color(0x444B0082), BlendMode.color);
    } else if (n.contains('idyllic')) {
      return const ColorFilter.mode(Color(0x33FFB6C1), BlendMode.color);
    } else if (n.contains('flame') || n.contains('fire')) {
      return const ColorFilter.mode(Color(0x33FF4500), BlendMode.color);
    } else if (n.contains('vintage')) {
      return const ColorFilter.matrix(<double>[
        0.9, 0.0, 0.0, 0.0, 0.0,
        0.0, 0.8, 0.0, 0.0, 0.0,
        0.0, 0.0, 0.5, 0.0, 0.0,
        0.0, 0.0, 0.0, 1.0, 0.0,
      ]);
    } else if (n.contains('neon')) {
      return const ColorFilter.mode(Color(0x3300FFFF), BlendMode.color);
    } else if (n.contains('cyberpunk')) {
      return const ColorFilter.mode(Color(0x339400D3), BlendMode.color);
    } else if (n.contains('golden')) {
      return const ColorFilter.mode(Color(0x33FF8C00), BlendMode.color);
    }
    return const ColorFilter.matrix(<double>[
      0.393, 0.769, 0.189, 0.0, 0.0,
      0.349, 0.686, 0.168, 0.0, 0.0,
      0.272, 0.534, 0.131, 0.0, 0.0,
      0.0,   0.0,   0.0,   1.0, 0.0,
    ]);
  }

  List<Map<String, dynamic>> getActiveTextClips(Duration position) {
    return getActiveTextClipsFromList(widget.textClips, position, screen: 'PREVIEW', mode: 'COVER_THUMBNAIL');
  }

  Widget _buildActiveTextOverlay(Map<String, dynamic> tc, double parentWidth, double parentHeight) {
    return ReelTextOverlayWidget(
      clipData: tc,
      parentWidth: parentWidth,
      parentHeight: parentHeight,
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isBackgroundProcessing = widget.isVideo && 
        backgroundExportNotifier.value == null && 
        (widget.mediaPath.isNotEmpty && !File(widget.mediaPath).existsSync());
    final clipData = _videoClipsData.isNotEmpty ? _videoClipsData[_currentClipIndex] : null;
    final bool isFitMode = clipData != null ? (clipData['isFitMode'] != false) : true;
    final activeFilterName = clipData?['filterName'] ?? widget.filterName;

    Widget previewMedia;
    if (!_isPreviewPlaying) {
      previewMedia = _buildFallbackThumbnail();
    } else {
      if (widget.isVideo) {
        previewMedia = ValueListenableBuilder<VideoPlayerController?>(
          valueListenable: _segmentPlayer.activeControllerNotifier,
          builder: (context, activeCtrl, _) {
            final ctrl = activeCtrl ?? _videoPlayerController;
            if (ctrl != null && ctrl.value.isInitialized) {
              return FittedBox(
                fit: isFitMode ? BoxFit.contain : BoxFit.cover,
                child: SizedBox(
                  width: ctrl.value.size.width > 0 ? ctrl.value.size.width : 1080,
                  height: ctrl.value.size.height > 0 ? ctrl.value.size.height : 1920,
                  child: VideoPlayer(ctrl),
                ),
              );
            }
            return _buildFallbackThumbnail();
          },
        );
      } else {
        previewMedia = _buildFallbackThumbnail();
      }
    }

    final filter = _getFilterByName(activeFilterName);
    if (filter != null && !_isCompiledVideoLoaded) {
      previewMedia = ColorFiltered(
        colorFilter: filter,
        child: previewMedia,
      );
    }

    final double clipScale = (clipData?['scale'] as num?)?.toDouble() ?? 1.0;
    final double clipRotation = (clipData?['rotation'] as num?)?.toDouble() ?? 0.0;
    final double clipOffsetX = (clipData?['offsetX'] as num?)?.toDouble() ?? 0.0;
    final double clipOffsetY = (clipData?['offsetY'] as num?)?.toDouble() ?? 0.0;

    if (!_isCompiledVideoLoaded && (clipScale != 1.0 || clipRotation != 0.0 || clipOffsetX != 0.0 || clipOffsetY != 0.0)) {
      previewMedia = Transform(
        alignment: Alignment.center,
        transform: Matrix4.identity()
          ..translate(clipOffsetX * (160.0 / 360.0), clipOffsetY * (284.0 / 640.0))
          ..rotateZ(clipRotation)
          ..scale(clipScale),
        child: previewMedia,
      );
    }

    Widget thumbnailWidget = Stack(
      fit: StackFit.expand,
      children: [
        previewMedia,
        if (!_isVideoInitialized && isBackgroundProcessing && _customCoverPath == null)
          Center(
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: const BoxDecoration(
                color: Colors.black45,
                shape: BoxShape.circle,
              ),
              child: const SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(color: Colors.white70, strokeWidth: 2),
              ),
            ),
          ),
        if (!_isCompiledVideoLoaded) ...[
          if (!_isPreviewPlaying) ...[
            if (widget.textClips != null && widget.textClips!.isNotEmpty)
              for (final tc in getActiveTextClips(Duration.zero))
                _buildActiveTextOverlay(tc, 160, 284),
          ] else ...[
            ValueListenableBuilder<VideoPlayerController?>(
              valueListenable: _segmentPlayer.activeControllerNotifier,
              builder: (context, activeCtrl, _) {
                final ctrl = activeCtrl ?? _videoPlayerController;
                if (ctrl == null || !ctrl.value.isInitialized) {
                  return const SizedBox.shrink();
                }
                return AnimatedBuilder(
                  animation: ctrl,
                  builder: (context, _) {
                    final int posMs = ctrl.value.position.inMilliseconds;
                    final activeClips = getActiveTextClips(Duration(milliseconds: posMs));
                    return Stack(
                      children: activeClips.map((tc) => _buildActiveTextOverlay(tc, 160, 284)).toList(),
                    );
                  },
                );
              },
            ),
          ],
          if (widget.stickers != null && widget.stickers!.isNotEmpty)
            for (int i = 0; i < widget.stickers!.length; i++)
              Positioned(
                left: (widget.stickerPositions != null && i < widget.stickerPositions!.length)
                    ? ((widget.stickerPositions![i]['dx'] ?? 150.0) * (160.0 / 360.0))
                    : (20.0 + (i * 20)),
                top: (widget.stickerPositions != null && i < widget.stickerPositions!.length)
                    ? ((widget.stickerPositions![i]['dy'] ?? 250.0) * (284.0 / 640.0))
                    : (60.0 + (i * 20)),
                child: Transform(
                  alignment: Alignment.center,
                  transform: Matrix4.identity()
                    ..rotateZ((widget.stickerRotations != null && i < widget.stickerRotations!.length) ? widget.stickerRotations![i] : 0.0)
                    ..scale((widget.stickerScales != null && i < widget.stickerScales!.length) ? widget.stickerScales![i] : 1.0),
                  child: Text(
                    widget.stickers![i],
                    style: const TextStyle(fontSize: 22),
                  ),
                ),
              ),
        ],
      ],
    );

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Color(0xFF0F172A), size: 24),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          widget.isPostMode ? 'New post' : 'New reel',
          style: const TextStyle(
            color: Color(0xFF0F172A),
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 12),

                    // Top Media Thumbnail Card (Always static cover, taps to open dedicated video preview screen)
                    Center(
                      child: GestureDetector(
                        onTap: (widget.isPostMode || !_isActuallyVideo) ? null : _openVideoPreviewScreen,
                        child: Stack(
                          alignment: Alignment.bottomCenter,
                          children: [
                            Container(
                              width: 160,
                              height: 284,
                              decoration: BoxDecoration(
                                color: Colors.black,
                                borderRadius: BorderRadius.circular(20),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withOpacity(0.16),
                                    blurRadius: 12,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(20),
                                child: thumbnailWidget,
                              ),
                            ),
                            if (!widget.isPostMode && _isActuallyVideo) ...[
                              Positioned.fill(
                                child: Center(
                                  child: Container(
                                    width: 48,
                                    height: 48,
                                    decoration: BoxDecoration(
                                      color: Colors.black.withOpacity(0.65),
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 30),
                                  ),
                                ),
                              ),
                              Positioned(
                                bottom: 12,
                                child: GestureDetector(
                                  onTap: () async {
                                    final result = await Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => EditCoverScreen(
                                          videoPath: widget.mediaPath,
                                          currentCoverPath: _customCoverPath,
                                        ),
                                      ),
                                    );
                                    if (result != null && result.toString().isNotEmpty) {
                                      setState(() {
                                        _customCoverPath = result.toString();
                                      });
                                    }
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                                    decoration: BoxDecoration(
                                      color: Colors.black.withOpacity(0.75),
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(color: Colors.white24, width: 0.8),
                                    ),
                                    child: const Text(
                                      'Edit cover',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(height: 20),

                    // Write Caption Text Field
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: TextField(
                        controller: _captionController,
                        maxLines: 4,
                        minLines: 2,
                        style: const TextStyle(color: Color(0xFF0F172A), fontSize: 15),
                        decoration: const InputDecoration(
                          hintText: 'Write a caption and add hashtags...',
                          hintStyle: TextStyle(color: Color(0xFF94A3B8), fontSize: 15),
                          border: InputBorder.none,
                        ),
                      ),
                    ),

                    const SizedBox(height: 12),

                    // Quick Action Chips (# Hashtags)
                    Row(
                      children: [
                        _buildQuickChip('# Hashtags', Icons.tag, onTap: _addHashtagPrompt),
                      ],
                    ),

                    const SizedBox(height: 16),

                    if (!widget.isVideo && widget.audioTitle != null && widget.audioTitle!.isNotEmpty) ...[
                      _buildOptionRow(
                        icon: Icons.music_note_rounded,
                        title: 'Audio: ${widget.audioTitle}',
                        onTap: () {},
                      ),
                      const SizedBox(height: 12),
                    ],

                    // List Options (Add location -> opens Interactive Map Picker)
                    Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: (_selectedLocation != null && _selectedLocation!.trim().isNotEmpty)
                              ? const Color(0xFF007AFF)
                              : const Color(0xFFE2E8F0),
                        ),
                      ),
                      child: Material(
                        color: Colors.transparent,
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(horizontal: 14),
                          onTap: _openLocationMapPicker,
                          leading: Icon(
                            (_selectedLocation != null && _selectedLocation!.trim().isNotEmpty)
                                ? Icons.location_on_rounded
                                : Icons.location_on_outlined,
                            color: (_selectedLocation != null && _selectedLocation!.trim().isNotEmpty)
                                ? const Color(0xFFEF0028)
                                : const Color(0xFF0F172A),
                            size: 22,
                          ),
                          title: Text(
                            (_selectedLocation != null && _selectedLocation!.trim().isNotEmpty)
                                ? _selectedLocation!
                                : 'Add location',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Color(0xFF0F172A),
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (_selectedLocation != null && _selectedLocation!.trim().isNotEmpty)
                                GestureDetector(
                                  onTap: () {
                                    setState(() {
                                      _selectedLocation = null;
                                    });
                                  },
                                  child: const Padding(
                                    padding: EdgeInsets.only(right: 6),
                                    child: Icon(Icons.close_rounded, color: Color(0xFF64748B), size: 19),
                                  ),
                                ),
                              const Icon(Icons.chevron_right, color: Color(0xFF64748B), size: 22),
                            ],
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(height: 12),

                    // Enable / Disable Deal Switch Row + Inline Expiry Date & Time Field
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.03),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.local_offer_outlined, color: Color(0xFF0B6638), size: 24),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Text(
                                  _isDealEnabled
                                      ? (_selectedDeal == null ? 'Deal Enabled (Tap to setup)' : 'Deal: ${_selectedDeal!['title']}')
                                      : 'Add deal',
                                  style: TextStyle(
                                    color: const Color(0xFF0F172A),
                                    fontSize: 16,
                                    fontWeight: _isDealEnabled ? FontWeight.bold : FontWeight.w600,
                                  ),
                                ),
                              ),
                              Switch(
                                value: _isDealEnabled,
                                activeColor: const Color(0xFF0B6638),
                                onChanged: (value) {
                                  setState(() {
                                    _isDealEnabled = value;
                                  });
                                  if (value) {
                                    _showAddDealModal();
                                  }
                                },
                              ),
                              ],
                            ),
                            if (_isDealEnabled) ...[
                              const Divider(color: Color(0xFFE2E8F0), height: 14),
                              if (_selectedDeal != null) ...[
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  children: [
                                    if ((_selectedDeal!['offerPrice'] ?? _selectedDeal!['price']) != null)
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFECFDF5),
                                          borderRadius: BorderRadius.circular(8),
                                          border: Border.all(color: const Color(0xFFA7F3D0)),
                                        ),
                                        child: Text(
                                          'Offer: ${_selectedDeal!['offerPrice'] ?? _selectedDeal!['price']}',
                                          style: const TextStyle(color: Color(0xFF065F46), fontSize: 12, fontWeight: FontWeight.w700),
                                        ),
                                      ),
                                    if (_selectedDeal!['discount'] != null && _selectedDeal!['discount'].toString().trim().isNotEmpty)
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFFFF0F2),
                                          borderRadius: BorderRadius.circular(8),
                                          border: Border.all(color: const Color(0xFFFFB3C0)),
                                        ),
                                        child: Text(
                                          'Discount: ${_selectedDeal!['discount']}',
                                          style: const TextStyle(color: Color(0xFFC40020), fontSize: 12, fontWeight: FontWeight.w700),
                                        ),
                                      ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFEFF6FF),
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(color: const Color(0xFFBFDBFE)),
                                      ),
                                      child: Text(
                                        'Can Swipe: ${_selectedDeal!['dealSwipeLimit'] ?? _selectedDeal!['maxSwipes'] ?? 1}x',
                                        style: const TextStyle(color: Color(0xFF1D4ED8), fontSize: 12, fontWeight: FontWeight.w700),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                              ],
                              // Inline Expiry Date & Time Field
                              const Text(
                                'Expiry Date & Time (Deal auto-removes after expiry)',
                                style: TextStyle(
                                  color: Color(0xFF475569),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Builder(
                                builder: (ctx) {
                                  final currentExpiryDt = parseDealExpiryDateTime(
                                        _selectedDeal?['dealExpiryDateTime'] ?? _selectedDeal?['dealExpiry'],
                                      ) ??
                                      DateTime.now().add(const Duration(days: 7));
                                  final dateLabel = '${currentExpiryDt.day.toString().padLeft(2, '0')}/${currentExpiryDt.month.toString().padLeft(2, '0')}/${currentExpiryDt.year}';
                                  final timeLabel = TimeOfDay.fromDateTime(currentExpiryDt).format(ctx);

                                  return Row(
                                    children: [
                                      Expanded(
                                        child: InkWell(
                                          borderRadius: BorderRadius.circular(10),
                                          onTap: () async {
                                            final pickedDate = await showDatePicker(
                                              context: context,
                                              initialDate: currentExpiryDt.isBefore(DateTime.now()) ? DateTime.now() : currentExpiryDt,
                                              firstDate: DateTime.now(),
                                              lastDate: DateTime.now().add(const Duration(days: 365)),
                                            );
                                            if (pickedDate != null) {
                                              final updatedDt = DateTime(
                                                pickedDate.year,
                                                pickedDate.month,
                                                pickedDate.day,
                                                currentExpiryDt.hour,
                                                currentExpiryDt.minute,
                                              );
                                              setState(() {
                                                _selectedDeal ??= {
                                                  'title': 'Flat off · Chicken Tikka Masala',
                                                  'offerPrice': '₹17.00',
                                                  'price': '₹17.00',
                                                  'originalPrice': '₹20.00',
                                                  'discount': '15% OFF',
                                                  'dealSwipeLimit': 1,
                                                  'maxSwipes': 1,
                                                };
                                                _selectedDeal!['dealExpiry'] = updatedDt.toIso8601String();
                                                _selectedDeal!['dealExpiryDateTime'] = updatedDt.toIso8601String();
                                              });
                                            }
                                          },
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFF8FAFC),
                                              borderRadius: BorderRadius.circular(10),
                                              border: Border.all(color: const Color(0xFFCBD5E1)),
                                            ),
                                            child: Row(
                                              children: [
                                                const Icon(Icons.calendar_today_outlined, size: 16, color: Color(0xFF0B6638)),
                                                const SizedBox(width: 8),
                                                Expanded(
                                                  child: Text(
                                                    dateLabel,
                                                    style: const TextStyle(color: Color(0xFF0F172A), fontSize: 13, fontWeight: FontWeight.w600),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: InkWell(
                                          borderRadius: BorderRadius.circular(10),
                                          onTap: () async {
                                            final pickedTime = await showTimePicker(
                                              context: context,
                                              initialTime: TimeOfDay.fromDateTime(currentExpiryDt),
                                            );
                                            if (pickedTime != null) {
                                              final updatedDt = DateTime(
                                                currentExpiryDt.year,
                                                currentExpiryDt.month,
                                                currentExpiryDt.day,
                                                pickedTime.hour,
                                                pickedTime.minute,
                                              );
                                              setState(() {
                                                _selectedDeal ??= {
                                                  'title': 'Flat off · Chicken Tikka Masala',
                                                  'offerPrice': '₹17.00',
                                                  'price': '₹17.00',
                                                  'originalPrice': '₹20.00',
                                                  'discount': '15% OFF',
                                                  'dealSwipeLimit': 1,
                                                  'maxSwipes': 1,
                                                };
                                                _selectedDeal!['dealExpiry'] = updatedDt.toIso8601String();
                                                _selectedDeal!['dealExpiryDateTime'] = updatedDt.toIso8601String();
                                              });
                                            }
                                          },
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFF8FAFC),
                                              borderRadius: BorderRadius.circular(10),
                                              border: Border.all(color: const Color(0xFFCBD5E1)),
                                            ),
                                            child: Row(
                                              children: [
                                                const Icon(Icons.access_time_rounded, size: 16, color: Color(0xFF0B6638)),
                                                const SizedBox(width: 8),
                                                Expanded(
                                                  child: Text(
                                                    timeLabel,
                                                    style: const TextStyle(color: Color(0xFF0F172A), fontSize: 13, fontWeight: FontWeight.w600),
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
                              const SizedBox(height: 12),

                              // Inline Deal Swipe Count Selector (e.g., 1, 2, 3, 5, 10 times)
                              const Text(
                                'Deal Swipe Count (Select how many times user can swipe)',
                                style: TextStyle(
                                  color: Color(0xFF475569),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Builder(
                                builder: (ctx) {
                                  final int currentSwipeLimit = int.tryParse(
                                        (_selectedDeal?['dealSwipeLimit'] ?? _selectedDeal?['maxSwipes'] ?? '1').toString(),
                                      ) ??
                                      1;
                                  return Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    crossAxisAlignment: WrapCrossAlignment.center,
                                    children: [
                                      for (final countVal in [1, 2, 3, 5, 10])
                                        InkWell(
                                          borderRadius: BorderRadius.circular(8),
                                          onTap: () {
                                            setState(() {
                                              _selectedDeal ??= {
                                                'title': 'Flat off · Chicken Tikka Masala',
                                                'offerPrice': '₹17.00',
                                                'price': '₹17.00',
                                                'originalPrice': '₹20.00',
                                                'discount': '15% OFF',
                                              };
                                              _selectedDeal!['dealSwipeLimit'] = countVal;
                                              _selectedDeal!['maxSwipes'] = countVal;
                                            });
                                          },
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                                            decoration: BoxDecoration(
                                              color: currentSwipeLimit == countVal
                                                  ? const Color(0xFF0B6638)
                                                  : const Color(0xFFF8FAFC),
                                              borderRadius: BorderRadius.circular(8),
                                              border: Border.all(
                                                color: currentSwipeLimit == countVal
                                                    ? const Color(0xFF0B6638)
                                                    : const Color(0xFFCBD5E1),
                                              ),
                                            ),
                                            child: Text(
                                              countVal == 1 ? '1 Time' : '$countVal Times',
                                              style: TextStyle(
                                                color: currentSwipeLimit == countVal
                                                    ? Colors.white
                                                    : const Color(0xFF0F172A),
                                                fontSize: 12,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ),
                                        ),
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          InkWell(
                                            onTap: () {
                                              if (currentSwipeLimit > 1) {
                                                setState(() {
                                                  _selectedDeal!['dealSwipeLimit'] = currentSwipeLimit - 1;
                                                  _selectedDeal!['maxSwipes'] = currentSwipeLimit - 1;
                                                });
                                              }
                                            },
                                            borderRadius: BorderRadius.circular(8),
                                            child: Container(
                                              width: 28,
                                              height: 28,
                                              decoration: BoxDecoration(
                                                color: const Color(0xFFF1F5F9),
                                                borderRadius: BorderRadius.circular(8),
                                                border: Border.all(color: const Color(0xFFCBD5E1)),
                                              ),
                                              child: const Icon(Icons.remove, size: 15, color: Color(0xFF0F172A)),
                                            ),
                                          ),
                                          Padding(
                                            padding: const EdgeInsets.symmetric(horizontal: 8),
                                            child: Text(
                                              '${currentSwipeLimit}x',
                                              style: const TextStyle(
                                                color: Color(0xFF0F172A),
                                                fontSize: 13,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ),
                                          InkWell(
                                            onTap: () {
                                              setState(() {
                                                _selectedDeal ??= {
                                                  'title': 'Flat off · Chicken Tikka Masala',
                                                  'offerPrice': '₹17.00',
                                                  'price': '₹17.00',
                                                  'originalPrice': '₹20.00',
                                                  'discount': '15% OFF',
                                                };
                                                _selectedDeal!['dealSwipeLimit'] = currentSwipeLimit + 1;
                                                _selectedDeal!['maxSwipes'] = currentSwipeLimit + 1;
                                              });
                                            },
                                            borderRadius: BorderRadius.circular(8),
                                            child: Container(
                                              width: 28,
                                              height: 28,
                                              decoration: BoxDecoration(
                                                color: const Color(0xFFF1F5F9),
                                                borderRadius: BorderRadius.circular(8),
                                                border: Border.all(color: const Color(0xFFCBD5E1)),
                                              ),
                                              child: const Icon(Icons.add, size: 15, color: Color(0xFF0F172A)),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  );
                                },
                              ),
                              const SizedBox(height: 8),
                              InkWell(
                                onTap: _showAddDealModal,
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 8),
                                  child: Row(
                                    children: [
                                      Text(
                                        _selectedDeal == null ? 'Setup Deal Offer Details' : 'Edit Deal Offer Details',
                                        style: const TextStyle(color: Color(0xFF007AFF), fontSize: 14, fontWeight: FontWeight.bold),
                                      ),
                                      const Spacer(),
                                      const Icon(Icons.chevron_right, color: Color(0xFF64748B), size: 20),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                        ],
                      ),
                    ),

                    const SizedBox(height: 12),

                    // Dynamic Suggested Location Chips (GPS + Shop + Recent + Pick on Map)
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ActionChip(
                              avatar: const Icon(Icons.map_outlined, size: 16, color: Color(0xFFEF0028)),
                              label: const Text('Pick on Map'),
                              onPressed: _openLocationMapPicker,
                              backgroundColor: const Color(0xFFFFF5F6),
                              labelStyle: const TextStyle(
                                color: Color(0xFFEF0028),
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                                side: const BorderSide(color: Color(0xFFFFC5CE)),
                              ),
                            ),
                          ),
                          if (_isLoadingLocations && _suggestedLocations.isEmpty)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: const Color(0xFFE2E8F0)),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  SizedBox(
                                    width: 13,
                                    height: 13,
                                    child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF64748B)),
                                  ),
                                  SizedBox(width: 8),
                                  Text(
                                    'Detecting nearby locations...',
                                    style: TextStyle(
                                      color: Color(0xFF64748B),
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ..._suggestedLocations.map((loc) {
                            final isSelected = _selectedLocation == loc;
                            return Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ChoiceChip(
                                label: Text(loc),
                                selected: isSelected,
                                onSelected: (selected) {
                                  setState(() {
                                    _selectedLocation = selected ? loc : null;
                                  });
                                },
                                backgroundColor: Colors.white,
                                selectedColor: const Color(0xFF007AFF),
                                labelStyle: TextStyle(
                                  color: isSelected ? Colors.white : const Color(0xFF334155),
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                  side: BorderSide(color: isSelected ? const Color(0xFF007AFF) : const Color(0xFFE2E8F0)),
                                ),
                              ),
                            );
                          }),
                        ],
                      ),
                    ),

                    const SizedBox(height: 14),

                    // Interaction Settings Card (Comments, Likes, Sharing)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Padding(
                            padding: EdgeInsets.only(bottom: 10),
                            child: Text(
                              'Interaction Settings',
                              style: TextStyle(color: Color(0xFF475569), fontSize: 13, fontWeight: FontWeight.bold),
                            ),
                          ),
                          // Comments Switch
                          Row(
                            children: [
                              Icon(
                                _allowComments ? Icons.chat_bubble_outline : Icons.speaker_notes_off_outlined,
                                color: const Color(0xFF0F172A),
                                size: 20,
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text('Comments', style: TextStyle(color: Color(0xFF0F172A), fontSize: 15, fontWeight: FontWeight.w600)),
                                    Text(
                                      _allowComments ? 'Allow comments on this post' : 'Comments turned off (hidden)',
                                      style: TextStyle(color: _allowComments ? const Color(0xFF64748B) : const Color(0xFFEF0028), fontSize: 12),
                                    ),
                                  ],
                                ),
                              ),
                              Switch(
                                value: _allowComments,
                                activeColor: const Color(0xFF007AFF),
                                onChanged: (val) {
                                  setState(() {
                                    _allowComments = val;
                                  });
                                },
                              ),
                            ],
                          ),
                          const Divider(color: Color(0xFFE2E8F0), height: 16),

                          // Likes Switch
                          Row(
                            children: [
                              Icon(
                                _allowLikes ? Icons.favorite_border : Icons.heart_broken_outlined,
                                color: const Color(0xFF0F172A),
                                size: 20,
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text('Likes', style: TextStyle(color: Color(0xFF0F172A), fontSize: 15, fontWeight: FontWeight.w600)),
                                    Text(
                                      _allowLikes ? 'Show likes and allow liking' : 'Likes turned off (hidden)',
                                      style: TextStyle(color: _allowLikes ? const Color(0xFF64748B) : const Color(0xFFEF0028), fontSize: 12),
                                    ),
                                  ],
                                ),
                              ),
                              Switch(
                                value: _allowLikes,
                                activeColor: const Color(0xFF007AFF),
                                onChanged: (val) {
                                  setState(() {
                                    _allowLikes = val;
                                  });
                                },
                              ),
                            ],
                          ),
                          const Divider(color: Color(0xFFE2E8F0), height: 16),

                          // Sharing Switch
                          Row(
                            children: [
                              Icon(
                                _allowSharing ? Icons.send_rounded : Icons.send_and_archive_outlined,
                                color: const Color(0xFF0F172A),
                                size: 20,
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text('Sharing', style: TextStyle(color: Color(0xFF0F172A), fontSize: 15, fontWeight: FontWeight.w600)),
                                    Text(
                                      _allowSharing ? 'Allow sharing this post' : 'Sharing turned off (hidden)',
                                      style: TextStyle(color: _allowSharing ? const Color(0xFF64748B) : const Color(0xFFEF0028), fontSize: 12),
                                    ),
                                  ],
                                ),
                              ),
                              Switch(
                                value: _allowSharing,
                                activeColor: const Color(0xFF007AFF),
                                onChanged: (val) {
                                  setState(() {
                                    _allowSharing = val;
                                  });
                                },
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),

            // Bottom Action Buttons (Save draft | Share)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      // Save draft button
                      Expanded(
                        child: SizedBox(
                          height: 48,
                          child: OutlinedButton(
                            onPressed: _isPublishing ? null : _onSaveDraftPressed,
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFF0F172A),
                              side: const BorderSide(color: Color(0xFFCBD5E1)),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: const Text(
                              'Save draft',
                              style: TextStyle(
                                color: Color(0xFF0F172A),
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),

                      // Share button
                      Expanded(
                        child: SizedBox(
                          height: 48,
                          child: ElevatedButton(
                            onPressed: _isPublishing ? null : _onSharePressed,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF007AFF),
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: const Text(
                              'Share',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    widget.isPostMode ? 'Learn more about Posts.' : 'Learn more about Reels.',
                    style: const TextStyle(
                      color: Color(0xFF007AFF),
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickChip(String label, IconData icon, {required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: const Color(0xFF0F172A), size: 16),
            const SizedBox(width: 6),
            Text(
              label,
              style: const TextStyle(
                color: Color(0xFF0F172A),
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOptionRow({
    required IconData icon,
    required String title,
    required VoidCallback onTap,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Material(
        color: Colors.transparent,
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 14),
          onTap: onTap,
          leading: Icon(icon, color: const Color(0xFF0F172A), size: 22),
          title: Text(
            title,
            style: const TextStyle(color: Color(0xFF0F172A), fontSize: 15, fontWeight: FontWeight.w600),
          ),
          trailing: const Icon(Icons.chevron_right, color: Color(0xFF64748B), size: 22),
        ),
      ),
    );
  }
}

