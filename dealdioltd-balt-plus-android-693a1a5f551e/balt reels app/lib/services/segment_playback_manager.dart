import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'render_manager.dart';

/// Manages seamless progressive playback of chunked/segmented video files
/// using a dual-player preloading pool to eliminate black screens and frame drops.
class SegmentPlaybackManager {
  int _activeSegmentIndex = 0;
  int _totalExpectedSegments = 0;

  VideoPlayerController? _primaryController;
  VideoPlayerController? _secondaryController;
  bool _isUsingPrimary = true;

  bool _isPreloading = false;
  bool _isDisposed = false;
  bool _isPlaying = true;
  bool _isBufferingNextSegment = false;
  String? _masterVideoPath;

  final ValueNotifier<VideoPlayerController?> activeControllerNotifier = ValueNotifier<VideoPlayerController?>(null);
  final ValueNotifier<bool> isPlayingNotifier = ValueNotifier<bool>(true);
  final ValueNotifier<bool> isBufferingNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<double> overallProgressNotifier = ValueNotifier<double>(0.0);

  VoidCallback? _activePositionListener;
  VoidCallback? onLoop;

  VideoPlayerController? get activeController => _isUsingPrimary ? _primaryController : _secondaryController;
  VideoPlayerController? get inactiveController => _isUsingPrimary ? _secondaryController : _primaryController;
  int get activeSegmentIndex => _activeSegmentIndex;
  int get totalSegments => _segments.length;
  bool get isPlaying => _isPlaying;
  String? get masterVideoPath => _masterVideoPath;

  List<String?> _segments = [];
  final Map<int, VideoPlayerController> _preloadedPool = {};

  String? getSegmentPath(int index) {
    if (index >= 0 && index < _segments.length) {
      return _segments[index];
    }
    return null;
  }

  Future<void> preloadSegment(int index) async {
    if (_isDisposed || index < 0 || index >= _segments.length) return;
    if (_preloadedPool.containsKey(index) && _preloadedPool[index]!.value.isInitialized) return;

    final path = _segments[index];
    if (path == null || !File(path).existsSync()) return;

    try {
      debugPrint('LOGCAT_DEBUG_FOR_EDIT: [SegmentPlayer] ⚡ Pre-initializing controller for segment $index: $path');
      final ctrl = VideoPlayerController.file(File(path));
      await ctrl.initialize();
      await ctrl.setVolume(1.0);
      await ctrl.pause();
      await ctrl.seekTo(Duration.zero);
      if (_isDisposed) {
        ctrl.dispose();
        return;
      }
      _preloadedPool[index] = ctrl;
      debugPrint('LOGCAT_DEBUG_FOR_EDIT: [SegmentPlayer] ✅ Segment $index preloaded and ready for instant 0ms switch!');
    } catch (e) {
      debugPrint('LOGCAT_DEBUG_FOR_EDIT: [SegmentPlayer] Failed to preload segment $index: $e');
    }
  }

  /// Initialize playback with existing ready segments or first segment
  Future<void> initialize({
    required List<String?> initialSegments,
    int totalExpectedSegments = 1,
    String? masterPath,
  }) async {
    _totalExpectedSegments = totalExpectedSegments;
    _masterVideoPath = masterPath;
    _segments = List<String?>.filled(totalExpectedSegments, null);
    for (int i = 0; i < initialSegments.length && i < totalExpectedSegments; i++) {
      _segments[i] = initialSegments[i];
    }

    debugPrint('LOGCAT_DEBUG_FOR_EDIT: [SegmentPlayer] Initializing with ${_segments.where((s) => s != null).length}/$_totalExpectedSegments segments');

    // Listen to RenderManager for real-time completed segments
    RenderManager.instance.readySegmentsNotifier.addListener(_onNewSegmentsReady);
    RenderManager.instance.statusNotifier.addListener(_onRenderStatusChanged);

    for (int i = 0; i < _segments.length; i++) {
      if (_segments[i] != null) {
        preloadSegment(i);
      }
    }
  }

  void _onNewSegmentsReady() {
    if (_isDisposed) return;
    final readyList = RenderManager.instance.readySegmentsNotifier.value;
    while (_segments.length < readyList.length) {
      _segments.add(null);
    }
    for (int i = 0; i < readyList.length && i < _segments.length; i++) {
      if (readyList[i] != null && File(readyList[i]!).existsSync()) {
        _segments[i] = readyList[i];
        preloadSegment(i);
      }
    }
  }

  void _onRenderStatusChanged() {
    if (_isDisposed) return;
    final status = RenderManager.instance.statusNotifier.value;
    if (status.isReady && status.finalPreparedPath != null && File(status.finalPreparedPath!).existsSync()) {
      _masterVideoPath = status.finalPreparedPath;
      debugPrint('LOGCAT_DEBUG_FOR_EDIT: [SegmentPlayer] ✅ Master full video rendered in background: $_masterVideoPath');
    }
  }

