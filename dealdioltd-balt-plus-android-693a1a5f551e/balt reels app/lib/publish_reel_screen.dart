import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:video_player/video_player.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'home_screen.dart';
import 'edit_reel_screen.dart';
import 'api_config.dart';
import 'package:path_provider/path_provider.dart';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'notification_service.dart';
import 'services/segment_playback_manager.dart';
import 'services/render_manager.dart';
import 'services/reel_upload_manager.dart';

class PublishReelScreen extends StatefulWidget {
  final String mediaPath;
  final bool isVideo;
  final String? filterName;
  final String? audioTitle;
  final String? audioUrl;
  final String? audioPath;
  final List<Map<String, dynamic>>? videoClips;
  final List<Map<String, dynamic>>? textClips;
  final List<Map<String, dynamic>>? audioClips;
  final List<String>? stickers;
  final int trimStartMs;
  final int trimEndMs;
  final bool isMuted;
  final double videoVolume;
  final double musicVolume;
  final int imageDurationMs;
  final String? coverPath;
  final Uint8List? thumbnailBytes;

  const PublishReelScreen({
    super.key,
    required this.mediaPath,
    required this.isVideo,
    this.filterName,
    this.audioTitle,
    this.audioUrl,
    this.audioPath,
    this.videoClips,
    this.textClips,
    this.audioClips,
    this.stickers,
    this.trimStartMs = 0,
    this.trimEndMs = 0,
    this.isMuted = false,
    this.videoVolume = 1.0,
    this.musicVolume = 1.0,
    this.imageDurationMs = 7000,
    this.coverPath,
    this.thumbnailBytes,
  });

  @override
  State<PublishReelScreen> createState() => _PublishReelScreenState();
}

class _PublishReelScreenState extends State<PublishReelScreen> {
  final TextEditingController _captionController = TextEditingController();
  String? _selectedLocation;
  Map<String, dynamic>? _selectedDeal;
  bool _isDealEnabled = false;
  bool _isPublishing = false;
  final SegmentPlaybackManager _segmentPlayer = SegmentPlaybackManager();
  VideoPlayerController? _videoPlayerController;
  AudioPlayer? _previewAudioPlayer;
  bool _isVideoInitialized = false;
  bool _isCompiledVideoLoaded = false; // Prevents raw clip loading after compiled video is ready
  bool _alsoShareToFeed = true;
  String? _customCoverPath;
  Uint8List? _thumbnailBytes;
  bool _isPreviewPlaying = false;

  List<Map<String, dynamic>> _videoClipsData = [];
  int _currentClipIndex = 0;
  List<Map<String, dynamic>> _audioClipsData = [];
  List<AudioPlayer> _audioPlayersList = [];

  final List<String> _suggestedLocations = [
    'Chennai, India',
    'Chennai, Tamilnadu',
    'Kodambakkam',
  ];

  Map<String, List<Map<String, String>>> _dynamicTemplatesByCategory = {};
  List<String> _dynamicMenuItems = [];
  bool _isLoadingAdminData = false;
  bool _hasFetchedAdminTemplates = false;

