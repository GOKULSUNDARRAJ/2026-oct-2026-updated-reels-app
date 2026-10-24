import 'package:flutter/foundation.dart';

/// Performance Session to track the entire Trim Audio / Crop screen lifecycle
class CropPerfSession {
  final int sessionId;
  final Stopwatch stopwatch;
  final String trackName;
  final String sanitizedUrl;
  
  int buildCount = 0;
  DateTime lastBuildTime = DateTime.now();
  int buildBurstCount = 0;
  bool isDisposed = false;
  int? navigationTimestampMs;
  int? firstFrameTimestampMs;
  int? waveformReadyTimestampMs;

  CropPerfSession({
    required this.sessionId,
    required this.trackName,
    required this.sanitizedUrl,
  }) : stopwatch = Stopwatch()..start() {
    navigationTimestampMs = 0;
  }

  void log(String event, {Map<String, dynamic>? details, bool isWarning = false}) {
    final int elapsed = stopwatch.elapsedMilliseconds;
    final String prefix = isWarning ? '[CropPerf] [WARNING]' : '[CropPerf]';
    final String detailsStr = details != null && details.isNotEmpty
        ? ' ' + details.entries.map((e) => '${e.key}=${e.value}').join(' ')
        : '';
    final String logMsg = '$prefix session=$sessionId event=$event elapsedMs=$elapsed$detailsStr';
    debugPrint(logMsg);
    print(logMsg);
  }

  void checkThreshold(String metric, int durationMs, int thresholdMs) {
    if (durationMs > thresholdMs) {
      log('${metric}_threshold_exceeded',
          details: {'durationMs': durationMs, 'thresholdMs': thresholdMs},
          isWarning: true);
    }
  }

  void onFirstFrame() {
    if (firstFrameTimestampMs != null) return;
    firstFrameTimestampMs = stopwatch.elapsedMilliseconds;
    log('first_frame', details: {'timeToFirstFrameMs': firstFrameTimestampMs});
    if (firstFrameTimestampMs! > 100) {
      log('first_frame_slow',
          details: {'elapsedMs': firstFrameTimestampMs, 'thresholdMs': 100},
          isWarning: true);
    }
  }

  void onWaveformReady(String source) {
    if (waveformReadyTimestampMs != null) return;
    waveformReadyTimestampMs = stopwatch.elapsedMilliseconds;
    log('waveform_ready', details: {
      'source': source,
      'timeToWaveformReadyMs': waveformReadyTimestampMs,
    });
  }

  void onBuild(String widgetName) {
    buildCount++;
    final now = DateTime.now();
    if (now.difference(lastBuildTime).inMilliseconds < 400) {
      buildBurstCount++;
    } else {
      buildBurstCount = 1;
    }
    lastBuildTime = now;

    if (buildCount == 1) {
      log('${widgetName}_first_build', details: {'buildCount': buildCount});
    } else if (buildBurstCount >= 5 && buildBurstCount % 5 == 0) {
      log('${widgetName}_excessive_rebuilds',
          details: {'buildCount': buildCount, 'burstCount': buildBurstCount},
          isWarning: true);
    }
  }

  void dispose() {
    isDisposed = true;
    final totalDuration = stopwatch.elapsedMilliseconds;
    log('dispose', details: {'totalLifetimeMs': totalDuration, 'totalBuilds': buildCount});
    stopwatch.stop();
  }
}

/// Global controller and registry for [CropPerf] diagnostics
class CropPerf {
  static int _nextSessionId = 0;
  static CropPerfSession? _activeSession;
  static final Set<String> _activeExtractions = {};
  static final Map<String, int> _extractionStartTimes = {};

  /// Start a new crop screen navigation session
  static CropPerfSession startSession({String trackName = 'Unknown', String url = ''}) {
    // If previous session wasn't disposed, log warning about rapid back-to-back navigation
    if (_activeSession != null && !_activeSession!.isDisposed) {
      _activeSession!.log('session_interrupted_by_new_navigation',
          details: {'newTrack': trackName}, isWarning: true);
    }

    final id = ++_nextSessionId;
    final sanitizedUrl = sanitizeUrl(url);
    final session = CropPerfSession(sessionId: id, trackName: trackName, sanitizedUrl: sanitizedUrl);
    _activeSession = session;
    session.log('navigation_requested', details: {'track': trackName, 'url': sanitizedUrl});
    return session;
  }

  static CropPerfSession? get current => _activeSession;

  static String sanitizeUrl(String url) {
    if (url.isEmpty) return 'empty';
    try {
      final uri = Uri.parse(url);
      final String lastSegment = uri.pathSegments.isNotEmpty ? uri.pathSegments.last : 'track';
      final String host = uri.host.isNotEmpty ? uri.host : 'local';
      return '$host/.../$lastSegment';
    } catch (_) {
      return url.length > 25 ? url.substring(0, 25) + '...' : url;
    }
  }

  static void log(String event, {Map<String, dynamic>? details, bool isWarning = false}) {
    if (_activeSession != null && !_activeSession!.isDisposed) {
      _activeSession!.log(event, details: details, isWarning: isWarning);
    } else {
      final String prefix = isWarning ? '[CropPerf] [WARNING]' : '[CropPerf]';
      final String detailsStr = details != null && details.isNotEmpty
          ? ' ' + details.entries.map((e) => '${e.key}=${e.value}').join(' ')
          : '';
      final String fallbackMsg = '$prefix session=none event=$event$detailsStr';
      debugPrint(fallbackMsg);
      print(fallbackMsg);
    }
  }

  static bool checkConcurrentExtraction(String url) {
    final sanitized = sanitizeUrl(url);
    if (_activeExtractions.contains(sanitized)) {
      log('concurrent_extraction_detected',
          details: {'url': sanitized}, isWarning: true);
      return true;
    }
    _activeExtractions.add(sanitized);
    _extractionStartTimes[sanitized] = DateTime.now().millisecondsSinceEpoch;
    return false;
  }

  static void finishExtraction(String url) {
    final sanitized = sanitizeUrl(url);
    _activeExtractions.remove(sanitized);
    _extractionStartTimes.remove(sanitized);
  }
}
