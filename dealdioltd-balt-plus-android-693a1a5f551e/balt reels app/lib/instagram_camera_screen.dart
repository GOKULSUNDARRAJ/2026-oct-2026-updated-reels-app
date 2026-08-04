import 'dart:async';
import 'dart:io';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:image_picker/image_picker.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:http/http.dart' as http;
import 'edit_reel_screen.dart';

class InstagramCameraScreen extends StatefulWidget {
  final String initialMode;
  const InstagramCameraScreen({super.key, this.initialMode = 'REEL'});

  @override
  State<InstagramCameraScreen> createState() => _InstagramCameraScreenState();
}

class _InstagramCameraScreenState extends State<InstagramCameraScreen> with SingleTickerProviderStateMixin {
  CameraController? _cameraController;
  List<CameraDescription> _cameras = [];
  bool _isCameraInitialized = false;

  bool _isRecording = false;
  double _recordingProgress = 0.0;
  int _selectedLength = 15; // 15, 30, 60, 90
  String _selectedSpeed = '1x'; // '0.3x', '0.5x', '1x', '2x', '3x'
  bool _isFlashOn = false;
  bool _isFrontCamera = true;
  String _activeMode = 'REEL'; // 'POST' or 'REEL'
  
  Map<String, dynamic>? _selectedAudioMap;
  Map<String, dynamic>? _pendingAudioMap;
  bool _isAudioTrimmerOpen = false;
  bool _isMusicOpen = false;
  double _audioTrimStart = 0.0;
  final ScrollController _trimScrollController = ScrollController();
  bool _isAudioLoading = false;

  AudioPlayer? _cameraAudioPlayer;
  String? _previewingUrl;
  bool _isPreviewPlaying = false;

  int _selectedEffectIndex = 1; // Default to 'Idyllic ✧♡'
  bool _isBookmarked = false;
  Timer? _recordTimer;
  int _elapsedMs = 0;

  late PageController _effectPageController;

  final List<Map<String, dynamic>> _effects = [
    {
      'name': 'No effect',
      'icon': Icons.block,
      'color': Colors.transparent,
    },
    {
      'name': 'Aqua Glitter',
      'icon': Icons.auto_awesome,
      'color': const Color(0x4400BFFF),
    },
    {
      'name': 'My Tiny Army',
      'icon': Icons.people,
      'color': const Color(0x330000FF),
    },
    {
      'name': 'Fisheye',
      'icon': Icons.remove_red_eye_outlined,
      'color': const Color(0x3300E5FF),
    },
    {
      'name': 'Bloom Light',
      'icon': Icons.wb_sunny_outlined,
      'color': const Color(0x44FF1493),
    },
    {
      'name': 'Black',
      'image': 'https://images.unsplash.com/photo-1534528741775-53994a69daeb?w=150',
      'color': const Color(0x88000000),
    },
    {
      'name': 'Dazzling',
      'image': 'https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d?w=150',
      'color': const Color(0x33FFD700),
    },
    {
      'name': 'Summer',
      'image': 'https://images.unsplash.com/photo-1517841905240-472988babdf9?w=150',
      'color': const Color(0x33FFA500),
    },
    {
      'name': 'Twilight',
      'image': 'https://images.unsplash.com/photo-1524504388940-b1c1722653e1?w=150',
      'color': const Color(0x444B0082),
    },
    {
      'name': 'Idyllic ✧♡',
      'image': 'https://images.unsplash.com/photo-1534528741775-53994a69daeb?w=150',
      'color': const Color(0x33FFB6C1),
    },
    {
      'name': 'Flame 🔥',
      'image': 'https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d?w=150',
      'icon': Icons.local_fire_department,
      'color': const Color(0x33FF4500),
    },
    {
      'name': 'Vintage 📽️',
      'image': 'https://images.unsplash.com/photo-1517841905240-472988babdf9?w=150',
      'color': const Color(0x33DAA520),
    },
    {
      'name': 'Neon Glow ⚡',
      'image': 'https://images.unsplash.com/photo-1524504388940-b1c1722653e1?w=150',
      'color': const Color(0x3300FFFF),
    },
    {
      'name': 'Indonesia 🇮🇩',
      'flag': '🇮🇩',
      'color': const Color(0x33FF0000),
    },
    {
      'name': 'Cyberpunk 🌆',
      'image': 'https://images.unsplash.com/photo-1494790108377-be9c29b29330?w=150',
      'color': const Color(0x339400D3),
    },
    {
      'name': 'Golden Hour 🌅',
      'image': 'https://images.unsplash.com/photo-1539571696357-5a69c17a67c6?w=150',
      'color': const Color(0x33FF8C00),
    },
  ];

  final List<Map<String, dynamic>> _musicCatalog = [
    {
      'audioName': 'Darling (feat. Sapna Chaudhary)',
      'artistName': 'Amanraj Gill, Komal Chaudhary',
      'imageUrl': 'https://images.unsplash.com/photo-1514525253161-7a46d19cd819?w=300',
      'audioUrl': 'https://www.soundhelix.com/examples/mp3/SoundHelix-Song-1.mp3',
      'isFeatured': true,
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
      'audioName': 'Nee Yaaro',
      'artistName': 'Anirudh Ravichander',
      'imageUrl': 'https://images.unsplash.com/photo-1506157786151-b8491531f063?w=300',
      'audioUrl': 'https://www.soundhelix.com/examples/mp3/SoundHelix-Song-4.mp3',
    },
    {
      'audioName': 'Softly',
      'artistName': 'Karan Aujla',
      'imageUrl': 'https://images.unsplash.com/photo-1493225457124-a3eb161ffa5f?w=300',
      'audioUrl': 'https://www.soundhelix.com/examples/mp3/SoundHelix-Song-5.mp3',
    },
    {
      'audioName': 'Illuminati',
      'artistName': 'Sushin Shyam, Dabzee',
      'imageUrl': 'https://images.unsplash.com/photo-1459749411175-04bf5292ceea?w=300',
      'audioUrl': 'https://www.soundhelix.com/examples/mp3/SoundHelix-Song-6.mp3',
    },
    {
      'audioName': 'Tauba Tauba',
      'artistName': 'Karan Aujla',
      'imageUrl': 'https://images.unsplash.com/photo-1518609878373-06d740f60d8b?w=300',
      'audioUrl': 'https://www.soundhelix.com/examples/mp3/SoundHelix-Song-7.mp3',
    },
  ];

  final List<int> _lengthOptions = [15, 30, 60, 90];
  final List<String> _speedOptions = ['0.3x', '0.5x', '1x', '2x', '3x'];

