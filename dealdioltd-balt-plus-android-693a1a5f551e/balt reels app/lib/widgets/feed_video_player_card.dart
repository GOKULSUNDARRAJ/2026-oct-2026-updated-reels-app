import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:visibility_detector/visibility_detector.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../audio_cache_manager.dart';
import 'home_feed_utils.dart';
import 'reel_player.dart';
import 'reel_text_overlay.dart';
class FeedVideoPlayerCard extends StatefulWidget {
  final Map<String, dynamic>? post;
  final String videoUrl;
  final String? imageUrl;
  final bool isTabActive;
  final VoidCallback? onTapNavigateToReels;

  const FeedVideoPlayerCard({
    Key? key,
    this.post,
    required this.videoUrl,
    this.imageUrl,
    this.isTabActive = true,
    this.onTapNavigateToReels,
  }) : super(key: key);

  @override
  State<FeedVideoPlayerCard> createState() => _FeedVideoPlayerCardState();
}

class _FeedVideoPlayerCardState extends State<FeedVideoPlayerCard> {
  VideoPlayerController? _controller;
  AudioPlayer? _bgAudioPlayer;
  final List<AudioPlayer> _multiAudioPlayers = [];
  List<Map<String, dynamic>> _multiAudioClipsData = [];
  final Set<int> _feedAudioPlayingClips = <int>{};
  final Set<int> _feedAudioLoadingClips = <int>{};
  bool _isFeedAudioReady = false;
  Timer? _imageLoopTimer;
  Timer? _imageClipTimer;
  List<Map<String, dynamic>> _videoClipsData = [];
  int _currentClipIndex = 0;
  bool _isInitialized = false;
  bool _isVisible = false;
  bool _isPlayingWithExternalAudio = false;
  StreamSubscription<Duration>? _audioPosSub;
  bool _isDisposed = false;
  bool _isLoadingVideo = false;
  bool _hasInitError = false;
  DateTime? _bufferingStartTime;

  void _releaseControllerOffscreen() {
    if (_controller != null) {
      _controller!.removeListener(_videoListener);
      try {
        _controller!.pause();
        _controller!.dispose();
      } catch (_) {}
      _controller = null;
      _isInitialized = false;
      _hasInitError = false;
      _isLoadingVideo = false;
    }
  }

  @override
  void initState() {
    super.initState();
    final rawClips = widget.post?['videoClips'] as List<dynamic>?;
    if (rawClips != null && rawClips.isNotEmpty) {
      _videoClipsData = List<Map<String, dynamic>>.from(rawClips);
    }
    _initController();
  }

  @override
  void didUpdateWidget(covariant FeedVideoPlayerCard oldWidget) {
    super.didUpdateWidget(oldWidget);

    final bool wasPending = !checkIsFinalComposited(oldWidget.post, videoUrl: oldWidget.videoUrl);
    final bool isNowFinal = checkIsFinalComposited(widget.post, videoUrl: widget.videoUrl);
    final String finalUrl = widget.videoUrl;

    if (wasPending && isNowFinal && finalUrl.isNotEmpty) {
      debugPrint("[MusicTrim] SCREEN = HOME");
      debugPrint("[MusicTrim] MODE = FINAL_READY");
      debugPrint("[MusicTrim] finalUrl = $finalUrl");

      _audioPosSub?.cancel();
      _audioPosSub = null;
      _isPlayingWithExternalAudio = false;
      _isFeedAudioReady = false;
      _imageLoopTimer?.cancel();
      _imageLoopTimer = null;
      _bgAudioPlayer?.stop();
      _bgAudioPlayer?.dispose();
      _bgAudioPlayer = null;
      for (final p in _multiAudioPlayers) {
        p.stop().catchError((_) {});
        p.dispose().catchError((_) {});
      }
      _multiAudioPlayers.clear();
      _feedAudioPlayingClips.clear();
      _feedAudioLoadingClips.clear();

      _controller?.removeListener(_videoListener);
      _controller?.dispose();
      _controller = null;
      _isInitialized = false;
      _initController();
      return;
    }

    if (oldWidget.videoUrl != widget.videoUrl || oldWidget.post?['id'] != widget.post?['id']) {
      _audioPosSub?.cancel();
      _audioPosSub = null;
      _isPlayingWithExternalAudio = false;
      _isFeedAudioReady = false;
      _imageLoopTimer?.cancel();
      _imageLoopTimer = null;
      _bgAudioPlayer?.stop();
      _bgAudioPlayer?.dispose();
      _bgAudioPlayer = null;
      for (final p in _multiAudioPlayers) {
        p.stop().catchError((_) {});
        p.dispose().catchError((_) {});
      }
      _multiAudioPlayers.clear();
      _feedAudioPlayingClips.clear();
      _feedAudioLoadingClips.clear();

      _controller?.removeListener(_videoListener);
      _controller?.dispose();
      _controller = null;
      _isInitialized = false;
      _initController();
      return;
    }

    if (!widget.isTabActive) {
      _controller?.pause();
      _bgAudioPlayer?.pause();
      for (final p in _multiAudioPlayers) {
        p.pause().catchError((_) {});
      }
      if (FeedVideoManager.isActive(widget.videoUrl)) {
        FeedVideoManager.stopAll();
      }
    } else if (widget.isTabActive && _isVisible && _isInitialized) {
      FeedVideoManager.setActive(widget.videoUrl, _controller, audioPlayer: _bgAudioPlayer, multiAudioPlayers: _multiAudioPlayers);
      _controller?.play();
      _bgAudioPlayer?.resume();
      if (_multiAudioPlayers.isNotEmpty) {
        _syncAudioTracksForFeed(_controller?.value.position.inMilliseconds ?? 0);
      }
    }
  }

