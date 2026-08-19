import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Service responsible for deterministic hash generation, cache path resolution,
/// cache validation, and disk space management for video editor rendering.
class RenderCache {
  static final RenderCache instance = RenderCache._internal();
  RenderCache._internal();

  Directory? _cacheBaseDir;
  static const int maxCacheSizeBytes = 500 * 1024 * 1024; // 500 MB max cache limit
  static const String renderProfileVersion = 'v2_faststart_720x1280_30fps';

  /// Initialize the cache directories
  Future<void> init() async {
    try {
      final docDir = await getApplicationDocumentsDirectory();
      _cacheBaseDir = Directory('${docDir.path}/.balt_render_cache');
      if (!_cacheBaseDir!.existsSync()) {
        _cacheBaseDir!.createSync(recursive: true);
        final nomedia = File('${_cacheBaseDir!.path}/.nomedia');
        if (!nomedia.existsSync()) {
          nomedia.createSync();
        }
      }

      // Create category subdirectories
      for (final sub in ['clips', 'concat', 'overlays', 'audio', 'final']) {
        final dir = Directory('${_cacheBaseDir!.path}/$sub');
        if (!dir.existsSync()) {
          dir.createSync(recursive: true);
        }
      }

      // Perform background cleanup of stale files
      cleanOldCache();
    } catch (e) {
      debugPrint('LOGCAT_DEBUG: [RenderCache] Init error: $e');
    }
  }

  Future<Directory> get baseDir async {
    if (_cacheBaseDir == null) {
      await init();
    }
    return _cacheBaseDir!;
  }

  /// 1. Deterministic Clip Hash
  String getClipHash({
    required String sourcePath,
    required Duration trimStart,
    required Duration trimEnd,
    required Duration sourceDuration,
    required double speed,
    required double volume,
    required bool isFitMode,
    required bool isVideo,
    required double scale,
    required double rotation,
    required double offsetX,
    required double offsetY,
    String? filterName,
    int width = 720,
    int height = 1280,
    int fps = 30,
  }) {
    int sourceModTime = 0;
    int sourceSize = 0;
    try {
      final f = File(sourcePath);
      if (f.existsSync()) {
        sourceModTime = f.lastModifiedSync().millisecondsSinceEpoch;
        sourceSize = f.lengthSync();
      }
    } catch (_) {}

    final payload = [
      sourcePath,
      sourceModTime.toString(),
      sourceSize.toString(),
      trimStart.inMilliseconds.toString(),
      trimEnd.inMilliseconds.toString(),
      sourceDuration.inMilliseconds.toString(),
      speed.toStringAsFixed(2),
      volume.toStringAsFixed(2),
      isFitMode ? '1' : '0',
      isVideo ? '1' : '0',
      scale.toStringAsFixed(3),
      rotation.toStringAsFixed(3),
      offsetX.round().toString(),
      offsetY.round().toString(),
      filterName ?? 'none',
      width.toString(),
      height.toString(),
      fps.toString(),
      renderProfileVersion,
    ].join('|');

    return md5.convert(utf8.encode(payload)).toString();
  }

  /// 2. Deterministic Concat Hash
  String getConcatHash({
    required List<String> clipHashes,
    required List<String> transitionInfo,
  }) {
    final payload = [
      clipHashes.join(','),
      transitionInfo.join(','),
      renderProfileVersion,
    ].join('||');

    return md5.convert(utf8.encode(payload)).toString();
  }

  /// 3. Deterministic Overlay Hash
  String getOverlayHash({
    required String baseVideoHash,
    required List<Map<String, dynamic>> textOverlays,
    required List<Map<String, dynamic>> stickerOverlays,
  }) {
    final payload = [
      baseVideoHash,
      jsonEncode(textOverlays),
      jsonEncode(stickerOverlays),
      renderProfileVersion,
    ].join('||');

    return md5.convert(utf8.encode(payload)).toString();
  }

  /// 4. Deterministic Audio Mix Hash
  String getAudioMixHash({
    required String baseVideoHash,
    required List<Map<String, dynamic>> audioTracks,
    required bool isMuted,
  }) {
    final payload = [
      baseVideoHash,
      isMuted ? 'muted' : 'unmuted',
      jsonEncode(audioTracks),
      renderProfileVersion,
    ].join('||');

    return md5.convert(utf8.encode(payload)).toString();
  }

  /// 5. Deterministic Final Project Hash
  String getProjectHash({
    required String concatHash,
    required String overlayHash,
    required String audioMixHash,
  }) {
    final payload = '$concatHash|$overlayHash|$audioMixHash|$renderProfileVersion';
    return md5.convert(utf8.encode(payload)).toString();
  }

