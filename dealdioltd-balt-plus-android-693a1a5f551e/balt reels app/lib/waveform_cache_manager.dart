import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'audio_cache_manager.dart';
import 'crop_perf_logger.dart';

/// WaveformCacheManager handles:
/// 1. Synchronous in-memory waveform caching for 0ms retrieval on first frame.
/// 2. Deterministic, organic multi-harmonic placeholder generation (never blank).
/// 3. Non-blocking asynchronous real audio amplitude extraction in a background isolate.
/// 4. Full [CropPerf] diagnostics to track bottlenecks and redundant work.
class WaveformCacheManager {
  static final Map<String, List<double>> _waveformCache = {};

  /// Synchronous memory cache lookup (0ms)
  static List<double>? getCached(String url) {
    if (url.isEmpty) return null;
    final sw = Stopwatch()..start();
    final cached = _waveformCache[url];
    final duration = sw.elapsedMilliseconds;
    if (cached != null) {
      CropPerf.log('waveform_cache_hit', details: {
        'url': CropPerf.sanitizeUrl(url),
        'durationMs': duration,
        'barsCount': cached.length,
      });
    } else {
      CropPerf.log('waveform_cache_miss', details: {
        'url': CropPerf.sanitizeUrl(url),
        'durationMs': duration,
      });
    }
    return cached;
  }

  /// Store waveform amplitudes in memory cache
  static void cache(String url, List<double> amplitudes) {
    if (url.isNotEmpty && amplitudes.isNotEmpty) {
      _waveformCache[url] = amplitudes;
      CropPerf.log('waveform_cached_in_memory', details: {
        'url': CropPerf.sanitizeUrl(url),
        'barsCount': amplitudes.length,
      });
    }
  }

  /// Generates instant, natural-looking deterministic waveform bars on the very first frame.
  static List<double> generateDeterministicAmplitudes(String seedKey, {int count = 140}) {
    final sw = Stopwatch()..start();
    final int seed = seedKey.isEmpty
        ? 42
        : seedKey.codeUnits.fold(0, (acc, c) => (acc * 31 + c) & 0x7FFFFFFF);
    final math.Random random = math.Random(seed);

    final List<double> bars = [];
    for (int i = 0; i < count; i++) {
      final double t = i / count;
      // Multi-harmonic musical wave composition (bass, chords, vocal melody)
      final double bass = math.sin(t * math.pi * 5.0).abs() * 0.42;
      final double chords = math.sin(t * math.pi * 12.0 + (seed % 7)).abs() * 0.32;
      final double melody = math.cos(t * math.pi * 22.0 + (seed % 11)).abs() * 0.22;
      // Dynamic rhythm beats
      final double beat = (i % 4 == 0) ? 0.22 : ((i % 2 == 0) ? 0.10 : 0.02);
      final double noise = (random.nextDouble() - 0.5) * 0.12;

      // Realistic musical bar distribution with valleys and drops
      final double val = (bass + chords + melody + beat + noise).clamp(0.15, 0.95);
      bars.add(val);
    }

    CropPerf.log('deterministic_placeholder_generated', details: {
      'seedKey': CropPerf.sanitizeUrl(seedKey),
      'count': count,
      'durationMs': sw.elapsedMilliseconds,
    });
    return bars;
  }