  void _syncAudioTracksForFeed(int posMs) {
    if (!_isFeedAudioReady || _multiAudioPlayers.isEmpty || _multiAudioClipsData.isEmpty) return;
    final post = widget.post ?? {};
    final totalReelMs = resolveReelDurationMs(post);
    for (int i = 0; i < _multiAudioPlayers.length && i < _multiAudioClipsData.length; i++) {
      final p = _multiAudioPlayers[i];
      final ac = _multiAudioClipsData[i];

      final int startTimeMs = (ac['startTimeMs'] as num?)?.toInt() ?? 0;
      final int durationMs = (ac['durationMs'] as num?)?.toInt() ?? totalReelMs;
      final int trimStartMs = (ac['trimStartMs'] as num?)?.toInt() ?? 0;
      final int endTimeMs = startTimeMs + durationMs;

      final bool inRange = posMs >= startTimeMs && posMs < endTimeMs;

      if (inRange && widget.isTabActive && _isVisible) {
        if (_feedAudioLoadingClips.contains(i)) continue;

        if (!_feedAudioPlayingClips.contains(i)) {
          _feedAudioLoadingClips.add(i);
          _feedAudioPlayingClips.add(i);

          final int elapsedInClip = posMs - startTimeMs;
          final int targetSourceMs = trimStartMs + elapsedInClip;

          debugPrint('[MusicTrim] SCREEN = HOME | Starting audio clip #$i at timeline ${posMs}ms (source seek: ${targetSourceMs}ms)');
          p.seek(Duration(milliseconds: targetSourceMs)).then((_) {
            _feedAudioLoadingClips.remove(i);
            if (widget.isTabActive && _isVisible && mounted && _feedAudioPlayingClips.contains(i)) {
              p.resume().catchError((_) {});
            }
          }).catchError((_) {
            _feedAudioLoadingClips.remove(i);
            _feedAudioPlayingClips.remove(i);
          });
        }
      } else {
        if (_feedAudioPlayingClips.contains(i) || _feedAudioLoadingClips.contains(i)) {
          _feedAudioPlayingClips.remove(i);
          _feedAudioLoadingClips.remove(i);
          p.pause().catchError((_) {});
        }
      }
    }
  }

  void _startImageLoopTimer(int durationMs, int musicStartMs) {
    _imageLoopTimer?.cancel();
    _imageLoopTimer = Timer.periodic(Duration(milliseconds: durationMs), (timer) {
      if (!mounted || _bgAudioPlayer == null || !_isVisible || !widget.isTabActive) return;
      _bgAudioPlayer!.seek(Duration(milliseconds: musicStartMs)).then((_) {
        if (mounted && _isVisible && widget.isTabActive && _bgAudioPlayer != null) {
          _bgAudioPlayer!.resume();
        }
      });
    });
  }

  int _calculateReelTimelinePositionMs() {
    if (_videoClipsData.length <= 1) {
      return _controller?.value.position.inMilliseconds ?? 0;
    }
    int cumulativeMs = 0;
    for (int i = 0; i < _currentClipIndex && i < _videoClipsData.length; i++) {
      final c = _videoClipsData[i];
      final int trimStart = (c['trimStartMs'] as num?)?.toInt() ?? 0;
      final int trimEnd = (c['trimEndMs'] as num?)?.toInt() ?? ((c['sourceDurationMs'] as num?)?.toInt() ?? 5000);
      final double speed = (c['speed'] as num?)?.toDouble() ?? 1.0;
      final int rawDur = (trimEnd > trimStart) ? (trimEnd - trimStart) : 5000;
      final int durMs = ((rawDur > 0 ? rawDur : 5000) / (speed > 0 ? speed : 1.0)).round();
      cumulativeMs += durMs;
    }
    final clip = _videoClipsData.isNotEmpty && _currentClipIndex < _videoClipsData.length
        ? _videoClipsData[_currentClipIndex]
        : null;
    final int videoTrimStartMs = (clip?['trimStartMs'] as num?)?.toInt() ?? 0;
    final int clipPos = (_controller?.value.position.inMilliseconds ?? 0) - videoTrimStartMs;
    return cumulativeMs + (clipPos > 0 ? clipPos : 0);
  }

  void _initController() async {
    final post = widget.post ?? {};
    final bool isFinalComposited = checkIsFinalComposited(post, videoUrl: widget.videoUrl);

    final rawClips = post['videoClips'] as List<dynamic>?;
    if (rawClips != null && rawClips.isNotEmpty) {
      _videoClipsData = List<Map<String, dynamic>>.from(rawClips);
    } else {
      _videoClipsData = [];
    }

    final localVid = post['localVideoPath']?.toString() ?? '';
    final bool hasLocalFile = localVid.isNotEmpty &&
        !localVid.startsWith('http') &&
        File(localVid).existsSync() &&
        File(localVid).lengthSync() > 1000;

    final String vUrl = post['videoUrl']?.toString() ?? widget.videoUrl;
    String path = '';
    if (hasLocalFile && _videoClipsData.length <= 1) {
      path = localVid;
    } else if (isFinalComposited && vUrl.isNotEmpty && vUrl.startsWith('http')) {
      path = vUrl;
    } else if (!isFinalComposited) {
      final resolved = resolveSourceVideo(post);
      if (resolved.isNotEmpty) {
        path = resolved;
      }
    }
    if (path.isEmpty) {
      path = widget.videoUrl;
    }
    if (path.isEmpty) {
      path = resolveSourceVideo(post);
    }

    final bool hasSelected = checkHasSelectedMusic(post);
    final bool isImage = checkIsImageMedia(post, videoUrl: path);
    final bool isVideo = !isImage;
    final double videoVol = resolveVideoVolume(post);
    final double musicVol = resolveMusicVolume(post);
    final int trimStartMs = (post['trimStartMs'] as num?)?.toInt() ?? 0;
    final int trimDurationMs = resolveMusicTrimDurationMs(post);
    final int musicStopAtMs = trimStartMs + trimDurationMs;
    final int imageDurationMs = resolveImageDurationMs(post);

    debugPrint('[MusicTrim] SCREEN = HOME');
    debugPrint('[MusicTrim] MODE = ${isFinalComposited ? "FINAL" : (hasSelected ? "PENDING" : "ORIGINAL_ONLY")}');
    debugPrint('[MusicTrim] postId = ${post['id']}');
    debugPrint('[MusicTrim] isVideo = $isVideo');
    debugPrint('[MusicTrim] hasSelected = $hasSelected');
    debugPrint('[MusicTrim] isFinalComposited = $isFinalComposited');
    debugPrint('[MusicTrim] videoVolume = $videoVol');
    debugPrint('[MusicTrim] musicVolume = $musicVol');
    debugPrint('[MusicTrim] trimStartMs = $trimStartMs');
    debugPrint('[MusicTrim] trimDurationMs = $trimDurationMs');
    debugPrint('[MusicTrim] localVideoPath = $localVid');
    debugPrint('[MusicTrim] resolvedVideoPath = $path');

    if (_videoClipsData.length > 1 && !isFinalComposited) {
      if (hasSelected) {
        _isPlayingWithExternalAudio = true;
        _initExternalAudio(post, trimStartMs);
      } else {
        _isPlayingWithExternalAudio = false;
        _bgAudioPlayer?.stop();
        _bgAudioPlayer?.dispose();
        _bgAudioPlayer = null;
      }
      await _loadClipAtIndex(_currentClipIndex);
      return;
    }

    // Priority 1: Image media (Pending or Final, with or without music)
    if (isImage) {
      final imagePath = resolveImagePath(post);
      if (hasSelected && !isFinalComposited) {
        _isPlayingWithExternalAudio = true;
        _initExternalAudio(post, trimStartMs);
        _startImageLoopTimer(imageDurationMs, trimStartMs);
      } else {
        _isPlayingWithExternalAudio = false;
        _bgAudioPlayer?.stop();
        _bgAudioPlayer?.dispose();
        _bgAudioPlayer = null;
      }

      if (mounted) {
        setState(() {
          _isInitialized = true;
        });
        if (widget.isTabActive && _isVisible && _isPlayingWithExternalAudio && _bgAudioPlayer != null) {
          FeedVideoManager.setActive(widget.videoUrl, null, audioPlayer: _bgAudioPlayer);
          _bgAudioPlayer?.resume();
        }
      }
      return;
    }

    if (hasSelected && !isFinalComposited) {
      _isPlayingWithExternalAudio = true;
      _initExternalAudio(post, trimStartMs);
    } else {
      _isPlayingWithExternalAudio = false;
      _bgAudioPlayer?.stop();
      _bgAudioPlayer?.dispose();
      _bgAudioPlayer = null;
    }

    await _loadVideoFromPath(path, null);
  }

