import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../audio_cache_manager.dart';
import 'render_cache.dart';
import 'render_job.dart';
import 'render_queue.dart';
import '../edit_reel/models/edit_reel_models.dart';

/// Represents a lightweight snapshot of a Video/Image clip for deterministic hashing & rendering
class VideoClipSnapshot {
  final String id;
  final String mediaPath;
  final Duration trimStart;
  final Duration trimEnd;
  final Duration sourceDuration;
  final double speed;
  final double volume;
  final bool isFitMode;
  final bool isVideo;
  final double scale;
  final double rotation;
  final Offset offset;
  final String? filterName;
  final int? transitionType;
  final double? transitionDuration;

  VideoClipSnapshot({
    required this.id,
    required this.mediaPath,
    required this.trimStart,
    required this.trimEnd,
    required this.sourceDuration,
    this.speed = 1.0,
    this.volume = 1.0,
    this.isFitMode = true,
    this.isVideo = true,
    this.scale = 1.0,
    this.rotation = 0.0,
    this.offset = Offset.zero,
    this.filterName,
    this.transitionType,
    this.transitionDuration,
  });

  Duration get timelineDuration => Duration(milliseconds: ((trimEnd - trimStart).inMilliseconds / (speed > 0 ? speed : 1.0)).round());
}

/// Represents a lightweight snapshot of an Audio track for deterministic hashing & rendering
class AudioClipSnapshot {
  final String id;
  final String path;
  final Duration startTime;
  final Duration duration;
  final Duration trimStart;
  final double volume;
  final bool isVoiceover;

  AudioClipSnapshot({
    required this.id,
    required this.path,
    required this.startTime,
    required this.duration,
    required this.trimStart,
    this.volume = 1.0,
    this.isVoiceover = false,
  });
}

/// Represents a snapshot of a Text overlay
class TextClipSnapshot {
  final String id;
  final String text;
  final Duration startTime;
  final Duration duration;
  final int colorValue;
  final double fontSize;
  final Offset position;
  final double rotation;
  final double scale;
  final bool hasBackground;
  final String fontFamily;
  final int alignment;
  final String animation;
  final String effect;
  final List<dynamic>? styledRanges;

  TextClipSnapshot({
    required this.id,
    required this.text,
    required this.startTime,
    required this.duration,
    required this.colorValue,
    this.fontSize = 28.0,
    required this.position,
    this.rotation = 0.0,
    this.scale = 1.0,
    this.hasBackground = false,
    this.fontFamily = 'Roboto',
    this.alignment = 2,
    this.animation = 'None',
    this.effect = 'None',
    this.styledRanges,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'text': text,
    'startTimeMs': startTime.inMilliseconds,
    'durationMs': duration.inMilliseconds,
    'color': colorValue,
    'fontSize': fontSize,
    'dx': position.dx,
    'dy': position.dy,
    'rotation': rotation,
    'scale': scale,
    'hasBackground': hasBackground,
    'fontFamily': fontFamily,
    'alignment': alignment,
    'animation': animation,
    'effect': effect,
    'styledRanges': styledRanges,
  };
}

/// Represents a snapshot of a Sticker overlay
class StickerSnapshot {
  final String emoji;
  final Offset position;
  final double scale;
  final double rotation;

  StickerSnapshot({
    required this.emoji,
    required this.position,
    this.scale = 1.0,
    this.rotation = 0.0,
  });

  Map<String, dynamic> toJson() => {
    'emoji': emoji,
    'dx': position.dx,
    'dy': position.dy,
    'scale': scale,
    'rotation': rotation,
  };
}

/// Snapshot of the complete editor project at a specific version
class EditorProjectSnapshot {
  final String projectId;
  final int version;
  final List<VideoClipSnapshot> videoClips;
  final List<AudioClipSnapshot> audioClips;
  final List<TextClipSnapshot> textClips;
  final List<StickerSnapshot> stickers;
  final bool isMuted;
  final String? globalFilter;
  final double globalScale;
  final double globalRotation;
  final Offset globalOffset;

  EditorProjectSnapshot({
    required this.projectId,
    required this.version,
    required this.videoClips,
    this.audioClips = const [],
    this.textClips = const [],
    this.stickers = const [],
    this.isMuted = false,
    this.globalFilter,
    this.globalScale = 1.0,
    this.globalRotation = 0.0,
    this.globalOffset = Offset.zero,
  });
}

/// Current status of the background render pipeline
class RenderStatus {
  final double overallProgress;
  final String currentStage;
  final bool isProcessing;
  final bool isReady;
  final String? finalPreparedPath;
  final String? error;

  const RenderStatus({
    this.overallProgress = 0.0,
    this.currentStage = 'Idle',
    this.isProcessing = false,
    this.isReady = false,
    this.finalPreparedPath,
    this.error,
  });

  RenderStatus copyWith({
    double? overallProgress,
    String? currentStage,
    bool? isProcessing,
    bool? isReady,
    String? finalPreparedPath,
    String? error,
  }) {
    return RenderStatus(
      overallProgress: overallProgress ?? this.overallProgress,
      currentStage: currentStage ?? this.currentStage,
      isProcessing: isProcessing ?? this.isProcessing,
      isReady: isReady ?? this.isReady,
      finalPreparedPath: finalPreparedPath ?? this.finalPreparedPath,
      error: error,
    );
  }
}

/// Central RenderManager responsible for background video processing and caching
class RenderManager {
  static final RenderManager instance = RenderManager._internal();
  RenderManager._internal() {
    _initQueue();
  }

  late final RenderQueue _queue;
  final RenderCache _cache = RenderCache.instance;

  EditorProjectSnapshot? _activeProject;
  int _currentVersion = 0;
  Timer? _debounceTimer;
  Completer<String?>? _finalRenderCompleter;

  // Rasterization hooks supplied by EditReelScreen for text/emoji PNG generation
  Future<File> Function(TextClipSnapshot clip, double width, double height)? rasterizeTextHook;
  Future<File> Function(StickerSnapshot sticker, int index, double width, double height)? rasterizeEmojiHook;

  final ValueNotifier<RenderStatus> statusNotifier = ValueNotifier(const RenderStatus());
  final ValueNotifier<List<String?>> readySegmentsNotifier = ValueNotifier<List<String?>>([]);
  final ValueNotifier<int> totalExpectedSegmentsNotifier = ValueNotifier<int>(0);
  final List<String?> _readySegmentsList = [];

  bool _finalIncludesMixedAudio = false;

