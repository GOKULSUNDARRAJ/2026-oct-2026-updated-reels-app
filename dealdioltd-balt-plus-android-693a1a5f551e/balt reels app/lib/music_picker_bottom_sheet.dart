import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:audioplayers/audioplayers.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:permission_handler/permission_handler.dart';
import 'audio_cache_manager.dart';

/// Shows the unified common Music Picker Bottom Sheet for both Camera and Edit screens.
Future<void> showCommonMusicPickerBottomSheet({
  required BuildContext context,
  Map<String, dynamic>? initialSelectedSong,
  required Function(Map<String, dynamic> selectedSong) onAudioSelected,
}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xFF141518),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (modalContext) => MusicPickerBottomSheet(
      initialSelectedSong: initialSelectedSong,
      onAudioSelected: (song) {
        Navigator.pop(modalContext);
        onAudioSelected(song);
      },
    ),
  );
}

class MusicPickerBottomSheet extends StatefulWidget {
  final Map<String, dynamic>? initialSelectedSong;
  final Function(Map<String, dynamic> selectedSong) onAudioSelected;

  const MusicPickerBottomSheet({
    Key? key,
    this.initialSelectedSong,
    required this.onAudioSelected,
  }) : super(key: key);

  @override
  State<MusicPickerBottomSheet> createState() => _MusicPickerBottomSheetState();
}

class _MusicPickerBottomSheetState extends State<MusicPickerBottomSheet> {
  final ScrollController _onlineScrollController = ScrollController();
  final TextEditingController _searchController = TextEditingController();
  Timer? _searchDebounce;

  AudioPlayer? _player;
  StreamSubscription? _posSub;
  StreamSubscription? _durSub;
  StreamSubscription? _stateSub;

  String _sheetSourceMode = 'Online'; // 'Online', 'Media', 'Downloads'
  String _searchQuery = '';
  List<Map<String, dynamic>> _apiSongs = [];
  List<Map<String, dynamic>> _localSongs = [];
  List<Map<String, dynamic>> _downloadedSongs = [];

  bool _isLoading = false;
  bool _isMoreLoading = false;
  int _currentOnlinePage = 1;
  bool _hasMoreOnline = false;
  bool _isLoadingLocal = false;
  bool _isLoadingDownloads = false;

  Map<String, dynamic>? _pendingAudioMap;
  bool _isPlaying = false;
  bool _isAudioLoading = false;
  Duration _currentPosition = Duration.zero;
  Duration _totalDuration = const Duration(seconds: 30);

  @override
  void initState() {
    super.initState();
    _pendingAudioMap = widget.initialSelectedSong;
    _initAudioPlayer();
    _performSearch('');

    _onlineScrollController.addListener(() {
      if (_onlineScrollController.position.pixels >= _onlineScrollController.position.maxScrollExtent - 200) {
        if (!_isLoading && !_isMoreLoading && _hasMoreOnline) {
          _loadMoreOnline();
        }
      }
    });
  }

  void _initAudioPlayer() {
    _player = AudioPlayer();
    _player!.setAudioContext(AudioContext(
      android: const AudioContextAndroid(
        audioMode: AndroidAudioMode.normal,
        stayAwake: false,
        contentType: AndroidContentType.music,
        usageType: AndroidUsageType.media,
        audioFocus: AndroidAudioFocus.none,
      ),
      iOS: AudioContextIOS(
        category: AVAudioSessionCategory.ambient,
        options: const {},
      ),
    )).catchError((_) {});

    _posSub = _player!.onPositionChanged.listen((pos) {
      if (mounted) {
        setState(() {
          _currentPosition = pos;
        });
      }
    });

    _durSub = _player!.onDurationChanged.listen((dur) {
      if (mounted && dur > Duration.zero) {
        setState(() {
          _totalDuration = dur;
        });
      }
    });

    _stateSub = _player!.onPlayerStateChanged.listen((state) {
      if (mounted) {
        setState(() {
          _isPlaying = state == PlayerState.playing;
          if (state == PlayerState.playing) {
            _isAudioLoading = false;
          }
        });
      }
    });
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    _onlineScrollController.dispose();
    _posSub?.cancel();
    _durSub?.cancel();
    _stateSub?.cancel();
    _player?.stop().catchError((_) {});
    _player?.dispose().catchError((_) {});
    super.dispose();
  }