  Future<void> _loadClipAtIndex(int index) async {
    if (index < 0 || index >= _videoClipsData.length) return;
    _currentClipIndex = index;
    final clip = _videoClipsData[index];
    final post = widget.post ?? {};
    final bool isFinal = checkIsFinalComposited(post, videoUrl: widget.videoUrl);
    final path = (clip['mediaPath'] ??
        clip['path'] ??
        clip['localPath'] ??
        clip['imagePath'] ??
        clip['localImagePath'] ??
        clip['mockUrl'] ??
        clip['videoUrl'] ??
        clip['video_url'] ??
        clip['mediaUrl'] ??
        post['videoUrl'] ??
        post['video_url'] ??
        post['mediaUrl'] ??
        '').toString();

    final String cleanPath = path.startsWith('file://') ? path.replaceFirst('file://', '') : path;
    final bool isClipImage = !isFinal && (
        (clip['isVideo'] == false) ||
        cleanPath.toLowerCase().endsWith('.jpg') ||
        cleanPath.toLowerCase().endsWith('.jpeg') ||
        cleanPath.toLowerCase().endsWith('.png') ||
        cleanPath.toLowerCase().endsWith('.webp')
    );

    if (isClipImage) {
      _imageClipTimer?.cancel();
      _controller?.removeListener(_videoListener);
      _controller?.pause();
      _controller?.dispose();
      _controller = null;

      final int trimStart = (clip['trimStartMs'] as num?)?.toInt() ?? 0;
      final int trimEnd = (clip['trimEndMs'] as num?)?.toInt() ?? ((clip['sourceDurationMs'] as num?)?.toInt() ?? 5000);
      final double speed = (clip['speed'] as num?)?.toDouble() ?? 1.0;
      final int rawDur = (trimEnd > trimStart) ? (trimEnd - trimStart) : 5000;
      final int durMs = ((rawDur > 0 ? rawDur : 5000) / (speed > 0 ? speed : 1.0)).round();

      if (mounted) {
        setState(() {
          _isInitialized = true;
        });
      }

      if (_isPlayingWithExternalAudio && _bgAudioPlayer != null && widget.isTabActive && _isVisible) {
        FeedVideoManager.setActive(widget.videoUrl, null, audioPlayer: _bgAudioPlayer);
        _bgAudioPlayer!.resume();
      }

      _imageClipTimer = Timer(Duration(milliseconds: durMs), () {
        if (mounted && _videoClipsData.length > 1 && !checkIsFinalComposited(widget.post, videoUrl: widget.videoUrl)) {
          _currentClipIndex = (_currentClipIndex + 1) % _videoClipsData.length;
          if (_currentClipIndex == 0 && _isPlayingWithExternalAudio && _bgAudioPlayer != null) {
            final int musicStartMs = (widget.post?['trimStartMs'] as num?)?.toInt() ?? 0;
            _bgAudioPlayer!.seek(Duration(milliseconds: musicStartMs)).then((_) {
              if (widget.isTabActive && _isVisible && mounted && _bgAudioPlayer != null) {
                _bgAudioPlayer!.resume();
              }
            });
          }
          _loadClipAtIndex(_currentClipIndex);
        }
      });
      return;
    }

    _imageClipTimer?.cancel();
    _imageClipTimer = null;
    await _loadVideoFromPath(path, clip);
  }

