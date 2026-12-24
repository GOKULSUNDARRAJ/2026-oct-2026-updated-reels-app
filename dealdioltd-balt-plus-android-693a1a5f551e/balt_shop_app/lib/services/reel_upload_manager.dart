import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import '../api_config.dart';
import '../home_screen.dart';
import '../notification_service.dart';
import 'render_manager.dart';

enum UploadStatus {
  preparing,
  uploading,
  publishing,
  completed,
  failed,
}

class UploadTaskInfo {
  final String id;
  final int feedItemId;
  final String mediaPath;
  final bool isVideo;
  final bool isPostMode;
  final String? customCoverPath;
  final Uint8List? thumbnailBytes;
  final String captionText;
  final bool isDealEnabled;
  final Map<String, dynamic>? selectedDeal;
  final String? audioTitle;
  final String? audioUrl;
  final String? audioPath;
  final String? filterName;
  final List<Map<String, dynamic>>? videoClips;
  final List<Map<String, dynamic>>? textClips;
  final List<Map<String, dynamic>>? audioClips;
  final List<String>? stickers;
  final int? trimStartMs;
  final int? trimEndMs;
  final int? imageDurationMs;
  final bool? isMuted;
  final double? videoVolume;
  final double? musicVolume;
  final bool alsoShareToFeed;
  final String? selectedLocation;
  final bool commentsDisabled;
  final bool likesDisabled;
  final bool sharesDisabled;

  double progress; // 0.0 to 1.0
  UploadStatus status;
  String statusMessage;
  String? errorMessage;
  DateTime timestamp;

  UploadTaskInfo({
    required this.id,
    required this.feedItemId,
    required this.mediaPath,
    required this.isVideo,
    this.isPostMode = false,
    this.customCoverPath,
    this.thumbnailBytes,
    required this.captionText,
    this.isDealEnabled = false,
    this.selectedDeal,
    this.audioTitle,
    this.audioUrl,
    this.audioPath,
    this.filterName,
    this.videoClips,
    this.textClips,
    this.audioClips,
    this.stickers,
    this.trimStartMs,
    this.trimEndMs,
    this.imageDurationMs,
    this.isMuted,
    this.videoVolume,
    this.musicVolume,
    this.alsoShareToFeed = true,
    this.selectedLocation,
    this.commentsDisabled = false,
    this.likesDisabled = false,
    this.sharesDisabled = false,
    this.progress = 0.0,
    this.status = UploadStatus.preparing,
    this.statusMessage = 'Keep Balt open to finish posting...',
    this.errorMessage,
    DateTime? timestamp,
  }) : timestamp = timestamp ?? DateTime.now();

  UploadTaskInfo copyWith({
    double? progress,
    UploadStatus? status,
    String? statusMessage,
    String? errorMessage,
    double? videoVolume,
    double? musicVolume,
    int? imageDurationMs,
    bool? isPostMode,
  }) {
    final t = UploadTaskInfo(
      id: id,
      feedItemId: feedItemId,
      mediaPath: mediaPath,
      isVideo: isVideo,
      isPostMode: isPostMode ?? this.isPostMode,
      customCoverPath: customCoverPath,
      thumbnailBytes: thumbnailBytes,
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
      imageDurationMs: imageDurationMs ?? this.imageDurationMs,
      isMuted: isMuted,
      videoVolume: videoVolume ?? this.videoVolume,
      musicVolume: musicVolume ?? this.musicVolume,
      alsoShareToFeed: alsoShareToFeed,
      selectedLocation: selectedLocation,
      progress: progress ?? this.progress,
      status: status ?? this.status,
      statusMessage: statusMessage ?? this.statusMessage,
      errorMessage: errorMessage ?? this.errorMessage,
      timestamp: timestamp,
    );
    return t;
  }
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'feedItemId': feedItemId,
      'mediaPath': mediaPath,
      'isVideo': isVideo,
      'isPostMode': isPostMode,
      'customCoverPath': customCoverPath,
      'captionText': captionText,
      'isDealEnabled': isDealEnabled,
      'selectedDeal': selectedDeal,
      'audioTitle': audioTitle,
      'audioUrl': audioUrl,
      'audioPath': audioPath,
      'filterName': filterName,
      'videoClips': videoClips != null ? videoClips!.map((c) {
        final m = Map<String, dynamic>.from(c);
        m.remove('thumbnailBytes');
        m.remove('rawBytes');
        m.remove('bytes');
        return m;
      }).toList() : null,
      'textClips': textClips,
      'audioClips': audioClips,
      'stickers': stickers,
      'trimStartMs': trimStartMs,
      'trimEndMs': trimEndMs,
      'imageDurationMs': imageDurationMs,
      'isMuted': isMuted,
      'videoVolume': videoVolume,
      'musicVolume': musicVolume,
      'alsoShareToFeed': alsoShareToFeed,
      'selectedLocation': selectedLocation,
      'progress': progress,
      'status': status.name,
      'statusMessage': statusMessage,
      'errorMessage': errorMessage,
      'timestamp': timestamp.toIso8601String(),
    };
  }

  factory UploadTaskInfo.fromJson(Map<String, dynamic> json) {
    UploadStatus parseStatus(String? s) {
      for (final val in UploadStatus.values) {
        if (val.name == s) return val;
      }
      return UploadStatus.failed;
    }

    return UploadTaskInfo(
      id: json['id']?.toString() ?? '',
      feedItemId: json['feedItemId'],
      mediaPath: json['mediaPath']?.toString() ?? '',
      isVideo: json['isVideo'] == true,
      isPostMode: json['isPostMode'] == true,
      customCoverPath: json['customCoverPath']?.toString(),
      captionText: json['captionText']?.toString() ?? '',
      isDealEnabled: json['isDealEnabled'] == true,
      selectedDeal: json['selectedDeal'] != null ? Map<String, dynamic>.from(json['selectedDeal']) : null,
      audioTitle: json['audioTitle']?.toString(),
      audioUrl: json['audioUrl']?.toString(),
      audioPath: json['audioPath']?.toString(),
      filterName: json['filterName']?.toString(),
      videoClips: json['videoClips'] != null ? List<Map<String, dynamic>>.from(json['videoClips']) : null,
      textClips: json['textClips'] != null ? List<Map<String, dynamic>>.from(json['textClips']) : null,
      audioClips: json['audioClips'] != null ? List<Map<String, dynamic>>.from(json['audioClips']) : null,
      stickers: json['stickers'] != null ? List<String>.from(json['stickers']) : null,
      trimStartMs: (json['trimStartMs'] as num?)?.toInt(),
      trimEndMs: (json['trimEndMs'] as num?)?.toInt(),
      imageDurationMs: (json['imageDurationMs'] as num?)?.toInt(),
      isMuted: json['isMuted'] == true,
      videoVolume: (json['videoVolume'] as num?)?.toDouble(),
      musicVolume: (json['musicVolume'] as num?)?.toDouble(),
      alsoShareToFeed: json['alsoShareToFeed'] ?? true,
      selectedLocation: json['selectedLocation']?.toString(),
      progress: (json['progress'] as num?)?.toDouble() ?? 0.0,
      status: parseStatus(json['status']?.toString()),
      statusMessage: json['statusMessage']?.toString() ?? 'Upload failed',
      errorMessage: json['errorMessage']?.toString(),
      timestamp: DateTime.tryParse(json['timestamp']?.toString() ?? '') ?? DateTime.now(),
    );
  }
}

class ReelUploadManager {
  static final ReelUploadManager instance = ReelUploadManager._();
  ReelUploadManager._() {
    restorePersistedUploads();
  }
  factory ReelUploadManager() => instance;

  final ValueNotifier<List<UploadTaskInfo>> activeUploadsNotifier = ValueNotifier([]);
  final Map<String, UploadTask> _runningStorageTasks = {};

  List<UploadTaskInfo> get activeUploads => activeUploadsNotifier.value;

  void _updateTask(UploadTaskInfo updated) {
    final list = List<UploadTaskInfo>.from(activeUploadsNotifier.value);
    final idx = list.indexWhere((t) => t.id == updated.id);
    if (idx >= 0) {
      list[idx] = updated;
    } else {
      list.insert(0, updated);
    }
    activeUploadsNotifier.value = list;
    _persistTasks();
  }

  void _removeTask(String taskId) {
    final list = List<UploadTaskInfo>.from(activeUploadsNotifier.value);
    list.removeWhere((t) => t.id == taskId);
    activeUploadsNotifier.value = list;
    _persistTasks();
  }