  List<Map<String, dynamic>> _parseApiSongs(dynamic decoded) {
    final List<Map<String, dynamic>> result = [];
    if (decoded['status'] == true && decoded['songs'] != null) {
      final List<dynamic> rawSongs = decoded['songs'];
      for (final item in rawSongs) {
        final title = item['audioName'] ?? item['name'] ?? item['title'] ?? 'Unknown Track';
        final artist = item['categoryName'] ?? item['artist'] ?? item['artistName'] ?? 'Original Audio';
        final imageUrl = item['imageUrl'] ?? item['image'] ?? item['cover'] ?? '';
        final audioUrl = item['audioUrl'] ?? item['url'] ?? item['mp3'] ?? '';
        if (audioUrl.toString().isNotEmpty) {
          final songMap = {
            'audioName': title,
            'artistName': artist,
            'imageUrl': imageUrl.isNotEmpty ? imageUrl : 'https://images.unsplash.com/photo-1514525253161-7a46d19cd819?w=300',
            'audioUrl': audioUrl,
          };
          result.add(songMap);
          AudioCacheManager.instance.saveSongMetadata(
            audioUrl: audioUrl,
            audioName: title,
            artistName: artist,
            imageUrl: imageUrl.isNotEmpty ? imageUrl : 'https://images.unsplash.com/photo-1514525253161-7a46d19cd819?w=300',
          ).catchError((_) {});
        }
      }
    }
    return result;
  }

  Future<void> _performSearch(String query) async {
    final term = query.trim().isEmpty ? 'anirudh' : query.trim();
    final cacheKey = 'search_${term.toLowerCase()}_page_1';

    // 1. Instant Cache-First Display (0ms load time)
    final cachedJson = await AudioCacheManager.instance.getApiCache(cacheKey);
    if (cachedJson != null && cachedJson.isNotEmpty) {
      try {
        final decoded = jsonDecode(cachedJson);
        final cachedList = _parseApiSongs(decoded);
        if (cachedList.isNotEmpty && mounted) {
          final bool apiHasMore = decoded['hasMore'] == true || cachedList.length >= 20;
          setState(() {
            _apiSongs = cachedList;
            _hasMoreOnline = apiHasMore;
            _isLoading = false;
            _currentOnlinePage = 1;
          });
        }
      } catch (_) {}
    } else {
      if (mounted) {
        setState(() {
          _isLoading = true;
          _currentOnlinePage = 1;
          _apiSongs = [];
          _hasMoreOnline = false;
        });
      }
    }

    // 2. Fetch latest from Network & update cache
    try {
      final response = await http.get(
        Uri.parse('http://aruvi.thirai.net/api/search?q=${Uri.encodeComponent(term)}&page=1&limit=20'),
      ).timeout(const Duration(seconds: 8));
      if (response.statusCode == 200 && mounted) {
        final decoded = jsonDecode(response.body);
        final fetchedList = _parseApiSongs(decoded);
        final bool apiHasMore = decoded['hasMore'] == true || fetchedList.length >= 20;
        await AudioCacheManager.instance.saveApiCache(cacheKey, response.body);
        if (mounted) {
          setState(() {
            _apiSongs = fetchedList;
            _hasMoreOnline = apiHasMore;
            _isLoading = false;
          });
        }
        return;
      }
    } catch (e) {
      debugPrint('Error fetching online songs: $e');
    }
    if (mounted) {
      setState(() {
        _isLoading = false;
      });
    }
  }

  Future<void> _loadMoreOnline() async {
    if (_isMoreLoading || !_hasMoreOnline) return;
    setState(() {
      _isMoreLoading = true;
      _currentOnlinePage++;
    });
    try {
      final term = _searchQuery.trim().isEmpty ? 'anirudh' : _searchQuery.trim();
      final cacheKey = 'search_${term.toLowerCase()}_page_$_currentOnlinePage';

      final response = await http.get(
        Uri.parse('http://aruvi.thirai.net/api/search?q=${Uri.encodeComponent(term)}&page=$_currentOnlinePage&limit=20'),
      ).timeout(const Duration(seconds: 8));
      if (response.statusCode == 200 && mounted) {
        final decoded = jsonDecode(response.body);
        final fetchedList = _parseApiSongs(decoded);
        final bool apiHasMore = decoded['hasMore'] == true || fetchedList.length >= 20;
        await AudioCacheManager.instance.saveApiCache(cacheKey, response.body);
        if (mounted) {
          setState(() {
            _apiSongs.addAll(fetchedList);
            _hasMoreOnline = apiHasMore;
            _isMoreLoading = false;
          });
        }
        return;
      }
    } catch (e) {
      debugPrint('Error loading more online songs: $e');
    }
    if (mounted) {
      setState(() {
        _isMoreLoading = false;
      });
    }
  }