  Future<void> _loadVideoFromPath(String path, Map<String, dynamic>? clipData) async {
    if (path.isEmpty || _isDisposed) return;
    if (_isLoadingVideo) return;
    _isLoadingVideo = true;

    String cleanPath = path.trim();
    if (cleanPath.startsWith('file://')) {
      cleanPath = cleanPath.replaceFirst('file://', '');
    }
    final post = widget.post ?? {};
    final localVid = post['localVideoPath']?.toString() ?? '';
    final bool hasLocalFile = localVid.isNotEmpty &&
        !localVid.startsWith('http') &&
        File(localVid).existsSync() &&
        File(localVid).lengthSync() > 1000;
    if (hasLocalFile && _videoClipsData.length <= 1) {
      cleanPath = localVid;
    }
    final bool isFinalComposited = checkIsFinalComposited(post, videoUrl: widget.videoUrl);
    final double videoVol = resolveVideoVolume(post);
    final bool hasSelected = checkHasSelectedMusic(post);
    final int trimStartMs = (post['trimStartMs'] as num?)?.toInt() ?? 0;

    final oldController = _controller;
    oldController?.removeListener(_videoListener);

    VideoPlayerController? newCtrl;
    bool success = false;

    // 1. Try pre-cached disk file if it exists and is sufficiently large (> 50KB)
    if (cleanPath.startsWith('http')) {
      try {
        final cachedInfo = await ReelsCacheManager.instance.getFileFromCache(cleanPath);
        if (cachedInfo != null && cachedInfo.file.existsSync() && cachedInfo.file.lengthSync() > 50000) {
          final testCtrl = VideoPlayerController.file(cachedInfo.file);
          await testCtrl.initialize().timeout(const Duration(seconds: 4));
          newCtrl = testCtrl;
          success = true;
          debugPrint("[FeedVideo] Initialized from cache: ${cachedInfo.file.path}");
        }
      } catch (cacheErr) {
        debugPrint("[FeedVideo] Cache file corrupted or failed, purging from cache: $cacheErr");
        ReelsCacheManager.instance.removeFile(cleanPath).catchError((_) {});
      }
    }

    // 2. Try local file if not http
    if (!success && !cleanPath.startsWith('http')) {
      final localFile = File(cleanPath);
      if (localFile.existsSync() && localFile.lengthSync() > 1000) {
        try {
          final testCtrl = VideoPlayerController.file(localFile);
          await testCtrl.initialize().timeout(const Duration(seconds: 5));
          newCtrl = testCtrl;
          success = true;
          debugPrint("[FeedVideo] Initialized from local file: $cleanPath");
        } catch (localErr) {
          debugPrint("[FeedVideo] Local file initialization failed: $localErr");
          final fallbackUrl = (post['videoUrl'] ?? widget.videoUrl).toString();
          if (fallbackUrl.startsWith('http')) {
            cleanPath = fallbackUrl;
          }
        }
      }
    }

    // 3. Fall back directly to network URL streaming
    if (!success && cleanPath.startsWith('http')) {
      try {
        final testCtrl = VideoPlayerController.networkUrl(Uri.parse(cleanPath));
        await testCtrl.initialize().timeout(const Duration(seconds: 8));
        newCtrl = testCtrl;
        success = true;
        debugPrint("[FeedVideo] Initialized via network streaming: $cleanPath");
        ReelsCacheManager.instance.getSingleFile(cleanPath).then((_) {}).catchError((_) {});
      } catch (netErr) {
        debugPrint("[FeedVideo] Network streaming failed: $netErr");
      }
    }

    // 4. One retry for network streaming if first attempt timed out
    if (!success && cleanPath.startsWith('http') && !_isDisposed) {
      try {
        await Future.delayed(const Duration(milliseconds: 800));
        if (!_isDisposed && mounted) {
          final testCtrl = VideoPlayerController.networkUrl(Uri.parse(cleanPath));
          await testCtrl.initialize().timeout(const Duration(seconds: 10));
          newCtrl = testCtrl;
          success = true;
          debugPrint("[FeedVideo] Network streaming succeeded on retry: $cleanPath");
        }
      } catch (retryErr) {
        debugPrint("[FeedVideo] Retry failed: $retryErr");
      }
    }

    _isLoadingVideo = false;

    if (!success || newCtrl == null || _isDisposed) {
      debugPrint('[FeedVideo] Video failed to initialize after all fallbacks: $cleanPath');
      if (mounted) {
        setState(() {
          _isInitialized = true;
          _hasInitError = true;
        });
      }
      oldController?.dispose();
      return;
    }

    try {
      _controller = newCtrl;
      final bool isMultiClipPending = _videoClipsData.length > 1 && !isFinalComposited;
      _controller!.setLooping(!isMultiClipPending);
      _controller!.addListener(_videoListener);

      final speed = (clipData?['speed'] as num?)?.toDouble() ?? 1.0;
      if (speed != 1.0 && speed > 0) {
        await _controller!.setPlaybackSpeed(speed);
      }

      final double effectiveControllerVol = isFinalComposited ? 1.0 : videoVol;
      await _controller!.setVolume(effectiveControllerVol);

      final int videoTrimStartMs = (clipData?['trimStartMs'] as num?)?.toInt() ?? 0;
      if (!isFinalComposited && videoTrimStartMs > 0) {
        await _controller!.seekTo(Duration(milliseconds: videoTrimStartMs));
      } else {
        await _controller!.seekTo(Duration.zero);
      }

      if (mounted) {
        setState(() {
          _isInitialized = true;
          _hasInitError = false;
        });

        if (widget.isTabActive && _isVisible) {
          FeedVideoManager.setActive(widget.videoUrl, _controller, audioPlayer: _bgAudioPlayer, multiAudioPlayers: _multiAudioPlayers);
          _controller?.play();
        }
      }

      if (hasSelected && !isFinalComposited && _bgAudioPlayer == null && _multiAudioPlayers.isEmpty) {
        _isPlayingWithExternalAudio = true;
        _initExternalAudio(post, trimStartMs);
      } else if (_isPlayingWithExternalAudio && widget.isTabActive && _isVisible) {
        if (_multiAudioPlayers.isNotEmpty) {
          _syncAudioTracksForFeed(_controller?.value.position.inMilliseconds ?? 0);
        } else if (_bgAudioPlayer != null) {
          _bgAudioPlayer!.resume();
        }
      }
      oldController?.dispose();
    } catch (e) {
      debugPrint('FeedVideoPlayer setup error: $e');
      if (mounted) {
        setState(() {
          _isInitialized = true;
          _hasInitError = true;
        });
      }
    }
  }

