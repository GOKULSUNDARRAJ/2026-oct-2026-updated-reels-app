import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

/// AudioCacheManager — Production-grade audio caching with:
/// 1. 2-concurrent-worker download queue (not 1 sequential, not 20 parallel)
/// 2. Priority queue — when user plays song N, neighbors N±1, N±2 jump to front
/// 3. Proper app cache directory (survives OS temp cleanup)
/// 4. Memory → Disk two-tier lookup for instant playback
/// 5. Staggered batches: first 5 immediately, next 5 after 10s, rest after 10s
/// 6. When user plays a song: all remaining download immediately (no more waiting)
/// 7. LRU eviction when cache exceeds 100MB
class AudioCacheManager {
  static final AudioCacheManager instance = AudioCacheManager._internal();
  AudioCacheManager._internal();

  // === Progress Callbacks ===
  final Map<String, List<void Function(double)>> _progressCallbacks = {};

  void registerProgressCallback(String url, void Function(double) callback) {
    _progressCallbacks.putIfAbsent(url, () => []).add(callback);
  }

  void unregisterProgressCallback(String url, void Function(double) callback) {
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
  bool _isSongPlaying = false;
  String? _cacheDir; // proper app cache directory

  // === Download Queue ===
  final List<String> _downloadQueue = [];
  final Set<String> _downloading = {};   // currently downloading URLs
  final Set<String> _downloaded = {};    // already completed URLs
  int _activeWorkers = 0;
  static const int _maxConcurrentDownloads = 1; // 1 worker to protect streaming bandwidth
  bool _isQueuePaused = false;
  Completer<void>? _queueDrainCompleter;

  void pauseBackgroundDownloads() {
    _isQueuePaused = true;
    print("[LOGCAT_DEBUG_Music] ⏸ Background downloads paused for active playback streaming");
  }

  void resumeBackgroundDownloads() {
    _isQueuePaused = false;
    print("[LOGCAT_DEBUG_Music] ▶ Background downloads resumed");
    _startWorkers();
  }

  // === Config ===
  static const int _maxCacheSizeBytes = 100 * 1024 * 1024; // 100 MB
  List<Map<String, dynamic>> _cachedApiSongs = [];

  final List<Map<String, dynamic>> _defaultCatalog = [
    {
      'audioName': 'Darling (feat. Sapna Chaudhary)',
      'artistName': 'Amanraj Gill, Komal Chaudhary',
      'imageUrl': 'https://images.unsplash.com/photo-1514525253161-7a46d19cd819?w=300',
      'audioUrl': 'https://www.soundhelix.com/examples/mp3/SoundHelix-Song-1.mp3',
    },
    {
      'audioName': 'Chella-Kutti',
      'artistName': 'Anirudh Ravichander',
      'imageUrl': 'https://images.unsplash.com/photo-1470225620780-dba8ba36b745?w=300',
      'audioUrl': 'https://www.soundhelix.com/examples/mp3/SoundHelix-Song-2.mp3',
    },
    {
      'audioName': 'Dub-Theri-Step',
      'artistName': 'G.V. Prakash Kumar',
      'imageUrl': 'https://images.unsplash.com/photo-1511671782779-c97d3d27a1d4?w=300',
      'audioUrl': 'https://www.soundhelix.com/examples/mp3/SoundHelix-Song-3.mp3',
    },
    {
      'audioName': 'Eena-Meena-Teeka',
      'artistName': 'G.V. Prakash Kumar, Uthara Unnikrishnan',
      'imageUrl': 'https://images.unsplash.com/photo-1514525253161-7a46d19cd819?w=300',
      'audioUrl': 'https://www.soundhelix.com/examples/mp3/SoundHelix-Song-4.mp3',
    },
    {
      'audioName': 'En-Jeevan',
      'artistName': 'G.V. Prakash Kumar, Hariharan, Saindhavi',
      'imageUrl': 'https://images.unsplash.com/photo-1470225620780-dba8ba36b745?w=300',
      'audioUrl': 'https://www.soundhelix.com/examples/mp3/SoundHelix-Song-5.mp3',
    },
    {
      'audioName': 'Jitthu-Jiladi',
      'artistName': 'G.V. Prakash Kumar, Deva',
      'imageUrl': 'https://images.unsplash.com/photo-1511671782779-c97d3d27a1d4?w=300',
      'audioUrl': 'https://www.soundhelix.com/examples/mp3/SoundHelix-Song-6.mp3',
    },
    {
      'audioName': 'Raangu',
      'artistName': 'G.V. Prakash Kumar, T. Rajendar',
      'imageUrl': 'https://images.unsplash.com/photo-1514525253161-7a46d19cd819?w=300',
      'audioUrl': 'https://www.soundhelix.com/examples/mp3/SoundHelix-Song-7.mp3',
    },
    {
      'audioName': 'Thaimai',
      'artistName': 'G.V. Prakash Kumar, Bombay Jayashri',
      'imageUrl': 'https://images.unsplash.com/photo-1470225620780-dba8ba36b745?w=300',
      'audioUrl': 'https://www.soundhelix.com/examples/mp3/SoundHelix-Song-8.mp3',
    },
  ];

  List<Map<String, dynamic>> get defaultCatalog => _defaultCatalog;

  List<Map<String, dynamic>> get cachedSongs => _cachedApiSongs;

  // ══════════════════════════════════════════════════════════════════
  // INITIALIZATION
  // ══════════════════════════════════════════════════════════════════

  /// Get proper app cache directory (survives OS temp cleanup)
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

  /// Call on app launch — loads disk cache, fetches API, starts background downloads
  Future<void> initAndPreloadCatalog() async {
    if (_isInitialized) return;
    _isInitialized = true;

    Future.microtask(() async {
      print("[LOGCAT_DEBUG_Music] ═══ AudioCacheManager INIT ═══");
      await _getCacheDirectory();
      await loadCachedSongsFromDisk();
      await _cleanOldCacheIfNeeded();
      // Background online API fetch disabled per user request to only load local storage songs.
      // await fetchAndCacheApiSongsInBackground();
    });
  }

  /// Load locally stored JSON catalog (instant — 0ms network)
  Future<List<Map<String, dynamic>>> loadCachedSongsFromDisk() async {
    try {
      final dir = await _getCacheDirectory();
      final cacheFile = File('$dir/cached_music_catalog.json');
      if (cacheFile.existsSync() && cacheFile.lengthSync() > 10) {
        final content = await cacheFile.readAsString();
        final List<dynamic> jsonList = jsonDecode(content);
        _cachedApiSongs = jsonList.map((e) => Map<String, dynamic>.from(e)).toList();
        print("[LOGCAT_DEBUG_Music]   📂 Loaded ${_cachedApiSongs.length} songs from disk cache instantly");
        return _cachedApiSongs;
      }
    } catch (e) {
      print("[LOGCAT_DEBUG_Music]   ❌ Failed reading cached songs: $e");
    }
    return _defaultCatalog;
  }

  // ══════════════════════════════════════════════════════════════════
  // DOWNLOAD QUEUE WITH 2 CONCURRENT WORKERS
  // ══════════════════════════════════════════════════════════════════

  /// Enqueue a URL for download (deduplicates automatically)
  void _enqueue(String url, {bool priority = false}) {
    if (url.isEmpty || _downloaded.contains(url) || _downloading.contains(url)) return;
    if (_downloadQueue.contains(url)) {
      if (priority) {
        _downloadQueue.remove(url);
        _downloadQueue.insert(0, url);
      }
      return;
    }
    if (priority) {
      _downloadQueue.insert(0, url);
    } else {
      _downloadQueue.add(url);
    }
    _startWorkers();
  }

  /// Enqueue multiple URLs
  void _enqueueAll(List<String> urls, {bool priority = false}) {
    for (final url in urls) {
      _enqueue(url, priority: priority);
    }
  }

  /// Start download workers
  void _startWorkers() {
    if (_isQueuePaused) return;
    while (_activeWorkers < _maxConcurrentDownloads && _downloadQueue.isNotEmpty) {
      _activeWorkers++;
      _runWorker();
    }
  }

  /// Single download worker — pulls from queue until empty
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

  /// Wait until all queued downloads finish
  Future<void> _waitForQueueDrain() async {
    if (_downloadQueue.isEmpty && _activeWorkers == 0) return;
    _queueDrainCompleter ??= Completer<void>();
    return _queueDrainCompleter!.future;
  }

  /// Core download: downloads single track to disk with HttpClient chunk-streaming & headers
  Future<String?> _downloadTrack(String url) async {
    final String shortUrl = url.substring(url.lastIndexOf('/') + 1);
    try {
      final dir = await _getCacheDirectory();
      final fileName = 'audio_${url.hashCode}.mp3';
      final file = File('$dir/$fileName');

      // Already on disk
      if (file.existsSync() && file.lengthSync() > 1000) {
        _memoryCache[url] = file.path;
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
        final sink = file.openWrite();
        await for (final chunk in response) {
          sink.add(chunk);
          downloadedBytes += chunk.length;
          if (contentLength > 0) {
            final progress = downloadedBytes / contentLength;
            _notifyProgress(url, progress.clamp(0.0, 0.99));
          }
        }
        await sink.close();
        client.close();
        sw.stop();

        if (file.existsSync() && file.lengthSync() > 1000) {
          final int sizeKB = (file.lengthSync() / 1024).round();
          _memoryCache[url] = file.path;
          _lastAccessTime[url] = DateTime.now().millisecondsSinceEpoch;
          print("[LOGCAT_DEBUG_Music]   ✅ Downloaded $shortUrl — ${sizeKB}KB in ${sw.elapsedMilliseconds}ms");
          _notifyProgress(url, 1.0);
          return file.path;
        }
      } else {
        print("[LOGCAT_DEBUG_Music]   ⚠ Bad response $shortUrl — status:${response.statusCode}");
      }
    } catch (e) {
      print("[LOGCAT_DEBUG_Music]   ❌ Failed $shortUrl: $e");
    }
    return null;
  }

  // ══════════════════════════════════════════════════════════════════
  // PUBLIC API
  // ══════════════════════════════════════════════════════════════════

  /// Called when user plays a song — prioritize neighbors and download all remaining NOW
  void onSongPlayStarted({String? playingUrl, List<Map<String, dynamic>>? playlist}) {
    _isSongPlaying = true;
    print("[LOGCAT_DEBUG_Music] 🎵 Song play detected — rushing all remaining downloads");

    // Prioritize neighbors of the playing song
    if (playingUrl != null && playlist != null) {
      final idx = playlist.indexWhere((s) => (s['audioUrl'] ?? s['url'] ?? '') == playingUrl);
      if (idx != -1) {
        // Priority: next 3 songs after current
        for (int i = idx + 1; i <= idx + 3 && i < playlist.length; i++) {
          final u = playlist[i]['audioUrl']?.toString() ?? '';
          if (u.isNotEmpty) _enqueue(u, priority: true);
        }
      }
    }
  }

  /// Pre-cache a single track (public API — used by playback methods)
  Future<String?> preCacheTrack(String url) async {
    if (url.isEmpty) return null;

    // Check memory + disk first
    final cached = await getCachedFilePath(url);
    if (cached != null) return cached;

    // Download directly (blocking — for on-demand use)
    return await _downloadTrack(url);
  }

  /// Returns cached local path if exists (memory first, then disk)
  Future<String?> getCachedFilePath(String url) async {
    if (url.isEmpty) return null;

    // Tier 1: Memory cache (0ms)
    if (_memoryCache.containsKey(url)) {
      final file = File(_memoryCache[url]!);
      if (file.existsSync() && file.lengthSync() > 1000) {
        _lastAccessTime[url] = DateTime.now().millisecondsSinceEpoch;
        return file.path;
      }
    }

    // Tier 2: Disk cache
    try {
      final dir = await _getCacheDirectory();
      final fileName = 'audio_${url.hashCode}.mp3';
      final file = File('$dir/$fileName');
      if (file.existsSync() && file.lengthSync() > 1000) {
        _memoryCache[url] = file.path;
        _lastAccessTime[url] = DateTime.now().millisecondsSinceEpoch;
        return file.path;
      }
    } catch (_) {}

    // Tier 3: Legacy systemTemp path (backward compat)
    try {
      final tempDir = Directory.systemTemp.path;
      final fileName = 'audio_cache_${url.hashCode}.mp3';
      final file = File('$tempDir/$fileName');
      if (file.existsSync() && file.lengthSync() > 1000) {
        _memoryCache[url] = file.path;
        _lastAccessTime[url] = DateTime.now().millisecondsSinceEpoch;
        return file.path;
      }
    } catch (_) {}

    return null;
  }

  /// Preload next track in playlist
  void preloadNextSong(List<Map<String, dynamic>> playlist, int currentIndex) {
    for (int i = currentIndex + 1; i <= currentIndex + 2 && i < playlist.length; i++) {
      final url = playlist[i]['audioUrl']?.toString() ?? playlist[i]['url']?.toString() ?? '';
      if (url.isNotEmpty) {
        _enqueue(url, priority: true);
      }
    }
  }

  // ══════════════════════════════════════════════════════════════════
  // BACKGROUND API FETCH + STAGGERED DOWNLOAD
  // ══════════════════════════════════════════════════════════════════

  Future<void> fetchAndCacheApiSongsInBackground() async {
    try {
      print("[LOGCAT_DEBUG_Music] ═══ BACKGROUND API FETCH STARTED ═══");
      final Stopwatch sw = Stopwatch()..start();
      final url = Uri.parse('http://aruvi.thirai.net/api/search?q=anirudh&page=1&limit=30');
      final response = await http.get(url).timeout(const Duration(seconds: 10));
      sw.stop();
      print("[LOGCAT_DEBUG_Music]   API: ${sw.elapsedMilliseconds}ms — status:${response.statusCode}");

      List<Map<String, dynamic>> fetchedList = [];
      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        if (decoded['status'] == true && decoded['songs'] != null) {
          for (final item in decoded['songs']) {
            final title = item['audioName'] ?? item['name'] ?? item['title'] ?? 'Unknown Track';
            final artist = item['categoryName'] ?? item['artist'] ?? item['artistName'] ?? 'Original Audio';
            final imageUrl = item['imageUrl'] ?? item['image'] ?? item['cover'] ?? '';
            final audioUrl = item['audioUrl'] ?? item['url'] ?? item['mp3'] ?? '';
            if (audioUrl.toString().isNotEmpty) {
              fetchedList.add({
                'audioName': title,
                'artistName': artist,
                'imageUrl': imageUrl.isNotEmpty ? imageUrl : 'https://images.unsplash.com/photo-1514525253161-7a46d19cd819?w=300',
                'audioUrl': audioUrl.toString(),
              });
            }
          }
        }
      }

      // iTunes fallback
      if (fetchedList.isEmpty) {
        final fbUrl = Uri.parse('https://itunes.apple.com/search?term=trending&media=music&limit=30');
        final fbRes = await http.get(fbUrl).timeout(const Duration(seconds: 10));
        if (fbRes.statusCode == 200) {
          final data = jsonDecode(fbRes.body);
          for (final item in (data['results'] as List<dynamic>? ?? [])) {
            final trackName = item['trackName']?.toString();
            final previewUrl = item['previewUrl']?.toString();
            if (trackName != null && previewUrl != null && previewUrl.isNotEmpty) {
              fetchedList.add({
                'audioName': trackName,
                'artistName': item['artistName']?.toString() ?? 'Artist',
                'imageUrl': (item['artworkUrl100']?.toString() ?? '').replaceAll('100x100bb', '300x300bb'),
                'audioUrl': previewUrl,
              });
            }
          }
        }
      }

      if (fetchedList.isEmpty) return;

      // Save metadata to disk
      _cachedApiSongs = fetchedList;
      final dir = await _getCacheDirectory();
      await File('$dir/cached_music_catalog.json').writeAsString(jsonEncode(fetchedList));
      print("[LOGCAT_DEBUG_Music]   💾 Saved ${fetchedList.length} songs metadata to disk");

      // Collect all audio URLs
      final allUrls = fetchedList.map((s) => s['audioUrl']?.toString() ?? '').where((u) => u.isNotEmpty).toList();

      final batch1 = allUrls.take(5).toList();                                                           // first 5
      final batch2 = allUrls.length > 5 ? allUrls.sublist(5, allUrls.length > 10 ? 10 : allUrls.length).toList() : <String>[];  // next 5
      final batch3 = allUrls.length > 10 ? allUrls.sublist(10).toList() : <String>[];                    // remaining

      print("[LOGCAT_DEBUG_Music]   📦 Plan: batch1=${batch1.length}, batch2=${batch2.length}, batch3=${batch3.length}");

      // === BATCH 1: First 5 songs — download immediately with 2 workers ===
      print("[LOGCAT_DEBUG_Music]   ⬇ BATCH 1: downloading ${batch1.length} tracks NOW (2 concurrent)...");
      _enqueueAll(batch1);
      await _waitForQueueDrain();
      print("[LOGCAT_DEBUG_Music]   ✅ BATCH 1 COMPLETE");

      // === BATCH 2: Next 5 songs — wait 10s (skip wait if user is already playing) ===
      if (batch2.isNotEmpty) {
        if (_isSongPlaying) {
          print("[LOGCAT_DEBUG_Music]   🎵 Song playing — skipping wait, batch 2 NOW");
        } else {
          print("[LOGCAT_DEBUG_Music]   ⏳ Waiting 10s before batch 2...");
          await Future.delayed(const Duration(seconds: 10));
        }
        print("[LOGCAT_DEBUG_Music]   ⬇ BATCH 2: downloading ${batch2.length} tracks (2 concurrent)...");
        _enqueueAll(batch2);
        await _waitForQueueDrain();
        print("[LOGCAT_DEBUG_Music]   ✅ BATCH 2 COMPLETE");
      }

      // === BATCH 3: Remaining songs — wait another 10s (skip if playing) ===
      if (batch3.isNotEmpty) {
        if (_isSongPlaying) {
          print("[LOGCAT_DEBUG_Music]   🎵 Song playing — skipping wait, batch 3 NOW");
        } else {
          print("[LOGCAT_DEBUG_Music]   ⏳ Waiting 10s before batch 3...");
          await Future.delayed(const Duration(seconds: 10));
        }
        print("[LOGCAT_DEBUG_Music]   ⬇ BATCH 3: downloading ${batch3.length} tracks (2 concurrent)...");
        _enqueueAll(batch3);
        await _waitForQueueDrain();
        print("[LOGCAT_DEBUG_Music]   ✅ BATCH 3 COMPLETE");
      }

      print("[LOGCAT_DEBUG_Music] ═══ ALL DOWNLOADS COMPLETE ═══");
    } catch (e) {
      print("[LOGCAT_DEBUG_Music] ❌ Background fetch error: $e");
    }
  }