  RenderStatus get status => statusNotifier.value;
  bool get isFinalReady => status.isReady && _cache.isValidCachedFile(status.finalPreparedPath);
  bool get finalIncludesMixedAudio => isFinalReady && _finalIncludesMixedAudio;
  String? get preparedFinalPath => isFinalReady ? status.finalPreparedPath : null;
  List<String?> get readySegments => readySegmentsNotifier.value;
  int get totalExpectedSegments => totalExpectedSegmentsNotifier.value;

  void _initQueue() {
    _queue = RenderQueue(
      onJobStarted: (job) {
        statusNotifier.value = statusNotifier.value.copyWith(
          isProcessing: true,
          currentStage: _stageNameForJob(job.type),
        );
      },
      onJobCompleted: (job) {
        _updateProgress();
      },
      onJobFailed: (job, err) {
        debugPrint('LOGCAT_DEBUG_FOR_EDIT: [RenderManager] Job ${job.jobId} failed: $err');
      },
    );
  }

  String _stageNameForJob(RenderJobType type) {
    switch (type) {
      case RenderJobType.clipSegment:
        return 'Preparing Clips';
      case RenderJobType.concatVideo:
        return 'Joining Timeline';
      case RenderJobType.overlay:
        return 'Applying Overlays';
      case RenderJobType.audioMix:
        return 'Mixing Audio';
      case RenderJobType.finalize:
        return 'Finalizing';
    }
  }

  /// Initialize / reset project in the manager
  void initialize(EditorProjectSnapshot project) {
    _currentVersion = 1;
    _activeProject = project;
    _cache.init();
    notifyProjectChanged(project, immediate: true);
  }

  /// Notify the manager that something in the project has changed.
  /// Debounced by default (350ms) to avoid queue thrashing during active gestures.
  void notifyProjectChanged(EditorProjectSnapshot project, {bool immediate = false}) {
    _debounceTimer?.cancel();
    _currentVersion++;
    _activeProject = project;

    // Reset ready state if project changed
    _finalIncludesMixedAudio = false;
    statusNotifier.value = RenderStatus(
      isReady: false,
      overallProgress: 0.0,
      currentStage: 'Pending Changes',
      finalPreparedPath: null,
      isProcessing: true,
    );

    if (immediate) {
      _startBackgroundPipeline();
    } else {
      _debounceTimer = Timer(const Duration(milliseconds: 350), () {
        _startBackgroundPipeline();
      });
    }
  }