  Future<void> _initSingleMasterPlayer(String path) async {
    final oldPrimary = _primaryController;
    final oldSecondary = _secondaryController;
    _primaryController = null;
    _secondaryController = null;

    final controller = VideoPlayerController.file(File(path));
    await controller.initialize();
    await controller.setLooping(true);
    if (_isPlaying) {
      await controller.play();
    }
    _primaryController = controller;
    _isUsingPrimary = true;
    activeControllerNotifier.value = controller;
    isBufferingNotifier.value = false;

    _disposeController(oldPrimary);
    _disposeController(oldSecondary);
  }

  Future<void> _startPlaybackFromSegment(int index) async {
    if (index >= _segments.length || _isDisposed) return;

    final path = _segments[index];
    if (path == null || !File(path).existsSync()) {
      debugPrint('LOGCAT_DEBUG_FOR_EDIT: [SegmentPlayer] Segment index $index is not available yet.');
      return;
    }

    _activeSegmentIndex = index;
    debugPrint('LOGCAT_DEBUG_FOR_EDIT: [SegmentPlayer] Starting segment index $index: $path');

    final controller = VideoPlayerController.file(File(path));
    await controller.initialize();

    if (_isDisposed) {
      controller.dispose();
      return;
    }

    _disposeController(_isUsingPrimary ? _primaryController : _secondaryController);
    if (_isUsingPrimary) {
      _primaryController = controller;
    } else {
      _secondaryController = controller;
    }

    activeControllerNotifier.value = controller;
    _attachPositionListener(controller);

    if (_isPlaying) {
      await controller.play();
    }
    isBufferingNotifier.value = false;

    // Check if next segment is already available and preload immediately
    _checkAndPreloadNextSegment();
  }

  void _attachPositionListener(VideoPlayerController controller) {
    _activePositionListener?.call();
    _activePositionListener = () {
      if (_isDisposed || !controller.value.isInitialized) return;

      final pos = controller.value.position;
      final dur = controller.value.duration;

      if (dur.inMilliseconds > 0) {
        final progress = pos.inMilliseconds / dur.inMilliseconds;

        // 1. PRELOAD TRIGGER: At 75% of current segment, prepare next segment
        if (progress >= 0.75 && !_isPreloading) {
          _checkAndPreloadNextSegment();
        }

        // 2. SEAMLESS SWITCH TRIGGER: Near the end of current segment (within 70ms)
        if (pos.inMilliseconds >= (dur.inMilliseconds - 70)) {
          _handleSegmentCompletion();
        }
      }
    };
    controller.addListener(_activePositionListener!);
  }

  void _checkAndPreloadNextSegment() async {
    final nextIndex = _activeSegmentIndex + 1;
    if (_isPreloading || _isDisposed) return;

    if (nextIndex < _segments.length) {
      final nextPath = _segments[nextIndex];
      if (nextPath == null || !File(nextPath).existsSync()) return;

      _isPreloading = true;
      debugPrint('LOGCAT_DEBUG_FOR_EDIT: [SegmentPlayer] Preloading next segment $nextIndex: $nextPath');

      final preloader = VideoPlayerController.file(File(nextPath));
      await preloader.initialize();
      await preloader.setVolume(1.0);
      await preloader.pause();
      await preloader.seekTo(Duration.zero);

      if (_isDisposed) {
        preloader.dispose();
        _isPreloading = false;
        return;
      }

      // Assign to inactive slot in dual-player pool
      if (_isUsingPrimary) {
        _disposeController(_secondaryController);
        _secondaryController = preloader;
      } else {
        _disposeController(_primaryController);
        _primaryController = preloader;
      }
      _isPreloading = false;
      debugPrint('LOGCAT_DEBUG_FOR_EDIT: [SegmentPlayer] Preload complete for segment $nextIndex');
    }
  }

  bool _isTransitioning = false;

  void _handleSegmentCompletion() async {
    if (_isTransitioning || _isDisposed) return;
    _isTransitioning = true;
    try {
    final nextIndex = _activeSegmentIndex + 1;

    // Check if next preloaded controller is ready
    VideoPlayerController? preloaded = _preloadedPool.remove(nextIndex);
    if (preloaded == null && inactiveController != null && inactiveController!.value.isInitialized) {
      preloaded = inactiveController;
      if (_isUsingPrimary) {
        _secondaryController = null;
      } else {
        _primaryController = null;
      }
    }

    if (nextIndex < _segments.length && preloaded != null && preloaded.value.isInitialized) {
      debugPrint('LOGCAT_DEBUG_FOR_EDIT: [SegmentPlayer] ⚡ Seamlessly switching to preloaded segment $nextIndex');

      final oldController = _isUsingPrimary ? _primaryController : _secondaryController;

      // 1. Start preloaded controller immediately (0ms delay)
      if (_isPlaying) {
        await preloaded.play();
      }

      // 2. Flip active player reference
      _isUsingPrimary = !_isUsingPrimary;
      _activeSegmentIndex = nextIndex;
      activeControllerNotifier.value = preloaded;

      // 3. Attach position listener to the newly active player
      _attachPositionListener(preloaded);

      // 4. Safely dispose old controller
      _disposeController(oldController);

      // 5. Preload next segment in background
      _isPreloading = false;
      if (nextIndex + 1 < _segments.length) {
        preloadSegment(nextIndex + 1);
      }
    } else if (nextIndex < _segments.length && _segments[nextIndex] != null && File(_segments[nextIndex]!).existsSync()) {
      // Next segment is ready in files but not preloaded yet, start it
      await _startPlaybackFromSegment(nextIndex);
    } else if (nextIndex < _totalExpectedSegments) {
      // Next segment still rendering in background -> REPEAT / LOOP THE READY PORTION(S)!
      debugPrint('LOGCAT_DEBUG_FOR_EDIT: [SegmentPlayer] 🔁 Segment $nextIndex not ready yet. Looping ready portion(s) back to segment 0...');
      onLoop?.call();
      await seekToSegmentAndOffset(0, 0, globalTargetMs: 0);
    } else {
      // Reached the end of all segments!
      debugPrint('LOGCAT_DEBUG_FOR_EDIT: [SegmentPlayer] 🔁 Reached end of all segments. Looping full video back to segment 0...');
      onLoop?.call();
      await seekToSegmentAndOffset(0, 0, globalTargetMs: 0);
    }
    } finally {
      _isTransitioning = false;
    }
  }