  @override
  void initState() {
    super.initState();
    _customCoverPath = widget.coverPath;
    _thumbnailBytes = widget.thumbnailBytes;
    if (backgroundExportNotifier.value != widget.mediaPath) {
      backgroundExportNotifier.value = null;
    }
    final rawClips = widget.videoClips;
    if (rawClips != null && rawClips.isNotEmpty) {
      _videoClipsData = List<Map<String, dynamic>>.from(rawClips);
    }
    final bool hasAudio = (widget.audioUrl != null && widget.audioUrl!.isNotEmpty) ||
        (widget.audioPath != null && widget.audioPath!.isNotEmpty) ||
        (widget.audioClips != null && widget.audioClips!.isNotEmpty);
    final String previewVidPath = widget.mediaPath;
    final bool previewVidExists = previewVidPath.isNotEmpty && File(previewVidPath).existsSync();

    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicTrace] PREVIEW_SOURCE");
    debugPrint("LOGCAT_DEBUG_UPLOAD: videoPath = $previewVidPath");
    debugPrint("LOGCAT_DEBUG_UPLOAD: exists = $previewVidExists");

    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicTrace]");
    debugPrint("LOGCAT_DEBUG_UPLOAD: STAGE = PREVIEW");
    debugPrint("LOGCAT_DEBUG_UPLOAD: postId = none");
    debugPrint("LOGCAT_DEBUG_UPLOAD: isVideo = ${widget.isVideo}");
    debugPrint("LOGCAT_DEBUG_UPLOAD: hasSelectedMusic = $hasAudio");
    debugPrint("LOGCAT_DEBUG_UPLOAD: videoPath = $previewVidPath");
    debugPrint("LOGCAT_DEBUG_UPLOAD: videoExists = $previewVidExists");
    debugPrint("LOGCAT_DEBUG_UPLOAD: videoUrl = none");
    debugPrint("LOGCAT_DEBUG_UPLOAD: audioUrl = ${widget.audioUrl}");
    debugPrint("LOGCAT_DEBUG_UPLOAD: audioPath = ${widget.audioPath}");
    debugPrint("LOGCAT_DEBUG_UPLOAD: audioExists = ${(widget.audioPath != null && File(widget.audioPath!).existsSync()) || (widget.audioUrl != null && widget.audioUrl!.isNotEmpty)}");
    debugPrint("LOGCAT_DEBUG_UPLOAD: trimStartMs = ${widget.trimStartMs}");
    debugPrint("LOGCAT_DEBUG_UPLOAD: trimDurationMs = ${(widget.trimEndMs > widget.trimStartMs) ? (widget.trimEndMs - widget.trimStartMs) : widget.imageDurationMs}");
    debugPrint("LOGCAT_DEBUG_UPLOAD: videoVolume = ${widget.videoVolume}");
    debugPrint("LOGCAT_DEBUG_UPLOAD: musicVolume = ${widget.musicVolume}");
    debugPrint("LOGCAT_DEBUG_UPLOAD: isFinalComposited = false");

    debugPrint("LOGCAT_DEBUG_UPLOAD: [PendingVideoAudio] PREVIEW_SOURCE");
    debugPrint("LOGCAT_DEBUG_UPLOAD: videoPath = ${widget.mediaPath}");
    debugPrint("LOGCAT_DEBUG_UPLOAD: exists = ${File(widget.mediaPath).existsSync()}");
    // Do NOT autoplay video or audio — keep static cover until user explicitly taps to preview!
    _fetchAdminTemplatesAndMenuData();
  }

  Future<void> _fetchAdminTemplatesAndMenuData() async {
    if (!mounted) return;
    setState(() {
      _isLoadingAdminData = true;
    });
    try {
      final prefs = await SharedPreferences.getInstance();

      // Load cached dynamic templates if available
      final cachedTplsRaw = prefs.getString('cached_admin_deal_templates');
      if (cachedTplsRaw != null) {
        try {
          final decodedCache = jsonDecode(cachedTplsRaw);
          if (decodedCache is Map<String, dynamic>) {
            final Map<String, List<Map<String, String>>> parsedMap = {};
            decodedCache.forEach((k, v) {
              if (v is List) {
                parsedMap[k] = v.map<Map<String, String>>((i) => Map<String, String>.from(i)).toList();
              }
            });
            _dynamicTemplatesByCategory = parsedMap;
            _hasFetchedAdminTemplates = true;
          }
        } catch (_) {}
      }

      final cachedMenuRaw = prefs.getStringList('cached_admin_menu_items');
      if (cachedMenuRaw != null && cachedMenuRaw.isNotEmpty) {
        _dynamicMenuItems = cachedMenuRaw;
      }

      final token = prefs.getString('jwtToken') ?? prefs.getString('auth_token');
      final headers = <String, String>{
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      };

      // 1. Fetch Admin Deal Templates with route fallback
      http.Response? tplResponse;
      final tplUrls = [
        '${ApiConfig.baseUrl}/deals/templates',
        '${ApiConfig.baseUrl}/admin/deals/templates',
        '${ApiConfig.baseUrl}/templates',
      ];
      for (final urlStr in tplUrls) {
        try {
          final res = await http.get(Uri.parse(urlStr), headers: headers).timeout(const Duration(seconds: 4));
          if (res.statusCode == 200 && res.body.trim().startsWith('{')) {
            tplResponse = res;
            break;
          }
        } catch (_) {}
      }

      if (tplResponse != null && tplResponse.statusCode == 200) {
        final decoded = jsonDecode(tplResponse.body);
        if (decoded is Map<String, dynamic>) {
          final Map<String, List<Map<String, String>>> parsedMap = {};
          decoded.forEach((catKey, listVal) {
            if (listVal is List) {
              parsedMap[catKey] = listVal.map<Map<String, String>>((item) {
                return {
                  'id': item['id']?.toString() ?? 'admin_tpl_${item['title']}',
                  'restaurantType': item['restaurantType']?.toString() ?? 'Indian / curry',
                  'title': item['title']?.toString() ?? 'Deal Template',
                  'description': item['description']?.toString() ?? 'Special Deal',
                  'product': item['product']?.toString() ?? item['buyProduct']?.toString() ?? 'Main Meal',
                  'price': item['price']?.toString() ?? '£10.00',
                  'channel': item['channel']?.toString() ?? 'Delivery & Takeaway',
                  'buy': item['buy']?.toString() ?? item['buyProduct']?.toString() ?? 'Item',
                  'get': item['get']?.toString() ?? item['getProduct']?.toString() ?? 'Offer',
                };
              }).toList();
            }
          });
          _dynamicTemplatesByCategory = parsedMap;
          _hasFetchedAdminTemplates = true;
          await prefs.setString('cached_admin_deal_templates', jsonEncode(parsedMap));
        }
      }

      // 2. Fetch Shop Menu Items / Admin Menu Items with route fallback
      http.Response? menuResponse;
      final menuUrls = [
        '${ApiConfig.baseUrl}/menu/items',
        '${ApiConfig.baseUrl}/admin/menu/items',
        '${ApiConfig.baseUrl}/items',
      ];
      for (final urlStr in menuUrls) {
        try {
          final res = await http.get(Uri.parse(urlStr), headers: headers).timeout(const Duration(seconds: 4));
          if (res.statusCode == 200 && res.body.trim().startsWith('[')) {
            menuResponse = res;
            break;
          }
        } catch (_) {}
      }

      if (menuResponse != null && menuResponse.statusCode == 200) {
        final decodedMenu = jsonDecode(menuResponse.body);
        if (decodedMenu is List) {
          final fetched = decodedMenu.map((m) => m['name']?.toString() ?? m['title']?.toString() ?? '').where((s) => s.isNotEmpty).toList();
          if (fetched.isNotEmpty) {
            _dynamicMenuItems = fetched;
            await prefs.setStringList('cached_admin_menu_items', fetched);
          }
        }
      }
    } catch (e) {
      debugPrint("LOGCAT_DEBUG: [_fetchAdminTemplatesAndMenuData] Error: $e");
    } finally {
      if (mounted) {
        setState(() {
          _isLoadingAdminData = false;
        });
      }
    }
  }

  void _initPreviewAudio() async {
    final rawAudioClips = widget.audioClips;
    if (rawAudioClips != null && rawAudioClips.isNotEmpty) {
      _audioClipsData = List<Map<String, dynamic>>.from(rawAudioClips);
      for (final ac in _audioClipsData) {
        final player = AudioPlayer();
        final urlStr = ac['audioUrl'] ?? ac['localPath'] ?? widget.audioUrl ?? widget.audioPath;
        if (urlStr != null && urlStr.toString().isNotEmpty) {
          try {
            await player.setAudioContext(AudioContext(
              android: const AudioContextAndroid(
                contentType: AndroidContentType.music,
                usageType: AndroidUsageType.media,
                audioFocus: AndroidAudioFocus.none,
              ),
              iOS: AudioContextIOS(
                category: AVAudioSessionCategory.ambient,
                options: const {},
              ),
            ));

            final source = urlStr.toString().startsWith('http')
                ? UrlSource(urlStr.toString())
                : (File(urlStr.toString()).existsSync() ? DeviceFileSource(urlStr.toString()) : UrlSource('https://www.soundhelix.com/examples/mp3/SoundHelix-Song-1.mp3'));

            final int clipTrimStartMs = (ac['trimStartMs'] as num?)?.toInt() ?? 0;
            await player.play(source, position: Duration(milliseconds: clipTrimStartMs));
            final vol = (ac['volume'] as num?)?.toDouble() ?? 1.0;
            await player.setVolume(vol);
            _audioPlayersList.add(player);
          } catch (e) {
            print('Multi-audio preview clip init error: $e');
          }
        }
      }
    } else {
      final hasAudioClips = widget.audioClips != null && widget.audioClips!.isNotEmpty;
      String? urlStr = widget.audioUrl ?? widget.audioPath;
      if ((urlStr == null || urlStr.isEmpty) && hasAudioClips) {
        final first = widget.audioClips!.first;
        urlStr = first['audioUrl'] ?? first['localPath'];
      }
      if ((urlStr == null || urlStr.isEmpty) && widget.audioTitle != null && widget.audioTitle!.isNotEmpty) {
        urlStr = 'https://www.soundhelix.com/examples/mp3/SoundHelix-Song-1.mp3';
      }

      if (urlStr != null && urlStr.isNotEmpty) {
        try {
          _previewAudioPlayer = AudioPlayer();
          await _previewAudioPlayer!.setAudioContext(AudioContext(
            android: const AudioContextAndroid(
              contentType: AndroidContentType.music,
              usageType: AndroidUsageType.media,
              audioFocus: AndroidAudioFocus.none,
            ),
            iOS: AudioContextIOS(
              category: AVAudioSessionCategory.ambient,
              options: const {},
            ),
          ));

          final int trimStartMs = (hasAudioClips && widget.audioClips!.first['trimStartMs'] != null)
              ? (widget.audioClips!.first['trimStartMs'] as num).toInt()
              : widget.trimStartMs;

          final source = urlStr.startsWith('http')
              ? UrlSource(urlStr)
              : (File(urlStr).existsSync() ? DeviceFileSource(urlStr) : UrlSource('https://www.soundhelix.com/examples/mp3/SoundHelix-Song-1.mp3'));

          await _previewAudioPlayer!.play(source, position: Duration(milliseconds: trimStartMs));
          await _previewAudioPlayer!.setVolume(widget.musicVolume);
          _previewAudioPlayer!.setReleaseMode(ReleaseMode.loop);
        } catch (e) {
          print('Preview audio init error: $e');
        }
      }
    }
  }

  Future<void> _initVideoThumbnail() async {
    debugPrint("LOGCAT_DEBUG_FOR_EDIT: [PublishScreen] Initializing progressive video preview. Path: ${widget.mediaPath}, IsVideo: ${widget.isVideo}");

    final totalClips = (_videoClipsData.isNotEmpty) ? _videoClipsData.length : 1;
    final readyList = RenderManager.instance.readySegments;
    final masterPath = RenderManager.instance.preparedFinalPath;

    final initialList = List<String?>.filled(totalClips, null);
    for (int i = 0; i < readyList.length && i < totalClips; i++) {
      initialList[i] = readyList[i];
    }
    if (initialList[0] == null && widget.mediaPath.isNotEmpty && File(widget.mediaPath).existsSync()) {
      initialList[0] = widget.mediaPath;
    }

    final bool hasMusic = (widget.audioUrl != null && widget.audioUrl!.isNotEmpty) ||
        (widget.audioPath != null && widget.audioPath!.isNotEmpty) ||
        (widget.audioClips != null && widget.audioClips!.isNotEmpty) ||
        (widget.audioTitle != null && widget.audioTitle!.isNotEmpty);

    await _segmentPlayer.initialize(
      initialSegments: initialList,
      totalExpectedSegments: totalClips,
      masterPath: masterPath,
      videoVolume: widget.videoVolume,
      isMuted: widget.isMuted,
      hasBackgroundAudio: hasMusic,
    );

    if (mounted) {
      setState(() {
        _isVideoInitialized = true;
      });
    }
  }

  void _onBackgroundExportComplete() {
    final exportedPath = backgroundExportNotifier.value;
    if (exportedPath != null && exportedPath.isNotEmpty) {
      debugPrint("LOGCAT_DEBUG: [PublishScreen] Background export completed! Path: $exportedPath (Expected: ${widget.mediaPath})");
      if (exportedPath == widget.mediaPath || File(exportedPath).existsSync()) {
        backgroundExportNotifier.removeListener(_onBackgroundExportComplete);
        _loadVideoFromUrlOrPath(exportedPath, null);
      }
    }
  }

  Future<void> _loadClipAtIndex(int index) async {
    if (index < 0 || index >= _videoClipsData.length) return;
    final clip = _videoClipsData[index];
    // Skip image files — VideoPlayer cannot decode them and shows garbled output
    final clipPath = (clip['mediaPath'] ?? clip['mockUrl'] ?? '').toString();
    final lowerPath = clipPath.toLowerCase();
    if (lowerPath.endsWith('.jpg') || lowerPath.endsWith('.jpeg') || lowerPath.endsWith('.png') || lowerPath.endsWith('.webp')) {
      debugPrint("LOGCAT_DEBUG: [PublishScreen] Skipping image clip at index $index — not playable in VideoPlayer");
      return;
    }
    await _loadVideoFromUrlOrPath(clipPath, clip);
  }

  Future<void> _loadVideoFromUrlOrPath(String path, Map<String, dynamic>? clipData) async {
    if (path.isEmpty) return;
    _isCompiledVideoLoaded = (clipData == null);
    final oldController = _videoPlayerController;
    oldController?.removeListener(_videoListener);

    try {
      debugPrint("LOGCAT_DEBUG: [PublishScreen] Loading video in preview player: $path (isCompiled: $_isCompiledVideoLoaded)");
      if (path.startsWith('http')) {
        _videoPlayerController = VideoPlayerController.networkUrl(Uri.parse(path));
      } else {
        _videoPlayerController = VideoPlayerController.file(File(path));
      }

      await _videoPlayerController!.initialize();
      _videoPlayerController!.setLooping(true);
      _videoPlayerController!.addListener(_videoListener);
      debugPrint("LOGCAT_DEBUG: [PublishScreen] Preview VideoPlayer initialized successfully! Duration: ${_videoPlayerController!.value.duration}");

      // Speed
      final speed = (clipData?['speed'] as num?)?.toDouble() ?? 1.0;
      if (speed != 1.0 && speed > 0) {
        await _videoPlayerController!.setPlaybackSpeed(speed);
      }

      // Volume
      final bool isLocalRender = _isCompiledVideoLoaded || path.contains('final_output') || path.contains('code_cache');
      final isMuted = widget.isMuted;
      final vol = isLocalRender ? widget.videoVolume : (isMuted ? 0.0 : ((clipData?['volume'] as num?)?.toDouble() ?? widget.videoVolume));
      await _videoPlayerController!.setVolume(vol);

      // Trim start
      final trimStartMs = (clipData?['trimStartMs'] as num?)?.toInt() ?? widget.trimStartMs;
      if (trimStartMs > 0 && !_isCompiledVideoLoaded) {
        await _videoPlayerController!.seekTo(Duration(milliseconds: trimStartMs));
      }

      await _videoPlayerController!.play();

      if (mounted) {
        setState(() {
          _isVideoInitialized = true;
        });
      }

      oldController?.dispose();
    } catch (e, stack) {
      debugPrint("LOGCAT_DEBUG: [PublishScreen] ERROR initializing VideoPlayer in PublishScreen for $path: $e\n$stack");
    }
  }

  void _videoListener() {
    if (_videoPlayerController != null && _videoPlayerController!.value.isInitialized && mounted) {
      final int videoPosMs = _videoPlayerController!.value.position.inMilliseconds;
      if (!_videoPlayerController!.value.isPlaying) {
        for (final p in _audioPlayersList) {
          p.pause();
        }
        _previewAudioPlayer?.pause();
      } else {
        if (!_isCompiledVideoLoaded) {
          if (_audioPlayersList.isNotEmpty && _audioClipsData.isNotEmpty) {
            for (int i = 0; i < _audioClipsData.length && i < _audioPlayersList.length; i++) {
              final ac = _audioClipsData[i];
              final p = _audioPlayersList[i];
              final startMs = (ac['startTimeMs'] as num?)?.toInt() ?? 0;
              final durationMs = (ac['durationMs'] as num?)?.toInt() ?? 15000;
              final trimStartMs = (ac['trimStartMs'] as num?)?.toInt() ?? 0;

              final isWithinWindow = videoPosMs >= startMs && videoPosMs < (startMs + durationMs);

              if (isWithinWindow) {
                if (p.state != PlayerState.playing) {
                  final offsetMs = trimStartMs + (videoPosMs - startMs);
                  p.seek(Duration(milliseconds: offsetMs.clamp(0, 300000))).then((_) {
                    p.resume();
                  });
                }
              } else {
                if (p.state == PlayerState.playing) {
                  p.pause();
                }
              }
            }
          } else if (_previewAudioPlayer != null && _previewAudioPlayer!.state != PlayerState.playing) {
            _previewAudioPlayer!.resume();
          }
        }
      }

      if (_isCompiledVideoLoaded) {
        if (_videoPlayerController!.value.position >= _videoPlayerController!.value.duration) {
          _videoPlayerController!.seekTo(Duration.zero).then((_) {
            _videoPlayerController!.play();
          });
        }
        return;
      }

      final clipData = _videoClipsData.isNotEmpty ? _videoClipsData[_currentClipIndex] : null;
      final trimStartMs = (clipData?['trimStartMs'] as num?)?.toInt() ?? widget.trimStartMs;
      final trimEndMs = (clipData?['trimEndMs'] as num?)?.toInt() ?? widget.trimEndMs;

      final isAtEnd = (trimEndMs > 0 && videoPosMs >= trimEndMs) ||
          (_videoPlayerController!.value.position >= _videoPlayerController!.value.duration);

      if (isAtEnd) {
        if (_videoClipsData.length > 1) {
          _currentClipIndex = (_currentClipIndex + 1) % _videoClipsData.length;
          _loadClipAtIndex(_currentClipIndex);
        } else {
          _videoPlayerController!.seekTo(Duration(milliseconds: trimStartMs)).then((_) {
            _videoPlayerController!.play();
          });
        }
      }
    }
  }

  void _openVideoPreviewScreen() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ReelVideoPreviewScreen(
          mediaPath: widget.mediaPath,
          isVideo: widget.isVideo,
          filterName: widget.filterName,
          audioTitle: widget.audioTitle,
          audioUrl: widget.audioUrl,
          audioPath: widget.audioPath,
          videoClips: widget.videoClips,
          textClips: widget.textClips,
          audioClips: widget.audioClips,
          stickers: widget.stickers,
          trimStartMs: widget.trimStartMs,
          trimEndMs: widget.trimEndMs,
          isMuted: widget.isMuted,
          videoVolume: widget.videoVolume,
          musicVolume: widget.musicVolume,
        ),
      ),
    );
  }

  @override
  void dispose() {
    backgroundExportNotifier.removeListener(_onBackgroundExportComplete);
    backgroundExportNotifier.value = null;
    _captionController.dispose();
    _videoPlayerController?.dispose();
    _videoPlayerController = null;
    super.dispose();
  }

  void _addHashtagPrompt() {
    showDialog(
      context: context,
      builder: (ctx) {
        final controller = TextEditingController();
        return AlertDialog(
          backgroundColor: const Color(0xFF262626),
          title: const Text('Add Hashtag', style: TextStyle(color: Colors.white)),
          content: TextField(
            controller: controller,
            autofocus: true,
            style: const TextStyle(color: Colors.white),
            decoration: const InputDecoration(
              hintText: 'e.g. #balt #reels',
              hintStyle: TextStyle(color: Colors.white54),
              enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: Colors.white38)),
              focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: Color(0xFF007AFF))),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel', style: TextStyle(color: Colors.white70)),
            ),
            TextButton(
              onPressed: () {
                final tag = controller.text.trim();
                if (tag.isNotEmpty) {
                  setState(() {
                    _captionController.text = '${_captionController.text} ${tag.startsWith('#') ? tag : '#$tag'}'.trim();
                  });
                }
                Navigator.pop(ctx);
              },
              child: const Text('Add', style: TextStyle(color: Color(0xFF007AFF), fontWeight: FontWeight.bold)),
            ),
          ],
        );
      },
    );
  }

  void _showAddDealModal() {
    // Initial controllers & state setup
    final titleController = TextEditingController(
      text: _selectedDeal?['title'] ?? 'Curry, Rice & Naan Deal',
    );
    final buyProductController = TextEditingController(
      text: _selectedDeal?['buyProduct'] ?? _selectedDeal?['title'] ?? 'Chicken Tikka Masala',
    );
    final priceController = TextEditingController(
      text: _selectedDeal?['originalPrice'] ?? _selectedDeal?['price'] ?? '£13.99',
    );
    final getProductController = TextEditingController(
      text: _selectedDeal?['getProduct'] ?? 'Rice & Naan',
    );

    String availableChannel = _selectedDeal?['availableThrough'] ?? 'In restaurant only';
    DateTime selectedStartDate = DateTime.now();
    DateTime selectedExpiryDate = _selectedDeal?['dealExpiry'] != null
        ? (DateTime.tryParse(_selectedDeal!['dealExpiry'].toString()) ?? DateTime.now().add(const Duration(days: 7)))
        : DateTime.now().add(const Duration(days: 7));

    String selectedRestaurantType = 'Indian / curry';

    final Map<String, Map<String, dynamic>> restaurantProfiles = {
      'Indian / curry': {
        'restaurantName': 'Saffron Kitchen',
        'sampleProduct': 'Chicken Tikka Masala',
        'samplePrice': '£13.99',
        'catalog': {
          'Recommended': [
            {'id': 'curry-meal', 'title': 'Curry, Rice & Naan Deal', 'description': 'Complete single meal', 'product': 'Chicken Tikka Masala', 'price': '£13.99', 'channel': 'In restaurant only', 'buy': 'Chicken Tikka Masala', 'get': 'Rice & Naan'},
            {'id': 'biryani-combo', 'title': 'Biryani & Starter Combo', 'description': 'Selected biryani and starter', 'product': 'Chicken Biryani & Samosa', 'price': '£14.99', 'channel': 'In restaurant & Takeaway', 'buy': 'Chicken Biryani', 'get': 'Samosa Starter'},
          ],
          'Meal deals': [
            {'id': 'indian-feast', 'title': 'Family Curry Feast', 'description': 'Serves four', 'product': 'Family Feast Bundle', 'price': '£29.99', 'channel': 'In restaurant only', 'buy': '4 Curries & Rice', 'get': 'Naans & Drinks'},
            {'id': 'indian-thali', 'title': 'Thali Lunch Deal', 'description': 'Main, sides, rice and bread', 'product': 'Special Thali Set', 'price': '£12.99', 'channel': 'In restaurant only', 'buy': 'Thali Set', 'get': 'Sides & Drink'},
          ],
          'Buy more, save more': [
            {'id': 'two-curries', 'title': 'Any 2 Curries for £20', 'description': 'Selected main curries', 'product': '2 Main Curries', 'price': '£20.00', 'channel': 'In restaurant only', 'buy': '1st Curry', 'get': '2nd Curry'},
          ],
          'Free extras': [
            {'id': 'free-naan', 'title': 'Free Naan with Any Curry', 'description': 'Selected breads', 'product': 'Chicken Tikka Masala', 'price': '£11.99', 'channel': 'App, delivery & collection', 'buy': 'Chicken Tikka Masala', 'get': 'Garlic Naan'},
          ],
          'Quiet-time offers': [
            {'id': 'curry-night', 'title': 'Wednesday Curry Night', 'description': 'Repeats every Wednesday', 'product': 'Special Curry Set', 'price': '£10.50', 'channel': 'In restaurant only', 'buy': 'Curry Set', 'get': '20% Discount'},
          ]
        }
      },
      'Smash burger / fast food': {
        'restaurantName': 'Ember & Bun',
        'sampleProduct': 'Classic Smash Burger',
        'samplePrice': '£11.99',
        'catalog': {
          'Recommended': [
            {'id': 'burger-bogo', 'title': 'Buy 1 Burger, Get 1 Free', 'description': 'Selected burgers', 'product': 'Classic Smash Burger', 'price': '£11.99', 'channel': 'In restaurant & Takeaway', 'buy': 'Smash Burger', 'get': 'Free Burger'},
            {'id': 'burger-meal', 'title': 'Burger Meal Deal', 'description': 'Burger + fries + drink', 'product': 'Classic Smash Burger', 'price': '£11.99', 'channel': 'App, delivery & collection', 'buy': 'Smash Burger', 'get': 'Fries & Drink'},
          ],
          'Meal deals': [
            {'id': 'burger-family', 'title': 'Family Burger Box', 'description': '4 burgers + 4 fries + drinks', 'product': 'Family Burger Bundle', 'price': '£27.99', 'channel': 'App, delivery & collection', 'buy': '4 Burgers', 'get': 'Fries & Drinks'},
            {'id': 'burger-kids', 'title': 'Kids Burger Meal', 'description': 'Burger + side + drink', 'product': 'Junior Burger Deal', 'price': '£5.99', 'channel': 'In restaurant only', 'buy': 'Kids Burger', 'get': 'Fries & Juice'},
          ],
          'Buy more, save more': [
            {'id': 'burger-two', 'title': 'Any 2 Burgers for £12.99', 'description': 'Selected burger range', 'product': '2 Smash Burgers', 'price': '£12.99', 'channel': 'Delivery & Takeaway', 'buy': '1st Burger', 'get': '2nd Burger'},
          ],
          'Free extras': [
            {'id': 'burger-fries', 'title': 'Free Fries with Any Burger', 'description': 'Automatic add-on reward', 'product': 'Smash Burger', 'price': '£9.99', 'channel': 'App, delivery & collection', 'buy': 'Smash Burger', 'get': 'Large Fries'},
          ],
          'Quiet-time offers': [
            {'id': 'burger-monday', 'title': 'Monday Burger Deal', 'description': 'Repeats every Monday', 'product': 'Burger Special', 'price': '£8.99', 'channel': 'In restaurant only', 'buy': 'Burger Set', 'get': '25% Off'},
          ]
        }
      },
      'Pizza / Italian': {
        'restaurantName': 'Stone & Slice',
        'sampleProduct': '12-inch Margherita Pizza',
        'samplePrice': '£9.99',
        'catalog': {
          'Recommended': [
            {'id': 'pizza-bogo', 'title': 'Buy 1 Pizza, Get 1 Free', 'description': 'Same size or selected range', 'product': '12-inch Margherita Pizza', 'price': '£12.99', 'channel': 'Delivery & Takeaway', 'buy': '12-inch Pizza', 'get': 'Free Pizza'},
            {'id': 'pizza-any', 'title': 'Any Pizza for £9.99', 'description': 'Selected size', 'product': '12-inch Pepperoni Pizza', 'price': '£9.99', 'channel': 'In restaurant & Takeaway', 'buy': 'Any 12-inch Pizza', 'get': '£9.99 Fixed Price'},
          ],
          'Meal deals': [
            {'id': 'pizza-wings', 'title': 'Pizza & Wings Combo', 'description': 'Pizza, wings and drink', 'product': 'Pepperoni Pizza & Wings', 'price': '£16.99', 'channel': 'Delivery & Takeaway', 'buy': 'Medium Pizza', 'get': '6 Wings & Drink'},
            {'id': 'pizza-family', 'title': 'Family Pizza Night', 'description': '2 pizzas + sides + drinks', 'product': 'Family Pizza Feast', 'price': '£24.99', 'channel': 'Delivery & Takeaway', 'buy': '2 Large Pizzas', 'get': 'Garlic Bread & Drinks'},
          ],
          'Buy more, save more': [
            {'id': 'pizza-half', 'title': 'Second Pizza Half Price', 'description': 'Lowest-priced pizza', 'product': '2 Medium Pizzas', 'price': '£14.99', 'channel': 'App, delivery & collection', 'buy': '1st Pizza', 'get': '50% Off 2nd Pizza'},
          ],
          'Free extras': [
            {'id': 'pizza-garlic', 'title': 'Free Garlic Bread with Pizza', 'description': 'Selected pizzas', 'product': 'Large Pizza', 'price': '£13.99', 'channel': 'App, delivery & collection', 'buy': 'Large Pizza', 'get': 'Cheesy Garlic Bread'},
          ],
          'Quiet-time offers': [
            {'id': 'pizza-thursday', 'title': 'Thursday Pizza Night', 'description': 'Repeats every Thursday', 'product': 'Thursday Pizza Special', 'price': '£8.99', 'channel': 'In restaurant only', 'buy': 'Pizza Meal', 'get': '20% Off'},
          ]
        }
      },
      'Chinese / Asian': {
        'restaurantName': 'Golden Wok',
        'sampleProduct': 'Crispy Chilli Beef',
        'samplePrice': '£12.50',
        'catalog': {
          'Recommended': [
            {'id': 'chinese-lunch', 'title': 'Main + Rice Lunch Box', 'description': 'Weekday lunch favourite', 'product': 'Crispy Chilli Beef & Rice', 'price': '£9.99', 'channel': 'Collection only', 'buy': 'Crispy Chilli Beef', 'get': 'Egg Fried Rice'},
            {'id': 'chinese-banquet', 'title': 'Banquet for Two', 'description': 'Starters, mains and sides', 'product': 'Banquet for 2 Box', 'price': '£22.99', 'channel': 'Delivery & Takeaway', 'buy': '2 Main Dishes', 'get': 'Spring Rolls & Rice'},
          ],
          'Meal deals': [
            {'id': 'chinese-family', 'title': 'Chinese Family Feast', 'description': 'Serves four', 'product': '4 Person Wok Feast', 'price': '£32.99', 'channel': 'Delivery & Takeaway', 'buy': '4 Main Dishes', 'get': 'Rice, Noodles & Prawn Crackers'},
            {'id': 'chinese-dim-sum', 'title': 'Dim Sum Sharing Box', 'description': 'Mix and match favourites', 'product': 'Dim Sum Selection', 'price': '£14.99', 'channel': 'In restaurant only', 'buy': 'Dim Sum Platter', 'get': 'Dipping Sauces'},
          ],
          'Buy more, save more': [
            {'id': 'chinese-noodles', 'title': 'Any 2 Noodle Dishes for £18', 'description': 'Selected noodles', 'product': '2 Chow Mein Dishes', 'price': '£18.00', 'channel': 'App, delivery & collection', 'buy': '1st Noodle Dish', 'get': '2nd Noodle Dish'},
          ],
          'Free extras': [
            {'id': 'chinese-rolls', 'title': 'Free Spring Rolls over £25', 'description': 'Basket reward', 'product': 'Chinese Banquet Order', 'price': '£25.00', 'channel': 'Delivery & Takeaway', 'buy': 'Order over £25', 'get': 'Spring Rolls'},
          ],
          'Quiet-time offers': [
            {'id': 'chinese-late', 'title': 'Late Night Noodle Deal', 'description': 'Available after 9 PM', 'product': 'Late Night Chow Mein', 'price': '£7.99', 'channel': 'Takeaway only', 'buy': 'Chow Mein', 'get': 'Soft Drink'},
          ]
        }
      },
      'Coffee / Bakery / Dessert': {
        'restaurantName': 'Common Ground Coffee',
        'sampleProduct': 'Flat White & Croissant',
        'samplePrice': '£5.50',
        'catalog': {
          'Recommended': [
            {'id': 'coffee-breakfast', 'title': 'Coffee & Pastry Deal', 'description': 'Morning bundle', 'product': 'Flat White & Croissant', 'price': '£5.50', 'channel': 'In restaurant & Takeaway', 'buy': 'Handcrafted Coffee', 'get': 'Fresh Croissant'},
            {'id': 'coffee-bogo', 'title': 'Buy 1 Drink, Get 1 Free', 'description': 'Selected handcrafted drinks', 'product': 'Large Iced Latte', 'price': '£4.50', 'channel': 'App, delivery & collection', 'buy': 'Large Latte', 'get': 'Free Coffee'},
          ],
          'Meal deals': [
            {'id': 'coffee-cake', 'title': 'Coffee & Cake for £6.50', 'description': 'Afternoon bundle', 'product': 'Cappuccino & Cake Slice', 'price': '£6.50', 'channel': 'In restaurant only', 'buy': 'Any Coffee', 'get': 'Slice of Cake'},
          ],
          'Buy more, save more': [
            {'id': 'coffee-pastries', 'title': 'Any 3 Pastries for £8', 'description': 'Mix and match', 'product': '3 Fresh Bakery Pastries', 'price': '£8.00', 'channel': 'Collection only', 'buy': '3 Pastries', 'get': 'Fixed £8 Price'},
          ],
          'Free extras': [
            {'id': 'coffee-upgrade', 'title': 'Free Size Upgrade', 'description': 'Selected drinks', 'product': 'Handcrafted Brew', 'price': '£3.80', 'channel': 'App, delivery & collection', 'buy': 'Medium Coffee', 'get': 'Large Upgrade'},
          ],
          'Quiet-time offers': [
            {'id': 'coffee-early', 'title': 'Early Bird Coffee Deal', 'description': 'Available before 9 AM', 'product': 'Morning Espresso / Latte', 'price': '£2.50', 'channel': 'Takeaway only', 'buy': 'Any Coffee', 'get': '£2.50 Fixed Price'},
          ]
        }
      }
    };

    Map<String, List<Map<String, String>>> buildCatalogForType(String targetType) {
      final prof = restaurantProfiles[targetType] ?? restaurantProfiles['Indian / curry']!;
      final Map<String, List<Map<String, String>>> catMap = {};
      final baseCat = prof['catalog'] as Map<String, dynamic>;

      if (_hasFetchedAdminTemplates) {
        _dynamicTemplatesByCategory.forEach((catKey, dynList) {
          final matchingDynItems = dynList.where((t) {
            final tType = t['restaurantType'];
            if (tType != null && tType.toString().trim().isNotEmpty) {
              return tType.toString().trim() == targetType.trim();
            }
            final s = ((t['title'] ?? '') + ' ' + (t['buy'] ?? t['product'] ?? '')).toLowerCase();
            if (targetType == 'Indian / curry') return RegExp(r'curry|biryani|naan|thali', caseSensitive: false).hasMatch(s);
            if (targetType == 'Smash burger / fast food') return RegExp(r'burger|fries', caseSensitive: false).hasMatch(s);
            if (targetType == 'Pizza / Italian') return RegExp(r'pizza|wings|garlic bread', caseSensitive: false).hasMatch(s);
            if (targetType == 'Chinese / Asian') return RegExp(r'chinese|wok|noodle|spring roll|dim sum|rice box', caseSensitive: false).hasMatch(s);
            if (targetType == 'Coffee / Bakery / Dessert') return RegExp(r'coffee|pastry|cake|croissant|latte', caseSensitive: false).hasMatch(s);
            return true;
          }).toList();

          if (matchingDynItems.isNotEmpty) {
            catMap[catKey] = matchingDynItems;
          }
        });
        return catMap;
      }

      baseCat.forEach((k, v) {
        catMap[k] = List<Map<String, String>>.from((v as List).map((i) => Map<String, String>.from(i as Map)));
      });

      return catMap;
    }

    final profile = restaurantProfiles[selectedRestaurantType] ?? restaurantProfiles['Indian / curry']!;
    Map<String, List<Map<String, String>>> templatesByCategory = buildCatalogForType(selectedRestaurantType);

    List<String> categories = templatesByCategory.keys.toList();
    String selectedCategory = categories.isNotEmpty ? categories.first : 'Recommended';
    Map<String, String> selectedTemplate = (categories.isNotEmpty && templatesByCategory[selectedCategory] != null && templatesByCategory[selectedCategory]!.isNotEmpty)
        ? templatesByCategory[selectedCategory]!.first
        : {
            'id': 'custom-deal',
            'title': 'Custom Deal Template',
            'description': 'Custom Deal',
            'product': profile['sampleProduct'],
            'price': profile['samplePrice'],
            'channel': 'In restaurant only',
            'buy': profile['sampleProduct'],
            'get': 'Offer Item',
          };

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            final activeTemplates = templatesByCategory[selectedCategory] ??
                (templatesByCategory.values.isNotEmpty ? templatesByCategory.values.first : []);

            final currentProduct = buyProductController.text.trim().isNotEmpty
                ? buyProductController.text.trim()
                : (profile['sampleProduct'] as String);
            final currentPrice = priceController.text.trim().isNotEmpty
                ? priceController.text.trim()
                : (profile['samplePrice'] as String);
            final currentTitle = titleController.text.trim().isNotEmpty
                ? titleController.text.trim()
                : (selectedTemplate['title'] ?? 'Special Deal');

            String formattedPrice = currentPrice;
            if (!formattedPrice.startsWith('£') && !formattedPrice.startsWith(r'$') && RegExp(r'^\d').hasMatch(formattedPrice)) {
              formattedPrice = '£$formattedPrice';
            }

            String shopName = (profile['restaurantName'] as String);

            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 16,
                left: 18,
                right: 18,
                top: 16,
              ),
              child: SizedBox(
                height: MediaQuery.of(ctx).size.height * 0.88,
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Top Drag Handle Indicator
                      Center(
                        child: Container(
                          width: 44,
                          height: 5,
                          margin: const EdgeInsets.only(bottom: 14),
                          decoration: BoxDecoration(
                            color: Colors.grey[300],
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                      ),

                      // Section Title & Restaurant Type Dropdown Header Row
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Choose a deal template',
                                  style: TextStyle(
                                    color: Color(0xFF1F291F),
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.3,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Start with a proven structure, then customise.',
                                  style: TextStyle(
                                    color: Colors.grey[600],
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF0F4F0),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: const Color(0xFFD0DDD0)),
                            ),
                            child: DropdownButtonHideUnderline(
                              child: DropdownButton<String>(
                                value: selectedRestaurantType,
                                isDense: true,
                                icon: const Icon(Icons.keyboard_arrow_down_rounded, color: Color(0xFF0B6638), size: 18),
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF0B6638)),
                                onChanged: (newType) {
                                  if (newType != null) {
                                    setModalState(() {
                                      selectedRestaurantType = newType;
                                      final newProf = restaurantProfiles[newType] ?? restaurantProfiles['Indian / curry']!;
                                      shopName = newProf['restaurantName'] as String;
                                      templatesByCategory = buildCatalogForType(newType);
                                      categories = templatesByCategory.keys.toList();
                                      selectedCategory = categories.isNotEmpty ? categories.first : 'Recommended';
                                      final list = templatesByCategory[selectedCategory];
                                      if (list != null && list.isNotEmpty) {
                                        final firstTpl = list.first;
                                        selectedTemplate = firstTpl;
                                        titleController.text = firstTpl['title'] ?? '';
                                        buyProductController.text = firstTpl['product'] ?? firstTpl['buy'] ?? newProf['sampleProduct'];
                                        priceController.text = firstTpl['price'] ?? newProf['samplePrice'];
                                        availableChannel = firstTpl['channel'] ?? 'In restaurant only';
                                        getProductController.text = firstTpl['get'] ?? '';
                                      }
                                    });
                                  }
                                },
                                items: restaurantProfiles.keys.map((rType) {
                                  return DropdownMenuItem<String>(
                                    value: rType,
                                    child: Text(rType),
                                  );
                                }).toList(),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),

                      // Category Filter Pills Row
                      if (categories.isNotEmpty)
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          physics: const BouncingScrollPhysics(),
                          child: Row(
                            children: categories.map((cat) {
                              final isSelected = cat == selectedCategory;
                              return Padding(
                                padding: const EdgeInsets.only(right: 8.0),
                                child: ChoiceChip(
                                  avatar: isSelected ? const Icon(Icons.check, size: 15, color: Colors.white) : null,
                                  label: Text(cat),
                                  selected: isSelected,
                                  showCheckmark: false,
                                  selectedColor: const Color(0xFF0B6638), // Dark Green pill
                                  backgroundColor: const Color(0xFFF0F4F0),
                                  labelStyle: TextStyle(
                                    color: isSelected ? Colors.white : const Color(0xFF4A554A),
                                    fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                                    fontSize: 13,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(20),
                                    side: BorderSide(
                                      color: isSelected ? const Color(0xFF0B6638) : Colors.transparent,
                                    ),
                                  ),
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                  onSelected: (val) {
                                    if (val) {
                                      setModalState(() {
                                        selectedCategory = cat;
                                        final list = templatesByCategory[cat];
                                        if (list != null && list.isNotEmpty) {
                                          final firstTpl = list.first;
                                          selectedTemplate = firstTpl;
                                          titleController.text = firstTpl['title'] ?? '';
                                          buyProductController.text = firstTpl['product'] ?? firstTpl['buy'] ?? '';
                                          priceController.text = firstTpl['price'] ?? '';
                                          availableChannel = firstTpl['channel'] ?? 'In restaurant only';
                                          getProductController.text = firstTpl['get'] ?? '';
                                        }
                                      });
                                    }
                                  },
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                      const SizedBox(height: 16),

                      // Template Cards Grid (2-Column Layout)
                      Column(
                        children: [
                          for (int i = 0; i < activeTemplates.length; i += 2) ...[
                            Row(
                              children: [
                                Expanded(
                                  child: _buildTemplateCard(
                                    template: activeTemplates[i],
                                    isSelected: selectedTemplate['id'] == activeTemplates[i]['id'],
                                    onTap: () {
                                      setModalState(() {
                                        selectedTemplate = activeTemplates[i];
                                        titleController.text = activeTemplates[i]['title'] ?? '';
                                        buyProductController.text = activeTemplates[i]['product'] ?? activeTemplates[i]['buy'] ?? '';
                                        priceController.text = activeTemplates[i]['price'] ?? '';
                                        availableChannel = activeTemplates[i]['channel'] ?? 'In restaurant only';
                                        getProductController.text = activeTemplates[i]['get'] ?? '';
                                      });
                                    },
                                  ),
                                ),
                                const SizedBox(width: 10),
                                if (i + 1 < activeTemplates.length)
                                  Expanded(
                                    child: _buildTemplateCard(
                                      template: activeTemplates[i + 1],
                                      isSelected: selectedTemplate['id'] == activeTemplates[i + 1]['id'],
                                      onTap: () {
                                        setModalState(() {
                                          selectedTemplate = activeTemplates[i + 1];
                                          titleController.text = activeTemplates[i + 1]['title'] ?? '';
                                          buyProductController.text = activeTemplates[i + 1]['product'] ?? activeTemplates[i + 1]['buy'] ?? '';
                                          priceController.text = activeTemplates[i + 1]['price'] ?? '';
                                          availableChannel = activeTemplates[i + 1]['channel'] ?? 'In restaurant only';
                                          getProductController.text = activeTemplates[i + 1]['get'] ?? '';
                                        });
                                      },
                                    ),
                                  )
                                else
                                  const Spacer(),
                              ],
                            ),
                            const SizedBox(height: 10),
                          ],
                        ],
                      ),
                      const SizedBox(height: 20),

                      // Live Customer Preview Section
                      const Text(
                        'Live customer preview',
                        style: TextStyle(
                          color: Color(0xFF667766),
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 8),

                      // Customer Preview Card (Matches customer_deal_preview.dart)
                      Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: Colors.grey[200]!),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.06),
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Top Dark Warm Gradient Header Card
                            Container(
                              height: 190,
                              padding: const EdgeInsets.only(top: 26, left: 18, right: 18, bottom: 20),
                              decoration: const BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [
                                    Color(0xFF5A200B),
                                    Color(0xFF2C0F06),
                                  ],
                                ),
                              ),
                              child: Stack(
                                children: [
                                  // Sun Graphic Background Accent
                                  Positioned(
                                    right: -20,
                                    top: -15,
                                    child: Container(
                                      width: 140,
                                      height: 140,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: const Color(0xFFF1AE3E).withOpacity(0.35),
                                        border: Border.all(color: const Color(0xFFBC4C23).withOpacity(0.4), width: 14),
                                      ),
                                    ),
                                  ),
                                  // Card Text Content
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    mainAxisAlignment: MainAxisAlignment.end,
                                    children: [
                                      const SizedBox(height: 6),
                                      // Gold LIMITED TIME Badge
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFFAD055),
                                          borderRadius: BorderRadius.circular(20),
                                        ),
                                        child: const Text(
                                          'LIMITED TIME',
                                          style: TextStyle(
                                            color: Color(0xFF301807),
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                            letterSpacing: 0.4,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 10),
                                      Text(
                                        currentTitle,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 22,
                                          fontWeight: FontWeight.bold,
                                          height: 1.1,
                                        ),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        '$currentProduct · $formattedPrice',
                                        style: const TextStyle(
                                          color: Color(0xFFF0D8C8),
                                          fontSize: 13,
                                          fontWeight: FontWeight.w500,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),

                            // Preview Card Body
                            Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  // Shop Avatar & Info Row
                                  Row(
                                    children: [
                                      Container(
                                        width: 38,
                                        height: 38,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: const Color(0xFFFAF5EF),
                                          border: Border.all(color: Colors.grey[200]!),
                                        ),
                                        child: const Center(
                                          child: Icon(
                                            Icons.soup_kitchen_outlined,
                                            color: Color(0xFFB34B22),
                                            size: 22,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              shopName,
                                              style: const TextStyle(
                                                color: Color(0xFF1F291F),
                                                fontSize: 14,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                            const Text(
                                              '1.2 miles away · Sponsored deal',
                                              style: TextStyle(
                                                color: Color(0xFF7A8A7A),
                                                fontSize: 12,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),

                                  // Caption Text
                                  Text(
                                    'A feast of favourites, made for sharing. $currentTitle on $currentProduct. Terms apply.',
                                    style: const TextStyle(
                                      color: Color(0xFF3A4A3A),
                                      fontSize: 13,
                                      height: 1.4,
                                    ),
                                  ),
                                  const SizedBox(height: 12),

                                  // Bottom Claim Deal Bar
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFF2F5F2),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Row(
                                      children: const [
                                        Icon(
                                          Icons.confirmation_number_outlined,
                                          color: Color(0xFF556655),
                                          size: 20,
                                        ),
                                        SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            'Tap "Claim deal" and add eligible items to your basket',
                                            style: TextStyle(
                                              color: Color(0xFF556655),
                                              fontSize: 12,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),

                      // Section Divider
                      const Divider(color: Color(0xFFE2E8E2), thickness: 1),
                      const SizedBox(height: 16),

                      // Section: Make it yours
                      const Text(
                        'Make it yours',
                        style: TextStyle(
                          color: Color(0xFF1F291F),
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Only the fields required by this template are shown.',
                        style: TextStyle(
                          color: Colors.grey[600],
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 16),

                      // 1. Product or menu item Field with Admin Menu Dropdown
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Product or menu item',
                            style: TextStyle(
                              color: Color(0xFF2F3F2F),
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (_dynamicMenuItems.isNotEmpty)
                            Text(
                              '${_dynamicMenuItems.length} Menu Items Available',
                              style: const TextStyle(
                                color: Color(0xFF0B6638),
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Container(
                        height: 48,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF5F7F5),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFFE0E6E0)),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: buyProductController,
                                onChanged: (val) => setModalState(() {}),
                                style: const TextStyle(color: Color(0xFF1F291F), fontSize: 15),
                                decoration: InputDecoration(
                                  hintText: 'e.g. Chicken Tikka Masala',
                                  hintStyle: TextStyle(color: Colors.grey[400], fontSize: 14),
                                  border: InputBorder.none,
                                  isDense: true,
                                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                                ),
                              ),
                            ),
                            if (_dynamicMenuItems.isNotEmpty)
                              DropdownButtonHideUnderline(
                                child: DropdownButton<String>(
                                  icon: const Icon(Icons.arrow_drop_down_circle, color: Color(0xFF0B6638), size: 22),
                                  items: _dynamicMenuItems.map((item) {
                                    return DropdownMenuItem<String>(
                                      value: item,
                                      child: Text(item, style: const TextStyle(fontSize: 14, color: Color(0xFF1F291F), fontWeight: FontWeight.w500)),
                                    );
                                  }).toList(),
                                  onChanged: (val) {
                                    if (val != null) {
                                      setModalState(() {
                                        buyProductController.text = val;
                                      });
                                    }
                                  },
                                ),
                              ),
                          ],
                        ),
                      ),
                      // Admin Panel Dynamic Menu Item Suggestions
                      if (_dynamicMenuItems.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          physics: const BouncingScrollPhysics(),
                          child: Row(
                            children: _dynamicMenuItems.map((menuName) {
                              return Padding(
                                padding: const EdgeInsets.only(right: 6.0),
                                child: ActionChip(
                                  label: Text(
                                    menuName,
                                    style: const TextStyle(fontSize: 12, color: Color(0xFF0B6638), fontWeight: FontWeight.w600),
                                  ),
                                  backgroundColor: const Color(0xFFF2F9F4),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16),
                                    side: const BorderSide(color: Color(0xFFC5D0C5)),
                                  ),
                                  onPressed: () {
                                    setModalState(() {
                                      buyProductController.text = menuName;
                                    });
                                  },
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),

                      // 2. Side-by-side Deal Price & Available Through
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Deal price',
                                  style: TextStyle(
                                    color: Color(0xFF2F3F2F),
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                TextField(
                                  controller: priceController,
                                  onChanged: (val) => setModalState(() {}),
                                  style: const TextStyle(color: Color(0xFF1F291F), fontSize: 15),
                                  keyboardType: TextInputType.text,
                                  decoration: InputDecoration(
                                    hintText: 'e.g. £13.99',
                                    hintStyle: TextStyle(color: Colors.grey[400], fontSize: 14),
                                    filled: true,
                                    fillColor: const Color(0xFFF5F7F5),
                                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                                    enabledBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(10),
                                      borderSide: const BorderSide(color: Color(0xFFE0E6E0)),
                                    ),
                                    focusedBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(10),
                                      borderSide: const BorderSide(color: Color(0xFF0B6638), width: 1.5),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Available through',
                                  style: TextStyle(
                                    color: Color(0xFF2F3F2F),
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Container(
                                  height: 48,
                                  padding: const EdgeInsets.symmetric(horizontal: 12),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF5F7F5),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: const Color(0xFFE0E6E0)),
                                  ),
                                  child: DropdownButtonHideUnderline(
                                    child: DropdownButton<String>(
                                      value: availableChannel,
                                      isExpanded: true,
                                      icon: const Icon(Icons.keyboard_arrow_down, color: Color(0xFF2F3F2F)),
                                      style: const TextStyle(color: Color(0xFF1F291F), fontSize: 13, fontWeight: FontWeight.w500),
                                      onChanged: (val) {
                                        if (val != null) {
                                          setModalState(() {
                                            availableChannel = val;
                                          });
                                        }
                                      },
                                      items: const [
                                        DropdownMenuItem(value: 'In restaurant only', child: Text('In restaurant only', overflow: TextOverflow.ellipsis)),
                                        DropdownMenuItem(value: 'Delivery & Takeaway', child: Text('Delivery & Takeaway', overflow: TextOverflow.ellipsis)),
                                        DropdownMenuItem(value: 'App, delivery & collection', child: Text('App, delivery & collection', overflow: TextOverflow.ellipsis)),
                                        DropdownMenuItem(value: 'In restaurant & Takeaway', child: Text('In restaurant & Takeaway', overflow: TextOverflow.ellipsis)),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),

                      // 3. Side-by-side Starts & Ends Date Pickers
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Starts',
                                  style: TextStyle(
                                    color: Color(0xFF2F3F2F),
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                GestureDetector(
                                  onTap: () async {
                                    final picked = await showDatePicker(
                                      context: ctx,
                                      initialDate: selectedStartDate,
                                      firstDate: DateTime.now().subtract(const Duration(days: 30)),
                                      lastDate: DateTime.now().add(const Duration(days: 365)),
                                    );
                                    if (picked != null) {
                                      setModalState(() {
                                        selectedStartDate = picked;
                                      });
                                    }
                                  },
                                  child: Container(
                                    height: 48,
                                    padding: const EdgeInsets.symmetric(horizontal: 12),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFF5F7F5),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(color: const Color(0xFFE0E6E0)),
                                    ),
                                    child: Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          '${selectedStartDate.day.toString().padLeft(2, '0')}/${selectedStartDate.month.toString().padLeft(2, '0')}/${selectedStartDate.year}',
                                          style: const TextStyle(color: Color(0xFF1F291F), fontSize: 13, fontWeight: FontWeight.w500),
                                        ),
                                        const Icon(Icons.calendar_today_outlined, color: Color(0xFF556655), size: 18),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Ends',
                                  style: TextStyle(
                                    color: Color(0xFF2F3F2F),
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                GestureDetector(
                                  onTap: () async {
                                    final picked = await showDatePicker(
                                      context: ctx,
                                      initialDate: selectedExpiryDate,
                                      firstDate: DateTime.now(),
                                      lastDate: DateTime.now().add(const Duration(days: 365)),
                                    );
                                    if (picked != null) {
                                      setModalState(() {
                                        selectedExpiryDate = picked;
                                      });
                                    }
                                  },
                                  child: Container(
                                    height: 48,
                                    padding: const EdgeInsets.symmetric(horizontal: 12),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFF5F7F5),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(color: const Color(0xFFE0E6E0)),
                                    ),
                                    child: Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          '${selectedExpiryDate.day.toString().padLeft(2, '0')}/${selectedExpiryDate.month.toString().padLeft(2, '0')}/${selectedExpiryDate.year}',
                                          style: const TextStyle(color: Color(0xFF1F291F), fontSize: 13, fontWeight: FontWeight.w500),
                                        ),
                                        const Icon(Icons.calendar_today_outlined, color: Color(0xFF556655), size: 18),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),

                      // Action Buttons Row (Save Draft & Continue to Rules / Publish)
                      Row(
                        children: [
                          Expanded(
                            child: SizedBox(
                              height: 48,
                              child: OutlinedButton(
                                onPressed: () {
                                  if (_selectedDeal == null) {
                                    setState(() {
                                      _isDealEnabled = false;
                                    });
                                  }
                                  Navigator.pop(ctx);
                                },
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: const Color(0xFF1F291F),
                                  side: const BorderSide(color: Color(0xFFC5D0C5)),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                child: const Text(
                                  'Save draft',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: SizedBox(
                              height: 48,
                              child: ElevatedButton(
                                onPressed: () {
                                  final title = currentTitle;
                                  final price = currentPrice;
                                  final buyProd = currentProduct;
                                  final getProd = getProductController.text.trim().isNotEmpty
                                      ? getProductController.text.trim()
                                      : 'Naan';

                                  setState(() {
                                    _selectedDeal = {
                                      'title': title,
                                      'originalPrice': price,
                                      'offerType': selectedTemplate['description'] ?? 'Meal Deal',
                                      'buyProduct': buyProd,
                                      'getProduct': getProd,
                                      'description': 'A feast of favourites, made for sharing. $title on $buyProd. Terms apply.',
                                      'price': price,
                                      'availableThrough': availableChannel,
                                      'dealExpiry': '${selectedExpiryDate.year}-${selectedExpiryDate.month.toString().padLeft(2, '0')}-${selectedExpiryDate.day.toString().padLeft(2, '0')}',
                                    };
                                    _isDealEnabled = true;
                                  });
                                  Navigator.pop(ctx);
                                },
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF0B6638), // Dark Green
                                  elevation: 0,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                child: const Text(
                                  'Continue to rules',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 15,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  // Helper builder for Template Cards (2x2 Grid Tiles)
  Widget _buildTemplateCard({
    required Map<String, String> template,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFFF2F9F4) : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isSelected ? const Color(0xFF0B6638) : const Color(0xFFE2E8E2),
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    template['title'] ?? 'Deal Template',
                    style: TextStyle(
                      color: const Color(0xFF1F291F),
                      fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                      fontSize: 14,
                      height: 1.2,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (isSelected)
                  const Padding(
                    padding: EdgeInsets.only(left: 4),
                    child: Icon(
                      Icons.check_circle_rounded,
                      color: Color(0xFF0B6638),
                      size: 18,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              template['description'] ?? 'Special Offer',
              style: TextStyle(
                color: isSelected ? const Color(0xFF0B6638) : const Color(0xFF667766),
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.w500 : FontWeight.normal,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  void _onSharePressed() async {
    await _publishReel();
  }

  bool get _isActuallyVideo {
    if (!widget.isVideo) return false;
    final clips = widget.videoClips;
    if (clips != null && clips.isNotEmpty) {
      return clips.any((c) {
        final isVid = c['isVideo'] == true;
        final path = (c['mediaPath'] ?? c['mockUrl'] ?? '').toString().toLowerCase();
        final isImg = path.endsWith('.jpg') || path.endsWith('.jpeg') || path.endsWith('.png') || path.endsWith('.webp');
        return isVid || (!isImg && path.isNotEmpty && (path.endsWith('.mp4') || path.endsWith('.mov') || path.endsWith('.mkv')));
      });
    }
    final path = widget.mediaPath.toLowerCase();
    final isImg = path.endsWith('.jpg') || path.endsWith('.jpeg') || path.endsWith('.png') || path.endsWith('.webp');
    return !isImg && (path.endsWith('.mp4') || path.endsWith('.mov') || (path.isNotEmpty && !path.startsWith('http')));
  }

  void _handleSharePost() async {
    await _publishReel();
  }

  Future<void> _publishReel() async {
    final mediaPath = widget.mediaPath;
    final isVideo = _isActuallyVideo;
    final customCoverPath = _customCoverPath;
    final captionText = _captionController.text.trim();
    final isDealEnabled = _isDealEnabled;
    final selectedDeal = _selectedDeal;
    final audioTitle = widget.audioTitle;
    final audioUrl = widget.audioUrl;
    final audioPath = widget.audioPath;
    final filterName = widget.filterName;
    final videoClips = widget.videoClips;
    final textClips = widget.textClips;
    final audioClips = widget.audioClips;
    final stickers = widget.stickers;
    final trimStartMs = widget.trimStartMs;
    final trimEndMs = widget.trimEndMs;
    final isMuted = widget.isMuted;
    final alsoShareToFeed = _alsoShareToFeed;
    final selectedLocation = _selectedLocation;
    final firstReady = RenderManager.instance.readySegments.whereType<String>().firstOrNull;
    final String initialRenderedPath = RenderManager.instance.preparedFinalPath ??
        (firstReady ?? mediaPath);

    final prefs = await SharedPreferences.getInstance();
    final currentShopName = prefs.getString('userName') ?? 'balt.user';
    final currentUserPhoto = prefs.getString('userPhoto') ?? '';

    String finalCaption = captionText.isNotEmpty
        ? captionText
        : (isVideo ? 'My new Reel 🔥 #balt' : 'My new Post 📸 #balt');

    if (isDealEnabled && selectedDeal != null) {
      final dealJsonStr = jsonEncode(selectedDeal);
      finalCaption += ' ||DEAL_DATA:$dealJsonStr||';
    }

    final bool hasAudio = (audioUrl != null && audioUrl.isNotEmpty) ||
        (audioPath != null && audioPath.isNotEmpty) ||
        (audioClips != null && audioClips.isNotEmpty);

    final String? effectiveMusicName = !isVideo
        ? (hasAudio ? (audioTitle ?? 'Original Audio') : null)
        : (audioTitle ?? (hasAudio ? 'Original Audio' : 'Original Sound - $currentShopName'));

    final int feedItemId = DateTime.now().millisecondsSinceEpoch;
    final String myShopEmail = prefs.getString('userEmail') ?? '';
    final cleanVideoClips = videoClips?.map((c) {
      final map = Map<String, dynamic>.from(c);
      map.remove('thumbnailBytes');
      map.remove('rawBytes');
      map.remove('bytes');
      return map;
    }).toList();

    final String resolvedLocalImage = (!isVideo)
        ? (mediaPath.isNotEmpty && File(mediaPath).existsSync()
            ? mediaPath
            : (widget.coverPath != null && File(widget.coverPath!).existsSync()
                ? widget.coverPath!
                : (initialRenderedPath.isNotEmpty ? initialRenderedPath : '')))
        : '';

    final bool isMultiClip = cleanVideoClips != null && cleanVideoClips.length > 1;
    final bool effectiveIsReel = isVideo || isMultiClip;

    final initialFeedItem = {
      'id': feedItemId,
      'type': effectiveIsReel ? 'REEL' : 'POST',
      'videoUrl': effectiveIsReel ? (initialRenderedPath.startsWith('http') ? initialRenderedPath : (mediaPath.startsWith('http') ? mediaPath : null)) : null,
      'localVideoPath': effectiveIsReel ? (initialRenderedPath.isNotEmpty ? initialRenderedPath : mediaPath) : null,
      'localImagePath': effectiveIsReel ? null : (resolvedLocalImage.isNotEmpty ? resolvedLocalImage : (mediaPath.isNotEmpty ? mediaPath : initialRenderedPath)),
      'imageUrl': effectiveIsReel ? (customCoverPath ?? '') : (resolvedLocalImage.isNotEmpty ? resolvedLocalImage : (mediaPath.isNotEmpty ? mediaPath : initialRenderedPath)),
      'mediaPath': mediaPath,
      'coverPath': widget.coverPath,
      'username': currentShopName,
      'userName': currentShopName,
      'email': myShopEmail,
      'productAgentName': currentShopName,
      'caption': finalCaption,
      'musicName': effectiveMusicName,
      'audioUrl': audioUrl ?? audioPath,
      'audioPath': audioPath ?? audioUrl,
      'filterName': filterName,
      'videoClips': cleanVideoClips,
      'textClips': textClips,
      'audioClips': audioClips,
      'stickers': stickers,
      'trimStartMs': trimStartMs,
      'trimEndMs': trimEndMs,
      'imageDurationMs': widget.imageDurationMs,
      'trimDurationMs': (trimEndMs > trimStartMs) ? (trimEndMs - trimStartMs) : widget.imageDurationMs,
      'isMuted': isMuted,
      'videoVolume': widget.videoVolume,
      'musicVolume': widget.musicVolume,
      'alsoShareToFeed': alsoShareToFeed,
      'likes': '0',
      'comments': '0',
      'shares': '0',
      'isLiked': false,
      'userPhoto': currentUserPhoto,
      'coverImage': prefs.getString('shopCoverImage') ?? '',
      'shopCoverImage': prefs.getString('shopCoverImage') ?? '',
      'location': selectedLocation,
      if (isDealEnabled && selectedDeal != null) 'dealTitle': selectedDeal['title'],
      if (isDealEnabled && selectedDeal != null) 'dealDescription': selectedDeal['description'],
      if (isDealEnabled && selectedDeal != null) 'dealPrice': selectedDeal['price'],
      if (isDealEnabled && selectedDeal != null) 'dealExpiry': selectedDeal['dealExpiry'],
      if (isDealEnabled && selectedDeal != null) 'buyProduct': selectedDeal['buyProduct'],
    };

    final bool isFinalComposited = checkIsFinalComposited(initialFeedItem);
    final String resolvedSource = resolveSourceVideo(initialFeedItem);
    final bool sourceExists = resolvedSource.isNotEmpty && (File(resolvedSource).existsSync() || resolvedSource.startsWith('http'));
    final int trimStart = trimStartMs;
    final int trimDur = (trimEndMs > trimStartMs) ? (trimEndMs - trimStartMs) : widget.imageDurationMs;
    final double videoVol = widget.videoVolume;
    final double musicVol = widget.musicVolume;

    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicTrace] PREVIEW_TO_SHARE");
    debugPrint("LOGCAT_DEBUG_UPLOAD: videoPath = $mediaPath");
    debugPrint("LOGCAT_DEBUG_UPLOAD: hasSelectedMusic = $hasAudio");
    debugPrint("LOGCAT_DEBUG_UPLOAD: audioUrl = $audioUrl");
    debugPrint("LOGCAT_DEBUG_UPLOAD: audioPath = $audioPath");
    debugPrint("LOGCAT_DEBUG_UPLOAD: trimStartMs = $trimStart");
    debugPrint("LOGCAT_DEBUG_UPLOAD: trimDurationMs = $trimDur");
    debugPrint("LOGCAT_DEBUG_UPLOAD: videoVolume = $videoVol");
    debugPrint("LOGCAT_DEBUG_UPLOAD: musicVolume = $musicVol");

    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicTrace] SHARE");
    debugPrint("LOGCAT_DEBUG_UPLOAD: pendingPostId = $feedItemId");

    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicTrace]");
    debugPrint("LOGCAT_DEBUG_UPLOAD: STAGE = SHARE");
    debugPrint("LOGCAT_DEBUG_UPLOAD: postId = $feedItemId");
    debugPrint("LOGCAT_DEBUG_UPLOAD: isVideo = $isVideo");
    debugPrint("LOGCAT_DEBUG_UPLOAD: hasSelectedMusic = $hasAudio");
    debugPrint("LOGCAT_DEBUG_UPLOAD: videoPath = $resolvedSource");
    debugPrint("LOGCAT_DEBUG_UPLOAD: videoExists = $sourceExists");
    debugPrint("LOGCAT_DEBUG_UPLOAD: videoUrl = ${initialFeedItem['videoUrl']}");
    debugPrint("LOGCAT_DEBUG_UPLOAD: audioUrl = $audioUrl");
    debugPrint("LOGCAT_DEBUG_UPLOAD: audioPath = $audioPath");
    debugPrint("LOGCAT_DEBUG_UPLOAD: audioExists = ${(audioPath != null && File(audioPath).existsSync()) || (audioUrl != null && audioUrl.isNotEmpty)}");
    debugPrint("LOGCAT_DEBUG_UPLOAD: trimStartMs = $trimStart");
    debugPrint("LOGCAT_DEBUG_UPLOAD: trimDurationMs = $trimDur");
    debugPrint("LOGCAT_DEBUG_UPLOAD: videoVolume = $videoVol");
    debugPrint("LOGCAT_DEBUG_UPLOAD: musicVolume = $musicVol");
    debugPrint("LOGCAT_DEBUG_UPLOAD: isFinalComposited = false");

    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicPost] SHARE_CREATED");
    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicPost] postId = $feedItemId");
    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicPost] mediaType = ${isVideo ? 'REEL' : 'POST'}");
    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicPost] isVideo = $isVideo");
    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicPost] hasSelectedMusic = $hasAudio");
    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicPost] isFinalComposited = $isFinalComposited");
    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicPost] videoUrl = ${initialFeedItem['videoUrl']}");
    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicPost] mediaPath = $mediaPath");
    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicPost] localVideoPath = ${initialFeedItem['localVideoPath']}");
    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicPost] videoClips = $cleanVideoClips");
    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicPost] audioUrl = $audioUrl");
    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicPost] audioPath = $audioPath");
    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicPost] audioClips = $audioClips");
    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicPost] trimStartMs = $trimStart");
    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicPost] trimDurationMs = $trimDur");
    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicPost] videoVolume = $videoVol");
    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicPost] musicVolume = $musicVol");

    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicState] SHARE");
    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicState] pendingPostId = $feedItemId");

    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicState]");
    debugPrint("LOGCAT_DEBUG_UPLOAD: --------------------------------");
    debugPrint("LOGCAT_DEBUG_UPLOAD: postId = $feedItemId");
    debugPrint("LOGCAT_DEBUG_UPLOAD: isVideo = $isVideo");
    debugPrint("LOGCAT_DEBUG_UPLOAD: hasSelectedMusic = $hasAudio");
    debugPrint("LOGCAT_DEBUG_UPLOAD: isFinalComposited = $isFinalComposited");
    debugPrint("LOGCAT_DEBUG_UPLOAD: sourcePath = $resolvedSource");
    debugPrint("LOGCAT_DEBUG_UPLOAD: sourceExists = $sourceExists");
    debugPrint("LOGCAT_DEBUG_UPLOAD: videoUrl = ${initialFeedItem['videoUrl']}");
    debugPrint("LOGCAT_DEBUG_UPLOAD: audioUrl = $audioUrl");
    debugPrint("LOGCAT_DEBUG_UPLOAD: trimStartMs = $trimStart");
    debugPrint("LOGCAT_DEBUG_UPLOAD: trimDurationMs = $trimDur");
    debugPrint("LOGCAT_DEBUG_UPLOAD: videoVolume = $videoVol");
    debugPrint("LOGCAT_DEBUG_UPLOAD: musicVolume = $musicVol");
    debugPrint("LOGCAT_DEBUG_UPLOAD: --------------------------------");

    // Pre-insert into local_shared_reels immediately so Home/Reels screen has it on arrival
    try {
      final savedReels = prefs.getStringList('local_shared_reels') ?? [];
      savedReels.insert(0, jsonEncode(initialFeedItem));
      await prefs.setStringList('local_shared_reels', savedReels);
    } catch (_) {}

    // Instantly notify HomeScreen to show newly published reel in Home & Reels feed
    HomeScreen.newPostNotifier.value = initialFeedItem;

    // Create and launch real-time background upload task
    final uploadTask = UploadTaskInfo(
      id: 'upload_${feedItemId}',
      feedItemId: feedItemId,
      mediaPath: mediaPath,
      isVideo: effectiveIsReel,
      customCoverPath: customCoverPath,
      thumbnailBytes: _thumbnailBytes,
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
      imageDurationMs: widget.imageDurationMs,
      isMuted: isMuted,
      videoVolume: widget.videoVolume,
      musicVolume: widget.musicVolume,
      alsoShareToFeed: alsoShareToFeed,
      selectedLocation: selectedLocation,
    );
    ReelUploadManager.instance.startUpload(uploadTask);

    // 1. Immediately return to Home Screen like Instagram silently!
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  static Future<void> _startBackgroundUploadAndCleanup({
    required int feedItemId,
    required String mediaPath,
    required bool isVideo,
    required String? customCoverPath,
    required String captionText,
    required bool isDealEnabled,
    required Map<String, dynamic>? selectedDeal,
    required String? audioTitle,
    required String? audioUrl,
    required String? audioPath,
    required String? filterName,
    required List<Map<String, dynamic>>? videoClips,
    required List<Map<String, dynamic>>? textClips,
    required List<Map<String, dynamic>>? audioClips,
    required List<String>? stickers,
    required int? trimStartMs,
    required int? trimEndMs,
    required bool? isMuted,
    required bool alsoShareToFeed,
    required String? selectedLocation,
  }) async {
    const int notifId = 999;
    await NotificationService().showUploadProgressNotification(
      id: notifId,
      title: 'Uploading Reel...',
      progress: 5,
    );

    final prefs = await SharedPreferences.getInstance();
    final currentShopName = prefs.getString('userName') ?? 'balt.user';
    final currentUserPhoto = prefs.getString('userPhoto') ?? '';

    String actualPathToUpload = mediaPath;
    if (isVideo) {
      if (RenderManager.instance.isFinalReady) {
        actualPathToUpload = RenderManager.instance.preparedFinalPath!;
      } else {
        debugPrint('LOGCAT_DEBUG_FOR_EDIT: [PublishScreen] Awaiting final master video render for upload...');
        final master = await RenderManager.instance.getOrAwaitFinalRender();
        if (master != null && File(master).existsSync() && File(master).lengthSync() > 1000) {
          actualPathToUpload = master;
        } else {
          // Emergency Fallback: If RenderManager has ready segments, stitch them immediately
          final readySegs = RenderManager.instance.readySegments
              .whereType<String>()
              .where((s) => File(s).existsSync() && File(s).lengthSync() > 1000)
              .toList();
          if (readySegs.isNotEmpty) {
            final tempDir = await getTemporaryDirectory();
            final fallbackPath = '${tempDir.path}/stitched_full_${DateTime.now().millisecondsSinceEpoch}.mp4';
            if (readySegs.length == 1) {
              await File(readySegs.first).copy(fallbackPath);
            } else {
              final listFile = File('${fallbackPath}_list.txt');
              await listFile.writeAsString(readySegs.map((p) => "file '${p.replaceAll("'", "'\\''")}'").join('\n'));
              await FFmpegKit.execute('-f concat -safe 0 -i "${listFile.path}" -c copy -y "$fallbackPath"');
              try { if (listFile.existsSync()) listFile.deleteSync(); } catch (_) {}
            }
            if (File(fallbackPath).existsSync() && File(fallbackPath).lengthSync() > 1000) {
              actualPathToUpload = fallbackPath;
              debugPrint('LOGCAT_DEBUG_FOR_EDIT: [PublishScreen] Emergency stitched ${readySegs.length} segments into: $fallbackPath');
            }
          }
        }
      }
    }

    // Safety validation: Ensure file exists and is not empty
    if (actualPathToUpload.isEmpty || !File(actualPathToUpload).existsSync() || File(actualPathToUpload).lengthSync() <= 1000) {
      if (mediaPath.isNotEmpty && File(mediaPath).existsSync() && File(mediaPath).lengthSync() > 1000) {
        actualPathToUpload = mediaPath;
        debugPrint('LOGCAT_DEBUG_FOR_EDIT: [PublishScreen] Fallback to original mediaPath: $mediaPath');
      }
    }

    String uploadedMediaUrl = actualPathToUpload;
    String? thumbUrl;

    if (actualPathToUpload.isNotEmpty && File(actualPathToUpload).existsSync()) {
      try {
        final file = File(actualPathToUpload);
        final timestamp = DateTime.now().millisecondsSinceEpoch;
        final cleanShopName = currentShopName.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_');
        final originalName = actualPathToUpload.split('/').last;
        final uniqueFileName = "${cleanShopName}_${timestamp}_$originalName";

        final videoUploadFuture = () async {
          try {
            final storageRef = FirebaseStorage.instanceFor(bucket: 'thirai-tv.firebasestorage.app').ref().child('reels/$uniqueFileName');
            final uploadTask = storageRef.putFile(
              file,
              SettableMetadata(contentType: isVideo ? 'video/mp4' : 'image/jpeg', cacheControl: 'public, max-age=31536000'),
            );

            uploadTask.snapshotEvents.listen((event) {
              if (event.totalBytes > 0) {
                final progress = (event.bytesTransferred / event.totalBytes * 80).round() + 10;
                NotificationService().showUploadProgressNotification(
                  id: notifId,
                  title: 'Uploading Reel...',
                  progress: progress.clamp(10, 90),
                  thumbnailPath: customCoverPath,
                );
              }
            });

            await uploadTask;
            return await storageRef.getDownloadURL();
          } catch (fbErr) {
            try {
              final fallbackRef = FirebaseStorage.instance.ref().child('reels/$uniqueFileName');
              final uploadTask = fallbackRef.putFile(
                file,
                SettableMetadata(contentType: isVideo ? 'video/mp4' : 'image/jpeg', cacheControl: 'public, max-age=31536000'),
              );
              await uploadTask;
              return await fallbackRef.getDownloadURL();
            } catch (_) {
              return null;
            }
          }
        }();

        final thumbUploadFuture = () async {
          String? coverToUpload = customCoverPath;
          if ((coverToUpload == null || !File(coverToUpload).existsSync()) && isVideo && actualPathToUpload.isNotEmpty && File(actualPathToUpload).existsSync()) {
            try {
              final tempDir = await getTemporaryDirectory();
              final autoThumbPath = '${tempDir.path}/auto_thumb_${cleanShopName}_$timestamp.jpg';
              final ffmpegCmd = '-y -i "$actualPathToUpload" -ss 00:00:00.100 -vframes 1 -q:v 2 "$autoThumbPath"';
              await FFmpegKit.execute(ffmpegCmd);
              if (File(autoThumbPath).existsSync() && File(autoThumbPath).lengthSync() > 100) {
                coverToUpload = autoThumbPath;
                debugPrint("LOGCAT_DEBUG: [PublishScreen] Auto-extracted real reel cover thumbnail: $autoThumbPath");
              } else {
                // Fallback to frame 0
                final fallbackCmd = '-y -i "$actualPathToUpload" -vframes 1 -q:v 2 "$autoThumbPath"';
                await FFmpegKit.execute(fallbackCmd);
                if (File(autoThumbPath).existsSync() && File(autoThumbPath).lengthSync() > 100) {
                  coverToUpload = autoThumbPath;
                }
              }
            } catch (e) {
              debugPrint("LOGCAT_DEBUG: [PublishScreen] Auto thumbnail extraction error: $e");
            }
          }

          if (coverToUpload != null && File(coverToUpload).existsSync()) {
            final thumbFileName = "thumb_${cleanShopName}_$timestamp.jpg";
            try {
              final customFile = File(coverToUpload);
              final thumbRef = FirebaseStorage.instanceFor(bucket: 'thirai-tv.firebasestorage.app').ref().child('reels_covers/$thumbFileName');
              final thumbTask = await thumbRef.putFile(customFile, SettableMetadata(contentType: 'image/jpeg', cacheControl: 'public, max-age=31536000'));
              return await thumbTask.ref.getDownloadURL();
            } catch (e) {
              try {
                final fallbackRef = FirebaseStorage.instance.ref().child('reels_covers/$thumbFileName');
                final thumbTask = await fallbackRef.putFile(File(coverToUpload), SettableMetadata(contentType: 'image/jpeg', cacheControl: 'public, max-age=31536000'));
                return await thumbTask.ref.getDownloadURL();
              } catch (_) {
                return null;
              }
            }
          }
          return null;
        }();

        final results = await Future.wait([videoUploadFuture, thumbUploadFuture]);
        uploadedMediaUrl = results[0] ?? actualPathToUpload;
        thumbUrl = results[1];
      } catch (e) {
        debugPrint("Background upload exception: $e");
      }
    }

    await NotificationService().showUploadProgressNotification(
      id: notifId,
      title: 'Uploading Reel...',
      progress: 90,
    );

    String finalCaption = captionText.isNotEmpty
        ? captionText
        : (isVideo ? 'My new Reel 🔥 #balt' : 'My new Post 📸 #balt');

    if (isDealEnabled && selectedDeal != null) {
      final dealJsonStr = jsonEncode(selectedDeal);
      finalCaption += ' ||DEAL_DATA:$dealJsonStr||';
    }

    final bool hasAudio = (audioUrl != null && audioUrl.isNotEmpty) ||
        (audioPath != null && audioPath.isNotEmpty) ||
        (audioClips != null && audioClips.isNotEmpty);

    final String? effectiveMusicName = !isVideo
        ? (hasAudio ? (audioTitle ?? 'Original Audio') : null)
        : (audioTitle ?? (hasAudio ? 'Original Audio' : 'Original Sound - $currentShopName'));

    final String myShopEmail = prefs.getString('userEmail') ?? '';
    final bool isMultiClip = (videoClips != null && videoClips.length > 1) || (actualPathToUpload.isNotEmpty && actualPathToUpload.endsWith('.mp4'));
    final bool effectiveIsReel = isVideo || isMultiClip;
    final newFeedItem = {
      'id': feedItemId,
      'type': effectiveIsReel ? 'REEL' : 'POST',
      'videoUrl': effectiveIsReel ? uploadedMediaUrl : null,
      'localVideoPath': effectiveIsReel ? (actualPathToUpload.isNotEmpty ? actualPathToUpload : uploadedMediaUrl) : null,
      'localImagePath': effectiveIsReel ? null : actualPathToUpload,
      'imageUrl': effectiveIsReel ? ((thumbUrl != null && thumbUrl.isNotEmpty) ? thumbUrl : (customCoverPath ?? '')) : uploadedMediaUrl,
      'username': currentShopName,
      'userName': currentShopName,
      'email': myShopEmail,
      'productAgentName': currentShopName,
      'caption': finalCaption,
      'musicName': effectiveMusicName,
      'audioUrl': audioUrl ?? audioPath,
      'audioPath': audioPath ?? audioUrl,
      'filterName': filterName,
      'videoClips': videoClips,
      'textClips': textClips,
      'audioClips': audioClips,
      'stickers': stickers,
      'trimStartMs': trimStartMs,
      'trimEndMs': trimEndMs,
      'isMuted': isMuted,
      'alsoShareToFeed': alsoShareToFeed,
      'likes': '0',
      'comments': '0',
      'shares': '0',
      'isLiked': false,
      'userPhoto': currentUserPhoto,
      'coverImage': prefs.getString('shopCoverImage') ?? '',
      'shopCoverImage': prefs.getString('shopCoverImage') ?? '',
      'location': selectedLocation,
      if (isDealEnabled && selectedDeal != null) 'dealTitle': selectedDeal['title'],
      if (isDealEnabled && selectedDeal != null) 'dealDescription': selectedDeal['description'],
      if (isDealEnabled && selectedDeal != null) 'dealPrice': selectedDeal['price'],
      if (isDealEnabled && selectedDeal != null) 'dealExpiry': selectedDeal['dealExpiry'],
      if (isDealEnabled && selectedDeal != null) 'buyProduct': selectedDeal['buyProduct'],
      if (isDealEnabled && selectedDeal != null) 'getProduct': selectedDeal['getProduct'],
    };

    // POST metadata to API server
    try {
      final shareUrl = '${ApiConfig.baseUrl}/user/share-reel';
      final response = await http.post(
        Uri.parse(shareUrl),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(newFeedItem),
      );
      if (response.statusCode == 200 || response.statusCode == 201) {
        try {
          final resData = jsonDecode(response.body);
          if (resData is Map) {
            final serverId = resData['id'] ?? resData['reel']?['id'] ?? resData['reelId'];
            if (serverId != null) {
              newFeedItem['id'] = serverId;
            }
          }
        } catch (_) {}
      }
    } catch (e) {
      debugPrint("API share error: $e");
    }

    // Save/update to SharedPreferences local persistence
    try {
      final savedReels = prefs.getStringList('local_shared_reels') ?? [];
      final List<String> updated = [];
      bool replaced = false;
      for (final s in savedReels) {
        try {
          final decoded = jsonDecode(s);
          if (decoded is Map && decoded['id'] == feedItemId) {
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

    // CLEANUP ALL LOCAL VIDEO FILES, CAMERA RECORDINGS & CLIPS AFTER PUBLISHING
    void safeDeleteFile(String? pathStr) {
      if (pathStr == null || pathStr.trim().isEmpty) return;
      final trimmed = pathStr.trim();
      if (trimmed.startsWith('http')) return;
      if (trimmed == actualPathToUpload || trimmed == mediaPath) return; // Never delete active upload media
      try {
        final f = File(trimmed);
        if (f.existsSync()) {
          f.deleteSync();
          debugPrint("LOGCAT_DEBUG: [Cleanup] Successfully deleted file: $trimmed");
        }
      } catch (e) {
        debugPrint("LOGCAT_DEBUG: [Cleanup] Error deleting file $trimmed: $e");
      }
    }

    try {
      // Keep compiled mediaPath intact for immediate local playback and gallery
      safeDeleteFile(customCoverPath);

      if (videoClips != null) {
        for (final clip in videoClips) {
          safeDeleteFile(clip['mediaPath']?.toString());
          safeDeleteFile(clip['localPath']?.toString());
          safeDeleteFile(clip['rawPath']?.toString());
          safeDeleteFile(clip['mockUrl']?.toString());
        }
      }

      if (audioClips != null) {
        for (final ac in audioClips) {
          safeDeleteFile(ac['localPath']?.toString());
          safeDeleteFile(ac['audioPath']?.toString());
        }
      }
      safeDeleteFile(audioPath);

      // Clean entire private reels cache directory
      try {
        final tempDir = await getTemporaryDirectory();
        final privateDir = Directory('${tempDir.path}/.balt_private_reels');
        if (privateDir.existsSync()) {
          final list = privateDir.listSync();
          for (final entity in list) {
            if (entity is File && !entity.path.endsWith('.nomedia')) {
              try {
                entity.deleteSync();
              } catch (_) {}
            }
          }
        }
      } catch (_) {}

      // Sweep public Movies & DCIM directories for any leftover raw camera clips
      try {
        final List<String> publicFolders = [
          '/storage/emulated/0/Movies',
          '/storage/emulated/0/DCIM/Camera',
          '/storage/emulated/0/DCIM',
        ];
        for (final folderPath in publicFolders) {
          final dir = Directory(folderPath);
          if (dir.existsSync()) {
            final entities = dir.listSync();
            for (final entity in entities) {
              if (entity is File && (entity.path.endsWith('.mp4') || entity.path.endsWith('.tmp') || entity.path.endsWith('.temp'))) {
                final stat = entity.statSync();
                if (DateTime.now().difference(stat.modified).inMinutes < 15) {
                  try {
                    entity.deleteSync();
                    debugPrint("LOGCAT_DEBUG: [Cleanup] Swept leftover public video file: ${entity.path}");
                  } catch (_) {}
                }
              }
            }
          }
        }
      } catch (_) {}
      final checkFile = File(mediaPath);
      debugPrint("LOGCAT_DEBUG: [Cleanup Verification] Does video file exist after publish? ${checkFile.existsSync()} (Path: $mediaPath)");
    } catch (e) {
      debugPrint("LOGCAT_DEBUG: [Cleanup] Error in post-publish deletion: $e");
    }

    // Show Instagram-style complete push notification
    await NotificationService().showUploadCompleteNotification(
      id: notifId,
      title: 'Upload Complete! 🎉',
      body: 'Your reel is now live on Balt.',
      thumbnailPath: customCoverPath,
    );

    // Notify HomeScreen to show newly published reel
    HomeScreen.newPostNotifier.value = newFeedItem;
  }

  Future<void> _onSaveDraftPressed() async {
    try {
      final directory = await getApplicationDocumentsDirectory();
      final file = File('${directory.path}/drafts.json');

      List<dynamic> drafts = [];
      if (file.existsSync()) {
        final content = file.readAsStringSync();
        if (content.isNotEmpty) {
          drafts = json.decode(content);
        }
      }

      final draftMap = {
        'id': 'draft_${DateTime.now().millisecondsSinceEpoch}',
        'isVideo': widget.isVideo,
        'mediaPath': widget.mediaPath,
        'selectedFilterName': widget.filterName,
        'isMuted': widget.isMuted,
        'videoClips': widget.videoClips ?? [],
        'audioClips': widget.audioClips ?? [],
        'textClips': widget.textClips ?? [],
        'stickers': widget.stickers ?? [],
        'dateCreated': DateTime.now().toIso8601String(),
      };

      drafts.insert(0, draftMap);
      await file.writeAsString(json.encode(drafts));
      debugPrint("Draft successfully saved to drafts.json from PublishReelScreen!");

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Saved to drafts'),
            backgroundColor: Color(0xFF2C2C2E),
          ),
        );
      }
    } catch (e) {
      debugPrint("Error saving draft: $e");
    }

    if (mounted) {
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
  }

  Widget _buildFallbackThumbnail() {
    if (_customCoverPath != null && _customCoverPath!.isNotEmpty) {
      return _customCoverPath!.startsWith('http')
          ? Image.network(_customCoverPath!, fit: BoxFit.contain)
          : Image.file(File(_customCoverPath!), fit: BoxFit.contain);
    }
    if (_thumbnailBytes != null && _thumbnailBytes!.isNotEmpty) {
      return Image.memory(_thumbnailBytes!, fit: BoxFit.contain);
    }
    if (_videoClipsData.isNotEmpty && _videoClipsData.first['thumbnailBytes'] != null) {
      final tb = _videoClipsData.first['thumbnailBytes'];
      if (tb is Uint8List && tb.isNotEmpty) {
        return Image.memory(tb, fit: BoxFit.contain);
      }
    }
    String? firstClipPath;
    if (_videoClipsData.isNotEmpty) {
      firstClipPath = _videoClipsData.first['mediaPath']?.toString() ?? _videoClipsData.first['mockUrl']?.toString();
    }
    if (firstClipPath == null || firstClipPath.isEmpty) {
      firstClipPath = widget.mediaPath;
    }

    final bool isFile = firstClipPath.isNotEmpty && File(firstClipPath).existsSync();
    final bool hasImage = isFile &&
        (firstClipPath.endsWith('.jpg') || firstClipPath.endsWith('.jpeg') || firstClipPath.endsWith('.png') || firstClipPath.endsWith('.webp'));

    if (hasImage) {
      return Image.file(File(firstClipPath), fit: BoxFit.contain);
    }
    if (firstClipPath.startsWith('http')) {
      return Image.network(firstClipPath, fit: BoxFit.contain, errorBuilder: (_, __, ___) => Container(color: Colors.black));
    }

    return Container(
      color: const Color(0xFF1E1E1E),
      child: const Center(
        child: Icon(Icons.video_library_rounded, color: Colors.white24, size: 48),
      ),
    );
  }

  ColorFilter? _getFilterByName(String? name) {
    if (name == null || name == 'Normal' || name == 'No effect') return null;
    final n = name.toLowerCase();
    if (n.contains('aqua') || n.contains('glitter')) {
      return const ColorFilter.mode(Color(0x4400BFFF), BlendMode.color);
    } else if (n.contains('tiny') || n.contains('army')) {
      return const ColorFilter.mode(Color(0x330000FF), BlendMode.color);
    } else if (n.contains('fisheye')) {
      return const ColorFilter.mode(Color(0x3300E5FF), BlendMode.color);
    } else if (n.contains('bloom')) {
      return const ColorFilter.mode(Color(0x44FF1493), BlendMode.color);
    } else if (n.contains('black') || n.contains('mono') || n.contains('bw')) {
      return const ColorFilter.matrix(<double>[
        0.33, 0.59, 0.11, 0.0, 0.0,
        0.33, 0.59, 0.11, 0.0, 0.0,
        0.33, 0.59, 0.11, 0.0, 0.0,
        0.0,  0.0,  0.0,  1.0, 0.0,
      ]);
    } else if (n.contains('dazzling') || n.contains('sepia') || n.contains('warm') || n.contains('classic')) {
      return const ColorFilter.matrix(<double>[
        0.393, 0.769, 0.189, 0.0, 0.0,
        0.349, 0.686, 0.168, 0.0, 0.0,
        0.272, 0.534, 0.131, 0.0, 0.0,
        0.0,   0.0,   0.0,   1.0, 0.0,
      ]);
    } else if (n.contains('summer') || n.contains('sun')) {
      return const ColorFilter.mode(Color(0x33FFA500), BlendMode.color);
    } else if (n.contains('twilight')) {
      return const ColorFilter.mode(Color(0x444B0082), BlendMode.color);
    } else if (n.contains('idyllic')) {
      return const ColorFilter.mode(Color(0x33FFB6C1), BlendMode.color);
    } else if (n.contains('flame') || n.contains('fire')) {
      return const ColorFilter.mode(Color(0x33FF4500), BlendMode.color);
    } else if (n.contains('vintage')) {
      return const ColorFilter.matrix(<double>[
        0.9, 0.0, 0.0, 0.0, 0.0,
        0.0, 0.8, 0.0, 0.0, 0.0,
        0.0, 0.0, 0.5, 0.0, 0.0,
        0.0, 0.0, 0.0, 1.0, 0.0,
      ]);
    } else if (n.contains('neon')) {
      return const ColorFilter.mode(Color(0x3300FFFF), BlendMode.color);
    } else if (n.contains('cyberpunk')) {
      return const ColorFilter.mode(Color(0x339400D3), BlendMode.color);
    } else if (n.contains('golden')) {
      return const ColorFilter.mode(Color(0x33FF8C00), BlendMode.color);
    }
    return const ColorFilter.matrix(<double>[
      0.393, 0.769, 0.189, 0.0, 0.0,
      0.349, 0.686, 0.168, 0.0, 0.0,
      0.272, 0.534, 0.131, 0.0, 0.0,
      0.0,   0.0,   0.0,   1.0, 0.0,
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final bool isBackgroundProcessing = widget.isVideo && 
        backgroundExportNotifier.value == null && 
        (widget.mediaPath.isNotEmpty && !File(widget.mediaPath).existsSync());
    final clipData = _videoClipsData.isNotEmpty ? _videoClipsData[_currentClipIndex] : null;
    final isFitMode = clipData?['isFitMode'] == true;
    final activeFilterName = clipData?['filterName'] ?? widget.filterName;

    Widget previewMedia;
    if (!_isPreviewPlaying) {
      previewMedia = _buildFallbackThumbnail();
    } else {
      if (widget.isVideo) {
        previewMedia = ValueListenableBuilder<VideoPlayerController?>(
          valueListenable: _segmentPlayer.activeControllerNotifier,
          builder: (context, activeCtrl, _) {
            if (activeCtrl != null && activeCtrl.value.isInitialized) {
              return FittedBox(
                fit: isFitMode ? BoxFit.contain : BoxFit.contain,
                child: SizedBox(
                  width: activeCtrl.value.size.width > 0 ? activeCtrl.value.size.width : 1080,
                  height: activeCtrl.value.size.height > 0 ? activeCtrl.value.size.height : 1920,
                  child: VideoPlayer(activeCtrl),
                ),
              );
            }
            return _buildFallbackThumbnail();
          },
        );
      } else {
        previewMedia = _buildFallbackThumbnail();
      }
    }

    final filter = _getFilterByName(activeFilterName);
    if (filter != null) {
      previewMedia = ColorFiltered(
        colorFilter: filter,
        child: previewMedia,
      );
    }

    final double clipScale = (clipData?['scale'] as num?)?.toDouble() ?? 1.0;
    final double clipRotation = (clipData?['rotation'] as num?)?.toDouble() ?? 0.0;
    final double clipOffsetX = (clipData?['offsetX'] as num?)?.toDouble() ?? 0.0;
    final double clipOffsetY = (clipData?['offsetY'] as num?)?.toDouble() ?? 0.0;

    if (!_isCompiledVideoLoaded && (clipScale != 1.0 || clipRotation != 0.0 || clipOffsetX != 0.0 || clipOffsetY != 0.0)) {
      previewMedia = Transform(
        alignment: Alignment.center,
        transform: Matrix4.identity()
          ..translate(clipOffsetX * (160.0 / 360.0), clipOffsetY * (284.0 / 640.0))
          ..scale(clipScale)
          ..rotateZ(clipRotation),
        child: previewMedia,
      );
    }

    Widget thumbnailWidget = Stack(
      fit: StackFit.expand,
      children: [
        previewMedia,
        if (!_isVideoInitialized && isBackgroundProcessing && _customCoverPath == null)
          Center(
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.black45,
                shape: BoxShape.circle,
              ),
              child: const SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(color: Colors.white70, strokeWidth: 2),
              ),
            ),
          ),
        if (widget.textClips != null && widget.textClips!.isNotEmpty)
          for (final tc in widget.textClips!)
            Positioned(
              left: (tc['positionDx'] as num? ?? 0.3).toDouble() * 160,
              top: (tc['positionDy'] as num? ?? 0.4).toDouble() * 284,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                decoration: BoxDecoration(
                  color: tc['hasBackground'] == true
                      ? (tc['color'] != null ? Color(tc['color'] as int) : Colors.black)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  tc['text']?.toString() ?? '',
                  style: TextStyle(
                    color: tc['hasBackground'] == true
                        ? Colors.black
                        : (tc['color'] != null ? Color(tc['color'] as int) : Colors.white),
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
        if (widget.stickers != null && widget.stickers!.isNotEmpty)
          for (int i = 0; i < widget.stickers!.length; i++)
            Positioned(
              left: 20.0 + (i * 20),
              top: 60.0 + (i * 20),
              child: Text(
                widget.stickers![i],
                style: const TextStyle(fontSize: 24),
              ),
            ),
      ],
    );

    return Scaffold(
      backgroundColor: const Color(0xFF121418), // Dark Instagram background
      appBar: AppBar(
        backgroundColor: const Color(0xFF121418),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white, size: 24),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          widget.isVideo ? 'New reel' : 'New post',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 12),

                    // Top Media Thumbnail Card (Always static cover, taps to open dedicated video preview screen)
                    Center(
                      child: GestureDetector(
                        onTap: _openVideoPreviewScreen,
                        child: Stack(
                          alignment: Alignment.bottomCenter,
                          children: [
                            Container(
                              width: 160,
                              height: 284,
                              decoration: BoxDecoration(
                                color: Colors.black,
                                borderRadius: BorderRadius.circular(20),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withOpacity(0.4),
                                    blurRadius: 10,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(20),
                                child: thumbnailWidget,
                              ),
                            ),
                            Positioned.fill(
                              child: Center(
                                child: Container(
                                  width: 48,
                                  height: 48,
                                  decoration: BoxDecoration(
                                    color: Colors.black.withOpacity(0.65),
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 30),
                                ),
                              ),
                            ),
                            Positioned(
                              bottom: 12,
                              child: GestureDetector(
                                onTap: () async {
                                  final result = await Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => EditCoverScreen(
                                        videoPath: widget.mediaPath,
                                        currentCoverPath: _customCoverPath,
                                      ),
                                    ),
                                  );
                                  if (result != null && result.toString().isNotEmpty) {
                                    setState(() {
                                      _customCoverPath = result.toString();
                                    });
                                  }
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withOpacity(0.75),
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(color: Colors.white24, width: 0.8),
                                  ),
                                  child: const Text(
                                    'Edit cover',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(height: 24),

                    // Write Caption Text Field
                    TextField(
                      controller: _captionController,
                      maxLines: 4,
                      minLines: 2,
                      style: const TextStyle(color: Colors.white, fontSize: 15),
                      decoration: const InputDecoration(
                        hintText: 'Write a caption and add hashtags...',
                        hintStyle: TextStyle(color: Colors.white38, fontSize: 15),
                        border: InputBorder.none,
                      ),
                    ),

                    const SizedBox(height: 12),

                    // Quick Action Chips (# Hashtags)
                    Row(
                      children: [
                        _buildQuickChip('# Hashtags', Icons.tag, onTap: _addHashtagPrompt),
                      ],
                    ),

                    const SizedBox(height: 16),

                    if (!widget.isVideo && widget.audioTitle != null && widget.audioTitle!.isNotEmpty) ...[
                      _buildOptionRow(
                        icon: Icons.music_note_rounded,
                        title: 'Audio: ${widget.audioTitle}',
                        onTap: () {},
                      ),
                      const SizedBox(height: 12),
                    ],

                    // List Options (Add location)
                    _buildOptionRow(
                      icon: Icons.location_on_outlined,
                      title: 'Add location',
                      onTap: () {},
                    ),

                    const SizedBox(height: 12),

                    // Enable / Disable Deal Switch Row
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1C1C1E),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.local_offer_outlined, color: Colors.white, size: 24),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Text(
                                  _isDealEnabled
                                      ? (_selectedDeal == null ? 'Deal Enabled (Tap to setup)' : 'Deal: ${_selectedDeal!['title']}')
                                      : 'Add deal',
                                  style: TextStyle(
                                    color: _isDealEnabled ? Colors.white : Colors.white70,
                                    fontSize: 16,
                                    fontWeight: _isDealEnabled ? FontWeight.bold : FontWeight.normal,
                                  ),
                                ),
                              ),
                              Switch(
                                value: _isDealEnabled,
                                activeColor: const Color(0xFF007AFF),
                                onChanged: (value) {
                                  setState(() {
                                    _isDealEnabled = value;
                                    if (value && _selectedDeal == null) {
                                      _showAddDealModal();
                                    }
                                  });
                                },
                              ),
                            ],
                          ),
                          if (_isDealEnabled) ...[
                            const Divider(color: Colors.white12, height: 1),
                            InkWell(
                              onTap: _showAddDealModal,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(vertical: 10),
                                child: Row(
                                  children: [
                                    Text(
                                      _selectedDeal == null ? 'Setup Deal Offer Details' : 'Edit Deal Offer Details',
                                      style: const TextStyle(color: Color(0xFF007AFF), fontSize: 14, fontWeight: FontWeight.bold),
                                    ),
                                    const Spacer(),
                                    const Icon(Icons.chevron_right, color: Colors.white54, size: 20),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),

                    const SizedBox(height: 12),

                    // Suggested Location Chips
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: _suggestedLocations.map((loc) {
                          final isSelected = _selectedLocation == loc;
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: Text(loc),
                              selected: isSelected,
                              onSelected: (selected) {
                                setState(() {
                                  _selectedLocation = selected ? loc : null;
                                });
                              },
                              backgroundColor: const Color(0xFF262626),
                              selectedColor: const Color(0xFF007AFF),
                              labelStyle: TextStyle(
                                color: isSelected ? Colors.white : Colors.white70,
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                                side: BorderSide.none,
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),

                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),

            // Bottom Action Buttons (Save draft | Share)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: const BoxDecoration(
                color: Color(0xFF121418),
                border: Border(top: BorderSide(color: Colors.white10)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      // Save draft button
                      Expanded(
                        child: SizedBox(
                          height: 48,
                          child: ElevatedButton(
                            onPressed: _isPublishing ? null : _onSaveDraftPressed,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF2C2C2E),
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: const Text(
                              'Save draft',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),

                      // Share button
                      Expanded(
                        child: SizedBox(
                          height: 48,
                          child: ElevatedButton(
                            onPressed: _isPublishing ? null : _onSharePressed,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF007AFF),
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: const Text(
                              'Share',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Learn more about Reels.',
                    style: TextStyle(
                      color: Color(0xFF007AFF),
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickChip(String label, IconData icon, {required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: const Color(0xFF262626),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: Colors.white, size: 16),
            const SizedBox(width: 6),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOptionRow({
    required IconData icon,
    required String title,
    required VoidCallback onTap,
  }) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      onTap: onTap,
      leading: Icon(icon, color: Colors.white, size: 24),
      title: Text(
        title,
        style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w500),
      ),
      trailing: const Icon(Icons.chevron_right, color: Colors.white38, size: 22),
    );
  }
}

class EditCoverScreen extends StatefulWidget {
  final String videoPath;
  final String? currentCoverPath;

  const EditCoverScreen({
    Key? key,
    required this.videoPath,
    this.currentCoverPath,
  }) : super(key: key);

  @override
  State<EditCoverScreen> createState() => _EditCoverScreenState();
}

class _EditCoverScreenState extends State<EditCoverScreen> {
  String? _selectedCoverPath;
  VideoPlayerController? _videoController;
  List<Uint8List> _videoFrameThumbnails = [];
  bool _isLoadingFrames = false;
  int _selectedFrameIndex = 0;
  double _scrubValue = 0.0;

  @override
  void initState() {
    super.initState();
    _selectedCoverPath = widget.currentCoverPath;
    if (widget.videoPath.isNotEmpty) {
      _initVideoPlayer();
    }
  }

  Future<void> _initVideoPlayer() async {
    try {
      if (widget.videoPath.startsWith('http')) {
        _videoController = VideoPlayerController.networkUrl(Uri.parse(widget.videoPath));
      } else {
        _videoController = VideoPlayerController.file(File(widget.videoPath));
      }
      await _videoController!.initialize();
      await _videoController!.pause();
      setState(() {});
      _generateVideoFrames();
    } catch (e) {
      debugPrint('Video init error: $e');
    }
  }

  Future<void> _generateVideoFrames() async {
    if (widget.videoPath.isEmpty || widget.videoPath.startsWith('http')) return;
    setState(() => _isLoadingFrames = true);
    try {
      final tempDir = await getTemporaryDirectory();
      final List<Uint8List> frames = [];

      int durationMs = 5000;
      if (_videoController != null && _videoController!.value.isInitialized) {
        durationMs = _videoController!.value.duration.inMilliseconds;
      }
      if (durationMs <= 0) durationMs = 5000;

      final int frameCount = 6;
      final double step = durationMs / frameCount;

      for (int i = 0; i < frameCount; i++) {
        final double sec = (i * step) / 1000.0;
        final outPath = '${tempDir.path}/frame_$i.jpg';
        final command = '-ss ${sec.toStringAsFixed(2)} -i "${widget.videoPath}" -vframes 1 -q:v 2 "$outPath" -y';
        final session = await FFmpegKit.execute(command);
        final returnCode = await session.getReturnCode();
        if (returnCode != null && ReturnCode.isSuccess(returnCode)) {
          final f = File(outPath);
          if (f.existsSync()) {
            frames.add(await f.readAsBytes());
          }
        }
      }

      if (mounted) {
        setState(() {
          _videoFrameThumbnails = frames;
          _isLoadingFrames = false;
        });
      }
    } catch (e) {
      debugPrint('Error generating frames: $e');
      if (mounted) setState(() => _isLoadingFrames = false);
    }
  }

  void _onFrameTap(int index) async {
    if (_videoFrameThumbnails.isEmpty) return;
    final int totalMs = _videoController?.value.duration.inMilliseconds ?? 5000;
    final double step = totalMs / _videoFrameThumbnails.length;
    final int targetMs = (index * step).round();

    if (_videoController != null && _videoController!.value.isInitialized) {
      await _videoController!.seekTo(Duration(milliseconds: targetMs));
      await _videoController!.pause();
    }

    try {
      final tempDir = await getTemporaryDirectory();
      final file = File('${tempDir.path}/selected_cover_$index.jpg');
      await file.writeAsBytes(_videoFrameThumbnails[index]);
      setState(() {
        _selectedFrameIndex = index;
        _scrubValue = index / (_videoFrameThumbnails.length - 1);
        _selectedCoverPath = file.path;
      });
    } catch (e) {
      debugPrint("Error selecting frame: $e");
    }
  }

  void _onScrubChange(double value) async {
    if (_videoController == null || !_videoController!.value.isInitialized) return;
    final int totalMs = _videoController!.value.duration.inMilliseconds;
    final int targetMs = (value * totalMs).round();

    await _videoController!.seekTo(Duration(milliseconds: targetMs));
    await _videoController!.pause();

    int frameIdx = 0;
    if (_videoFrameThumbnails.isNotEmpty) {
      frameIdx = (value * (_videoFrameThumbnails.length - 1)).round().clamp(0, _videoFrameThumbnails.length - 1);
    }

    try {
      final tempDir = await getTemporaryDirectory();
      final outPath = '${tempDir.path}/selected_scrub_cover.jpg';
      final command = '-ss ${(targetMs / 1000.0).toStringAsFixed(2)} -i "${widget.videoPath}" -vframes 1 -q:v 2 "$outPath" -y';
      final session = await FFmpegKit.execute(command);
      final returnCode = await session.getReturnCode();
      if (returnCode != null && ReturnCode.isSuccess(returnCode)) {
        final f = File(outPath);
        if (f.existsSync()) {
          setState(() {
            _scrubValue = value;
            _selectedFrameIndex = frameIdx;
            _selectedCoverPath = f.path;
          });
          return;
        }
      }
    } catch (_) {}

    setState(() {
      _scrubValue = value;
      _selectedFrameIndex = frameIdx;
    });
  }

  Future<void> _pickFromCameraRoll() async {
    try {
      final picker = ImagePicker();
      final XFile? image = await picker.pickImage(source: ImageSource.gallery);
      if (image != null) {
        setState(() {
          _selectedCoverPath = image.path;
        });
      }
    } catch (e) {
      debugPrint('Pick cover error: $e');
    }
  }

  @override
  void dispose() {
    _videoController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF121418),
      appBar: AppBar(
        backgroundColor: const Color(0xFF121418),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Edit cover',
          style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context, _selectedCoverPath);
            },
            child: const Text(
              'Done',
              style: TextStyle(color: Color(0xFF3897F0), fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Text(
                'Select a cover image from your video or camera roll.',
                style: TextStyle(color: Colors.white70, fontSize: 13),
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 12),

            // Main Preview Box
            Expanded(
              child: Center(
                child: Container(
                  width: 220,
                  height: 360,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: const Color(0xFF262626),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: _selectedCoverPath != null && _selectedCoverPath!.isNotEmpty
                      ? (_selectedCoverPath!.startsWith('http')
                          ? Image.network(_selectedCoverPath!, fit: BoxFit.contain)
                          : Image.file(File(_selectedCoverPath!), fit: BoxFit.contain))
                      : (_videoController != null && _videoController!.value.isInitialized
                          ? AspectRatio(
                              aspectRatio: _videoController!.value.aspectRatio,
                              child: VideoPlayer(_videoController!),
                            )
                          : const Center(child: CircularProgressIndicator(color: Color(0xFFE9610B)))),
                ),
              ),
            ),

            const SizedBox(height: 16),

            // Filmstrip Video Seeking & Frame Selector Bar
            if (_isLoadingFrames)
              const SizedBox(
                height: 70,
                child: Center(child: CircularProgressIndicator(color: Color(0xFFE9610B))),
              )
            else if (_videoFrameThumbnails.isNotEmpty)
              Column(
                children: [
                  // Frame thumbnails filmstrip bar with active blue border highlight
                  SizedBox(
                    height: 64,
                    child: ListView.builder(
                      scrollDirection: Axis.horizontal,
                      shrinkWrap: true,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemCount: _videoFrameThumbnails.length,
                      itemBuilder: (context, index) {
                        final bytes = _videoFrameThumbnails[index];
                        final isSelected = _selectedFrameIndex == index;

                        return GestureDetector(
                          onTap: () => _onFrameTap(index),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 150),
                            margin: const EdgeInsets.symmetric(horizontal: 3),
                            width: 48,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: isSelected ? const Color(0xFF3897F0) : Colors.transparent,
                                width: isSelected ? 3 : 0,
                              ),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: Image.memory(bytes, fit: BoxFit.cover),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 8),

                  // Video Scrubber Slider for continuous frame seeking
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: SliderTheme(
                      data: SliderThemeData(
                        trackHeight: 3,
                        activeTrackColor: const Color(0xFF3897F0),
                        inactiveTrackColor: Colors.white24,
                        thumbColor: const Color(0xFF3897F0),
                        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                        overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
                      ),
                      child: Slider(
                        value: _scrubValue.clamp(0.0, 1.0),
                        onChanged: _onScrubChange,
                      ),
                    ),
                  ),
                ],
              ),

            const SizedBox(height: 12),

            // "Add from camera roll" button
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              child: SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF3897F0),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: _pickFromCameraRoll,
                  child: const Text(
                    'Add from camera roll',
                    style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ReelVideoPreviewScreen extends StatefulWidget {
  final String mediaPath;
  final bool isVideo;
  final String? filterName;
  final String? audioTitle;
  final String? audioUrl;
  final String? audioPath;
  final List<Map<String, dynamic>>? videoClips;
  final List<Map<String, dynamic>>? textClips;
  final List<Map<String, dynamic>>? audioClips;
  final List<String>? stickers;
  final int trimStartMs;
  final int trimEndMs;
  final bool isMuted;
  final double videoVolume;
  final double musicVolume;

  const ReelVideoPreviewScreen({
    super.key,
    required this.mediaPath,
    required this.isVideo,
    this.filterName,
    this.audioTitle,
    this.audioUrl,
    this.audioPath,
    this.videoClips,
    this.textClips,
    this.audioClips,
    this.stickers,
    this.trimStartMs = 0,
    this.trimEndMs = 0,
    this.isMuted = false,
    this.videoVolume = 1.0,
    this.musicVolume = 1.0,
  });

  @override
  State<ReelVideoPreviewScreen> createState() => _ReelVideoPreviewScreenState();
}

class _ReelVideoPreviewScreenState extends State<ReelVideoPreviewScreen> with SingleTickerProviderStateMixin {
  final SegmentPlaybackManager _segmentPlayer = SegmentPlaybackManager();
  AudioPlayer? _previewAudioPlayer;
  List<AudioPlayer> _audioPlayersList = [];
  List<Map<String, dynamic>> _audioClipsData = [];
  List<Map<String, dynamic>> _videoClipsData = [];

  bool _isPlaying = true;
  bool _isCompleted = false;
  bool _showControls = true;
  bool _isDisposed = false;
  final List<StreamSubscription> _audioSubscriptions = [];
  Timer? _hideControlsTimer;
  Duration _currentPosition = Duration.zero;
  Duration _totalDuration = const Duration(seconds: 15);
  Timer? _progressTimer;

  bool _isWaitingForNextPortion = false;
  int _waitingPortionIndex = -1;

  bool _isClipReady(int index) {
    if (index < 0 || index >= _videoClipsData.length) return false;
    final clip = _videoClipsData[index];
    if (clip['isVideo'] != true) {
      return true;
    }
    final readySegments = RenderManager.instance.readySegments;
    if (index < readySegments.length && readySegments[index] != null && File(readySegments[index]!).existsSync()) {
      return true;
    }
    final segmentPath = _segmentPlayer.getSegmentPath(index);
    if (segmentPath != null && File(segmentPath).existsSync()) {
      return true;
    }
    final mediaPath = clip['mediaPath']?.toString();
    if (mediaPath != null && mediaPath.isNotEmpty && File(mediaPath).existsSync()) {
      return true;
    }
    return false;
  }

  void _onSegmentsReadyUpdated() {
    if (_isDisposed || !mounted || _isCompleted) return;
    for (int i = 0; i < _videoClipsData.length; i++) {
      if (_videoClipsData[i]['isVideo'] == true && _isClipReady(i)) {
        _segmentPlayer.preloadSegment(i);
      }
    }
    setState(() {});
    if (_isWaitingForNextPortion && _waitingPortionIndex >= 0) {
      if (_isClipReady(_waitingPortionIndex)) {
        final targetIndex = _waitingPortionIndex;
        debugPrint('[ReelPreviewLogcat] Portion $targetIndex is now ready! Resuming audio and video at ${_currentPosition.inMilliseconds}ms');
        _isWaitingForNextPortion = false;
        _waitingPortionIndex = -1;

        if (_isPlaying && !_isCompleted) {
          if (_videoClipsData[targetIndex]['isVideo'] == true) {
            _segmentPlayer.seekToSegmentAndOffset(targetIndex, 0, globalTargetMs: _currentPosition.inMilliseconds);
            _segmentPlayer.play();
          }

          final int audioTargetMs = widget.trimStartMs + _currentPosition.inMilliseconds;
          _previewAudioPlayer?.seek(Duration(milliseconds: audioTargetMs)).then((_) {
            if (_isPlaying && !_isWaitingForNextPortion && !_isCompleted) _previewAudioPlayer?.resume();
          });
          for (final p in _audioPlayersList) {
            p.seek(Duration(milliseconds: audioTargetMs)).then((_) {
              if (_isPlaying && !_isWaitingForNextPortion && !_isCompleted) p.resume();
            });
          }
        }
      }
    }
  }

  bool get _isActuallyVideo {
    if (!widget.isVideo) return false;
    if (_videoClipsData.isNotEmpty) {
      return _videoClipsData.any((c) {
        final isVid = c['isVideo'] == true;
        final path = (c['mediaPath'] ?? c['mockUrl'] ?? '').toString().toLowerCase();
        final isImg = path.endsWith('.jpg') || path.endsWith('.jpeg') || path.endsWith('.png') || path.endsWith('.webp');
        return isVid || (!isImg && path.isNotEmpty && (path.endsWith('.mp4') || path.endsWith('.mov') || path.endsWith('.mkv')));
      });
    }
    final path = widget.mediaPath.toLowerCase();
    final isImg = path.endsWith('.jpg') || path.endsWith('.jpeg') || path.endsWith('.png') || path.endsWith('.webp');
    return !isImg && (path.endsWith('.mp4') || path.endsWith('.mov') || (path.isNotEmpty && !path.startsWith('http')));
  }

  int _getClipDurationMs(int index) {
    if (index < 0 || index >= _videoClipsData.length) return 5000;
    final c = _videoClipsData[index];
    final start = (c['trimStartMs'] as num?)?.toInt() ?? 0;
    final end = (c['trimEndMs'] as num?)?.toInt() ?? ((c['sourceDurationMs'] as num?)?.toInt() ?? 5000);
    final speed = (c['speed'] as num?)?.toDouble() ?? 1.0;
    final clipDur = ((end - start) / (speed > 0 ? speed : 1.0)).round();
    return clipDur > 0 ? clipDur : 1000;
  }

  @override
  void initState() {
    super.initState();
    debugPrint('====================================================');
    debugPrint('[ReelPreviewLogcat] ReelVideoPreviewScreen.initState');
    debugPrint('[ReelPreviewLogcat] mediaPath: ${widget.mediaPath}');
    debugPrint('[ReelPreviewLogcat] isVideo widget prop: ${widget.isVideo}');
    debugPrint('[ReelPreviewLogcat] isActuallyVideo: $_isActuallyVideo');
    debugPrint('[ReelPreviewLogcat] audioTitle: ${widget.audioTitle}');
    debugPrint('[ReelPreviewLogcat] audioUrl: ${widget.audioUrl}');
    debugPrint('[ReelPreviewLogcat] audioPath: ${widget.audioPath}');
    debugPrint('[ReelPreviewLogcat] audioClips count: ${widget.audioClips?.length}');
    debugPrint('[ReelPreviewLogcat] trimStartMs: ${widget.trimStartMs}');
    debugPrint('====================================================');

    RenderManager.instance.readySegmentsNotifier.addListener(_onSegmentsReadyUpdated);
    RenderManager.instance.statusNotifier.addListener(_onSegmentsReadyUpdated);

    final rawClips = widget.videoClips;
    if (rawClips != null && rawClips.isNotEmpty) {
      _videoClipsData = List<Map<String, dynamic>>.from(rawClips);
      int totalMs = 0;
      for (final c in _videoClipsData) {
        final start = (c['trimStartMs'] as num?)?.toInt() ?? 0;
        final end = (c['trimEndMs'] as num?)?.toInt() ?? ((c['sourceDurationMs'] as num?)?.toInt() ?? 5000);
        final speed = (c['speed'] as num?)?.toDouble() ?? 1.0;
        final clipDur = ((end - start) / (speed > 0 ? speed : 1.0)).round();
        totalMs += clipDur > 0 ? clipDur : 1000;
      }
      if (totalMs > 0) {
        _totalDuration = Duration(milliseconds: totalMs);
      }
    } else {
      _totalDuration = const Duration(seconds: 15);
    }
    debugPrint('[ReelPreviewLogcat] Calculated _totalDuration: ${_totalDuration.inMilliseconds}ms');

    _initVideoPlayback();
    _initAudioPlayback();
    _startProgressTimer();
    _startHideControlsTimer();
  }

  Future<void> _initVideoPlayback() async {
    if (!_isActuallyVideo) {
      debugPrint('[ReelPreviewLogcat] Skipping _segmentPlayer initialization because item is an image reel.');
      return;
    }
    final totalClips = _videoClipsData.isNotEmpty ? _videoClipsData.length : 1;
    final readyList = RenderManager.instance.readySegments;
    final masterPath = RenderManager.instance.preparedFinalPath;

    final initialList = List<String?>.filled(totalClips, null);
    for (int i = 0; i < totalClips; i++) {
      final bool isClipVideo = i < _videoClipsData.length ? (_videoClipsData[i]['isVideo'] == true) : widget.isVideo;
      if (!isClipVideo) {
        initialList[i] = null; // Image clip
        continue;
      }
      if (i < readyList.length && readyList[i] != null && File(readyList[i]!).existsSync()) {
        initialList[i] = readyList[i];
      } else if (i < _videoClipsData.length && _videoClipsData[i]['mediaPath'] != null && File(_videoClipsData[i]['mediaPath']!).existsSync()) {
        initialList[i] = _videoClipsData[i]['mediaPath'];
      }
    }
    if (initialList[0] == null && widget.isVideo && widget.mediaPath.isNotEmpty && File(widget.mediaPath).existsSync()) {
      initialList[0] = widget.mediaPath;
    }

    final bool hasMusic = (widget.audioUrl != null && widget.audioUrl!.isNotEmpty) ||
        (widget.audioPath != null && widget.audioPath!.isNotEmpty) ||
        (widget.audioClips != null && widget.audioClips!.isNotEmpty) ||
        (widget.audioTitle != null && widget.audioTitle!.isNotEmpty);

    final double effectiveVideoVol = widget.isMuted ? 0.0 : widget.videoVolume;
    final double effectiveMusicVol = widget.musicVolume;

    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoAudioSync] PREVIEW");
    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoAudioSync] videoVolume = $effectiveVideoVol");
    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoAudioSync] musicVolume = $effectiveMusicVol");
    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoAudioSync] originalVideoAudio = ${effectiveVideoVol > 0 ? 'ENABLED' : 'DISABLED'}");
    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusic] SCREEN = PREVIEW");
    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusic] hasSelectedMusic = $hasMusic");
    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusic] videoVolume = $effectiveVideoVol");
    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusic] musicVolume = $effectiveMusicVol");
    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusic] trimStartMs = ${widget.trimStartMs}");
    if (widget.isVideo) {
      debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusic] Starting original video audio");
    }
    if (hasMusic) {
      debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusic] Starting selected music");
    }

    debugPrint('[ReelPreviewLogcat] Initializing _segmentPlayer with ${initialList.where((s) => s != null).length}/$totalClips video segments (hasMusic: $hasMusic)');
    debugPrint("LOGCAT_DEBUG_UPLOAD: [PendingVideoAudio] PREVIEW");
    debugPrint("LOGCAT_DEBUG_UPLOAD: [PendingVideoAudio] source = ${initialList[0] ?? widget.mediaPath}");
    debugPrint("LOGCAT_DEBUG_UPLOAD: [PendingVideoAudio] initialized = true");
    debugPrint("LOGCAT_DEBUG_UPLOAD: [PendingVideoAudio] volume = $effectiveVideoVol");
    debugPrint("LOGCAT_DEBUG_UPLOAD: [PendingVideoAudio] isPlaying = true");
    await _segmentPlayer.initialize(
      initialSegments: initialList,
      totalExpectedSegments: totalClips,
      masterPath: masterPath,
      hasBackgroundAudio: hasMusic,
      isMuted: widget.isMuted,
      videoVolume: widget.videoVolume,
    );

    if (_videoClipsData.isNotEmpty && _videoClipsData[0]['isVideo'] == true) {
      final startOffset = (_videoClipsData[0]['trimStartMs'] as num?)?.toInt() ?? 0;
      await _segmentPlayer.seekToSegmentAndOffset(0, startOffset, globalTargetMs: 0);
    }

    _segmentPlayer.onLoop = () {
      if (_isDisposed || !mounted) return;
      debugPrint('[ReelPreviewLogcat] 🔁 Segment player looped back to segment 0. Resetting audio & timeline.');
      _currentPosition = Duration.zero;
      _resetAndPlayAudio();
      setState(() {});
    };
  }

  int _loopCount = 0;
  int _currentPlayingClipIndex = -1;
  DateTime? _lastTimerTick;

  void _resetAndPlayAudio() {
    _loopCount++;
    final int audioStartMs = widget.trimStartMs;
    debugPrint('''
[ReelPreviewLogcat] 🔁 _resetAndPlayAudio (Loop #$_loopCount):
  - Master Timeline Reset : 0 ms
  - Music Start Offset    : $audioStartMs ms (widget.trimStartMs)
  - Resuming continuous audio from configured start position...
''');
    if (_previewAudioPlayer != null) {
      _previewAudioPlayer!.pause().catchError((_) {});
      _previewAudioPlayer!.seek(Duration(milliseconds: audioStartMs)).then((_) {
        if (_isPlaying && !_isDisposed) {
          _previewAudioPlayer!.resume().catchError((_) {});
        }
      }).catchError((_) {});
    }
    for (final p in _audioPlayersList) {
      p.pause().catchError((_) {});
      p.seek(Duration(milliseconds: audioStartMs)).then((_) {
        if (_isPlaying && !_isDisposed) {
          p.resume().catchError((_) {});
        }
      }).catchError((_) {});
    }
  }

  Future<void> _initAudioPlayback() async {
    if (_isDisposed || !mounted) return;
    debugPrint('[ReelPreviewLogcat] _initAudioPlayback starting...');
    final rawAudioClips = widget.audioClips;
    if (rawAudioClips != null && rawAudioClips.isNotEmpty) {
      _audioClipsData = List<Map<String, dynamic>>.from(rawAudioClips);
      debugPrint('[ReelPreviewLogcat] Processing ${_audioClipsData.length} audio clips in list');
      for (int i = 0; i < _audioClipsData.length; i++) {
        if (_isDisposed || !mounted) return;
        final ac = _audioClipsData[i];
        final player = AudioPlayer();
        _audioPlayersList.add(player);

        final String? localPath = ac['localPath']?.toString() ?? ac['audioPath']?.toString();
        final String? audioUrl = ac['audioUrl']?.toString();

        Source source;
        if (localPath != null && localPath.isNotEmpty && File(localPath).existsSync()) {
          source = DeviceFileSource(localPath);
        } else if (audioUrl != null && audioUrl.isNotEmpty && audioUrl.startsWith('http')) {
          source = UrlSource(audioUrl);
        } else if (widget.audioPath != null && File(widget.audioPath!).existsSync()) {
          source = DeviceFileSource(widget.audioPath!);
        } else if (widget.audioUrl != null && widget.audioUrl!.startsWith('http')) {
          source = UrlSource(widget.audioUrl!);
        } else if (audioUrl != null && audioUrl.isNotEmpty) {
          source = UrlSource(audioUrl);
        } else if (localPath != null && localPath.isNotEmpty) {
          source = DeviceFileSource(localPath);
        } else {
          source = UrlSource('https://www.soundhelix.com/examples/mp3/SoundHelix-Song-1.mp3');
        }

        try {
          await player.setAudioContext(AudioContext(
            android: const AudioContextAndroid(
              contentType: AndroidContentType.music,
              usageType: AndroidUsageType.media,
              audioFocus: AndroidAudioFocus.none,
            ),
            iOS: AudioContextIOS(
              category: AVAudioSessionCategory.ambient,
              options: const {},
            ),
          )).catchError((e) {
            debugPrint('[ReelPreviewLogcat] setAudioContext error: $e');
          });

          if (_isDisposed || !mounted) {
            player.dispose().catchError((_) {});
            return;
          }

          final int clipTrimStartMs = (ac['trimStartMs'] as num?)?.toInt() ?? 0;
          final double vol = (ac['volume'] as num?)?.toDouble() ?? 1.0;

          final s1 = player.onPlayerStateChanged.listen((state) {
            if (!_isDisposed && mounted) {
              debugPrint('[ReelPreviewLogcat] Clip #$i PlayerState: $state');
            }
          }, onError: (e) {
            debugPrint('[ReelPreviewLogcat] Clip #$i state listener error: $e');
          });
          _audioSubscriptions.add(s1);

          final s2 = player.onLog.listen((msg) {
            if (!_isDisposed && mounted) {
              debugPrint('[ReelPreviewLogcat] Clip #$i Log: $msg');
            }
          }, onError: (e) {
            debugPrint('[ReelPreviewLogcat] Clip #$i log listener error: $e');
          });
          _audioSubscriptions.add(s2);

          await player.setVolume(vol > 0 ? vol : 1.0).catchError((_) {});
          await player.setReleaseMode(ReleaseMode.stop).catchError((_) {});
          await player.setSource(source).catchError((e) {
            debugPrint('[ReelPreviewLogcat] setSource error: $e');
          });
          if (_isDisposed || !mounted) {
            player.dispose().catchError((_) {});
            return;
          }

          if (clipTrimStartMs > 0) {
            await player.seek(Duration(milliseconds: clipTrimStartMs)).catchError((_) {});
          }
          if (_isDisposed || !mounted) {
            player.dispose().catchError((_) {});
            return;
          }

          if (_isPlaying && !_isCompleted && !_isWaitingForNextPortion) {
            await player.resume().catchError((e) {
              debugPrint('[ReelPreviewLogcat] resume error: $e');
            });
          }
        } catch (e, st) {
          debugPrint('[ReelPreviewLogcat] Clip #$i ERROR during audio init: $e\n$st');
        }
      }
    } else {
      String? urlStr = widget.audioUrl ?? widget.audioPath;
      if (urlStr == null || urlStr.isEmpty) {
        if (widget.audioTitle != null && widget.audioTitle!.isNotEmpty) {
          urlStr = 'https://www.soundhelix.com/examples/mp3/SoundHelix-Song-1.mp3';
        }
      }

      if (urlStr != null && urlStr.isNotEmpty) {
        try {
          final player = AudioPlayer();
          _previewAudioPlayer = player;
          await player.setAudioContext(AudioContext(
            android: const AudioContextAndroid(
              contentType: AndroidContentType.music,
              usageType: AndroidUsageType.media,
              audioFocus: AndroidAudioFocus.none,
            ),
            iOS: AudioContextIOS(
              category: AVAudioSessionCategory.ambient,
              options: const {},
            ),
          )).catchError((e) {
            debugPrint('[ReelPreviewLogcat] setAudioContext error: $e');
          });

          if (_isDisposed || !mounted) {
            player.dispose().catchError((_) {});
            return;
          }

          Source source;
          if (urlStr.startsWith('http')) {
            source = UrlSource(urlStr);
          } else if (File(urlStr).existsSync()) {
            source = DeviceFileSource(urlStr);
          } else {
            source = UrlSource('https://www.soundhelix.com/examples/mp3/SoundHelix-Song-1.mp3');
          }

          final s1 = player.onPlayerStateChanged.listen((state) {
            if (!_isDisposed && mounted) {
              debugPrint('[ReelPreviewLogcat] Single player PlayerState: $state');
            }
          }, onError: (e) {
            debugPrint('[ReelPreviewLogcat] Single player state error: $e');
          });
          _audioSubscriptions.add(s1);

          final s2 = player.onLog.listen((msg) {
            if (!_isDisposed && mounted) {
              debugPrint('[ReelPreviewLogcat] Single player Log: $msg');
            }
          }, onError: (e) {
            debugPrint('[ReelPreviewLogcat] Single player log error: $e');
          });
          _audioSubscriptions.add(s2);

          await player.setVolume(widget.musicVolume).catchError((_) {});
          await player.setReleaseMode(ReleaseMode.stop).catchError((_) {});
          await player.setSource(source).catchError((e) {
            debugPrint('[ReelPreviewLogcat] Single player setSource error: $e');
          });
          if (_isDisposed || !mounted) {
            player.dispose().catchError((_) {});
            return;
          }

          if (widget.trimStartMs > 0) {
            await player.seek(Duration(milliseconds: widget.trimStartMs)).catchError((_) {});
          }
          if (_isDisposed || !mounted) {
            player.dispose().catchError((_) {});
            return;
          }

          if (_isPlaying && !_isCompleted && !_isWaitingForNextPortion) {
            await player.resume().catchError((e) {
              debugPrint('[ReelPreviewLogcat] Single player resume error: $e');
            });
          }
        } catch (e, st) {
          debugPrint('[ReelPreviewLogcat] Single audio ERROR during audio init: $e\n$st');
        }
      }
    }
  }

  void _syncTimelinePlayback({bool force = false}) {
    if (_isDisposed || !mounted) return;

    int accumulatedMs = 0;
    int targetClipIndex = 0;
    int targetOffsetMs = _currentPosition.inMilliseconds;

    for (int i = 0; i < _videoClipsData.length; i++) {
      final dur = _getClipDurationMs(i);
      if (_currentPosition.inMilliseconds < accumulatedMs + dur) {
        targetClipIndex = i;
        targetOffsetMs = _currentPosition.inMilliseconds - accumulatedMs;
        break;
      }
      accumulatedMs += dur;
    }

    if (targetClipIndex >= _videoClipsData.length && _videoClipsData.isNotEmpty) {
      targetClipIndex = _videoClipsData.length - 1;
    }

    final clip = _videoClipsData.isNotEmpty ? _videoClipsData[targetClipIndex] : null;
    final bool isClipVideo = clip?['isVideo'] == true;
    final int totalSegments = _videoClipsData.length;
    final int musicOffset = widget.trimStartMs;
    final int musicPos = musicOffset + _currentPosition.inMilliseconds;

    if (targetClipIndex != _currentPlayingClipIndex || force) {
      _currentPlayingClipIndex = targetClipIndex;

      debugPrint('''
==================== TIMELINE DIAGNOSTICS ====================
[MASTER POSITION] : ${_currentPosition.inMilliseconds} ms / ${_totalDuration.inMilliseconds} ms
[MUSIC POSITION]  : $musicPos ms
[MUSIC OFFSET]    : $musicOffset ms
[CURRENT SEGMENT] : Segment #$targetClipIndex / $totalSegments (${isClipVideo ? 'Video' : 'Image'})
[TOTAL SEGMENTS]  : $totalSegments
[LOOP COUNT]      : $_loopCount
==============================================================
''');

      if (isClipVideo) {
        int clipTrimStart = 0;
        final segPath = _segmentPlayer.getSegmentPath(targetClipIndex);
        final rawPath = clip?['mediaPath']?.toString();
        if (segPath == rawPath || (segPath != null && !segPath.contains('cache'))) {
          clipTrimStart = (clip?['trimStartMs'] as num?)?.toInt() ?? 0;
        }
        final actualOffset = clipTrimStart + targetOffsetMs;
        _segmentPlayer.seekToSegmentAndOffset(targetClipIndex, actualOffset, globalTargetMs: _currentPosition.inMilliseconds);
      } else {
        _segmentPlayer.deactivateForImage(targetClipIndex);
      }
    }
  }

  void _startProgressTimer() {
    _lastTimerTick = DateTime.now();
    _progressTimer = Timer.periodic(const Duration(milliseconds: 30), (timer) {
      if (!mounted || _isDisposed) {
        timer.cancel();
        return;
      }
      if (!_isPlaying) {
        _lastTimerTick = null;
        return;
      }

      final now = DateTime.now();
      final int elapsedMs = _lastTimerTick != null ? now.difference(_lastTimerTick!).inMilliseconds : 30;
      _lastTimerTick = now;

      final int totalMs = _totalDuration.inMilliseconds;
      if (totalMs <= 0) return;

      final int nextMs = _currentPosition.inMilliseconds + elapsedMs;

      if (nextMs >= totalMs) {
        debugPrint('[ReelPreviewLogcat] 🔁 Reached total reel duration ($totalMs ms). Seamlessly looping to 0:00...');
        _currentPosition = Duration.zero;
        _resetAndPlayAudio();
        _syncTimelinePlayback(force: true);
        setState(() {});
        return;
      }

      _currentPosition = Duration(milliseconds: nextMs);
      _syncTimelinePlayback();
      setState(() {});
    });
  }

  bool _isShowingToast = false;
  void _showPreparingToast() {
    if (_isShowingToast || !mounted) return;
    _isShowingToast = true;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Row(
          children: [
            SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
            ),
            SizedBox(width: 12),
            Text('Preparing remaining video... please wait', style: TextStyle(color: Colors.white, fontSize: 13)),
          ],
        ),
        backgroundColor: const Color(0xFF262626),
        duration: const Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
    Future.delayed(const Duration(seconds: 2), () {
      _isShowingToast = false;
    });
  }

  void _handleSeek(double localX, double totalWidth) {
    if (totalWidth <= 0 || _totalDuration.inMilliseconds <= 0) return;
    final double rawFraction = (localX / totalWidth).clamp(0.0, 1.0);
    int targetGlobalMs = (rawFraction * _totalDuration.inMilliseconds).round();

    debugPrint('[ReelPreviewLogcat] 👆 User sought to: $targetGlobalMs ms / ${_totalDuration.inMilliseconds} ms');

    // Calculate max prepared duration
    int maxPreparedMs = _totalDuration.inMilliseconds;
    if (_isActuallyVideo) {
      final isMasterReady = _segmentPlayer.masterVideoPath != null && File(_segmentPlayer.masterVideoPath!).existsSync();
      if (!isMasterReady) {
        int preparedMs = 0;
        for (int i = 0; i < _videoClipsData.length; i++) {
          if (_isClipReady(i)) {
            preparedMs += _getClipDurationMs(i);
          } else {
            break;
          }
        }
        if (preparedMs == 0 && _videoClipsData.isNotEmpty) {
          preparedMs = _getClipDurationMs(0);
        }
        maxPreparedMs = preparedMs.clamp(0, _totalDuration.inMilliseconds);
      }
    }

    if (targetGlobalMs > maxPreparedMs) {
      targetGlobalMs = maxPreparedMs;
      _showPreparingToast();
    }

    _currentPosition = Duration(milliseconds: targetGlobalMs);
    _syncTimelinePlayback(force: true);

    // Seek Audio
    final audioSeekMs = widget.trimStartMs + targetGlobalMs;
    debugPrint('[ReelPreviewLogcat] 🎵 Seeking audio to $audioSeekMs ms');
    _previewAudioPlayer?.seek(Duration(milliseconds: audioSeekMs)).catchError((_) {});
    for (final p in _audioPlayersList) {
      p.seek(Duration(milliseconds: audioSeekMs)).catchError((_) {});
    }

    setState(() {});
  }

  Widget _buildCustomSeekBar(BuildContext context) {
    final double totalMs = _totalDuration.inMilliseconds.toDouble();
    if (totalMs <= 0) return const SizedBox.shrink();

    final List<Map<String, dynamic>> clips = _videoClipsData.isNotEmpty
        ? _videoClipsData
        : [
            {
              'sourceDurationMs': _totalDuration.inMilliseconds,
              'trimStartMs': 0,
              'trimEndMs': _totalDuration.inMilliseconds,
              'speed': 1.0,
              'mediaPath': widget.mediaPath,
              'thumbnailBytes': null,
            }
          ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final double totalWidth = constraints.maxWidth;
        int accumulatedMs = 0;

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragDown: (details) => _handleSeek(details.localPosition.dx, totalWidth),
          onHorizontalDragUpdate: (details) => _handleSeek(details.localPosition.dx, totalWidth),
          onTapDown: (details) => _handleSeek(details.localPosition.dx, totalWidth),
          child: Container(
            height: 48,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.white24, width: 1),
            ),
            child: Row(
              children: [
                for (int i = 0; i < clips.length; i++) ...[
                  if (i > 0)
                    Container(
                      width: 2.0,
                      height: double.infinity,
                      color: Colors.white,
                    ),
                  () {
                    final clip = clips[i];
                    final clipDurMs = _getClipDurationMs(i);
                    final clipStartMs = accumulatedMs;
                    final clipEndMs = accumulatedMs + clipDurMs;
                    accumulatedMs += clipDurMs;

                    final bool isPrepared = _isClipReady(i);
                    final double clipSec = (clipDurMs / 1000.0);

                    // Calculate progress within this specific clip
                    final int currentMs = _currentPosition.inMilliseconds;
                    double clipProgress = 0.0;
                    if (currentMs >= clipEndMs) {
                      clipProgress = 1.0;
                    } else if (currentMs > clipStartMs) {
                      clipProgress = ((currentMs - clipStartMs) / clipDurMs).clamp(0.0, 1.0);
                    }

                    // Thumbnail image widget
                    Widget thumbWidget;
                    final dynamic rawBytes = clip['thumbnailBytes'];
                    final String? path = clip['mediaPath']?.toString() ?? clip['mockUrl']?.toString();
                    if (rawBytes is Uint8List && rawBytes.isNotEmpty) {
                      thumbWidget = Image.memory(rawBytes, fit: BoxFit.cover);
                    } else if (path != null && path.isNotEmpty && File(path).existsSync()) {
                      thumbWidget = Image.file(File(path), fit: BoxFit.cover);
                    } else if (path != null && path.startsWith('http')) {
                      thumbWidget = Image.network(path, fit: BoxFit.cover);
                    } else {
                      thumbWidget = Container(color: const Color(0xFF2A2A2E));
                    }

                    return Expanded(
                      flex: clipDurMs > 0 ? clipDurMs : 1000,
                      child: ClipRRect(
                        borderRadius: BorderRadius.zero,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            // 1. Background (Thumbnail for prepared, Dark container for unprepared)
                            if (isPrepared)
                              thumbWidget
                            else
                              Container(
                                color: const Color(0xFF1C1C1E),
                                child: Center(
                                  child: Icon(
                                    Icons.video_file_outlined,
                                    color: Colors.white.withOpacity(0.35),
                                    size: 22,
                                  ),
                                ),
                              ),

                            // 2. Played Progress Tint Overlay
                            if (clipProgress > 0.0)
                              Align(
                                alignment: Alignment.centerLeft,
                                child: FractionallySizedBox(
                                  widthFactor: clipProgress,
                                  child: Container(
                                    color: const Color(0xFF007AFF).withOpacity(0.38),
                                  ),
                                ),
                              ),

                            // 3. Top Progress Line indicator on the active clip
                            if (clipProgress > 0.0)
                              Align(
                                alignment: Alignment.topCenter,
                                child: FractionallySizedBox(
                                  widthFactor: 1.0,
                                  child: Align(
                                    alignment: Alignment.centerLeft,
                                    child: FractionallySizedBox(
                                      widthFactor: clipProgress,
                                      child: Container(
                                        height: 3,
                                        color: const Color(0xFF007AFF),
                                      ),
                                    ),
                                  ),
                                ),
                              ),

                            // 4. Clip Duration Badge (Top Left, e.g. "3.1s")
                            Positioned(
                              top: 4,
                              left: 4,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                                decoration: BoxDecoration(
                                  color: Colors.black.withOpacity(0.75),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  '${clipSec.toStringAsFixed(1)}s',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    letterSpacing: -0.2,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }(),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  void _startHideControlsTimer() {
    _hideControlsTimer?.cancel();
    _hideControlsTimer = Timer(const Duration(seconds: 3), () {
      if (mounted && _isPlaying) {
        setState(() {
          _showControls = false;
        });
      }
    });
  }

  void _togglePlayback() {
    if (_isCompleted) {
      debugPrint('[ReelPreviewLogcat] Restarting completed reel playback from 0:00');
      _isCompleted = false;
      _isPlaying = true;
      _currentPosition = Duration.zero;
      _isWaitingForNextPortion = false;
      _waitingPortionIndex = -1;
      setState(() {
        _showControls = true;
      });

      if (_isActuallyVideo) {
        _segmentPlayer.seekToSegmentAndOffset(0, 0, globalTargetMs: 0);
        _segmentPlayer.play();
      }

      final audioStartMs = widget.trimStartMs;
      _previewAudioPlayer?.seek(Duration(milliseconds: audioStartMs)).then((_) {
        if (_isPlaying && !_isCompleted) _previewAudioPlayer?.resume();
      });
      for (final p in _audioPlayersList) {
        p.seek(Duration(milliseconds: audioStartMs)).then((_) {
          if (_isPlaying && !_isCompleted) p.resume();
        });
      }
      _startHideControlsTimer();
      return;
    }

    final nextState = !_isPlaying;
    debugPrint('[ReelPreviewLogcat] _togglePlayback pressed -> nextState: $nextState');
    setState(() {
      _isPlaying = nextState;
      _showControls = true;
    });

    final currentClip = (_currentPlayingClipIndex >= 0 && _currentPlayingClipIndex < _videoClipsData.length)
        ? _videoClipsData[_currentPlayingClipIndex]
        : null;
    final bool isCurrentVideo = currentClip != null ? currentClip['isVideo'] == true : _isActuallyVideo;

    if (nextState) {
      if (isCurrentVideo) {
        _segmentPlayer.play();
      }
      if (!_isWaitingForNextPortion) {
        final audioTargetMs = widget.trimStartMs + _currentPosition.inMilliseconds;
        _previewAudioPlayer?.seek(Duration(milliseconds: audioTargetMs)).then((_) {
          if (_isPlaying && !_isCompleted && !_isWaitingForNextPortion) {
            _previewAudioPlayer?.resume().catchError((e) {
              debugPrint('[ReelPreviewLogcat] _previewAudioPlayer resume error: $e');
            });
          }
        });
        for (final p in _audioPlayersList) {
          p.seek(Duration(milliseconds: audioTargetMs)).then((_) {
            if (_isPlaying && !_isCompleted && !_isWaitingForNextPortion) {
              p.resume().catchError((e) {
                debugPrint('[ReelPreviewLogcat] audio player resume error: $e');
              });
            }
          });
        }
      }
      _startHideControlsTimer();
    } else {
      _previewAudioPlayer?.pause().catchError((_) {});
      for (final p in _audioPlayersList) {
        p.pause().catchError((_) {});
      }
      _hideControlsTimer?.cancel();
    }
  }

  Future<void> _stopPlayback() async {
    debugPrint('[ReelPreviewLogcat] _stopPlayback requested');
    try {
      _segmentPlayer.pause();
      _previewAudioPlayer?.pause().catchError((_) {});
      _previewAudioPlayer?.stop().catchError((_) {});
      for (final p in _audioPlayersList) {
        p.pause().catchError((_) {});
        p.stop().catchError((_) {});
      }
    } catch (e) {
      debugPrint('[ReelPreviewLogcat] _stopPlayback error: $e');
    }
  }

  @override
  void dispose() {
    debugPrint('[ReelPreviewLogcat] ReelVideoPreviewScreen.dispose');
    _isDisposed = true;
    _progressTimer?.cancel();
    _hideControlsTimer?.cancel();

    try {
      RenderManager.instance.readySegmentsNotifier.removeListener(_onSegmentsReadyUpdated);
      RenderManager.instance.statusNotifier.removeListener(_onSegmentsReadyUpdated);
    } catch (_) {}

    for (final sub in _audioSubscriptions) {
      try {
        sub.cancel();
      } catch (_) {}
    }
    _audioSubscriptions.clear();

    try {
      _segmentPlayer.dispose();
    } catch (_) {}

    if (_previewAudioPlayer != null) {
      final p = _previewAudioPlayer!;
      _previewAudioPlayer = null;
      p.stop().catchError((_) {}).whenComplete(() {
        p.dispose().catchError((_) {});
      });
    }

    for (final p in _audioPlayersList) {
      p.stop().catchError((_) {}).whenComplete(() {
        p.dispose().catchError((_) {});
      });
    }
    _audioPlayersList.clear();

    super.dispose();
  }

  String _formatDuration(Duration d) {
    final minutes = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  ColorFilter? _getFilterByName(String? name) {
    if (name == null || name == 'Normal' || name == 'No effect') return null;
    final n = name.toLowerCase();
    if (n.contains('aqua') || n.contains('glitter')) {
      return const ColorFilter.mode(Color(0x4400BFFF), BlendMode.color);
    } else if (n.contains('tiny') || n.contains('army')) {
      return const ColorFilter.mode(Color(0x330000FF), BlendMode.color);
    } else if (n.contains('fisheye')) {
      return const ColorFilter.mode(Color(0x3300E5FF), BlendMode.color);
    } else if (n.contains('bloom')) {
      return const ColorFilter.mode(Color(0x44FF1493), BlendMode.color);
    } else if (n.contains('black') || n.contains('mono') || n.contains('bw')) {
      return const ColorFilter.matrix(<double>[
        0.33, 0.59, 0.11, 0.0, 0.0,
        0.33, 0.59, 0.11, 0.0, 0.0,
        0.33, 0.59, 0.11, 0.0, 0.0,
        0.0,  0.0,  0.0,  1.0, 0.0,
      ]);
    } else if (n.contains('dazzling') || n.contains('sepia') || n.contains('warm') || n.contains('classic')) {
      return const ColorFilter.matrix(<double>[
        0.393, 0.769, 0.189, 0.0, 0.0,
        0.349, 0.686, 0.168, 0.0, 0.0,
        0.272, 0.534, 0.131, 0.0, 0.0,
        0.0,   0.0,   0.0,   1.0, 0.0,
      ]);
    } else if (n.contains('summer') || n.contains('sun')) {
      return const ColorFilter.mode(Color(0x33FFA500), BlendMode.color);
    } else if (n.contains('twilight')) {
      return const ColorFilter.mode(Color(0x444B0082), BlendMode.color);
    } else if (n.contains('idyllic')) {
      return const ColorFilter.mode(Color(0x33FFB6C1), BlendMode.color);
    } else if (n.contains('flame') || n.contains('fire')) {
      return const ColorFilter.mode(Color(0x33FF4500), BlendMode.color);
    } else if (n.contains('vintage')) {
      return const ColorFilter.matrix(<double>[
        0.9, 0.0, 0.0, 0.0, 0.0,
        0.0, 0.8, 0.0, 0.0, 0.0,
        0.0, 0.0, 0.5, 0.0, 0.0,
        0.0, 0.0, 0.0, 1.0, 0.0,
      ]);
    } else if (n.contains('neon')) {
      return const ColorFilter.mode(Color(0x3300FFFF), BlendMode.color);
    } else if (n.contains('cyberpunk')) {
      return const ColorFilter.mode(Color(0x339400D3), BlendMode.color);
    } else if (n.contains('golden')) {
      return const ColorFilter.mode(Color(0x33FF8C00), BlendMode.color);
    }
    return const ColorFilter.matrix(<double>[
      0.393, 0.769, 0.189, 0.0, 0.0,
      0.349, 0.686, 0.168, 0.0, 0.0,
      0.272, 0.534, 0.131, 0.0, 0.0,
      0.0,   0.0,   0.0,   1.0, 0.0,
    ]);
  }

  @override
  Widget build(BuildContext context) {
    Map<String, dynamic>? activeClip;
    int accumulatedMs = 0;
    for (int i = 0; i < _videoClipsData.length; i++) {
      final dur = _getClipDurationMs(i);
      if (_currentPosition.inMilliseconds < accumulatedMs + dur) {
        activeClip = _videoClipsData[i];
        break;
      }
      accumulatedMs += dur;
    }
    activeClip ??= _videoClipsData.isNotEmpty ? _videoClipsData.last : null;

    final isFitMode = activeClip?['isFitMode'] == true;
    final activeFilterName = activeClip?['filterName'] ?? widget.filterName;

    final bool isCurrentClipVideo = activeClip?['isVideo'] == true || (activeClip == null && _isActuallyVideo);

    Widget mediaWidget;
    if (isCurrentClipVideo) {
      mediaWidget = ValueListenableBuilder<VideoPlayerController?>(
        valueListenable: _segmentPlayer.activeControllerNotifier,
        builder: (context, activeCtrl, _) {
          if (activeCtrl != null && activeCtrl.value.isInitialized) {
            return FittedBox(
              fit: isFitMode ? BoxFit.contain : BoxFit.cover,
              child: SizedBox(
                width: activeCtrl.value.size.width > 0 ? activeCtrl.value.size.width : 1080,
                height: activeCtrl.value.size.height > 0 ? activeCtrl.value.size.height : 1920,
                child: VideoPlayer(activeCtrl),
              ),
            );
          }
          if (activeClip?['thumbnailBytes'] != null) {
            return Image.memory(activeClip!['thumbnailBytes'] as Uint8List, fit: isFitMode ? BoxFit.contain : BoxFit.cover);
          }
          return const Center(
            child: CircularProgressIndicator(color: Colors.white70),
          );
        },
      );
    } else {
      String? imagePath = activeClip?['mediaPath']?.toString() ?? activeClip?['mockUrl']?.toString();
      if (imagePath == null || imagePath.isEmpty) {
        imagePath = widget.mediaPath;
      }

      if (imagePath.startsWith('http')) {
        mediaWidget = Image.network(imagePath, fit: isFitMode ? BoxFit.contain : BoxFit.cover);
      } else if (File(imagePath).existsSync()) {
        mediaWidget = Image.file(File(imagePath), fit: isFitMode ? BoxFit.contain : BoxFit.cover);
      } else if (activeClip?['thumbnailBytes'] != null) {
        mediaWidget = Image.memory(activeClip!['thumbnailBytes'] as Uint8List, fit: isFitMode ? BoxFit.contain : BoxFit.cover);
      } else {
        mediaWidget = Container(color: Colors.black);
      }
    }

    final filter = _getFilterByName(activeFilterName);
    if (filter != null) {
      mediaWidget = ColorFiltered(
        colorFilter: filter,
        child: mediaWidget,
      );
    }

    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, result) {
        _stopPlayback();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: GestureDetector(
          onTap: () {
            setState(() {
              _showControls = !_showControls;
            });
            if (_showControls && _isPlaying) {
              _startHideControlsTimer();
            }
          },
          child: Stack(
            fit: StackFit.expand,
            children: [
              // 1. Fullscreen / 9:16 Video Player
              Center(
                child: AspectRatio(
                  aspectRatio: 9 / 16,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      mediaWidget,

                      // Text Clips Overlay
                      if (widget.textClips != null && widget.textClips!.isNotEmpty)
                        for (final tc in widget.textClips!)
                          Positioned(
                            left: (tc['positionDx'] as num? ?? 0.3).toDouble() * MediaQuery.of(context).size.width,
                            top: (tc['positionDy'] as num? ?? 0.4).toDouble() * MediaQuery.of(context).size.height * 0.7,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: tc['hasBackground'] == true
                                    ? (tc['color'] != null ? Color(tc['color'] as int) : Colors.black)
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                tc['text']?.toString() ?? '',
                                style: TextStyle(
                                  color: tc['hasBackground'] == true
                                      ? Colors.black
                                      : (tc['color'] != null ? Color(tc['color'] as int) : Colors.white),
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),

                      // Stickers Overlay
                      if (widget.stickers != null && widget.stickers!.isNotEmpty)
                        for (int i = 0; i < widget.stickers!.length; i++)
                          Positioned(
                            left: 30.0 + (i * 24),
                            top: 80.0 + (i * 24),
                            child: Text(
                              widget.stickers![i],
                              style: const TextStyle(fontSize: 32),
                            ),
                          ),
                    ],
                  ),
                ),
              ),

              // 2. Play/Pause Big Center Button when tapped or paused
              Center(
                child: AnimatedOpacity(
                  opacity: (!_isPlaying || _showControls) ? 1.0 : 0.0,
                  duration: const Duration(milliseconds: 200),
                  child: GestureDetector(
                    onTap: _togglePlayback,
                    child: Container(
                      width: 68,
                      height: 68,
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.55),
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white24, width: 1.5),
                      ),
                      child: Icon(
                        _isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                        color: Colors.white,
                        size: 40,
                      ),
                    ),
                  ),
                ),
              ),

              // 3. Top Header Bar (Back button, Audio Chip)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: AnimatedOpacity(
                  opacity: _showControls ? 1.0 : 0.0,
                  duration: const Duration(milliseconds: 200),
                  child: Container(
                    padding: EdgeInsets.only(
                      top: MediaQuery.of(context).padding.top + 8,
                      left: 16,
                      right: 16,
                      bottom: 16,
                    ),
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Colors.black87, Colors.transparent],
                      ),
                    ),
                    child: Row(
                      children: [
                        GestureDetector(
                          onTap: () async {
                            await _stopPlayback();
                            if (context.mounted) {
                              Navigator.pop(context);
                            }
                          },
                          child: Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: Colors.black.withOpacity(0.5),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.arrow_back, color: Colors.white, size: 22),
                          ),
                        ),
                        const SizedBox(width: 12),
                        const Text(
                          'Preview',
                          style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                        const Spacer(),

                        // Audio Title Pill
                        if (widget.audioTitle != null && widget.audioTitle!.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(
                              color: Colors.black.withOpacity(0.6),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: Colors.white24, width: 0.8),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.music_note_rounded, color: Colors.white, size: 14),
                                const SizedBox(width: 6),
                                ConstrainedBox(
                                  constraints: const BoxConstraints(maxWidth: 120),
                                  child: Text(
                                    widget.audioTitle!,
                                    style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),

              // 4. Bottom Controls Bar (Timeline scrubber, Timestamp) - ALWAYS VISIBLE
              Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                child: Container(
                  padding: EdgeInsets.only(
                    left: 16,
                    right: 16,
                    bottom: MediaQuery.of(context).padding.bottom + 16,
                    top: 24,
                  ),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.bottomCenter,
                      end: Alignment.topCenter,
                      colors: [Colors.black87, Colors.transparent],
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // YouTube-style Segmented Buffered Seek Bar
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: _buildCustomSeekBar(context),
                      ),
                      const SizedBox(height: 4),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              _formatDuration(_currentPosition),
                              style: const TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w500),
                            ),
                            Text(
                              _formatDuration(_totalDuration),
                              style: const TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w500),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