  /// Starts the multi-stage background rendering pipeline
  Future<void> _startBackgroundPipeline() async {
    final project = _activeProject;
    if (project == null || project.videoClips.isEmpty) return;

    final version = _currentVersion;
    debugPrint('LOGCAT_DEBUG_FOR_EDIT: [RenderManager] Starting background pipeline for Project: ${project.projectId} (Ver: $version)');

    // Cancel obsolete jobs from older versions
    _queue.cancelObsoleteJobs(project.projectId, version);

    _readySegmentsList.clear();
    readySegmentsNotifier.value = [];
    totalExpectedSegmentsNotifier.value = project.videoClips.length;

    statusNotifier.value = statusNotifier.value.copyWith(
      isProcessing: true,
      currentStage: 'Validating Cache',
      overallProgress: 0.05,
    );

    try {
      // --- STAGE 1: Individual Clip Segments (Processed Concurrently in Parallel) ---
      final List<String> clipHashes = [];
      final List<String> segmentPaths = [];
      final List<String> transitionInfo = [];
      final List<Future<String?>> segmentFutures = [];

      for (int i = 0; i < project.videoClips.length; i++) {
        final clip = project.videoClips[i];
        final double clipRot = clip.rotation != 0.0 ? clip.rotation : (i == 0 ? project.globalRotation : 0.0);
        final double clipSc = clip.scale != 1.0 ? clip.scale : (i == 0 ? project.globalScale : 1.0);
        final Offset clipOff = clip.offset != Offset.zero ? clip.offset : (i == 0 ? project.globalOffset : Offset.zero);

        final clipHash = _cache.getClipHash(
          sourcePath: clip.mediaPath,
          trimStart: clip.trimStart,
          trimEnd: clip.trimEnd,
          sourceDuration: clip.sourceDuration,
          speed: clip.speed,
          volume: clip.volume,
          isFitMode: clip.isFitMode,
          isVideo: clip.isVideo,
          scale: clipSc,
          rotation: clipRot,
          offsetX: clipOff.dx,
          offsetY: clipOff.dy,
          filterName: clip.filterName ?? project.globalFilter,
        );
        clipHashes.add(clipHash);
        transitionInfo.add('v3_${clip.transitionType ?? 0}_${clip.transitionDuration ?? 0.0}');

        final int clipIndex = i;
        segmentFutures.add(() async {
          final cachedSegment = await _cache.getCachedClipSegment(clipHash);
          if (cachedSegment != null) {
            _emitReadySegment(cachedSegment, clipIndex);
            return cachedSegment;
          }
          final outputPath = await _cache.getClipCachePath(clipHash);
          final job = RenderJob(
            jobId: 'clip_${clip.id}_$clipHash',
            projectId: project.projectId,
            projectVersion: version,
            type: RenderJobType.clipSegment,
            cacheKey: clipHash,
            outputPath: outputPath,
            priority: 10,
          );
          final success = await _queue.enqueue(job, (j) => _executeClipSegmentJob(clip, j, clipRot, clipSc, clipOff, project.globalFilter));
          if (!success || version != _currentVersion) {
            return null;
          }
          _emitReadySegment(outputPath, clipIndex);
          return outputPath;
        }());
      }

      final resolvedSegments = await Future.wait(segmentFutures);
      if (version != _currentVersion || resolvedSegments.any((s) => s == null)) {
        debugPrint('LOGCAT_DEBUG_FOR_EDIT: [RenderManager] Segments aborted or obsolete (Ver: $version vs $_currentVersion)');
        return;
      }
      segmentPaths.addAll(resolvedSegments.cast<String>());

      // --- STAGE 2: Concat Video ---
      final concatHash = _cache.getConcatHash(clipHashes: clipHashes, transitionInfo: transitionInfo);
      String concatVideoPath;
      final cachedConcat = await _cache.getCachedConcatVideo(concatHash);

      if (cachedConcat != null) {
        concatVideoPath = cachedConcat;
      } else {
        final concatOutputPath = await _cache.getConcatCachePath(concatHash);
        final concatJob = RenderJob(
          jobId: 'concat_$concatHash',
          projectId: project.projectId,
          projectVersion: version,
          type: RenderJobType.concatVideo,
          cacheKey: concatHash,
          outputPath: concatOutputPath,
          priority: 8,
        );

        final success = await _queue.enqueue(concatJob, (j) => _executeConcatJob(project.videoClips, segmentPaths, j));
        if (!success || version != _currentVersion) return;
        concatVideoPath = concatOutputPath;
      }

      if (version != _currentVersion) return;

      // --- STAGE 3: Text & Sticker Overlays ---
      String overlayVideoPath = concatVideoPath;
      final bool hasOverlays = project.textClips.isNotEmpty || project.stickers.isNotEmpty;

      if (hasOverlays) {
        final overlayHash = _cache.getOverlayHash(
          baseVideoHash: concatHash,
          textOverlays: project.textClips.map((t) => t.toJson()).toList(),
          stickerOverlays: project.stickers.map((s) => s.toJson()).toList(),
        );

        final cachedOverlay = await _cache.getCachedOverlayVideo(overlayHash);
        if (cachedOverlay != null) {
          overlayVideoPath = cachedOverlay;
        } else {
          final overlayOutputPath = await _cache.getOverlayCachePath(overlayHash);
          final overlayJob = RenderJob(
            jobId: 'overlay_$overlayHash',
            projectId: project.projectId,
            projectVersion: version,
            type: RenderJobType.overlay,
            cacheKey: overlayHash,
            outputPath: overlayOutputPath,
            priority: 6,
          );

          final success = await _queue.enqueue(overlayJob, (j) => _executeOverlayJob(concatVideoPath, project.textClips, project.stickers, j));
          if (!success || version != _currentVersion) return;
          overlayVideoPath = overlayOutputPath;
        }
      }

      if (version != _currentVersion) return;

      // --- STAGE 4: Audio Mixing ---
      String finalAudioVideoPath = overlayVideoPath;
      final bool hasAudio = project.audioClips.isNotEmpty;

      final audioMixHash = _cache.getAudioMixHash(
        baseVideoHash: concatHash,
        audioTracks: project.audioClips.map((a) => {
          'path': a.path,
          'startTimeMs': a.startTime.inMilliseconds,
          'durationMs': a.duration.inMilliseconds,
          'trimStartMs': a.trimStart.inMilliseconds,
          'volume': a.volume,
          'isVoiceover': a.isVoiceover,
        }).toList(),
        isMuted: project.isMuted,
      );

      if (hasAudio || project.isMuted) {
        final cachedAudio = await _cache.getCachedAudioMixVideo(audioMixHash);
        if (cachedAudio != null) {
          finalAudioVideoPath = cachedAudio;
        } else {
          final audioOutputPath = await _cache.getAudioMixCachePath(audioMixHash);
          final audioJob = RenderJob(
            jobId: 'audio_$audioMixHash',
            projectId: project.projectId,
            projectVersion: version,
            type: RenderJobType.audioMix,
            cacheKey: audioMixHash,
            outputPath: audioOutputPath,
            priority: 4,
          );

          final success = await _queue.enqueue(audioJob, (j) => _executeAudioMixJob(overlayVideoPath, project.videoClips, project.audioClips, project.isMuted, j));
          if (!success || version != _currentVersion) return;
          finalAudioVideoPath = audioOutputPath;
        }
      }

      if (version != _currentVersion) return;

      // --- STAGE 5: Final Output Ready ---
      final projectHash = _cache.getProjectHash(
        concatHash: concatHash,
        overlayHash: hasOverlays ? overlayVideoPath : 'none',
        audioMixHash: audioMixHash,
      );

      final finalPath = await _cache.getFinalCachePath(projectHash);
      if (finalAudioVideoPath != finalPath) {
        await File(finalAudioVideoPath).copy(finalPath);
      }

      _finalIncludesMixedAudio = hasAudio;
      statusNotifier.value = statusNotifier.value.copyWith(
        isProcessing: false,
        isReady: true,
        overallProgress: 1.0,
        currentStage: 'Ready',
        finalPreparedPath: finalPath,
      );

      debugPrint('LOGCAT_DEBUG_FOR_EDIT: [RenderManager] ✅ Final video ready at: $finalPath (mixedAudio=$_finalIncludesMixedAudio)');

      if (_finalRenderCompleter != null && !_finalRenderCompleter!.isCompleted) {
        _finalRenderCompleter!.complete(finalPath);
        _finalRenderCompleter = null;
      }
    } catch (e, s) {
      debugPrint('LOGCAT_DEBUG_FOR_EDIT: [RenderManager] Pipeline Error: $e\n$s');
      _finalIncludesMixedAudio = false;
      statusNotifier.value = statusNotifier.value.copyWith(
        isProcessing: false,
        isReady: false,
        error: e.toString(),
        currentStage: 'Failed',
      );
      if (_finalRenderCompleter != null && !_finalRenderCompleter!.isCompleted) {
        _finalRenderCompleter!.complete(null);
        _finalRenderCompleter = null;
      }
    }
  }

  void _updateProgress() {
    // Dynamically calculate progress
    if (statusNotifier.value.isReady) {
      statusNotifier.value = statusNotifier.value.copyWith(overallProgress: 1.0);
    }
  }

  // --- JOB EXECUTORS (Real FFmpeg Execution) ---

