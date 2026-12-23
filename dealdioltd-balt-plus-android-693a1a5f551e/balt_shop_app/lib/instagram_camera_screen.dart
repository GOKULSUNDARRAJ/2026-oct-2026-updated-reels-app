import 'dart:async';
import 'dart:io';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:image_picker/image_picker.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'edit_reel_screen.dart';
import 'edit_post_screen.dart';
import 'waveform_selector.dart';
import 'music_picker_bottom_sheet.dart';
import 'crop_perf_logger.dart';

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
  int _selectedLength = 15; // 10, 15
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
  DateTime? _lastTrimDragSeekTime;

  Duration _audioCurrentPosition = Duration.zero;
  final ValueNotifier<Duration> _cameraAudioPositionNotifier = ValueNotifier<Duration>(Duration.zero);
  Duration _audioDuration = const Duration(seconds: 30);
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

  final List<int> _lengthOptions = [10, 15];
  final List<String> _speedOptions = ['0.3x', '0.5x', '1x', '2x', '3x'];

  @override
  void initState() {
    super.initState();
    _activeMode = widget.initialMode;
    _initRealCamera();
    _cameraAudioPlayer = AudioPlayer();
    _cameraAudioPlayer!.onDurationChanged.listen((dur) {
      if (mounted && dur > Duration.zero) {
        setState(() {
          _audioDuration = dur;
        });
      }
    });
    _cameraAudioPlayer!.onPositionChanged.listen((pos) {
      if (!mounted) return;
      _audioCurrentPosition = pos;
      _cameraAudioPositionNotifier.value = pos;

      // Loop playback inside the 15s trimmer window
      if (_isAudioTrimmerOpen && _isPreviewPlaying) {
        final double songDurationSec = _audioDuration > Duration.zero
            ? _audioDuration.inMilliseconds / 1000.0
            : 30.0;
        final double cropStartSec = _audioTrimStart * songDurationSec;
        const double cropDurationSec = 15.0;
        final double currentSec = pos.inMilliseconds / 1000.0;
        final double elapsed = currentSec - cropStartSec;

        if (elapsed >= cropDurationSec || currentSec < cropStartSec - 0.5) {
          final int startMs = (cropStartSec * 1000).round();
          _cameraAudioPlayer!.seek(Duration(milliseconds: startMs)).catchError((_) {});
        }
      }
    });
    _cameraAudioPlayer!.onPlayerStateChanged.listen((state) {
      print("[AudioPlayer Log] Player state changed to: $state");
      if (mounted) {
        setState(() {
          _isPreviewPlaying = state == PlayerState.playing;
          if (state == PlayerState.playing || state == PlayerState.paused || state == PlayerState.completed) {
            _isAudioLoading = false;
          }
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
        category: AVAudioSessionCategory.playback,
        options: const {AVAudioSessionOptions.mixWithOthers},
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
    Future.microtask(() async {
      try {
        final tempDir = Directory.systemTemp.path;
        final fileName = 'audio_cache_${url.hashCode}.mp3';
        final file = File('$tempDir/$fileName');
        if (!file.existsSync() || file.lengthSync() <= 1000) {
          final res = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 10));
          if (res.statusCode == 200) {
            await file.writeAsBytes(res.bodyBytes);
          }
        }
      } catch (_) {}
    });
  }

  Future<void> _playAudioFast(String url, {Duration? position}) async {
    if (_cameraAudioPlayer == null || url.isEmpty) return;

    // Fast path: if seeking within currently playing URL, use seek() directly without stopping/restarting player
    if (_previewingUrl == url && position != null && _cameraAudioPlayer!.state != PlayerState.stopped) {
      _cameraAudioPlayer!.seek(position).then((_) {
        if (mounted) {
          setState(() {
            _isAudioLoading = false;
            _isPreviewPlaying = true;
          });
        }
      }).catchError((_) {});
      return;
    }

    _previewingUrl = url;
    final Stopwatch totalStopwatch = Stopwatch()..start();
    final String shortUrl = url.length > 60 ? '${url.substring(0, 60)}...' : url;

    print("[LOGCAT_DEBUG_Music] ═══════════════════════════════════════════════");
    print("[LOGCAT_DEBUG_Music] ▶ CAMERA PLAY REQUEST at ${DateTime.now().toIso8601String()}");
    print("[LOGCAT_DEBUG_Music]   URL: $shortUrl");
    print("[LOGCAT_DEBUG_Music]   Position: ${position?.inMilliseconds ?? 0}ms");

    setState(() {
      _isAudioLoading = true;
    });
    try {
      final Stopwatch cacheCheckStopwatch = Stopwatch()..start();
      final cachedPath = await _getCachedAudioPath(url);
      cacheCheckStopwatch.stop();
      print("[LOGCAT_DEBUG_Music]   🔍 Cache check in ${cacheCheckStopwatch.elapsedMilliseconds}ms — ${cachedPath != null ? 'HIT ✅' : 'MISS ❌'}");

      if (cachedPath != null) {
        print("[LOGCAT_DEBUG_Music]   📂 LOCAL FILE: $cachedPath");
        print("[LOGCAT_DEBUG_Music]   🎵 Playing from local cache...");
        final Stopwatch playStopwatch = Stopwatch()..start();
        _cameraAudioPlayer!.setVolume(1.0).catchError((_) {});
        _cameraAudioPlayer!.play(DeviceFileSource(cachedPath), position: position).then((_) {
          playStopwatch.stop();
          print("[LOGCAT_DEBUG_Music]   🔊 LOCAL play() callback in ${playStopwatch.elapsedMilliseconds}ms");
          if (mounted) {
            setState(() {
              _isAudioLoading = false;
              _isPreviewPlaying = true;
            });
          }
        }).catchError((e) {
          print("[LOGCAT_DEBUG_Music]   ❌ LOCAL play() error: $e");
          if (mounted) {
            setState(() {
              _isAudioLoading = false;
              _isPreviewPlaying = false;
            });
          }
        });
        totalStopwatch.stop();
        print("[LOGCAT_DEBUG_Music]   ✅ PLAY STARTED (LOCAL) — total setup: ${totalStopwatch.elapsedMilliseconds}ms");
        print("[LOGCAT_DEBUG_Music] ═══════════════════════════════════════════════");
        return;
      }

      print("[LOGCAT_DEBUG_Music]   🌐 STREAMING from URL (fire-and-forget)...");
      final tempDir = Directory.systemTemp.path;
      final fileName = 'audio_cache_${url.hashCode}.mp3';
      final file = File('$tempDir/$fileName');

      final Stopwatch streamStopwatch = Stopwatch()..start();
      _cameraAudioPlayer!.setVolume(1.0).catchError((_) {});
      _cameraAudioPlayer!.play(UrlSource(url), position: position).then((_) {
        streamStopwatch.stop();
        print("[LOGCAT_DEBUG_Music]   🔊 URL STREAM play() callback — buffer+start: ${streamStopwatch.elapsedMilliseconds}ms");
        if (mounted) {
          setState(() {
            _isAudioLoading = false;
            _isPreviewPlaying = true;
          });
        }
      }).catchError((e) {
        streamStopwatch.stop();
        print("[LOGCAT_DEBUG_Music]   ❌ URL STREAM play() error after ${streamStopwatch.elapsedMilliseconds}ms: $e");
        if (mounted) {
          setState(() {
            _isAudioLoading = false;
            _isPreviewPlaying = false;
          });
        }
      });
      totalStopwatch.stop();
      print("[LOGCAT_DEBUG_Music]   ✅ PLAY STARTED (URL STREAM) — total setup: ${totalStopwatch.elapsedMilliseconds}ms");
      print("[LOGCAT_DEBUG_Music]   ⬇ Starting background download...");

      // Background download
      final Stopwatch downloadStopwatch = Stopwatch()..start();
      http.get(Uri.parse(url)).timeout(const Duration(seconds: 15)).then((response) {
        if (response.statusCode == 200 && response.bodyBytes.length > 1000) {
          final int downloadSizeKB = (response.bodyBytes.length / 1024).round();
          file.writeAsBytes(response.bodyBytes).then((_) {
            downloadStopwatch.stop();
            print("[LOGCAT_DEBUG_Music]   💾 DOWNLOAD COMPLETE — ${downloadSizeKB}KB in ${downloadStopwatch.elapsedMilliseconds}ms → ${file.path}");
          }).catchError((_) {});
        } else {
          downloadStopwatch.stop();
          print("[LOGCAT_DEBUG_Music]   ⚠ Download response: status=${response.statusCode}, size=${response.bodyBytes.length}B in ${downloadStopwatch.elapsedMilliseconds}ms");
        }
      }).catchError((e) {
        downloadStopwatch.stop();
        print("[LOGCAT_DEBUG_Music]   ❌ DOWNLOAD FAILED after ${downloadStopwatch.elapsedMilliseconds}ms: $e");
      });
      print("[LOGCAT_DEBUG_Music] ═══════════════════════════════════════════════");
    } catch (e) {
      totalStopwatch.stop();
      print("[LOGCAT_DEBUG_Music]   ❌ PLAY ERROR after ${totalStopwatch.elapsedMilliseconds}ms: $e");
      if (mounted) setState(() => _isAudioLoading = false);
      print("[LOGCAT_DEBUG_Music] ═══════════════════════════════════════════════");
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
    _cameraAudioPlayer?.stop().catchError((_) {});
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

    try {
      await _cameraController?.pausePreview();
    } catch (_) {}

    if (_activeMode == 'REEL') {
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
    } else {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (context) => EditPostScreen(
            mediaPath: photoPath,
            mockUrl: photoPath == null
                ? 'https://images.unsplash.com/photo-1534528741775-53994a69daeb?w=800'
                : null,
          ),
        ),
      );
    }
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
        final tempDir = await getTemporaryDirectory();
        final privateDir = Directory('${tempDir.path}/.balt_private_reels');
        if (!privateDir.existsSync()) {
          await privateDir.create(recursive: true);
          await File('${privateDir.path}/.nomedia').create();
        }
        final privatePath = '${privateDir.path}/rec_${DateTime.now().millisecondsSinceEpoch}.mp4';
        // Copy to private hidden directory
        final privateFile = await File(file.path).copy(privatePath);
        recordedFilePath = privateFile.path;

        // Force delete original raw camera recording (with retries and parent dir sweep)
        final rawPath = file.path;
        Future.microtask(() async {
          for (int i = 0; i < 5; i++) {
            try {
              final f = File(rawPath);
              if (f.existsSync()) {
                await f.delete();
                debugPrint("LOGCAT_DEBUG: Successfully deleted raw camera file: $rawPath");
                break;
              }
            } catch (e) {
              await Future.delayed(const Duration(milliseconds: 300));
            }
          }

          // Sweep public Movies / DCIM parent directory if camera plugin wrote to public storage
          try {
            final parent = File(rawPath).parent;
            if (parent.existsSync() && (parent.path.contains('Movies') || parent.path.contains('DCIM') || parent.path.contains('Camera'))) {
              final entities = parent.listSync();
              for (final entity in entities) {
                if (entity is File && (entity.path.endsWith('.mp4') || entity.path.endsWith('.temp') || entity.path.endsWith('.tmp'))) {
                  final stat = entity.statSync();
                  if (DateTime.now().difference(stat.modified).inMinutes < 10) {
                    try {
                      entity.deleteSync();
                      debugPrint("LOGCAT_DEBUG: Cleaned leftover public file: ${entity.path}");
                    } catch (_) {}
                  }
                }
              }
            }
          } catch (_) {}
        });
      } catch (e) {
        print('Error stopping video recording: $e');
      }
    }

    if (!mounted) return;

    final activeEffect = _effects[_selectedEffectIndex];

    try {
      await _cameraController?.pausePreview();
    } catch (_) {}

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



  void _openMusicPickerSheet(BuildContext context) {
    showCommonMusicPickerBottomSheet(
      context: context,
      initialSelectedSong: _selectedAudioMap ?? _pendingAudioMap,
      onAudioSelected: (song) {
        final audioUrl = song['audioUrl'] ?? '';
        final songName = song['audioName'] ?? 'Selected Audio';
        final session = CropPerf.startSession(trackName: songName, url: audioUrl);
        session.log('camera_trim_navigation_requested', details: {
          'song': songName,
          'url': CropPerf.sanitizeUrl(audioUrl),
        });

        setState(() {
          _pendingAudioMap = song;
          _selectedAudioMap = song;
          _audioTrimStart = 0.0;
          _isAudioTrimmerOpen = true;
          _isPreviewPlaying = true;
        });
        if (audioUrl.isNotEmpty) {
          _playAudioFast(audioUrl);
        }
      },
    );
  }

  Widget _buildAudioTrimmerOverlay() {
    CropPerf.current?.onBuild('CameraAudioTrimmerOverlay');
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

            // Top Header: Back Arrow on Left, Done Button on Right
            Positioned(
              top: 40, left: 16, right: 16,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // Left Back Arrow
                  GestureDetector(
                    onTap: () {
                      CropPerf.log('camera_trim_back_arrow_tapped');
                      CropPerf.current?.dispose();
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

                  // Right Done Button
                  GestureDetector(
                    onTap: () {
                      _cameraAudioPlayer?.pause().catchError((_) {});
                      final double songDurationSeconds = _audioDuration > Duration.zero
                          ? _audioDuration.inMilliseconds / 1000.0
                          : 30.0;
                      final double cropStartSec = _audioTrimStart * songDurationSeconds;

                      CropPerf.log('camera_trim_done_tapped', details: {'cropStartSec': cropStartSec});
                      CropPerf.current?.dispose();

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
                ],
              ),
            ),

            // Center (slightly up): Big Album Art + Song Name + Artist
            Align(
              alignment: const Alignment(0, -0.32),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32.0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.6),
                            blurRadius: 24,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: imageUrl != null && imageUrl.isNotEmpty
                            ? Image.network(
                                imageUrl,
                                width: 140, height: 140, fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => Container(
                                  width: 140, height: 140, color: Colors.white12,
                                  child: const Icon(Icons.music_note, color: Colors.white54, size: 56),
                                ),
                              )
                            : Container(
                                width: 140, height: 140, color: Colors.white12,
                                child: const Icon(Icons.music_note, color: Colors.white54, size: 56),
                              ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      title,
                      style: const TextStyle(
                        color: Colors.white, fontWeight: FontWeight.w900, fontSize: 22, letterSpacing: -0.2,
                      ),
                      textAlign: TextAlign.center,
                      maxLines: 2, overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      artist.isNotEmpty ? artist : 'Single Track',
                      style: const TextStyle(
                        color: Colors.white70, fontWeight: FontWeight.w500, fontSize: 15,
                      ),
                      textAlign: TextAlign.center,
                      maxLines: 1, overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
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

                  // Play / Pause Circle Button with Circular Progress Bar Ring
                  Builder(
                    builder: (context) {
                      final double songDurationSec = _audioDuration > Duration.zero
                          ? _audioDuration.inMilliseconds / 1000.0
                          : 30.0;
                      final double cropStartSec = _audioTrimStart * songDurationSec;
                      const double cropDurationSec = 15.0;
                      final double currentSec = _audioCurrentPosition.inMilliseconds / 1000.0;
                      final double elapsed = currentSec - cropStartSec;
                      final double progress = (_isPreviewPlaying && elapsed >= 0)
                          ? (elapsed / cropDurationSec).clamp(0.0, 1.0)
                          : 0.0;

                      return GestureDetector(
                        onTap: () async {
                          if (_isAudioLoading) return;
                          if (_isPreviewPlaying) {
                            await _cameraAudioPlayer?.pause();
                            setState(() { _isPreviewPlaying = false; });
                          } else {
                            if (songUrl.isNotEmpty) {
                              final double cropStart = _audioTrimStart * songDurationSec;
                              _playAudioFast(
                                songUrl,
                                position: Duration(milliseconds: (cropStart * 1000).round()),
                              );
                              setState(() { _isPreviewPlaying = true; });
                            }
                          }
                        },
                        child: SizedBox(
                          width: 52,
                          height: 52,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              // Background circular surface
                              Container(
                                width: 52,
                                height: 52,
                                decoration: const BoxDecoration(
                                  color: Colors.black54,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              // Circular Progress Bar Ring
                              Positioned.fill(
                                child: _isAudioLoading
                                    ? const CircularProgressIndicator(
                                        color: Colors.white,
                                        strokeWidth: 2.5,
                                      )
                                    : CircularProgressIndicator(
                                        value: progress > 0 ? progress : null,
                                        backgroundColor: Colors.white24,
                                        color: Colors.white,
                                        strokeWidth: 2.5,
                                      ),
                              ),
                              // Play / Pause Icon
                              Icon(
                                _isPreviewPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                                color: Colors.white,
                                size: 28,
                              ),
                            ],
                          ),
                        ),
                      );
                    },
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

                  // Reusable Instagram-style Waveform Selector with live seekbar progress
                  ValueListenableBuilder<Duration>(
                    valueListenable: _cameraAudioPositionNotifier,
                    builder: (context, pos, _) {
                      final double songDurationSec = _audioDuration > Duration.zero
                          ? _audioDuration.inMilliseconds / 1000.0
                          : 30.0;
                      final double cropStartSec = _audioTrimStart * songDurationSec;
                      const double cropDurationSec = 15.0;
                      final double currentSec = pos.inMilliseconds / 1000.0;
                      final double elapsed = currentSec - cropStartSec;
                      final double progress = (_isPreviewPlaying && elapsed >= 0)
                          ? (elapsed / cropDurationSec).clamp(0.0, 1.0)
                          : 0.0;

                      return Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16.0),
                        child: WaveformSelector(
                          audioUrl: songUrl,
                          selectedStart: _audioTrimStart,
                          playbackProgress: progress,
                          selectedWidth: 170.0,
                          selectedHeight: 58.0,
                          waveformHeight: 65.0,
                          onSelectionChanged: (start) {
                            _audioTrimStart = start;
                          },
                          onSelectionEnd: (start) {
                            _audioTrimStart = start;
                            if (songUrl.isNotEmpty && _isPreviewPlaying) {
                              final double cropStart = start * songDurationSec;
                              _playAudioFast(
                                songUrl,
                                position: Duration(milliseconds: (cropStart * 1000).round()),
                              );
                            }
                          },
                        ),
                      );
                    },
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
    _cameraAudioPositionNotifier.dispose();
    _recordTimer?.cancel();
    _recordTimer = null;
    try {
      _cameraAudioPlayer?.stop().catchError((_) {});
      _cameraAudioPlayer?.dispose().catchError((_) {});
    } catch (_) {}
    try {
      _cameraController?.pausePreview().catchError((_) {});
      _cameraController?.dispose();
    } catch (_) {}
    try {
      _effectPageController.dispose();
    } catch (_) {}
    try {
      _trimScrollController.dispose();
    } catch (_) {}
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final activeEffect = _effects[_selectedEffectIndex];
    final selectedAudioTitle = _selectedAudioMap?['audioName'];

    return PopScope(
      canPop: !_isAudioTrimmerOpen,
      onPopInvokedWithResult: (bool didPop, dynamic result) {
        if (didPop) return;
        if (_isAudioTrimmerOpen) {
          _cameraAudioPlayer?.stop();
          setState(() {
            _isAudioTrimmerOpen = false;
          });
          _openMusicPickerSheet(context);
        }
      },
      child: Scaffold(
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
            // Camera Preview Area (9:16 for Reels, 1:1 for Post)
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
                              FittedBox(
                                fit: BoxFit.cover,
                                child: SizedBox(
                                  width: _cameraController!.value.previewSize != null
                                      ? _cameraController!.value.previewSize!.height
                                      : 720,
                                  height: _cameraController!.value.previewSize != null
                                      ? _cameraController!.value.previewSize!.width
                                      : 1280,
                                  child: CameraPreview(_cameraController!),
                                ),
                              )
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
                    child: Center(
                      child: AspectRatio(
                        aspectRatio: 9 / 16,
                        child: Container(
                          color: const Color(0xFF2C2C2E),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              if (_isCameraInitialized && _cameraController != null && _cameraController!.value.isInitialized)
                                FittedBox(
                                  fit: BoxFit.cover,
                                  child: SizedBox(
                                    width: _cameraController!.value.previewSize != null
                                        ? _cameraController!.value.previewSize!.height
                                        : 720,
                                    height: _cameraController!.value.previewSize != null
                                        ? _cameraController!.value.previewSize!.width
                                        : 1280,
                                    child: CameraPreview(_cameraController!),
                                  ),
                                )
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
                            // Left spacer balancing flip camera button
                            const SizedBox(width: 44, height: 44),

                            // Dynamic Filters Carousel Row (centered with fixed shutter ring)
                            Expanded(
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  SizedBox(
                                    height: 80,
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
                                          child: _buildEffectPreviewCircle(
                                            index,
                                            size: isCenter ? 54 : 38,
                                            isCenter: isCenter,
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                                  // Fixed Instagram White Shutter Ring
                                  GestureDetector(
                                    onTap: () {
                                      if (_activeMode == 'POST') {
                                        _takePhotoAndProceed();
                                      } else {
                                        if (_isRecording) {
                                          _stopRecordingAndProceed();
                                        } else {
                                          _startRecording();
                                        }
                                      }
                                    },
                                    child: Container(
                                      width: 72,
                                      height: 72,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        border: Border.all(color: Colors.white, width: 4.5),
                                        color: Colors.transparent,
                                      ),
                                    ),
                                  ),
                                ],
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
                        const SizedBox(height: 12),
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
                    ),
            ),

            if (_isAudioTrimmerOpen) _buildAudioTrimmerOverlay(),
          ],
        ),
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
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.black26,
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