  Future<void> _fetchLocalSongs() async {
    setState(() {
      _isLoadingLocal = true;
    });
    try {
      final bool permissionGranted = await Permission.storage.request().isGranted ||
          await Permission.audio.request().isGranted;
      if (!permissionGranted) {
        if (mounted) setState(() => _isLoadingLocal = false);
        return;
      }

      final List<AssetPathEntity> paths = await PhotoManager.getAssetPathList(type: RequestType.audio);
      if (paths.isEmpty) {
        if (mounted) setState(() => _isLoadingLocal = false);
        return;
      }

      final List<AssetEntity> assets = await paths.first.getAssetListRange(start: 0, end: 100);
      final List<Map<String, dynamic>> tempLocalList = [];
      for (final asset in assets) {
        final file = await asset.file;
        if (file != null) {
          tempLocalList.add({
            'audioName': (asset.title ?? '').replaceAll(RegExp(r'\.[^.]+$'), ''),
            'artistName': 'Local File',
            'imageUrl': '',
            'audioUrl': file.path,
          });
        }
      }
      if (mounted) {
        setState(() {
          _localSongs = tempLocalList;
          _isLoadingLocal = false;
        });
      }
    } catch (e) {
      debugPrint('Error fetching local files: $e');
      if (mounted) setState(() => _isLoadingLocal = false);
    }
  }

  Future<void> _fetchDownloadedSongs() async {
    setState(() {
      _isLoadingDownloads = true;
    });
    try {
      final list = await AudioCacheManager.instance.getDownloadedSongs();
      if (mounted) {
        setState(() {
          _downloadedSongs = list;
          _isLoadingDownloads = false;
        });
      }
    } catch (e) {
      debugPrint('Error fetching downloaded songs: $e');
      if (mounted) setState(() => _isLoadingDownloads = false);
    }
  }

  Future<void> _playSong(Map<String, dynamic> song) async {
    final String url = song['audioUrl'] ?? '';
    if (url.isEmpty || _player == null) return;

    setState(() {
      _pendingAudioMap = song;
      _isAudioLoading = true;
      _isPlaying = true;
    });

    try {
      final cachedPath = await AudioCacheManager.instance.getCachedFilePath(url);
      await _player!.stop().catchError((_) {});

      if (cachedPath != null && File(cachedPath).existsSync()) {
        await _player!.play(DeviceFileSource(cachedPath)).catchError((_) {});
      } else if (url.startsWith('http')) {
        await _player!.play(UrlSource(url)).catchError((_) {});
      } else if (File(url).existsSync()) {
        await _player!.play(DeviceFileSource(url)).catchError((_) {});
      }
    } catch (e) {
      debugPrint('Error playing preview: $e');
      if (mounted) setState(() => _isAudioLoading = false);
    }
  }

  Future<void> _togglePlayPause() async {
    if (_player == null || _pendingAudioMap == null) return;
    if (_isPlaying) {
      await _player!.pause();
      setState(() {
        _isPlaying = false;
      });
    } else {
      final url = _pendingAudioMap!['audioUrl'] ?? '';
      if (url.isNotEmpty) {
        _playSong(_pendingAudioMap!);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.only(
        top: 16,
        left: 16,
        right: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      height: MediaQuery.of(context).size.height * 0.75,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Drag handle
          Center(
            child: Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Header Title
          const Text(
            'Background Music 🎵',
            style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 16),

          // Source Toggles Row (Online / Media / Downloads)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _buildSourceTab('Online', Icons.cloud_outlined, 'Online'),
              const SizedBox(width: 12),
              _buildSourceTab('Media', Icons.phone_android_outlined, 'Media', onSelect: () {
                if (_localSongs.isEmpty) _fetchLocalSongs();
              }),
              const SizedBox(width: 12),
              _buildSourceTab('Downloads', Icons.download_done_rounded, 'Downloads', onSelect: () {
                _fetchDownloadedSongs();
              }),
            ],
          ),
          const SizedBox(height: 16),

          // Search Bar (Only for Online tab)
          if (_sheetSourceMode == 'Online') ...[
            Container(
              height: 44,
              decoration: BoxDecoration(
                color: const Color(0xFF24252A),
                borderRadius: BorderRadius.circular(12),
              ),
              child: TextField(
                controller: _searchController,
                style: const TextStyle(color: Colors.white, fontSize: 14),
                onChanged: (val) {
                  _searchQuery = val;
                  if (_searchDebounce?.isActive ?? false) _searchDebounce!.cancel();
                  _searchDebounce = Timer(const Duration(milliseconds: 450), () {
                    _performSearch(val);
                  });
                },
                onSubmitted: (val) {
                  if (_searchDebounce?.isActive ?? false) _searchDebounce!.cancel();
                  _performSearch(val);
                },
                decoration: InputDecoration(
                  hintText: 'Search songs...',
                  hintStyle: const TextStyle(color: Colors.white38, fontSize: 14),
                  prefixIcon: const Icon(Icons.search, color: Colors.white54, size: 20),
                  suffixIcon: _searchController.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear, color: Colors.white70, size: 18),
                          onPressed: () {
                            _searchController.clear();
                            _searchQuery = '';
                            _performSearch('');
                          },
                        )
                      : null,
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],

          // Main Song List View
          Expanded(
            child: _buildSongListForCurrentMode(),
          ),

          // Floating Mini Player Card
          if (_pendingAudioMap != null) _buildMiniPlayer(),
        ],
      ),
    );
  }