  Future<bool> _executeClipSegmentJob(
    VideoClipSnapshot clip,
    RenderJob job,
    double clipRot,
    double clipSc,
    Offset clipOff,
    String? globalFilter,
  ) async {
    final inputPath = clip.mediaPath;
    final outputPath = job.outputPath;
    final isImageClip = !clip.isVideo ||
        inputPath.toLowerCase().endsWith('.jpg') ||
        inputPath.toLowerCase().endsWith('.jpeg') ||
        inputPath.toLowerCase().endsWith('.png') ||
        inputPath.toLowerCase().endsWith('.webp');

    final double startSec = clip.trimStart.inMilliseconds / 1000.0;
    final double durationSec = (clip.timelineDuration.inMilliseconds / 1000.0) / (clip.speed > 0 ? clip.speed : 1.0);

    final double ptsMultiplier = 1.0 / (clip.speed > 0 ? clip.speed : 1.0);
    final double atempo = clip.speed > 0 ? clip.speed : 1.0;

    String videoFilter = '';
    if (!isImageClip && ptsMultiplier != 1.0) {
      videoFilter = 'setpts=${ptsMultiplier.toStringAsFixed(4)}*PTS,';
    }

    final double exportDx = clipOff.dx * 2.0;
    final double exportDy = clipOff.dy * 2.0;
    final double targetSc = clipSc > 0.1 ? clipSc : 1.0;
    final String baseScaleFilter = clip.isFitMode
        ? 'scale=720:1280:force_original_aspect_ratio=decrease,scale=w=trunc(iw/2)*2:h=trunc(ih/2)*2'
        : 'scale=720:1280:force_original_aspect_ratio=increase,crop=720:1280';

    if (clipRot.abs() > 0.001 || (targetSc - 1.0).abs() > 0.01 || clipOff != Offset.zero) {
      videoFilter += baseScaleFilter;
      if ((targetSc - 1.0).abs() > 0.01) {
        videoFilter += ',scale=w=trunc(iw*${targetSc.toStringAsFixed(3)}/2)*2:h=trunc(ih*${targetSc.toStringAsFixed(3)}/2)*2';
      }
      if (clipRot.abs() > 0.001) {
        videoFilter += ',rotate=${clipRot.toStringAsFixed(4)}:c=black:ow=trunc(rotw(${clipRot.toStringAsFixed(4)})/2)*2:oh=trunc(roth(${clipRot.toStringAsFixed(4)})/2)*2';
      }
      final int dxInt = exportDx.round();
      final int dyInt = exportDy.round();
      final int padMarginX = dxInt.abs() * 2 + 4;
      final int padMarginY = dyInt.abs() * 2 + 4;
      videoFilter += ',pad=w=trunc((max(720\\,iw)+$padMarginX)/2)*2:h=trunc((max(1280\\,ih)+$padMarginY)/2)*2:x=trunc((ow-iw)/4)*2:y=trunc((oh-ih)/4)*2:color=black';
      videoFilter += ',crop=720:1280:max(0\\,min(iw-720\\,trunc(((iw-720)/2-($dxInt))/2)*2)):max(0\\,min(ih-1280\\,trunc(((ih-1280)/2-($dyInt))/2)*2)),setsar=1,fps=30,settb=AVTB,format=yuv420p';
    } else if (!clip.isFitMode) {
      videoFilter += 'scale=720:1280:force_original_aspect_ratio=increase,crop=720:1280,setsar=1,fps=30,settb=AVTB,format=yuv420p';
    } else {
      videoFilter += 'scale=720:1280:force_original_aspect_ratio=decrease,pad=720:1280:(720-iw)/2:(1280-ih)/2:color=black,setsar=1,fps=30,settb=AVTB,format=yuv420p';
    }

    // Color filter
    final filterName = clip.filterName ?? globalFilter;
    if (filterName != null && filterName != 'Normal' && filterName != 'No effect') {
      final n = filterName.toLowerCase();
      if (n.contains('grayscale') || n.contains('gray') || n.contains('black') || n.contains('mono') || n.contains('bw')) {
        videoFilter += ',hue=s=0';
      } else if (n.contains('sepia')) {
        videoFilter += ',colorchannelmixer=.393:.769:.189:0:.349:.686:.168:0:.272:.534:.131';
      } else if (n.contains('warm') || n.contains('dazzling') || n.contains('gold')) {
        videoFilter += ',eq=saturation=1.3:gamma_r=1.1';
      } else if (n.contains('cool') || n.contains('aqua')) {
        videoFilter += ',eq=saturation=1.2:gamma_b=1.2';
      } else if (n.contains('vintage')) {
        videoFilter += ',eq=saturation=0.8:contrast=1.1';
      }
    }

    String audioFilter = 'volume=${clip.volume},aresample=async=1';
    if (atempo != 1.0) {
      if (atempo >= 0.5 && atempo <= 2.0) {
        audioFilter += ',atempo=$atempo';
      } else if (atempo < 0.5) {
        audioFilter += ',atempo=0.5';
      } else {
        audioFilter += ',atempo=2.0';
      }
    }

    final String tempOutputPath = '$outputPath.tmp.mp4';
    final String cmd;
    if (isImageClip) {
      cmd = '-loop 1 -framerate 30 -t $durationSec -i "$inputPath" -f lavfi -t $durationSec -i anullsrc=r=44100:cl=stereo -map 0:v -map 1:a -vf "$videoFilter" -c:v libx264 -c:a aac -b:a 128k -ar 44100 -ac 2 -pix_fmt yuv420p -avoid_negative_ts make_zero -movflags +faststart -shortest -threads 0 -preset ultrafast -tune fastdecode -crf 26 -maxrate 3500k -bufsize 7000k -y "$tempOutputPath"';
    } else {
      cmd = '-ss $startSec -accurate_seek -i "$inputPath" -t $durationSec -vf "$videoFilter" -af "$audioFilter" -c:v libx264 -c:a aac -b:a 128k -ar 44100 -ac 2 -pix_fmt yuv420p -avoid_negative_ts make_zero -movflags +faststart -threads 0 -preset ultrafast -tune fastdecode -crf 26 -maxrate 3500k -bufsize 7000k -y "$tempOutputPath"';
    }

    final session = await FFmpegKit.execute(cmd);
    job.sessionId = session.getSessionId();
    final returnCode = await session.getReturnCode();
    if (!job.isCancelled && ReturnCode.isSuccess(returnCode) && File(tempOutputPath).existsSync() && File(tempOutputPath).lengthSync() > 1000) {
      try {
        if (File(outputPath).existsSync()) File(outputPath).deleteSync();
        await File(tempOutputPath).rename(outputPath);
        return true;
      } catch (_) {}
    }

    try { if (File(tempOutputPath).existsSync()) File(tempOutputPath).deleteSync(); } catch (_) {}
    if (job.isCancelled) return false;

    // Robust fallback
    debugPrint('LOGCAT_DEBUG_FOR_EDIT: [RenderManager] Clip segment primary failed ($returnCode). Running robust fallback...');
    final String fallbackCmd;
    if (isImageClip) {
      fallbackCmd = '-loop 1 -framerate 30 -t $durationSec -i "$inputPath" -f lavfi -t $durationSec -i anullsrc=r=44100:cl=stereo -map 0:v -map 1:a -vf "$videoFilter" -c:v libx264 -c:a aac -b:a 128k -ar 44100 -ac 2 -pix_fmt yuv420p -avoid_negative_ts make_zero -movflags +faststart -shortest -threads 0 -preset ultrafast -tune fastdecode -crf 26 -y "$tempOutputPath"';
    } else {
      fallbackCmd = '-ss $startSec -accurate_seek -i "$inputPath" -t $durationSec -vf "$videoFilter" -c:v libx264 -c:a aac -b:a 128k -ar 44100 -ac 2 -pix_fmt yuv420p -avoid_negative_ts make_zero -movflags +faststart -shortest -threads 0 -preset ultrafast -tune fastdecode -crf 26 -y "$tempOutputPath"';
    }
    final fallbackSession = await FFmpegKit.execute(fallbackCmd);
    job.sessionId = fallbackSession.getSessionId();
    final fallbackReturnCode = await fallbackSession.getReturnCode();
    if (!job.isCancelled && ReturnCode.isSuccess(fallbackReturnCode) && File(tempOutputPath).existsSync() && File(tempOutputPath).lengthSync() > 1000) {
      try {
        if (File(outputPath).existsSync()) File(outputPath).deleteSync();
        await File(tempOutputPath).rename(outputPath);
        return true;
      } catch (_) {}
    }
    try { if (File(tempOutputPath).existsSync()) File(tempOutputPath).deleteSync(); } catch (_) {}
    return false;
  }