  Future<void> _initExternalAudio(Map<String, dynamic> post, int trimStartMs) async {
    _isFeedAudioReady = false;
    final int trimDurationMs = resolveMusicTrimDurationMs(post);
    final double musicVol = resolveMusicVolume(post);

    final rawClips = post['audioClips'];
    if (rawClips is List && rawClips.isNotEmpty) {
      _multiAudioClipsData = List<Map<String, dynamic>>.from(rawClips);
      for (final p in _multiAudioPlayers) {
        p.stop().catchError((_) {});
        p.dispose().catchError((_) {});
      }
      _multiAudioPlayers.clear();
      _feedAudioPlayingClips.clear();
      _feedAudioLoadingClips.clear();

      debugPrint('[MusicTrim] SCREEN = HOME | Found ${_multiAudioClipsData.length} multi-audio clips');
      for (int i = 0; i < _multiAudioClipsData.length; i++) {
        final ac = _multiAudioClipsData[i];
        final player = AudioPlayer();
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
        _multiAudioPlayers.add(player);

        final String? soundSource = ac['localPath']?.toString() ?? ac['audioPath']?.toString() ?? ac['audioUrl']?.toString();
        if (soundSource != null && soundSource.trim().isNotEmpty) {
          final src = soundSource.trim();
          Source source;
          if (src.startsWith('http')) {
            final cached = await AudioCacheManager.instance.getCachedFilePath(src);
            if (cached != null && File(cached).existsSync() && File(cached).lengthSync() > 1000) {
              source = DeviceFileSource(cached);
            } else {
              source = UrlSource(src);
              AudioCacheManager.instance.preCacheTrack(src).catchError((_) {});
            }
          } else if (File(src).existsSync()) {
            source = DeviceFileSource(src);
          } else {
            source = UrlSource(src);
          }

          await player.setSource(source);
          final double vol = (ac['volume'] as num?)?.toDouble() ?? musicVol;
          await player.setVolume(vol);
          await player.setReleaseMode(ReleaseMode.stop);
          final int clipTrimStart = (ac['trimStartMs'] as num?)?.toInt() ?? 0;
          final int startTime = (ac['startTimeMs'] as num?)?.toInt() ?? 0;
          final int durMs = (ac['durationMs'] as num?)?.toInt() ?? 0;
          debugPrint('[MusicTrim] SCREEN = HOME | Clip #$i: "${ac['audioName'] ?? 'Audio'}" | Timeline: ${startTime}ms - ${startTime + durMs}ms (${durMs}ms) | SourceTrim: ${clipTrimStart}ms');
          if (clipTrimStart > 0) {
            await player.seek(Duration(milliseconds: clipTrimStart));
          }
          if (startTime == 0 && widget.isTabActive && _isVisible) {
            _feedAudioPlayingClips.add(i);
            await player.resume();
          }
        }
      }

      if (mounted) {
        _isFeedAudioReady = true;
        _isPlayingWithExternalAudio = true;
        if (widget.isTabActive && _isVisible) {
          FeedVideoManager.setActive(widget.videoUrl, _controller, multiAudioPlayers: _multiAudioPlayers);
          if (_controller != null && !_controller!.value.isPlaying) {
            _controller!.play();
          }
          _syncAudioTracksForFeed(_controller?.value.position.inMilliseconds ?? 0);
        }
      }
      return;
    }

    try {
      final player = AudioPlayer();
      await player.setAudioContext(AudioContext(
        android: const AudioContextAndroid(
          contentType: AndroidContentType.music,
          usageType: AndroidUsageType.media,
          audioFocus: AndroidAudioFocus.none,
        ),
        iOS: AudioContextIOS(
          category: AVAudioSessionCategory.ambient,
          options: const {},
        ),
      ));

      _bgAudioPlayer = player;

      String? soundSource;
      if (rawClips is List && rawClips.isNotEmpty) {
        final first = rawClips.first;
        if (first is Map) {
          final lp = first['localPath']?.toString() ?? first['audioPath']?.toString();
          if (lp != null && lp.isNotEmpty && File(lp).existsSync()) {
            soundSource = lp;
          } else {
            soundSource = first['audioUrl']?.toString() ?? first['path']?.toString();
          }
        }
      }
      if (soundSource == null || soundSource.isEmpty) {
        final ap = post['audioPath']?.toString();
        if (ap != null && ap.isNotEmpty && File(ap).existsSync()) {
          soundSource = ap;
        } else {
          soundSource = post['audioUrl']?.toString() ?? post['soundUrl']?.toString();
        }
      }

      if (soundSource != null && soundSource.trim().isNotEmpty) {
        final src = soundSource.trim();
        Source source;
        if (src.startsWith('http')) {
          source = UrlSource(src);
        } else if (File(src).existsSync()) {
          source = DeviceFileSource(src);
        } else {
          source = UrlSource(src);
        }

        await player.setSource(source);
        await player.setVolume(musicVol);
        await player.setReleaseMode(ReleaseMode.stop);

        if (trimStartMs > 0) {
          await player.seek(Duration(milliseconds: trimStartMs));
        }

        final int musicStopAtMs = trimStartMs + trimDurationMs;
        _audioPosSub?.cancel();
        _audioPosSub = player.onPositionChanged.listen((pos) {
          if (pos.inMilliseconds >= musicStopAtMs) {
            player.pause();
            player.seek(Duration(milliseconds: trimStartMs));
          }
        });

        if (mounted && _isVisible && widget.isTabActive && (_controller == null || _controller!.value.isPlaying)) {
          FeedVideoManager.setActive(widget.videoUrl, _controller, audioPlayer: _bgAudioPlayer);
          await player.resume();
        }
      }
    } catch (e) {
      debugPrint("LOGCAT_DEBUG_UPLOAD: [HomePendingReel] Error setting up external audio: $e");
    }
  }

