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
  });

  @override
  State<PublishReelScreen> createState() => _PublishReelScreenState();
}

class _PublishReelScreenState extends State<PublishReelScreen> {
  final TextEditingController _captionController = TextEditingController();
  String? _selectedLocation;
  bool _isPublishing = false;
  VideoPlayerController? _videoPlayerController;
  AudioPlayer? _previewAudioPlayer;
  bool _isVideoInitialized = false;
  bool _alsoShareToFeed = true;
  String? _customCoverPath;

  List<Map<String, dynamic>> _videoClipsData = [];
  int _currentClipIndex = 0;
  List<Map<String, dynamic>> _audioClipsData = [];
  List<AudioPlayer> _audioPlayersList = [];

  final List<String> _suggestedLocations = [
    'Chennai, India',
    'Chennai, Tamilnadu',
    'Kodambakkam',
  ];

  @override
  void initState() {
    super.initState();
    final rawClips = widget.videoClips;
    if (rawClips != null && rawClips.isNotEmpty) {
      _videoClipsData = List<Map<String, dynamic>>.from(rawClips);
    }
    if (widget.isVideo) {
      _initVideoThumbnail();
    }
    _initPreviewAudio();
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
          await _previewAudioPlayer!.setVolume(1.0);
          _previewAudioPlayer!.setReleaseMode(ReleaseMode.loop);
        } catch (e) {
          print('Preview audio init error: $e');
        }
      }
    }
  }

  Future<void> _initVideoThumbnail() async {
    if (_videoClipsData.isNotEmpty) {
      await _loadClipAtIndex(_currentClipIndex);
    } else if (widget.mediaPath.isNotEmpty) {
      final file = File(widget.mediaPath);
      if (file.existsSync() && file.lengthSync() > 1000) {
        await _loadVideoFromUrlOrPath(widget.mediaPath, null);
      } else {
        backgroundExportNotifier.addListener(_onBackgroundExportComplete);
      }
    }
  }

  void _onBackgroundExportComplete() {
    if (backgroundExportNotifier.value != null) {
      backgroundExportNotifier.removeListener(_onBackgroundExportComplete);
      _loadVideoFromUrlOrPath(backgroundExportNotifier.value!, null);
    }
  }

  Future<void> _loadClipAtIndex(int index) async {
    if (index < 0 || index >= _videoClipsData.length) return;
    final clip = _videoClipsData[index];
    final path = clip['mediaPath'] ?? clip['mockUrl'] ?? widget.mediaPath;
    await _loadVideoFromUrlOrPath(path.toString(), clip);
  }

  Future<void> _loadVideoFromUrlOrPath(String path, Map<String, dynamic>? clipData) async {
    if (path.isEmpty) return;
    final oldController = _videoPlayerController;
    oldController?.removeListener(_videoListener);

    try {
      if (path.startsWith('http')) {
        _videoPlayerController = VideoPlayerController.networkUrl(Uri.parse(path));
      } else {
        _videoPlayerController = VideoPlayerController.file(File(path));
      }

      await _videoPlayerController!.initialize();
      _videoPlayerController!.setLooping(false);
      _videoPlayerController!.addListener(_videoListener);

      // Speed
      final speed = (clipData?['speed'] as num?)?.toDouble() ?? 1.0;
      if (speed != 1.0 && speed > 0) {
        await _videoPlayerController!.setPlaybackSpeed(speed);
      }

      // Volume: If it is a locally rendered video (which already has the correct mix and mute logic applied to the file itself),
      // play it at 1.0 volume so the background music is audible.
      final bool isLocalRender = path.contains('final_output.mp4') || path.contains('cache/');
      final isMuted = widget.isMuted;
      final vol = isLocalRender ? 1.0 : (isMuted ? 0.0 : ((clipData?['volume'] as num?)?.toDouble() ?? 1.0));
      await _videoPlayerController!.setVolume(vol);

      // Trim start
      final trimStartMs = (clipData?['trimStartMs'] as num?)?.toInt() ?? widget.trimStartMs;
      if (trimStartMs > 0) {
        await _videoPlayerController!.seekTo(Duration(milliseconds: trimStartMs));
      }

      await _videoPlayerController!.play();

      if (mounted) {
        setState(() {
          _isVideoInitialized = true;
        });
      }

      oldController?.dispose();
    } catch (e) {
      print('Thumbnail video error: $e');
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

  void _toggleVideoPlayback() {
    if (_videoPlayerController == null || !_isVideoInitialized) return;
    setState(() {
      if (_videoPlayerController!.value.isPlaying) {
        _videoPlayerController!.pause();
        _previewAudioPlayer?.pause();
        for (final p in _audioPlayersList) {
          p.pause();
        }
      } else {
        _videoPlayerController!.play();
        _previewAudioPlayer?.resume();
      }
    });
  }

  @override
  void dispose() {
    backgroundExportNotifier.removeListener(_onBackgroundExportComplete);
    _captionController.dispose();
    _videoPlayerController?.removeListener(_videoListener);
    _videoPlayerController?.dispose();
    _previewAudioPlayer?.stop();
    _previewAudioPlayer?.dispose();
    for (final p in _audioPlayersList) {
      p.stop();
      p.dispose();
    }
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

  void _onSharePressed() async {
    if (widget.isVideo && backgroundExportNotifier.value == null && !File(widget.mediaPath).existsSync()) {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => AlertDialog(
          backgroundColor: const Color(0xFF1C1C1E),
          content: Row(
            mainAxisSize: MainAxisSize.min,
            children: const [
              SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(color: Color(0xFFFFD60A), strokeWidth: 2),
              ),
              SizedBox(width: 20),
              Expanded(
                child: Text(
                  'Finalizing video compilation...',
                  style: TextStyle(color: Colors.white, fontSize: 14),
                ),
              ),
            ],
          ),
        ),
      );
      await Future.doWhile(() async {
        if (backgroundExportNotifier.value != null || File(widget.mediaPath).existsSync()) {
          return false;
        }
        await Future.delayed(const Duration(milliseconds: 300));
        return true;
      });
      if (mounted) Navigator.pop(context);
    }

    setState(() {
      _isPublishing = true;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: const Color(0xFF007AFF),
        behavior: SnackBarBehavior.floating,
        content: Row(
          children: const [
            SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
            ),
            SizedBox(width: 12),
            Text('Sharing your post to Balt...', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ],
        ),
        duration: const Duration(milliseconds: 1000),
      ),
    );

    await Future.delayed(const Duration(milliseconds: 1000));

    final prefs = await SharedPreferences.getInstance();
    final currentShopName = prefs.getString('userName') ?? 'balt.user';
    final currentUserPhoto = prefs.getString('userPhoto') ?? '';

    debugPrint("LOGCAT_DEBUG: [ShareScreen] Share clicked. Path: ${widget.mediaPath}, IsVideo: ${widget.isVideo}");

    if (widget.isVideo && widget.mediaPath.startsWith('/') && !File(widget.mediaPath).existsSync()) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Wait! Video is still compiling. Please wait for rendering to finish.'),
          backgroundColor: Colors.redAccent,
        ),
      );
      setState(() {
        _isPublishing = false;
      });
      return;
    }

    String mediaUrl = widget.mediaPath;
    String? thumbUrl;

    if (widget.mediaPath.isNotEmpty && File(widget.mediaPath).existsSync()) {
      try {
        final file = File(widget.mediaPath);
        final fileSize = file.lengthSync();
        final timestamp = DateTime.now().millisecondsSinceEpoch;
        final cleanShopName = currentShopName.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_');
        final originalName = widget.mediaPath.split('/').last;
        final uniqueFileName = "${cleanShopName}_${timestamp}_$originalName";
        
        debugPrint("LOGCAT_DEBUG: [ShareScreen] Uploading file size: $fileSize bytes to Render server...");
        final fileBytes = await file.readAsBytes();
        
        final uploadUrl = '${ApiConfig.baseUrl}/user/upload-media';
        debugPrint("LOGCAT_DEBUG: [ShareScreen] POSTing raw bytes to: $uploadUrl");
        final response = await http.post(
          Uri.parse(uploadUrl),
          headers: {
            'Content-Type': 'application/octet-stream',
            'X-File-Name': uniqueFileName,
          },
          body: fileBytes,
        );

        debugPrint("LOGCAT_DEBUG: [ShareScreen] Media upload response status: ${response.statusCode}");
        if (response.statusCode == 200) {
          final responseData = jsonDecode(response.body);
          if (responseData['status'] == 'success') {
            mediaUrl = responseData['url'];
            debugPrint("LOGCAT_DEBUG: [ShareScreen] Upload successful. Server URL: $mediaUrl");
          } else {
            debugPrint("LOGCAT_DEBUG: [ShareScreen] Server returned error: ${response.body}");
          }
        } else {
          debugPrint("LOGCAT_DEBUG: [ShareScreen] Failed to upload media: ${response.body}");
        }

        // Upload custom cover image thumbnail if selected, or generate with FFmpeg
        if (_customCoverPath != null && File(_customCoverPath!).existsSync()) {
          try {
            final customFile = File(_customCoverPath!);
            final thumbBytes = await customFile.readAsBytes();
            final thumbFileName = "thumb_${cleanShopName}_$timestamp.jpg";
            debugPrint("LOGCAT_DEBUG: [ShareScreen] Uploading custom cover image to server...");
            final thumbResponse = await http.post(
              Uri.parse(uploadUrl),
              headers: {
                'Content-Type': 'application/octet-stream',
                'X-File-Name': thumbFileName,
              },
              body: thumbBytes,
            );
            if (thumbResponse.statusCode == 200) {
              final thumbData = jsonDecode(thumbResponse.body);
              if (thumbData['status'] == 'success') {
                thumbUrl = thumbData['url'];
                debugPrint("LOGCAT_DEBUG: [ShareScreen] Custom cover uploaded successfully! URL: $thumbUrl");
              }
            }
          } catch (ce) {
            debugPrint("LOGCAT_DEBUG: [ShareScreen] Exception uploading custom cover: $ce");
          }
        }

        if (thumbUrl == null && widget.isVideo) {
          try {
            final tempDir = Directory.systemTemp.path;
            final thumbPath = '$tempDir/thumb_$timestamp.jpg';
            final thumbCmd = '-y -i "${widget.mediaPath}" -ss 00:00:00 -vframes 1 -f image2 "$thumbPath"';
            debugPrint("LOGCAT_DEBUG: [ShareScreen] Generating video cover thumbnail with FFmpeg: $thumbCmd");
            final session = await FFmpegKit.execute(thumbCmd);
            final returnCode = await session.getReturnCode();
            if (returnCode != null && ReturnCode.isSuccess(returnCode)) {
              final thumbFile = File(thumbPath);
              if (thumbFile.existsSync()) {
                final thumbBytes = await thumbFile.readAsBytes();
                final thumbFileName = "thumb_${cleanShopName}_$timestamp.jpg";
                debugPrint("LOGCAT_DEBUG: [ShareScreen] Uploading video thumbnail to server...");
                final thumbResponse = await http.post(
                  Uri.parse(uploadUrl),
                  headers: {
                    'Content-Type': 'application/octet-stream',
                    'X-File-Name': thumbFileName,
                  },
                  body: thumbBytes,
                );
                if (thumbResponse.statusCode == 200) {
                  final thumbData = jsonDecode(thumbResponse.body);
                  if (thumbData['status'] == 'success') {
                    thumbUrl = thumbData['url'];
                    debugPrint("LOGCAT_DEBUG: [ShareScreen] Video thumbnail uploaded successfully! URL: $thumbUrl");
                  }
                }
                try { thumbFile.deleteSync(); } catch (_) {}
              }
            } else {
              debugPrint("LOGCAT_DEBUG: [ShareScreen] FFmpeg thumbnail return code failed: $returnCode");
            }
          } catch (te) {
            debugPrint("LOGCAT_DEBUG: [ShareScreen] Exception generating thumbnail: $te");
          }
        }
      } catch (e) {
        debugPrint("LOGCAT_DEBUG: [ShareScreen] Exception during media upload: $e");
      }
    }

    final newFeedItem = {
      'id': DateTime.now().millisecondsSinceEpoch,
      'type': widget.isVideo ? 'REEL' : 'POST',
      'videoUrl': widget.isVideo ? mediaUrl : null,
      'imageUrl': widget.isVideo ? (thumbUrl ?? 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=500') : mediaUrl,
      'username': currentShopName,
      'caption': _captionController.text.trim().isNotEmpty
          ? _captionController.text.trim()
          : (widget.isVideo ? 'My new Reel 🔥 #balt' : 'My new Post 📸 #balt'),
      'musicName': widget.audioTitle ?? 'Original Sound - balt.user',
      'audioUrl': widget.audioUrl ?? widget.audioPath ?? 'https://www.soundhelix.com/examples/mp3/SoundHelix-Song-1.mp3',
      'audioPath': widget.audioPath ?? widget.audioUrl,
      'filterName': widget.filterName,
      'videoClips': widget.videoClips,
      'textClips': widget.textClips,
      'audioClips': widget.audioClips,
      'stickers': widget.stickers,
      'trimStartMs': widget.trimStartMs,
      'trimEndMs': widget.trimEndMs,
      'isMuted': widget.isMuted,
      'alsoShareToFeed': _alsoShareToFeed,
      'likes': '0',
      'comments': '0',
      'shares': '0',
      'isLiked': false,
      'userPhoto': currentUserPhoto,
    };

    debugPrint("LOGCAT_DEBUG: [ShareScreen] Posting reel metadata to database...");
    debugPrint("LOGCAT_DEBUG: [ShareScreen] Metadata Payload: ${jsonEncode(newFeedItem)}");

    try {
      final shareUrl = '${ApiConfig.baseUrl}/user/share-reel';
      debugPrint("LOGCAT_DEBUG: [ShareScreen] POSTing metadata to: $shareUrl");
      final response = await http.post(
        Uri.parse(shareUrl),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(newFeedItem),
      );
      debugPrint("LOGCAT_DEBUG: [ShareScreen] Share reel response status: ${response.statusCode}");
      if (response.statusCode == 201) {
        debugPrint("LOGCAT_DEBUG: [ShareScreen] Reel posted to backend database successfully! Body: ${response.body}");
      } else {
        debugPrint("LOGCAT_DEBUG: [ShareScreen] Failed to share reel: ${response.body}");
      }
    } catch (e) {
      debugPrint("LOGCAT_DEBUG: [ShareScreen] Exception during sharing metadata: $e");
    }

    // Save to SharedPreferences local persistence backup
    try {
      final savedReels = prefs.getStringList('local_shared_reels') ?? [];
      savedReels.insert(0, jsonEncode(newFeedItem));
      await prefs.setStringList('local_shared_reels', savedReels);
      debugPrint("Reel saved to SharedPreferences local persistence successfully!");
    } catch (e) {
      debugPrint("Error saving reel to SharedPreferences: $e");
    }

    HomeScreen.newPostNotifier.value = newFeedItem;

    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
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
    final bool isBackgroundProcessing = widget.isVideo && 
        backgroundExportNotifier.value == null && 
        (widget.mediaPath.isNotEmpty && !File(widget.mediaPath).existsSync());

    return Container(
      color: const Color(0xFF262626),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (isBackgroundProcessing) ...[
              const SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(color: Colors.white70, strokeWidth: 2),
              ),
              const SizedBox(height: 12),
              const Text(
                'Processing...',
                style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w600),
              ),
            ] else ...[
              Icon(widget.isVideo ? Icons.movie_rounded : Icons.image_rounded, color: Colors.white70, size: 36),
              const SizedBox(height: 8),
              Text(
                widget.isVideo ? 'Reel Cover' : 'Post Cover',
                style: const TextStyle(color: Colors.white54, fontSize: 13, fontWeight: FontWeight.w600),
              ),
            ],
          ],
        ),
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
    final clipData = _videoClipsData.isNotEmpty ? _videoClipsData[_currentClipIndex] : null;
    final isFitMode = clipData?['isFitMode'] == true;
    final activeFilterName = clipData?['filterName'] ?? widget.filterName;

    Widget previewMedia = widget.isVideo
        ? (_isVideoInitialized && _videoPlayerController != null
            ? FittedBox(
                fit: isFitMode ? BoxFit.contain : BoxFit.cover,
                child: SizedBox(
                  width: _videoPlayerController!.value.size.width > 0
                      ? _videoPlayerController!.value.size.width
                      : 1080,
                  height: _videoPlayerController!.value.size.height > 0
                      ? _videoPlayerController!.value.size.height
                      : 1920,
                  child: VideoPlayer(_videoPlayerController!),
                ),
              )
            : _buildFallbackThumbnail())
        : (widget.mediaPath.startsWith('http')
            ? Image.network(
                widget.mediaPath,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => _buildFallbackThumbnail(),
              )
            : (File(widget.mediaPath).existsSync()
                ? Image.file(
                    File(widget.mediaPath),
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => _buildFallbackThumbnail(),
                  )
                : _buildFallbackThumbnail()));

    final filter = _getFilterByName(activeFilterName);
    if (filter != null) {
      previewMedia = ColorFiltered(
        colorFilter: filter,
        child: previewMedia,
      );
    }

    Widget thumbnailWidget = Stack(
      fit: StackFit.expand,
      children: [
        previewMedia,
        if (widget.textClips != null && widget.textClips!.isNotEmpty)
          for (final tc in widget.textClips!)
            Positioned(
              left: (tc['positionDx'] as num? ?? 0.3).toDouble() * 160,
              top: (tc['positionDy'] as num? ?? 0.4).toDouble() * 240,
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

                    // Top Media Thumbnail Card (Playing saved video live)
                    Center(
                      child: GestureDetector(
                        onTap: _toggleVideoPlayback,
                        child: Stack(
                          alignment: Alignment.bottomCenter,
                          children: [
                            Container(
                              width: 160,
                              height: 240,
                              decoration: BoxDecoration(
                                color: const Color(0xFF262626),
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
                            if (widget.isVideo && _videoPlayerController != null && !_videoPlayerController!.value.isPlaying)
                              Positioned.fill(
                                child: Center(
                                  child: Container(
                                    width: 44,
                                    height: 44,
                                    decoration: BoxDecoration(
                                      color: Colors.black.withOpacity(0.6),
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 28),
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

                    // Quick Action Chips (# Hashtags | Poll | Prompt)
                    Row(
                      children: [
                        _buildQuickChip('# Hashtags', Icons.tag, onTap: _addHashtagPrompt),
                        const SizedBox(width: 8),
                        _buildQuickChip('Poll', Icons.poll_outlined, onTap: () {}),
                        const SizedBox(width: 8),
                        _buildQuickChip('Prompt', Icons.chat_bubble_outline, onTap: () {}),
                      ],
                    ),

                    const SizedBox(height: 24),

                    // List Options (Tag people | Add location)
                    _buildOptionRow(
                      icon: Icons.person_outline,
                      title: 'Tag people',
                      onTap: () {},
                    ),
                    const Divider(color: Colors.white10, height: 1),
                    _buildOptionRow(
                      icon: Icons.location_on_outlined,
                      title: 'Add location',
                      onTap: () {},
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

                    const SizedBox(height: 10),

                    SwitchListTile(
                      value: _alsoShareToFeed,
                      onChanged: (val) {
                        setState(() {
                          _alsoShareToFeed = val;
                        });
                      },
                      title: const Text(
                        'Also share to Feed',
                        style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600),
                      ),
                      subtitle: const Text(
                        'This reel will also be visible on the home feed page.',
                        style: TextStyle(color: Colors.white54, fontSize: 12),
                      ),
                      activeColor: const Color(0xFF007AFF),
                      activeTrackColor: const Color(0xFF007AFF).withOpacity(0.3),
                      inactiveThumbColor: Colors.grey,
                      inactiveTrackColor: Colors.white12,
                      contentPadding: EdgeInsets.zero,
                    ),

                    const Divider(color: Colors.white10, height: 1),
                    const SizedBox(height: 10),

                    const Text(
                      'People you share this content with can see the location you tagged or added.',
                      style: TextStyle(color: Colors.white38, fontSize: 12),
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
                          ? Image.network(_selectedCoverPath!, fit: BoxFit.cover)
                          : Image.file(File(_selectedCoverPath!), fit: BoxFit.cover))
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