  Future<bool> _executeConcatJob(
    List<VideoClipSnapshot> clips,
    List<String> segmentPaths,
    RenderJob job,
  ) async {
    final outputPath = job.outputPath;
    final tempOutputPath = '$outputPath.tmp.mp4';

    if (segmentPaths.length == 1) {
      final src = segmentPaths.first;
      if (File(src).existsSync() && _cache.isValidCachedFile(src)) {
        await File(src).copy(outputPath);
        return !job.isCancelled && _cache.isValidCachedFile(outputPath);
      }
      return false;
    }

    bool hasTransitions = clips.any((c) => (c.transitionType ?? 0) != 0);

    // 1. Blazing fast Demuxer Concat (-c copy in 0.05s) when no transition effects are used
    if (!hasTransitions) {
      try {
        final listFile = File('${outputPath}_list.txt');
        final lines = segmentPaths.map((p) => "file '${p.replaceAll("'", "'\\''")}'").join('\n');
        await listFile.writeAsString(lines);

        final demuxerCmd = '-f concat -safe 0 -i "${listFile.path}" -c copy -avoid_negative_ts make_zero -movflags +faststart -y "$tempOutputPath"';
        final session = await FFmpegKit.execute(demuxerCmd);
        job.sessionId = session.getSessionId();
        final code = await session.getReturnCode();
        try {
          if (listFile.existsSync()) listFile.deleteSync();
        } catch (_) {}

        if (!job.isCancelled && ReturnCode.isSuccess(code) && File(tempOutputPath).existsSync() && File(tempOutputPath).lengthSync() > 1000) {
          if (File(outputPath).existsSync()) File(outputPath).deleteSync();
          await File(tempOutputPath).rename(outputPath);
          debugPrint('LOGCAT_DEBUG_FOR_EDIT: [RenderManager] ⚡ Demuxer concat succeeded in 0.05s!');
          return true;
        }
      } catch (e) {
        debugPrint('LOGCAT_DEBUG_FOR_EDIT: [RenderManager] Demuxer concat error: $e');
      } finally {
        try { if (File(tempOutputPath).existsSync()) File(tempOutputPath).deleteSync(); } catch (_) {}
      }
    }

    if (job.isCancelled) return false;

    // 2. XFADE Transitions Concat if transitions are active
    if (hasTransitions) {
      try {
        String inputArgs = '';
        String audioConcatInputs = '[0:a]';
        for (int i = 0; i < segmentPaths.length; i++) {
          inputArgs += ' -i "${segmentPaths[i]}"';
          if (i > 0) audioConcatInputs += '[$i:a]';
        }

        String filterComplex = '[0:v]fps=30,settb=AVTB,format=yuv420p[v0_norm];';
        String lastV = '[v0_norm]';
        double currentCumDur = clips[0].timelineDuration.inMilliseconds / 1000.0;

        for (int i = 1; i < segmentPaths.length; i++) {
          final clip = clips[i];
          final prevClip = clips[i - 1];
          final bool isTrans = (clip.transitionType ?? 0) != 0;
          final double prevDurSec = prevClip.timelineDuration.inMilliseconds / 1000.0;
          final double curDurSec = clip.timelineDuration.inMilliseconds / 1000.0;
          final double maxAllowed = math.min(prevDurSec, curDurSec) * 0.8;
          final double transDur = isTrans
              ? (clip.transitionDuration ?? 0.5).clamp(0.1, math.max(0.1, maxAllowed))
              : 0.02;
          final String transName = isTrans ? getTransitionName(clip.transitionType ?? 0) : 'fade';

          double offset = currentCumDur - transDur;
          if (offset < 0) offset = 0;

          final bool isSameStaticMedia = prevClip.mediaPath == clip.mediaPath && !clip.isVideo;
          final String leadInEffect = (isTrans && isSameStaticMedia)
              ? ',eq=brightness=\'-0.30*between(t,0,${transDur.toStringAsFixed(3)})\''
              : '';

          final String padLabel = '[vpad$i]';
          final String nextV = (i == segmentPaths.length - 1) ? '[v_concat]' : '[v$i]';

          filterComplex += '[$i:v]tpad=start_mode=clone:start_duration=${transDur.toStringAsFixed(3)}$leadInEffect,fps=30,settb=AVTB,format=yuv420p$padLabel;';
          filterComplex += '$lastV${padLabel}xfade=transition=$transName:duration=${transDur.toStringAsFixed(3)}:offset=${offset.toStringAsFixed(3)},fps=30,settb=AVTB,format=yuv420p$nextV;';

          lastV = nextV;
          currentCumDur += curDurSec;
        }

        final String videoOnlyFilter = '${filterComplex}anullsrc=r=44100:cl=stereo[a_concat]';
        filterComplex += '${audioConcatInputs}concat=n=${segmentPaths.length}:v=0:a=1[a_concat]';

        final xfadeCmd = '$inputArgs -filter_complex "$filterComplex" -map "[v_concat]" -map "[a_concat]" -c:v libx264 -c:a aac -b:a 128k -ar 44100 -ac 2 -pix_fmt yuv420p -avoid_negative_ts make_zero -movflags +faststart -preset ultrafast -crf 23 -y "$tempOutputPath"';
        final session = await FFmpegKit.execute(xfadeCmd);
        job.sessionId = session.getSessionId();
        final code = await session.getReturnCode();
        if (!job.isCancelled && ReturnCode.isSuccess(code) && File(tempOutputPath).existsSync() && File(tempOutputPath).lengthSync() > 1000) {
          if (File(outputPath).existsSync()) File(outputPath).deleteSync();
          await File(tempOutputPath).rename(outputPath);
          debugPrint('LOGCAT_DEBUG_FOR_EDIT: [RenderManager] ✅ XFADE Concat succeeded with transitions!');
          return true;
        }

        // If primary video+audio xfade failed, try Video-Only XFADE with silent audio track
        if (!job.isCancelled) {
          debugPrint('LOGCAT_DEBUG_FOR_EDIT: [RenderManager] Trying Video-Only XFADE Concat fallback...');
          final vidXfadeCmd = '$inputArgs -filter_complex "$videoOnlyFilter" -map "[v_concat]" -map "[a_concat]" -c:v libx264 -c:a aac -b:a 128k -ar 44100 -ac 2 -pix_fmt yuv420p -avoid_negative_ts make_zero -movflags +faststart -preset ultrafast -crf 23 -shortest -y "$tempOutputPath"';
          final vidSession = await FFmpegKit.execute(vidXfadeCmd);
          job.sessionId = vidSession.getSessionId();
          final vidCode = await vidSession.getReturnCode();
          if (!job.isCancelled && ReturnCode.isSuccess(vidCode) && File(tempOutputPath).existsSync() && File(tempOutputPath).lengthSync() > 1000) {
            if (File(outputPath).existsSync()) File(outputPath).deleteSync();
            await File(tempOutputPath).rename(outputPath);
            debugPrint('LOGCAT_DEBUG_FOR_EDIT: [RenderManager] ✅ Video-Only XFADE Concat succeeded with transitions!');
            return true;
          }
        }
      } catch (e) {
        debugPrint('LOGCAT_DEBUG_FOR_EDIT: [RenderManager] XFADE Concat failed, trying fallback: $e');
      } finally {
        try { if (File(tempOutputPath).existsSync()) File(tempOutputPath).deleteSync(); } catch (_) {}
      }
    }

    if (job.isCancelled) return false;

    // 3. Filter Complex Concat fallback
    try {
      String inputs = '';
      String maps = '';
      for (int i = 0; i < segmentPaths.length; i++) {
        inputs += ' -i "${segmentPaths[i]}"';
        maps += '[$i:v][$i:a]';
      }
      final concatCmd = '$inputs -filter_complex "${maps}concat=n=${segmentPaths.length}:v=1:a=1[v][a]" -map "[v]" -map "[a]" -c:v libx264 -c:a aac -b:a 128k -ar 44100 -ac 2 -pix_fmt yuv420p -avoid_negative_ts make_zero -movflags +faststart -preset ultrafast -crf 23 -y "$tempOutputPath"';
      final session = await FFmpegKit.execute(concatCmd);
      job.sessionId = session.getSessionId();
      final code = await session.getReturnCode();
      if (!job.isCancelled && ReturnCode.isSuccess(code) && File(tempOutputPath).existsSync() && File(tempOutputPath).lengthSync() > 1000) {
        if (File(outputPath).existsSync()) File(outputPath).deleteSync();
        await File(tempOutputPath).rename(outputPath);
        return true;
      }
    } catch (_) {} finally {
      try { if (File(tempOutputPath).existsSync()) File(tempOutputPath).deleteSync(); } catch (_) {}
    }

    return false;
  }

