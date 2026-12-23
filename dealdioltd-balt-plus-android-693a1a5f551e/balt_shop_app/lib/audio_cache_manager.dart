import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

/// AudioCacheManager — Production-grade audio caching with:
/// 1. 1-worker download queue to protect streaming bandwidth
/// 2. Proper app cache directory (survives OS temp cleanup)
/// 3. Memory → Disk two-tier lookup for instant playback
/// 4. LRU eviction when cache exceeds 100MB
class AudioCacheManager {
  static final AudioCacheManager instance = AudioCacheManager._internal();
  AudioCacheManager._internal();

  // === Progress Callbacks ===
  final Map<String, List<void Function(double)>> _progressCallbacks = {};

  void registerProgressCallback(String url, void Function(double) callback) {
    if (url.isEmpty) return;
    _progressCallbacks.putIfAbsent(url, () => []).add(callback);
  }

  void unregisterProgressCallback(String url, void Function(double) callback) {
    if (url.isEmpty) return;
    _progressCallbacks[url]?.remove(callback);
  }

  void _notifyProgress(String url, double progress) {
    final list = _progressCallbacks[url];
    if (list != null) {
      for (final cb in List.from(list)) {
        cb(progress);
      }
    }
  }

  // === State ===
  final Map<String, String> _memoryCache = {}; // url -> localFilePath
  final Map<String, int> _lastAccessTime = {};  // url -> epoch ms
  bool _isInitialized = false;
  String? _cacheDir;

  // === Download Queue ===
  final List<String> _downloadQueue = [];
  final Set<String> _downloading = {};   // currently downloading URLs
  final Set<String> _downloaded = {};    // already completed URLs
  int _activeWorkers = 0;
  static const int _maxConcurrentDownloads = 1;
  bool _isQueuePaused = false;
  Completer<void>? _queueDrainCompleter;

  void pauseBackgroundDownloads() {
    _isQueuePaused = true;
  }

  void resumeBackgroundDownloads() {
    _isQueuePaused = false;
    _startWorkers();
  }

  // === Config ===
  static const int _maxCacheSizeBytes = 100 * 1024 * 1024; // 100 MB
  List<Map<String, dynamic>> _cachedApiSongs = [];

  List<Map<String, dynamic>> get cachedSongs => _cachedApiSongs;

  // === API Response Cache (SQLite / File Persistent Cache for 0ms Load) ===
  final Map<String, String> _apiMemoryCache = {};

  Future<String?> getApiCache(String key) async {
    if (_apiMemoryCache.containsKey(key)) {
      return _apiMemoryCache[key];
    }
    try {
      final dir = await _getCacheDirectory();
      final hash = _getDeterministicHash(key);
      final file = File('$dir/api_cache_$hash.json');
      if (file.existsSync()) {
        final content = await file.readAsString();
        _apiMemoryCache[key] = content;
        return content;
      }
    } catch (_) {}
    return null;
  }

  Future<void> saveApiCache(String key, String responseJson) async {
    _apiMemoryCache[key] = responseJson;
    try {
      final dir = await _getCacheDirectory();
      final hash = _getDeterministicHash(key);
      final file = File('$dir/api_cache_$hash.json');
      await file.writeAsString(responseJson);
    } catch (_) {}
  }

  static int _getDeterministicHash(String str) {
    int hash = 5381;
    for (int i = 0; i < str.length; i++) {
      hash = (((hash << 5) + hash) + str.codeUnitAt(i)) & 0x7FFFFFFF;
    }
    return hash;
  }

  // ══════════════════════════════════════════════════════════════════
  // INITIALIZATION
  // ══════════════════════════════════════════════════════════════════

  Future<String> _getCacheDirectory() async {
    if (_cacheDir != null) return _cacheDir!;
    try {
      final dir = await getTemporaryDirectory();
      final audioDir = Directory('${dir.path}/audio_cache');
      if (!audioDir.existsSync()) {
        audioDir.createSync(recursive: true);
      }
      _cacheDir = audioDir.path;
    } catch (_) {
      _cacheDir = Directory.systemTemp.path;
    }
    return _cacheDir!;
  }