  void _videoListener() {
    if (_controller != null && _controller!.value.isInitialized && mounted) {
      if (_controller!.value.isBuffering) {
        _bufferingStartTime ??= DateTime.now();
        if (DateTime.now().difference(_bufferingStartTime!).inSeconds >= 4) {
          _bufferingStartTime = null;
          debugPrint("[FeedVideo] Buffering watchdog: attempting auto-resume");
          if (widget.isTabActive && _isVisible) {
            _controller!.play();
          }
        }
      } else {
        _bufferingStartTime = null;
      }

      if (_isPlayingWithExternalAudio) {
        final int timelinePosMs = _calculateReelTimelinePositionMs();
        if (_multiAudioPlayers.isNotEmpty) {
          if (_controller!.value.isPlaying && widget.isTabActive && _isVisible) {
            _syncAudioTracksForFeed(timelinePosMs);
          } else if (!_controller!.value.isPlaying) {
            for (final p in _multiAudioPlayers) {
              if (p.state == PlayerState.playing) {
                p.pause().catchError((_) {});
              }
            }
          }
        } else if (_bgAudioPlayer != null) {
          if (_controller!.value.isPlaying && _bgAudioPlayer!.state != PlayerState.playing) {
            _bgAudioPlayer!.resume();
          } else if (!_controller!.value.isPlaying && _bgAudioPlayer!.state == PlayerState.playing) {
            _bgAudioPlayer!.pause();
          }
        }
      }

      final post = widget.post ?? {};
      final bool isFinal = checkIsFinalComposited(post, videoUrl: widget.videoUrl);
      final clipData = _videoClipsData.isNotEmpty && _currentClipIndex < _videoClipsData.length
          ? _videoClipsData[_currentClipIndex]
          : null;
      final int videoTrimStartMs = (clipData?['trimStartMs'] as num?)?.toInt() ?? 0;
      final int videoTrimEndMs = (clipData?['trimEndMs'] as num?)?.toInt() ?? 0;
      final int posMs = _controller!.value.position.inMilliseconds;
      final int durMs = _controller!.value.duration.inMilliseconds;

      final isAtEnd = (!isFinal && videoTrimEndMs > 0 && posMs >= videoTrimEndMs) ||
          (durMs > 0 && (posMs >= durMs - 120 || (!_controller!.value.isPlaying && posMs >= durMs - 400)));

      if (isAtEnd) {
        if (_videoClipsData.length > 1 && !isFinal) {
          _currentClipIndex = (_currentClipIndex + 1) % _videoClipsData.length;
          debugPrint('[MusicTrim] SCREEN = HOME | Advanced to clip #$_currentClipIndex of ${_videoClipsData.length}');
          if (_currentClipIndex == 0 && _isPlayingWithExternalAudio) {
            if (_multiAudioPlayers.isNotEmpty) {
              _feedAudioLoadingClips.clear();
              _feedAudioPlayingClips.clear();
              for (int i = 0; i < _multiAudioPlayers.length && i < _multiAudioClipsData.length; i++) {
                final p = _multiAudioPlayers[i];
                final ac = _multiAudioClipsData[i];
                final int startTimeMs = (ac['startTimeMs'] as num?)?.toInt() ?? 0;
                final int trimStartMs = (ac['trimStartMs'] as num?)?.toInt() ?? 0;
                if (startTimeMs == 0 && widget.isTabActive && _isVisible && mounted) {
                  _feedAudioPlayingClips.add(i);
                  p.seek(Duration(milliseconds: trimStartMs)).then((_) {
                    if (widget.isTabActive && _isVisible && mounted && _feedAudioPlayingClips.contains(i)) {
                      p.resume();
                    }
                  });
                } else {
                  p.pause();
                  p.seek(Duration(milliseconds: trimStartMs));
                }
              }
            } else if (_bgAudioPlayer != null) {
              final int musicStartMs = (post['trimStartMs'] as num?)?.toInt() ?? 0;
              _bgAudioPlayer!.seek(Duration(milliseconds: musicStartMs)).then((_) {
                if (widget.isTabActive && _isVisible && mounted && _bgAudioPlayer != null) {
                  _bgAudioPlayer!.resume();
                }
              });
            }
          }
          _loadClipAtIndex(_currentClipIndex);
        } else {
          _controller!.seekTo(Duration(milliseconds: isFinal ? 0 : videoTrimStartMs)).then((_) {
            if (widget.isTabActive && _isVisible && mounted && _controller != null) {
              _controller!.play();
            }
          });
          if (_isPlayingWithExternalAudio) {
            if (_multiAudioPlayers.isNotEmpty) {
              _feedAudioLoadingClips.clear();
              _feedAudioPlayingClips.clear();
              for (int i = 0; i < _multiAudioPlayers.length && i < _multiAudioClipsData.length; i++) {
                final p = _multiAudioPlayers[i];
                final ac = _multiAudioClipsData[i];
                final int startTimeMs = (ac['startTimeMs'] as num?)?.toInt() ?? 0;
                final int trimStartMs = (ac['trimStartMs'] as num?)?.toInt() ?? 0;
                if (startTimeMs == 0 && widget.isTabActive && _isVisible && mounted) {
                  _feedAudioPlayingClips.add(i);
                  p.seek(Duration(milliseconds: trimStartMs)).then((_) {
                    if (widget.isTabActive && _isVisible && mounted && _feedAudioPlayingClips.contains(i)) {
                      p.resume();
                    }
                  });
                } else {
                  p.pause();
                  p.seek(Duration(milliseconds: trimStartMs));
                }
              }
            } else if (_bgAudioPlayer != null) {
              final int musicStartMs = (post['trimStartMs'] as num?)?.toInt() ?? 0;
              _bgAudioPlayer!.seek(Duration(milliseconds: musicStartMs)).then((_) {
                if (widget.isTabActive && _isVisible && mounted && _bgAudioPlayer != null) {
                  _bgAudioPlayer!.resume();
                }
              });
            }
          }
        }
      }
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    if (FeedVideoManager.isActive(widget.videoUrl)) {
      FeedVideoManager.stopAll();
    }
    _audioPosSub?.cancel();
    _audioPosSub = null;
    _imageLoopTimer?.cancel();
    _imageLoopTimer = null;
    _imageClipTimer?.cancel();
    _imageClipTimer = null;
    _controller?.removeListener(_videoListener);
    _controller?.dispose();
    _bgAudioPlayer?.stop();
    _bgAudioPlayer?.dispose();
    _bgAudioPlayer = null;
    for (final p in _multiAudioPlayers) {
      p.stop().catchError((_) {});
      p.dispose().catchError((_) {});
    }
    _multiAudioPlayers.clear();
    _feedAudioPlayingClips.clear();
    _feedAudioLoadingClips.clear();
    super.dispose();
  }

  Widget _buildTextOverlays(List<dynamic> textClips) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final double parentW = constraints.maxWidth;
        final double parentH = constraints.maxHeight;
        final int currentPosMs = _calculateReelTimelinePositionMs();
        final activeClips = getActiveTextClipsFromList(
          textClips,
          Duration(milliseconds: currentPosMs),
          screen: 'HOME',
          mode: 'PENDING',
        );
        return Stack(
          fit: StackFit.expand,
          children: [
            for (final tc in activeClips)
              ReelTextOverlayWidget(
                clipData: tc is Map<String, dynamic> ? tc : Map<String, dynamic>.from(tc as Map),
                parentWidth: parentW,
                parentHeight: parentH,
              ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final post = widget.post ?? {};
    final bool isFinalComposited = checkIsFinalComposited(post, videoUrl: widget.videoUrl);
    final bool isImage = checkIsImageMedia(post, videoUrl: widget.videoUrl);
    final textClips = (post['textClips'] as List<dynamic>? ?? widget.post?['textClips'] as List<dynamic>?);
    final bool isPendingImageWithMusic = isImage && checkHasSelectedMusic(post) && !isFinalComposited;

    final bool isMultiClipPending = _videoClipsData.isNotEmpty && !isFinalComposited;
    final currentClipData = isMultiClipPending && _currentClipIndex < _videoClipsData.length
        ? _videoClipsData[_currentClipIndex]
        : null;
    final currentClipPath = (currentClipData?['mediaPath'] ??
        currentClipData?['path'] ??
        currentClipData?['localPath'] ??
        currentClipData?['imagePath'] ??
        currentClipData?['localImagePath'] ??
        currentClipData?['mockUrl'] ??
        '').toString();
    final cleanCurrentClipPath = currentClipPath.startsWith('file://') ? currentClipPath.replaceFirst('file://', '') : currentClipPath;
    final bool isCurrentClipImage = isMultiClipPending && (
        (currentClipData?['isVideo'] == false) ||
        cleanCurrentClipPath.toLowerCase().endsWith('.jpg') ||
        cleanCurrentClipPath.toLowerCase().endsWith('.jpeg') ||
        cleanCurrentClipPath.toLowerCase().endsWith('.png') ||
        cleanCurrentClipPath.toLowerCase().endsWith('.webp')
    );

    Widget innerContent;

    if (!_isInitialized || (_controller == null && !isImage && !isCurrentClipImage)) {
      final imgUrl = resolveImagePath(post);
      Widget imageWidget;
      if (imgUrl.isNotEmpty) {
        if (imgUrl.startsWith('/') || imgUrl.startsWith('file:')) {
          final filePath = imgUrl.startsWith('file:') ? imgUrl.replaceFirst('file://', '') : imgUrl;
          imageWidget = File(filePath).existsSync()
              ? Image.file(File(filePath), fit: BoxFit.contain, errorBuilder: (_, __, ___) => Container(color: Colors.black))
              : Container(color: Colors.black);
        } else {
          imageWidget = CachedNetworkImage(
            imageUrl: imgUrl,
            fit: BoxFit.contain,
            memCacheWidth: 1080,
            placeholder: (context, url) => Container(color: Colors.black),
            errorWidget: (context, url, error) => Container(color: Colors.black),
          );
        }
      } else {
        imageWidget = Container(color: Colors.black);
      }

      innerContent = Container(
        color: Colors.black,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Positioned.fill(child: imageWidget),
            if (_hasInitError)
              Center(
                child: GestureDetector(
                  onTap: () {
                    setState(() {
                      _isInitialized = false;
                      _hasInitError = false;
                    });
                    _initController();
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.75),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0xFFFFD60A), width: 1),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: const [
                        Icon(Icons.refresh, color: Color(0xFFFFD60A), size: 18),
                        SizedBox(width: 6),
                        Text('Tap to retry', style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ),
                ),
              )
            else if (_isVisible && widget.isTabActive)
              const Center(
                child: SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(color: Color(0xFFFFD60A), strokeWidth: 2),
                ),
              ),
          ],
        ),
      );
    } else if (isCurrentClipImage) {
      final cleanPath = currentClipPath.startsWith('file://') ? currentClipPath.replaceFirst('file://', '') : currentClipPath;
      final bool hasLocal = cleanPath.isNotEmpty && File(cleanPath).existsSync();
      final bool hasHttp = cleanPath.startsWith('http');

      Widget imageWidget;
      if (hasLocal) {
        imageWidget = Image.file(
          File(cleanPath),
          fit: BoxFit.contain,
          width: double.infinity,
          height: double.infinity,
          errorBuilder: (_, __, ___) => Container(color: Colors.black),
        );
      } else if (hasHttp) {
        imageWidget = CachedNetworkImage(
          imageUrl: cleanPath,
          fit: BoxFit.contain,
          width: double.infinity,
          height: double.infinity,
          memCacheWidth: 1080,
          placeholder: (context, url) => Container(color: Colors.black),
          errorWidget: (context, url, error) => Container(color: Colors.black),
        );
      } else {
        imageWidget = Container(color: Colors.black);
      }

      final activeClipData = _videoClipsData.isNotEmpty && _currentClipIndex < _videoClipsData.length
          ? _videoClipsData[_currentClipIndex]
          : (_videoClipsData.isNotEmpty ? _videoClipsData.first : null);
      final double clipScale = (activeClipData?['scale'] as num?)?.toDouble() ?? 1.0;
      final double clipRotation = (activeClipData?['rotation'] as num?)?.toDouble() ?? 0.0;
      final double clipOffsetX = (activeClipData?['offsetX'] as num?)?.toDouble() ?? 0.0;
      final double clipOffsetY = (activeClipData?['offsetY'] as num?)?.toDouble() ?? 0.0;

      if (!isFinalComposited && (clipScale != 1.0 || clipRotation != 0.0 || clipOffsetX != 0.0 || clipOffsetY != 0.0)) {
        imageWidget = Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..translate(clipOffsetX, clipOffsetY)
            ..scale(clipScale)
            ..rotateZ(clipRotation),
          child: imageWidget,
        );
      }

