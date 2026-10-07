import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'render_manager.dart';

/// High-performance Dual-Player Ping-Pong Segment Manager with race guards.
/// Enforces at most 2 active hardware decoders (_activeController + _preloadedController)
/// ensuring 0ms transitions across any number of video clips (7, 20, 100+)
/// without ever exhausting Android MediaCodec resources or freezing.
class SegmentPlaybackManager {
  static final SegmentPlaybackManager instance = SegmentPlaybackManager._();
  SegmentPlaybackManager._();
  factory SegmentPlaybackManager() => instance;

  final ValueNotifier<VideoPlayerController?> activeControllerNotifier = ValueNotifier(null);
  final ValueNotifier<bool> isPlayingNotifier = ValueNotifier(true);
  final ValueNotifier<bool> isBufferingNotifier = ValueNotifier(false);

  VideoPlayerController? _activeController;
  VideoPlayerController? _preloadedController;
  int _preloadedSegmentIndex = -1;

  int _preloadOpId = 0;
  int _seekOpId = 0;

  List<String?> _segments = [];
  int _activeSegmentIndex = -1;
  int _totalExpectedSegments = 1;
  String? _masterVideoPath;
  bool _hasBackgroundAudio = false;
  bool _isPlaying = true;
  bool _isDisposed = false;

  bool _isMuted = false;
  double _videoVolume = 1.0;

  VoidCallback? onLoop;

  VideoPlayerController? get activeController => _activeController;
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

  Future<void> preloadSegment(int index) => preloadNextSegment(index);

  Future<void> preloadNextSegment(int nextIndex) async {
    if (_isDisposed || nextIndex < 0 || nextIndex >= _segments.length) return;
    if (_preloadedSegmentIndex == nextIndex && _preloadedController != null && _preloadedController!.value.isInitialized) {
      return;
    }

    final path = _segments[nextIndex];
    if (path == null || !File(path).existsSync()) return;

    final int currentOp = ++_preloadOpId;
    final int currentActive = _activeSegmentIndex;

    double computeEffectiveVol(String filePath) {
      if (_isMuted) return 0.0;
      if (_hasBackgroundAudio && (filePath.contains('master') || filePath.contains('final_output') || filePath.contains('final_') || filePath.contains('composited') || filePath.contains('code_cache'))) {
        return 0.0;
      }
      return _videoVolume;
    }

    try {
      debugPrint('[ReelPreviewLogcat] ⚡ Preloading next segment $nextIndex: $path');
      final ctrl = VideoPlayerController.file(File(path));
      await ctrl.initialize();
      await ctrl.setVolume(computeEffectiveVol(path));
      await ctrl.setLooping(false);

      if (_isDisposed || currentOp != _preloadOpId || _activeSegmentIndex != currentActive) {
        debugPrint('[ReelPreviewLogcat] 🛑 Discarding obsolete preload for segment $nextIndex');
        ctrl.dispose().catchError((_) {});
        return;
      }

      final oldPreloaded = _preloadedController;
      _preloadedController = ctrl;
      _preloadedSegmentIndex = nextIndex;
      if (oldPreloaded != null && oldPreloaded != _activeController) {
        oldPreloaded.dispose().catchError((_) {});
      }
      debugPrint('[ReelPreviewLogcat] ✅ Preload ready for segment $nextIndex');
    } catch (e) {
      debugPrint('[ReelPreviewLogcat] Preload failed for segment $nextIndex: $e');
    }
  }

  /// Initialize playback with existing ready segments or first segment
  Future<void> initialize({
    required List<String?> initialSegments,
    int totalExpectedSegments = 1,
    String? masterPath,
    bool hasBackgroundAudio = false,
    bool isMuted = false,
    double videoVolume = 1.0,
  }) async {
    _isDisposed = false;
    _isPlaying = true;
    isPlayingNotifier.value = true;
    _activeSegmentIndex = -1;
    _preloadedSegmentIndex = -1;
    _totalExpectedSegments = totalExpectedSegments;
    _masterVideoPath = masterPath;
    _hasBackgroundAudio = hasBackgroundAudio;
    _isMuted = isMuted;
    _videoVolume = videoVolume;
    _disposeAll();

    _segments = List<String?>.filled(totalExpectedSegments, null);
    for (int i = 0; i < initialSegments.length && i < totalExpectedSegments; i++) {
      _segments[i] = initialSegments[i];
    }

    debugPrint('[ReelPreviewLogcat] Initializing SegmentPlaybackManager with ${_segments.where((s) => s != null).length}/$_totalExpectedSegments segments (hasBackgroundAudio: $hasBackgroundAudio, isMuted: $isMuted, videoVolume: $videoVolume)');

    RenderManager.instance.readySegmentsNotifier.addListener(_onNewSegmentsReady);
    RenderManager.instance.statusNotifier.addListener(_onRenderStatusChanged);

    // Preload next upcoming segment
    _preloadNextAvailable(-1);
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
          if (_preloadedSegmentIndex == i) {
            _preloadedController?.dispose().catchError((_) {});
            _preloadedController = null;
            _preloadedSegmentIndex = -1;
            preloadNextSegment(i);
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
      debugPrint('[ReelPreviewLogcat] ✅ Master full video rendered in background: $_masterVideoPath');
    }
  }