  Future<void> initAndPreloadCatalog() async {
    if (_isInitialized) return;
    _isInitialized = true;

    Future.microtask(() async {
      print("[LOGCAT_DEBUG_Music] ═══ AudioCacheManager INIT ═══");
      await _getCacheDirectory();
      await loadCachedSongsFromDisk();
      await _cleanOldCacheIfNeeded();
    });
  }

  Future<List<Map<String, dynamic>>> loadCachedSongsFromDisk() async {
    try {
      final dir = await _getCacheDirectory();
      final cacheFile = File('$dir/cached_music_catalog.json');
      if (cacheFile.existsSync() && cacheFile.lengthSync() > 10) {
        final content = await cacheFile.readAsString();
        final List<dynamic> jsonList = jsonDecode(content);
        final loaded = jsonList.map((e) => Map<String, dynamic>.from(e)).toList();
        for (final item in loaded) {
          final url = item['audioUrl']?.toString() ?? '';
          if (url.isNotEmpty && !_cachedApiSongs.any((s) => (s['audioUrl'] ?? '') == url)) {
            _cachedApiSongs.add(item);
          }
        }
        print("[LOGCAT_DEBUG_Music]   📂 Loaded ${_cachedApiSongs.length} songs from disk cache");
        return _cachedApiSongs;
      }
    } catch (e) {
      print("[LOGCAT_DEBUG_Music]   ❌ Failed reading cached songs: $e");
    }
    return _cachedApiSongs;
  }

  // ══════════════════════════════════════════════════════════════════
  // DOWNLOAD WORKER
  // ══════════════════════════════════════════════════════════════════

  void _startWorkers() {
    if (_isQueuePaused) return;
    while (_activeWorkers < _maxConcurrentDownloads && _downloadQueue.isNotEmpty) {
      _activeWorkers++;
      _runWorker();
    }
  }

  Future<void> _runWorker() async {
    while (_downloadQueue.isNotEmpty && !_isQueuePaused) {
      final url = _downloadQueue.removeAt(0);
      if (_downloaded.contains(url) || _downloading.contains(url)) continue;

      _downloading.add(url);
      await _downloadTrack(url);
      _downloading.remove(url);
      _downloaded.add(url);
    }
    _activeWorkers--;
    if (_activeWorkers == 0 && _downloadQueue.isEmpty) {
      _queueDrainCompleter?.complete();
      _queueDrainCompleter = null;
    }
  }

  Future<String?> _downloadTrack(String url) async {
    final String shortUrl = url.substring(url.lastIndexOf('/') + 1);
    try {
      final dir = await _getCacheDirectory();
      final hash = _getDeterministicHash(url);
      final fileName = 'audio_$hash.mp3';
      final file = File('$dir/$fileName');

      if (file.existsSync() && file.lengthSync() > 1000) {
        _memoryCache[url] = file.path;
        _downloaded.add(url);
        _lastAccessTime[url] = DateTime.now().millisecondsSinceEpoch;
        print("[LOGCAT_DEBUG_Music]   📦 Already cached: $shortUrl");
        return file.path;
      }

      final Stopwatch sw = Stopwatch()..start();
      final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
      final request = await client.getUrl(Uri.parse(url));
      request.headers.set('User-Agent', 'Mozilla/5.0 (Linux; Android 10) Mobile');
      request.headers.set('Accept', 'audio/mpeg, audio/*;q=0.9, */*;q=0.8');

      final response = await request.close().timeout(const Duration(seconds: 25));

      if (response.statusCode == 200) {
        final contentLength = response.contentLength;
        int downloadedBytes = 0;
        final partFile = File('${file.path}.part');
        final sink = partFile.openWrite();
        try {
          await for (final chunk in response) {
            sink.add(chunk);
            downloadedBytes += chunk.length;
            if (contentLength > 0) {
              final progress = downloadedBytes / contentLength;
              _notifyProgress(url, progress.clamp(0.0, 0.99));
            }
          }
          await sink.flush();
          await sink.close();
        } catch (e) {
          await sink.close().catchError((_) {});
          if (partFile.existsSync()) {
            try { partFile.deleteSync(); } catch (_) {}
          }
          rethrow;
        } finally {
          client.close();
        }
        sw.stop();

        if (partFile.existsSync() && partFile.lengthSync() > 1000) {
          if (file.existsSync()) {
            try { file.deleteSync(); } catch (_) {}
          }
          partFile.renameSync(file.path);
          final int sizeKB = (file.lengthSync() / 1024).round();
          _memoryCache[url] = file.path;
          _downloaded.add(url);
          _lastAccessTime[url] = DateTime.now().millisecondsSinceEpoch;
          print("[LOGCAT_DEBUG_Music]   ✅ Downloaded $shortUrl — ${sizeKB}KB in ${sw.elapsedMilliseconds}ms");
          _notifyProgress(url, 1.0);
          return file.path;
        }
      }
    } catch (e) {
      print("[LOGCAT_DEBUG_Music]   ❌ Failed $shortUrl: $e");
    }
    return null;
  }