  Future<bool> _executeOverlayJob(
    String baseVideoPath,
    List<TextClipSnapshot> textClips,
    List<StickerSnapshot> stickers,
    RenderJob job,
  ) async {
    final outputPath = job.outputPath;
    final tempOutputPath = '$outputPath.tmp.mp4';

    String overlayInputs = '';
    String filterGraph = '';
    String currentStream = '[0:v]';
    int inputIdx = 1;

    // Rasterize and attach text clips
    for (int i = 0; i < textClips.length; i++) {
      final clip = textClips[i];
      if (rasterizeTextHook == null) continue;
      final file = await rasterizeTextHook!(clip, 720.0, 1280.0);
      if (!file.existsSync()) continue;

      final startSec = clip.startTime.inMilliseconds / 1000.0;
      final endSec = (clip.startTime + clip.duration).inMilliseconds / 1000.0;

      overlayInputs += ' -i "${file.path}"';
      final nextStream = '[v$inputIdx]';
      if (filterGraph.isNotEmpty) filterGraph += '; ';

      final anim = clip.animation;
      String streamToOverlay = '[$inputIdx:v]';

      if (anim == 'Typewriter') {
        final prepStream = '[tw$inputIdx]';
        filterGraph += '[$inputIdx:v]crop=w=\'min(iw, max(1, iw*(t-$startSec)/1.5))\':h=ih$prepStream; ';
        streamToOverlay = prepStream;
      } else if (anim == 'Step By Step') {
        final prepStream = '[step$inputIdx]';
        filterGraph += '[$inputIdx:v]crop=w=\'min(iw, max(1, iw*(t-$startSec)/2.5))\':h=ih$prepStream; ';
        streamToOverlay = prepStream;
      } else if (anim == 'Fade') {
        final prepStream = '[fade$inputIdx]';
        filterGraph += '[$inputIdx:v]format=rgba,colorchannelmixer=aa=\'min(1, (t-$startSec)*2.0)\'$prepStream; ';
        streamToOverlay = prepStream;
      }

      String overlayPos = 'x=0:y=0';
      if (anim == 'Jump') {
        overlayPos = "x=0:y='-abs(sin((t-$startSec)*6.0))*35'";
      } else if (anim == 'Slide') {
        overlayPos = "x='min(0, -250 + (t-$startSec)*750)':y=0";
      } else if (anim == 'Pop') {
        overlayPos = "x='sin((t-$startSec)*10.0)*12':y='cos((t-$startSec)*10.0)*12'";
      } else if (anim == 'Zoom') {
        overlayPos = "x='-abs(sin((t-$startSec)*3.0))*25':y='-abs(sin((t-$startSec)*3.0))*25'";
      }

      filterGraph += '${currentStream}${streamToOverlay}overlay=$overlayPos:eof_action=repeat:enable=\'between(t,$startSec,$endSec)\'$nextStream';
      currentStream = nextStream;
      inputIdx++;
    }

    // Rasterize and attach stickers
    for (int i = 0; i < stickers.length; i++) {
      final sticker = stickers[i];
      if (rasterizeEmojiHook == null) continue;
      final file = await rasterizeEmojiHook!(sticker, i, 720.0, 1280.0);
      if (!file.existsSync()) continue;

      overlayInputs += ' -i "${file.path}"';
      final nextStream = '[v$inputIdx]';
      if (filterGraph.isNotEmpty) filterGraph += '; ';
      filterGraph += '${currentStream}[$inputIdx:v]overlay=x=0:y=0$nextStream';
      currentStream = nextStream;
      inputIdx++;
    }

    if (filterGraph.isEmpty) {
      if (File(baseVideoPath).existsSync() && _cache.isValidCachedFile(baseVideoPath)) {
        await File(baseVideoPath).copy(outputPath);
        return !job.isCancelled && _cache.isValidCachedFile(outputPath);
      }
      return false;
    }

    final overlayCmd = '-i "$baseVideoPath" $overlayInputs -filter_complex "$filterGraph" -map "$currentStream" -map 0:a? -c:a copy -c:v libx264 -pix_fmt yuv420p -avoid_negative_ts make_zero -movflags +faststart -preset superfast -y "$tempOutputPath"';
    final session = await FFmpegKit.execute(overlayCmd);
    job.sessionId = session.getSessionId();
    final code = await session.getReturnCode();
    if (!job.isCancelled && ReturnCode.isSuccess(code) && File(tempOutputPath).existsSync() && File(tempOutputPath).lengthSync() > 1000) {
      if (File(outputPath).existsSync()) File(outputPath).deleteSync();
      await File(tempOutputPath).rename(outputPath);
      return true;
    }
    try { if (File(tempOutputPath).existsSync()) File(tempOutputPath).deleteSync(); } catch (_) {}
    return false;
  }