  /// Asynchronously retrieve cached amplitudes or compute real amplitude envelope in background isolate.
  static Future<List<double>> getOrExtractWaveformData(String url, {int count = 140}) async {
    final sw = Stopwatch()..start();
    final sanitized = CropPerf.sanitizeUrl(url);

    if (url.isEmpty) {
      CropPerf.log('waveform_extract_empty_url', isWarning: true);
      return generateDeterministicAmplitudes('default_track', count: count);
    }

    // 1. Check in-memory cache
    if (_waveformCache.containsKey(url)) {
      final cached = _waveformCache[url]!;
      CropPerf.log('waveform_cache_hit_async', details: {
        'url': sanitized,
        'barsCount': cached.length,
        'durationMs': sw.elapsedMilliseconds,
      });
      return cached;
    }

    // 2. Check for duplicate in-flight extraction
    final bool isDuplicate = CropPerf.checkConcurrentExtraction(url);
    if (isDuplicate) {
      CropPerf.log('duplicate_extraction_in_flight', details: {'url': sanitized}, isWarning: true);
    }

    try {
      // 3. Check if cached audio file exists on disk
      final syncSw = Stopwatch()..start();
      final String? localPath = AudioCacheManager.instance.getCachedFilePathSync(url);
      File? localFile;
      bool exists = false;
      int fileSize = 0;

      if (localPath != null && localPath.isNotEmpty) {
        localFile = File(localPath);
        exists = localFile.existsSync();
        if (exists) {
          fileSize = localFile.lengthSync();
        }
      }
      final syncDuration = syncSw.elapsedMilliseconds;
      if (syncDuration > 16) {
        CropPerf.log('main_isolate_sync_file_check_slow',
            details: {'durationMs': syncDuration, 'thresholdMs': 16}, isWarning: true);
      }

      if (exists && fileSize > 1024) {
        CropPerf.log('waveform_extract_start', details: {
          'url': sanitized,
          'localPath': localPath,
          'fileSizeBytes': fileSize,
          'targetSampleCount': count,
        });

        final isolateSw = Stopwatch()..start();
        final realBars = await compute(_extractAmplitudesFromAudioFile, _ExtractParams(localPath!, count));
        final isolateDuration = isolateSw.elapsedMilliseconds;

        CropPerf.log('waveform_extract_complete', details: {
          'url': sanitized,
          'durationMs': isolateDuration,
          'barsExtracted': realBars.length,
        });

        if (isolateDuration > 300) {
          CropPerf.log('waveform_extract_slow',
              details: {'durationMs': isolateDuration, 'thresholdMs': 300}, isWarning: true);
        }

        if (realBars.isNotEmpty) {
          _waveformCache[url] = realBars;
          return realBars;
        }
      } else {
        CropPerf.log('waveform_local_file_not_ready', details: {
          'url': sanitized,
          'localPath': localPath ?? 'none',
          'exists': exists,
        });
      }
    } catch (e, stack) {
      CropPerf.log('waveform_extract_error',
          details: {'url': sanitized, 'error': e.toString(), 'stack': stack.toString().split('\n').take(2).join(' ')},
          isWarning: true);
    } finally {
      CropPerf.finishExtraction(url);
    }

    // Fallback: Generate high-fidelity deterministic amplitudes
    final generated = generateDeterministicAmplitudes(url, count: count);
    _waveformCache[url] = generated;
    CropPerf.log('waveform_using_deterministic_fallback', details: {
      'url': sanitized,
      'totalElapsedMs': sw.elapsedMilliseconds,
    });
    return generated;
  }
}

class _ExtractParams {
  final String filePath;
  final int count;
  _ExtractParams(this.filePath, this.count);
}

/// Background isolate worker to extract audio amplitude peaks without blocking UI
List<double> _extractAmplitudesFromAudioFile(_ExtractParams params) {
  try {
    final file = File(params.filePath);
    final length = file.lengthSync();
    if (length < 1024) return [];

    final randomAccess = file.openSync(mode: FileMode.read);
    final int chunkSize = (length / params.count).floor();
    final List<double> amplitudes = [];

    // Analyze variance and energy of audio frames
    final sampleBuffer = List<int>.filled(math.min(512, chunkSize), 0);
    for (int i = 0; i < params.count; i++) {
      final int offset = i * chunkSize;
      randomAccess.setPositionSync(offset);
      final bytesRead = randomAccess.readIntoSync(sampleBuffer);
      if (bytesRead > 0) {
        // Calculate dynamic energy variance
        double sum = 0.0;
        double sumSq = 0.0;
        for (int j = 0; j < bytesRead; j++) {
          final b = sampleBuffer[j];
          sum += b;
          sumSq += b * b;
        }
        final double mean = sum / bytesRead;
        final double variance = math.max(0.0, (sumSq / bytesRead) - (mean * mean));
        final double stdDev = math.sqrt(variance);

        // Normalize variance into dynamic musical amplitude range [0.15, 0.95]
        final double norm = (stdDev / 90.0).clamp(0.15, 0.95);
        amplitudes.add(norm);
      } else {
        amplitudes.add(0.25);
      }
    }
    randomAccess.closeSync();

    // Smooth envelope with 3-tap window
    final List<double> smoothed = [];
    for (int i = 0; i < amplitudes.length; i++) {
      final prev = i > 0 ? amplitudes[i - 1] : amplitudes[i];
      final curr = amplitudes[i];
      final next = i < amplitudes.length - 1 ? amplitudes[i + 1] : amplitudes[i];
      smoothed.add((prev * 0.20 + curr * 0.60 + next * 0.20).clamp(0.15, 0.95));
    }
    return smoothed;
  } catch (e) {
    return [];
  }
}
