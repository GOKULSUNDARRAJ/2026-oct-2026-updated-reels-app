import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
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
import 'edit_reel/models/edit_reel_models.dart';
import 'api_config.dart';
import 'package:path_provider/path_provider.dart';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'notification_service.dart';
import 'services/segment_playback_manager.dart';
import 'services/render_manager.dart';
import 'services/reel_upload_manager.dart';
import 'widgets/reel_text_overlay.dart';
import 'audio_cache_manager.dart';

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
  final List<Map<String, double>>? stickerPositions;
  final List<double>? stickerScales;
  final List<double>? stickerRotations;
  final int trimStartMs;
  final int trimEndMs;
  final bool isMuted;
  final double videoVolume;
  final double musicVolume;
  final int imageDurationMs;
  final String? coverPath;
  final Uint8List? thumbnailBytes;
  final String? draftId;
  final String? initialCaption;
  final Map<String, dynamic>? initialDeal;
  final String? initialLocation;
  final bool? initialAlsoShareToFeed;
  final bool isPostMode;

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
    this.stickerPositions,
    this.stickerScales,
    this.stickerRotations,
    this.trimStartMs = 0,
    this.trimEndMs = 0,
    this.isMuted = false,
    this.videoVolume = 1.0,
    this.musicVolume = 1.0,
    this.imageDurationMs = 7000,
    this.coverPath,
    this.thumbnailBytes,
    this.draftId,
    this.initialCaption,
    this.initialDeal,
    this.initialLocation,
    this.initialAlsoShareToFeed,
    this.isPostMode = false,
  });

  @override
  State<PublishReelScreen> createState() => _PublishReelScreenState();
}