  Future<bool> _executeAudioMixJob(
    String baseVideoPath,
    List<VideoClipSnapshot> videoClips,
    List<AudioClipSnapshot> audioClips,
    bool isMuted,
    RenderJob job,
  ) async {
    final outputPath = job.outputPath;
    final tempOutputPath = '$outputPath.tmp.mp4';

    if (audioClips.isEmpty && !isMuted) {
      if (File(baseVideoPath).existsSync() && _cache.isValidCachedFile(baseVideoPath)) {
        await File(baseVideoPath).copy(outputPath);
        return !job.isCancelled && _cache.isValidCachedFile(outputPath);
      }
      return false;
    }

    String inputs = '-i "$baseVideoPath"';
    String filterGraph = '';
    String mixInputs = '';
    String musicOnlyFilterGraph = '';
    String musicOnlyMixInputs = '';
    int totalMixInputs = 0;

    final double vidVol = !isMuted && videoClips.any((c) => c.isVideo) ? videoClips.firstWhere((c) => c.isVideo).volume : 1.0;
    final bool hasOriginalAudio = !isMuted && videoClips.any((c) => c.isVideo && c.volume > 0.0);
    if (hasOriginalAudio) {
      filterGraph = '[0:a]volume=$vidVol,aresample=async=1[a0]';
      mixInputs = '[a0]';
      totalMixInputs = 1;
    }

    int validTrackCount = 0;
    for (int i = 0; i < audioClips.length; i++) {
      final clip = audioClips[i];
      String rawPath = clip.path.trim();
      if (rawPath.startsWith('file://')) {
        rawPath = rawPath.replaceFirst('file://', '');
      }
      if (rawPath.isEmpty) continue;

      String? resolvedAudioPath;
      if (rawPath.startsWith('http://') || rawPath.startsWith('https://')) {
        final cached = await AudioCacheManager.instance.getCachedFilePath(rawPath);
        if (cached != null && File(cached).existsSync() && File(cached).lengthSync() > 100) {
          resolvedAudioPath = cached;
        } else {
          try {
            final resp = await http.get(Uri.parse(rawPath)).timeout(const Duration(seconds: 25));
            if (resp.statusCode == 200 && resp.bodyBytes.length > 100) {
              final dlFile = File('${File(outputPath).parent.path}/rm_audio_${clip.id.hashCode}_${DateTime.now().millisecondsSinceEpoch}.mp3');
              await dlFile.writeAsBytes(resp.bodyBytes);
              resolvedAudioPath = dlFile.path;
            }
          } catch (e) {
            debugPrint('LOGCAT_DEBUG_FOR_EDIT: [RenderManager] Failed to download remote audio $rawPath: $e');
          }
        }
      } else if (File(rawPath).existsSync() && File(rawPath).lengthSync() > 100) {
        resolvedAudioPath = rawPath;
      }

      if (resolvedAudioPath == null || !File(resolvedAudioPath).existsSync()) continue;

      final double trimStartSec = clip.trimStart.inMilliseconds / 1000.0;
      final double durationSec = clip.duration.inMilliseconds / 1000.0;
      final double vol = clip.volume;
      final int delayMs = clip.startTime.inMilliseconds;

      final String durArg = durationSec > 0 ? ' -t $durationSec' : '';
      inputs += ' -ss $trimStartSec$durArg -i "$resolvedAudioPath"';
      final int inputIndex = validTrackCount + 1;
      final String delayFilter = delayMs > 0 ? 'adelay=$delayMs|$delayMs,' : '';
      final String trackExpr = '[$inputIndex:a]${delayFilter}volume=$vol,aresample=async=1[a$inputIndex]';

      if (filterGraph.isNotEmpty) filterGraph += ';';
      filterGraph += trackExpr;
      mixInputs += '[a$inputIndex]';

      if (musicOnlyFilterGraph.isNotEmpty) musicOnlyFilterGraph += ';';
      musicOnlyFilterGraph += trackExpr;
      musicOnlyMixInputs += '[a$inputIndex]';

      validTrackCount++;
      totalMixInputs++;
    }

    // Never silently produce a music-less final video when audio tracks were requested
    if (audioClips.isNotEmpty && validTrackCount == 0) {
      debugPrint('LOGCAT_DEBUG_FOR_EDIT: [RenderManager] No valid audio tracks resolved for ${audioClips.length} clip(s); aborting audioMix so ReelUploadManager can mix.');
      return false;
    }

    if (validTrackCount == 0 && isMuted) {
      // Completely silent video
      final muteCmd = '-i "$baseVideoPath" -an -c:v copy -avoid_negative_ts make_zero -movflags +faststart -y "$tempOutputPath"';
      final session = await FFmpegKit.execute(muteCmd);
      job.sessionId = session.getSessionId();
      final code = await session.getReturnCode();
      if (!job.isCancelled && ReturnCode.isSuccess(code) && File(tempOutputPath).existsSync() && File(tempOutputPath).lengthSync() > 1000) {
        if (File(outputPath).existsSync()) File(outputPath).deleteSync();
        await File(tempOutputPath).rename(outputPath);
        return true;
      }
      try { if (File(tempOutputPath).existsSync()) File(tempOutputPath).deleteSync(); } catch (_) {}
      return false;
    }

    final String singleStream = hasOriginalAudio ? '[a0]' : '[a1]';
    final String finalFilterGraph = totalMixInputs > 1
        ? '$filterGraph;$mixInputs amix=inputs=$totalMixInputs:duration=longest:dropout_transition=0[a]'
        : '$filterGraph;$singleStream aformat=sample_fmts=fltp:sample_rates=44100:channel_layouts=stereo[a]';

    final mixCmd = '$inputs -filter_complex "$finalFilterGraph" -map 0:v -map "[a]" -c:v copy -c:a aac -b:a 128k -ar 44100 -ac 2 -avoid_negative_ts make_zero -movflags +faststart -shortest -preset superfast -y "$tempOutputPath"';
    var session = await FFmpegKit.execute(mixCmd);
    job.sessionId = session.getSessionId();
    var code = await session.getReturnCode();

    // Fallback when source video has no original audio track ([0:a] missing): mix selected music tracks directly
    if (!job.isCancelled &&
        (!ReturnCode.isSuccess(code) || !File(tempOutputPath).existsSync() || File(tempOutputPath).lengthSync() <= 1000) &&
        hasOriginalAudio &&
        validTrackCount > 0) {
      final String musicOnlyFinalFilter = validTrackCount > 1
          ? '$musicOnlyFilterGraph;$musicOnlyMixInputs amix=inputs=$validTrackCount:duration=longest:dropout_transition=0[a]'
          : '$musicOnlyFilterGraph;[a1]aformat=sample_fmts=fltp:sample_rates=44100:channel_layouts=stereo[a]';
      final fallbackCmd = '$inputs -filter_complex "$musicOnlyFinalFilter" -map 0:v -map "[a]" -c:v copy -c:a aac -b:a 128k -ar 44100 -ac 2 -avoid_negative_ts make_zero -movflags +faststart -shortest -preset superfast -y "$tempOutputPath"';
      debugPrint('LOGCAT_DEBUG_FOR_EDIT: [RenderManager] Retrying music-only mix (source video has no audio stream)');
      session = await FFmpegKit.execute(fallbackCmd);
      job.sessionId = session.getSessionId();
      code = await session.getReturnCode();
    }

    if (!job.isCancelled && ReturnCode.isSuccess(code) && File(tempOutputPath).existsSync() && File(tempOutputPath).lengthSync() > 1000) {
      if (File(outputPath).existsSync()) File(outputPath).deleteSync();
      await File(tempOutputPath).rename(outputPath);
      return true;
    }
    try { if (File(tempOutputPath).existsSync()) File(tempOutputPath).deleteSync(); } catch (_) {}
    return false;
  }

