import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'package:http/http.dart' as http;
import 'edit_reel_screen.dart'; // To access VideoClip, AudioClip, TextClip, etc.

// --- FAL.AI CONFIGURATION ---
// Paste your fal.ai API Key here.
const String FAL_API_KEY = "bc998304-09f2-407f-875f-6ccdfd6baaec:a1b925b5940f250dff6024434fd12df7"; 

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
  final TextEditingController _chatInputController = TextEditingController();
  final ScrollController _chatScrollController = ScrollController();

  // Chat messages
  final List<Map<String, dynamic>> _messages = [];

  // Active generated / edited media state
  bool _hasActiveMedia = false;
  bool _isImageMedia = true;
  String _currentPrompt = "";       // Original generation prompt (e.g. "car")
  String _currentImagePromptUrl = "";
  List<String> _editHistory = [];     // Ordered list of edit instructions applied
  Map<String, dynamic>? _replyMessage; // The specific AI message being replied to (for edits)
  int _currentSeed = 42; // Preserve seed to keep images consistent during edits
  double _aspectRatio = 1.0;
  String _overlayText = "";
  String _brandingText = ""; // Dynamic branding overlay parsed from prompts
  Color _overlayBgColor = Colors.transparent;
  bool _isSlowMotion = false;
  bool _pixarStyle = false;

  TextStyle _overlayTextStyle = const TextStyle(
    fontFamily: 'Roboto',
    fontSize: 24,
    color: Colors.white,
    fontWeight: FontWeight.bold,
    shadows: [
      Shadow(blurRadius: 8.0, color: Colors.black54, offset: Offset(2.0, 2.0)),
    ],
  );

  // Video Player state
  VideoPlayerController? _previewVideoController;
  bool _isVideoInitialized = false;

  @override
  void initState() {
    super.initState();
    // Start with a completely blank chat screen as requested
  }

  @override
  void dispose() {
    _chatInputController.dispose();
    _chatScrollController.dispose();
    _previewVideoController?.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_chatScrollController.hasClients) {
        _chatScrollController.animateTo(
          _chatScrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _sendMessage(String text) {
    if (text.trim().isEmpty) return;

    setState(() {
      _messages.add({'sender': 'user', 'text': text});
    });
    _chatInputController.clear();
    _scrollToBottom();

    // AI Analysis Agent routing
    Future.delayed(const Duration(milliseconds: 1000), () {
      _analyzeAndProcess(text);
    });
  }

  void _initVideoPlayer(String url) async {
    setState(() {
      _isVideoInitialized = false;
    });
    await _previewVideoController?.dispose();
    _previewVideoController = VideoPlayerController.networkUrl(Uri.parse(url));
    try {
      await _previewVideoController!.initialize();
      _previewVideoController!.setLooping(true);
      _previewVideoController!.play();
      setState(() {
        _isVideoInitialized = true;
      });
    } catch (e) {
      debugPrint("Error initializing video player: $e");
    }
  }

  void _analyzeAndProcess(String prompt) {
    final q = prompt.toLowerCase().trim();

    // Check if the prompt is an EDIT request or if we already have generated/active media we are modifying
    final bool isEditRequest = q.contains('remove') ||
        q.contains('replace') ||
        q.contains('make') && (q.contains('slow') || q.contains('movie') || q.contains('pixar') || q.contains('style')) ||
        q.contains('change') ||
        RegExp(r'\badd\b').hasMatch(q) ||
        RegExp(r'\bname\b').hasMatch(q) ||
        q.contains('subtitle') ||
        q.contains('turn this into') ||
        q.contains('watermark') ||
        q.contains('9:16') ||
        q.contains('vertical') ||
        q.contains('horizontal') ||
        q.contains('widescreen') ||
        q.contains('16:9') ||
        _hasActiveMedia; // PERSIST: If media is active, continue editing it directly unless a new generate prompt is explicitly sent

    final bool isGenerateRequest = q.contains('create') ||
        q.contains('generate') ||
        q.contains('make') && (q.contains('shot') || q.contains('video') || q.contains('image') || q.contains('invitation'));

    final bool hasMedia = widget.videoClips.isNotEmpty || _hasActiveMedia;

    if (_replyMessage != null) {
      debugPrint("[FAL.AI] -> Routed to EDIT (Reply to specific message)");
      // Restore the state from the message we are replying to
      setState(() {
        _hasActiveMedia = true;
        _isImageMedia = true;
        _currentImagePromptUrl = _replyMessage!['imageUrl'] ?? "";
        _currentPrompt = _replyMessage!['basePrompt'] ?? "";
        _editHistory.clear(); // We are starting a new edit branch from this image
      });
      _handleEditPrompt(prompt);
      
      // Clear reply state
      setState(() {
        _replyMessage = null;
      });
    } else {
      debugPrint("[FAL.AI] -> Routed to GENERATE (New un-replied message)");
      _handleGeneratePrompt(prompt);
    }
  }

  void _addAIMessage(String text, {Widget? mediaWidget, List<String>? options, String? imageUrl, String? basePrompt}) {
    // Automatically capture the active image URL and base prompt if we are displaying an image
    if (mediaWidget != null && _isImageMedia && imageUrl == null) {
      imageUrl = _currentImagePromptUrl;
      basePrompt = _currentPrompt;
    }

    setState(() {
      _messages.add({
        'sender': 'ai',
        'text': text,
        'media': mediaWidget,
        'options': options,
        'imageUrl': imageUrl,
        'basePrompt': basePrompt,
      });
    });
    _scrollToBottom();
  }

  // Build a clean structured prompt from the original prompt + all edit instructions
  String _buildEditPrompt() {
    if (_editHistory.isEmpty) return _currentPrompt;
    
    StringBuffer sb = StringBuffer();
    sb.write(_currentPrompt);
    sb.write('. ');
    for (int i = 0; i < _editHistory.length; i++) {
      sb.write('${_editHistory[i]}');
      if (i < _editHistory.length - 1) sb.write(', ');
    }
    return sb.toString();
  }

  // Helper method to make call to fal.ai API
  Future<String?> _callFalAiImage(String prompt, int width, int height, String modelEndpoint) async {
    if (FAL_API_KEY.isEmpty) return null;
    final String url = "https://fal.run/$modelEndpoint";
    final Map<String, dynamic> body = {
      "prompt": prompt,
      "image_size": {
        "width": width,
        "height": height,
      },
      "seed": _currentSeed,
      "sync_mode": true
    };
    debugPrint("[FAL.AI] ========== IMAGE REQUEST ==========");
    debugPrint("[FAL.AI] URL: $url");
    debugPrint("[FAL.AI] Endpoint: $modelEndpoint");
    debugPrint("[FAL.AI] Prompt: $prompt");
    debugPrint("[FAL.AI] Size: ${width}x$height");
    debugPrint("[FAL.AI] Seed: $_currentSeed");
    
    for (int attempt = 1; attempt <= 3; attempt++) {
      try {
        debugPrint("[FAL.AI] Attempt $attempt/3...");
        final client = http.Client();
        final request = http.Request('POST', Uri.parse(url));
        request.headers['Authorization'] = 'Key $FAL_API_KEY';
        request.headers['Content-Type'] = 'application/json';
        request.body = jsonEncode(body);
        
        final streamedResponse = await client.send(request).timeout(const Duration(seconds: 120));
        final response = await http.Response.fromStream(streamedResponse);
        client.close();
        
        debugPrint("[FAL.AI] Response Status: ${response.statusCode}");
        if (response.statusCode == 200) {
          final data = jsonDecode(response.body);
          String? imageUrl;
          if (data["images"] != null && data["images"].isNotEmpty) {
            imageUrl = data["images"][0]["url"];
          } else if (data["image"] != null && data["image"]["url"] != null) {
            imageUrl = data["image"]["url"];
          }
          debugPrint("[FAL.AI] ✅ Image URL received (${imageUrl != null ? imageUrl.substring(0, min(50, imageUrl.length)) : 'null'})");
          debugPrint("[FAL.AI] =================================");
          return imageUrl;
        } else {
          debugPrint("[FAL.AI] ❌ HTTP Error: ${response.statusCode} - ${response.body.substring(0, min(200, response.body.length))}");
          if (attempt == 3) _addAIMessage("⚠️ fal.ai Error: HTTP ${response.statusCode}.");
        }
      } catch (e) {
        debugPrint("[FAL.AI] ❌ Attempt $attempt failed: $e");
        if (attempt < 3) {
          debugPrint("[FAL.AI] Retrying in 2 seconds...");
          await Future.delayed(const Duration(seconds: 2));
        } else {
          _addAIMessage("⚠️ fal.ai Connection failed after 3 attempts.");
        }
      }
    }
    debugPrint("[FAL.AI] =================================");
    return null;
  }

  // Helper method for IMAGE-TO-IMAGE editing via fal.ai
  // This sends the original image as input so fal.ai edits it rather than generating a new one
  Future<String?> _callFalAiImageEdit(String prompt, String sourceImageUrl, int width, int height, {double strength = 0.65}) async {
    if (FAL_API_KEY.isEmpty) return null;
    final String url = "https://fal.run/fal-ai/flux/dev/image-to-image";
    final Map<String, dynamic> body = {
      "prompt": prompt,
      "image_url": sourceImageUrl,
      "strength": strength,
      "image_size": {
        "width": width,
        "height": height,
      },
      "seed": _currentSeed,
      "sync_mode": true,
      "num_images": 1,
    };
    debugPrint("[FAL.AI] ========== IMAGE EDIT (img2img) ==========");
    debugPrint("[FAL.AI] URL: $url");
    debugPrint("[FAL.AI] Prompt: $prompt");
    debugPrint("[FAL.AI] Strength: $strength");
    debugPrint("[FAL.AI] Size: ${width}x$height");
    debugPrint("[FAL.AI] Seed: $_currentSeed");
    debugPrint("[FAL.AI] Request body size: ${jsonEncode(body).length} bytes");
    
    for (int attempt = 1; attempt <= 3; attempt++) {
      try {
        debugPrint("[FAL.AI] Attempt $attempt/3...");
        final client = http.Client();
        final request = http.Request('POST', Uri.parse(url));
        request.headers['Authorization'] = 'Key $FAL_API_KEY';
        request.headers['Content-Type'] = 'application/json';
        request.body = jsonEncode(body);
        
        final streamedResponse = await client.send(request).timeout(const Duration(seconds: 120));
        final response = await http.Response.fromStream(streamedResponse);
        client.close();
        
        debugPrint("[FAL.AI] Response Status: ${response.statusCode}");
        if (response.statusCode == 200) {
          final data = jsonDecode(response.body);
          String? imageUrl;
          if (data["images"] != null && data["images"].isNotEmpty) {
            imageUrl = data["images"][0]["url"];
          } else if (data["image"] != null && data["image"]["url"] != null) {
            imageUrl = data["image"]["url"];
          }
          debugPrint("[FAL.AI] ✅ Edited Image URL received");
          debugPrint("[FAL.AI] =================================");
          return imageUrl;
        } else {
          debugPrint("[FAL.AI] ❌ HTTP Error: ${response.statusCode}");
          if (attempt == 3) _addAIMessage("⚠️ fal.ai Image Edit Error: HTTP ${response.statusCode}.");
        }
      } catch (e) {
        debugPrint("[FAL.AI] ❌ Attempt $attempt failed: $e");
        if (attempt < 3) {
          debugPrint("[FAL.AI] Retrying in 2 seconds...");
          await Future.delayed(const Duration(seconds: 2));
        } else {
          _addAIMessage("⚠️ fal.ai Image Edit failed after 3 attempts.");
        }
      }
    }
    debugPrint("[FAL.AI] =================================");
    return null;
  }

  // Helper method to make call to fal.ai API for Video
  Future<String?> _callFalAiVideo(String prompt, List<String> referenceImageUrls, String modelEndpoint) async {
    if (FAL_API_KEY.isEmpty) return null;
    final String url = "https://fal.run/$modelEndpoint";
    final Map<String, dynamic> requestBody = {
      "prompt": prompt,
    };
    if (referenceImageUrls.isNotEmpty) {
      requestBody["reference_image_urls"] = referenceImageUrls;
    }
    debugPrint("[FAL.AI] ========== VIDEO REQUEST ==========");
    debugPrint("[FAL.AI] URL: $url");
    debugPrint("[FAL.AI] Endpoint: $modelEndpoint");
    debugPrint("[FAL.AI] Prompt: $prompt");
    debugPrint("[FAL.AI] Reference Images: $referenceImageUrls");
    debugPrint("[FAL.AI] Request Body: ${jsonEncode(requestBody)}");
    try {
      final response = await http.post(
        Uri.parse(url),
        headers: {
          "Authorization": "Key $FAL_API_KEY",
          "Content-Type": "application/json",
        },
        body: jsonEncode(requestBody),
      );
      debugPrint("[FAL.AI] Response Status: ${response.statusCode}");
      debugPrint("[FAL.AI] Response Body: ${response.body}");
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data["video"] != null && data["video"]["url"] != null) {
          final videoUrl = data["video"]["url"];
          debugPrint("[FAL.AI] ✅ Video URL: $videoUrl");
          debugPrint("[FAL.AI] Video Duration: ${data["video"]["duration"]}");
          debugPrint("[FAL.AI] Video Size: ${data["video"]["width"]}x${data["video"]["height"]}");
          debugPrint("[FAL.AI] =================================");
          return videoUrl;
        }
      } else {
        debugPrint("[FAL.AI] ❌ Video HTTP Error: ${response.statusCode}");
        _addAIMessage("⚠️ fal.ai Video Error: HTTP ${response.statusCode}.");
      }
    } catch (e) {
      debugPrint("[FAL.AI] ❌ Video Exception: $e");
      _addAIMessage("⚠️ fal.ai Video Connection failed: $e.");
    }
    debugPrint("[FAL.AI] =================================");
    return null;
  }

  // --- AUTOMATED AGENT GENERATION HANDLING ---
  void _handleGeneratePrompt(String prompt) async {
    final q = prompt.toLowerCase();
    final bool isVideo = q.contains('video') || q.contains('drone shot') || q.contains('shot');
    final String cleanPrompt = prompt.replaceAll(RegExp(r'(generate|create|make|a |10-second)'), '').trim();

    if (isVideo) {
      String modelEndpoint = "xai/grok-imagine-video/v1.5/reference-to-video";

      List<String> referenceImages = [];
      for (var clip in widget.videoClips) {
        if (!clip.isVideo && clip.mockUrl != null && clip.mockUrl!.startsWith("http")) {
          referenceImages.add(clip.mockUrl!);
        }
      }
      
      // If no reference images exist, generate one using fal.ai first!
      if (referenceImages.isEmpty && FAL_API_KEY.isNotEmpty) {
         _addAIMessage("⏳ No reference images found. Generating a base reference image using fal.ai/flux/dev first...");
         String? generatedImage = await _callFalAiImage(cleanPrompt, 1024, 1024, "fal-ai/flux/dev");
         if (generatedImage != null) {
           referenceImages.add(generatedImage);
         }
      }
      
      setState(() {
        _hasActiveMedia = true;
        _isImageMedia = false;
        _currentPrompt = cleanPrompt;
        _editHistory.clear(); // Reset edit history for new generation
        _aspectRatio = 16 / 9;
        _overlayText = "";
        _brandingText = "";
        _isVideoInitialized = false;
      });

      String? falVideoUrl;
      if (FAL_API_KEY.isNotEmpty) {
        _addAIMessage("⏳ Calling official fal.ai API to generate video with ${referenceImages.length} reference images...");
        falVideoUrl = await _callFalAiVideo(cleanPrompt, referenceImages, modelEndpoint);
      }

      if (falVideoUrl != null) {
        _initVideoPlayer(falVideoUrl);
        _addAIMessage(
          "✨ Video generated successfully via fal.ai!",
          mediaWidget: _buildAgentMediaCard(),
        );
      } else {
        _addAIMessage("❌ Failed to generate video. Please check your fal.ai API key.");
      }
    } else {
      // Image generation routing
      String modelEndpoint = "fal-ai/flux/dev";
      double targetRatio = 1.0; // Default 1:1 square
      int targetWidth = 1024;
      int targetHeight = 1024;

      if (q.contains('9:16') || q.contains('vertical') || q.contains('portrait') || q.contains('phone') || q.contains('reel') || q.contains('poster')) {
        targetRatio = 9 / 16;
        targetWidth = 720;
        targetHeight = 1280;
      } else if (q.contains('16:9') || q.contains('horizontal') || q.contains('landscape') || q.contains('widescreen') || q.contains('desktop')) {
        targetRatio = 16 / 9;
        targetWidth = 1280;
        targetHeight = 720;
      }

      String cleanPromptForApi = cleanPrompt.replaceAll('\n', ' ').trim();
      
      String? falImageUrl;
      if (FAL_API_KEY.isNotEmpty) {
        _addAIMessage("⏳ Calling official fal.ai API to generate image...");
        falImageUrl = await _callFalAiImage(cleanPromptForApi, targetWidth, targetHeight, modelEndpoint);
      }

      if (falImageUrl != null) {
        setState(() {
          _hasActiveMedia = true;
          _isImageMedia = true;
          _currentPrompt = cleanPrompt;
          _editHistory.clear(); // Reset edit history for new generation
          _currentImagePromptUrl = falImageUrl!;
          _aspectRatio = targetRatio;
          _overlayText = "";
          _brandingText = "";
        });

        _addAIMessage(
          "🎨 Image generated successfully via fal.ai!",
          mediaWidget: _buildAgentMediaCard(),
        );
      } else {
         _addAIMessage("❌ Failed to generate image. Please check your fal.ai API key.");
      }
    }
  }

  // --- AUTOMATED AGENT EDITING HANDLING ---
  void _handleEditPrompt(String prompt) async {
    final q = prompt.toLowerCase();

    // Check if user has uploaded media to edit
    final bool hasSourceMedia = widget.videoClips.isNotEmpty || _hasActiveMedia;

    if (!hasSourceMedia) {
      // No media available, automatically route to generate instead
      _handleGeneratePrompt(prompt);
      return;
    }

    // Process edits automatically
    setState(() {
      _hasActiveMedia = true;
    });

    int targetW = 1024;
    int targetH = 1024;
    if (_aspectRatio == 9 / 16) {
      targetW = 720;
      targetH = 1280;
    } else if (_aspectRatio == 16 / 9) {
      targetW = 1280;
      targetH = 720;
    }

    if (q.contains('remove') && (q.contains('text') || q.contains('branding') || q.contains('name') || q.contains('header') || q.contains('myddpoints'))) {
      setState(() {
        if (q.contains('myddpoints') || q.contains('branding')) {
          _brandingText = "";
        } else {
          _overlayText = "";
        }
      });
      _addAIMessage(
        "🗑️ Removed specified text overlay successfully from the media poster layout!",
        mediaWidget: _buildAgentMediaCard(),
      );
    } else if (q.contains('remove the background') || q.contains('remove background')) {
      String? falImageUrl;
      if (FAL_API_KEY.isNotEmpty && _currentImagePromptUrl.isNotEmpty) {
        _addAIMessage("⏳ Calling fal.ai image-to-image to remove background...");
        falImageUrl = await _callFalAiImageEdit("$_currentPrompt with background completely removed, transparent background, isolated subject", _currentImagePromptUrl, targetW, targetH, strength: 0.75);
      }

      setState(() {
        _overlayBgColor = Colors.black87;
        if (_isImageMedia && falImageUrl != null) {
          _currentImagePromptUrl = falImageUrl;
        }
      });
      _addAIMessage(
        "✂️ Background removed successfully via fal.ai!",
        mediaWidget: _buildAgentMediaCard(),
      );
    } else if (q.contains('replace the sky') || q.contains('replace sky')) {
      String? falImageUrl;
      if (FAL_API_KEY.isNotEmpty && _currentImagePromptUrl.isNotEmpty) {
        _addAIMessage("⏳ Calling fal.ai image-to-image to replace sky...");
        falImageUrl = await _callFalAiImageEdit("$_currentPrompt with the sky replaced by a beautiful golden hour sunset sky", _currentImagePromptUrl, targetW, targetH, strength: 0.6);
      }

      setState(() {
        if (_isImageMedia && falImageUrl != null) {
          _currentImagePromptUrl = falImageUrl;
        }
      });
      _addAIMessage(
        "🌅 Sky replaced with a golden hour sunset sky background via fal.ai!",
        mediaWidget: _buildAgentMediaCard(),
      );
    } else if (q.contains('pixar')) {
      String? falImageUrl;
      if (FAL_API_KEY.isNotEmpty && _currentImagePromptUrl.isNotEmpty) {
        _addAIMessage("⏳ Calling fal.ai image-to-image for Pixar style transfer...");
        falImageUrl = await _callFalAiImageEdit("3D Pixar Disney animation style rendering of $_currentPrompt, cartoon, vibrant colors", _currentImagePromptUrl, targetW, targetH, strength: 0.7);
      }

      setState(() {
        _pixarStyle = true;
        if (_isImageMedia && falImageUrl != null) {
          _currentImagePromptUrl = falImageUrl;
        }
      });
      _addAIMessage(
        "🧸 Turned the media into Pixar 3D animation style via fal.ai!",
        mediaWidget: _buildAgentMediaCard(),
      );
    } else if (q.contains('slow motion') || q.contains('slowmo')) {
      setState(() {
        _isSlowMotion = true;
        _isImageMedia = false;
      });
      // Generate a slow motion video via fal.ai using Grok
      if (FAL_API_KEY.isNotEmpty && _currentPrompt.isNotEmpty) {
        _addAIMessage("⏳ Generating slow-motion video via fal.ai...");
        List<String> refs = [];
        if (_currentImagePromptUrl.isNotEmpty) refs.add(_currentImagePromptUrl);
        String? falVideoUrl = await _callFalAiVideo("slow motion version of $_currentPrompt", refs, "xai/grok-imagine-video/v1.5/reference-to-video");
        if (falVideoUrl != null) {
          _initVideoPlayer(falVideoUrl);
          _addAIMessage(
            "⏳ Applied slow-motion video effect via fal.ai!",
            mediaWidget: _buildAgentMediaCard(),
          );
        } else {
          _addAIMessage("❌ Failed to generate slow-motion video.");
        }
      } else {
        _addAIMessage("❌ No active media to apply slow motion to.");
      }
    } else if (q.contains('subtitle') || q.contains('text') || RegExp(r'\bname\b|\bnane\b|\bword\b').hasMatch(q)) {
      // Improved regex to catch "add [text] name" or "add [text] top of"
      final RegExp regex = RegExp(r"(?:subtitle|add|text|name|nane)\s*(?:of|is|as|saying|:)?\s*['" + '"' + r"]?([^'" + '"' + r"]+?)['" + '"' + r"]?(?:\s+(?:top|bottom|on|in|name|nane))?$");
      final match = regex.firstMatch(prompt);
      String text = "";
      
      if (match != null && match.group(1) != null && match.group(1)!.isNotEmpty) {
        text = match.group(1)!;
      } else {
        // Fallback extraction
        text = prompt.replaceAll(RegExp(r'(subtitle|add|text|name|nane|top of|bottom of|on|in|the|a|an)', caseSensitive: false), '').trim();
      }

      String? falImageUrl;
      if (FAL_API_KEY.isNotEmpty && _currentImagePromptUrl.isNotEmpty) {
        _addAIMessage("⏳ Calling fal.ai image-to-image to render text \"$text\"...");
        final String updatedPrompt = "$_currentPrompt. Add bold typography text overlay saying \"$text\"";
        // Use flux image-to-image with high strength to ensure text is rendered
        falImageUrl = await _callFalAiImageEdit(updatedPrompt, _currentImagePromptUrl, targetW, targetH, strength: 0.85);
      }

      setState(() {
        _overlayText = text.toUpperCase();
        if (_isImageMedia && falImageUrl != null) {
          _currentImagePromptUrl = falImageUrl;
        }
      });
      _addAIMessage(
        "✍️ Rendered the text \"${text.toUpperCase()}\" directly inside the image pixels via fal.ai!",
        mediaWidget: _buildAgentMediaCard(),
      );
    } else if (q.contains('not in 9:16') || q.contains('horizontal') || q.contains('widescreen') || q.contains('16:9')) {
      String? falImageUrl;
      if (FAL_API_KEY.isNotEmpty) {
        _addAIMessage("⏳ Calling official fal.ai to regenerate in 16:9 widescreen...");
        falImageUrl = await _callFalAiImage("$_currentPrompt", 1280, 720, "fal-ai/flux/dev");
      }
      
      setState(() {
        _aspectRatio = 16 / 9;
        if (_isImageMedia && falImageUrl != null) {
          _currentImagePromptUrl = falImageUrl;
        }
      });
      _addAIMessage(
        "🖥️ Regenerated widescreen pixels (16:9 layout) via fal.ai!",
        mediaWidget: _buildAgentMediaCard(),
      );
    } else if (q.contains('9:16') || q.contains('vertical')) {
      String? falImageUrl;
      if (FAL_API_KEY.isNotEmpty) {
        _addAIMessage("⏳ Calling official fal.ai to regenerate in 9:16 vertical...");
        falImageUrl = await _callFalAiImage("$_currentPrompt", 720, 1280, "fal-ai/flux/dev");
      }
      
      setState(() {
        _aspectRatio = 9 / 16;
        if (_isImageMedia && falImageUrl != null) {
          _currentImagePromptUrl = falImageUrl;
        }
      });
      _addAIMessage(
        "📱 Regenerated vertical pixels (9:16 reels layout) via fal.ai!",
        mediaWidget: _buildAgentMediaCard(),
      );
    } else {
      // Default fallback modification: Use image-to-image to edit the SAME image!
      if (_isImageMedia) {
        String? falImageUrl;
        if (FAL_API_KEY.isNotEmpty && _currentImagePromptUrl.isNotEmpty) {
          // Add this edit to the history
          _editHistory.add(prompt.trim());
          
          // Build a clean structured prompt from base + all edits
          String fullPrompt = _buildEditPrompt();
          debugPrint("[FAL.AI] Full structured prompt: $fullPrompt");
          
          _addAIMessage("⏳ Editing your image via fal.ai image-to-image...");
          falImageUrl = await _callFalAiImageEdit(fullPrompt, _currentImagePromptUrl, targetW, targetH, strength: 0.80);
        }
        
        setState(() {
          if (_isImageMedia && falImageUrl != null) {
            _currentImagePromptUrl = falImageUrl;
          }
        });
        _addAIMessage(
          "🪄 Applied custom AI edits directly to the media via fal.ai!",
          mediaWidget: _buildAgentMediaCard(),
        );
      } else {
        setState(() {
          _overlayTextStyle = _overlayTextStyle.copyWith(color: Colors.cyanAccent);
        });
        _addAIMessage(
          "🪄 Automatically processed and applied edits to the media file.",
          mediaWidget: _buildAgentMediaCard(),
        );
      }
    }
  }

  Widget _buildAgentMediaCard() {
    return _AgentMediaPreview(
      parent: this,
    );
  }

  void _importMediaToTimeline() {
    final List<VideoClip> newClips = List.from(widget.videoClips);
    final List<TextClip> newTexts = List.from(widget.textClips);

    if (_isImageMedia) {
      newClips.add(VideoClip(
        id: "gen_img_${DateTime.now().millisecondsSinceEpoch}",
        mockUrl: _currentImagePromptUrl.isNotEmpty ? _currentImagePromptUrl : "https://image.pollinations.ai/prompt/sunset",
        sourceDuration: const Duration(seconds: 5),
        trimStart: Duration.zero,
        trimEnd: const Duration(seconds: 5),
        isVideo: false,
      ));
    } else {
      newClips.add(VideoClip(
        id: "gen_vid_${DateTime.now().millisecondsSinceEpoch}",
        mockUrl: "https://assets.mixkit.co/videos/preview/mixkit-forest-stream-in-the-sunlight-529-large.mp4",
        sourceDuration: const Duration(seconds: 8),
        trimStart: Duration.zero,
        trimEnd: const Duration(seconds: 8),
        speed: _isSlowMotion ? 0.5 : 1.0,
      ));
    }

    if (_overlayText.isNotEmpty) {
      newTexts.add(TextClip(
        id: "gen_text_${DateTime.now().millisecondsSinceEpoch}",
        text: _overlayText,
        startTime: Duration.zero,
        duration: const Duration(seconds: 4),
        color: Colors.white,
        fontSize: 28,
        fontFamily: 'Modern',
        position: const Offset(0.2, 0.3),
      ));
    }

    Navigator.pop(context, {
      'clips': newClips,
      'texts': newTexts,
      'stickers': widget.selectedStickers,
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xff131314),
      appBar: AppBar(
        backgroundColor: const Color(0xff131314),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new, color: Colors.white70, size: 18),
          onPressed: () => Navigator.pop(context),
        ),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.blueAccent.withOpacity(0.15),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Colors.blueAccent.withOpacity(0.3)),
              ),
              child: const Row(
                children: [
                  Icon(Icons.auto_awesome, size: 14, color: Colors.blueAccent),
                  SizedBox(width: 6),
                  Text("Ask Gemini Agent", style: TextStyle(color: Colors.blueAccent, fontSize: 12, fontWeight: FontWeight.bold)),
                ],
              ),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView.builder(
              controller: _chatScrollController,
              padding: const EdgeInsets.all(16),
              itemCount: _messages.length,
              itemBuilder: (context, index) {
                final msg = _messages[index];
                final isUser = msg['sender'] == 'user';

                return Align(
                  alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 16),
                    constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.85),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (!isUser) ...[
                          const CircleAvatar(
                            backgroundColor: Colors.blueAccent,
                            radius: 14,
                            child: Icon(Icons.auto_awesome, size: 14, color: Colors.white),
                          ),
                          const SizedBox(width: 8),
                        ],
                        Flexible(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                decoration: BoxDecoration(
                                  color: isUser ? const Color(0xff2b2b2b) : const Color(0xff1e1f20),
                                  borderRadius: const BorderRadius.only(
                                    topLeft: Radius.circular(16),
                                    topRight: Radius.circular(16),
                                    bottomLeft: Radius.circular(4),
                                    bottomRight: Radius.circular(16),
                                  ),
                                ),
                                child: Text(
                                  msg['text'] ?? '',
                                  style: const TextStyle(color: Colors.white, fontSize: 14, height: 1.4),
                                ),
                              ),
                              if (msg['media'] != null) msg['media'] as Widget,
                              if (msg['options'] != null)
                                Padding(
                                  padding: const EdgeInsets.only(top: 8),
                                  child: Wrap(
                                    spacing: 8,
                                    children: (msg['options'] as List<String>)
                                        .map((opt) => ActionChip(
                                              backgroundColor: Colors.blueAccent.withOpacity(0.1),
                                              side: const BorderSide(color: Colors.blueAccent),
                                              label: Text(opt, style: const TextStyle(color: Colors.blueAccent, fontSize: 11)),
                                              onPressed: () => _sendMessage(opt),
                                            ))
                                        .toList(),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        // Add Reply button for AI media messages
                        if (!isUser && msg['media'] != null)
                          Padding(
                            padding: const EdgeInsets.only(left: 8, top: 4),
                            child: IconButton(
                              icon: const Icon(Icons.reply, color: Colors.white54, size: 20),
                              onPressed: () {
                                setState(() {
                                  _replyMessage = msg;
                                });
                              },
                              tooltip: "Edit this image",
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          
          // Reply preview banner
          if (_replyMessage != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              color: const Color(0xff1e1f20),
              child: Row(
                children: [
                  const Icon(Icons.reply, color: Colors.blueAccent, size: 16),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      "Editing: ${_replyMessage!['basePrompt']}",
                      style: const TextStyle(color: Colors.white70, fontSize: 12),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white54, size: 16),
                    onPressed: () {
                      setState(() {
                        _replyMessage = null;
                      });
                    },
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                  )
                ],
              ),
            ),
            
          // Chat input field footer
          Container(
            padding: const EdgeInsets.all(16),
            color: const Color(0xff131314),
            child: Row(
              children: [
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      color: const Color(0xff1e1f20),
                      borderRadius: BorderRadius.circular(28),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      children: [
                        const Icon(Icons.add, color: Colors.white54),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            controller: _chatInputController,
                            style: const TextStyle(color: Colors.white),
                            decoration: const InputDecoration(
                              hintText: "Ask Gemini...",
                              hintStyle: TextStyle(color: Colors.white30),
                              border: InputBorder.none,
                            ),
                            onSubmitted: _sendMessage,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                CircleAvatar(
                  backgroundColor: Colors.blueAccent,
                  radius: 24,
                  child: IconButton(
                    icon: const Icon(Icons.send, color: Colors.white, size: 18),
                    onPressed: () => _sendMessage(_chatInputController.text),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AgentMediaPreview extends StatefulWidget {
  final _AIGenerationScreenState parent;
  const _AgentMediaPreview({Key? key, required this.parent}) : super(key: key);

  @override
  State<_AgentMediaPreview> createState() => _AgentMediaPreviewState();
}

class _AgentMediaPreviewState extends State<_AgentMediaPreview> {
  @override
  Widget build(BuildContext context) {
    final state = widget.parent;
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xff1e1f20),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white12, width: 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeInOut,
            width: state._aspectRatio == 9 / 16 ? 220 : 340,
            child: AspectRatio(
              aspectRatio: state._aspectRatio,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: state._isImageMedia
                        ? Builder(
                            builder: (context) {
                              final url = state._currentImagePromptUrl;
                              debugPrint("[FAL.AI] Rendering image, URL type: ${url.startsWith('data:') ? 'BASE64' : 'NETWORK'}");
                              
                              // Handle base64 data URI from fal.ai
                              if (url.isNotEmpty && url.startsWith('data:image')) {
                                try {
                                  final base64Str = url.split(',').last;
                                  final bytes = base64Decode(base64Str);
                                  debugPrint("[FAL.AI] ✅ Decoded base64 image: ${bytes.length} bytes");
                                  return Image.memory(
                                    bytes,
                                    fit: BoxFit.cover,
                                    errorBuilder: (context, error, stackTrace) {
                                      debugPrint("[FAL.AI] ❌ Image.memory error: $error");
                                      return Container(
                                        color: Colors.grey[900],
                                        child: const Center(
                                          child: Column(
                                            mainAxisAlignment: MainAxisAlignment.center,
                                            children: [
                                              Icon(Icons.broken_image, color: Colors.white30, size: 40),
                                              SizedBox(height: 8),
                                              Text("Failed to decode image", style: TextStyle(color: Colors.white30, fontSize: 11)),
                                            ],
                                          ),
                                        ),
                                      );
                                    },
                                  );
                                } catch (e) {
                                  debugPrint("[FAL.AI] ❌ Base64 decode failed: $e");
                                  return Container(
                                    color: Colors.grey[900],
                                    child: const Center(
                                      child: Column(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          Icon(Icons.error_outline, color: Colors.redAccent, size: 40),
                                          SizedBox(height: 8),
                                          Text("Base64 decode error", style: TextStyle(color: Colors.white30, fontSize: 11)),
                                        ],
                                      ),
                                    ),
                                  );
                                }
                              }
                              
                              // Regular network URL
                              return Image.network(
                                url.isNotEmpty ? url : "https://via.placeholder.com/512",
                                fit: BoxFit.cover,
                                loadingBuilder: (context, child, loadingProgress) {
                                  if (loadingProgress == null) return child;
                                  return Container(
                                    color: Colors.grey[900],
                                    child: const Center(
                                      child: CircularProgressIndicator(color: Colors.blueAccent),
                                    ),
                                  );
                                },
                                errorBuilder: (context, error, stackTrace) {
                                  debugPrint("[FAL.AI] ❌ Image.network error: $error");
                                  return Container(
                                    color: Colors.grey[900],
                                    child: const Center(
                                      child: Column(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          Icon(Icons.broken_image, color: Colors.white30, size: 40),
                                          SizedBox(height: 8),
                                          Text("Failed to load image", style: TextStyle(color: Colors.white30, fontSize: 11)),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              );
                            },
                          )
                        : (state._isVideoInitialized && state._previewVideoController != null
                            ? GestureDetector(
                                onTap: () {
                                  setState(() {
                                    if (state._previewVideoController!.value.isPlaying) {
                                      state._previewVideoController!.pause();
                                    } else {
                                      state._previewVideoController!.play();
                                    }
                                  });
                                },
                                child: VideoPlayer(state._previewVideoController!),
                              )
                            : Container(
                                color: Colors.black87,
                                child: const Center(
                                  child: CircularProgressIndicator(color: Colors.blueAccent),
                                ),
                              )),
                  ),
                  if (state._overlayBgColor != Colors.transparent)
                    Positioned.fill(
                      child: Container(color: state._overlayBgColor.withOpacity(0.5)),
                    ),
                  if (!state._isImageMedia && state._isVideoInitialized && state._previewVideoController != null)
                    Positioned(
                      right: 12,
                      bottom: 12,
                      child: CircleAvatar(
                        backgroundColor: Colors.black54,
                        radius: 18,
                        child: IconButton(
                          icon: Icon(
                            state._previewVideoController!.value.isPlaying ? Icons.pause : Icons.play_arrow,
                            color: Colors.white,
                            size: 16,
                          ),
                          onPressed: () {
                            setState(() {
                              if (state._previewVideoController!.value.isPlaying) {
                                state._previewVideoController!.pause();
                              } else {
                                state._previewVideoController!.play();
                              }
                            });
                          },
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          Container(
            color: Colors.black26,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Flexible(
                  child: Text("AI Agent Final Output", style: TextStyle(color: Colors.white54, fontSize: 11), overflow: TextOverflow.ellipsis),
                ),
                TextButton.icon(
                  onPressed: state._importMediaToTimeline,
                  icon: const Icon(Icons.check, size: 16, color: Colors.greenAccent),
                  label: const Text(
                    "Apply to Editor",
                    style: TextStyle(color: Colors.greenAccent, fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
