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
  List<int> _segmentTrimStartsMs = [];
  int _activeSegmentIndex = -1;
  int _totalExpectedSegments = 1;
  String? _masterVideoPath;
  bool _hasBackgroundAudio = false;
  bool _isPlaying = true;
  bool _isDisposed = false;

  bool _isMuted = false;
  double _videoVolume = 1.0;
  bool _isMasterActive = false;

  VoidCallback? onLoop;

  VideoPlayerController? get activeController => _activeController;
  VideoPlayerController? get preloadedController => _preloadedController;
  int get preloadedSegmentIndex => _preloadedSegmentIndex;
  int get activeSegmentIndex => _activeSegmentIndex;
  int get totalSegments => _segments.length;
  bool get isPlaying => _isPlaying;
  String? get masterVideoPath => _masterVideoPath;
  bool get isMasterActive => _isMasterActive && _activeController != null && _activeController!.value.isInitialized;

  double computeEffectiveVol(String filePath) {
    if (_isMuted) return 0.0;
    if (_hasBackgroundAudio && (filePath.contains('master') || filePath.contains('final_output') || filePath.contains('final_') || filePath.contains('composited') || filePath.contains('code_cache'))) {
      return 0.0;
    }
    return _videoVolume;
  }

  String? getSegmentPath(int index) {
    if (index >= 0 && index < _segments.length) {
      return _segments[index];
    }
    return null;
  }

  bool _isImagePath(String path) {
    final lower = path.toLowerCase();
    return lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.png') ||
        lower.endsWith('.webp') ||
        lower.endsWith('.bmp') ||
        lower.endsWith('.heic');
  }

  Future<void> preloadSegment(int index, {int? trimStartMs}) => preloadNextSegment(index, trimStartMs: trimStartMs);

  Future<void> preloadNextSegment(int nextIndex, {int? trimStartMs}) async {
    if (_isDisposed || nextIndex < 0 || nextIndex >= _segments.length) return;
    final int effectiveTrimStart = trimStartMs ??
        (nextIndex < _segmentTrimStartsMs.length ? _segmentTrimStartsMs[nextIndex] : 0);

    final path = _segments[nextIndex];
    if (path == null || !File(path).existsSync() || _isImagePath(path)) return;

    // Do not open a second hardware decoder if the upcoming segment uses the exact same video file as the active segment
    if (_activeSegmentIndex >= 0 &&
        _activeSegmentIndex < _segments.length &&
        _segments[_activeSegmentIndex] == path &&
        _activeController != null &&
        _activeController!.value.isInitialized) {
      if (!_activeController!.value.isPlaying &&
          (_activeController!.value.position.inMilliseconds - effectiveTrimStart).abs() > 50) {
        _activeController!.seekTo(Duration(milliseconds: effectiveTrimStart)).catchError((_) {});
      }
      return;
    }

    if (_preloadedSegmentIndex == nextIndex && _preloadedController != null && _preloadedController!.value.isInitialized) {
      if (effectiveTrimStart > 0 && (_preloadedController!.value.position.inMilliseconds - effectiveTrimStart).abs() > 50) {
        _preloadedController!.seekTo(Duration(milliseconds: effectiveTrimStart)).catchError((_) {});
      }
      return;
    }

    final int currentOp = ++_preloadOpId;
    final int currentActive = _activeSegmentIndex;

    try {
      debugPrint('[ReelPreviewLogcat] ⚡ Preloading next segment $nextIndex (trimStartMs: $effectiveTrimStart): $path');
      final ctrl = VideoPlayerController.file(
        File(path),
        videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
      );
      await ctrl.initialize();
      await ctrl.setVolume(computeEffectiveVol(path));
      await ctrl.setLooping(false);
      if (effectiveTrimStart > 0) {
        await ctrl.seekTo(Duration(milliseconds: effectiveTrimStart));
      }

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
      debugPrint('[ReelPreviewLogcat] ✅ Preload ready for segment $nextIndex at $effectiveTrimStart ms');
    } catch (e) {
      debugPrint('[ReelPreviewLogcat] Preload failed for segment $nextIndex: $e');
    }
  }

  /// Initialize playback with existing ready segments or first segment
  Future<void> initialize({
    required List<String?> initialSegments,
    List<int>? segmentTrimStartsMs,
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
    _segmentTrimStartsMs = List<int>.filled(totalExpectedSegments, 0);
    for (int i = 0; i < initialSegments.length && i < totalExpectedSegments; i++) {
      _segments[i] = initialSegments[i];
    }
    if (segmentTrimStartsMs != null) {
      for (int i = 0; i < segmentTrimStartsMs.length && i < totalExpectedSegments; i++) {
        _segmentTrimStartsMs[i] = segmentTrimStartsMs[i];
      }
    }

    debugPrint('[ReelPreviewLogcat] Initializing SegmentPlaybackManager with ${_segments.where((s) => s != null).length}/$_totalExpectedSegments segments (hasBackgroundAudio: $hasBackgroundAudio, isMuted: $isMuted, videoVolume: $videoVolume)');

    RenderManager.instance.readySegmentsNotifier.addListener(_onNewSegmentsReady);
    RenderManager.instance.statusNotifier.addListener(_onRenderStatusChanged);

    if (masterPath != null && File(masterPath).existsSync()) {
      _masterVideoPath = masterPath;
      await switchToMasterVideo(masterPath);
      return;
    }

    // Preload next upcoming segment
    _preloadNextAvailable(-1);
  }

  void _onNewSegmentsReady() {
    if (_isDisposed || _isMasterActive) return;
    final readyList = RenderManager.instance.readySegmentsNotifier.value;
    while (_segments.length < readyList.length) {
      _segments.add(null);
      _segmentTrimStartsMs.add(0);
    }
    for (int i = 0; i < readyList.length && i < _segments.length; i++) {
      // Only populate _segments[i] if it had no raw source path yet
      if (_segments[i] == null && readyList[i] != null && File(readyList[i]!).existsSync()) {
        _segments[i] = readyList[i];
        _segmentTrimStartsMs[i] = 0;
        if (_preloadedSegmentIndex == i) {
          _preloadedController?.dispose().catchError((_) {});
          _preloadedController = null;
          _preloadedSegmentIndex = -1;
          preloadNextSegment(i);
        }
      }
    }
  }

  void _onRenderStatusChanged() {
    if (_isDisposed) return;
    final status = RenderManager.instance.statusNotifier.value;
    if (status.isReady && status.finalPreparedPath != null && File(status.finalPreparedPath!).existsSync()) {
      _masterVideoPath = status.finalPreparedPath;
      debugPrint('[ReelPreviewLogcat] ✅ Master full video rendered in background (keeping per-segment preview active for 1:1 Flutter transitions): $_masterVideoPath');
    }
  }

  Future<void> switchToMasterVideo(String masterPath, {int? seekToMs}) async {
    if (_isDisposed || !File(masterPath).existsSync()) return;
    try {
      debugPrint('[ReelPreviewLogcat] 🎬 Switching to Master Video with transitions: $masterPath');
      final ctrl = VideoPlayerController.file(
        File(masterPath),
        videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
      );
      await ctrl.initialize();
      await ctrl.setVolume(computeEffectiveVol(masterPath));
      await ctrl.setLooping(true);

      final currentPos = seekToMs ?? _activeController?.value.position.inMilliseconds ?? 0;
      if (currentPos > 0) {
        await ctrl.seekTo(Duration(milliseconds: currentPos));
      }

      final oldActive = _activeController;
      final oldPreloaded = _preloadedController;

      _activeController = ctrl;
      _isMasterActive = true;
      _masterVideoPath = masterPath;
      activeControllerNotifier.value = ctrl;

      if (_isPlaying) {
        await ctrl.play();
      }

      if (oldActive != null && oldActive != ctrl) {
        oldActive.pause().catchError((_) {});
        oldActive.dispose().catchError((_) {});
      }
      if (oldPreloaded != null && oldPreloaded != ctrl) {
        oldPreloaded.pause().catchError((_) {});
        oldPreloaded.dispose().catchError((_) {});
      }
      _preloadedController = null;
      _preloadedSegmentIndex = -1;
      debugPrint('[ReelPreviewLogcat] ✅ Master Video now active and playing seamlessly with transitions!');
    } catch (e) {
      debugPrint('[ReelPreviewLogcat] ❌ Failed to switch to master video: $e');
    }
  }

  Future<void> seekToSegmentAndOffset(int segmentIndex, int offsetMs, {int globalTargetMs = 0, bool autoPlay = true, bool isManualSeek = false}) async {
    if (_isDisposed) return;
    if (_isMasterActive && _activeController != null && _activeController!.value.isInitialized) {
      if (globalTargetMs >= 0) {
        await _activeController!.seekTo(Duration(milliseconds: globalTargetMs));
      }
      if (_isPlaying || autoPlay) {
        _isPlaying = true;
        isPlayingNotifier.value = true;
        await _activeController!.play();
      }
      return;
    }
    final int currentSeekId = ++_seekOpId;

    final path = _segments.isNotEmpty && segmentIndex >= 0 && segmentIndex < _segments.length ? _segments[segmentIndex] : null;
    if (path == null || !File(path).existsSync() || _isImagePath(path)) {
      debugPrint('[ReelPreviewLogcat] ❌ Segment $segmentIndex has no valid video file path');
      return;
    }

    VideoPlayerController? ctrl;
    final bool isSameSourceAsActive = _activeController != null &&
        _activeController!.value.isInitialized &&
        _activeSegmentIndex >= 0 &&
        _activeSegmentIndex < _segments.length &&
        _segments[_activeSegmentIndex] == path;

    if (isSameSourceAsActive) {
      ctrl = _activeController!;
      _activeSegmentIndex = segmentIndex;
      if (_preloadedSegmentIndex == segmentIndex && _preloadedController != null) {
        final stalePreload = _preloadedController;
        _preloadedController = null;
        _preloadedSegmentIndex = -1;
        if (stalePreload != null && stalePreload != ctrl) {
          stalePreload.dispose().catchError((_) {});
        }
      }
    } else if (_preloadedSegmentIndex == segmentIndex && _preloadedController != null && _preloadedController!.value.isInitialized) {
      debugPrint('[ReelPreviewLogcat] ⚡ 0ms Hot-Swap from Preloaded Controller for segment $segmentIndex');
      ctrl = _preloadedController!;
      _preloadedController = null;
      _preloadedSegmentIndex = -1;
    } else {
      debugPrint('[ReelPreviewLogcat] Initializing on-demand controller for segment $segmentIndex: $path');
      ctrl = VideoPlayerController.file(
        File(path),
        videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
      );
      await ctrl.initialize();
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
      final curMs = ctrl.value.position.inMilliseconds;
      final int seekToleranceMs = isManualSeek ? 50 : 450;
      if ((curMs - offsetMs).abs() > seekToleranceMs) {
        await ctrl.seekTo(Duration(milliseconds: offsetMs));
      }
    }
    if (_isPlaying || autoPlay) {
      _isPlaying = true;
      isPlayingNotifier.value = true;
      if (!ctrl.value.isPlaying) {
        await ctrl.play();
      }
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
    final String? activePath = currentIndex >= 0 && currentIndex < _segments.length ? _segments[currentIndex] : null;
    for (int offset = 1; offset <= _segments.length; offset++) {
      final nextIdx = (currentIndex + offset) % _segments.length;
      final nextPath = _segments[nextIdx];
      if (nextPath != null && File(nextPath).existsSync() && !_isImagePath(nextPath)) {
        if (activePath != null && nextPath == activePath) {
          // Next segment uses the exact same video file; no need to allocate a second decoder
          break;
        }
        final int tStart = nextIdx < _segmentTrimStartsMs.length ? _segmentTrimStartsMs[nextIdx] : 0;
        preloadNextSegment(nextIdx, trimStartMs: tStart);
        break;
      }
    }
  }

  Future<void> deactivateForImage(int imageClipIndex) async {
    if (_isDisposed || _isMasterActive) return;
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
    _isMasterActive = false;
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