  void _preloadNextAndTransition() async {
    final nextIndex = _activeSegmentIndex + 1;
    if (nextIndex < _segments.length) {
      await _startPlaybackFromSegment(nextIndex);
    }
  }

  Future<void> seekToSegmentAndOffset(int segmentIndex, int offsetMs, {int globalTargetMs = 0}) async {
    if (_isDisposed) return;
    if (segmentIndex < 0 || segmentIndex >= _segments.length) return;

    final path = _segments[segmentIndex];
    if (path == null || !File(path).existsSync()) {
      debugPrint('LOGCAT_DEBUG_FOR_EDIT: [SegmentPlayer] Segment $segmentIndex path is not available yet');
      return;
    }

    if (_activeSegmentIndex == segmentIndex && activeController != null && activeController!.value.isInitialized) {
      if (offsetMs > 0) {
        await activeController!.seekTo(Duration(milliseconds: offsetMs));
      }
      if (_isPlaying) await activeController!.play();
      return;
    }

    _activeSegmentIndex = segmentIndex;

    // ⚡ INSTANT 0ms ACTIVATION: Use preloaded controller if available
    VideoPlayerController? controller = _preloadedPool.remove(segmentIndex);
    if (controller == null && inactiveController != null && inactiveController!.value.isInitialized) {
      controller = inactiveController;
      if (_isUsingPrimary) {
        _secondaryController = null;
      } else {
        _primaryController = null;
      }
    }

    if (controller == null || !controller.value.isInitialized) {
      debugPrint('LOGCAT_DEBUG_FOR_EDIT: [SegmentPlayer] Segment $segmentIndex was not preloaded, initializing now...');
      controller = VideoPlayerController.file(File(path));
      await controller.initialize();
      if (_isDisposed) {
        controller.dispose();
        return;
      }
    } else {
      debugPrint('LOGCAT_DEBUG_FOR_EDIT: [SegmentPlayer] ⚡ Instant 0ms switch to preloaded segment $segmentIndex!');
    }

    final oldController = _isUsingPrimary ? _primaryController : _secondaryController;
    if (_isUsingPrimary) {
      _primaryController = controller;
    } else {
      _secondaryController = controller;
    }
    activeControllerNotifier.value = controller;
    _disposeController(oldController);

    _attachPositionListener(controller);
    if (offsetMs > 0) {
      await controller.seekTo(Duration(milliseconds: offsetMs));
    }
    if (_isPlaying) {
      await controller.play();
    }
    isBufferingNotifier.value = false;

    // Preload next segment in pool
    if (segmentIndex + 1 < _segments.length) {
      preloadSegment(segmentIndex + 1);
    }
  }

  Future<void> play() async {
    _isPlaying = true;
    isPlayingNotifier.value = true;
    await activeController?.play();
  }

  Future<void> pause() async {
    _isPlaying = false;
    isPlayingNotifier.value = false;
    await activeController?.pause();
  }

  Future<void> togglePlayPause() async {
    if (_isPlaying) {
      await pause();
    } else {
      await play();
    }
  }

  void _disposeController(VideoPlayerController? c) {
    if (c != null) {
      try {
        c.pause().catchError((_) {});
        WidgetsBinding.instance.addPostFrameCallback((_) {
          Future.delayed(const Duration(milliseconds: 200), () {
            try {
              c.dispose();
            } catch (_) {}
          });
        });
      } catch (_) {}
    }
  }

  void _disposeAllControllers() {
    _activePositionListener = null;
    _disposeController(_primaryController);
    _disposeController(_secondaryController);
    _primaryController = null;
    _secondaryController = null;
  }

  void dispose() {
    _isDisposed = true;
    try {
      RenderManager.instance.readySegmentsNotifier.removeListener(_onNewSegmentsReady);
      RenderManager.instance.statusNotifier.removeListener(_onRenderStatusChanged);
    } catch (_) {}
    _disposeAllControllers();
    activeControllerNotifier.value = null;
  }
}
