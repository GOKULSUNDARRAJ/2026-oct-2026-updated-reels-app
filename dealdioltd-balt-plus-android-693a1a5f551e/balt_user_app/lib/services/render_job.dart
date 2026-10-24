import 'dart:io';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';

enum RenderJobType {
  clipSegment,
  concatVideo,
  overlay,
  audioMix,
  finalize,
}

enum RenderJobStatus {
  pending,
  processing,
  completed,
  cancelled,
  failed,
}

class RenderJob {
  final String jobId;
  final String projectId;
  final int projectVersion;
  final RenderJobType type;
  final String cacheKey;
  final String outputPath;
  final List<String> dependencies;
  final int priority; // higher = more urgent
  final Map<String, dynamic> metadata;
  final DateTime createdAt;

  RenderJobStatus status;
  double progress;
  String? error;
  bool isCancelled;
  int? sessionId;

  RenderJob({
    required this.jobId,
    required this.projectId,
    required this.projectVersion,
    required this.type,
    required this.cacheKey,
    required this.outputPath,
    this.dependencies = const [],
    this.priority = 0,
    this.metadata = const {},
    this.status = RenderJobStatus.pending,
    this.progress = 0.0,
    this.error,
    this.isCancelled = false,
    this.sessionId,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  void cancel() {
    isCancelled = true;
    status = RenderJobStatus.cancelled;
    if (sessionId != null) {
      try {
        FFmpegKit.cancel(sessionId!);
      } catch (_) {}
    }
    // Delete partial file to prevent corrupted cache hits
    try {
      final f = File(outputPath);
      if (f.existsSync()) f.deleteSync();
    } catch (_) {}
  }

  @override
  String toString() {
    return 'RenderJob(id: $jobId, type: $type, status: $status, version: $projectVersion, progress: ${(progress * 100).toStringAsFixed(0)}%)';
  }
}