  Widget _buildSourceTab(String label, IconData icon, String mode, {VoidCallback? onSelect}) {
    final isSelected = _sheetSourceMode == mode;
    return GestureDetector(
      onTap: () {
        setState(() {
          _sheetSourceMode = mode;
        });
        onSelect?.call();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 7),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFFFFD60A) : const Color(0xFF24252A),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: isSelected ? Colors.black : Colors.white70),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                color: isSelected ? Colors.black : Colors.white70,
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSongListForCurrentMode() {
    if (_sheetSourceMode == 'Online') {
      if (_isLoading) {
        return const Center(child: CircularProgressIndicator(color: Colors.white));
      }
      if (_apiSongs.isEmpty) {
        return const Center(
          child: Text('No songs found', style: TextStyle(color: Colors.white54, fontSize: 15)),
        );
      }
      return ListView.builder(
        controller: _onlineScrollController,
        padding: const EdgeInsets.only(bottom: 8),
        itemCount: _apiSongs.length + (_hasMoreOnline ? 1 : 0),
        itemBuilder: (context, index) {
          if (index == _apiSongs.length) {
            return const Padding(
              padding: EdgeInsets.all(16.0),
              child: Center(
                child: CircularProgressIndicator(color: Color(0xFFFFD60A), strokeWidth: 2),
              ),
            );
          }
          final song = _apiSongs[index];
          return _buildSongItem(song, isOnline: true);
        },
      );
    } else if (_sheetSourceMode == 'Media') {
      if (_isLoadingLocal) {
        return const Center(child: CircularProgressIndicator(color: Colors.white));
      }
      if (_localSongs.isEmpty) {
        return Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.music_off_outlined, color: Colors.white38, size: 40),
              const SizedBox(height: 12),
              const Text('No local audio files found', style: TextStyle(color: Colors.white54, fontSize: 14)),
              const SizedBox(height: 12),
              ElevatedButton.icon(
                onPressed: _fetchLocalSongs,
                icon: const Icon(Icons.refresh, size: 16),
                label: const Text('Scan Storage'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFFFD60A),
                  foregroundColor: Colors.black,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                ),
              ),
            ],
          ),
        );
      }
      return ListView.builder(
        padding: const EdgeInsets.only(bottom: 8),
        itemCount: _localSongs.length,
        itemBuilder: (context, index) => _buildSongItem(_localSongs[index], isLocal: true),
      );
    } else {
      // Downloads
      if (_isLoadingDownloads) {
        return const Center(child: CircularProgressIndicator(color: Colors.white));
      }
      if (_downloadedSongs.isEmpty) {
        return const Center(
          child: Text('No downloaded songs found.', style: TextStyle(color: Colors.white54, fontSize: 14)),
        );
      }
      return ListView.builder(
        padding: const EdgeInsets.only(bottom: 8),
        itemCount: _downloadedSongs.length,
        itemBuilder: (context, index) => _buildSongItem(_downloadedSongs[index], isDownload: true),
      );
    }
  }

  Widget _buildSongItem(Map<String, dynamic> song, {bool isOnline = false, bool isLocal = false, bool isDownload = false}) {
    final isSelected = _pendingAudioMap?['audioUrl'] == song['audioUrl'] ||
        _pendingAudioMap?['audioName'] == song['audioName'];
    final title = song['audioName'] ?? 'Unknown Track';
    final artist = song['artistName'] ?? 'Original Audio';
    final imageUrl = song['imageUrl'] ?? '';
    final audioUrl = song['audioUrl'] ?? '';

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => _playSong(song),
        child: Row(
          children: [
            // Thumbnail
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: imageUrl.isNotEmpty
                  ? Image.network(
                      imageUrl,
                      width: 48,
                      height: 48,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Container(
                        width: 48,
                        height: 48,
                        color: Colors.white12,
                        child: const Icon(Icons.music_note, color: Colors.white54, size: 20),
                      ),
                    )
                  : Container(
                      width: 48,
                      height: 48,
                      color: Colors.white12,
                      child: const Icon(Icons.music_note, color: Colors.white54, size: 20),
                    ),
            ),
            const SizedBox(width: 14),

            // Title & Artist
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: isSelected ? const Color(0xFFFFD60A) : Colors.white,
                      fontSize: 15,
                      fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    artist,
                    style: const TextStyle(color: Colors.white54, fontSize: 13),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),

            // Loading / Selected / Download action button
            if (_isAudioLoading && isSelected)
              const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  color: Color(0xFFFFD60A),
                  strokeWidth: 2,
                ),
              )
            else if (isSelected)
              const Icon(Icons.check_circle, color: Color(0xFF34C759), size: 22)
            else if (isOnline || isLocal || isDownload)
              DownloadProgressButton(
                key: ValueKey('${_sheetSourceMode}_$audioUrl'),
                url: audioUrl,
                song: song,
                initialCached: isDownload,
                onStatusChanged: () {
                  if (_sheetSourceMode == 'Downloads') {
                    _fetchDownloadedSongs();
                  } else {
                    setState(() {});
                  }
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildMiniPlayer() {
    final effectiveDur = _totalDuration > Duration.zero ? _totalDuration : const Duration(seconds: 30);
    final currentMs = _currentPosition.inMilliseconds.clamp(0, effectiveDur.inMilliseconds).toDouble();
    final maxMs = effectiveDur.inMilliseconds.toDouble();
    final title = _pendingAudioMap?['audioName'] ?? 'Selected Audio';
    final artist = _pendingAudioMap?['artistName'] ?? 'Original Audio';
    final imageUrl = _pendingAudioMap?['imageUrl'] ?? '';

    return Container(
      margin: const EdgeInsets.only(top: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF2C2D35),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white12),
      ),
      child: Stack(
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 10, bottom: 12, left: 10, right: 12),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: imageUrl.isNotEmpty
                      ? Image.network(
                          imageUrl,
                          width: 42,
                          height: 42,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Container(
                            width: 42,
                            height: 42,
                            color: Colors.white12,
                            child: const Icon(Icons.music_note, color: Colors.white54, size: 20),
                          ),
                        )
                      : Container(
                          width: 42,
                          height: 42,
                          color: Colors.white12,
                          child: const Icon(Icons.music_note, color: Colors.white54, size: 20),
                        ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        artist,
                        style: const TextStyle(color: Colors.white54, fontSize: 12),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                // Play / Pause Button
                GestureDetector(
                  onTap: _togglePlayPause,
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: const BoxDecoration(color: Colors.white12, shape: BoxShape.circle),
                    child: _isAudioLoading
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(color: Colors.white, strokeWidth: 1.5),
                          )
                        : Icon(
                            _isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                            color: Colors.white,
                            size: 22,
                          ),
                  ),
                ),
                const SizedBox(width: 12),
                // Select Audio & Proceed Arrow
                GestureDetector(
                  onTap: () {
                    if (_pendingAudioMap != null) {
                      widget.onAudioSelected(_pendingAudioMap!);
                    }
                  },
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: const BoxDecoration(color: Color(0xFFFFD60A), shape: BoxShape.circle),
                    child: const Icon(Icons.arrow_forward_rounded, color: Colors.black, size: 20),
                  ),
                ),
              ],
            ),
          ),
          // Live Progress Bar along the bottom of the card
          Positioned(
            bottom: 0,
            left: 10,
            right: 12,
            child: Container(
              height: 2.5,
              decoration: BoxDecoration(
                color: Colors.white12,
                borderRadius: BorderRadius.circular(1.25),
              ),
              child: Align(
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: maxMs > 0 ? (currentMs / maxMs) : 0.0,
                  child: Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFD60A),
                      borderRadius: BorderRadius.circular(1.25),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