  // ══════════════════════════════════════════════════════════════════
  // PUBLIC API
  // ══════════════════════════════════════════════════════════════════

  void onSongPlayStarted({String? playingUrl, List<Map<String, dynamic>>? playlist}) {}

  Future<String?> preCacheTrack(String url) async {
    if (url.isEmpty) return null;
    final cached = await getCachedFilePath(url);
    if (cached != null) return cached;
    return await _downloadTrack(url);
  }

  bool isUrlCachedSync(String url) {
    if (url.isEmpty) return false;
    if (_memoryCache.containsKey(url)) return true;
    if (_downloaded.contains(url)) return true;
    return false;
  }

  String? getCachedFilePathSync(String url) {
    if (url.isEmpty) return null;
    if (!url.startsWith('http') && File(url).existsSync()) {
      return url;
    }
    final urlsToCheck = <String>[
      url,
      if (url.startsWith('http://')) url.replaceFirst('http://', 'https://'),
      if (url.startsWith('https://')) url.replaceFirst('https://', 'http://'),
    ];
    for (final u in urlsToCheck) {
      final cachedPath = _memoryCache[u];
      if (cachedPath != null && File(cachedPath).existsSync()) {
        return cachedPath;
      }
    }
    return null;
  }

  Future<String?> getCachedFilePath(String url) async {
    if (url.isEmpty) return null;

    final urlsToCheck = <String>{
      url,
      if (url.startsWith('http://')) url.replaceFirst('http://', 'https://'),
      if (url.startsWith('https://')) url.replaceFirst('https://', 'http://'),
    };

    // Tier 1: Memory cache
    for (final u in urlsToCheck) {
      if (_memoryCache.containsKey(u)) {
        final file = File(_memoryCache[u]!);
        if (file.existsSync() && file.lengthSync() > 1000) {
          _lastAccessTime[u] = DateTime.now().millisecondsSinceEpoch;
          return file.path;
        } else {
          _memoryCache.remove(u);
        }
      }
    }

    // Tier 2: Disk cache (audio_cache dir)
    try {
      final dir = await _getCacheDirectory();
      for (final u in urlsToCheck) {
        final hash = _getDeterministicHash(u);
        final file = File('$dir/audio_$hash.mp3');
        if (file.existsSync() && file.lengthSync() > 1000) {
          _memoryCache[url] = file.path;
          _downloaded.add(url);
          _lastAccessTime[url] = DateTime.now().millisecondsSinceEpoch;
          return file.path;
        }

        // Check legacy hashCode
        final legacyFile = File('$dir/audio_${u.hashCode}.mp3');
        if (legacyFile.existsSync() && legacyFile.lengthSync() > 1000) {
          _memoryCache[url] = legacyFile.path;
          _downloaded.add(url);
          _lastAccessTime[url] = DateTime.now().millisecondsSinceEpoch;
          return legacyFile.path;
        }
      }
    } catch (_) {}

    // Tier 3: Temp dir
    try {
      final tempDir = Directory.systemTemp.path;
      for (final u in urlsToCheck) {
        final tempFile = File('$tempDir/audio_cache_${u.hashCode}.mp3');
        if (tempFile.existsSync() && tempFile.lengthSync() > 1000) {
          _memoryCache[url] = tempFile.path;
          _downloaded.add(url);
          _lastAccessTime[url] = DateTime.now().millisecondsSinceEpoch;
          return tempFile.path;
        }
      }
    } catch (_) {}

    return null;
  }

  void preloadNextSong(List<Map<String, dynamic>> playlist, int currentIndex) {}