  @override
  void initState() {
    super.initState();
    _activeMode = widget.initialMode;
    _initRealCamera();
    _cameraAudioPlayer = AudioPlayer();
    _cameraAudioPlayer!.onPlayerStateChanged.listen((state) {
      print("[AudioPlayer Log] Player state changed to: $state");
      if (state == PlayerState.playing || state == PlayerState.paused || state == PlayerState.completed) {
        setState(() {
          _isAudioLoading = false;
        });
      }
    });
    _cameraAudioPlayer!.setAudioContext(AudioContext(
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
    _effectPageController = PageController(
      initialPage: _selectedEffectIndex,
      viewportFraction: 0.23, // Increased spacing between circular thumbnails
    );
    _trimScrollController.addListener(() {
      if (_trimScrollController.hasClients && _trimScrollController.position.maxScrollExtent > 0) {
        final double progress = (_trimScrollController.offset / _trimScrollController.position.maxScrollExtent).clamp(0.0, 1.0);
        setState(() {
          _audioTrimStart = progress;
        });
        if (_isAudioTrimmerOpen && _isPreviewPlaying && _cameraAudioPlayer != null) {
          final int targetMs = (progress * 30000).round();
          _cameraAudioPlayer!.seek(Duration(milliseconds: targetMs)).catchError((_) {});
        }
      }
    });

    for (final song in _musicCatalog) {
      if (song['audioUrl'] != null) {
        _preCacheAudio(song['audioUrl']);
      }
    }
  }

  Future<String?> _getCachedAudioPath(String url) async {
    if (url.isEmpty) return null;
    try {
      final tempDir = Directory.systemTemp.path;
      final fileName = 'audio_cache_${url.hashCode}.mp3';
      final file = File('$tempDir/$fileName');
      if (file.existsSync() && file.lengthSync() > 1000) {
        return file.path;
      }
    } catch (_) {}
    return null;
  }

  void _preCacheAudio(String url) {
    if (url.isEmpty) return;
    try {
      final tempDir = Directory.systemTemp.path;
      final fileName = 'audio_cache_${url.hashCode}.mp3';
      final file = File('$tempDir/$fileName');
      if (!file.existsSync() || file.lengthSync() <= 1000) {
        http.get(Uri.parse(url)).then((res) {
          if (res.statusCode == 200) {
            file.writeAsBytesSync(res.bodyBytes);
          }
        }).catchError((_) {});
      }
    } catch (_) {}
  }

  Future<void> _playAudioFast(String url, {Duration? position}) async {
    if (_cameraAudioPlayer == null || url.isEmpty) return;
    print("[AudioPlayer Log] Starting fast play for url: $url");
    setState(() {
      _isAudioLoading = true;
    });
    try {
      await _cameraAudioPlayer!.stop().catchError((_) {});

      final cachedPath = await _getCachedAudioPath(url);
      if (cachedPath != null) {
        print("[AudioPlayer Log] Local cache hit: $cachedPath. Playing instantly.");
        _cameraAudioPlayer!.setVolume(1.0).catchError((_) {});
        _cameraAudioPlayer!.play(DeviceFileSource(cachedPath), position: position).then((_) {
          setState(() {
            _isAudioLoading = false;
          });
        }).catchError((_) {});
        return;
      }

      print("[AudioPlayer Log] Local cache miss. Streaming directly from URL: $url");
      _cameraAudioPlayer!.setVolume(1.0).catchError((_) {});
      _cameraAudioPlayer!.play(UrlSource(url), position: position).then((_) {
        setState(() {
          _isAudioLoading = false;
        });
      }).catchError((_) {});

      final tempDir = Directory.systemTemp.path;
      final fileName = 'audio_cache_${url.hashCode}.mp3';
      final file = File('$tempDir/$fileName');
      print("[AudioPlayer Log] Initiating background pre-cache download to: ${file.path}");
      http.get(Uri.parse(url)).then((response) {
        if (response.statusCode == 200) {
          file.writeAsBytes(response.bodyBytes).then((_) {
            print("[AudioPlayer Log] Pre-cache download completed and saved successfully.");
          }).catchError((e) {
            print("[AudioPlayer Log] Failed to save pre-cached audio file: $e");
          });
        } else {
          print("[AudioPlayer Log] Pre-cache download HTTP failure: ${response.statusCode}");
        }
      }).catchError((e) {
        print("[AudioPlayer Log] Pre-cache download request failed: $e");
      });
    } catch (e) {
      print("[AudioPlayer Log] Fast audio play error: $e");
      _cameraAudioPlayer?.play(UrlSource(url), position: position).then((_) {
        setState(() {
          _isAudioLoading = false;
        });
      }).catchError((_) {});
    }
  }

  Future<void> _initRealCamera() async {
    try {
      _cameras = await availableCameras();
      if (_cameras.isNotEmpty) {
        final targetCamera = _cameras.firstWhere(
          (c) => c.lensDirection == (_isFrontCamera ? CameraLensDirection.front : CameraLensDirection.back),
          orElse: () => _cameras.first,
        );
        _cameraController = CameraController(
          targetCamera,
          ResolutionPreset.high,
          enableAudio: true,
        );
        await _cameraController!.initialize();
        if (mounted) {
          setState(() {
            _isCameraInitialized = true;
          });
        }
      }
    } catch (e) {
      print('Camera initialization error: $e');
    }
  }

  Future<void> _flipCamera() async {
    setState(() {
      _isFrontCamera = !_isFrontCamera;
      _isCameraInitialized = false;
    });
    await _cameraController?.dispose();
    _cameraController = null;
    await _initRealCamera();
  }

  void _toggleSpeed() {
    final currentIndex = _speedOptions.indexOf(_selectedSpeed);
    final nextIndex = (currentIndex + 1) % _speedOptions.length;
    setState(() {
      _selectedSpeed = _speedOptions[nextIndex];
    });
  }

  void _toggleLength() {
    final currentIndex = _lengthOptions.indexOf(_selectedLength);
    final nextIndex = (currentIndex + 1) % _lengthOptions.length;
    setState(() {
      _selectedLength = _lengthOptions[nextIndex];
    });
  }

  Future<void> _startRecording() async {
    setState(() {
      _isRecording = true;
      _recordingProgress = 0.0;
      _elapsedMs = 0;
    });

    if (_isCameraInitialized && _cameraController != null && _cameraController!.value.isInitialized) {
      try {
        await _cameraController!.startVideoRecording();
      } catch (e) {
        print('Error starting video recording: $e');
      }
    }

    if (_selectedAudioMap != null && _selectedAudioMap!['audioUrl'] != null) {
      try {
        final double trimSec = (_selectedAudioMap!['trimStart'] is num)
            ? (_selectedAudioMap!['trimStart'] as num).toDouble()
            : 0.0;
        _playAudioFast(
          _selectedAudioMap!['audioUrl'],
          position: Duration(milliseconds: (trimSec * 1000).round()),
        );
      } catch (e) {
        print('Audio play error during record: $e');
      }
    }

    final totalMs = _selectedLength * 1000;
    _recordTimer?.cancel();
    _recordTimer = Timer.periodic(const Duration(milliseconds: 30), (timer) {
      _elapsedMs += 30;
      if (_elapsedMs >= totalMs) {
        _stopRecordingAndProceed();
      } else {
        setState(() {
          _recordingProgress = (_elapsedMs / totalMs).clamp(0.0, 1.0);
        });
      }
    });
  }

  Future<void> _takePhotoAndProceed() async {
    _cameraAudioPlayer?.stop();
    String? photoPath;

    if (_isCameraInitialized && _cameraController != null && _cameraController!.value.isInitialized) {
      try {
        final XFile photo = await _cameraController!.takePicture();
        photoPath = photo.path;
      } catch (e) {
        print('Error taking picture in POST mode: $e');
      }
    }

    if (!mounted) return;

    final activeEffect = _effects[_selectedEffectIndex];

    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (context) => EditReelScreen(
          isVideo: false,
          mediaPath: photoPath,
          mockUrl: photoPath == null
              ? 'https://images.unsplash.com/photo-1534528741775-53994a69daeb?w=800'
              : null,
          initialFilterName: activeEffect['name'],
          initialAudio: _selectedAudioMap,
        ),
      ),
    );
  }

