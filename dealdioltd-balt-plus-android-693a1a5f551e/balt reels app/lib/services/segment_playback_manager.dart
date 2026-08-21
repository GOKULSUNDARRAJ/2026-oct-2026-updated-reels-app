import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'render_manager.dart';

/// Manages multi-segment video playback for instant preview & publish.
/// Keeps persistent pre-warmed VideoPlayerControllers for each segment
/// in memory, ensuring seamless 0ms transitions and reliable continuous looping.
class SegmentPlaybackManager {
  static final SegmentPlaybackManager instance = SegmentPlaybackManager._();
  SegmentPlaybackManager._();
  factory SegmentPlaybackManager() => instance;

  final ValueNotifier<VideoPlayerController?> activeControllerNotifier = ValueNotifier(null);
  final ValueNotifier<bool> isPlayingNotifier = ValueNotifier(true);
  final ValueNotifier<bool> isBufferingNotifier = ValueNotifier(false);

  final Map<int, VideoPlayerController> _controllerPool = {};
  List<String?> _segments = [];
  int _activeSegmentIndex = 0;
  int _totalExpectedSegments = 1;
  String? _masterVideoPath;
  bool _isPlaying = true;
  bool _isDisposed = false;

  VoidCallback? onLoop;

  VideoPlayerController? get activeController => activeControllerNotifier.value;
  int get activeSegmentIndex => _activeSegmentIndex;
  int get totalSegments => _segments.length;
  bool get isPlaying => _isPlaying;
  String? get masterVideoPath => _masterVideoPath;

  String? getSegmentPath(int index) {
    if (index >= 0 && index < _segments.length) {
      return _segments[index];
    }
    return null;
  }

  Future<VideoPlayerController?> getOrCreateController(int index) async {
    if (_isDisposed || index < 0 || index >= _segments.length) return null;
    if (_controllerPool.containsKey(index) && _controllerPool[index]!.value.isInitialized) {
      return _controllerPool[index];
    }
    final path = _segments[index];
    if (path == null || !File(path).existsSync()) return null;

    try {
      debugPrint('LOGCAT_DEBUG_FOR_EDIT: [SegmentPlayer] Initializing controller for segment $index: $path');
      final ctrl = VideoPlayerController.file(File(path));
      await ctrl.initialize();
      await ctrl.setVolume(1.0);
      await ctrl.setLooping(false);
      if (_isDisposed) {
        ctrl.dispose();
        return null;
      }
      _controllerPool[index] = ctrl;
      return ctrl;
    } catch (e) {
      debugPrint('LOGCAT_DEBUG_FOR_EDIT: [SegmentPlayer] Error initializing controller for segment $index: $e');
      return null;
    }
  }

  Future<void> preloadSegment(int index) async {
    await getOrCreateController(index);
  }

  /// Initialize playback with existing ready segments or first segment
  Future<void> initialize({
    required List<String?> initialSegments,
    int totalExpectedSegments = 1,
    String? masterPath,
  }) async {
    _isDisposed = false;
    _isPlaying = true;
    isPlayingNotifier.value = true;
    _activeSegmentIndex = -1;
    _totalExpectedSegments = totalExpectedSegments;
    _masterVideoPath = masterPath;
    _disposeAllControllers();
    _segments = List<String?>.filled(totalExpectedSegments, null);
    for (int i = 0; i < initialSegments.length && i < totalExpectedSegments; i++) {
      _segments[i] = initialSegments[i];
    }

    debugPrint('LOGCAT_DEBUG_FOR_EDIT: [SegmentPlayer] Initializing with ${_segments.where((s) => s != null).length}/$_totalExpectedSegments segments');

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
        final oldPath = _segments[i];
        if (oldPath != readyList[i]) {
          _segments[i] = readyList[i];
          if (_controllerPool.containsKey(i) && activeControllerNotifier.value != _controllerPool[i]) {
            _controllerPool.remove(i)?.dispose();
            preloadSegment(i);
          }
        }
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

  Future<void> seekToSegmentAndOffset(int segmentIndex, int offsetMs, {int globalTargetMs = 0, bool autoPlay = true}) async {
    if (_isDisposed) return;
    debugPrint('[ReelPreviewLogcat] ⚡ seekToSegmentAndOffset: segment $segmentIndex, offset: $offsetMs ms, globalTarget: $globalTargetMs ms, isPlaying: $_isPlaying, autoPlay: $autoPlay');
    final ctrl = await getOrCreateController(segmentIndex);
    if (ctrl == null) {
      debugPrint('[ReelPreviewLogcat] ❌ Controller for segment $segmentIndex is NULL!');
      return;
    }

    if (_activeSegmentIndex != segmentIndex || activeControllerNotifier.value != ctrl) {
      final oldCtrl = activeControllerNotifier.value;
      if (oldCtrl != null && oldCtrl != ctrl) {
        await oldCtrl.pause();
      }
      _activeSegmentIndex = segmentIndex;
      activeControllerNotifier.value = ctrl;
      debugPrint('[ReelPreviewLogcat] 🔀 Active controller switched to segment $segmentIndex');
    }

    if (offsetMs >= 0) {
      await ctrl.seekTo(Duration(milliseconds: offsetMs));
      debugPrint('[ReelPreviewLogcat] ⏩ Segment $segmentIndex seekTo $offsetMs ms complete');
    }
    if (_isPlaying || autoPlay) {
      _isPlaying = true;
      isPlayingNotifier.value = true;
      await ctrl.play();
      debugPrint('[ReelPreviewLogcat] ▶ Segment $segmentIndex ctrl.play() called');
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

  void _disposeAllControllers() {
    for (final c in _controllerPool.values) {
      try {
        c.pause();
        c.dispose();
      } catch (_) {}
    }
    _controllerPool.clear();
    activeControllerNotifier.value = null;
  }

  void dispose() {
    _isDisposed = true;
    try {
      RenderManager.instance.readySegmentsNotifier.removeListener(_onNewSegmentsReady);
      RenderManager.instance.statusNotifier.removeListener(_onRenderStatusChanged);
    } catch (_) {}
    _disposeAllControllers();
  }
}