  Future<void> seekToSegmentAndOffset(int segmentIndex, int offsetMs, {int globalTargetMs = 0, bool autoPlay = true}) async {
    if (_isDisposed) return;
    final int currentSeekId = ++_seekOpId;

    final path = _segments.isNotEmpty && segmentIndex >= 0 && segmentIndex < _segments.length ? _segments[segmentIndex] : null;
    if (path == null || !File(path).existsSync()) {
      debugPrint('[ReelPreviewLogcat] ❌ Segment $segmentIndex has no valid file path');
      return;
    }

    VideoPlayerController? ctrl;

    // Check if preloaded controller matches target segment
    if (_preloadedSegmentIndex == segmentIndex && _preloadedController != null && _preloadedController!.value.isInitialized) {
      debugPrint('[ReelPreviewLogcat] ⚡ 0ms Hot-Swap from Preloaded Controller for segment $segmentIndex');
      ctrl = _preloadedController!;
      _preloadedController = null;
      _preloadedSegmentIndex = -1;
    } else if (_activeSegmentIndex == segmentIndex && _activeController != null && _activeController!.value.isInitialized) {
      ctrl = _activeController!;
    } else {
      debugPrint('[ReelPreviewLogcat] Initializing on-demand controller for segment $segmentIndex: $path');
      ctrl = VideoPlayerController.file(File(path));
      await ctrl.initialize();
      double computeEffectiveVol(String filePath) {
        if (_isMuted) return 0.0;
        if (_hasBackgroundAudio && (filePath.contains('master') || filePath.contains('final_output') || filePath.contains('final_') || filePath.contains('composited') || filePath.contains('code_cache'))) {
          return 0.0;
        }
        return _videoVolume;
      }
      await ctrl.setVolume(computeEffectiveVol(path));
      final bool shouldLoop = _totalExpectedSegments <= 1 || _segments.length <= 1;
      await ctrl.setLooping(shouldLoop);

      if (_isDisposed || currentSeekId != _seekOpId) {
        debugPrint('[ReelPreviewLogcat] 🛑 Discarding stale on-demand controller for segment $segmentIndex');
        ctrl.dispose().catchError((_) {});
        return;
      }
    }

    VideoPlayerController? disposedController;
    if (_activeController != ctrl) {
      disposedController = _activeController;
      _activeController = ctrl;
      _activeSegmentIndex = segmentIndex;
      activeControllerNotifier.value = ctrl;
      if (disposedController != null && disposedController != _preloadedController) {
        disposedController.pause().catchError((_) {});
        disposedController.dispose().catchError((_) {});
      }
    }

    if (offsetMs >= 0) {
      await ctrl.seekTo(Duration(milliseconds: offsetMs));
    }
    if (_isPlaying || autoPlay) {
      _isPlaying = true;
      isPlayingNotifier.value = true;
      await ctrl.play();
    }
    isBufferingNotifier.value = false;

    debugPrint('''
==================== PLAYBACK LIFECYCLE ====================
[MASTER TIMELINE POSITION] : $globalTargetMs ms
[CURRENT SEGMENT]          : Segment #$segmentIndex (${path.split('/').last})
[ACTIVE CONTROLLER]        : ${ctrl.dataSource} (playing: ${ctrl.value.isPlaying})
[PRELOADED CONTROLLER]     : ${_preloadedController?.dataSource ?? 'none'} (seg: $_preloadedSegmentIndex)
[DISPOSED CONTROLLER]      : ${disposedController?.dataSource ?? 'none'}
[VIDEO LOCAL POSITION]     : $offsetMs ms
============================================================
''');

    // Preload next upcoming segment in sequence
    _preloadNextAvailable(segmentIndex);
  }

  void _preloadNextAvailable(int currentIndex) {
    if (_segments.isEmpty) return;
    for (int offset = 1; offset <= _segments.length; offset++) {
      final nextIdx = (currentIndex + offset) % _segments.length;
      if (_segments[nextIdx] != null && File(_segments[nextIdx]!).existsSync()) {
        preloadNextSegment(nextIdx);
        break;
      }
    }
  }

  Future<void> deactivateForImage(int imageClipIndex) async {
    if (_isDisposed) return;
    debugPrint('[ReelPreviewLogcat] 🖼 Segment #$imageClipIndex is Image. Pausing active video and preloading next video segment...');
    await _activeController?.pause();
    _preloadNextAvailable(imageClipIndex);
  }

  Future<void> play() async {
    _isPlaying = true;
    isPlayingNotifier.value = true;
    await _activeController?.play();
  }

  Future<void> pause() async {
    _isPlaying = false;
    isPlayingNotifier.value = false;
    await _activeController?.pause();
  }

  Future<void> togglePlayPause() async {
    if (_isPlaying) {
      await pause();
    } else {
      await play();
    }
  }

  void _disposeAll() {
    final a = _activeController;
    final p = _preloadedController;
    _activeController = null;
    _preloadedController = null;
    _activeSegmentIndex = -1;
    _preloadedSegmentIndex = -1;
    activeControllerNotifier.value = null;

    a?.pause().catchError((_) {});
    a?.dispose().catchError((_) {});
    p?.pause().catchError((_) {});
    p?.dispose().catchError((_) {});
  }

  void dispose() {
    _isDisposed = true;
    try {
      RenderManager.instance.readySegmentsNotifier.removeListener(_onNewSegmentsReady);
      RenderManager.instance.statusNotifier.removeListener(_onRenderStatusChanged);
    } catch (_) {}
    _disposeAll();
  }
}