      innerContent = Stack(
        fit: StackFit.expand,
        alignment: Alignment.center,
        children: [
          imageWidget,
          if (textClips != null && textClips.isNotEmpty && post['hasBurnedInText'] != true)
            _buildTextOverlays(textClips),
          if (_isPlayingWithExternalAudio && _bgAudioPlayer != null)
            Positioned(
              bottom: 12,
              right: 12,
              child: GestureDetector(
                onTap: () {
                  setState(() {
                    final currentVol = _bgAudioPlayer!.volume;
                    if (currentVol > 0.0) {
                      _bgAudioPlayer!.setVolume(0.0);
                    } else {
                      final savedVol = resolveMusicVolume(post);
                      _bgAudioPlayer!.setVolume(savedVol > 0 ? savedVol : 1.0);
                    }
                  });
                },
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.6),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    (_bgAudioPlayer?.volume ?? 1.0) > 0.0 ? Icons.volume_up : Icons.volume_off,
                    color: Colors.white,
                    size: 20,
                  ),
                ),
              ),
            ),
        ],
      );
    } else if (isImage) {
      final imgUrl = resolveImagePath(post);
      final cleanPath = imgUrl.startsWith('file://') ? imgUrl.replaceFirst('file://', '') : imgUrl;
      final bool hasLocal = cleanPath.isNotEmpty && File(cleanPath).existsSync();
      final bool hasHttp = cleanPath.startsWith('http');

      Widget imageWidget;
      if (hasLocal) {
        imageWidget = Image.file(
          File(cleanPath),
          fit: BoxFit.contain,
          width: double.infinity,
          height: double.infinity,
          errorBuilder: (_, __, ___) => Container(color: Colors.black),
        );
      } else if (hasHttp) {
        imageWidget = CachedNetworkImage(
          imageUrl: cleanPath,
          fit: BoxFit.contain,
          width: double.infinity,
          height: double.infinity,
          memCacheWidth: 1080,
          placeholder: (context, url) => Container(color: Colors.black),
          errorWidget: (context, url, error) => Container(color: Colors.black),
        );
      } else {
        imageWidget = Container(color: Colors.black);
      }

      final activeClipData = _videoClipsData.isNotEmpty && _currentClipIndex < _videoClipsData.length
          ? _videoClipsData[_currentClipIndex]
          : (_videoClipsData.isNotEmpty ? _videoClipsData.first : null);
      final double clipScale = (activeClipData?['scale'] as num?)?.toDouble() ?? 1.0;
      final double clipRotation = (activeClipData?['rotation'] as num?)?.toDouble() ?? 0.0;
      final double clipOffsetX = (activeClipData?['offsetX'] as num?)?.toDouble() ?? 0.0;
      final double clipOffsetY = (activeClipData?['offsetY'] as num?)?.toDouble() ?? 0.0;

      if (!isFinalComposited && (clipScale != 1.0 || clipRotation != 0.0 || clipOffsetX != 0.0 || clipOffsetY != 0.0)) {
        imageWidget = Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..translate(clipOffsetX, clipOffsetY)
            ..scale(clipScale)
            ..rotateZ(clipRotation),
          child: imageWidget,
        );
      }

      innerContent = Stack(
        fit: StackFit.expand,
        alignment: Alignment.center,
        children: [
          imageWidget,
          if (textClips != null && textClips.isNotEmpty && post['hasBurnedInText'] != true)
            _buildTextOverlays(textClips),
          if (_isPlayingWithExternalAudio && _bgAudioPlayer != null)
            Positioned(
              bottom: 12,
              right: 12,
              child: GestureDetector(
                onTap: () {
                  setState(() {
                    final currentVol = _bgAudioPlayer!.volume;
                    if (currentVol > 0.0) {
                      _bgAudioPlayer!.setVolume(0.0);
                    } else {
                      final savedVol = resolveMusicVolume(post);
                      _bgAudioPlayer!.setVolume(savedVol > 0 ? savedVol : 1.0);
                    }
                  });
                },
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.6),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    (_bgAudioPlayer?.volume ?? 1.0) > 0.0 ? Icons.volume_up : Icons.volume_off,
                    color: Colors.white,
                    size: 20,
                  ),
                ),
              ),
            ),
        ],
      );
    } else {
      innerContent = Stack(
        alignment: Alignment.center,
        children: [
          Builder(
            builder: (context) {
              final currentClipData = _videoClipsData.isNotEmpty && _currentClipIndex < _videoClipsData.length
                  ? _videoClipsData[_currentClipIndex]
                  : (_videoClipsData.isNotEmpty ? _videoClipsData.first : null);
              final double clipScale = (currentClipData?['scale'] as num?)?.toDouble() ?? 1.0;
              final double clipRotation = (currentClipData?['rotation'] as num?)?.toDouble() ?? 0.0;
              final double clipOffsetX = (currentClipData?['offsetX'] as num?)?.toDouble() ?? 0.0;
              final double clipOffsetY = (currentClipData?['offsetY'] as num?)?.toDouble() ?? 0.0;

              Widget videoWidget = AspectRatio(
                aspectRatio: _controller!.value.aspectRatio > 0 ? _controller!.value.aspectRatio : 9 / 16,
                child: VideoPlayer(_controller!),
              );
              if (!isFinalComposited && (clipScale != 1.0 || clipRotation != 0.0 || clipOffsetX != 0.0 || clipOffsetY != 0.0)) {
                videoWidget = Transform(
                  alignment: Alignment.center,
                  transform: Matrix4.identity()
                    ..translate(clipOffsetX, clipOffsetY)
                    ..scale(clipScale)
                    ..rotateZ(clipRotation),
                  child: videoWidget,
                );
              }

              return Center(child: videoWidget);
            },
          ),
          if (textClips != null && textClips.isNotEmpty && post['hasBurnedInText'] != true)
            _buildTextOverlays(textClips),
          if (!_controller!.value.isPlaying)
            Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                color: Colors.black.withOpacity(0.5),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.play_arrow, color: Colors.white, size: 30),
            ),
          // Floating Volume controller (Mute/Unmute speaker icon) at bottom right of feed card
          Positioned(
            bottom: 12,
            right: 12,
            child: GestureDetector(
              onTap: () {
                final post = widget.post ?? {};
                if (_isPlayingWithExternalAudio && _bgAudioPlayer != null) {
                  setState(() {
                    final currentVol = _bgAudioPlayer!.volume;
                    if (currentVol > 0.0) {
                      _bgAudioPlayer!.setVolume(0.0);
                    } else {
                      final savedVol = resolveMusicVolume(post);
                      _bgAudioPlayer!.setVolume(savedVol > 0 ? savedVol : 1.0);
                    }
                  });
                } else if (_controller != null) {
                  setState(() {
                    final currentVol = _controller!.value.volume;
                    if (currentVol > 0.0) {
                      _controller!.setVolume(0.0);
                    } else {
                      final savedVol = resolveVideoVolume(post);
                      _controller!.setVolume(savedVol > 0 ? savedVol : 1.0);
                    }
                  });
                }
              },
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(0.6),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  (_isPlayingWithExternalAudio ? (_bgAudioPlayer?.volume ?? 1.0) : (_controller?.value.volume ?? 1.0)) > 0.0
                      ? Icons.volume_up
                      : Icons.volume_off,
                  color: Colors.white,
                  size: 20,
                ),
              ),
            ),
          ),
        ],
      );
    }

    return VisibilityDetector(
      key: ValueKey('feed_vis_${post['id'] ?? widget.videoUrl}_${identityHashCode(this)}'),
      onVisibilityChanged: (visibilityInfo) {
        final visiblePercentage = visibilityInfo.visibleFraction * 100;
        if (visiblePercentage >= 35 && widget.isTabActive) {
          _isVisible = true;
          if (_controller == null && !_isLoadingVideo && !isImage && !isCurrentClipImage) {
            _initController();
          } else if (_isInitialized && _controller != null) {
            FeedVideoManager.setActive(widget.videoUrl, _controller!, audioPlayer: _bgAudioPlayer, multiAudioPlayers: _multiAudioPlayers);
            if (!_controller!.value.isPlaying) {
              _controller!.play();
              _bgAudioPlayer?.resume();
              if (mounted) setState(() {});
            }
          } else if (_isPlayingWithExternalAudio && _bgAudioPlayer != null) {
            FeedVideoManager.setActive(widget.videoUrl, null, audioPlayer: _bgAudioPlayer);
            _bgAudioPlayer?.resume();
          }
        } else if (visiblePercentage < 20 || !widget.isTabActive) {
          _isVisible = false;
          if (_isInitialized && _controller != null && _controller!.value.isPlaying) {
            _controller!.pause();
            _bgAudioPlayer?.pause();
            if (mounted) setState(() {});
          } else if (_isPlayingWithExternalAudio && _bgAudioPlayer != null) {
            _bgAudioPlayer?.pause();
          }
          if (FeedVideoManager.isActive(widget.videoUrl)) {
            FeedVideoManager.stopAll();
          }
          if (visiblePercentage == 0 && _controller != null && !isImage && !isCurrentClipImage) {
            _releaseControllerOffscreen();
          }
        }
      },
      child: GestureDetector(
        onTap: () {
          if (widget.onTapNavigateToReels != null) {
            widget.onTapNavigateToReels!();
          }
        },
        onLongPressStart: (_) {
          if (_controller != null && _controller!.value.isPlaying) {
            _controller!.pause();
            _bgAudioPlayer?.pause();
            if (mounted) setState(() {});
          }
        },
        onLongPressEnd: (_) {
          if (_controller != null && !_controller!.value.isPlaying && widget.isTabActive && _isVisible) {
            FeedVideoManager.setActive(widget.videoUrl, _controller!, audioPlayer: _bgAudioPlayer);
            _controller!.play();
            _bgAudioPlayer?.resume();
            if (mounted) setState(() {});
          }
        },
        onLongPressUp: () {
          if (_controller != null && !_controller!.value.isPlaying && widget.isTabActive && _isVisible) {
            FeedVideoManager.setActive(widget.videoUrl, _controller!, audioPlayer: _bgAudioPlayer);
            _controller!.play();
            _bgAudioPlayer?.resume();
            if (mounted) setState(() {});
          }
        },
        child: innerContent,
      ),
    );
  }
}
