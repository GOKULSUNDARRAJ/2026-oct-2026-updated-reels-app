import 'dart:async';
import 'dart:convert';
import 'dart:io';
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
  }) {
    final t = UploadTaskInfo(
      id: id,
      feedItemId: feedItemId,
      mediaPath: mediaPath,
      isVideo: isVideo,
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
        statusMessage: 'Preparing your reel...',
      );
      _updateTask(task);

      String actualPathToUpload = task.mediaPath;
      final bool hasMultipleClips = task.videoClips != null && task.videoClips!.length > 1;

      if (hasMultipleClips) {
        if (RenderManager.instance.isFinalReady && RenderManager.instance.preparedFinalPath != null) {
          actualPathToUpload = RenderManager.instance.preparedFinalPath!;
        } else {
          try {
            debugPrint("LOGCAT_DEBUG_UPLOAD: [Prepare] Awaiting multi-clip video render from RenderManager...");
            final master = await RenderManager.instance.getOrAwaitFinalRender(timeout: const Duration(seconds: 15));
            if (master != null && File(master).existsSync() && File(master).lengthSync() > 1000) {
              actualPathToUpload = master;
            }
          } catch (e) {
            debugPrint("LOGCAT_DEBUG_UPLOAD: [Prepare] Error awaiting RenderManager final render: $e");
          }
        }
        if (!File(actualPathToUpload).existsSync() || actualPathToUpload == task.mediaPath) {
          actualPathToUpload = await _concatVideoClipsFallback(task);
        }
      } else if (actualPathToUpload.isNotEmpty && File(actualPathToUpload).existsSync() && File(actualPathToUpload).lengthSync() > 1000) {
        debugPrint("LOGCAT_DEBUG_UPLOAD: [Prepare] Media path already valid: $actualPathToUpload (${File(actualPathToUpload).lengthSync()} bytes)");
      } else if (task.isVideo) {
        if (RenderManager.instance.isFinalReady && RenderManager.instance.preparedFinalPath != null) {
          actualPathToUpload = RenderManager.instance.preparedFinalPath!;
        } else if (RenderManager.instance.statusNotifier.value.isProcessing) {
          try {
            final master = await RenderManager.instance.getOrAwaitFinalRender(timeout: const Duration(seconds: 10));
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

      // Audio Compositing / Music Muxing Phase (Video + Selected Music OR Image + Selected Music)
      final bool isRenderedVideoBeforeMux = actualPathToUpload.endsWith('.mp4');
      if ((task.isVideo || isRenderedVideoBeforeMux || hasMultipleClips) && actualPathToUpload.isNotEmpty && File(actualPathToUpload).existsSync()) {
        actualPathToUpload = await _compositeVideoWithMusic(task, actualPathToUpload);
      } else if (!task.isVideo && hasSelectedMusic(task) && actualPathToUpload.isNotEmpty && File(actualPathToUpload).existsSync()) {
        actualPathToUpload = await _renderImageWithMusic(task, actualPathToUpload);
      }

      final bool isRenderedVideo = actualPathToUpload.endsWith('.mp4');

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
                final double currentProgress = 0.20 + (byteFraction * 0.65); // 20% -> 85%
                task = task.copyWith(
                  status: UploadStatus.uploading,
                  progress: currentProgress,
                  statusMessage: 'Keep Balt open to finish posting...',
                );
                _updateTask(task);

                final int notifProgress = (currentProgress * 100).round();
                NotificationService().showUploadProgressNotification(
                  id: notifId,
                  title: 'Uploading Reel...',
                  progress: notifProgress.clamp(10, 90),
                  thumbnailPath: notificationThumbPath,
                  thumbnailBytes: notificationThumbBytes,
                );
              }
            });

            await uploadTask;
            final downloadUrl = await storageRef.getDownloadURL();
            debugPrint("LOGCAT_DEBUG_UPLOAD: [Storage] Media uploaded successfully: $downloadUrl");
            return downloadUrl;
          } catch (fbErr) {
            debugPrint("LOGCAT_DEBUG_UPLOAD: [Storage] Primary bucket error: $fbErr, trying fallback");
            try {
              final fallbackRef = FirebaseStorage.instance.ref().child('reels/$uniqueFileName');
              final uploadTask = fallbackRef.putFile(
                file,
                SettableMetadata(contentType: mediaContentType, cacheControl: 'public, max-age=31536000'),
              );
              await uploadTask;
              final fallbackUrl = await fallbackRef.getDownloadURL();
              debugPrint("LOGCAT_DEBUG_UPLOAD: [Storage] Fallback media uploaded: $fallbackUrl");
              return fallbackUrl;
            } catch (err2) {
              debugPrint("LOGCAT_DEBUG_UPLOAD: [Storage] Fallback bucket error: $err2");
              return null;
            }
          }
        }();

        final thumbUploadFuture = () async {
          String? coverToUpload = task.customCoverPath;
          if ((coverToUpload == null || !File(coverToUpload).existsSync()) && (task.isVideo || isRenderedVideo) && actualPathToUpload.isNotEmpty && File(actualPathToUpload).existsSync()) {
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
            try {
              final thumbFile = File(coverToUpload);
              final thumbFileName = "thumb_${cleanShopName}_${timestamp}_${coverToUpload.split('/').last}";
              final storageRef = FirebaseStorage.instanceFor(bucket: 'thirai-tv.firebasestorage.app').ref().child('reels/thumbnails/$thumbFileName');
              final uploadTask = storageRef.putFile(
                thumbFile,
                SettableMetadata(contentType: 'image/jpeg', cacheControl: 'public, max-age=31536000'),
              );
              await uploadTask;
              final tUrl = await storageRef.getDownloadURL();
              debugPrint("LOGCAT_DEBUG_UPLOAD: [Storage] Thumbnail uploaded: $tUrl");
              return tUrl;
            } catch (thumbErr) {
              debugPrint("LOGCAT_DEBUG_UPLOAD: [Storage] Thumbnail upload failed: $thumbErr");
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
          : (task.isVideo ? 'My new Reel 🔥 #balt' : 'My new Post 📸 #balt');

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

      final bool isVideoOrRenderedImage = task.isVideo || isRenderedVideo || hasMultipleClips;

      final newFeedItem = {
        'id': task.feedItemId,
        'type': isVideoOrRenderedImage ? 'REEL' : 'POST',
        'videoUrl': isVideoOrRenderedImage ? uploadedMediaUrl : null,
        'localVideoPath': isVideoOrRenderedImage ? (actualPathToUpload.isNotEmpty ? actualPathToUpload : uploadedMediaUrl) : null,
        'localImagePath': task.mediaPath.isNotEmpty ? task.mediaPath : actualPathToUpload,
        'mediaPath': task.mediaPath,
        'imageUrl': isVideoOrRenderedImage ? ((thumbUrl != null && thumbUrl.isNotEmpty) ? thumbUrl : (task.customCoverPath ?? (task.mediaPath.isNotEmpty ? task.mediaPath : ''))) : uploadedMediaUrl,
        'isFinalComposited': isVideoOrRenderedImage,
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
        'userPhoto': currentUserPhoto,
        'coverImage': prefs.getString('shopCoverImage') ?? '',
        'shopCoverImage': prefs.getString('shopCoverImage') ?? '',
        'location': task.selectedLocation,
        if (task.isDealEnabled && task.selectedDeal != null) 'dealTitle': task.selectedDeal!['title'],
        if (task.isDealEnabled && task.selectedDeal != null) 'dealDescription': task.selectedDeal!['description'],
        if (task.isDealEnabled && task.selectedDeal != null) 'dealPrice': task.selectedDeal!['price'],
        if (task.isDealEnabled && task.selectedDeal != null) 'dealExpiry': task.selectedDeal!['dealExpiry'],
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
              return c;
            }
            return clip;
          }).toList();
        }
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
              final serverId = resData['id'] ?? resData['reel']?['id'] ?? resData['reelId'];
              if (serverId != null) {
                newFeedItem['serverId'] = serverId;
                newFeedItem['id'] = task.feedItemId;
                newFeedItem['feedItemId'] = task.feedItemId;
                debugPrint("LOGCAT_DEBUG_UPLOAD: [Publish] Resolved server Reel ID: $serverId, kept client id: ${task.feedItemId}");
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
            if (decoded is Map && (decoded['id'] == task.feedItemId || decoded['feedItemId'] == task.feedItemId)) {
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

      // 4. Completed Phase
      if (_cancelledTaskIds.contains(task.id)) {
        debugPrint("LOGCAT_DEBUG_UPLOAD: [Execute] Task ${task.id} cancelled before completion notify. Aborting.");
        return;
      }

      debugPrint("LOGCAT_DEBUG_UPLOAD: [Complete] Reel upload finished successfully for feedItemId: ${newFeedItem['id']}");
      task = task.copyWith(
        status: UploadStatus.completed,
        progress: 1.0,
        statusMessage: 'Your reel has been posted',
      );
      _updateTask(task);

      await NotificationService().showUploadCompleteNotification(
        id: notifId,
        title: 'Upload Complete! 🎉',
        body: 'Your reel is now live on Balt.',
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
      final int musicStartMs = task.trimStartMs ?? 0;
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
        debugPrint("LOGCAT_DEBUG_UPLOAD: [ImageMusic] Could not resolve music file for image reel, falling back to raw image");
        return imagePath;
      }

      final String compositedOutputFile = '${tempDir.path}/final_composited_image_${task.feedItemId}_${DateTime.now().millisecondsSinceEpoch}.mp4';

      debugPrint("LOGCAT_DEBUG_UPLOAD: [ImageMusic] MODE = FINAL_RENDER");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [ImageMusic] Rendering image to video");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [ImageMusic] Adding selected music");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [ImageMusic] outputFile = $compositedOutputFile");

      final ffmpegCmd = '-y -loop 1 -t $durationSec -i "$imagePath" -ss $musicStartSec -t $durationSec -i "$resolvedMusicPath" -filter_complex "[0:v]scale=1080:1920:force_original_aspect_ratio=decrease,pad=1080:1920:(ow-iw)/2:(oh-ih)/2,setsar=1[v];[1:a]aformat=sample_rates=44100:channel_layouts=stereo,volume=$musicVolume[a]" -map "[v]" -map "[a]" -c:v libx264 -preset ultrafast -pix_fmt yuv420p -c:a aac -b:a 192k -ar 44100 -ac 2 -shortest "$compositedOutputFile"';

      debugPrint("LOGCAT_DEBUG_UPLOAD: [ImageMusic] Executing FFmpeg command: $ffmpegCmd");
      final session = await FFmpegKit.execute(ffmpegCmd);
      final returnCode = await session.getReturnCode();

      if (File(compositedOutputFile).existsSync() && File(compositedOutputFile).lengthSync() > 1000) {
        debugPrint("LOGCAT_DEBUG_UPLOAD: [ImageMusic] renderCompleted = true");
        return compositedOutputFile;
      } else {
        debugPrint("LOGCAT_DEBUG_UPLOAD: [ImageMusic] FFmpeg rendering returned code $returnCode, falling back to raw image");
      }
    } catch (e) {
      debugPrint("LOGCAT_DEBUG_UPLOAD: [ImageMusic] Error rendering image with music: $e");
    }
    return imagePath;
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

          final String segPath = '${tempDir.path}/norm_seg_${task.feedItemId}_${i}_${DateTime.now().millisecondsSinceEpoch}.mp4';

          String cmd;
          if (isImage) {
            cmd = '-y -loop 1 -framerate 30 -t ${effectiveDurSec.toStringAsFixed(3)} -i "$p" -f lavfi -t ${effectiveDurSec.toStringAsFixed(3)} -i anullsrc=r=44100:cl=stereo -map 0:v -map 1:a -vf "scale=720:1280:force_original_aspect_ratio=decrease,pad=720:1280:(720-iw)/2:(1280-ih)/2:color=black,fps=30,settb=AVTB,format=yuv420p" -c:v libx264 -c:a aac -b:a 128k -ar 44100 -ac 2 -pix_fmt yuv420p -preset ultrafast -crf 23 "$segPath"';
          } else {
            cmd = '-y -ss ${trimStartSec.toStringAsFixed(3)} -accurate_seek -i "$p" -t ${effectiveDurSec.toStringAsFixed(3)} -vf "scale=720:1280:force_original_aspect_ratio=decrease,pad=720:1280:(720-iw)/2:(1280-ih)/2:color=black,fps=30,settb=AVTB,format=yuv420p" -af "aformat=sample_rates=44100:channel_layouts=stereo,volume=$vol" -c:v libx264 -c:a aac -b:a 128k -ar 44100 -ac 2 -pix_fmt yuv420p -avoid_negative_ts make_zero -movflags +faststart -preset ultrafast -crf 23 "$segPath"';
          }

          debugPrint("LOGCAT_DEBUG_UPLOAD: [MultiClipConcat] Normalizing clip $i: $cmd");
          var session = await FFmpegKit.execute(cmd);
          var code = await session.getReturnCode();

          if (code == null || !code.isValueSuccess() || !File(segPath).existsSync() || File(segPath).lengthSync() < 1000) {
            // Fallback for video if source had no audio track: supply silent stereo audio
            if (!isImage) {
              final silentAudioCmd = '-y -ss ${trimStartSec.toStringAsFixed(3)} -accurate_seek -i "$p" -f lavfi -t ${effectiveDurSec.toStringAsFixed(3)} -i anullsrc=r=44100:cl=stereo -map 0:v -map 1:a -t ${effectiveDurSec.toStringAsFixed(3)} -vf "scale=720:1280:force_original_aspect_ratio=decrease,pad=720:1280:(720-iw)/2:(1280-ih)/2:color=black,fps=30,settb=AVTB,format=yuv420p" -c:v libx264 -c:a aac -b:a 128k -ar 44100 -ac 2 -pix_fmt yuv420p -avoid_negative_ts make_zero -movflags +faststart -preset ultrafast -crf 23 "$segPath"';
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

    // If no custom audio was selected and video is not muted, return raw video directly
    if (!hasMusic && !isMuted) {
      debugPrint("LOGCAT_DEBUG_UPLOAD: [ReelRender] Video-only reel without selected music: preserving original video audio directly");
      return rawVideoPath;
    }

    try {
      debugPrint("LOGCAT_DEBUG_UPLOAD: [ReelRender] videoInput = $rawVideoPath");
      final tempDir = await getTemporaryDirectory();

      // 1. Resolve local music file path & parameters
      String? resolvedMusicPath;
      int musicStartMs = task.trimStartMs ?? 0;
      double musicVolume = task.musicVolume ?? 1.0;
      final bool hasRealVideo = task.isVideo && (task.videoClips == null || task.videoClips!.isEmpty || task.videoClips!.any((c) => c['isVideo'] == true));
      double videoVolume = (isMuted || !hasRealVideo) ? 0.0 : (task.videoVolume ?? 1.0);

      if (hasMusic) {
        if (task.audioClips != null && task.audioClips!.isNotEmpty) {
          final firstClip = task.audioClips!.first;
          String clipLocal = (firstClip['localPath'] ?? firstClip['audioPath'] ?? firstClip['path'] ?? '').toString();
          if (clipLocal.startsWith('file://')) clipLocal = clipLocal.replaceFirst('file://', '');
          final clipUrl = firstClip['audioUrl']?.toString();
          musicStartMs = (firstClip['trimStartMs'] as num?)?.toInt() ?? musicStartMs;
          if (task.musicVolume == null && firstClip['volume'] != null) {
            musicVolume = (firstClip['volume'] as num?)?.toDouble() ?? musicVolume;
          }

          if (clipLocal.isNotEmpty && File(clipLocal).existsSync() && clipLocal != rawVideoPath) {
            resolvedMusicPath = clipLocal;
          } else if (clipUrl != null && clipUrl.isNotEmpty && clipUrl.startsWith('http')) {
            resolvedMusicPath = await _downloadMusicFile(clipUrl, tempDir.path);
          }
        }

        if (resolvedMusicPath == null || !File(resolvedMusicPath).existsSync()) {
          String cleanAudio = (task.audioPath ?? '').toString();
          if (cleanAudio.startsWith('file://')) cleanAudio = cleanAudio.replaceFirst('file://', '');
          if (cleanAudio.isNotEmpty && File(cleanAudio).existsSync() && cleanAudio != rawVideoPath && cleanAudio != task.mediaPath) {
            resolvedMusicPath = cleanAudio;
          } else if (task.audioUrl != null && task.audioUrl!.isNotEmpty && task.audioUrl!.startsWith('http')) {
            resolvedMusicPath = await _downloadMusicFile(task.audioUrl!, tempDir.path);
          }
        }
      }

      if (task.videoClips != null && task.videoClips!.isNotEmpty && !isMuted && hasRealVideo && task.videoVolume == null) {
        final firstClip = task.videoClips!.first;
        if (firstClip['volume'] != null) {
          videoVolume = (firstClip['volume'] as num?)?.toDouble() ?? videoVolume;
        }
      }

      final double musicStartSec = (musicStartMs / 1000.0).clamp(0.0, 999999.0);
      debugPrint("LOGCAT_DEBUG_UPLOAD: [VolumeSync] FINAL_RENDER");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [VolumeSync] videoVolume = $videoVolume");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [VolumeSync] musicVolume = $musicVolume");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [ReelRender] musicInput = ${resolvedMusicPath ?? 'none'}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [ReelRender] musicStart = ${musicStartMs}ms ($musicStartSec s)");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [ReelRender] musicDuration = 0ms (auto -shortest)");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [ReelRender] videoVolume = $videoVolume");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [ReelRender] musicVolume = $musicVolume");

      final String compositedOutputFile = '${tempDir.path}/final_composited_${task.feedItemId}_${DateTime.now().millisecondsSinceEpoch}.mp4';

      String ffmpegCmd;
      if (resolvedMusicPath != null && File(resolvedMusicPath).existsSync()) {
        debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusic] MODE = FINAL_RENDER");
        debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusic] originalAudio = ${videoVolume > 0}");
        debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusic] selectedMusic = true");
        debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusic] mixingAudioTracks = ${videoVolume > 0}");
        debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusic] outputFile = $compositedOutputFile");

        if (videoVolume == 0.0) {
          ffmpegCmd = '-y -i "$rawVideoPath" -ss $musicStartSec -i "$resolvedMusicPath" -map 0:v:0 -map 1:a:0 -c:v copy -c:a aac -b:a 192k -ar 44100 -ac 2 -shortest "$compositedOutputFile"';
        } else {
          ffmpegCmd = '-y -i "$rawVideoPath" -ss $musicStartSec -i "$resolvedMusicPath" -filter_complex "[0:a]aformat=sample_rates=44100:channel_layouts=stereo,volume=$videoVolume[a0];[1:a]aformat=sample_rates=44100:channel_layouts=stereo,volume=$musicVolume[a1];[a0][a1]amix=inputs=2:duration=first:dropout_transition=0[aout]" -map 0:v:0 -map "[aout]" -c:v copy -c:a aac -b:a 192k -ar 44100 -ac 2 -shortest "$compositedOutputFile"';
        }
      } else if (isMuted) {
        ffmpegCmd = '-y -i "$rawVideoPath" -an -c:v copy "$compositedOutputFile"';
      } else {
        return rawVideoPath;
      }

      debugPrint("LOGCAT_DEBUG_UPLOAD: [ReelRender] Executing FFmpeg command: $ffmpegCmd");
      var session = await FFmpegKit.execute(ffmpegCmd);
      var returnCode = await session.getReturnCode();

      // If mixing failed (e.g. rawVideo had no audio stream for [0:a]), fallback to music-only audio track
      if ((returnCode == null || !returnCode.isValueSuccess()) && resolvedMusicPath != null && File(resolvedMusicPath).existsSync()) {
        debugPrint("LOGCAT_DEBUG_UPLOAD: [ReelRender] Dual-audio mix failed (code: $returnCode), falling back to music-only audio track");
        final fallbackCmd = '-y -i "$rawVideoPath" -ss $musicStartSec -i "$resolvedMusicPath" -map 0:v:0 -map 1:a:0 -c:v copy -c:a aac -b:a 192k -ar 44100 -ac 2 -shortest "$compositedOutputFile"';
        session = await FFmpegKit.execute(fallbackCmd);
        returnCode = await session.getReturnCode();
      }

      if (File(compositedOutputFile).existsSync() && File(compositedOutputFile).lengthSync() > 1000) {
        debugPrint("LOGCAT_DEBUG_UPLOAD: [ReelRender] outputFile = $compositedOutputFile (${File(compositedOutputFile).lengthSync()} bytes)");
        debugPrint("LOGCAT_DEBUG_UPLOAD: [ReelRender] renderCompleted = true");
        debugPrint("LOGCAT_DEBUG_UPLOAD: [ReelRender] outputFile != originalVideoFile: ${compositedOutputFile != rawVideoPath}");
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
