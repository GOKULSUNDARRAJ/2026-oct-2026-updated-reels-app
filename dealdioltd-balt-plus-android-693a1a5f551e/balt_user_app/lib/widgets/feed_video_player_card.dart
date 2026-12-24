import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:visibility_detector/visibility_detector.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../audio_cache_manager.dart';
import '../services/reels_recommendation_service.dart';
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
  DateTime? _visibleStartTime;
  bool _hasRecordedCompletionInSession = false;
  int _initRequestToken = 0;
  Timer? _visibilityInitTimer;

  void _flushWatchSession() {
    final start = _visibleStartTime;
    final post = widget.post;
    _visibleStartTime = null;
    if (start == null || post == null) return;
    final elapsedMs = DateTime.now().difference(start).inMilliseconds;
    if (_hasRecordedCompletionInSession) return;
    if (elapsedMs >= 2000) {
      ReelsRecommendationService.instance.recordReelWatch(
        post,
        watchTimeMs: elapsedMs,
      );
    } else if (elapsedMs >= 300 && elapsedMs < 2000) {
      ReelsRecommendationService.instance.recordReelSkip(
        post,
        watchTimeMs: elapsedMs,
      );
    }
  }

  static final Map<String, Size> _postImageDimensionCache = <String, Size>{};
  static final Map<String, Size> _postImageFullDimensionCache = <String, Size>{};
  static final Map<String, Rect> _postImageContentRectCache = <String, Rect>{};
  static final Set<String> _inspectingLetterboxPaths = <String>{};
  Size? _resolvedImageSize;
  ImageStream? _activeImageStream;
  ImageStreamListener? _activeImageStreamListener;
  final Set<String> _resolvingPaths = <String>{};

  void _removeImageStreamListener() {
    if (_activeImageStream != null && _activeImageStreamListener != null) {
      try {
        _activeImageStream!.removeListener(_activeImageStreamListener!);
      } catch (_) {}
    }
    _activeImageStream = null;
    _activeImageStreamListener = null;
  }

  Future<void> _detectLetterboxCropRect(String cleanPath, ui.Image sourceImage) async {
    if (_postImageContentRectCache.containsKey(cleanPath) ||
        _inspectingLetterboxPaths.contains(cleanPath)) {
      return;
    }
    _inspectingLetterboxPaths.add(cleanPath);
    ui.Image? cloned;
    try {
      cloned = sourceImage.clone();
      final int w = cloned.width;
      final int h = cloned.height;
      final ByteData? bd = await cloned.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (bd != null && w > 0 && h > 0) {
        final Uint8List bytes = bd.buffer.asUint8List();
        final int stepX = (w ~/ 48).clamp(4, 16);
        int top = 0;
        for (int y = 0; y < h; y++) {
          int nonBlackCount = 0;
          final int rowOffset = y * w * 4;
          for (int x = 0; x < w; x += stepX) {
            final int idx = rowOffset + (x * 4);
            if (idx + 2 < bytes.length) {
              if (bytes[idx] > 10 || bytes[idx + 1] > 10 || bytes[idx + 2] > 10) {
                nonBlackCount++;
                if (nonBlackCount >= 2) break;
              }
            }
          }
          if (nonBlackCount >= 2) {
            top = y;
            break;
          }
        }
        int bottom = h - 1;
        for (int y = h - 1; y >= 0; y--) {
          int nonBlackCount = 0;
          final int rowOffset = y * w * 4;
          for (int x = 0; x < w; x += stepX) {
            final int idx = rowOffset + (x * 4);
            if (idx + 2 < bytes.length) {
              if (bytes[idx] > 10 || bytes[idx + 1] > 10 || bytes[idx + 2] > 10) {
                nonBlackCount++;
                if (nonBlackCount >= 2) break;
              }
            }
          }
          if (nonBlackCount >= 2) {
            bottom = y;
            break;
          }
        }
        final int contentH = bottom - top + 1;
        if (top > 24 && (h - 1 - bottom) > 24 && contentH >= 60 && contentH < h - 48) {
          final Rect rect = Rect.fromLTWH(0, top.toDouble(), w.toDouble(), contentH.toDouble());
          final Size croppedSize = Size(w.toDouble(), contentH.toDouble());
          _postImageContentRectCache[cleanPath] = rect;
          _postImageDimensionCache[cleanPath] = croppedSize;
          if (mounted && !_isDisposed) {
            setState(() {
              _resolvedImageSize = croppedSize;
            });
          }
        } else {
          _postImageContentRectCache[cleanPath] = Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble());
        }
      }
    } catch (_) {
    } finally {
      try {
        cloned?.dispose();
      } catch (_) {}
      _inspectingLetterboxPaths.remove(cleanPath);
    }
  }

  void _ensureImageDimensionResolved(String rawPath) {
    final String cleanPath = rawPath.startsWith('file://')
        ? rawPath.replaceFirst('file://', '')
        : rawPath.trim();
    if (cleanPath.isEmpty) return;

    if (_postImageDimensionCache.containsKey(cleanPath)) {
      _resolvedImageSize ??= _postImageDimensionCache[cleanPath];
      return;
    }
    if (_resolvingPaths.contains(cleanPath)) return;
    _resolvingPaths.add(cleanPath);

    ImageProvider? provider;
    if (cleanPath.startsWith('http')) {
      provider = ResizeImage(CachedNetworkImageProvider(cleanPath), width: 720);
    } else if (File(cleanPath).existsSync()) {
      provider = ResizeImage(FileImage(File(cleanPath)), width: 720);
    }
    if (provider == null) {
      _resolvingPaths.remove(cleanPath);
      return;
    }

    final ImageStream stream = provider.resolve(const ImageConfiguration());
    late final ImageStreamListener listener;
    listener = ImageStreamListener(
      (ImageInfo info, bool synchronousCall) {
        _resolvingPaths.remove(cleanPath);
        final double w = info.image.width.toDouble();
        final double h = info.image.height.toDouble();
        if (w > 0 && h > 0) {
          final fullSize = Size(w, h);
          _postImageFullDimensionCache[cleanPath] = fullSize;
          final Size effectiveSize = _postImageDimensionCache[cleanPath] ?? fullSize;
          _postImageDimensionCache[cleanPath] = effectiveSize;
          if (synchronousCall) {
            _resolvedImageSize = effectiveSize;
          } else if (mounted && !_isDisposed) {
            setState(() {
              _resolvedImageSize = effectiveSize;
            });
          }
          if (!_postImageContentRectCache.containsKey(cleanPath) &&
              cleanPath.contains('transform_img_') &&
              !FeedVideoManager.isHomeScrolling) {
            _detectLetterboxCropRect(cleanPath, info.image);
          }
        }
        try {
          stream.removeListener(listener);
        } catch (_) {}
      },
      onError: (dynamic _, StackTrace? __) {
        _resolvingPaths.remove(cleanPath);
        try {
          stream.removeListener(listener);
        } catch (_) {}
      },
    );
    stream.addListener(listener);
  }

  void _resolvePostImageDimensions() {
    final post = widget.post ?? {};
    final bool isPost = SwipeTrackerService.isPostItem(post) ||
        checkIsImageMedia(post, videoUrl: widget.videoUrl);
    if (!isPost) return;

    final List<String> postImages = resolvePostImageUrls(post);
    for (final p in postImages) {
      _ensureImageDimensionResolved(p);
    }

    String imgPath = resolveImagePath(post);
    if (imgPath.isEmpty && widget.imageUrl != null && widget.imageUrl!.isNotEmpty) {
      imgPath = widget.imageUrl!;
    }
    if (imgPath.isNotEmpty) {
      _ensureImageDimensionResolved(imgPath);
    }
  }

  Widget _buildPostSizedImage({
    required BuildContext context,
    required String cleanPath,
    required bool hasLocal,
    required bool hasHttp,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final double screenWidth = (constraints.maxWidth.isFinite && constraints.maxWidth > 0)
            ? constraints.maxWidth
            : MediaQuery.of(context).size.width;
        final Size? cachedSize = _postImageDimensionCache[cleanPath] ?? _resolvedImageSize;
        final Size? fullSize = _postImageFullDimensionCache[cleanPath];
        final Rect? contentRect = _postImageContentRectCache[cleanPath];
        final bool hasLetterboxCrop = fullSize != null &&
            contentRect != null &&
            fullSize.width > 0 &&
            fullSize.height > 0 &&
            (contentRect.top > 1.0 || contentRect.height < fullSize.height - 2.0);

        double? displayHeight;
        if (cachedSize != null && cachedSize.width > 0 && cachedSize.height > 0) {
          final double aspectRatio = cachedSize.width / cachedSize.height;
          displayHeight = screenWidth / aspectRatio;
        }

        final double renderImageHeight = hasLetterboxCrop
            ? (screenWidth * (fullSize.height / fullSize.width))
            : (displayHeight ?? screenWidth);

        Widget img;
        if (hasLocal) {
          img = Image.file(
            File(cleanPath),
            width: screenWidth,
            height: hasLetterboxCrop ? renderImageHeight : displayHeight,
            fit: hasLetterboxCrop ? BoxFit.fill : BoxFit.fitWidth,
            errorBuilder: (_, __, ___) => SizedBox(
              width: screenWidth,
              height: screenWidth,
              child: Container(color: Colors.black),
            ),
          );
        } else if (hasHttp) {
          img = CachedNetworkImage(
            imageUrl: cleanPath,
            width: screenWidth,
            height: hasLetterboxCrop ? renderImageHeight : displayHeight,
            fit: hasLetterboxCrop ? BoxFit.fill : BoxFit.fitWidth,
            memCacheWidth: 1080,
            placeholder: (context, url) => SizedBox(
              width: screenWidth,
              height: displayHeight ?? screenWidth,
              child: Container(
                color: Colors.black,
                alignment: Alignment.center,
                child: const SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    color: Color(0xFFFFD60A),
                    strokeWidth: 2,
                  ),
                ),
              ),
            ),
            errorWidget: (context, url, error) => SizedBox(
              width: screenWidth,
              height: displayHeight ?? screenWidth,
              child: Container(color: Colors.black),
            ),
          );
        } else {
          img = SizedBox(
            width: screenWidth,
            height: screenWidth,
            child: Container(color: Colors.black),
          );
        }

        if (hasLetterboxCrop && displayHeight != null) {
          final double topOffset = screenWidth * (contentRect.top / fullSize.width);
          return SizedBox(
            width: screenWidth,
            height: displayHeight,
            child: ClipRect(
              child: OverflowBox(
                alignment: Alignment.topLeft,
                minWidth: screenWidth,
                maxWidth: screenWidth,
                minHeight: renderImageHeight,
                maxHeight: renderImageHeight,
                child: Transform.translate(
                  offset: Offset(0, -topOffset),
                  child: img,
                ),
              ),
            ),
          );
        }

        if (displayHeight != null) {
          return SizedBox(
            width: screenWidth,
            height: displayHeight,
            child: img,
          );
        }
        return img;
      },
    );
  }

  int _currentPostImageIndex = 0;

  Widget _buildSingleCarouselPage(String rawPath, double width, double height) {
    final String cleanPath =
        rawPath.startsWith('file://') ? rawPath.replaceFirst('file://', '') : rawPath.trim();
    final bool hasLocal = cleanPath.isNotEmpty && !cleanPath.startsWith('http') && File(cleanPath).existsSync();
    final bool hasHttp = cleanPath.startsWith('http');

    if (hasLocal) {
      return Image.file(
        File(cleanPath),
        width: width,
        height: height,
        fit: BoxFit.fitWidth,
        errorBuilder: (_, __, ___) => Container(color: Colors.black),
      );
    } else if (hasHttp) {
      return CachedNetworkImage(
        imageUrl: cleanPath,
        width: width,
        height: height,
        fit: BoxFit.fitWidth,
        memCacheWidth: 1080,
        placeholder: (context, url) => Container(
          color: Colors.black,
          alignment: Alignment.center,
          child: const SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(
              color: Color(0xFFFFD60A),
              strokeWidth: 2,
            ),
          ),
        ),
        errorWidget: (context, url, error) => Container(color: Colors.black),
      );
    }
    return Container(color: Colors.black);
  }

  Widget _buildPostMediaContent(BuildContext context, Map<String, dynamic> post) {
    final List<String> postImages = resolvePostImageUrls(post);
    if (postImages.length <= 1) {
      final String imgUrl = postImages.isNotEmpty ? postImages.first : resolveImagePath(post);
      final String cleanPath =
          imgUrl.startsWith('file://') ? imgUrl.replaceFirst('file://', '') : imgUrl;
      _ensureImageDimensionResolved(cleanPath);
      final bool hasLocal = cleanPath.isNotEmpty && !cleanPath.startsWith('http') && File(cleanPath).existsSync();
      final bool hasHttp = cleanPath.startsWith('http');
      return _buildPostSizedImage(
        context: context,
        cleanPath: cleanPath,
        hasLocal: hasLocal,
        hasHttp: hasHttp,
      );
    }

    for (final p in postImages) {
      _ensureImageDimensionResolved(p);
    }

    final int safeIndex = _currentPostImageIndex.clamp(0, postImages.length - 1);
    final String firstClean = postImages.first.startsWith('file://')
        ? postImages.first.replaceFirst('file://', '')
        : postImages.first.trim();
    final String currentClean = postImages[safeIndex].startsWith('file://')
        ? postImages[safeIndex].replaceFirst('file://', '')
        : postImages[safeIndex].trim();

    return LayoutBuilder(
      builder: (context, constraints) {
        final double screenWidth = (constraints.maxWidth.isFinite && constraints.maxWidth > 0)
            ? constraints.maxWidth
            : MediaQuery.of(context).size.width;
        final Size? cachedSize = _postImageDimensionCache[currentClean] ??
            _postImageDimensionCache[firstClean] ??
            _resolvedImageSize;
        double displayHeight = screenWidth;
        if (cachedSize != null && cachedSize.width > 0 && cachedSize.height > 0) {
          final double aspectRatio = cachedSize.width / cachedSize.height;
          displayHeight = screenWidth / aspectRatio;
        }

        return SizedBox(
          width: screenWidth,
          height: displayHeight,
          child: Stack(
            fit: StackFit.expand,
            children: [
              PageView.builder(
                itemCount: postImages.length,
                onPageChanged: (index) {
                  if (mounted && _currentPostImageIndex != index) {
                    setState(() {
                      _currentPostImageIndex = index;
                    });
                  }
                },
                itemBuilder: (context, index) {
                  return _buildSingleCarouselPage(
                    postImages[index],
                    screenWidth,
                    displayHeight,
                  );
                },
              ),
              Positioned(
                top: 12,
                right: 12,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.72),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    '${safeIndex + 1}/${postImages.length}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              Positioned(
                bottom: 12,
                left: 0,
                right: 0,
                child: IgnorePointer(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(postImages.length, (i) {
                      final bool isActive = i == safeIndex;
                      return Container(
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: isActive
                              ? const Color(0xFF0095F6)
                              : Colors.white.withOpacity(0.6),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.35),
                              blurRadius: 3,
                            ),
                          ],
                        ),
                      );
                    }),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _releaseControllerOffscreen() {
    _visibilityInitTimer?.cancel();
    _visibilityInitTimer = null;
    _initRequestToken++;
    _isLoadingVideo = false;
    if (_controller != null) {
      _controller!.removeListener(_videoListener);
      final ctrlToDispose = _controller!;
      _controller = null;
      _isInitialized = false;
      _hasInitError = false;
      try {
        ctrlToDispose.pause();
        ctrlToDispose.dispose();
      } catch (_) {}
    }
  }

  void _onHomeScrollStateChanged() {
    if (_isDisposed || !mounted) return;
    if (FeedVideoManager.isHomeScrolling) {
      _visibilityInitTimer?.cancel();
      _visibilityInitTimer = null;
      return;
    }
    final post = widget.post ?? {};
    final bool isImageOrPost = SwipeTrackerService.isPostItem(post) ||
        checkIsImageMedia(post, videoUrl: widget.videoUrl);
    if (!isImageOrPost &&
        _isVisible &&
        widget.isTabActive &&
        _controller == null &&
        !_isLoadingVideo &&
        !_hasInitError) {
      _scheduleDebouncedVideoInit(delayMs: FeedVideoManager.isSlowNetwork ? 260 : 140);
    }
  }

  void _scheduleDebouncedVideoInit({int? delayMs}) {
    if (_isDisposed || !mounted) return;
    _visibilityInitTimer?.cancel();
    final int effectiveDelay = delayMs ?? (FeedVideoManager.isSlowNetwork ? 340 : 200);
    _visibilityInitTimer = Timer(Duration(milliseconds: effectiveDelay), () {
      if (_isDisposed || !mounted) return;
      if (!_isVisible || !widget.isTabActive || FeedVideoManager.isHomeScrolling) return;
      if (_controller != null || _isLoadingVideo) return;
      _initController();
    });
  }

  @override
  void initState() {
    super.initState();
    FeedVideoManager.isMutedNotifier.addListener(_onGlobalMuteChanged);
    FeedVideoManager.isHomeScrollingNotifier.addListener(_onHomeScrollStateChanged);
    final rawClips = widget.post?['videoClips'] as List<dynamic>?;
    if (rawClips != null && rawClips.isNotEmpty) {
      _videoClipsData = List<Map<String, dynamic>>.from(rawClips);
    }
    _resolvePostImageDimensions();
    // Only eagerly initialize image/post cards; defer video decoder creation until
    // the card is actually visible and Home scrolling has settled to prevent freezes.
    final post = widget.post ?? {};
    final bool isImageOrPost = SwipeTrackerService.isPostItem(post) ||
        checkIsImageMedia(post, videoUrl: widget.videoUrl);
    if (isImageOrPost) {
      _initController();
    }
  }

  void _onGlobalMuteChanged() {
    _applyGlobalMuteState();
    if (mounted) {
      setState(() {});
    }
  }

  void _applyGlobalMuteState() {
    final bool muted = FeedVideoManager.isMuted;
    if (!muted) {
      unawaited(IosAudioSessionHelper.ensurePlayback());
    }
    final post = widget.post ?? {};
    final bool isFinalComposited = checkIsFinalComposited(post, videoUrl: widget.videoUrl);
    final double videoVol = resolveVideoVolume(post);
    final double musicVol = resolveMusicVolume(post);

    if (_controller != null) {
      final double effectiveControllerVol = muted
          ? 0.0
          : (isFinalComposited ? 1.0 : (videoVol > 0 ? videoVol : 1.0));
      _controller!.setVolume(effectiveControllerVol).catchError((_) {});
    }
    if (_bgAudioPlayer != null) {
      final double effectiveBgVol = muted ? 0.0 : (musicVol > 0 ? musicVol : 1.0);
      _bgAudioPlayer!.setVolume(effectiveBgVol).catchError((_) {});
    }
    for (int i = 0; i < _multiAudioPlayers.length; i++) {
      final p = _multiAudioPlayers[i];
      final ac = i < _multiAudioClipsData.length ? _multiAudioClipsData[i] : const <String, dynamic>{};
      final double clipVol = (ac['volume'] as num?)?.toDouble() ?? (musicVol > 0 ? musicVol : 1.0);
      p.setVolume(muted ? 0.0 : clipVol).catchError((_) {});
    }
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

      _visibilityInitTimer?.cancel();
      _visibilityInitTimer = null;
      _controller?.removeListener(_videoListener);
      _controller?.dispose();
      _controller = null;
      _isInitialized = false;
      final post = widget.post ?? {};
      final bool isImageOrPost = SwipeTrackerService.isPostItem(post) ||
          checkIsImageMedia(post, videoUrl: widget.videoUrl);
      if (isImageOrPost) {
        _initController();
      } else if (_isVisible && widget.isTabActive) {
        _scheduleDebouncedVideoInit();
      }
      return;
    }

    if (oldWidget.videoUrl != widget.videoUrl || oldWidget.post?['id'] != widget.post?['id']) {
      _flushWatchSession();
      _visibilityInitTimer?.cancel();
      _visibilityInitTimer = null;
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
      final post = widget.post ?? {};
      final bool isImageOrPost = SwipeTrackerService.isPostItem(post) ||
          checkIsImageMedia(post, videoUrl: widget.videoUrl);
      if (isImageOrPost) {
        _initController();
      } else if (_isVisible && widget.isTabActive) {
        _scheduleDebouncedVideoInit();
      }
      return;
    }

    if (!widget.isTabActive) {
      _flushWatchSession();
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
      _applyGlobalMuteState();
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

    // Priority 1: Image media (Pending or Final, with or without music)
    if (isImage) {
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
    if (!_isVisible || !widget.isTabActive || FeedVideoManager.isHomeScrolling) return;
    if (!FeedVideoManager.tryAcquireHomeVideoInitSlot()) {
      _scheduleDebouncedVideoInit(delayMs: 280);
      return;
    }

    final int initToken = ++_initRequestToken;
    final int initStartMs = DateTime.now().millisecondsSinceEpoch;
    _isLoadingVideo = true;

    try {
      String cleanPath = path.trim();
      if (cleanPath.startsWith('file://')) {
        cleanPath = cleanPath.replaceFirst('file://', '');
      }
      if (cleanPath.startsWith('http') || cleanPath.startsWith('/uploads')) {
        cleanPath = optimizeMediaUrlForCdn(cleanPath, isVideo: true);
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

      // 0. Reuse prepared controller from adjacent pool if available
      final pooledCtrl = FeedVideoManager.takePreparedController(cleanPath) ??
          FeedVideoManager.takePreparedController(widget.videoUrl) ??
          FeedVideoManager.takePreparedController((post['videoUrl'] ?? '').toString());
      if (pooledCtrl != null && pooledCtrl.value.isInitialized) {
        newCtrl = pooledCtrl;
        success = true;
        debugPrint("[FeedVideo] Reused prepared controller from pool: $cleanPath");
      }

      // 1. Try pre-cached disk file if it exists and is verified (> 1KB)
      if (!success && cleanPath.startsWith('http')) {
        VideoPlayerController? testCtrl;
        try {
          final cachedInfo = await ReelsCacheManager.instance.getFileFromCache(cleanPath);
          if (_isDisposed || initToken != _initRequestToken || !_isVisible || !widget.isTabActive) {
            oldController?.dispose();
            return;
          }
          if (cachedInfo != null && cachedInfo.file.existsSync() && cachedInfo.file.lengthSync() >= 1024) {
            testCtrl = VideoPlayerController.file(
              cachedInfo.file,
              videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
            );
            await testCtrl.initialize().timeout(const Duration(seconds: 4));
            if (_isDisposed || initToken != _initRequestToken || !_isVisible || !widget.isTabActive) {
              unawaited(testCtrl.dispose().catchError((_) {}));
              oldController?.dispose();
              return;
            }
            newCtrl = testCtrl;
            testCtrl = null;
            success = true;
            debugPrint("[FeedVideo] Initialized from cache: ${cachedInfo.file.path}");
          }
        } catch (cacheErr) {
          if (testCtrl != null) {
            unawaited(testCtrl.dispose().catchError((_) {}));
          }
          debugPrint("[FeedVideo] Cache file corrupted or failed, purging from cache: $cacheErr");
          ReelsCacheManager.instance.removeFile(cleanPath).catchError((_) {});
        }
      }

      // 2. Try local file if not http
      if (!success && !cleanPath.startsWith('http')) {
        final localFile = File(cleanPath);
        if (localFile.existsSync() && localFile.lengthSync() > 1000) {
          VideoPlayerController? testCtrl;
          try {
            testCtrl = VideoPlayerController.file(
              localFile,
              videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
            );
            await testCtrl.initialize().timeout(const Duration(seconds: 5));
            if (_isDisposed || initToken != _initRequestToken || !_isVisible || !widget.isTabActive) {
              unawaited(testCtrl.dispose().catchError((_) {}));
              oldController?.dispose();
              return;
            }
            newCtrl = testCtrl;
            testCtrl = null;
            success = true;
            debugPrint("[FeedVideo] Initialized from local file: $cleanPath");
          } catch (localErr) {
            if (testCtrl != null) {
              unawaited(testCtrl.dispose().catchError((_) {}));
            }
            debugPrint("[FeedVideo] Local file initialization failed: $localErr");
            final fallbackUrl = (post['videoUrl'] ?? widget.videoUrl).toString();
            if (fallbackUrl.startsWith('http')) {
              cleanPath = optimizeMediaUrlForCdn(fallbackUrl, isVideo: true);
            }
          }
        }
      }

      // 3. Fall back directly to network URL streaming
      if (!success &&
          cleanPath.startsWith('http') &&
          !_isDisposed &&
          initToken == _initRequestToken &&
          _isVisible &&
          widget.isTabActive) {
        VideoPlayerController? testCtrl;
        try {
          testCtrl = VideoPlayerController.networkUrl(
            Uri.parse(cleanPath),
            videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
          );
          await testCtrl.initialize().timeout(const Duration(seconds: 6));
          if (_isDisposed || initToken != _initRequestToken || !_isVisible || !widget.isTabActive) {
            unawaited(testCtrl.dispose().catchError((_) {}));
            oldController?.dispose();
            return;
          }
          newCtrl = testCtrl;
          testCtrl = null;
          success = true;
          debugPrint("[FeedVideo] Initialized via network streaming: $cleanPath");
          // Avoid duplicating bandwidth on slow connections by skipping parallel full-file download
          if (!FeedVideoManager.isSlowNetwork) {
            ReelsCacheManager.instance.getSingleFile(cleanPath).then((_) {}).catchError((_) {});
          }
        } catch (netErr) {
          if (testCtrl != null) {
            unawaited(testCtrl.dispose().catchError((_) {}));
          }
          debugPrint("[FeedVideo] Network streaming failed: $netErr");
        }
      }

      // 4. One retry for network streaming only if still visible and not on slow/scrolling state
      if (!success &&
          cleanPath.startsWith('http') &&
          !_isDisposed &&
          initToken == _initRequestToken &&
          _isVisible &&
          widget.isTabActive &&
          !FeedVideoManager.isHomeScrolling &&
          !FeedVideoManager.isSlowNetwork) {
        VideoPlayerController? testCtrl;
        try {
          await Future.delayed(const Duration(milliseconds: 600));
          if (!_isDisposed &&
              mounted &&
              initToken == _initRequestToken &&
              _isVisible &&
              widget.isTabActive &&
              !FeedVideoManager.isHomeScrolling) {
            testCtrl = VideoPlayerController.networkUrl(
              Uri.parse(cleanPath),
              videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
            );
            await testCtrl.initialize().timeout(const Duration(seconds: 8));
            if (_isDisposed || initToken != _initRequestToken || !_isVisible || !widget.isTabActive) {
              unawaited(testCtrl.dispose().catchError((_) {}));
              oldController?.dispose();
              return;
            }
            newCtrl = testCtrl;
            testCtrl = null;
            success = true;
            debugPrint("[FeedVideo] Network streaming succeeded on retry: $cleanPath");
          }
        } catch (retryErr) {
          if (testCtrl != null) {
            unawaited(testCtrl.dispose().catchError((_) {}));
          }
          debugPrint("[FeedVideo] Retry failed: $retryErr");
        }
      }

      if (_isDisposed || initToken != _initRequestToken || !_isVisible || !widget.isTabActive) {
        if (newCtrl != null) {
          unawaited(newCtrl.dispose().catchError((_) {}));
        }
        oldController?.dispose();
        return;
      }

      if (!success || newCtrl == null) {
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

      ReelsRecommendationService.instance.metrics.recordTimeToFirstFrame(
        DateTime.now().millisecondsSinceEpoch - initStartMs,
      );

      try {
        _controller = newCtrl;
        final bool isMultiClipPending = _videoClipsData.length > 1 && !isFinalComposited;
        _controller!.setLooping(!isMultiClipPending);
        _controller!.addListener(_videoListener);

        final speed = (clipData?['speed'] as num?)?.toDouble() ?? 1.0;
        if (speed != 1.0 && speed > 0) {
          await _controller!.setPlaybackSpeed(speed);
        }

        final double effectiveControllerVol = FeedVideoManager.isMuted
            ? 0.0
            : (isFinalComposited ? 1.0 : (videoVol > 0 ? videoVol : 1.0));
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
            if (!FeedVideoManager.isMuted) {
              unawaited(IosAudioSessionHelper.ensurePlayback());
            }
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
    } finally {
      _isLoadingVideo = false;
      FeedVideoManager.releaseHomeVideoInitSlot();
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
            category: AVAudioSessionCategory.playback,
            options: const {AVAudioSessionOptions.mixWithOthers},
          ),
        )).catchError((_) {});
        _multiAudioPlayers.add(player);

        final String? soundSource = resolvePlayableAudioSource(post, clip: ac);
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
            continue;
          }

          if (!FeedVideoManager.isMuted) {
            await IosAudioSessionHelper.ensurePlayback();
          }
          await player.setSource(source);
          final double vol = (ac['volume'] as num?)?.toDouble() ?? musicVol;
          await player.setVolume(FeedVideoManager.isMuted ? 0.0 : vol);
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
          category: AVAudioSessionCategory.playback,
          options: const {AVAudioSessionOptions.mixWithOthers},
        ),
      ));

      _bgAudioPlayer = player;

      final String? soundSource = resolvePlayableAudioSource(post);

      if (soundSource != null && soundSource.trim().isNotEmpty) {
        final src = soundSource.trim();
        Source source;
        if (src.startsWith('http')) {
          final cached = AudioCacheManager.instance.getCachedFilePathSync(src) ??
              await AudioCacheManager.instance.getCachedFilePath(src);
          if (cached != null && File(cached).existsSync() && File(cached).lengthSync() > 1000) {
            source = DeviceFileSource(cached);
          } else {
            source = UrlSource(src);
            AudioCacheManager.instance.preCacheTrack(src).catchError((_) {});
          }
        } else if (File(src).existsSync()) {
          source = DeviceFileSource(src);
        } else {
          return;
        }

        if (!FeedVideoManager.isMuted) {
          await IosAudioSessionHelper.ensurePlayback();
        }
        await player.setSource(source);
        await player.setVolume(FeedVideoManager.isMuted ? 0.0 : musicVol);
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
          ReelsRecommendationService.instance.metrics.recordBufferingEvent(
            DateTime.now().difference(_bufferingStartTime!).inMilliseconds,
          );
          _bufferingStartTime = null;
          debugPrint("[FeedVideo] Buffering watchdog: attempting auto-resume");
          if (widget.isTabActive && _isVisible) {
            _controller!.play();
          }
        }
      } else if (_bufferingStartTime != null) {
        ReelsRecommendationService.instance.metrics.recordBufferingEvent(
          DateTime.now().difference(_bufferingStartTime!).inMilliseconds,
        );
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
        if (!_hasRecordedCompletionInSession && widget.post != null) {
          _hasRecordedCompletionInSession = true;
          ReelsRecommendationService.instance.recordVideoCompleted(
            widget.post!,
            watchTimeMs: durMs > 0 ? durMs : 5000,
          );
        }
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
    _visibilityInitTimer?.cancel();
    _visibilityInitTimer = null;
    _initRequestToken++;
    _flushWatchSession();
    _isDisposed = true;
    _removeImageStreamListener();
    FeedVideoManager.isMutedNotifier.removeListener(_onGlobalMuteChanged);
    FeedVideoManager.isHomeScrollingNotifier.removeListener(_onHomeScrollStateChanged);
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
    final bool isPost = SwipeTrackerService.isPostItem(post) || isImage;
    if (isPost && _resolvedImageSize == null) {
      _resolvePostImageDimensions();
    }
    final textClips = (post['textClips'] as List<dynamic>? ?? widget.post?['textClips'] as List<dynamic>?);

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

    if (isPost) {
      final Widget postMediaWidget = _buildPostMediaContent(context, post);
      innerContent = Container(
        width: double.infinity,
        color: Colors.black,
        child: Stack(
          alignment: Alignment.center,
          children: [
            postMediaWidget,
            if (textClips != null && textClips.isNotEmpty && post['hasBurnedInText'] != true)
              Positioned.fill(
                child: _buildTextOverlays(textClips),
              ),
            if (_isPlayingWithExternalAudio && (_bgAudioPlayer != null || _multiAudioPlayers.isNotEmpty))
              Positioned(
                bottom: 12,
                right: 12,
                child: GestureDetector(
                  onTap: () {
                    FeedVideoManager.toggleMute();
                  },
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.6),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      FeedVideoManager.isMuted ? Icons.volume_off : Icons.volume_up,
                      color: Colors.white,
                      size: 20,
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
    } else if (!_isInitialized || (_controller == null && !isImage && !isCurrentClipImage)) {
      final localThumb = (post['localThumbnailPath'] ?? '').toString().trim();
      final imgUrl = (localThumb.isNotEmpty && File(localThumb).existsSync())
          ? localThumb
          : resolveImagePath(post);
      final cleanPath = imgUrl.startsWith('file://') ? imgUrl.replaceFirst('file://', '') : imgUrl;
      final bool hasLocal = cleanPath.isNotEmpty && !cleanPath.startsWith('http') && File(cleanPath).existsSync();
      final bool hasHttp = cleanPath.startsWith('http');

      if (isPost) {
        innerContent = Container(
          width: double.infinity,
          color: Colors.black,
          child: _buildPostSizedImage(
            context: context,
            cleanPath: cleanPath,
            hasLocal: hasLocal,
            hasHttp: hasHttp,
          ),
        );
      } else {
        innerContent = Container(
          width: double.infinity,
          color: Colors.black,
          child: Stack(
            alignment: Alignment.center,
            children: [
              if (imgUrl.isNotEmpty)
                Positioned.fill(
                  child: hasLocal
                      ? Image.file(
                          File(cleanPath),
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Container(color: Colors.black),
                        )
                      : CachedNetworkImage(
                          imageUrl: cleanPath,
                          fit: BoxFit.cover,
                          memCacheWidth: 720,
                          placeholder: (context, url) => Container(color: const Color(0xFF14181F)),
                          errorWidget: (context, url, error) => Container(color: const Color(0xFF14181F)),
                        ),
                ),
              if (_hasInitError)
                GestureDetector(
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
            ],
          ),
        );
      }
    } else if (isCurrentClipImage) {
      final cleanPath = currentClipPath.startsWith('file://') ? currentClipPath.replaceFirst('file://', '') : currentClipPath;
      final bool hasLocal = cleanPath.isNotEmpty && File(cleanPath).existsSync();
      final bool hasHttp = cleanPath.startsWith('http');

      Widget imageWidget;
      if (isPost) {
        imageWidget = _buildPostSizedImage(
          context: context,
          cleanPath: cleanPath,
          hasLocal: hasLocal,
          hasHttp: hasHttp,
        );
      } else if (hasLocal) {
        imageWidget = Image.file(
          File(cleanPath),
          fit: BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
          errorBuilder: (_, __, ___) => Container(color: Colors.black),
        );
      } else if (hasHttp) {
        imageWidget = CachedNetworkImage(
          imageUrl: cleanPath,
          fit: BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
          memCacheWidth: 720,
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
        alignment: Alignment.center,
        children: [
          isPost ? imageWidget : Positioned.fill(child: imageWidget),
          if (textClips != null && textClips.isNotEmpty && post['hasBurnedInText'] != true)
            Positioned.fill(
              child: _buildTextOverlays(textClips),
            ),
          if (_isPlayingWithExternalAudio && (_bgAudioPlayer != null || _multiAudioPlayers.isNotEmpty))
            Positioned(
              bottom: 12,
              right: 12,
              child: GestureDetector(
                onTap: () {
                  FeedVideoManager.toggleMute();
                },
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.6),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    FeedVideoManager.isMuted ? Icons.volume_off : Icons.volume_up,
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

      Widget imageWidget = _buildPostSizedImage(
        context: context,
        cleanPath: cleanPath,
        hasLocal: hasLocal,
        hasHttp: hasHttp,
      );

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
        alignment: Alignment.center,
        children: [
          imageWidget,
          if (textClips != null && textClips.isNotEmpty && post['hasBurnedInText'] != true)
            Positioned.fill(
              child: _buildTextOverlays(textClips),
            ),
          if (_isPlayingWithExternalAudio && (_bgAudioPlayer != null || _multiAudioPlayers.isNotEmpty))
            Positioned(
              bottom: 12,
              right: 12,
              child: GestureDetector(
                onTap: () {
                  FeedVideoManager.toggleMute();
                },
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.6),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    FeedVideoManager.isMuted ? Icons.volume_off : Icons.volume_up,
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

              return videoWidget;
            },
          ),
          if (textClips != null && textClips.isNotEmpty && post['hasBurnedInText'] != true)
            Positioned.fill(
              child: _buildTextOverlays(textClips),
            ),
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
                FeedVideoManager.toggleMute();
              },
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(0.6),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  FeedVideoManager.isMuted
                      ? Icons.volume_off
                      : Icons.volume_up,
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
        if (visiblePercentage >= 45 && widget.isTabActive) {
          if (!_isVisible) {
            _visibleStartTime = DateTime.now();
            _hasRecordedCompletionInSession = false;
            if (widget.post != null) {
              ReelsRecommendationService.instance.markReelSeen(widget.post!);
            }
          }
          _isVisible = true;
          if (_controller == null && !_isLoadingVideo && !isImage && !isCurrentClipImage) {
            if (!FeedVideoManager.isHomeScrolling) {
              _scheduleDebouncedVideoInit();
            }
          } else if (_isInitialized && _controller != null) {
            FeedVideoManager.setActive(widget.videoUrl, _controller!, audioPlayer: _bgAudioPlayer, multiAudioPlayers: _multiAudioPlayers);
            _applyGlobalMuteState();
            if (!_controller!.value.isPlaying) {
              _controller!.play();
              _bgAudioPlayer?.resume();
              if (mounted) setState(() {});
            }
          } else if (_isPlayingWithExternalAudio && _bgAudioPlayer != null) {
            FeedVideoManager.setActive(widget.videoUrl, null, audioPlayer: _bgAudioPlayer);
            _applyGlobalMuteState();
            _bgAudioPlayer?.resume();
          }
        } else if (visiblePercentage < 20 || !widget.isTabActive) {
          _visibilityInitTimer?.cancel();
          _visibilityInitTimer = null;
          if (_isVisible) {
            _flushWatchSession();
          }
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
          if (visiblePercentage <= 5 && !isImage && !isCurrentClipImage) {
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
            _applyGlobalMuteState();
            _controller!.play();
            _bgAudioPlayer?.resume();
            if (mounted) setState(() {});
          }
        },
        onLongPressUp: () {
          if (_controller != null && !_controller!.value.isPlaying && widget.isTabActive && _isVisible) {
            FeedVideoManager.setActive(widget.videoUrl, _controller!, audioPlayer: _bgAudioPlayer);
            _applyGlobalMuteState();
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
