import 'dart:async';
import 'package:flutter/foundation.dart';
import 'render_job.dart';

typedef JobExecutor = Future<bool> Function(RenderJob job);

/// Sequential background queue that runs one heavy FFmpeg render job at a time.
/// Supports priority sorting, cancellation of obsolete project version jobs, and progress reporting.
class RenderQueue {
  final List<_QueuedItem> _queue = [];
  _QueuedItem? _currentRunningItem;
  bool _isProcessing = false;

  final void Function(RenderJob job)? onJobStarted;
  final void Function(RenderJob job)? onJobCompleted;
  final void Function(RenderJob job, String error)? onJobFailed;
  final void Function(RenderJob job, double progress)? onJobProgress;

  RenderQueue({
    this.onJobStarted,
    this.onJobCompleted,
    this.onJobFailed,
    this.onJobProgress,
  });

  bool get isBusy => _isProcessing || _queue.isNotEmpty;
  RenderJob? get currentJob => _currentRunningItem?.job;

  /// Enqueue a job. If a job with the same cacheKey is already pending or running, returns that job.
  Future<bool> enqueue(RenderJob job, JobExecutor executor) {
    final completer = Completer<bool>();

    // Check if already in pending queue with same cacheKey
    final existingIdx = _queue.indexWhere((item) => item.job.cacheKey == job.cacheKey && !item.job.isCancelled);
    if (existingIdx != -1) {
      debugPrint('[RenderQueue] Job with cacheKey ${job.cacheKey} already in queue. Reusing.');
      return _queue[existingIdx].completer.future;
    }

    // Check if current running job has same cacheKey
    if (_currentRunningItem != null && _currentRunningItem!.job.cacheKey == job.cacheKey && !_currentRunningItem!.job.isCancelled) {
      debugPrint('[RenderQueue] Job with cacheKey ${job.cacheKey} is currently processing. Awaiting.');
      return _currentRunningItem!.completer.future;
    }

    final item = _QueuedItem(job: job, executor: executor, completer: completer);
    _queue.add(item);
    _sortQueue();

    debugPrint('[RenderQueue] Enqueued job: ${job.jobId} (Type: ${job.type}, CacheKey: ${job.cacheKey}, Priority: ${job.priority}, QueueSize: ${_queue.length})');

    _processNext();
    return completer.future;
  }

  void _sortQueue() {
    _queue.sort((a, b) {
      // Sort by priority descending (higher priority first), then by createdAt ascending
      final p = b.job.priority.compareTo(a.job.priority);
      if (p != 0) return p;
      return a.job.createdAt.compareTo(b.job.createdAt);
    });
  }

  void _processNext() async {
    if (_isProcessing) return;
    if (_queue.isEmpty) return;

    _isProcessing = true;
    _currentRunningItem = _queue.removeAt(0);
    final item = _currentRunningItem!;
    final job = item.job;

    if (job.isCancelled) {
      debugPrint('[RenderQueue] Skipping cancelled job: ${job.jobId}');
      job.status = RenderJobStatus.cancelled;
      item.completer.complete(false);
      _isProcessing = false;
      _currentRunningItem = null;
      _processNext();
      return;
    }

    job.status = RenderJobStatus.processing;
    onJobStarted?.call(job);
    debugPrint('[RenderQueue] Starting job: ${job.jobId} [Type: ${job.type}, Ver: ${job.projectVersion}]');

    try {
      final success = await item.executor(job);
      if (job.isCancelled) {
        job.status = RenderJobStatus.cancelled;
        item.completer.complete(false);
      } else if (success) {
        job.status = RenderJobStatus.completed;
        job.progress = 1.0;
        onJobCompleted?.call(job);
        item.completer.complete(true);
        debugPrint('[RenderQueue] Completed job: ${job.jobId}');
      } else {
        job.status = RenderJobStatus.failed;
        onJobFailed?.call(job, job.error ?? 'Unknown error');
        item.completer.complete(false);
        debugPrint('[RenderQueue] Job failed: ${job.jobId} error: ${job.error}');
      }
    } catch (e, s) {
      job.status = RenderJobStatus.failed;
      job.error = e.toString();
      onJobFailed?.call(job, e.toString());
      item.completer.complete(false);
      debugPrint('[RenderQueue] Job exception: ${job.jobId}: $e\n$s');
    } finally {
      _isProcessing = false;
      _currentRunningItem = null;
      _processNext();
    }
  }

  /// Cancel obsolete jobs that belong to older versions of a project
  void cancelObsoleteJobs(String projectId, int currentVersion) {
    int cancelledCount = 0;
    for (final item in _queue) {
      if (item.job.projectId == projectId && item.job.projectVersion < currentVersion) {
        item.job.cancel();
        cancelledCount++;
      }
    }
    if (_currentRunningItem != null &&
        _currentRunningItem!.job.projectId == projectId &&
        _currentRunningItem!.job.projectVersion < currentVersion) {
      _currentRunningItem!.job.cancel();
      cancelledCount++;
    }
    if (cancelledCount > 0) {
      debugPrint('[RenderQueue] Cancelled $cancelledCount obsolete jobs for project $projectId (CurrentVer: $currentVersion)');
    }
  }

  /// Cancel all jobs for a project
  void cancelAll(String projectId) {
    for (final item in _queue) {
      if (item.job.projectId == projectId) {
        item.job.cancel();
      }
    }
    if (_currentRunningItem != null && _currentRunningItem!.job.projectId == projectId) {
      _currentRunningItem!.job.cancel();
    }
    _queue.clear();
    debugPrint('[RenderQueue] Cleared and cancelled all jobs for project $projectId');
  }
}

class _QueuedItem {
  final RenderJob job;
  final JobExecutor executor;
  final Completer<bool> completer;

  _QueuedItem({
    required this.job,
    required this.executor,
    required this.completer,
  });
}
