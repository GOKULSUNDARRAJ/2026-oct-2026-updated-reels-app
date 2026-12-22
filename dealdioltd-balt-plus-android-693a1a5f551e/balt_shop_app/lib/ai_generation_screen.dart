import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:video_player/video_player.dart';
import 'edit_reel_screen.dart';
import 'services/gemini_media_ai_service.dart';

class _AttachedMedia {
  final String pathOrUrl;
  final bool isVideo;
  final String label;
  final Uint8List? thumbnailBytes;
  final int? sourceClipIndex;
  final Duration? trimStart;
  final Duration? trimEnd;
  final String? interactionId;

  const _AttachedMedia({
    required this.pathOrUrl,
    required this.isVideo,
    required this.label,
    this.thumbnailBytes,
    this.sourceClipIndex,
    this.trimStart,
    this.trimEnd,
    this.interactionId,
  });
}

class _ChatEntry {
  final String id;
  final bool isUser;
  String text;
  final bool isError;
  final bool isLoading;
  final String? mediaPath;
  final bool isVideoMedia;
  final String? aspectRatio;
  final String? interactionId;
  final String? modelUsed;
  final String? prompt;
  final int? sourceClipIndex;
  final int? tokensUsed;
  final String? attachmentThumbPath;
  final bool attachmentIsVideo;

  _ChatEntry({
    required this.id,
    required this.isUser,
    required this.text,
    this.isError = false,
    this.isLoading = false,
    this.mediaPath,
    this.isVideoMedia = false,
    this.aspectRatio,
    this.interactionId,
    this.modelUsed,
    this.prompt,
    this.sourceClipIndex,
    this.tokensUsed,
    this.attachmentThumbPath,
    this.attachmentIsVideo = false,
  });
}

class AIGenerationScreen extends StatefulWidget {
  final List<VideoClip> videoClips;
  final List<TextClip> textClips;
  final List<String> selectedStickers;
  final List<Offset> stickerPositions;

  const AIGenerationScreen({
    Key? key,
    required this.videoClips,
    required this.textClips,
    required this.selectedStickers,
    required this.stickerPositions,
  }) : super(key: key);

  @override
  State<AIGenerationScreen> createState() => _AIGenerationScreenState();
}

class _AIGenerationScreenState extends State<AIGenerationScreen> {
  final TextEditingController _promptController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final ImagePicker _imagePicker = ImagePicker();
  final GeminiMediaAIService _aiService = GeminiMediaAIService.instance;

  final List<_ChatEntry> _messages = [];

  GeminiMediaMode _mode = GeminiMediaMode.generateImage;
  String _aspectRatio = '9:16';
  int _videoDurationSec = 5;
  String _videoResolution = '720p';

  _AttachedMedia? _attachment;
  AdminAiConfig _adminConfig = const AdminAiConfig();
  bool _loadingConfig = true;
  bool _hasApiKey = false;
  bool _isBusy = false;
  GeminiCancelToken? _activeCancelToken;

  @override
  void initState() {
    super.initState();
    _initFromTimeline();
    _refreshAdminConfig();
  }