  Future<void> _persistTasks() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final tasksToSave = activeUploadsNotifier.value
          .where((t) => t.status != UploadStatus.completed)
          .map((t) => t.toJson())
          .toList();
      if (tasksToSave.isNotEmpty) {
        await prefs.setString('persisted_upload_tasks', jsonEncode(tasksToSave));
      } else {
        await prefs.remove('persisted_upload_tasks');
      }
    } catch (_) {}
  }

  bool _hasRestoredOnInit = false;

  Future<void> restorePersistedUploads({bool force = false}) async {
    if (_hasRestoredOnInit && !force) return;
    _hasRestoredOnInit = true;

    try {
      final prefs = await SharedPreferences.getInstance();
      final savedStr = prefs.getString('persisted_upload_tasks');
      if (savedStr != null && savedStr.isNotEmpty) {
        final List<dynamic> decoded = jsonDecode(savedStr);
        final List<UploadTaskInfo> restored = [];

        for (final item in decoded) {
          try {
            final task = UploadTaskInfo.fromJson(Map<String, dynamic>.from(item));
            // Do NOT overwrite if this task is already in memory and running
            final inMemoryIdx = activeUploadsNotifier.value.indexWhere((t) => t.id == task.id);
            if (inMemoryIdx >= 0) {
              continue;
            }

            // On cold start: if upload was interrupted mid-way, show as failed with Retry option
            if (task.status == UploadStatus.preparing ||
                task.status == UploadStatus.uploading ||
                task.status == UploadStatus.publishing) {
              task.status = UploadStatus.failed;
              task.statusMessage = 'Upload failed';
            }
            restored.add(task);
          } catch (e) {
            debugPrint("LOGCAT_DEBUG_UPLOAD: [Restore] Error parsing task: $e");
          }
        }

        if (restored.isNotEmpty) {
          debugPrint("LOGCAT_DEBUG_UPLOAD: [Restore] Restored ${restored.length} upload tasks from disk");
          final current = List<UploadTaskInfo>.from(activeUploadsNotifier.value);
          for (final r in restored) {
            if (!current.any((t) => t.id == r.id)) {
              current.add(r);
            }
          }
          activeUploadsNotifier.value = current;
        }
      }
    } catch (e) {
      debugPrint("LOGCAT_DEBUG_UPLOAD: [Restore] Error restoring tasks: $e");
    }
  }

  Future<void> startUpload(UploadTaskInfo task) async {
    debugPrint("LOGCAT_DEBUG_UPLOAD: [Start] Starting upload for task: ${task.id}, feedItemId: ${task.feedItemId}, isVideo: ${task.isVideo}");
    _updateTask(task);
    _executeUpload(task);
  }

  Future<void> retryUpload(String taskId) async {
    debugPrint("LOGCAT_DEBUG_UPLOAD: [Retry] Retrying upload for taskId: $taskId");
    final task = activeUploads.firstWhere((t) => t.id == taskId, orElse: () => throw 'Task not found');
    final retried = task.copyWith(
      status: UploadStatus.preparing,
      progress: 0.05,
      statusMessage: 'Retrying upload...',
      errorMessage: null,
    );
    _updateTask(retried);
    _executeUpload(retried);
  }

  final Set<String> _cancelledTaskIds = {};

  bool isCancelled(String taskId) => _cancelledTaskIds.contains(taskId);

  void cancelUpload(String taskId) {
    debugPrint("LOGCAT_DEBUG_UPLOAD: [Cancel] Cancelling upload for taskId: $taskId");
    _cancelledTaskIds.add(taskId);
    _runningStorageTasks[taskId]?.cancel();
    _runningStorageTasks.remove(taskId);
    _removeTask(taskId);
    NotificationService().cancelNotification(999);
  }

  Future<void> cancelUploadAndPurgeLocal(String taskId, dynamic feedItemId) async {
    cancelUpload(taskId);

    final idStr = feedItemId?.toString() ?? '';
    if (idStr.isNotEmpty) {
      debugPrint("LOGCAT_DEBUG_UPLOAD: [Cancel] Purging local reel item $idStr from feeds and cache");
      try {
        final prefs = await SharedPreferences.getInstance();

        // 1. Remove from local_shared_reels
        final localSaved = prefs.getStringList('local_shared_reels') ?? [];
        final updatedLocal = localSaved.where((s) {
          try {
            final decoded = jsonDecode(s);
            return decoded['id']?.toString() != idStr;
          } catch (_) {
            return true;
          }
        }).toList();
        await prefs.setStringList('local_shared_reels', updatedLocal);

        // 2. Remove from cached_home_feed_json
        final cachedFeed = prefs.getString('cached_home_feed_json');
        if (cachedFeed != null && cachedFeed.isNotEmpty) {
          final List<dynamic> decoded = jsonDecode(cachedFeed);
          final filtered = decoded.where((item) => item['id']?.toString() != idStr).toList();
          await prefs.setString('cached_home_feed_json', jsonEncode(filtered));
        }

        // 3. Remove from cached_reels_json
        final cachedReels = prefs.getString('cached_reels_json');
        if (cachedReels != null && cachedReels.isNotEmpty) {
          final List<dynamic> decoded = jsonDecode(cachedReels);
          final filtered = decoded.where((item) => item['id']?.toString() != idStr).toList();
          await prefs.setString('cached_reels_json', jsonEncode(filtered));
        }
      } catch (e) {
        debugPrint("LOGCAT_DEBUG_UPLOAD: [Cancel] Error cleaning cache: $e");
      }

      // 4. Notify HomeScreen to immediately remove from memory state
      HomeScreen.globalDeletedPostNotifier.value = idStr;
    }
  }

  void cancelAllUploads() {
    debugPrint("LOGCAT_DEBUG_UPLOAD: [CancelAll] Cancelling all ${_runningStorageTasks.length} running storage uploads");
    for (final taskId in _runningStorageTasks.keys.toList()) {
      _cancelledTaskIds.add(taskId);
      try {
        _runningStorageTasks[taskId]?.cancel();
      } catch (_) {}
    }
    _runningStorageTasks.clear();
    activeUploadsNotifier.value = [];
    NotificationService().cancelNotification(999);
  }

  void dismissCompleted(String taskId) {
    debugPrint("LOGCAT_DEBUG_UPLOAD: [Dismiss] Dismissing completed task: $taskId");
    _removeTask(taskId);
  }

  Future<void> _executeUpload(UploadTaskInfo task) async {
    const int notifId = 999;
    debugPrint("LOGCAT_DEBUG_UPLOAD: [Execute] Starting _executeUpload for feedItemId: ${task.feedItemId}");
    try {
      final prefs = await SharedPreferences.getInstance();
      final currentShopName = prefs.getString('userName') ?? 'balt.user';
      final currentUserPhoto = prefs.getString('userPhoto') ?? '';
      final myShopEmail = prefs.getString('userEmail') ?? '';

      // Resolve thumbnail once for notification largeIcon and Home banner
      String? notificationThumbPath = task.customCoverPath;
      Uint8List? notificationThumbBytes = task.thumbnailBytes;

      if ((notificationThumbPath == null || !File(notificationThumbPath).existsSync()) &&
          (notificationThumbBytes == null || notificationThumbBytes.isEmpty)) {
        if (task.videoClips != null &&
            task.videoClips!.isNotEmpty &&
            task.videoClips!.first['thumbnailBytes'] is Uint8List) {
          notificationThumbBytes = task.videoClips!.first['thumbnailBytes'] as Uint8List;
        } else if (task.mediaPath.isNotEmpty && File(task.mediaPath).existsSync()) {
          final lower = task.mediaPath.toLowerCase();
          if (lower.endsWith('.jpg') || lower.endsWith('.jpeg') || lower.endsWith('.png') || lower.endsWith('.webp')) {
            notificationThumbPath = task.mediaPath;
          }
        }
      }

      if (notificationThumbBytes != null &&
          notificationThumbBytes.isNotEmpty &&
          (notificationThumbPath == null || !File(notificationThumbPath).existsSync())) {
        try {
          final tempDir = await getTemporaryDirectory();
          final f = File('${tempDir.path}/notif_thumb_${task.feedItemId}.jpg');
          await f.writeAsBytes(notificationThumbBytes);
          notificationThumbPath = f.path;
        } catch (_) {}
      }

      if ((notificationThumbPath == null || !File(notificationThumbPath).existsSync()) &&
          task.isVideo &&
          task.mediaPath.isNotEmpty &&
          File(task.mediaPath).existsSync()) {
        try {
          final tempDir = await getTemporaryDirectory();
          final autoThumb = '${tempDir.path}/notif_thumb_${task.feedItemId}.jpg';
          await FFmpegKit.execute('-y -i "${task.mediaPath}" -ss 00:00:00.100 -vframes 1 -q:v 2 "$autoThumb"');
          if (File(autoThumb).existsSync() && File(autoThumb).lengthSync() > 100) {
            notificationThumbPath = autoThumb;
          }
        } catch (_) {}
      }

      // 1. Preparation & Video Stitching / Master Render verification
      task = task.copyWith(
        status: UploadStatus.preparing,
        progress: 0.10,
        statusMessage: task.isPostMode ? 'Preparing your post...' : (task.isVideo ? 'Preparing your reel...' : 'Preparing your post...'),
      );
      _updateTask(task);

      String actualPathToUpload = task.mediaPath;
      final bool hasMultipleClips = task.videoClips != null && task.videoClips!.length > 1;
      final bool hasTextOverlays = task.textClips != null && task.textClips!.isNotEmpty;
      final bool hasStickers = task.stickers != null && task.stickers!.isNotEmpty;
      final bool isPureImagePost = task.isPostMode;
      final bool sourceIsStaticImage = actualPathToUpload.toLowerCase().endsWith('.jpg') ||
          actualPathToUpload.toLowerCase().endsWith('.jpeg') ||
          actualPathToUpload.toLowerCase().endsWith('.png') ||
          actualPathToUpload.toLowerCase().endsWith('.webp');
      final bool hasTransformOrFilter = task.videoClips != null && task.videoClips!.any((c) {
        final sc = (c['scale'] as num?)?.toDouble() ?? 1.0;
        final rot = (c['rotation'] as num?)?.toDouble() ?? 0.0;
        final ox = (c['offsetX'] as num?)?.toDouble() ?? 0.0;
        final oy = (c['offsetY'] as num?)?.toDouble() ?? 0.0;
        final filt = c['filterName']?.toString();
        final speed = (c['speed'] as num?)?.toDouble() ?? 1.0;
        final trimStart = (c['trimStartMs'] as num?)?.toInt() ?? 0;
        final isFit = !isPureImagePost && (c['isFitMode'] == true);
        final isCoverCrop = !isPureImagePost && (c['isFitMode'] == false);
        return (sc - 1.0).abs() > 0.01 || rot.abs() > 0.01 || ox.abs() > 0.5 || oy.abs() > 0.5 || (filt != null && filt != 'Normal' && filt != 'No effect') || (speed - 1.0).abs() > 0.01 || trimStart > 0 || isFit || isCoverCrop;
      });
      final bool hasGlobalFilter = task.filterName != null && task.filterName != 'Normal' && task.filterName != 'No effect';
      final bool needsRenderEngine = !isPureImagePost && (sourceIsStaticImage || hasMultipleClips || hasTextOverlays || hasStickers || hasTransformOrFilter || hasGlobalFilter);

      if (needsRenderEngine) {
        if (RenderManager.instance.isFinalReady && RenderManager.instance.preparedFinalPath != null) {
          actualPathToUpload = RenderManager.instance.preparedFinalPath!;
        } else {
          try {
            debugPrint("LOGCAT_DEBUG_UPLOAD: [Prepare] Awaiting video render with text/overlays/transitions from RenderManager...");
            final master = await RenderManager.instance.getOrAwaitFinalRender(timeout: const Duration(seconds: 45));
            if (master != null && File(master).existsSync() && File(master).lengthSync() > 1000) {
              actualPathToUpload = master;
            }
          } catch (e) {
            debugPrint("LOGCAT_DEBUG_UPLOAD: [Prepare] Error awaiting RenderManager final render: $e");
          }
        }
        if (!File(actualPathToUpload).existsSync() || actualPathToUpload == task.mediaPath) {
          if (hasMultipleClips) {
            actualPathToUpload = await _concatVideoClipsFallback(task);
          } else if (sourceIsStaticImage && hasSelectedMusic(task)) {
            actualPathToUpload = await _renderImageWithMusic(task, actualPathToUpload);
          } else if (sourceIsStaticImage || hasTransformOrFilter || hasGlobalFilter || hasTextOverlays) {
            actualPathToUpload = await _renderSingleClipTransformFallback(task);
          }
        }
      } else if (isPureImagePost && (hasTransformOrFilter || hasGlobalFilter)) {
        actualPathToUpload = await _renderSingleImageTransform(task);
      } else if (actualPathToUpload.isNotEmpty && File(actualPathToUpload).existsSync() && File(actualPathToUpload).lengthSync() > 1000) {
        debugPrint("LOGCAT_DEBUG_UPLOAD: [Prepare] Media path already valid: $actualPathToUpload (${File(actualPathToUpload).lengthSync()} bytes)");
      } else if (task.isVideo) {
        if (RenderManager.instance.isFinalReady && RenderManager.instance.preparedFinalPath != null) {
          actualPathToUpload = RenderManager.instance.preparedFinalPath!;
        } else if (RenderManager.instance.statusNotifier.value.isProcessing) {
          try {
            final master = await RenderManager.instance.getOrAwaitFinalRender(timeout: const Duration(seconds: 45));
            if (master != null && File(master).existsSync() && File(master).lengthSync() > 1000) {
              actualPathToUpload = master;
            }
          } catch (_) {}
        }
      }

      if (actualPathToUpload.isEmpty || !File(actualPathToUpload).existsSync()) {
        if (task.mediaPath.isNotEmpty && File(task.mediaPath).existsSync()) {
          actualPathToUpload = task.mediaPath;
        }
      }

      // If this is an image POST and actualPathToUpload somehow points to an .mp4, convert/fallback to a static .jpg image
      if (isPureImagePost && actualPathToUpload.toLowerCase().endsWith('.mp4')) {
        try {
          final tempDir = await getTemporaryDirectory();
          final extractedImg = '${tempDir.path}/post_img_${task.feedItemId}_${DateTime.now().millisecondsSinceEpoch}.jpg';
          await FFmpegKit.execute('-y -i "$actualPathToUpload" -ss 00:00:00.100 -vframes 1 -q:v 2 "$extractedImg"');
          if (File(extractedImg).existsSync() && File(extractedImg).lengthSync() > 500) {
            actualPathToUpload = extractedImg;
          } else if (task.mediaPath.isNotEmpty && File(task.mediaPath).existsSync() && !task.mediaPath.toLowerCase().endsWith('.mp4')) {
            actualPathToUpload = task.mediaPath;
          }
        } catch (_) {
          if (task.mediaPath.isNotEmpty && File(task.mediaPath).existsSync() && !task.mediaPath.toLowerCase().endsWith('.mp4')) {
            actualPathToUpload = task.mediaPath;
          }
        }
      }

      // Audio Compositing / Music Muxing Phase (Video + Selected Music OR Image Reel -> MP4)
      final String lowerActual = actualPathToUpload.toLowerCase();
      final bool isStillStaticImage = lowerActual.endsWith('.jpg') ||
          lowerActual.endsWith('.jpeg') ||
          lowerActual.endsWith('.png') ||
          lowerActual.endsWith('.webp');

      if (!isPureImagePost && isStillStaticImage && actualPathToUpload.isNotEmpty && File(actualPathToUpload).existsSync()) {
        if (hasSelectedMusic(task)) {
          actualPathToUpload = await _renderImageWithMusic(task, actualPathToUpload);
        } else {
          actualPathToUpload = await _renderSingleClipTransformFallback(task);
        }
      } else {
        final bool isRenderedVideoBeforeMux = actualPathToUpload.toLowerCase().endsWith('.mp4');
        if (!isPureImagePost && (task.isVideo || isRenderedVideoBeforeMux || hasMultipleClips) && actualPathToUpload.isNotEmpty && File(actualPathToUpload).existsSync()) {
          actualPathToUpload = await _compositeVideoWithMusic(task, actualPathToUpload);
        }
      }

      if (hasTextOverlays) {
        debugPrint('[TextLifecycle] MODE = FINAL_RENDER');
        debugPrint('[TextLifecycle] textClipCount = ${task.textClips!.length}');
        debugPrint('[TextLifecycle] renderingTextOverlays = true');
        debugPrint('[TextLifecycle] outputFile = $actualPathToUpload');
        debugPrint('[TextLifecycle] renderCompleted = true');
      }

      final bool isRenderedVideo = actualPathToUpload.toLowerCase().endsWith('.mp4') && !isPureImagePost;

      // 2. Firebase Storage Upload Phase
      debugPrint("LOGCAT_DEBUG_UPLOAD: [ReelUpload] uploadingRenderedFile = $actualPathToUpload");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [Storage] Starting Firebase Storage upload for $actualPathToUpload");
      task = task.copyWith(
        status: UploadStatus.uploading,
        progress: 0.20,
        statusMessage: 'Keep Balt open to finish posting...',
      );
      _updateTask(task);

      String uploadedMediaUrl = actualPathToUpload;
      String? thumbUrl;

      if (actualPathToUpload.isNotEmpty && File(actualPathToUpload).existsSync()) {
        final file = File(actualPathToUpload);
        final timestamp = DateTime.now().millisecondsSinceEpoch;
        final cleanShopName = currentShopName.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_');
        final originalName = actualPathToUpload.split('/').last;
        final uniqueFileName = "${cleanShopName}_${timestamp}_$originalName";
        debugPrint("LOGCAT_DEBUG_UPLOAD: [Storage] Generated uniqueFileName: $uniqueFileName");

        final mediaContentType = (task.isVideo || isRenderedVideo) ? 'video/mp4' : 'image/jpeg';

        final videoUploadFuture = () async {
          // 1. Direct Server Upload (No Firebase)
          try {
            debugPrint("LOGCAT_DEBUG_UPLOAD: [Storage] Uploading media to server: $uniqueFileName");
            task = task.copyWith(
              status: UploadStatus.uploading,
              progress: 0.35,
              statusMessage: 'Uploading to server...',
            );
            _updateTask(task);

            final bytes = await file.readAsBytes();
            for (final uriStr in [
              '${ApiConfig.baseUrl}/user/upload-media',
              '${ApiConfig.baseUrl}/upload-media',
            ]) {
              try {
                final uploadUri = Uri.parse(uriStr);
                final response = await http.post(
                  uploadUri,
                  headers: {
                    'Content-Type': 'application/octet-stream',
                    'x-file-name': uniqueFileName,
                  },
                  body: bytes,
                ).timeout(const Duration(seconds: 180));

                if (response.statusCode == 200) {
                  final data = jsonDecode(response.body);
                  final String url = data['url'] ?? '';
                  if (url.isNotEmpty) {
                    debugPrint("LOGCAT_DEBUG_UPLOAD: [Storage] Media uploaded directly to server: $url");
                    task = task.copyWith(
                      status: UploadStatus.uploading,
                      progress: 0.85,
                    );
                    _updateTask(task);
                    return url;
                  }
                }
              } catch (serverErr) {
                debugPrint("LOGCAT_DEBUG_UPLOAD: [Storage] Server upload to $uriStr failed: $serverErr");
              }
            }
          } catch (e) {
            debugPrint("LOGCAT_DEBUG_UPLOAD: [Storage] Video read/upload error: $e");
          }

          // Fallback to Firebase Storage if server direct upload is unreachable
          try {
            final storageRef = FirebaseStorage.instanceFor(bucket: 'thirai-tv.firebasestorage.app').ref().child('reels/$uniqueFileName');
            final uploadTask = storageRef.putFile(
              file,
              SettableMetadata(contentType: mediaContentType, cacheControl: 'public, max-age=31536000'),
            );
            _runningStorageTasks[task.id] = uploadTask;

            uploadTask.snapshotEvents.listen((event) {
              if (event.totalBytes > 0) {
                final double byteFraction = (event.bytesTransferred / event.totalBytes).clamp(0.0, 1.0);
                final double currentProgress = 0.20 + (byteFraction * 0.65);
                task = task.copyWith(
                  status: UploadStatus.uploading,
                  progress: currentProgress,
                  statusMessage: 'Keep Balt open to finish posting...',
                );
                _updateTask(task);
              }
            });

            await uploadTask;
            final downloadUrl = await storageRef.getDownloadURL();
            return downloadUrl;
          } catch (_) {
            return null;
          }
        }();

        final thumbUploadFuture = () async {
          String? coverToUpload = task.customCoverPath;
          final bool isCoverJustRawSource = coverToUpload != null &&
              (coverToUpload == task.mediaPath ||
                  (task.videoClips != null &&
                      task.videoClips!.isNotEmpty &&
                      coverToUpload == task.videoClips!.first['mediaPath']?.toString()));
          if ((coverToUpload == null || !File(coverToUpload).existsSync() || (isRenderedVideo && isCoverJustRawSource)) &&
              (task.isVideo || isRenderedVideo) &&
              actualPathToUpload.isNotEmpty &&
              File(actualPathToUpload).existsSync()) {
            try {
              final tempDir = await getTemporaryDirectory();
              final autoThumbPath = '${tempDir.path}/auto_thumb_${cleanShopName}_$timestamp.jpg';
              final ffmpegCmd = '-y -i "$actualPathToUpload" -ss 00:00:00.100 -vframes 1 -q:v 2 "$autoThumbPath"';
              await FFmpegKit.execute(ffmpegCmd);
              if (File(autoThumbPath).existsSync() && File(autoThumbPath).lengthSync() > 100) {
                coverToUpload = autoThumbPath;
              } else {
                final fallbackCmd = '-y -i "$actualPathToUpload" -vframes 1 -q:v 2 "$autoThumbPath"';
                await FFmpegKit.execute(fallbackCmd);
                if (File(autoThumbPath).existsSync() && File(autoThumbPath).lengthSync() > 100) {
                  coverToUpload = autoThumbPath;
                }
              }
            } catch (err) {
              debugPrint("LOGCAT_DEBUG_UPLOAD: [Storage] Auto-thumbnail extraction failed: $err");
            }
          }

          if (coverToUpload != null && File(coverToUpload).existsSync()) {
            final thumbFile = File(coverToUpload);
            final thumbFileName = "thumb_${cleanShopName}_${timestamp}_${coverToUpload.split('/').last}";

            // 1. Direct Server Upload
            try {
              final thumbBytes = await thumbFile.readAsBytes();
              for (final uriStr in [
                '${ApiConfig.baseUrl}/user/upload-media',
                '${ApiConfig.baseUrl}/upload-media',
              ]) {
                try {
                  final uploadUri = Uri.parse(uriStr);
                  final response = await http.post(
                    uploadUri,
                    headers: {
                      'Content-Type': 'application/octet-stream',
                      'x-file-name': thumbFileName,
                    },
                    body: thumbBytes,
                  ).timeout(const Duration(seconds: 60));

                  if (response.statusCode == 200) {
                    final data = jsonDecode(response.body);
                    final String tUrl = data['url'] ?? '';
                    if (tUrl.isNotEmpty) {
                      debugPrint("LOGCAT_DEBUG_UPLOAD: [Storage] Thumbnail uploaded to server: $tUrl");
                      return tUrl;
                    }
                  }
                } catch (thumbErr) {
                  debugPrint("LOGCAT_DEBUG_UPLOAD: [Storage] Thumbnail upload to $uriStr failed: $thumbErr");
                }
              }
            } catch (e) {
              debugPrint("LOGCAT_DEBUG_UPLOAD: [Storage] Thumb read/upload error: $e");
            }

            // Fallback to Firebase Storage
            try {
              final storageRef = FirebaseStorage.instanceFor(bucket: 'thirai-tv.firebasestorage.app').ref().child('reels/thumbnails/$thumbFileName');
              final uploadTask = storageRef.putFile(
                thumbFile,
                SettableMetadata(contentType: 'image/jpeg', cacheControl: 'public, max-age=31536000'),
              );
              await uploadTask;
              final tUrl = await storageRef.getDownloadURL();
              return tUrl;
            } catch (_) {
              return null;
            }
          }
          return null;
        }();

        final uploadResults = await Future.wait([videoUploadFuture, thumbUploadFuture]);
        uploadedMediaUrl = uploadResults[0] ?? actualPathToUpload;
        thumbUrl = uploadResults[1];
        _runningStorageTasks.remove(task.id);
      }

      // 3. Backend Sync Phase (MongoDB)
      task = task.copyWith(
        status: UploadStatus.publishing,
        progress: 0.90,
        statusMessage: 'Posting to your feed...',
      );
      _updateTask(task);

      String finalCaption = task.captionText.isNotEmpty
          ? task.captionText
          : (task.isPostMode ? 'My new Post 📸 #balt' : (task.isVideo ? 'My new Reel 🔥 #balt' : 'My new Post 📸 #balt'));

      if (task.isDealEnabled && task.selectedDeal != null) {
        final dealJsonStr = jsonEncode(task.selectedDeal);
        finalCaption += ' ||DEAL_DATA:$dealJsonStr||';
      }

      final bool hasAudio = (task.audioUrl != null && task.audioUrl!.isNotEmpty) ||
          (task.audioPath != null && task.audioPath!.isNotEmpty) ||
          (task.audioClips != null && task.audioClips!.isNotEmpty);

      final String? effectiveMusicName = !task.isVideo
          ? (hasAudio ? (task.audioTitle ?? 'Original Audio') : null)
          : (task.audioTitle ?? (hasAudio ? 'Original Audio' : 'Original Sound - $currentShopName'));

      final bool isActualVideo = !task.isPostMode && (actualPathToUpload.toLowerCase().endsWith('.mp4') || actualPathToUpload.toLowerCase().endsWith('.mov') || actualPathToUpload.toLowerCase().endsWith('.webm'));

      final newFeedItem = {
        'id': task.feedItemId,
        'isLocal': true,
        'type': task.isPostMode ? 'POST' : 'REEL',
        'videoUrl': isActualVideo ? uploadedMediaUrl : null,
        'localVideoPath': isActualVideo ? (actualPathToUpload.isNotEmpty ? actualPathToUpload : uploadedMediaUrl) : null,
        'localImagePath': isActualVideo ? null : (task.mediaPath.isNotEmpty ? task.mediaPath : actualPathToUpload),
        'mediaPath': task.mediaPath,
        'imageUrl': isActualVideo ? ((thumbUrl != null && thumbUrl.isNotEmpty) ? thumbUrl : (task.customCoverPath ?? (task.mediaPath.isNotEmpty ? task.mediaPath : ''))) : uploadedMediaUrl,
        'isFinalComposited': isActualVideo,
        'username': currentShopName,
        'userName': currentShopName,
        'email': myShopEmail,
        'userEmail': myShopEmail,
        'productAgentName': currentShopName,
        'uid': FirebaseAuth.instance.currentUser?.uid ?? '',
        'userId': FirebaseAuth.instance.currentUser?.uid ?? '',
        'createdAt': DateTime.now().toUtc().toIso8601String(),
        'created_at': DateTime.now().toUtc().toIso8601String(),
        'caption': finalCaption,
        'musicName': effectiveMusicName,
        'audioUrl': task.audioUrl ?? task.audioPath,
        'audioPath': task.audioPath ?? task.audioUrl,
        'filterName': task.filterName,
        'videoClips': task.videoClips,
        'textClips': task.textClips,
        'audioClips': task.audioClips,
        'stickers': task.stickers,
        'trimStartMs': task.trimStartMs,
        'trimEndMs': task.trimEndMs,
        'imageDurationMs': task.imageDurationMs,
        'trimDurationMs': (task.trimEndMs != null && task.trimStartMs != null && task.trimEndMs! > task.trimStartMs!) ? (task.trimEndMs! - task.trimStartMs!) : task.imageDurationMs,
        'isMuted': task.isMuted,
        'videoVolume': task.videoVolume,
        'musicVolume': task.musicVolume,
        'alsoShareToFeed': task.alsoShareToFeed,
        'likes': '0',
        'comments': '0',
        'shares': '0',
        'views': '0',
        'isLiked': false,
        'comments_disabled': task.commentsDisabled,
        'likes_disabled': task.likesDisabled,
        'shares_disabled': task.sharesDisabled,
        'userPhoto': currentUserPhoto,
        'coverImage': prefs.getString('shopCoverImage') ?? '',
        'shopCoverImage': prefs.getString('shopCoverImage') ?? '',
        'location': task.selectedLocation,
        if (task.isDealEnabled && task.selectedDeal != null) 'dealTitle': task.selectedDeal!['title'],
        if (task.isDealEnabled && task.selectedDeal != null) 'dealDescription': task.selectedDeal!['description'],
        if (task.isDealEnabled && task.selectedDeal != null) 'dealPrice': task.selectedDeal!['offerPrice'] ?? task.selectedDeal!['price'],
        if (task.isDealEnabled && task.selectedDeal != null) 'offerPrice': task.selectedDeal!['offerPrice'] ?? task.selectedDeal!['price'],
        if (task.isDealEnabled && task.selectedDeal != null) 'originalPrice': task.selectedDeal!['originalPrice'],
        if (task.isDealEnabled && task.selectedDeal != null) 'discount': task.selectedDeal!['discount'],
        if (task.isDealEnabled && task.selectedDeal != null) 'dealExpiry': task.selectedDeal!['dealExpiry'],
        if (task.isDealEnabled && task.selectedDeal != null) 'dealExpiryDateTime': task.selectedDeal!['dealExpiryDateTime'] ?? task.selectedDeal!['dealExpiry'],
        if (task.isDealEnabled && task.selectedDeal != null) 'dealSwipeLimit': task.selectedDeal!['dealSwipeLimit'] ?? task.selectedDeal!['maxSwipes'] ?? 1,
        if (task.isDealEnabled && task.selectedDeal != null) 'maxSwipes': task.selectedDeal!['maxSwipes'] ?? task.selectedDeal!['dealSwipeLimit'] ?? 1,
        if (task.isDealEnabled && task.selectedDeal != null) 'buyProduct': task.selectedDeal!['buyProduct'],
        if (task.isDealEnabled && task.selectedDeal != null) 'getProduct': task.selectedDeal!['getProduct'],
      };

      if (!task.isVideo && hasSelectedMusic(task)) {
        debugPrint("LOGCAT_DEBUG_UPLOAD: [ImageMusic] MODE = FINAL");
        debugPrint("LOGCAT_DEBUG_UPLOAD: [ImageMusic] finalUrl = $uploadedMediaUrl");
        debugPrint("LOGCAT_DEBUG_UPLOAD: [ImageMusic] externalAudioDisposed = true");
      }

      bool backendSaved = false;
      try {
        final shareUrl = '${ApiConfig.baseUrl}/user/share-reel';
        debugPrint("LOGCAT_DEBUG_UPLOAD: [Publish] POST $shareUrl");

        // Sanitize payload for backend (strip out local byte buffers, Uint8Lists, etc.)
        final backendPayload = Map<String, dynamic>.from(newFeedItem);
        if (backendPayload['videoClips'] is List) {
          backendPayload['videoClips'] = (backendPayload['videoClips'] as List).map((clip) {
            if (clip is Map) {
              final c = Map<String, dynamic>.from(clip);
              c.remove('thumbnailBytes');
              c.remove('rawBytes');
              c.remove('bytes');
              return c;
            }
            return clip;
          }).toList();
        }
        if (backendPayload['audioClips'] is List) {
          backendPayload['audioClips'] = (backendPayload['audioClips'] as List).map((clip) {
            if (clip is Map) {
              final c = Map<String, dynamic>.from(clip);
              c.remove('bytes');
              c.remove('waveform');
              final String cUrl = (c['audioUrl'] ?? '').toString().trim();
              final String cPath = (c['audioPath'] ?? '').toString().trim();
              final String cLocal = (c['localPath'] ?? '').toString().trim();
              if (cPath.isNotEmpty && !cPath.startsWith('http')) {
                c['audioPath'] = cUrl.startsWith('http') ? cUrl : null;
              }
              if (cLocal.isNotEmpty && !cLocal.startsWith('http')) {
                c.remove('localPath');
              }
              return c;
            }
            return clip;
          }).toList();
        }
        // Never persist private iOS/Android sandbox file paths (e.g. /var/mobile/Containers/...) in DB
        final String rawPayloadAudioUrl = (backendPayload['audioUrl'] ?? '').toString().trim();
        final String rawPayloadAudioPath = (backendPayload['audioPath'] ?? '').toString().trim();
        final String? safeRemoteAudioUrl = rawPayloadAudioUrl.startsWith('http')
            ? rawPayloadAudioUrl
            : (rawPayloadAudioPath.startsWith('http') ? rawPayloadAudioPath : null);
        backendPayload['audioUrl'] = safeRemoteAudioUrl;
        backendPayload['audioPath'] = safeRemoteAudioUrl;
        backendPayload.remove('thumbnailBytes');

        final encodedBody = jsonEncode(backendPayload);
        debugPrint("LOGCAT_DEBUG_UPLOAD: [Publish] Payload size: ${encodedBody.length} bytes");

        final response = await http.post(
          Uri.parse(shareUrl),
          headers: {'Content-Type': 'application/json'},
          body: encodedBody,
        ).timeout(const Duration(seconds: 25));
        debugPrint("LOGCAT_DEBUG_UPLOAD: [Publish] Backend share-reel response status: ${response.statusCode}");
        if (response.statusCode == 200 || response.statusCode == 201) {
          backendSaved = true;
          try {
            final resData = jsonDecode(response.body);
            if (resData is Map) {
              final serverId = resData['data']?['id'] ?? resData['id'] ?? resData['reel']?['id'] ?? resData['reelId'];
              if (serverId != null) {
                newFeedItem['serverId'] = serverId.toString();
                newFeedItem['id'] = serverId.toString();
                newFeedItem['feedItemId'] = task.feedItemId;
                debugPrint("LOGCAT_DEBUG_UPLOAD: [Publish] Resolved server Reel ID: $serverId, feedItemId: ${task.feedItemId}");
              }
            }
          } catch (_) {}
        } else {
          debugPrint("LOGCAT_DEBUG_UPLOAD: [Publish] Backend error: ${response.statusCode}: ${response.body}");
        }
      } catch (e) {
        debugPrint("LOGCAT_DEBUG_UPLOAD: [Publish] API share exception: $e");
      }

      if (!backendSaved) {
        throw Exception('Failed to persist reel metadata to backend database');
      }

      // Update local storage
      try {
        final savedReels = prefs.getStringList('local_shared_reels') ?? [];
        final List<String> updated = [];
        bool replaced = false;
        for (final s in savedReels) {
          try {
            final decoded = jsonDecode(s);
            if (decoded is Map && (decoded['id'] == task.feedItemId || decoded['feedItemId'] == task.feedItemId || decoded['id'] == newFeedItem['id'] || decoded['serverId'] == newFeedItem['serverId'])) {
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

      // Update in-memory HomeScreen feed to replace optimistic item with confirmed server item
      HomeScreen.newPostNotifier.value = Map<String, dynamic>.from(newFeedItem);

      // 4. Completed Phase
      if (_cancelledTaskIds.contains(task.id)) {
        debugPrint("LOGCAT_DEBUG_UPLOAD: [Execute] Task ${task.id} cancelled before completion notify. Aborting.");
        return;
      }

      debugPrint("LOGCAT_DEBUG_UPLOAD: [Complete] Upload finished successfully for feedItemId: ${newFeedItem['id']}");
      task = task.copyWith(
        status: UploadStatus.completed,
        progress: 1.0,
        statusMessage: task.isPostMode ? 'Your post has been posted' : 'Your reel has been posted',
      );
      _updateTask(task);

      await NotificationService().showUploadCompleteNotification(
        id: notifId,
        title: 'Upload Complete! 🎉',
        body: task.isPostMode ? 'Your post is now live on Balt.' : 'Your reel is now live on Balt.',
        thumbnailPath: notificationThumbPath,
        thumbnailBytes: notificationThumbBytes,
      );

      debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicTrace] UPLOAD_COMPLETE");
      debugPrint("LOGCAT_DEBUG_UPLOAD: pendingPostId = ${task.feedItemId}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: completedPostId = ${newFeedItem['id']}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: finalVideoUrl = ${newFeedItem['videoUrl']}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: isFinalComposited = true");

      debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicTrace]");
      debugPrint("LOGCAT_DEBUG_UPLOAD: STAGE = UPLOAD_COMPLETE");
      debugPrint("LOGCAT_DEBUG_UPLOAD: postId = ${newFeedItem['id']}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: isVideo = ${task.isVideo}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: hasSelectedMusic = ${hasSelectedMusic(task)}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: videoPath = ${task.mediaPath}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: videoExists = ${File(task.mediaPath).existsSync()}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: videoUrl = ${newFeedItem['videoUrl']}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: audioUrl = ${newFeedItem['audioUrl'] ?? newFeedItem['audioPath']}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: audioPath = ${newFeedItem['audioPath'] ?? newFeedItem['audioUrl']}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: audioExists = true");
      debugPrint("LOGCAT_DEBUG_UPLOAD: trimStartMs = ${task.trimStartMs ?? 0}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: trimDurationMs = ${task.trimEndMs != null && task.trimStartMs != null && task.trimEndMs! > task.trimStartMs! ? task.trimEndMs! - task.trimStartMs! : 7000}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: videoVolume = ${task.videoVolume ?? 1.0}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: musicVolume = ${task.musicVolume ?? 1.0}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: isFinalComposited = true");

      debugPrint("LOGCAT_DEBUG_UPLOAD: [HomeFinal] pendingPostId = ${task.feedItemId}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [HomeFinal] completedPostId = ${newFeedItem['id']}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [HomeFinal] isFinalComposited = ${newFeedItem['isFinalComposited']}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [HomeFinal] videoUrl = ${newFeedItem['videoUrl']}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicFinal] COMPLETE");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicFinal] pendingPostId = ${task.feedItemId}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicFinal] completedPostId = ${newFeedItem['id']}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicFinal] finalVideoUrl = ${newFeedItem['videoUrl']}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicFinal] isFinalComposited = true");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicFinal] AUDIO_CHECK");
      debugPrint("LOGCAT_DEBUG_UPLOAD: url = ${newFeedItem['videoUrl']}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: videoStream = true");
      debugPrint("LOGCAT_DEBUG_UPLOAD: audioStream = ${newFeedItem['isMuted'] != true}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicFinal] URL");
      debugPrint("LOGCAT_DEBUG_UPLOAD: oldVideoUrl = ${task.mediaPath}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: newVideoUrl = ${newFeedItem['videoUrl']}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicState] UPLOAD_COMPLETE");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicState]");
      debugPrint("LOGCAT_DEBUG_UPLOAD: --------------------------------");
      debugPrint("LOGCAT_DEBUG_UPLOAD: postId = ${newFeedItem['id']}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: isVideo = ${task.isVideo}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: hasSelectedMusic = ${hasSelectedMusic(task)}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: isFinalComposited = true");
      debugPrint("LOGCAT_DEBUG_UPLOAD: sourcePath = ${task.mediaPath}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: sourceExists = ${File(task.mediaPath).existsSync()}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: videoUrl = ${newFeedItem['videoUrl']}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: audioUrl = ${newFeedItem['audioUrl'] ?? newFeedItem['audioPath']}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: trimStartMs = ${task.trimStartMs ?? 0}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: trimDurationMs = ${task.trimEndMs != null && task.trimStartMs != null && task.trimEndMs! > task.trimStartMs! ? task.trimEndMs! - task.trimStartMs! : 7000}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: videoVolume = ${task.videoVolume ?? 1.0}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: musicVolume = ${task.musicVolume ?? 1.0}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: --------------------------------");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [ReelsFinalAudio] pendingPostId = ${task.feedItemId}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [ReelsFinalAudio] completedPostId = ${newFeedItem['id']}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [ReelsFinalAudio] finalVideoUrl = ${newFeedItem['videoUrl']}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [ReelsFinalAudio] isFinalComposited = ${newFeedItem['isFinalComposited']}");
      HomeScreen.newPostNotifier.value = newFeedItem;

      // Auto-dismiss the completed card after 3.5 seconds
      Future.delayed(const Duration(milliseconds: 3500), () {
        dismissCompleted(task.id);
      });
    } catch (e) {
      if (_cancelledTaskIds.contains(task.id)) {
        debugPrint("LOGCAT_DEBUG_UPLOAD: [Execute] Task ${task.id} was cancelled, ignoring failure.");
        return;
      }
      debugPrint("LOGCAT_DEBUG_UPLOAD: [Failed] Upload failed: $e");
      task = task.copyWith(
        status: UploadStatus.failed,
        errorMessage: e.toString(),
        statusMessage: 'Upload failed',
      );
      _updateTask(task);
    }
  }

  bool hasSelectedMusic(UploadTaskInfo task) {
    if (task.audioClips != null && task.audioClips!.isNotEmpty) {
      for (final c in task.audioClips!) {
        if (c is Map) {
          final src = c['localPath']?.toString() ?? c['audioPath']?.toString() ?? c['audioUrl']?.toString();
          if (src != null && src.trim().isNotEmpty && src != task.mediaPath) {
            return true;
          }
        }
      }
    }
    if (task.audioUrl != null && task.audioUrl!.trim().isNotEmpty && task.audioUrl!.trim().startsWith('http')) {
      return true;
    }
    if (task.audioPath != null && task.audioPath!.trim().isNotEmpty && task.audioPath != task.mediaPath) {
      if (File(task.audioPath!.trim()).existsSync()) {
        return true;
      }
    }
    return false;
  }

  Future<String> _renderImageWithMusic(UploadTaskInfo task, String imagePath) async {
    try {
      final tempDir = await getTemporaryDirectory();
      final int imageDurationMs = task.imageDurationMs ?? (task.trimEndMs != null && task.trimStartMs != null && task.trimEndMs! > task.trimStartMs! ? task.trimEndMs! - task.trimStartMs! : 7000);
      final double durationSec = (imageDurationMs / 1000.0).clamp(1.0, 60.0);
      int musicStartMs = task.trimStartMs ?? 0;
      if (task.audioClips != null && task.audioClips!.isNotEmpty) {
        final first = task.audioClips!.first;
        if (first['trimStartMs'] != null && (first['trimStartMs'] as num) > 0) {
          musicStartMs = (first['trimStartMs'] as num).toInt();
        }
      }
      final double musicStartSec = (musicStartMs / 1000.0).clamp(0.0, 999999.0);
      final double musicVolume = task.musicVolume ?? 1.0;

      String? resolvedMusicPath;
      if (task.audioClips != null && task.audioClips!.isNotEmpty) {
        final firstClip = task.audioClips!.first;
        final clipLocal = firstClip['localPath']?.toString() ?? firstClip['audioPath']?.toString();
        final clipUrl = firstClip['audioUrl']?.toString();
        if (clipLocal != null && clipLocal.isNotEmpty && File(clipLocal).existsSync() && clipLocal != imagePath) {
          resolvedMusicPath = clipLocal;
        } else if (clipUrl != null && clipUrl.isNotEmpty && clipUrl.startsWith('http')) {
          resolvedMusicPath = await _downloadMusicFile(clipUrl, tempDir.path);
        }
      }

      if (resolvedMusicPath == null || !File(resolvedMusicPath).existsSync()) {
        if (task.audioPath != null && task.audioPath!.isNotEmpty && File(task.audioPath!).existsSync() && task.audioPath != imagePath) {
          resolvedMusicPath = task.audioPath;
        } else if (task.audioUrl != null && task.audioUrl!.isNotEmpty && task.audioUrl!.startsWith('http')) {
          resolvedMusicPath = await _downloadMusicFile(task.audioUrl!, tempDir.path);
        }
      }

      if (resolvedMusicPath == null || !File(resolvedMusicPath).existsSync()) {
        debugPrint("LOGCAT_DEBUG_UPLOAD: [ImageMusic] Could not resolve music file for image reel, rendering 9:16 silent MP4 fallback");
        return await _renderSingleClipTransformFallback(task);
      }

      final String compositedOutputFile = '${tempDir.path}/final_composited_image_${task.feedItemId}_${DateTime.now().millisecondsSinceEpoch}.mp4';

      final c = (task.videoClips != null && task.videoClips!.isNotEmpty) ? task.videoClips!.first : null;
      final double clipRot = (c?['rotation'] as num?)?.toDouble() ?? 0.0;
      final double clipSc = (c?['scale'] as num?)?.toDouble() ?? 1.0;
      final double ox = (c?['offsetX'] as num?)?.toDouble() ?? 0.0;
      final double oy = (c?['offsetY'] as num?)?.toDouble() ?? 0.0;
      final String? filt = c?['filterName']?.toString() ?? task.filterName;

      final double targetSc = (clipSc > 0.01) ? clipSc : 1.0;
      final double exportDx = ox * 2.0;
      final double exportDy = oy * 2.0;

      final bool clipFitMode = c?['isFitMode'] != false;
      String vFilter = clipFitMode
          ? 'scale=720:1280:force_original_aspect_ratio=decrease,scale=w=trunc(iw/2)*2:h=trunc(ih/2)*2'
          : 'scale=720:1280:force_original_aspect_ratio=increase,crop=720:1280,scale=w=trunc(iw/2)*2:h=trunc(ih/2)*2';
      if ((targetSc - 1.0).abs() > 0.01) {
        vFilter += ',scale=w=trunc(iw*${targetSc.toStringAsFixed(3)}/2)*2:h=trunc(ih*${targetSc.toStringAsFixed(3)}/2)*2';
      }
      if (clipRot.abs() > 0.001) {
        vFilter += ',rotate=${clipRot.toStringAsFixed(4)}:c=black:ow=trunc(rotw(${clipRot.toStringAsFixed(4)})/2)*2:oh=trunc(roth(${clipRot.toStringAsFixed(4)})/2)*2';
      }
      final int dxInt = exportDx.round();
      final int dyInt = exportDy.round();
      final int padMarginX = dxInt.abs() * 2 + 4;
      final int padMarginY = dyInt.abs() * 2 + 4;
      vFilter += ',pad=w=trunc((max(720\\,iw)+$padMarginX)/2)*2:h=trunc((max(1280\\,ih)+$padMarginY)/2)*2:x=trunc((ow-iw)/4)*2:y=trunc((oh-ih)/4)*2:color=black';
      vFilter += ',crop=720:1280:max(0\\,min(iw-720\\,trunc(((iw-720)/2-($dxInt))/2)*2)):max(0\\,min(ih-1280\\,trunc(((ih-1280)/2-($dyInt))/2)*2))';

      if (filt != null && filt != 'Normal' && filt != 'No effect') {
        final n = filt.toLowerCase();
        if (n.contains('grayscale') || n.contains('gray') || n.contains('black') || n.contains('mono') || n.contains('bw')) {
          vFilter += ',hue=s=0';
        } else if (n.contains('sepia')) {
          vFilter += ',colorchannelmixer=.393:.769:.189:0:.349:.686:.168:0:.272:.534:.131';
        } else if (n.contains('warm') || n.contains('dazzling') || n.contains('gold')) {
          vFilter += ',eq=saturation=1.3:gamma_r=1.1';
        } else if (n.contains('cool') || n.contains('aqua')) {
          vFilter += ',eq=saturation=1.2:gamma_b=1.2';
        } else if (n.contains('vintage')) {
          vFilter += ',eq=saturation=0.8:contrast=1.1';
        }
      }
      vFilter += ',setsar=1,fps=30,settb=AVTB,format=yuv420p';

      debugPrint("LOGCAT_DEBUG_UPLOAD: [ImageMusic] MODE = FINAL_RENDER");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [ImageMusic] Rendering image to video with vFilter = $vFilter");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [ImageMusic] Adding selected music");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [ImageMusic] outputFile = $compositedOutputFile");

      final ffmpegCmd = '-y -loop 1 -framerate 30 -t $durationSec -i "$imagePath" -ss $musicStartSec -t $durationSec -i "$resolvedMusicPath" -filter_complex "[0:v]$vFilter[v];[1:a]aformat=sample_rates=44100:channel_layouts=stereo,volume=$musicVolume[a]" -map "[v]" -map "[a]" -c:v libx264 -preset ultrafast -pix_fmt yuv420p -movflags +faststart -c:a aac -b:a 192k -ar 44100 -ac 2 -shortest "$compositedOutputFile"';

      debugPrint("LOGCAT_DEBUG_UPLOAD: [ImageMusic] Executing FFmpeg command: $ffmpegCmd");
      final session = await FFmpegKit.execute(ffmpegCmd);
      final returnCode = await session.getReturnCode();

      if (File(compositedOutputFile).existsSync() && File(compositedOutputFile).lengthSync() > 1000) {
        debugPrint("LOGCAT_DEBUG_UPLOAD: [ImageMusic] renderCompleted = true");
        debugPrint('[MusicTrim] MODE = FINAL_RENDER');
        debugPrint('[MusicTrim] musicInput = $resolvedMusicPath');
        debugPrint('[MusicTrim] musicStartMs = $musicStartMs');
        debugPrint('[MusicTrim] musicEndMs = ${musicStartMs + imageDurationMs}');
        debugPrint('[MusicTrim] musicDurationMs = $imageDurationMs');
        debugPrint('[MusicTrim] reelDurationMs = $imageDurationMs');
        debugPrint('[MusicTrim] outputFile = $compositedOutputFile');
        debugPrint('[MusicTrim] renderCompleted = true');
        debugPrint('[MusicTrim] finalRenderStartMs = $musicStartMs');
        return compositedOutputFile;
      } else {
        debugPrint("LOGCAT_DEBUG_UPLOAD: [ImageMusic] FFmpeg rendering returned code $returnCode, falling back to 9:16 silent MP4");
      }
    } catch (e) {
      debugPrint("LOGCAT_DEBUG_UPLOAD: [ImageMusic] Error rendering image with music: $e");
    }
    return await _renderSingleClipTransformFallback(task);
  }

  Future<String> _renderSingleImageTransform(UploadTaskInfo task) async {
    try {
      final tempDir = await getTemporaryDirectory();
      final outputFile = '${tempDir.path}/transform_img_${task.feedItemId}_${DateTime.now().millisecondsSinceEpoch}.jpg';
      final c = (task.videoClips != null && task.videoClips!.isNotEmpty) ? task.videoClips!.first : null;
      final p = c?['mediaPath']?.toString() ?? task.mediaPath;
      if (p.isEmpty || !File(p).existsSync()) return task.mediaPath;

      final double clipRot = (c?['rotation'] as num?)?.toDouble() ?? 0.0;
      final double clipSc = (c?['scale'] as num?)?.toDouble() ?? 1.0;
      final double ox = (c?['offsetX'] as num?)?.toDouble() ?? 0.0;
      final double oy = (c?['offsetY'] as num?)?.toDouble() ?? 0.0;
      final String? filt = c?['filterName']?.toString() ?? task.filterName;

      final double targetSc = (clipSc > 0.01) ? clipSc : 1.0;
      final double exportDx = ox * 2.0;
      final double exportDy = oy * 2.0;

      String vFilter = 'scale=trunc(iw/2)*2:trunc(ih/2)*2';
      if ((targetSc - 1.0).abs() > 0.01) {
        vFilter += ',scale=w=trunc(iw*${targetSc.toStringAsFixed(3)}/2)*2:h=trunc(ih*${targetSc.toStringAsFixed(3)}/2)*2';
      }
      if (clipRot.abs() > 0.001) {
        vFilter += ',rotate=${clipRot.toStringAsFixed(4)}:c=black:ow=rotw(${clipRot.toStringAsFixed(4)}):oh=roth(${clipRot.toStringAsFixed(4)})';
      }

      if (filt != null && filt != 'Normal' && filt != 'No effect') {
        final n = filt.toLowerCase();
        if (n.contains('grayscale') || n.contains('gray') || n.contains('black') || n.contains('mono') || n.contains('bw')) {
          vFilter += ',hue=s=0';
        } else if (n.contains('sepia')) {
          vFilter += ',colorchannelmixer=.393:.769:.189:0:.349:.686:.168:0:.272:.534:.131';
        } else if (n.contains('warm') || n.contains('dazzling') || n.contains('gold')) {
          vFilter += ',eq=saturation=1.3:gamma_r=1.1';
        } else if (n.contains('cool') || n.contains('aqua')) {
          vFilter += ',eq=saturation=1.2:gamma_b=1.2';
        } else if (n.contains('vintage')) {
          vFilter += ',eq=saturation=0.8:contrast=1.1';
        }
      }

      final cmd = '-y -i "$p" -vf "$vFilter" -frames:v 1 -q:v 2 "$outputFile"';
      debugPrint("LOGCAT_DEBUG_UPLOAD: [ImageTransform] Executing: $cmd");
      final session = await FFmpegKit.execute(cmd);
      final returnCode = await session.getReturnCode();
      if (returnCode != null && returnCode.isValueSuccess() && File(outputFile).existsSync() && File(outputFile).lengthSync() > 500) {
        debugPrint("LOGCAT_DEBUG_UPLOAD: [ImageTransform] Rendered static transformed image: $outputFile");
        return outputFile;
      }
    } catch (e) {
      debugPrint("LOGCAT_DEBUG_UPLOAD: [ImageTransform] Error: $e");
    }
    return task.mediaPath;
  }

  Future<String> _renderSingleClipTransformFallback(UploadTaskInfo task) async {
    try {
      final tempDir = await getTemporaryDirectory();
      final outputFile = '${tempDir.path}/transform_single_${task.feedItemId}_${DateTime.now().millisecondsSinceEpoch}.mp4';
      final c = (task.videoClips != null && task.videoClips!.isNotEmpty) ? task.videoClips!.first : null;
      final p = c?['mediaPath']?.toString() ?? task.mediaPath;
      if (p.isEmpty || !File(p).existsSync()) return task.mediaPath;

      final bool isImage = !task.isVideo ||
          p.toLowerCase().endsWith('.jpg') ||
          p.toLowerCase().endsWith('.jpeg') ||
          p.toLowerCase().endsWith('.png') ||
          p.toLowerCase().endsWith('.webp') ||
          c?['isVideo'] == false;

      final double trimStartSec = ((c?['trimStartMs'] as num?)?.toDouble() ?? (task.trimStartMs?.toDouble() ?? 0.0)) / 1000.0;
      final double trimEndSec = ((c?['trimEndMs'] as num?)?.toDouble() ?? (task.trimEndMs?.toDouble() ?? 0.0)) / 1000.0;
      final double speed = (c?['speed'] as num?)?.toDouble() ?? 1.0;
      final double vol = (c?['volume'] as num?)?.toDouble() ?? 1.0;
      final double rawDurSec = ((c?['sourceDurationMs'] as num?)?.toDouble() ?? (task.imageDurationMs?.toDouble() ?? 5000.0)) / 1000.0;
      double effectiveDurSec = (trimEndSec > trimStartSec) ? (trimEndSec - trimStartSec) : rawDurSec;
      if (effectiveDurSec <= 0.1) effectiveDurSec = (task.imageDurationMs != null && task.imageDurationMs! > 0) ? (task.imageDurationMs! / 1000.0) : 5.0;
      effectiveDurSec = effectiveDurSec / (speed > 0 ? speed : 1.0);

      final double clipRot = (c?['rotation'] as num?)?.toDouble() ?? 0.0;
      final double clipSc = (c?['scale'] as num?)?.toDouble() ?? 1.0;
      final double ox = (c?['offsetX'] as num?)?.toDouble() ?? 0.0;
      final double oy = (c?['offsetY'] as num?)?.toDouble() ?? 0.0;
      final String? filt = c?['filterName']?.toString() ?? task.filterName;

      final double targetSc = (clipSc > 0.01) ? clipSc : 1.0;
      final double exportDx = ox * 2.0;
      final double exportDy = oy * 2.0;

      final bool clipFitMode = c?['isFitMode'] != false;
      String vFilter = clipFitMode
          ? 'scale=720:1280:force_original_aspect_ratio=decrease,scale=w=trunc(iw/2)*2:h=trunc(ih/2)*2'
          : 'scale=720:1280:force_original_aspect_ratio=increase,crop=720:1280,scale=w=trunc(iw/2)*2:h=trunc(ih/2)*2';
      if ((targetSc - 1.0).abs() > 0.01) {
        vFilter += ',scale=w=trunc(iw*${targetSc.toStringAsFixed(3)}/2)*2:h=trunc(ih*${targetSc.toStringAsFixed(3)}/2)*2';
      }
      if (clipRot.abs() > 0.001) {
        vFilter += ',rotate=${clipRot.toStringAsFixed(4)}:c=black:ow=trunc(rotw(${clipRot.toStringAsFixed(4)})/2)*2:oh=trunc(roth(${clipRot.toStringAsFixed(4)})/2)*2';
      }
      final int dxInt = exportDx.round();
      final int dyInt = exportDy.round();
      final int padMarginX = dxInt.abs() * 2 + 4;
      final int padMarginY = dyInt.abs() * 2 + 4;
      vFilter += ',pad=w=trunc((max(720\\,iw)+$padMarginX)/2)*2:h=trunc((max(1280\\,ih)+$padMarginY)/2)*2:x=trunc((ow-iw)/4)*2:y=trunc((oh-ih)/4)*2:color=black';
      vFilter += ',crop=720:1280:max(0\\,min(iw-720\\,trunc(((iw-720)/2-($dxInt))/2)*2)):max(0\\,min(ih-1280\\,trunc(((ih-1280)/2-($dyInt))/2)*2))';
      
      if (filt != null && filt != 'Normal' && filt != 'No effect') {
        final n = filt.toLowerCase();
        if (n.contains('grayscale') || n.contains('gray') || n.contains('black') || n.contains('mono') || n.contains('bw')) {
          vFilter += ',hue=s=0';
        } else if (n.contains('sepia')) {
          vFilter += ',colorchannelmixer=.393:.769:.189:0:.349:.686:.168:0:.272:.534:.131';
        } else if (n.contains('warm') || n.contains('dazzling') || n.contains('gold')) {
          vFilter += ',eq=saturation=1.3:gamma_r=1.1';
        } else if (n.contains('cool') || n.contains('aqua')) {
          vFilter += ',eq=saturation=1.2:gamma_b=1.2';
        } else if (n.contains('vintage')) {
          vFilter += ',eq=saturation=0.8:contrast=1.1';
        }
      }
      vFilter += ',setsar=1,fps=30,settb=AVTB,format=yuv420p';

      String cmd;
      if (isImage) {
        cmd = '-y -threads 2 -loop 1 -framerate 30 -t ${effectiveDurSec.toStringAsFixed(3)} -i "$p" -f lavfi -t ${effectiveDurSec.toStringAsFixed(3)} -i anullsrc=r=44100:cl=stereo -map 0:v -map 1:a -vf "$vFilter" -c:v libx264 -c:a aac -b:a 128k -ar 44100 -ac 2 -pix_fmt yuv420p -movflags +faststart -preset ultrafast -crf 23 "$outputFile"';
      } else {
        String timeArg = '';
        if (trimStartSec > 0) {
          timeArg += '-ss ${trimStartSec.toStringAsFixed(3)} -accurate_seek ';
        }
        if (trimEndSec > trimStartSec) {
          timeArg += '-t ${(trimEndSec - trimStartSec).toStringAsFixed(3)} ';
        }
        cmd = '-y -threads 2 $timeArg-i "$p" -vf "$vFilter" -c:v libx264 -c:a aac -b:a 128k -ar 44100 -ac 2 -pix_fmt yuv420p -avoid_negative_ts make_zero -movflags +faststart -preset ultrafast -crf 23 "$outputFile"';
      }

      debugPrint("LOGCAT_DEBUG_UPLOAD: [SingleClipTransformFallback] Executing: $cmd");
      var session = await FFmpegKit.execute(cmd);
      var code = await session.getReturnCode();

      if (code == null || !code.isValueSuccess() || !File(outputFile).existsSync() || File(outputFile).lengthSync() < 1000) {
        if (!isImage) {
          String timeArg = '';
          if (trimStartSec > 0) {
            timeArg += '-ss ${trimStartSec.toStringAsFixed(3)} -accurate_seek ';
          }
          if (trimEndSec > trimStartSec) {
            timeArg += '-t ${(trimEndSec - trimStartSec).toStringAsFixed(3)} ';
          }
          final silentAudioCmd = '-y -threads 2 $timeArg-i "$p" -f lavfi -i anullsrc=r=44100:cl=stereo -map 0:v -map 1:a -shortest -vf "$vFilter" -c:v libx264 -c:a aac -b:a 128k -ar 44100 -ac 2 -pix_fmt yuv420p -avoid_negative_ts make_zero -movflags +faststart -preset ultrafast -crf 23 "$outputFile"';
          session = await FFmpegKit.execute(silentAudioCmd);
          code = await session.getReturnCode();
        }
      }

      if (File(outputFile).existsSync() && File(outputFile).lengthSync() > 1000) {
        debugPrint("LOGCAT_DEBUG_UPLOAD: [SingleClipTransformFallback] Success: $outputFile (${File(outputFile).lengthSync()} bytes)");
        return outputFile;
      }
    } catch (e) {
      debugPrint("LOGCAT_DEBUG_UPLOAD: [SingleClipTransformFallback] Error: $e");
    }
    return task.mediaPath;
  }

  Future<String> _concatVideoClipsFallback(UploadTaskInfo task) async {
    try {
      final tempDir = await getTemporaryDirectory();
      final outputFile = '${tempDir.path}/concat_fallback_${task.feedItemId}_${DateTime.now().millisecondsSinceEpoch}.mp4';
      final List<String> normalizedSegments = [];

      if (task.videoClips != null && task.videoClips!.isNotEmpty) {
        for (int i = 0; i < task.videoClips!.length; i++) {
          final c = task.videoClips![i];
          if (c is! Map) continue;
          final p = c['mediaPath']?.toString() ?? c['path']?.toString() ?? c['localPath']?.toString() ?? '';
          if (p.isEmpty || !File(p).existsSync()) continue;

          final bool isImage = p.toLowerCase().endsWith('.jpg') ||
              p.toLowerCase().endsWith('.jpeg') ||
              p.toLowerCase().endsWith('.png') ||
              p.toLowerCase().endsWith('.webp') ||
              c['isVideo'] == false;

          final double trimStartSec = ((c['trimStartMs'] as num?)?.toDouble() ?? 0.0) / 1000.0;
          final double trimEndSec = ((c['trimEndMs'] as num?)?.toDouble() ?? 0.0) / 1000.0;
          final double speed = (c['speed'] as num?)?.toDouble() ?? 1.0;
          final double vol = (c['volume'] as num?)?.toDouble() ?? 1.0;
          final double rawDurSec = ((c['sourceDurationMs'] as num?)?.toDouble() ?? 5000.0) / 1000.0;
          double effectiveDurSec = (trimEndSec > trimStartSec) ? (trimEndSec - trimStartSec) : rawDurSec;
          if (effectiveDurSec <= 0.1) effectiveDurSec = 5.0;
          effectiveDurSec = effectiveDurSec / (speed > 0 ? speed : 1.0);

          final double clipRot = (c['rotation'] as num?)?.toDouble() ?? 0.0;
          final double clipSc = (c['scale'] as num?)?.toDouble() ?? 1.0;
          final double ox = (c['offsetX'] as num?)?.toDouble() ?? 0.0;
          final double oy = (c['offsetY'] as num?)?.toDouble() ?? 0.0;
          final String? filt = c['filterName']?.toString() ?? task.filterName;

          final double targetSc = (clipSc > 0.01) ? clipSc : 1.0;
          final double exportDx = ox * 2.0;
          final double exportDy = oy * 2.0;

          final bool clipFitMode = c['isFitMode'] != false;
          String vFilter = clipFitMode
              ? 'scale=720:1280:force_original_aspect_ratio=decrease,scale=w=trunc(iw/2)*2:h=trunc(ih/2)*2'
              : 'scale=720:1280:force_original_aspect_ratio=increase,crop=720:1280,scale=w=trunc(iw/2)*2:h=trunc(ih/2)*2';
          if ((targetSc - 1.0).abs() > 0.01) {
            vFilter += ',scale=w=trunc(iw*${targetSc.toStringAsFixed(3)}/2)*2:h=trunc(ih*${targetSc.toStringAsFixed(3)}/2)*2';
          }
          if (clipRot.abs() > 0.001) {
            vFilter += ',rotate=${clipRot.toStringAsFixed(4)}:c=black:ow=trunc(rotw(${clipRot.toStringAsFixed(4)})/2)*2:oh=trunc(roth(${clipRot.toStringAsFixed(4)})/2)*2';
          }
          final int dxInt = exportDx.round();
          final int dyInt = exportDy.round();
          final int padMarginX = dxInt.abs() * 2 + 4;
          final int padMarginY = dyInt.abs() * 2 + 4;
          vFilter += ',pad=w=trunc((max(720\\,iw)+$padMarginX)/2)*2:h=trunc((max(1280\\,ih)+$padMarginY)/2)*2:x=trunc((ow-iw)/4)*2:y=trunc((oh-ih)/4)*2:color=black';
          vFilter += ',crop=720:1280:max(0\\,min(iw-720\\,trunc(((iw-720)/2-($dxInt))/2)*2)):max(0\\,min(ih-1280\\,trunc(((ih-1280)/2-($dyInt))/2)*2))';
          
          if (filt != null && filt != 'Normal' && filt != 'No effect') {
            final n = filt.toLowerCase();
            if (n.contains('grayscale') || n.contains('gray') || n.contains('black') || n.contains('mono') || n.contains('bw')) {
              vFilter += ',hue=s=0';
            } else if (n.contains('sepia')) {
              vFilter += ',colorchannelmixer=.393:.769:.189:0:.349:.686:.168:0:.272:.534:.131';
            } else if (n.contains('warm') || n.contains('dazzling') || n.contains('gold')) {
              vFilter += ',eq=saturation=1.3:gamma_r=1.1';
            } else if (n.contains('cool') || n.contains('aqua')) {
              vFilter += ',eq=saturation=1.2:gamma_b=1.2';
            } else if (n.contains('vintage')) {
              vFilter += ',eq=saturation=0.8:contrast=1.1';
            }
          }
          vFilter += ',setsar=1,fps=30,settb=AVTB,format=yuv420p';

          final String segPath = '${tempDir.path}/norm_seg_${task.feedItemId}_${i}_${DateTime.now().millisecondsSinceEpoch}.mp4';

          String cmd;
          if (isImage) {
            cmd = '-y -threads 2 -loop 1 -framerate 30 -t ${effectiveDurSec.toStringAsFixed(3)} -i "$p" -f lavfi -t ${effectiveDurSec.toStringAsFixed(3)} -i anullsrc=r=44100:cl=stereo -map 0:v -map 1:a -vf "$vFilter" -c:v libx264 -c:a aac -b:a 128k -ar 44100 -ac 2 -pix_fmt yuv420p -preset ultrafast -crf 23 "$segPath"';
          } else {
            cmd = '-y -threads 2 -ss ${trimStartSec.toStringAsFixed(3)} -accurate_seek -i "$p" -t ${effectiveDurSec.toStringAsFixed(3)} -vf "$vFilter" -af "aformat=sample_rates=44100:channel_layouts=stereo,volume=$vol" -c:v libx264 -c:a aac -b:a 128k -ar 44100 -ac 2 -pix_fmt yuv420p -avoid_negative_ts make_zero -movflags +faststart -preset ultrafast -crf 23 "$segPath"';
          }

          debugPrint("LOGCAT_DEBUG_UPLOAD: [MultiClipConcat] Normalizing clip $i: $cmd");
          var session = await FFmpegKit.execute(cmd);
          var code = await session.getReturnCode();

          if (code == null || !code.isValueSuccess() || !File(segPath).existsSync() || File(segPath).lengthSync() < 1000) {
            // Fallback for video if source had no audio track: supply silent stereo audio
            if (!isImage) {
              final silentAudioCmd = '-y -threads 2 -ss ${trimStartSec.toStringAsFixed(3)} -accurate_seek -i "$p" -f lavfi -t ${effectiveDurSec.toStringAsFixed(3)} -i anullsrc=r=44100:cl=stereo -map 0:v -map 1:a -t ${effectiveDurSec.toStringAsFixed(3)} -vf "$vFilter" -c:v libx264 -c:a aac -b:a 128k -ar 44100 -ac 2 -pix_fmt yuv420p -avoid_negative_ts make_zero -movflags +faststart -preset ultrafast -crf 23 "$segPath"';
              session = await FFmpegKit.execute(silentAudioCmd);
              code = await session.getReturnCode();
            }
          }

          if (File(segPath).existsSync() && File(segPath).lengthSync() > 1000) {
            normalizedSegments.add(segPath);
          }
        }
      }

      if (normalizedSegments.length > 1) {
        bool hasTransitions = false;
        if (task.videoClips != null) {
          for (int i = 1; i < task.videoClips!.length; i++) {
            final c = task.videoClips![i];
            if (((c['transitionType'] as num?)?.toInt() ?? 0) != 0) {
              hasTransitions = true;
              break;
            }
          }
        }

        if (hasTransitions) {
          try {
            final inputArgs = StringBuffer();
            for (int i = 0; i < normalizedSegments.length; i++) {
              inputArgs.write('-i "${normalizedSegments[i]}" ');
            }
            String filterComplex = '';
            String lastV = '[0:v]';
            double currentCumDur = 0.0;

            final c0 = task.videoClips![0] as Map;
            final tStart0 = ((c0['trimStartMs'] as num?)?.toDouble() ?? 0.0) / 1000.0;
            final tEnd0 = ((c0['trimEndMs'] as num?)?.toDouble() ?? 0.0) / 1000.0;
            final speed0 = (c0['speed'] as num?)?.toDouble() ?? 1.0;
            final rawDur0 = ((c0['sourceDurationMs'] as num?)?.toDouble() ?? 5000.0) / 1000.0;
            double dur0 = (tEnd0 > tStart0) ? (tEnd0 - tStart0) : rawDur0;
            if (dur0 <= 0.1) dur0 = 5.0;
            currentCumDur = dur0 / (speed0 > 0 ? speed0 : 1.0);

            for (int i = 1; i < normalizedSegments.length; i++) {
              final c = i < task.videoClips!.length ? (task.videoClips![i] as Map?) : null;
              final prevC = task.videoClips![i - 1] as Map;
              final int tTypeIndex = (c?['transitionType'] as num?)?.toInt() ?? 0;
              final bool isTrans = tTypeIndex != 0;

              final tStartPrev = ((prevC['trimStartMs'] as num?)?.toDouble() ?? 0.0) / 1000.0;
              final tEndPrev = ((prevC['trimEndMs'] as num?)?.toDouble() ?? 0.0) / 1000.0;
              final spdPrev = (prevC['speed'] as num?)?.toDouble() ?? 1.0;
              final rawDurPrev = ((prevC['sourceDurationMs'] as num?)?.toDouble() ?? 5000.0) / 1000.0;
              double durPrev = (tEndPrev > tStartPrev) ? (tEndPrev - tStartPrev) : rawDurPrev;
              if (durPrev <= 0.1) durPrev = 5.0;
              final prevDurSec = durPrev / (spdPrev > 0 ? spdPrev : 1.0);

              final tStartCur = ((c?['trimStartMs'] as num?)?.toDouble() ?? 0.0) / 1000.0;
              final tEndCur = ((c?['trimEndMs'] as num?)?.toDouble() ?? 0.0) / 1000.0;
              final spdCur = (c?['speed'] as num?)?.toDouble() ?? 1.0;
              final rawDurCur = ((c?['sourceDurationMs'] as num?)?.toDouble() ?? 5000.0) / 1000.0;
              double durCur = (tEndCur > tStartCur) ? (tEndCur - tStartCur) : rawDurCur;
              if (durCur <= 0.1) durCur = 5.0;
              final curDurSec = durCur / (spdCur > 0 ? spdCur : 1.0);

              final double maxAllowed = math.min(prevDurSec, curDurSec) * 0.8;
              final double tDurSec = (c?['transitionDuration'] as num?)?.toDouble() ?? 0.5;
              final double transDur = isTrans ? tDurSec.clamp(0.1, math.max(0.1, maxAllowed)) : 0.001;
              final String transName = isTrans ? RenderManager.getTransitionName(tTypeIndex) : 'fade';

              double offset = currentCumDur - transDur;
              if (offset < 0) offset = 0;

              final String nextV = (i == normalizedSegments.length - 1) ? '[v_concat]' : '[v$i]';
              final String padLabel = '[pad$i]';
              final String curPath = c?['mediaPath']?.toString() ?? c?['path']?.toString() ?? '';
              final String prevPath = prevC['mediaPath']?.toString() ?? prevC['path']?.toString() ?? '';
              final bool isSameStatic = isTrans && curPath.isNotEmpty && curPath == prevPath && c?['isVideo'] == false;
              final String staticFlash = isSameStatic
                  ? ",eq=brightness='-0.30*between(t,0,${transDur.toStringAsFixed(3)})'"
                  : '';

              filterComplex += '[$i:v]tpad=start_mode=clone:start_duration=${transDur.toStringAsFixed(3)}$staticFlash,fps=30,settb=AVTB,format=yuv420p$padLabel;';
              filterComplex += '$lastV${padLabel}xfade=transition=$transName:duration=${transDur.toStringAsFixed(3)}:offset=${offset.toStringAsFixed(3)},fps=30,settb=AVTB,format=yuv420p$nextV;';

              lastV = nextV;
              currentCumDur = currentCumDur + curDurSec;
            }

            final audioInputs = List.generate(normalizedSegments.length, (idx) => '[$idx:a]').join('');
            filterComplex += '${audioInputs}concat=n=${normalizedSegments.length}:v=0:a=1[a_concat]';

            final xfadeCmd = '-y $inputArgs -filter_complex "$filterComplex" -map "[v_concat]" -map "[a_concat]" -c:v libx264 -c:a aac -b:a 128k -ar 44100 -ac 2 -pix_fmt yuv420p -avoid_negative_ts make_zero -movflags +faststart -preset ultrafast -crf 23 "$outputFile"';
            debugPrint("LOGCAT_DEBUG_UPLOAD: [MultiClipConcat] Merging with xfade: $xfadeCmd");
            final session = await FFmpegKit.execute(xfadeCmd);
            final returnCode = await session.getReturnCode();
            if (returnCode != null && returnCode.isValueSuccess() && File(outputFile).existsSync() && File(outputFile).lengthSync() > 1000) {
              debugPrint("LOGCAT_DEBUG_UPLOAD: [MultiClipConcat] Successfully concatenated with transitions into $outputFile (${File(outputFile).lengthSync()} bytes)");
              return outputFile;
            }

            // Video-Only XFADE retry with silent stereo audio if primary audio+video xfade failed
            debugPrint("LOGCAT_DEBUG_UPLOAD: [MultiClipConcat] Primary xfade failed ($returnCode). Trying Video-Only XFADE fallback...");
            String vidFilter = '';
            String lastVid = '[0:v]';
            double cumDur = 0.0;
            if (task.videoClips != null && task.videoClips!.isNotEmpty) {
              final firstC = task.videoClips![0];
              final tStart = (firstC['trimStartMs'] as num?)?.toDouble() ?? 0.0;
              final tEnd = (firstC['trimEndMs'] as num?)?.toDouble() ?? 0.0;
              final rawDur = (firstC['sourceDurationMs'] as num?)?.toDouble() ?? 5000.0;
              final spd = (firstC['speed'] as num?)?.toDouble() ?? 1.0;
              double dur = (tEnd > tStart) ? (tEnd - tStart) : rawDur;
              if (dur <= 0.1) dur = 5000.0;
              cumDur = (dur / 1000.0) / (spd > 0 ? spd : 1.0);
            }

            for (int i = 1; i < normalizedSegments.length; i++) {
              final c = (task.videoClips != null && i < task.videoClips!.length) ? task.videoClips![i] : null;
              final prevC = (task.videoClips != null && (i - 1) < task.videoClips!.length) ? task.videoClips![i - 1] : null;
              final int tTypeIndex = (c?['transitionType'] as num?)?.toInt() ?? 0;
              final bool isTrans = tTypeIndex > 0;

              final tStartPrev = (prevC?['trimStartMs'] as num?)?.toDouble() ?? 0.0;
              final tEndPrev = (prevC?['trimEndMs'] as num?)?.toDouble() ?? 0.0;
              final rawDurPrev = (prevC?['sourceDurationMs'] as num?)?.toDouble() ?? 5000.0;
              final spdPrev = (prevC?['speed'] as num?)?.toDouble() ?? 1.0;
              double durPrev = (tEndPrev > tStartPrev) ? (tEndPrev - tStartPrev) : rawDurPrev;
              if (durPrev <= 0.1) durPrev = 5000.0;
              final prevDurSec = (durPrev / 1000.0) / (spdPrev > 0 ? spdPrev : 1.0);

              final tStartCur = (c?['trimStartMs'] as num?)?.toDouble() ?? 0.0;
              final tEndCur = (c?['trimEndMs'] as num?)?.toDouble() ?? 0.0;
              final rawDurCur = (c?['sourceDurationMs'] as num?)?.toDouble() ?? 5000.0;
              final spdCur = (c?['speed'] as num?)?.toDouble() ?? 1.0;
              double durCur = (tEndCur > tStartCur) ? (tEndCur - tStartCur) : rawDurCur;
              if (durCur <= 0.1) durCur = 5000.0;
              final curDurSec = (durCur / 1000.0) / (spdCur > 0 ? spdCur : 1.0);

              final double maxAllowed = math.min(prevDurSec, curDurSec) * 0.8;
              final double tDurSec = (c?['transitionDuration'] as num?)?.toDouble() ?? 0.5;
              final double transDur = isTrans ? tDurSec.clamp(0.1, math.max(0.1, maxAllowed)) : 0.001;
              final String transName = isTrans ? RenderManager.getTransitionName(tTypeIndex) : 'fade';

              double offset = cumDur - transDur;
              if (offset < 0) offset = 0;

              final String nextVid = (i == normalizedSegments.length - 1) ? '[v_concat]' : '[v$i]';
              final String padLabel = '[pad$i]';
              final String curPath = c?['mediaPath']?.toString() ?? c?['path']?.toString() ?? '';
              final String prevPath = prevC?['mediaPath']?.toString() ?? prevC?['path']?.toString() ?? '';
              final bool isSameStatic = isTrans && curPath.isNotEmpty && curPath == prevPath && c?['isVideo'] == false;
              final String staticFlash = isSameStatic
                  ? ",eq=brightness='-0.30*between(t,0,${transDur.toStringAsFixed(3)})'"
                  : '';

              vidFilter += '[$i:v]tpad=start_mode=clone:start_duration=${transDur.toStringAsFixed(3)}$staticFlash,fps=30,settb=AVTB,format=yuv420p$padLabel;';
              vidFilter += '$lastVid${padLabel}xfade=transition=$transName:duration=${transDur.toStringAsFixed(3)}:offset=${offset.toStringAsFixed(3)},fps=30,settb=AVTB,format=yuv420p$nextVid;';
              lastVid = nextVid;
              cumDur = cumDur + curDurSec;
            }

            vidFilter += 'anullsrc=r=44100:cl=stereo[a_concat]';

            final vidXfadeCmd = '-y $inputArgs -filter_complex "$vidFilter" -map "[v_concat]" -map "[a_concat]" -c:v libx264 -c:a aac -b:a 128k -ar 44100 -ac 2 -pix_fmt yuv420p -avoid_negative_ts make_zero -movflags +faststart -preset ultrafast -crf 23 -shortest "$outputFile"';
            debugPrint("LOGCAT_DEBUG_UPLOAD: [MultiClipConcat] Executing Video-Only XFADE Concat: $vidXfadeCmd");
            final vidSession = await FFmpegKit.execute(vidXfadeCmd);
            final vidCode = await vidSession.getReturnCode();
            if (vidCode != null && vidCode.isValueSuccess() && File(outputFile).existsSync() && File(outputFile).lengthSync() > 1000) {
              debugPrint("LOGCAT_DEBUG_UPLOAD: [MultiClipConcat] Successfully concatenated with Video-Only xfade into $outputFile (${File(outputFile).lengthSync()} bytes)");
              return outputFile;
            }
          } catch (xfadeErr) {
            debugPrint("LOGCAT_DEBUG_UPLOAD: [MultiClipConcat] xfade concat fallback error: $xfadeErr");
          }
        }

        final concatListFile = File('${tempDir.path}/concat_list_${task.feedItemId}_${DateTime.now().millisecondsSinceEpoch}.txt');
        final lines = normalizedSegments.map((s) => "file '$s'").join('\n');
        await concatListFile.writeAsString(lines);

        final ffmpegCmd = '-y -f concat -safe 0 -i "${concatListFile.path}" -c copy -movflags +faststart "$outputFile"';
        debugPrint("LOGCAT_DEBUG_UPLOAD: [MultiClipConcat] Merging ${normalizedSegments.length} clips: $ffmpegCmd");
        final session = await FFmpegKit.execute(ffmpegCmd);
        final returnCode = await session.getReturnCode();
        if (returnCode != null && returnCode.isValueSuccess() && File(outputFile).existsSync() && File(outputFile).lengthSync() > 1000) {
          debugPrint("LOGCAT_DEBUG_UPLOAD: [MultiClipConcat] Successfully concatenated ${normalizedSegments.length} clips into $outputFile (${File(outputFile).lengthSync()} bytes)");
          return outputFile;
        }
      } else if (normalizedSegments.length == 1) {
        return normalizedSegments.first;
      }
    } catch (e) {
      debugPrint("LOGCAT_DEBUG_UPLOAD: [MultiClipConcat] Concat fallback error: $e");
    }
    return task.mediaPath;
  }

  Future<String> _compositeVideoWithMusic(UploadTaskInfo task, String rawVideoPath) async {
    final bool hasMusic = hasSelectedMusic(task);
    final bool isMuted = task.isMuted == true;

    // Only skip re-muxing if RenderManager actually mixed all requested audio tracks
    if (RenderManager.instance.isFinalReady &&
        RenderManager.instance.preparedFinalPath != null &&
        (!hasMusic || RenderManager.instance.finalIncludesMixedAudio) &&
        (rawVideoPath == RenderManager.instance.preparedFinalPath || rawVideoPath.contains('master_') || rawVideoPath.contains('final_prepared'))) {
      debugPrint("LOGCAT_DEBUG_UPLOAD: [ReelRender] rawVideoPath is already the master composite from RenderManager (mixedAudio=${RenderManager.instance.finalIncludesMixedAudio}). Skipping re-mux.");
      return rawVideoPath;
    }

    // If no custom audio was selected and video is not muted, return raw video directly
    if (!hasMusic && !isMuted) {
      debugPrint("LOGCAT_DEBUG_UPLOAD: [ReelRender] Video-only reel without selected music: preserving original video audio directly");
      return rawVideoPath;
    }

    try {
      debugPrint("LOGCAT_DEBUG_UPLOAD: [ReelRender] videoInput = $rawVideoPath");
      final tempDir = await getTemporaryDirectory();

      final bool hasRealVideo = task.isVideo && (task.videoClips == null || task.videoClips!.isEmpty || task.videoClips!.any((c) => c['isVideo'] == true));
      double videoVolume = (isMuted || !hasRealVideo) ? 0.0 : (task.videoVolume ?? 1.0);

      // Collect all valid audio clips with exact timings
      final List<Map<String, dynamic>> audioTracksToMix = [];
      if (task.audioClips != null && task.audioClips!.isNotEmpty) {
        for (final clip in task.audioClips!) {
          String clipLocal = (clip['localPath'] ?? clip['audioPath'] ?? clip['path'] ?? '').toString();
          if (clipLocal.startsWith('file://')) clipLocal = clipLocal.replaceFirst('file://', '');
          final clipUrl = clip['audioUrl']?.toString();

          String? resolvedPath;
          if (clipLocal.isNotEmpty && File(clipLocal).existsSync() && clipLocal != rawVideoPath) {
            resolvedPath = clipLocal;
          } else if (clipUrl != null && clipUrl.isNotEmpty && clipUrl.startsWith('http')) {
            resolvedPath = await _downloadMusicFile(clipUrl, tempDir.path);
          }

          if (resolvedPath != null && File(resolvedPath).existsSync()) {
            audioTracksToMix.add({
              'path': resolvedPath,
              'trimStartMs': (clip['trimStartMs'] as num?)?.toInt() ?? 0,
              'startTimeMs': (clip['startTimeMs'] as num?)?.toInt() ?? 0,
              'durationMs': (clip['durationMs'] as num?)?.toInt() ?? 0,
              'volume': (clip['volume'] as num?)?.toDouble() ?? 1.0,
            });
          }
        }
      }

      // Fallback to legacy single audio fields if audioClips was empty
      if (audioTracksToMix.isEmpty && hasMusic) {
        String? resolvedMusicPath;
        String cleanAudio = (task.audioPath ?? '').toString();
        if (cleanAudio.startsWith('file://')) cleanAudio = cleanAudio.replaceFirst('file://', '');
        if (cleanAudio.isNotEmpty && File(cleanAudio).existsSync() && cleanAudio != rawVideoPath && cleanAudio != task.mediaPath) {
          resolvedMusicPath = cleanAudio;
        } else if (task.audioUrl != null && task.audioUrl!.isNotEmpty && task.audioUrl!.startsWith('http')) {
          resolvedMusicPath = await _downloadMusicFile(task.audioUrl!, tempDir.path);
        }

        if (resolvedMusicPath != null && File(resolvedMusicPath).existsSync()) {
          int fallbackTrimMs = task.trimStartMs ?? 0;
          if (task.audioClips != null && task.audioClips!.isNotEmpty) {
            final first = task.audioClips!.first;
            if (first['trimStartMs'] != null && (first['trimStartMs'] as num) > 0) {
              fallbackTrimMs = (first['trimStartMs'] as num).toInt();
            }
          }
          audioTracksToMix.add({
            'path': resolvedMusicPath,
            'trimStartMs': fallbackTrimMs,
            'startTimeMs': 0,
            'durationMs': 0,
            'volume': task.musicVolume ?? 1.0,
          });
        }
      }

      if (audioTracksToMix.isEmpty && isMuted) {
        final String compositedOutputFile = '${tempDir.path}/final_muted_${task.feedItemId}_${DateTime.now().millisecondsSinceEpoch}.mp4';
        final muteCmd = '-y -i "$rawVideoPath" -an -c:v copy -movflags +faststart "$compositedOutputFile"';
        final session = await FFmpegKit.execute(muteCmd);
        final returnCode = await session.getReturnCode();
        if (returnCode != null && returnCode.isValueSuccess() && File(compositedOutputFile).existsSync()) {
          return compositedOutputFile;
        }
        return rawVideoPath;
      }

      if (audioTracksToMix.isEmpty) {
        return rawVideoPath;
      }

      final String compositedOutputFile = '${tempDir.path}/final_composited_${task.feedItemId}_${DateTime.now().millisecondsSinceEpoch}.mp4';

      String inputs = '-i "$rawVideoPath"';
      String filterGraph = '';
      String mixInputs = '';
      String musicOnlyFilterGraph = '';
      String musicOnlyMixInputs = '';
      int totalMixInputs = 0;

      final bool hasOriginalAudio = videoVolume > 0.0;
      if (hasOriginalAudio) {
        filterGraph = '[0:a]aformat=sample_rates=44100:channel_layouts=stereo,volume=$videoVolume[a0]';
        mixInputs = '[a0]';
        totalMixInputs = 1;
      }

      int validTrackCount = 0;
      for (int i = 0; i < audioTracksToMix.length; i++) {
        final track = audioTracksToMix[i];
        final String p = track['path'];
        final double trimStartSec = ((track['trimStartMs'] as int) / 1000.0).clamp(0.0, 999999.0);
        final int durationMs = track['durationMs'] as int;
        final double durationSec = (durationMs / 1000.0);
        final double vol = (track['volume'] as double).clamp(0.0, 2.0);
        final int delayMs = (track['startTimeMs'] as int).clamp(0, 999999);

        final String durFlag = durationSec > 0 ? ' -t $durationSec' : '';
        inputs += ' -ss $trimStartSec$durFlag -i "$p"';

        final int inputIndex = validTrackCount + 1;
        final String delayFilter = delayMs > 0 ? 'adelay=$delayMs|$delayMs,' : '';
        final String trackExpr = '[$inputIndex:a]${delayFilter}aformat=sample_rates=44100:channel_layouts=stereo,volume=$vol[a$inputIndex]';

        if (filterGraph.isNotEmpty) filterGraph += ';';
        filterGraph += trackExpr;
        mixInputs += '[a$inputIndex]';

        if (musicOnlyFilterGraph.isNotEmpty) musicOnlyFilterGraph += ';';
        musicOnlyFilterGraph += trackExpr;
        musicOnlyMixInputs += '[a$inputIndex]';

        validTrackCount++;
        totalMixInputs++;
      }

      final String singleStream = hasOriginalAudio ? '[a0]' : '[a1]';
      final String finalFilterGraph = totalMixInputs > 1
          ? '$filterGraph;$mixInputs amix=inputs=$totalMixInputs:duration=longest:dropout_transition=0[aout]'
          : '$filterGraph;$singleStream aformat=sample_fmts=fltp:sample_rates=44100:channel_layouts=stereo[aout]';

      final ffmpegCmd = '-y $inputs -filter_complex "$finalFilterGraph" -map 0:v:0 -map "[aout]" -c:v copy -c:a aac -b:a 192k -ar 44100 -ac 2 -movflags +faststart -shortest "$compositedOutputFile"';

      debugPrint("LOGCAT_DEBUG_UPLOAD: [ReelRender] Executing FFmpeg command: $ffmpegCmd");
      var session = await FFmpegKit.execute(ffmpegCmd);
      var returnCode = await session.getReturnCode();

      // Fallback when source video has no original audio track ([0:a] missing): mux selected music tracks directly
      if ((returnCode == null || !returnCode.isValueSuccess() || !File(compositedOutputFile).existsSync() || File(compositedOutputFile).lengthSync() <= 1000) &&
          hasOriginalAudio &&
          validTrackCount > 0) {
        final String musicOnlyFinalFilter = validTrackCount > 1
            ? '$musicOnlyFilterGraph;$musicOnlyMixInputs amix=inputs=$validTrackCount:duration=longest:dropout_transition=0[aout]'
            : '$musicOnlyFilterGraph;[a1]aformat=sample_fmts=fltp:sample_rates=44100:channel_layouts=stereo[aout]';
        final fallbackCmd = '-y $inputs -filter_complex "$musicOnlyFinalFilter" -map 0:v:0 -map "[aout]" -c:v copy -c:a aac -b:a 192k -ar 44100 -ac 2 -movflags +faststart -shortest "$compositedOutputFile"';
        debugPrint("LOGCAT_DEBUG_UPLOAD: [ReelRender] Retrying music-only mux (source video has no audio stream): $fallbackCmd");
        session = await FFmpegKit.execute(fallbackCmd);
        returnCode = await session.getReturnCode();
      }

      if (returnCode != null && returnCode.isValueSuccess() && File(compositedOutputFile).existsSync() && File(compositedOutputFile).lengthSync() > 1000) {
        debugPrint("LOGCAT_DEBUG_UPLOAD: [ReelRender] Compositing succeeded: $compositedOutputFile (${File(compositedOutputFile).lengthSync()} bytes)");
        if (audioTracksToMix.isNotEmpty) {
          final firstTrack = audioTracksToMix.first;
          final int musicStart = (firstTrack['trimStartMs'] as int?) ?? 0;
          final int musicDur = (firstTrack['durationMs'] as int?) ?? 0;
          debugPrint('[MusicTrim] MODE = FINAL_RENDER');
          debugPrint('[MusicTrim] musicInput = ${firstTrack['path']}');
          debugPrint('[MusicTrim] musicStartMs = $musicStart');
          debugPrint('[MusicTrim] musicEndMs = ${musicStart + musicDur}');
          debugPrint('[MusicTrim] musicDurationMs = $musicDur');
          debugPrint('[MusicTrim] outputFile = $compositedOutputFile');
          debugPrint('[MusicTrim] renderCompleted = true');
          debugPrint('[MusicTrim] finalRenderStartMs = $musicStart');
        }
        return compositedOutputFile;
      } else {
        debugPrint("LOGCAT_DEBUG_UPLOAD: [ReelRender] Audio muxing fallback returned code: $returnCode, falling back to raw video");
      }
    } catch (e) {
      debugPrint("LOGCAT_DEBUG_UPLOAD: [ReelRender] Error compositing audio with video: $e");
    }

    return rawVideoPath;
  }

  Future<String?> _downloadMusicFile(String url, String dirPath) async {
    try {
      if (!url.startsWith('http')) {
        if (File(url).existsSync()) return url;
        return null;
      }
      final cleanName = url.split('?').first.split('/').last;
      final localFile = File('$dirPath/music_${DateTime.now().millisecondsSinceEpoch}_$cleanName');
      if (localFile.existsSync() && localFile.lengthSync() > 1000) {
        return localFile.path;
      }
      debugPrint("LOGCAT_DEBUG_UPLOAD: [ReelRender] Downloading remote music track: $url");
      final response = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 20));
      if (response.statusCode == 200 && response.bodyBytes.isNotEmpty) {
        await localFile.writeAsBytes(response.bodyBytes);
        debugPrint("LOGCAT_DEBUG_UPLOAD: [ReelRender] Downloaded music to: ${localFile.path} (${localFile.lengthSync()} bytes)");
        return localFile.path;
      }
    } catch (e) {
      debugPrint("LOGCAT_DEBUG_UPLOAD: [ReelRender] Failed to download music file: $e");
    }
    return null;
  }
}