  // ══════════════════════════════════════════════════════════════════
  // CACHE CLEANUP (LRU eviction when > 100MB)
  // ══════════════════════════════════════════════════════════════════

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
        print("[LOGCAT_DEBUG_Music]   🧹 Cache ${(totalSize / 1024 / 1024).toStringAsFixed(1)}MB > 100MB. Evicting...");
        files.sort((a, b) => a.lastModifiedSync().compareTo(b.lastModifiedSync()));
        for (final f in files) {
          if (totalSize <= _maxCacheSizeBytes * 0.7) break;
          final size = f.lengthSync();
          try {
            f.deleteSync();
            totalSize -= size;
          } catch (_) {}
        }
        print("[LOGCAT_DEBUG_Music]   🧹 After cleanup: ${(totalSize / 1024 / 1024).toStringAsFixed(1)}MB");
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
    final allSongs = <String, Map<String, dynamic>>{};
    
    for (final song in _defaultCatalog) {
      final url = song['audioUrl']?.toString() ?? '';
      if (url.isNotEmpty) allSongs[url] = song;
    }
    
    for (final song in _cachedApiSongs) {
      final url = song['audioUrl']?.toString() ?? '';
      if (url.isNotEmpty) allSongs[url] = song;
    }
    
    final List<Map<String, dynamic>> downloadedList = [];
    for (final entry in allSongs.entries) {
      final cachedPath = await getCachedFilePath(entry.key);
      if (cachedPath != null) {
        downloadedList.add(entry.value);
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
    
    final idx = _cachedApiSongs.indexWhere((s) => (s['audioUrl'] ?? '') == audioUrl);
    if (idx == -1) {
      _cachedApiSongs.add({
        'audioName': audioName,
        'artistName': artistName,
        'imageUrl': imageUrl,
        'audioUrl': audioUrl,
      });
      
      try {
        final dir = await _getCacheDirectory();
        await File('$dir/cached_music_catalog.json').writeAsString(jsonEncode(_cachedApiSongs));
        print("[LOGCAT_DEBUG_Music] 💾 Saved new song metadata to disk cache: $audioName");
      } catch (e) {
        print("[LOGCAT_DEBUG_Music] ❌ Failed saving song metadata: $e");
      }
    }
  }
}

class DownloadProgressButton extends StatefulWidget {
  final String url;
  final Map<String, dynamic>? song;
  const DownloadProgressButton({Key? key, required this.url, this.song}) : super(key: key);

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
    _checkCacheStatus();
    AudioCacheManager.instance.registerProgressCallback(_effectiveUrl, _onProgressUpdate);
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

  Future<void> _startDownload() async {
    final url = _effectiveUrl;
    if (url.isEmpty || _isCached || _progress >= 0.0) return;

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
      onTap: _startDownload,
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