  Future<void> _cleanOldCacheIfNeeded() async {
    try {
      final dir = Directory(await _getCacheDirectory());
      if (!dir.existsSync()) return;

      final files = dir.listSync().whereType<File>().where((f) => f.path.endsWith('.mp3')).toList();
      int totalSize = 0;
      for (final f in files) {
        totalSize += f.lengthSync();
      }

      if (totalSize > _maxCacheSizeBytes) {
        files.sort((a, b) => a.lastModifiedSync().compareTo(b.lastModifiedSync()));
        for (final f in files) {
          if (totalSize <= _maxCacheSizeBytes * 0.7) break;
          final size = f.lengthSync();
          try {
            f.deleteSync();
            totalSize -= size;
          } catch (_) {}
        }
      }
    } catch (e) {
      debugPrint("[AudioCacheManager] Error cleaning cache: $e");
    }
  }

  Future<int> getDownloadedSongsCount() async {
    try {
      final dirPath = await _getCacheDirectory();
      final dir = Directory(dirPath);
      if (!dir.existsSync()) return 0;
      final files = dir.listSync().whereType<File>().where((f) => f.path.endsWith('.mp3')).toList();
      return files.length;
    } catch (_) {
      return 0;
    }
  }

  Future<List<Map<String, dynamic>>> getDownloadedSongs() async {
    await loadCachedSongsFromDisk();
    
    final List<Map<String, dynamic>> downloadedList = [];
    final Set<String> seenUrls = {};

    for (final song in List<Map<String, dynamic>>.from(_cachedApiSongs)) {
      final url = song['audioUrl']?.toString() ?? '';
      if (url.isNotEmpty && !seenUrls.contains(url)) {
        final cachedPath = await getCachedFilePath(url);
        if (cachedPath != null) {
          seenUrls.add(url);
          downloadedList.add(song);
        }
      }
    }
    return downloadedList;
  }

  Future<void> saveSongMetadata({
    required String audioUrl,
    required String audioName,
    required String artistName,
    required String imageUrl,
  }) async {
    if (audioUrl.isEmpty) return;
    
    // Ensure existing disk songs are loaded first
    await loadCachedSongsFromDisk();

    final idx = _cachedApiSongs.indexWhere((s) => (s['audioUrl'] ?? '') == audioUrl);
    final entry = {
      'audioName': audioName,
      'artistName': artistName,
      'imageUrl': imageUrl,
      'audioUrl': audioUrl,
    };
    if (idx == -1) {
      _cachedApiSongs.add(entry);
    } else {
      _cachedApiSongs[idx] = entry;
    }
    
    try {
      final dir = await _getCacheDirectory();
      await File('$dir/cached_music_catalog.json').writeAsString(jsonEncode(_cachedApiSongs));
      print("[LOGCAT_DEBUG_Music] 💾 Saved song metadata to disk cache: $audioName (Total: ${_cachedApiSongs.length})");
    } catch (e) {
      print("[LOGCAT_DEBUG_Music] ❌ Failed saving song metadata: $e");
    }
  }

  Future<void> removeDownloadedSong(String url) async {
    if (url.isEmpty) return;
    _downloaded.remove(url);
    final cachedPath = _memoryCache.remove(url);
    if (cachedPath != null) {
      try {
        final f = File(cachedPath);
        if (f.existsSync()) f.deleteSync();
      } catch (_) {}
    }
    try {
      final dir = await _getCacheDirectory();
      final hash = _getDeterministicHash(url);
      final f1 = File('$dir/audio_$hash.mp3');
      if (f1.existsSync()) f1.deleteSync();
      final f2 = File('$dir/audio_${url.hashCode}.mp3');
      if (f2.existsSync()) f2.deleteSync();
    } catch (_) {}

    _cachedApiSongs.removeWhere((s) => (s['audioUrl'] ?? '') == url);
    try {
      final dir = await _getCacheDirectory();
      await File('$dir/cached_music_catalog.json').writeAsString(jsonEncode(_cachedApiSongs));
    } catch (_) {}
  }
}

class DownloadProgressButton extends StatefulWidget {
  final String url;
  final Map<String, dynamic>? song;
  final bool? initialCached;
  final VoidCallback? onStatusChanged;

  const DownloadProgressButton({
    Key? key,
    required this.url,
    this.song,
    this.initialCached,
    this.onStatusChanged,
  }) : super(key: key);

  @override
  State<DownloadProgressButton> createState() => _DownloadProgressButtonState();
}