  @override
  void dispose() {
    _activeCancelToken?.cancel();
    _promptController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  /// Automatically pre-attaches the first clip from the Reel Editor timeline if available.
  void _initFromTimeline() {
    if (widget.videoClips.isEmpty) return;
    final first = widget.videoClips.first;
    final path = first.mediaPath ?? first.mockUrl;
    if (path == null || path.isEmpty) return;

    _attachment = _AttachedMedia(
      pathOrUrl: path,
      isVideo: first.isVideo,
      label: first.isVideo ? 'Timeline Video Clip 1' : 'Timeline Photo Clip 1',
      thumbnailBytes: first.thumbnailBytes,
      sourceClipIndex: 0,
      trimStart: first.trimStart,
      trimEnd: first.trimEnd,
    );
    _mode = first.isVideo ? GeminiMediaMode.editVideo : GeminiMediaMode.editImage;
  }

  Future<void> _refreshAdminConfig() async {
    if (mounted) setState(() => _loadingConfig = true);
    final cfg = await _aiService.fetchAdminConfig();
    final key = await _aiService.getApiKey();
    if (!mounted) return;
    setState(() {
      _adminConfig = cfg;
      _hasApiKey = key.isNotEmpty;
      _loadingConfig = false;
    });
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _setMode(GeminiMediaMode nextMode) {
    setState(() {
      _mode = nextMode;
      // Gemini Omni supports 9:16 and 16:9 for video
      if ((nextMode == GeminiMediaMode.generateVideo || nextMode == GeminiMediaMode.editVideo) &&
          _aspectRatio != '9:16' &&
          _aspectRatio != '16:9') {
        _aspectRatio = '9:16';
      }
      // Clear mismatched attachment type when switching modes explicitly
      if (nextMode == GeminiMediaMode.editImage && _attachment != null && _attachment!.isVideo) {
        _attachment = null;
      } else if (nextMode == GeminiMediaMode.editVideo && _attachment != null && !_attachment!.isVideo) {
        _attachment = null;
      } else if (nextMode == GeminiMediaMode.generateImage) {
        _attachment = null;
      }
    });
  }

  // --- Attachment Pickers (+ Button) ---

  void _showAttachmentSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xff1c1d1f),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: Colors.white24,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
                const Text(
                  'Attach Image or Video for AI Editing',
                  style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 14),
                if (widget.videoClips.isNotEmpty) ...[
                  const Text(
                    'From Editor Timeline',
                    style: TextStyle(color: Colors.white54, fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 76,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: widget.videoClips.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 10),
                      itemBuilder: (_, idx) {
                        final clip = widget.videoClips[idx];
                        final path = clip.mediaPath ?? clip.mockUrl ?? '';
                        return GestureDetector(
                          onTap: () {
                            Navigator.pop(ctx);
                            if (path.isEmpty) return;
                            setState(() {
                              _attachment = _AttachedMedia(
                                pathOrUrl: path,
                                isVideo: clip.isVideo,
                                label: 'Timeline ${clip.isVideo ? "Video" : "Photo"} #${idx + 1}',
                                thumbnailBytes: clip.thumbnailBytes,
                                sourceClipIndex: idx,
                                trimStart: clip.trimStart,
                                trimEnd: clip.trimEnd,
                              );
                              _mode = clip.isVideo ? GeminiMediaMode.editVideo : GeminiMediaMode.editImage;
                            });
                          },
                          child: Container(
                            width: 72,
                            decoration: BoxDecoration(
                              color: Colors.black38,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: Colors.blueAccent.withOpacity(0.5)),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                if (clip.thumbnailBytes != null && clip.thumbnailBytes!.isNotEmpty)
                                  Image.memory(clip.thumbnailBytes!, fit: BoxFit.cover)
                                else if (!clip.isVideo && clip.mediaPath != null && File(clip.mediaPath!).existsSync())
                                  Image.file(File(clip.mediaPath!), fit: BoxFit.cover)
                                else
                                  Center(
                                    child: Icon(
                                      clip.isVideo ? Icons.videocam : Icons.image,
                                      color: Colors.white54,
                                    ),
                                  ),
                                Positioned(
                                  bottom: 4,
                                  left: 4,
                                  right: 4,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: Colors.black87,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      clip.isVideo ? 'VID ${idx + 1}' : 'IMG ${idx + 1}',
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 14),
                ],
                _buildSheetAction(
                  icon: Icons.photo_library_outlined,
                  color: Colors.purpleAccent,
                  title: 'Pick Image from Gallery',
                  subtitle: 'Edit photo or animate into a video',
                  onTap: () async {
                    Navigator.pop(ctx);
                    final picked = await _imagePicker.pickImage(source: ImageSource.gallery);
                    if (picked != null && mounted) {
                      setState(() {
                        _attachment = _AttachedMedia(
                          pathOrUrl: picked.path,
                          isVideo: false,
                          label: picked.name,
                        );
                        if (_mode != GeminiMediaMode.generateVideo) {
                          _mode = GeminiMediaMode.editImage;
                        }
                      });
                    }
                  },
                ),
                _buildSheetAction(
                  icon: Icons.camera_alt_outlined,
                  color: Colors.tealAccent,
                  title: 'Take Photo with Camera',
                  subtitle: 'Capture a photo to enhance or animate',
                  onTap: () async {
                    Navigator.pop(ctx);
                    final picked = await _imagePicker.pickImage(source: ImageSource.camera);
                    if (picked != null && mounted) {
                      setState(() {
                        _attachment = _AttachedMedia(
                          pathOrUrl: picked.path,
                          isVideo: false,
                          label: 'Camera Photo',
                        );
                        if (_mode != GeminiMediaMode.generateVideo) {
                          _mode = GeminiMediaMode.editImage;
                        }
                      });
                    }
                  },
                ),
                _buildSheetAction(
                  icon: Icons.video_library_outlined,
                  color: Colors.lightBlueAccent,
                  title: 'Pick Video from Gallery',
                  subtitle: 'Transform or edit video (up to 15s)',
                  onTap: () async {
                    Navigator.pop(ctx);
                    final picked = await _imagePicker.pickVideo(source: ImageSource.gallery);
                    if (picked != null && mounted) {
                      setState(() {
                        _attachment = _AttachedMedia(
                          pathOrUrl: picked.path,
                          isVideo: true,
                          label: picked.name,
                        );
                        _mode = GeminiMediaMode.editVideo;
                      });
                    }
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildSheetAction({
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      leading: CircleAvatar(
        backgroundColor: color.withOpacity(0.14),
        child: Icon(icon, color: color, size: 20),
      ),
      title: Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 14)),
      subtitle: Text(subtitle, style: const TextStyle(color: Colors.white54, fontSize: 12)),
      onTap: onTap,
    );
  }

  // --- Settings / API Key & Balance Dialog ---

  Future<void> _showApiSettingsDialog() async {
    final localKey = await _aiService.getLocalOverrideApiKey();
    final keyCtrl = TextEditingController(text: localKey);
    bool obscure = true;

    if (!mounted) return;
    await showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return AlertDialog(
              backgroundColor: const Color(0xff1e1f20),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
              title: const Row(
                children: [
                  Icon(Icons.auto_awesome, color: Colors.blueAccent, size: 20),
                  SizedBox(width: 8),
                  Text('Gemini AI & Token Balance', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
                ],
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Admin Panel Sync Status Box
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.05),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.white12),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('Admin Panel Sync', style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.bold)),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: _adminConfig.hasServerConfig ? Colors.green.withOpacity(0.2) : Colors.amber.withOpacity(0.2),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  _adminConfig.hasServerConfig ? 'Connected' : 'Local Mode',
                                  style: TextStyle(
                                    color: _adminConfig.hasServerConfig ? Colors.greenAccent : Colors.amberAccent,
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          if (_adminConfig.hasServerConfig) ...[
                            Text(
                              _adminConfig.quotaExhausted
                                  ? 'Status: AI Tokens / Quota Exhausted'
                                  : (_adminConfig.isFreeTier
                                      ? 'Plan: FREE AI'
                                      : 'Plan: Paid (${_adminConfig.remainingTokens ?? 0} tokens left)'),
                              style: TextStyle(
                                color: _adminConfig.quotaExhausted
                                    ? Colors.redAccent
                                    : (_adminConfig.isFreeTier ? Colors.greenAccent : Colors.white),
                                fontSize: 13.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Image: ${_adminConfig.imageModel}\nVideo: ${_adminConfig.videoModel}',
                              style: const TextStyle(color: Colors.white60, fontSize: 11.5, height: 1.4),
                            ),
                          ] else
                            const Text(
                              'Configure Gemini API key in Reels Admin → AI API & Tokens tab, or enter a local test key below.',
                              style: TextStyle(color: Colors.white60, fontSize: 12),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'Local Override Gemini API Key (optional)',
                      style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: keyCtrl,
                      obscureText: obscure,
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                      decoration: InputDecoration(
                        hintText: 'AIzaSy... (leave blank to use Admin Panel key)',
                        hintStyle: const TextStyle(color: Colors.white30, fontSize: 12),
                        filled: true,
                        fillColor: const Color(0xff131314),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                        suffixIcon: IconButton(
                          icon: Icon(obscure ? Icons.visibility_off : Icons.visibility, color: Colors.white54, size: 18),
                          onPressed: () => setDialogState(() => obscure = !obscure),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancel', style: TextStyle(color: Colors.white60)),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.blueAccent,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: () async {
                    await _aiService.saveApiKey(keyCtrl.text.trim());
                    if (ctx.mounted) Navigator.pop(ctx);
                    await _refreshAdminConfig();
                  },
                  child: const Text('Save & Sync'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  bool _isCasualGreeting(String text) {
    final lower = text.trim().toLowerCase().replaceAll(RegExp(r'[!.,?]+$'), '').trim();
    const greetings = {
      'hi',
      'hii',
      'hiii',
      'hello',
      'hey',
      'heyy',
      'yo',
      'hola',
      'good morning',
      'good afternoon',
      'good evening',
      'how are you',
      'who are you',
      'help',
      'what can you do',
    };
    return greetings.contains(lower);
  }

  // --- Send Prompt & Run Gemini (or Free AI) Image/Video Generation or Editing ---

  Future<void> _sendPrompt([String? overrideText]) async {
    final String prompt = (overrideText ?? _promptController.text).trim();
    if (prompt.isEmpty || _isBusy) return;

    // Quietly refresh latest Admin Panel config if key wasn't loaded yet
    if (!_hasApiKey) {
      await _refreshAdminConfig();
      if (!mounted) return;
    }

    if (!_adminConfig.isEnabled) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('AI Studio is currently disabled by Administrator.')),
      );
      return;
    }

    final bool isGreeting = _isCasualGreeting(prompt);
    final apiKey = await _aiService.getApiKey();

    // Only require a Gemini API key when Admin explicitly selected Paid Token Quota mode
    if (!isGreeting && apiKey.isEmpty && !_adminConfig.isFreeTier) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Admin needs to save the Gemini API key in Reels Admin → AI API & Tokens.')),
      );
      return;
    }

    if (!mounted) return;

    // Validate required source media for edit modes (skip if casual greeting)
    if (!isGreeting && _mode == GeminiMediaMode.editImage && (_attachment == null || _attachment!.isVideo)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Tap + to attach an image to edit, or switch to Generate Image.')),
      );
      _showAttachmentSheet();
      return;
    }
    if (!isGreeting && _mode == GeminiMediaMode.editVideo && (_attachment == null || !_attachment!.isVideo)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Tap + to attach a video to edit, or switch to Generate Video.')),
      );
      _showAttachmentSheet();
      return;
    }

    final _AttachedMedia? currentAttachment = _attachment;
    final GeminiMediaMode activeMode = _mode;
    final String activeRatio = _aspectRatio;
    final int activeDuration = _videoDurationSec;
    final String activeRes = _videoResolution;

    _promptController.clear();
    final cancelToken = GeminiCancelToken();
    final loadingId = 'loading_${DateTime.now().millisecondsSinceEpoch}';

    setState(() {
      _isBusy = true;
      _activeCancelToken = cancelToken;
      _messages.add(
        _ChatEntry(
          id: 'user_${DateTime.now().millisecondsSinceEpoch}',
          isUser: true,
          text: prompt,
          attachmentThumbPath: currentAttachment?.pathOrUrl,
          attachmentIsVideo: currentAttachment?.isVideo ?? false,
        ),
      );
      _messages.add(
        _ChatEntry(
          id: loadingId,
          isUser: false,
          text: isGreeting ? 'Thinking...' : 'Connecting to AI Studio...',
          isLoading: true,
        ),
      );
    });
    _scrollToBottom();

    void updateLoadingText(String status) {
      if (!mounted) return;
      final idx = _messages.indexWhere((m) => m.id == loadingId);
      if (idx != -1) {
        setState(() {
          _messages[idx].text = status;
        });
      }
    }

    String targetModel = '';
    try {
      if (isGreeting) {
        final reply = await _aiService.chatReply(prompt);
        if (!mounted) return;
        setState(() {
          _messages.removeWhere((m) => m.id == loadingId);
          _messages.add(
            _ChatEntry(
              id: 'ai_${DateTime.now().millisecondsSinceEpoch}',
              isUser: false,
              text: reply,
            ),
          );
        });
        _scrollToBottom();
        return;
      }

      targetModel = (activeMode == GeminiMediaMode.generateVideo || activeMode == GeminiMediaMode.editVideo)
          ? await _aiService.getVideoModel()
          : await _aiService.getImageModel();

      if (_adminConfig.hasServerConfig && _adminConfig.quotaExhausted && !_adminConfig.isFreeTier) {
        throw GeminiApiException(
          _adminConfig.quotaErrorMessage.isNotEmpty
              ? _adminConfig.quotaErrorMessage
              : 'AI API token quota is exhausted. Administrator needs to buy/top up credits.',
          statusCode: 429,
        );
      }

      // Execute Gemini Image or Video Gen/Edit
      GeminiMediaResult result;
      if (activeMode == GeminiMediaMode.generateImage || activeMode == GeminiMediaMode.editImage) {
        result = await _aiService.generateOrEditImage(
          prompt: prompt,
          sourceImagePath: activeMode == GeminiMediaMode.editImage && currentAttachment?.interactionId == null
              ? currentAttachment?.pathOrUrl
              : null,
          previousInteractionId: activeMode == GeminiMediaMode.editImage ? currentAttachment?.interactionId : null,
          aspectRatio: activeRatio,
          imageSize: '1K',
          onStatus: updateLoadingText,
          cancelToken: cancelToken,
        );
      } else {
        result = await _aiService.generateOrEditVideo(
          prompt: prompt,
          referenceImagePath: (activeMode == GeminiMediaMode.generateVideo &&
                  currentAttachment != null &&
                  !currentAttachment.isVideo)
              ? currentAttachment.pathOrUrl
              : null,
          sourceVideoPath: (activeMode == GeminiMediaMode.editVideo && currentAttachment?.interactionId == null)
              ? currentAttachment?.pathOrUrl
              : null,
          sourceTrimStart: currentAttachment?.trimStart,
          sourceTrimEnd: currentAttachment?.trimEnd,
          previousInteractionId: activeMode == GeminiMediaMode.editVideo ? currentAttachment?.interactionId : null,
          aspectRatio: activeRatio,
          durationSeconds: activeDuration,
          resolution: activeRes,
          onStatus: updateLoadingText,
          cancelToken: cancelToken,
        );
      }

      // Report real Gemini token usage to Admin Panel in the background
      unawaited(
        _aiService.reportUsageToAdmin(mode: activeMode, result: result, prompt: prompt).then((_) {
          if (mounted) _refreshAdminConfig();
        }),
      );

      if (!mounted) return;
      setState(() {
        _messages.removeWhere((m) => m.id == loadingId);
        _messages.add(
          _ChatEntry(
            id: 'ai_${DateTime.now().millisecondsSinceEpoch}',
            isUser: false,
            text: result.assistantText?.isNotEmpty == true
                ? result.assistantText!
                : (result.isVideo
                    ? 'Video ready (${result.modelUsed})'
                    : 'Image ready (${result.modelUsed})'),
            mediaPath: result.localFilePath,
            isVideoMedia: result.isVideo,
            aspectRatio: result.aspectRatio,
            interactionId: result.interactionId,
            modelUsed: result.modelUsed,
            prompt: prompt,
            sourceClipIndex: currentAttachment?.sourceClipIndex,
            tokensUsed: result.totalTokens > 0 ? result.totalTokens : null,
          ),
        );
      });
      _scrollToBottom();
    } catch (e) {
      // Immediately alert Admin Panel if Google Gemini reports quota/tokens exhausted (HTTP 429/402)
      if (_aiService.isQuotaExhaustedError(e)) {
        unawaited(
          _aiService
              .reportQuotaExhaustedToAdmin(
                mode: activeMode,
                modelUsed: targetModel,
                prompt: prompt,
                errorMessage: e.toString(),
              )
              .then((_) {
            if (mounted) _refreshAdminConfig();
          }),
        );
      }
      if (!mounted) return;
      setState(() {
        _messages.removeWhere((m) => m.id == loadingId);
        _messages.add(
          _ChatEntry(
            id: 'err_${DateTime.now().millisecondsSinceEpoch}',
            isUser: false,
            text: e.toString(),
            isError: true,
          ),
        );
      });
      _scrollToBottom();
    } finally {
      if (mounted) {
        setState(() {
          _isBusy = false;
          _activeCancelToken = null;
        });
      }
    }
  }

  void _cancelActiveRequest() {
    _activeCancelToken?.cancel();
  }

  // --- Apply Generated / Edited Media Back to Reel Editor ---

  Future<void> _applyMediaToEditor(_ChatEntry entry, {required bool replaceSourceClip}) async {
    final path = entry.mediaPath;
    if (path == null || path.isEmpty || !File(path).existsSync()) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Media file not found on device.')),
      );
      return;
    }

    Duration clipDuration = const Duration(seconds: 5);
    Uint8List? thumbBytes;

    if (entry.isVideoMedia) {
      try {
        final probe = VideoPlayerController.file(File(path));
        await probe.initialize();
        if (probe.value.duration > Duration.zero) {
          clipDuration = probe.value.duration;
        }
        await probe.dispose();
      } catch (e) {
        debugPrint('[GeminiStudio] Could not probe video duration: $e');
        clipDuration = Duration(seconds: _videoDurationSec);
      }
    } else {
      try {
        thumbBytes = await File(path).readAsBytes();
      } catch (_) {}
    }

    final newClip = VideoClip(
      id: 'gemini_${entry.isVideoMedia ? "vid" : "img"}_${DateTime.now().millisecondsSinceEpoch}',
      mediaPath: path,
      thumbnailBytes: thumbBytes,
      sourceDuration: clipDuration,
      trimStart: Duration.zero,
      trimEnd: clipDuration,
      isVideo: entry.isVideoMedia,
    );

    final List<VideoClip> updatedClips = List<VideoClip>.from(widget.videoClips);
    final int? replaceIdx = entry.sourceClipIndex;
    if (replaceSourceClip && replaceIdx != null && replaceIdx >= 0 && replaceIdx < updatedClips.length) {
      updatedClips[replaceIdx] = newClip;
    } else if (replaceSourceClip && updatedClips.isNotEmpty) {
      updatedClips[0] = newClip;
    } else {
      updatedClips.add(newClip);
    }

    if (!mounted) return;
    Navigator.pop(context, {
      'clips': updatedClips,
      'texts': List<TextClip>.from(widget.textClips),
      'stickers': List<String>.from(widget.selectedStickers),
    });
  }

  // --- Starter Prompts per Mode ---

  List<String> _starterPromptsForMode() {
    switch (_mode) {
      case GeminiMediaMode.generateImage:
        return [
          'Gourmet cheeseburger with melted cheddar, studio food photography, dramatic steam, 9:16',
          'Modern restaurant discount promo poster with warm golden lighting',
          'Fresh artisan wood-fired pizza pulled from oven, cinematic close-up',
          'Iced caramel latte splash on dark marble table, commercial ad photo',
        ];
      case GeminiMediaMode.editImage:
        return [
          'Replace the background with a luxury studio backdrop and cinematic lighting',
          'Enhance colors, sharpness, and warm golden-hour lighting',
          'Turn this photo into a vibrant 3D Pixar animated style',
          'Remove clutter from the background and make the subject pop',
        ];
      case GeminiMediaMode.generateVideo:
        return _attachment != null && !_attachment!.isVideo
            ? [
                'Animate this photo with smooth cinematic slow zoom-in and subtle glowing light particles',
                'Make the camera slowly orbit around the subject with upbeat ambient sound',
                'Bring this scene to life with gentle natural movement and warm lighting',
              ]
            : [
                'Cinematic slow-motion close-up of sizzling street food on a hot grill with steam and audio',
                'Drone-style reveal of a cozy cafe interior at golden hour with coffee pouring',
                'Vibrant commercial reel of fresh crispy fries and burger in dramatic lighting',
              ];
      case GeminiMediaMode.editVideo:
        return [
          'Change the lighting to a warm golden sunset cinematic film look',
          'Transform the background into a glowing neon night city vibe',
          'Apply stylized 3D animated look while keeping all original movement',
          'Enhance colors and add dramatic studio contrast to the whole clip',
        ];
    }
  }

  String _hintForMode() {
    switch (_mode) {
      case GeminiMediaMode.generateImage:
        return 'Describe the image to generate...';
      case GeminiMediaMode.editImage:
        return 'Describe how to edit this image...';
      case GeminiMediaMode.generateVideo:
        return _attachment != null && !_attachment!.isVideo
            ? 'Describe how to animate this image...'
            : 'Describe the video & audio to generate...';
      case GeminiMediaMode.editVideo:
        return 'Describe how to edit this video...';
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool isVideoMode = _mode == GeminiMediaMode.generateVideo || _mode == GeminiMediaMode.editVideo;
    final List<String> ratioChoices = isVideoMode ? ['9:16', '16:9'] : ['9:16', '1:1', '4:5', '16:9'];

    return Scaffold(
      backgroundColor: const Color(0xff131314),
      appBar: AppBar(
        backgroundColor: const Color(0xff131314),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new, color: Colors.white70, size: 18),
          onPressed: () => Navigator.pop(context),
        ),
        titleSpacing: 0,
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [Colors.blueAccent.withOpacity(0.24), Colors.purpleAccent.withOpacity(0.2)],
                ),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Colors.blueAccent.withOpacity(0.4)),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.auto_awesome, size: 14, color: Colors.lightBlueAccent),
                  SizedBox(width: 6),
                  Text(
                    'Gemini Studio',
                    style: TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          // AI Plan Status Pill (FREE / Paid Active / Quota Exhausted) synced with Admin Panel
          GestureDetector(
            onTap: _refreshAdminConfig,
            child: Container(
              margin: const EdgeInsets.symmetric(vertical: 10),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: _adminConfig.quotaExhausted
                    ? Colors.redAccent.withOpacity(0.18)
                    : (_adminConfig.isFreeTier ? Colors.greenAccent.withOpacity(0.14) : const Color(0xff1e1f20)),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: _adminConfig.quotaExhausted
                      ? Colors.redAccent.withOpacity(0.7)
                      : (_adminConfig.isFreeTier
                          ? Colors.greenAccent.withOpacity(0.55)
                          : Colors.blueAccent.withOpacity(0.5)),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    _adminConfig.quotaExhausted
                        ? Icons.warning_amber_rounded
                        : (_adminConfig.isFreeTier ? Icons.verified_outlined : Icons.auto_awesome),
                    size: 13,
                    color: _adminConfig.quotaExhausted
                        ? Colors.redAccent
                        : (_adminConfig.isFreeTier ? Colors.greenAccent : Colors.lightBlueAccent),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    _loadingConfig
                        ? '...'
                        : (_adminConfig.quotaExhausted
                            ? 'Quota Full'
                            : (_adminConfig.isFreeTier ? 'FREE' : 'Pro AI')),
                    style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ),
          ),
          IconButton(
            tooltip: 'AI Settings & API Key',
            onPressed: _showApiSettingsDialog,
            icon: Stack(
              clipBehavior: Clip.none,
              children: [
                const Icon(Icons.vpn_key_outlined, color: Colors.white70, size: 20),
                Positioned(
                  right: -2,
                  top: -2,
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: _hasApiKey ? Colors.greenAccent : Colors.amberAccent,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          // Mode Selector Tabs (Generate Image | Edit Image | Generate Video | Edit Video)
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              children: [
                _buildModeChip(GeminiMediaMode.generateImage, Icons.image_outlined, 'Gen Image'),
                const SizedBox(width: 8),
                _buildModeChip(GeminiMediaMode.editImage, Icons.auto_fix_high, 'Edit Image'),
                const SizedBox(width: 8),
                _buildModeChip(GeminiMediaMode.generateVideo, Icons.movie_creation_outlined, 'Gen Video'),
                const SizedBox(width: 8),
                _buildModeChip(GeminiMediaMode.editVideo, Icons.video_settings_outlined, 'Edit Video'),
              ],
            ),
          ),

          // Compact Aspect Ratio / Video Duration / Cost Controls
          Container(
            height: 36,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                ...ratioChoices.map(
                  (r) => Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(r, style: TextStyle(fontSize: 11, color: _aspectRatio == r ? Colors.white : Colors.white60)),
                      selected: _aspectRatio == r,
                      selectedColor: Colors.blueAccent.withOpacity(0.35),
                      backgroundColor: const Color(0xff1e1f20),
                      side: BorderSide(color: _aspectRatio == r ? Colors.blueAccent : Colors.white12),
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      onSelected: (_) => setState(() => _aspectRatio = r),
                    ),
                  ),
                ),
                if (isVideoMode) ...[
                  const SizedBox(width: 4),
                  ...[5, 8, 10, 15].map(
                    (sec) => Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text('${sec}s', style: TextStyle(fontSize: 11, color: _videoDurationSec == sec ? Colors.white : Colors.white60)),
                        selected: _videoDurationSec == sec,
                        selectedColor: Colors.purpleAccent.withOpacity(0.35),
                        backgroundColor: const Color(0xff1e1f20),
                        side: BorderSide(color: _videoDurationSec == sec ? Colors.purpleAccent : Colors.white12),
                        visualDensity: VisualDensity.compact,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        onSelected: (_) => setState(() => _videoDurationSec = sec),
                      ),
                    ),
                  ),
                  ChoiceChip(
                    label: Text(_videoResolution, style: const TextStyle(fontSize: 11, color: Colors.white70)),
                    selected: false,
                    backgroundColor: const Color(0xff1e1f20),
                    side: const BorderSide(color: Colors.white12),
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    onSelected: (_) => setState(() {
                      _videoResolution = _videoResolution == '720p' ? '1080p' : '720p';
                    }),
                  ),
                ],
              ],
            ),
          ),

          const Divider(color: Colors.white10, height: 12),

          // Chat Feed or Empty Starter State
          Expanded(
            child: _messages.isEmpty
                ? _buildEmptyState()
                : ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 16),
                    itemCount: _messages.length,
                    itemBuilder: (context, index) => _buildMessageBubble(_messages[index]),
                  ),
          ),

          // Attached Media Preview Bar (when editing an image/video or animating a photo)
          if (_attachment != null)
            Container(
              margin: const EdgeInsets.fromLTRB(14, 4, 14, 4),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xff1e1f20),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.blueAccent.withOpacity(0.4)),
              ),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: SizedBox(
                      width: 40,
                      height: 40,
                      child: _buildAttachmentThumbnail(_attachment!),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _attachment!.label,
                          style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w600),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          _attachment!.interactionId != null
                              ? 'Multi-turn edit session active'
                              : (_attachment!.isVideo ? 'Video attached (up to 15s)' : 'Image attached for editing/animation'),
                          style: const TextStyle(color: Colors.lightBlueAccent, fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white54, size: 18),
                    onPressed: () => setState(() => _attachment = null),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                  ),
                ],
              ),
            ),

          // Chat Composer Footer
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              color: const Color(0xff131314),
              child: Row(
                children: [
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        color: const Color(0xff1e1f20),
                        borderRadius: BorderRadius.circular(28),
                        border: Border.all(color: Colors.white12),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Row(
                        children: [
                          IconButton(
                            icon: const Icon(Icons.add_circle_outline, color: Colors.white70, size: 22),
                            tooltip: 'Attach Image or Video',
                            onPressed: _isBusy ? null : _showAttachmentSheet,
                          ),
                          Expanded(
                            child: TextField(
                              controller: _promptController,
                              enabled: !_isBusy,
                              minLines: 1,
                              maxLines: 3,
                              style: const TextStyle(color: Colors.white, fontSize: 14),
                              decoration: InputDecoration(
                                hintText: _hintForMode(),
                                hintStyle: const TextStyle(color: Colors.white38, fontSize: 13.5),
                                border: InputBorder.none,
                              ),
                              onSubmitted: (_) => _sendPrompt(),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  CircleAvatar(
                    backgroundColor: _isBusy ? Colors.redAccent : Colors.blueAccent,
                    radius: 23,
                    child: IconButton(
                      icon: Icon(_isBusy ? Icons.stop_rounded : Icons.send_rounded, color: Colors.white, size: 19),
                      onPressed: _isBusy ? _cancelActiveRequest : () => _sendPrompt(),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildModeChip(GeminiMediaMode mode, IconData icon, String label) {
    final bool selected = _mode == mode;
    return GestureDetector(
      onTap: () => _setMode(mode),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? Colors.blueAccent : const Color(0xff1e1f20),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: selected ? Colors.lightBlueAccent : Colors.white12),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: selected ? Colors.white : Colors.white70),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: selected ? Colors.white : Colors.white70,
                fontSize: 12,
                fontWeight: selected ? FontWeight.bold : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAttachmentThumbnail(_AttachedMedia att) {
    if (att.thumbnailBytes != null && att.thumbnailBytes!.isNotEmpty) {
      return Image.memory(att.thumbnailBytes!, fit: BoxFit.cover);
    }
    if (!att.isVideo) {
      if (att.pathOrUrl.startsWith('http')) {
        return Image.network(att.pathOrUrl, fit: BoxFit.cover);
      }
      if (File(att.pathOrUrl).existsSync()) {
        return Image.file(File(att.pathOrUrl), fit: BoxFit.cover);
      }
    }
    return Container(
      color: Colors.blueGrey.shade900,
      child: Icon(att.isVideo ? Icons.videocam : Icons.image, color: Colors.white70, size: 20),
    );
  }

  Widget _buildEmptyState() {
    final prompts = _starterPromptsForMode();
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: Column(
        children: [
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                colors: [Colors.blueAccent.withOpacity(0.25), Colors.purpleAccent.withOpacity(0.25)],
              ),
              border: Border.all(color: Colors.blueAccent.withOpacity(0.4)),
            ),
            child: const Icon(Icons.auto_awesome, color: Colors.lightBlueAccent, size: 28),
          ),
          const SizedBox(height: 14),
          const Text(
            'Gemini AI Image & Video Studio',
            style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),
          Text(
            'Nano Banana 2.1 (Image Gen & Edit) • Gemini Omni 1.2 (Video Gen & Edit with Audio)',
            style: TextStyle(color: Colors.white.withOpacity(0.55), fontSize: 12),
            textAlign: TextAlign.center,
          ),
          if (!_hasApiKey && !_loadingConfig && !_adminConfig.isFreeTier) ...[
            const SizedBox(height: 16),
            GestureDetector(
              onTap: _showApiSettingsDialog,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.amberAccent.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.amberAccent.withOpacity(0.5)),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.vpn_key, color: Colors.amberAccent, size: 16),
                    SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'Set Gemini API Key in Admin Panel (or tap here for local key)',
                        style: TextStyle(color: Colors.amberAccent, fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 22),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'Try a prompt:',
              style: TextStyle(color: Colors.white.withOpacity(0.6), fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(height: 10),
          ...prompts.map(
            (p) => GestureDetector(
              onTap: () => _sendPrompt(p),
              child: Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: const Color(0xff1e1f20),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.white10),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.auto_awesome_outlined, color: Colors.lightBlueAccent, size: 16),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(p, style: const TextStyle(color: Colors.white, fontSize: 13, height: 1.35)),
                    ),
                    const Icon(Icons.arrow_forward_ios, color: Colors.white30, size: 12),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMessageBubble(_ChatEntry msg) {
    final bool isUser = msg.isUser;
    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 14),
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.88),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!isUser) ...[
              CircleAvatar(
                backgroundColor: msg.isError ? Colors.redAccent.withOpacity(0.25) : Colors.blueAccent,
                radius: 14,
                child: Icon(
                  msg.isError ? Icons.error_outline : Icons.auto_awesome,
                  size: 14,
                  color: msg.isError ? Colors.redAccent : Colors.white,
                ),
              ),
              const SizedBox(width: 8),
            ],
            Flexible(
              child: Column(
                crossAxisAlignment: isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: isUser
                          ? const Color(0xff2b2d30)
                          : (msg.isError ? Colors.redAccent.withOpacity(0.14) : const Color(0xff1e1f20)),
                      borderRadius: BorderRadius.circular(16),
                      border: msg.isError ? Border.all(color: Colors.redAccent.withOpacity(0.4)) : null,
                    ),
                    child: msg.isLoading
                        ? Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const SizedBox(
                                width: 15,
                                height: 15,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.lightBlueAccent),
                              ),
                              const SizedBox(width: 10),
                              Flexible(
                                child: Text(
                                  msg.text,
                                  style: const TextStyle(color: Colors.white70, fontSize: 13),
                                ),
                              ),
                            ],
                          )
                        : Text(
                            msg.text,
                            style: TextStyle(
                              color: msg.isError ? Colors.redAccent.shade100 : Colors.white,
                              fontSize: 13.5,
                              height: 1.4,
                            ),
                          ),
                  ),
                  if (msg.mediaPath != null && msg.mediaPath!.isNotEmpty)
                    _GeneratedMediaCard(
                      entry: msg,
                      hasTimelineClips: widget.videoClips.isNotEmpty,
                      onContinueEditing: () {
                        setState(() {
                          _attachment = _AttachedMedia(
                            pathOrUrl: msg.mediaPath!,
                            isVideo: msg.isVideoMedia,
                            label: msg.isVideoMedia ? 'Generated Video (Multi-turn)' : 'Generated Image (Multi-turn)',
                            sourceClipIndex: msg.sourceClipIndex,
                            interactionId: msg.interactionId,
                          );
                          _mode = msg.isVideoMedia ? GeminiMediaMode.editVideo : GeminiMediaMode.editImage;
                        });
                      },
                      onAnimateToVideo: !msg.isVideoMedia
                          ? () {
                              setState(() {
                                _attachment = _AttachedMedia(
                                  pathOrUrl: msg.mediaPath!,
                                  isVideo: false,
                                  label: 'Animate AI Image',
                                  sourceClipIndex: msg.sourceClipIndex,
                                );
                                _mode = GeminiMediaMode.generateVideo;
                                if (_aspectRatio != '9:16' && _aspectRatio != '16:9') {
                                  _aspectRatio = '9:16';
                                }
                              });
                            }
                          : null,
                      onReplaceClip: () => _applyMediaToEditor(msg, replaceSourceClip: true),
                      onAddToTimeline: () => _applyMediaToEditor(msg, replaceSourceClip: false),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Self-contained preview card for a single generated/edited local image or video file.
class _GeneratedMediaCard extends StatefulWidget {
  final _ChatEntry entry;
  final bool hasTimelineClips;
  final VoidCallback onContinueEditing;
  final VoidCallback? onAnimateToVideo;
  final VoidCallback onReplaceClip;
  final VoidCallback onAddToTimeline;

  const _GeneratedMediaCard({
    Key? key,
    required this.entry,
    required this.hasTimelineClips,
    required this.onContinueEditing,
    required this.onReplaceClip,
    required this.onAddToTimeline,
    this.onAnimateToVideo,
  }) : super(key: key);

  @override
  State<_GeneratedMediaCard> createState() => _GeneratedMediaCardState();
}

class _GeneratedMediaCardState extends State<_GeneratedMediaCard> {
  VideoPlayerController? _controller;
  bool _initialized = false;
  bool _isMuted = false;

  @override
  void initState() {
    super.initState();
    if (widget.entry.isVideoMedia && widget.entry.mediaPath != null) {
      _initPlayer(widget.entry.mediaPath!);
    }
  }

  Future<void> _initPlayer(String filePath) async {
    final ctrl = VideoPlayerController.file(File(filePath));
    _controller = ctrl;
    try {
      await ctrl.initialize();
      await ctrl.setLooping(true);
      await ctrl.play();
      if (mounted) setState(() => _initialized = true);
    } catch (e) {
      debugPrint('[GeminiStudio] Local video preview error: $e');
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  double _parseRatio(String? r) {
    switch (r) {
      case '16:9':
        return 16 / 9;
      case '1:1':
        return 1.0;
      case '4:5':
        return 4 / 5;
      case '9:16':
      default:
        return 9 / 16;
    }
  }

  @override
  Widget build(BuildContext context) {
    final double ratio = _initialized && _controller != null && _controller!.value.aspectRatio > 0
        ? _controller!.value.aspectRatio
        : _parseRatio(widget.entry.aspectRatio);
    final double previewWidth = ratio < 1.0 ? 225 : 310;

    return Container(
      margin: const EdgeInsets.only(top: 10),
      width: previewWidth + 24,
      decoration: BoxDecoration(
        color: const Color(0xff1c1d1f),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white12),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AspectRatio(
            aspectRatio: ratio,
            child: widget.entry.isVideoMedia
                ? (_initialized && _controller != null
                    ? Stack(
                        fit: StackFit.expand,
                        children: [
                          GestureDetector(
                            onTap: () {
                              setState(() {
                                if (_controller!.value.isPlaying) {
                                  _controller!.pause();
                                } else {
                                  _controller!.play();
                                }
                              });
                            },
                            child: VideoPlayer(_controller!),
                          ),
                          Positioned(
                            right: 8,
                            bottom: 8,
                            child: Row(
                              children: [
                                _overlayIconBtn(
                                  _isMuted ? Icons.volume_off : Icons.volume_up,
                                  () {
                                    setState(() {
                                      _isMuted = !_isMuted;
                                      _controller!.setVolume(_isMuted ? 0.0 : 1.0);
                                    });
                                  },
                                ),
                                const SizedBox(width: 6),
                                _overlayIconBtn(
                                  _controller!.value.isPlaying ? Icons.pause : Icons.play_arrow,
                                  () {
                                    setState(() {
                                      if (_controller!.value.isPlaying) {
                                        _controller!.pause();
                                      } else {
                                        _controller!.play();
                                      }
                                    });
                                  },
                                ),
                              ],
                            ),
                          ),
                        ],
                      )
                    : const Center(child: CircularProgressIndicator(color: Colors.blueAccent)))
                : Image.file(
                    File(widget.entry.mediaPath!),
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const Center(
                      child: Icon(Icons.broken_image, color: Colors.white38, size: 36),
                    ),
                  ),
          ),

          // Action buttons bar
          Container(
            color: Colors.black26,
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _miniBtn(
                      icon: Icons.auto_fix_high,
                      label: 'Edit',
                      color: Colors.lightBlueAccent,
                      onTap: widget.onContinueEditing,
                    ),
                    if (widget.onAnimateToVideo != null)
                      _miniBtn(
                        icon: Icons.movie_filter_outlined,
                        label: 'Animate',
                        color: Colors.purpleAccent,
                        onTap: widget.onAnimateToVideo!,
                      ),
                    if (widget.hasTimelineClips)
                      _miniBtn(
                        icon: Icons.swap_horiz,
                        label: 'Replace',
                        color: Colors.orangeAccent,
                        onTap: widget.onReplaceClip,
                      ),
                    _miniBtn(
                      icon: Icons.add_to_photos_outlined,
                      label: 'Add to Editor',
                      color: Colors.greenAccent,
                      onTap: widget.onAddToTimeline,
                    ),
                  ],
                ),
                if (widget.entry.tokensUsed != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      'Used ${widget.entry.tokensUsed} tokens',
                      style: const TextStyle(color: Colors.white38, fontSize: 10.5),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _overlayIconBtn(IconData icon, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(6),
        decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
        child: Icon(icon, color: Colors.white, size: 16),
      ),
    );
  }

  Widget _miniBtn({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: color.withOpacity(0.14),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color.withOpacity(0.4)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 4),
            Text(label, style: TextStyle(color: color, fontSize: 11.5, fontWeight: FontWeight.bold)),
          ],
        ),
      ),
    );
  }
}