  static String getTransitionName(int index) {
    if (index >= 0 && index < TransitionType.values.length) {
      final type = TransitionType.values[index];
      switch (type) {
        case TransitionType.none:
          return 'fade';
        case TransitionType.warp:
          return 'smoothleft';
        case TransitionType.spin:
          return 'radial';
        case TransitionType.zoom:
          return 'zoomin';
        case TransitionType.blur:
          return 'hblur';
        case TransitionType.fade:
          return 'fade';
        case TransitionType.slide:
          return 'slideleft';
        case TransitionType.wipe:
          return 'wipeleft';
        case TransitionType.glitch:
          return 'pixelize';
        case TransitionType.dissolve:
          return 'dissolve';
        case TransitionType.crossFade:
          return 'fade';
        case TransitionType.fadeToBlack:
          return 'fadeblack';
        case TransitionType.fadeToWhite:
          return 'fadewhite';
        case TransitionType.slideLeft:
          return 'slideleft';
        case TransitionType.slideRight:
          return 'slideright';
        case TransitionType.slideUp:
          return 'slideup';
        case TransitionType.slideDown:
          return 'slidedown';
        case TransitionType.push:
          return 'slideleft';
        case TransitionType.zoomIn:
          return 'zoomin';
        case TransitionType.zoomOut:
          return 'zoomin';
        case TransitionType.flash:
          return 'fadewhite';
        case TransitionType.circleReveal:
          return 'circleopen';
      }
    }
    return 'fade';
  }

  void _emitReadySegment(String path, int clipIndex) {
    if (File(path).existsSync()) {
      while (_readySegmentsList.length <= clipIndex) {
        _readySegmentsList.add(null);
      }
      _readySegmentsList[clipIndex] = path;
      readySegmentsNotifier.value = List<String?>.from(_readySegmentsList);
      final validCount = _readySegmentsList.where((s) => s != null).length;
      debugPrint('LOGCAT_DEBUG_FOR_EDIT: [RenderManager] 🟢 Emitted ready segment for clip $clipIndex ($validCount/${totalExpectedSegmentsNotifier.value}): $path');
    }
  }

  /// Fast retrieval of the first ready segment for instant progressive playback (< 0.5s)
  Future<String?> getOrAwaitFirstSegment({Duration timeout = const Duration(seconds: 4)}) async {
    _debounceTimer?.cancel();
    if (isFinalReady) return status.finalPreparedPath;
    if (_readySegmentsList.isNotEmpty && _readySegmentsList.first != null) return _readySegmentsList.first;

    final completer = Completer<String?>();
    void listener() {
      if (readySegmentsNotifier.value.isNotEmpty && readySegmentsNotifier.value.first != null && !completer.isCompleted) {
        completer.complete(readySegmentsNotifier.value.first);
      }
    }

    readySegmentsNotifier.addListener(listener);
    _startBackgroundPipeline();

    return completer.future.timeout(timeout, onTimeout: () {
      return (_readySegmentsList.isNotEmpty && _readySegmentsList.first != null) ? _readySegmentsList.first : null;
    }).whenComplete(() {
      readySegmentsNotifier.removeListener(listener);
    });
  }

  /// Called when User taps Publish/Next:
  /// - If already prepared, returns the cached file path immediately (<50ms).
  /// - If processing is in progress, attaches to in-flight pipeline and awaits completion.
  /// - If not started, starts immediately and awaits completion.
  Future<String?> getOrAwaitFinalRender({
    Duration timeout = const Duration(minutes: 3),
  }) async {
    _debounceTimer?.cancel();

    // 1. Fast path: Already ready
    if (isFinalReady) {
      debugPrint('LOGCAT_DEBUG_FOR_EDIT: [RenderManager] 🚀 Using instant pre-rendered output: ${status.finalPreparedPath}');
      return status.finalPreparedPath;
    }

    // 2. Attach to existing in-flight pipeline if running, or start if idle
    if (_finalRenderCompleter == null || _finalRenderCompleter!.isCompleted) {
      _finalRenderCompleter = Completer<String?>();
      if (!statusNotifier.value.isProcessing) {
        _startBackgroundPipeline();
      }
    }

    return _finalRenderCompleter!.future.timeout(timeout, onTimeout: () {
      debugPrint('LOGCAT_DEBUG_FOR_EDIT: [RenderManager] getOrAwaitFinalRender timed out');
      if (isFinalReady && status.finalPreparedPath != null && File(status.finalPreparedPath!).existsSync()) {
        return status.finalPreparedPath;
      }
      return null;
    });
  }

  /// Cancel all jobs when closing editor
  void dispose() {
    _debounceTimer?.cancel();
    _finalIncludesMixedAudio = false;
    if (_activeProject != null) {
      _queue.cancelAll(_activeProject!.projectId);
    }
    _activeProject = null;
    _readySegmentsList.clear();
    readySegmentsNotifier.value = [];
    statusNotifier.value = const RenderStatus();
  }
}