  // --- Path Resolvers ---

  Future<String> getClipCachePath(String clipHash) async {
    final base = await baseDir;
    return '${base.path}/clips/clip_$clipHash.mp4';
  }

  Future<String> getConcatCachePath(String concatHash) async {
    final base = await baseDir;
    return '${base.path}/concat/concat_$concatHash.mp4';
  }

  Future<String> getOverlayCachePath(String overlayHash) async {
    final base = await baseDir;
    return '${base.path}/overlays/overlay_$overlayHash.mp4';
  }

  Future<String> getAudioMixCachePath(String audioMixHash) async {
    final base = await baseDir;
    return '${base.path}/audio/audio_$audioMixHash.mp4';
  }

  Future<String> getFinalCachePath(String projectHash) async {
    final base = await baseDir;
    return '${base.path}/final/final_$projectHash.mp4';
  }

  /// Validation: checks if cached file exists and has size > 1000 bytes
  bool isValidCachedFile(String? filePath) {
    if (filePath == null || filePath.isEmpty) return false;
    try {
      final f = File(filePath);
      return f.existsSync() && f.lengthSync() > 1000;
    } catch (_) {
      return false;
    }
  }

  /// Check cache for a clip segment
  Future<String?> getCachedClipSegment(String clipHash) async {
    final path = await getClipCachePath(clipHash);
    if (isValidCachedFile(path)) {
      debugPrint('LOGCAT_DEBUG_FOR_EDIT: [RenderCache] Clip $clipHash -> CACHE HIT ($path)');
      return path;
    }
    return null;
  }

  /// Check cache for concat video
  Future<String?> getCachedConcatVideo(String concatHash) async {
    final path = await getConcatCachePath(concatHash);
    if (isValidCachedFile(path)) {
      debugPrint('LOGCAT_DEBUG_FOR_EDIT: [RenderCache] Concat $concatHash -> CACHE HIT ($path)');
      return path;
    }
    return null;
  }

  /// Check cache for overlay video
  Future<String?> getCachedOverlayVideo(String overlayHash) async {
    final path = await getOverlayCachePath(overlayHash);
    if (isValidCachedFile(path)) {
      debugPrint('LOGCAT_DEBUG_FOR_EDIT: [RenderCache] Overlay $overlayHash -> CACHE HIT ($path)');
      return path;
    }
    return null;
  }

  /// Check cache for audio mixed video
  Future<String?> getCachedAudioMixVideo(String audioMixHash) async {
    final path = await getAudioMixCachePath(audioMixHash);
    if (isValidCachedFile(path)) {
      debugPrint('LOGCAT_DEBUG_FOR_EDIT: [RenderCache] AudioMix $audioMixHash -> CACHE HIT ($path)');
      return path;
    }
    return null;
  }

  /// Check cache for final output video
  Future<String?> getCachedFinalVideo(String projectHash) async {
    final path = await getFinalCachePath(projectHash);
    if (isValidCachedFile(path)) {
      debugPrint('LOGCAT_DEBUG_FOR_EDIT: [RenderCache] Final $projectHash -> CACHE HIT ($path)');
      return path;
    }
    return null;
  }

  /// Clean cache when size exceeds limit (LRU based deletion)
  Future<void> cleanOldCache() async {
    try {
      final base = await baseDir;
      final List<File> allFiles = [];
      int totalBytes = 0;

      for (final entity in base.listSync(recursive: true)) {
        if (entity is File && !entity.path.endsWith('.nomedia')) {
          allFiles.add(entity);
          totalBytes += entity.lengthSync();
        }
      }

      debugPrint('LOGCAT_DEBUG_FOR_EDIT: [RenderCache] Current cache size: ${(totalBytes / (1024 * 1024)).toStringAsFixed(1)} MB (${allFiles.length} files)');

      if (totalBytes > maxCacheSizeBytes) {
        // Sort files by last accessed / last modified ascending (oldest first)
        allFiles.sort((a, b) => a.lastModifiedSync().compareTo(b.lastModifiedSync()));

        for (final file in allFiles) {
          if (totalBytes <= (maxCacheSizeBytes * 0.7)) break; // prune down to 70%
          try {
            final size = file.lengthSync();
            file.deleteSync();
            totalBytes -= size;
            debugPrint('LOGCAT_DEBUG_FOR_EDIT: [RenderCache] Evicted stale cache file: ${file.path}');
          } catch (_) {}
        }
      }
    } catch (e) {
      debugPrint('LOGCAT_DEBUG_FOR_EDIT: [RenderCache] cleanOldCache error: $e');
    }
  }
}