class _PublishReelScreenState extends State<PublishReelScreen> {
  final TextEditingController _captionController = TextEditingController();
  String? _selectedLocation;
  Map<String, dynamic>? _selectedDeal;
  bool _isDealEnabled = false;
  bool _allowComments = true;
  bool _allowLikes = true;
  bool _allowSharing = true;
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
  Timer? _publishImageTimer;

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
    if (widget.initialCaption != null && widget.initialCaption!.isNotEmpty) {
      _captionController.text = widget.initialCaption!;
    }
    if (widget.initialDeal != null) {
      _selectedDeal = widget.initialDeal;
      _isDealEnabled = true;
    }
    if (widget.initialLocation != null) {
      _selectedLocation = widget.initialLocation;
    }
    if (widget.initialAlsoShareToFeed != null) {
      _alsoShareToFeed = widget.initialAlsoShareToFeed!;
    }
    _customCoverPath = widget.coverPath;
    _thumbnailBytes = widget.thumbnailBytes;
    if (backgroundExportNotifier.value != widget.mediaPath) {
      backgroundExportNotifier.value = null;
    }
    final rawClips = widget.videoClips;
    if (rawClips != null && rawClips.isNotEmpty) {
      _videoClipsData = List<Map<String, dynamic>>.from(rawClips);
    }
    if (widget.textClips != null) {
      for (final tc in widget.textClips!) {
        final startSec = ((tc['startTimeMs'] as num? ?? 0) / 1000.0);
        final durSec = ((tc['durationMs'] as num? ?? 4000) / 1000.0);
        debugPrint('[TextTrace] PREVIEW_INIT\nid=${tc['id']}\ntext="${tc['text']}"\nstartTime=${startSec.toStringAsFixed(2)}s\nduration=${durSec.toStringAsFixed(2)}s\nendTime=${(startSec + durSec).toStringAsFixed(2)}s');
      }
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

  void _initPreviewAudio() {
    // Publish screen is a static cover form — do not play audio in the background!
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
    _publishImageTimer?.cancel();
    final clip = _videoClipsData[index];
    // Skip image files — VideoPlayer cannot decode them and shows garbled output
    final clipPath = (clip['mediaPath'] ?? clip['mockUrl'] ?? '').toString();
    final lowerPath = clipPath.toLowerCase();
    final bool isImg = lowerPath.endsWith('.jpg') || lowerPath.endsWith('.jpeg') || lowerPath.endsWith('.png') || lowerPath.endsWith('.webp') || (clip['isVideo'] == false);
    if (isImg) {
      debugPrint("LOGCAT_DEBUG: [PublishScreen] Image clip at index $index — scheduling advance");
      final durMs = (clip['sourceDurationMs'] as num?)?.toInt() ?? widget.imageDurationMs;
      _publishImageTimer = Timer(Duration(milliseconds: durMs > 0 ? durMs : 3000), () {
        if (!mounted) return;
        if (_videoClipsData.length > 1) {
          _currentClipIndex = (_currentClipIndex + 1) % _videoClipsData.length;
          _loadClipAtIndex(_currentClipIndex);
        }
      });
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

      // Trim start for VIDEO only (do not use music trimStartMs for video!)
      final videoTrimStartMs = (clipData?['trimStartMs'] as num?)?.toInt() ?? 0;
      if (videoTrimStartMs > 0 && !_isCompiledVideoLoaded) {
        await _videoPlayerController!.seekTo(Duration(milliseconds: videoTrimStartMs));
      } else {
        await _videoPlayerController!.seekTo(Duration.zero);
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
      final videoTrimStartMs = (clipData?['trimStartMs'] as num?)?.toInt() ?? 0;
      final videoTrimEndMs = (clipData?['trimEndMs'] as num?)?.toInt() ?? 0;

      final isAtEnd = (videoTrimEndMs > 0 && videoPosMs >= videoTrimEndMs) ||
          (_videoPlayerController!.value.position >= _videoPlayerController!.value.duration);

      if (isAtEnd) {
        final int musicStartMs = (widget.audioClips != null && widget.audioClips!.isNotEmpty && widget.audioClips!.first['trimStartMs'] != null)
            ? (widget.audioClips!.first['trimStartMs'] as num).toInt()
            : widget.trimStartMs;

        if (_videoClipsData.length > 1) {
          _currentClipIndex = (_currentClipIndex + 1) % _videoClipsData.length;
          if (_currentClipIndex == 0) {
            _previewAudioPlayer?.seek(Duration(milliseconds: musicStartMs)).then((_) {
              _previewAudioPlayer?.resume();
            });
            for (final p in _audioPlayersList) {
              p.seek(Duration(milliseconds: musicStartMs)).then((_) {
                p.resume();
              });
            }
          }
          _loadClipAtIndex(_currentClipIndex);
        } else {
          _videoPlayerController!.seekTo(Duration(milliseconds: videoTrimStartMs)).then((_) {
            _videoPlayerController!.play();
          });
          _previewAudioPlayer?.seek(Duration(milliseconds: musicStartMs)).then((_) {
            _previewAudioPlayer?.resume();
          });
          for (final p in _audioPlayersList) {
            p.seek(Duration(milliseconds: musicStartMs)).then((_) {
              p.resume();
            });
          }
        }
      }
    }
  }

  void _openVideoPreviewScreen() {
    _videoPlayerController?.pause();
    _previewAudioPlayer?.pause();
    for (final p in _audioPlayersList) {
      p.pause();
    }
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
          stickerPositions: widget.stickerPositions,
          stickerScales: widget.stickerScales,
          stickerRotations: widget.stickerRotations,
          trimStartMs: widget.trimStartMs,
          trimEndMs: widget.trimEndMs,
          isMuted: widget.isMuted,
          videoVolume: widget.videoVolume,
          musicVolume: widget.musicVolume,
        ),
      ),
    ).then((_) {
      if (mounted) {
        if (_videoPlayerController != null && !_videoPlayerController!.value.isPlaying) {
          _videoPlayerController!.play();
        }
        _previewAudioPlayer?.resume();
      }
    });
  }

  @override
  void dispose() {
    _publishImageTimer?.cancel();
    backgroundExportNotifier.removeListener(_onBackgroundExportComplete);
    backgroundExportNotifier.value = null;
    _captionController.dispose();
    _videoPlayerController?.dispose();
    _videoPlayerController = null;
    _previewAudioPlayer?.stop();
    _previewAudioPlayer?.dispose();
    _previewAudioPlayer = null;
    for (final p in _audioPlayersList) {
      p.stop();
      p.dispose();
    }
    _audioPlayersList.clear();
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
      text: _selectedDeal?['offerPrice'] ?? _selectedDeal?['price'] ?? '£13.99',
    );
    final originalPriceController = TextEditingController(
      text: _selectedDeal?['originalPrice'] ?? '£17.99',
    );
    final discountController = TextEditingController(
      text: _selectedDeal?['discount'] ?? '20% OFF',
    );
    final getProductController = TextEditingController(
      text: _selectedDeal?['getProduct'] ?? 'Rice & Naan',
    );

    String availableChannel = _selectedDeal?['availableThrough'] ?? 'In restaurant only';
    DateTime selectedStartDate = DateTime.now();
    final DateTime parsedInitialExpiry = (_selectedDeal?['dealExpiryDateTime'] ?? _selectedDeal?['dealExpiry']) != null
        ? (parseDealExpiryDateTime(_selectedDeal!['dealExpiryDateTime'] ?? _selectedDeal!['dealExpiry']) ??
            DateTime.now().add(const Duration(days: 7)))
        : DateTime.now().add(const Duration(days: 7));
    DateTime selectedExpiryDate = DateTime(parsedInitialExpiry.year, parsedInitialExpiry.month, parsedInitialExpiry.day);
    TimeOfDay selectedExpiryTime = TimeOfDay(hour: parsedInitialExpiry.hour, minute: parsedInitialExpiry.minute);
    int selectedSwipeLimit = int.tryParse(
          (_selectedDeal?['dealSwipeLimit'] ?? _selectedDeal?['maxSwipes'] ?? '1').toString(),
        ) ??
        1;
    if (selectedSwipeLimit < 1) selectedSwipeLimit = 1;
    final swipeLimitController = TextEditingController(text: selectedSwipeLimit.toString());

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
                                        color: const Color(0xFFFFF7ED),
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(color: const Color(0xFFFED7AA)),
                                      ),
                                      child: Row(
                                        children: [
                                          const Icon(
                                            Icons.storefront_rounded,
                                            color: Color(0xFFEA580C),
                                            size: 20,
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Text(
                                              selectedSwipeLimit <= 1
                                                  ? 'Swipe only in front of the shop to claim (1-time swipe only)'
                                                  : 'Swipe only in front of the shop to claim (Can swipe $selectedSwipeLimit times)',
                                              style: const TextStyle(
                                                color: Color(0xFF9A3412),
                                                fontSize: 12,
                                                fontWeight: FontWeight.w600,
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

                        // 2. Offer Price, Original Price & Discount Row
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Offer price',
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
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Original price',
                                    style: TextStyle(
                                      color: Color(0xFF2F3F2F),
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  TextField(
                                    controller: originalPriceController,
                                    onChanged: (val) => setModalState(() {}),
                                    style: const TextStyle(color: Color(0xFF1F291F), fontSize: 15),
                                    keyboardType: TextInputType.text,
                                    decoration: InputDecoration(
                                      hintText: 'e.g. £17.99',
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
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Discount',
                                    style: TextStyle(
                                      color: Color(0xFF2F3F2F),
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  TextField(
                                    controller: discountController,
                                    onChanged: (val) => setModalState(() {}),
                                    style: const TextStyle(color: Color(0xFF1F291F), fontSize: 15),
                                    keyboardType: TextInputType.text,
                                    decoration: InputDecoration(
                                      hintText: 'e.g. 20% OFF',
                                      hintStyle: TextStyle(color: Colors.grey[400], fontSize: 14),
                                      filled: true,
                                      fillColor: const Color(0xFFF5F7F5),
                                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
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
                          ],
                        ),
                        const SizedBox(height: 16),

                        // Available Through Dropdown
                        Column(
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
                        const SizedBox(height: 16),

                        // 3. Expiry Date & Expiry Time Pickers
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Expiry Date',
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
                                        initialDate: selectedExpiryDate.isBefore(DateTime.now().subtract(const Duration(days: 1)))
                                            ? DateTime.now()
                                            : selectedExpiryDate,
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
                                            style: const TextStyle(color: Color(0xFF1F291F), fontSize: 13, fontWeight: FontWeight.w600),
                                          ),
                                          const Icon(Icons.calendar_today_outlined, color: Color(0xFF0B6638), size: 18),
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
                                    'Expiry Time',
                                    style: TextStyle(
                                      color: Color(0xFF2F3F2F),
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  GestureDetector(
                                    onTap: () async {
                                      final pickedTime = await showTimePicker(
                                        context: ctx,
                                        initialTime: selectedExpiryTime,
                                      );
                                      if (pickedTime != null) {
                                        setModalState(() {
                                          selectedExpiryTime = pickedTime;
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
                                            selectedExpiryTime.format(ctx),
                                            style: const TextStyle(color: Color(0xFF1F291F), fontSize: 13, fontWeight: FontWeight.w600),
                                          ),
                                          const Icon(Icons.access_time_rounded, color: Color(0xFF0B6638), size: 18),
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

                        // 4. Deal Swipe Count Selector (How many times user can swipe this deal)
                        const Text(
                          'Deal Swipe Count (How many times user can swipe)',
                          style: TextStyle(
                            color: Color(0xFF2F3F2F),
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [1, 2, 3, 5, 10].map((countVal) {
                            final bool isSelected = selectedSwipeLimit == countVal;
                            return ChoiceChip(
                              label: Text(countVal == 1 ? '1 Time' : '$countVal Times'),
                              selected: isSelected,
                              showCheckmark: false,
                              selectedColor: const Color(0xFF0B6638),
                              backgroundColor: const Color(0xFFF0F4F0),
                              labelStyle: TextStyle(
                                color: isSelected ? Colors.white : const Color(0xFF1F291F),
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                                side: BorderSide(
                                  color: isSelected ? const Color(0xFF0B6638) : const Color(0xFFD0DDD0),
                                ),
                              ),
                              onSelected: (_) {
                                setModalState(() {
                                  selectedSwipeLimit = countVal;
                                  swipeLimitController.text = countVal.toString();
                                });
                              },
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            const Text(
                              'Custom swipe count:',
                              style: TextStyle(
                                color: Color(0xFF475569),
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(width: 10),
                            InkWell(
                              onTap: () {
                                if (selectedSwipeLimit > 1) {
                                  setModalState(() {
                                    selectedSwipeLimit--;
                                    swipeLimitController.text = selectedSwipeLimit.toString();
                                  });
                                }
                              },
                              borderRadius: BorderRadius.circular(8),
                              child: Container(
                                width: 34,
                                height: 34,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF1F5F9),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: const Color(0xFFCBD5E1)),
                                ),
                                child: const Icon(Icons.remove, size: 18, color: Color(0xFF0F172A)),
                              ),
                            ),
                            const SizedBox(width: 8),
                            SizedBox(
                              width: 68,
                              height: 36,
                              child: TextField(
                                controller: swipeLimitController,
                                keyboardType: TextInputType.number,
                                textAlign: TextAlign.center,
                                style: const TextStyle(color: Color(0xFF0F172A), fontSize: 14, fontWeight: FontWeight.bold),
                                decoration: InputDecoration(
                                  filled: true,
                                  fillColor: const Color(0xFFF8FAFC),
                                  contentPadding: const EdgeInsets.symmetric(vertical: 8),
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(8),
                                    borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                                  ),
                                  focusedBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(8),
                                    borderSide: const BorderSide(color: Color(0xFF0B6638), width: 1.5),
                                  ),
                                ),
                                onChanged: (val) {
                                  final parsed = int.tryParse(val.trim());
                                  if (parsed != null && parsed >= 1) {
                                    setModalState(() {
                                      selectedSwipeLimit = parsed;
                                    });
                                  }
                                },
                              ),
                            ),
                            const SizedBox(width: 8),
                            InkWell(
                              onTap: () {
                                setModalState(() {
                                  selectedSwipeLimit++;
                                  swipeLimitController.text = selectedSwipeLimit.toString();
                                });
                              },
                              borderRadius: BorderRadius.circular(8),
                              child: Container(
                                width: 34,
                                height: 34,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF1F5F9),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: const Color(0xFFCBD5E1)),
                                ),
                                child: const Icon(Icons.add, size: 18, color: Color(0xFF0F172A)),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 24),

                        // Action Buttons Row (Save Draft & Save Deal)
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
                                    'Cancel',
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
                                    final offerPriceVal = currentPrice;
                                    final origPriceVal = originalPriceController.text.trim().isNotEmpty
                                        ? originalPriceController.text.trim()
                                        : offerPriceVal;
                                    final discountVal = discountController.text.trim();
                                    final buyProd = currentProduct;
                                    final getProd = getProductController.text.trim().isNotEmpty
                                        ? getProductController.text.trim()
                                        : 'Naan';
                                    final expiryDt = DateTime(
                                      selectedExpiryDate.year,
                                      selectedExpiryDate.month,
                                      selectedExpiryDate.day,
                                      selectedExpiryTime.hour,
                                      selectedExpiryTime.minute,
                                    );
                                    final int finalSwipeLimit = (int.tryParse(swipeLimitController.text.trim()) ?? selectedSwipeLimit).clamp(1, 999);

                                    setState(() {
                                      _selectedDeal = {
                                        'title': title,
                                        'offerPrice': offerPriceVal,
                                        'price': offerPriceVal,
                                        'originalPrice': origPriceVal,
                                        'discount': discountVal,
                                        'offerType': selectedTemplate['description'] ?? 'Meal Deal',
                                        'buyProduct': buyProd,
                                        'getProduct': getProd,
                                        'description': 'A feast of favourites, made for sharing. $title on $buyProd. Terms apply.',
                                        'availableThrough': availableChannel,
                                        'dealExpiry': expiryDt.toIso8601String(),
                                        'dealExpiryDateTime': expiryDt.toIso8601String(),
                                        'dealSwipeLimit': finalSwipeLimit,
                                        'maxSwipes': finalSwipeLimit,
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
                                  'Save deal',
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
    if (widget.isPostMode) return false;
    final clips = widget.videoClips;
    if (clips != null && clips.length > 1) return true;
    if (clips != null && clips.isNotEmpty) {
      return clips.any((c) {
        final isVid = c['isVideo'] == true;
        final path = (c['mediaPath'] ?? c['mockUrl'] ?? '').toString().toLowerCase();
        final isImg = path.endsWith('.jpg') || path.endsWith('.jpeg') || path.endsWith('.png') || path.endsWith('.webp');
        return isVid || (!isImg && path.isNotEmpty && (path.endsWith('.mp4') || path.endsWith('.mov') || path.endsWith('.mkv')));
      });
    }
    if (!widget.isVideo) return false;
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
    final cleanVideoClips = videoClips?.map((c) {
      final map = Map<String, dynamic>.from(c);
      map.remove('thumbnailBytes');
      map.remove('rawBytes');
      map.remove('bytes');
      return map;
    }).toList();
    final textClips = widget.textClips;
    final audioClips = widget.audioClips;
    final stickers = widget.stickers;
    final trimStartMs = widget.trimStartMs;
    final trimEndMs = widget.trimEndMs;
    final isMuted = widget.isMuted;
    final alsoShareToFeed = _alsoShareToFeed;
    final selectedLocation = _selectedLocation;
    final bool hasAudio = (audioUrl != null && audioUrl.isNotEmpty) ||
        (audioPath != null && audioPath.isNotEmpty) ||
        (audioClips != null && audioClips.isNotEmpty);
    final bool isMultiClip = cleanVideoClips != null && cleanVideoClips.length > 1;
    final bool effectiveIsReel = !widget.isPostMode && isVideo;

    final String initialRenderedPath = effectiveIsReel
        ? (isMultiClip
            ? (RenderManager.instance.isFinalReady && RenderManager.instance.preparedFinalPath != null
                ? RenderManager.instance.preparedFinalPath!
                : '')
            : (RenderManager.instance.preparedFinalPath ??
                (RenderManager.instance.readySegments.whereType<String>().firstOrNull ?? mediaPath)))
        : mediaPath;

    final prefs = await SharedPreferences.getInstance();
    final currentShopName = prefs.getString('userName') ?? 'balt.user';
    final currentUserPhoto = prefs.getString('userPhoto') ?? '';

    String finalCaption = captionText.isNotEmpty
        ? captionText
        : (widget.isPostMode ? 'My new Post 📸 #balt' : 'My new Reel 🔥 #balt');

    if (isDealEnabled && selectedDeal != null) {
      final dealJsonStr = jsonEncode(selectedDeal);
      finalCaption += ' ||DEAL_DATA:$dealJsonStr||';
    }

    final String? effectiveMusicName = audioTitle ?? (hasAudio ? 'Original Audio' : 'Original Sound - $currentShopName');

    final int feedItemId = DateTime.now().millisecondsSinceEpoch;
    final String myShopEmail = prefs.getString('userEmail') ?? '';

    final bool isMediaStaticImage = mediaPath.toLowerCase().endsWith('.jpg') ||
        mediaPath.toLowerCase().endsWith('.jpeg') ||
        mediaPath.toLowerCase().endsWith('.png') ||
        mediaPath.toLowerCase().endsWith('.webp');

    final String resolvedLocalImage = (mediaPath.isNotEmpty && File(mediaPath).existsSync()
        ? mediaPath
        : (widget.coverPath != null && File(widget.coverPath!).existsSync()
            ? widget.coverPath!
            : ''));

    final initialFeedItem = {
      'id': feedItemId,
      'isLocal': true,
      'type': widget.isPostMode ? 'POST' : 'REEL',
      'videoUrl': isVideo ? (initialRenderedPath.startsWith('http') ? initialRenderedPath : (mediaPath.startsWith('http') ? mediaPath : null)) : null,
      'localVideoPath': isVideo ? (initialRenderedPath.isNotEmpty ? initialRenderedPath : mediaPath) : null,
      'localImagePath': isVideo ? null : (resolvedLocalImage.isNotEmpty ? resolvedLocalImage : mediaPath),
      'imageUrl': customCoverPath ?? (resolvedLocalImage.isNotEmpty ? resolvedLocalImage : (widget.coverPath ?? mediaPath)),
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
      'comments_disabled': !_allowComments,
      'likes_disabled': !_allowLikes,
      'shares_disabled': !_allowSharing,
      'userPhoto': currentUserPhoto,
      'coverImage': prefs.getString('shopCoverImage') ?? '',
      'shopCoverImage': prefs.getString('shopCoverImage') ?? '',
      'location': selectedLocation,
      if (isDealEnabled && selectedDeal != null) 'dealTitle': selectedDeal['title'],
      if (isDealEnabled && selectedDeal != null) 'dealDescription': selectedDeal['description'],
      if (isDealEnabled && selectedDeal != null) 'dealPrice': selectedDeal['offerPrice'] ?? selectedDeal['price'],
      if (isDealEnabled && selectedDeal != null) 'offerPrice': selectedDeal['offerPrice'] ?? selectedDeal['price'],
      if (isDealEnabled && selectedDeal != null) 'originalPrice': selectedDeal['originalPrice'],
      if (isDealEnabled && selectedDeal != null) 'discount': selectedDeal['discount'],
      if (isDealEnabled && selectedDeal != null) 'dealExpiry': selectedDeal['dealExpiry'],
      if (isDealEnabled && selectedDeal != null) 'dealExpiryDateTime': selectedDeal['dealExpiryDateTime'] ?? selectedDeal['dealExpiry'],
      if (isDealEnabled && selectedDeal != null) 'dealSwipeLimit': selectedDeal['dealSwipeLimit'] ?? selectedDeal['maxSwipes'] ?? 1,
      if (isDealEnabled && selectedDeal != null) 'maxSwipes': selectedDeal['maxSwipes'] ?? selectedDeal['dealSwipeLimit'] ?? 1,
      if (isDealEnabled && selectedDeal != null) 'buyProduct': selectedDeal['buyProduct'],
      if (isDealEnabled && selectedDeal != null) 'getProduct': selectedDeal['getProduct'],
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

    // Instantly notify HomeScreen to show newly published reel at top of Home & Reels feed
    HomeScreen.newPostNotifier.value = initialFeedItem;

    // Create and launch real-time background upload task
    final uploadTask = UploadTaskInfo(
      id: 'upload_${feedItemId}',
      feedItemId: feedItemId,
      mediaPath: mediaPath,
      isVideo: effectiveIsReel,
      isPostMode: widget.isPostMode,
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
      commentsDisabled: !_allowComments,
      likesDisabled: !_allowLikes,
      sharesDisabled: !_allowSharing,
    );
    ReelUploadManager.instance.startUpload(uploadTask);

    // 1. Immediately return to Home Screen like Instagram silently!
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  static Future<void> _startBackgroundUploadAndCleanup({
    required int feedItemId,
    required String mediaPath,
    required bool isVideo,
    bool isPostMode = false,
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
    bool commentsDisabled = false,
    bool likesDisabled = false,
    bool sharesDisabled = false,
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
            final uploadUri = Uri.parse('${ApiConfig.baseUrl}/user/upload-media');
            final bytes = await file.readAsBytes();
            final res = await http.post(
              uploadUri,
              headers: {
                'x-file-name': uniqueFileName,
                'Content-Type': 'application/octet-stream',
              },
              body: bytes,
            ).timeout(const Duration(seconds: 180));
            if (res.statusCode == 200) {
              final data = jsonDecode(res.body);
              if (data['url'] != null && data['url'].toString().isNotEmpty) {
                return data['url'].toString();
              }
            }
          } catch (e) {
            debugPrint("Direct server video upload error: $e");
          }
          return null;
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
              final thumbBytes = await customFile.readAsBytes();
              final uploadUri = Uri.parse('${ApiConfig.baseUrl}/user/upload-media');
              final res = await http.post(
                uploadUri,
                headers: {
                  'x-file-name': thumbFileName,
                  'Content-Type': 'application/octet-stream',
                },
                body: thumbBytes,
              ).timeout(const Duration(seconds: 60));
              if (res.statusCode == 200) {
                final data = jsonDecode(res.body);
                if (data['url'] != null && data['url'].toString().isNotEmpty) {
                  return data['url'].toString();
                }
              }
            } catch (e) {
              debugPrint("Direct server thumb upload error: $e");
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
    final bool isActuallyVideo = isVideo || (actualPathToUpload.isNotEmpty && (actualPathToUpload.endsWith('.mp4') || actualPathToUpload.endsWith('.mov')));
    final newFeedItem = {
      'id': feedItemId,
      'type': isActuallyVideo ? 'REEL' : 'POST',
      'videoUrl': isActuallyVideo ? uploadedMediaUrl : null,
      'localVideoPath': isActuallyVideo ? (actualPathToUpload.isNotEmpty ? actualPathToUpload : uploadedMediaUrl) : null,
      'localImagePath': isActuallyVideo ? null : actualPathToUpload,
      'imageUrl': isActuallyVideo ? ((thumbUrl != null && thumbUrl.isNotEmpty) ? thumbUrl : (customCoverPath ?? '')) : uploadedMediaUrl,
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
      'comments_disabled': commentsDisabled,
      'likes_disabled': likesDisabled,
      'shares_disabled': sharesDisabled,
      'userPhoto': currentUserPhoto,
      'coverImage': prefs.getString('shopCoverImage') ?? '',
      'shopCoverImage': prefs.getString('shopCoverImage') ?? '',
      'location': selectedLocation,
      if (isDealEnabled && selectedDeal != null) 'dealTitle': selectedDeal['title'],
      if (isDealEnabled && selectedDeal != null) 'dealDescription': selectedDeal['description'],
      if (isDealEnabled && selectedDeal != null) 'dealPrice': selectedDeal['offerPrice'] ?? selectedDeal['price'],
      if (isDealEnabled && selectedDeal != null) 'offerPrice': selectedDeal['offerPrice'] ?? selectedDeal['price'],
      if (isDealEnabled && selectedDeal != null) 'originalPrice': selectedDeal['originalPrice'],
      if (isDealEnabled && selectedDeal != null) 'discount': selectedDeal['discount'],
      if (isDealEnabled && selectedDeal != null) 'dealExpiry': selectedDeal['dealExpiry'],
      if (isDealEnabled && selectedDeal != null) 'dealExpiryDateTime': selectedDeal['dealExpiryDateTime'] ?? selectedDeal['dealExpiry'],
      if (isDealEnabled && selectedDeal != null) 'dealSwipeLimit': selectedDeal['dealSwipeLimit'] ?? selectedDeal['maxSwipes'] ?? 1,
      if (isDealEnabled && selectedDeal != null) 'maxSwipes': selectedDeal['maxSwipes'] ?? selectedDeal['dealSwipeLimit'] ?? 1,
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
      body: isPostMode ? 'Your post is now live on Balt.' : 'Your reel is now live on Balt.',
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
          try {
            drafts = json.decode(content);
          } catch (_) {
            drafts = [];
          }
        }
      }

      final List<Map<String, dynamic>> cleanVideoClips = (widget.videoClips ?? []).map((c) {
        final map = Map<String, dynamic>.from(c);
        map.remove('thumbnailBytes'); // Strip raw Uint8List so json.encode succeeds
        return map;
      }).toList();

      final currentDraftId = widget.draftId ?? 'draft_${DateTime.now().millisecondsSinceEpoch}';

      final draftMap = {
        'id': currentDraftId,
        'isVideo': widget.isVideo,
        'mediaPath': widget.mediaPath,
        'customCoverPath': _customCoverPath,
        'coverImagePath': _customCoverPath,
        'caption': _captionController.text,
        'selectedFilterName': widget.filterName,
        'isMuted': widget.isMuted,
        'videoVolume': widget.videoVolume,
        'musicVolume': widget.musicVolume,
        'imageDurationMs': widget.imageDurationMs,
        'audioTitle': widget.audioTitle,
        'audioUrl': widget.audioUrl,
        'audioPath': widget.audioPath,
        'trimStartMs': widget.trimStartMs,
        'trimEndMs': widget.trimEndMs,
        'videoClips': cleanVideoClips,
        'audioClips': widget.audioClips ?? [],
        'textClips': widget.textClips ?? [],
        'stickers': widget.stickers ?? [],
        'selectedDeal': _selectedDeal,
        'isDealEnabled': _isDealEnabled,
        'selectedLocation': _selectedLocation,
        'alsoShareToFeed': _alsoShareToFeed,
        'dateCreated': DateTime.now().toIso8601String(),
      };

      final existingIdx = drafts.indexWhere((d) => d['id'] == currentDraftId);
      if (existingIdx >= 0) {
        drafts[existingIdx] = draftMap;
      } else {
        drafts.insert(0, draftMap);
      }
      await file.writeAsString(json.encode(drafts));
      debugPrint("Draft successfully saved to drafts.json from PublishReelScreen!");

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Saved to drafts'),
            backgroundColor: Color(0xFF2C2C2E),
            duration: Duration(seconds: 2),
          ),
        );
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    } catch (e, stack) {
      debugPrint("Error saving draft in PublishReelScreen: $e\n$stack");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to save draft: $e'),
            backgroundColor: const Color(0xFFED4956),
          ),
        );
      }
    }
  }

  Widget _buildFallbackThumbnail() {
    final clipData = _videoClipsData.isNotEmpty ? _videoClipsData[_currentClipIndex] : null;
    final bool isFitMode = clipData != null ? (clipData['isFitMode'] != false) : true;
    final BoxFit fitMode = isFitMode ? BoxFit.contain : BoxFit.cover;

    if (_customCoverPath != null && _customCoverPath!.isNotEmpty) {
      return _customCoverPath!.startsWith('http')
          ? Image.network(_customCoverPath!, fit: fitMode)
          : Image.file(File(_customCoverPath!), fit: fitMode);
    }
    if (_thumbnailBytes != null && _thumbnailBytes!.isNotEmpty) {
      return Image.memory(
        _thumbnailBytes!,
        fit: fitMode,
        errorBuilder: (_, err, __) {
          debugPrint('[TextRasterTrace] _thumbnailBytes decode failed: $err');
          return Container(color: Colors.black);
        },
      );
    }
    if (_videoClipsData.isNotEmpty && _videoClipsData.first['thumbnailBytes'] != null) {
      final tb = _videoClipsData.first['thumbnailBytes'];
      if (tb is Uint8List && tb.isNotEmpty) {
        return Image.memory(
          tb,
          fit: fitMode,
          errorBuilder: (_, err, __) {
            debugPrint('[TextRasterTrace] _videoClipsData thumbnailBytes decode failed: $err');
            return Container(color: Colors.black);
          },
        );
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
      return Image.file(File(firstClipPath), fit: fitMode);
    }
    if (firstClipPath.startsWith('http')) {
      return Image.network(firstClipPath, fit: fitMode, errorBuilder: (_, __, ___) => Container(color: Colors.black));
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

  List<Map<String, dynamic>> getActiveTextClips(Duration position) {
    return getActiveTextClipsFromList(widget.textClips, position, screen: 'PREVIEW', mode: 'COVER_THUMBNAIL');
  }

  Widget _buildActiveTextOverlay(Map<String, dynamic> tc, double parentWidth, double parentHeight) {
    return ReelTextOverlayWidget(
      clipData: tc,
      parentWidth: parentWidth,
      parentHeight: parentHeight,
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isBackgroundProcessing = widget.isVideo && 
        backgroundExportNotifier.value == null && 
        (widget.mediaPath.isNotEmpty && !File(widget.mediaPath).existsSync());
    final clipData = _videoClipsData.isNotEmpty ? _videoClipsData[_currentClipIndex] : null;
    final bool isFitMode = clipData != null ? (clipData['isFitMode'] != false) : true;
    final activeFilterName = clipData?['filterName'] ?? widget.filterName;

    Widget previewMedia;
    if (!_isPreviewPlaying) {
      previewMedia = _buildFallbackThumbnail();
    } else {
      if (widget.isVideo) {
        previewMedia = ValueListenableBuilder<VideoPlayerController?>(
          valueListenable: _segmentPlayer.activeControllerNotifier,
          builder: (context, activeCtrl, _) {
            final ctrl = activeCtrl ?? _videoPlayerController;
            if (ctrl != null && ctrl.value.isInitialized) {
              return FittedBox(
                fit: isFitMode ? BoxFit.contain : BoxFit.cover,
                child: SizedBox(
                  width: ctrl.value.size.width > 0 ? ctrl.value.size.width : 1080,
                  height: ctrl.value.size.height > 0 ? ctrl.value.size.height : 1920,
                  child: VideoPlayer(ctrl),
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
    if (filter != null && !_isCompiledVideoLoaded) {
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
          ..rotateZ(clipRotation)
          ..scale(clipScale),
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
              decoration: const BoxDecoration(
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
        if (!_isCompiledVideoLoaded) ...[
          if (!_isPreviewPlaying) ...[
            if (widget.textClips != null && widget.textClips!.isNotEmpty)
              for (final tc in getActiveTextClips(Duration.zero))
                _buildActiveTextOverlay(tc, 160, 284),
          ] else ...[
            ValueListenableBuilder<VideoPlayerController?>(
              valueListenable: _segmentPlayer.activeControllerNotifier,
              builder: (context, activeCtrl, _) {
                final ctrl = activeCtrl ?? _videoPlayerController;
                if (ctrl == null || !ctrl.value.isInitialized) {
                  return const SizedBox.shrink();
                }
                return AnimatedBuilder(
                  animation: ctrl,
                  builder: (context, _) {
                    final int posMs = ctrl.value.position.inMilliseconds;
                    final activeClips = getActiveTextClips(Duration(milliseconds: posMs));
                    return Stack(
                      children: activeClips.map((tc) => _buildActiveTextOverlay(tc, 160, 284)).toList(),
                    );
                  },
                );
              },
            ),
          ],
          if (widget.stickers != null && widget.stickers!.isNotEmpty)
            for (int i = 0; i < widget.stickers!.length; i++)
              Positioned(
                left: (widget.stickerPositions != null && i < widget.stickerPositions!.length)
                    ? ((widget.stickerPositions![i]['dx'] ?? 150.0) * (160.0 / 360.0))
                    : (20.0 + (i * 20)),
                top: (widget.stickerPositions != null && i < widget.stickerPositions!.length)
                    ? ((widget.stickerPositions![i]['dy'] ?? 250.0) * (284.0 / 640.0))
                    : (60.0 + (i * 20)),
                child: Transform(
                  alignment: Alignment.center,
                  transform: Matrix4.identity()
                    ..rotateZ((widget.stickerRotations != null && i < widget.stickerRotations!.length) ? widget.stickerRotations![i] : 0.0)
                    ..scale((widget.stickerScales != null && i < widget.stickerScales!.length) ? widget.stickerScales![i] : 1.0),
                  child: Text(
                    widget.stickers![i],
                    style: const TextStyle(fontSize: 22),
                  ),
                ),
              ),
        ],
      ],
    );

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Color(0xFF0F172A), size: 24),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          widget.isPostMode ? 'New post' : 'New reel',
          style: const TextStyle(
            color: Color(0xFF0F172A),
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
                        onTap: (widget.isPostMode || !_isActuallyVideo) ? null : _openVideoPreviewScreen,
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
                                    color: Colors.black.withOpacity(0.16),
                                    blurRadius: 12,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(20),
                                child: thumbnailWidget,
                              ),
                            ),
                            if (!widget.isPostMode && _isActuallyVideo) ...[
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
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(height: 20),

                    // Write Caption Text Field
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: TextField(
                        controller: _captionController,
                        maxLines: 4,
                        minLines: 2,
                        style: const TextStyle(color: Color(0xFF0F172A), fontSize: 15),
                        decoration: const InputDecoration(
                          hintText: 'Write a caption and add hashtags...',
                          hintStyle: TextStyle(color: Color(0xFF94A3B8), fontSize: 15),
                          border: InputBorder.none,
                        ),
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

                    // Enable / Disable Deal Switch Row + Inline Expiry Date & Time Field
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.03),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.local_offer_outlined, color: Color(0xFF0B6638), size: 24),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Text(
                                  _isDealEnabled
                                      ? (_selectedDeal == null ? 'Deal Enabled (Tap to setup)' : 'Deal: ${_selectedDeal!['title']}')
                                      : 'Add deal',
                                  style: TextStyle(
                                    color: const Color(0xFF0F172A),
                                    fontSize: 16,
                                    fontWeight: _isDealEnabled ? FontWeight.bold : FontWeight.w600,
                                  ),
                                ),
                              ),
                              Switch(
                                value: _isDealEnabled,
                                activeColor: const Color(0xFF0B6638),
                                  onChanged: (value) {
                                    setState(() {
                                      _isDealEnabled = value;
                                      if (value && _selectedDeal == null) {
                                        final defaultExp = DateTime.now().add(const Duration(days: 7));
                                        _selectedDeal = {
                                          'title': 'Curry, Rice & Naan Deal',
                                          'offerPrice': '£13.99',
                                          'price': '£13.99',
                                          'originalPrice': '£17.99',
                                          'discount': '20% OFF',
                                          'offerType': 'Meal Deal',
                                          'buyProduct': 'Chicken Tikka Masala',
                                          'getProduct': 'Rice & Naan',
                                          'description': 'A feast of favourites, made for sharing. Curry, Rice & Naan Deal on Chicken Tikka Masala. Terms apply.',
                                          'availableThrough': 'In restaurant only',
                                          'dealExpiry': defaultExp.toIso8601String(),
                                          'dealExpiryDateTime': defaultExp.toIso8601String(),
                                          'dealSwipeLimit': 1,
                                          'maxSwipes': 1,
                                        };
                                        _showAddDealModal();
                                      }
                                    });
                                  },
                                ),
                              ],
                            ),
                            if (_isDealEnabled) ...[
                              const Divider(color: Color(0xFFE2E8F0), height: 14),
                              if (_selectedDeal != null) ...[
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  children: [
                                    if ((_selectedDeal!['offerPrice'] ?? _selectedDeal!['price']) != null)
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFECFDF5),
                                          borderRadius: BorderRadius.circular(8),
                                          border: Border.all(color: const Color(0xFFA7F3D0)),
                                        ),
                                        child: Text(
                                          'Offer: ${_selectedDeal!['offerPrice'] ?? _selectedDeal!['price']}',
                                          style: const TextStyle(color: Color(0xFF065F46), fontSize: 12, fontWeight: FontWeight.w700),
                                        ),
                                      ),
                                    if (_selectedDeal!['discount'] != null && _selectedDeal!['discount'].toString().trim().isNotEmpty)
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFFFF7ED),
                                          borderRadius: BorderRadius.circular(8),
                                          border: Border.all(color: const Color(0xFFFED7AA)),
                                        ),
                                        child: Text(
                                          'Discount: ${_selectedDeal!['discount']}',
                                          style: const TextStyle(color: Color(0xFFC2410C), fontSize: 12, fontWeight: FontWeight.w700),
                                        ),
                                      ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFEFF6FF),
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(color: const Color(0xFFBFDBFE)),
                                      ),
                                      child: Text(
                                        'Can Swipe: ${_selectedDeal!['dealSwipeLimit'] ?? _selectedDeal!['maxSwipes'] ?? 1}x',
                                        style: const TextStyle(color: Color(0xFF1D4ED8), fontSize: 12, fontWeight: FontWeight.w700),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                              ],
                              // Inline Expiry Date & Time Field
                              const Text(
                                'Expiry Date & Time (Deal auto-removes after expiry)',
                                style: TextStyle(
                                  color: Color(0xFF475569),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Builder(
                                builder: (ctx) {
                                  final currentExpiryDt = parseDealExpiryDateTime(
                                        _selectedDeal?['dealExpiryDateTime'] ?? _selectedDeal?['dealExpiry'],
                                      ) ??
                                      DateTime.now().add(const Duration(days: 7));
                                  final dateLabel = '${currentExpiryDt.day.toString().padLeft(2, '0')}/${currentExpiryDt.month.toString().padLeft(2, '0')}/${currentExpiryDt.year}';
                                  final timeLabel = TimeOfDay.fromDateTime(currentExpiryDt).format(ctx);

                                  return Row(
                                    children: [
                                      Expanded(
                                        child: InkWell(
                                          borderRadius: BorderRadius.circular(10),
                                          onTap: () async {
                                            final pickedDate = await showDatePicker(
                                              context: context,
                                              initialDate: currentExpiryDt.isBefore(DateTime.now()) ? DateTime.now() : currentExpiryDt,
                                              firstDate: DateTime.now(),
                                              lastDate: DateTime.now().add(const Duration(days: 365)),
                                            );
                                            if (pickedDate != null) {
                                              final updatedDt = DateTime(
                                                pickedDate.year,
                                                pickedDate.month,
                                                pickedDate.day,
                                                currentExpiryDt.hour,
                                                currentExpiryDt.minute,
                                              );
                                              setState(() {
                                                _selectedDeal ??= {
                                                  'title': 'Curry, Rice & Naan Deal',
                                                  'offerPrice': '£13.99',
                                                  'price': '£13.99',
                                                  'originalPrice': '£17.99',
                                                  'discount': '20% OFF',
                                                  'dealSwipeLimit': 1,
                                                  'maxSwipes': 1,
                                                };
                                                _selectedDeal!['dealExpiry'] = updatedDt.toIso8601String();
                                                _selectedDeal!['dealExpiryDateTime'] = updatedDt.toIso8601String();
                                              });
                                            }
                                          },
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFF8FAFC),
                                              borderRadius: BorderRadius.circular(10),
                                              border: Border.all(color: const Color(0xFFCBD5E1)),
                                            ),
                                            child: Row(
                                              children: [
                                                const Icon(Icons.calendar_today_outlined, size: 16, color: Color(0xFF0B6638)),
                                                const SizedBox(width: 8),
                                                Expanded(
                                                  child: Text(
                                                    dateLabel,
                                                    style: const TextStyle(color: Color(0xFF0F172A), fontSize: 13, fontWeight: FontWeight.w600),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: InkWell(
                                          borderRadius: BorderRadius.circular(10),
                                          onTap: () async {
                                            final pickedTime = await showTimePicker(
                                              context: context,
                                              initialTime: TimeOfDay.fromDateTime(currentExpiryDt),
                                            );
                                            if (pickedTime != null) {
                                              final updatedDt = DateTime(
                                                currentExpiryDt.year,
                                                currentExpiryDt.month,
                                                currentExpiryDt.day,
                                                pickedTime.hour,
                                                pickedTime.minute,
                                              );
                                              setState(() {
                                                _selectedDeal ??= {
                                                  'title': 'Curry, Rice & Naan Deal',
                                                  'offerPrice': '£13.99',
                                                  'price': '£13.99',
                                                  'originalPrice': '£17.99',
                                                  'discount': '20% OFF',
                                                  'dealSwipeLimit': 1,
                                                  'maxSwipes': 1,
                                                };
                                                _selectedDeal!['dealExpiry'] = updatedDt.toIso8601String();
                                                _selectedDeal!['dealExpiryDateTime'] = updatedDt.toIso8601String();
                                              });
                                            }
                                          },
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFF8FAFC),
                                              borderRadius: BorderRadius.circular(10),
                                              border: Border.all(color: const Color(0xFFCBD5E1)),
                                            ),
                                            child: Row(
                                              children: [
                                                const Icon(Icons.access_time_rounded, size: 16, color: Color(0xFF0B6638)),
                                                const SizedBox(width: 8),
                                                Expanded(
                                                  child: Text(
                                                    timeLabel,
                                                    style: const TextStyle(color: Color(0xFF0F172A), fontSize: 13, fontWeight: FontWeight.w600),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  );
                                },
                              ),
                              const SizedBox(height: 12),

                              // Inline Deal Swipe Count Selector (e.g., 1, 2, 3, 5, 10 times)
                              const Text(
                                'Deal Swipe Count (Select how many times user can swipe)',
                                style: TextStyle(
                                  color: Color(0xFF475569),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Builder(
                                builder: (ctx) {
                                  final int currentSwipeLimit = int.tryParse(
                                        (_selectedDeal?['dealSwipeLimit'] ?? _selectedDeal?['maxSwipes'] ?? '1').toString(),
                                      ) ??
                                      1;
                                  return Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    crossAxisAlignment: WrapCrossAlignment.center,
                                    children: [
                                      for (final countVal in [1, 2, 3, 5, 10])
                                        InkWell(
                                          borderRadius: BorderRadius.circular(8),
                                          onTap: () {
                                            setState(() {
                                              _selectedDeal ??= {
                                                'title': 'Curry, Rice & Naan Deal',
                                                'offerPrice': '£13.99',
                                                'price': '£13.99',
                                                'originalPrice': '£17.99',
                                                'discount': '20% OFF',
                                              };
                                              _selectedDeal!['dealSwipeLimit'] = countVal;
                                              _selectedDeal!['maxSwipes'] = countVal;
                                            });
                                          },
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                                            decoration: BoxDecoration(
                                              color: currentSwipeLimit == countVal
                                                  ? const Color(0xFF0B6638)
                                                  : const Color(0xFFF8FAFC),
                                              borderRadius: BorderRadius.circular(8),
                                              border: Border.all(
                                                color: currentSwipeLimit == countVal
                                                    ? const Color(0xFF0B6638)
                                                    : const Color(0xFFCBD5E1),
                                              ),
                                            ),
                                            child: Text(
                                              countVal == 1 ? '1 Time' : '$countVal Times',
                                              style: TextStyle(
                                                color: currentSwipeLimit == countVal
                                                    ? Colors.white
                                                    : const Color(0xFF0F172A),
                                                fontSize: 12,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ),
                                        ),
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          InkWell(
                                            onTap: () {
                                              if (currentSwipeLimit > 1) {
                                                setState(() {
                                                  _selectedDeal!['dealSwipeLimit'] = currentSwipeLimit - 1;
                                                  _selectedDeal!['maxSwipes'] = currentSwipeLimit - 1;
                                                });
                                              }
                                            },
                                            borderRadius: BorderRadius.circular(8),
                                            child: Container(
                                              width: 28,
                                              height: 28,
                                              decoration: BoxDecoration(
                                                color: const Color(0xFFF1F5F9),
                                                borderRadius: BorderRadius.circular(8),
                                                border: Border.all(color: const Color(0xFFCBD5E1)),
                                              ),
                                              child: const Icon(Icons.remove, size: 15, color: Color(0xFF0F172A)),
                                            ),
                                          ),
                                          Padding(
                                            padding: const EdgeInsets.symmetric(horizontal: 8),
                                            child: Text(
                                              '${currentSwipeLimit}x',
                                              style: const TextStyle(
                                                color: Color(0xFF0F172A),
                                                fontSize: 13,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ),
                                          InkWell(
                                            onTap: () {
                                              setState(() {
                                                _selectedDeal ??= {
                                                  'title': 'Curry, Rice & Naan Deal',
                                                  'offerPrice': '£13.99',
                                                  'price': '£13.99',
                                                  'originalPrice': '£17.99',
                                                  'discount': '20% OFF',
                                                };
                                                _selectedDeal!['dealSwipeLimit'] = currentSwipeLimit + 1;
                                                _selectedDeal!['maxSwipes'] = currentSwipeLimit + 1;
                                              });
                                            },
                                            borderRadius: BorderRadius.circular(8),
                                            child: Container(
                                              width: 28,
                                              height: 28,
                                              decoration: BoxDecoration(
                                                color: const Color(0xFFF1F5F9),
                                                borderRadius: BorderRadius.circular(8),
                                                border: Border.all(color: const Color(0xFFCBD5E1)),
                                              ),
                                              child: const Icon(Icons.add, size: 15, color: Color(0xFF0F172A)),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  );
                                },
                              ),
                              const SizedBox(height: 8),
                              InkWell(
                                onTap: _showAddDealModal,
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 8),
                                  child: Row(
                                    children: [
                                      Text(
                                        _selectedDeal == null ? 'Setup Deal Offer Details' : 'Edit Deal Offer Details',
                                        style: const TextStyle(color: Color(0xFF007AFF), fontSize: 14, fontWeight: FontWeight.bold),
                                      ),
                                      const Spacer(),
                                      const Icon(Icons.chevron_right, color: Color(0xFF64748B), size: 20),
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
                              backgroundColor: Colors.white,
                              selectedColor: const Color(0xFF007AFF),
                              labelStyle: TextStyle(
                                color: isSelected ? Colors.white : const Color(0xFF334155),
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                                side: BorderSide(color: isSelected ? const Color(0xFF007AFF) : const Color(0xFFE2E8F0)),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),

                    const SizedBox(height: 14),

                    // Interaction Settings Card (Comments, Likes, Sharing)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Padding(
                            padding: EdgeInsets.only(bottom: 10),
                            child: Text(
                              'Interaction Settings',
                              style: TextStyle(color: Color(0xFF475569), fontSize: 13, fontWeight: FontWeight.bold),
                            ),
                          ),
                          // Comments Switch
                          Row(
                            children: [
                              Icon(
                                _allowComments ? Icons.chat_bubble_outline : Icons.speaker_notes_off_outlined,
                                color: const Color(0xFF0F172A),
                                size: 20,
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text('Comments', style: TextStyle(color: Color(0xFF0F172A), fontSize: 15, fontWeight: FontWeight.w600)),
                                    Text(
                                      _allowComments ? 'Allow comments on this post' : 'Comments turned off (hidden)',
                                      style: TextStyle(color: _allowComments ? const Color(0xFF64748B) : const Color(0xFFFF9800), fontSize: 12),
                                    ),
                                  ],
                                ),
                              ),
                              Switch(
                                value: _allowComments,
                                activeColor: const Color(0xFF007AFF),
                                onChanged: (val) {
                                  setState(() {
                                    _allowComments = val;
                                  });
                                },
                              ),
                            ],
                          ),
                          const Divider(color: Color(0xFFE2E8F0), height: 16),

                          // Likes Switch
                          Row(
                            children: [
                              Icon(
                                _allowLikes ? Icons.favorite_border : Icons.heart_broken_outlined,
                                color: const Color(0xFF0F172A),
                                size: 20,
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text('Likes', style: TextStyle(color: Color(0xFF0F172A), fontSize: 15, fontWeight: FontWeight.w600)),
                                    Text(
                                      _allowLikes ? 'Show likes and allow liking' : 'Likes turned off (hidden)',
                                      style: TextStyle(color: _allowLikes ? const Color(0xFF64748B) : const Color(0xFFFF9800), fontSize: 12),
                                    ),
                                  ],
                                ),
                              ),
                              Switch(
                                value: _allowLikes,
                                activeColor: const Color(0xFF007AFF),
                                onChanged: (val) {
                                  setState(() {
                                    _allowLikes = val;
                                  });
                                },
                              ),
                            ],
                          ),
                          const Divider(color: Color(0xFFE2E8F0), height: 16),

                          // Sharing Switch
                          Row(
                            children: [
                              Icon(
                                _allowSharing ? Icons.send_rounded : Icons.send_and_archive_outlined,
                                color: const Color(0xFF0F172A),
                                size: 20,
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text('Sharing', style: TextStyle(color: Color(0xFF0F172A), fontSize: 15, fontWeight: FontWeight.w600)),
                                    Text(
                                      _allowSharing ? 'Allow sharing this post' : 'Sharing turned off (hidden)',
                                      style: TextStyle(color: _allowSharing ? const Color(0xFF64748B) : const Color(0xFFFF9800), fontSize: 12),
                                    ),
                                  ],
                                ),
                              ),
                              Switch(
                                value: _allowSharing,
                                activeColor: const Color(0xFF007AFF),
                                onChanged: (val) {
                                  setState(() {
                                    _allowSharing = val;
                                  });
                                },
                              ),
                            ],
                          ),
                        ],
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
                color: Colors.white,
                border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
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
                          child: OutlinedButton(
                            onPressed: _isPublishing ? null : _onSaveDraftPressed,
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFF0F172A),
                              side: const BorderSide(color: Color(0xFFCBD5E1)),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: const Text(
                              'Save draft',
                              style: TextStyle(
                                color: Color(0xFF0F172A),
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
                  Text(
                    widget.isPostMode ? 'Learn more about Posts.' : 'Learn more about Reels.',
                    style: const TextStyle(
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
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: const Color(0xFF0F172A), size: 16),
            const SizedBox(width: 6),
            Text(
              label,
              style: const TextStyle(
                color: Color(0xFF0F172A),
                fontSize: 13,
                fontWeight: FontWeight.w600,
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
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14),
        onTap: onTap,
        leading: Icon(icon, color: const Color(0xFF0F172A), size: 22),
        title: Text(
          title,
          style: const TextStyle(color: Color(0xFF0F172A), fontSize: 15, fontWeight: FontWeight.w600),
        ),
        trailing: const Icon(Icons.chevron_right, color: Color(0xFF64748B), size: 22),
      ),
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
  final List<Map<String, double>>? stickerPositions;
  final List<double>? stickerScales;
  final List<double>? stickerRotations;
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
    this.stickerPositions,
    this.stickerScales,
    this.stickerRotations,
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
  bool _isVideoReady = false;
  bool _isAudioReady = false;
  final Set<int> _audioLoadingClips = <int>{};
  final Set<int> _audioPlayingClips = <int>{};
  final List<StreamSubscription> _audioSubscriptions = [];
  Timer? _hideControlsTimer;
  Duration _currentPosition = Duration.zero;
  Duration _totalDuration = const Duration(seconds: 15);
  Timer? _progressTimer;

  bool _isWaitingForNextPortion = false;
  int _waitingPortionIndex = -1;

  TransitionType? _previewTransitionType;
  double _previewTransitionProgress = 0.0;
  Map<String, dynamic>? _previewTargetClip;
  int _previewTargetClipIndex = -1;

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
    // Keep per-clip playback active in ReelVideoPreviewScreen so live transitions,
    // filters, transforms, text overlays, and stickers match EditReelScreen 1:1
    // without switching to a master video that would either disable Flutter transitions
    // or double-apply filters/overlays.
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
    if (_videoClipsData.length > 1) return true;
    if (RenderManager.instance.isFinalReady && RenderManager.instance.preparedFinalPath != null) return true;
    if (_videoClipsData.isNotEmpty) {
      return _videoClipsData.any((c) {
        final isVid = c['isVideo'] == true;
        final path = (c['mediaPath'] ?? c['mockUrl'] ?? '').toString().toLowerCase();
        final isImg = path.endsWith('.jpg') || path.endsWith('.jpeg') || path.endsWith('.png') || path.endsWith('.webp');
        return isVid || (!isImg && path.isNotEmpty && (path.endsWith('.mp4') || path.endsWith('.mov') || path.endsWith('.mkv')));
      });
    }
    if (!widget.isVideo) return false;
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
    final int previewTrimDurMs = (widget.trimEndMs > widget.trimStartMs)
        ? (widget.trimEndMs - widget.trimStartMs)
        : 15000;
    debugPrint('[MusicTrim] SCREEN = PREVIEW');
    debugPrint('[MusicTrim] musicStartMs = ${widget.trimStartMs}');
    debugPrint('[MusicTrim] musicEndMs = ${widget.trimEndMs}');
    debugPrint('[MusicTrim] musicDurationMs = $previewTrimDurMs');
    debugPrint('[MusicTrim] videoStartMs = 0');
    debugPrint('[MusicTrim] previewStartMs = ${widget.trimStartMs}');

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

    _initAllMedia();
  }

  Future<void> _initAllMedia() async {
    await _initVideoPlayback();
    await _initAudioPlayback();
    if (_isDisposed || !mounted) return;
    _syncTimelinePlayback(force: true);
    _syncAudioTracks();
    if (_isPlaying) {
      _startProgressTimer();
    }
    _startHideControlsTimer();
  }

  Future<void> _initVideoPlayback() async {
    if (!_isActuallyVideo) {
      debugPrint('[ReelPreviewLogcat] Skipping _segmentPlayer initialization because item is an image reel.');
      return;
    }
    final totalClips = _videoClipsData.isNotEmpty ? _videoClipsData.length : 1;
    final readyList = RenderManager.instance.readySegments;

    final initialList = List<String?>.filled(totalClips, null);
    final trimStartsList = List<int>.filled(totalClips, 0);
    for (int i = 0; i < totalClips; i++) {
      final c = i < _videoClipsData.length ? _videoClipsData[i] : null;
      final bool isClipVideo = c != null
          ? ((c['isVideo'] ?? widget.isVideo) == true)
          : widget.isVideo;
      if (!isClipVideo) {
        initialList[i] = null; // Image clip
        continue;
      }
      final String? pathFromClip = c?['mediaPath']?.toString() ?? c?['mockUrl']?.toString() ?? c?['path']?.toString();
      if (pathFromClip != null && pathFromClip.isNotEmpty && File(pathFromClip).existsSync()) {
        initialList[i] = pathFromClip;
        trimStartsList[i] = (c?['trimStartMs'] as num?)?.toInt() ?? 0;
      } else if (i < readyList.length && readyList[i] != null && File(readyList[i]!).existsSync()) {
        initialList[i] = readyList[i];
        trimStartsList[i] = 0;
      } else if (widget.mediaPath.isNotEmpty && File(widget.mediaPath).existsSync()) {
        initialList[i] = widget.mediaPath;
        trimStartsList[i] = (c?['trimStartMs'] as num?)?.toInt() ?? 0;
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
    _isVideoReady = false;
    _currentPlayingClipIndex = 0;

    await _segmentPlayer.initialize(
      initialSegments: initialList,
      segmentTrimStartsMs: trimStartsList,
      totalExpectedSegments: totalClips,
      masterPath: null,
      hasBackgroundAudio: hasMusic,
      isMuted: widget.isMuted,
      videoVolume: widget.videoVolume,
    );

    final bool isFirstClipVideo = _videoClipsData.isNotEmpty
        ? ((_videoClipsData[0]['isVideo'] ?? _isActuallyVideo) == true)
        : _isActuallyVideo;
    if (isFirstClipVideo) {
      final startOffset = _videoClipsData.isNotEmpty ? ((_videoClipsData[0]['trimStartMs'] as num?)?.toInt() ?? 0) : 0;
      await _segmentPlayer.seekToSegmentAndOffset(0, startOffset, globalTargetMs: 0, isManualSeek: true);
    }
    _isVideoReady = true;
    debugPrint('[ReelPreviewLogcat] ✅ _isVideoReady = true for ReelVideoPreviewScreen');

    _segmentPlayer.onLoop = () {
      if (_isDisposed || !mounted) return;
      debugPrint('[ReelPreviewLogcat] 🔁 Segment player looped.');
    };
  }

  int _loopCount = 0;
  int _currentPlayingClipIndex = -1;
  DateTime? _lastTimerTick;

  void _resetAndPlayAudio() {
    _loopCount++;
    _audioLoadingClips.clear();
    _audioPlayingClips.clear();

    debugPrint('''
[ReelPreviewLogcat] 🔁 _resetAndPlayAudio (Loop #$_loopCount):
  - Master Timeline Reset : 0 ms
  - Resetting ${_audioPlayersList.length} audio tracks for loop at 0:00...
''');
    if (_previewAudioPlayer != null) {
      if (_isPlaying && !_isDisposed && mounted) {
        _audioPlayingClips.add(0);
      }
      _previewAudioPlayer!.seek(Duration(milliseconds: widget.trimStartMs)).then((_) {
        if (_isPlaying && !_isDisposed && mounted) {
          _previewAudioPlayer!.resume().catchError((_) {});
        }
      }).catchError((_) {});
    }
    for (int i = 0; i < _audioPlayersList.length && i < _audioClipsData.length; i++) {
      final p = _audioPlayersList[i];
      final ac = _audioClipsData[i];
      final int startTimeMs = (ac['startTimeMs'] as num?)?.toInt() ?? 0;
      final int trimStartMs = (ac['trimStartMs'] as num?)?.toInt() ?? widget.trimStartMs;

      if (startTimeMs == 0 && _isPlaying) {
        _audioPlayingClips.add(i);
        debugPrint('[ReelPreviewLogcat] 🔊 Resetting active audio clip #$i at 0:00 (trimStart: $trimStartMs ms)');
        p.seek(Duration(milliseconds: trimStartMs)).then((_) {
          if (_isPlaying && !_isDisposed && mounted && _audioPlayingClips.contains(i)) {
            p.resume().catchError((_) {});
          }
        }).catchError((_) {});
      } else {
        debugPrint('[ReelPreviewLogcat] ⏸ Pausing audio clip #$i at 0:00 (scheduled for ${startTimeMs}ms)');
        p.pause().catchError((_) {});
        p.seek(Duration(milliseconds: trimStartMs)).catchError((_) {});
      }
    }
  }

  void _syncAudioTracks() {
    if (_isDisposed || !mounted || !_isAudioReady) return;

    if (_audioPlayersList.isNotEmpty && _audioClipsData.isNotEmpty) {
      final int posMs = _currentPosition.inMilliseconds;
      for (int i = 0; i < _audioPlayersList.length && i < _audioClipsData.length; i++) {
        final player = _audioPlayersList[i];
        final ac = _audioClipsData[i];

        final int startTimeMs = (ac['startTimeMs'] as num?)?.toInt() ?? 0;
        final int durationMs = (ac['durationMs'] as num?)?.toInt() ?? _totalDuration.inMilliseconds;
        final int trimStartMs = (ac['trimStartMs'] as num?)?.toInt() ?? widget.trimStartMs;
        final int endTimeMs = startTimeMs + durationMs;

        final bool inRange = posMs >= startTimeMs && posMs < endTimeMs;

        if (inRange && _isPlaying && !_isWaitingForNextPortion && !_isCompleted) {
          if (_audioLoadingClips.contains(i)) continue;

          if (!_audioPlayingClips.contains(i)) {
            _audioLoadingClips.add(i);
            _audioPlayingClips.add(i);

            final int elapsedInClip = posMs - startTimeMs;
            final int targetSourceMs = trimStartMs + elapsedInClip;

            debugPrint('[ReelPreviewLogcat] 🎯 Starting audio clip #$i ("${ac['audioName'] ?? 'clip'}") at timeline ${posMs}ms (seek: ${targetSourceMs}ms)');
            player.seek(Duration(milliseconds: targetSourceMs)).then((_) {
              _audioLoadingClips.remove(i);
              if (_isPlaying && !_isDisposed && mounted && !_isCompleted && !_isWaitingForNextPortion && _audioPlayingClips.contains(i)) {
                player.resume().catchError((e) {
                  debugPrint('[ReelPreviewLogcat] clip #$i resume error: $e');
                });
              }
            }).catchError((e) {
              _audioLoadingClips.remove(i);
              _audioPlayingClips.remove(i);
            });
          }
        } else {
          if (_audioPlayingClips.contains(i) || _audioLoadingClips.contains(i)) {
            _audioPlayingClips.remove(i);
            _audioLoadingClips.remove(i);
            debugPrint('[ReelPreviewLogcat] ⏸ Pausing audio clip #$i ("${ac['audioName'] ?? 'clip'}") (timeline: ${posMs}ms, outside ${startTimeMs}-${endTimeMs}ms)');
            player.pause().catchError((_) {});
          }
        }
      }
    } else if (_previewAudioPlayer != null) {
      if (_isPlaying && !_isCompleted && !_isWaitingForNextPortion) {
        if (!_audioPlayingClips.contains(0)) {
          _audioPlayingClips.add(0);
          _previewAudioPlayer!.resume().catchError((_) {});
        }
      } else {
        if (_audioPlayingClips.contains(0)) {
          _audioPlayingClips.remove(0);
          _previewAudioPlayer!.pause().catchError((_) {});
        }
      }
    }
  }

  Future<void> _initAudioPlayback() async {
    if (_isDisposed || !mounted) return;
    _isAudioReady = false;
    _audioLoadingClips.clear();
    _audioPlayingClips.clear();

    debugPrint('[ReelPreviewLogcat] _initAudioPlayback starting...');
    final rawAudioClips = widget.audioClips;
    if (rawAudioClips != null && rawAudioClips.isNotEmpty) {
      _audioClipsData = List<Map<String, dynamic>>.from(rawAudioClips);
      debugPrint('[ReelPreviewLogcat] Processing ${_audioClipsData.length} audio clips in list:');
      for (int k = 0; k < _audioClipsData.length; k++) {
        final ac = _audioClipsData[k];
        final int startMs = (ac['startTimeMs'] as num?)?.toInt() ?? 0;
        final int durMs = (ac['durationMs'] as num?)?.toInt() ?? 0;
        final int trimMs = (ac['trimStartMs'] as num?)?.toInt() ?? 0;
        final int endMs = startMs + durMs;
        debugPrint('[MusicTrim] Clip #$k: "${ac['audioName'] ?? 'Audio'}" | Timeline: ${startMs}ms - ${endMs}ms (${durMs}ms) | SourceTrim: ${trimMs}ms');
      }
      for (int i = 0; i < _audioClipsData.length; i++) {
        if (_isDisposed || !mounted) return;
        final ac = _audioClipsData[i];
        final player = AudioPlayer();
        player.setAudioContext(AudioContext(
          android: const AudioContextAndroid(
            contentType: AndroidContentType.music,
            usageType: AndroidUsageType.media,
            audioFocus: AndroidAudioFocus.none,
          ),
          iOS: AudioContextIOS(
            category: AVAudioSessionCategory.ambient,
            options: const {},
          ),
        )).catchError((_) {});
        _audioPlayersList.add(player);

        final String? localPath = ac['localPath']?.toString() ?? ac['audioPath']?.toString();
        final String? audioUrl = ac['audioUrl']?.toString();

        Source source;
        if (localPath != null && localPath.isNotEmpty && File(localPath).existsSync()) {
          source = DeviceFileSource(localPath);
        } else if (audioUrl != null && audioUrl.isNotEmpty && audioUrl.startsWith('http')) {
          final cached = await AudioCacheManager.instance.getCachedFilePath(audioUrl);
          if (cached != null && File(cached).existsSync() && File(cached).lengthSync() > 1000) {
            source = DeviceFileSource(cached);
          } else {
            source = UrlSource(audioUrl);
            AudioCacheManager.instance.preCacheTrack(audioUrl).catchError((_) {});
          }
        } else if (widget.audioPath != null && File(widget.audioPath!).existsSync()) {
          source = DeviceFileSource(widget.audioPath!);
        } else if (widget.audioUrl != null && widget.audioUrl!.startsWith('http')) {
          final cached = await AudioCacheManager.instance.getCachedFilePath(widget.audioUrl!);
          if (cached != null && File(cached).existsSync() && File(cached).lengthSync() > 1000) {
            source = DeviceFileSource(cached);
          } else {
            source = UrlSource(widget.audioUrl!);
            AudioCacheManager.instance.preCacheTrack(widget.audioUrl!).catchError((_) {});
          }
        } else if (audioUrl != null && audioUrl.isNotEmpty) {
          source = UrlSource(audioUrl);
        } else if (localPath != null && localPath.isNotEmpty) {
          source = DeviceFileSource(localPath);
        } else {
          source = UrlSource('https://www.soundhelix.com/examples/mp3/SoundHelix-Song-1.mp3');
        }

        try {
          final int clipTrimStartMs = (ac['trimStartMs'] as num?)?.toInt() ?? 0;
          final double vol = (ac['volume'] as num?)?.toDouble() ?? 1.0;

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
            debugPrint('[ReelPreviewLogcat] Pre-seeking clip #$i to $clipTrimStartMs ms');
            await player.seek(Duration(milliseconds: clipTrimStartMs)).catchError((_) {});
          }
        } catch (e, st) {
          debugPrint('[ReelPreviewLogcat] Clip #$i ERROR during audio init: $e\n$st');
        }
      }

      if (_isDisposed || !mounted) return;
      _isAudioReady = true;
      _syncAudioTracks();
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
          player.setAudioContext(AudioContext(
            android: const AudioContextAndroid(
              contentType: AndroidContentType.music,
              usageType: AndroidUsageType.media,
              audioFocus: AndroidAudioFocus.none,
            ),
            iOS: AudioContextIOS(
              category: AVAudioSessionCategory.ambient,
              options: const {},
            ),
          )).catchError((_) {});
          _previewAudioPlayer = player;

          Source source;
          if (urlStr.startsWith('http')) {
            final cached = await AudioCacheManager.instance.getCachedFilePath(urlStr);
            if (cached != null && File(cached).existsSync() && File(cached).lengthSync() > 1000) {
              source = DeviceFileSource(cached);
            } else {
              source = UrlSource(urlStr);
              AudioCacheManager.instance.preCacheTrack(urlStr).catchError((_) {});
            }
          } else if (File(urlStr).existsSync()) {
            source = DeviceFileSource(urlStr);
          } else {
            source = UrlSource('https://www.soundhelix.com/examples/mp3/SoundHelix-Song-1.mp3');
          }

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
            debugPrint('[ReelPreviewLogcat] Seeking single audio to ${widget.trimStartMs} ms');
            await player.seek(Duration(milliseconds: widget.trimStartMs)).catchError((_) {});
          }
          if (_isDisposed || !mounted) {
            player.dispose().catchError((_) {});
            return;
          }

          _isAudioReady = true;
          if (_isPlaying && !_isCompleted && !_isWaitingForNextPortion) {
            _audioPlayingClips.add(0);
            debugPrint('[ReelPreviewLogcat] Starting single audio playback from ${widget.trimStartMs} ms');
            await player.resume().catchError((e) {
              debugPrint('[ReelPreviewLogcat] Single player resume error: $e');
            });
          }
        } catch (e, st) {
          debugPrint('[ReelPreviewLogcat] Single audio ERROR during audio init: $e\n$st');
        }
      } else {
        _isAudioReady = true;
      }
    }
  }

  void _syncTimelinePlayback({bool force = false}) {
    if (_isDisposed || !mounted || (!_isVideoReady && !force)) return;

    if (_segmentPlayer.isMasterActive) {
      if (force && _segmentPlayer.activeController != null && _segmentPlayer.activeController!.value.isInitialized) {
        _segmentPlayer.activeController!.seekTo(_currentPosition).catchError((_) {});
      }
      return;
    }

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
    final bool isClipVideo = clip != null
        ? ((clip['isVideo'] ?? _isActuallyVideo) == true)
        : _isActuallyVideo;
    final int totalSegments = _videoClipsData.isNotEmpty ? _videoClipsData.length : 1;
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
        final double clipSpeed = (clip?['speed'] as num?)?.toDouble() ?? 1.0;
        final actualOffset = clipTrimStart + (targetOffsetMs * (clipSpeed > 0 ? clipSpeed : 1.0)).round();
        _segmentPlayer.seekToSegmentAndOffset(
          targetClipIndex,
          actualOffset,
          globalTargetMs: _currentPosition.inMilliseconds,
          isManualSeek: force,
        );
      } else {
        _segmentPlayer.deactivateForImage(targetClipIndex);
      }
    } else if (isClipVideo && _isPlaying && !_isWaitingForNextPortion && !_isCompleted) {
      final ctrl = _segmentPlayer.activeController;
      if (ctrl != null && ctrl.value.isInitialized && !ctrl.value.isPlaying && !ctrl.value.isBuffering) {
        ctrl.play().catchError((_) {});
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
        _currentPlayingClipIndex = -1;
        _syncTimelinePlayback(force: true);
        _updatePreviewTransition(_currentPosition);
        setState(() {});
        return;
      }

      _currentPosition = Duration(milliseconds: nextMs);
      _syncTimelinePlayback();
      _syncAudioTracks();
      _updatePreviewTransition(_currentPosition);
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
    const double handleW = 14.0;
    final double rawFraction = totalWidth > (handleW * 2)
        ? ((localX - handleW) / (totalWidth - (handleW * 2))).clamp(0.0, 1.0)
        : (localX / totalWidth).clamp(0.0, 1.0);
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
    _audioPlayingClips.clear();
    _audioLoadingClips.clear();
    _syncTimelinePlayback(force: true);
    _syncAudioTracks();
    _updatePreviewTransition(_currentPosition);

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
        if (totalWidth <= 0) return const SizedBox.shrink();

        int totalClipsDurationMs = 0;
        final List<int> clipDurations = [];
        final List<int> clipStartOffsets = [];

        for (int i = 0; i < clips.length; i++) {
          final dur = _getClipDurationMs(i);
          clipStartOffsets.add(totalClipsDurationMs);
          clipDurations.add(dur);
          totalClipsDurationMs += dur;
        }

        if (totalClipsDurationMs <= 0) totalClipsDurationMs = 1000;

        const double handleW = 14.0;
        final double trackWidth = (totalWidth - (handleW * 2)).clamp(10.0, totalWidth);

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragDown: (details) => _handleSeek(details.localPosition.dx, totalWidth),
          onHorizontalDragUpdate: (details) => _handleSeek(details.localPosition.dx, totalWidth),
          onTapDown: (details) => _handleSeek(details.localPosition.dx, totalWidth),
          child: SizedBox(
            height: 50,
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.centerLeft,
              children: [
                // 1. Base Track: Left Handle + Cards Row + Right Handle
                Row(
                  children: [
                    // Left End Handle [-]
                    Container(
                      width: handleW,
                      height: 48,
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.only(
                          topLeft: Radius.circular(8),
                          bottomLeft: Radius.circular(8),
                        ),
                      ),
                      child: Center(
                        child: Container(
                          width: 6,
                          height: 2,
                          decoration: BoxDecoration(
                            color: Colors.black87,
                            borderRadius: BorderRadius.circular(1),
                          ),
                        ),
                      ),
                    ),

                    // Cards for all clips side-by-side
                    Expanded(
                      child: Row(
                        children: [
                          for (int i = 0; i < clips.length; i++) ...[
                            () {
                              final clip = clips[i];
                              final clipDurMs = clipDurations[i];
                              final clipStartMs = clipStartOffsets[i];
                              final clipEndMs = clipStartMs + clipDurMs;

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
                              final rawBytes = clip['thumbnailBytes'];
                              if (rawBytes is Uint8List && rawBytes.isNotEmpty) {
                                thumbWidget = Image.memory(
                                  rawBytes,
                                  fit: BoxFit.cover,
                                  width: double.infinity,
                                  height: double.infinity,
                                );
                              } else {
                                final p = clip['mediaPath']?.toString() ?? clip['mockUrl']?.toString() ?? '';
                                final pLower = p.toLowerCase();
                                final bool isPhoto = p.isNotEmpty &&
                                    (pLower.endsWith('.jpg') ||
                                     pLower.endsWith('.jpeg') ||
                                     pLower.endsWith('.png') ||
                                     pLower.endsWith('.webp') ||
                                     pLower.endsWith('.heic'));
                                if (isPhoto && File(p).existsSync()) {
                                  thumbWidget = Image.file(
                                    File(p),
                                    fit: BoxFit.cover,
                                    width: double.infinity,
                                    height: double.infinity,
                                  );
                                } else if (p.startsWith('http')) {
                                  thumbWidget = Image.network(
                                    p,
                                    fit: BoxFit.cover,
                                    width: double.infinity,
                                    height: double.infinity,
                                  );
                                } else {
                                  thumbWidget = Container(
                                    color: const Color(0xFF1E1E1E),
                                    child: const Center(
                                      child: Icon(Icons.videocam_outlined, color: Colors.white38, size: 20),
                                    ),
                                  );
                                }
                              }

                              return Expanded(
                                flex: (clipDurMs > 0 ? clipDurMs : 1000),
                                child: Container(
                                  height: 48,
                                  margin: const EdgeInsets.symmetric(horizontal: 1.0),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: Colors.white24, width: 1.2),
                                    color: const Color(0xFF1C1C1E),
                                  ),
                                  clipBehavior: Clip.antiAlias,
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      Opacity(
                                        opacity: isPrepared ? 1.0 : 0.45,
                                        child: thumbWidget,
                                      ),
                                      if (!isPrepared)
                                        Container(
                                          color: Colors.black45,
                                          child: const Center(
                                            child: SizedBox(
                                              width: 14,
                                              height: 14,
                                              child: CircularProgressIndicator(strokeWidth: 1.5, color: Colors.white70),
                                            ),
                                          ),
                                        ),
                                      if (clipProgress > 0.0)
                                        FractionallySizedBox(
                                          alignment: Alignment.centerLeft,
                                          widthFactor: clipProgress,
                                          child: Container(
                                            color: Colors.white.withOpacity(0.35),
                                          ),
                                        ),
                                      Positioned(
                                        top: 3,
                                        left: 3,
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
                                              fontSize: 9.5,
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

                    // Right End Handle [-]
                    Container(
                      width: handleW,
                      height: 48,
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.only(
                          topRight: Radius.circular(8),
                          bottomRight: Radius.circular(8),
                        ),
                      ),
                      child: Center(
                        child: Container(
                          width: 6,
                          height: 2,
                          decoration: BoxDecoration(
                            color: Colors.black87,
                            borderRadius: BorderRadius.circular(1),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),

                // 2. Seam Transition Badges & Dividers (Overlaid at exact boundaries between handles)
                for (int i = 1; i < clips.length; i++) ...[
                  () {
                    final double seamFraction = (clipStartOffsets[i] / totalClipsDurationMs).clamp(0.0, 1.0);
                    final double seamX = handleW + (seamFraction * trackWidth);
                    final clip = clips[i];
                    final int? tIndex = clip['transitionType'] as int?;
                    final bool hasTransition = tIndex != null &&
                        tIndex > 0 &&
                        tIndex < TransitionType.values.length &&
                        TransitionType.values[tIndex] != TransitionType.none;

                    if (hasTransition) {
                      final meta = kAvailableTransitions.firstWhere(
                        (m) => m.type == TransitionType.values[tIndex],
                        orElse: () => TransitionEffectMeta(
                          type: TransitionType.values[tIndex],
                          name: 'Transition',
                          icon: Icons.all_out_rounded,
                          gradientColors: const [Color(0xFF8E2DE2), Color(0xFF4A00E0)],
                        ),
                      );

                      return Positioned(
                        left: (seamX - 13.0).clamp(0.0, totalWidth - 26.0),
                        top: 12.0, // Vertically centered on the 48/50px track
                        width: 26,
                        height: 26,
                        child: Container(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: meta.gradientColors,
                            ),
                            border: Border.all(color: Colors.white, width: 2.0),
                            boxShadow: [
                              BoxShadow(
                                color: meta.gradientColors.first.withOpacity(0.55),
                                blurRadius: 6,
                                spreadRadius: 1,
                              ),
                            ],
                          ),
                          child: Center(
                            child: Icon(
                              meta.icon,
                              color: Colors.white,
                              size: 13,
                            ),
                          ),
                        ),
                      );
                    } else {
                      return Positioned(
                        left: (seamX - 11.0).clamp(0.0, totalWidth - 22.0),
                        top: 13.0,
                        width: 22,
                        height: 22,
                        child: Container(
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(6),
                            boxShadow: const [
                              BoxShadow(
                                color: Colors.black38,
                                blurRadius: 4,
                                spreadRadius: 0.5,
                              ),
                            ],
                          ),
                          child: Center(
                            child: Container(
                              width: 2,
                              height: 10,
                              decoration: BoxDecoration(
                                color: Colors.black,
                                borderRadius: BorderRadius.circular(1),
                              ),
                            ),
                          ),
                        ),
                      );
                    }
                  }(),
                ],

                // 3. Scrubbing Playhead Indicator Bar
                () {
                  final double playheadFrac = totalClipsDurationMs > 0
                      ? (_currentPosition.inMilliseconds / totalClipsDurationMs).clamp(0.0, 1.0)
                      : 0.0;
                  final double playheadX = handleW + (playheadFrac * trackWidth);
                  return Positioned(
                    left: (playheadX - 1.5).clamp(0.0, totalWidth - 3.0),
                    top: 0,
                    bottom: 0,
                    width: 3.0,
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(1.5),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.6),
                            blurRadius: 3,
                          ),
                        ],
                      ),
                    ),
                  );
                }(),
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

      _resetAndPlayAudio();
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
    final bool isCurrentVideo = currentClip != null
        ? ((currentClip['isVideo'] ?? _isActuallyVideo) == true)
        : _isActuallyVideo;

    if (nextState) {
      if (isCurrentVideo) {
        _segmentPlayer.play();
      }
      if (!_isWaitingForNextPortion) {
        _lastTimerTick = DateTime.now();
        _audioPlayingClips.clear();
        _audioLoadingClips.clear();
        _syncAudioTracks();
      }
      _startHideControlsTimer();
    } else {
      _audioPlayingClips.clear();
      _audioLoadingClips.clear();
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

  List<Map<String, dynamic>> getActiveTextClips(Duration position) {
    return getActiveTextClipsFromList(widget.textClips, position, screen: 'PREVIEW', mode: 'VIDEO_PREVIEW');
  }

  Widget _buildActiveTextOverlay(Map<String, dynamic> tc, double parentWidth, double parentHeight) {
    return ReelTextOverlayWidget(
      clipData: tc,
      parentWidth: parentWidth,
      parentHeight: parentHeight,
    );
  }

  void _updatePreviewTransition(Duration pos) {
    if (_segmentPlayer.isMasterActive || _videoClipsData.length <= 1) {
      _previewTransitionType = null;
      _previewTransitionProgress = 0.0;
      _previewTargetClip = null;
      _previewTargetClipIndex = -1;
      return;
    }

    int accumulatedMs = 0;
    int currentClipIndex = 0;
    int offsetInClipMs = pos.inMilliseconds;

    for (int i = 0; i < _videoClipsData.length; i++) {
      final dur = _getClipDurationMs(i);
      if (pos.inMilliseconds < accumulatedMs + dur) {
        currentClipIndex = i;
        offsetInClipMs = pos.inMilliseconds - accumulatedMs;
        break;
      }
      accumulatedMs += dur;
    }

    if (currentClipIndex >= _videoClipsData.length - 1) {
      _previewTransitionType = null;
      _previewTransitionProgress = 0.0;
      _previewTargetClip = null;
      _previewTargetClipIndex = -1;
      return;
    }

    final curClipDur = _getClipDurationMs(currentClipIndex);
    final msRemaining = curClipDur - offsetInClipMs;

    final nextClipIndex = currentClipIndex + 1;
    final nextClip = _videoClipsData[nextClipIndex];

    final int nextTrimStart = (nextClip['trimStartMs'] as num?)?.toInt() ?? 0;
    if (msRemaining <= 1500 && msRemaining > 0 && (nextClip['isVideo'] ?? true) == true) {
      _segmentPlayer.preloadSegment(nextClipIndex, trimStartMs: nextTrimStart);
    }

    // Warm-start upcoming video decoder 140ms before clip boundary so it is already decoding frames at 0ms
    if (_isPlaying && (nextClip['isVideo'] ?? true) == true && msRemaining <= 140 && msRemaining > 0) {
      final preCtrl = _segmentPlayer.preloadedController;
      final preIdx = _segmentPlayer.preloadedSegmentIndex;
      final activeCtrl = _segmentPlayer.activeController;
      final activeIdx = _segmentPlayer.activeSegmentIndex;
      final nextSegPath = _segmentPlayer.getSegmentPath(nextClipIndex);
      if (preCtrl != null && preCtrl.value.isInitialized && preIdx == nextClipIndex && !preCtrl.value.isPlaying) {
        preCtrl.play();
      } else if (activeCtrl != null &&
          activeCtrl.value.isInitialized &&
          !activeCtrl.value.isPlaying &&
          (activeIdx == nextClipIndex ||
              (activeIdx >= 0 && nextSegPath != null && _segmentPlayer.getSegmentPath(activeIdx) == nextSegPath))) {
        activeCtrl.play();
      }
    }

    final int? tIndex = nextClip['transitionType'] as int?;
    final double? tDurSec = (nextClip['transitionDuration'] as num?)?.toDouble();

    if (tIndex != null && tIndex > 0 && tIndex < TransitionType.values.length) {
      final tType = TransitionType.values[tIndex];
      if (tType != TransitionType.none) {
        final double nextDur = _getClipDurationMs(nextClipIndex).toDouble();
        final double maxAllowed = math.min(curClipDur.toDouble(), nextDur) * 0.8 / 1000.0;
        final double effectiveDurSec = (tDurSec ?? 0.5).clamp(0.1, math.max(0.1, maxAllowed));
        final double transDurMs = effectiveDurSec * 1000.0;

        if (msRemaining <= transDurMs && msRemaining > 0) {
          _previewTransitionType = tType;
          _previewTransitionProgress = (1.0 - (msRemaining / transDurMs)).clamp(0.0, 1.0);
          _previewTargetClip = nextClip;
          _previewTargetClipIndex = nextClipIndex;
          return;
        } else if (msRemaining <= 0 && msRemaining >= -120) {
          // Hold transition overlay at 1.0 across controller swap to eliminate black frame / flicker
          _previewTransitionType = tType;
          _previewTransitionProgress = 1.0;
          _previewTargetClip = nextClip;
          _previewTargetClipIndex = nextClipIndex;
          return;
        }
      }
    }

    _previewTransitionType = null;
    _previewTransitionProgress = 0.0;
    _previewTargetClip = null;
    _previewTargetClipIndex = -1;
  }

  Widget _buildPreviewTransitionTargetWidget(Map<String, dynamic> clip, int clipIndex) {
    final bool isFitMode = clip['isFitMode'] != false;
    final String rawPath = (clip['mediaPath'] ?? clip['mockUrl'] ?? '').toString();
    final String path = rawPath.startsWith('file://') ? rawPath.substring(7) : rawPath;
    final String pathLower = path.toLowerCase();
    final bool isPhoto = path.isNotEmpty &&
        (pathLower.endsWith('.jpg') ||
         pathLower.endsWith('.jpeg') ||
         pathLower.endsWith('.png') ||
         pathLower.endsWith('.webp') ||
         pathLower.endsWith('.heic') ||
         pathLower.endsWith('.heif'));
    final bool isVideo = !isPhoto && (clip['isVideo'] ?? true) == true;

    Widget targetWidget;
    bool isTargetCachedSegment = false;

    if (isVideo) {
      final preloadedCtrl = _segmentPlayer.preloadedController;
      final preloadedIdx = _segmentPlayer.preloadedSegmentIndex;
      final activeCtrl = _segmentPlayer.activeController;
      final activeIdx = _segmentPlayer.activeSegmentIndex;
      final segPath = _segmentPlayer.getSegmentPath(clipIndex);
      isTargetCachedSegment = segPath != null && segPath.contains('render_cache');

      final bool isSameVideoAsActive = activeCtrl != null &&
          activeCtrl.value.isInitialized &&
          (activeIdx == clipIndex ||
              (activeIdx >= 0 && segPath != null && _segmentPlayer.getSegmentPath(activeIdx) == segPath));

      if (preloadedCtrl != null && preloadedCtrl.value.isInitialized && preloadedIdx == clipIndex) {
        final double ar = preloadedCtrl.value.aspectRatio > 0 ? preloadedCtrl.value.aspectRatio : (9 / 16);
        targetWidget = FittedBox(
          fit: isFitMode ? BoxFit.contain : BoxFit.cover,
          child: SizedBox(
            width: 1000,
            height: 1000 / ar,
            child: VideoPlayer(preloadedCtrl),
          ),
        );
      } else if (isSameVideoAsActive) {
        final double ar = activeCtrl.value.aspectRatio > 0 ? activeCtrl.value.aspectRatio : (9 / 16);
        targetWidget = FittedBox(
          fit: isFitMode ? BoxFit.contain : BoxFit.cover,
          child: SizedBox(
            width: 1000,
            height: 1000 / ar,
            child: VideoPlayer(activeCtrl),
          ),
        );
      } else if (clip['thumbnailBytes'] != null && (clip['thumbnailBytes'] as Uint8List).isNotEmpty) {
        isTargetCachedSegment = false;
        targetWidget = Image.memory(
          clip['thumbnailBytes'] as Uint8List,
          fit: isFitMode ? BoxFit.contain : BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
        );
      } else if (path.isNotEmpty && File(path).existsSync()) {
        targetWidget = Container(
          color: const Color(0xFF1E1E1E),
          child: const Center(
            child: Icon(Icons.videocam_outlined, color: Colors.white38, size: 24),
          ),
        );
      } else {
        targetWidget = Container(color: Colors.black);
      }
    } else {
      if (path.startsWith('http')) {
        targetWidget = Image.network(
          path,
          fit: isFitMode ? BoxFit.contain : BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
        );
      } else if (path.isNotEmpty && File(path).existsSync()) {
        targetWidget = Image.file(
          File(path),
          fit: isFitMode ? BoxFit.contain : BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
        );
      } else if (clip['thumbnailBytes'] != null && (clip['thumbnailBytes'] as Uint8List).isNotEmpty) {
        targetWidget = Image.memory(
          clip['thumbnailBytes'] as Uint8List,
          fit: isFitMode ? BoxFit.contain : BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
        );
      } else {
        targetWidget = Container(color: Colors.black);
      }
    }

    if (!isTargetCachedSegment) {
      final String? filterName = clip['filterName']?.toString() ?? widget.filterName;
      final filter = _getFilterByName(filterName);
      if (filter != null) {
        targetWidget = ColorFiltered(colorFilter: filter, child: targetWidget);
      }

      final double clipScale = (clip['scale'] as num?)?.toDouble() ?? 1.0;
      final double clipRotation = (clip['rotation'] as num?)?.toDouble() ?? 0.0;
      final double clipOffsetX = (clip['offsetX'] as num?)?.toDouble() ?? 0.0;
      final double clipOffsetY = (clip['offsetY'] as num?)?.toDouble() ?? 0.0;

      if (clipScale != 1.0 || clipRotation != 0.0 || clipOffsetX != 0.0 || clipOffsetY != 0.0) {
        targetWidget = Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..translate(clipOffsetX, clipOffsetY)
            ..rotateZ(clipRotation)
            ..scale(clipScale),
          child: SizedBox.expand(child: targetWidget),
        );
      } else {
        targetWidget = SizedBox.expand(child: targetWidget);
      }
    } else {
      targetWidget = SizedBox.expand(child: targetWidget);
    }

    return targetWidget;
  }

  Widget _buildPreviewTransitionOverlayWidget(TransitionType type, double progress, Map<String, dynamic> targetClip, int clipIndex) {
    final double backdropAlpha = (0.38 * math.sin(progress.clamp(0.0, 1.0) * math.pi)).clamp(0.0, 1.0);

    switch (type) {
      case TransitionType.none:
        return const SizedBox.shrink();
      case TransitionType.warp:
        final double warpProgress = progress.clamp(0.0, 1.0);
        return Stack(
          fit: StackFit.expand,
          children: [
            Container(color: Colors.black.withOpacity(backdropAlpha)),
            Opacity(
              opacity: warpProgress > 0.05 ? 1.0 : warpProgress * 20.0,
              child: Transform(
                transform: Matrix4.identity()..scale(warpProgress.clamp(0.01, 1.0), 1.0),
                alignment: Alignment.center,
                child: _buildPreviewTransitionTargetWidget(targetClip, clipIndex),
              ),
            ),
          ],
        );
      case TransitionType.spin:
        return Stack(
          fit: StackFit.expand,
          children: [
            Container(color: Colors.black.withOpacity(backdropAlpha)),
            ClipPath(
              clipper: RadialSweepClipper(progress),
              child: _buildPreviewTransitionTargetWidget(targetClip, clipIndex),
            ),
          ],
        );
      case TransitionType.zoom:
        return Stack(
          fit: StackFit.expand,
          children: [
            Container(color: Colors.black.withOpacity(backdropAlpha)),
            ClipRect(
              child: Transform.scale(
                scale: progress.clamp(0.01, 1.0),
                child: _buildPreviewTransitionTargetWidget(targetClip, clipIndex),
              ),
            ),
          ],
        );
      case TransitionType.blur:
        final double sigma = (math.sin(progress * math.pi) * 16.0).clamp(0.05, 20.0);
        return Opacity(
          opacity: progress.clamp(0.0, 1.0),
          child: ClipRect(
            child: ImageFiltered(
              imageFilter: ui.ImageFilter.blur(sigmaX: sigma, sigmaY: 0.1),
              child: _buildPreviewTransitionTargetWidget(targetClip, clipIndex),
            ),
          ),
        );
      case TransitionType.fade:
      case TransitionType.crossFade:
        return Stack(
          fit: StackFit.expand,
          children: [
            Container(color: Colors.black.withOpacity(backdropAlpha * 0.85)),
            Opacity(
              opacity: progress.clamp(0.0, 1.0),
              child: _buildPreviewTransitionTargetWidget(targetClip, clipIndex),
            ),
          ],
        );
      case TransitionType.slide:
      case TransitionType.slideLeft:
        return Stack(
          fit: StackFit.expand,
          children: [
            Container(color: Colors.black.withOpacity(backdropAlpha)),
            FractionalTranslation(
              translation: Offset(1.0 - progress, 0.0),
              child: _buildPreviewTransitionTargetWidget(targetClip, clipIndex),
            ),
          ],
        );
      case TransitionType.wipe:
        return Stack(
          fit: StackFit.expand,
          children: [
            Container(color: Colors.black.withOpacity(backdropAlpha)),
            ClipRect(
              clipper: WipeHorizontalClipper(progress),
              child: _buildPreviewTransitionTargetWidget(targetClip, clipIndex),
            ),
          ],
        );
      case TransitionType.glitch:
        final double jitter = math.sin(progress * 40.0) * 14.0 * (1.0 - progress);
        return Opacity(
          opacity: progress.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(jitter, 0),
            child: Stack(
              fit: StackFit.expand,
              children: [
                _buildPreviewTransitionTargetWidget(targetClip, clipIndex),
                if ((progress * 12).floor() % 2 == 0)
                  Container(color: const Color(0x3300F0FF)),
                if ((progress * 12).floor() % 3 == 0)
                  Container(color: const Color(0x33FF007F)),
              ],
            ),
          ),
        );
      case TransitionType.dissolve:
        return Stack(
          fit: StackFit.expand,
          children: [
            Container(color: Colors.black.withOpacity(backdropAlpha * 0.85)),
            Opacity(
              opacity: progress.clamp(0.0, 1.0),
              child: _buildPreviewTransitionTargetWidget(targetClip, clipIndex),
            ),
          ],
        );
      case TransitionType.fadeToBlack:
        final double opacity = progress < 0.5 ? (progress * 2.0) : ((1.0 - progress) * 2.0);
        return Stack(
          fit: StackFit.expand,
          children: [
            if (progress >= 0.5) _buildPreviewTransitionTargetWidget(targetClip, clipIndex),
            Container(
              color: Colors.black.withOpacity(opacity.clamp(0.0, 1.0)),
            ),
          ],
        );
      case TransitionType.fadeToWhite:
        final double opacity = progress < 0.5 ? (progress * 2.0) : ((1.0 - progress) * 2.0);
        return Stack(
          fit: StackFit.expand,
          children: [
            if (progress >= 0.5) _buildPreviewTransitionTargetWidget(targetClip, clipIndex),
            Container(
              color: Colors.white.withOpacity(opacity.clamp(0.0, 1.0)),
            ),
          ],
        );
      case TransitionType.slideRight:
        return Stack(
          fit: StackFit.expand,
          children: [
            Container(color: Colors.black.withOpacity(backdropAlpha)),
            FractionalTranslation(
              translation: Offset(progress - 1.0, 0.0),
              child: _buildPreviewTransitionTargetWidget(targetClip, clipIndex),
            ),
          ],
        );
      case TransitionType.slideUp:
        return Stack(
          fit: StackFit.expand,
          children: [
            Container(color: Colors.black.withOpacity(backdropAlpha)),
            FractionalTranslation(
              translation: Offset(0.0, 1.0 - progress),
              child: _buildPreviewTransitionTargetWidget(targetClip, clipIndex),
            ),
          ],
        );
      case TransitionType.slideDown:
        return Stack(
          fit: StackFit.expand,
          children: [
            Container(color: Colors.black.withOpacity(backdropAlpha)),
            FractionalTranslation(
              translation: Offset(0.0, progress - 1.0),
              child: _buildPreviewTransitionTargetWidget(targetClip, clipIndex),
            ),
          ],
        );
      case TransitionType.push:
        return Stack(
          fit: StackFit.expand,
          children: [
            Container(color: Colors.black.withOpacity(backdropAlpha)),
            FractionalTranslation(
              translation: Offset(1.0 - progress, 0.0),
              child: _buildPreviewTransitionTargetWidget(targetClip, clipIndex),
            ),
          ],
        );
      case TransitionType.zoomIn:
        return Stack(
          fit: StackFit.expand,
          children: [
            Container(color: Colors.black.withOpacity(backdropAlpha)),
            Opacity(
              opacity: progress.clamp(0.0, 1.0),
              child: Transform.scale(
                scale: 0.8 + (progress * 0.2),
                child: _buildPreviewTransitionTargetWidget(targetClip, clipIndex),
              ),
            ),
          ],
        );
      case TransitionType.zoomOut:
        return Stack(
          fit: StackFit.expand,
          children: [
            Container(color: Colors.black.withOpacity(backdropAlpha)),
            Opacity(
              opacity: progress.clamp(0.0, 1.0),
              child: Transform.scale(
                scale: 1.2 - (progress * 0.2),
                child: _buildPreviewTransitionTargetWidget(targetClip, clipIndex),
              ),
            ),
          ],
        );
      case TransitionType.flash:
        final double opacity = progress < 0.5 ? (progress * 2.0) : ((1.0 - progress) * 2.0);
        return Stack(
          fit: StackFit.expand,
          children: [
            Opacity(
              opacity: progress >= 0.5 ? 1.0 : 0.0,
              child: _buildPreviewTransitionTargetWidget(targetClip, clipIndex),
            ),
            Container(
              color: Colors.white.withOpacity(opacity.clamp(0.0, 1.0)),
            ),
          ],
        );
      case TransitionType.circleReveal:
        return Stack(
          fit: StackFit.expand,
          children: [
            Container(color: Colors.black.withOpacity(backdropAlpha)),
            ClipOval(
              child: Center(
                child: FractionallySizedBox(
                  widthFactor: progress,
                  heightFactor: progress,
                  child: _buildPreviewTransitionTargetWidget(targetClip, clipIndex),
                ),
              ),
            ),
          ],
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    Map<String, dynamic>? activeClip;
    int activeClipIndex = 0;
    int accumulatedMs = 0;
    for (int i = 0; i < _videoClipsData.length; i++) {
      final dur = _getClipDurationMs(i);
      if (_currentPosition.inMilliseconds < accumulatedMs + dur) {
        activeClip = _videoClipsData[i];
        activeClipIndex = i;
        break;
      }
      accumulatedMs += dur;
    }
    if (activeClip == null && _videoClipsData.isNotEmpty) {
      activeClip = _videoClipsData.last;
      activeClipIndex = _videoClipsData.length - 1;
    }

    final bool isFitMode = activeClip != null ? (activeClip['isFitMode'] != false) : true;
    final activeFilterName = activeClip?['filterName'] ?? widget.filterName;

    final bool isCurrentClipVideo = activeClip != null
        ? ((activeClip['isVideo'] ?? _isActuallyVideo) == true)
        : _isActuallyVideo;
    final bool isMasterActive = _segmentPlayer.isMasterActive;
    final bool shouldShowVideoPlayer = isMasterActive || isCurrentClipVideo;
    final String? activeSegmentPath = shouldShowVideoPlayer ? _segmentPlayer.getSegmentPath(activeClipIndex) : null;
    final bool isClipAlreadyRendered = isMasterActive || (activeSegmentPath != null && activeSegmentPath.contains('render_cache'));

    Widget mediaWidget;
    if (shouldShowVideoPlayer) {
      mediaWidget = ValueListenableBuilder<VideoPlayerController?>(
        valueListenable: _segmentPlayer.activeControllerNotifier,
        builder: (context, activeCtrl, _) {
          if (activeCtrl != null && activeCtrl.value.isInitialized) {
            final double ar = activeCtrl.value.aspectRatio > 0 ? activeCtrl.value.aspectRatio : (9 / 16);
            return FittedBox(
              fit: isFitMode ? BoxFit.contain : BoxFit.cover,
              child: SizedBox(
                width: 1000,
                height: 1000 / ar,
                child: VideoPlayer(activeCtrl),
              ),
            );
          }
          final thumbBytes = activeClip?['thumbnailBytes'] as Uint8List?;
          if (thumbBytes != null && thumbBytes.isNotEmpty) {
            return Image.memory(
              thumbBytes,
              fit: isFitMode ? BoxFit.contain : BoxFit.cover,
              width: double.infinity,
              height: double.infinity,
              errorBuilder: (_, err, __) => const Center(child: CircularProgressIndicator(color: Colors.white70)),
            );
          }
          return const Center(
            child: CircularProgressIndicator(color: Colors.white70),
          );
        },
      );
    } else {
      String? rawImagePath = activeClip?['mediaPath']?.toString() ?? activeClip?['mockUrl']?.toString();
      if (rawImagePath == null || rawImagePath.isEmpty) {
        rawImagePath = widget.mediaPath;
      }
      final String imagePath = rawImagePath.startsWith('file://') ? rawImagePath.substring(7) : rawImagePath;

      final thumbBytes = activeClip?['thumbnailBytes'] as Uint8List?;
      if (imagePath.startsWith('http')) {
        mediaWidget = Image.network(
          imagePath,
          fit: isFitMode ? BoxFit.contain : BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
        );
      } else if (File(imagePath).existsSync()) {
        mediaWidget = Image.file(
          File(imagePath),
          fit: isFitMode ? BoxFit.contain : BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
        );
      } else if (thumbBytes != null && thumbBytes.isNotEmpty) {
        mediaWidget = Image.memory(
          thumbBytes,
          fit: isFitMode ? BoxFit.contain : BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
          errorBuilder: (_, err, __) => Container(color: Colors.black),
        );
      } else {
        mediaWidget = Container(color: Colors.black);
      }
    }

    if (!isClipAlreadyRendered) {
      final filter = _getFilterByName(activeFilterName);
      if (filter != null) {
        mediaWidget = ColorFiltered(
          colorFilter: filter,
          child: mediaWidget,
        );
      }

      final double clipScale = (activeClip?['scale'] as num?)?.toDouble() ?? 1.0;
      final double clipRotation = (activeClip?['rotation'] as num?)?.toDouble() ?? 0.0;
      final double clipOffsetX = (activeClip?['offsetX'] as num?)?.toDouble() ?? 0.0;
      final double clipOffsetY = (activeClip?['offsetY'] as num?)?.toDouble() ?? 0.0;

      if (clipScale != 1.0 || clipRotation != 0.0 || clipOffsetX != 0.0 || clipOffsetY != 0.0) {
        mediaWidget = Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..translate(clipOffsetX, clipOffsetY)
            ..rotateZ(clipRotation)
            ..scale(clipScale),
          child: SizedBox.expand(child: mediaWidget),
        );
      } else {
        mediaWidget = SizedBox.expand(child: mediaWidget);
      }
    } else {
      mediaWidget = SizedBox.expand(child: mediaWidget);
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
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final double pW = constraints.maxWidth;
                      final double pH = constraints.maxHeight;
                      final activeClips = getActiveTextClips(_currentPosition);

                      return Stack(
                        fit: StackFit.expand,
                        children: [
                          Positioned.fill(child: Container(color: Colors.black)),
                          mediaWidget,

                          // Smooth Transition Overlay between clips
                          if (_previewTransitionType != null && _previewTargetClip != null && _previewTransitionProgress > 0.0 && !_segmentPlayer.isMasterActive)
                            Positioned.fill(
                              child: IgnorePointer(
                                child: _buildPreviewTransitionOverlayWidget(
                                  _previewTransitionType!,
                                  _previewTransitionProgress,
                                  _previewTargetClip!,
                                  _previewTargetClipIndex,
                                ),
                              ),
                            ),

                          // Text Clips Overlay strictly based on current video playback position!
                          for (final tc in activeClips)
                            _buildActiveTextOverlay(tc, pW, pH),

                          // Stickers Overlay
                          if (widget.stickers != null && widget.stickers!.isNotEmpty)
                            for (int i = 0; i < widget.stickers!.length; i++)
                              Positioned(
                                left: (widget.stickerPositions != null && i < widget.stickerPositions!.length)
                                    ? ((widget.stickerPositions![i]['dx'] ?? 150.0) * (pW / 360.0))
                                    : (30.0 + (i * 24)),
                                top: (widget.stickerPositions != null && i < widget.stickerPositions!.length)
                                    ? ((widget.stickerPositions![i]['dy'] ?? 250.0) * (pH / 640.0))
                                    : (80.0 + (i * 24)),
                                child: Transform(
                                  alignment: Alignment.center,
                                  transform: Matrix4.identity()
                                    ..rotateZ((widget.stickerRotations != null && i < widget.stickerRotations!.length) ? widget.stickerRotations![i] : 0.0)
                                    ..scale((widget.stickerScales != null && i < widget.stickerScales!.length) ? widget.stickerScales![i] : 1.0),
                                  child: Text(
                                    widget.stickers![i],
                                    style: const TextStyle(fontSize: 48),
                                  ),
                                ),
                              ),
                        ],
                      );
                    },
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