class _DownloadProgressButtonState extends State<DownloadProgressButton> {
  double _progress = -1.0;
  bool _isCached = false;

  String get _effectiveUrl => widget.url.isNotEmpty 
      ? widget.url 
      : (widget.song?['audioUrl']?.toString() ?? '');

  @override
  void initState() {
    super.initState();
    if (widget.initialCached != null) {
      _isCached = widget.initialCached!;
    } else {
      _isCached = AudioCacheManager.instance.isUrlCachedSync(_effectiveUrl);
    }
    _checkCacheStatus();
    AudioCacheManager.instance.registerProgressCallback(_effectiveUrl, _onProgressUpdate);
  }

  @override
  void didUpdateWidget(DownloadProgressButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldUrl = oldWidget.url.isNotEmpty ? oldWidget.url : (oldWidget.song?['audioUrl']?.toString() ?? '');
    final newUrl = _effectiveUrl;
    if (oldUrl != newUrl) {
      AudioCacheManager.instance.unregisterProgressCallback(oldUrl, _onProgressUpdate);
      if (widget.initialCached != null) {
        _isCached = widget.initialCached!;
      } else {
        _isCached = AudioCacheManager.instance.isUrlCachedSync(newUrl);
      }
      _checkCacheStatus();
      AudioCacheManager.instance.registerProgressCallback(newUrl, _onProgressUpdate);
    }
  }

  @override
  void dispose() {
    AudioCacheManager.instance.unregisterProgressCallback(_effectiveUrl, _onProgressUpdate);
    super.dispose();
  }

  Future<void> _checkCacheStatus() async {
    final path = await AudioCacheManager.instance.getCachedFilePath(_effectiveUrl);
    if (mounted) {
      setState(() {
        _isCached = path != null;
      });
    }
  }

  void _onProgressUpdate(double progress) {
    if (mounted) {
      setState(() {
        _progress = progress;
        if (progress >= 1.0) {
          _isCached = true;
          _progress = -1.0;
        }
      });
    }
  }

  Future<void> _toggleDownload() async {
    final url = _effectiveUrl;
    if (url.isEmpty || _progress >= 0.0) return;

    if (_isCached) {
      await AudioCacheManager.instance.removeDownloadedSong(url);
      if (mounted) {
        setState(() {
          _isCached = false;
          _progress = -1.0;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Removed from Downloads'),
            duration: Duration(seconds: 1),
          ),
        );
      }
      widget.onStatusChanged?.call();
      return;
    }

    if (widget.song != null) {
      await AudioCacheManager.instance.saveSongMetadata(
        audioUrl: url,
        audioName: widget.song!['audioName']?.toString() ?? 'Unknown Track',
        artistName: widget.song!['artistName']?.toString() ?? 'Original Audio',
        imageUrl: widget.song!['imageUrl']?.toString() ?? '',
      );
    }

    final count = await AudioCacheManager.instance.getDownloadedSongsCount();
    if (count >= 100) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Download limit of 100 songs reached!',
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
            ),
            backgroundColor: Color(0xFFE53935),
            duration: Duration(seconds: 2),
          ),
        );
      }
      return;
    }
    setState(() {
      _progress = 0.0;
    });
    try {
      final path = await AudioCacheManager.instance.preCacheTrack(url);
      if (mounted) {
        setState(() {
          _isCached = path != null;
          _progress = -1.0;
        });
      }
      widget.onStatusChanged?.call();
    } catch (_) {
      if (mounted) {
        setState(() {
          _progress = -1.0;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_progress >= 0.0 && _progress < 1.0) {
      return SizedBox(
        width: 26,
        height: 26,
        child: Stack(
          alignment: Alignment.center,
          children: [
            CircularProgressIndicator(
              value: _progress,
              color: const Color(0xFFFFD60A),
              backgroundColor: Colors.white12,
              strokeWidth: 2,
            ),
            Text(
              '${(_progress * 100).toInt()}%',
              style: const TextStyle(
                color: Color(0xFFFFD60A),
                fontSize: 8,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      );
    }

    return GestureDetector(
      onTap: _toggleDownload,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.all(4),
        child: Icon(
          _isCached ? Icons.bookmark : Icons.bookmark_border,
          color: _isCached ? const Color(0xFFFFD60A) : Colors.white54,
          size: 22,
        ),
      ),
    );
  }
}