  Future<void> _stopRecordingAndProceed() async {
    _recordTimer?.cancel();
    _recordTimer = null;
    _cameraAudioPlayer?.stop();
    setState(() {
      _isRecording = false;
    });

    String? recordedFilePath;
    if (_isCameraInitialized && _cameraController != null && _cameraController!.value.isRecordingVideo) {
      try {
        final file = await _cameraController!.stopVideoRecording();
        recordedFilePath = file.path;
      } catch (e) {
        print('Error stopping video recording: $e');
      }
    }

    if (!mounted) return;

    final activeEffect = _effects[_selectedEffectIndex];

    if (_activeMode == 'POST') {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (context) => EditReelScreen(
            isVideo: false,
            mediaPath: recordedFilePath,
            mockUrl: recordedFilePath == null
                ? 'https://images.unsplash.com/photo-1534528741775-53994a69daeb?w=800'
                : null,
            initialFilterName: activeEffect['name'],
            initialAudio: _selectedAudioMap,
          ),
        ),
      );
    } else {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (context) => EditReelScreen(
            isVideo: true,
            mediaPath: recordedFilePath,
            mockUrl: recordedFilePath == null
                ? 'https://flutter.github.io/assets-for-api-docs/assets/videos/bee.mp4'
                : null,
            initialFilterName: activeEffect['name'],
            initialAudio: _selectedAudioMap,
          ),
        ),
      );
    }
  }

  List<Map<String, dynamic>> _apiSongs = [];
  bool _isLoadingApiSongs = false;
  Timer? _searchDebounceTimer;

  Future<void> _fetchSongsFromApi(String query, String category, StateSetter setModalState) async {
    // Only show loading spinner if user explicitly typed a search query
    if (query.trim().isNotEmpty) {
      setModalState(() {
        _isLoadingApiSongs = true;
      });
    }

    try {
      String searchTerm = query.trim();
      if (searchTerm.isEmpty) {
        if (category == 'Trending') {
          searchTerm = 'anirudh';
        } else if (category == 'Saved') {
          searchTerm = 'vijay';
        } else if (category == 'Original audio') {
          searchTerm = 'thiraitv';
        } else {
          searchTerm = 'anirudh';
        }
      }

      final url = Uri.parse('http://aruvi.thirai.net/api/search?q=${Uri.encodeComponent(searchTerm)}&page=1&limit=30');
      final response = await http.get(url).timeout(const Duration(milliseconds: 1500));

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        if (decoded['status'] == true && decoded['songs'] != null) {
          final List<dynamic> rawSongs = decoded['songs'];
          final List<Map<String, dynamic>> fetchedList = [];
          for (final item in rawSongs) {
            final title = item['audioName'] ?? item['name'] ?? item['title'] ?? 'Unknown Track';
            final artist = item['categoryName'] ?? item['artist'] ?? item['artistName'] ?? 'Original Audio';
            final imageUrl = item['imageUrl'] ?? item['image'] ?? item['cover'] ?? '';
            final audioUrl = item['audioUrl'] ?? item['url'] ?? item['mp3'] ?? '';

            if (audioUrl.toString().isNotEmpty) {
              final songMap = {
                'audioName': title,
                'artistName': artist,
                'imageUrl': imageUrl.isNotEmpty
                    ? imageUrl
                    : 'https://images.unsplash.com/photo-1514525253161-7a46d19cd819?w=300',
                'audioUrl': audioUrl,
              };
              fetchedList.add(songMap);
              _preCacheAudio(audioUrl.toString());
            }
          }

          if (fetchedList.isNotEmpty) {
            setModalState(() {
              _apiSongs = fetchedList;
              _isLoadingApiSongs = false;
            });
            return;
          }
        }
      }
    } catch (e) {
      print('Error fetching songs from primary API: $e');
    }

    // Fast iTunes search fallback (1.5s timeout max)
    try {
      String searchTerm = query.trim().isEmpty ? 'trending hindi punjabi' : query.trim();
      final url = Uri.parse('https://itunes.apple.com/search?term=${Uri.encodeComponent(searchTerm)}&media=music&limit=30');
      final response = await http.get(url).timeout(const Duration(milliseconds: 1500));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final results = data['results'] as List<dynamic>? ?? [];

        final List<Map<String, dynamic>> fetchedList = [];
        for (final item in results) {
          final trackName = item['trackName']?.toString();
          final previewUrl = item['previewUrl']?.toString();
          final artistName = item['artistName']?.toString() ?? 'Artist';
          final rawArt = item['artworkUrl100']?.toString() ?? '';
          final imageUrl = rawArt.replaceAll('100x100bb', '300x300bb');

          if (trackName != null && previewUrl != null && previewUrl.isNotEmpty) {
            fetchedList.add({
              'audioName': trackName,
              'artistName': artistName,
              'imageUrl': imageUrl.isNotEmpty
                  ? imageUrl
                  : 'https://images.unsplash.com/photo-1514525253161-7a46d19cd819?w=300',
              'audioUrl': previewUrl,
            });
            _preCacheAudio(previewUrl);
          }
        }

        if (fetchedList.isNotEmpty) {
          setModalState(() {
            _apiSongs = fetchedList;
            _isLoadingApiSongs = false;
          });
          return;
        }
      }
    } catch (e) {
      print('Error fetching fallback iTunes songs: $e');
    }

    setModalState(() {
      _isLoadingApiSongs = false;
    });
  }

  String _activeMusicTab = 'For you';
  String _musicSearchQuery = '';

  void _openMusicPickerSheet(BuildContext context) {
    setState(() {
      _isMusicOpen = true;
    });
    if (_apiSongs.isEmpty && !_isLoadingApiSongs) {
      _fetchSongsFromApi('', 'For you', (fn) { setState(fn); });
    }
  }

  Widget _buildMusicPanelWidget() {
    final displaySongs = _apiSongs.isNotEmpty ? _apiSongs : _musicCatalog;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        children: [
          // Drag Handle / Close indicator
          const SizedBox(height: 8),
          GestureDetector(
            onTap: () {
              setState(() {
                _isMusicOpen = false;
              });
            },
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Search & Import row
          Row(
            children: [
              Expanded(
                child: Container(
                  height: 40,
                  decoration: BoxDecoration(
                    color: const Color(0xFF2C2C2E),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: TextField(
                    style: const TextStyle(color: Colors.white),
                    textInputAction: TextInputAction.search,
                    onChanged: (val) {
                      _musicSearchQuery = val;
                      _searchDebounceTimer?.cancel();
                      _searchDebounceTimer = Timer(const Duration(milliseconds: 350), () {
                        _fetchSongsFromApi(val, _activeMusicTab, (fn) { setState(fn); });
                      });
                    },
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search, color: Colors.white30, size: 18),
                      hintText: 'Search...',
                      hintStyle: TextStyle(color: Colors.white30, fontSize: 14),
                      border: InputBorder.none,
                      contentPadding: EdgeInsets.symmetric(vertical: 10),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              GestureDetector(
                onTap: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Importing custom track...')),
                  );
                },
                child: Container(
                  height: 40,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: const Color(0xFF2C2C2E),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.library_music_outlined, color: Colors.white, size: 16),
                      SizedBox(width: 6),
                      Text(
                        'Import',
                        style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Tabs
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: ['For you', 'Trending', 'Saved', 'Original audio'].map((label) {
                final bool isActive = _activeMusicTab == label;
                return GestureDetector(
                  onTap: () {
                    setState(() {
                      _activeMusicTab = label;
                      _apiSongs.clear();
                    });
                    _fetchSongsFromApi(_musicSearchQuery, label, (fn) { setState(fn); });
                  },
                  child: Container(
                    margin: const EdgeInsets.only(right: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    decoration: BoxDecoration(
                      color: isActive ? Colors.white : const Color(0xFF2C2C2E),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      label,
                      style: TextStyle(
                        color: isActive ? Colors.black : Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 16),

          // List
          Expanded(
            child: _isLoadingApiSongs
                ? const Center(
                    child: CircularProgressIndicator(
                      valueColor: AlwaysStoppedAnimation<Color>(Colors.white38),
                    ),
                  )
                : displaySongs.isEmpty
                    ? const Center(
                        child: Text(
                          'No songs found',
                          style: TextStyle(color: Colors.white38),
                        ),
                      )
                    : ListView.builder(
                        itemCount: displaySongs.length,
                        itemBuilder: (context, index) {
                          final song = displaySongs[index];
                          final title = song['audioName'] ?? 'Unknown';
                          final artist = song['artistName'] ?? 'Original Audio';
                          final imgUrl = song['imageUrl'] ?? '';
                          final audioUrl = song['audioUrl'] ?? '';
                          final isSelected = (_pendingAudioMap?['audioName'] == title) || (_selectedAudioMap?['audioName'] == title);

                          return ListTile(
                            contentPadding: const EdgeInsets.symmetric(vertical: 4),
                            leading: ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: imgUrl.isNotEmpty
                                  ? Image.network(
                                      imgUrl,
                                      width: 52,
                                      height: 52,
                                      fit: BoxFit.cover,
                                      errorBuilder: (context, error, stackTrace) => Container(
                                        width: 52,
                                        height: 52,
                                        color: Colors.white12,
                                        child: const Icon(Icons.music_note, color: Colors.white30),
                                      ),
                                    )
                                  : Container(
                                      width: 52,
                                      height: 52,
                                      color: Colors.white12,
                                      child: const Icon(Icons.music_note, color: Colors.white30),
                                    ),
                            ),
                            title: Text(
                              title,
                              style: TextStyle(
                                color: isSelected ? const Color(0xFFFFD60A) : Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                            ),
                            subtitle: Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(
                                artist,
                                style: const TextStyle(color: Colors.white38, fontSize: 11),
                              ),
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  isSelected ? Icons.check_circle_rounded : Icons.bookmark_border_rounded,
                                  color: isSelected ? const Color(0xFF34C759) : Colors.white54,
                                  size: 20,
                                ),
                              ],
                            ),
                            onTap: () {
                              if (audioUrl.isNotEmpty) {
                                setState(() {
                                  _pendingAudioMap = song;
                                  _previewingUrl = audioUrl;
                                  _isPreviewPlaying = true;
                                });
                                _playAudioFast(audioUrl);
                              }
                            },
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildAudioTrimmerOverlay() {
    final song = _pendingAudioMap ?? _selectedAudioMap;
    if (song == null) return const SizedBox.shrink();

    final String songUrl = song['audioUrl'] ?? '';
    final String title = song['audioName'] ?? 'Selected Audio';
    final String artist = song['artistName'] ?? 'Artist';
    final String? imageUrl = song['imageUrl'];

    const double waveformHeight = 50.0;
    const double barWidth = 3.0;
    const double barSpacing = 5.0;
    const double step = barWidth + barSpacing;

    return Positioned.fill(
      child: Material(
        color: Colors.transparent,
        child: Stack(
          children: [
            // Dark gradient backdrop over camera preview
            Positioned.fill(
              child: Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.black87, Colors.black54, Colors.black87],
                  ),
                ),
              ),
            ),

            // Top Header: Back Arrow, Thumbnail + Title/Artist, Done Button
            Positioned(
              top: 40, left: 16, right: 16,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // Left Back Arrow
                  Positioned(
                    left: 0,
                    top: 10,
                    child: GestureDetector(
                      onTap: () {
                        _cameraAudioPlayer?.stop();
                        setState(() {
                          _isAudioTrimmerOpen = false;
                        });
                        _openMusicPickerSheet(context);
                      },
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: const BoxDecoration(
                          color: Colors.black38,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.arrow_back_rounded, color: Colors.white, size: 22),
                      ),
                    ),
                  ),

                  // Center Thumbnail + Title + Artist
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: imageUrl != null && imageUrl.isNotEmpty
                            ? Image.network(
                                imageUrl,
                                width: 54, height: 54, fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => Container(
                                  width: 54, height: 54, color: Colors.white12,
                                  child: const Icon(Icons.music_note, color: Colors.white54, size: 28),
                                ),
                              )
                            : Container(
                                width: 54, height: 54, color: Colors.white12,
                                child: const Icon(Icons.music_note, color: Colors.white54, size: 28),
                              ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        title,
                        style: const TextStyle(
                          color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16,
                        ),
                        textAlign: TextAlign.center,
                        maxLines: 1, overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        artist,
                        style: const TextStyle(
                          color: Colors.white70, fontSize: 13,
                        ),
                        textAlign: TextAlign.center,
                        maxLines: 1, overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),

                  // Right Done Button
                  Positioned(
                    right: 0,
                    top: 10,
                    child: GestureDetector(
                      onTap: () {
                        _cameraAudioPlayer?.stop();
                        final double songDurationSeconds = 30.0;
                        final double cropStartSec = _audioTrimStart * songDurationSeconds;

                        final updated = Map<String, dynamic>.from(song);
                        updated['trimStart'] = cropStartSec;

                        setState(() {
                          _selectedAudioMap = updated;
                          _isAudioTrimmerOpen = false;
                          _isPreviewPlaying = false;
                        });
                      },
                      child: const Text(
                        'Done',
                        style: TextStyle(
                          color: Colors.white, fontWeight: FontWeight.bold, fontSize: 17,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Bottom Section: Hint text + Play/Pause button + Dot indicators + Instagram Waveform Scrubber
            Positioned(
              bottom: 50, left: 0, right: 0,
              child: Column(
                children: [
                  const Text(
                    'Choose the part you want for your reel.',
                    style: TextStyle(
                      color: Colors.white70, fontSize: 14, fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Play / Pause Circle Button
                  GestureDetector(
                    onTap: () async {
                      if (_isPreviewPlaying) {
                        await _cameraAudioPlayer?.pause();
                        setState(() { _isPreviewPlaying = false; });
                      } else {
                        if (songUrl.isNotEmpty) {
                          final double cropStartSec = _audioTrimStart * 30.0;
                          _playAudioFast(
                            songUrl,
                            position: Duration(milliseconds: (cropStartSec * 1000).round()),
                          );
                          setState(() { _isPreviewPlaying = true; });
                        }
                      }
                    },
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.black45,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white30, width: 1.5),
                      ),
                      child: Icon(
                        _isPreviewPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                        color: Colors.white, size: 28,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),

                  // Dot Indicators
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(width: 6, height: 6, decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white38)),
                      const SizedBox(width: 4),
                      Container(width: 8, height: 8, decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.redAccent)),
                      const SizedBox(width: 4),
                      Container(width: 6, height: 6, decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white38)),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // Instagram Waveform Scrubber Box (Yellow/Pink Frame + Scrollable Bars)
                  SizedBox(
                    width: double.infinity,
                    height: waveformHeight + 12,
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final double screenWidth = constraints.maxWidth;
                        final double cropWindowWidth = screenWidth * 0.35;
                        final double trackWidth = screenWidth * 2.5;
                        final double horizontalPadding = (screenWidth - cropWindowWidth) / 2;

                        final int barCount = (trackWidth / step).floor();
                        final double actualStep = trackWidth / (barCount - 1);
                        final double maxScroll = trackWidth - cropWindowWidth;
                        final double scrollOffset = _trimScrollController.hasClients
                            ? _trimScrollController.offset
                            : _audioTrimStart * maxScroll;

                        return Stack(
                          alignment: Alignment.center,
                          children: [
                            Positioned.fill(
                              child: SingleChildScrollView(
                                controller: _trimScrollController,
                                scrollDirection: Axis.horizontal,
                                physics: const ClampingScrollPhysics(),
                                child: Padding(
                                  padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
                                  child: Container(
                                    width: trackWidth,
                                    height: waveformHeight,
                                    alignment: Alignment.center,
                                    child: Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      crossAxisAlignment: CrossAxisAlignment.center,
                                      children: List.generate(barCount, (i) {
                                        final double barPos = i * actualStep;
                                        final bool inHighlight = barPos >= scrollOffset - 1.0 && barPos <= scrollOffset + cropWindowWidth + 1.0;
                                        final double h = 12.0 + 16.0 * ((((i * 7 + 13) % 17) / 17.0));
                                        return Container(
                                          width: barWidth,
                                          height: h,
                                          decoration: BoxDecoration(
                                            borderRadius: BorderRadius.circular(1.5),
                                            color: inHighlight ? Colors.white : Colors.white38,
                                          ),
                                        );
                                      }),
                                    ),
                                  ),
                                ),
                              ),
                            ),

                            // Fixed Center Yellow/Pink Selection Frame
                            IgnorePointer(
                              child: SizedBox(
                                width: cropWindowWidth,
                                height: waveformHeight + 10,
                                child: Stack(
                                  children: [
                                    // Top & Bottom White borders
                                    Positioned(
                                      top: 0, left: 0, right: 0,
                                      child: Container(height: 2.5, color: Colors.white),
                                    ),
                                    Positioned(
                                      bottom: 0, left: 0, right: 0,
                                      child: Container(height: 2.5, color: Colors.white),
                                    ),
                                    // Left Yellow Handle
                                    Positioned(
                                      top: 0, bottom: 0, left: 0,
                                      child: Container(
                                        width: 8,
                                        decoration: const BoxDecoration(
                                          color: Color(0xFFFFC107),
                                          borderRadius: BorderRadius.only(
                                            topLeft: Radius.circular(8),
                                            bottomLeft: Radius.circular(8),
                                          ),
                                        ),
                                      ),
                                    ),
                                    // Right Pink Handle
                                    Positioned(
                                      top: 0, bottom: 0, right: 0,
                                      child: Container(
                                        width: 8,
                                        decoration: const BoxDecoration(
                                          color: Color(0xFFE91E63),
                                          borderRadius: BorderRadius.only(
                                            topRight: Radius.circular(8),
                                            bottomRight: Radius.circular(8),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _openEffectsSheet(BuildContext context) {
    String activeCategory = 'TRENDING';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1B1D22),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (modalContext) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Container(
              height: MediaQuery.of(context).size.height * 0.72,
              padding: const EdgeInsets.only(top: 10),
              child: Column(
                children: [
                  // Top Drag handle
                  Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white30,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),

                  const SizedBox(height: 12),

                  // Top Header Action Bar (Search | Saved | Sparkle Tab | Categories)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          IconButton(
                            icon: const Icon(Icons.search, color: Colors.white70, size: 22),
                            onPressed: () {},
                          ),
                          IconButton(
                            icon: const Icon(Icons.bookmark_border, color: Colors.white70, size: 22),
                            onPressed: () {},
                          ),
                          // Sparkle Icon (Active Indicator)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            decoration: const BoxDecoration(
                              border: Border(bottom: BorderSide(color: Colors.white, width: 2.5)),
                            ),
                            child: const Icon(Icons.auto_awesome, color: Colors.white, size: 20),
                          ),
                          const SizedBox(width: 8),
                          // Category Tabs
                          ...['TRENDING', 'REELS', 'APPEARANCE', 'AESTHETIC', 'GAMES'].map((cat) {
                            final isSelected = cat == activeCategory;
                            return GestureDetector(
                              onTap: () {
                                setModalState(() {
                                  activeCategory = cat;
                                });
                              },
                              child: Container(
                                margin: const EdgeInsets.symmetric(horizontal: 10),
                                child: Text(
                                  cat,
                                  style: TextStyle(
                                    color: isSelected ? Colors.white : Colors.white54,
                                    fontSize: 13,
                                    fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                                    letterSpacing: 0.8,
                                  ),
                                ),
                              ),
                            );
                          }).toList(),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 14),

                  // 3-Column Effects Grid
                  Expanded(
                    child: GridView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 3,
                        mainAxisSpacing: 14,
                        crossAxisSpacing: 12,
                        childAspectRatio: 0.88,
                      ),
                      itemCount: _effects.length,
                      itemBuilder: (context, index) {
                        final effect = _effects[index];
                        final isSelected = index == _selectedEffectIndex;

                        return GestureDetector(
                          onTap: () {
                            setState(() {
                              _selectedEffectIndex = index;
                            });
                            setModalState(() {});
                            if (_effectPageController.hasClients) {
                              _effectPageController.animateToPage(
                                index,
                                duration: const Duration(milliseconds: 250),
                                curve: Curves.easeOut,
                              );
                            }
                          },
                          child: Container(
                            decoration: BoxDecoration(
                              color: const Color(0xFF25272F),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: isSelected ? const Color(0xFF007AFF) : Colors.transparent,
                                width: isSelected ? 2 : 0,
                              ),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                // Circular Thumbnail
                                Container(
                                  width: 60,
                                  height: 60,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: effect['color'] != Colors.transparent
                                        ? effect['color'].withOpacity(0.9)
                                        : Colors.white12,
                                    border: Border.all(
                                      color: isSelected ? const Color(0xFF007AFF) : Colors.white24,
                                      width: isSelected ? 2.5 : 1,
                                    ),
                                    image: effect['image'] != null
                                        ? DecorationImage(
                                            image: NetworkImage(effect['image']),
                                            fit: BoxFit.cover,
                                          )
                                        : null,
                                  ),
                                  child: effect['image'] == null
                                      ? Center(
                                          child: effect['flag'] != null
                                              ? Text(effect['flag'], style: const TextStyle(fontSize: 24))
                                              : Icon(
                                                  effect['icon'] ?? Icons.auto_awesome,
                                                  color: Colors.white,
                                                  size: 26,
                                                ),
                                        )
                                      : null,
                                ),
                                const SizedBox(height: 8),
                                // Effect Name Label
                                Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 6),
                                  child: Text(
                                    effect['name'] ?? '',
                                    style: TextStyle(
                                      color: isSelected ? Colors.white : Colors.white70,
                                      fontSize: 12,
                                      fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.center,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  @override
  void dispose() {
    _recordTimer?.cancel();
    _cameraAudioPlayer?.dispose();
    _cameraController?.dispose();
    _effectPageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final activeEffect = _effects[_selectedEffectIndex];
    final selectedAudioTitle = _selectedAudioMap?['audioName'];

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            // Thin horizontal recording progress indicator bar at the top of the viewport
            if (_isRecording)
              Positioned(
                top: 4,
                left: 12,
                right: 12,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: SizedBox(
                    height: 5,
                    child: LinearProgressIndicator(
                      value: _recordingProgress,
                      backgroundColor: Colors.white24,
                      valueColor: const AlwaysStoppedAnimation<Color>(Colors.redAccent),
                    ),
                  ),
                ),
              ),

            // Real Device Camera Preview
            // Camera Preview Area
            _activeMode == 'POST'
                ? Center(
                    child: ClipRect(
                      child: Container(
                        width: MediaQuery.of(context).size.width,
                        height: MediaQuery.of(context).size.width, // 1:1 Aspect Ratio
                        color: const Color(0xFF2C2C2E),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            if (_isCameraInitialized && _cameraController != null && _cameraController!.value.isInitialized)
                              CameraPreview(_cameraController!)
                            else
                              Image.network(
                                _isFrontCamera
                                    ? 'https://images.unsplash.com/photo-1534528741775-53994a69daeb?w=800'
                                    : 'https://images.unsplash.com/photo-1517841905240-472988babdf9?w=800',
                                fit: BoxFit.cover,
                              ),
                            if (activeEffect['color'] != Colors.transparent)
                              Container(
                                color: activeEffect['color'],
                              ),
                            // Thin 3x3 White Grid overlay lines
                            CustomPaint(
                              painter: CameraGridPainter(),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                : Positioned.fill(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        color: const Color(0xFF2C2C2E),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            if (_isCameraInitialized && _cameraController != null && _cameraController!.value.isInitialized)
                              CameraPreview(_cameraController!)
                            else
                              Image.network(
                                _isFrontCamera
                                    ? 'https://images.unsplash.com/photo-1534528741775-53994a69daeb?w=800'
                                    : 'https://images.unsplash.com/photo-1517841905240-472988babdf9?w=800',
                                fit: BoxFit.cover,
                              ),
                            if (activeEffect['color'] != Colors.transparent)
                              Container(
                                color: activeEffect['color'],
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),

            // Top Bar Overlay
            Positioned(
              top: 16,
              left: 16,
              right: 16,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // Close button (X)
                  GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.black26,
                      ),
                      child: const Icon(Icons.close, color: Colors.white, size: 26),
                    ),
                  ),

                  // Flash Control
                  GestureDetector(
                    onTap: () {
                      setState(() => _isFlashOn = !_isFlashOn);
                      if (_isCameraInitialized && _cameraController != null) {
                        _cameraController!.setFlashMode(
                          _isFlashOn ? FlashMode.torch : FlashMode.off,
                        ).catchError((_) {});
                      }
                    },
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.black26,
                      ),
                      child: Icon(
                        _isFlashOn ? Icons.flash_on : Icons.flash_off_outlined,
                        color: Colors.white,
                        size: 26,
                      ),
                    ),
                  ),

                  // Settings gear or effect indicators
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.black26,
                    ),
                    child: const Icon(Icons.settings_outlined, color: Colors.white, size: 26),
                  ),
                ],
              ),
            ),

            // Add audio pill in REEL mode
            if (_activeMode == 'REEL')
              Positioned(
                top: 80,
                left: 0,
                right: 0,
                child: Center(
                  child: GestureDetector(
                    onTap: () => _openMusicPickerSheet(context),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: selectedAudioTitle != null ? const Color(0xFF007AFF) : Colors.white24,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.music_note, color: Colors.white, size: 16),
                          const SizedBox(width: 6),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 180),
                            child: Text(
                              selectedAudioTitle ?? 'Add audio',
                              style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

            // Left Sidebar Tools (Only for REEL mode)
            if (_activeMode == 'REEL')
              Positioned(
                left: 16,
                top: 140,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildSidebarItem(Icons.music_note_outlined, 'Audio', onTap: () => _openMusicPickerSheet(context)),
                    const SizedBox(height: 18),
                    _buildSidebarItem(Icons.auto_awesome_outlined, 'Effects', onTap: () => _openEffectsSheet(context)),
                    const SizedBox(height: 18),
                    _buildSidebarItem(
                      Icons.timelapse,
                      'Length',
                      valueText: '$_selectedLength',
                      onTap: _toggleLength,
                    ),
                  ],
                ),
              ),

            // Bottom Shutter Controls Block
            Positioned(
              bottom: 48,
              left: 16,
              right: 16,
              child: _isRecording
                  ? Center(
                      // Recording mode: Circular progress border + center white stop square
                      child: GestureDetector(
                        onTap: _stopRecordingAndProceed,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            SizedBox(
                              width: 86,
                              height: 86,
                              child: CustomPaint(
                                painter: CameraProgressPainter(progress: _recordingProgress),
                              ),
                            ),
                            Container(
                              width: 28,
                              height: 28,
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Horizontal effects selector row
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            // Gallery Preview Tile
                            GestureDetector(
                              onTap: () async {
                                final picker = ImagePicker();
                                if (_activeMode == 'REEL') {
                                  // Pick image or video for REEL mode
                                  final XFile? media = await picker.pickMedia();
                                  if (media != null && mounted) {
                                    final path = media.path.toLowerCase();
                                    final bool isVideoFile = path.endsWith('.mp4') || path.endsWith('.mov') ||
                                        path.endsWith('.avi') || path.endsWith('.mkv') ||
                                        path.endsWith('.webm') || path.endsWith('.3gp');
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (context) => EditReelScreen(
                                          isVideo: isVideoFile,
                                          mediaPath: media.path,
                                          initialFilterName: activeEffect['name'],
                                          initialAudio: _selectedAudioMap,
                                        ),
                                      ),
                                    );
                                  }
                                } else {
                                  // POST/STORY mode: Pick image only
                                  final XFile? media = await picker.pickImage(source: ImageSource.gallery);
                                  if (media != null && mounted) {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (context) => EditReelScreen(
                                          isVideo: false, // Go to picture edit page in POST/STORY mode
                                          mediaPath: media.path,
                                          initialFilterName: activeEffect['name'],
                                          initialAudio: _selectedAudioMap,
                                        ),
                                      ),
                                    );
                                  }
                                }
                              },
                              child: Container(
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: Colors.white, width: 2),
                                  image: const DecorationImage(
                                    image: NetworkImage('https://images.unsplash.com/photo-1534528741775-53994a69daeb?w=150'),
                                    fit: BoxFit.cover,
                                  ),
                                ),
                              ),
                            ),

                            // Dynamic Filters Carousel Row (centered)
                            Expanded(
                              child: _activeMode == 'REEL'
                                  ? SizedBox(
                                      height: 86,
                                      child: PageView.builder(
                                        controller: _effectPageController,
                                        itemCount: _effects.length,
                                        physics: const BouncingScrollPhysics(),
                                        onPageChanged: (index) {
                                          setState(() {
                                            _selectedEffectIndex = index;
                                          });
                                        },
                                        itemBuilder: (context, index) {
                                          final isCenter = index == _selectedEffectIndex;
                                          return Center(
                                            child: UnconstrainedBox(
                                              child: _buildEffectPreviewCircle(
                                                index,
                                                size: isCenter ? 76 : 42,
                                                isCenter: isCenter,
                                              ),
                                            ),
                                          );
                                        },
                                      ),
                                    )
                                  : Center(
                                      // Simple plain capture button for POST mode
                                      child: GestureDetector(
                                        onTap: _takePhotoAndProceed,
                                        child: Container(
                                          width: 80,
                                          height: 80,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            border: Border.all(color: Colors.white, width: 5),
                                            color: Colors.transparent,
                                          ),
                                          padding: const EdgeInsets.all(4),
                                          child: Container(
                                            decoration: const BoxDecoration(
                                              shape: BoxShape.circle,
                                              color: Colors.white,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                            ),

                            // Camera Flip Switch Button
                            GestureDetector(
                              onTap: _flipCamera,
                              child: Container(
                                width: 44,
                                height: 44,
                                decoration: const BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Colors.black26,
                                ),
                                child: const Icon(Icons.cameraswitch_outlined, color: Colors.white, size: 24),
                              ),
                            ),
                          ],
                        ),
                        if (_activeMode == 'REEL') ...[
                          const SizedBox(height: 18),
                          // Active filter name badge pill: [Bookmark] Name [Close]
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                            decoration: BoxDecoration(
                              color: Colors.black.withOpacity(0.55),
                              borderRadius: BorderRadius.circular(24),
                              border: Border.all(color: Colors.white12),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                GestureDetector(
                                  onTap: () => setState(() => _isBookmarked = !_isBookmarked),
                                  child: Icon(
                                    _isBookmarked ? Icons.bookmark : Icons.bookmark_border,
                                    color: Colors.white,
                                    size: 18,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Text(
                                  activeEffect['name'] ?? 'Normal',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                GestureDetector(
                                  onTap: () {
                                    setState(() => _selectedEffectIndex = 0); // Reset to 'No effect'
                                  },
                                  child: const Icon(Icons.close, color: Colors.white70, size: 16),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
            ),

            // Mode Selector Bar: [ POST | STORY | REEL ]
            Positioned(
              bottom: 12,
              left: 0,
              right: 0,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: (_activeMode == 'POST' ? ['POST', 'STORY', 'REEL'] : ['POST', 'REEL']).map((mode) {
                  final isSelected = mode == _activeMode || (mode == 'STORY' && _activeMode == 'POST');
                  return GestureDetector(
                    onTap: () {
                      if (mode != 'STORY') {
                        setState(() => _activeMode = mode);
                      }
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      child: Text(
                        mode,
                        style: TextStyle(
                          color: isSelected ? Colors.white : Colors.white54,
                          fontSize: 14,
                          fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                          letterSpacing: 1.5,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),

            if (_isMusicOpen)
              Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                height: MediaQuery.of(context).size.height * 0.55,
                child: Container(
                  color: Colors.black,
                  child: Column(
                    children: [
                      Expanded(child: _buildMusicPanelWidget()),
                      if (_pendingAudioMap != null)
                        Container(
                          height: 72,
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          decoration: const BoxDecoration(
                            color: Color(0xFF141518),
                            border: Border(top: BorderSide(color: Colors.white12, width: 1)),
                          ),
                          child: Row(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: Image.network(
                                  _pendingAudioMap!['imageUrl'] ?? '',
                                  width: 42,
                                  height: 42,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => Container(
                                    width: 42, height: 42, color: Colors.white12,
                                    child: const Icon(Icons.music_note, color: Colors.white54, size: 20),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _pendingAudioMap!['audioName'] ?? '',
                                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      _pendingAudioMap!['artistName'] ?? '',
                                      style: const TextStyle(color: Colors.white54, fontSize: 12),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                              GestureDetector(
                                onTap: () async {
                                  if (_isAudioLoading) return;
                                  if (_isPreviewPlaying) {
                                    await _cameraAudioPlayer?.pause();
                                    setState(() { _isPreviewPlaying = false; });
                                  } else {
                                    if (_pendingAudioMap!['audioUrl'] != null) {
                                      _playAudioFast(_pendingAudioMap!['audioUrl']);
                                      setState(() { _isPreviewPlaying = true; });
                                    }
                                  }
                                },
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
                                          _isPreviewPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                                          color: Colors.white,
                                          size: 22,
                                        ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              GestureDetector(
                                onTap: () {
                                  setState(() {
                                    _isMusicOpen = false;
                                    _isAudioTrimmerOpen = true;
                                    _isPreviewPlaying = true;
                                  });
                                  final String songUrl = _pendingAudioMap?['audioUrl'] ?? '';
                                  if (songUrl.isNotEmpty) {
                                    final double cropStartSec = _audioTrimStart * 30.0;
                                    _playAudioFast(
                                      songUrl,
                                      position: Duration(milliseconds: (cropStartSec * 1000).round()),
                                    );
                                  }
                                },
                                child: Container(
                                  width: 36,
                                  height: 36,
                                  decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                                  child: const Icon(Icons.arrow_forward_rounded, color: Colors.black, size: 20),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),

            if (_isAudioTrimmerOpen) _buildAudioTrimmerOverlay(),
          ],
        ),
      ),
    );
  }

  Widget _buildSidebarItem(IconData icon, String label, {String? badgeText, String? valueText, VoidCallback? onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: const BoxDecoration(
                    color: Colors.black38,
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: valueText != null
                        ? Text(
                            valueText,
                            style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
                          )
                        : Icon(icon, color: Colors.white, size: 22),
                  ),
                ),
                if (badgeText != null)
                  Positioned(
                    top: -4,
                    right: -6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                      decoration: BoxDecoration(
                        color: const Color(0xFF007AFF),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        badgeText,
                        style: const TextStyle(color: Colors.white, fontSize: 8, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(width: 10),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w600,
                shadows: [Shadow(color: Colors.black54, blurRadius: 4)],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEffectPreviewCircle(int index, {required double size, bool isCenter = false}) {
    final effect = _effects[index];
    final bool isNoEffect = effect['name'] == 'No effect';
    final String? imgUrl = effect['image'] ?? effect['imageUrl'];

    Widget content;
    if (isNoEffect) {
      content = const Icon(Icons.block, color: Colors.white54, size: 22);
    } else if (imgUrl != null && imgUrl.isNotEmpty) {
      content = ClipOval(
        child: Image.network(
          imgUrl,
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => const Icon(Icons.face, color: Colors.white70),
        ),
      );
    } else {
      content = Icon(effect['icon'] ?? Icons.face, color: Colors.white, size: isCenter ? 28 : 20);
    }

    return GestureDetector(
      onTap: () {
        if (isCenter) {
          if (_activeMode == 'POST') {
            _takePhotoAndProceed();
          } else {
            if (_isRecording) {
              _stopRecordingAndProceed();
            } else {
              _startRecording();
            }
          }
        } else {
          if (_effectPageController.hasClients) {
            _effectPageController.animateToPage(
              index,
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOut,
            );
          }
        }
      },
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: isCenter ? Colors.white : Colors.transparent, // Only center circle has white border ring
            width: isCenter ? 4.0 : 0.0,
          ),
          color: isCenter ? Colors.transparent : Colors.black26,
        ),
        alignment: Alignment.center,
        child: content,
      ),
    );
  }
}

class CameraProgressPainter extends CustomPainter {
  final double progress;
  CameraProgressPainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width - 6) / 2;

    final trackPaint = Paint()
      ..color = Colors.white24
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6.0;
    canvas.drawCircle(center, radius, trackPaint);

    if (progress > 0.0) {
      final progressPaint = Paint()
        ..color = const Color(0xFFFF2D55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6.0
        ..strokeCap = StrokeCap.round;

      final sweepAngle = 2 * 3.141592653589793 * progress;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -3.141592653589793 / 2,
        sweepAngle,
        false,
        progressPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CameraProgressPainter oldDelegate) {
    return oldDelegate.progress != progress;
  }
}

class CameraGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withOpacity(0.5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    // Vertical grid lines
    canvas.drawLine(Offset(size.width / 3, 0), Offset(size.width / 3, size.height), paint);
    canvas.drawLine(Offset(2 * size.width / 3, 0), Offset(2 * size.width / 3, size.height), paint);

    // Horizontal grid lines
    canvas.drawLine(Offset(0, size.height / 3), Offset(size.width, size.height / 3), paint);
    canvas.drawLine(Offset(0, 2 * size.height / 3), Offset(size.width, 2 * size.height / 3), paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
